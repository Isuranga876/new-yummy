-- ============================================================================
-- MIGRATION: 20260825_central_stock_and_batches.sql
-- New Yummy: Numeric Normalized Batch Numbers, Per-Product Atomic Auto-Generation,
--            Unique Constraint per Product, and Traceability Hardening.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1. DATA VALIDATION & MIGRATION TO INTEGER BATCH NUMBERS
-- ----------------------------------------------------------------------------

DO $$
DECLARE
    r RECORD;
    v_new_batch_num INT;
BEGIN
    -- If batch_number is currently TEXT, safely normalize existing values to integers
    IF EXISTS (
        SELECT 1 
        FROM information_schema.columns 
        WHERE table_schema = 'public' 
          AND table_name = 'product_batches' 
          AND column_name = 'batch_number' 
          AND data_type IN ('text', 'character varying')
    ) THEN
        -- Step 1A: Clean non-numeric text and convert pure digits or numeric strings (e.g. '001', '01' -> 1)
        UPDATE public.product_batches
        SET batch_number = (
            CASE 
                WHEN batch_number ~ '^[0-9]+$' THEN (batch_number::INTEGER)::TEXT
                WHEN regexp_replace(batch_number, '[^0-9]', '', 'g') <> '' THEN (regexp_replace(batch_number, '[^0-9]', '', 'g')::INTEGER)::TEXT
                ELSE '1'
            END
        );

        -- Step 1B: Resolve any duplicate batch numbers per product before altering column type and adding unique constraint
        FOR r IN 
            SELECT id, product_id, ROW_NUMBER() OVER (PARTITION BY product_id ORDER BY created_at ASC, id ASC) AS seq_num
            FROM public.product_batches
        LOOP
            UPDATE public.product_batches
            SET batch_number = r.seq_num::TEXT
            WHERE id = r.id;
        END LOOP;

        -- Step 1C: Convert column type to INTEGER
        ALTER TABLE public.product_batches 
        ALTER COLUMN batch_number TYPE INTEGER USING batch_number::INTEGER;
    END IF;
END $$;

-- Ensure batch_number is NOT NULL and > 0
ALTER TABLE public.product_batches ALTER COLUMN batch_number SET NOT NULL;
ALTER TABLE public.product_batches DROP CONSTRAINT IF EXISTS check_positive_batch_number;
ALTER TABLE public.product_batches ADD CONSTRAINT check_positive_batch_number CHECK (batch_number > 0);

-- Ensure UNIQUE constraint on (product_id, batch_number)
ALTER TABLE public.product_batches DROP CONSTRAINT IF EXISTS unique_product_batch;
ALTER TABLE public.product_batches DROP CONSTRAINT IF EXISTS product_batches_product_id_batch_number_key;
ALTER TABLE public.product_batches ADD CONSTRAINT unique_product_batch UNIQUE (product_id, batch_number);

-- Indexes for performance
DROP INDEX IF EXISTS public.idx_batches_batch_number;
CREATE INDEX IF NOT EXISTS idx_batches_product_batch ON public.product_batches (product_id, batch_number);
CREATE INDEX IF NOT EXISTS idx_batches_batch_number ON public.product_batches (batch_number);

-- ----------------------------------------------------------------------------
-- 2. HELPER FUNCTION: get_next_batch_number(p_product_id UUID)
-- ----------------------------------------------------------------------------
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

-- ----------------------------------------------------------------------------
-- 3. ATOMIC FUNCTION: admin_add_stock_batch
-- Receives new stock and automatically generates next batch number per product.
-- ----------------------------------------------------------------------------
-- Drop older signatures if any exist
DROP FUNCTION IF EXISTS public.admin_add_stock_batch(UUID, TEXT, INTEGER, TEXT);
DROP FUNCTION IF EXISTS public.admin_add_stock_batch(UUID, INTEGER, TEXT);

CREATE OR REPLACE FUNCTION public.admin_add_stock_batch(
    p_product_id UUID,
    p_quantity INTEGER,
    p_notes TEXT DEFAULT NULL
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_admin_id UUID;
    v_admin_role TEXT;
    v_admin_active BOOLEAN;
    v_product RECORD;
    v_next_batch_number INTEGER;
    v_batch_id UUID;
BEGIN
    -- 1. Authenticate caller
    v_admin_id := auth.uid();
    IF v_admin_id IS NULL THEN
        RAISE EXCEPTION 'Unauthorized: User is not authenticated.';
    END IF;

    -- 2. Verify caller is active admin
    SELECT role, is_active INTO v_admin_role, v_admin_active
    FROM public.profiles
    WHERE id = v_admin_id;

    IF v_admin_role IS NULL OR v_admin_role <> 'admin' OR NOT v_admin_active THEN
        RAISE EXCEPTION 'Forbidden: Only active administrators can receive stock batches.';
    END IF;

    -- 3. Validate Quantity > 0
    IF p_quantity IS NULL OR p_quantity <= 0 THEN
        RAISE EXCEPTION 'Batch quantity must be a positive integer greater than 0.';
    END IF;

    -- 4. Verify Product Exists & Lock Product row to serialize concurrent batch creation
    SELECT id, name, pack_size, stock_quantity, is_active 
    INTO v_product
    FROM public.products
    WHERE id = p_product_id
    FOR UPDATE;

    IF v_product.id IS NULL THEN
        RAISE EXCEPTION 'Product with ID % does not exist.', p_product_id;
    END IF;

    IF NOT v_product.is_active THEN
        RAISE EXCEPTION 'Cannot add stock to deactivated product "% ( % )".', v_product.name, v_product.pack_size;
    END IF;

    -- 5. Calculate next batch number for THIS product
    SELECT COALESCE(MAX(batch_number), 0) + 1
    INTO v_next_batch_number
    FROM public.product_batches
    WHERE product_id = p_product_id;

    -- 6. Insert into product_batches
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

    -- 7. Update products.stock_quantity cache
    UPDATE public.products
    SET stock_quantity = stock_quantity + p_quantity,
        updated_at = NOW()
    WHERE id = p_product_id;

    -- 8. Insert stock_movements audit record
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
$$;

-- ----------------------------------------------------------------------------
-- 4. GRANT PERMISSIONS
-- ----------------------------------------------------------------------------
GRANT EXECUTE ON FUNCTION public.get_next_batch_number(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_add_stock_batch(UUID, INTEGER, TEXT) TO authenticated;
