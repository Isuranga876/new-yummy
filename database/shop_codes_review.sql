-- Proposed only. Apply as the table owner after reviewing existing triggers.
-- Takes an exclusive lock. Duplicate nonblank codes abort the transaction.
BEGIN;
SET LOCAL lock_timeout = '5s';
LOCK TABLE public.shops IN ACCESS EXCLUSIVE MODE;

CREATE SEQUENCE IF NOT EXISTS public.shop_code_seq AS bigint NO CYCLE;
ALTER TABLE public.shops ALTER COLUMN shop_code DROP DEFAULT;

DO $$
DECLARE
  start_at numeric;
BEGIN
  SELECT greatest(
    coalesce(max(substring(shop_code FROM '^SHOP-([0-9]+)$')::numeric), 0) + 1,
    (SELECT last_value::numeric + is_called::integer FROM public.shop_code_seq)
  ) INTO start_at FROM public.shops;
  EXECUTE format('ALTER SEQUENCE public.shop_code_seq RESTART WITH %s', start_at);
END $$;

-- Never truncate numbers beyond six digits.
WITH missing AS MATERIALIZED (
  SELECT id, nextval('public.shop_code_seq')::text AS n
  FROM public.shops
  WHERE shop_code IS NULL OR btrim(shop_code) = ''
  ORDER BY created_at NULLS LAST, id
)
UPDATE public.shops s
SET shop_code = 'SHOP-' || lpad(m.n, greatest(6,length(m.n)), '0')
FROM missing m WHERE s.id = m.id;

ALTER TABLE public.shops ALTER COLUMN shop_code SET NOT NULL;
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT FROM pg_index i JOIN pg_attribute a
      ON a.attrelid = i.indrelid AND a.attnum = i.indkey[0]
    WHERE i.indrelid = 'public.shops'::regclass AND a.attname = 'shop_code'
      AND i.indisunique AND i.indisvalid AND i.indnkeyatts = 1
      AND i.indpred IS NULL
  ) THEN
    CREATE UNIQUE INDEX shops_generated_code_unique ON public.shops(shop_code);
  END IF;
END $$;

CREATE OR REPLACE FUNCTION public.assign_directory_shop_code()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog AS $$
DECLARE n text;
BEGIN
  IF TG_OP = 'INSERT' THEN
    n := nextval('public.shop_code_seq')::text;
    NEW.shop_code := 'SHOP-' || lpad(n, greatest(6,length(n)), '0');
  ELSIF NEW.shop_code IS DISTINCT FROM OLD.shop_code THEN
    RAISE EXCEPTION 'Shop codes cannot be changed';
  END IF;
  RETURN NEW;
END $$;
REVOKE ALL ON FUNCTION public.assign_directory_shop_code() FROM PUBLIC;
DROP TRIGGER IF EXISTS assign_directory_shop_code ON public.shops;
CREATE TRIGGER assign_directory_shop_code
BEFORE INSERT OR UPDATE OF shop_code ON public.shops
FOR EACH ROW EXECUTE FUNCTION public.assign_directory_shop_code();
COMMIT;
