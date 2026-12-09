"""Starts the API. Run (inside backend/):  uvicorn app.main:app --reload"""
from datetime import datetime, timezone

from fastapi import Depends, FastAPI, Request
from fastapi.middleware.cors import CORSMiddleware
from fastapi.middleware.gzip import GZipMiddleware
from fastapi.responses import JSONResponse
from sqlalchemy import text
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.config import settings
from app.db import get_db
from app.routers import (accounts, auth, customers, handovers, me, messages, payments, post_office, reports, share,
                         statements, sync, users, visits)
from app.routers import settings as settings_router
from app.schemas import HealthOut

app = FastAPI(title="Patel RD Saathi API", version="0.1.0")

app.add_middleware(
    CORSMiddleware,
    allow_origins=settings.cors_list,
    allow_methods=["*"],
    allow_headers=["*"],
)
app.add_middleware(GZipMiddleware, minimum_size=1000)


@app.exception_handler(IntegrityError)
def integrity_error(request: Request, exc: IntegrityError):
    """Duplicate value (e.g. same mobile twice) => clear message instead of a crash."""
    return JSONResponse(status_code=409, content={"detail": "Ye record pehle se hai (duplicate)."})


@app.get("/api/health", response_model=HealthOut, tags=["health"])
def health(db: Session = Depends(get_db)):
    """Server and database chal rahe hain ya nahi."""
    db.execute(text("SELECT 1"))
    return {"status": "ok", "db": "ok", "server_time_utc": datetime.now(timezone.utc)}


app.include_router(auth.router)
app.include_router(users.router)
app.include_router(customers.router)
app.include_router(accounts.router)
app.include_router(payments.router)
app.include_router(visits.router)
app.include_router(sync.router)
app.include_router(statements.router)
app.include_router(messages.router)
app.include_router(handovers.router)
app.include_router(me.router)
app.include_router(settings_router.router)
app.include_router(post_office.router)
app.include_router(reports.router)
app.include_router(share.router)
