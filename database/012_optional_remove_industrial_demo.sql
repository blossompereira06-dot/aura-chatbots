-- =====================================================================================
-- 012_optional_remove_industrial_demo.sql   (OPTIONAL, for YOUR OWN sandbox database only)
-- The ERP's original seed data (migration 002) is a US *industrial* supplier set: Acme Industrial Supply, etc.
-- Next to the retail demo data it looks odd (the manager bot would list "Acme" next to "FreshFarm").
-- This script deletes everything that is NOT part of the retail demo (011): vendors, purchase orders, lines, goods receipts,
-- evaluations, quotes, requests and inventory rows.
-- DO NOT run it on the team's shared database, or on a database where you added your own vendors/orders.
-- =====================================================================================
BEGIN;
DELETE FROM vendor_ai_scores     WHERE vendor_id::text NOT LIKE 'f1000000%';
DELETE FROM vendor_quotes        WHERE vendor_id::text NOT LIKE 'f1000000%';
DELETE FROM vendor_evaluations   WHERE vendor_id::text NOT LIKE 'f1000000%';
DELETE FROM inventory            WHERE sku NOT IN (SELECT sku FROM products);   -- first: it points at goods receipts
DELETE FROM goods_receipts       WHERE po_id::text    NOT LIKE 'f2000000%';
DELETE FROM po_lines             WHERE po_id::text    NOT LIKE 'f2000000%';
DELETE FROM purchase_orders      WHERE id::text       NOT LIKE 'f2000000%';
DELETE FROM procurement_requests WHERE id::text       NOT LIKE 'f3000000%';
DELETE FROM vendors              WHERE id::text       NOT LIKE 'f1000000%';
COMMIT;
