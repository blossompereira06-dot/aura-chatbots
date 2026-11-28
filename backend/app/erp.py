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
        if r.status_code == 404 or any(c in body for c in ("PGRST205", "42P01", "42703")):
            raise Unavailable(f"'{table}' (or a column in it) does not exist in the ERP yet")
        raise ErpError(f"ERP returned {r.status_code} for {table}")


def _sum(rows: list[dict], key: str) -> float:
    return round(sum(float(r.get(key) or 0) for r in rows), 2)


class SupabaseSource:
    demo = False

    def __init__(self, pg: Postgrest):
        self.pg = pg

    # ---------- finance ----------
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

    def search_products(self, term, category, limit=8):
        t = term.lower()
        return [{"name": n, "category": c, "retail_price": p, "stock_status": s}
                for n, c, p, s in self.PRODUCTS if t in n.lower() and (not category or category == c)][:limit]

    def my_orders(self, customer_id, limit=5): return list(self.ORDERS.values())[:limit]

    def order_by_number(self, customer_id, order_number): return self.ORDERS.get(order_number.upper())
