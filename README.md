# AURA Chatbots (Person 5): Owner Finance Assistant + B2C Customer Assistant

```
React widget ──HTTPS+JWT──► FastAPI (AURA) ──tools (read-only)──► Supabase/PostgREST (ERP, user's own JWT → RLS applies)
                                │
                                └──► Gemini: decides WHICH tool to call, then explains the tool result
```
* **Gemini never sees the database and never does arithmetic.** It picks from a fixed list of read-only tools; Python fetches + computes; Gemini phrases the answer.
* **No write tools exist.** Chatbots cannot approve, pay, order or edit anything (HITL rule).
* **Identity comes from the verified login**, never from LLM arguments (tested). Customers can only reach their own orders.
* If data isn't in the ERP yet, the tool returns `available:false` and the bot says so; it does not estimate.
* Every chat turn is appended to `chat_audit.jsonl` (question, tools used, user, status).

## Run it
```
cd backend
python -m venv venv && source venv/bin/activate      # Windows: venv\Scripts\activate
pip install -r requirements.txt
cp .env.example .env        # add GEMINI_API_KEY; keep AURA_DEMO_MODE=true for first run
uvicorn app.main:app --reload --port 8000
pytest -q                   # 15 tests, no API key needed
```
Frontend: copy `frontend/*` → `src/chatbot/` in aura-erp, add `VITE_AURA_API_URL=http://localhost:8000` to `.env`,
then render `<AdminFinanceChat />` in the admin dashboard and `<CustomerChat getToken={...} />` in the B2C app.
(`repo-patch/` already has this wired into the AdminApp.)

## API contract (for the B2C / mobile teammate)
`POST /chat/admin` and `POST /chat/customer`
Header: `Authorization: Bearer <supabase access token>` (customer: optional, logged-out = catalogue + store info only)
Body: `{ "message": "...", "history": [{"role":"user|assistant","content":"..."}] }` (last 8 turns used)
Reply: `{ "reply", "tools_used": [], "demo_data": bool, "request_id" }`
Errors: 401 login · 403 not admin · 422 bad input · 429 slow down · 502 ERP/LLM down · 503 not configured.

## What I need from teammates
| From | Need |
|---|---|
| Rhea (ERP) | Review `backend/sql/009_chatbot_contract_PROPOSAL.sql`: `expenses`, `customer_invoices`, `sales_orders`, `public_catalog` view. Until they exist, finance bot answers procurement questions only. |
| B2C app owner | Confirm customers log in with Supabase Auth (JWT) and `sales_orders.customer_id = auth.uid()`. If they use their own auth, tell me. |
| Team | Agree the **net-profit definition** (see caveats). |

## Caveats / decisions
* FACT: SDK is `google-genai`; the old `google-generativeai` is deprecated.
* UNVERIFIED: Gemini model names change often and sources I found disagreed. `GEMINI_MODEL` is an env var; check AI Studio for the current Flash model.
* FACT (per Google's terms as reported): free-tier prompts may be used to improve Google's products. Real store finances shouldn't go through the free tier in production; use billing-enabled for real data. Fine for the college demo with demo data.
* `estimated_net_profit = revenue − expenses − procurement spend` is a simple estimate (purchases ≠ cost of goods sold). The admin prototype used `procurement ÷ 4`. Agree one definition.
* Demo data is not period-filtered, so demo "profit" looks negative. A demo artefact.
* `AURA_DEMO_MODE=true` skips login. Never enable with real data.
* The `STORE_INFO` dict in `app/tools.py` holds placeholder policies. The owner must replace them.
* Anon key only; never put the Supabase `service_role` key in AURA.
* Rate limit and login cache are in-memory (single server); fine for a TY demo.
