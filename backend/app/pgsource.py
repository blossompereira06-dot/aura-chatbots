"""
Direct, READ-ONLY access to the ERP's Postgres tables (ERP_PROVIDER=postgres).

Built for the real ERP schema (docs/schema/live_schema.md of the ERP repo):
  item_master, sales_order, stock_ledger, suppliers, supplier_products, supplier_order_history,
  procurement_requests, purchase_orders.

Same methods as MockSource / LaravelSource, so the bots and tools are unchanged.
Anything the ERP has no data for (expenses, customer orders, receivables, profit) raises Unavailable,
so the bot says "not connected yet" instead of guessing.

Safety: every query is parameterised, every connection is opened read-only with a statement timeout.
Use your OWN sandbox database, or (later) a SELECT-only role. Never put this URL in the frontend.
"""
from __future__ import annotations
from contextlib import contextmanager
from datetime import date
from decimal import Decimal
from typing import Any, Iterator

import psycopg
from psycopg.rows import dict_row

from .erp import ErpError, Unavailable

# purchase_orders.status values that are NOT committed spend (draft/awaiting approval/cancelled/declined)
NON_SPEND_PO = ("draft", "pending_approval", "cancelled", "declined")
# ... and POs that are finished (fully received / closed / delivered) are not "open"
CLOSED_PO = ("received", "closed", "delivered", "cancelled", "declined")

# Latest running balance per product (stock_ledger.current_stock of the newest movement).
CUR = """cur AS (
  SELECT DISTINCT ON (product_id) product_id, current_stock
  FROM stock_ledger ORDER BY product_id, transaction_date DESC, ledger_id DESC)"""


def _f(v: Any) -> float | None:
    return None if v is None else float(v)


def _like(term: str) -> str:
    """Escape LIKE wildcards so a search term is matched literally."""
    return "%" + term.replace("\\", "\\\\").replace("%", "\\%").replace("_", "\\_") + "%"


class PostgresSource:
    def __init__(self, db_url: str, demo: bool = False):
        self.db_url = db_url
        self.demo = demo          # True when the database holds sandbox data -> bots say "(Demo data)"

    @contextmanager
    def _q(self) -> Iterator[psycopg.Connection]:
        try:
            conn = psycopg.connect(self.db_url, row_factory=dict_row, connect_timeout=8, prepare_threshold=None)
        except psycopg.Error as e:
            raise ErpError(f"could not connect to the database: {type(e).__name__}") from e
        try:
            conn.read_only = True
            with conn:
                conn.execute("SET LOCAL statement_timeout = '10s'")
                yield conn
        except psycopg.errors.UndefinedTable as e:
            raise Unavailable(f"a table the question needs does not exist in this database: {e.diag.message_primary}") from e
        except psycopg.errors.UndefinedColumn as e:
            raise Unavailable(f"a column the question needs does not exist in this database: {e.diag.message_primary}") from e
        except psycopg.Error as e:
            raise ErpError(f"database query failed: {type(e).__name__}") from e
        finally:
            conn.close()

    def _all(self, sql: str, params: tuple = ()) -> list[dict]:
        with self._q() as c:
            return c.execute(sql, params).fetchall()

    # ---------- finance (admin) ----------
    def finance_summary(self, start: date, end: date) -> dict:
        # No expenses/payroll table in the ERP -> profit cannot be computed honestly. tools.py falls back
        # to showing revenue + procurement and says profit is not available.
        raise Unavailable("the ERP has no expenses table yet, so profit cannot be calculated")

    def revenue(self, start: date, end: date) -> dict:
        r = self._all("""SELECT coalesce(sum(tot_amt), 0) AS total, count(DISTINCT order_id) AS orders
                         FROM sales_order WHERE sale_date >= %s AND sale_date < %s::date + 1""", (start, end))[0]
        last = self._all("SELECT max(sale_date)::date AS d FROM sales_order")[0]["d"]
        out: dict[str, Any] = {"total": round(float(r["total"]), 2), "order_count": int(r["orders"]),
                               "source": "sales_order (sum of tot_amt)", "latest_sale_in_data": str(last) if last else None}
        if last is None:
            out["note"] = "there are no sales rows in the database yet"
        elif end > last:
            out["note"] = (f"the newest sales data is dated {last}; the period asked for ends {end}, "
                           f"so days after {last} have no data")
        return out

    def expenses(self, start: date, end: date) -> dict:
        raise Unavailable("the ERP has no expenses table yet")

    def receivables(self) -> dict:
        raise Unavailable("the ERP has no customer invoices / receivables table yet "
                          "(its 'invoices' table holds SUPPLIER bills, not money customers owe)")

    def procurement(self, start: date, end: date) -> dict:
        rows = self._all("""SELECT po.total_amount, coalesce(s.name, 'Unknown supplier') AS supplier
                            FROM purchase_orders po LEFT JOIN suppliers s ON s.supplier_id = po.supplier_id
                            WHERE po.status <> ALL(%s) AND po.order_date >= %s AND po.order_date <= %s""",
                         (list(NON_SPEND_PO), start, end))
        by: dict[str, dict] = {}
        for r in rows:
            d = by.setdefault(r["supplier"], {"vendor": r["supplier"], "total": 0.0, "po_count": 0})
            d["total"] = round(d["total"] + float(r["total_amount"] or 0), 2)
            d["po_count"] += 1
        return {"total": round(sum(float(r["total_amount"] or 0) for r in rows), 2), "po_count": len(rows),
                "by_vendor": sorted(by.values(), key=lambda x: -x["total"]),
                "basis": "purchase orders by order_date, excluding draft, pending_approval, cancelled and declined"}

    def open_purchase_orders(self) -> list[dict]:
        rows = self._all("""SELECT po.po_number, po.status, po.total_amount, po.expected_delivery, s.name AS supplier
                            FROM purchase_orders po LEFT JOIN suppliers s ON s.supplier_id = po.supplier_id
                            WHERE po.status <> ALL(%s) ORDER BY po.order_date DESC, po.po_number LIMIT 15""",
                         (list(CLOSED_PO),))
        return [{"po_number": r["po_number"], "vendor": r["supplier"], "status": r["status"],
                 "total": _f(r["total_amount"]) or 0.0,
                 "expected_delivery": str(r["expected_delivery"]) if r["expected_delivery"] else None} for r in rows]

    # ---------- manager / operations ----------
    def stock_level(self, term: str, limit: int = 8) -> list[dict]:
        rows = self._all(f"""WITH {CUR}
            SELECT i.sku, i.product_name, c.current_stock, i.reorder_level
            FROM item_master i LEFT JOIN cur c USING (product_id)
            WHERE i.status = 'active' AND (i.product_name ILIKE %s OR i.sku ILIKE %s)
            ORDER BY i.product_name LIMIT %s""", (_like(term), _like(term), limit))
        out = []
        for r in rows:
            item = {"sku": r["sku"], "product": r["product_name"], "quantity": _f(r["current_stock"]),
                    "reorder_level": r["reorder_level"]}
            if r["current_stock"] is None:
                item["note"] = "no stock record for this product yet"
            out.append(item)
        return out

    def low_stock(self, threshold: float) -> dict:
        # threshold is ignored: this ERP has a reorder_level on every item, which is the better basis.
        rows = self._all(f"""WITH {CUR}
            SELECT i.sku, i.product_name, c.current_stock, i.reorder_level
            FROM item_master i JOIN cur c USING (product_id)
            WHERE i.status = 'active' AND i.reorder_level IS NOT NULL AND c.current_stock <= i.reorder_level
            ORDER BY c.current_stock, i.product_name""")
        nostock = self._all("""SELECT count(*) AS n FROM item_master i WHERE i.status = 'active'
                               AND NOT EXISTS (SELECT 1 FROM stock_ledger l WHERE l.product_id = i.product_id)""")[0]["n"]
        items = [{"sku": r["sku"], "product": r["product_name"], "quantity": _f(r["current_stock"]),
                  "reorder_level": r["reorder_level"]} for r in rows]
        basis = "latest stock_ledger balance at or below each item's reorder_level"
        if nostock:
            basis += f"; {nostock} active products have no stock record and are not checked"
        return {"basis": basis, "count": len(items), "items": items[:15]}

    def suppliers(self, query: str | None, limit: int = 10) -> list[dict]:
        rows = self._all("""SELECT name, city, rating, source::text AS source, is_previous_supplier, phone, email
                            FROM suppliers WHERE (%s::text IS NULL OR name ILIKE %s)
                            ORDER BY rating DESC NULLS LAST, name LIMIT %s""",
                         (query, _like(query or ""), limit))
        return [{"name": r["name"], "status": "active", "rating": _f(r["rating"]), "city": r["city"],
                 "source_type": r["source"], "previous_supplier": r["is_previous_supplier"],
                 "phone": r["phone"], "email": r["email"]} for r in rows]

    def supplier_performance(self, name: str) -> dict | None:
        s = self._all("""SELECT supplier_id, name, rating FROM suppliers WHERE name ILIKE %s
                         ORDER BY rating DESC NULLS LAST LIMIT 1""", (_like(name),))
        if not s:
            return None
        sid = s[0]["supplier_id"]
        h = self._all("""SELECT count(*) AS orders,
                                round(100.0 * avg(on_time::int), 1) AS on_time_pct,
                                round(avg(delay_days), 1) AS avg_delay_days,
                                round(100.0 * avg(quality_issue::int), 1) AS quality_issue_pct,
                                min(order_date) AS first_order, max(order_date) AS last_order
                         FROM supplier_order_history WHERE supplier_id = %s""", (sid,))[0]
        quoted = self._all("SELECT count(*) AS n FROM supplier_products WHERE supplier_id = %s", (sid,))[0]["n"]
        return {"vendor": s[0]["name"], "status": "active", "rating_out_of_5": _f(s[0]["rating"]),
                "orders_in_history": int(h["orders"]), "on_time_rate_pct": _f(h["on_time_pct"]),
                "avg_delay_days": _f(h["avg_delay_days"]), "quality_issue_rate_pct": _f(h["quality_issue_pct"]),
                "history_from": str(h["first_order"]) if h["first_order"] else None,
                "history_to": str(h["last_order"]) if h["last_order"] else None,
                "products_quoted": int(quoted),
                "scale_note": "rating is out of 5; on-time and quality-issue rates are percentages of past orders"}

    def pending_restock_requests(self) -> list[dict]:
        rows = self._all("""SELECT pr.request_number, pr.title, pr.total_estimate, pr.required_date, s.name AS supplier
                            FROM procurement_requests pr LEFT JOIN suppliers s ON s.supplier_id = pr.supplier_id
                            WHERE pr.status = 'pending' ORDER BY pr.created_at DESC LIMIT 15""")
        return [{"request_number": r["request_number"], "title": r["title"], "vendor": r["supplier"],
                 "estimate": _f(r["total_estimate"]) or 0.0,
                 "required_date": str(r["required_date"]) if r["required_date"] else None} for r in rows]

    # ---------- customer ----------
    def search_products(self, term: str, category: str | None, limit: int = 8) -> list[dict]:
        rows = self._all(f"""WITH {CUR}
            SELECT i.product_name AS name, i.category, i.selling_price AS retail_price,
                   CASE WHEN c.current_stock <= 0 THEN 'out_of_stock'
                        WHEN c.current_stock <= i.reorder_level THEN 'low_stock' ELSE 'in_stock' END AS stock_status
            FROM item_master i JOIN cur c USING (product_id)
            WHERE i.status = 'active' AND i.product_name ILIKE %s AND (%s::text IS NULL OR i.category = %s)
            ORDER BY i.product_name LIMIT %s""", (_like(term), category, category, limit))
        return [{"name": r["name"], "category": r["category"], "retail_price": _f(r["retail_price"]),
                 "stock_status": r["stock_status"]} for r in rows]

    def my_orders(self, customer_id: str, limit: int = 5) -> list[dict]:
        raise Unavailable("orders are not linked to customers in the ERP yet")

    def order_by_number(self, customer_id: str, order_number: str) -> dict | None:
        raise Unavailable("orders are not linked to customers in the ERP yet")
