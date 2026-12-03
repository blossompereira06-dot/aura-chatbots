> **STATUS: DRAFT / ON HOLD.** Written before the real database was reviewed. The real schema differs (see `DATA_MAP.md`). Do not start implementing this yet; a corrected version follows the data check.

# Laravel API guide (for the Laravel teammate and their AI)

> The chatbots (Python/FastAPI) and the owner console (React) are finished and tested against a **fake Laravel** that follows
> `ERP_API_CONTRACT_FOR_CHATBOTS.md`. Your job: make the real Laravel API behave the same way. Then the chatbots switch to it by changing 3 settings, with no code changes.
> The PHP below is a **starting point I could not run here**; verify it in your project. If your URLs or field names differ, tell the chatbot owner (it is a one-file change on their side).

## 1. The 3 things Laravel must provide
1. **Login with Sanctum personal access tokens** (Bearer tokens): `POST /api/login`, `POST /api/logout`, `GET /api/me`.
   Use *tokens*, not cookie sessions: the console and the chatbot backend are on different websites, so cookies will not work.
2. **Role checks** (`admin`, `manager`, `customer`, ...) on every endpoint below. The chatbot backend forwards the user's token; **Laravel decides who may see what.**
3. **The read-only data endpoints** in `ERP_API_CONTRACT_FOR_CHATBOTS.md` (finance, stock, suppliers, restock requests, catalogue, customer orders).

## 2. Try the target behaviour today (no Laravel needed)
In `backend`, with the virtual environment active: `python tools/fake_laravel.py` (runs on port 8100). It shows exact JSON shapes, error messages and status codes.
Compare your endpoints against it. Tokens for testing: `tok-owner`, `tok-manager`, `tok-customer`.

## 3. Rules the chatbot relies on
- Responses may be plain JSON or wrapped as `{"data": ...}` (API Resources): both work.
- **Missing route = HTTP 404 with Laravel's own message** ("The route api/... could not be found."), which the bots show as "not connected yet". A *record* that is not found/not yours must be a 404 with a different message ("No query results for model ...").
- **401** for a missing/invalid token, **403** for a valid token with the wrong role.
- **Customer identity comes from the token only.** `GET /api/me/orders` returns only the token owner's orders. Never accept a customer id from the URL or query.
- Money as plain numbers (no symbols); dates `YYYY-MM-DD`; at most `limit` rows.
- Never return cost prices to customers, exact stock quantities in the catalogue (`in_stock | low_stock | out_of_stock` only), other customers' data, passwords or tokens.

## 4. Starting-point code (Laravel 11, untested)
`bootstrap/app.php`: `$middleware->alias(['role' => \App\Http\Middleware\EnsureRole::class]);`
```php
// app/Http/Middleware/EnsureRole.php
public function handle($request, Closure $next, ...$roles) {
    abort_unless($request->user() && in_array($request->user()->role, $roles, true), 403, 'This action is unauthorized.');
    return $next($request);
}
```
```php
// routes/api.php
Route::post('/login', [AuthController::class, 'login']);
Route::get('/catalog/search', [CatalogController::class, 'search']);                 // public
Route::middleware('auth:sanctum')->group(function () {
    Route::post('/logout', [AuthController::class, 'logout']);
    Route::get('/me', [AuthController::class, 'me']);
    Route::get('/me/orders', [OrderController::class, 'index']);                      // only the token owner's orders
    Route::get('/me/orders/{orderNumber}', [OrderController::class, 'show']);          // 404 if not theirs
    Route::middleware('role:admin')->prefix('finance')->group(function () {
        Route::get('/summary', [FinanceController::class, 'summary']);
        Route::get('/procurement', [FinanceController::class, 'procurement']);
        Route::get('/revenue', [FinanceController::class, 'revenue']);
        Route::get('/expenses', [FinanceController::class, 'expenses']);
        Route::get('/receivables', [FinanceController::class, 'receivables']);
    });
    Route::middleware('role:admin,manager')->group(function () {
        Route::get('/inventory/search', [InventoryController::class, 'search']);
        Route::get('/inventory/low-stock', [InventoryController::class, 'lowStock']);
        Route::get('/suppliers', [SupplierController::class, 'index']);
        Route::get('/suppliers/performance', [SupplierController::class, 'performance']);
        Route::get('/restock-requests', [RestockController::class, 'index']);
        Route::get('/purchase-orders', [PurchaseOrderController::class, 'index']);
    });
});
```
```php
// AuthController
public function login(Request $r) {
    $r->validate(['email' => 'required|email', 'password' => 'required']);
    $user = User::where('email', $r->email)->first();
    if (! $user || ! Hash::check($r->password, $user->password)) {
        throw ValidationException::withMessages(['email' => ['The provided credentials are incorrect.']]);   // 422, "message" is shown to the user
    }
    return ['token' => $user->createToken('console')->plainTextToken,
            'user' => ['id' => $user->id, 'name' => $user->name, 'email' => $user->email, 'role' => $user->role]];
}
public function logout(Request $r) { $r->user()->currentAccessToken()->delete(); return ['message' => 'ok']; }
public function me(Request $r) { $u = $r->user(); return ['id' => $u->id, 'name' => $u->name, 'email' => $u->email, 'role' => $u->role]; }
```
```php
// FinanceController: profit has ONE definition shared with the dashboard (revenue - cost of goods sold - expenses)
public function summary(Request $r) {
    $d = $r->validate(['from' => 'required|date', 'to' => 'required|date|after_or_equal:from']);
    $row = DB::selectOne('select * from finance_summary_core(?, ?)', [$d['from'], $d['to']]);
    return ['revenue' => (float) $row->revenue, 'cogs' => (float) $row->cogs, 'gross_profit' => (float) $row->gross_profit,
            'expenses' => (float) $row->expenses, 'net_profit' => (float) $row->net_profit,
            'orders' => (int) $row->orders, 'procurement_spend' => (float) $row->procurement_spend];
}
```
CORS (`config/cors.php`): allow the console's address for `api/*` (the browser calls `/api/login`, `/api/me`, `/api/logout`). The chatbot backend calls Laravel server-to-server, so it needs no CORS.

## 5. Database notes (Laravel on Supabase PostgreSQL)
- Laravel connects as the database owner, so **Supabase row-level security does not apply to Laravel's queries**: Laravel's role checks are the security boundary. Do the checks above on every route.
- `database/010_dashboard_data.sql` provides `finance_summary_core(from, to)` for exactly this: no permission check inside, and app users cannot call it. Call it from Laravel only after the `role:admin` middleware.
- **Users:** the SQL assumes shoppers are Supabase Auth users (`sales_orders.customer_id` is a `uuid` referencing `auth.users`). If **Laravel owns the users**, change that column to match Laravel's users table (type and foreign key) before loading data.
- The roles in the Supabase schema are only `buyer`, `manager`, `admin`. Decide where `customer` lives and what a new sign-up is allowed to do.

## 6. Checklist before telling the chatbot owner "it's ready"
- [ ] `POST /api/login` returns `{token, user{id,name,email,role}}`; wrong password -> 422 with a readable `message`.
- [ ] `GET /api/me` with the token returns `{id, name, email, role}`; without or with a bad token -> 401.
- [ ] Admin token: every finance endpoint works. Manager token on a finance endpoint -> 403. Customer token on `/api/inventory/...` -> 403.
- [ ] A customer token on `/api/me/orders/{someone else's order}` -> 404.
- [ ] Catalogue search works without a token and shows no cost price or exact stock quantity.
- [ ] Every endpoint's JSON matches `ERP_API_CONTRACT_FOR_CHATBOTS.md` (compare with `python tools/fake_laravel.py`).
- [ ] The Laravel API is on a **public address** (a Laravel running on a laptop cannot be reached from Vercel).

## 7. Then the chatbot owner flips three settings (backend `.env` / Vercel variables)
```
ERP_PROVIDER=laravel
LARAVEL_API_URL=https://<laravel-api-address>
AURA_DEMO_MODE=false
```
and the frontend uses `frontend/auth-template-laravel/` for the login (`VITE_LARAVEL_API_URL`).
