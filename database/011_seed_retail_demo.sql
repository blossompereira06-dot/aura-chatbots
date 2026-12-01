-- =====================================================================================
-- 011_seed_retail_demo.sql   (DEMO / FICTIONAL data for a small retail store)
-- Run AFTER 010_dashboard_data.sql. Safe to run twice: it skips anything already loaded.
-- All names, phones, e-mails and amounts are made up. Dates are relative to TODAY, so the
-- charts always show "the last 90 days" no matter when you run it.
-- =====================================================================================

-- ---------- 1) Retail suppliers (Rhea's seed only has US industrial suppliers) ----------
INSERT INTO vendors (id, name, source_type, email, phone, address, payment_terms, rating, status, is_verified) VALUES
 ('f1000000-0000-0000-0000-000000000001', 'FreshFarm Distributors', 'existing', 'orders@freshfarm.example.com', '+91 90000 00001', 'Industrial Estate, Margao, Goa', 'Net 30', 4.6, 'active', true),
 ('f1000000-0000-0000-0000-000000000002', 'Sunrise FMCG',           'existing', 'sales@sunrisefmcg.example.com', '+91 90000 00002', 'Fatorda, Goa',                  'Net 15', 4.1, 'active', true),
 ('f1000000-0000-0000-0000-000000000003', 'Kohinoor Beverages',     'existing', 'orders@kohinoorbev.example.com','+91 90000 00003', 'Verna, Goa',                    'Net 30', 4.3, 'active', true),
 ('f1000000-0000-0000-0000-000000000004', 'CleanCo Supplies',       'existing', 'hello@cleanco.example.com',     '+91 90000 00004', 'Ponda, Goa',                    'Advance', 3.7, 'active', true),
 ('f1000000-0000-0000-0000-000000000005', 'Urban Stationers',       'existing', 'sales@urbanstat.example.com',   '+91 90000 00005', 'Panaji, Goa',                   'Net 30', 4.0, 'active', true)
ON CONFLICT (id) DO NOTHING;

DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM vendor_evaluations WHERE vendor_id::text LIKE 'f1000000%') THEN
    INSERT INTO vendor_evaluations (vendor_id, quality_score, delivery_score, cost_score, comments, evaluation_date)
    SELECT v.vid::uuid, q, d, c, 'demo evaluation', CURRENT_DATE - ago
    FROM (VALUES
      ('f1000000-0000-0000-0000-000000000001', 5, 4, 4, 70), ('f1000000-0000-0000-0000-000000000001', 4, 5, 4, 40), ('f1000000-0000-0000-0000-000000000001', 5, 4, 3, 12),
      ('f1000000-0000-0000-0000-000000000002', 4, 4, 4, 65), ('f1000000-0000-0000-0000-000000000002', 4, 3, 5, 33), ('f1000000-0000-0000-0000-000000000002', 4, 4, 4, 9),
      ('f1000000-0000-0000-0000-000000000003', 4, 4, 4, 58), ('f1000000-0000-0000-0000-000000000003', 5, 4, 3, 21),
      ('f1000000-0000-0000-0000-000000000004', 3, 2, 4, 52), ('f1000000-0000-0000-0000-000000000004', 4, 2, 4, 26), ('f1000000-0000-0000-0000-000000000004', 3, 3, 4, 7),
      ('f1000000-0000-0000-0000-000000000005', 4, 4, 4, 47), ('f1000000-0000-0000-0000-000000000005', 4, 3, 4, 15)
    ) AS v(vid, q, d, c, ago);
  END IF;
END $$;

-- ---------- 2) Products + stock (20 items) ----------
INSERT INTO products (sku, name, category, cost_price, retail_price) VALUES
 ('GR-1001', 'Basmati Rice 5kg',       'Grocery',       520, 640), ('GR-1002', 'Toor Dal 1kg',          'Grocery',       135, 165),
 ('GR-1003', 'Sunflower Oil 1L',       'Grocery',       120, 148), ('GR-1004', 'Sugar 1kg',             'Grocery',        38,  46),
 ('GR-1005', 'Atta (Wheat Flour) 5kg', 'Grocery',       205, 245), ('GR-1006', 'Iodised Salt 1kg',      'Grocery',        17,  22),
 ('BV-2001', 'Masala Chai 500g',       'Beverages',     205, 260), ('BV-2002', 'Cold Coffee 200ml',     'Beverages',      45,  60),
 ('BV-2003', 'Mango Juice 1L',         'Beverages',      68,  85), ('BV-2004', 'Mineral Water 1L',      'Beverages',      12,  20),
 ('HH-3001', 'Dish Wash Gel 750ml',    'Household',     105, 135), ('HH-3002', 'Detergent Powder 2kg',  'Household',     245, 310),
 ('HH-3003', 'Floor Cleaner 1L',       'Household',     118, 150), ('PC-4001', 'Herbal Shampoo 340ml',  'Personal Care', 215, 285),
 ('PC-4002', 'Bathing Soap (4 pack)',  'Personal Care',  98, 128), ('PC-4003', 'Toothpaste 150g',       'Personal Care',  62,  82),
 ('ST-5001', 'Notebook A4 (6 pack)',   'Stationery',    185, 240), ('ST-5002', 'Gel Pens (10 pack)',    'Stationery',     52,  72),
 ('SN-6001', 'Salted Peanuts 200g',    'Snacks',         36,  50), ('SN-6002', 'Potato Chips 150g',     'Snacks',         32,  45)
ON CONFLICT (sku) DO NOTHING;

-- stock on hand + reorder level (five items are deliberately low / out so the manager bot has something to find)
INSERT INTO inventory (sku, product_name, quantity_on_hand, reorder_level, location)
SELECT p.sku, p.name, s.qty, s.reorder, 'Main store'
FROM products p JOIN (VALUES
 ('GR-1001', 86, 20), ('GR-1002', 14, 25), ('GR-1003', 52, 30), ('GR-1004', 120, 40), ('GR-1005', 70, 25), ('GR-1006', 95, 30),
 ('BV-2001',  0, 15), ('BV-2002', 140, 60), ('BV-2003', 58, 30), ('BV-2004', 200, 80), ('HH-3001',  8, 20), ('HH-3002', 64, 25),
 ('HH-3003', 41, 15), ('PC-4001', 33, 15), ('PC-4002', 77, 30), ('PC-4003', 88, 30), ('ST-5001', 47, 20), ('ST-5002',  9, 15),
 ('SN-6001', 66, 25), ('SN-6002', 90, 35)) AS s(sku, qty, reorder) ON s.sku = p.sku
ON CONFLICT (sku) DO UPDATE SET product_name = EXCLUDED.product_name, quantity_on_hand = EXCLUDED.quantity_on_hand,
                                reorder_level = EXCLUDED.reorder_level, location = EXCLUDED.location;

-- ---------- 3) Purchase orders + lines (no creator needed: Rhea's migration 004 made created_by optional) ----------
INSERT INTO purchase_orders (id, po_number, vendor_id, status, order_date, expected_delivery) VALUES
 ('f2000000-0000-0000-0000-000000000001', 'PO-2026-1001', 'f1000000-0000-0000-0000-000000000001', 'received',           CURRENT_DATE - 55, CURRENT_DATE - 48),
 ('f2000000-0000-0000-0000-000000000002', 'PO-2026-1002', 'f1000000-0000-0000-0000-000000000002', 'received',           CURRENT_DATE - 42, CURRENT_DATE - 38),
 ('f2000000-0000-0000-0000-000000000003', 'PO-2026-1003', 'f1000000-0000-0000-0000-000000000003', 'received',           CURRENT_DATE - 30, CURRENT_DATE - 26),
 ('f2000000-0000-0000-0000-000000000004', 'PO-2026-1004', 'f1000000-0000-0000-0000-000000000001', 'received',           CURRENT_DATE - 18, CURRENT_DATE - 13),
 ('f2000000-0000-0000-0000-000000000005', 'PO-2026-1005', 'f1000000-0000-0000-0000-000000000004', 'sent',               CURRENT_DATE - 6,  CURRENT_DATE + 3),
 ('f2000000-0000-0000-0000-000000000006', 'PO-2026-1006', 'f1000000-0000-0000-0000-000000000005', 'partially_received', CURRENT_DATE - 9,  CURRENT_DATE - 1),
 ('f2000000-0000-0000-0000-000000000007', 'PO-2026-1007', 'f1000000-0000-0000-0000-000000000001', 'draft',              CURRENT_DATE - 1,  CURRENT_DATE + 7),
 ('f2000000-0000-0000-0000-000000000008', 'PO-2026-1008', 'f1000000-0000-0000-0000-000000000002', 'cancelled',          CURRENT_DATE - 25, NULL)
ON CONFLICT (id) DO NOTHING;

INSERT INTO po_lines (po_id, line_number, item_description, quantity, unit_price, received_quantity)
SELECT l.po::uuid, l.n, l.item, l.qty, l.price, l.recv
FROM (VALUES
 ('f2000000-0000-0000-0000-000000000001', 1, 'Basmati Rice 5kg', 480, 520, 480), ('f2000000-0000-0000-0000-000000000001', 2, 'Toor Dal 1kg', 600, 135, 600), ('f2000000-0000-0000-0000-000000000001', 3, 'Sugar 1kg', 800, 38, 800),
 ('f2000000-0000-0000-0000-000000000002', 1, 'Detergent Powder 2kg', 320, 245, 320), ('f2000000-0000-0000-0000-000000000002', 2, 'Dish Wash Gel 750ml', 400, 105, 400), ('f2000000-0000-0000-0000-000000000002', 3, 'Bathing Soap (4 pack)', 480, 98, 480),
 ('f2000000-0000-0000-0000-000000000003', 1, 'Mineral Water 1L', 2400, 12, 2400), ('f2000000-0000-0000-0000-000000000003', 2, 'Mango Juice 1L', 480, 68, 480), ('f2000000-0000-0000-0000-000000000003', 3, 'Cold Coffee 200ml', 960, 45, 960), ('f2000000-0000-0000-0000-000000000003', 4, 'Masala Chai 500g', 240, 205, 240),
 ('f2000000-0000-0000-0000-000000000004', 1, 'Sunflower Oil 1L', 600, 120, 600), ('f2000000-0000-0000-0000-000000000004', 2, 'Atta (Wheat Flour) 5kg', 400, 205, 400), ('f2000000-0000-0000-0000-000000000004', 3, 'Iodised Salt 1kg', 600, 17, 600),
 ('f2000000-0000-0000-0000-000000000005', 1, 'Floor Cleaner 1L', 320, 118, 0), ('f2000000-0000-0000-0000-000000000005', 2, 'Dish Wash Gel 750ml', 480, 105, 0),
 ('f2000000-0000-0000-0000-000000000006', 1, 'Notebook A4 (6 pack)', 240, 185, 120), ('f2000000-0000-0000-0000-000000000006', 2, 'Gel Pens (10 pack)', 600, 52, 600),
 ('f2000000-0000-0000-0000-000000000007', 1, 'Toor Dal 1kg', 800, 135, 0), ('f2000000-0000-0000-0000-000000000007', 2, 'Basmati Rice 5kg', 320, 520, 0),
 ('f2000000-0000-0000-0000-000000000008', 1, 'Potato Chips 150g', 1200, 32, 0)
) AS l(po, n, item, qty, price, recv)
WHERE NOT EXISTS (SELECT 1 FROM po_lines x WHERE x.po_id = l.po::uuid AND x.line_number = l.n);

UPDATE purchase_orders po SET total_amount = t.total
FROM (SELECT po_id, sum(line_total) AS total FROM po_lines GROUP BY po_id) t
WHERE t.po_id = po.id AND po.id::text LIKE 'f2000000%';

-- restock requests (what the manager bot lists as "pending")
INSERT INTO procurement_requests (id, request_number, title, description, vendor_id, status, total_estimate, required_date) VALUES
 ('f3000000-0000-0000-0000-000000000001', 'REQ-2026-1101', 'Restock dal, oil and dish wash', 'Three items below reorder level', 'f1000000-0000-0000-0000-000000000001', 'pending',  38500, CURRENT_DATE + 5),
 ('f3000000-0000-0000-0000-000000000002', 'REQ-2026-1102', 'Beverage restock before the weekend', 'Masala chai is out of stock',   'f1000000-0000-0000-0000-000000000003', 'pending',  21300, CURRENT_DATE + 3),
 ('f3000000-0000-0000-0000-000000000003', 'REQ-2026-1103', 'Stationery top-up',                  'Gel pens are low',            'f1000000-0000-0000-0000-000000000005', 'approved',  9800, CURRENT_DATE + 10)
ON CONFLICT (id) DO NOTHING;

-- ---------- 4) 90 days of sales ----------
DO $$
DECLARE
  d int; n int; i int; k int; oid uuid; ts timestamptz; tot numeric; ono int := 1000;
  p record; qty int; ch text; st text; ds text;
BEGIN
  IF EXISTS (SELECT 1 FROM sales_orders) THEN
    RAISE NOTICE 'sales_orders already has data: skipping the sales seed'; RETURN;
  END IF;
  PERFORM setseed(0.37);                                   -- same "random" data every run
  CREATE TEMP TABLE _w ON COMMIT DROP AS
    SELECT * FROM (VALUES ('GR-1001',9),('GR-1002',8),('GR-1003',8),('GR-1004',9),('GR-1005',7),('GR-1006',6),('BV-2001',6),('BV-2002',8),
                          ('BV-2003',6),('BV-2004',10),('HH-3001',5),('HH-3002',6),('HH-3003',4),('PC-4001',5),('PC-4002',7),('PC-4003',7),
                          ('ST-5001',3),('ST-5002',3),('SN-6001',5),('SN-6002',8)) v(sku, w);
  FOR d IN REVERSE 89..0 LOOP
    -- ~18-24 orders a day: weekend boost + slow growth over the 90 days
    n := 15 + floor(random() * 5)::int + (89 - d) / 30 + CASE WHEN extract(dow FROM CURRENT_DATE - d) IN (0, 6) THEN 8 ELSE 0 END;
    FOR i IN 1..n LOOP
      IF d = 0 THEN   -- today: a random time between midnight and now (so no future-dated or identical timestamps)
        ts := now() - make_interval(secs => floor(random() * greatest(extract(epoch FROM (now() - CURRENT_DATE::timestamptz))::int - 120, 60)));
      ELSE
        ts := ((CURRENT_DATE - d)::timestamp + make_interval(hours => 9 + floor(random() * 12)::int,
                                                             mins  => floor(random() * 60)::int))::timestamptz;
      END IF;
      ono := ono + 1; oid := gen_random_uuid();
      ch  := CASE WHEN random() < 0.35 THEN 'app' ELSE 'store' END;
      st  := CASE WHEN random() < 0.03 THEN 'cancelled' ELSE 'completed' END;
      ds  := NULL;
      IF ch = 'app' THEN
        ds := 'Delivered';
        IF d = 0 THEN ds := (ARRAY['Pending', 'Out for Delivery'])[1 + floor(random() * 2)::int];
                      IF st <> 'cancelled' THEN st := 'processing'; END IF; END IF;
      END IF;
      INSERT INTO sales_orders (id, order_number, channel, status, delivery_status, created_at)
      VALUES (oid, 'ORD-' || ono, ch, st, ds, ts);
      tot := 0;
      FOR k IN 1..(1 + floor(random() * 4)::int) LOOP
        SELECT pr.sku, pr.name, pr.retail_price, pr.cost_price INTO p
        FROM products pr JOIN _w ON _w.sku = pr.sku
        ORDER BY -ln(1 - random()) / _w.w LIMIT 1;        -- weighted pick: popular items sell more often
        qty := 1 + floor(random() * 3)::int;
        INSERT INTO sales_order_items (order_id, sku, product_name, quantity, unit_price, unit_cost)
        VALUES (oid, p.sku, p.name, qty, p.retail_price, p.cost_price);
        tot := tot + qty * p.retail_price;
      END LOOP;
      UPDATE sales_orders SET total_amount = tot WHERE id = oid;
    END LOOP;
  END LOOP;
END $$;

-- ---------- 5) Expenses: this month and the previous two (future-dated ones are skipped) ----------
INSERT INTO expenses (name, category, amount, expense_date)
SELECT e.name, e.category, e.amount, (date_trunc('month', CURRENT_DATE) - make_interval(months => m) + make_interval(days => e.day - 1))::date
FROM generate_series(0, 2) AS m,
     (VALUES ('Shop rent',           'Fixed',      18000, 1),  ('Staff salaries',    'Payroll',    42000, 28),
             ('Electricity',         'Utilities',   6500, 10), ('Packaging & bags',  'Operations',  2400, 15),
             ('Local marketing',     'Marketing',   3000, 20)) AS e(name, category, amount, day)
WHERE (date_trunc('month', CURRENT_DATE) - make_interval(months => m) + make_interval(days => e.day - 1))::date <= CURRENT_DATE
  AND NOT EXISTS (SELECT 1 FROM expenses);

-- ---------- 6) Customer invoices (business customers) ----------
INSERT INTO customer_invoices (invoice_number, customer_name, amount, invoice_date, due_date, status)
SELECT * FROM (VALUES
 ('INV-3301', 'Sea Breeze Caterers',  24500, CURRENT_DATE - 20, CURRENT_DATE + 10, 'due'),
 ('INV-3302', 'Margao Cafe',          18200, CURRENT_DATE - 50, CURRENT_DATE - 20, 'overdue'),
 ('INV-3303', 'Kiran Events',         31000, CURRENT_DATE - 45, CURRENT_DATE - 15, 'paid'),
 ('INV-3304', 'Hotel Palm Grove',     42800, CURRENT_DATE - 38, CURRENT_DATE - 8,  'paid'),
 ('INV-3305', 'Coastal Tiffin Co',     9600, CURRENT_DATE - 12, CURRENT_DATE + 18, 'due'),
 ('INV-3306', 'Fatorda Mess',         15400, CURRENT_DATE - 62, CURRENT_DATE - 32, 'overdue'),
 ('INV-3307', 'Beachside Bakery',     12800, CURRENT_DATE - 30, CURRENT_DATE,      'due'),
 ('INV-3308', 'St. Joseph School',    27300, CURRENT_DATE - 70, CURRENT_DATE - 40, 'paid')
) AS v(invoice_number, customer_name, amount, invoice_date, due_date, status)
ON CONFLICT (invoice_number) DO NOTHING;
