-- =====================================================================================================
-- shared_db_readonly_checks.sql: READ-ONLY. Safe to run on the team's shared Supabase database.
-- It only runs SELECT: nothing is created, changed or deleted. It returns ONE table of counts and summaries
-- (no names, e-mails, phone numbers or passwords of people). Product and supplier names appear only in the
-- "lowest stock" line.
--
-- HOW TO USE: Supabase -> SQL Editor -> New query -> paste this whole file -> Run. Copy the result
-- (the whole table: use the "Copy" / "Export CSV" button) and send it to the chatbot owner.
-- It tells us which chatbot features can use real data today, and what is missing.
-- =====================================================================================================
WITH latest AS (   -- current stock per product = the newest stock_ledger row
  SELECT DISTINCT ON (product_id) product_id, current_stock
  FROM stock_ledger ORDER BY product_id, transaction_date DESC NULLS LAST, ledger_id DESC
),
stock AS (
  SELECT i.product_id, i.sku, i.product_name, i.reorder_level, l.current_stock
  FROM item_master i LEFT JOIN latest l ON l.product_id = i.product_id
),
low3 AS (
  SELECT string_agg(s.sku || ' ' || s.product_name || ' (' || coalesce(s.current_stock::text, 'no ledger') || '/' || coalesce(s.reorder_level::text, '?') || ')', '; ' ORDER BY s.current_stock NULLS LAST) AS txt
  FROM (SELECT * FROM stock WHERE current_stock IS NOT NULL AND reorder_level IS NOT NULL AND current_stock <= reorder_level
        ORDER BY current_stock LIMIT 3) s
)
SELECT section, metric, value FROM (
  -- 1) how much data is there
  SELECT 10 AS o, '1 rows' AS section, 'users' AS metric, count(*)::text AS value FROM users
  UNION ALL SELECT 10, '1 rows', 'user_profiles',            count(*)::text FROM user_profiles
  UNION ALL SELECT 10, '1 rows', 'customers',                count(*)::text FROM customers
  UNION ALL SELECT 10, '1 rows', 'item_master',              count(*)::text FROM item_master
  UNION ALL SELECT 10, '1 rows', 'stock_ledger',             count(*)::text FROM stock_ledger
  UNION ALL SELECT 10, '1 rows', 'inventory_batches',        count(*)::text FROM inventory_batches
  UNION ALL SELECT 10, '1 rows', 'sales_order (lines)',      count(*)::text FROM sales_order
  UNION ALL SELECT 10, '1 rows', 'payments',                 count(*)::text FROM payments
  UNION ALL SELECT 10, '1 rows', 'delivery_tracking',        count(*)::text FROM delivery_tracking
  UNION ALL SELECT 10, '1 rows', 'suppliers',                count(*)::text FROM suppliers
  UNION ALL SELECT 10, '1 rows', 'supplier_products',        count(*)::text FROM supplier_products
  UNION ALL SELECT 10, '1 rows', 'supplier_order_history',   count(*)::text FROM supplier_order_history
  UNION ALL SELECT 10, '1 rows', 'procurement_requests',     count(*)::text FROM procurement_requests
  UNION ALL SELECT 10, '1 rows', 'purchase_orders',          count(*)::text FROM purchase_orders
  UNION ALL SELECT 10, '1 rows', 'invoices',                 count(*)::text FROM invoices
  UNION ALL SELECT 10, '1 rows', 'demand_forecast',          count(*)::text FROM demand_forecast
  UNION ALL SELECT 10, '1 rows', 'forecast_features',        count(*)::text FROM forecast_features
  UNION ALL SELECT 10, '1 rows', 'ai_chat_logs',             count(*)::text FROM ai_chat_logs
  -- 2) how recent is it
  UNION ALL SELECT 20, '2 dates', 'sales: first to last sale', coalesce(min(sale_date)::date::text, '-') || ' to ' || coalesce(max(sale_date)::date::text, '-') FROM sales_order
  UNION ALL SELECT 20, '2 dates', 'sales: distinct days with sales', count(DISTINCT sale_date::date)::text FROM sales_order
  UNION ALL SELECT 20, '2 dates', 'stock_ledger: first to last', coalesce(min(transaction_date)::date::text, '-') || ' to ' || coalesce(max(transaction_date)::date::text, '-') FROM stock_ledger
  UNION ALL SELECT 20, '2 dates', 'supplier_order_history: first to last order', coalesce(min(order_date)::text, '-') || ' to ' || coalesce(max(order_date)::text, '-') FROM supplier_order_history
  UNION ALL SELECT 20, '2 dates', 'invoices: first to last invoice date', coalesce(min(invoice_date)::text, '-') || ' to ' || coalesce(max(invoice_date)::text, '-') FROM invoices
  -- 3) can we compute revenue?
  UNION ALL SELECT 30, '3 sales quality', 'distinct orders (order_id)', count(DISTINCT order_id)::text FROM sales_order
  UNION ALL SELECT 30, '3 sales quality', 'revenue, all time (sum tot_amt)', coalesce(round(sum(tot_amt))::text, '0') FROM sales_order
  UNION ALL SELECT 30, '3 sales quality', 'revenue, last 30 days', coalesce(round(sum(tot_amt) FILTER (WHERE sale_date >= now() - interval '30 days'))::text, '0') FROM sales_order
  UNION ALL SELECT 30, '3 sales quality', 'lines with empty tot_amt', count(*) FILTER (WHERE tot_amt IS NULL)::text FROM sales_order
  UNION ALL SELECT 30, '3 sales quality', 'lines where tot_amt <> qty x unit_price', count(*) FILTER (WHERE tot_amt IS NOT NULL AND abs(tot_amt - qty_sold * unit_price) > 0.01)::text FROM sales_order
  -- 4) can we answer stock / low-stock questions?
  UNION ALL SELECT 40, '4 stock', 'products in item_master', count(*)::text FROM stock
  UNION ALL SELECT 40, '4 stock', 'products with a stock_ledger row', count(*) FILTER (WHERE current_stock IS NOT NULL)::text FROM stock
  UNION ALL SELECT 40, '4 stock', 'products with a reorder_level', count(*) FILTER (WHERE reorder_level IS NOT NULL)::text FROM stock
  UNION ALL SELECT 40, '4 stock', 'at or below reorder level', count(*) FILTER (WHERE current_stock IS NOT NULL AND reorder_level IS NOT NULL AND current_stock <= reorder_level)::text FROM stock
  UNION ALL SELECT 40, '4 stock', 'out of stock (0 or less)', count(*) FILTER (WHERE current_stock <= 0)::text FROM stock
  UNION ALL SELECT 40, '4 stock', 'lowest 3 (sku name (stock/reorder))', coalesce((SELECT txt FROM low3), '-')
  UNION ALL SELECT 40, '4 stock', 'forecasts: rows with predicted_stockout_days', count(*) FILTER (WHERE predicted_stockout_days IS NOT NULL)::text FROM demand_forecast
  -- 5) payments
  UNION ALL SELECT 50, '5 payments', 'by status (count:amount)', coalesce(string_agg(payment_status || ' ' || n || ':' || round(a), ', '), '-') FROM (SELECT payment_status::text, count(*) n, sum(amount) a FROM payments GROUP BY 1) p
  UNION ALL SELECT 50, '5 payments', 'by method (count)', coalesce(string_agg(payment_method || ' ' || n, ', '), '-') FROM (SELECT payment_method::text, count(*) n FROM payments GROUP BY 1) p
  UNION ALL SELECT 50, '5 payments', 'payment rows whose order_id exists in sales_order', count(*) FILTER (WHERE EXISTS (SELECT 1 FROM sales_order s WHERE s.order_id = p.order_id))::text || ' of ' || count(*) FROM payments p
  -- 6) supplier bills (invoices = what the store owes suppliers)
  UNION ALL SELECT 60, '6 supplier invoices', 'by payment_status (count)', coalesce(string_agg(payment_status || ' ' || n, ', '), '-') FROM (SELECT payment_status, count(*) n FROM invoices GROUP BY 1) p
  UNION ALL SELECT 60, '6 supplier invoices', 'unpaid total (payment_status not paid)', coalesce(round(sum(coalesce(grand_total, total_amount)) FILTER (WHERE lower(payment_status) <> 'paid'))::text, '0') FROM invoices
  UNION ALL SELECT 60, '6 supplier invoices', 'unpaid and past due_date', count(*) FILTER (WHERE lower(payment_status) <> 'paid' AND due_date < current_date)::text FROM invoices
  -- 7) suppliers
  UNION ALL SELECT 70, '7 suppliers', 'by source', coalesce(string_agg(source || ' ' || n, ', '), '-') FROM (SELECT source::text, count(*) n FROM suppliers GROUP BY 1) p
  UNION ALL SELECT 70, '7 suppliers', 'suppliers that have supplier_products', count(DISTINCT supplier_id)::text FROM supplier_products
  UNION ALL SELECT 70, '7 suppliers', 'on-time rate in history (%)', coalesce(round(100.0 * avg(on_time::int), 1)::text, '-') FROM supplier_order_history
  UNION ALL SELECT 70, '7 suppliers', 'quality-issue rate in history (%)', coalesce(round(100.0 * avg(quality_issue::int), 1)::text, '-') FROM supplier_order_history
  -- 8) procurement
  UNION ALL SELECT 80, '8 procurement', 'requests by status', coalesce(string_agg(status || ' ' || n, ', '), '-') FROM (SELECT status, count(*) n FROM procurement_requests GROUP BY 1) p
  UNION ALL SELECT 80, '8 procurement', 'purchase orders by status', coalesce(string_agg(status || ' ' || n, ', '), '-') FROM (SELECT status, count(*) n FROM purchase_orders GROUP BY 1) p
  UNION ALL SELECT 80, '8 procurement', 'PO total, last 30 days', coalesce(round(sum(total_amount) FILTER (WHERE order_date >= current_date - 30))::text, '0') FROM purchase_orders
  -- 9) people (counts only)
  UNION ALL SELECT 90, '9 people (counts only)', 'users by role', coalesce(string_agg(role || ' ' || n, ', '), '-') FROM (SELECT role::text, count(*) n FROM users GROUP BY 1) p
  UNION ALL SELECT 90, '9 people (counts only)', 'user_profiles by role', coalesce(string_agg(role || ' ' || n, ', '), '-') FROM (SELECT role, count(*) n FROM user_profiles GROUP BY 1) p
  UNION ALL SELECT 90, '9 people (counts only)', 'users with an e-mail / with a password hash', count(*) FILTER (WHERE email IS NOT NULL)::text || ' / ' || count(*) FILTER (WHERE password_hash IS NOT NULL) FROM users
  -- 10) cost data (needed for profit) and expenses
  UNION ALL SELECT 100, '10 cost and expenses', 'inventory_batches with unit_cost', count(*) FILTER (WHERE unit_cost IS NOT NULL)::text || ' of ' || count(*) FROM inventory_batches
  UNION ALL SELECT 100, '10 cost and expenses', 'supplier_products with quoted_price', count(*) FILTER (WHERE quoted_price IS NOT NULL)::text || ' of ' || count(*) FROM supplier_products
  UNION ALL SELECT 100, '10 cost and expenses', 'item_master with selling_price', count(*) FILTER (WHERE selling_price IS NOT NULL)::text || ' of ' || count(*) FROM item_master
  UNION ALL SELECT 100, '10 cost and expenses', 'tables that look like expenses / payroll / accounts', coalesce((SELECT string_agg(table_name, ', ') FROM information_schema.tables WHERE table_schema = 'public' AND table_name ~* 'expense|payroll|accounts?|salary|petty|journal'), '-')
  -- 11) can customers be linked to orders?
  UNION ALL SELECT 110, '11 customer links', 'columns named like "customer"', coalesce((SELECT string_agg(table_name || '.' || column_name, ', ') FROM information_schema.columns WHERE table_schema = 'public' AND column_name ~* 'customer'), '-')
  UNION ALL SELECT 110, '11 customer links', 'delivery_tracking rows for sales orders', count(*) FILTER (WHERE reference_type = 'sales_order')::text FROM delivery_tracking
  -- 12) security
  UNION ALL SELECT 120, '12 security', 'tables with row-level security ON', coalesce((SELECT string_agg(tablename, ', ' ORDER BY tablename) FROM pg_tables WHERE schemaname = 'public' AND rowsecurity), '(none)')
  UNION ALL SELECT 120, '12 security', 'number of policies', (SELECT count(*) FROM pg_policies WHERE schemaname = 'public')::text
) x
ORDER BY o, metric;
