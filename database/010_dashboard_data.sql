-- =====================================================================================
-- 010_dashboard_data.sql   (AURA dashboard + chatbot data)
-- Run AFTER Rhea's migrations 001-008 (see README_DATABASE.md for the working order).
-- PROPOSAL: when you combine with the team, send this file to the ERP owner to review.
-- Safe to run twice (uses IF NOT EXISTS / DROP POLICY IF EXISTS).
-- =====================================================================================

-- 1) Reorder level on the existing inventory table. The manager chatbot uses it for "low stock"
--    when present; without it the bot falls back to a simple threshold.
ALTER TABLE inventory ADD COLUMN IF NOT EXISTS reorder_level numeric(12,2);

-- 2) Product master (retail catalogue). Cost price is sensitive: it is NOT exposed to customers.
CREATE TABLE IF NOT EXISTS products (
  id           uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  sku          text UNIQUE NOT NULL,                       -- same key as inventory.sku
  name         text NOT NULL,
  category     text NOT NULL,
  cost_price   numeric(12,2) NOT NULL CHECK (cost_price >= 0),     -- B2B wholesale cost
  retail_price numeric(12,2) NOT NULL CHECK (retail_price >= 0),   -- B2C selling price
  is_active    boolean NOT NULL DEFAULT true,
  created_at   timestamptz NOT NULL DEFAULT now()
);

-- 3) Sales (revenue for the owner dashboard + "where is my order" for customers)
CREATE TABLE IF NOT EXISTS sales_orders (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  order_number    text UNIQUE NOT NULL,
  customer_id     uuid REFERENCES auth.users(id) ON DELETE SET NULL,   -- NULL = walk-in / not linked
  channel         text NOT NULL DEFAULT 'store' CHECK (channel IN ('store', 'app')),
  status          text NOT NULL DEFAULT 'completed' CHECK (status IN ('processing', 'completed', 'cancelled')),
  delivery_status text CHECK (delivery_status IN ('Pending', 'Out for Delivery', 'Delivered')),
  total_amount    numeric(12,2) NOT NULL DEFAULT 0 CHECK (total_amount >= 0),
  created_at      timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_sales_orders_created_at ON sales_orders (created_at);
CREATE INDEX IF NOT EXISTS idx_sales_orders_customer   ON sales_orders (customer_id);

CREATE TABLE IF NOT EXISTS sales_order_items (
  id           uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  order_id     uuid NOT NULL REFERENCES sales_orders(id) ON DELETE CASCADE,
  sku          text NOT NULL,
  product_name text NOT NULL,
  quantity     int  NOT NULL CHECK (quantity > 0),
  unit_price   numeric(12,2) NOT NULL CHECK (unit_price >= 0),
  unit_cost    numeric(12,2) NOT NULL DEFAULT 0 CHECK (unit_cost >= 0),   -- cost at time of sale (for profit)
  line_total   numeric(12,2) GENERATED ALWAYS AS (quantity * unit_price) STORED
);
CREATE INDEX IF NOT EXISTS idx_sales_items_order ON sales_order_items (order_id);

-- 4) Operating expenses and customer invoices (receivables)
CREATE TABLE IF NOT EXISTS expenses (
  id           uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name         text NOT NULL,
  category     text NOT NULL,                              -- Fixed, Payroll, Utilities, Operations, Marketing
  amount       numeric(12,2) NOT NULL CHECK (amount >= 0),
  expense_date date NOT NULL DEFAULT CURRENT_DATE,
  created_at   timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_expenses_date ON expenses (expense_date);

CREATE TABLE IF NOT EXISTS customer_invoices (
  id             uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  invoice_number text UNIQUE NOT NULL,
  customer_name  text NOT NULL,
  amount         numeric(12,2) NOT NULL CHECK (amount >= 0),
  invoice_date   date NOT NULL DEFAULT CURRENT_DATE,
  due_date       date,
  status         text NOT NULL DEFAULT 'due' CHECK (status IN ('due', 'overdue', 'paid')),
  created_at     timestamptz NOT NULL DEFAULT now()
);

-- 5) Row Level Security (same style as the ERP's policies; uses its public.current_user_role())
ALTER TABLE products           ENABLE ROW LEVEL SECURITY;
ALTER TABLE sales_orders       ENABLE ROW LEVEL SECURITY;
ALTER TABLE sales_order_items  ENABLE ROW LEVEL SECURITY;
ALTER TABLE expenses           ENABLE ROW LEVEL SECURITY;
ALTER TABLE customer_invoices  ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "staff_read_products" ON products;
CREATE POLICY "staff_read_products" ON products FOR SELECT TO authenticated
  USING (public.current_user_role() IN ('admin', 'manager'));

DROP POLICY IF EXISTS "own_or_admin_read_orders" ON sales_orders;
CREATE POLICY "own_or_admin_read_orders" ON sales_orders FOR SELECT TO authenticated
  USING (customer_id = auth.uid() OR public.current_user_role() = 'admin');

DROP POLICY IF EXISTS "own_or_admin_read_order_items" ON sales_order_items;
CREATE POLICY "own_or_admin_read_order_items" ON sales_order_items FOR SELECT TO authenticated
  USING (EXISTS (SELECT 1 FROM sales_orders o WHERE o.id = order_id
                 AND (o.customer_id = auth.uid() OR public.current_user_role() = 'admin')));

DROP POLICY IF EXISTS "admin_read_expenses" ON expenses;
CREATE POLICY "admin_read_expenses" ON expenses FOR SELECT TO authenticated
  USING (public.current_user_role() = 'admin');

DROP POLICY IF EXISTS "admin_read_invoices" ON customer_invoices;
CREATE POLICY "admin_read_invoices" ON customer_invoices FOR SELECT TO authenticated
  USING (public.current_user_role() = 'admin');

-- No INSERT/UPDATE/DELETE policies on purpose: the demo data is loaded by the database owner, and the chatbots
-- are read-only. The ERP/B2C owners add write policies when they build the screens that write these tables.

GRANT SELECT ON products, sales_orders, sales_order_items, expenses, customer_invoices TO authenticated;

-- 6) Safe public catalogue for the customer chatbot: retail price + coarse stock only (NO cost, NO exact quantity).
--    Deliberately a definer view (runs as its owner) so shoppers can see it without access to products/inventory.
CREATE OR REPLACE VIEW public_catalog AS
SELECT p.name, p.category, p.retail_price, p.is_active,
       CASE WHEN COALESCE(i.quantity_on_hand, 0) <= 0 THEN 'out_of_stock'
            WHEN i.reorder_level IS NOT NULL AND i.quantity_on_hand <= i.reorder_level THEN 'low_stock'
            ELSE 'in_stock' END AS stock_status
FROM products p
LEFT JOIN inventory i ON i.sku = p.sku;
GRANT SELECT ON public_catalog TO anon, authenticated;

-- 7) Dashboard helpers (run with the CALLER's permissions, so RLS still applies)
CREATE OR REPLACE VIEW v_daily_sales WITH (security_invoker = true) AS
SELECT created_at::date AS day, count(*) AS orders, sum(total_amount) AS revenue
FROM sales_orders WHERE status <> 'cancelled'
GROUP BY created_at::date;

CREATE OR REPLACE VIEW v_top_products WITH (security_invoker = true) AS
SELECT i.sku, i.product_name, sum(i.quantity) AS units, sum(i.line_total) AS sales
FROM sales_order_items i JOIN sales_orders o ON o.id = i.order_id
WHERE o.status <> 'cancelled'
GROUP BY i.sku, i.product_name;

GRANT SELECT ON v_daily_sales, v_top_products TO authenticated;

-- One consistent definition of profit for the dashboard AND the chatbot:
--   gross_profit = revenue - cost of goods sold (qty x unit_cost at time of sale)
--   net_profit   = gross_profit - operating expenses
-- Supplier purchases are NOT subtracted again: their cost is already in COGS (otherwise it is counted twice).
--
-- Two functions:
--   finance_summary_core(from, to)  the calculation, NO permission check. App users (anon/authenticated) cannot call it.
--                                   The ERP's own backend (e.g. Laravel, connecting as the database owner) calls it AFTER it has
--                                   checked the user's role itself.
--   finance_summary(from, to)       what the Supabase login path calls: admins only (role read from the logged-in user).
CREATE OR REPLACE FUNCTION public.finance_summary_core(p_from date, p_to date)
RETURNS TABLE (revenue numeric, cogs numeric, gross_profit numeric, expenses numeric, net_profit numeric,
               orders bigint, procurement_spend numeric)
LANGUAGE sql STABLE AS $$
  WITH s AS (
    SELECT coalesce(sum(i.line_total), 0) AS rev, coalesce(sum(i.quantity * i.unit_cost), 0) AS cost,
           count(DISTINCT o.id) AS n
    FROM sales_orders o JOIN sales_order_items i ON i.order_id = o.id
    WHERE o.status <> 'cancelled' AND o.created_at >= p_from AND o.created_at < (p_to + 1)),
  e AS (SELECT coalesce(sum(amount), 0) AS exp FROM expenses WHERE expense_date BETWEEN p_from AND p_to),
  p AS (SELECT coalesce(sum(total_amount), 0) AS spend FROM purchase_orders
        WHERE status IN ('sent', 'partially_received', 'received', 'closed') AND order_date BETWEEN p_from AND p_to)
  SELECT s.rev, s.cost, s.rev - s.cost, e.exp, s.rev - s.cost - e.exp, s.n, p.spend FROM s, e, p;
$$;
REVOKE ALL ON FUNCTION public.finance_summary_core(date, date) FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.finance_summary(p_from date, p_to date)
RETURNS TABLE (revenue numeric, cogs numeric, gross_profit numeric, expenses numeric, net_profit numeric,
               orders bigint, procurement_spend numeric)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF public.current_user_role() IS DISTINCT FROM 'admin' THEN
    RAISE EXCEPTION 'finance_summary is for admins only' USING ERRCODE = '42501';
  END IF;
  RETURN QUERY SELECT * FROM public.finance_summary_core(p_from, p_to);
END $$;
REVOKE ALL ON FUNCTION public.finance_summary(date, date) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.finance_summary(date, date) TO authenticated;
