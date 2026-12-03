from __future__ import annotations
import time
from dataclasses import dataclass
import httpx
from fastapi import HTTPException

from .config import Settings


@dataclass
class Auth:
    user_id: str | None = None
    role: str | None = None
    token: str | None = None


_cache: dict[str, tuple[float, Auth]] = {}   # token -> (expiry, Auth); 60s


def _verify_laravel(token: str, s: Settings, http: httpx.Client) -> Auth:
    """Ask the Laravel API who this token belongs to: GET /api/me -> {"id": ..., "role": "admin"} (optionally wrapped in "data")."""
    from .erp import LARAVEL_PATHS, unwrap
    r = http.get(f"{s.laravel_api_url.rstrip('/')}{LARAVEL_PATHS['me']}",
                 headers={"Authorization": f"Bearer {token}", "Accept": "application/json"})
    if r.status_code != 200:
        raise HTTPException(401, "Invalid or expired login. Please sign in again.")
    me = unwrap(r.json())
    role = me.get("role") or ((me.get("roles") or [None])[0])
    return Auth(str(me["id"]), role, token)


def _verify(token: str, s: Settings, http: httpx.Client, want_role: bool) -> Auth:
    hit = _cache.get(token)
    if hit and hit[0] > time.time():
        return hit[1]
    if s.erp_provider == "laravel":
        a = _verify_laravel(token, s, http)
        _cache[token] = (time.time() + 60, a)
        return a
    h = {"apikey": s.supabase_anon_key, "Authorization": f"Bearer {token}"}
    r = http.get(f"{s.supabase_url.rstrip('/')}/auth/v1/user", headers=h)
    if r.status_code != 200:
        raise HTTPException(401, "Invalid or expired login. Please sign in again.")
    uid = r.json()["id"]
    role = None
    if want_role:
        rr = http.get(f"{s.supabase_url.rstrip('/')}/rest/v1/user_profiles",
                      params={"id": f"eq.{uid}", "select": "role"}, headers=h)
        rows = rr.json() if rr.status_code == 200 else []
        role = rows[0]["role"] if rows else None
    a = Auth(uid, role, token)
    _cache[token] = (time.time() + 60, a)
    return a


def authenticate_roles(authorization: str | None, s: Settings, roles: set[str], what: str,
                       http: httpx.Client | None = None) -> Auth:
    """Server-side role gate. The role comes from the verified login, never from the browser."""
    if s.aura_demo_mode:
        return Auth("demo-admin", "admin", None)
    if not authorization or not authorization.lower().startswith("bearer "):
        raise HTTPException(401, "Login required.")
    a = _verify(authorization[7:], s, http or httpx.Client(timeout=10), want_role=True)
    if a.role not in roles:
        raise HTTPException(403, f"The {what} is not available for your role.")
    return a


def authenticate_admin(authorization: str | None, s: Settings, http: httpx.Client | None = None) -> Auth:
    return authenticate_roles(authorization, s, s.admin_roles, "finance assistant", http)


def authenticate_manager(authorization: str | None, s: Settings, http: httpx.Client | None = None) -> Auth:
    return authenticate_roles(authorization, s, s.manager_roles, "stock & supplier assistant", http)


def authenticate_customer(authorization: str | None, s: Settings, http: httpx.Client | None = None) -> Auth:
    if s.aura_demo_mode:
        return Auth("demo-customer", "customer", None)
    if not authorization or not authorization.lower().startswith("bearer "):
        return Auth()          # anonymous: catalogue + store info only
    return _verify(authorization[7:], s, http or httpx.Client(timeout=10), want_role=False)
