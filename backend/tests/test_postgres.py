"""Direct Postgres provider (ERP_PROVIDER=postgres).

Login/config tests always run. Query tests need a database loaded with
database/020_schema_from_erp.sql + 021_rhea_supplier_seed.sql + 022_seed_sales_stock_procurement.sql and
run only when AURA_TEST_DB_URL is set, e.g.
  AURA_TEST_DB_URL=postgresql://user:pass@localhost:5432/dbname  python -m pytest tests/test_postgres.py
"""
import os
from datetime import date

import pytest
from fastapi import HTTPException

from app import auth
from app.config import Settings
from app.erp import Unavailable
from app.tools import ADMIN_TOOLS, CUSTOMER_TOOLS, MANAGER_TOOLS, Ctx

DB = os.environ.get("AURA_TEST_DB_URL", "")
needs_db = pytest.mark.skipif(not DB, reason="set AURA_TEST_DB_URL to run the database tests")


def S(**kw):
    return Settings(_env_file=None, erp_provider="postgres", supabase_db_url="postgresql://x", **kw)


# ---------------- login / config (no database needed) ----------------
def test_postgres_provider_without_sandbox_refuses_everyone():
    for fn in (auth.authenticate_admin, auth.authenticate_manager, auth.authenticate_customer):
        with pytest.raises(HTTPException) as e:
            fn("Bearer anything", S())
        assert e.value.status_code == 503


def test_sandbox_skips_login_with_the_right_role():
    s = S(aura_sandbox=True)
    assert auth.authenticate_admin(None, s).role == "admin"
    assert auth.authenticate_manager(None, s).role in s.manager_roles
    assert auth.authenticate_customer(None, s).role == "customer"


def test_sandbox_refuses_a_non_local_frontend():
    with pytest.raises(ValueError):
        S(aura_sandbox=True, cors_origins="https://aura.example.com")
    S(aura_sandbox=True, cors_origins="http://localhost:5173,http://127.0.0.1:5173")


# ---------------- queries (need the sandbox database) ----------------
@pytest.fixture(scope="module")
def src():
    from app.pgsource import PostgresSource
    return PostgresSource(DB, demo=True)


def run(tools, name, args, src, uid=None):
    return next(t for t in tools if t.name == name).fn(args, Ctx(src, uid))


@needs_db
def test_revenue_matches_sql_and_flags_missing_days(src):
    r = src.revenue(date(2026, 10, 2), date(2026, 12, 4))
    assert r["total"] > 0 and r["order_count"] > 1000
    assert "newest sales data" in r["note"]            # window runs past the last sale
    assert src.revenue(date(2026, 12, 1), date(2026, 12, 4))["total"] == 0


@needs_db
def test_low_stock_uses_reorder_levels_and_sorts_lowest_first(src):
    r = src.low_stock(10)
    assert r["count"] == 11 and r["items"][0]["quantity"] == 0
    assert all(i["quantity"] <= i["reorder_level"] for i in r["items"])
    assert "no stock record" in r["basis"]


@needs_db
def test_stock_level_search_and_wildcards_are_literal(src):
    assert any("Butter" in i["product"] for i in src.stock_level("butter"))
    assert src.stock_level("%") == [] and src.stock_level("_") == []     # LIKE wildcards are not injected


@needs_db
def test_sql_injection_text_is_just_text(src):
    assert src.stock_level("x'; drop table item_master; --") == []
    assert src.search_products("a' or '1'='1", None) == []
    assert src.stock_level("rice")                                       # table still there


@needs_db
def test_suppliers_and_performance(src):
    assert len(src.suppliers(None)) == 5
    p = src.supplier_performance("salcete")
    assert p["vendor"].startswith("Salcete") and p["orders_in_history"] > 0
    assert src.supplier_performance("no such supplier") is None


@needs_db
def test_procurement_and_restock(src):
    p = src.procurement(date(2026, 10, 1), date(2026, 12, 31))
    assert p["po_count"] == 5 and p["total"] > 0
    assert len(src.pending_restock_requests()) == 4
    assert len(src.open_purchase_orders()) == 5


@needs_db
def test_missing_data_is_reported_not_invented(src):
    d = date(2026, 11, 30)
    for call in (lambda: src.expenses(d, d), lambda: src.receivables(), lambda: src.finance_summary(d, d),
                 lambda: src.my_orders("c1"), lambda: src.order_by_number("c1", "ORD-1")):
        with pytest.raises(Unavailable):
            call()
    res = run(ADMIN_TOOLS, "get_finance_summary", {"period": "last_30_days"}, src)
    assert res["revenue"] > 0 and res["estimated_net_profit"]["available"] is False


@needs_db
def test_customer_search_hides_unstocked_products_and_logs_in_for_orders(src):
    res = run(CUSTOMER_TOOLS, "search_products", {"query": "milk"}, src)
    assert res["count"] >= 1 and set(res["products"][0]) == {"name", "category", "retail_price", "stock_status"}
    assert run(CUSTOMER_TOOLS, "get_my_orders", {}, src, uid=None)["error"] == "login_required"
    assert run(CUSTOMER_TOOLS, "get_my_orders", {}, src, uid="u1")["available"] is False


@needs_db
def test_connection_is_read_only(src):
    import psycopg
    with pytest.raises(Exception):
        with src._q() as c:
            c.execute("DELETE FROM item_master")


@needs_db
def test_manager_tools_end_to_end(src):
    assert run(MANAGER_TOOLS, "get_low_stock", {}, src)["count"] == 11
    assert run(MANAGER_TOOLS, "get_supplier_performance", {"name": "varca"}, src)["on_time_rate_pct"] is not None
