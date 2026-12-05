"""Make the tests independent of the developer's own backend/.env.

Settings() reads backend/.env. A developer who runs AURA in sandbox/postgres mode would otherwise change
how the older tests behave (e.g. login is skipped in sandbox mode). Real environment variables beat .env,
so pin the defaults here, before any test module imports the app.
"""
import os

for key, value in {
    "ERP_PROVIDER": "supabase", "AURA_SANDBOX": "false", "AURA_DEMO_MODE": "false",
    "SUPABASE_DB_URL": "", "SUPABASE_URL": "", "SUPABASE_ANON_KEY": "", "LARAVEL_API_URL": "",
    "GEMINI_API_KEY": "", "CORS_ORIGINS": "http://localhost:5173",
    "ADMIN_CHAT_ROLES": "admin", "MANAGER_CHAT_ROLES": "manager,admin",
}.items():
    os.environ[key] = value