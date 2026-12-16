"""Online payment milan (root CLAUDE.md 4.4). Paisa CUSTOMER me judta hai (ek customer = ek QR); uske saare
chalu khaton me purane din pehle (allocation ka ek hi niyam). For each CREDIT of the statement, in this order:

1. UTR already saved              -> skip (no double) — roz 1 tareekh se aaj tak ki statement daalo, chalega
2. note has a QR code              -> that customer (customer code 76641193 ya purana khate wala 641193R1)
                                      (saare khate band -> "Pehchaan baaki", note "Customer ke saare khate band hain")
3. payer known (naam + bank + UPI) -> that customer
4. collector ka "Online diya" dava: same amount, date +-2 days, exactly ONE such customer -> that customer
5. else "Pehchaan baaki" + suggestion (naam milta hai / dava) -> admin "Haan, jodo" (payer saved) or "RD nahi"
Tukdon me paisa (dukaan ke grahak ₹200, ₹218...): har credit alag entry, sab jud ke hisaab poora.
Also: same date + same payer + same amount (different UTR) -> "check karein" (warning only).
Matched credits become ONLINE payments (collected_by empty). Collector ka dava "matched" jab us customer ka
online paisa (±2 din me) dave jitna ho jaye.
Admin ne pehle hi haath se "Online" entry daali ho (same customer, ±2 din) => credit USI entry me ginta hai, nayi
entry nahi (warna ₹500 + ₹500 = ₹1000). Tukde bhi (₹200 + ₹300 = haath wali ₹500); zyada aaya to sirf upar wala
nayi entry.
"""
import re
import uuid
from datetime import date, timedelta
from difflib import SequenceMatcher

from fastapi import HTTPException
from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app import crud
from app.logic.allocation import BAND, ZERO
from app.logic.hdfc_parser import Credit
from app.models import BankTxn, Customer, Payer, Payment, RdAccount, User, Visit

CODE_RE = re.compile(r"(?=(\d{6}[A-Z]\d|\d{7}[0-9A-Z]))")  # har 8 akshar ki khidki (overlap bhi)
CLAIM_DAYS = 2  # dava aur bank date me kitne din ka farak chalega
NAME_MATCH = 0.6  # suggestion ke liye naam kitna milna chahiye (0-1)
UTR_NAMESPACE = uuid.UUID("6f1c3c2e-6a51-4f3e-9d5b-0b8a7d1e2c11")  # same UTR => same payment client_id


# ---------------------------------------------------------------- small helpers


def clean_name(name: str | None) -> str:
    words = re.sub(r"[^A-Z ]", " ", (name or "").upper()).split()
    return " ".join(w for w in words if w not in ("MR", "MRS", "MS", "SHRI", "SMT"))


def same_payer(model, name: str, bank: str | None, vpa: str | None) -> list:
    """Bhejne wale ki pehchaan (naam + bank + UPI). Naam bina space ke milao: PDF me "SAKLAINRAJA",
    Excel me "SAKLAIN RAJA" aata hai — dono ek hi aadmi."""
    return [func.replace(model.payer_name, " ", "") == name.replace(" ", ""), model.payer_bank == bank,
            model.payer_vpa_masked == vpa]


def find_payer(db: Session, name: str, bank: str | None, vpa: str | None, active_only: bool) -> Payer | None:
    found = crud.list_all(db, Payer, where=same_payer(Payer, name, bank, vpa), only_active=active_only, limit=1)
    return found[0] if found else None


def name_score(a: str | None, b: str | None) -> float:
    a, b = clean_name(a), clean_name(b)
    if not a or not b:
        return 0.0
    return SequenceMatcher(None, " ".join(sorted(a.split())), " ".join(sorted(b.split()))).ratio()


def code_customer(db: Session, note: str | None) -> tuple[Customer, str] | None:
    """Note me QR code: customer ka (nayi) ya purane khate ka. Returns (customer, code)."""
    text = re.sub(r"\s+", "", (note or "").upper())
    codes = list(dict.fromkeys(CODE_RE.findall(text)))
    if not codes:
        return None
    for c in crud.list_all(db, Customer, where=[Customer.qr_code.in_(codes)], only_active=False):
        return c, c.qr_code
    for a in crud.list_all(db, RdAccount, where=[RdAccount.qr_code.in_(codes)], only_active=False):
        return crud.get(db, Customer, a.customer_id), a.qr_code
    return None


def has_open_account(db: Session, customer_id: int) -> bool:
    return any(a.status not in BAND for a in crud.list_all(db, RdAccount, filters={"customer_id": customer_id}))


def suggest_by_name(db: Session, payer_name: str | None) -> tuple[Customer | None, float]:
    best, score = None, 0.0
    for c in crud.list_all(db, Customer):
        s = name_score(payer_name, c.name)
        if s > score:
            best, score = c, s
    return (best, score) if score >= NAME_MATCH else (None, score)


def open_claims(db: Session, amount, on: date) -> list[Visit]:
    """Vasuli wale ke 'online diya' dave jo abhi bank se nahi jude."""
    return crud.list_all(db, Visit, where=[
        Visit.result == "online", Visit.claim_status.in_(["pending", "not_found"]), Visit.amount == amount,
        Visit.visit_on >= on - timedelta(days=CLAIM_DAYS), Visit.visit_on <= on + timedelta(days=CLAIM_DAYS),
    ])


# ---------------------------------------------------------------- link (used by auto match and admin "Haan, jodo")


def manual_online(db: Session, customer_id: int, txn: BankTxn) -> tuple[Payment, object] | None:
    """Admin ki haath se daali "Online" entry (bank se nahi bani), same customer, credit ke ±2 din me, jiska
    poora paisa statement me abhi nahi mila => (entry, kitna aur milna hai). Purani pehle."""
    pays = crud.list_all(db, Payment, filters={"customer_id": customer_id, "mode": "online"}, where=[
        Payment.bank_txn_id.is_(None), Payment.received_on >= txn.txn_date - timedelta(days=CLAIM_DAYS),
        Payment.received_on <= txn.txn_date + timedelta(days=CLAIM_DAYS)], order_by=[Payment.received_on, Payment.id])
    for p in pays:
        got = crud.sum_of(db, BankTxn, "amount", filters={"payment_id": p.id}, where=[BankTxn.id != txn.id])
        if got < p.amount:
            return p, p.amount - got
    return None


def link_txn(db: Session, admin: User, txn: BankTxn, customer: Customer, *, save_payer: bool,
             note: str, reason: str | None = None) -> Payment:
    """Bank credit -> online payment of this customer. Money is already in the bank, so allocation never
    refuses (flags instead). Haath ki Online entry pehle se ho => usi me ginta hai (double nahi). Does not commit."""
    from app.routers.payments import create_payment  # here: payments router imports a lot
    from app.schemas import PaymentIn

    payment, extra = None, txn.amount
    manual = manual_online(db, customer.id, txn)
    if manual:
        payment, left = manual
        extra = max(txn.amount - left, ZERO)
        note += " · haath ki Online entry me gina"
    if extra > 0:  # nayi entry (ya haath wali se zyada aaya utna)
        body = PaymentIn(client_id=uuid.uuid5(UTR_NAMESPACE, txn.utr), customer_id=customer.id, amount=extra,
                         mode="online", received_on=txn.txn_date, reason=reason,
                         note=f"Bank UTR {txn.utr}" + (f" · {txn.payer_name}" if txn.payer_name else ""))
        out = create_payment(db, admin, body, device_id=None, save=False, never_refuse=True, from_bank=True)
        new = crud.get(db, Payment, out["id"])
        if new.bank_txn_id is None:
            crud.update(db, Payment, new.id, {"bank_txn_id": txn.id}, commit=False)
        payment = payment or new
    crud.update(db, BankTxn, txn.id, {"status": "matched", "payment_id": payment.id, "match_note": note,
                                      "suggested_customer_id": customer.id, "suggested_account_id": None},
                commit=False)
    if save_payer and txn.payer_name and txn.payer_bank and txn.payer_vpa_masked:
        key = {"payer_name": txn.payer_name, "payer_bank": txn.payer_bank, "payer_vpa_masked": txn.payer_vpa_masked}
        payer = find_payer(db, txn.payer_name, txn.payer_bank, txn.payer_vpa_masked, active_only=False)
        if payer is None:
            crud.create(db, Payer, {**key, "customer_id": customer.id}, commit=False)
        elif payer.customer_id != customer.id or not payer.active:
            crud.update(db, Payer, payer.id, {"customer_id": customer.id, "active": True}, commit=False)
    settle_claims(db, customer.id, txn)
    return payment


def release_txn(db: Session, txn: BankTxn, note: str) -> None:
    """Credit wapas "Pehchaan baaki" (entry hati / galat juda): uske dave phir pending. Does not commit."""
    for claim in crud.list_all(db, Visit, filters={"bank_txn_id": txn.id}):
        crud.update(db, Visit, claim.id, {"claim_status": "pending", "bank_txn_id": None}, commit=False)
    crud.update(db, BankTxn, txn.id, {"status": "unknown", "payment_id": None, "match_note": note[:200]},
                commit=False)


def claim_progress(db: Session, customer_id: int) -> list[tuple[Visit, object]]:
    """Customer ke khule dave (pending / not_found) + har dave ke liye uske ±2 din me kitna online paisa mila.
    Purane dave pehle — poore ho chuke (matched) dave bhi apna hissa pehle lete hain, taaki ek rupaya do dave me
    na gine (₹500 bataya, ₹300 aaya => mila 300, baaki 200)."""
    open_claims_ = crud.list_all(db, Visit, filters={"customer_id": customer_id, "result": "online"},
                                 where=[Visit.claim_status.in_(["pending", "not_found"])])
    if not open_claims_:
        return []
    low = min(c.visit_on for c in open_claims_) - timedelta(days=2 * CLAIM_DAYS)
    high = max(c.visit_on for c in open_claims_)
    claims = crud.list_all(db, Visit, filters={"customer_id": customer_id, "result": "online"},
                           where=[Visit.claim_status.in_(["pending", "not_found", "matched"]),
                                  Visit.visit_on >= low, Visit.visit_on <= high],
                           order_by=[Visit.visit_on, Visit.id])
    pays = crud.list_all(db, Payment, filters={"customer_id": customer_id, "mode": "online"},
                         where=[Payment.received_on >= low - timedelta(days=CLAIM_DAYS),
                                Payment.received_on <= high + timedelta(days=CLAIM_DAYS)],
                         order_by=[Payment.received_on, Payment.id])
    free = [[p, p.amount] for p in pays]  # [entry, kitna bacha]
    out = []
    for claim in claims:
        got = ZERO
        for item in free:
            if got >= claim.amount:
                break
            if item[1] <= 0 or abs((item[0].received_on - claim.visit_on).days) > CLAIM_DAYS:
                continue
            take = min(item[1], claim.amount - got)
            got += take
            item[1] -= take
        if claim.claim_status != "matched":
            out.append((claim, got))
    return out


def settle_claims(db: Session, customer_id: int, txn: BankTxn | None = None) -> None:
    """Collector ke "Online diya ₹X" dave: us customer ka online paisa (dave ke din ±2 din me) dave jitna ho
    gaya => matched. Kam mila => khula rehta hai (sirf bacha hua "Statement baaki" dikhta hai). Does not commit."""
    for claim, got in claim_progress(db, customer_id):
        if got >= claim.amount:
            crud.update(db, Visit, claim.id, {"claim_status": "matched", "bank_txn_id": txn.id if txn else None},
                        commit=False)


def claims_left(db: Session, customer_ids) -> list[tuple[Visit, object]]:
    """Pending dave jinka poora paisa abhi nahi mila: [(dava, kitna mila)]."""
    ids = {c for (c,) in db.execute(select(Visit.customer_id).where(
        Visit.customer_id.in_(list(customer_ids)), Visit.result == "online", Visit.claim_status == "pending")
        .distinct()).all()} if customer_ids else set()
    return [(c, got) for cid in sorted(ids) for c, got in claim_progress(db, cid)
            if c.claim_status == "pending" and got < c.amount]


# ---------------------------------------------------------------- one credit


def match_credit(db: Session, admin: User, credit: Credit, statement_id: int | None) -> str:
    """Returns: already | matched | unknown. Does not commit."""
    if crud.get_by(db, BankTxn, utr=credit.utr):
        return "already"
    txn = crud.create(db, BankTxn, {
        "bank": "HDFC", "utr": credit.utr, "amount": credit.amount, "txn_date": credit.txn_date,
        "payer_name": credit.payer_name, "payer_bank": credit.payer_bank,
        "payer_vpa_masked": credit.payer_vpa_masked, "note": (credit.note or "")[:100] or None,
        "raw_narration": credit.raw_narration, "source": "statement", "status": "unknown",
        "statement_id": statement_id,
    }, commit=False)

    if credit.payer_name:  # same date + same payer + same amount, different UTR => check karein
        twins = crud.list_all(db, BankTxn, filters={"txn_date": credit.txn_date, "amount": credit.amount},
                              where=same_payer(BankTxn, credit.payer_name, credit.payer_bank, credit.payer_vpa_masked))
        if len(twins) > 1:
            for t in twins:
                crud.update(db, BankTxn, t.id, {"possible_duplicate": True}, commit=False)

    def unknown(note: str, customer_id: int | None = None) -> str:
        crud.update(db, BankTxn, txn.id, {"match_note": note, "suggested_customer_id": customer_id,
                                          "suggested_account_id": None}, commit=False)
        return "unknown"

    def try_link(customer: Customer, note: str, save_payer: bool) -> str:
        if not has_open_account(db, customer.id):
            return unknown("Customer ke saare khate band hain", customer.id)
        try:
            with db.begin_nested():
                link_txn(db, admin, txn, customer, save_payer=save_payer, note=note)
            return "matched"
        except HTTPException as e:
            return unknown(f"Jod nahi paye: {e.detail}", customer.id)

    # 2. QR code in the note
    found = code_customer(db, credit.note)
    if found:
        return try_link(found[0], f"QR code {found[1]} se", save_payer=True)

    # 3. known payer
    if credit.payer_name and credit.payer_bank and credit.payer_vpa_masked:
        payer = find_payer(db, credit.payer_name, credit.payer_bank, credit.payer_vpa_masked, active_only=True)
        if payer:
            return try_link(crud.get(db, Customer, payer.customer_id), "Pehle se jude bhejne wale se",
                            save_payer=False)

    # 4. collector ka "online diya" dava
    claims = open_claims(db, credit.amount, credit.txn_date)
    customers = {c.customer_id for c in claims}
    if len(customers) > 1:
        return unknown(f"Is amount ke {len(customers)} customer ke dave hain — sahi customer chunein",
                       claims[0].customer_id)
    if customers:
        return try_link(crud.get(db, Customer, claims[0].customer_id), "Collector ke 'Online diya' se",
                        save_payer=True)

    # 5. pehchaan baaki + naam se sujhav
    customer, score = suggest_by_name(db, credit.payer_name)
    if customer:
        return unknown(f"Naam milta hai ({int(score * 100)}%)", customer.id)
    return unknown("Customer nahi mila")


def mark_missing_claims(db: Session, upto: date, days: int) -> int:
    """'Online diya' bataya, par statement (upto tak) me `days` din baad bhi nahi mila => not_found (alert)."""
    late = crud.list_all(db, Visit, where=[Visit.result == "online", Visit.claim_status == "pending",
                                           Visit.visit_on <= upto - timedelta(days=days)])
    late_ids, missing = {v.id for v in late}, 0
    for customer_id in {v.customer_id for v in late}:
        settle_claims(db, customer_id)  # haath ki Online entry se poora ho gaya ho to matched
        for claim, got in claim_progress(db, customer_id):
            if claim.id in late_ids and claim.claim_status == "pending":
                crud.update(db, Visit, claim.id, {"claim_status": "not_found"}, commit=False)
                missing += 1
    return missing


def bank_summary(db: Session, on: date | None) -> dict:
    """status => (ginti, ₹ jod). on = sirf us din ke credit."""
    query = select(BankTxn.status, func.count(), func.coalesce(func.sum(BankTxn.amount), 0)).group_by(BankTxn.status)
    if on:
        query = query.where(BankTxn.txn_date == on)
    return {status: (n, total) for status, n, total in db.execute(query).all()}


def bank_days(db: Session, page: int, size: int) -> dict:
    """Din wise statement credits (naye din pehle), with the 'din band' ✓ badge. Paginated."""
    from sqlalchemy import case, func

    def n(status):
        return func.count(case((BankTxn.status == status, 1)))

    total = db.scalar(select(func.count(func.distinct(BankTxn.txn_date))))
    rows = db.execute(
        select(BankTxn.txn_date, func.count(), func.sum(BankTxn.amount), n("matched"), n("not_rd"), n("unknown"))
        .group_by(BankTxn.txn_date).order_by(BankTxn.txn_date.desc()).offset((page - 1) * size).limit(size)
    ).all()
    items = [{"txn_date": d, "credits": c, "total": t, "matched": m, "not_rd": nr, "unknown": u, "din_band": u == 0}
             for d, c, t, m, nr, u in rows]
    return {"items": items, "page": page, "page_size": size, "total": total, "has_next": page * size < total}
