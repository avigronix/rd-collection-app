"""Login, token refresh, app PIN."""
from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy.orm import Session

from app import crud
from app.auth import (
    check_device,
    check_secret,
    check_user_active,
    device_id_header,
    ensure_not_locked,
    get_current_user,
    get_user_for_password_change,
    hash_secret,
    make_tokens,
    now_utc,
    record_attempt,
    register_device,
    user_from_token,
)
from app.db import get_db
from app.models import Device, User
from app.schemas import ChangePasswordIn, LoginIn, OkOut, RefreshIn, SetPinIn, TokenOut, UserOut, VerifyPinIn

router = APIRouter(prefix="/api/auth", tags=["auth"])

WRONG_LOGIN = "Mobile ya password/PIN galat hai"


@router.post("/login", response_model=TokenOut)
def login(body: LoginIn, device_id: str = Depends(device_id_header), db: Session = Depends(get_db)):
    """Admin / vasuli wala: mobile + password. Customer: mobile + 4 digit PIN."""
    user = crud.get_by(db, User, mobile=body.mobile)
    if user is None:
        raise HTTPException(401, WRONG_LOGIN)
    check_user_active(user)
    ensure_not_locked(user)

    if user.role == "customer":
        ok = check_secret(body.pin, user.pin_hash)
    else:
        ok = check_secret(body.password, user.password_hash)
    record_attempt(db, user, ok, WRONG_LOGIN)

    device = register_device(db, user, device_id, body.device_model)
    check_device(device)
    crud.update(db, Device, device.id, {"last_seen_at": now_utc()})
    return make_tokens(user, device_id)


@router.post("/refresh", response_model=TokenOut)
def refresh(body: RefreshIn, device_id: str = Depends(device_id_header), db: Session = Depends(get_db)):
    """Access token (1 din) khatam hone par naya token, bina password ke (refresh 30 din chalta hai)."""
    user = user_from_token(db, body.refresh_token, "refresh", device_id, allow_password_change=True)
    device = crud.get_by(db, Device, user_id=user.id, device_id=device_id)
    crud.update(db, Device, device.id, {"last_seen_at": now_utc()})
    return make_tokens(user, device_id)


@router.post("/change-password", response_model=TokenOut)
def change_password(body: ChangePasswordIn, device_id: str = Depends(device_id_header),
                    user: User = Depends(get_user_for_password_change), db: Session = Depends(get_db)):
    """Apna password badlo (admin ne reset kiya ho to ye zaroori hai). Baaki sab phone ke login band ho jaate hain."""
    if user.role == "customer":
        raise HTTPException(400, "Customer ka PIN hota hai, password nahi")
    ensure_not_locked(user)
    record_attempt(db, user, check_secret(body.old_password, user.password_hash), "Purana password galat hai")
    if body.new_password == body.old_password:
        raise HTTPException(400, "Naya password purane se alag rakhein")
    crud.update(db, User, user.id, {
        "password_hash": hash_secret(body.new_password), "must_change_password": False,
        "token_version": user.token_version + 1,
    }, commit=False)
    crud.add_audit(db, user_id=user.id, table_name="users", row_id=user.id, action="change_password")
    db.commit()
    return make_tokens(user, device_id)  # is phone ke liye naya login


@router.get("/me", response_model=UserOut)
def me(user: User = Depends(get_current_user)):
    """Main kaun hoon (login check)."""
    return user


@router.post("/set-pin", response_model=OkOut)
def set_pin(body: SetPinIn, user: User = Depends(get_current_user), db: Session = Depends(get_db)):
    """4 digit app PIN set/badlo. PIN pehle se hai to old_pin bhi do."""
    if user.pin_hash:
        ensure_not_locked(user)
        record_attempt(db, user, check_secret(body.old_pin, user.pin_hash), "Purana PIN galat hai")
    crud.update(db, User, user.id, {"pin_hash": hash_secret(body.pin)})
    return {"ok": True, "message": "PIN set ho gaya"}


@router.post("/verify-pin", response_model=OkOut)
def verify_pin(body: VerifyPinIn, user: User = Depends(get_current_user), db: Session = Depends(get_db)):
    """App kholte waqt PIN check (online). 5 galat => 15 minute lock."""
    if not user.pin_hash:
        raise HTTPException(400, "PIN abhi set nahi hai")
    ensure_not_locked(user)
    record_attempt(db, user, check_secret(body.pin, user.pin_hash), "PIN galat hai")
    return {"ok": True, "message": "PIN sahi hai"}
