# Run AURA on your own Supabase sandbox database

Use this with a NEW Supabase project of your own (never the team's shared one).

## 1. Build the database (once)
In the new project: SQL Editor -> New query -> paste each file -> Run, in this order:
1. `database/020_schema_from_erp.sql`   (39 real tables, no data)
2. `database/021_rhea_supplier_seed.sql` (Rhea's supplier seed, unchanged)
3. `database/022_seed_sales_stock_procurement.sql` (invented sales, stock, procurement)

Check: run `database/shared_db_readonly_checks.sql`. Expect 59 products, 52 batches, about 10,000 sales
lines, 11 products at or below reorder level, 2 out of stock, 9 procurement requests, 5 purchase orders.

## 2. Connect the backend
Supabase dashboard -> Connect -> copy the **Session pooler** connection string and put your database
password in it (URL-encode special characters: `@` becomes `%40`). Then in `backend/.env`:

    AURA_DEMO_MODE=false
    ERP_PROVIDER=postgres
    SUPABASE_DB_URL=postgresql://postgres.<project-ref>:<PASSWORD>@<pooler-host>:5432/postgres
    AURA_SANDBOX=true
    CORS_ORIGINS=http://localhost:5173
    GEMINI_API_KEY=<your key>

`.env` stays out of GitHub. `AURA_SANDBOX=true` skips login and labels answers "(Demo data)"; the backend
refuses to start with it if CORS_ORIGINS is not localhost.

## 3. Run
    cd backend
    pip install -r requirements.txt
    python -m pytest -q                      # 49 old tests + login tests; DB tests are skipped
    uvicorn app.main:app --reload --port 8002
    # open http://localhost:8002/health  -> "erp_provider": "postgres", "sandbox": true

To also run the database tests: set `AURA_TEST_DB_URL` to the same connection string, then
`python -m pytest tests/test_postgres.py -q`.

Frontend (`frontend/.env`): `VITE_AURA_API_URL=http://localhost:8002`, then `npm run dev`.

## What the bots can answer from this database
- Revenue and order count for a period (`sales_order`); the answer says when the period runs past the newest sale.
- Stock level and low stock, using each item's reorder level and the newest `stock_ledger` balance.
- Suppliers, supplier performance (rating, on-time %, quality-issue %), procurement spend, open purchase orders,
  pending restock requests, customer product search.
- NOT available (the bot says so): expenses, profit, receivables, customer orders, forecasts.

## Switching to the team's real database later
Same table names, so no code change: use a SELECT-only database role and its connection string
(ask Rhea first), or use `ERP_PROVIDER=laravel` once the Laravel read endpoints and login exist.
For anything that is not localhost, set `AURA_SANDBOX=false` and use real logins.
