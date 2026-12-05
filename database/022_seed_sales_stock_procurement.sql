-- =============================================================================
-- AURA sandbox seed: 59 products, ~60 days of sales, stock, batches, procurement
-- ALL DATA IS INVENTED. Run in YOUR OWN Supabase project, never in the shared DB.
-- Run order: 020_schema_from_erp.sql  ->  021_rhea_supplier_seed.sql  ->  this file.
--
-- What it creates (sizes mirror the shared DB's shape, not its data):
--   item_master        +51 products (Rhea's seed adds 8 -> 59 total)
--   users              4 demo staff rows (no passwords)
--   sales_order        ~4,100 orders / ~10,000 lines, 2026-10-02 .. 2026-11-30
--   inventory_batches  52 (50 stocked products, 2 of them get a 2nd batch)
--   stock_ledger       one row per batch receipt + one per sale line, running balance
--   procurement_requests 9 (5 approved, 4 pending), purchase_orders 5 (confirmed),
--   invoices 1 (processing).
-- Left EMPTY on purpose, like the shared DB: demand_forecast, forecast_features,
-- customers, payments, delivery_tracking, ai_chat_logs.
-- Stock story: 2 products out of stock, 9 low, the rest comfortably above reorder level.
-- Ledger convention used here (the real one was not visible): transaction_type
-- 'purchase' (+qty) and 'sale' (-qty); current_stock = running balance per product.
-- Safe to run once; it stops if sales_order already has rows.
-- =============================================================================

BEGIN;

DO $$ BEGIN
  IF (SELECT count(*) FROM suppliers) < 5 THEN
    RAISE EXCEPTION 'Run 021_rhea_supplier_seed.sql first (suppliers are missing).';
  END IF;
  IF EXISTS (SELECT 1 FROM sales_order) THEN
    RAISE EXCEPTION 'sales_order already has rows - this seed was already run.';
  END IF;
END $$;

-- 1. Demo users (no password hashes) -------------------------------------------
INSERT INTO users (name, role, email, password_hash) VALUES
  ('Demo Owner',   'admin'::user_role,   'owner@aura-demo.example',   NULL),
  ('Demo Admin',   'admin'::user_role,   'admin@aura-demo.example',   NULL),
  ('Demo Manager', 'manager'::user_role, 'manager@aura-demo.example', NULL),
  ('Demo Staff',   'staff'::user_role,   'staff@aura-demo.example',   NULL)
ON CONFLICT (email) DO NOTHING;

-- 2. More products (Rhea's seed already added 8) ---------------------------------
INSERT INTO item_master (sku, barcode, product_name, category, brand, unit_of_measure, selling_price, reorder_level, status)
VALUES
  ('GOA-TATA-SAMPANN-MOONG-1KG', NULL, 'Tata Sampann Moong Dal 1kg', 'Pulses', 'Tata Sampann', 'pcs', 165.00, 27, 'active'),
  ('GOA-PATANJALI-MUSTARD-1L', NULL, 'Patanjali Mustard Oil 1L', 'Edible Oil', 'Patanjali', 'pcs', 175.00, 22, 'active'),
  ('GOA-BRITANNIA-MARIE-250G', NULL, 'Britannia Marie Gold 250g', 'Snacks', 'Britannia', 'pcs', 40.00, 60, 'active'),
  ('GOA-AMUL-MILK-1L', NULL, 'Amul Taaza Milk 1L', 'Dairy', 'Amul', 'pcs', 56.00, 80, 'active'),
  ('GOA-TATA-TEA-500G', NULL, 'Tata Tea Gold 500g', 'Beverages', 'Tata', 'pcs', 295.00, 24, 'active'),
  ('GOA-DETTOL-HW-200ML', NULL, 'Dettol Handwash 200ml', 'Personal Care', 'Dettol', 'pcs', 99.00, 30, 'active'),
  ('GOA-HIMALAYA-FW-100ML', NULL, 'Himalaya Neem Face Wash 100ml', 'Personal Care', 'Himalaya', 'pcs', 150.00, 20, 'active'),
  ('GOA-AMUL-CHEESE-200G', NULL, 'Amul Cheese Slices 200g', 'Dairy', 'Amul', 'pcs', 140.00, 24, 'active'),
  ('GOA-INDIAGATE-BASMATI-1KG', NULL, 'India Gate Basmati Rice 1kg', 'Staples', 'India Gate', 'pcs', 165.00, 30, 'active'),
  ('GOA-TATA-TOOR-1KG', NULL, 'Tata Sampann Toor Dal 1kg', 'Pulses', 'Tata Sampann', 'pcs', 175.00, 25, 'active'),
  ('GOA-CHANA-DAL-1KG', NULL, 'Chana Dal 1kg', 'Pulses', 'Fortune', 'pcs', 120.00, 25, 'active'),
  ('GOA-MASOOR-DAL-1KG', NULL, 'Masoor Dal 1kg', 'Pulses', 'Fortune', 'pcs', 110.00, 25, 'active'),
  ('GOA-SUGAR-1KG', NULL, 'Sugar 1kg', 'Staples', 'Madhur', 'pcs', 48.00, 80, 'active'),
  ('GOA-POHA-500G', NULL, 'Poha 500g', 'Staples', 'Tata Sampann', 'pcs', 45.00, 30, 'active'),
  ('GOA-SUJI-1KG', NULL, 'Rava Suji 1kg', 'Staples', 'Aashirvaad', 'pcs', 55.00, 30, 'active'),
  ('GOA-BESAN-500G', NULL, 'Besan 500g', 'Staples', 'Fortune', 'pcs', 70.00, 25, 'active'),
  ('GOA-MAIDA-1KG', NULL, 'Maida 1kg', 'Staples', 'Aashirvaad', 'pcs', 52.00, 25, 'active'),
  ('GOA-SAFFOLA-GOLD-1L', NULL, 'Saffola Gold Oil 1L', 'Edible Oil', 'Saffola', 'pcs', 195.00, 30, 'active'),
  ('GOA-MDH-GARAM-100G', NULL, 'MDH Garam Masala 100g', 'Spices', 'MDH', 'pcs', 85.00, 30, 'active'),
  ('GOA-EVEREST-TURMERIC-100G', NULL, 'Everest Turmeric 100g', 'Spices', 'Everest', 'pcs', 40.00, 40, 'active'),
  ('GOA-EVEREST-CHILLI-100G', NULL, 'Everest Red Chilli 100g', 'Spices', 'Everest', 'pcs', 60.00, 40, 'active'),
  ('GOA-CUMIN-100G', NULL, 'Cumin Seeds 100g', 'Spices', 'Tata Sampann', 'pcs', 55.00, 30, 'active'),
  ('GOA-AMUL-CURD-400G', NULL, 'Amul Masti Curd 400g', 'Dairy', 'Amul', 'pcs', 40.00, 50, 'active'),
  ('GOA-PANEER-200G', NULL, 'Mother Dairy Paneer 200g', 'Dairy', 'Mother Dairy', 'pcs', 90.00, 24, 'active'),
  ('GOA-AMUL-GHEE-500ML', NULL, 'Amul Ghee 500ml', 'Dairy', 'Amul', 'pcs', 330.00, 20, 'active'),
  ('GOA-REDLABEL-250G', NULL, 'Brooke Bond Red Label Tea 250g', 'Beverages', 'Brooke Bond', 'pcs', 130.00, 30, 'active'),
  ('GOA-NESCAFE-50G', NULL, 'Nescafe Classic 50g', 'Beverages', 'Nescafe', 'pcs', 175.00, 24, 'active'),
  ('GOA-BOURNVITA-500G', NULL, 'Bournvita 500g', 'Beverages', 'Cadbury', 'pcs', 255.00, 20, 'active'),
  ('GOA-COKE-2L', NULL, 'Coca-Cola 2L', 'Beverages', 'Coca-Cola', 'pcs', 95.00, 48, 'active'),
  ('GOA-REAL-MANGO-1L', NULL, 'Real Mango Juice 1L', 'Beverages', 'Real', 'pcs', 110.00, 30, 'active'),
  ('GOA-BISLERI-1L', NULL, 'Bisleri Water 1L', 'Beverages', 'Bisleri', 'pcs', 20.00, 120, 'active'),
  ('GOA-KISSAN-KETCHUP-500G', NULL, 'Kissan Tomato Ketchup 500g', 'Packaged Food', 'Kissan', 'pcs', 120.00, 28, 'active'),
  ('GOA-YIPPEE-4PK', NULL, 'Yippee Noodles 4-pack', 'Packaged Food', 'Sunfeast', 'pack', 60.00, 40, 'active'),
  ('GOA-CORNFLAKES-475G', NULL, 'Kellogg''s Corn Flakes 475g', 'Packaged Food', 'Kellogg''s', 'pcs', 210.00, 20, 'active'),
  ('GOA-HALDIRAM-BHUJIA-400G', NULL, 'Haldiram Aloo Bhujia 400g', 'Snacks', 'Haldiram''s', 'pcs', 105.00, 36, 'active'),
  ('GOA-LAYS-CLASSIC-52G', NULL, 'Lay''s Classic Salted 52g', 'Snacks', 'Lay''s', 'pcs', 20.00, 100, 'active'),
  ('GOA-KURKURE-90G', NULL, 'Kurkure Masala Munch 90g', 'Snacks', 'Kurkure', 'pcs', 20.00, 100, 'active'),
  ('GOA-OREO-120G', NULL, 'Oreo Biscuits 120g', 'Snacks', 'Cadbury', 'pcs', 40.00, 60, 'active'),
  ('GOA-GOODDAY-200G', NULL, 'Britannia Good Day Butter 200g', 'Snacks', 'Britannia', 'pcs', 35.00, 60, 'active'),
  ('GOA-DARKFANTASY-75G', NULL, 'Sunfeast Dark Fantasy 75g', 'Snacks', 'Sunfeast', 'pcs', 40.00, 40, 'active'),
  ('GOA-VIM-LIQUID-500ML', NULL, 'Vim Dishwash Liquid 500ml', 'Home Care', 'Vim', 'pcs', 110.00, 30, 'active'),
  ('GOA-HARPIC-500ML', NULL, 'Harpic Toilet Cleaner 500ml', 'Home Care', 'Harpic', 'pcs', 105.00, 30, 'active'),
  ('GOA-LIZOL-975ML', NULL, 'Lizol Floor Cleaner 975ml', 'Home Care', 'Lizol', 'pcs', 215.00, 20, 'active'),
  ('GOA-COMFORT-860ML', NULL, 'Comfort Fabric Conditioner 860ml', 'Home Care', 'Comfort', 'pcs', 230.00, 18, 'active'),
  ('GOA-ARIEL-MATIC-1KG', NULL, 'Ariel Matic Detergent 1kg', 'Home Care', 'Ariel', 'pcs', 280.00, 20, 'active'),
  ('GOA-COLIN-500ML', NULL, 'Colin Glass Cleaner 500ml', 'Home Care', 'Colin', 'pcs', 100.00, 20, 'active'),
  ('GOA-DOVE-SOAP-3PK', NULL, 'Dove Soap 3x100g', 'Personal Care', 'Dove', 'pack', 175.00, 30, 'active'),
  ('GOA-LIFEBUOY-125G', NULL, 'Lifebuoy Soap 125g', 'Personal Care', 'Lifebuoy', 'pcs', 35.00, 60, 'active'),
  ('GOA-CLINIC-PLUS-340ML', NULL, 'Clinic Plus Shampoo 340ml', 'Personal Care', 'Clinic Plus', 'pcs', 195.00, 24, 'active'),
  ('GOA-DABUR-RED-200G', NULL, 'Dabur Red Toothpaste 200g', 'Personal Care', 'Dabur', 'pcs', 130.00, 40, 'active'),
  ('GOA-PARACHUTE-500ML', NULL, 'Parachute Coconut Oil 500ml', 'Personal Care', 'Parachute', 'pcs', 220.00, 28, 'active')
ON CONFLICT (sku) DO NOTHING;

-- 3. Which products are stocked and sold: the first 50 by product_id -------------
CREATE TEMP TABLE stocked AS
SELECT product_id, sku, selling_price, reorder_level,
       row_number() OVER (ORDER BY product_id) AS rn
FROM item_master WHERE status = 'active';
DELETE FROM stocked WHERE rn > 50;

CREATE TEMP TABLE pick AS
SELECT array_agg(product_id ORDER BY product_id) AS ids, count(*)::int AS n FROM stocked;

-- 4. Sales: 60 days, ~68 orders a day, 1-4 lines per order, popular items sell more
INSERT INTO sales_order (order_id, product_id, qty_sold, unit_price, tot_amt, sale_date, store_location)
WITH days AS (
  SELECT d::date AS day FROM generate_series('2026-10-02'::date, '2026-11-30'::date, interval '1 day') d
), orders AS (
  SELECT row_number() OVER (ORDER BY day, k)::int AS order_id, day
  FROM days CROSS JOIN LATERAL generate_series(1, 55 + (extract(doy FROM day)::int % 27)) k
), lines AS (
  SELECT o.order_id, o.day, l AS line
  FROM orders o CROSS JOIN LATERAL generate_series(1, 1 + (o.order_id % 4)) l
), chosen AS (
  SELECT ln.order_id, ln.day, ln.line,
         p.ids[1 + floor(p.n * power((abs(hashtext(ln.order_id || '-' || ln.line || 'p')) % 100000) / 100000.0, 1.8))::int] AS product_id,
         1 + ((abs(hashtext(ln.order_id || '-' || ln.line || 'q')) % 4) = 0)::int AS qty
  FROM lines ln CROSS JOIN pick p
)
SELECT c.order_id, c.product_id, c.qty, i.selling_price, c.qty * i.selling_price,
       c.day + make_interval(hours => 8 + abs(hashtext(c.order_id::text || 'h')) % 13,
                             mins  => abs(hashtext(c.order_id::text || 'm')) % 60),
       'Varca'
FROM chosen c JOIN item_master i USING (product_id)
ORDER BY c.order_id, c.line;

-- 5. Where each product should END UP on 30 Nov ------------------------------------
CREATE TEMP TABLE tgt AS
SELECT s.product_id, s.sku, s.reorder_level, s.selling_price,
       coalesce(sd.sold, 0) AS sold,
       CASE
         WHEN s.sku IN ('GOA-AMUL-BUTTER-500G', 'GOA-TATA-SAMPANN-MOONG-1KG') THEN 0
         WHEN s.sku IN ('GOA-PATANJALI-MUSTARD-1L', 'GOA-PARLEG-800G', 'GOA-MAGGI-12PK', 'GOA-BRITANNIA-MARIE-250G', 'GOA-AMUL-MILK-1L', 'GOA-TATA-TEA-500G', 'GOA-DETTOL-HW-200ML', 'GOA-HIMALAYA-FW-100ML', 'GOA-AMUL-CHEESE-200G') THEN greatest(1, round(s.reorder_level * (0.3 + (abs(hashtext(s.sku)) % 6) / 10.0)))
         ELSE round(s.reorder_level * (1.5 + (abs(hashtext(s.sku)) % 250) / 100.0))
       END::int AS end_stock
FROM stocked s
LEFT JOIN (SELECT product_id, sum(qty_sold)::int AS sold FROM sales_order GROUP BY product_id) sd USING (product_id);

-- 6. Batches: one opening batch each, received 1 Oct, big enough to cover all sales
INSERT INTO inventory_batches (product_id, batch_number, expiry_date, manufacturing_date, supplier_id,
                               quantity_received, quantity_available, unit_cost, received_date, status)
SELECT t.product_id, 'B' || lpad(t.product_id::text, 3, '0') || '-01',
       date '2026-10-01' + 150 + (abs(hashtext(t.sku)) % 150), date '2026-09-15',
       (SELECT supplier_id FROM suppliers ORDER BY supplier_id OFFSET (abs(hashtext(t.sku)) % 4) LIMIT 1),
       t.sold + t.end_stock, t.end_stock,
       round(t.selling_price * (0.70 + (abs(hashtext(t.sku || 'c')) % 15) / 100.0), 2),
       date '2026-10-01', 'active'
FROM tgt t ORDER BY t.product_id;

-- two products get a top-up delivery on 10 Nov (so there are 52 batches)
INSERT INTO inventory_batches (product_id, batch_number, expiry_date, manufacturing_date, supplier_id,
                               quantity_received, quantity_available, unit_cost, received_date, status)
SELECT t.product_id, 'B' || lpad(t.product_id::text, 3, '0') || '-02', date '2027-05-10', date '2026-10-25',
       (SELECT supplier_id FROM suppliers ORDER BY supplier_id LIMIT 1),
       40, 40, round(t.selling_price * 0.78, 2), date '2026-11-10', 'active'
FROM tgt t WHERE t.sku IN ('GOA-AASHIRVAAD-ATTA-5KG', 'GOA-TATA-SALT-1KG');

-- 7. Stock ledger: receipts (+) and sales (-), with a running balance per product
INSERT INTO stock_ledger (product_id, transaction_type, qty, current_stock, batch_number, transaction_date, reference_id, remarks)
SELECT product_id, ttype, qty,
       sum(qty) OVER (PARTITION BY product_id ORDER BY tdate, ord, ref ROWS UNBOUNDED PRECEDING)::int,
       batch_number, tdate, ref, remarks
FROM (
  SELECT product_id, 'purchase' AS ttype, quantity_received AS qty, batch_number,
         received_date::timestamp AS tdate, 0 AS ord, batch_id AS ref, 'Batch received' AS remarks
  FROM inventory_batches
  UNION ALL
  SELECT product_id, 'sale', -qty_sold, NULL, sale_date, 1, sale_id, 'POS sale'
  FROM sales_order
) x
ORDER BY tdate, ord, ref;

-- 8. Procurement: the 9 products furthest below reorder level get a request --------
CREATE TEMP TABLE reqpick AS
SELECT t.product_id, t.reorder_level, t.selling_price, i.product_name, i.category, i.brand, i.unit_of_measure,
       row_number() OVER (ORDER BY t.end_stock::numeric / t.reorder_level, t.product_id) AS rn,
       coalesce((SELECT sp.supplier_id FROM supplier_products sp WHERE sp.product_id = t.product_id
                 ORDER BY sp.quoted_price LIMIT 1),
                (SELECT supplier_id FROM suppliers ORDER BY supplier_id LIMIT 1)) AS supplier_id
FROM tgt t JOIN item_master i USING (product_id);
DELETE FROM reqpick WHERE rn > 9;

INSERT INTO procurement_requests (request_number, title, description, status, total_estimate, required_date,
    created_at, updated_at, product_name, quantity, priority, location, reason, approved_at,
    product_id, supplier_id, request_type, category, brand, unit_of_measure)
SELECT 'PR-2026-' || lpad(rn::text, 4, '0'), 'Reorder ' || product_name, 'Stock at or below reorder level',
       CASE WHEN rn <= 5 THEN 'approved' ELSE 'pending' END,
       round(reorder_level * 2 * selling_price * 0.78, 2), date '2026-12-08' + rn::int,
       timestamptz '2026-11-12 10:00+05:30' + rn * interval '2 days',
       timestamptz '2026-11-12 10:00+05:30' + rn * interval '2 days',
       product_name, reorder_level * 2,
       CASE WHEN rn <= 2 THEN 'urgent' WHEN rn <= 6 THEN 'high' ELSE 'medium' END,
       'Varca', 'Low stock', 
       CASE WHEN rn <= 5 THEN timestamptz '2026-11-13 09:00+05:30' + rn * interval '2 days' END,
       product_id, supplier_id, 'reorder', category, brand, unit_of_measure
FROM reqpick ORDER BY rn;

INSERT INTO purchase_orders (po_number, procurement_request_id, supplier_id, status, total_amount, order_date,
    expected_delivery, approved_at, created_at, updated_at, vendor_confirmed_at, vendor_confirmation_status)
SELECT 'PO-2026-' || lpad(right(pr.request_number, 4), 4, '0'), pr.id, pr.supplier_id, 'confirmed', pr.total_estimate,
       (pr.approved_at + interval '1 day')::date, (pr.approved_at + interval '6 days')::date,
       pr.approved_at, pr.approved_at + interval '1 day', pr.approved_at + interval '1 day',
       pr.approved_at + interval '2 days', 'confirmed'
FROM procurement_requests pr WHERE pr.status = 'approved' ORDER BY pr.request_number;

-- 9. One supplier invoice, still processing -----------------------------------------
INSERT INTO invoices (supplier_id, invoice_number, invoice_date, ocr_status, total_amount, uploaded_at,
    validated_by, validated_at, purchase_order_id, po_number_on_bill, due_date, payment_mode,
    subtotal, discount_total, tax_total, grand_total, totals_verified, match_status, matched_at, payment_status)
SELECT po.supplier_id, 'INV-8841', date '2026-12-01', 'validated'::ocr_status, 7434.00, timestamp '2026-12-01 11:00',
       (SELECT user_id FROM users WHERE role = 'manager' ORDER BY user_id LIMIT 1), timestamp '2026-12-01 15:00',
       po.id, po.po_number, date '2026-12-31', 'bank_transfer',
       6300.00, 0, 1134.00, 7434.00, true, 'matched', timestamptz '2026-12-01 15:00+05:30', 'processing'
FROM purchase_orders po ORDER BY po.po_number LIMIT 1;

COMMIT;
