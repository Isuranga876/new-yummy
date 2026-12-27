# Product catalog and manual production batches

Branch `update2027` ? [Proposed migration](product_costs_review.sql) ? Isolated verification only

## Admin workflow

1. Register the product with its name, pack size (50g, 100g, 1000g or custom whole grams), whole-rupee selling price and default production cost per packet. The form fixes the Rs. prefix and .00 suffix. Registration starts at zero stock and creates no batch or movement. Existing non-gram descriptions and fractional prices require explicit replacement when editing.
2. After production, open **Stock & Batch Management ? Receive Stock Batch**. Select a product, enter the printed batch number and packet count, confirm or override the suggested cost, and optionally add shared notes. A missing suggestion stays blank. Keep confidential costs out of notes. Zero cost is valid when explicitly entered.
3. Open **Product Catalog ? Product details ? Production costs & gross profit**. The report groups sales by batch and historical selling price. Unknown-cost units are counted separately and excluded from profit.

## Migration review

The new wrapper `admin_receive_costed_batch(uuid,text,integer,numeric,text)` calls the original `admin_add_stock_batch(uuid,text,integer,text)` with the product ID, typed batch number, produced quantity and notes. The original RPC retains its own duplicate validation, stock update and movement logic. The wrapper verifies the returned batch and inserts its cost in the same transaction. It never calls a numbering helper. A three-argument receiver is unnecessary. If present, its client execution privileges are revoked.

The private schema holds price and cost revisions and a single actual cost for each new batch. Each FIFO sale item already stores the batch ID, selling price and quantity. Gross profit is the sum of quantity ? (recorded unit selling price ? actual batch cost). The calculation never reads the latest catalog price or default cost. No costs are backfilled.

The migration blocks direct catalog creation and price edits, including old column grants. Product activation uses a limited update grant under existing Admin RLS. Clients cannot directly execute legacy stock receipt functions or write batch and sale item rows. The four new public functions check active Admin membership. No authentication, sale or collection function is replaced.

## Test results

| Isolated check | Observed result |
| --- | --- |
| Legacy schema | Only the manual four-argument receiver existed when the cost SQL ran. Existing batch numbers were retained. |
| Registration | Zero stock, zero inventory batches and zero stock movements. |
| Manual receipt | Z-001 received three packets, one restock movement and the supplied notes. Duplicate input with changed casing and surrounding whitespace failed under the legacy receiver. Blank numbers and zero quantities failed. |
| Atomic failure | A forced cost constraint failure after stock receipt rolled back the batch, quantity and stock movement. |
| FIFO | Z-001 arrived before 001. A five-packet sale consumed three packets at Rs. 60.25 cost and two at Rs. 81.50. Selling at Rs. 120 yielded Rs. 256.25 gross profit. |
| Historical values | Repeated edits preserved the report and outstanding balance. Two later packets sold at Rs. 70 produced a Rs. 23 loss and Rs. 233.25 cumulative profit. |
| Unknown costs | A mixed history excluded 30 uncosted packets and counted Rs. 49.75 on the one costed packet. A real zero cost remained distinct. |
| Permissions | Direct product insert, direct price update and uncosted receipt failed. Admin status changes succeeded. Salesman, inactive Admin and anonymous access checks passed. |
| Phase 1 | Sale, outstanding and keyed collection function definitions were unchanged. Collection replay and the payment regression suite passed. |
| Flutter | All 41 tests passed. Analysis reported 49 Material import deprecations and no errors or warnings. The Android debug APK built successfully. |

## Reproduction and rollout

With Node and `@electric-sql/pglite@0.6.4` available on NODE_PATH, run `node database/test_phase1.cjs --product-costs` from the project root. [The fixture](test_product_costs.cjs) uses the manual receiver from [the legacy migration](migrations/20260824_batch_inventory.sql), text batch numbers, and simulated authentication in a disposable database. Fixture-only schema changes are not part of the deployment SQL. [Flutter tests](../test/product_costs_test.dart) use test services.

This is a one-time proposal for a Phase 1 database without the earlier draft cost schema. Review the owner, table columns, Admin RLS and four-argument receiver on staging. Deploy the revised Admin client together with the migration because older stock and catalog writes will be rejected. Keep yummy_costs outside exposed API schemas. No live Supabase execution, production permission checks, multi-session contention tests or physical-device tests were performed.
