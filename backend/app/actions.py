"""
Follow-up action buttons ("Review purchase orders", "Track order", ...).

DESIGN RULES (do not break these):
1. The chatbot NEVER performs the action. It only suggests a button that opens the screen that owns the action.
   The human then does the work (with that screen's own Edit / Confirm / Reject / audit controls).
2. Buttons are chosen by the deterministic rules below, NOT by Gemini, so the AI cannot invent a destination.
3. Only ids listed in REGISTRY can ever be sent to the browser, and only for the right audience.
4. Params are whitelisted per action and sanitised. The destination screen must still check login + role itself.

TO ADD YOUR OWN ACTION (teammates): 1) add an ActionDef to REGISTRY  2) add a rule in suggest_actions()
3) map the id to a screen in the frontend file src/chatbot/actionRoutes.js. See INTEGRATION_CONTEXT.md.
"""
from __future__ import annotations
import re
from dataclasses import dataclass


@dataclass(frozen=True)
class ActionDef:
    id: str
    label: str
    audience: str                    # "admin" (owner console), "manager" (manager dashboard) or "customer" (B2C app)
    params: tuple[str, ...] = ()     # the only params this action may carry
    owner: str = ""                  # who owns the destination screen (module / person)
    when: str = ""                   # plain-English trigger, for documentation


REGISTRY: dict[str, ActionDef] = {a.id: a for a in [
    # ---- admin / owner dashboard ----
    ActionDef("review_purchase_orders", "Review purchase orders", "admin", ("po_number",),
              owner="Procurement / PO-approval (HITL) owner - TO BE CONFIRMED",
              when="get_open_purchase_orders returned at least one open PO"),
    ActionDef("review_overdue_invoices", "View overdue invoices", "admin", (),
              owner="Finance tab (owner dashboard)", when="get_receivables reports overdue_count > 0"),
    ActionDef("open_finance", "Open Finance", "admin", (),
              owner="Finance tab (owner dashboard)", when="a finance summary or expense breakdown was shown"),
    ActionDef("open_procurement", "Open Procurement", "admin", (),
              owner="Procurement / PO-approval (HITL) owner - TO BE CONFIRMED", when="procurement spend was shown"),
    # ---- manager dashboard (stock, restock, suppliers). The admin role may use these too ----
    ActionDef("review_low_stock", "Review low stock", "manager", (),
              owner="Inventory screen owner - TO BE CONFIRMED", when="get_low_stock found items"),
    ActionDef("start_restock_request", "Start a restock request", "manager", ("product",),
              owner="Restock / procurement-request screen owner - TO BE CONFIRMED",
              when="get_low_stock found items (product id only if exactly one)"),
    ActionDef("review_restock_requests", "Review restock requests", "manager", ("request_number",),
              owner="Restock / procurement-request approval (HITL) owner - TO BE CONFIRMED",
              when="get_pending_restock_requests returned requests (id only if exactly one)"),
    ActionDef("search_suppliers", "Search for new suppliers", "manager", ("product",),
              owner="Supplier Discovery module owner - TO BE CONFIRMED",
              when="one low-stock item, or a supplier-name search found nothing"),
    # ---- customer / B2C app ----
    ActionDef("track_order", "Track my order", "customer", ("order_number",),
              owner="B2C order-tracking screen owner - TO BE CONFIRMED", when="an order was found for the logged-in customer"),
    ActionDef("view_products", "See in the shop", "customer", ("query",),
              owner="B2C catalogue screen owner - TO BE CONFIRMED", when="a product search returned results"),
]}

_SAFE_VALUE = re.compile(r"[\w .\-&']{1,40}")


def _clean(defn: ActionDef, params: dict | None) -> dict[str, str]:
    out: dict[str, str] = {}
    for k in defn.params:
        v = (params or {}).get(k)
        if v is None:
            continue
        s = str(v).strip()[:40]
        if _SAFE_VALUE.fullmatch(s):
            out[k] = s
    return out


def _make(action_id: str, params: dict | None = None) -> dict:
    d = REGISTRY[action_id]
    return {"id": d.id, "label": d.label, "params": _clean(d, params)}


def suggest_actions(kind: str, results: list[dict], limit: int = 3) -> list[dict]:
    """results = [{"tool": name, "args": {...}, "result": {...}}, ...] from this chat turn."""
    out: list[dict] = []
    for r in results:
        tool, args, res = r["tool"], r.get("args") or {}, r.get("result")
        if not isinstance(res, dict) or res.get("error") or res.get("available") is False:
            continue                                   # no data -> no button
        if kind == "admin":
            if tool == "get_open_purchase_orders" and res.get("purchase_orders"):
                pos = res["purchase_orders"]
                out.append(_make("review_purchase_orders", {"po_number": pos[0].get("po_number")} if len(pos) == 1 else None))
            elif tool == "get_receivables" and (res.get("overdue_count") or 0) > 0:
                out.append(_make("review_overdue_invoices"))
            elif tool in ("get_finance_summary", "get_expense_breakdown"):
                out.append(_make("open_finance"))
            elif tool == "get_procurement_spend":
                out.append(_make("open_procurement"))
        elif kind == "manager":
            if tool == "get_low_stock" and (res.get("count") or 0) > 0:
                items = res.get("items") or []
                one = items[0].get("product") if len(items) == 1 else None
                out.append(_make("review_low_stock"))
                out.append(_make("start_restock_request", {"product": one} if one else None))
                if one:
                    out.append(_make("search_suppliers", {"product": one}))
            elif tool == "get_pending_restock_requests" and res.get("requests"):
                reqs = res["requests"]
                out.append(_make("review_restock_requests", {"request_number": reqs[0].get("request_number")} if len(reqs) == 1 else None))
            elif tool == "get_suppliers" and res.get("count") == 0 and res.get("query"):
                out.append(_make("search_suppliers", {"product": res["query"]}))
            elif tool == "get_open_purchase_orders" and res.get("purchase_orders"):
                out.append(_make("review_restock_requests"))
        elif kind == "customer":
            if tool == "get_order_status" and res.get("order"):
                out.append(_make("track_order", {"order_number": res["order"].get("order_number")}))
            elif tool == "get_my_orders" and res.get("orders"):
                orders = res["orders"]
                out.append(_make("track_order", {"order_number": orders[0].get("order_number")} if len(orders) == 1 else None))
            elif tool == "search_products" and res.get("count"):
                out.append(_make("view_products", {"query": args.get("query")}))
    seen, uniq = set(), []
    for a in out:
        if a["id"] not in seen:
            seen.add(a["id"]); uniq.append(a)
    return uniq[:limit]
