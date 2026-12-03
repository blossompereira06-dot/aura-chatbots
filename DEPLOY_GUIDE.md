# Publishing on Vercel (frontend + backend) with Supabase

## What you are publishing
```
Browser -> Vercel project 1: frontend (React)  -> Vercel project 2: backend (FastAPI) -> Gemini
                                                                          \-> Supabase (later, with login)
```
**Today's scope: a public DEMO with fake data** (`AURA_DEMO_MODE=true`). Real data on a public site needs a login screen, which is not built yet.
Everything here is from official docs, but I could not deploy to your Vercel account from here, so the first deploy may need a small fix: send me the build log.

## Before you start
1. Your repo on GitHub is updated (SETUP_GUIDE step 1 and 6) and contains `backend`, `frontend`, `database`.
2. Never put secrets in GitHub. You will type them into Vercel's dashboard instead.

## Step 1: Backend on Vercel
1. vercel.com -> **Add New -> Project** -> import `aura-chatbots`.
2. **Root Directory:** `backend` (click Edit and choose the folder). Vercel detects FastAPI by itself (Python 3.12 default; Hobby allows up to 300 s per request).
3. **Environment Variables** (add each, tick Production):
   | Name | Value |
   |---|---|
   | `GEMINI_API_KEY` | your key |
   | `GEMINI_MODEL` | `gemini-3.5-flash-lite,gemini-3.8-flash` |
   | `AURA_DEMO_MODE` | `true` |
   | `AUDIT_LOG_PATH` | `/tmp/chat_audit.jsonl` (the server disk is temporary; the log disappears) |
   | `CORS_ORIGINS` | leave a placeholder for now; set it in step 3 |
4. **Deploy.** Then open `https://<your-backend>.vercel.app/health` (should show `"ok": true`) and `/docs`.

## Step 2: Frontend on Vercel
1. **Add New -> Project** -> the same repo again.
2. **Root Directory:** `frontend`. Framework preset: **Vite** (build `npm run build`, output `dist`).
3. **Environment Variable:** `VITE_AURA_API_URL` = `https://<your-backend>.vercel.app` (no slash at the end).
4. **Deploy.** You get `https://<your-frontend>.vercel.app`.

## Step 3: Let the frontend talk to the backend (CORS)
1. Backend project -> **Settings -> Environment Variables** -> set `CORS_ORIGINS` = `https://<your-frontend>.vercel.app` (comma-separate more, no spaces).
2. **Redeploy** the backend (Deployments -> ... -> Redeploy). Changed variables only apply to new deployments.
3. Open the frontend URL, click **AURA Assistant**, ask "Who owes me money?".
Note: use the production URL. Per-branch preview URLs are different addresses and are not in CORS_ORIGINS.

## If something fails
| Symptom | Likely cause |
|---|---|
| Chat says "Failed to fetch" | CORS_ORIGINS wrong or backend not redeployed; or `VITE_AURA_API_URL` wrong (frontend must be redeployed after changing it) |
| Backend URL shows 404 or build error | Root Directory is not `backend`; open the deployment's **Logs** and send me the last lines |
| Chat says "assistant is temporarily unavailable" | Gemini overloaded or wrong model name: check **Logs**; try the other model first |
| First reply is slow | the function was asleep (cold start) |
| Audit log empty | expected on Vercel (temporary disk); store audits in the database later |
Hobby plan = personal, non-commercial use only: fine for a college project.

## Using Supabase later (real data)
1. Build the database first (`database/README_DATABASE.md`).
2. The frontend needs a login (Supabase Auth). Then on the backend project set `AURA_DEMO_MODE=false`, `SUPABASE_URL`, `SUPABASE_ANON_KEY` (anon key only) and redeploy.
3. In Supabase -> **Authentication -> URL Configuration**, add your frontend URL.
4. Never put the `service_role` key in Vercel or GitHub.

## Using the Laravel backend (later)
On the backend project set `ERP_PROVIDER=laravel`, `LARAVEL_API_URL=https://<laravel-api>` and `AURA_DEMO_MODE=false`, then redeploy.
The Laravel API must be on a **public address**: Vercel cannot reach a Laravel running on a laptop. Details: `LARAVEL_API_GUIDE.md`.

## Safety of a public demo
- Anyone with the link can use the chatbot, which uses **your** Gemini quota (there is a rate limit of 20 messages/minute, shared in demo mode). Share the link only with people you trust.
- Never switch demo mode on with a database that holds real data.
- If a key leaks, delete it in AI Studio and create a new one.

## If Vercel does not work for the backend
Any host that runs Python works: install with `pip install -r requirements.txt` and start with `uvicorn app.main:app --host 0.0.0.0 --port $PORT` (Render and Railway have this style; I have not checked their current free-plan terms, so check before choosing).
