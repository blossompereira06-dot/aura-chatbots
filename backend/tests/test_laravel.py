"""Laravel mode: same bots, data and login come from the team's Laravel API (ERP_PROVIDER=laravel)."""
import json
from datetime import date
from types import SimpleNamespace as NS

import httpx
import pytest
from fastapi import HTTPException

from app import auth, main
from app.config import Settings
from app.erp import ErpError, LaravelApi, LaravelSource, Unavailable, unwrap
from app.tools import ADMIN_TOOLS, CUSTOMER_TOOLS, MANAGER_TOOLS, Ctx

BASE = "https://erp.example.com"
ROUTE_MISSING = {"message": "The route api/finance/summary could not be found."}


def api_with(handler, token="tok-123"):
    return LaravelApi(BASE, token, httpx.Client(transport=httpx.MockTransport(handler)))


def call(tools, name, args, src, uid=None):
    return next(t for t in tools if t.name == name).fn(args, Ctx(src, uid))


def test_unwrap_accepts_plain_and_laravel_resource_shapes():
    assert unwrap({"data": [1, 2]}) == [1, 2]
    assert unwrap({"data": [1], "links": {}, "meta": {"total": 1}}) == [1]      # paginated resource
    assert unwrap({"total": 5, "data": 1}) == {"total": 5, "data": 1}           # a real object that happens to have "data": not unwrapped
    assert unwrap([1, 2]) == [1, 2]


def test_token_is_forwarded_and_paths_follow_the_contract():
    seen = []
    def h(req):
        seen.append((req.url.path, dict(req.url.params), req.headers.get("authorization")))
        return httpx.Response(200, json={"data": {"total": 100, "order_count": 3}})
    out = LaravelSource(api_with(h)).revenue(date(2026, 11, 1), date(2026, 11, 30))
    assert out == {"total": 100, "order_count": 3}
    assert seen == [("/api/finance/revenue", {"from": "2026-11-01", "to": "2026-11-30"}, "Bearer tok-123")]


def test_missing_route_means_not_connected_but_other_errors_are_errors():
    src = LaravelSource(api_with(lambda r: httpx.Response(404, json=ROUTE_MISSING)))
    with pytest.raises(Unavailable):
        src.receivables()
    src = LaravelSource(api_with(lambda r: httpx.Response(403, json={"message": "This action is unauthorized."})))
    with pytest.raises(ErpError):
        src.receivables()
    src = LaravelSource(api_with(lambda r: httpx.Response(500, text="boom")))
    with pytest.raises(ErpError):
        src.expenses(date(2026, 1, 1), date(2026, 1, 2))
    src = LaravelSource(api_with(lambda r: httpx.Response(405, json={"message": "The GET method is not supported"})))
    with pytest.raises(Unavailable):
        src.receivables()


def test_unexpected_shape_is_reported_as_not_ready_not_guessed():
    src = LaravelSource(api_with(lambda r: httpx.Response(200, json={"oops": 1})))
    with pytest.raises(Unavailable):
        src.receivables()


def test_resource_404_is_none_for_single_records():
    src = LaravelSource(api_with(lambda r: httpx.Response(404, json={"message": "No query results for model [App\\Models\\Order]."})))
    assert src.order_by_number("ignored", "ORD-1") is None
    assert src.supplier_performance("nobody") is None


def test_customer_identity_comes_from_the_token_not_a_parameter():
    seen = []
    def h(req):
        seen.append((req.url.path, dict(req.url.params), req.headers.get("authorization")))
        return httpx.Response(200, json={"data": [{"order_number": "ORD-1", "status": "completed", "total_amount": 10, "created_at": "2026-11-01"}]})
    src = LaravelSource(api_with(h, token="customer-token"))
    out = call(CUSTOMER_TOOLS, "get_my_orders", {"customer_id": "someone-else"}, src, uid="42")
    assert out["orders"][0]["order_number"] == "ORD-1"
    path, params, authz = seen[0]
    assert path == "/api/me/orders" and authz == "Bearer customer-token"
    assert "customer_id" not in params and "someone-else" not in json.dumps(params)      # nothing identity-like is sent


def test_order_number_goes_in_the_path_and_is_validated_first():
    seen = []
    def h(req): seen.append(req.url.path); return httpx.Response(200, json={"data": {"order_number": "ORD-9012", "status": "completed", "total_amount": 1, "created_at": "x", "delivery_status": "Delivered"}})
    src = LaravelSource(api_with(h))
    assert call(CUSTOMER_TOOLS, "get_order_status", {"order_number": "ORD-9012"}, src, uid="1")["order"]["delivery_status"] == "Delivered"
    assert seen == ["/api/me/orders/ORD-9012"]
    bad = call(CUSTOMER_TOOLS, "get_order_status", {"order_number": "../admin/secrets"}, src, uid="1")
    assert "invalid order number" in json.dumps(bad) and len(seen) == 1                   # never reached Laravel


def test_finance_tool_uses_laravel_summary_and_falls_back_when_route_missing():
    summary = {"revenue": 500000, "cogs": 395000, "gross_profit": 105000, "expenses": 72000, "net_profit": 33000, "orders": 600, "procurement_spend": 280000}
    out = call(ADMIN_TOOLS, "get_finance_summary", {"period": "last_30_days"}, LaravelSource(api_with(lambda r: httpx.Response(200, json={"data": summary}))))
    assert out["estimated_net_profit"] == 33000 and out["cost_of_goods_sold"] == 395000

    def h(req):
        p = req.url.path
        if p == "/api/finance/summary": return httpx.Response(404, json=ROUTE_MISSING)
        if p == "/api/finance/revenue": return httpx.Response(200, json={"total": 1000, "order_count": 4})
        if p == "/api/finance/expenses": return httpx.Response(200, json={"total": 200, "by_category": []})
        return httpx.Response(200, json={"total": 100, "po_count": 1, "by_vendor": []})
    out = call(ADMIN_TOOLS, "get_finance_summary", {"period": "this_month"}, LaravelSource(api_with(h)))
    assert out["estimated_net_profit"] == 1000 - 200 - 100


def test_manager_tools_against_laravel():
    def h(req):
        p = req.url.path
        if p == "/api/inventory/low-stock": return httpx.Response(200, json={"basis": "reorder level", "count": 1, "items": [{"sku": "A", "product": "Dal", "quantity": 4, "reorder_level": 10}]})
        if p == "/api/suppliers": return httpx.Response(200, json={"data": [{"name": "FreshFarm", "status": "active", "rating": 4.6}]})
        if p == "/api/restock-requests": return httpx.Response(200, json={"data": []})
        return httpx.Response(404, json=ROUTE_MISSING)
    src = LaravelSource(api_with(h))
    assert call(MANAGER_TOOLS, "get_low_stock", {}, src)["items"][0]["product"] == "Dal"
    assert call(MANAGER_TOOLS, "get_suppliers", {"query": "fresh"}, src)["count"] == 1
    assert call(MANAGER_TOOLS, "get_pending_restock_requests", {}, src)["requests"] == []
    assert call(MANAGER_TOOLS, "get_stock_level", {"product": "rice"}, src)["available"] is False    # route not built yet -> honest "not connected"


# ---------- login: tokens are verified by Laravel (GET /api/me) ----------
S = Settings(erp_provider="laravel", laravel_api_url=BASE, aura_demo_mode=False)


def http_me(handler): return httpx.Client(transport=httpx.MockTransport(handler))


def test_login_is_verified_with_laravel_me_endpoint():
    auth._cache.clear()
    seen = []
    def h(req): seen.append((req.url.path, req.headers["authorization"])); return httpx.Response(200, json={"data": {"id": 7, "role": "manager"}})
    a = auth.authenticate_manager("Bearer abc", S, http_me(h))
    assert (a.user_id, a.role, a.token) == ("7", "manager", "abc") and seen == [("/api/me", "Bearer abc")]


def test_role_gates_work_with_laravel_roles():
    for role, mgr_ok, adm_ok in [("customer", False, False), ("manager", True, False), ("admin", True, True)]:
        auth._cache.clear()
        h = lambda req, _r=role: httpx.Response(200, json={"id": 1, "role": _r})
        for fn, ok in ((auth.authenticate_manager, mgr_ok), (auth.authenticate_admin, adm_ok)):
            auth._cache.clear()
            if ok: assert fn("Bearer t", S, http_me(h)).role == role
            else:
                with pytest.raises(HTTPException) as e: fn("Bearer t", S, http_me(h))
                assert e.value.status_code == 403


def test_bad_or_missing_laravel_token_is_401():
    auth._cache.clear()
    with pytest.raises(HTTPException) as e:
        auth.authenticate_admin("Bearer bad", S, http_me(lambda r: httpx.Response(401, json={"message": "Unauthenticated."})))
    assert e.value.status_code == 401
    with pytest.raises(HTTPException) as e:
        auth.authenticate_admin(None, S)
    assert e.value.status_code == 401


def test_customer_without_token_is_anonymous_and_with_token_is_identified():
    auth._cache.clear()
    assert auth.authenticate_customer(None, S).user_id is None
    a = auth.authenticate_customer("Bearer c", S, http_me(lambda r: httpx.Response(200, json={"id": 99, "role": "customer"})))
    assert a.user_id == "99"


def test_main_picks_the_laravel_source_and_reports_misconfiguration():
    src = main._source(S, auth.Auth("1", "admin", "tok"))
    assert isinstance(src, LaravelSource) and src.api.headers["Authorization"] == "Bearer tok"
    with pytest.raises(HTTPException) as e:
        main._source(Settings(erp_provider="laravel", laravel_api_url="", aura_demo_mode=False), auth.Auth())
    assert e.value.status_code == 503
