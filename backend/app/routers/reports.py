"""Admin reports: Alerts, Dashboard, roz/mahine ki vasooli, har vasuli wala (+ din ka map), baaki wale (risk),
growth, audit log. Sab paginated; date range max ~3 mahine."""
from datetime import date, timedelta

from fastapi import APIRouter, Depends, HTTPException, Query
from sqlalchemy import cast, func, select
from sqlalchemy.dialects.postgresql import JSONB
from sqlalchemy.orm import Session

from app import crud
from app.auth import require_role
from app.db import get_db
from app.logic import post_office as po, reports
from app.logic.allocation import BAND, FLAG_LABELS, account_summaries
from app.logic.dates import month_start, today_india
from app.models import (AuditLog, BankTxn, Complaint, Customer, Device, Handover, Message, Payment, RdAccount,
                        User)
from app.routers.handovers import cash_rows
from app.routers.payments import with_names
from app.schemas import (AlertOut, AuditOut, BaakiRow, CollectorDayRow, CollectorReportOut, DashboardOut,
                         DayMoneyOut, GrowthRow, KhataRow, MonthMoneyOut, Page, PageParams)

router = APIRouter(prefix="/api", tags=["reports & alerts"])
admin_only = require_role("admin")
MAX_DAYS = 93


def page_of(rows: list, p: PageParams) -> dict:
    start = (p.page - 1) * p.page_size
    return {"items": rows[start:start + p.page_size], "page": p.page, "page_size": p.page_size,
            "total": len(rows), "has_next": start + p.page_size < len(rows)}


def date_range(date_from: date | None, date_to: date | None, default_days: int = 30) -> tuple[date, date]:
    date_to = date_to or today_india()
    date_from = date_from or date_to - timedelta(days=default_days - 1)
    if date_from > date_to:
        raise HTTPException(400, "date_from, date_to se pehle ho")
    if (date_to - date_from).days >= MAX_DAYS:
        raise HTTPException(400, f"Ek baar me {MAX_DAYS} din tak")
    return date_from, date_to


@router.get("/alerts", response_model=Page[AlertOut])
def alerts(
    flag: str | None = Query(None, description="Ek tarah: " + ", ".join(FLAG_LABELS)),
    p: PageParams = Depends(),
    admin: User = Depends(admin_only),
    db: Session = Depends(get_db),
):
    """Jin entries pe dhyan dena hai: advance limit se aage, band account, phone ka time galat, purana phone..."""
    where = [Payment.flags.isnot(None)]
    if flag:
        where.append(cast(Payment.flags, JSONB).contains([flag]))
    page = crud.list_page(db, Payment, where=where, order_by=[Payment.updated_at.desc(), Payment.id.desc()],
                          page=p.page, page_size=p.page_size)
    payments = with_names(db, page["items"])
    page["items"] = [{"payment": pay, "labels": [FLAG_LABELS.get(f, f) for f in pay["flags"]]} for pay in payments]
    return page


@router.get("/reports/dashboard", response_model=DashboardOut)
def dashboard(admin: User = Depends(admin_only), db: Session = Depends(get_db)):
    """Admin Home ke saare number ek call me."""
    today = today_india()
    accounts = [a for a in crud.list_all(db, RdAccount) if a.status not in BAND]
    summaries = account_summaries(db, accounts)
    states = po.po_states(db, accounts)
    sync_pending = db.scalar(select(func.coalesce(func.sum(Device.pending_count), 0)))
    return {
        "today": reports.totals(db, today, today),
        "month": reports.totals(db, month_start(today), today),
        "today_expected": sum((s["today_due"] for s in summaries.values()), 0),
        "sync_pending": sync_pending,
        "alerts_7_days": reports.flagged_count(db, today - timedelta(days=6)),
        "messages_pending": crud.count(db, Message, filters={"status": "pending"}),
        "bank_unknown": crud.count(db, BankTxn, filters={"status": "unknown"}),
        "complaints_open": crud.count(db, Complaint, filters={"status": "open"}),
        "handovers_pending": crud.count(db, Handover, filters={"status": "pending"}),
        "defaulted_accounts": sum(1 for s in summaries.values() if s["status"] == "defaulted"),
        "po_ready": sum(1 for a in accounts if states.get(a.id, {}).get("ready_months") and a.po_account_no),
    }


@router.get("/reports/daily", response_model=Page[DayMoneyOut])
def daily(date_from: date | None = None, date_to: date | None = None, p: PageParams = Depends(),
          admin: User = Depends(admin_only), db: Session = Depends(get_db)):
    """Roz ki vasooli (cash/online), naye din pehle. Default pichhle 30 din."""
    return page_of(reports.daily(db, *date_range(date_from, date_to)), p)


@router.get("/reports/monthly", response_model=Page[MonthMoneyOut])
def monthly(months: int = Query(12, ge=1, le=36), p: PageParams = Depends(), admin: User = Depends(admin_only),
            db: Session = Depends(get_db)):
    """Mahine wise vasooli + expected (kitna aana chahiye tha)."""
    return page_of(reports.monthly(db, months, today_india()), p)


@router.get("/reports/collectors", response_model=Page[CollectorReportOut])
def collectors(date_from: date | None = None, date_to: date | None = None, p: PageParams = Depends(),
               admin: User = Depends(admin_only), db: Session = Depends(get_db)):
    """Har vasuli wala: liya vs expected %, gaye/chhoote, online dava, time farak, door ki entry, haath me cash.
    Default: aaj."""
    date_from, date_to = date_range(date_from, date_to, default_days=1)
    page = crud.list_page(db, User, filters={"role": "collector"}, order_by=[User.name], page=p.page,
                          page_size=p.page_size)
    cash = {r["collector_id"]: r["cash_in_hand"] for r in cash_rows(db, page["items"])}
    page["items"] = [{**reports.collector_report(db, c, date_from, date_to), "cash_in_hand": cash[c.id]}
                     for c in page["items"]]
    return page


@router.get("/reports/collectors/{collector_id}/day", response_model=Page[CollectorDayRow])
def collector_day(collector_id: int, on: date | None = None, p: PageParams = Depends(),
                  admin: User = Depends(admin_only), db: Session = Depends(get_db)):
    """Ek din ka hisaab + map: har customer gaye/chhoote, entry ki GPS, ghar se doori (500 m se door = far)."""
    collector = crud.get_or_404(db, User, collector_id, filters={"role": "collector"})
    return page_of(reports.collector_day(db, collector, on or today_india()), p)


@router.get("/reports/baaki", response_model=Page[BaakiRow])
def baaki(collector_id: int | None = None, p: PageParams = Depends(), admin: User = Depends(admin_only),
          db: Session = Depends(get_db)):
    """Baaki wale / risk: sabse zyada baaki pehle, lagatar late mahine ke saath."""
    where = None
    if collector_id:
        where = [RdAccount.customer_id.in_(select(Customer.id).where(Customer.collector_id == collector_id))]
    accounts = [a for a in crud.list_all(db, RdAccount, where=where) if a.status not in BAND]
    summaries = account_summaries(db, accounts)
    late = [a for a in accounts if summaries[a.id]["baaki"] > 0]
    states = po.po_states(db, late)
    customers = {c.id: c for c in crud.list_all(db, Customer, filters={"id": {a.customer_id for a in late}},
                                                 only_active=False)}
    rows = [{"rd_account_id": a.id, "customer_id": a.customer_id, "customer_name": customers[a.customer_id].name,
             "mobile": customers[a.customer_id].mobile, "qr_code": a.qr_code, "status": summaries[a.id]["status"],
             "baaki": summaries[a.id]["baaki"], "late_streak": states[a.id]["late_streak"]} for a in late]
    rows.sort(key=lambda r: (-r["baaki"], r["customer_name"]))
    return page_of(rows, p)


@router.get("/reports/khata", response_model=Page[KhataRow])
def khata(state: str = Query("pending", pattern="^(pending|opened)$"), p: PageParams = Depends(),
          admin: User = Depends(admin_only), db: Session = Depends(get_db)):
    """RD / SB khata: pending = Post Office me khulna baaki (RD ka PO no. nahi, ya SB "Hai" nahi);
    opened = dono khul gaye. Band (closed) account nahi aate."""
    accounts = crud.list_all(db, RdAccount)
    customers = {c.id: c for c in crud.list_all(db, Customer, filters={"id": {a.customer_id for a in accounts}})}
    rows = []
    for a in accounts:
        c = customers.get(a.customer_id)
        if c is None:
            continue
        missing = [name for name, ok in (("RD", a.po_account_no), ("SB", c.sb_status == "Hai")) if not ok]
        if bool(missing) == (state == "pending"):
            rows.append({"rd_account_id": a.id, "customer_id": c.id, "customer_name": c.name, "mobile": c.mobile,
                         "qr_code": a.qr_code, "po_account_no": a.po_account_no, "sb_account_no": c.sb_account_no,
                         "rd_passbook_with": c.rd_passbook_with, "sb_passbook_with": c.sb_passbook_with,
                         "missing": missing})
    rows.sort(key=lambda r: (r["customer_name"].lower(), r["qr_code"]))
    return page_of(rows, p)


@router.get("/reports/growth", response_model=Page[GrowthRow])
def growth(months: int = Query(12, ge=1, le=36), p: PageParams = Depends(), admin: User = Depends(admin_only),
           db: Session = Depends(get_db)):
    """Naye account/customer har mahine, chalu khate, mahine ka kul target."""
    return page_of(reports.growth(db, months, today_india()), p)


@router.get("/reports/audit", response_model=Page[AuditOut])
def audit(table_name: str | None = None, row_id: int | None = None, user_id: int | None = None,
          date_from: date | None = None, date_to: date | None = None, p: PageParams = Depends(),
          admin: User = Depends(admin_only), db: Session = Depends(get_db)):
    """Kisne kab kya badla (purani + nayi value, wajah). table_name jaise payments, rd_accounts, settings."""
    filters = {k: v for k, v in {"table_name": table_name, "row_id": row_id, "user_id": user_id}.items() if v}
    where = []
    if date_from:
        where.append(func.date(func.timezone("Asia/Kolkata", AuditLog.at)) >= date_from)
    if date_to:
        where.append(func.date(func.timezone("Asia/Kolkata", AuditLog.at)) <= date_to)
    page = crud.list_page(db, AuditLog, filters=filters, where=where, order_by=[AuditLog.id.desc()],
                          page=p.page, page_size=p.page_size)
    names = {u.id: u.name for u in crud.list_all(db, User, filters={"id": {a.user_id for a in page["items"]}},
                                                  only_active=False)}
    page["items"] = [{**AuditOut.model_validate(a).model_dump(), "user_name": names.get(a.user_id)}
                     for a in page["items"]]
    return page
