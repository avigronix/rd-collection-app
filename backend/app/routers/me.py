"""Customer app (sirf dekhna, internet chahiye): apne RD account, calendar, entries (kisne li, cash/online,
Edited), QR, Shikayat. Neeche: admin ke liye shikayat list + jawab."""
from fastapi import APIRouter, Depends, HTTPException, Query
from sqlalchemy.orm import Session

from app import crud
from app.auth import now_utc, require_role
from app.db import get_db
from app.logic import messages
from app.models import Complaint, Customer, Payment, RdAccount, User
from app.routers.accounts import accounts_out, month_out, qr_out
from app.routers.payments import with_names
from app.schemas import (ComplaintIn, ComplaintOut, ComplaintReplyIn, MeOut, Money, MonthOut, MonthText,
                         MyPaymentOut, Page, PageParams, QrOut)

router = APIRouter(prefix="/api", tags=["customer app (me) + shikayat"])
customer_only = require_role("customer")
admin_only = require_role("admin")


def my_customer(db: Session, user: User) -> Customer:
    if not user.customer_id:
        raise HTTPException(403, "Customer nahi mila")
    return crud.get_or_404(db, Customer, user.customer_id, filters={"active": True})


def my_account(db: Session, user: User, account_id: int) -> RdAccount:
    return crud.get_or_404(db, RdAccount, account_id, filters={"customer_id": user.customer_id, "active": True})


@router.get("/me", response_model=MeOut)
def me(user: User = Depends(customer_only), db: Session = Depends(get_db)):
    """Home: mere RD account, har ek ka baaki / is mahine / progress."""
    c = my_customer(db, user)
    accounts = crud.list_all(db, RdAccount, filters={"customer_id": c.id}, order_by=RdAccount.serial_no)
    from app.routers.customers import claims_pending
    return {"name": c.name, "mobile": c.mobile, "qr_code": c.qr_code, "village": c.village,
            "claims_pending": claims_pending(db, [c.id]).get(c.id, 0), "accounts": accounts_out(db, accounts)}


@router.get("/me/accounts/{account_id}/month", response_model=MonthOut)
def my_month(account_id: int, m: MonthText | None = Query(None, description="YYYY-MM (khaali = is mahina)"),
             user: User = Depends(customer_only), db: Session = Depends(get_db)):
    return month_out(db, my_account(db, user, account_id), m)


@router.get("/me/qr", response_model=QrOut)
def my_qr(amount: Money | None = None, user: User = Depends(customer_only), db: Session = Depends(get_db)):
    """Mera EK QR (saare khaton ka, share bhi kar sakte hain)."""
    return qr_out(db, my_customer(db, user), amount)


@router.get("/me/accounts/{account_id}/qr", response_model=QrOut)
def my_account_qr(account_id: int, amount: Money | None = None, user: User = Depends(customer_only),
                  db: Session = Depends(get_db)):
    """Purane app ke liye: wahi customer ka QR."""
    my_account(db, user, account_id)
    return qr_out(db, my_customer(db, user), amount)


@router.get("/me/payments", response_model=Page[MyPaymentOut])
def my_payments(rd_account_id: int | None = None, p: PageParams = Depends(), user: User = Depends(customer_only),
                db: Session = Depends(get_db)):
    """Meri entries (naye pehle): kitna, kab, cash/online, kisne liya, Edited."""
    filters = {"customer_id": my_customer(db, user).id}
    where = []
    if rd_account_id:
        from sqlalchemy import or_

        from app.routers.payments import account_payment_ids
        where.append(or_(Payment.rd_account_id == rd_account_id, Payment.id.in_(account_payment_ids(rd_account_id))))
    page = crud.list_page(db, Payment, filters=filters, where=where, order_by=[Payment.received_on.desc(), Payment.id.desc()],
                          page=p.page, page_size=p.page_size)
    page["items"] = [MyPaymentOut.model_validate(x).model_dump() for x in with_names(db, page["items"])]
    return page


# ---------------------------------------------------------------- shikayat


def complaints_out(db: Session, rows: list[Complaint], admin: bool = False) -> list[dict]:
    """admin=True => jawab ho to customer ko WhatsApp/SMS se bhejne ka link (reply_link) bhi."""
    people = {c.id: c for c in crud.list_all(db, Customer, filters={"id": {r.customer_id for r in rows}},
                                             only_active=False)}
    out = []
    for r in rows:
        c = people.get(r.customer_id)
        data = {**ComplaintOut.model_validate(r).model_dump(), "customer_name": c.name if c else None}
        if admin and c and r.reply:
            text = f"{c.name} ji, aapki shikayat ka jawab: {r.reply}"
            data["reply_link"] = messages.send_link(c.message_channel, c.mobile, text)
        out.append(data)
    return out


@router.post("/me/complaints", response_model=ComplaintOut, status_code=201)
def new_complaint(body: ComplaintIn, user: User = Depends(customer_only), db: Session = Depends(get_db)):
    """'Shikayat': jaise "maine ₹500 diye the, entry nahi dikh rahi". Admin dekhta hai."""
    c = my_customer(db, user)
    if body.payment_id:
        crud.get_or_404(db, Payment, body.payment_id, filters={"customer_id": c.id})
    row = crud.create(db, Complaint, {"customer_id": c.id, "payment_id": body.payment_id, "text": body.text.strip()})
    return complaints_out(db, [row])[0]


@router.get("/me/complaints", response_model=Page[ComplaintOut])
def my_complaints(p: PageParams = Depends(), user: User = Depends(customer_only), db: Session = Depends(get_db)):
    page = crud.list_page(db, Complaint, filters={"customer_id": my_customer(db, user).id},
                          order_by=[Complaint.id.desc()], page=p.page, page_size=p.page_size)
    page["items"] = complaints_out(db, page["items"])
    return page


@router.get("/complaints", response_model=Page[ComplaintOut])
def list_complaints(status: str | None = Query("open", pattern="^(open|resolved)$"), customer_id: int | None = None,
                    p: PageParams = Depends(), admin: User = Depends(admin_only), db: Session = Depends(get_db)):
    """Admin: shikayatein (default: khuli wali, purani pehle)."""
    filters = {k: v for k, v in {"status": status, "customer_id": customer_id}.items() if v}
    order = [Complaint.id] if status == "open" else [Complaint.id.desc()]
    page = crud.list_page(db, Complaint, filters=filters, order_by=order, page=p.page, page_size=p.page_size)
    page["items"] = complaints_out(db, page["items"], admin=True)
    return page


@router.post("/complaints/{complaint_id}/resolve", response_model=ComplaintOut)
def resolve(complaint_id: int, body: ComplaintReplyIn, admin: User = Depends(admin_only),
            db: Session = Depends(get_db)):
    """Jawab likh ke band karo (customer ko app me dikhega; reply_link se WhatsApp/SMS par bhi)."""
    row = crud.get_or_404(db, Complaint, complaint_id)
    if row.status == "resolved":
        raise HTTPException(400, "Ye shikayat pehle hi band hai")
    crud.update(db, Complaint, row.id, {"status": "resolved", "reply": body.reply.strip(), "resolved_by": admin.id,
                                        "resolved_at": now_utc()}, commit=False)
    crud.add_audit(db, user_id=admin.id, table_name="complaints", row_id=row.id, action="resolve",
                   old_values={"status": "open"}, new_values={"status": "resolved"}, reason=body.reply[:200])
    db.commit()
    return complaints_out(db, [row], admin=True)[0]
