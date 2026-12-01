import json
from datetime import date
from types import SimpleNamespace as NS

import httpx, pytest
from fastapi.testclient import TestClient
from google.genai import types

from app import main
from app.config import Settings, get_settings
from app.erp import ErpError, MockSource, Postgrest, SupabaseSource, Unavailable
from app.llm import run_chat
from app.periods import resolve_period
from app.tools import ADMIN_SYSTEM, ADMIN_TOOLS, CUSTOMER_TOOLS, Ctx


# ---------- scripted fake Gemini ----------
class FakeLLM:
    """First call -> function call(s); next call -> plain text built from the tool result it was given."""
    def __init__(self, calls):
        self.calls, self.seen = calls, []
        self.models = self

    def generate_content(self, model, contents, config):
        self.seen.append(contents)
        last = contents[-1]
        got_result = any(p.function_response for p in last.parts)
        if not got_result and self.calls:
            fcs = [NS(name=n, args=a) for n, a in self.calls]
            content = types.Content(role="model", parts=[types.Part.from_function_call(name=n, args=a) for n, a in self.calls])
            return NS(function_calls=fcs, text=None, candidates=[NS(content=content)])
        res = [p.function_response.response for p in last.parts if p.function_response]
        return NS(function_calls=None, text="ANSWER:" + json.dumps(res, default=str), candidates=[])


def ask(tools, calls, msg="q", user="u1", source=None, history=None):
    llm = FakeLLM(calls)
    reply, used = run_chat(llm, "m", "sys", tools, Ctx(source or MockSource(), user), history or [], msg)
    return reply, used, llm


# ---------- periods ----------
def test_periods():
    t = date(2026, 11, 3)
    assert resolve_period("this_month", t)[:2] == (date(2026, 11, 1), t)
    assert resolve_period("last_month", t)[:2] == (date(2026, 10, 1), date(2026, 10, 31))
    assert resolve_period("this_quarter", t)[0] == date(2026, 10, 1)
    assert resolve_period("last_7_days", t)[0] == date(2026, 10, 28)
    with pytest.raises(ValueError):
        resolve_period("next_decade", t)


# ---------- admin tools ----------
def test_admin_summary_uses_python_math_and_flags_demo():
    reply, used, _ = ask(ADMIN_TOOLS, [("get_finance_summary", {"period": "this_month"})])
    res = json.loads(reply[len("ANSWER:"):])[0]["result"]
    assert res["demo_data"] is True
    assert res["estimated_net_profit"] == 317156 - 273000 - 438700
    assert used == [{"tool": "get_finance_summary", "args": {"period": "this_month"}, "ok": True}]


def test_missing_table_reports_unavailable_not_a_guess():
    class NoSales(MockSource):
        def revenue(self, s, e): raise Unavailable("'sales_orders' does not exist in the ERP yet")
    reply, _, _ = ask(ADMIN_TOOLS, [("get_finance_summary", {"period": "this_month"})], source=NoSales())
    res = json.loads(reply[len("ANSWER:"):])[0]["result"]
    assert res["revenue"]["available"] is False
    assert res["estimated_net_profit"]["available"] is False


def test_bad_period_and_unknown_tool_are_handled():
    reply, used, _ = ask(ADMIN_TOOLS, [("get_finance_summary", {"period": "whenever"})])
    assert "error" in reply
    reply, used, _ = ask(ADMIN_TOOLS, [("delete_everything", {})])
    assert "unknown tool" in reply and used[0]["ok"] is False


def test_admin_has_no_write_tools():
    write_verbs = ("create", "update", "delete", "approve", "pay", "place", "cancel", "refund", "send", "write", "insert")
    assert not [t.name for t in ADMIN_TOOLS + CUSTOMER_TOOLS if any(v in t.name for v in write_verbs)]
    assert "read-only" in ADMIN_SYSTEM


# ---------- customer isolation ----------
class Spy(MockSource):
    def __init__(self): self.asked = []
    def order_by_number(self, cid, num): self.asked.append(cid); return super().order_by_number(cid, num)
    def my_orders(self, cid, limit=5): self.asked.append(cid); return super().my_orders(cid, limit)


def test_llm_cannot_override_customer_identity():
    spy = Spy()
    ask(CUSTOMER_TOOLS, [("get_order_status", {"order_number": "ORD-9012", "customer_id": "someone-else"})],
        user="me", source=spy)
    assert spy.asked == ["me"]


def test_anonymous_cannot_see_orders():
    reply, _, _ = ask(CUSTOMER_TOOLS, [("get_my_orders", {})], user=None)
    assert "login_required" in reply
    reply, _, _ = ask(CUSTOMER_TOOLS, [("get_order_status", {"order_number": "ORD-9012"})], user=None)
    assert "login_required" in reply


def test_order_number_validation_and_search_sanitising():
    reply, _, _ = ask(CUSTOMER_TOOLS, [("get_order_status", {"order_number": "x' or 1=1 --"})])
    assert "invalid order number" in reply
    reply, _, _ = ask(CUSTOMER_TOOLS, [("search_products", {"query": "rice),or=(id.gt.0"})])
    assert "products" in reply            # punctuation stripped, no crash


def test_catalogue_exposes_no_cost_or_exact_stock():
    items = MockSource().search_products("rice", None)
    assert set(items[0]) == {"name", "category", "retail_price", "stock_status"}


# ---------- real PostgREST layer (mocked HTTP) ----------
def pg_with(handler):
    return Postgrest("https://x.supabase.co", "anon", "user-jwt", httpx.Client(transport=httpx.MockTransport(handler)))


def test_postgrest_uses_user_jwt_and_aggregates_vendor_spend():
    seen = {}
    def h(req):
        seen["auth"] = req.headers["authorization"]; seen["url"] = str(req.url)
        return httpx.Response(200, json=[
            {"po_number": "A", "total_amount": "100.50", "vendors": {"name": "V1"}},
            {"po_number": "B", "total_amount": "50", "vendors": {"name": "V1"}},
            {"po_number": "C", "total_amount": "20", "vendors": {"name": "V2"}}])
    out = SupabaseSource(pg_with(h)).procurement(date(2026, 11, 1), date(2026, 11, 3))
    assert seen["auth"] == "Bearer user-jwt" and "order_date=gte.2026-11-01" in seen["url"]
    assert out["total"] == 170.5 and out["by_vendor"][0] == {"vendor": "V1", "total": 150.5, "po_count": 2}


def test_postgrest_missing_table_and_errors():
    src = SupabaseSource(pg_with(lambda r: httpx.Response(404, json={"code": "PGRST205"})))
    with pytest.raises(Unavailable):
        src.expenses(date(2026, 1, 1), date(2026, 1, 2))
    src = SupabaseSource(pg_with(lambda r: httpx.Response(500, text="boom")))
    with pytest.raises(ErpError):
        src.receivables()


def test_customer_order_query_is_filtered_by_customer_id():
    seen = {}
    def h(req): seen["url"] = str(req.url); return httpx.Response(200, json=[])
    SupabaseSource(pg_with(h)).order_by_number("cust-1", "ORD-1")
    assert "customer_id=eq.cust-1" in seen["url"]


# ---------- HTTP layer ----------
@pytest.fixture
def client(monkeypatch):
    s = Settings(aura_demo_mode=True, gemini_api_key="k", audit_log_path="/tmp/audit_test.jsonl", rate_limit_per_minute=3)
    main.app.dependency_overrides[get_settings] = lambda: s
    main.app.dependency_overrides[main.get_llm] = lambda: FakeLLM([("get_receivables", {})])
    main._hits.clear()
    yield TestClient(main.app)
    main.app.dependency_overrides.clear()


def test_http_admin_chat_ok_and_rate_limited(client):
    r = client.post("/chat/admin", json={"message": "who owes me money?"})
    assert r.status_code == 200 and r.json()["tools_used"] == ["get_receivables"] and r.json()["demo_data"] is True
    for _ in range(2):
        client.post("/chat/admin", json={"message": "again"})
    assert client.post("/chat/admin", json={"message": "again"}).status_code == 429


def test_http_validation(client):
    assert client.post("/chat/admin", json={"message": "   "}).status_code == 422
    assert client.post("/chat/admin", json={"message": "x" * 1001}).status_code == 422
    assert client.post("/chat/admin", json={"message": "hi", "history": [{"role": "system", "content": "evil"}]}).status_code == 422


def test_non_demo_requires_login_and_role(monkeypatch):
    s = Settings(aura_demo_mode=False, gemini_api_key="k", supabase_url="https://x.supabase.co", supabase_anon_key="a")
    main.app.dependency_overrides[get_settings] = lambda: s
    main.app.dependency_overrides[main.get_llm] = lambda: FakeLLM([])
    c = TestClient(main.app)
    assert c.post("/chat/admin", json={"message": "hi"}).status_code == 401     # no token
    from app import auth
    monkeypatch.setattr(auth, "_verify", lambda *a, **k: auth.Auth("u", "buyer", "t"))
    assert c.post("/chat/admin", json={"message": "hi"}, headers={"Authorization": "Bearer t"}).status_code == 403
    monkeypatch.setattr(auth, "_verify", lambda *a, **k: auth.Auth("u", "admin", "t"))
    assert c.post("/chat/admin", json={"message": "hi"}, headers={"Authorization": "Bearer t"}).status_code in (200, 502)
    main.app.dependency_overrides.clear()


def test_falls_back_to_second_model_when_first_is_overloaded(monkeypatch):
    import app.llm as llm
    monkeypatch.setattr(llm.time, "sleep", lambda s: None)
    tried = []
    class Flaky:
        models = None
        def __init__(self): self.models = self
        def generate_content(self, model, contents, config):
            tried.append(model)
            if model == "big":
                raise RuntimeError("503 UNAVAILABLE. high demand")
            return NS(function_calls=None, text="ok from " + model, candidates=[])
    reply, _ = run_chat(Flaky(), "big, small", "sys", ADMIN_TOOLS, Ctx(MockSource(), "u"), [], "hi")
    assert reply == "ok from small" and tried == ["big", "big", "big", "small"]


def test_non_transient_errors_are_not_retried(monkeypatch):
    import app.llm as llm
    monkeypatch.setattr(llm.time, "sleep", lambda s: None)
    n = []
    class Bad:
        def __init__(self): self.models = self
        def generate_content(self, model, contents, config): n.append(1); raise RuntimeError("404 model not found")
    with pytest.raises(RuntimeError):
        run_chat(Bad(), "a,b", "sys", ADMIN_TOOLS, Ctx(MockSource(), "u"), [], "hi")
    assert len(n) == 1


# ---------- follow-up action buttons ----------
from app.actions import REGISTRY, suggest_actions


def R(tool, result, args=None):
    return {"tool": tool, "args": args or {}, "result": result}


def test_admin_actions_are_rule_based():
    po = R("get_open_purchase_orders", {"purchase_orders": [{"po_number": "PO-2041"}]})
    assert suggest_actions("admin", [po]) == [{"id": "review_purchase_orders", "label": "Review purchase orders", "params": {"po_number": "PO-2041"}}]
    two = R("get_open_purchase_orders", {"purchase_orders": [{"po_number": "A"}, {"po_number": "B"}]})
    assert suggest_actions("admin", [two])[0]["params"] == {}                 # many POs -> open the list, no single id
    assert suggest_actions("admin", [R("get_receivables", {"overdue_count": 1})])[0]["id"] == "review_overdue_invoices"
    assert suggest_actions("admin", [R("get_receivables", {"overdue_count": 0})]) == []
    assert suggest_actions("admin", [R("get_finance_summary", {"x": 1})])[0]["id"] == "open_finance"


def test_no_button_when_data_missing_or_error():
    assert suggest_actions("admin", [R("get_receivables", {"available": False, "reason": "x"})]) == []
    assert suggest_actions("admin", [R("get_finance_summary", {"error": "bad period"})]) == []
    assert suggest_actions("customer", [R("get_order_status", {"found": False})]) == []


def test_customer_never_gets_admin_actions_and_vice_versa():
    assert suggest_actions("customer", [R("get_receivables", {"overdue_count": 3})]) == []
    assert suggest_actions("admin", [R("get_order_status", {"order": {"order_number": "ORD-1"}})]) == []
    out = suggest_actions("customer", [R("get_order_status", {"order": {"order_number": "ORD-9012"}})])
    assert out[0]["id"] == "track_order" and out[0]["params"] == {"order_number": "ORD-9012"}


def test_params_are_whitelisted_and_sanitised():
    evil = R("search_products", {"count": 1}, args={"query": "rice'); DROP TABLE x;--<script>"})
    assert suggest_actions("customer", [evil])[0]["params"] == {}            # unsafe characters -> param dropped
    ok = R("search_products", {"count": 1}, args={"query": "basmati rice"})
    assert suggest_actions("customer", [ok])[0]["params"] == {"query": "basmati rice"}
    from app.actions import _clean
    assert _clean(REGISTRY["open_finance"], {"anything": "x"}) == {}           # action takes no params


def test_max_three_unique_actions():
    many = [R("get_finance_summary", {"a": 1}), R("get_expense_breakdown", {"a": 1}), R("get_procurement_spend", {"a": 1}),
            R("get_receivables", {"overdue_count": 2}), R("get_open_purchase_orders", {"purchase_orders": [{"po_number": "P"}]})]
    out = suggest_actions("admin", many)
    assert len(out) == 3 and len({a["id"] for a in out}) == 3


def test_http_returns_actions_and_click_is_logged(client):
    r = client.post("/chat/admin", json={"message": "who owes me money?"})
    body = r.json()
    assert [a["id"] for a in body["actions"]] == ["review_overdue_invoices"]
    c = client.post("/chat/action-click", json={"kind": "admin", "request_id": body["request_id"], "action_id": "review_overdue_invoices"})
    assert c.status_code == 200
    assert client.post("/chat/action-click", json={"kind": "admin", "request_id": "x", "action_id": "track_order"}).status_code == 422
    assert client.post("/chat/action-click", json={"kind": "customer", "request_id": "x", "action_id": "nope"}).status_code == 422


# ---------- manager bot (stock, restock, suppliers) ----------
from app.tools import MANAGER_TOOLS, ADMIN_TOOLS as _ADMIN, MANAGER_SYSTEM
from app.auth import authenticate_roles, Auth
from fastapi import HTTPException


def test_manager_tools_are_read_only_and_have_no_finance():
    names = [t.name for t in MANAGER_TOOLS]
    assert "get_low_stock" in names and "get_supplier_performance" in names
    finance = {"get_finance_summary", "get_expense_breakdown", "get_receivables", "get_procurement_spend"}
    assert not finance & set(names)                     # managers can never reach finance tools
    assert not [n for n in names if any(v in n for v in ("create", "update", "delete", "approve", "pay", "place", "cancel", "send"))]
    assert "Do not discuss profit" in MANAGER_SYSTEM


def test_manager_low_stock_and_stock_level_demo():
    reply, used, _ = ask(MANAGER_TOOLS, [("get_low_stock", {})])
    res = json.loads(reply[len("ANSWER:"):])[0]["result"]
    assert res["count"] == 4 and res["items"][0]["product"] == "Masala Chai 500g" and "reorder level" in res["basis"]
    reply, _, _ = ask(MANAGER_TOOLS, [("get_stock_level", {"product": "rice"})])
    assert "Basmati" in reply
    reply, _, _ = ask(MANAGER_TOOLS, [("get_stock_level", {"product": "x"})])
    assert "too short" in reply


def test_manager_supplier_tools_demo():
    reply, _, _ = ask(MANAGER_TOOLS, [("get_supplier_performance", {"name": "freshfarm"})])
    assert "FreshFarm" in reply and "avg_delivery" in reply
    reply, _, _ = ask(MANAGER_TOOLS, [("get_supplier_performance", {"name": "nobody"})])
    assert '"found": false' in reply
    reply, _, _ = ask(MANAGER_TOOLS, [("get_suppliers", {"query": "zzz"})])
    assert '"count": 0' in reply


def test_low_stock_falls_back_to_threshold_when_no_reorder_column():
    calls = []
    def h(req):
        calls.append(str(req.url))
        if "reorder_level" in str(req.url):
            return httpx.Response(400, json={"code": "42703", "message": "column does not exist"})
        return httpx.Response(200, json=[{"sku": "A", "product_name": "Dal", "quantity_on_hand": "4"}])
    out = SupabaseSource(pg_with(h)).low_stock(10)
    assert "threshold" in out["basis"] and out["items"][0]["product"] == "Dal"
    assert any("quantity_on_hand=lte.10" in c for c in calls)


def test_low_stock_uses_reorder_level_when_available():
    rows = [{"sku": "A", "product_name": "Dal", "quantity_on_hand": "4", "reorder_level": "10"},
            {"sku": "B", "product_name": "Rice", "quantity_on_hand": "50", "reorder_level": "10"},
            {"sku": "C", "product_name": "Tea", "quantity_on_hand": "1", "reorder_level": None}]
    out = SupabaseSource(pg_with(lambda r: httpx.Response(200, json=rows))).low_stock(10)
    assert [i["sku"] for i in out["items"]] == ["A"] and "reorder level" in out["basis"]


def test_supplier_performance_averages_from_evaluations():
    def h(req):
        u = str(req.url)
        if "/vendors" in u: return httpx.Response(200, json=[{"id": "v1", "name": "FreshFarm", "status": "active", "rating": 4.5}])
        if "vendor_evaluations" in u: return httpx.Response(200, json=[
            {"quality_score": 4, "delivery_score": 2, "cost_score": 3, "overall_rating": "3.00"},
            {"quality_score": 5, "delivery_score": 4, "cost_score": 3, "overall_rating": "4.00"}])
        return httpx.Response(200, json=[{"composite_score": "0.8", "risk_score": "0.2", "confidence": "0.7", "evaluated_at": "2026-09-30"}])
    out = SupabaseSource(pg_with(h)).supplier_performance("fresh")
    assert out["avg_delivery"] == 3.0 and out["avg_overall"] == 3.5 and out["evaluations_count"] == 2
    assert out["latest_ai_score"]["composite_score"] == "0.8"


def test_manager_actions():
    low = R("get_low_stock", {"count": 2, "items": [{"product": "Toor Dal 1kg"}, {"product": "Gel Pens"}]})
    ids = [a["id"] for a in suggest_actions("manager", [low])]
    assert ids == ["review_low_stock", "start_restock_request"]
    one = R("get_low_stock", {"count": 1, "items": [{"product": "Toor Dal 1kg"}]})
    out = suggest_actions("manager", [one])
    assert [a["id"] for a in out] == ["review_low_stock", "start_restock_request", "search_suppliers"]
    assert out[2]["params"] == {"product": "Toor Dal 1kg"}
    none = R("get_suppliers", {"count": 0, "query": "chocolate"})
    assert suggest_actions("manager", [none])[0] == {"id": "search_suppliers", "label": "Search for new suppliers", "params": {"product": "chocolate"}}
    assert suggest_actions("manager", [R("get_low_stock", {"count": 0, "items": []})]) == []
    assert suggest_actions("admin", [low]) == [] and suggest_actions("customer", [low]) == []


def test_role_gate_manager_vs_admin_endpoints(monkeypatch):
    s = Settings(aura_demo_mode=False, supabase_url="https://x.supabase.co", supabase_anon_key="a")
    from app import auth
    for role, mgr_ok, adm_ok in [("buyer", False, False), ("manager", True, False), ("admin", True, True)]:
        monkeypatch.setattr(auth, "_verify", lambda *a, _r=role, **k: Auth("u", _r, "t"))
        def ok(roles):
            try: authenticate_roles("Bearer t", s, roles, "x"); return True
            except HTTPException as e: assert e.status_code == 403; return False
        assert ok(s.manager_roles) == mgr_ok and ok(s.admin_roles) == adm_ok
    with pytest.raises(HTTPException) as e:
        authenticate_roles(None, s, s.manager_roles, "x")
    assert e.value.status_code == 401


def test_http_manager_endpoint_and_click(client):
    main.app.dependency_overrides[main.get_llm] = lambda: FakeLLM([("get_low_stock", {})])
    r = client.post("/chat/manager", json={"message": "what is low?"})
    assert r.status_code == 200 and r.json()["tools_used"] == ["get_low_stock"]
    assert [a["id"] for a in r.json()["actions"]] == ["review_low_stock", "start_restock_request"]
    c = client.post("/chat/action-click", json={"kind": "manager", "request_id": r.json()["request_id"], "action_id": "review_low_stock"})
    assert c.status_code == 200
    assert client.post("/chat/action-click", json={"kind": "admin", "request_id": "x", "action_id": "review_low_stock"}).status_code == 422


def test_wrong_erp_url_is_an_error_not_missing_data():
    src = SupabaseSource(pg_with(lambda r: httpx.Response(404, text="404 page not found")))
    with pytest.raises(ErpError):
        src.receivables()                      # a plain 404 (bad SUPABASE_URL) must NOT look like "table missing"
    src = SupabaseSource(pg_with(lambda r: httpx.Response(404, json={"code": "PGRST205", "message": "Could not find the table"})))
    with pytest.raises(Unavailable):
        src.receivables()                      # a real "table missing" answer still means "not connected yet"


# ---------- one consistent profit definition (database function) ----------
def test_finance_summary_uses_database_function_when_available():
    seen = {}
    def h(req):
        seen["url"] = str(req.url); seen["body"] = json.loads(req.content)
        return httpx.Response(200, json=[{"revenue": 500000, "cogs": 395000, "gross_profit": 105000, "expenses": 72000,
                                          "net_profit": 33000, "orders": 600, "procurement_spend": 280000}])
    res = ask(ADMIN_TOOLS, [("get_finance_summary", {"period": "last_30_days"})], source=SupabaseSource(pg_with(h)))[0]
    out = json.loads(res[len("ANSWER:"):])[0]["result"]
    assert out["estimated_net_profit"] == 33000 and out["cost_of_goods_sold"] == 395000 and out["demo_data"] is False
    assert "/rpc/finance_summary" in seen["url"] and set(seen["body"]) == {"p_from", "p_to"}
    assert "not subtracted again" in out["net_profit_formula"]


def test_finance_summary_falls_back_when_function_missing():
    def h(req):
        u = str(req.url)
        if "/rpc/finance_summary" in u: return httpx.Response(404, json={"code": "PGRST202", "message": "Could not find the function"})
        if "sales_orders" in u: return httpx.Response(200, json=[{"total_amount": "1000"}])
        if "expenses" in u: return httpx.Response(200, json=[{"category": "Fixed", "amount": "200"}])
        return httpx.Response(200, json=[{"po_number": "P", "total_amount": "100", "vendors": {"name": "V"}}])
    res = ask(ADMIN_TOOLS, [("get_finance_summary", {"period": "this_month"})], source=SupabaseSource(pg_with(h)))[0]
    out = json.loads(res[len("ANSWER:"):])[0]["result"]
    assert out["estimated_net_profit"] == 1000 - 200 - 100 and "procurement spend" in out["net_profit_formula"]
