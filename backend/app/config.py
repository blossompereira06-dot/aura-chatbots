from functools import lru_cache
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(env_file=".env", extra="ignore")

    gemini_api_key: str = ""
    gemini_model: str = "gemini-2.5-flash"
    erp_provider: str = "supabase"          # "supabase" (PostgREST) or "laravel" (the team's Laravel API)
    laravel_api_url: str = ""               # e.g. https://erp.example.com  (no trailing slash)
    supabase_url: str = ""
    supabase_anon_key: str = ""
    admin_chat_roles: str = "admin"
    manager_chat_roles: str = "manager,admin"
    cors_origins: str = "http://localhost:5173"
    aura_demo_mode: bool = False
    rate_limit_per_minute: int = 20
    max_message_chars: int = 1000
    max_history_turns: int = 8
    audit_log_path: str = "chat_audit.jsonl"

    @property
    def admin_roles(self) -> set[str]:
        return {r.strip() for r in self.admin_chat_roles.split(",") if r.strip()}

    @property
    def manager_roles(self) -> set[str]:
        return {r.strip() for r in self.manager_chat_roles.split(",") if r.strip()}

    @property
    def origins(self) -> list[str]:
        return [o.strip() for o in self.cors_origins.split(",") if o.strip()]


@lru_cache
def get_settings() -> Settings:
    return Settings()
