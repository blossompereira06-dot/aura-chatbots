# Setup guide (Windows, step by step)

You need: Python 3.10+, Node.js 18+, Git, VS Code. Check with `python --version` (or `py --version`), `node --version`, `git --version`.
Gemini key: aistudio.google.com -> Get API key. Keep it private.

## 1. Update your GitHub repo folder from a new zip
Your repo folder is the one that has `backend`, `README.md` and a hidden `.git` folder (e.g. `...\aura-chatbots\aura-chatbots`).
1. Extract the new zip into a NEW folder (e.g. `C:\Users\belin\Downloads\aura-new2`). Open it until you see `backend`, `frontend`, `database`.
2. In your repo folder, **delete** the old `frontend-src` folder (and `repo-patch` / `frontend` if they exist from older zips).
3. Select **everything inside** the extracted `aura-chatbots` folder, copy it, and paste it into your repo folder. Click **Replace the files in the destination**.
   Pasting merges folders, so your `backend\.env` and `backend\venv` are not touched.
4. Check what Git sees (see step 6) before you commit.

## 2. Backend (terminal 1)
```
cd <repo folder>\backend
py -m venv venv                  (only the first time; later skip this line)
venv\Scripts\activate            (the prompt must start with (venv))
pip install -r requirements.txt
copy .env.example .env           (only if you do not have a .env yet; then edit it)
python -m pytest -q              (35 passed)
uvicorn app.main:app --reload --port 8000
```
In `.env`: `GEMINI_API_KEY=...`, `GEMINI_MODEL=gemini-3.5-flash-lite,gemini-3.8-flash` (first = tried first, second = backup),
`CORS_ORIGINS=http://localhost:5173`, `AURA_DEMO_MODE=true`.
Check: http://localhost:8000/health

## 3. Frontend (terminal 2, use the + button)
```
cd <repo folder>\frontend
npm install
copy .env.example .env
npm run dev
```
Open http://localhost:5173/ and click the blue **AURA Assistant** button (bottom right).

## 4. Your own database (optional now)
Follow `database\README_DATABASE.md`.

## 5. Publish
Follow `DEPLOY_GUIDE.md`.

## 6. Push to GitHub
In a terminal in the repo folder:
```
git add .
git status
```
Read the list. It must NOT contain `.env`, `venv`, `node_modules`, `chat_audit.jsonl`. If it does, stop and ask for help. Otherwise:
```
git commit -m "Standalone frontend, database scripts, manager bot, deploy guide"
git push
```

## Every time you open a new terminal
Backend: `cd ...\backend`, `venv\Scripts\activate`, `uvicorn app.main:app --reload --port 8000`.
Frontend: `cd ...\frontend`, `npm run dev`. Keep both open while you use it.
