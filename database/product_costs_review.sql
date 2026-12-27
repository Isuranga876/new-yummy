-- Review only. Apply after Phase 1 as postgres, together with the updated Admin client.
-- No changes to create_sale_transaction, collections, invoice balances or existing rows.
begin;
create schema yummy_costs;
revoke all on schema yummy_costs from public, anon, authenticated;
create table yummy_costs.revisions (
  revision bigint generated always as identity primary key,
  product_id uuid not null references public.products(id) on delete cascade,
  selling_price numeric(10,2) not null,
  default_cost numeric(10,2) not null check (default_cost >= 0 and default_cost < 'Infinity'::numeric),
  changed_at timestamptz not null default clock_timestamp(),
  changed_by uuid not null
);
create index on yummy_costs.revisions(product_id,revision desc);

-- Each FIFO split already has its own sale_items.batch_id and unit_price.
-- One write-once cost per new batch is shared by all splits of that batch.
create table yummy_costs.batches (
  batch_id uuid primary key references public.product_batches(id) on delete restrict,
  unit_cost numeric(10,2) not null check (unit_cost >= 0 and unit_cost < 'Infinity'::numeric)
);
revoke all on all tables in schema yummy_costs from public, anon, authenticated;
alter table yummy_costs.revisions enable row level security;
alter table yummy_costs.batches enable row level security;

create function yummy_costs.require_admin() returns void
language plpgsql set search_path = '' as $$
begin
  perform 1 from public.profiles where id = auth.uid() and role = 'admin' and is_active for share;
  if not found then raise exception 'Active admin required' using errcode = '42501'; end if;
end;
$$;

create function public.admin_save_product(
  p_product_id uuid, p_name text, p_pack_size text, p_price numeric, p_default_cost numeric
) returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  item public.products%rowtype;
begin
  perform yummy_costs.require_admin();
  if nullif(btrim(p_name),'') is null or p_pack_size is null or p_pack_size !~ '^[1-9][0-9]{0,7}g$'
     or p_price is null or p_price < 0 or p_price > 99999999 or trunc(p_price) <> p_price
     or p_default_cost is null or p_default_cost < 0 or p_default_cost > 99999999.99
     or round(p_default_cost,2) <> p_default_cost then
    raise exception 'Invalid product, gram weight, whole-rupee price or production cost';
  end if;
  if p_product_id is null then
    insert into public.products(name,pack_size,price,stock_quantity)
      values (btrim(p_name),p_pack_size,p_price,0) returning * into item;
  else
    update public.products set name=btrim(p_name), pack_size=p_pack_size,
      price=p_price, updated_at=now() where id=p_product_id returning * into item;
    if not found then raise exception 'Product unavailable'; end if;
  end if;
  insert into yummy_costs.revisions(product_id,selling_price,default_cost,changed_by)
    values (item.id,item.price,p_default_cost,auth.uid());
  return to_jsonb(item);
end;
$$;

create function public.admin_default_cost(p_product_id uuid) returns numeric
language plpgsql security definer set search_path = '' as $$
begin
  perform yummy_costs.require_admin();
  return (select default_cost from yummy_costs.revisions where product_id=p_product_id
          order by revision desc limit 1);
end;
$$;

-- Use the existing manual receiver unchanged. Check its result so a mismatched
-- implementation cannot silently substitute an automatically generated number.
revoke execute on function public.admin_add_stock_batch(uuid,text,integer,text)
  from public,anon,authenticated;
do $guard$
begin
  if to_regprocedure('public.admin_add_stock_batch(uuid,integer,text)') is not null then
    revoke execute on function public.admin_add_stock_batch(uuid,integer,text)
      from public,anon,authenticated;
  end if;
end;
$guard$;

-- Require admin_save_product for catalog writes. Preserve status toggling
-- under the existing Admin RLS policy. Remove old column grants as well.
revoke insert, update, truncate on public.products from public,anon,authenticated;
revoke insert (id,product_code,name,pack_size,price,stock_quantity,is_active,created_at,updated_at),
       update (id,product_code,name,pack_size,price,stock_quantity,is_active,created_at,updated_at)
  on public.products from public,anon,authenticated;
grant update (is_active,updated_at) on public.products to authenticated;
revoke insert, update, delete, truncate on public.product_batches, public.sale_items
  from public,anon,authenticated;

create function public.admin_receive_costed_batch(
  p_product_id uuid, p_batch_number text, p_quantity integer, p_unit_cost numeric, p_notes text
) returns uuid language plpgsql security definer set search_path = '' as $$
declare
  batch uuid;
begin
  perform yummy_costs.require_admin();
  if p_unit_cost is null or p_unit_cost < 0 or p_unit_cost > 99999999.99
     or round(p_unit_cost,2) <> p_unit_cost then raise exception 'Invalid batch cost'; end if;
  if nullif(btrim(p_batch_number),'') is null then raise exception 'Batch number is required'; end if;
  if p_quantity is null or p_quantity <= 0 then raise exception 'Invalid produced quantity'; end if;
  batch := public.admin_add_stock_batch(p_product_id,p_batch_number,p_quantity,p_notes);
  if not exists (
    select 1 from public.product_batches b where b.id=batch and b.product_id=p_product_id
      and upper(btrim(b.batch_number::text))=upper(btrim(p_batch_number))
      and b.initial_quantity=p_quantity and b.current_quantity=p_quantity
  ) then raise exception 'Received batch does not match production details'; end if;
  insert into yummy_costs.batches(batch_id,unit_cost) values (batch,p_unit_cost);
  return batch;
end;
$$;

-- Per-product report. Include unsold batches and legacy items without a batch.
-- Calculate each line before grouping. Unknown costs stay NULL, including totals
-- where no costed sales exist. Return exact decimal text for financial display.
create function public.admin_product_profit(p_product_id uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
begin
  perform yummy_costs.require_admin();
  return (
    with lines as (
      select b.batch_number, i.quantity, i.unit_price, c.unit_cost,
        i.quantity * (i.unit_price - c.unit_cost) as profit
      from (select id,batch_number from public.product_batches where product_id=p_product_id) b
      full join (select batch_id,quantity,unit_price from public.sale_items
                 where product_id=p_product_id) i on i.batch_id=b.id
      left join yummy_costs.batches c on c.batch_id=b.id
    ), groups as (
      select batch_number, unit_price, unit_cost, coalesce(sum(quantity),0) as units,
             sum(profit) as gross
      from lines group by batch_number,unit_price,unit_cost
    )
    select jsonb_build_object(
      'gross_profit',round(sum(gross),2)::text,
      'unknown_units',coalesce(sum(units) filter (where unit_cost is null),0),
      'rows',coalesce(jsonb_agg(jsonb_build_object(
        'batch',batch_number,'units',units,'selling_price',unit_price::text,
        'unit_cost',unit_cost::text,'profit',round(gross,2)::text
      ) order by batch_number desc nulls last,unit_price),'[]'::jsonb)
    ) from groups
  );
end;
$$;
revoke all on function yummy_costs.require_admin() from public,anon,authenticated;
revoke all on function public.admin_save_product(uuid,text,text,numeric,numeric),
  public.admin_default_cost(uuid), public.admin_receive_costed_batch(uuid,text,integer,numeric,text),
  public.admin_product_profit(uuid) from public,anon,authenticated;
grant execute on function public.admin_save_product(uuid,text,text,numeric,numeric),
  public.admin_default_cost(uuid), public.admin_receive_costed_batch(uuid,text,integer,numeric,text),
  public.admin_product_profit(uuid) to authenticated;
notify pgrst,'reload schema';
commit;
