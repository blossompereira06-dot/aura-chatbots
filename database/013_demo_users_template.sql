-- =====================================================================================
-- 013_demo_users_template.sql   (TEMPLATE: edit the 3 e-mails, then run it AFTER you created the users)
-- 1) In Supabase: Authentication -> Users -> "Add user" (tick "Auto Confirm User") for:
--       an owner, a manager and a customer (use any e-mails and passwords you like, e.g. owner@demo.test)
--    The ERP's trigger (migration 008) automatically creates a profile row for each new user.
-- 2) Put those three e-mails below and run this file in the SQL Editor.
-- =====================================================================================
UPDATE user_profiles SET role = 'admin'   WHERE id = (SELECT id FROM auth.users WHERE email = 'owner@demo.test');
UPDATE user_profiles SET role = 'manager' WHERE id = (SELECT id FROM auth.users WHERE email = 'manager@demo.test');

-- give the customer 3 app orders so "Where is my order?" has something to find
UPDATE sales_orders SET customer_id = (SELECT id FROM auth.users WHERE email = 'customer@demo.test')
WHERE order_number IN (SELECT order_number FROM sales_orders WHERE channel = 'app' ORDER BY created_at DESC LIMIT 3);

-- check it worked (you should see the roles, and 3 orders for the customer)
SELECT u.email, p.role FROM auth.users u JOIN user_profiles p ON p.id = u.id ORDER BY u.email;
SELECT o.order_number, o.status, o.delivery_status, u.email FROM sales_orders o JOIN auth.users u ON u.id = o.customer_id;
