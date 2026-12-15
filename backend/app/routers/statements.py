"""B6: HDFC statement upload + 'Online milan' screens (sirf admin).

Upload -> credits padho -> har credit ka milan (logic/matching.py) -> summary.
Tabs: Pehchaan baaki (unknown) / Jude hue (matched) / RD nahi (not_rd).
"""
import uuid
from datetime import date

from fastapi import APIRouter, Depends, File, Form, HTTPException, Query, UploadFile
from sqlalchemy.orm import Session

from app import crud
from app.auth import require_role
from app.db import get_db
from app.logic import matching, messages
from app.logic.allocation import reallocate_customer
from app.logic.hdfc_parser import credit_details, parse
from app.logic.statement_reader import MAX_BYTES, PASSWORD_REQUIRED, StatementError, open_statement
from app.models import BankTxn, Customer, Payer, Payment, RdAccount, Statement, User, Visit
from app.schemas import (BankDayOut, BankSummaryOut, BankTxnOut, LinkIn, OkOut, Page, PageParams, PayerOut, StatementOut, UndoIn,
                         UploadOut)

router = APIRouter(prefix="/api", tags=["bank statement"])
admin_only = require_role("admin")
TABS = {"unknown": "Pata karo", "matched": "Jud gaye", "not_rd": "RD ka nahi"}


def bad(code: str, message: str):
    """Error the app can read: detail = {code, message}. code=password_required => password poochho."""
    return HTTPException(400, {"code": code, "message": message})


def open_file(data: bytes, typed: str | None, saved: str | None):
    """Pehle typed password, phir settings wala. Returns (opened, typed_password_worked)."""
    try:
        opened = open_statement(data, [typed])
        return opened, bool(typed and opened.password_used)
    except StatementError as e:
        if e.code != PASSWORD_REQUIRED or not saved or saved == typed:
            raise
        return open_statement(data, [saved]), False


@router.post("/statements/upload", response_model=UploadOut)
def upload_statement(
    file: UploadFile = File(..., description="HDFC statement: PDF / XLS / XLSX / CSV (max 10 MB)"),
    password: str | None = Form(None, description="File ka password (khaali = settings wala try hoga)"),
    save_password: bool = Form(False, description="Ye password yaad rakho (encrypted)"),
    admin: User = Depends(admin_only),
    db: Session = Depends(get_db),
):
    """Statement daalo: naye credit apne aap RD accounts me jud jaate hain (QR code / pehchana hua bhejne wala /
    vasuli wale ka 'Online diya'). Baaki 'Pehchaan baaki' tab me. Same file dobara = kuch double nahi."""
    data = file.file.read(MAX_BYTES + 1)
    try:
        opened, typed_ok = open_file(data, password, crud.get_setting(db, "statement_password"))
        parsed = parse(opened)
    except StatementError as e:
        raise bad(e.code, str(e))
    if typed_ok and save_password:
        crud.set_setting(db, "statement_password", password, secret=True, commit=False)

    credits = sorted((credit_details(t) for t in parsed.txns if t.credit), key=lambda c: c.txn_date)
    dates = [t.date for t in parsed.txns]
    statement = crud.create(db, Statement, {
        "uploaded_by": admin.id, "file_name": (file.filename or "statement")[:200], "bank": "HDFC",
        "period_from": parsed.period_from or min(dates), "period_to": parsed.period_to or max(dates),
        "credits_count": len(credits), "credits_total": sum(c.amount for c in credits),
    }, commit=False)

    counts = {"already": 0, "matched": 0, "unknown": 0}
    for credit in credits:
        with db.begin_nested():
            counts[matching.match_credit(db, admin, credit, statement.id)] += 1
    days = int(crud.get_setting(db, "claim_alert_days", "2"))
    not_found = matching.mark_missing_claims(db, statement.period_to, days)
    new = counts["matched"] + counts["unknown"]
    crud.update(db, Statement, statement.id, {"new_count": new, "matched_count": counts["matched"],
                                              "unknown_count": counts["unknown"]}, commit=False)
    duplicates = crud.count(db, BankTxn, filters={"statement_id": statement.id, "possible_duplicate": True})
    crud.add_audit(db, user_id=admin.id, table_name="statements", row_id=statement.id, action="upload",
                   new_values={"file": statement.file_name, "credits": len(credits), "new": new})
    db.commit()
    return {
        "statement_id": statement.id, "period_from": statement.period_from, "period_to": statement.period_to,
        "credits_count": len(credits), "credits_total": statement.credits_total, "new_count": new,
        "already_count": counts["already"], "matched_count": counts["matched"],
        "unknown_count": counts["unknown"], "duplicate_count": duplicates, "claims_not_found": not_found,
        "warnings": parsed.warnings,
        "message": f"{new} naye credit: {counts['matched']} jud gaye, {counts['unknown']} ka customer pata karna hai"
                   + (f", {counts['already']} pehle se the" if counts["already"] else ""),
    }


@router.get("/statements", response_model=Page[StatementOut])
def list_statements(p: PageParams = Depends(), admin: User = Depends(admin_only), db: Session = Depends(get_db)):
    """Pehle daale gaye statements (naye pehle)."""
    return crud.list_page(db, Statement, order_by=[Statement.id.desc()], page=p.page, page_size=p.page_size)


# ---------------------------------------------------------------- bank txns (3 tabs)


def txns_out(db: Session, txns: list[BankTxn]) -> list[dict]:
    customer_ids = {t.suggested_customer_id for t in txns if t.suggested_customer_id}
    people = {c.id: c for c in crud.list_all(db, Customer, filters={"id": customer_ids}, only_active=False)}
    out = []
    for t in txns:
        c = people.get(t.suggested_customer_id)
        out.append({**BankTxnOut.model_validate(t).model_dump(), "customer_name": c.name if c else None,
                    "account_code": (c.qr_code or c.mobile) if c else None})
    return out


@router.get("/bank-txns", response_model=Page[BankTxnOut])
def list_bank_txns(
    tab: str = Query("unknown", pattern="^(unknown|matched|not_rd)$", description=", ".join(
        f"{k} = {v}" for k, v in TABS.items())),
    txn_date: str | None = Query(None, pattern=r"^\d{4}-\d{2}-\d{2}$", description="Sirf is din ke (YYYY-MM-DD)"),
    p: PageParams = Depends(), admin: User = Depends(admin_only), db: Session = Depends(get_db),
):
    """Online milan ke tabs. customer_name/account_code: matched me jahan gaya, unknown me sujhav."""
    filters = {"status": tab}
    if txn_date:
        filters["txn_date"] = date.fromisoformat(txn_date)
    page = crud.list_page(db, BankTxn, filters=filters, order_by=[BankTxn.txn_date.desc(), BankTxn.id.desc()],
                          page=p.page, page_size=p.page_size)
    page["items"] = txns_out(db, page["items"])
    return page


@router.get("/bank-txns/summary", response_model=BankSummaryOut)
def bank_summary(txn_date: str | None = Query(None, pattern=r"^\d{4}-\d{2}-\d{2}$"),
                 admin: User = Depends(admin_only), db: Session = Depends(get_db)):
    """Teeno tab ki ginti aur ₹ rakam ek saath (txn_date = sirf us din ke)."""
    got = matching.bank_summary(db, date.fromisoformat(txn_date) if txn_date else None)
    return {tab: {"count": got.get(tab, (0, 0))[0], "amount": got.get(tab, (0, 0))[1]} for tab in TABS}


@router.get("/bank-txns/days", response_model=Page[BankDayOut])
def bank_days(p: PageParams = Depends(), admin: User = Depends(admin_only), db: Session = Depends(get_db)):
    """Din wise: kitne credit, kitne jude / RD nahi / baaki. din_band=true => ✓ (kuch lock nahi hota)."""
    return matching.bank_days(db, p.page, p.page_size)


def get_txn(db: Session, txn_id: int, *statuses: str) -> BankTxn:
    txn = crud.get_or_404(db, BankTxn, txn_id)
    if txn.status not in statuses:
        raise HTTPException(400, f"Ye credit '{TABS[txn.status]}' me hai")
    return txn


@router.post("/bank-txns/{txn_id}/link", response_model=BankTxnOut)
def link(txn_id: int, body: LinkIn, admin: User = Depends(admin_only), db: Session = Depends(get_db)):
    """'Haan, jodo': credit ko is CUSTOMER ki online entry banao (uske khaton me purane din pehle).
    save_payer => agli baar apne aap."""
    txn = get_txn(db, txn_id, "unknown", "not_rd")
    customer_id = body.customer_id
    if not customer_id and body.rd_account_id:
        customer_id = crud.get_or_404(db, RdAccount, body.rd_account_id).customer_id
    if not customer_id:
        raise HTTPException(400, "Customer chuniye")
    customer = crud.get_or_404(db, Customer, customer_id, filters={"active": True})
    if not matching.has_open_account(db, customer.id):
        raise HTTPException(400, "Customer ke saare khate band hain — paisa jod nahi sakte")
    old = txn.status
    matching.link_txn(db, admin, txn, customer, save_payer=body.save_payer, note="Admin ne joda", reason=body.reason)
    crud.add_audit(db, user_id=admin.id, table_name="bank_txns", row_id=txn.id, action="link",
                   old_values={"status": old}, new_values={"status": "matched", "customer_id": customer.id},
                   reason=body.reason)
    db.commit()
    return txns_out(db, [txn])[0]


@router.post("/bank-txns/{txn_id}/not-rd", response_model=BankTxnOut)
def not_rd(txn_id: int, admin: User = Depends(admin_only), db: Session = Depends(get_db)):
    """'RD nahi': ye paisa RD ka nahi (dusra kaam). Galti ho to /undo."""
    txn = get_txn(db, txn_id, "unknown")
    crud.update(db, BankTxn, txn.id, {"status": "not_rd"}, commit=False)
    crud.add_audit(db, user_id=admin.id, table_name="bank_txns", row_id=txn.id, action="not_rd",
                   old_values={"status": "unknown"}, new_values={"status": "not_rd"})
    db.commit()
    return txns_out(db, [txn])[0]


@router.post("/bank-txns/{txn_id}/undo", response_model=BankTxnOut)
def undo(txn_id: int, body: UndoIn, admin: User = Depends(admin_only), db: Session = Depends(get_db)):
    """Galat juda / galat 'RD nahi' => wapas 'Pehchaan baaki'. Juda tha to online entry hatti hai, hisaab
    dobara chalta hai (audit me record). forget_payer => bhejne wala ab apne aap nahi judega."""
    txn = get_txn(db, txn_id, "matched", "not_rd")
    old = {"status": txn.status, "payment_id": txn.payment_id}
    if txn.payment_id:
        payment = crud.get(db, Payment, txn.payment_id)
        # bank_txn_id khaali + naya client_id: baad me sahi account me dobara jud sake
        crud.update(db, Payment, payment.id, {"active": False, "bank_txn_id": None,
                                              "client_id": uuid.uuid4()}, commit=False)
        reallocate_customer(db, payment.customer_id)
        messages.payment_changed(db, payment, payment.amount, deleted=True)
        crud.add_audit(db, user_id=admin.id, table_name="payments", row_id=payment.id, action="delete",
                       old_values=crud.audit_values({"amount": payment.amount, "bank_utr": txn.utr}),
                       reason=body.reason)
    if body.forget_payer and txn.payer_name:
        payer = matching.find_payer(db, txn.payer_name, txn.payer_bank, txn.payer_vpa_masked, active_only=False)
        if payer:
            crud.update(db, Payer, payer.id, {"active": False}, commit=False)
    for claim in crud.list_all(db, Visit, filters={"bank_txn_id": txn.id}):
        crud.update(db, Visit, claim.id, {"claim_status": "pending", "bank_txn_id": None}, commit=False)
    crud.update(db, BankTxn, txn.id, {"status": "unknown", "payment_id": None,
                                      "match_note": "Wapas liya: " + body.reason[:180]}, commit=False)
    crud.add_audit(db, user_id=admin.id, table_name="bank_txns", row_id=txn.id, action="undo",
                   old_values=old, new_values={"status": "unknown"}, reason=body.reason)
    db.commit()
    return txns_out(db, [txn])[0]


# ---------------------------------------------------------------- payers (pehchane hue bhejne wale)


@router.get("/payers", response_model=Page[PayerOut])
def list_payers(customer_id: int | None = None, p: PageParams = Depends(), admin: User = Depends(admin_only),
                db: Session = Depends(get_db)):
    """Kaun sa UPI bhejne wala kis customer se juda hai (apne aap milan ke liye)."""
    filters = {"customer_id": customer_id} if customer_id else None
    page = crud.list_page(db, Payer, filters=filters, order_by=[Payer.id.desc()], page=p.page, page_size=p.page_size)
    names = {c.id: c.name for c in crud.list_all(
        db, Customer, filters={"id": {x.customer_id for x in page["items"]}}, only_active=False)}
    page["items"] = [{**PayerOut.model_validate(x).model_dump(), "customer_name": names.get(x.customer_id)}
                     for x in page["items"]]
    return page


@router.delete("/payers/{payer_id}", response_model=OkOut)
def forget_payer(payer_id: int, admin: User = Depends(admin_only), db: Session = Depends(get_db)):
    """Bhejne wale ko bhool jao (agli baar 'Pehchaan baaki' me aayega)."""
    payer = crud.get_or_404(db, Payer, payer_id, filters={"active": True})
    crud.soft_delete(db, Payer, payer.id, commit=False)
    crud.add_audit(db, user_id=admin.id, table_name="payers", row_id=payer.id, action="delete",
                   old_values={"customer_id": payer.customer_id, "payer_name": payer.payer_name})
    db.commit()
    return {"ok": True, "message": "Bhejne wala hata diya"}
