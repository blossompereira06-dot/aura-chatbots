# AURA: Owner Console + Chatbots

My part of the AURA retail project: the owner/manager/customer **chatbots**, the **owner console** (dashboard UI) and a **database** for them.

```
aura-chatbots/
  backend/     Python FastAPI service: 3 role-scoped chatbots (Gemini), read-only tools, action buttons, tests
  frontend/    React + Vite + Tailwind owner console with the chat window
  database/    SQL for your own Supabase/PostgreSQL sandbox (tables, security rules, 90 days of demo data)
  *.md         guides (see below)
```

## The three bots (role-scoped on the server)
| Endpoint | Who | Answers |
|---|---|---|
| `/chat/admin` | admin | finance: profit, expenses, supplier spend, unpaid invoices |
| `/chat/manager` | manager + admin | stock, low stock, restock requests, suppliers, supplier performance |
| `/chat/customer` | shoppers | products, own orders, store info |

The bots are **read-only**; Gemini can only call a fixed set of tools, and Python does the maths. After an answer, up to 3 **action buttons**
can open the teammate's screen that owns the action (the bot never performs it).

## Quick start (local, demo data)
1. `backend`: `py -m venv venv`, `venv\Scripts\activate`, `pip install -r requirements.txt`, copy `.env.example` to `.env`, add your Gemini key,
   then `python -m pytest -q` (49 pass) and `uvicorn app.main:app --reload --port 8000`.
2. `frontend`: `npm install`, copy `.env.example` to `.env`, `npm run dev`, open http://localhost:5173/.

## Guides
| File | For |
|---|---|
| `SETUP_GUIDE.md` | running everything on your computer + updating this repo from a new zip |
| `DEPLOY_GUIDE.md` | publishing on Vercel (frontend + backend) with Supabase |
| `database/README_DATABASE.md` | building your own Supabase database and testing the bots on it |
| `LOGIN_INTEGRATION.md` | for the teammate adding login: what is ready, exact steps, templates and a test checklist |
| `DATA_MAP.md` | **read first:** what the chatbots need vs what the team's real database has, and the next steps |
| `LARAVEL_API_GUIDE.md` | for the Laravel teammate: login, roles, endpoints, starter code, checklist (and `backend/tools/fake_laravel.py` to compare against) |
| `INTEGRATION_CONTEXT.md` | give this to a teammate's AI to link their module to the chatbot buttons |
| `ERP_API_CONTRACT_FOR_CHATBOTS.md` | for the Laravel/ERP teammate: the read-only endpoints the bots need |

## Two data modes (a setting, not a rewrite)
`ERP_PROVIDER=supabase` reads Supabase directly; `ERP_PROVIDER=laravel` reads the team's Laravel API and verifies logins with it. Demo mode needs neither.

## Security rules (keep these true)
Secrets (`.env`, API keys) are never committed. Supabase **anon** key only; never the `service_role` key. `AURA_DEMO_MODE=true` is for fake data only.
