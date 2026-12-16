"""Payments (entries). Entry CUSTOMER ki hoti hai: paisa uske saare chalu khaton me purane din pehle bharta hai
(logic/allocation.py — ek hi niyam, kuch chuna nahi jaata).
Collector: sirf cash, tareekh hamesha aaj; apni entry ka amount badal sakta hai jab tak us din ka cash admin ko
nahi diya (handover confirm). Admin: sab + edit/delete (wajah ke saath).
create_payment() is the ONE function that saves an entry; sync push and statement matching use it too."""
import uuid
from collections import defaultdict
from datetime import date, datetime, timedelta, timezone
from decimal import Decimal

from fastapi import APIRouter, Depends, HTTPException, Query
from sqlalchemy import or_, select
from sqlalchemy.orm import Session

from app import crud
from app.auth import account_scope, customer_scope, device_id_header, now_utc, require_role
from app.db import get_db
from app.logic import messages
from app.logic.allocation import (
    BAND,
    FLAG_ACCOUNT_BAND,
    FLAG_COLLECTOR_EDIT,
    FLAG_ONLINE_TWICE,
    FLAG_SCOPE,
    ZERO,
    account_label,
    allocation_bits,
    customer_accounts,
    reallocate_customer,
    rupees,
)
from app.logic.dates import INDIA, today_india
from app.models import Allocation, AuditLog, BankTxn, Customer, Handover, Payment, RdAccount, User
from app.schemas import (OkOut, Page, PageParams, PaymentDetail, PaymentEdit, PaymentHistoryRow, PaymentIn,
                         PaymentOut)

router = APIRouter(prefix="/api/payments", tags=["payments"])
admin_only = require_role("admin")
staff = require_role("admin", "collector")


# ---------------------------------------------------------------- helpers


def find_customer(db: Session, user: User, body: PaymentIn, never_refuse: bool) -> tuple[Customer, list[str]]:
    """Entry kis customer ki: customer_id, ya phone par bina net bana customer (customer_client_id), ya purane
    app ka rd_account_id. Collector: sirf apne customer (sync me flag, rokna nahi)."""
    customer = None
    if body.customer_id:
        customer = crud.get(db, Customer, body.customer_id)
    elif body.customer_client_id:
        customer = crud.get_by(db, Customer, client_id=body.customer_client_id)
    elif body.rd_account_id:
        account = crud.get(db, RdAccount, body.rd_account_id)
        customer = crud.get(db, Customer, account.customer_id) if account else None
    if customer is None:
        raise HTTPException(404, "Customer nahi mila")
    flags = []
    if user.role == "collector" and customer.collector_id != user.id:
        if not never_refuse:
            raise HTTPException(404, "Customer nahi mila")
        flags.append(FLAG_SCOPE)
    if not customer.active and not never_refuse:
        raise HTTPException(400, "Ye customer hata diya gaya hai")
    return customer, flags


def open_accounts(db: Session, customer: Customer) -> list[RdAccount]:
    return [a for a in customer_accounts(db, customer.id) if a.status not in BAND]


def build_fields(db: Session, user: User, f: dict, from_sync: bool = False) -> dict:
    """Entry ke niyam check karke payment ke column. f: amount, mode, received_on, collected_by, device_time."""
    today = today_india()
    received_on = f.get("received_on") or today
    if user.role == "collector":  # collector: sirf cash, tareekh aaj ki (badal nahi sakta)
        if f.get("mode", "cash") != "cash":
            raise HTTPException(403, "Collector sirf cash entry kar sakta hai")
        if from_sync:  # bina net wali entry: jis din phone par bani (phone ki ghadi se)
            device_time = f.get("device_time")
            received_on = device_time.astimezone(INDIA).date() if device_time else today
            received_on = min(received_on, today)
        elif received_on != today:
            raise HTTPException(403, "Collector paisa milne ki tareekh nahi badal sakta — aaj ki hi hoti hai")
        f = {**f, "collected_by": user.id}
    if received_on > today:
        raise HTTPException(400, "Paisa milne ki date aage ki nahi ho sakti")

    mode = f.get("mode", "cash")
    collected_by = None
    if mode == "cash":
        collected_by = f.get("collected_by") or user.id  # admin "Khud"
        collector = crud.get(db, User, collected_by)
        if collector is None or collector.role not in ("admin", "collector"):
            raise HTTPException(400, "Collector nahi mila")
    return {"amount": f["amount"], "mode": mode, "received_on": received_on, "collected_by": collected_by}


def with_names(db: Session, payments: list[Payment], account_id: int | None = None) -> list[dict]:
    """Add collector_name to each payment ("Online" for online). account_id => is khate me kitna gaya."""
    ids = {p.collected_by for p in payments if p.collected_by}
    names = {u.id: u.name for u in crud.list_all(db, User, filters={"id": list(ids)}, only_active=False)} if ids else {}
    shares = defaultdict(lambda: defaultdict(Decimal))  # {payment id: {khata id: kitna}}
    if payments:
        for a in crud.list_all(db, Allocation, where=[Allocation.payment_id.in_([p.id for p in payments])]):
            shares[a.payment_id][a.rd_account_id] += a.amount
    out = []
    for p in payments:
        data = PaymentOut.model_validate(p).model_dump()
        data["collector_name"] = "Online" if p.mode == "online" else names.get(p.collected_by)
        data["shares"] = dict(shares.get(p.id, {}))
        if account_id:
            data["account_amount"] = shares.get(p.id, {}).get(account_id, ZERO)
        out.append(data)
    return out


def payment_bits(db: Session, payment: Payment, parts: list[Allocation]) -> list[str]:
    """Har khate ka hissa alag ('RD ..1234: 3–8 Dec ₹600') — raseed ek line me, message alag lines me."""
    accounts = {a.id: a for a in crud.list_all(db, RdAccount, filters={"id": {p.rd_account_id for p in parts}},
                                               only_active=False)} if parts else {}
    labels = {i: account_label(a) for i, a in accounts.items()}
    placed = sum((p.amount for p in parts), ZERO)
    return allocation_bits([(p.rd_account_id, p.for_date, p.amount) for p in parts], labels,
                           extra=payment.amount - placed if payment.active else ZERO)


def payment_text(db: Session, payment: Payment, parts: list[Allocation]) -> str:
    """'₹600 = 3–8 Dec ₹600' (kai khate: har khate ka alag)."""
    bits = payment_bits(db, payment, parts)
    return f"{rupees(payment.amount)} = " + " · ".join(bits) if bits else rupees(payment.amount)


def payment_detail(db: Session, payment: Payment, already_saved: bool = False) -> dict:
    parts = crud.list_all(db, Allocation, filters={"payment_id": payment.id},
                          order_by=[Allocation.for_date, Allocation.rd_account_id])
    data = with_names(db, [payment])[0]
    data.update(allocations=parts, already_saved=already_saved, allocation_text=payment_text(db, payment, parts))
    return data


# ---------------------------------------------------------------- create (also used by sync + statement)


def bank_twin(db: Session, customer_id: int, fields: dict) -> bool:
    """Statement se bani online entry: same customer, same amount, ±2 din => haath wali shayad double."""
    from app.logic.matching import CLAIM_DAYS
    day = fields["received_on"]
    return crud.count(db, Payment, filters={"customer_id": customer_id, "mode": "online", "amount": fields["amount"]},
                      where=[Payment.bank_txn_id.is_not(None), Payment.received_on >= day - timedelta(days=CLAIM_DAYS),
                             Payment.received_on <= day + timedelta(days=CLAIM_DAYS)]) > 0


def create_payment(db: Session, user: User, body: PaymentIn, device_id: str | None, save: bool = True,
                   preview: bool = False, never_refuse: bool = False, flags: list[str] | None = None,
                   from_sync: bool = False, message: bool = True, from_bank: bool = False) -> dict:
    """Save one entry (idempotent by client_id), run allocation, write audit.
    preview=True => only calculate; the caller rolls back.
    never_refuse=True => money already taken (phone sync) or already in the bank (statement):
    never refused for money rules, flags instead."""
    existing = crud.get_by(db, Payment, client_id=body.client_id)
    if existing is not None:
        return payment_detail(db, existing, already_saved=True)

    customer, scope_flags = find_customer(db, user, body, never_refuse)
    flags = list(flags or []) + scope_flags
    if not open_accounts(db, customer):
        if not never_refuse:
            raise HTTPException(400, "Customer ka koi chalu khata nahi (sab band) — entry nahi ho sakti")
        flags.append(FLAG_ACCOUNT_BAND)
    fields = build_fields(db, user, body.model_dump(), from_sync=from_sync)
    if fields["mode"] == "online" and not from_bank and bank_twin(db, customer.id, fields):
        flags.append(FLAG_ONLINE_TWICE)  # haath ki Online entry, par statement se ye paisa pehle hi aa chuka
    payment, created = crud.upsert_by_client_id(db, Payment, {
        **fields, "client_id": body.client_id, "rd_account_id": None, "customer_id": customer.id,
        "device_id": device_id, "device_time": body.device_time, "receipt_no": body.receipt_no,
        "note": body.note, "paid_by_name": body.paid_by_name, "flags": flags or None,
    }, commit=False)
    if not created:
        return payment_detail(db, payment, already_saved=True)

    reallocate_customer(db, customer.id)
    crud.add_audit(db, user_id=user.id, table_name="payments", row_id=payment.id, action="create",
                   new_values=crud.audit_values({**fields, "customer_id": customer.id, "flags": flags or None}),
                   reason=body.reason)
    if message and not preview:
        messages.payment_message(db, payment, sent_by=user if body.message_sent else None)
    if save:
        db.commit()
    return payment_detail(db, payment)


@router.post("", response_model=PaymentDetail, status_code=201)
def new_payment(body: PaymentIn, device_id: str = Depends(device_id_header),
                user: User = Depends(staff), db: Session = Depends(get_db)):
    """Nayi entry (customer ki). Same client_id dobara aaye to wahi purani entry lautti hai (already_saved=true)."""
    return create_payment(db, user, body, device_id)


@router.post("/preview", response_model=PaymentDetail)
def preview_payment(body: PaymentIn, device_id: str = Depends(device_id_header),
                    user: User = Depends(staff), db: Session = Depends(get_db)):
    """Save se pehle dikhao: "₹600 = 3–8 Dec ₹600". Kuch save nahi hota."""
    savepoint = db.begin_nested()
    try:
        return create_payment(db, user, body.model_copy(update={"client_id": uuid.uuid4()}),
                              device_id, save=False, preview=True)
    finally:
        if savepoint.is_active:
            savepoint.rollback()


# ---------------------------------------------------------------- read


def account_payment_ids(account_id: int):
    return select(Allocation.payment_id).where(Allocation.rd_account_id == account_id)


@router.get("", response_model=Page[PaymentOut])
def list_payments(
    rd_account_id: int | None = Query(None, description="Is khate me jin entries ka paisa gaya"),
    customer_id: int | None = None,
    collected_by: int | None = None,
    mode: str | None = Query(None, description="cash | online"),
    date_from: date | None = Query(None, description="received_on se"),
    date_to: date | None = Query(None, description="received_on tak"),
    include_deleted: bool = Query(False, description="Admin: hatayi gayi entries bhi"),
    p: PageParams = Depends(),
    user: User = Depends(staff),
    db: Session = Depends(get_db),
):
    filters = {k: v for k, v in {"customer_id": customer_id, "collected_by": collected_by, "mode": mode}.items() if v}
    where = account_scope(user, Payment.customer_id)
    if rd_account_id:
        where.append(or_(Payment.rd_account_id == rd_account_id, Payment.id.in_(account_payment_ids(rd_account_id))))
    if date_from:
        where.append(Payment.received_on >= date_from)
    if date_to:
        where.append(Payment.received_on <= date_to)
    page = crud.list_page(db, Payment, filters=filters, where=where,
                          order_by=[Payment.received_on.desc(), Payment.id.desc()],
                          page=p.page, page_size=p.page_size,
                          only_active=not (include_deleted and user.role == "admin"))
    page["items"] = with_names(db, page["items"], account_id=rd_account_id)
    return page


def get_scoped(db: Session, payment_id: int, user: User, filters: dict | None = None) -> Payment:
    payment = crud.get_or_404(db, Payment, payment_id, filters=filters)
    crud.get_or_404(db, Customer, payment.customer_id, filters=customer_scope(user))  # collector: sirf apne
    return payment


@router.get("/{payment_id}", response_model=PaymentDetail)
def get_payment(payment_id: int, user: User = Depends(staff), db: Session = Depends(get_db)):
    return payment_detail(db, get_scoped(db, payment_id, user))


@router.get("/{payment_id}/history", response_model=list[PaymentHistoryRow])
def payment_history(payment_id: int, user: User = Depends(staff), db: Session = Depends(get_db)):
    """Entry ki poori history (purani pehle): kisne, kab, pehle kya tha, ab kya hai, kyun. Max 50."""
    payment = get_scoped(db, payment_id, user)
    rows = crud.list_all(db, AuditLog, filters={"table_name": "payments", "row_id": payment.id},
                         order_by=[AuditLog.id], limit=50)
    names = {u.id: u.name for u in crud.list_all(db, User, filters={"id": {r.user_id for r in rows}},
                                                  only_active=False)}
    return [{"at": r.at, "user_name": names.get(r.user_id), "action": r.action, "old_values": r.old_values,
             "new_values": r.new_values, "reason": r.reason} for r in rows]


# ---------------------------------------------------------------- edit (admin; collector apni) / delete (admin)


def check_collector_edit(db: Session, user: User, payment: Payment, body: PaymentEdit) -> None:
    """Collector: sirf apni cash entry ka amount (+ note), jitni baar chahe. Us din ka cash admin ne le liya
    (handover confirm) to band — tab sirf admin badal sakta hai."""
    if payment.collected_by != user.id or payment.mode != "cash":
        raise HTTPException(403, "Sirf apni cash entry badal sakte hain")
    if body.model_fields_set - {"amount", "note", "paid_by_name", "reason"}:
        raise HTTPException(403, "Collector sirf amount badal sakta hai. Date ya Cash/Online admin badlega")
    handed = crud.list_all(db, Handover, filters={"collector_id": user.id, "status": "confirmed"},
                           where=[Handover.given_on >= payment.received_on], limit=1)
    if handed:
        raise HTTPException(403, "Is din ka cash admin ko mil chuka hai — ab sirf admin badal sakta hai")


def check_bank_edit(db: Session, payment: Payment, fields: dict) -> None:
    """Bank ka paisa = bank ka sach. Statement se bani entry ka amount / tareekh / Cash-Online nahi badalta
    (galat customer me juda => Online milan me 'Wapas lo'). Haath ki Online entry jisme statement ka paisa gina
    ja chuka: usse kam amount / Cash nahi."""
    if payment.bank_txn_id and any(fields[k] != getattr(payment, k) for k in ("amount", "mode", "received_on")):
        raise HTTPException(400, "Ye entry bank statement se aayi hai — amount, tareekh, Cash/Online nahi badal "
                                 "sakte. Galat customer me judi ho to Online milan me 'Wapas lo' karein")
    got = crud.sum_of(db, BankTxn, "amount", filters={"payment_id": payment.id})
    if got > 0 and (fields["mode"] != "online" or fields["amount"] < got):
        raise HTTPException(400, f"Is entry me bank statement ka {rupees(got)} gina ja chuka hai — "
                                 f"isse kam ya Cash nahi kar sakte")


@router.patch("/{payment_id}", response_model=PaymentDetail)
def edit_payment(payment_id: int, body: PaymentEdit, user: User = Depends(staff),
                 db: Session = Depends(get_db)):
    """Entry badlo (wajah zaroori). Admin: amount, date, Cash/Online, collector. Collector: sirf apni entry ka
    amount, handover confirm hone tak (admin ke Alerts me "Collector ne entry badli").
    Hisaab dobara chalta hai, entry par "Edited + samay" lagta hai, history me sab dikhta hai."""
    payment = get_scoped(db, payment_id, user, filters={"active": True})
    if user.role == "collector":
        check_collector_edit(db, user, payment, body)
        current = {"amount": payment.amount, "mode": "cash", "received_on": payment.received_on,
                   "collected_by": user.id}
        changes = {"amount": body.amount} if body.amount is not None else {}
        fields = {**current, **changes}
    else:
        current = {"amount": payment.amount, "mode": payment.mode, "received_on": payment.received_on,
                   "collected_by": payment.collected_by}
        changes = body.model_dump(exclude_unset=True, exclude={"reason", "note", "paid_by_name"})
        fields = build_fields(db, user, {**current, **changes})
        check_bank_edit(db, payment, fields)
    for name in ("note", "paid_by_name"):  # paisa nahi badalta, bas likha hua
        if name in body.model_fields_set:
            fields[name] = getattr(body, name)
    old, new = crud.changed_values(payment, fields)
    if not new:
        raise HTTPException(400, "Kuch badla nahi")
    old_amount = payment.amount
    extra = {"edited": True, "edited_at": now_utc()}
    if user.role == "collector" and FLAG_COLLECTOR_EDIT not in (payment.flags or []):
        extra["flags"] = (payment.flags or []) + [FLAG_COLLECTOR_EDIT]  # admin ke Alerts me dikhe
    crud.update(db, Payment, payment.id, {**fields, **extra}, commit=False)
    reallocate_customer(db, payment.customer_id)
    messages.payment_changed(db, payment, old_amount)
    crud.add_audit(db, user_id=user.id, table_name="payments", row_id=payment.id, action="update",
                   old_values=old, new_values=new, reason=body.reason)
    db.commit()
    return payment_detail(db, payment)


@router.delete("/{payment_id}", response_model=OkOut)
def delete_payment(payment_id: int, reason: str = Query(..., min_length=3, description="Kyun hata rahe ho"),
                   admin: User = Depends(admin_only), db: Session = Depends(get_db)):
    """Entry hatao (sirf admin). Data mitta nahi; audit me record; hisaab dobara chalta hai."""
    payment = crud.get_or_404(db, Payment, payment_id, filters={"active": True})
    crud.update(db, Payment, payment.id, {"active": False, "edited_at": datetime.now(timezone.utc)}, commit=False)
    # bank ka paisa gum na ho: is entry se jude credit wapas "Pehchaan baaki" (sahi customer me dobara jodein)
    from app.logic.matching import release_txn
    for txn in crud.list_all(db, BankTxn, filters={"payment_id": payment.id}):
        release_txn(db, txn, "Entry hati: " + reason)
    if payment.bank_txn_id:  # naya client_id: wahi UTR baad me dobara jud sake
        crud.update(db, Payment, payment.id, {"bank_txn_id": None, "client_id": uuid.uuid4()}, commit=False)
    reallocate_customer(db, payment.customer_id)
    messages.payment_changed(db, payment, payment.amount, deleted=True)
    crud.add_audit(db, user_id=admin.id, table_name="payments", row_id=payment.id, action="delete",
                   old_values=crud.audit_values({"amount": payment.amount, "received_on": payment.received_on}),
                   reason=reason)
    db.commit()
    return {"ok": True, "message": "Entry hata di"}


def create_opening_payment(db: Session, user: User, customer: Customer, amount, on: date) -> Payment:
    """Purana khata: chal rahe mahine me app se pehle jitna jama tha (₹). Cash jaisa, par kisi collector ke haath
    me nahi gina jata aur message nahi banta. Does not commit."""
    payment = crud.create(db, Payment, {
        "client_id": uuid.uuid4(), "customer_id": customer.id, "amount": amount, "mode": "cash",
        "received_on": min(on, today_india()), "collected_by": None, "note": "Purana jama (app se pehle)",
    }, commit=False)
    reallocate_customer(db, customer.id)
    crud.add_audit(db, user_id=user.id, table_name="payments", row_id=payment.id, action="create",
                   new_values=crud.audit_values({"amount": amount, "note": payment.note}))
    return payment
