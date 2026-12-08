"""Reports / analytics (admin). Har function chand grouped queries chalata hai — ~300 account ke liye kaafi tez.
Dashboard paisa milne ki date (received_on) se ginta hai (root CLAUDE.md 4.2)."""
import math
from collections import defaultdict
from datetime import date, timedelta
from decimal import Decimal

from sqlalchemy import case, func, select
from sqlalchemy.orm import Session

from app import crud
from app.logic.allocation import BAND, ZERO, account_dues, account_summaries
from app.logic.dates import add_months, month_end, month_start
from app.models import Customer, Payment, RdAccount, Visit

FAR_METERS = 500  # ghar se itna door entry => "door ki entry"


def meters(lat1, lng1, lat2, lng2) -> float:
    """Do GPS points ki doori (meter)."""
    r = 6371000
    p1, p2 = math.radians(float(lat1)), math.radians(float(lat2))
    dp, dl = p2 - p1, math.radians(float(lng2) - float(lng1))
    a = math.sin(dp / 2) ** 2 + math.cos(p1) * math.cos(p2) * math.sin(dl / 2) ** 2
    return 2 * r * math.asin(math.sqrt(a))


def money_by(db: Session, key, date_from: date, date_to: date, where: list | None = None) -> dict:
    """{key: {"cash", "online", "entries"}} paisa milne ki date se."""
    rows = db.execute(
        select(key,
               func.coalesce(func.sum(case((Payment.mode == "cash", Payment.amount), else_=0)), 0),
               func.coalesce(func.sum(case((Payment.mode == "online", Payment.amount), else_=0)), 0),
               func.count())
        .where(Payment.active.is_(True), Payment.received_on >= date_from, Payment.received_on <= date_to,
               *(where or []))
        .group_by(key)
    ).all()
    return {k: {"cash": Decimal(c), "online": Decimal(o), "entries": n} for k, c, o, n in rows}


def totals(db: Session, date_from: date, date_to: date) -> dict:
    row = money_by(db, Payment.active, date_from, date_to).get(True, {"cash": ZERO, "online": ZERO, "entries": 0})
    return {**row, "total": row["cash"] + row["online"]}


def all_dues(db: Session, accounts: list[RdAccount]) -> list[dict]:
    """Chalu khaton ke due-calendar (ek baar bana ke kai range me use karo)."""
    return [account_dues(db, a) for a in accounts if a.status not in BAND and a.active]


def expected(dues_list: list[dict], date_from: date, date_to: date) -> Decimal:
    """Is range me kitna aana chahiye tha."""
    return sum((v for dues in dues_list for d, v in dues.items() if date_from <= d <= date_to), ZERO)


def daily(db: Session, date_from: date, date_to: date) -> list[dict]:
    got = money_by(db, Payment.received_on, date_from, date_to)
    out, d = [], date_to
    while d >= date_from:  # naye din pehle
        row = got.get(d, {"cash": ZERO, "online": ZERO, "entries": 0})
        out.append({"day": d, **row, "total": row["cash"] + row["online"]})
        d -= timedelta(days=1)
    return out


def monthly(db: Session, months: int, today: date) -> list[dict]:
    first = add_months(month_start(today), -(months - 1))
    month = func.date_trunc("month", Payment.received_on)
    got = {(k.date() if hasattr(k, "date") else k): v for k, v in money_by(db, month, first, today).items()}
    dues_list = all_dues(db, crud.list_all(db, RdAccount))
    out = []
    for i in range(months):
        m = add_months(month_start(today), -i)
        row = got.get(m, {"cash": ZERO, "online": ZERO, "entries": 0})
        out.append({"month": m.strftime("%Y-%m"), **row, "total": row["cash"] + row["online"],
                    "expected": expected(dues_list, m, min(month_end(m), today))})
    return out


def collector_report(db: Session, collector, date_from: date, date_to: date) -> dict:
    """Ek vasuli wala: liya, expected, gaye/chhoote customer, time farak, door ki entries."""
    customers = crud.list_all(db, Customer, filters={"collector_id": collector.id})
    ids = [c.id for c in customers]
    accounts = crud.list_all(db, RdAccount, where=[RdAccount.customer_id.in_(ids)]) if ids else []
    pays = crud.list_all(db, Payment, filters={"collected_by": collector.id}, where=[
        Payment.received_on >= date_from, Payment.received_on <= date_to])
    visits = crud.list_all(db, Visit, filters={"collector_id": collector.id}, where=[
        Visit.visit_on >= date_from, Visit.visit_on <= date_to])
    visited = {p.customer_id for p in pays} | {v.customer_id for v in visits}
    homes = {c.id: c for c in customers}
    far = 0
    for p in pays:
        home = homes.get(p.customer_id)
        if p.lat is not None and home and home.home_lat is not None:
            far += meters(p.lat, p.lng, home.home_lat, home.home_lng) > FAR_METERS
    live = [a for a in accounts if a.status not in BAND]
    dues_list = all_dues(db, live)
    due_customers = {a.customer_id for a, dues in zip(live, dues_list)
                     if any(date_from <= d <= date_to for d in dues)}
    cash = sum((p.amount for p in pays if p.mode == "cash"), ZERO)
    exp = expected(dues_list, date_from, date_to)
    return {
        "collector_id": collector.id, "collector_name": collector.name, "cash": cash, "entries": len(pays),
        "expected": exp, "percent": int(cash * 100 / exp) if exp else 0,
        "customers": len(customers), "visited": len(visited & set(ids)),
        "missed": len(due_customers - visited),
        "online_claims": sum(1 for v in visits if v.result == "online"),
        "nahi_diya": sum(1 for v in visits if v.result == "nahi_diya"),
        "time_farak": sum(1 for p in pays if "time_farak" in (p.flags or [])), "far_entries": far,
    }


def collector_day(db: Session, collector, day: date) -> list[dict]:
    """Ek din: har assigned customer — gaye ya chhoote, entry/visit, GPS doori (map ke liye)."""
    customers = crud.list_all(db, Customer, filters={"collector_id": collector.id}, order_by=Customer.name)
    ids = [c.id for c in customers]
    pays = defaultdict(list)
    for p in crud.list_all(db, Payment, filters={"collected_by": collector.id, "received_on": day}):
        pays[p.customer_id].append(p)
    visits = defaultdict(list)
    for v in crud.list_all(db, Visit, filters={"collector_id": collector.id, "visit_on": day}):
        visits[v.customer_id].append(v)
    accounts = crud.list_all(db, RdAccount, where=[RdAccount.customer_id.in_(ids)]) if ids else []
    summaries = account_summaries(db, accounts)
    due = defaultdict(lambda: ZERO)
    for a in accounts:
        if a.status not in BAND:
            due[a.customer_id] += summaries[a.id]["baaki"]
    out = []
    for c in customers:
        ps, vs = pays.get(c.id, []), visits.get(c.id, [])
        point = next(((x.lat, x.lng) for x in ps + vs if x.lat is not None), None)
        dist = None
        if point and c.home_lat is not None:
            dist = int(meters(point[0], point[1], c.home_lat, c.home_lng))
        result = "cash" if ps else (vs[0].result if vs else "chhoota")
        out.append({"customer_id": c.id, "customer_name": c.name, "result": result,
                    "cash": sum((p.amount for p in ps), ZERO), "baaki": due[c.id],
                    "lat": point[0] if point else None, "lng": point[1] if point else None,
                    "home_lat": c.home_lat, "home_lng": c.home_lng, "distance_m": dist,
                    "far": dist is not None and dist > FAR_METERS})
    return out


def flagged_count(db: Session, since: date) -> int:
    return crud.count(db, Payment, where=[Payment.flags.isnot(None), Payment.received_on >= since])


def growth(db: Session, months: int, today: date) -> list[dict]:
    accounts = crud.list_all(db, RdAccount, only_active=False)
    customers = crud.list_all(db, Customer, only_active=False)
    out = []
    for i in range(months):
        m = add_months(month_start(today), -i)
        end = month_end(m)
        out.append({
            "month": m.strftime("%Y-%m"),
            "new_accounts": sum(1 for a in accounts if month_start(a.opening_date) == m),
            "new_customers": sum(1 for c in customers if month_start(c.created_at.date()) == m),
            "running_accounts": sum(1 for a in accounts if a.opening_date <= end and a.active),
            "monthly_target": sum((a.monthly_amount for a in accounts
                                   if a.opening_date <= end and a.active and a.status not in BAND), ZERO),
        })
    return out
