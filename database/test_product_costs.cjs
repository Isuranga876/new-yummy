// Run with the same isolated PGlite setup as test_phase1.cjs.
const assert = require('node:assert/strict');
module.exports = async ({exec,value,check,deny,read,login,id,seller,admin,shop,product,sale,balance,collect}) => {
  await exec('reset role; update profiles set is_active=true');
  const original = await value("(select md5(string_agg(pg_get_functiondef(oid),'' order by oid)) from pg_proc where proname in ('create_sale_transaction','collect_shop_due_once','shop_current_outstanding'))");
  // Reconstruct the manual text-number receiver from the legacy migration.
  // Only the disposable fixture is changed. Preserve existing fixture stock.
  await exec(`drop function public.admin_add_stock_batch(uuid,text,integer,text);
    drop function public.admin_add_stock_batch(uuid,integer,text);
    drop function public.get_next_batch_number(uuid);
    alter table public.product_batches drop constraint check_positive_batch_number;
    alter table public.product_batches alter column batch_number type text using batch_number::text;
    grant select,insert,update on public.products to authenticated;
    grant update(price) on public.products to authenticated;
    grant select on public.product_batches,public.stock_movements to authenticated;`);
  const legacySQL = read('migrations/20260824_batch_inventory.sql');
  await exec(legacySQL.slice(legacySQL.indexOf('CREATE OR REPLACE FUNCTION public.admin_add_stock_batch'),
    legacySQL.indexOf('-- 7. Updated create_sale_transaction')));
  await check("to_regprocedure('public.admin_add_stock_batch(uuid,integer,text)') is null and to_regprocedure('public.admin_add_stock_batch(uuid,text,integer,text)') is not null");
  await exec(read('product_costs_review.sql'));
  const save = (p,price,cost,pack='50g') => `admin_save_product(${p},'Tea test','${pack}',${price},${cost})`;
  const receive = (p,n,cost,no='LEGACY-01') => `admin_receive_costed_batch(${p},'${no}',${n},${cost},'Factory run')`;
  const report = p => 'admin_product_profit('+p+')';
  const def = p => 'admin_default_cost('+p+')';
  await login(admin);
  assert.equal(await value(def(product)),null);
  const legacy = await value(report(product));
  assert.equal(legacy.gross_profit,null);
  assert.equal(legacy.unknown_units,17);
  await value(save(product,200,10,'100g'));
  assert.deepEqual(await value(report(product)),legacy);
  await login(seller);
  await value(sale('paid',200));
  await login(admin);
  const after = await value(report(product));
  assert.equal(after.unknown_units,18);
  assert.equal(after.gross_profit,null);
  // Use up the remaining legacy stock, then split a sale into both cost states.
  await value(receive(product,2,150.25));
  await login(seller);
  await value(sale('paid',2600,13));
  await login(admin);
  const mixed = await value(report(product));
  assert.equal(mixed.unknown_units,30);
  assert.equal(mixed.gross_profit,'49.75');
  for(const args of [[1.1,1],[1,-1],[1,0.001],[1,null],[1,1,'0g']])
    await deny(save(null,...args),/Invalid product/);
  const created = await value(save(null,100,60.25,'275g'));
  const p = "'"+created.id+"'";
  assert.equal(created.pack_size,'275g');
  assert.equal(created.default_cost,undefined);
  assert.equal(Number(await value(def(p))),60.25);
  for(const cost of [-1,0.001,null]) await deny(receive(p,3,cost),/Invalid batch cost/);
  assert.equal(created.stock_quantity,0);
  await check(`not exists(select from product_batches where product_id=${p}) and not exists(select from stock_movements where product_id=${p})`);
  await assert.rejects(exec("insert into products(name,pack_size,price) values ('Bypass','50g',1)"),/permission denied/);
  await assert.rejects(exec(`update products set price=1 where id=${p}`),/permission denied/);
  await exec(`update products set is_active=false where id=${p}; update products set is_active=true where id=${p}`);
  await deny(`admin_add_stock_batch(${p},'OLD',3,null)`,/permission denied/);
  await deny(receive(p,3,60,'   '),/Batch number is required/);
  await deny(receive(p,0,60,'X'),/Invalid produced quantity/);
  await value(receive(p,3,60.25,'Z-001'));
  await deny(receive(p,3,60.25,' z-001 '),/already exists/);
  await check(`(select stock_quantity=3 from products where id=${p}) and
    (select count(*)=1 and bool_and(batch_number='Z-001' and notes='Factory run') from product_batches where product_id=${p})
    and (select count(*)=1 and sum(quantity_change)=3 from stock_movements where product_id=${p})`);
  // Force a failure after the legacy function returns to verify full rollback.
  await exec('reset role; alter table yummy_costs.batches add constraint fail_cost check(unit_cost <> 99)');
  await login(admin);
  await deny(receive(p,5,99,'ROLLBACK'),/fail_cost/);
  await check(`(select stock_quantity=3 from products where id=${p}) and
    (select count(*)=1 from product_batches where product_id=${p}) and
    (select count(*)=1 from stock_movements where product_id=${p})`);
  await exec('reset role; alter table yummy_costs.batches drop constraint fail_cost');
  await login(admin);
  console.log('PASS manual-only RPC, no catalog stock, blocked bypass, duplicate checks, movement and rollback');
  await value(save(p,120,80));
  await value(receive(p,5,81.5,'001'));
  const sell = n => sale('credit',0,n).replace(product.slice(1,-1),created.id);
  await login(seller);
  const before = Number(await value(balance));
  await value(sell(5));
  await login(admin);
  const first = await value(report(p));
  assert.equal(first.gross_profit,'256.25');
  assert.deepEqual(first.rows.map(r=>[r.batch,r.units,r.selling_price,r.unit_cost,r.profit]),
    [['Z-001',3,'120.00','60.25','179.25'],['001',2,'120.00','81.50','77.00']]);
  for (let i=0;i<10;i++) await value(save(p,100+i,50+i));
  await value(save(p,70,45));
  assert.deepEqual(await value(report(p)),first);
  assert.equal(Number(await value(balance)),before+600);
  await login(seller);
  await value(sell(2));
  const request = collect(50,id(42));
  assert.deepEqual(await value(request),await value(request));
  assert.equal(Number(await value(balance)),before+690);
  await login(admin);
  const second = await value(report(p));
  assert.equal(second.gross_profit,'233.25');
  assert.equal(second.rows.length,3);
  assert.equal(second.rows.find(r=>r.selling_price==='70.00').profit,'-23.00');
  assert.equal(second.unknown_units,0);
  await value(receive(p,1,0,'ZERO'));
  assert.equal((await value(report(p))).rows.find(r=>r.batch==='ZERO').unit_cost,'0.00');
  console.log('PASS unknown historical costs, registration, batch override, split FIFO, price changes, loss and idempotency');
  await login(seller);
  for(const fn of [save(p,1,1),receive(p,1,1),def(p),report(p)]) await deny(fn,/Active admin required/);
  for(const table of ['revisions','batches']) await assert.rejects(exec('select * from yummy_costs.'+table),/permission denied/);
  await exec('reset role; update profiles set is_active=false');
  await login(admin);
  await deny(report(p),/Active admin required/);
  await exec('reset role; set role anon');
  await deny(def(p),/permission denied/);
  await exec('reset role');
  await check("(select count(*)=13 from yummy_costs.revisions where product_id="+p+")");
  await check("(select count(*)=0 from information_schema.columns where table_schema='public' and column_name ~ 'cost|profit')");
  assert.equal(await value("(select md5(string_agg(pg_get_functiondef(oid),'' order by oid)) from pg_proc where proname in ('create_sale_transaction','collect_shop_due_once','shop_current_outstanding'))"),original);
  console.log('PASS access restrictions and unchanged Phase 1 functions');
};
