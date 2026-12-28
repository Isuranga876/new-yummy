// Run with Node and @electric-sql/pglite on NODE_PATH. No external database connection.
const { PGlite } = require('@electric-sql/pglite');
const assert = require('node:assert/strict');
const read = name => require('node:fs').readFileSync(__dirname+'/'+name,'utf8');
async function run() {
  const db = new PGlite();
  const exec = sql => db.exec(sql);
  const value = async sql => (await db.query('select '+sql+' as result')).rows[0].result;
  const check = async sql => assert.equal(await value(sql),true,sql);
  const deny = (sql,pattern) => assert.rejects(exec('select '+sql),pattern);
  await exec(`create role anon; create role authenticated;
    create schema auth; create table auth.users(id uuid primary key,raw_user_meta_data jsonb);
    create function auth.uid() returns uuid language sql as $$
      select nullif(current_setting('test.actor',true),'')::uuid $$;
    grant usage on schema auth to authenticated;`);
  await exec(read('schema.sql').replace(/^CREATE EXTENSION.*$/gmi,''));
  await exec(`create function public.create_sale_transaction(uuid,text,jsonb,text)
    returns uuid language sql security definer as $$select gen_random_uuid()$$;`);
  await exec(read('phase1_collection_review.sql'));
  await check("(select count(*)=1 from pg_proc where proname='create_sale_transaction' and pronargdefaults=0)");
  const id = n => "'00000000-0000-0000-0000-"+String(n).padStart(12,'0')+"'";
  const [seller,admin,shop,product,key] = [1,2,3,4,5].map(id);
  await exec(`insert into auth.users(id) values (${seller}),(${admin});
    update profiles set role='admin' where id=${admin};
    insert into shops(id,name,owner_name,phone,province,district,city,address)
      values (${shop},'Shop','A','1','P','D','C','A');
    insert into products(id,name,pack_size,price,stock_quantity) values (${product},'Tea','1',1000,30);
    insert into product_batches(product_id,batch_number,initial_quantity,current_quantity,received_at)
      values (${product},1,2,2,'2020-01-01'),(${product},2,28,28,'2021-01-01');`);
  const sale = (status,amt,q=1) => `create_sale_transaction(${shop},'${status}','[{"product_id":${product.replaceAll("'","\"")},"quantity":${q}}]',null,${amt})`;
  const collect = (amt,k=key) => `collect_shop_due_once(${shop},${amt},${k},null)`;
  const balance = 'shop_current_outstanding('+shop+')';
  const login = actor => exec('reset role; set test.actor='+actor+'; set role authenticated');
  await exec('set role anon');
  for (const rpc of [sale('paid',1000),balance,collect(100)]) await deny(rpc,/permission denied/);
  await login(seller);
  await assert.rejects(exec('delete from public.sales'),/permission denied/);
  await assert.rejects(exec('delete from public.shop_payments'),/permission denied/);
  await assert.rejects(exec('select * from public.collection_requests'),/permission denied/);
  await deny("create_sale_transaction("+shop+",'paid','[]',null)",/does not exist/);
  await deny('collect_shop_due('+shop+',1,null)',/permission denied/);
  await deny('collect_shop_outstanding('+shop+',1,null)',/permission denied/);
  for (const pair of [['paid',999],['paid',1001],['paid',null],['credit',1],['credit',-1],
    ['partial',null],['partial',0],['partial',1000],['partial',1001],['partial',1.001],['partial',"'NaN'"]])
    await deny(sale(...pair),/payment amount/i);
  await deny(sale('paid',31000,31),/Insufficient/);
  await value(sale('paid',3000,3));
  await exec('reset role');
  await check('(select stock_quantity=27 from products) and (select current_quantity=0 from product_batches where batch_number=1) and (select count(*)=2 and sum(quantity)=3 from sale_items) and (select count(*)=2 and sum(quantity_change)=-3 from stock_movements)');
  await check('(select count(*)=1 and sum(amount)=3000 from shop_payments)');
  console.log('PASS ownership, overload, grants, invalid amounts, cash, stock and batch FIFO');
  await login(seller);
  const credit = await value(sale('credit',0,10));
  await check(balance+'=10000');
  for(const n of [0,-1,1.111,10001]) await deny(collect(n),/invalid|exceeds/i);
  const receipt = await value(collect(3000));
  assert.deepEqual(await value(collect(3000)),receipt);
  await deny(collect(2000),/conflict/);
  await check(balance+'=7000');
  await exec('reset role');
  await assert.rejects(exec('update sales set due_amount=0 where due_amount>0'),/phase1_invoice_balance/);
  await assert.rejects(exec("update shop_payments set sale_id=null where payment_type='due_collection'"),/phase1_payment_allocation/);
  await login(seller);
  await value(collect(2000,id(6)));
  await check(balance+'=5000');
  await value(collect(5000,id(7)));
  await check(balance+'=0');
  await exec('reset role');
  await check("(select payment_status='paid' and paid_amount=10000 from sales where id='"+credit+"') and (select count(*)=3 from collection_requests)");
  await login(seller);
  const first = await value(sale('partial',250));
  await exec("reset role; update sales set created_at='2020-01-01' where id='"+first+"'");
  await check("(select amount=250 from shop_payments where sale_id='"+first+"')");
  await login(seller);
  await value(sale('credit',0));
  await login(admin);
  await deny(sale('paid',1000),/Forbidden/);
  await deny(collect(3000),/conflict/);
  await value(collect(900,id(8)));
  await check(balance+'=850');
  await exec('reset role');
  await check("(select due_amount=0 from sales where id='"+first+"') and (select count(*)=2 and sum(amount)=900 from shop_payments where collection_id="+id(8)+")");
  console.log('PASS credit sequence, duplicate replay, conflicts, partial and invoice FIFO');
  await exec('update products set price=0');
  await login(seller);
  await value(sale('credit',0));
  await value(sale('paid',0));
  await deny(sale('partial',0),/payment amount/i);
  await exec('reset role');
  await check("(select count(*)=2 from sales where total_amount=0 and payment_status='paid') and not exists(select from sales where paid_amount+due_amount<>total_amount)");
  await exec('update shops set is_active=false');
  await login(admin);
  await check(balance+'=850');
  await deny(collect(1,id(9)),/unavailable/);
  await login(seller);
  await deny(balance,/denied/);
  await deny(sale('credit',0),/inactive/);
  await exec('reset role; update shops set is_active=true; update profiles set is_active=false');
  await login(seller);
  await deny(sale('credit',0),/Forbidden/);
  await deny(collect(1,id(9)),/denied/);
  await deny(balance,/denied/);
  console.log('PASS zero invoices, inactive shop admin access and disabled users');
  if (process.argv.includes('--product-costs') || process.argv.includes('--analytics')) {
    await require('./test_product_costs.cjs')({exec,value,check,deny,read,login,id,seller,admin,shop,product,sale,balance,collect});
  }
  if (process.argv.includes('--analytics')) {
    await require('./test_analytics.cjs')({exec,value,deny,read,login,id,seller,admin,shop,product});
  }
  await db.close();
}
run().catch(e=>{console.error(e.message,e.where,e.position);process.exitCode=1});
