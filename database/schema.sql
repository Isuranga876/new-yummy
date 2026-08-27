-- ============================================================================
-- NEW YUMMY - COMPLETE SUPABASE DATABASE SCHEMA
-- ============================================================================
-- Description: Full relational schema, constraints, indexes, RLS policies,
--              Batch-Based Central Inventory, and Atomic FIFO Business Functions.
-- Backend: Supabase (PostgreSQL 15+)
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1. EXTENSIONS
-- ----------------------------------------------------------------------------
CREATE EXTENSION IF NOT EXISTS "pgcrypto";
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

-- ----------------------------------------------------------------------------
-- 2. TABLES & CONSTRAINTS
-- ----------------------------------------------------------------------------

-- 1. Profiles Table (1:1 with auth.users)
CREATE TABLE IF NOT EXISTS public.profiles (
    id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
    full_name TEXT NOT NULL,
    phone TEXT,
    role TEXT NOT NULL DEFAULT 'salesman',
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT check_user_role CHECK (role IN ('admin', 'salesman'))
);

-- Sequences
CREATE SEQUENCE IF NOT EXISTS public.product_code_seq START WITH 1;
CREATE SEQUENCE IF NOT EXISTS public.shop_code_seq START WITH 1;

-- 2. Products Table (Product Catalog Definition)
CREATE TABLE IF NOT EXISTS public.products (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    product_code TEXT NOT NULL DEFAULT ('P' || LPAD(nextval('public.product_code_seq')::TEXT, 3, '0')),
    name TEXT NOT NULL,
    pack_size TEXT NOT NULL,
    price NUMERIC(10, 2) NOT NULL,
    stock_quantity INTEGER NOT NULL DEFAULT 0, -- Maintained as cached aggregate of active batches
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT check_positive_price CHECK (price >= 0),
    CONSTRAINT check_non_negative_stock CHECK (stock_quantity >= 0)
);

CREATE TABLE IF NOT EXISTS public.product_batches (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    product_id UUID NOT NULL REFERENCES public.products(id) ON DELETE RESTRICT,
    batch_number INTEGER NOT NULL,
    initial_quantity INTEGER NOT NULL,
    current_quantity INTEGER NOT NULL DEFAULT 0,
    received_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    notes TEXT,
    created_by UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT check_initial_quantity CHECK (initial_quantity > 0),
    CONSTRAINT check_current_quantity CHECK (current_quantity >= 0),
    CONSTRAINT check_positive_batch_number CHECK (batch_number > 0),
    CONSTRAINT unique_product_batch UNIQUE (product_id, batch_number)
);

-- 4. Shops Table
CREATE TABLE IF NOT EXISTS public.shops (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    shop_code TEXT NOT NULL DEFAULT ('SHOP-' || LPAD(nextval('public.shop_code_seq')::TEXT, 6, '0')),
    name TEXT NOT NULL,
    owner_name TEXT NOT NULL,
    phone TEXT NOT NULL,
    province TEXT NOT NULL,
    district TEXT NOT NULL,
    city TEXT NOT NULL,
    address TEXT NOT NULL,
    created_by UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 5. Sales Table (Master Invoice Header)
CREATE TABLE IF NOT EXISTS public.sales (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    salesman_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE RESTRICT,
    shop_id UUID NOT NULL REFERENCES public.shops(id) ON DELETE RESTRICT,
    total_amount NUMERIC(10, 2) NOT NULL,
    paid_amount NUMERIC(10, 2) NOT NULL DEFAULT 0,
    due_amount NUMERIC(10, 2) NOT NULL DEFAULT 0,
    payment_status TEXT NOT NULL DEFAULT 'paid',
    notes TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT check_payment_status CHECK (payment_status IN ('paid', 'partial', 'credit')),
    CONSTRAINT check_positive_total CHECK (total_amount >= 0)
);

-- 6. Sale Items Table (Line Items with Batch & Price Snapshot)
CREATE TABLE IF NOT EXISTS public.sale_items (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    sale_id UUID NOT NULL REFERENCES public.sales(id) ON DELETE CASCADE,
    product_id UUID NOT NULL REFERENCES public.products(id) ON DELETE RESTRICT,
    batch_id UUID REFERENCES public.product_batches(id) ON DELETE RESTRICT,
    quantity INTEGER NOT NULL,
    unit_price NUMERIC(10, 2) NOT NULL,
    subtotal NUMERIC(10, 2) NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT check_positive_quantity CHECK (quantity > 0),
    CONSTRAINT check_positive_unit_price CHECK (unit_price >= 0),
    CONSTRAINT check_positive_subtotal CHECK (subtotal >= 0)
);

-- 7. Shop Payments Table (Initial Sale Payments & Subsequent Due Collections)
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

-- 8. Stock Movements Table (Immutable Audit Log)
CREATE TABLE IF NOT EXISTS public.stock_movements (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    product_id UUID NOT NULL REFERENCES public.products(id) ON DELETE RESTRICT,
    batch_id UUID REFERENCES public.product_batches(id) ON DELETE SET NULL,
    quantity_change INTEGER NOT NULL,
    movement_type TEXT NOT NULL,
    reference_id UUID,
    notes TEXT,
    created_by UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT check_movement_type CHECK (movement_type IN ('restock', 'sale', 'adjustment')),
    CONSTRAINT check_non_zero_change CHECK (quantity_change <> 0)
);

-- ----------------------------------------------------------------------------
-- 3. INDEXES
-- ----------------------------------------------------------------------------

-- Profiles
CREATE INDEX IF NOT EXISTS idx_profiles_role ON public.profiles(role);
CREATE INDEX IF NOT EXISTS idx_profiles_is_active ON public.profiles(is_active);

-- Products
CREATE UNIQUE INDEX IF NOT EXISTS idx_products_product_code ON public.products (product_code);
CREATE UNIQUE INDEX IF NOT EXISTS idx_products_unique_name_pack ON public.products (LOWER(TRIM(name)), LOWER(TRIM(pack_size)));
CREATE INDEX IF NOT EXISTS idx_products_is_active ON public.products(is_active);
CREATE INDEX IF NOT EXISTS idx_products_stock ON public.products(stock_quantity);

-- Product Batches
CREATE INDEX IF NOT EXISTS idx_batches_product_id ON public.product_batches(product_id);
CREATE INDEX IF NOT EXISTS idx_batches_batch_number ON public.product_batches(batch_number);
CREATE INDEX IF NOT EXISTS idx_batches_current_quantity ON public.product_batches(current_quantity);

-- Shops
CREATE UNIQUE INDEX IF NOT EXISTS idx_shops_shop_code ON public.shops(shop_code);
CREATE INDEX IF NOT EXISTS idx_shops_name ON public.shops(name);
CREATE INDEX IF NOT EXISTS idx_shops_phone ON public.shops(phone);
CREATE INDEX IF NOT EXISTS idx_shops_province_district ON public.shops(province, district);
CREATE INDEX IF NOT EXISTS idx_shops_is_active ON public.shops(is_active);

-- Sales
CREATE INDEX IF NOT EXISTS idx_sales_created_at ON public.sales(created_at DESC);
CREATE INDEX IF NOT EXISTS idx_sales_salesman ON public.sales(salesman_id);
CREATE INDEX IF NOT EXISTS idx_sales_shop ON public.sales(shop_id);
CREATE INDEX IF NOT EXISTS idx_sales_payment_status ON public.sales(payment_status);

-- Sale Items
CREATE INDEX IF NOT EXISTS idx_sale_items_sale_id ON public.sale_items(sale_id);
CREATE INDEX IF NOT EXISTS idx_sale_items_product_id ON public.sale_items(product_id);
CREATE INDEX IF NOT EXISTS idx_sale_items_batch ON public.sale_items(batch_id);

-- Shop Payments
CREATE INDEX IF NOT EXISTS idx_shop_payments_shop_id ON public.shop_payments(shop_id);
CREATE INDEX IF NOT EXISTS idx_shop_payments_sale_id ON public.shop_payments(sale_id);
CREATE INDEX IF NOT EXISTS idx_shop_payments_salesman_id ON public.shop_payments(salesman_id);
CREATE INDEX IF NOT EXISTS idx_shop_payments_created_at ON public.shop_payments(created_at DESC);

-- Stock Movements
CREATE INDEX IF NOT EXISTS idx_stock_movements_product ON public.stock_movements(product_id);
CREATE INDEX IF NOT EXISTS idx_stock_movements_batch ON public.stock_movements(batch_id);
CREATE INDEX IF NOT EXISTS idx_stock_movements_created_at ON public.stock_movements(created_at DESC);
CREATE INDEX IF NOT EXISTS idx_stock_movements_ref ON public.stock_movements(reference_id);

-- ----------------------------------------------------------------------------
-- 4. HELPER FUNCTIONS
-- ----------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.is_admin()
RETURNS BOOLEAN AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.profiles 
    WHERE id = auth.uid() AND role = 'admin' AND is_active = TRUE
  );
$$ LANGUAGE sql SECURITY DEFINER
SET search_path = public, pg_temp;

-- ----------------------------------------------------------------------------
-- 5. AUTHENTICATION & PROFILE CREATION TRIGGER
-- ----------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS TRIGGER AS $$
BEGIN
  INSERT INTO public.profiles (id, full_name, phone, role, is_active)
  VALUES (
    NEW.id,
    COALESCE(NEW.raw_user_meta_data->>'full_name', 'New User'),
    NEW.raw_user_meta_data->>'phone',
    'salesman',
    TRUE
  )
  ON CONFLICT (id) DO NOTHING;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();

-- ----------------------------------------------------------------------------
-- 6. SECURE BUSINESS LOGIC FUNCTIONS
-- ----------------------------------------------------------------------------

-- ============================================================================
-- A. HELPER: GET NEXT BATCH NUMBER FOR A PRODUCT
-- ============================================================================
CREATE OR REPLACE FUNCTION public.get_next_batch_number(
    p_product_id UUID
)
RETURNS INTEGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_next_num INTEGER;
BEGIN
    SELECT COALESCE(MAX(batch_number), 0) + 1
    INTO v_next_num
    FROM public.product_batches
    WHERE product_id = p_product_id;

    RETURN v_next_num;
END;
$$;

-- ============================================================================
-- B. ADMIN ADD STOCK BATCH (Receive Factory Batch with Auto-Numbered Batch)
-- ============================================================================
CREATE OR REPLACE FUNCTION public.admin_add_stock_batch(
    p_product_id UUID,
    p_quantity INTEGER,
    p_notes TEXT DEFAULT NULL
) RETURNS UUID AS $$
DECLARE
    v_admin_id UUID;
    v_admin_role TEXT;
    v_admin_active BOOLEAN;
    v_product RECORD;
    v_batch_id UUID;
    v_next_batch_number INTEGER;
BEGIN
    -- 1. Validate Caller is active admin
    v_admin_id := auth.uid();
    IF v_admin_id IS NULL THEN
        RAISE EXCEPTION 'Unauthorized: User is not authenticated.';
    END IF;

    SELECT role, is_active INTO v_admin_role, v_admin_active
    FROM public.profiles
    WHERE id = v_admin_id;

    IF v_admin_role IS NULL OR v_admin_role <> 'admin' OR NOT v_admin_active THEN
        RAISE EXCEPTION 'Forbidden: Only active administrators can receive stock batches.';
    END IF;

    -- 2. Validate Parameters
    IF p_quantity IS NULL OR p_quantity <= 0 THEN
        RAISE EXCEPTION 'Batch quantity must be a positive integer greater than 0.';
    END IF;

    -- 3. Verify Product Exists & Lock
    SELECT id, name, pack_size, stock_quantity, is_active INTO v_product
    FROM public.products
    WHERE id = p_product_id
    FOR UPDATE;

    IF v_product.id IS NULL THEN
        RAISE EXCEPTION 'Product with ID % does not exist.', p_product_id;
    END IF;

    IF NOT v_product.is_active THEN
        RAISE EXCEPTION 'Cannot add stock to deactivated product "% ( % )".', v_product.name, v_product.pack_size;
    END IF;

    -- 4. Calculate next batch number for THIS product
    SELECT COALESCE(MAX(batch_number), 0) + 1
    INTO v_next_batch_number
    FROM public.product_batches
    WHERE product_id = p_product_id;

    -- 5. Insert into product_batches
    INSERT INTO public.product_batches (
        product_id,
        batch_number,
        initial_quantity,
        current_quantity,
        notes,
        created_by,
        received_at
    ) VALUES (
        p_product_id,
        v_next_batch_number,
        p_quantity,
        p_quantity,
        NULLIF(TRIM(p_notes), ''),
        v_admin_id,
        NOW()
    ) RETURNING id INTO v_batch_id;

    -- 6. Update products.stock_quantity cache
    UPDATE public.products
    SET stock_quantity = stock_quantity + p_quantity,
        updated_at = NOW()
    WHERE id = p_product_id;

    -- 7. Insert stock_movements audit record
    INSERT INTO public.stock_movements (
        product_id,
        batch_id,
        quantity_change,
        movement_type,
        reference_id,
        notes,
        created_by
    ) VALUES (
        p_product_id,
        v_batch_id,
        p_quantity,
        'restock',
        v_batch_id,
        COALESCE(NULLIF(TRIM(p_notes), ''), 'Factory stock received (Batch #' || v_next_batch_number || ')'),
        v_admin_id
    );

    RETURN v_batch_id;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp;

-- Overload: 4-parameter version accepting explicit batch number (backwards compatibility)
CREATE OR REPLACE FUNCTION public.admin_add_stock_batch(
    p_product_id UUID,
    p_batch_number TEXT,
    p_quantity INTEGER,
    p_notes TEXT DEFAULT NULL
) RETURNS UUID AS $$
DECLARE
    v_batch_num_int INTEGER;
BEGIN
    -- If string batch number is numeric, parse it; otherwise generate auto batch number
    v_batch_num_int := (regexp_replace(COALESCE(p_batch_number, ''), '[^0-9]', '', 'g'))::INTEGER;
    IF v_batch_num_int IS NULL OR v_batch_num_int <= 0 THEN
        SELECT COALESCE(MAX(batch_number), 0) + 1
        INTO v_batch_num_int
        FROM public.product_batches
        WHERE product_id = p_product_id;
    END IF;

    -- Call core 3-parameter function
    RETURN public.admin_add_stock_batch(p_product_id, p_quantity, p_notes);
END;
$$ LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp;

-- ============================================================================
-- C. CREATE SALE TRANSACTION (Atomic Order, Partial Payment & FIFO Batch Allocation)
-- ============================================================================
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

        -- Iterate over product batches in FIFO order (oldest received first), locking each batch row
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

            -- Insert Line Item with Batch ID for 100% Traceability / Recalls
            INSERT INTO public.sale_items (sale_id, product_id, batch_id, quantity, unit_price, subtotal)
            VALUES (
                v_sale_id,
                v_item.product_id,
                v_batch.id,
                v_deduct_qty,
                v_item.unit_price,
                v_item.unit_price * v_deduct_qty
            );

            -- Log Stock Audit Movement linked to this batch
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

-- ============================================================================
-- D. FUNCTION: shop_current_outstanding(shop_id) & COLLECT SHOP DUE RPC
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

    -- 2. Lock shop row (FOR UPDATE) to serialize concurrent collections
    SELECT id, name, is_active INTO v_shop
    FROM public.shops
    WHERE id = p_shop_id
    FOR UPDATE;

    IF v_shop.id IS NULL OR NOT v_shop.is_active THEN
        RAISE EXCEPTION 'Shop does not exist or is inactive.';
    END IF;

    -- 3. Calculate current outstanding due balance
    v_total_due := public.shop_current_outstanding(p_shop_id);

    -- 4. Validate payment amount
    IF p_amount IS NULL OR p_amount <= 0 THEN
        RAISE EXCEPTION 'Payment amount must be greater than zero.';
    END IF;

    IF p_amount > v_total_due THEN
        RAISE EXCEPTION 'Payment cannot exceed current outstanding (Current Due: Rs. %, Attempted: Rs. %).', v_total_due, p_amount;
    END IF;

    -- 5. Allocate Payment across unpaid sales using FIFO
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

        -- Update this sale record
        UPDATE public.sales
        SET paid_amount = paid_amount + v_alloc_amount,
            due_amount = GREATEST(0, v_effective_due - v_alloc_amount),
            payment_status = CASE WHEN (v_effective_due - v_alloc_amount) <= 0 THEN 'paid' ELSE 'partial' END
        WHERE id = v_sale.id;

        -- Log into shop_payments with link to sale and collecting salesman
        INSERT INTO public.shop_payments (
            shop_id, sale_id, salesman_id, amount, payment_type, notes
        ) VALUES (
            p_shop_id, v_sale.id, v_user_id, v_alloc_amount, 'due_collection',
            COALESCE(NULLIF(TRIM(p_notes), ''), 'Due collection payment')
        );

        v_remaining_to_allocate := v_remaining_to_allocate - v_alloc_amount;
    END LOOP;

    -- Residual logging if unlinked
    IF v_remaining_to_allocate > 0 THEN
        INSERT INTO public.shop_payments (
            shop_id, sale_id, salesman_id, amount, payment_type, notes
        ) VALUES (
            p_shop_id, NULL, v_user_id, v_remaining_to_allocate, 'due_collection',
            COALESCE(NULLIF(TRIM(p_notes), ''), 'Due collection payment')
        );
    END IF;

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

-- ============================================================================
-- E. BATCH RECALL & TRACEABILITY DISTRIBUTION FUNCTION
-- ============================================================================
CREATE OR REPLACE FUNCTION public.get_batch_distribution(p_batch_id UUID)
RETURNS TABLE (
    shop_id UUID,
    shop_name TEXT,
    owner_name TEXT,
    phone TEXT,
    city TEXT,
    address TEXT,
    quantity_supplied INTEGER,
    unit_price NUMERIC(10,2),
    subtotal NUMERIC(10,2),
    sale_id UUID,
    sale_date TIMESTAMPTZ,
    payment_status TEXT,
    salesman_name TEXT
) AS $$
BEGIN
    RETURN QUERY
    SELECT 
        sh.id AS shop_id,
        sh.name AS shop_name,
        sh.owner_name,
        sh.phone,
        sh.city,
        sh.address,
        si.quantity AS quantity_supplied,
        si.unit_price,
        si.subtotal,
        s.id AS sale_id,
        s.created_at AS sale_date,
        s.payment_status,
        p.full_name AS salesman_name
    FROM public.sale_items si
    JOIN public.sales s ON si.sale_id = s.id
    JOIN public.shops sh ON s.shop_id = sh.id
    JOIN public.profiles p ON s.salesman_id = p.id
    WHERE si.batch_id = p_batch_id
    ORDER BY s.created_at DESC;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp;

-- ----------------------------------------------------------------------------
-- 7. ROW LEVEL SECURITY (RLS)
-- ----------------------------------------------------------------------------

ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.products ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.product_batches ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.shops ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.sales ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.sale_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.shop_payments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.stock_movements ENABLE ROW LEVEL SECURITY;

-- 1. Profiles Policies
DROP POLICY IF EXISTS "Users can read profiles" ON public.profiles;
CREATE POLICY "Users can read profiles" ON public.profiles
  FOR SELECT USING (auth.uid() IS NOT NULL);

DROP POLICY IF EXISTS "Admins can manage profiles" ON public.profiles;
CREATE POLICY "Admins can manage profiles" ON public.profiles
  FOR ALL USING (public.is_admin());

-- 2. Products Policies
DROP POLICY IF EXISTS "Users can read products based on role" ON public.products;
CREATE POLICY "Users can read products based on role" ON public.products
  FOR SELECT USING (
    (auth.uid() IS NOT NULL AND is_active = TRUE) 
    OR public.is_admin()
  );

DROP POLICY IF EXISTS "Admins can manage products" ON public.products;
CREATE POLICY "Admins can manage products" ON public.products
  FOR ALL USING (public.is_admin());

-- 3. Product Batches Policies
DROP POLICY IF EXISTS "Authenticated users can read product batches" ON public.product_batches;
CREATE POLICY "Authenticated users can read product batches" ON public.product_batches
  FOR SELECT USING (auth.uid() IS NOT NULL);

DROP POLICY IF EXISTS "Admins can manage product batches" ON public.product_batches;
CREATE POLICY "Admins can manage product batches" ON public.product_batches
  FOR ALL USING (public.is_admin());

-- 4. Shops Policies
DROP POLICY IF EXISTS "Authenticated users can read active shops" ON public.shops;
CREATE POLICY "Authenticated users can read active shops" ON public.shops
  FOR SELECT USING (auth.uid() IS NOT NULL AND is_active = TRUE OR public.is_admin());

DROP POLICY IF EXISTS "Authenticated users can create shops" ON public.shops;
CREATE POLICY "Authenticated users can create shops" ON public.shops
  FOR INSERT WITH CHECK (auth.uid() IS NOT NULL);

DROP POLICY IF EXISTS "Admins can manage shops" ON public.shops;
CREATE POLICY "Admins can manage shops" ON public.shops
  FOR ALL USING (public.is_admin());

-- 5. Sales Policies
DROP POLICY IF EXISTS "Salesmen can read own sales or Admin all" ON public.sales;
CREATE POLICY "Salesmen can read own sales or Admin all" ON public.sales
  FOR SELECT USING (salesman_id = auth.uid() OR public.is_admin());

-- 6. Sale Items Policies
DROP POLICY IF EXISTS "Users can read items of readable sales" ON public.sale_items;
CREATE POLICY "Users can read items of readable sales" ON public.sale_items
  FOR SELECT USING (
    EXISTS (
      SELECT 1 FROM public.sales 
      WHERE sales.id = sale_items.sale_id 
        AND (sales.salesman_id = auth.uid() OR public.is_admin())
    )
  );

-- 7. Shop Payments Policies
DROP POLICY IF EXISTS "Authenticated users can read shop payments" ON public.shop_payments;
CREATE POLICY "Authenticated users can read shop payments" ON public.shop_payments
  FOR SELECT USING (auth.uid() IS NOT NULL);

DROP POLICY IF EXISTS "Admins can manage shop payments" ON public.shop_payments;
CREATE POLICY "Admins can manage shop payments" ON public.shop_payments
  FOR ALL USING (public.is_admin());

-- 8. Stock Movements Policies
DROP POLICY IF EXISTS "Admins can read all stock movements" ON public.stock_movements;
CREATE POLICY "Admins can read all stock movements" ON public.stock_movements
  FOR SELECT USING (public.is_admin());

-- ============================================================================
-- F. SAFE PRODUCT DELETION FUNCTION
-- ============================================================================
CREATE OR REPLACE FUNCTION public.delete_product_safely(
    p_product_id UUID
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_admin_id UUID;
    v_has_sales BOOLEAN;
    v_has_stock_movements BOOLEAN;
    v_has_batches BOOLEAN;
BEGIN
    -- Verify authenticated user
    v_admin_id := auth.uid();
    IF v_admin_id IS NULL THEN
        RAISE EXCEPTION USING
            ERRCODE = '42501',
            MESSAGE = 'Unauthorized';
    END IF;

    -- Verify active admin
    IF NOT EXISTS (
        SELECT 1
        FROM public.profiles
        WHERE id = v_admin_id
          AND role = 'admin'
          AND is_active = TRUE
    ) THEN
        RAISE EXCEPTION USING
            ERRCODE = '42501',
            MESSAGE = 'Forbidden: Admin access required';
    END IF;

    -- Verify product exists
    IF NOT EXISTS (
        SELECT 1
        FROM public.products
        WHERE id = p_product_id
    ) THEN
        RAISE EXCEPTION USING
            ERRCODE = 'P0002',
            MESSAGE = 'Product not found';
    END IF;

    -- Check sale history
    SELECT EXISTS (
        SELECT 1
        FROM public.sale_items
        WHERE product_id = p_product_id
    )
    INTO v_has_sales;

    IF v_has_sales THEN
        RAISE EXCEPTION USING
            ERRCODE = 'P0001',
            MESSAGE = 'PRODUCT_HAS_HISTORY';
    END IF;

    -- Check stock movement history
    SELECT EXISTS (
        SELECT 1
        FROM public.stock_movements
        WHERE product_id = p_product_id
    )
    INTO v_has_stock_movements;

    IF v_has_stock_movements THEN
        RAISE EXCEPTION USING
            ERRCODE = 'P0001',
            MESSAGE = 'PRODUCT_HAS_HISTORY';
    END IF;

    -- Check product batches if table exists
    IF EXISTS (
        SELECT 1 FROM information_schema.tables 
        WHERE table_schema = 'public' AND table_name = 'product_batches'
    ) THEN
        EXECUTE 'SELECT EXISTS (SELECT 1 FROM public.product_batches WHERE product_id = $1)'
        INTO v_has_batches
        USING p_product_id;

        IF v_has_batches THEN
            RAISE EXCEPTION USING
                ERRCODE = 'P0001',
                MESSAGE = 'PRODUCT_HAS_HISTORY';
        END IF;
    END IF;

    -- Permanently delete only if there is no historical dependency
    DELETE FROM public.products
    WHERE id = p_product_id;

END;
$$;

-- ----------------------------------------------------------------------------
GRANT EXECUTE ON FUNCTION public.is_admin() TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_next_batch_number(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_add_stock_batch(UUID, INTEGER, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_add_stock_batch(UUID, TEXT, INTEGER, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.create_sale_transaction(UUID, TEXT, JSONB, TEXT, NUMERIC) TO authenticated;
GRANT EXECUTE ON FUNCTION public.collect_shop_due(UUID, NUMERIC, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.collect_shop_outstanding(UUID, NUMERIC, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.shop_current_outstanding(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_batch_distribution(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.delete_product_safely(UUID) TO authenticated;
