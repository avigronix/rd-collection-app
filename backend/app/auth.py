"""Login helpers: password/PIN hashing, tokens (JWT), wrong-attempt lock, device check,
and the dependencies routes use:

    user: User = Depends(get_current_user)            # any logged-in user
    user: User = Depends(require_role("admin"))       # admin only

Every request must send:  Authorization: Bearer <access_token>  and  X-Device-Id: <phone id>
"""
from datetime import datetime, timedelta, timezone

import bcrypt
import jwt
from fastapi import Depends, Header, HTTPException
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from sqlalchemy import select
from sqlalchemy.orm import Session

from app import crud
from app.config import settings
from app.db import get_db
from app.models import Customer, Device, RdAccount, User

ALGORITHM = "HS256"
bearer = HTTPBearer(auto_error=False)


def now_utc() -> datetime:
    return datetime.now(timezone.utc)


# ---------------------------------------------------------------- password / PIN


def hash_secret(plain: str) -> str:
    return bcrypt.hashpw(plain.encode(), bcrypt.gensalt()).decode()


def check_secret(plain: str | None, hashed: str | None) -> bool:
    if not plain or not hashed:
        return False
    return bcrypt.checkpw(plain.encode(), hashed.encode())


# ---------------------------------------------------------------- wrong attempts (5 => 15 min lock)


def ensure_not_locked(user: User) -> None:
    if user.locked_until and user.locked_until > now_utc():
        minutes = int((user.locked_until - now_utc()).total_seconds() // 60) + 1
        raise HTTPException(423, f"Bahut baar galat. {minutes} minute baad try karein.")


def record_attempt(db: Session, user: User, success: bool, wrong_message: str) -> None:
    """Call after every password/PIN check. Wrong => count; 5th wrong => lock."""
    if success:
        if user.failed_attempts or user.locked_until:
            crud.update(db, User, user.id, {"failed_attempts": 0, "locked_until": None})
        return
    failed = user.failed_attempts + 1
    if failed >= settings.max_wrong_attempts:
        locked_until = now_utc() + timedelta(minutes=settings.lock_minutes)
        crud.update(db, User, user.id, {"failed_attempts": 0, "locked_until": locked_until})
        raise HTTPException(423, f"Bahut baar galat. {settings.lock_minutes} minute baad try karein.")
    crud.update(db, User, user.id, {"failed_attempts": failed})
    left = settings.max_wrong_attempts - failed
    raise HTTPException(401, f"{wrong_message} ({left} try baaki)")


# ---------------------------------------------------------------- tokens


def make_tokens(user: User, device_id: str) -> dict:
    def token(kind: str, life: timedelta) -> str:
        payload = {"sub": str(user.id), "role": user.role, "dev": device_id, "type": kind,
                   "ver": user.token_version, "exp": now_utc() + life}
        return jwt.encode(payload, settings.jwt_secret, algorithm=ALGORITHM)

    return {
        "access_token": token("access", timedelta(days=settings.access_token_days)),
        "refresh_token": token("refresh", timedelta(days=settings.refresh_token_days)),
        "token_type": "bearer",
        "user": user,
    }


def read_token(token: str, kind: str) -> dict:
    try:
        data = jwt.decode(token, settings.jwt_secret, algorithms=[ALGORITHM])
    except jwt.ExpiredSignatureError:
        raise HTTPException(401, "Login ka samay khatam. Dobara login karein.")
    except jwt.InvalidTokenError:
        raise HTTPException(401, "Login sahi nahi hai. Dobara login karein.")
    if data.get("type") != kind:
        raise HTTPException(401, "Login sahi nahi hai. Dobara login karein.")
    return data


# ---------------------------------------------------------------- devices


def register_device(db: Session, user: User, device_id: str, model: str | None) -> Device:
    """Find this phone for this user, or add it. No approval: any phone can log in
    (admin stops a person by blocking the user). The phone record is kept for sync info."""
    device = crud.get_by(db, Device, user_id=user.id, device_id=device_id)
    if device is None:
        device = crud.create(db, Device, {"user_id": user.id, "device_id": device_id, "model": model,
                                          "approved": True})
    return device


def check_device(device: Device | None) -> None:
    if device is None:
        raise HTTPException(401, "Ye phone register nahi hai. Dobara login karein.")


def check_user_active(user: User | None) -> User:
    if user is None:
        raise HTTPException(401, "User nahi mila. Dobara login karein.")
    if not user.active:
        # code => app turant logout karke yahi message dikhata hai
        raise HTTPException(403, {"code": "account_inactive", "message": "Account active nahi hai. Admin se contact karein."})
    return user


# ---------------------------------------------------------------- dependencies for routes


def device_id_header(x_device_id: str = Header(..., alias="X-Device-Id", min_length=4, max_length=100)) -> str:
    return x_device_id


def user_from_token(db: Session, token: str, kind: str, device_id: str,
                    allow_password_change: bool = False) -> User:
    """All login checks in one place. Runs on EVERY request, so blocking works instantly."""
    data = read_token(token, kind)
    if data["dev"] != device_id:
        raise HTTPException(401, "Ye login doosre phone ka hai. Dobara login karein.")
    user = check_user_active(crud.get(db, User, int(data["sub"])))
    if data.get("ver") != user.token_version:
        raise HTTPException(401, "Password badal gaya hai. Dobara login karein.")
    check_device(crud.get_by(db, Device, user_id=user.id, device_id=device_id))
    if user.must_change_password and not allow_password_change:
        raise HTTPException(403, "Pehle naya password set karein.")
    return user


def _token(creds: HTTPAuthorizationCredentials | None) -> str:
    if creds is None:
        raise HTTPException(401, "Login zaroori hai.")
    return creds.credentials


def get_current_user(
    creds: HTTPAuthorizationCredentials | None = Depends(bearer),
    device_id: str = Depends(device_id_header),
    db: Session = Depends(get_db),
) -> User:
    """Normal check for every route."""
    return user_from_token(db, _token(creds), "access", device_id)


def get_user_for_password_change(
    creds: HTTPAuthorizationCredentials | None = Depends(bearer),
    device_id: str = Depends(device_id_header),
    db: Session = Depends(get_db),
) -> User:
    """Only for /api/auth/change-password: works even when a new password is required."""
    return user_from_token(db, _token(creds), "access", device_id, allow_password_change=True)


def require_role(*roles: str):
    """Example: Depends(require_role("admin")) or require_role("admin", "collector")."""

    def checker(user: User = Depends(get_current_user)) -> User:
        if user.role not in roles:
            raise HTTPException(403, "Ye kaam aapke liye allowed nahi hai.")
        return user

    return checker


# ---------------------------------------------------------------- collector scope (one helper, used everywhere)


def customer_scope(user: User) -> dict:
    """Filters for the customers table: admin sees all, vasuli wala only his own customers."""
    if user.role == "admin":
        return {}
    if user.role == "collector":
        return {"collector_id": user.id}
    raise HTTPException(403, "Ye kaam aapke liye allowed nahi hai.")


def account_scope(user: User, customer_column=RdAccount.customer_id) -> list:
    """`where` conditions for rd_accounts, or any table with a customer_id column
    (e.g. account_scope(user, Payment.customer_id))."""
    filters = customer_scope(user)
    if not filters:
        return []
    own_customers = select(Customer.id).where(Customer.collector_id == filters["collector_id"])
    return [customer_column.in_(own_customers)]
