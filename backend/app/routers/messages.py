"""'Message baaki' (sirf admin): customer ko WhatsApp/SMS. Server text + link deta hai; app link kholti hai,
admin bhejta hai, phir 'sent' mark. 'Chhodo' = skipped. Message admin ke apne number se jaata hai (koi charge nahi)."""
from fastapi import APIRouter, Depends, Query
from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app import crud
from app.auth import now_utc, require_role
from app.db import get_db
from app.logic import messages
from app.models import Customer, Message, User
from app.schemas import CountOut, MessageCountsOut, MessageOut, Page, PageParams

router = APIRouter(prefix="/api/messages", tags=["messages"])
admin_only = require_role("admin")


def messages_out(db: Session, rows: list[Message]) -> list[dict]:
    customers = {c.id: c for c in crud.list_all(db, Customer, filters={"id": {m.customer_id for m in rows}},
                                                 only_active=False)}
    out = []
    for m in rows:
        c = customers.get(m.customer_id)
        out.append({**MessageOut.model_validate(m).model_dump(), "customer_name": c.name if c else None,
                    "mobile": c.mobile if c else None, "type_label": messages.TEMPLATES[m.type][0],
                    "link": messages.send_link(m.channel, c.mobile, m.text) if c else ""})
    return out


@router.get("", response_model=Page[MessageOut])
def list_messages(
    status: str = Query("pending", pattern="^(pending|sent|skipped)$"),
    group: str | None = Query(None, description="Tab: " + ", ".join(messages.GROUPS)),
    customer_id: int | None = None,
    p: PageParams = Depends(), admin: User = Depends(admin_only), db: Session = Depends(get_db),
):
    """Message baaki list (purane pehle, taaki kram se bhejein). group=jama/reminder/edited..."""
    filters = {"status": status}
    if group:
        filters["type"] = messages.GROUPS.get(group, [group])
    if customer_id:
        filters["customer_id"] = customer_id
    order = [Message.id] if status == "pending" else [Message.acted_at.desc(), Message.id.desc()]
    page = crud.list_page(db, Message, filters=filters, order_by=order, page=p.page, page_size=p.page_size)
    page["items"] = messages_out(db, page["items"])
    return page


@router.get("/counts", response_model=MessageCountsOut)
def counts(admin: User = Depends(admin_only), db: Session = Depends(get_db)):
    """Tabs ke numbers (sirf pending)."""
    rows = dict(db.execute(select(Message.type, func.count()).where(Message.status == "pending")
                           .group_by(Message.type)).all())
    out = {g: sum(rows.get(t, 0) for t in types) for g, types in messages.GROUPS.items()}
    return {"sab": sum(rows.values()), **out}


def act(db: Session, admin: User, message_id: int, status: str) -> dict:
    m = crud.get_or_404(db, Message, message_id)
    crud.update(db, Message, m.id, {"status": status, "acted_by": admin.id, "acted_at": now_utc()})
    return messages_out(db, [m])[0]


@router.post("/{message_id}/sent", response_model=MessageOut)
def mark_sent(message_id: int, admin: User = Depends(admin_only), db: Session = Depends(get_db)):
    """WhatsApp/SMS khol ke bhej diya."""
    return act(db, admin, message_id, "sent")


@router.post("/{message_id}/skip", response_model=MessageOut)
def mark_skipped(message_id: int, admin: User = Depends(admin_only), db: Session = Depends(get_db)):
    """'Chhodo': nahi bhejna."""
    return act(db, admin, message_id, "skipped")


@router.post("/reminders", response_model=CountOut, status_code=201)
def make_reminders(admin: User = Depends(admin_only), db: Session = Depends(get_db)):
    """'Reminder banao': jin chalu account me aaj tak paisa baaki hai, unke customer ko reminder (ek customer ko
    ek hi pending reminder)."""
    made = messages.make_reminders(db)
    db.commit()
    return {"count": made, "message": f"{made} reminder bane — 'Message baaki' me dekhein"}
