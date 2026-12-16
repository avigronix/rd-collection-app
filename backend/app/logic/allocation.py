"""Where does the money go? (root CLAUDE.md 4.2, client 11/14-12-2026)

1. DUES: each day from the opening date has a due of D (roz ka amount) until the month's dues reach
   M (monthly amount). If the due days cannot reach M (opened mid-month, February, Sundays skipped),
   the rest is the month's "shesh" and is added to the last due day of the month.
   A band account (discontinued/matured/closed) has dues only up to the day it was made band (band_on).
2. ONE RULE everywhere (cash, online, statement): an entry belongs to the CUSTOMER and fills the
   customer's days oldest first — purane baaki din -> aaj -> advance (aage ke din). With many accounts the
   days of all accounts are filled date by date (same date: older account first). No advance limit.
   Money after all instalments are full stays unallocated with flag "kisht_se_zyada" (never refused/lost).
3. Allocation is always recalculated from ALL active payments of the customer, in order of received
   date. So the result never depends on when a phone synced. Server is the source of truth.
   Because every entry fills oldest-first, the days are always "paid up to a point": the phone can show the
   same calendar from the customer's total alone (app/lib/core/hisaab.dart).

The top part has no database code (easy to test). The DB part is at the bottom.
"""
from collections import defaultdict
from dataclasses import dataclass
from datetime import date, timedelta
from decimal import Decimal

from sqlalchemy import case, func, select
from sqlalchemy.orm import Session

from app import crud
from app.logic.dates import add_months, month_end, month_start, today_india
from app.models import Allocation, Customer, Payment, RdAccount

ZERO = Decimal("0.00")


class AllocationError(ValueError):
    """Payment cannot be placed (e.g. customer has no open account). Message is shown to the user."""


@dataclass
class Pay:
    key: object  # payment id
    amount: Decimal


@dataclass
class Slot:
    """One due day of one account."""

    day: date
    account: object  # account id
    due: Decimal


# ---------------------------------------------------------------- 1. dues


def last_due_day(opening: date, maturity: date | None) -> date:
    """Dues run for the months before the maturity month (60 months for a normal RD)."""
    maturity = maturity or add_months(opening, 60)
    return month_start(maturity) - timedelta(days=1)


def make_dues(opening: date, last_day: date, monthly: Decimal, daily: Decimal,
              skip_sundays: bool = False) -> dict[date, Decimal]:
    """{day: due amount} for every due day. Days that are not due (31 Dec, skipped Sundays) are missing."""
    dues: dict[date, Decimal] = {}
    month = month_start(opening)
    while month <= last_day:
        day = max(opening, month)
        end = min(month_end(month), last_day)
        due_days = []
        while day <= end:
            if not (skip_sundays and day.weekday() == 6):
                due_days.append(day)
            day += timedelta(days=1)
        left = monthly
        for d in due_days:
            amount = min(daily, left)
            if amount <= 0:
                break
            dues[d] = amount
            left -= amount
        if left > 0 and due_days:  # month shesh -> last due day of the month
            dues[due_days[-1]] = dues.get(due_days[-1], ZERO) + left
        month = add_months(month, 1)
    return dues


# ---------------------------------------------------------------- 2. allocation

BAND = ("discontinued", "matured", "closed")  # admin ke haath se lagaye status; entry band

# flags on a payment/visit (shown in admin Alerts). Synced cash is never refused — it gets a flag.
FLAG_OVER_ALL = "kisht_se_zyada"
FLAG_ACCOUNT_BAND = "account_band"
FLAG_TIME = "time_farak"
FLAG_OLD_PHONE = "purane_phone_se"
FLAG_SCOPE = "scope_ke_bahar"
FLAG_COLLECTOR_EDIT = "collector_ne_badla"
FLAG_ONLINE_TWICE = "online_shayad_double"
FLAG_LABELS = {
    "advance_limit_se_aage": "Advance limit se aage (purana niyam)",
    FLAG_OVER_ALL: "Saari kisht se zyada paisa",
    FLAG_ACCOUNT_BAND: "Customer ke saare khate band (phone se entry)",
    FLAG_TIME: "Phone ka time galat tha",
    FLAG_OLD_PHONE: "Purane (badle gaye) phone se entry",
    FLAG_SCOPE: "Ye customer is collector ka nahi hai",
    FLAG_COLLECTOR_EDIT: "Collector ne entry badli",
    FLAG_ONLINE_TWICE: "Online shayad do baar — statement se pehle hi jud chuka (check karein)",
}


@dataclass
class Result:
    parts: dict  # {payment key: [(account, day, amount), ...]}
    extra: dict  # {payment key: money that found no due day (all instalments full)}


def make_slots(dues_by_account: list[tuple[object, dict[date, Decimal]]]) -> list[Slot]:
    """All due days of the customer, oldest first. dues_by_account must be in account order
    (older account first): same date => older account first."""
    order = {acc: i for i, (acc, _) in enumerate(dues_by_account)}
    slots = [Slot(day, acc, due) for acc, dues in dues_by_account for day, due in dues.items()]
    slots.sort(key=lambda s: (s.day, order[s.account]))
    return slots


def allocate(payments: list[Pay], slots: list[Slot]) -> Result:
    """`payments` in order (received date, id). Each payment fills the oldest unpaid days first."""
    result = Result(parts={}, extra={})
    i, used = 0, ZERO  # i = oldest slot not yet full; used = money already in slots[i]
    for p in payments:
        left = p.amount
        parts = []
        while left > 0 and i < len(slots):
            put = min(slots[i].due - used, left)
            parts.append((slots[i].account, slots[i].day, put))
            left -= put
            used += put
            if used >= slots[i].due:
                i, used = i + 1, ZERO
        result.parts[p.key] = parts
        result.extra[p.key] = left
    return result


def fill_total(slots: list[Slot], total: Decimal) -> dict[tuple, Decimal]:
    """{(account, day): paid} when `total` money has been put oldest-first (same as allocate)."""
    out = {}
    for s in slots:
        if total <= 0:
            break
        put = min(s.due, total)
        out[(s.account, s.day)] = put
        total -= put
    return out


# ---------------------------------------------------------------- 3. account summary (status is calculated, not saved)


def due_months(opening: date, maturity: date | None) -> list[date]:
    """First day of each instalment month (60 for a normal RD)."""
    months, m, last = [], month_start(opening), last_due_day(opening, maturity)
    while m <= last:
        months.append(m)
        m = add_months(m, 1)
    return months


def account_summary(opening: date, maturity: date | None, monthly: Decimal, daily: Decimal,
                    skip_sundays: bool, saved_status: str, today: date, sums: dict,
                    dues_from: date | None = None, old: int = 0, grace_days: int = 0) -> dict:
    """Everything a list/dashboard needs, from a few sums of allocations (see account_summaries()).
    Every instalment month has a target of exactly `monthly` (shesh goes to its last day).
    old = kisht pehle jama (purana khata): un mahino ka due nahi, par ginti me shamil.
    status: discontinued/matured/closed as saved by admin; otherwise 'defaulted' if a finished month
    (month end + grace_days chhoot) is short, else 'active'."""
    dues_from = dues_from or opening
    months = [m for m in due_months(opening, maturity) if m >= month_start(dues_from)]
    current = month_start(today)
    finished = sum(1 for m in months if m < current)
    grace_month = month_start(today - timedelta(days=grace_days))  # isse pehle ke mahine "late" gine jaate
    finished_for_default = sum(1 for m in months if m < grace_month)
    month_dues = {}
    if current in months:
        month_dues = make_dues(max(dues_from, current), month_end(current), monthly, daily, skip_sundays)
    due_till_today = monthly * finished + sum(v for d, v in month_dues.items() if d <= today)
    total_due = monthly * len(months)
    if saved_status in BAND:
        status = saved_status
    elif sums["before_grace"] < monthly * finished_for_default:
        status = "defaulted"
    else:
        status = "active"
    month_yog = monthly if current in months else ZERO
    return {
        "status": status,
        "baaki": max(due_till_today - sums["till_today"], ZERO),  # aaj tak ka baaki
        "today_due": month_dues.get(today, ZERO),
        "today_paid": sums["today"],
        "month_jama": sums["month"],
        "month_yog": month_yog,
        "month_shesh": max(month_yog - sums["month"], ZERO),
        "advance": sums["after_today"],
        "all_paid": sums["total"] >= total_due,
        "installments_done": f"{old + min(int(sums['total'] // monthly), len(months))}/{old + len(months)}",
        "total_jama": monthly * old + sums["total"],  # pehle ka (purana khata) + app me aaya
        "jama_app": sums["total"],  # sirf app me aaya (phone ka hisaab isi se: hisaab.dart)
    }


# ---------------------------------------------------------------- text


def rupees(amount: Decimal) -> str:
    """Indian grouping: 102300 -> '₹1,02,300'; 50.5 -> '₹50.50'."""
    amount = Decimal(amount).quantize(Decimal("0.01"))
    whole, paise = divmod(abs(amount), 1)
    digits = str(int(whole))
    if len(digits) > 3:
        head, tail = digits[:-3], digits[-3:]
        groups = []
        while len(head) > 2:
            groups.insert(0, head[-2:])
            head = head[:-2]
        if head:
            groups.insert(0, head)
        digits = ",".join(groups + [tail])
    text = f"₹{digits}" + (f".{int(paise * 100):02d}" if paise else "")
    return f"-{text}" if amount < 0 else text


def short_day(d: date) -> str:
    return f"{d.day} {d.strftime('%b')}"


def days_text(parts: list[tuple[date, Decimal]]) -> str:
    """[(12 Dec, 100), (13 Dec, 100), (14 Dec, 50)] -> '12–14 Dec ₹250'; ek din -> '12 Dec ₹100'."""
    days = sorted(d for d, _ in parts)
    total = sum((a for _, a in parts), ZERO)
    if days[0] == days[-1]:
        return f"{short_day(days[0])} {rupees(total)}"
    first = str(days[0].day) if (days[0].month, days[0].year) == (days[-1].month, days[-1].year) \
        else short_day(days[0])
    return f"{first}–{short_day(days[-1])} {rupees(total)}"


def allocation_bits(parts: list, labels: dict | None = None, extra: Decimal = ZERO) -> list[str]:
    """Har khate ka hissa alag: ['Khata 1: 12–14 Dec ₹1,000', 'Khata 2: 12–14 Dec ₹1,000'] (ek khata => bina naam)."""
    by_account: dict = defaultdict(list)
    for acc, day, part in parts:
        by_account[acc].append((day, part))
    bits = []
    for acc, rows in by_account.items():
        label = (labels or {}).get(acc)
        text = days_text(rows)
        bits.append(f"{label}: {text}" if label and len(by_account) > 1 else text)
    if extra > 0:
        bits.append(f"{rupees(extra)} kisht se zyada")
    return bits


def allocation_text(amount: Decimal, parts: list, labels: dict | None = None, extra: Decimal = ZERO) -> str:
    """parts = [(account, day, amount)]. Ek khata: '₹600 = 3–8 Dec ₹600'.
    Kai khate: '₹2,000 = Khata 1: 12–14 Dec ₹1,000 · Khata 2: 12–14 Dec ₹1,000'."""
    bits = allocation_bits(parts, labels, extra)
    return f"{rupees(amount)} = " + " · ".join(bits) if bits else rupees(amount)


# ---------------------------------------------------------------- DB part


def skip_sundays(db: Session) -> bool:
    return (crud.get_setting(db, "skip_sundays") or "").lower() == "true"


def grace_days(db: Session) -> int:
    """Mahine ke end ke baad kitne din ki chhoot (owner apni taraf se 4-5 din deta hai). Setting, default 5."""
    return int(crud.get_setting(db, "grace_days") or 5)


def account_dues(db: Session, account: RdAccount, skip: bool | None = None) -> dict[date, Decimal]:
    """Har due din. Band khata: sirf band hone ke din (band_on) tak."""
    last = last_due_day(account.opening_date, account.maturity_date)
    if account.status in BAND and account.band_on:
        last = min(last, account.band_on)
    return make_dues(account.dues_from, last, account.monthly_amount, account.daily_amount,
                     skip_sundays(db) if skip is None else skip)


def account_order(account: RdAccount):
    """Purana khata pehle (same din ke liye)."""
    return (account.opening_date, account.serial_no, account.id)


def customer_accounts(db: Session, customer_id: int) -> list[RdAccount]:
    """Customer ke saare khate (band/closed bhi — unka purana paisa wahin rehta hai), purane pehle."""
    rows = crud.list_all(db, RdAccount, filters={"customer_id": customer_id}, only_active=False)
    return sorted(rows, key=account_order)


def customer_slots(db: Session, accounts: list[RdAccount]) -> list[Slot]:
    skip = skip_sundays(db)
    return make_slots([(a.id, account_dues(db, a, skip)) for a in accounts])


def account_label(account: RdAccount) -> str:
    """Khate ka chhota naam (raseed / message): PO no. ke aakhri 4, warna purana QR code, warna Khata N.
    Khata-dharak alag ho to uska naam bhi: "RD ..0021 · Sita Devi"."""
    if account.po_account_no:
        label = f"RD ..{account.po_account_no[-4:]}"
    else:
        label = account.qr_code or f"Khata {account.serial_no}"
    return f"{label} · {account.holder_name}" if account.holder_name else label


def reallocate_customer(db: Session, customer_id: int) -> Result:
    """Recalculate allocations of ALL accounts of one customer from all its active payments and save only what
    changed. Also keeps the 'kisht_se_zyada' flag of each payment up to date. Does not commit."""
    # Lock this customer row: two entries of the same customer saved at the same moment (two phones syncing)
    # wait for each other, so each sees the other's payment. Lock ends at commit/rollback.
    # "FOR NO KEY UPDATE" (key_share=True): does not clash with the light lock that saving a payment
    # already takes on the customer (foreign key), so no deadlock.
    db.execute(select(Customer.id).where(Customer.id == customer_id).with_for_update(key_share=True))
    accounts = customer_accounts(db, customer_id)
    payments = list(db.scalars(
        select(Payment).where(Payment.customer_id == customer_id, Payment.active.is_(True))
        .order_by(Payment.received_on, Payment.id)
    ))
    result = allocate([Pay(p.id, p.amount) for p in payments], customer_slots(db, accounts))

    account_ids = [a.id for a in accounts]
    old_rows = list(db.scalars(select(Allocation).where(Allocation.rd_account_id.in_(account_ids)))) \
        if account_ids else []
    old_by_payment = defaultdict(list)
    for row in old_rows:
        old_by_payment[row.payment_id].append(row)

    for payment in payments:
        parts = sorted(result.parts[payment.id], key=lambda x: (x[1], x[0]))
        old_rows_of_payment = old_by_payment.pop(payment.id, [])
        if sorted((r.for_date, r.rd_account_id, r.amount) for r in old_rows_of_payment) != \
                sorted((d, acc, amt) for acc, d, amt in parts):
            for row in old_rows_of_payment:
                db.delete(row)
            for acc, day, amount in parts:
                db.add(Allocation(payment_id=payment.id, rd_account_id=acc, for_date=day, amount=amount))
            payment.updated_at = func.now()  # hissa badla => sync me phone ko naya hissa (shares) mile
        # allocation flag is recalculated; other flags (from sync / edit) stay
        other = [f for f in (payment.flags or []) if f not in ("advance_limit_se_aage", FLAG_OVER_ALL)]
        new_flags = other + ([FLAG_OVER_ALL] if result.extra[payment.id] > 0 else [])
        if new_flags != (payment.flags or []):
            payment.flags = new_flags or None
    for rows in old_by_payment.values():  # payments that are no longer active
        for row in rows:
            db.delete(row)
    db.flush()
    return result


def reallocate_account(db: Session, account: RdAccount) -> Result:
    """Khate me kuch badla (amount / opening / status) => us customer ka poora hisaab dobara."""
    return reallocate_customer(db, account.customer_id)


def account_summaries(db: Session, accounts: list[RdAccount]) -> dict[int, dict]:
    """{account id: summary} for many accounts with ONE query (used by lists, sync, dashboard)."""
    if not accounts:
        return {}
    today = today_india()
    current = month_start(today)
    grace = grace_days(db)
    grace_month = month_start(today - timedelta(days=grace))
    a = Allocation
    rows = db.execute(
        select(
            a.rd_account_id,
            func.coalesce(func.sum(case((a.for_date < grace_month, a.amount), else_=0)), 0),
            func.coalesce(func.sum(case((a.for_date < current, a.amount), else_=0)), 0),
            func.coalesce(func.sum(case((a.for_date <= today, a.amount), else_=0)), 0),
            func.coalesce(func.sum(case((a.for_date == today, a.amount), else_=0)), 0),
            func.coalesce(func.sum(case(((a.for_date >= current) & (a.for_date <= month_end(today)), a.amount),
                                        else_=0)), 0),
            func.coalesce(func.sum(case((a.for_date > today, a.amount), else_=0)), 0),
            func.coalesce(func.sum(a.amount), 0),
        ).where(a.rd_account_id.in_([acc.id for acc in accounts])).group_by(a.rd_account_id)
    ).all()
    zero_sums = dict(before_grace=ZERO, before_month=ZERO, till_today=ZERO, today=ZERO, month=ZERO, after_today=ZERO, total=ZERO)
    sums = {r[0]: dict(zip(zero_sums, (Decimal(x) for x in r[1:]))) for r in rows}
    skip = skip_sundays(db)
    return {
        acc.id: account_summary(acc.opening_date, acc.maturity_date, acc.monthly_amount, acc.daily_amount,
                                skip, acc.status, today, sums.get(acc.id, zero_sums),
                                dues_from=acc.dues_from, old=acc.old_installments or 0, grace_days=grace)
        for acc in accounts
    }


def claim_days(db: Session, account: RdAccount, claim: Decimal) -> dict[date, Decimal]:
    """Collector ka "Online diya" (statement baaki) is khate ke kin dino me jayega — sirf ANDAZA dikhane ke liye
    (calendar halka neela). Kuch save nahi hota; pakka tab jab bank statement aaye. Niyam wahi FIFO (4.2)."""
    if claim <= 0:
        return {}
    accounts = customer_accounts(db, account.customer_id)
    slots = customer_slots(db, accounts)
    had = db.scalar(select(func.coalesce(func.sum(Allocation.amount), 0))
                    .where(Allocation.rd_account_id.in_([a.id for a in accounts])))
    before, after = fill_total(slots, Decimal(had)), fill_total(slots, Decimal(had) + claim)
    return {day: amt - before.get((acc, day), ZERO) for (acc, day), amt in after.items()
            if acc == account.id and amt > before.get((acc, day), ZERO)}


def paid_by_day(db: Session, account_id: int, start: date, end: date) -> dict[date, Decimal]:
    rows = db.execute(
        select(Allocation.for_date, Allocation.amount)
        .where(Allocation.rd_account_id == account_id, Allocation.for_date >= start, Allocation.for_date <= end)
    ).all()
    paid: dict[date, Decimal] = defaultdict(lambda: ZERO)
    for day, amount in rows:
        paid[day] += amount
    return paid
