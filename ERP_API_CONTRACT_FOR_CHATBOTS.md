> **STATUS: DRAFT / ON HOLD.** Written before the real database was reviewed. The real schema differs (see `DATA_MAP.md`). Do not start implementing this yet; a corrected version follows the data check.

# ERP API Contract Needed by the AURA Chatbots

**Audience:** the teammate building the Laravel backend (and their AI assistant).
**Purpose:** the AURA chatbots (Python/FastAPI) only READ ERP data, over REST. If the Laravel API provides the endpoints below,
the chatbots can switch to it by changing one file (`backend/app/erp.py`). If you already have endpoints, send the URLs and example
JSON instead, and the chatbot side will adapt to yours.

## Conventions (so the bots can tell "not built yet" from "not found")
- A route that does not exist -> HTTP 404 with Laravel's own message (`The route api/... could not be found.`): the bots say "not connected yet".
- A record that does not exist or is not the caller's -> 404 with a different message (e.g. `No query results for model ...`).
- 401 = missing/invalid token; 403 = valid token, wrong role. Responses may be plain JSON or `{"data": ...}` wrapped.
- Query parameters used: `from`, `to`, `q`, `category`, `limit`, `status`, `max_quantity`, `name`.

## Ground rules
- **Read-only (GET).** The chatbots never write to the ERP.
- **Auth:** `Authorization: Bearer <token>` (Laravel Sanctum or similar). The chatbot forwards the logged-in user's token.
- **Identity comes from the token, never from a URL/query parameter.** Customer endpoints (`/me/...`) must return only the token owner's data.
- **Roles are enforced by Laravel.** Finance endpoints: admin/owner only (403 otherwise). Stock/supplier endpoints: manager and admin. Catalogue: public or any logged-in user.
- **Never expose** wholesale cost, exact stock quantities (catalogue shows `in_stock | low_stock | out_of_stock`), other customers' data, passwords, tokens.
- **Format:** JSON, UTF-8, dates ISO `YYYY-MM-DD`, money as plain numbers in rupees (no currency symbols or commas). Errors: `{ "message": "..." }` with a proper HTTP status (401, 403, 404, 422).
- **Dev ports:** `php artisan serve` also uses port 8000. The chatbot backend is therefore run on **8001** when Laravel is on 8000.

## Endpoints

### Login (Laravel Sanctum personal access tokens: Bearer tokens, not cookies)
`POST /api/login` body `{ "email": "...", "password": "..." }` -> `{ "token": "<plain text token>", "user": { "id": 1, "name": "...", "email": "...", "role": "admin" } }`
Wrong credentials -> **422** `{ "message": "The provided credentials are incorrect." }`. `POST /api/logout` (with the token) revokes it.

### Identity
`GET /api/me` → `{ "id": "42", "role": "admin" }`  (roles: admin, manager, buyer, customer)
Today's Supabase tables behind these: `inventory`, `vendors`, `vendor_evaluations`, `vendor_ai_scores`, `procurement_requests` (all exist).

### Finance (admin only)
`GET /api/finance/procurement?from=2026-11-01&to=2026-11-28`
Spend on purchase orders with status sent / partially_received / received / closed (exclude draft and cancelled).
```json
{ "total": 438700.00, "po_count": 6,
  "by_vendor": [ { "vendor": "FreshFarm Distributors", "total": 183700.00, "po_count": 2 } ],
  "basis": "POs with status sent/partially_received/received/closed; draft & cancelled excluded" }
```
`GET /api/finance/revenue?from=&to=` (sum of non-cancelled sales orders in range)
```json
{ "total": 317156.00, "order_count": 427 }
```
`GET /api/finance/expenses?from=&to=`
```json
{ "total": 273000.00, "by_category": [ { "category": "Payroll", "total": 148000.00 } ] }
```
`GET /api/finance/receivables`  (customer invoices that are not paid)
```json
{ "total_outstanding": 42700.00, "count": 2, "overdue_count": 1,
  "invoices": [ { "invoice_number": "INV-3308", "customer_name": "Bandra Cafe", "amount": 18200.00,
                  "due_date": "2026-09-30", "status": "overdue" } ] }
```
(`invoices` = at most 10, soonest due first. status: due | overdue.)

`GET /api/finance/summary?from=&to=`  (admin only; preferred over combining the calls above)
```json
{ "revenue": 493142.00, "cogs": 391613.00, "gross_profit": 101529.00, "expenses": 71900.00,
  "net_profit": 29629.00, "orders": 606, "procurement_spend": 327960.00 }
```
Definition used everywhere (dashboard AND chatbot): `net_profit = revenue - cogs - expenses`, where `cogs = sum(quantity x unit_cost at time of sale)`.
Supplier purchases are NOT subtracted again (their cost is already in COGS). The Supabase version is the SQL function `finance_summary(p_from, p_to)` (admins only). Laravel (database owner) should call `finance_summary_core(p_from, p_to)` after its own role check.

### Purchase orders (admin / manager)
`GET /api/purchase-orders?status=open&limit=15`  (open = draft, sent, partially_received)
```json
[ { "po_number": "PO-2041", "vendor": "FreshFarm Distributors", "status": "draft",
    "total": 86400.00, "expected_delivery": null } ]
```

### Stock and suppliers (manager and admin only; NO finance data)
`GET /api/inventory/search?q=rice&limit=8`
```json
[ { "sku": "GR-1001", "product": "Basmati Rice 5kg", "quantity": 86, "location": "Main store" } ]
```
`GET /api/inventory/low-stock?max_quantity=10`  (use each item's `reorder_level` when it exists; otherwise the threshold. Please add a `reorder_level` column.)
```json
{ "basis": "quantity at or below each item's reorder level", "count": 4,
  "items": [ { "sku": "BV-2001", "product": "Masala Chai 500g", "quantity": 0, "reorder_level": 15 } ] }
```
`GET /api/suppliers?q=fresh&limit=10` (active suppliers, best rating first)
```json
[ { "name": "FreshFarm Distributors", "status": "active", "rating": 4.6, "payment_terms": "Net 30",
    "phone": "...", "email": "...", "is_verified": true, "source_type": "existing" } ]
```
`GET /api/suppliers/performance?name=freshfarm` → one supplier or 404
```json
{ "vendor": "FreshFarm Distributors", "status": "active", "rating_out_of_5": 4.6, "evaluations_count": 6,
  "avg_quality": 4.2, "avg_delivery": 3.8, "avg_cost": 4.0, "avg_overall": 4.0,
  "latest_ai_score": { "composite_score": 0.78, "risk_score": 0.22, "confidence": 0.7, "evaluated_at": "2026-09-30" } }
```
`GET /api/restock-requests?status=pending&limit=15`
```json
[ { "request_number": "REQ-0031", "title": "Restock dal and oil", "vendor": "FreshFarm Distributors",
    "estimate": 38500.00, "required_date": "2026-12-05" } ]
```

### Catalogue (public or any logged-in user)
`GET /api/catalog/search?q=rice&category=Grocery&limit=8` (only active products)
```json
[ { "name": "Basmati Rice 5kg", "category": "Grocery", "retail_price": 640.00, "stock_status": "in_stock" } ]
```

### Customer orders (logged-in customer; returns ONLY the token owner's orders)
`GET /api/me/orders?limit=5`
```json
[ { "order_number": "ORD-9012", "status": "completed", "total_amount": 1850.00, "created_at": "2026-08-13" } ]
```
`GET /api/me/orders/ORD-9012` → one order, or **404** if it isn't theirs / doesn't exist
```json
{ "order_number": "ORD-9012", "status": "completed", "total_amount": 1850.00,
  "created_at": "2026-08-13", "delivery_status": "Delivered" }
```
(delivery_status values: Pending | Out for Delivery | Delivered)

## Notes for the Laravel + Supabase setup
- If Laravel connects to the Supabase Postgres as the database owner (`postgres` user), **Supabase RLS does not apply to Laravel's queries**. Laravel's middleware/policies are then the security boundary, so enforce the roles above there.
- Choose **one** gateway for ERP data. If the React ERP also talks to Supabase directly while Laravel writes the same tables, two paths can disagree. Decide which one is authoritative.
- Choose **one** login system (Supabase Auth or Laravel Sanctum). The chatbot verifies the token with `GET /api/me`.
- Tables the endpoints need (some don't exist yet in the Supabase schema): purchase_orders + vendors (exist), sales_orders (+ customer_id, order_number, delivery_status), expenses, customer_invoices, products (retail price, category, reorder level, active).

## What the chatbot team does with this
Adds a `LaravelSource` class in `backend/app/erp.py` (same methods as the existing Supabase one) and a token check against `GET /api/me` in `backend/app/auth.py`. Nothing else in the chatbots changes.
