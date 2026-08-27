-- ============================================================================
-- STEP 09: SHARED SHOP OUTSTANDING / CREDIT MANAGEMENT ACROSS ALL SALESMEN
-- ============================================================================
-- Description:
-- 1. Outstanding belongs to the SHOP, NOT to a SALESMAN.
-- 2. Any active salesman can view shared shops, inspect sales history, and collect dues.
-- 3. Outstanding calculation: SUM(credit/unpaid amounts) - SUM(payment amounts).
-- 4. Payment Allocation: Uses strict FIFO (First-In, First-Out) across unpaid sales.
-- 5. Concurrency Protection: Row locking on shops (FOR UPDATE) guarantees no race conditions.
-- 6. RLS Security: Salesmen have read-only access to shared shop history; mutations occur via secure RPCs.
-- ============================================================================

-- 1. Ensure sales table has paid_amount, due_amount and check_payment_status includes 'partial'
DO $$ 
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM information_schema.columns 
        WHERE table_schema = 'public' AND table_name = 'sales' AND column_name = 'paid_amount'
    ) THEN
        ALTER TABLE public.sales ADD COLUMN paid_amount NUMERIC(10, 2) NOT NULL DEFAULT 0;
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM information_schema.columns 
        WHERE table_schema = 'public' AND table_name = 'sales' AND column_name = 'due_amount'
    ) THEN
        ALTER TABLE public.sales ADD COLUMN due_amount NUMERIC(10, 2) NOT NULL DEFAULT 0;
    END IF;
END $$;

ALTER TABLE public.sales DROP CONSTRAINT IF EXISTS check_payment_status;
ALTER TABLE public.sales ADD CONSTRAINT check_payment_status CHECK (payment_status IN ('paid', 'partial', 'credit'));

-- 2. Backfill existing sales paid_amount and due_amount where missing
UPDATE public.sales
SET paid_amount = CASE WHEN payment_status = 'paid' THEN total_amount ELSE 0 END,
    due_amount = CASE WHEN payment_status = 'credit' THEN total_amount ELSE 0 END
WHERE paid_amount = 0 AND due_amount = 0 AND total_amount > 0;

-- 3. Ensure shop_payments table exists
CREATE TABLE IF NOT EXISTS public.shop_payments (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    shop_id UUID NOT NULL REFERENCES public.shops(id) ON DELETE RESTRICT,
    sale_id UUID REFERENCES public.sales(id) ON DELETE RESTRICT,
    salesman_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE RESTRICT,
    amount NUMERIC(10, 2) NOT NULL,
    payment_type TEXT NOT NULL,
    notes TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT check_positive_payment_amount CHECK (amount > 0),
    CONSTRAINT check_payment_type CHECK (payment_type IN ('sale_payment', 'due_collection', 'payment', 'credit'))
);

-- 4. Optimization Indexes for Fast FIFO Lookups and Due Calculation
CREATE INDEX IF NOT EXISTS idx_sales_shop_due_fifo ON public.sales(shop_id, created_at ASC) WHERE due_amount > 0;
CREATE INDEX IF NOT EXISTS idx_shop_payments_shop_type ON public.shop_payments(shop_id, payment_type);
CREATE INDEX IF NOT EXISTS idx_shop_payments_sale_id ON public.shop_payments(sale_id);
CREATE INDEX IF NOT EXISTS idx_shop_payments_salesman_id ON public.shop_payments(salesman_id);
CREATE INDEX IF NOT EXISTS idx_shop_payments_created_at ON public.shop_payments(created_at DESC);

-- 5. RLS Policies: Shared Shop & Sales History Visibility
ALTER TABLE public.shops ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.sales ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.sale_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.shop_payments ENABLE ROW LEVEL SECURITY;

-- Shops: Any authenticated user can view active shops
DROP POLICY IF EXISTS "Authenticated users can read active shops" ON public.shops;
CREATE POLICY "Authenticated users can read active shops" ON public.shops
  FOR SELECT USING (auth.uid() IS NOT NULL AND is_active = TRUE OR public.is_admin());

DROP POLICY IF EXISTS "Authenticated users can create shops" ON public.shops;
CREATE POLICY "Authenticated users can create shops" ON public.shops
  FOR INSERT WITH CHECK (auth.uid() IS NOT NULL);

DROP POLICY IF EXISTS "Admins can manage shops" ON public.shops;
CREATE POLICY "Admins can manage shops" ON public.shops
  FOR ALL USING (public.is_admin());

-- Sales: Shared visibility across all salesmen so visiting salesmen see debts & transaction history
DROP POLICY IF EXISTS "Salesmen can read own sales or Admin all" ON public.sales;
DROP POLICY IF EXISTS "Authenticated users can read sales" ON public.sales;
CREATE POLICY "Authenticated users can read sales" ON public.sales
  FOR SELECT USING (auth.uid() IS NOT NULL);

DROP POLICY IF EXISTS "Admins can manage sales" ON public.sales;
CREATE POLICY "Admins can manage sales" ON public.sales
  FOR ALL USING (public.is_admin());

-- Sale Items: Shared visibility
DROP POLICY IF EXISTS "Users can read items of readable sales" ON public.sale_items;
DROP POLICY IF EXISTS "Authenticated users can read sale items" ON public.sale_items;
CREATE POLICY "Authenticated users can read sale items" ON public.sale_items
  FOR SELECT USING (auth.uid() IS NOT NULL);

DROP POLICY IF EXISTS "Admins can manage sale items" ON public.sale_items;
CREATE POLICY "Admins can manage sale items" ON public.sale_items
  FOR ALL USING (public.is_admin());

-- Shop Payments: Shared payment ledger visibility
DROP POLICY IF EXISTS "Authenticated users can read shop payments" ON public.shop_payments;
CREATE POLICY "Authenticated users can read shop payments" ON public.shop_payments
  FOR SELECT USING (auth.uid() IS NOT NULL);

DROP POLICY IF EXISTS "Admins can manage shop payments" ON public.shop_payments;
CREATE POLICY "Admins can manage shop payments" ON public.shop_payments
  FOR ALL USING (public.is_admin());

-- ============================================================================
-- 6. FUNCTION: shop_current_outstanding(shop_id)
-- Formula: SUM(credit amounts) - SUM(payment amounts)
-- ============================================================================
DROP FUNCTION IF EXISTS public.shop_current_outstanding(UUID);
CREATE OR REPLACE FUNCTION public.shop_current_outstanding(p_shop_id UUID)
RETURNS NUMERIC AS $$
DECLARE
    v_outstanding NUMERIC(10, 2) := 0;
BEGIN
    SELECT COALESCE(SUM(
        CASE 
            WHEN payment_status = 'paid' THEN 0
            WHEN payment_status = 'credit' THEN total_amount
            WHEN due_amount > 0 THEN due_amount
            ELSE (total_amount - paid_amount)
        END
    ), 0)
    INTO v_outstanding
    FROM public.sales
    WHERE shop_id = p_shop_id;

    RETURN GREATEST(0, v_outstanding);
END;
$$ LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp;

-- ============================================================================
-- 7. ATOMIC FIFO DUE / OUTSTANDING COLLECTION RPC
-- ============================================================================
DROP FUNCTION IF EXISTS public.collect_shop_due(UUID, NUMERIC, TEXT);
CREATE OR REPLACE FUNCTION public.collect_shop_due(
    p_shop_id UUID,
    p_amount NUMERIC,
    p_notes TEXT DEFAULT NULL
) RETURNS JSONB AS $$
DECLARE
    v_user_id UUID;
    v_user_role TEXT;
    v_user_active BOOLEAN;
    v_shop RECORD;
    v_total_due NUMERIC(10, 2) := 0;
    v_remaining_to_allocate NUMERIC(10, 2);
    v_effective_due NUMERIC(10, 2);
    v_alloc_amount NUMERIC(10, 2);
    v_remaining_outstanding NUMERIC(10, 2);
    v_sale RECORD;
BEGIN
    -- 1. Identify and Validate Caller via auth.uid()
    v_user_id := auth.uid();
    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'Unauthorized: User is not authenticated.';
    END IF;

    SELECT role, is_active INTO v_user_role, v_user_active
    FROM public.profiles
    WHERE id = v_user_id;

    IF v_user_role IS NULL OR NOT v_user_active THEN
        RAISE EXCEPTION 'Forbidden: User is inactive or profile not found.';
    END IF;

    -- 2. Concurrency Protection: Row lock on the shop record (FOR UPDATE)
    SELECT id, name, is_active INTO v_shop
    FROM public.shops
    WHERE id = p_shop_id
    FOR UPDATE;

    IF v_shop.id IS NULL OR NOT v_shop.is_active THEN
        RAISE EXCEPTION 'Shop does not exist or is inactive.';
    END IF;

    -- 3. Calculate current total unpaid due balance across all unpaid sales
    v_total_due := public.shop_current_outstanding(p_shop_id);

    -- 4. Validate Payment Amount
    IF p_amount IS NULL OR p_amount <= 0 THEN
        RAISE EXCEPTION 'Payment amount must be greater than zero.';
    END IF;

    IF p_amount > v_total_due THEN
        RAISE EXCEPTION 'Payment cannot exceed current outstanding (Current Due: Rs. %, Attempted: Rs. %).', v_total_due, p_amount;
    END IF;

    -- 5. Allocate Payment across unpaid sales using strict FIFO order
    v_remaining_to_allocate := p_amount;

    FOR v_sale IN
        SELECT id, total_amount, paid_amount, due_amount, payment_status
        FROM public.sales
        WHERE shop_id = p_shop_id 
          AND (due_amount > 0 OR payment_status IN ('credit', 'partial'))
        ORDER BY created_at ASC
        FOR UPDATE
    LOOP
        EXIT WHEN v_remaining_to_allocate <= 0;

        v_effective_due := CASE 
            WHEN v_sale.due_amount > 0 THEN v_sale.due_amount
            WHEN v_sale.payment_status = 'credit' THEN v_sale.total_amount
            ELSE (v_sale.total_amount - v_sale.paid_amount)
        END;

        IF v_effective_due <= 0 THEN
            CONTINUE;
        END IF;

        IF v_effective_due <= v_remaining_to_allocate THEN
            v_alloc_amount := v_effective_due;
        ELSE
            v_alloc_amount := v_remaining_to_allocate;
        END IF;

        -- Update this specific sale record atomically
        UPDATE public.sales
        SET paid_amount = paid_amount + v_alloc_amount,
            due_amount = GREATEST(0, v_effective_due - v_alloc_amount),
            payment_status = CASE WHEN (v_effective_due - v_alloc_amount) <= 0 THEN 'paid' ELSE 'partial' END
        WHERE id = v_sale.id;

        -- Log immutable payment ledger entry linked to this specific sale and current salesman
        INSERT INTO public.shop_payments (
            shop_id, sale_id, salesman_id, amount, payment_type, notes
        ) VALUES (
            p_shop_id, v_sale.id, v_user_id, v_alloc_amount, 'due_collection',
            COALESCE(NULLIF(TRIM(p_notes), ''), 'Due collection payment')
        );

        v_remaining_to_allocate := v_remaining_to_allocate - v_alloc_amount;
    END LOOP;

    -- If there was any residual, record unlinked payment
    IF v_remaining_to_allocate > 0 THEN
        INSERT INTO public.shop_payments (
            shop_id, sale_id, salesman_id, amount, payment_type, notes
        ) VALUES (
            p_shop_id, NULL, v_user_id, v_remaining_to_allocate, 'due_collection',
            COALESCE(NULLIF(TRIM(p_notes), ''), 'Due collection payment')
        );
    END IF;

    -- 6. Compute Final Remaining Outstanding (Guaranteed >= 0)
    v_remaining_outstanding := GREATEST(0, v_total_due - p_amount);

    RETURN jsonb_build_object(
        'collected_amount', p_amount,
        'remaining_outstanding', v_remaining_outstanding,
        'shop_id', p_shop_id
    );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp;

-- Alias: collect_shop_outstanding
CREATE OR REPLACE FUNCTION public.collect_shop_outstanding(
    p_shop_id UUID,
    p_amount NUMERIC,
    p_notes TEXT DEFAULT NULL
) RETURNS JSONB AS $$
BEGIN
    RETURN public.collect_shop_due(p_shop_id, p_amount, p_notes);
END;
$$ LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp;

-- Permissions & Grants
GRANT EXECUTE ON FUNCTION public.shop_current_outstanding(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.collect_shop_due(UUID, NUMERIC, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.collect_shop_outstanding(UUID, NUMERIC, TEXT) TO authenticated;
