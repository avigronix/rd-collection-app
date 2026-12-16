"""Handover: vasuli wala admin ko cash deta hai.
Vasuli wala: 'Handover maango' (amount) + apna haath ka cash. Admin: confirm (asal me kitna mila) / reject,
ya khud seedha 'mila' likhe. Haath me cash = saari cash entry − confirm hua handover. Farak laal; koi limit nahi."""
from decimal import Decimal

from fastapi import APIRouter, Depends, HTTPException, Query
from sqlalchemy import case, func, select
from sqlalchemy.orm import Session

from app import crud
from app.auth import now_utc, require_role
from app.db import get_db
from app.logic.dates import today_india
from app.models import Handover, Payment, User
from app.schemas import CashOut, HandoverConfirmIn, HandoverIn, HandoverOut, HandoverRejectIn, Page, PageParams

router = APIRouter(prefix="/api/handovers", tags=["handover"])
admin_only = require_role("admin")
staff = require_role("admin", "collector")
ZERO = Decimal("0")


def handovers_out(db: Session, rows: list[Handover]) -> list[dict]:
    names = {u.id: u.name for u in crud.list_all(db, User, filters={"id": {h.collector_id for h in rows}},
                                                  only_active=False)}
    out = []
    for h in rows:
        farak = h.amount - h.received_amount if h.received_amount is not None else None
        out.append({**HandoverOut.model_validate(h).model_dump(), "collector_name": names.get(h.collector_id),
                    "farak": farak})
    return out


def cash_rows(db: Session, collectors: list[User]) -> list[dict]:
    """Har vasuli wale ka cash — 2 grouped queries."""
    ids = [c.id for c in collectors]
    today = today_india()
    cash = {r[0]: r[1:] for r in db.execute(
        select(Payment.collected_by, func.coalesce(func.sum(Payment.amount), 0),
               func.coalesce(func.sum(case((Payment.received_on == today, Payment.amount), else_=0)), 0))
        .where(Payment.collected_by.in_(ids), Payment.mode == "cash", Payment.active.is_(True))
        .group_by(Payment.collected_by)).all()}
    given = {r[0]: r[1:] for r in db.execute(
        select(Handover.collector_id,
               func.coalesce(func.sum(case((Handover.status == "confirmed", Handover.received_amount), else_=0)), 0),
               func.coalesce(func.sum(case((Handover.status == "pending", Handover.amount), else_=0)), 0))
        .where(Handover.collector_id.in_(ids)).group_by(Handover.collector_id)).all()}
    out = []
    for c in collectors:
        total, today_cash = cash.get(c.id, (ZERO, ZERO))
        handed, pending = given.get(c.id, (ZERO, ZERO))
        out.append({"collector_id": c.id, "collector_name": c.name, "today_cash": today_cash, "total_cash": total,
                    "handed_over": handed, "pending_handover": pending, "cash_in_hand": total - handed})
    return out


@router.get("/cash", response_model=Page[CashOut])
def cash_in_hand(p: PageParams = Depends(), user: User = Depends(staff), db: Session = Depends(get_db)):
    """Haath me cash. Vasuli wala: sirf apna. Admin: sab vasuli wale (dashboard 'vasuli wale cash')."""
    filters = {"role": "collector"} if user.role == "admin" else {"id": user.id}
    page = crud.list_page(db, User, filters=filters, order_by=[User.name], page=p.page, page_size=p.page_size,
                          only_active=False)
    page["items"] = cash_rows(db, page["items"])
    return page


@router.get("", response_model=Page[HandoverOut])
def list_handovers(
    status: str | None = Query(None, pattern="^(pending|confirmed|rejected)$"),
    collector_id: int | None = None,
    p: PageParams = Depends(), user: User = Depends(staff), db: Session = Depends(get_db),
):
    """Admin: sab (status=pending => 'confirm karna baaki'). Vasuli wala: sirf apne."""
    filters = {k: v for k, v in {"status": status, "collector_id": collector_id}.items() if v}
    if user.role == "collector":
        filters["collector_id"] = user.id
    page = crud.list_page(db, Handover, filters=filters, order_by=[Handover.id.desc()],
                          page=p.page, page_size=p.page_size)
    page["items"] = handovers_out(db, page["items"])
    return page


@router.post("", response_model=HandoverOut, status_code=201)
def new_handover(body: HandoverIn, user: User = Depends(staff), db: Session = Depends(get_db)):
    """Collector: 'Handover maango' (admin confirm karega). Admin: collector_id do => seedha "Cash mil gaya"
    (confirmed). amount = collector ke paas kitna hona chahiye, received_amount = asal me kitna mila (kam => farak
    laal). Iske baad collector us din tak ki entry nahi badal sakta."""
    if body.amount <= 0:
        raise HTTPException(400, "Amount 0 se zyada ho")
    data = {"amount": body.amount, "note": body.note, "given_on": today_india()}
    if user.role == "collector":
        if crud.count(db, Handover, filters={"collector_id": user.id, "status": "pending"}):
            raise HTTPException(400, "Pehla handover abhi admin ke paas confirm hona baaki hai")  # do baar na jaye
        data.update(collector_id=user.id, status="pending")
    else:
        collector = crud.get(db, User, body.collector_id) if body.collector_id else None
        if collector is None or collector.role != "collector":
            raise HTTPException(400, "Collector chuniye")
        got = body.received_amount if body.received_amount is not None else body.amount
        if got < 0:
            raise HTTPException(400, "Mila amount 0 ya zyada ho")
        data.update(collector_id=collector.id, status="confirmed", received_amount=got,
                    acted_by=user.id, acted_at=now_utc())
    h = crud.create(db, Handover, data, commit=False)
    crud.add_audit(db, user_id=user.id, table_name="handovers", row_id=h.id, action="create",
                   new_values=crud.audit_values(data))
    db.commit()
    return handovers_out(db, [h])[0]


def pending_one(db: Session, handover_id: int) -> Handover:
    h = crud.get_or_404(db, Handover, handover_id)
    if h.status != "pending":
        raise HTTPException(400, "Ye handover pehle hi confirm/reject ho chuka hai")
    return h


@router.post("/{handover_id}/confirm", response_model=HandoverOut)
def confirm(handover_id: int, body: HandoverConfirmIn, admin: User = Depends(admin_only),
            db: Session = Depends(get_db)):
    """Cash mil gaya. Kam/zyada mila to received_amount sahi likhein — farak laal dikhega."""
    if body.received_amount < 0:
        raise HTTPException(400, "Amount 0 ya zyada ho")
    h = pending_one(db, handover_id)
    changes = {"status": "confirmed", "received_amount": body.received_amount, "admin_note": body.admin_note,
               "acted_by": admin.id, "acted_at": now_utc()}
    crud.update(db, Handover, h.id, changes, commit=False)
    crud.add_audit(db, user_id=admin.id, table_name="handovers", row_id=h.id, action="confirm",
                   old_values={"status": "pending", "amount": str(h.amount)},
                   new_values={"status": "confirmed", "received_amount": str(body.received_amount)})
    db.commit()
    return handovers_out(db, [h])[0]


@router.post("/{handover_id}/reject", response_model=HandoverOut)
def reject(handover_id: int, body: HandoverRejectIn, admin: User = Depends(admin_only),
           db: Session = Depends(get_db)):
    """Paisa mila hi nahi. Cash vasuli wale ke haath me hi gina jaata rahega."""
    h = pending_one(db, handover_id)
    crud.update(db, Handover, h.id, {"status": "rejected", "admin_note": body.admin_note, "acted_by": admin.id,
                                     "acted_at": now_utc()}, commit=False)
    crud.add_audit(db, user_id=admin.id, table_name="handovers", row_id=h.id, action="reject",
                   old_values={"status": "pending"}, new_values={"status": "rejected"}, reason=body.admin_note)
    db.commit()
    return handovers_out(db, [h])[0]
