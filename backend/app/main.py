from __future__ import annotations
import json, logging, time, uuid
from collections import defaultdict, deque
from typing import Literal

import httpx
from fastapi import Depends, FastAPI, Header, HTTPException
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel, Field

from .actions import REGISTRY, suggest_actions
from .auth import Auth, authenticate_admin, authenticate_customer, authenticate_manager
from .config import Settings, get_settings
from .erp import ErpError, LaravelApi, LaravelSource, MockSource, Postgrest, SupabaseSource
from .llm import make_client, run_chat
from .tools import ADMIN_SYSTEM, ADMIN_TOOLS, CUSTOMER_SYSTEM, CUSTOMER_TOOLS, MANAGER_SYSTEM, MANAGER_TOOLS, Ctx

log = logging.getLogger("uvicorn.error")
app = FastAPI(title="AURA Chatbots", version="1.1")
_s = get_settings()
app.add_middleware(CORSMiddleware, allow_origins=_s.origins, allow_methods=["POST", "GET"],
                   allow_headers=["Authorization", "Content-Type"])

_hits: dict[str, deque] = defaultdict(deque)
_llm = None


class Turn(BaseModel):
    role: Literal["user", "assistant"]
    content: str = Field(max_length=2000)


class ChatIn(BaseModel):
    message: str
    history: list[Turn] = []


class Action(BaseModel):
    id: str
    label: str
    params: dict[str, str] = {}


class ChatOut(BaseModel):
    reply: str
    tools_used: list[str]
    demo_data: bool
    request_id: str
    actions: list[Action] = []


class ClickIn(BaseModel):
    kind: Literal["admin", "manager", "customer"]
    request_id: str = Field(max_length=16)
    action_id: str = Field(max_length=40)


def get_llm(s: Settings = Depends(get_settings)):
    global _llm
    if not s.gemini_api_key:
        raise HTTPException(503, "Gemini API key is not configured on the server.")
    _llm = _llm or make_client(s.gemini_api_key)
    return _llm


def _rate_limit(key: str, s: Settings):
    q, now = _hits[key], time.time()
    while q and q[0] < now - 60:
        q.popleft()
    if len(q) >= s.rate_limit_per_minute:
        raise HTTPException(429, "You're sending messages too quickly. Please wait a moment.")
    q.append(now)


def _source(s: Settings, auth: Auth):
    if s.aura_demo_mode:
        return MockSource()
    if s.erp_provider == "laravel":
        if not s.laravel_api_url:
            raise HTTPException(503, "ERP connection is not configured.")
        return LaravelSource(LaravelApi(s.laravel_api_url, auth.token))
    if not (s.supabase_url and s.supabase_anon_key):
        raise HTTPException(503, "ERP connection is not configured.")
    return SupabaseSource(Postgrest(s.supabase_url, s.supabase_anon_key, auth.token))


def _write_audit(s: Settings, rec: dict):
    rec = {"ts": time.strftime("%Y-%m-%dT%H:%M:%S"), **rec}
    try:
        with open(s.audit_log_path, "a", encoding="utf-8") as f:
            f.write(json.dumps(rec, ensure_ascii=False) + "\n")
    except OSError:
        pass


def _audit(s: Settings, kind: str, auth: Auth, message: str, used: list[dict], rid: str, status: str,
           actions: list[dict] | None = None):
    _write_audit(s, {"event": "chat", "id": rid, "bot": kind, "user": auth.user_id, "question": message[:300],
                     "tools": [u["tool"] for u in used], "actions_suggested": [a["id"] for a in (actions or [])],
                     "status": status})


def _handle(kind, body: ChatIn, auth: Auth, s: Settings, llm, system, tools) -> ChatOut:
    msg = body.message.strip()
    if not msg:
        raise HTTPException(422, "Message is empty.")
    if len(msg) > s.max_message_chars:
        raise HTTPException(422, f"Message too long (max {s.max_message_chars} characters).")
    _rate_limit(auth.user_id or "anon", s)
    rid, src = uuid.uuid4().hex[:8], _source(s, auth)
    history = [t.model_dump() for t in body.history[-s.max_history_turns:]]
    results: list[dict] = []
    try:
        reply, used = run_chat(llm, s.gemini_model, system, tools, Ctx(src, auth.user_id), history, msg, results)
        actions = suggest_actions(kind, results)
        _audit(s, kind, auth, msg, used, rid, "ok", actions)
    except (ErpError, httpx.HTTPError):
        log.exception("ERP call failed")
        _audit(s, kind, auth, msg, [], rid, "erp_error")
        raise HTTPException(502, "I couldn't reach the store data right now. Please try again shortly.")
    except Exception:
        log.exception("Chat failed")
        _audit(s, kind, auth, msg, [], rid, "llm_error")
        raise HTTPException(502, "The assistant is temporarily unavailable. Please try again shortly.")
    return ChatOut(reply=reply, tools_used=[u["tool"] for u in used], demo_data=src.demo,
                   request_id=rid, actions=actions)


@app.post("/chat/admin", response_model=ChatOut)
def chat_admin(body: ChatIn, authorization: str | None = Header(None),
               s: Settings = Depends(get_settings), llm=Depends(get_llm)):
    return _handle("admin", body, authenticate_admin(authorization, s), s, llm, ADMIN_SYSTEM, ADMIN_TOOLS)


@app.post("/chat/manager", response_model=ChatOut)
def chat_manager(body: ChatIn, authorization: str | None = Header(None),
                 s: Settings = Depends(get_settings), llm=Depends(get_llm)):
    return _handle("manager", body, authenticate_manager(authorization, s), s, llm, MANAGER_SYSTEM, MANAGER_TOOLS)


@app.post("/chat/customer", response_model=ChatOut)
def chat_customer(body: ChatIn, authorization: str | None = Header(None),
                  s: Settings = Depends(get_settings), llm=Depends(get_llm)):
    return _handle("customer", body, authenticate_customer(authorization, s), s, llm, CUSTOMER_SYSTEM, CUSTOMER_TOOLS)


@app.post("/chat/action-click")
def action_click(body: ClickIn, authorization: str | None = Header(None), s: Settings = Depends(get_settings)):
    """The browser reports that the user clicked a suggested action (for the audit trail). Does NOT perform the action."""
    if body.kind == "admin":
        auth = authenticate_admin(authorization, s)
    elif body.kind == "manager":
        auth = authenticate_manager(authorization, s)
    else:
        auth = authenticate_customer(authorization, s)
    d = REGISTRY.get(body.action_id)
    if not d or d.audience != body.kind:
        raise HTTPException(422, "Unknown action.")
    _rate_limit(auth.user_id or "anon", s)
    _write_audit(s, {"event": "action_clicked", "id": body.request_id, "bot": body.kind,
                     "user": auth.user_id, "action": body.action_id})
    return {"ok": True}


@app.get("/health")
def health(s: Settings = Depends(get_settings)):
    return {"ok": True, "demo_mode": s.aura_demo_mode, "erp_provider": s.erp_provider, "model": s.gemini_model, "gemini_key_set": bool(s.gemini_api_key)}
