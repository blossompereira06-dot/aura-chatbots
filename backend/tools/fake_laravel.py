"""
FAKE LARAVEL API for local development and for showing the Laravel team the expected shapes. NOT for production.

It follows ERP_API_CONTRACT_FOR_CHATBOTS.md and imitates Laravel: {"data": ...} wrapped resources, Sanctum-style 401 "Unauthenticated.",
403 "This action is unauthorized.", 422 on bad login, "The route ... could not be found." for endpoints that are not built, and
"No query results for model" for a record that is not yours. A few endpoints are deliberately missing so you can see the bots say "not connected yet".

Run (backend folder, virtual environment active):
    python tools/fake_laravel.py                      -> http://127.0.0.1:8100
Then in backend/.env:
    ERP_PROVIDER=laravel
    LARAVEL_API_URL=http://127.0.0.1:8100
    AURA_DEMO_MODE=false
Test accounts (password: good): owner@demo.test (admin), manager@demo.test (manager), customer@demo.test (customer), buyer@demo.test (buyer)
Tokens for /docs: Bearer tok-owner | tok-manager | tok-customer | tok-buyer
"""
from fastapi import FastAPI, Header, HTTPException, Request
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse
from starlette.exceptions import HTTPException as StarletteHTTPException
import uvicorn

app = FastAPI()
import os
app.add_middleware(CORSMiddleware, allow_origins=os.getenv("FAKE_CORS", "http://localhost:5173,http://localhost:5175").split(","), allow_methods=["*"], allow_headers=["*"])
USERS = {"owner@demo.test": ("admin", "tok-owner", 1, "Olivia Owner"), "manager@demo.test": ("manager", "tok-manager", 2, "Mohan Manager"),
         "customer@demo.test": ("customer", "tok-customer", 3, "Cara Customer"), "buyer@demo.test": ("buyer", "tok-buyer", 4, "Bob Buyer")}
BY_TOKEN = {t: dict(id=i, name=n, email=e, role=r) for e, (r, t, i, n) in USERS.items()}
HITS = []

@app.exception_handler(StarletteHTTPException)
async def laravel_like(request: Request, exc: StarletteHTTPException):
    if exc.status_code == 404 and exc.detail == "Not Found":
        return JSONResponse({"message": f"The route {request.url.path.lstrip('/')} could not be found."}, status_code=404)
    return JSONResponse({"message": exc.detail}, status_code=exc.status_code)

def who(authorization, roles=None):
    HITS.append(authorization)
    if not authorization or not authorization.startswith("Bearer ") or authorization[7:] not in BY_TOKEN:
        raise HTTPException(401, "Unauthenticated.")
    u = BY_TOKEN[authorization[7:]]
    if roles and u["role"] not in roles:
        raise HTTPException(403, "This action is unauthorized.")
    return u

@app.post("/api/login")
async def login(request: Request):
    b = await request.json(); u = USERS.get(b.get("email"))
    if not u or b.get("password") != "good":
        return JSONResponse({"message": "The provided credentials are incorrect."}, status_code=422)
    return {"token": u[1], "user": BY_TOKEN[u[1]]}
@app.post("/api/logout")
def logout(authorization: str | None = Header(None)): who(authorization); return {"message": "ok"}
@app.get("/api/me")
def me(authorization: str | None = Header(None)): return {"data": who(authorization)}                  # wrapped, like an API Resource
@app.get("/api/hits")
def hits(): return HITS

@app.get("/api/finance/summary")
def fin(authorization: str | None = Header(None)):
    who(authorization, {"admin"}); return {"data": {"revenue": 493142, "cogs": 391613, "gross_profit": 101529, "expenses": 71900, "net_profit": 29629, "orders": 606, "procurement_spend": 327960}}
@app.get("/api/finance/receivables")
def rec(authorization: str | None = Header(None)):
    who(authorization, {"admin"}); return {"total_outstanding": 42700, "count": 2, "overdue_count": 1, "invoices": [{"invoice_number": "INV-3302", "customer_name": "Margao Cafe", "amount": 18200, "due_date": "2026-11-10", "status": "overdue"}]}
@app.get("/api/inventory/low-stock")
def low(authorization: str | None = Header(None)):
    who(authorization, {"admin", "manager"}); return {"basis": "quantity at or below each item's reorder level", "count": 2, "items": [{"sku": "BV-2001", "product": "Masala Chai 500g", "quantity": 0, "reorder_level": 15}, {"sku": "ST-5002", "product": "Gel Pens (10 pack)", "quantity": 9, "reorder_level": 15}]}
@app.get("/api/suppliers")
def sup(q: str | None = None, authorization: str | None = Header(None)):
    who(authorization, {"admin", "manager"}); rows = [{"name": "FreshFarm Distributors", "status": "active", "rating": 4.6, "payment_terms": "Net 30"}]
    return {"data": [r for r in rows if not q or q.lower() in r["name"].lower()]}
@app.get("/api/catalog/search")
def cat(q: str = "", category: str | None = None, limit: int = 8):
    return {"data": [{"name": "Toor Dal 1kg", "category": "Grocery", "retail_price": 165, "stock_status": "low_stock"}] if "dal" in q.lower() else []}
@app.get("/api/me/orders")
def orders(authorization: str | None = Header(None)):
    u = who(authorization); return {"data": [{"order_number": f"ORD-{u['id']}001", "status": "completed", "total_amount": 1850, "created_at": "2026-11-20"}]}
@app.get("/api/me/orders/{n}")
def order(n: str, authorization: str | None = Header(None)):
    u = who(authorization)
    if n != f"ORD-{u['id']}001": raise HTTPException(404, "No query results for model [App\\Models\\Order].")
    return {"data": {"order_number": n, "status": "completed", "total_amount": 1850, "created_at": "2026-11-20", "delivery_status": "Delivered"}}
# NOTE: /api/inventory/search, /api/restock-requests, /api/finance/expenses ... are deliberately NOT implemented -> Laravel's "route could not be found"

if __name__ == "__main__":
    uvicorn.run(app, port=8100, log_level="warning")
