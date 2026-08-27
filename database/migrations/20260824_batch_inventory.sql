-- ============================================================================
-- MIGRATION: 20260824_batch_inventory.sql
-- New Yummy: Batch-Based Central Inventory & Product Catalog Separation
-- ============================================================================

-- 1. Product Catalog Uniqueness (Case-insensitive unique constraint on name + pack_size)
CREATE UNIQUE INDEX IF NOT EXISTS idx_products_unique_name_pack 
ON public.products (LOWER(TRIM(name)), LOWER(TRIM(pack_size)));

-- 2. Create product_batches table
CREATE TABLE IF NOT EXISTS public.product_batches (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    product_id UUID NOT NULL REFERENCES public.products(id) ON DELETE RESTRICT,
    batch_number TEXT NOT NULL,
    initial_quantity INTEGER NOT NULL,
    current_quantity INTEGER NOT NULL DEFAULT 0,
    received_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    notes TEXT,
    created_by UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT check_initial_quantity CHECK (initial_quantity > 0),
    CONSTRAINT check_current_quantity CHECK (current_quantity >= 0),
    CONSTRAINT unique_product_batch UNIQUE (product_id, batch_number)
);

-- 3. Extend stock_movements and sale_items with batch_id
ALTER TABLE public.stock_movements 
ADD COLUMN IF NOT EXISTS batch_id UUID REFERENCES public.product_batches(id) ON DELETE SET NULL;

ALTER TABLE public.sale_items 
ADD COLUMN IF NOT EXISTS batch_id UUID REFERENCES public.product_batches(id) ON DELETE SET NULL;

-- 4. Indexes for batch lookups and traceability
CREATE INDEX IF NOT EXISTS idx_batches_product_id ON public.product_batches(product_id);
CREATE INDEX IF NOT EXISTS idx_batches_batch_number ON public.product_batches(batch_number);
CREATE INDEX IF NOT EXISTS idx_batches_current_quantity ON public.product_batches(current_quantity);
CREATE INDEX IF NOT EXISTS idx_stock_movements_batch ON public.stock_movements(batch_id);
CREATE INDEX IF NOT EXISTS idx_sale_items_batch ON public.sale_items(batch_id);

-- 5. Enable RLS on product_batches
ALTER TABLE public.product_batches ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Authenticated users can read product batches" ON public.product_batches;
CREATE POLICY "Authenticated users can read product batches" ON public.product_batches
  FOR SELECT USING (auth.uid() IS NOT NULL);

DROP POLICY IF EXISTS "Admins can manage product batches" ON public.product_batches;
CREATE POLICY "Admins can manage product batches" ON public.product_batches
  FOR ALL USING (public.is_admin());

-- 6. Function: admin_add_stock_batch
CREATE OR REPLACE FUNCTION public.admin_add_stock_batch(
    p_product_id UUID,
    p_batch_number TEXT,
    p_quantity INTEGER,
    p_notes TEXT DEFAULT NULL
) RETURNS UUID AS $$
DECLARE
    v_admin_id UUID;
    v_admin_role TEXT;
    v_admin_active BOOLEAN;
    v_product RECORD;
    v_batch_id UUID;
    v_cleaned_batch_number TEXT;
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
    v_cleaned_batch_number := UPPER(TRIM(p_batch_number));
    IF v_cleaned_batch_number IS NULL OR v_cleaned_batch_number = '' THEN
        RAISE EXCEPTION 'Batch number cannot be empty.';
    END IF;

    IF p_quantity <= 0 THEN
        RAISE EXCEPTION 'Batch quantity must be greater than 0.';
    END IF;

    -- 3. Verify Product Exists & Lock
    SELECT id, name, stock_quantity, is_active INTO v_product
    FROM public.products
    WHERE id = p_product_id
    FOR UPDATE;

    IF v_product.id IS NULL THEN
        RAISE EXCEPTION 'Product with ID % does not exist.', p_product_id;
    END IF;

    IF NOT v_product.is_active THEN
        RAISE EXCEPTION 'Cannot add stock to deactivated product "%".', v_product.name;
    END IF;

    -- 4. Check for duplicate product + batch_number
    IF EXISTS (
        SELECT 1 FROM public.product_batches 
        WHERE product_id = p_product_id AND batch_number = v_cleaned_batch_number
    ) THEN
        RAISE EXCEPTION 'Batch "%" already exists for product "%". Batch numbers must be unique per product.',
            v_cleaned_batch_number, v_product.name;
    END IF;

    -- 5. Insert into product_batches
    INSERT INTO public.product_batches (
        product_id, batch_number, initial_quantity, current_quantity, notes, created_by
    ) VALUES (
        p_product_id, v_cleaned_batch_number, p_quantity, p_quantity, p_notes, v_admin_id
    ) RETURNING id INTO v_batch_id;

    -- 6. Update products.stock_quantity cache
    UPDATE public.products
    SET stock_quantity = stock_quantity + p_quantity,
        updated_at = NOW()
    WHERE id = p_product_id;

    -- 7. Insert stock_movements audit record
    INSERT INTO public.stock_movements (
        product_id, batch_id, quantity_change, movement_type, reference_id, notes, created_by
    ) VALUES (
        p_product_id, v_batch_id, p_quantity, 'restock', v_batch_id, p_notes, v_admin_id
    );

    RETURN v_batch_id;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, pg_temp;

-- 7. Updated create_sale_transaction with FIFO Batch Allocation
CREATE OR REPLACE FUNCTION public.create_sale_transaction(
    p_shop_id UUID,
    p_payment_status TEXT,
    p_items JSONB,
    p_notes TEXT DEFAULT NULL
) RETURNS UUID AS $$
DECLARE
    v_salesman_id UUID;
    v_salesman_active BOOLEAN;
    v_salesman_role TEXT;
    v_shop_exists BOOLEAN;
    v_sale_id UUID;
    v_total_amount NUMERIC(10, 2) := 0;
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
    IF p_payment_status NOT IN ('paid', 'credit') THEN
        RAISE EXCEPTION 'Invalid payment status: %. Allowed values: paid, credit.', p_payment_status;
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

    -- 5. Lock Product Rows (ordered by UUID to prevent deadlocks), Validate Total Batch Stock, Cache Prices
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

    -- 6. Insert Master Sale Record
    INSERT INTO public.sales (salesman_id, shop_id, total_amount, payment_status, notes)
    VALUES (v_salesman_id, p_shop_id, v_total_amount, p_payment_status, p_notes)
    RETURNING id INTO v_sale_id;

    -- 7. Perform FIFO Batch Allocation, Insert Sale Items, Deduct Batch Stock, and Log Stock Movements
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

-- 8. Function: get_batch_distribution (Batch Traceability & Recalls)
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

-- 9. Grants
GRANT EXECUTE ON FUNCTION public.admin_add_stock_batch(UUID, TEXT, INTEGER, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_batch_distribution(UUID) TO authenticated;
