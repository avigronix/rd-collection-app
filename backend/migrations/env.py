"""Alembic setup. Database address comes from backend/.env, tables from app/models.py."""
from logging.config import fileConfig

from alembic import context

from app import models  # noqa: F401  (loads all tables)
from app.db import Base, engine

config = context.config
if config.config_file_name is not None:
    fileConfig(config.config_file_name)

target_metadata = Base.metadata


def run_migrations_online() -> None:
    with engine.connect() as connection:
        context.configure(connection=connection, target_metadata=target_metadata, compare_type=True)
        with context.begin_transaction():
            context.run_migrations()


run_migrations_online()
