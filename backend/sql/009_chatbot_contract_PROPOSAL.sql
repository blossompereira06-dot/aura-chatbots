-- PROPOSAL for the ERP owner (Rhea) to review/adapt. NOT applied automatically.
-- The chatbots need these to answer revenue / expense / receivable / customer-order questions.
-- Column names live in ONE place on our side (backend/app/erp.py -> SCHEMA), so renames are cheap.
-- Until these exist, the finance bot answers "that data isn't connected yet" instead of guessing.

-- 1) Operating expenses (admin finance bot)
CREATE TABLE IF NOT EXISTS expenses (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name text NOT NULL,
  category text NOT NULL,                 -- Fixed, Payroll, Utilities, Operations, Marketing
  amount numeric(12,2) NOT NULL CHECK (amount >= 0),
  expense_date date NOT NULL DEFAULT CURRENT_DATE,
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE expenses ENABLE ROW LEVEL SECURITY;
CREATE POLICY "admin_read_expenses" ON expenses FOR SELECT TO authenticated
  USING (public.current_user_role() = 'admin');

-- 2) Customer invoices / receivables (admin finance bot)
CREATE TABLE IF NOT EXISTS customer_invoices (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  invoice_number text UNIQUE NOT NULL,
  customer_name text NOT NULL,
  amount numeric(12,2) NOT NULL CHECK (amount >= 0),
  due_date date,
  status text NOT NULL DEFAULT 'due' CHECK (status IN ('due','overdue','paid')),
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE customer_invoices ENABLE ROW LEVEL SECURITY;
CREATE POLICY "admin_read_invoices" ON customer_invoices FOR SELECT TO authenticated
  USING (public.current_user_role() = 'admin');

-- 3) B2C sales orders (revenue for admin bot; "where is my order" for customer bot)
--    Owned by the B2C/ERP owners - listing only what the chatbots READ.
--    Needed: order_number, customer_id (= auth.users.id), status, total_amount, created_at, delivery_status
--    Required RLS: a customer can SELECT only rows where customer_id = auth.uid();
--                  admins can SELECT all rows.
--    e.g.
-- CREATE POLICY "customer_reads_own_orders" ON sales_orders FOR SELECT TO authenticated
--   USING (customer_id = auth.uid() OR public.current_user_role() = 'admin');

-- 4) Safe public catalogue for the customer bot: retail price + coarse stock only.
--    NEVER expose wholesale cost or exact quantities. Adapt the source table/columns to the real products table.
-- CREATE VIEW public_catalog AS
--   SELECT name, category, retail_price, is_active,
--          CASE WHEN stock_qty = 0 THEN 'out_of_stock'
--               WHEN stock_qty <= reorder_level THEN 'low_stock' ELSE 'in_stock' END AS stock_status
--   FROM products;
-- GRANT SELECT ON public_catalog TO anon, authenticated;
