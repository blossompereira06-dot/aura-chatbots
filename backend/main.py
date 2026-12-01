# Entry point for hosts that look for a top-level `main.py` with an `app` object (e.g. Vercel's zero-config FastAPI support).
# Local development still works the usual way: uvicorn app.main:app --reload --port 8000
from app.main import app  # noqa: F401
