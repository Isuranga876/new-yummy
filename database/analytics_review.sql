-- Review only. Requires Phase 1 and product_costs_review.sql. Run as trusted owner.
begin;
set local lock_timeout = '5s';
create function public.admin_sales_analytics(p_start timestamptz, p_end timestamptz, p_grain text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  result jsonb;
  mismatch uuid;
begin
  perform yummy_costs.require_admin();
  if p_grain is null or p_grain not in ('day','month','year') or
     (p_start is null) <> (p_end is null) or p_start >= p_end then
    raise exception 'Invalid reporting period';
  end if;
    with invoices as (
      select id, salesman_id, shop_id, total_amount,
        date_trunc(p_grain, created_at at time zone 'Asia/Colombo')::date as bucket
      from public.sales
      where created_at >= coalesce(p_start,'-infinity') and created_at < coalesce(p_end,'infinity')
    ), lines as (
      select i.sale_id,i.product_id,s.bucket,i.quantity,
        i.quantity*i.unit_price as revenue, i.quantity*c.unit_cost as cost,
        i.quantity*(i.unit_price-c.unit_cost) as gross
      from invoices s join public.sale_items i on i.sale_id=s.id
      left join yummy_costs.batches c on c.batch_id=i.batch_id
    ), amounts as (
      select product_id,bucket,grouping(product_id,bucket) as level,
        coalesce(sum(quantity),0) as units, coalesce(sum(revenue),0) as revenue,
        coalesce(sum(quantity) filter(where cost is null),0) as unknown,
        case when count(*)=0 then 0 else sum(cost) end as cost,
        case when count(*)=0 then 0 else sum(gross) end as gross,
        coalesce(sum(revenue) filter(where cost is not null),0) as known_revenue
      from lines group by grouping sets ((),(product_id),(bucket))
    ), metrics as (
      select *, jsonb_build_object(
        'units',units,'revenue',revenue::text,'unknown',unknown,
        'cost',cost::text,'gross',gross::text,'known',known_revenue::text,
        'margin',round(100*gross/nullif(known_revenue,0),2)::text
      ) as info from amounts
    ), quantities as (
      select sale_id,sum(quantity) units,sum(revenue) item_total from lines group by sale_id
    ), originals as (
      -- Invoice date and seller determine issuance, even across a payment timestamp boundary.
      select p.sale_id,sum(p.amount) paid
      from invoices s join public.shop_payments p on p.sale_id=s.id
      where p.payment_type='sale_payment' group by p.sale_id
    ), activity as (
      select salesman_id,shop_id,grouping(salesman_id,shop_id) as level,
        count(*) bills,count(distinct shop_id) shops,coalesce(sum(units),0) units,
        coalesce(sum(total_amount),0) revenue,coalesce(sum(o.paid),0) immediate
      from invoices s left join quantities q on s.id=q.sale_id
      left join originals o on s.id=o.sale_id
      group by grouping sets ((),(salesman_id),(shop_id))
    ), payments as (
      select salesman_id,shop_id,grouping(salesman_id,shop_id) as level,
        coalesce(sum(amount) filter(where payment_type='due_collection'),0) collected,
        coalesce(sum(amount),0) cash
      from public.shop_payments
      where created_at >= coalesce(p_start,'-infinity') and created_at < coalesce(p_end,'infinity')
      group by grouping sets ((),(salesman_id),(shop_id))
    ), balances as (
      select shop_id,sum(due_amount) due,max(created_at) latest from public.sales group by shop_id
    )
    select jsonb_build_object(
      'overview', (select m.info || jsonb_build_object(
        'bills',a.bills,'shops',a.shops,'revenue',a.revenue::text,
        'immediate',a.immediate::text,'credit',(a.revenue-a.immediate)::text,
        'collected',p.collected::text,'cash',p.cash::text,
        'due',(select coalesce(sum(due),0)::text from balances))
        from metrics m,activity a,payments p where m.level=3 and a.level=3 and p.level=3),
      'trend', coalesce((select jsonb_agg(info || jsonb_build_object('date',bucket) order by bucket)
        from metrics where level=2),'[]'),
      'products', coalesce((select jsonb_agg(jsonb_build_object(
        'id',x.id,'name',x.name,'code',x.product_code,'pack',x.pack_size,'stock',x.stock_quantity)
        || coalesce(m.info,'{"units":0,"revenue":"0","unknown":0,"cost":"0","gross":"0","known":"0","margin":null}'::jsonb) order by x.name,x.id)
        from public.products x left join metrics m on m.level=1 and m.product_id=x.id),'[]'),
      'sellers', coalesce((select jsonb_agg(jsonb_build_object(
        'id',x.id,'name',x.full_name,'bills',coalesce(a.bills,0),'shops',coalesce(a.shops,0),
        'units',coalesce(a.units,0),'revenue',coalesce(a.revenue,0)::text,
        'immediate',coalesce(a.immediate,0)::text,'credit',coalesce(a.revenue-a.immediate,0)::text,
        'cash',coalesce(p.cash,0)::text,'collected',coalesce(p.collected,0)::text)
        order by coalesce(a.revenue,0) desc,x.id)
        from public.profiles x left join activity a on a.level=1 and a.salesman_id=x.id
        left join payments p on p.level=1 and p.salesman_id=x.id
        where x.role='salesman' or a.bills is not null or p.cash is not null),'[]'),
      'shops', coalesce((select jsonb_agg(jsonb_build_object(
        'id',x.id,'name',x.name,'code',x.shop_code,'location',concat_ws(', ',x.city,x.district,x.province),
        'bills',coalesce(a.bills,0),'units',coalesce(a.units,0),'revenue',coalesce(a.revenue,0)::text,
        'immediate',coalesce(a.immediate,0)::text,'credit',coalesce(a.revenue-a.immediate,0)::text,
        'collected',coalesce(p.collected,0)::text,
        'cash',coalesce(p.cash,0)::text,'due',coalesce(b.due,0)::text,'last',b.latest)
        order by coalesce(a.revenue,0) desc,x.id)
        from public.shops x left join activity a on a.level=2 and a.shop_id=x.id
        left join balances b on b.shop_id=x.id
        left join payments p on p.level=2 and p.shop_id=x.id),'[]')
    ), (select s.id from invoices s left join quantities q on q.sale_id=s.id
        where s.total_amount is distinct from coalesce(q.item_total,0) limit 1)
    into result,mismatch;
  if mismatch is not null then
    raise exception 'Invoice % total differs from item revenue', mismatch;
  end if;
  return result;
end $$;

-- Only fetch grouped FIFO breakdowns for the product opened by the admin.
create function public.admin_analytics_product(p_product uuid,p_start timestamptz,p_end timestamptz)
returns jsonb language plpgsql security definer set search_path = '' as $$
begin
  perform yummy_costs.require_admin();
  if p_product is null or (p_start is null) <> (p_end is null) or p_start >= p_end then
    raise exception 'Invalid report selection';
  end if;
  return (
    select coalesce(jsonb_agg(to_jsonb(d) order by d.day desc,d.batch,d.price),'[]') from (
      select (s.created_at at time zone 'Asia/Colombo')::date as day,b.batch_number::text as batch,
        i.unit_price::text as price,c.unit_cost::text as unit_cost,sum(i.quantity) units,
        sum(i.quantity*i.unit_price)::text revenue,sum(i.quantity*c.unit_cost)::text cost,
        sum(i.quantity*(i.unit_price-c.unit_cost))::text gross
      from public.sale_items i join public.sales s on s.id=i.sale_id
      left join public.product_batches b on b.id=i.batch_id
      left join yummy_costs.batches c on c.batch_id=i.batch_id
      where i.product_id=p_product and s.created_at >= coalesce(p_start,'-infinity')
        and s.created_at < coalesce(p_end,'infinity')
      group by 1,2,3,4
    ) d
  );
end $$;

revoke all on function public.admin_sales_analytics(timestamptz,timestamptz,text),
  public.admin_analytics_product(uuid,timestamptz,timestamptz) from public,anon,authenticated;
grant execute on function public.admin_sales_analytics(timestamptz,timestamptz,text),
  public.admin_analytics_product(uuid,timestamptz,timestamptz) to authenticated;
notify pgrst,'reload schema';
commit;
