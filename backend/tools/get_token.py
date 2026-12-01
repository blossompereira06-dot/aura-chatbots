"""
Get a login token for testing the chatbots against your REAL Supabase database (no login screen needed yet).

Run from the backend folder, with the virtual environment active:
    python tools/get_token.py owner@demo.test
It asks for the password, then prints a token. Use it in http://localhost:8000/docs -> POST /chat/admin -> "Try it out"
-> in the 'authorization' box type:   Bearer <paste the token>
The token expires after about an hour; just run the script again.
"""
import getpass, sys
import httpx
from dotenv import dotenv_values

env = dotenv_values(".env")
url, anon = env.get("SUPABASE_URL", "").rstrip("/"), env.get("SUPABASE_ANON_KEY", "")
if not (url and anon):
    sys.exit("Put SUPABASE_URL and SUPABASE_ANON_KEY in backend/.env first.")
email = sys.argv[1] if len(sys.argv) > 1 else input("E-mail: ")
r = httpx.post(f"{url}/auth/v1/token?grant_type=password", headers={"apikey": anon},
               json={"email": email, "password": getpass.getpass("Password: ")}, timeout=15)
if r.status_code != 200:
    sys.exit(f"Login failed ({r.status_code}): {r.json().get('msg') or r.json().get('error_description') or r.text[:200]}")
print("\nBearer " + r.json()["access_token"])
