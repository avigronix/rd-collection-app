"""All settings come from the .env file (backend/.env). Nothing secret is written in code."""
from pathlib import Path

from pydantic_settings import BaseSettings, SettingsConfigDict

ENV_FILE = Path(__file__).resolve().parent.parent / ".env"


class Settings(BaseSettings):
    model_config = SettingsConfigDict(env_file=ENV_FILE, extra="ignore")

    database_url: str
    jwt_secret: str
    fernet_key: str
    cors_origins: str = "*"
    # Server ka bahar wala pata (customer ke 'khata dekho' link ke liye), jaise https://rd.example.in
    public_url: str = "http://127.0.0.1:8000"

    # Login tokens
    access_token_days: int = 1
    refresh_token_days: int = 30
    # 5 wrong password/PIN => locked for 15 minutes
    max_wrong_attempts: int = 5
    lock_minutes: int = 15

    # Pagination for every list API
    default_page_size: int = 20
    max_page_size: int = 100

    @property
    def cors_list(self) -> list[str]:
        return [x.strip() for x in self.cors_origins.split(",") if x.strip()]


settings = Settings()
