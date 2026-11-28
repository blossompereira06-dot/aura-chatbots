# AURA Chatbots: Beginner Setup Guide

You will run TWO things at the same time, in TWO terminal windows:
1. **Backend** (Python/FastAPI): the chatbot brain, at http://localhost:8000
2. **Frontend** (React/Vite): the admin dashboard with the chat button, at http://localhost:5173

## 0. Install these once
| Tool | Check it works | Get it |
|---|---|---|
| Python 3.10 or newer | `python --version` | python.org (tick "Add Python to PATH" on Windows) |
| Node.js 18 or newer | `node --version` | nodejs.org (LTS) |
| Git | `git --version` | git-scm.com |
| VS Code (editor) | | code.visualstudio.com |

One-time Git identity: `git config --global user.name "Your Name"` and `git config --global user.email "you@example.com"`
Get a free Gemini key: https://aistudio.google.com → "Get API key". Never share it or commit it.

## 1. Unzip the files
Unzip `aura-chatbots.zip` and `aura-admin-react.zip` somewhere easy (e.g. `Documents/aura/`).

## 2. Backend (terminal #1)
```
cd aura-chatbots/backend
python -m venv venv
venv\Scripts\activate            # Windows (cmd).  PowerShell: venv\Scripts\Activate.ps1   Mac/Linux: source venv/bin/activate
pip install -r requirements.txt
copy .env.example .env           # Mac/Linux: cp .env.example .env
```
Open `.env` in VS Code, paste your key after `GEMINI_API_KEY=`, and set `CORS_ORIGINS=http://localhost:5173`. Keep `AURA_DEMO_MODE=true` for now.
```
pytest -q                        # should say: 15 passed
uvicorn app.main:app --reload --port 8000
```
Check: open http://localhost:8000/health (should show `"ok": true`). Try the bot without any frontend at http://localhost:8000/docs → POST /chat/admin → "Try it out" → `{"message":"what is my profit this month?"}`.
Leave this terminal running.

## 3. Frontend (terminal #2)
```
git clone https://github.com/RheaRods/aura-erp.git
cd aura-erp
git checkout -b feature/admin-dashboard-chatbots
npm install
```
Copy files in THIS order (say "replace" if asked):
1. From `aura-admin-react.zip`: the folder `src/admin/`, plus `src/main.jsx` and `tailwind.config.js` → into the repo (same paths).
2. From `aura-chatbots/repo-patch/`: `src/chatbot/` (new folder) and `src/admin/AdminApp.jsx` (replaces the one from step 1).

Create a file named `.env` in the repo root containing one line: `VITE_AURA_API_URL=http://localhost:8000`
```
npm run dev
```
Vite prints a URL like http://localhost:5173/aura-erp/. Open it and add `?admin` at the end:
**http://localhost:5173/aura-erp/?admin**
Click the green **Finance Assistant** button (bottom right) and tap a suggestion.

## 4. If something breaks
| You see | Fix |
|---|---|
| `ModuleNotFoundError` | The venv isn't active. Run the activate line again. |
| PowerShell says scripts are disabled | Use `cmd` instead, or run `Set-ExecutionPolicy -Scope CurrentUser RemoteSigned` |
| Chat says "Failed to fetch" | Backend not running, or `CORS_ORIGINS` in backend `.env` doesn't include your frontend URL. Restart uvicorn after editing `.env`. |
| "Gemini API key is not configured" | Key missing in backend `.env` (restart uvicorn). |
| "assistant is temporarily unavailable" | Look at terminal #1 for the real error. Often a wrong `GEMINI_MODEL` (check AI Studio for the current Flash model name) or free-quota limit (wait a minute). |
| Port already in use | Close the old terminal, or use `--port 8001` and update `VITE_AURA_API_URL`. |
| Blank page | Open the browser console (F12) and read the red error. |

## 5. Which file do I edit to...
| Change | File |
|---|---|
| Add/change what the bot can look up, or its personality/rules | `backend/app/tools.py` |
| Table/column names when Rhea's real tables exist | `backend/app/erp.py` → `SCHEMA` |
| Store hours/returns text the customer bot uses | `backend/app/tools.py` → `STORE_INFO` |
| Chat colours/look | `src/chatbot/ChatWidget.jsx` |
| Suggested-question chips | `AdminFinanceChat.jsx` / `CustomerChat.jsx` |
| Gemini model | backend `.env` → `GEMINI_MODEL` |

## 6. Pushing to GitHub (use a branch + pull request, never straight to main)
```
git status                       # make sure .env is NOT listed. Only src/..., main.jsx, tailwind.config.js
git add src tailwind.config.js
git commit -m "Add admin dashboard (React) and chatbot widgets"
git push -u origin feature/admin-dashboard-chatbots
```
Then open GitHub → "Compare & pull request" → ask Rhea to review.
The backend (`aura-chatbots/backend`) goes into the team's AURA Python service folder/repo (ask the team where). Never commit `.env`, `venv/`, or `chat_audit.jsonl`.

## 7. Later: real data instead of demo
1. Rhea reviews `backend/sql/009_chatbot_contract_PROPOSAL.sql` and creates the tables.
2. In backend `.env`: set `AURA_DEMO_MODE=false`, `SUPABASE_URL`, `SUPABASE_ANON_KEY` (anon key only).
3. The frontend passes the logged-in user's token via `getToken` (see comments in `AdminFinanceChat.jsx`).

## 8. How to explain it (for mentors)
"The chatbot never reads the database itself. Gemini can only call a few read-only tools. Our Python code fetches the data from the ERP API and does the calculations, and Gemini only turns the result into a sentence. It can't change anything, customers can only see their own orders, and every question is logged."
