-- ============================================================================
-- MIGRATION: 20260824_product_catalog_refinement.sql
-- New Yummy: Product Code Auto-Generation, Safe Product Deletion,
--            and Removal of Low Stock Threshold from Product Catalog.
-- ============================================================================

-- 1. Create Product Code Sequence for auto-generating P001, P002, etc.
CREATE SEQUENCE IF NOT EXISTS public.product_code_seq START WITH 1;

-- 2. Add product_code column to products if not exists
ALTER TABLE public.products 
ADD COLUMN IF NOT EXISTS product_code TEXT DEFAULT ('P' || LPAD(nextval('public.product_code_seq')::TEXT, 3, '0'));

-- Backfill existing products without product_code
UPDATE public.products 
SET product_code = 'P' || LPAD(nextval('public.product_code_seq')::TEXT, 3, '0')
WHERE product_code IS NULL;

-- Make product_code NOT NULL and UNIQUE
ALTER TABLE public.products ALTER COLUMN product_code SET NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS idx_products_product_code ON public.products (product_code);

-- 3. Remove low_stock_threshold column and its constraint from products if present
ALTER TABLE public.products DROP CONSTRAINT IF EXISTS check_positive_threshold;
ALTER TABLE public.products DROP COLUMN IF EXISTS low_stock_threshold;

-- 4. Secure Database Function: delete_product_safely(p_product_id UUID)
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

-- 5. Grants and Schema Cache Reload
GRANT EXECUTE ON FUNCTION public.delete_product_safely(UUID) TO authenticated;
NOTIFY pgrst, 'reload schema';
