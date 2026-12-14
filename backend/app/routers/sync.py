"""Offline sync (root CLAUDE.md section 5). App: pehle push, phir pull.

PUSH  POST /api/sync/push  — phone ki baaki cheezein (payment / visit / customer / account / customer_mobile).
      Bina net bana customer: "customer" item (khaton ke saath). Usi phone ki entry customer_client_id se judti
      hai. Same mobile ka customer pehle se ho => naya nahi banta, khate usi me jud jaate hain.
      Har item alag: ok + server_id, ya error. Same client_id dobara = ek hi (no double).
      Phone se aayi cash entry paise ke niyam ki wajah se KABHI reject nahi hoti (paisa le liya gaya hai):
      flag lagta hai aur admin ki Alerts list me dikhta hai.
PULL  GET /api/sync/pull?since=<cursor>  — sirf badli hui cheezein, sirf apne scope ki.
      Payments pages me aate hain (has_more / next_after); customers, accounts (hisaab ke saath),
      visits aur naya cursor aakhri page par.
"""
from datetime import datetime, timedelta, timezone

from fastapi import APIRouter, Depends, HTTPException, Query
from pydantic import ValidationError
from sqlalchemy import or_, select, tuple_
from sqlalchemy.exc import SQLAlchemyError
from sqlalchemy.orm import Session

from app import crud
from app.auth import account_scope, customer_scope, device_id_header, get_current_user, now_utc, require_role
from app.db import get_db
from app.logic.allocation import FLAG_TIME, skip_sundays
from app.logic.dates import INDIA, today_india
from app.logic import messages
from app.models import Customer, Device, Payment, RdAccount, Setting, User, Visit
from app.routers.accounts import accounts_out, create_account_row
from app.routers.customers import claims_pending, create_customer_row, set_mobile
from app.routers.payments import create_payment, with_names
from app.routers.share import khata_url
from app.routers.visits import create_visit
from app.schemas import (AccountCreate, CustomerCreate, CustomerMobileIn, CustomerSync, PaymentIn, SyncItem,
                         SyncPullOut, SyncPushIn, SyncPushOut, VisitIn)

router = APIRouter(prefix="/api/sync", tags=["sync"])
staff = require_role("admin", "collector")

OVERLAP = timedelta(seconds=60)  # pull thoda peeche se: der se commit hui rows na chhootein
PULL_DAYS = 92  # phone me 3 mahine ki entries
PAGE = 100


def time_alert_limit(db: Session) -> timedelta | None:
    """Settings: time_alert_on (default band) + time_alert_minutes (default 10). Band => None (koi time alert nahi)."""
    if (crud.get_setting(db, "time_alert_on") or "").lower() != "true":
        return None
    return timedelta(minutes=int(crud.get_setting(db, "time_alert_minutes") or 10))


def as_utc(dt: datetime) -> datetime:
    """Phone ne timezone ke bina time bheja to UTC maano."""
    return dt.replace(tzinfo=timezone.utc) if dt.tzinfo is None else dt


# ---------------------------------------------------------------- push


def push_one(db: Session, user: User, item: SyncItem, device_id: str, flags: list[str],
             time_alert: bool = True) -> dict:
    """One item. Returns {"server_id", "flags"}. Raises HTTPException/ValidationError for bad data.
    Phone ki date aage ho to aaj ki maani jaati hai (+ time_farak flag agar time alert chalu hai)."""
    today = today_india()
    if item.type == "payment":
        body = PaymentIn.model_validate({**item.data, "client_id": item.client_id, "device_time": item.device_time})
        if body.received_on and body.received_on > today:  # phone ki date aage thi
            body = body.model_copy(update={"received_on": today})
            flags = flags + [FLAG_TIME] if time_alert and FLAG_TIME not in flags else flags
        out = create_payment(db, user, body, device_id, save=False, never_refuse=True, flags=flags,
                             from_sync=True)
        return {"server_id": out["id"], "flags": out["flags"]}
    if item.type == "visit":
        body = VisitIn.model_validate({**item.data, "client_id": item.client_id, "device_time": item.device_time})
        if body.visit_on and body.visit_on > today:
            body = body.model_copy(update={"visit_on": today})
            flags = flags + [FLAG_TIME] if time_alert and FLAG_TIME not in flags else flags
        out = create_visit(db, user, body, device_id, from_sync=True, flags=flags)
        return {"server_id": out["id"], "flags": out["flags"]}
    if item.type == "customer":
        customer = push_customer(db, user, item)
        return {"server_id": customer.id, "flags": None}
    if item.type == "account":
        data = {**item.data, "client_id": item.client_id}
        customer = find_customer(db, user, data)
        body = AccountCreate.model_validate({**data, "customer_id": customer.id})
        return {"server_id": create_account_row(db, user, body, customer).id, "flags": None}
    if item.type == "customer_mobile":
        customer = find_customer(db, user, item.data)
        mobile = CustomerMobileIn.model_validate(item.data).mobile
        return {"server_id": set_mobile(db, user, customer.id, mobile).id, "flags": None}
    return {"server_id": None, "flags": None}  # customer_location: purana phone (ab GPS nahi) — chhod do


def find_customer(db: Session, user: User, data: dict) -> Customer:
    """customer_id, ya isi phone par bina net bana customer (customer_client_id)."""
    if data.get("customer_id") and int(data["customer_id"]) > 0:
        customer = crud.get(db, Customer, int(data["customer_id"]))
    else:
        customer = crud.get_by(db, Customer, client_id=data.get("customer_client_id"))
    if customer is None or (user.role == "collector" and customer.collector_id != user.id):
        raise HTTPException(404, "Customer nahi mila")
    return customer


def push_customer(db: Session, user: User, item: SyncItem) -> Customer:
    """Bina net bana customer (+ uske khate). Same mobile ka customer pehle se => usi me khate jodo."""
    data = {k: v for k, v in item.data.items() if k != "accounts"}
    body = CustomerCreate.model_validate({**data, "client_id": item.client_id})
    customer = crud.get_by(db, Customer, client_id=item.client_id)
    if customer is not None:
        return customer  # phone ne dobara bheja (pichhli baar save ho gaya tha)
    if body.mobile:
        customer = crud.get_by(db, Customer, mobile=body.mobile)
        if customer is not None:
            if customer.client_id is None:  # isi phone ki baaki entries (customer_client_id) isi me judein
                customer.client_id = item.client_id
            crud.add_audit(db, user_id=user.id, table_name="customers", row_id=customer.id, action="same_mobile",
                           new_values={"name": body.name, "mobile": body.mobile},
                           reason="Phone par naya customer bana, same mobile pehle se tha — khate isi me jode")
    if customer is None:
        customer = create_customer_row(db, user, body)
    db.flush()
    for acc in item.data.get("accounts") or []:
        acc_body = AccountCreate.model_validate({**acc, "customer_id": customer.id})
        create_account_row(db, user, acc_body, customer)
    return customer


@router.post("/push", response_model=SyncPushOut)
def push(body: SyncPushIn, device_id: str = Depends(device_id_header), user: User = Depends(get_current_user),
         db: Session = Depends(get_db)):
    """Phone ki baaki entries bhejo (max 100 ek baar me). Purana (badla gaya) phone bhi 7 din tak bhej sakta hai."""
    now = now_utc()
    device = crud.get_by(db, Device, user_id=user.id, device_id=device_id)
    limit = time_alert_limit(db)
    common_flags = [FLAG_TIME] if limit and abs(as_utc(body.device_now) - now) > limit else []

    results = []
    for item in body.items:
        flags = list(common_flags)
        try:
            out = push_one(db, user, item, device_id, flags, time_alert=limit is not None)
            db.commit()
            results.append({"client_id": item.client_id, "ok": True, **out})
        except HTTPException as e:
            db.rollback()
            results.append({"client_id": item.client_id, "ok": False, "error": str(e.detail)})
        except (ValidationError, ValueError, KeyError) as e:
            db.rollback()
            results.append({"client_id": item.client_id, "ok": False, "error": f"Data galat hai: {e}"[:300]})
        except SQLAlchemyError:  # e.g. server busy; phone keeps the entry and sends again
            db.rollback()
            results.append({"client_id": item.client_id, "ok": False, "retry": True,
                            "error": "Server busy, entry phone me hai — agli sync me dobara jayegi"})

    crud.update(db, Device, device.id, {
        "last_sync_at": now, "last_seen_at": now,
        "pending_count": body.pending_count if body.pending_count is not None else device.pending_count,
        "last_receipt_no": body.last_receipt_no or device.last_receipt_no,
    })
    return {"results": results, "server_time": now}


# ---------------------------------------------------------------- pull


def customers_out(db: Session, customers: list[Customer]) -> list[dict]:
    """Customer + vasuli wale ka naam (phone par offline dikhane ke liye)."""
    ids = {c.collector_id for c in customers if c.collector_id}
    names = {u.id: u.name for u in crud.list_all(db, User, filters={"id": list(ids)}, only_active=False)} if ids else {}
    out = []
    for c in customers:
        data = CustomerSync.model_validate(c).model_dump()
        data["collector_name"] = names.get(c.collector_id)
        data["khata_url"] = khata_url(c)
        out.append(data)
    return out


def parse_after(after: str) -> tuple[datetime, int]:
    try:
        ts, row_id = after.rsplit("|", 1)
        return datetime.fromisoformat(ts), int(row_id)
    except ValueError:
        raise HTTPException(400, "after galat hai")


@router.get("/pull", response_model=SyncPullOut)
def pull(
    since: datetime | None = Query(None, description="Pichhli pull ka cursor (pehli baar khaali)"),
    after: str | None = Query(None, description="Agla page: pichhle jawab ka next_after"),
    user: User = Depends(staff),
    db: Session = Depends(get_db),
):
    """Sirf badla hua data, sirf apne customers ka. has_more=true ho to after=next_after ke saath dobara bulao
    (since wahi rakho). Aakhri page ka cursor save karo, agli baar since=cursor."""
    now = now_utc()
    since = as_utc(since) if since else None
    start = since - OVERLAP if since else None
    from_day = today_india() - timedelta(days=PULL_DAYS)

    # 1. payments (pages, keyset by updated_at + id)
    where = account_scope(user, Payment.customer_id) + [Payment.received_on >= from_day]
    if start:
        where.append(Payment.updated_at > start)
    if after:
        where.append(tuple_(Payment.updated_at, Payment.id) > parse_after(after))
    page = crud.list_page(db, Payment, where=where, order_by=[Payment.updated_at, Payment.id],
                          page_size=PAGE, only_active=False)
    out = {"payments": with_names(db, page["items"]), "has_more": page["has_next"], "server_time": now}
    if page["has_next"]:
        last = page["items"][-1]
        out["next_after"] = f"{last.updated_at.isoformat()}|{last.id}"
        return out

    # 2. last page: customers, accounts (with today's hisaab), visits, scope, new cursor
    cust_where = [Customer.updated_at > start] if start else []
    out["customers"] = customers_out(db, crud.list_all(db, Customer, filters=customer_scope(user), where=cust_where,
                                                       only_active=False))
    out["scope_customer_ids"] = [c.id for c in crud.list_all(db, Customer, filters=customer_scope(user))]

    acc_where = account_scope(user)
    new_day = since is None or since.astimezone(INDIA).date() < today_india()
    settings_changed = start is not None and crud.count(db, Setting, where=[Setting.updated_at > start]) > 0
    if not (new_day or settings_changed):  # same day: only accounts that changed or got new/edited payments
        changed_payments = select(Payment.customer_id).where(Payment.updated_at > start)
        acc_where.append(or_(RdAccount.updated_at > start, RdAccount.customer_id.in_(changed_payments)))
    out["accounts"] = accounts_out(db, crud.list_all(db, RdAccount, where=acc_where, only_active=False))

    visit_where = account_scope(user, Visit.customer_id) + [Visit.visit_on >= from_day]
    if start:
        visit_where.append(Visit.updated_at > start)
    out["visits"] = crud.list_all(db, Visit, where=visit_where)
    out["templates"] = {t: messages.template_text(db, t) for t in ("paisa_jama", "kam_diya")}
    out["skip_sundays"] = skip_sundays(db)
    out["claims"] = claims_pending(db, out["scope_customer_ids"])
    out["cursor"] = now.isoformat()
    return out
