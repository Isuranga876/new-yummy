-- ============================================================================
-- STEP 08: SHOP CODE, SHOP PAYMENTS & DUE TRACKING MIGRATION
-- ============================================================================

-- 1. Create sequence for human-readable shop code
CREATE SEQUENCE IF NOT EXISTS public.shop_code_seq START WITH 1;

-- 2. Add shop_code column to public.shops if not exists
DO $$ 
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM information_schema.columns 
        WHERE table_schema = 'public' AND table_name = 'shops' AND column_name = 'shop_code'
    ) THEN
        ALTER TABLE public.shops 
        ADD COLUMN shop_code TEXT NOT NULL DEFAULT ('SHOP-' || LPAD(nextval('public.shop_code_seq')::TEXT, 6, '0'));
    END IF;
END $$;

CREATE UNIQUE INDEX IF NOT EXISTS idx_shops_shop_code ON public.shops(shop_code);

-- 3. Backfill any existing shops missing shop_code
UPDATE public.shops 
SET shop_code = 'SHOP-' || LPAD(nextval('public.shop_code_seq')::TEXT, 6, '0')
WHERE shop_code IS NULL OR shop_code = '';

-- 4. Alter sales table: add paid_amount and due_amount, update payment_status constraint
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

-- Update constraint to support 'partial'
ALTER TABLE public.sales DROP CONSTRAINT IF EXISTS check_payment_status;
ALTER TABLE public.sales ADD CONSTRAINT check_payment_status CHECK (payment_status IN ('paid', 'partial', 'credit'));

-- Backfill existing sales paid_amount and due_amount
UPDATE public.sales
SET paid_amount = CASE WHEN payment_status = 'paid' THEN total_amount ELSE 0 END,
    due_amount = CASE WHEN payment_status = 'credit' THEN total_amount ELSE 0 END
WHERE paid_amount = 0 AND due_amount = 0 AND total_amount > 0;

-- 5. Create shop_payments table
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
    CONSTRAINT check_payment_type CHECK (payment_type IN ('sale_payment', 'due_collection'))
);

CREATE INDEX IF NOT EXISTS idx_shop_payments_shop_id ON public.shop_payments(shop_id);
CREATE INDEX IF NOT EXISTS idx_shop_payments_sale_id ON public.shop_payments(sale_id);
CREATE INDEX IF NOT EXISTS idx_shop_payments_salesman_id ON public.shop_payments(salesman_id);
CREATE INDEX IF NOT EXISTS idx_shop_payments_created_at ON public.shop_payments(created_at DESC);

-- Enable RLS on shop_payments
ALTER TABLE public.shop_payments ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Authenticated users can read shop payments" ON public.shop_payments;
CREATE POLICY "Authenticated users can read shop payments" ON public.shop_payments
  FOR SELECT USING (auth.uid() IS NOT NULL);

DROP POLICY IF EXISTS "Admins can manage shop payments" ON public.shop_payments;
CREATE POLICY "Admins can manage shop payments" ON public.shop_payments
  FOR ALL USING (public.is_admin());

-- 6. Atomic collect_shop_due RPC
CREATE OR REPLACE FUNCTION public.collect_shop_due(
    p_shop_id UUID,
    p_amount NUMERIC,
    p_notes TEXT DEFAULT NULL
) RETURNS NUMERIC AS $$
DECLARE
    v_user_id UUID;
    v_user_role TEXT;
    v_user_active BOOLEAN;
    v_shop RECORD;
    v_total_sales NUMERIC(10, 2);
    v_total_payments NUMERIC(10, 2);
    v_outstanding_due NUMERIC(10, 2);
    v_remaining_due NUMERIC(10, 2);
BEGIN
    -- 1. Identify caller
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

    -- 2. Lock shop row
    SELECT id, name, is_active INTO v_shop
    FROM public.shops
    WHERE id = p_shop_id
    FOR UPDATE;

    IF v_shop.id IS NULL OR NOT v_shop.is_active THEN
        RAISE EXCEPTION 'Shop does not exist or is inactive.';
    END IF;

    -- 3. Calculate current outstanding due: Unpaid sales minus due collections
    SELECT COALESCE(SUM(
        CASE 
            WHEN payment_status = 'paid' THEN 0
            WHEN payment_status = 'credit' THEN total_amount
            WHEN due_amount > 0 THEN due_amount
            ELSE (total_amount - paid_amount)
        END
    ), 0)
    INTO v_total_sales
    FROM public.sales
    WHERE shop_id = p_shop_id;

    SELECT COALESCE(SUM(amount), 0)
    INTO v_total_payments
    FROM public.shop_payments
    WHERE shop_id = p_shop_id AND payment_type = 'due_collection';

    v_outstanding_due := v_total_sales - v_total_payments;
    IF v_outstanding_due < 0 THEN
        v_outstanding_due := 0;
    END IF;

    -- 4. Validate payment amount
    IF p_amount IS NULL OR p_amount <= 0 THEN
        RAISE EXCEPTION 'Payment amount must be greater than zero.';
    END IF;

    IF p_amount > v_outstanding_due THEN
        RAISE EXCEPTION 'Payment amount (Rs. %) exceeds outstanding due (Rs. %).', p_amount, v_outstanding_due;
    END IF;

    -- 5. Insert into shop_payments
    INSERT INTO public.shop_payments (
        shop_id, sale_id, salesman_id, amount, payment_type, notes
    ) VALUES (
        p_shop_id, NULL, v_user_id, p_amount, 'due_collection',
        COALESCE(NULLIF(TRIM(p_notes), ''), 'Due collection payment')
    );

    v_remaining_due := v_outstanding_due - p_amount;
    RETURN v_remaining_due;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp;

-- 7. Update create_sale_transaction to support partial payments and shop_payments logging
CREATE OR REPLACE FUNCTION public.create_sale_transaction(
    p_shop_id UUID,
    p_payment_status TEXT,
    p_items JSONB,
    p_notes TEXT DEFAULT NULL,
    p_paid_amount NUMERIC DEFAULT NULL
) RETURNS UUID AS $$
DECLARE
    v_salesman_id UUID;
    v_salesman_active BOOLEAN;
    v_salesman_role TEXT;
    v_shop_exists BOOLEAN;
    v_sale_id UUID;
    v_total_amount NUMERIC(10, 2) := 0;
    v_paid_amount NUMERIC(10, 2) := 0;
    v_due_amount NUMERIC(10, 2) := 0;
    v_effective_status TEXT;
    v_item RECORD;
    v_product RECORD;
    v_batch RECORD;
    v_item_subtotal NUMERIC(10, 2);
    v_item_count INT;
    v_unique_count INT;
    v_needed_qty INT;
    v_deduct_qty INT;
    v_available_batch_stock INT;
    v_validated_items JSONB := '[]'::jsonb;
BEGIN
    -- 1. Identify and Validate Caller via auth.uid()
    v_salesman_id := auth.uid();
    IF v_salesman_id IS NULL THEN
        RAISE EXCEPTION 'Unauthorized: User is not authenticated.';
    END IF;

    SELECT role, is_active INTO v_salesman_role, v_salesman_active
    FROM public.profiles
    WHERE id = v_salesman_id;

    IF v_salesman_role IS NULL OR v_salesman_role <> 'salesman' OR NOT v_salesman_active THEN
        RAISE EXCEPTION 'Forbidden: Only active salesmen can record sales.';
    END IF;

    -- 2. Validate Payment Status
    IF p_payment_status NOT IN ('paid', 'partial', 'credit') THEN
        RAISE EXCEPTION 'Invalid payment status: %. Allowed values: paid, partial, credit.', p_payment_status;
    END IF;

    -- 3. Validate Shop
    SELECT EXISTS (
        SELECT 1 FROM public.shops WHERE id = p_shop_id AND is_active = TRUE
    ) INTO v_shop_exists;

    IF NOT v_shop_exists THEN
        RAISE EXCEPTION 'Shop does not exist or is inactive.';
    END IF;

    -- 4. Validate Items Payload & Reject Duplicate Products
    SELECT count(*), count(DISTINCT (x->>'product_id')::UUID)
    INTO v_item_count, v_unique_count
    FROM jsonb_array_elements(p_items) AS x;

    IF v_item_count = 0 THEN
        RAISE EXCEPTION 'Sale must contain at least one item.';
    END IF;

    IF v_item_count <> v_unique_count THEN
        RAISE EXCEPTION 'Duplicate product lines detected in the sale request. Please combine quantities.';
    END IF;

    -- 5. Lock Product Rows, Validate Total Batch Stock, Cache Prices
    FOR v_item IN 
        SELECT (x->>'product_id')::UUID AS product_id, (x->>'quantity')::INT AS quantity
        FROM jsonb_array_elements(p_items) AS x
        ORDER BY (x->>'product_id')::UUID
    LOOP
        IF v_item.quantity <= 0 THEN
            RAISE EXCEPTION 'Item quantity must be greater than 0.';
        END IF;

        -- Lock product row
        SELECT id, name, price, stock_quantity, is_active 
        INTO v_product
        FROM public.products
        WHERE id = v_item.product_id
        FOR UPDATE;

        IF v_product.id IS NULL THEN
            RAISE EXCEPTION 'Product with ID % does not exist.', v_item.product_id;
        END IF;

        IF NOT v_product.is_active THEN
            RAISE EXCEPTION 'Product "%" is currently deactivated.', v_product.name;
        END IF;

        -- Check total available quantity across all active batches
        SELECT COALESCE(SUM(current_quantity), 0)
        INTO v_available_batch_stock
        FROM public.product_batches
        WHERE product_id = v_item.product_id AND current_quantity > 0;

        IF v_available_batch_stock < v_item.quantity THEN
            RAISE EXCEPTION 'Insufficient batch stock for "%". Available: %, Requested: %.', 
                v_product.name, v_available_batch_stock, v_item.quantity;
        END IF;

        -- Calculate line subtotal and accumulate grand total
        v_item_subtotal := v_product.price * v_item.quantity;
        v_total_amount := v_total_amount + v_item_subtotal;

        -- Append validated snapshot
        v_validated_items := v_validated_items || jsonb_build_object(
            'product_id', v_product.id,
            'quantity', v_item.quantity,
            'unit_price', v_product.price,
            'subtotal', v_item_subtotal
        );
    END LOOP;

    -- 6. Calculate Paid Amount, Due Amount, and Payment Status
    IF p_paid_amount IS NOT NULL THEN
        IF p_paid_amount >= v_total_amount THEN
            v_paid_amount := v_total_amount;
            v_due_amount := 0;
            v_effective_status := 'paid';
        ELSIF p_paid_amount > 0 AND p_paid_amount < v_total_amount THEN
            v_paid_amount := p_paid_amount;
            v_due_amount := v_total_amount - p_paid_amount;
            v_effective_status := 'partial';
        ELSE
            v_paid_amount := 0;
            v_due_amount := v_total_amount;
            v_effective_status := 'credit';
        END IF;
    ELSE
        IF p_payment_status = 'paid' THEN
            v_paid_amount := v_total_amount;
            v_due_amount := 0;
            v_effective_status := 'paid';
        ELSIF p_payment_status = 'partial' THEN
            v_paid_amount := 0;
            v_due_amount := v_total_amount;
            v_effective_status := 'partial';
        ELSE
            v_paid_amount := 0;
            v_due_amount := v_total_amount;
            v_effective_status := 'credit';
        END IF;
    END IF;

    -- 7. Insert Master Sale Record
    INSERT INTO public.sales (salesman_id, shop_id, total_amount, paid_amount, due_amount, payment_status, notes)
    VALUES (v_salesman_id, p_shop_id, v_total_amount, v_paid_amount, v_due_amount, v_effective_status, p_notes)
    RETURNING id INTO v_sale_id;

    -- 8. If paid_amount > 0, log into shop_payments
    IF v_paid_amount > 0 THEN
        INSERT INTO public.shop_payments (
            shop_id, sale_id, salesman_id, amount, payment_type, notes
        ) VALUES (
            p_shop_id, v_sale_id, v_salesman_id, v_paid_amount, 'sale_payment',
            COALESCE(p_notes, 'Sale invoice payment')
        );
    END IF;

    -- 9. Perform FIFO Batch Allocation, Insert Sale Items, Deduct Batch Stock, and Log Stock Movements
    FOR v_item IN 
        SELECT 
            (x->>'product_id')::UUID AS product_id, 
            (x->>'quantity')::INT AS quantity,
            (x->>'unit_price')::NUMERIC(10, 2) AS unit_price
        FROM jsonb_array_elements(v_validated_items) AS x
    LOOP
        v_needed_qty := v_item.quantity;

        FOR v_batch IN
            SELECT id, batch_number, current_quantity
            FROM public.product_batches
            WHERE product_id = v_item.product_id AND current_quantity > 0
            ORDER BY received_at ASC, created_at ASC
            FOR UPDATE
        LOOP
            EXIT WHEN v_needed_qty <= 0;

            IF v_batch.current_quantity <= v_needed_qty THEN
                v_deduct_qty := v_batch.current_quantity;
            ELSE
                v_deduct_qty := v_needed_qty;
            END IF;

            -- Deduct batch stock
            UPDATE public.product_batches
            SET current_quantity = current_quantity - v_deduct_qty,
                updated_at = NOW()
            WHERE id = v_batch.id;

            -- Insert Line Item with Batch ID
            INSERT INTO public.sale_items (sale_id, product_id, batch_id, quantity, unit_price, subtotal)
            VALUES (
                v_sale_id,
                v_item.product_id,
                v_batch.id,
                v_deduct_qty,
                v_item.unit_price,
                v_item.unit_price * v_deduct_qty
            );

            -- Log Stock Audit Movement
            INSERT INTO public.stock_movements (product_id, batch_id, quantity_change, movement_type, reference_id, created_by)
            VALUES (v_item.product_id, v_batch.id, -v_deduct_qty, 'sale', v_sale_id, v_salesman_id);

            v_needed_qty := v_needed_qty - v_deduct_qty;
        END LOOP;

        IF v_needed_qty > 0 THEN
            RAISE EXCEPTION 'Fatal: Unable to allocate sufficient batch stock during FIFO deduction.';
        END IF;

        -- Sync products.stock_quantity cache
        UPDATE public.products
        SET stock_quantity = stock_quantity - v_item.quantity,
            updated_at = NOW()
        WHERE id = v_item.product_id;
    END LOOP;

    RETURN v_sale_id;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp;

-- Permissions
GRANT EXECUTE ON FUNCTION public.collect_shop_due(UUID, NUMERIC, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.create_sale_transaction(UUID, TEXT, JSONB, TEXT, NUMERIC) TO authenticated;
