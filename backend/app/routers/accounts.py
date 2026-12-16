"""RD accounts. Admin: sab. Collector: apne customers ke khate dekhna + naya khata kholna."""
from decimal import Decimal

from fastapi import APIRouter, Depends, HTTPException, Query
from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app import crud
from app.auth import account_scope, customer_scope, require_role
from app.db import get_db
from app.logic.allocation import (BAND, ZERO, account_dues, account_label, account_summaries, claim_days, paid_by_day,
                                  reallocate_account)
from app.logic import messages
from app.logic.dates import maturity_from, month_days, parse_month, today_india
from app.logic.qr_code import ensure_customer_code, upi_link
from app.models import Allocation, Customer, Payment, RdAccount, User
from app.routers.payments import create_opening_payment
from app.schemas import AccountCreate, AccountOut, AccountUpdate, Money, MonthOut, MonthText, Page, PageParams, QrOut

router = APIRouter(prefix="/api/accounts", tags=["rd accounts"])
admin_only = require_role("admin")
staff = require_role("admin", "collector")

MONEY_FIELDS = {"monthly_amount", "daily_amount", "opening_date", "old_installments"}


def get_account(db: Session, account_id: int, user: User) -> RdAccount:
    """Account by id; vasuli wala ko sirf apne customer ka milega."""
    account = crud.get_or_404(db, RdAccount, account_id)
    crud.get_or_404(db, Customer, account.customer_id, filters=customer_scope(user))
    return account


def accounts_out(db: Session, accounts: list[RdAccount]) -> list[dict]:
    """Accounts + unka hisaab (status, baaki, aaj, mahina) — ek hi query se."""
    summaries = account_summaries(db, accounts)
    out = []
    for acc in accounts:
        data = AccountOut.model_validate(acc).model_dump()
        data.update(summaries[acc.id], label=account_label(acc))
        out.append(data)
    return out


def account_out(db: Session, account: RdAccount) -> dict:
    return accounts_out(db, [account])[0]


def defaulted_ids(db: Session, where: list) -> set[int]:
    """Kaun se account abhi defaulted hain (hisaab se). ~300 accounts tak seedha chal jaata hai."""
    accounts = crud.list_page(db, RdAccount, filters={"status": "active"}, where=where, page_size=100)
    ids, page = set(), 1
    while True:
        summaries = account_summaries(db, accounts["items"])
        ids |= {i for i, s in summaries.items() if s["status"] == "defaulted"}
        if not accounts["has_next"]:
            return ids
        page += 1
        accounts = crud.list_page(db, RdAccount, filters={"status": "active"}, where=where,
                                  page=page, page_size=100)


def check_amounts(monthly: Decimal, daily: Decimal) -> None:
    if daily > monthly:
        raise HTTPException(400, "Roz ka amount mahine ke amount se zyada nahi ho sakta")


@router.get("", response_model=Page[AccountOut])
def list_accounts(
    customer_id: int | None = None,
    status: str | None = Query(None, description="active | defaulted | discontinued | matured | closed"),
    search: str | None = Query(None, description="QR code ya PO account no."),
    p: PageParams = Depends(),
    user: User = Depends(staff),
    db: Session = Depends(get_db),
):
    filters = {}
    if customer_id:
        filters["customer_id"] = customer_id
    where = account_scope(user)
    if status in ("active", "defaulted"):  # ye hisaab se nikalta hai
        filters["status"] = "active"
        late = defaulted_ids(db, account_scope(user))
        where.append(RdAccount.id.in_(late) if status == "defaulted" else RdAccount.id.not_in(late))
    elif status:
        filters["status"] = status
    page = crud.list_page(db, RdAccount, filters=filters, where=where,
                          search=search, search_fields=["qr_code", "po_account_no"],
                          order_by=[RdAccount.customer_id, RdAccount.serial_no],
                          page=p.page, page_size=p.page_size)
    page["items"] = accounts_out(db, page["items"])
    return page


def create_account_row(db: Session, user: User, body: AccountCreate, customer: Customer,
                       message: bool = True) -> RdAccount:
    """Naya khata (admin, collector, ya phone se sync). Maturity khaali => opening + 5 saal.
    QR ab customer ka hai (mobile ho to abhi banta hai). opening_jama => 'Purana jama' entry.
    message=False: 'naya khata' message nahi (portal import). Does not commit."""
    if body.client_id and (old := crud.get_by(db, RdAccount, client_id=body.client_id)):
        return old  # phone ne dobara bheja
    check_amounts(body.monthly_amount, body.daily_amount)
    # serial = is customer ka agla number (band/purane account bhi gine jaate hain)
    last_serial = db.scalar(select(func.max(RdAccount.serial_no)).where(RdAccount.customer_id == customer.id))
    data = body.model_dump(exclude={"opening_jama"})
    data.update(customer_id=customer.id, serial_no=(last_serial or 0) + 1, created_by=user.id,
                maturity_date=body.maturity_date or maturity_from(body.opening_date))
    account = crud.create(db, RdAccount, data, commit=False)
    crud.add_audit(db, user_id=user.id, table_name="rd_accounts", row_id=account.id, action="create",
                   new_values=crud.audit_values(data))
    db.flush()
    ensure_customer_code(db, customer)
    if body.opening_jama and body.opening_jama > 0:
        create_opening_payment(db, user, customer, body.opening_jama, account.dues_from)
    if message:
        messages.account_message(db, account)
    return account


@router.post("", response_model=AccountOut, status_code=201)
def create_account(body: AccountCreate, user: User = Depends(staff), db: Session = Depends(get_db)):
    """Naya RD khata (admin, ya collector apne customer ka). Maturity khaali => opening + 5 saal.
    Purana khata: old_installments = Post Office me kitni kisht jama, opening_jama = is mahine ab tak ₹."""
    customer = crud.get_or_404(db, Customer, body.customer_id, filters={"active": True, **customer_scope(user)})
    account = create_account_row(db, user, body, customer)
    db.commit()
    return account_out(db, account)


@router.get("/{account_id}", response_model=AccountOut)
def get_one(account_id: int, user: User = Depends(staff), db: Session = Depends(get_db)):
    return account_out(db, get_account(db, account_id, user))


@router.patch("/{account_id}", response_model=AccountOut)
def update_account(account_id: int, body: AccountUpdate, admin: User = Depends(admin_only),
                   db: Session = Depends(get_db)):
    """Sirf jo field bhejo wahi badlega. Status: active / discontinued / matured / closed
    (defaulted apne aap hisaab se dikhta hai). Band status par entry ruk jaati hai."""
    account = crud.get_or_404(db, RdAccount, account_id)
    changes = body.model_dump(exclude_unset=True)
    if account.status == "closed" and changes.get("status") in (None, "closed") and set(changes) - {"reason"}:
        raise HTTPException(400, "Khata band (closed) hai — pehle status badlein")
    reason = changes.pop("reason", None)
    check_amounts(changes.get("monthly_amount", account.monthly_amount),
                  changes.get("daily_amount", account.daily_amount))
    for name in ("monthly_amount", "daily_amount", "opening_date", "status", "old_installments"):
        if name in changes and changes[name] is None:
            raise HTTPException(400, f"{name} khaali nahi ho sakta")
    if "status" in changes:  # closed => khata saari lists se hat jaata hai (Post Office ne band kiya)
        changes["active"] = changes["status"] != "closed"
        if changes["status"] != account.status:  # band => due isi din tak; chalu => phir se poore
            changes["band_on"] = today_india() if changes["status"] in BAND else None
    old, new = crud.changed_values(account, changes)
    if MONEY_FIELDS & new.keys() and not reason:
        raise HTTPException(400, "Amount/opening date badalne ki wajah (reason) likhein")
    crud.update(db, RdAccount, account.id, changes, commit=False)
    if MONEY_FIELDS & new.keys() or {"maturity_date", "band_on"} & new.keys():
        reallocate_account(db, account)  # roz/mahina/opening badla => hisaab dobara
    if new:
        crud.add_audit(db, user_id=admin.id, table_name="rd_accounts", row_id=account.id, action="update",
                       old_values=old, new_values=new, reason=reason)
    db.commit()
    return account_out(db, account)


@router.get("/{account_id}/qr", response_model=QrOut)
def account_qr(
    account_id: int,
    amount: Money | None = Query(None, description="Khaali = normal QR. Amount do = sirf is payment ka QR"),
    user: User = Depends(staff),
    db: Session = Depends(get_db),
):
    """Is khate ke CUSTOMER ka QR (ab ek customer = ek QR). Purane app ke liye."""
    account = get_account(db, account_id, user)
    return qr_out(db, crud.get(db, Customer, account.customer_id), amount)


def qr_out(db: Session, customer: Customer, amount=None) -> dict:
    """Customer ka QR ka UPI link (app isse QR image banati hai). Owner ki UPI ID + payee naam Settings se."""
    upi_id = crud.get_setting(db, "owner_upi_id")
    payee = crud.get_setting(db, "payee_name")
    if not upi_id or not payee:
        raise HTTPException(400, "Settings me owner ki UPI ID aur payee naam pehle daalein")
    code = ensure_customer_code(db, customer)
    if not code:
        raise HTTPException(400, "Customer ka mobile nahi hai — mobile daalte hi QR banega")
    db.commit()
    return {"code": code, "upi_link": upi_link(upi_id, payee, code, amount),
            "payee_name": payee, "upi_id": upi_id, "amount": amount}


@router.get("/{account_id}/month", response_model=MonthOut)
def account_month(account_id: int, m: MonthText | None = Query(None, description="YYYY-MM (khaali = is mahina)"),
                  user: User = Depends(staff), db: Session = Depends(get_db)):
    """Mahine ka calendar: har din ka due, aaya, status (poora/adhoora/chhoota/aage/no_due) + Jama/Yog/Shesh.
    Account page "jis din ka paisa hai" us hisaab se gina jaata hai."""
    return month_out(db, get_account(db, account_id, user), m)


def month_out(db: Session, account: RdAccount, m: str | None) -> dict:
    today = today_india()
    days = month_days(parse_month(m) if m else today)
    dues = account_dues(db, account)
    paid = paid_by_day(db, account.id, days[0], days[-1])
    received: dict = {}  # din => paisa kis-kis tareekh ko mila (8 tarikh ko 1-8 ka ek saath => sab me 8)
    for day, got_on in db.execute(
        select(Allocation.for_date, Payment.received_on).join(Payment, Payment.id == Allocation.payment_id)
        .where(Allocation.rd_account_id == account.id, Allocation.for_date >= days[0],
               Allocation.for_date <= days[-1]).distinct()
    ).all():
        received.setdefault(day, []).append(got_on)
    from app.routers.customers import claims_pending  # yahan, warna import ka gol chakkar
    online = claim_days(db, account, claims_pending(db, [account.customer_id]).get(account.customer_id, ZERO))
    out, jama, yog = [], ZERO, ZERO
    for d in days:
        due, got = dues.get(d, ZERO), paid.get(d, ZERO)
        jama += got
        yog += due
        if got > 0 and got >= due:
            status = "poora"
        elif got > 0:
            status = "adhoora"
        elif due == 0:
            status = "no_due"
        elif d < today:
            status = "chhoota"
        else:
            status = "aage"
        out.append({"date": d, "weekday": d.strftime("%A"), "due": due, "paid": got,
                    "status": status, "is_today": d == today, "received_on": sorted(received.get(d, [])),
                    "online": online.get(d, ZERO)})
    return {"rd_account_id": account.id, "month": days[0].strftime("%Y-%m"),
            "jama": jama, "yog": yog, "shesh": max(yog - jama, ZERO), "days": out,
            "online": sum((online.get(d, ZERO) for d in days), ZERO)}
