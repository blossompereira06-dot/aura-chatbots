# Login Integration Guide (owner console + chatbots)

> **For the teammate adding login, and for their AI assistant.** Read it all, fill in section 11, then follow sections 4-9.
> Do not guess names, URLs or table names. If something is missing, ask the person who gave you this file.

## 1. What exists today
- `frontend/` is a React + Vite + Tailwind app. It shows the **owner console** (7 tabs) and a floating **AURA Assistant** chat.
- Today there is **no login**: `main.jsx` renders `<AdminApp />` as a demo owner, and the numbers on screen are built-in demo data.
- The chat talks to the FastAPI backend (`backend/`). In demo mode (`AURA_DEMO_MODE=true`) the backend needs no login and answers from fake data.
- `AdminApp` is **already login-ready**; you do not need to edit the console pages.

## 2. Your task (and only your task)
Add a login so that:
1. A signed-out visitor sees a login form, not the console.
2. After login, `AdminApp` receives the user's **name, email, role** and a way to get the **access token**.
3. The chat sends that token to the backend, so the backend can use real data and enforce roles.
4. Sign out works, and an expired session sends the user back to the login form.

Out of scope for this task (others/later): reading dashboard numbers from the database, the Laravel API, the customer app.

## 3. The contract: `AdminApp` props (all optional; without them it is the demo owner)
```jsx
<AdminApp
  role="admin"                         // 'admin' | 'manager'. Anything else (e.g. 'buyer', null) shows a "No access" screen
  user={{ name, email, role }}         // shown in the header
  getToken={async () => accessToken}   // returns the login token (string or null); sent to the backend as "Authorization: Bearer <token>"
  onSignOut={() => ...}                // called by "Sign out" AND when the backend answers 401 (expired session)
/>
```
What `role` changes in the UI (UX only; the real checks are on the server and in the database):
| role | console tabs | chat |
|---|---|---|
| `admin` | all 7 | switch: Finance + Stock & suppliers |
| `manager` | Products & Inventory, Procurement | Stock & suppliers only |
| anything else | none ("No access" screen) | none |
Tab rules live in `ROLE_ROUTES` in `src/admin/layout.jsx` (confirm with the team what managers may see).
Dev-only preview: `npm run dev` then `http://localhost:5173/?role=manager`. It is ignored in production builds.

## 4. Supabase login (the team's database is on Supabase) - ready templates
Templates are in `frontend/auth-template/`. They compile, and the flow was browser-tested with a **fake** Supabase client
(login form, wrong password, role-based tabs, token sent to the chatbot, sign out). **They have not been tested against a live Supabase project: that is your first test.**
1. `cd frontend` then `npm install @supabase/supabase-js`
2. Copy `auth-template/supabaseClient.js` and `auth-template/AuthGate.jsx` into a new folder `src/auth/`.
3. Replace `src/main.jsx` with `auth-template/main.jsx.example`.
4. `frontend/.env`:
   ```
   VITE_AURA_API_URL=http://localhost:8000
   VITE_SUPABASE_URL=https://<project>.supabase.co
   VITE_SUPABASE_ANON_KEY=<anon public key>
   ```
5. Run it: sign in with a real user. Expected: the role comes from the database function `public.current_user_role()`
   (reads `user_profiles.role`; allowed values in the schema: `buyer`, `manager`, `admin`).

## 5. Backend settings for real data with SUPABASE login (backend `.env`, or Vercel environment variables). For Laravel see section 7.
```
AURA_DEMO_MODE=false
SUPABASE_URL=https://<project>.supabase.co
SUPABASE_ANON_KEY=<anon public key>
GEMINI_API_KEY=...            GEMINI_MODEL=gemini-3.5-flash-lite,gemini-3.8-flash
CORS_ORIGINS=http://localhost:5173,https://<frontend>.vercel.app
```
How it works: the backend checks the token with Supabase (`/auth/v1/user`), reads the role from `user_profiles`, and queries the database **with the user's own token**, so row-level security applies.
Endpoints: `/chat/admin` needs `admin`; `/chat/manager` needs `manager` or `admin`; `/chat/customer` works logged-out (catalogue only) and needs a login for orders.
Errors the UI already handles: **401** = not logged in or expired (the chat calls `onSignOut`); **403** = role not allowed.
**Never** set `AURA_DEMO_MODE=false` until login works, and **never** `true` on a database with real data.

## 6. Supabase dashboard settings
- **Authentication -> Users**: create test users (tick Auto Confirm). Migration 008 auto-creates their `user_profiles` row with the default role.
- Set roles (SQL Editor): `UPDATE user_profiles SET role = 'admin' WHERE id = (SELECT id FROM auth.users WHERE email = '...');`
- **Authentication -> URL Configuration**: add `http://localhost:5173` and your Vercel frontend address to the allowed URLs.
- The finance and stock bots need tables from `database/010_dashboard_data.sql` (sales, expenses, invoices, reorder levels). Without them the finance bot says "that data is not connected yet": expected, not a login bug.

## 7. If the team's login is Laravel (Sanctum) - the backend is Laravel
Everything on the console side stays the same; only the login wrapper and the chatbot backend's settings change.
1. Use `frontend/auth-template-laravel/` instead of `auth-template/` (copy `laravelClient.js` and `AuthGate.jsx` into `src/auth/`, and `main.jsx.example` as `src/main.jsx`). No Supabase package is needed.
   It was browser-tested against a **fake Laravel** (`backend/tools/fake_laravel.py`): login form, wrong password, role tabs, token to the chatbot, reload keeps the login, sign out. **Not yet tested against the real Laravel API.**
2. `frontend/.env`: `VITE_AURA_API_URL=...` and `VITE_LARAVEL_API_URL=https://<laravel-api>`.
3. Laravel must provide `POST /api/login`, `POST /api/logout`, `GET /api/me` (see `LARAVEL_API_GUIDE.md`) and allow the console's address in `config/cors.php`.
4. Chatbot backend settings: `ERP_PROVIDER=laravel`, `LARAVEL_API_URL=https://<laravel-api>`, `AURA_DEMO_MODE=false`. The backend verifies each token with `GET /api/me` and reads data through the Laravel endpoints; Laravel enforces the roles.
5. Do not mix Supabase login and Laravel login in one deployment.

## 8. Security rules
- Anon key only in the frontend; **never** the `service_role` key (not in code, `.env` files, Vercel variables for the frontend, or GitHub).
- Never commit `.env` files. Variables must start with `VITE_` to reach the browser. After changing them on Vercel, **redeploy**.
- Client-side role checks are only for a tidy UI. The backend and the database decide what a user may read. Never trust a role sent by the browser.
- **Roles:** the database has no `customer` role, and migration 008 gives every new sign-up the default role (`buyer`). Customers of the shop app and staff must not share roles by accident: agree this with the team. Anyone without `admin`/`manager` sees only "No access" in this console.
- Supabase stores the session in the browser's local storage (the library default). Sign out clears it.

## 9. Test checklist (do all before merging)
- [ ] Signed out -> only the login form; wrong password shows an error.
- [ ] Admin account -> 7 tabs and both chat assistants; "Who owes me money?" works.
- [ ] Manager account -> only 2 tabs; typing `#finance` in the address bar does not open Finance; only the stock assistant.
- [ ] Buyer/no-role account -> "No access" screen.
- [ ] Manager token on `/chat/admin` -> 403 (try in `http://localhost:8000/docs`).
- [ ] Sign out returns to the login form; after an hour (or a deleted session) the chat does not hang.
- [ ] `git status` shows no `.env`; `npm run build` passes.

## 10. Git and deployment
- Work on a **branch** (`feature/login`), open a pull request, and merge only when section 9 passes. Do not push straight to `main`.
- Files you may edit: `src/main.jsx`, new `src/auth/*`, `frontend/.env.example`, `package.json` (adds supabase-js). Avoid editing `src/admin/*` and `src/chatbot/*` so nobody gets merge conflicts.
- Vercel: the frontend project needs `VITE_SUPABASE_URL` and `VITE_SUPABASE_ANON_KEY` in addition to `VITE_AURA_API_URL`. Branch preview URLs are new addresses: add them to `CORS_ORIGINS` and Supabase's allowed URLs, or test locally.
- Keep the current public demo (demo mode, fake data) running until the login version is merged and tested.

## 11. FILL IN (before asking the AI to write code)
```
Login system:                 Supabase Auth | Laravel Sanctum | other: ____
Roles that may use the console: admin, manager, ____
What may a manager see (tabs): ____
Supabase project URL:          (send privately; not in this file)
Where is the frontend hosted:  Vercel project ____
Test accounts created:         admin ____  manager ____  buyer ____
```

## 12. Prompt for your AI
> You are helping me add login to the AURA owner console. Read the context above. My details are in section 11 (below).
> Follow sections 4-9 exactly: use the templates in `frontend/auth-template/`, give me complete code for every file you change, say which file each snippet goes in, and do not edit `src/admin/*` or `src/chatbot/*`.
> Keep the anon-key-only and no-committed-secrets rules. Tell me how to test each item in section 9.
> **My section 11 details:** (paste here)
