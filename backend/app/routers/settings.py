"""Admin Settings: UPI ID, payee naam, statement password (encrypted), Sunday chhodo, alerts, message templates.
Sab `settings` table me (crud.get_setting / set_setting). Password kabhi wapas nahi dikhta."""
from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy.orm import Session

from app import crud
from app.auth import require_role
from app.db import get_db
from app.logic.allocation import reallocate_customer
from app.logic.messages import TEMPLATES, allowed_placeholders, placeholders, template_text
from app.models import RdAccount, User
from app.schemas import SettingsIn, SettingsOut

router = APIRouter(prefix="/api/settings", tags=["settings"])
admin_only = require_role("admin")

# setting key -> default (text me save hota hai)
DEFAULTS = {"skip_sundays": "false", "claim_alert_days": "2", "grace_days": "5", "time_alert_on": "false", "time_alert_minutes": "10"}


def value(db: Session, key: str) -> str:
    return crud.get_setting(db, key) or DEFAULTS[key]


def settings_out(db: Session) -> dict:
    templates = []
    for type_, (label, default) in TEMPLATES.items():
        text = template_text(db, type_)
        templates.append({"type": type_, "label": label, "text": text, "default_text": default,
                          "is_default": text == default, "placeholders": allowed_placeholders(type_)})
    return {
        "owner_upi_id": crud.get_setting(db, "owner_upi_id"),
        "payee_name": crud.get_setting(db, "payee_name"),
        "statement_password_saved": bool(crud.get_setting(db, "statement_password")),
        "skip_sundays": value(db, "skip_sundays") == "true",
        "claim_alert_days": int(value(db, "claim_alert_days")),
        "grace_days": int(value(db, "grace_days")),
        "time_alert_on": value(db, "time_alert_on") == "true",
        "time_alert_minutes": int(value(db, "time_alert_minutes")),
        "templates": templates,
    }


@router.get("", response_model=SettingsOut)
def get_settings(admin: User = Depends(admin_only), db: Session = Depends(get_db)):
    return settings_out(db)


@router.patch("", response_model=SettingsOut)
def update_settings(body: SettingsIn, admin: User = Depends(admin_only), db: Session = Depends(get_db)):
    """Sirf jo bhejo wahi badlega. "Sunday chhodo" badla => saare chalu account ka hisaab dobara chalta hai."""
    changes = body.model_dump(exclude_unset=True)
    old, new = {}, {}

    def put(key: str, val: str | None, secret: bool = False):
        before = crud.get_setting(db, key)
        if (before or None) == (val or None):
            return
        old[key], new[key] = ("***", "***") if secret else (before, val)
        crud.set_setting(db, key, val or None, secret=secret, commit=False)

    for key in ("owner_upi_id", "payee_name"):
        if key in changes:
            if not changes[key]:
                raise HTTPException(400, f"{key} khaali nahi ho sakta")
            put(key, changes[key].strip())
    if "statement_password" in changes:
        put("statement_password", changes["statement_password"], secret=True)
    for key in ("skip_sundays", "time_alert_on"):
        if changes.get(key) is not None:
            put(key, "true" if changes[key] else "false")
    for key in ("claim_alert_days", "grace_days", "time_alert_minutes"):
        if changes.get(key) is not None:
            put(key, str(changes[key]))
    for type_, text in (changes.get("templates") or {}).items():
        if type_ not in TEMPLATES:
            raise HTTPException(400, f"'{type_}' naam ka message nahi hai")
        text = (text or "").strip()
        wrong = set(placeholders(text)) - set(allowed_placeholders(type_))
        if wrong:
            raise HTTPException(400, f"Ye khane nahi chalenge: {', '.join('{' + w + '}' for w in sorted(wrong))}")
        put(f"template_{type_}", None if not text or text == TEMPLATES[type_][1] else text)

    if "skip_sundays" in new:  # due ke din badle => har account ka hisaab dobara (paisa kabhi kho nahi)
        db.flush()
        for customer_id in {a.customer_id for a in crud.list_all(db, RdAccount, only_active=False)}:
            reallocate_customer(db, customer_id)
    if new:
        crud.add_audit(db, user_id=admin.id, table_name="settings", row_id=0, action="update",
                       old_values=old, new_values=new)
    db.commit()
    return settings_out(db)
