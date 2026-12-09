"""Payments (entries). Collector: sirf cash entry; apni entry ka amount badal sakta hai jab tak us din ka cash
admin ko nahi diya (handover confirm). Admin: sab + edit/delete (wajah ke saath).
create_payment() is the ONE function that saves an entry; sync push (B5) uses it too."""
import uuid
from datetime import date

from fastapi import APIRouter, Depends, HTTPException, Query
from sqlalchemy.orm import Session

from app import crud
from app.auth import account_scope, device_id_header, require_role
from app.db import get_db
from app.logic.allocation import (
    BAND,
    FLAG_ACCOUNT_BAND,
    FLAG_COLLECTOR_EDIT,
    FLAG_SCOPE,
    AllocationError,
    ExtraNeedsConfirm,
    allocation_text,
    reallocate_account,
)
from app.logic import messages
from app.logic.dates import parse_month, today_india
from app.models import Allocation, Customer, Handover, Payment, RdAccount, User
from app.routers.accounts import get_account
from app.schemas import OkOut, Page, PageParams, PaymentDetail, PaymentEdit, PaymentIn, PaymentOut

router = APIRouter(prefix="/api/payments", tags=["payments"])
admin_only = require_role("admin")
staff = require_role("admin", "collector")


# ---------------------------------------------------------------- helpers


def build_fields(db: Session, user: User, account: RdAccount, f: dict) -> dict:
    """Check the entry rules and return the payment columns.
    f: amount, mode, received_on, for_date, period_mode, dates, month, collected_by."""
    today = today_india()
    received_on = f.get("received_on") or today
    if received_on > today:
        raise HTTPException(400, "Paisa milne ki date aage ki nahi ho sakti")

    if user.role == "collector":  # vasuli wala: sirf cash, aaj ke hisaab se
        if f.get("mode", "cash") != "cash":
            raise HTTPException(403, "Collector sirf cash entry kar sakta hai")
        if f.get("period_mode", "auto") != "auto" or f.get("for_date") not in (None, received_on):
            raise HTTPException(403, "Din/mahina chunna sirf admin kar sakta hai")
        f = {**f, "for_date": None, "collected_by": user.id}

    mode = f.get("mode", "cash")
    collected_by = None
    if mode == "cash":
        collected_by = f.get("collected_by") or user.id  # admin "Khud"
        collector = crud.get(db, User, collected_by)
        if collector is None or collector.role not in ("admin", "collector"):
            raise HTTPException(400, "Collector nahi mila")

    for_date = f.get("for_date") or received_on
    if for_date < account.dues_from:
        if account.old_installments:
            raise HTTPException(400, old_installments_error(account))
        raise HTTPException(400, f"Account {account.opening_date.strftime('%d-%m-%Y')} ko khula; "
                                 f"usse pehle ki date nahi")
    period_mode = f.get("period_mode", "auto")
    period_data = {}
    if for_date != received_on:
        period_data["for_date"] = for_date.isoformat()
    if period_mode == "dates":
        if not f.get("dates"):
            raise HTTPException(400, "Din chuniye")
        if min(f["dates"]) < account.dues_from:
            if account.old_installments:
                raise HTTPException(400, old_installments_error(account))
            raise HTTPException(400, "Account khulne se pehle ka din nahi chun sakte")
        period_data["dates"] = sorted({d.isoformat() for d in f["dates"]})
    elif period_mode == "month":
        if not f.get("month"):
            raise HTTPException(400, "Mahina chuniye")
        parse_month(f["month"])
        period_data["month"] = f["month"]

    return {
        "amount": f["amount"], "mode": mode, "received_on": received_on, "collected_by": collected_by,
        "period_mode": period_mode, "period_data": period_data or None,
    }


def old_installments_error(account: RdAccount) -> str:
    """Purane khate ki 'kisht pehle jama' ki wajah se entry nahi hui: wajah + hal dono batao."""
    n, start = account.old_installments, account.dues_from.strftime("%d-%m-%Y")
    return (f"Is account me \"app se pehle jama kisht\" = {n} bhari hai, isliye {start} se pehle ke din "
            f"pehle se jama maane gaye hain. Entry {start} se hogi. Agar ye naya khata hai to account badlein "
            f"aur \"Purana khata hai?\" band karein.")


def with_names(db: Session, payments: list[Payment]) -> list[dict]:
    """Add collector_name to each payment ("Online" for online)."""
    ids = {p.collected_by for p in payments if p.collected_by}
    names = {u.id: u.name for u in crud.list_page(db, User, filters={"id": list(ids)}, page_size=100,
                                                   only_active=False)["items"]} if ids else {}
    out = []
    for p in payments:
        data = PaymentOut.model_validate(p).model_dump()
        data["collector_name"] = "Online" if p.mode == "online" else names.get(p.collected_by)
        out.append(data)
    return out


def payment_detail(db: Session, payment: Payment, already_saved: bool = False) -> dict:
    parts = crud.list_page(db, Allocation, filters={"payment_id": payment.id},
                           order_by=Allocation.for_date, page_size=100)["items"]
    data = with_names(db, [payment])[0]
    data.update(
        allocations=parts, already_saved=already_saved,
        allocation_text=allocation_text(payment.amount, [(a.for_date, a.amount) for a in parts],
                                        payment.received_on),
    )
    return data


def reallocate_or_400(db: Session, account: RdAccount, payment_id: int, confirm_extra: bool = False) -> None:
    try:
        reallocate_account(db, account, strict_payment_id=payment_id, confirm_extra=confirm_extra)
    except AllocationError as e:
        db.rollback()
        raise HTTPException(409 if isinstance(e, ExtraNeedsConfirm) else 400, str(e))


def check_band(account: RdAccount, user: User, reason: str | None, never_refuse: bool) -> list[str]:
    """Band account (closed / discontinued / matured): entry nahi hoti. Admin wajah likh ke kar sakta hai.
    Phone se sync hui cash entry kabhi reject nahi hoti (paisa le liya gaya hai) — flag lagta hai."""
    if account.status not in BAND:
        return []
    if never_refuse:
        return [FLAG_ACCOUNT_BAND]
    if user.role != "admin":
        raise HTTPException(403, "Account band hai — entry nahi ho sakti")
    if not reason or len(reason.strip()) < 3:
        raise HTTPException(400, "Account band hai. Entry ke liye wajah (reason) likhein")
    return []


# ---------------------------------------------------------------- create (also used by sync)


def create_payment(db: Session, user: User, body: PaymentIn, device_id: str | None, save: bool = True,
                   preview: bool = False, never_refuse: bool = False, flags: list[str] | None = None) -> dict:
    """Save one entry (idempotent by client_id), run allocation, write audit.
    preview=True => only calculate; the caller rolls back.
    never_refuse=True => money already taken (phone sync) or already in the bank (statement):
    never refused for money rules, flags instead."""
    existing = crud.get_by(db, Payment, client_id=body.client_id)
    if existing is not None:
        return payment_detail(db, existing, already_saved=True)

    flags = list(flags or [])
    if never_refuse:
        account = crud.get_or_404(db, RdAccount, body.rd_account_id)
        customer = crud.get(db, Customer, account.customer_id)
        if user.role == "collector" and customer.collector_id != user.id:
            flags.append(FLAG_SCOPE)
    else:
        account = get_account(db, body.rd_account_id, user)
        if not account.active and account.status != "closed":  # closed: niche band ka niyam (admin + wajah)
            raise HTTPException(400, "Ye account hata diya gaya hai")
    flags += check_band(account, user, body.reason, never_refuse)
    fields = build_fields(db, user, account, body.model_dump())
    payment, created = crud.upsert_by_client_id(db, Payment, {
        **fields, "client_id": body.client_id, "rd_account_id": account.id, "customer_id": account.customer_id,
        "device_id": device_id, "device_time": body.device_time, "lat": body.lat, "lng": body.lng,
        "receipt_no": body.receipt_no, "note": body.note, "flags": flags or None,
    }, commit=False)
    if not created:
        return payment_detail(db, payment, already_saved=True)

    extra_error = None
    if never_refuse:
        reallocate_account(db, account)  # never refuses; flags show problems
    elif preview:
        try:
            reallocate_account(db, account, strict_payment_id=payment.id, confirm_extra=body.confirm_extra)
        except ExtraNeedsConfirm as e:  # show where the extra goes; admin then confirms
            extra_error = e
            try:
                reallocate_account(db, account, strict_payment_id=payment.id, confirm_extra=True)
            except AllocationError as e2:
                raise HTTPException(400, str(e2))
        except AllocationError as e:
            raise HTTPException(400, str(e))
    else:
        reallocate_or_400(db, account, payment.id, body.confirm_extra)
    crud.add_audit(db, user_id=user.id, table_name="payments", row_id=payment.id, action="create",
                   new_values=crud.audit_values({**fields, "rd_account_id": account.id, "flags": flags or None}),
                   reason=body.reason)
    if not preview:
        messages.payment_message(db, payment, sent_by=user if body.message_sent else None)
    if save:
        db.commit()
    detail = payment_detail(db, payment)
    if extra_error:
        detail.update(needs_confirm=True, extra_amount=extra_error.extra, extra_text=str(extra_error))
    return detail


@router.post("", response_model=PaymentDetail, status_code=201)
def new_payment(body: PaymentIn, device_id: str = Depends(device_id_header),
                user: User = Depends(staff), db: Session = Depends(get_db)):
    """Nayi entry. Same client_id dobara aaye to wahi purani entry lautti hai (already_saved=true).
    Din/mahina chuna aur paisa zyada => 409; preview dekh ke confirm_extra=true bhejo."""
    return create_payment(db, user, body, device_id)


@router.post("/preview", response_model=PaymentDetail)
def preview_payment(body: PaymentIn, device_id: str = Depends(device_id_header),
                    user: User = Depends(staff), db: Session = Depends(get_db)):
    """Save se pehle dikhao: "₹600 = aaj ₹500 + 3 Dec ka ₹100". Kuch save nahi hota.
    needs_confirm=true => "₹X zyada hai — ..." dikhao; admin "Theek hai" dabaye to confirm_extra=true se save."""
    savepoint = db.begin_nested()
    try:
        return create_payment(db, user, body.model_copy(update={"client_id": uuid.uuid4()}),
                              device_id, save=False, preview=True)
    finally:
        if savepoint.is_active:
            savepoint.rollback()


# ---------------------------------------------------------------- read


@router.get("", response_model=Page[PaymentOut])
def list_payments(
    rd_account_id: int | None = None,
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
    filters = {k: v for k, v in {"rd_account_id": rd_account_id, "customer_id": customer_id,
                                 "collected_by": collected_by, "mode": mode}.items() if v}
    where = account_scope(user, Payment.customer_id)
    if date_from:
        where.append(Payment.received_on >= date_from)
    if date_to:
        where.append(Payment.received_on <= date_to)
    page = crud.list_page(db, Payment, filters=filters, where=where,
                          order_by=[Payment.received_on.desc(), Payment.id.desc()],
                          page=p.page, page_size=p.page_size,
                          only_active=not (include_deleted and user.role == "admin"))
    page["items"] = with_names(db, page["items"])
    return page


@router.get("/{payment_id}", response_model=PaymentDetail)
def get_payment(payment_id: int, user: User = Depends(staff), db: Session = Depends(get_db)):
    payment = crud.get_or_404(db, Payment, payment_id)
    get_account(db, payment.rd_account_id, user)  # scope check
    return payment_detail(db, payment)


# ---------------------------------------------------------------- edit (admin; collector apni) / delete (admin)


def check_collector_edit(db: Session, user: User, payment: Payment, body: PaymentEdit) -> None:
    """Collector: sirf apni cash entry ka amount (+ note). Us din ka cash admin ne le liya (handover confirm)
    to band — tab sirf admin badal sakta hai."""
    if payment.collected_by != user.id or payment.mode != "cash":
        raise HTTPException(403, "Sirf apni cash entry badal sakte hain")
    if body.model_fields_set - {"amount", "note", "reason", "confirm_extra"}:
        raise HTTPException(403, "Collector sirf amount badal sakta hai. Date ya Cash/Online admin badlega")
    handed = crud.list_all(db, Handover, filters={"collector_id": user.id, "status": "confirmed"},
                           where=[Handover.given_on >= payment.received_on], limit=1)
    if handed:
        raise HTTPException(403, "Is din ka cash admin ko mil chuka hai — ab sirf admin badal sakta hai")


@router.patch("/{payment_id}", response_model=PaymentDetail)
def edit_payment(payment_id: int, body: PaymentEdit, user: User = Depends(staff),
                 db: Session = Depends(get_db)):
    """Entry badlo (wajah zaroori). Admin: amount, date, Cash/Online, din/mahina. Collector: sirf apni entry ka
    amount, handover confirm hone tak (admin ke Alerts me "Collector ne entry badli").
    Hisaab dobara chalta hai, entry par "Edited" lagta hai."""
    payment = crud.get_or_404(db, Payment, payment_id, filters={"active": True})
    account = get_account(db, payment.rd_account_id, user)  # collector: sirf apne customer
    if user.role == "collector":
        check_collector_edit(db, user, payment, body)
    old_data = payment.period_data or {}
    current = {
        "amount": payment.amount, "mode": payment.mode, "received_on": payment.received_on,
        "for_date": date.fromisoformat(old_data["for_date"]) if old_data.get("for_date") else None,
        "period_mode": payment.period_mode, "collected_by": payment.collected_by,
        "dates": [date.fromisoformat(d) for d in old_data.get("dates", [])], "month": old_data.get("month"),
    }
    changes = body.model_dump(exclude_unset=True, exclude={"reason", "note", "confirm_extra"})
    fields = build_fields(db, user, account, {**current, **changes})
    if "note" in body.model_fields_set:
        fields["note"] = body.note
    old, new = crud.changed_values(payment, fields)
    if not new:
        raise HTTPException(400, "Kuch badla nahi")
    old_amount = payment.amount
    if user.role == "collector" and FLAG_COLLECTOR_EDIT not in (payment.flags or []):
        fields["flags"] = (payment.flags or []) + [FLAG_COLLECTOR_EDIT]  # admin ke Alerts me dikhe
    crud.update(db, Payment, payment.id, {**fields, "edited": True}, commit=False)
    reallocate_or_400(db, account, payment.id, body.confirm_extra)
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
    crud.update(db, Payment, payment.id, {"active": False}, commit=False)
    reallocate_account(db, crud.get(db, RdAccount, payment.rd_account_id))
    messages.payment_changed(db, payment, payment.amount, deleted=True)
    crud.add_audit(db, user_id=admin.id, table_name="payments", row_id=payment.id, action="delete",
                   old_values=crud.audit_values({"amount": payment.amount, "received_on": payment.received_on}),
                   reason=reason)
    db.commit()
    return {"ok": True, "message": "Entry hata di"}
