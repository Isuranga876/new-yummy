-- REVIEW ONLY. Coordinate cutover: legacy collection calls are disabled at commit.
-- Deploy with the revised Flutter client, which requires collect_shop_due_once.
-- Run as postgres. RESTRICT makes dependent objects abort the transaction safely.
-- Recreate both signatures as one required five-argument RPC (no default resolution).
begin;
do $preflight$
begin
  if current_user <> 'postgres' then raise exception 'Run as postgres'; end if;
end;
$preflight$;
drop function if exists public.create_sale_transaction(uuid,text,jsonb,text) restrict;
drop function public.create_sale_transaction(uuid,text,jsonb,text,numeric) restrict;
CREATE FUNCTION public.create_sale_transaction(
    p_shop_id UUID,
    p_payment_status TEXT,
    p_items JSONB,
    p_notes TEXT,
    p_paid_amount NUMERIC
) RETURNS UUID AS $$
DECLARE
    v_salesman_id UUID;
    v_salesman_active BOOLEAN;
    v_salesman_role TEXT;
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
    WHERE id = v_salesman_id FOR SHARE;

    IF v_salesman_role IS NULL OR v_salesman_role <> 'salesman' OR v_salesman_active IS NOT TRUE THEN
        RAISE EXCEPTION 'Forbidden: Only active salesmen can record sales.';
    END IF;

    -- 2. Validate Payment Status
    IF p_payment_status IS NULL OR p_payment_status NOT IN ('paid', 'partial', 'credit') THEN
        RAISE EXCEPTION 'Invalid payment status: %. Allowed values: paid, partial, credit.', p_payment_status;
    END IF;

    -- Same lock order as collection: profile, shop, then inventory or invoices.
    PERFORM 1 FROM public.shops WHERE id = p_shop_id AND is_active FOR UPDATE;
    IF NOT FOUND THEN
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
        IF v_item.quantity IS NULL OR v_item.quantity <= 0 THEN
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

    -- Validate the unconstrained input before assignment to numeric(10,2).
    IF p_paid_amount IS NULL OR p_paid_amount < 0 OR p_paid_amount > v_total_amount
       OR round(p_paid_amount, 2) <> p_paid_amount THEN
        RAISE EXCEPTION 'Invalid payment amount';
    END IF;
    IF (p_payment_status = 'paid' AND p_paid_amount <> v_total_amount)
       OR (p_payment_status = 'credit' AND p_paid_amount <> 0)
       OR (p_payment_status = 'partial' AND
           (p_paid_amount <= 0 OR p_paid_amount >= v_total_amount)) THEN
        RAISE EXCEPTION 'Payment amount does not match payment status';
    END IF;
    v_paid_amount := p_paid_amount;
    v_due_amount := v_total_amount - v_paid_amount;
    v_effective_status := CASE WHEN v_total_amount = 0 THEN 'paid' ELSE p_payment_status END;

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
            ORDER BY received_at ASC, created_at ASC, id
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
SET search_path = '';


create table public.collection_requests (
  request_id uuid primary key,
  actor uuid not null references public.profiles(id),
  shop_id uuid not null references public.shops(id),
  amount numeric(10,2) not null check (amount > 0 and amount < 'Infinity'::numeric),
  notes text,
  receipt jsonb not null
);
alter table public.collection_requests enable row level security;
revoke all on public.collection_requests from public, anon, authenticated;

alter table public.sales add constraint phase1_invoice_balance check (
  total_amount is not null and paid_amount is not null and due_amount is not null
  and payment_status is not null and total_amount < 'Infinity'::numeric
  and paid_amount >= 0 and due_amount >= 0 and total_amount = paid_amount + due_amount
  and payment_status = case when due_amount = 0 then 'paid'
    when paid_amount = 0 then 'credit' else 'partial' end
), add constraint phase1_sale_shop unique (id, shop_id);

alter table public.shop_payments
  add column collection_id uuid references public.collection_requests(request_id),
  add constraint phase1_payment_shop foreign key (sale_id, shop_id)
    references public.sales(id, shop_id),
  add constraint phase1_payment_allocation check (
    amount > 0 and amount < 'Infinity'::numeric and
    (payment_type <> 'due_collection' or sale_id is not null)
  );
-- Preserve allocated historical payments while requiring keys for new collections.
alter table public.shop_payments add constraint phase1_payment_key check (
  (payment_type = 'due_collection') = (collection_id is not null)
) not valid;
create unique index phase1_one_split on public.shop_payments(collection_id,sale_id)
  where collection_id is not null;

-- Sale and collection writes must go through their authorized RPCs.
revoke insert, update, delete, truncate on public.shop_payments, public.sales
  from public, anon, authenticated;
revoke execute on function public.collect_shop_due(uuid,numeric,text),
  public.collect_shop_outstanding(uuid,numeric,text) from public, anon, authenticated;

create or replace function public.shop_current_outstanding(p_shop_id uuid)
returns numeric language plpgsql security definer set search_path = '' as $$
begin
  if not exists (select from public.profiles where id = auth.uid()
      and is_active and role in ('admin','salesman'))
    or not exists (select from public.shops where id = p_shop_id and
      (is_active or exists (select from public.profiles where id = auth.uid() and role = 'admin')))
  then raise exception 'Shop unavailable or access denied'; end if;
  return (select coalesce(sum(due_amount),0) from public.sales where shop_id = p_shop_id);
end;
$$;

create function public.collect_shop_due_once(
  p_shop_id uuid, p_amount numeric, p_request_id uuid, p_notes text default null
) returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  actor_id uuid := auth.uid();
  prior public.collection_requests%rowtype;
  invoice record;
  balance numeric;
  unallocated numeric := p_amount;
  portion numeric;
  result jsonb;
begin
  if p_request_id is null or p_amount is null or p_amount <= 0
     or p_amount > 99999999.99 or round(p_amount,2) <> p_amount
  then raise exception 'Invalid payment or request ID'; end if;
  perform 1 from public.profiles where id = actor_id and is_active
    and role in ('admin','salesman') for share;
  if not found then raise exception 'Access denied'; end if;
  perform 1 from public.shops where id = p_shop_id and is_active for update;
  if not found then raise exception 'Shop unavailable'; end if;

  -- Serialize retries on the shop. The primary key rejects cross-shop key races.
  select * into prior from public.collection_requests where request_id = p_request_id;
  if found then
    if prior.actor <> actor_id or prior.shop_id <> p_shop_id or prior.amount <> p_amount
       or prior.notes is distinct from p_notes
    then raise exception 'Request ID conflict'; end if;
    return prior.receipt;
  end if;

  balance := public.shop_current_outstanding(p_shop_id);
  if p_amount > balance then raise exception 'Payment exceeds outstanding due'; end if;
  result := jsonb_build_object('shop_id',p_shop_id,'collected_amount',p_amount,
                               'remaining_outstanding',balance-p_amount);
  insert into public.collection_requests(request_id,actor,shop_id,amount,notes,receipt)
    values (p_request_id,actor_id,p_shop_id,p_amount,p_notes,result);

  for invoice in select id,due_amount from public.sales
    where shop_id = p_shop_id and due_amount > 0 order by created_at,id for update
  loop
    portion := least(unallocated,invoice.due_amount);
    update public.sales set paid_amount = paid_amount + portion,
      due_amount = due_amount - portion,
      payment_status = case when due_amount = portion then 'paid' else 'partial' end
      where id = invoice.id;
    insert into public.shop_payments(shop_id,sale_id,salesman_id,amount,payment_type,notes,collection_id)
      values (p_shop_id,invoice.id,actor_id,portion,'due_collection',p_notes,p_request_id);
    unallocated := unallocated - portion;
    exit when unallocated = 0;
  end loop;
  if unallocated <> 0 or public.shop_current_outstanding(p_shop_id) <> balance-p_amount
    or (select sum(amount) from public.shop_payments where collection_id = p_request_id)
       is distinct from p_amount
  then raise exception 'Inconsistent collection allocation'; end if;
  return result;
end;
$$;
revoke execute on function public.shop_current_outstanding(uuid),
  public.collect_shop_due_once(uuid,numeric,uuid,text) from public, anon;
grant execute on function public.shop_current_outstanding(uuid),
  public.collect_shop_due_once(uuid,numeric,uuid,text) to authenticated;

alter function public.shop_current_outstanding(uuid) owner to postgres;
alter function public.create_sale_transaction(uuid,text,jsonb,text,numeric) owner to postgres;
alter function public.collect_shop_due_once(uuid,numeric,uuid,text) owner to postgres;
revoke all on function public.create_sale_transaction(uuid,text,jsonb,text,numeric)
  from public, anon, authenticated;
grant execute on function public.create_sale_transaction(uuid,text,jsonb,text,numeric) to authenticated;

-- Fail closed on unexpected overloads, inherited access or unsafe ownership.
do $verify$
declare
  fn record;
  checked integer := 0;
begin
  for fn in select p.* from pg_proc p where p.pronamespace = 'public'::regnamespace
    and p.proname in ('create_sale_transaction','shop_current_outstanding',
                       'collect_shop_due_once','collect_shop_due','collect_shop_outstanding')
  loop
    checked := checked + 1;
    if fn.proowner <> 'postgres'::regrole or not fn.prosecdef
       or has_function_privilege('anon',fn.oid,'EXECUTE')
       or has_function_privilege('authenticated',fn.oid,'EXECUTE') <>
          (fn.proname in ('create_sale_transaction','shop_current_outstanding','collect_shop_due_once'))
    then raise exception 'Unexpected RPC owner or permissions: %',fn.oid::regprocedure; end if;
  end loop;
  if checked <> 5 then raise exception 'Unexpected RPC overload or missing RPC'; end if;
end;
$verify$;
notify pgrst, 'reload schema';
commit;
