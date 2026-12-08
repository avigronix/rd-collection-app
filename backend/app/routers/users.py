"""Admin: vasuli wale (users) — banana, list, block/chalu, naya password. Phone approval nahi hota."""
from fastapi import APIRouter, Depends, HTTPException, Query
from sqlalchemy.orm import Session

from app import crud
from app.auth import hash_secret, require_role
from app.db import get_db
from app.models import Device, User
from app.schemas import CollectorCreate, OkOut, Page, PageParams, ResetPasswordIn, UserListOut, UserOut

router = APIRouter(prefix="/api", tags=["users"])
admin_only = require_role("admin")


# ---------------------------------------------------------------- users


@router.get("/users", response_model=Page[UserListOut])
def list_users(
    role: str | None = Query(None, description="admin | collector | customer"),
    search: str | None = Query(None, description="naam ya mobile"),
    p: PageParams = Depends(),
    admin: User = Depends(admin_only),
    db: Session = Depends(get_db),
):
    data = crud.list_page(
        db, User, filters={"role": role} if role else None,
        search=search, search_fields=["name", "mobile"],
        order_by=User.name, page=p.page, page_size=p.page_size, only_active=False,
    )
    # Har user ke phone se aakhri sync + kitni entry phone me baaki (app sync par batati hai)
    ids = [u.id for u in data["items"]]
    phones = crud.list_all(db, Device, where=[Device.user_id.in_(ids)]) if ids else []
    items = []
    for u in data["items"]:
        mine = [d for d in phones if d.user_id == u.id]
        synced = [d.last_sync_at for d in mine if d.last_sync_at]
        items.append({**UserOut.model_validate(u).model_dump(),
                      "last_sync_at": max(synced) if synced else None,
                      "sync_pending": sum(d.pending_count or 0 for d in mine)})
    return {**data, "items": items}


@router.post("/users", response_model=UserOut, status_code=201)
def create_collector(body: CollectorCreate, admin: User = Depends(admin_only), db: Session = Depends(get_db)):
    """Naya vasuli wala. Wo turant is mobile + password se login kar sakta hai (kisi bhi phone se)."""
    if crud.get_by(db, User, mobile=body.mobile):
        raise HTTPException(409, "Is mobile se user pehle se hai")
    user = crud.create(db, User, {
        "name": body.name.strip(), "mobile": body.mobile, "role": "collector",
        "password_hash": hash_secret(body.password),
    }, commit=False)
    crud.add_audit(db, user_id=admin.id, table_name="users", row_id=user.id, action="create",
                   new_values={"name": user.name, "mobile": user.mobile, "role": "collector"})
    db.commit()
    return user


def set_user_active(db: Session, admin: User, user_id: int, active: bool) -> User:
    user = crud.get_or_404(db, User, user_id)
    if user.id == admin.id:
        raise HTTPException(400, "Apne aap ko block nahi kar sakte")
    crud.update(db, User, user.id, {"active": active}, commit=False)
    crud.add_audit(db, user_id=admin.id, table_name="users", row_id=user.id,
                   action="unblock" if active else "block",
                   old_values={"active": not active}, new_values={"active": active})
    db.commit()
    return user


@router.post("/users/{user_id}/block", response_model=UserOut)
def block_user(user_id: int, admin: User = Depends(admin_only), db: Session = Depends(get_db)):
    """Turant band: is user ki har request ab reject hogi."""
    return set_user_active(db, admin, user_id, False)


@router.post("/users/{user_id}/unblock", response_model=UserOut)
def unblock_user(user_id: int, admin: User = Depends(admin_only), db: Session = Depends(get_db)):
    return set_user_active(db, admin, user_id, True)


@router.post("/users/{user_id}/reset-password", response_model=OkOut)
def reset_password(user_id: int, body: ResetPasswordIn, admin: User = Depends(admin_only),
                   db: Session = Depends(get_db)):
    """Password bhool gaya. Us user ke saare purane login turant band; agli login par naya password
    set karna zaroori. Lock bhi hat jata hai."""
    user = crud.get_or_404(db, User, user_id)
    if user.role == "customer":
        raise HTTPException(400, "Customer ka PIN hota hai, password nahi")
    crud.update(db, User, user.id, {
        "password_hash": hash_secret(body.password), "failed_attempts": 0, "locked_until": None,
        "must_change_password": True, "token_version": user.token_version + 1,
    }, commit=False)
    crud.add_audit(db, user_id=admin.id, table_name="users", row_id=user.id, action="reset_password")
    db.commit()
    return {"ok": True, "message": "Naya password set ho gaya"}
