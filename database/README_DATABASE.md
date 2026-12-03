> **YOUR OWN SANDBOX ONLY.** Never run `010`, `011`, `012` or `013` on the team's shared Supabase database: they alter shared tables, insert fake data, and `012` DELETES rows. Their table names also differ from the real schema (see `../DATA_MAP.md`). For the shared database use only `shared_db_readonly_checks.sql` (SELECT only).

# Your own AURA database (Supabase / PostgreSQL), step by step

You will build **your own** sandbox database, separate from the team's, so you can work alone now and combine later.
Everything here was tested on a clean PostgreSQL 16 database; the chatbot code was run against it through PostgREST (the same layer Supabase uses).

## What you get
(sandbox data on my guessed table names, useful for demos and for testing the bots while the real data layer is being built)
| Piece | What it is |
|---|---|
| Rhea's ERP tables | vendors, purchase orders, inventory, restock requests, vendor evaluations (her migrations 001-008) |
| `products` | 20 retail products with cost and selling price |
| `sales_orders` + `sales_order_items` | ~1,800 orders over the last 90 days (weekends busier, slow growth, popular items sell more) |
| `expenses`, `customer_invoices` | 3 months of expenses; 8 business invoices (2 overdue) |
| `inventory.reorder_level` | lets the manager bot find low-stock items properly (5 items are deliberately low or out) |
| `public_catalog` (view) | safe shop catalogue for the customer bot: retail price + coarse stock, **no cost prices** |
| `finance_summary(from, to)` | ONE definition of profit used by the dashboard and the chatbot |
| Security rules (RLS) | owner sees finance; manager sees stock/suppliers only; customer sees only their own orders |

All data is **fictional** and dated relative to the day you run it. Profit = revenue - cost of goods sold - operating expenses.

## Step 1: create a free Supabase project
1. Go to supabase.com, sign in, **New project**. Pick a name (e.g. `aura-sandbox`) and a database password (save it somewhere).
2. When it finishes, open **Project Settings -> API**. Copy the **Project URL** and the **anon public** key. (Never use or share the `service_role` key.)

## Step 2: load Rhea's tables (IMPORTANT: this order, not numeric order)
Open her files in VS Code: from your `aura-erp\supabase\migrations` folder, or on GitHub at RheaRods/aura-erp -> supabase/migrations. For each file: copy everything, then in Supabase open **SQL Editor -> New query**, paste, click **Run**, wait for "Success".

Order: **001, 004, 005, 002, 003, 006, 007, 008**

Why: running 001 then 002 fails ("null value in column created_by") because 004 and 005 make those columns optional and must come first. (Tell Rhea; a fresh setup of her repo hits this.)

## Step 3: load the AURA tables and data (files in this `database` folder)
Same method (copy, paste, Run), in this order:
1. `010_dashboard_data.sql`: new tables, security rules, catalogue view, profit function.
2. `011_seed_retail_demo.sql`: retail suppliers, products, stock, purchase orders, 90 days of sales, expenses, invoices.
   Run it **once**: it skips the sales part if sales already exist.
3. *(Optional)* `012_optional_remove_industrial_demo.sql`: removes Rhea's US industrial demo suppliers so only the retail data remains. Only for your own sandbox.

Both 010 and 011 are safe to run twice.

## Step 4: create test users
1. Supabase: **Authentication -> Users -> Add user -> Create new user**, tick **Auto Confirm User**. Create three:
   `owner@demo.test`, `manager@demo.test`, `customer@demo.test` (any password you will remember).
2. Open `013_demo_users_template.sql`. If you used other e-mails, change them in the file. **Run** it.
   It makes the owner an admin, the second a manager, and gives the customer 3 orders. The two small tables it shows at the end confirm it.

## Step 5: look at your data
In Supabase **Table Editor** open `sales_orders`, `products`, `expenses`, `inventory`, `vendors`. Or run this in the SQL Editor:
```sql
select (select count(*) from sales_orders) orders, (select count(*) from products) products,
       (select count(*) from vendors) vendors, (select count(*) from customer_invoices) invoices;
select day, orders, round(revenue) revenue from v_daily_sales order by day desc limit 7;
select product_name, units, round(sales) sales from v_top_products order by sales desc limit 5;
```
(`finance_summary` only answers for a logged-in owner, so it will refuse in the SQL Editor. That is the security rule working.)

## Step 6: try the chatbots on your real data (no login screen needed yet)
1. In `backend\.env` set:
   ```
   AURA_DEMO_MODE=false
   SUPABASE_URL=<your Project URL>
   SUPABASE_ANON_KEY=<your anon public key>
   ```
   and add your frontend address to `CORS_ORIGINS` if it is not there. Restart the backend.
2. Get a login token (backend folder, virtual environment active):
   ```
   python tools\get_token.py owner@demo.test
   ```
   Type the password. It prints `Bearer eyJ...`. It works for about an hour.
3. Open `http://localhost:8000/docs` -> **POST /chat/admin** -> **Try it out**. In the `authorization` box paste the whole `Bearer eyJ...` line. In the body use:
   ```
   { "message": "What is my profit in the last 30 days?" }
   ```
   You should get a real answer from your database (roughly: revenue ~₹5 lakh, net profit a few tens of thousands).
4. Repeat with a manager token on **POST /chat/manager** ("What is running low?") and a customer token on **POST /chat/customer** ("Where is my order?").
5. Security check: with the **manager** token, **/chat/admin** must answer 403; with the customer token you must only ever see that customer's own orders.

## What is NOT done yet
- The owner console in the browser still shows its built-in sample numbers: it has no login and does not read the database yet. Next step: a login screen, then charts that read `v_daily_sales`, `v_top_products` and `finance_summary`.
- Vendor AI scores are empty (they are generated by Rhea's scoring function for a restock request), so the bot says "no AI score yet".
- Demand forecasts and supplier discovery belong to other modules.

## Combining with the team later
Send the team `010_dashboard_data.sql` as a **proposal** (new tables + rules) and `INTEGRATION_CONTEXT.md` / `ERP_API_CONTRACT_FOR_CHATBOTS.md`. `011` is demo data only; do not load it into the shared database unless they want it. If the team's backend becomes Laravel, the tables and the profit definition stay the same; only the chatbot's data layer (`backend/app/erp.py`) changes.

## Notes
- `public_catalog` is a deliberate "security definer" view so shoppers can see safe columns without access to the tables behind it. Supabase's linter may warn about it; that is expected.
- The dashboard helper views use `security_invoker`, which needs PostgreSQL 15+ (Supabase projects have it).
- Real shop data: get permission first, remove personal details, and remember the free Gemini tier may use prompts to improve Google's products.
