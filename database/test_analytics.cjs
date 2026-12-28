// Loaded only by the disposable PGlite fixture with --analytics.
const assert = require('node:assert/strict');
module.exports = async ({exec,value,deny,read,login,id,seller,admin,shop,product}) => {
  await exec(read('analytics_review.sql'));
  const report = (start='null',end='null',unit='day') =>
    `admin_sales_analytics(${start},${end},'${unit}')`;
  const detail = `admin_analytics_product(${product},null,null)`;
  await login(admin); // Previous suite ends with inactive profiles.
  for (const rpc of [report(),detail]) await deny(rpc,/Active admin/);
  await exec('reset role; set role anon');
  for (const rpc of [report(),detail]) await deny(rpc,/permission denied/);
  await exec('reset role; update profiles set is_active=true');
  await login(seller);
  for (const rpc of [report(),detail]) await deny(rpc,/Active admin/);
  await login(admin);
  await deny(report('null','null','week'),/Invalid/);
  const before = await value(report());
  const mixed = before.products.find(x=>x.id===product.slice(1,-1));
  assert.equal(mixed.unknown,30);
  assert.equal(+mixed.gross,49.75);
  assert.equal(+mixed.margin,24.88);
  const split=before.products.find(x=>x.id!==mixed.id && x.units===7);
  assert.equal(+split.gross,233.25);
  assert.equal(split.units,7);
  assert.equal(+before.overview.gross,283);
  assert.equal((await value(detail)).some(r=>r.gross===null),true);
  await value(`admin_save_product('${split.id}','Repriced','275g',500,499)`);
  assert.equal((await value(report())).overview.gross,before.overview.gross);
  console.log('PASS active-admin gate, prior FIFO splits, unknown costs, matched margins and repricing');
  const collector=id(81), batch=id(82), request=id(83), loss=id(84);
  const a="'2023-12-31 18:30Z'", b="'2024-01-01 18:30Z'", c="'2024-01-02 18:30Z'";
  const empty=await value(report(a,b));
  assert.equal(empty.overview.bills,0);
  assert.deepEqual([empty.overview.gross,empty.overview.cost,empty.overview.margin],['0','0',null]);
  assert.ok(empty.products.every(x=>x.units===0));
  await exec(`reset role;
    insert into auth.users(id) values (${collector});
    insert into product_batches(id,product_id,batch_number,initial_quantity,current_quantity)
      values (${batch},${product},'FREE',10,0),(${loss},${product},'LOSS',10,0);
    insert into yummy_costs.batches values (${batch},0),(${loss},120);
    insert into sales(id,shop_id,salesman_id,total_amount,paid_amount,due_amount,payment_status,created_at) values
      (${id(85)},${shop},${seller},100,100,0,'paid',${a}),
      (${id(86)},${shop},${seller},100,0,100,'credit',${a}),
      (${id(87)},${shop},${seller},100,75,25,'partial',${a}),
      (${id(88)},${shop},${seller},0,0,0,'paid','2023-12-31 18:29:59.999999Z');
    insert into sale_items(sale_id,product_id,batch_id,quantity,unit_price,subtotal) values
      (${id(85)},${product},${batch},1,100,100),(${id(86)},${product},${loss},1,100,100),
      (${id(87)},${product},null,1,100,100),(${id(88)},${product},${loss},1,0,0);
    insert into collection_requests values(${request},${collector},${shop},25,null,'{}');
    insert into shop_payments(shop_id,sale_id,salesman_id,amount,payment_type,created_at,collection_id) values
      (${shop},${id(85)},${seller},100,'sale_payment',${a},null),
      (${shop},${id(87)},${seller},50,'sale_payment',${b},null),
      (${shop},${id(87)},${collector},25,'due_collection',${b},${request});`);
  await login(admin);
  const first=await value(report(a,b)), next=await value(report(b,c));
  const o=first.overview;
  assert.deepEqual([o.bills,o.shops,o.units,+o.revenue,+o.immediate,+o.credit,+o.cash,+o.collected],
    [3,1,3,300,150,150,100,0]);
  assert.deepEqual([+o.cost,+o.gross,o.unknown,+o.margin],[120,80,1,40]);
  assert.equal(first.trend[0].date,'2024-01-01');
  assert.equal(+first.shops.find(x=>x.bills).cash,100);
  assert.equal(+first.sellers.find(x=>x.bills).immediate,150);
  assert.equal(next.overview.due,o.due);
  assert.equal(+o.due,+before.overview.due+125);
  assert.deepEqual([+next.overview.cash,+next.overview.revenue,next.overview.gross,
    +next.overview.immediate,+next.overview.credit],[75,0,'0',0,0]);
  assert.equal(+next.sellers.find(x=>x.id===seller.slice(1,-1)).cash,50);
  assert.equal(+next.sellers.find(x=>x.id===collector.slice(1,-1)).collected,25);
  for(const grain of ['month','year']){
    const data=await value(report("'2023-12-30 18:30Z'",c,grain));
    assert.equal(data.trend.length,2);
    assert.equal(+data.trend[0].gross,-120);
    assert.equal(data.trend[0].margin,null);
    assert.equal(+data.overview.gross,-40);
    assert.equal(+data.overview.cash,175);
  }
  const d="'2024-01-03 18:30Z'";
  await exec(`reset role;
    insert into sales(id,shop_id,salesman_id,total_amount,paid_amount,due_amount,payment_status,created_at)
      values (${id(89)},${shop},${seller},50,0,50,'credit',${c});
    insert into sale_items(sale_id,product_id,batch_id,quantity,unit_price,subtotal)
      values (${id(89)},${product},null,1,50,50);`);
  await login(admin);
  const unknown=await value(report(c,d));
  for(const row of [unknown.overview,unknown.trend[0],unknown.products.find(x=>x.units)])
    assert.deepEqual([row.unknown,row.cost,row.gross,row.margin],[1,null,null,null]);
  for(const data of [empty,first,next,unknown,await value(report(a,d))]){
    for(const group of ['shops','sellers','products','trend']){
      const keys=['units','revenue'];
      if(group==='shops'||group==='sellers') keys.push('bills','immediate','credit','cash','collected');
      else keys.push('cost','gross','known','unknown');
      for(const key of keys)
        assert.equal(data[group].reduce((n,row)=>n+Number(row[key]),0),Number(data.overview[key]),group+' '+key);
    }
  }
  await exec(`reset role;
    insert into sales(id,shop_id,salesman_id,total_amount,paid_amount,due_amount,payment_status,created_at)
      values (${id(90)},${shop},${seller},60,0,60,'credit',${d}),
             (${id(91)},${shop},${seller},40,0,40,'credit',${d});
    insert into sale_items(sale_id,product_id,batch_id,quantity,unit_price,subtotal)
      values (${id(90)},${product},null,1,50,50),(${id(91)},${product},null,1,50,50);`);
  await login(admin);
  await deny(report(),/total differs from item revenue/);
  console.log('PASS payment boundaries, collection attribution, report reconciliation, unknown costs and offsetting invoice errors');
};
