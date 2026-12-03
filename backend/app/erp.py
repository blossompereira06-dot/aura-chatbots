"""
Read-only access to the ERP.

* Real data  -> Supabase PostgREST, called WITH THE LOGGED-IN USER'S JWT, so the ERP's own
  Row Level Security still applies. AURA never holds the service_role key.
* Demo data  -> MockSource, only when AURA_DEMO_MODE=true.

AURA never writes to the ERP from this service (chatbots are read-only).
"""
from __future__ import annotations
import httpx
from datetime import date
from typing import Any


class Unavailable(Exception):
    """The data the question needs does not exist in the ERP (yet). Never guess around this."""


class ErpError(Exception):
    pass


# ---- Table/column names in ONE place. If the ERP owner names things differently, edit here. ----
SCHEMA = {
    "purchase_orders": "purchase_orders",     # exists today (Rhea's 001_schema.sql)
    "sales_orders": "sales_orders",           # PROPOSED - see sql/009_chatbot_contract_PROPOSAL.sql
    "expenses": "expenses",                   # PROPOSED
    "customer_invoices": "customer_invoices", # PROPOSED
    "public_catalog": "public_catalog",       # PROPOSED view (safe columns only)
    "inventory": "inventory",                 # exists (sku, product_name, quantity_on_hand, location). reorder_level is OPTIONAL
    "vendors": "vendors",                     # exists
    "vendor_evaluations": "vendor_evaluations",   # exists
    "vendor_ai_scores": "vendor_ai_scores",       # exists
    "procurement_requests": "procurement_requests",  # exists (restock requests)
}
SPEND_STATUSES = "(sent,partially_received,received,closed)"   # draft/cancelled are not spend
OPEN_PO_STATUSES = "(draft,sent,partially_received)"


class Postgrest:
    def __init__(self, base_url: str, anon_key: str, token: str | None = None, client: httpx.Client | None = None):
        self.base = base_url.rstrip("/") + "/rest/v1"
        self.headers = {"apikey": anon_key, "Authorization": f"Bearer {token or anon_key}"}
        self.http = client or httpx.Client(timeout=10)

    def get(self, table: str, params: list[tuple[str, str]]) -> list[dict[str, Any]]:
        r = self.http.get(f"{self.base}/{table}", params=params, headers=self.headers)
        if r.status_code == 200:
            return r.json()
        body = r.text[:300]
        # Only a genuine "table/column missing" answer means "data not in the ERP yet".
        if any(c in body for c in ("PGRST205", "42P01", "42703")):
            raise Unavailable(f"'{table}' (or a column in it) does not exist in the ERP yet")
        if r.status_code == 404:   # no error code = wrong URL, not a missing table: do not hide it as "not connected"
            raise ErpError(f"ERP endpoint not found for {table}: check SUPABASE_URL")
        raise ErpError(f"ERP returned {r.status_code} for {table}")


    def rpc(self, fn: str, args: dict) -> Any:
        """Call a database function (PostgREST /rpc). Read-only functions only."""
        r = self.http.post(f"{self.base}/rpc/{fn}", json=args, headers={**self.headers, "Content-Type": "application/json"})
        if r.status_code == 200:
            return r.json()
        body = r.text[:300]
        if "PGRST202" in body or "42883" in body:
            raise Unavailable(f"database function '{fn}' does not exist in the ERP yet")
        if r.status_code == 404:
            raise ErpError(f"ERP endpoint not found for {fn}: check SUPABASE_URL")
        raise ErpError(f"ERP returned {r.status_code} for {fn}")


def _sum(rows: list[dict], key: str) -> float:
    return round(sum(float(r.get(key) or 0) for r in rows), 2)


class SupabaseSource:
    demo = False

    def __init__(self, pg: Postgrest):
        self.pg = pg

    # ---------- finance ----------
    def finance_summary(self, start: date, end: date) -> dict:
        """One consistent profit definition shared with the dashboard (see sql 010: finance_summary)."""
        rows = self.pg.rpc("finance_summary", {"p_from": str(start), "p_to": str(end)})
        r = rows[0] if isinstance(rows, list) and rows else (rows if isinstance(rows, dict) else None)
        if not r:
            raise Unavailable("finance_summary returned no data")
        return {k: float(r[k] or 0) for k in ("revenue", "cogs", "gross_profit", "expenses", "net_profit", "procurement_spend")} | {"orders": int(r["orders"] or 0)}

    def procurement(self, start: date, end: date) -> dict:
        rows = self.pg.get(SCHEMA["purchase_orders"], [
            ("select", "po_number,status,total_amount,order_date,vendors(name)"),
            ("status", f"in.{SPEND_STATUSES}"),
            ("order_date", f"gte.{start}"), ("order_date", f"lte.{end}"),
            ("limit", "1000"),
        ])
        by_vendor: dict[str, dict] = {}
        for r in rows:
            name = (r.get("vendors") or {}).get("name", "Unknown vendor")
            v = by_vendor.setdefault(name, {"vendor": name, "total": 0.0, "po_count": 0})
            v["total"] = round(v["total"] + float(r.get("total_amount") or 0), 2)
            v["po_count"] += 1
        return {"total": _sum(rows, "total_amount"), "po_count": len(rows),
                "by_vendor": sorted(by_vendor.values(), key=lambda x: -x["total"]),
                "basis": "POs with status sent/partially_received/received/closed; draft & cancelled excluded"}

    def open_purchase_orders(self) -> list[dict]:
        rows = self.pg.get(SCHEMA["purchase_orders"], [
            ("select", "po_number,status,total_amount,expected_delivery,vendors(name)"),
            ("status", f"in.{OPEN_PO_STATUSES}"), ("order", "order_date.desc"), ("limit", "15"),
        ])
        return [{"po_number": r["po_number"], "vendor": (r.get("vendors") or {}).get("name"),
                 "status": r["status"], "total": float(r.get("total_amount") or 0),
                 "expected_delivery": r.get("expected_delivery")} for r in rows]

    def revenue(self, start: date, end: date) -> dict:
        rows = self.pg.get(SCHEMA["sales_orders"], [
            ("select", "total_amount,status,created_at"), ("status", "neq.cancelled"),
            ("created_at", f"gte.{start}"), ("created_at", f"lte.{end}T23:59:59"), ("limit", "5000"),
        ])
        return {"total": _sum(rows, "total_amount"), "order_count": len(rows)}

    def expenses(self, start: date, end: date) -> dict:
        rows = self.pg.get(SCHEMA["expenses"], [
            ("select", "category,amount,expense_date"),
            ("expense_date", f"gte.{start}"), ("expense_date", f"lte.{end}"), ("limit", "2000"),
        ])
        cats: dict[str, float] = {}
        for r in rows:
            cats[r["category"]] = round(cats.get(r["category"], 0) + float(r["amount"]), 2)
        return {"total": _sum(rows, "amount"),
                "by_category": [{"category": k, "total": v} for k, v in sorted(cats.items(), key=lambda x: -x[1])]}

    def receivables(self) -> dict:
        rows = self.pg.get(SCHEMA["customer_invoices"], [
            ("select", "invoice_number,customer_name,amount,due_date,status"),
            ("status", "neq.paid"), ("order", "due_date.asc"), ("limit", "100"),
        ])
        return {"total_outstanding": _sum(rows, "amount"), "count": len(rows),
                "overdue_count": sum(1 for r in rows if r["status"] == "overdue"),
                "invoices": rows[:10]}

    # ---------- manager / operations (stock, suppliers, restock) ----------
    def stock_level(self, term: str, limit: int = 8) -> list[dict]:
        rows = self.pg.get(SCHEMA["inventory"], [
            ("select", "sku,product_name,quantity_on_hand,location"),
            ("or", f"(product_name.ilike.*{term}*,sku.ilike.*{term}*)"), ("limit", str(limit))])
        return [{"sku": r["sku"], "product": r["product_name"], "quantity": float(r["quantity_on_hand"]),
                 "location": r.get("location")} for r in rows]

    def low_stock(self, threshold: float) -> dict:
        try:   # preferred: each item's own reorder level (column is optional in the ERP today)
            rows = self.pg.get(SCHEMA["inventory"], [
                ("select", "sku,product_name,quantity_on_hand,reorder_level"), ("limit", "2000")])
            low = [r for r in rows if r.get("reorder_level") is not None
                   and float(r["quantity_on_hand"]) <= float(r["reorder_level"])]
            basis = "quantity at or below each item's reorder level"
        except Unavailable:   # fallback: one simple threshold, stated honestly
            low = self.pg.get(SCHEMA["inventory"], [
                ("select", "sku,product_name,quantity_on_hand"), ("quantity_on_hand", f"lte.{threshold:g}"),
                ("order", "quantity_on_hand.asc"), ("limit", "50")])
            basis = f"simple threshold (quantity <= {threshold:g}); reorder levels are not set up in the ERP yet"
        items = sorted(({"sku": r["sku"], "product": r["product_name"], "quantity": float(r["quantity_on_hand"]),
                         "reorder_level": r.get("reorder_level")} for r in low), key=lambda x: x["quantity"])
        return {"basis": basis, "count": len(items), "items": items[:15]}

    def suppliers(self, query: str | None, limit: int = 10) -> list[dict]:
        params = [("select", "name,status,rating,payment_terms,phone,email,is_verified,source_type"),
                  ("status", "eq.active"), ("order", "rating.desc"), ("limit", str(limit))]
        if query:
            params.append(("name", f"ilike.*{query}*"))
        return self.pg.get(SCHEMA["vendors"], params)

    def supplier_performance(self, name: str) -> dict | None:
        vs = self.pg.get(SCHEMA["vendors"], [("select", "id,name,status,rating"), ("name", f"ilike.*{name}*"), ("limit", "1")])
        if not vs:
            return None
        v = vs[0]
        ev = self.pg.get(SCHEMA["vendor_evaluations"], [
            ("select", "quality_score,delivery_score,cost_score,overall_rating,evaluation_date"),
            ("vendor_id", f"eq.{v['id']}"), ("order", "evaluation_date.desc"), ("limit", "20")])
        avg = lambda k: round(sum(float(e[k]) for e in ev) / len(ev), 2) if ev else None
        try:
            ai = self.pg.get(SCHEMA["vendor_ai_scores"], [
                ("select", "composite_score,risk_score,confidence,evaluated_at"),
                ("vendor_id", f"eq.{v['id']}"), ("order", "evaluated_at.desc"), ("limit", "1")])
        except Unavailable:
            ai = []
        return {"vendor": v["name"], "status": v["status"], "rating_out_of_5": v.get("rating"),
                "evaluations_count": len(ev), "avg_quality": avg("quality_score"), "avg_delivery": avg("delivery_score"),
                "avg_cost": avg("cost_score"), "avg_overall": avg("overall_rating"),
                "latest_ai_score": ai[0] if ai else None,
                "scale_note": "evaluation scores are 1-5; AI composite/risk/confidence are 0-1"}

    def pending_restock_requests(self) -> list[dict]:
        rows = self.pg.get(SCHEMA["procurement_requests"], [
            ("select", "request_number,title,total_estimate,required_date,status,vendors(name)"),
            ("status", "eq.pending"), ("order", "created_at.desc"), ("limit", "15")])
        return [{"request_number": r["request_number"], "title": r["title"], "vendor": (r.get("vendors") or {}).get("name"),
                 "estimate": float(r.get("total_estimate") or 0), "required_date": r.get("required_date")} for r in rows]

    # ---------- customer ----------
    def search_products(self, term: str, category: str | None, limit: int = 8) -> list[dict]:
        params = [("select", "name,category,retail_price,stock_status"), ("is_active", "eq.true"),
                  ("name", f"ilike.*{term}*"), ("limit", str(limit))]
        if category:
            params.append(("category", f"eq.{category}"))
        return self.pg.get(SCHEMA["public_catalog"], params)

    def my_orders(self, customer_id: str, limit: int = 5) -> list[dict]:
        return self.pg.get(SCHEMA["sales_orders"], [
            ("select", "order_number,status,total_amount,created_at"),
            ("customer_id", f"eq.{customer_id}"), ("order", "created_at.desc"), ("limit", str(limit))])

    def order_by_number(self, customer_id: str, order_number: str) -> dict | None:
        rows = self.pg.get(SCHEMA["sales_orders"], [
            ("select", "order_number,status,total_amount,created_at,delivery_status"),
            ("customer_id", f"eq.{customer_id}"), ("order_number", f"eq.{order_number}"), ("limit", "1")])
        return rows[0] if rows else None


class MockSource:
    """DEMO DATA ONLY. Mirrors the numbers in the admin dashboard prototype. Not filtered by period."""
    demo = True
    EXPENSES = [("Fixed", 85000), ("Payroll", 148000), ("Utilities", 18400), ("Operations", 9600), ("Marketing", 12000)]
    POS = [("FreshFarm Distributors", 86400), ("Sunrise FMCG", 132500), ("Kohinoor Beverages", 41200),
           ("CleanCo Supplies", 58900), ("Urban Stationers", 22400), ("FreshFarm Distributors", 97300)]
    PRODUCTS = [("Basmati Rice 5kg", "Grocery", 640, "in_stock"), ("Toor Dal 1kg", "Grocery", 165, "low_stock"),
                ("Masala Chai 500g", "Beverages", 260, "out_of_stock"), ("Cold Coffee 200ml", "Beverages", 60, "in_stock"),
                ("Herbal Shampoo 340ml", "Personal Care", 285, "in_stock")]
    ORDERS = {"ORD-9012": {"order_number": "ORD-9012", "status": "completed", "total_amount": 1850,
                           "created_at": "2026-08-13", "delivery_status": "Delivered"},
              "ORD-9009": {"order_number": "ORD-9009", "status": "processing", "total_amount": 450,
                           "created_at": "2026-08-13", "delivery_status": "Out for Delivery"}}

    def procurement(self, start, end):
        by: dict[str, dict] = {}
        for v, a in self.POS:
            d = by.setdefault(v, {"vendor": v, "total": 0, "po_count": 0}); d["total"] += a; d["po_count"] += 1
        return {"total": sum(a for _, a in self.POS), "po_count": len(self.POS),
                "by_vendor": sorted(by.values(), key=lambda x: -x["total"]), "basis": "DEMO data, not filtered by period"}

    def open_purchase_orders(self):
        return [{"po_number": "PO-2041", "vendor": "FreshFarm Distributors", "status": "draft",
                 "total": 86400, "expected_delivery": None}]

    def revenue(self, start, end): return {"total": 317156, "order_count": 427}

    def expenses(self, start, end):
        return {"total": sum(a for _, a in self.EXPENSES),
                "by_category": [{"category": c, "total": a} for c, a in sorted(self.EXPENSES, key=lambda x: -x[1])]}

    def receivables(self):
        return {"total_outstanding": 42700, "count": 2, "overdue_count": 1, "invoices": [
            {"invoice_number": "INV-3312", "customer_name": "Sunrise Caterers", "amount": 24500, "due_date": "2026-10-10", "status": "due"},
            {"invoice_number": "INV-3308", "customer_name": "Bandra Café", "amount": 18200, "due_date": "2026-09-30", "status": "overdue"}]}

    INVENTORY = [("GR-1001", "Basmati Rice 5kg", 86, 20), ("GR-1002", "Toor Dal 1kg", 14, 25), ("GR-1003", "Sunflower Oil 1L", 52, 30),
                 ("BV-2001", "Masala Chai 500g", 0, 15), ("BV-2002", "Cold Coffee 200ml", 140, 60), ("HH-3001", "Dish Wash Gel 750ml", 8, 20),
                 ("HH-3002", "Detergent Powder 2kg", 64, 25), ("PC-4001", "Herbal Shampoo 340ml", 33, 15),
                 ("ST-5001", "Notebook A4 (6 pack)", 47, 20), ("ST-5002", "Gel Pens (10 pack)", 9, 15)]
    SUPPLIERS = [("FreshFarm Distributors", 4.6, "Net 30"), ("Sunrise FMCG", 4.1, "Net 15"), ("Kohinoor Beverages", 4.3, "Net 30"),
                 ("CleanCo Supplies", 3.7, "Advance"), ("Urban Stationers", 4.0, "Net 30")]

    def stock_level(self, term, limit=8):
        t = term.lower()
        return [{"sku": s, "product": n, "quantity": float(q), "location": "Main store"}
                for s, n, q, _ in self.INVENTORY if t in n.lower() or t in s.lower()][:limit]

    def low_stock(self, threshold):
        items = sorted(({"sku": s, "product": n, "quantity": float(q), "reorder_level": r}
                        for s, n, q, r in self.INVENTORY if q <= r), key=lambda x: x["quantity"])
        return {"basis": "quantity at or below each item's reorder level", "count": len(items), "items": items}

    def suppliers(self, query, limit=10):
        q = (query or "").lower()
        return [{"name": n, "status": "active", "rating": r, "payment_terms": t, "phone": "+91 90000 00001 (demo)",
                 "email": "orders@example.invalid", "is_verified": True, "source_type": "existing"}
                for n, r, t in self.SUPPLIERS if q in n.lower()][:limit]

    def supplier_performance(self, name):
        for n, r, _ in self.SUPPLIERS:
            if name.lower() in n.lower():
                return {"vendor": n, "status": "active", "rating_out_of_5": r, "evaluations_count": 6, "avg_quality": 4.2,
                        "avg_delivery": 3.8, "avg_cost": 4.0, "avg_overall": 4.0,
                        "latest_ai_score": {"composite_score": 0.78, "risk_score": 0.22, "confidence": 0.7, "evaluated_at": "2026-09-30"},
                        "scale_note": "evaluation scores are 1-5; AI composite/risk/confidence are 0-1"}
        return None

    def pending_restock_requests(self):
        return [{"request_number": "REQ-0031", "title": "Restock dal and oil", "vendor": "FreshFarm Distributors",
                 "estimate": 38500.0, "required_date": "2026-12-05"}]

    def search_products(self, term, category, limit=8):
        t = term.lower()
        return [{"name": n, "category": c, "retail_price": p, "stock_status": s}
                for n, c, p, s in self.PRODUCTS if t in n.lower() and (not category or category == c)][:limit]

    def my_orders(self, customer_id, limit=5): return list(self.ORDERS.values())[:limit]

    def order_by_number(self, customer_id, order_number): return self.ORDERS.get(order_number.upper())


# =====================================================================================================
#  LARAVEL MODE (ERP_PROVIDER=laravel): same bots, data comes from the team's Laravel REST API.
#  The paths below follow ERP_API_CONTRACT_FOR_CHATBOTS.md. If the Laravel team uses other URLs or field
#  names, change them HERE (and only here). Responses may be wrapped as {"data": ...} (Laravel API Resources).
# =====================================================================================================
LARAVEL_PATHS = {
    "me": "/api/me",
    "finance_summary": "/api/finance/summary",
    "procurement": "/api/finance/procurement",
    "revenue": "/api/finance/revenue",
    "expenses": "/api/finance/expenses",
    "receivables": "/api/finance/receivables",
    "purchase_orders": "/api/purchase-orders",
    "inventory_search": "/api/inventory/search",
    "low_stock": "/api/inventory/low-stock",
    "suppliers": "/api/suppliers",
    "supplier_performance": "/api/suppliers/performance",
    "restock_requests": "/api/restock-requests",
    "catalog_search": "/api/catalog/search",
    "my_orders": "/api/me/orders",
    "my_order": "/api/me/orders/{order_number}",
}


def unwrap(body: Any) -> Any:
    """Laravel API Resources wrap payloads as {"data": ...} (plus optional links/meta). Accept both shapes."""
    if isinstance(body, dict) and "data" in body and set(body) <= {"data", "links", "meta"}:
        return body["data"]
    return body


class LaravelApi:
    """Tiny read-only client for the Laravel API. The user's Sanctum token is forwarded, so Laravel does the authorising."""
    def __init__(self, base_url: str, token: str | None = None, client: httpx.Client | None = None):
        self.base = base_url.rstrip("/")
        self.headers = {"Accept": "application/json", **({"Authorization": f"Bearer {token}"} if token else {})}
        self.http = client or httpx.Client(timeout=10)

    def get(self, key: str, params: dict | None = None, *, none_if_missing: bool = False, **fmt) -> Any:
        path = LARAVEL_PATHS[key].format(**fmt)
        r = self.http.get(f"{self.base}{path}", params={k: v for k, v in (params or {}).items() if v is not None}, headers=self.headers)
        if r.status_code == 200:
            return unwrap(r.json())
        text = r.text[:300]
        if r.status_code in (404, 405) and ("could not be found" in text or r.status_code == 405):
            raise Unavailable(f"the ERP has no endpoint {path} yet")            # route does not exist (Laravel's own message)
        if r.status_code == 404 and none_if_missing:
            return None                                                         # the record does not exist / is not yours
        if r.status_code == 404:
            raise ErpError(f"ERP returned 404 for {path}")
        if r.status_code in (401, 403):
            raise ErpError(f"the ERP refused access ({r.status_code}) to {path}")
        raise ErpError(f"ERP returned {r.status_code} for {path}")


def _need(d: Any, keys: tuple[str, ...], what: str) -> dict:
    if not isinstance(d, dict) or any(k not in d for k in keys):
        raise Unavailable(f"the ERP's {what} answer does not have the expected fields yet")
    return d


class LaravelSource:
    demo = False

    def __init__(self, api: LaravelApi):
        self.api = api

    # ---------- finance (admin) ----------
    def finance_summary(self, start: date, end: date) -> dict:
        d = _need(self.api.get("finance_summary", {"from": str(start), "to": str(end)}), ("revenue", "cogs", "gross_profit", "expenses", "net_profit", "orders", "procurement_spend"), "finance summary")
        return {k: float(d[k] or 0) for k in ("revenue", "cogs", "gross_profit", "expenses", "net_profit", "procurement_spend")} | {"orders": int(d["orders"] or 0)}

    def procurement(self, start: date, end: date) -> dict:
        return _need(self.api.get("procurement", {"from": str(start), "to": str(end)}), ("total", "po_count", "by_vendor"), "procurement")

    def open_purchase_orders(self) -> list[dict]:
        return self.api.get("purchase_orders", {"status": "open", "limit": 15}) or []

    def revenue(self, start: date, end: date) -> dict:
        return _need(self.api.get("revenue", {"from": str(start), "to": str(end)}), ("total", "order_count"), "revenue")

    def expenses(self, start: date, end: date) -> dict:
        return _need(self.api.get("expenses", {"from": str(start), "to": str(end)}), ("total", "by_category"), "expenses")

    def receivables(self) -> dict:
        return _need(self.api.get("receivables"), ("total_outstanding", "count", "overdue_count", "invoices"), "receivables")

    # ---------- manager (stock, suppliers, restock) ----------
    def stock_level(self, term: str, limit: int = 8) -> list[dict]:
        return self.api.get("inventory_search", {"q": term, "limit": limit}) or []

    def low_stock(self, threshold: float) -> dict:
        return _need(self.api.get("low_stock", {"max_quantity": threshold}), ("basis", "count", "items"), "low stock")

    def suppliers(self, query: str | None, limit: int = 10) -> list[dict]:
        return self.api.get("suppliers", {"q": query, "limit": limit}) or []

    def supplier_performance(self, name: str) -> dict | None:
        return self.api.get("supplier_performance", {"name": name}, none_if_missing=True)

    def pending_restock_requests(self) -> list[dict]:
        return self.api.get("restock_requests", {"status": "pending", "limit": 15}) or []

    # ---------- customer ----------
    def search_products(self, term: str, category: str | None, limit: int = 8) -> list[dict]:
        return self.api.get("catalog_search", {"q": term, "category": category, "limit": limit}) or []

    # customer_id is ignored on purpose: Laravel identifies the customer from the TOKEN, never from a parameter.
    def my_orders(self, customer_id: str, limit: int = 5) -> list[dict]:
        return self.api.get("my_orders", {"limit": limit}) or []

    def order_by_number(self, customer_id: str, order_number: str) -> dict | None:
        return self.api.get("my_order", none_if_missing=True, order_number=order_number)
