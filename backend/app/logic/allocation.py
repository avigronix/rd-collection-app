"""Where does the money go? (root CLAUDE.md 4.2)

1. DUES: each day from the opening date has a due of D (roz ka amount) until the month's dues reach
   M (monthly amount). If the due days cannot reach M (opened mid-month, February, Sundays skipped),
   the rest is the month's "shesh" and is added to the last due day of the month.
2. ALLOCATION of a payment (auto): today (the day the money is for) -> previous unpaid days
   (oldest first, back to the opening date) -> next days up to the end of next month.
   More than that => refused with a clear message.
   Admin may pick dates or a month instead.
3. Allocation is always recalculated from ALL active payments of the account, in order of received
   date. So the result never depends on when a phone synced. Server is the source of truth.

The top part has no database code (easy to test). The DB part is at the bottom.
"""
from collections import defaultdict
from dataclasses import dataclass, field
from datetime import date, timedelta
from decimal import Decimal

from sqlalchemy import case, func, select
from sqlalchemy.orm import Session

from app import crud
from app.logic.dates import add_months, end_of_next_month, month_end, month_start, today_india
from app.models import Allocation, Payment, RdAccount

ZERO = Decimal("0.00")


class AllocationError(ValueError):
    """Payment cannot be placed (e.g. more than the advance limit). Message is shown to the user."""


@dataclass
class Pay:
    key: object  # payment id
    amount: Decimal
    received_on: date
    for_date: date  # the day the money is for (default = received_on)
    mode: str = "auto"  # auto | dates | month
    dates: list[date] = field(default_factory=list)
    month: date | None = None  # first day of the chosen month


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
KISHT_POORI = "Saari kisht poori — account maturity par hai"

# flags on a payment/visit (shown in admin Alerts). Synced cash is never refused — it gets a flag.
FLAG_BEYOND_LIMIT = "advance_limit_se_aage"
FLAG_OVER_ALL = "kisht_se_zyada"
FLAG_ACCOUNT_BAND = "account_band"
FLAG_TIME = "time_farak"
FLAG_OLD_PHONE = "purane_phone_se"
FLAG_SCOPE = "scope_ke_bahar"
FLAG_COLLECTOR_EDIT = "collector_ne_badla"
FLAG_LABELS = {
    FLAG_BEYOND_LIMIT: "Advance limit se aage",
    FLAG_OVER_ALL: "Saari kisht se zyada paisa",
    FLAG_ACCOUNT_BAND: "Band account me entry (phone se)",
    FLAG_TIME: "Phone ka time galat tha",
    FLAG_OLD_PHONE: "Purane (badle gaye) phone se entry",
    FLAG_SCOPE: "Ye customer is collector ka nahi hai",
    FLAG_COLLECTOR_EDIT: "Collector ne entry badli",
}


class ExtraNeedsConfirm(AllocationError):
    """Admin chose dates/month but gave more money: show where the extra goes, save only after 'Theek hai'."""

    def __init__(self, extra: Decimal):
        self.extra = extra
        super().__init__(f"{rupees(extra)} zyada hai — ye aaj / pichhle baaki / aage ke din me jayega. "
                         f"'Theek hai' dabayein (confirm_extra) ya amount/din badlein.")


@dataclass
class Result:
    parts: dict  # {payment key: [(day, amount), ...]}
    flags: dict  # {payment key: [flag, ...]}
    extra: Decimal = ZERO  # strict payment: money beyond the chosen dates/month


def allocate(payments: list[Pay], dues: dict[date, Decimal], strict_key=None,
             confirm_extra: bool = False) -> Result:
    """`payments` must be in order (received date, id).
    strict_key = the payment being saved now: if it does not fit, AllocationError.
    Older payments never fail: extra money goes further ahead (flag advance_limit_se_aage), and if
    even all instalments are full it stays on its day (flag kisht_se_zyada). Money is never lost."""
    days = sorted(dues)
    paid: dict[date, Decimal] = defaultdict(lambda: ZERO)
    first_open = 0  # index of the oldest day that may still be unpaid
    result = Result(parts={}, flags={})

    for p in payments:
        remaining = p.amount
        parts: dict[date, Decimal] = defaultdict(lambda: ZERO)
        flags = []
        strict = p.key == strict_key

        def fill(day: date):
            nonlocal remaining
            space = dues.get(day, ZERO) - paid[day]
            if space > 0 and remaining > 0:
                amount = min(space, remaining)
                paid[day] += amount
                parts[day] += amount
                remaining -= amount

        while first_open < len(days) and paid[days[first_open]] >= dues[days[first_open]]:
            first_open += 1
        if strict and first_open >= len(days):
            raise AllocationError(KISHT_POORI)

        if p.mode == "dates":
            for d in sorted(p.dates):
                fill(d)
        elif p.mode == "month":
            for d in days:
                if month_start(d) == p.month:
                    fill(d)
        if p.mode != "auto" and remaining > 0 and strict:
            if not confirm_extra:
                raise ExtraNeedsConfirm(remaining)
            result.extra = remaining

        if remaining > 0:
            fill(p.for_date)  # 1. today
            while first_open < len(days) and paid[days[first_open]] >= dues[days[first_open]]:
                first_open += 1
            i = first_open
            while remaining > 0 and i < len(days) and days[i] < p.for_date:  # 2. previous, oldest first
                fill(days[i])
                i += 1
            limit = end_of_next_month(p.received_on)
            for d in days:  # 3. advance up to end of next month
                if remaining <= 0 or d > limit:
                    break
                if d > p.for_date:
                    fill(d)
            if remaining > 0:
                room_after_limit = any(d > limit and paid[d] < dues[d] for d in days)
                if strict:
                    if not room_after_limit:
                        raise AllocationError(f"{rupees(remaining)} zyada hai — saari kisht isse poori ho jaati hai")
                    raise AllocationError(f"{rupees(remaining)} zyada hai. Advance sirf "
                                          f"{limit.strftime('%d-%m-%Y')} tak le sakte hain.")
                for d in days:  # old/synced payment: never lose money
                    if remaining <= 0:
                        break
                    if d > limit:
                        fill(d)
                flags.append(FLAG_BEYOND_LIMIT)
                if remaining > 0:
                    parts[p.for_date] += remaining
                    paid[p.for_date] += remaining
                    remaining = ZERO
                    flags.append(FLAG_OVER_ALL)

        result.parts[p.key] = sorted(parts.items())
        result.flags[p.key] = flags
    return result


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


def allocation_text(amount: Decimal, parts: list, received_on: date) -> str:
    """'₹600 = aaj ₹500 + 3 Dec ka ₹100'"""
    bits = []
    for day, part in sorted(parts, key=lambda x: (x[0] != received_on, x[0])):  # aaj pehle
        if day == received_on:
            bits.append(f"aaj {rupees(part)}")
        else:
            bits.append(f"{day.day} {day.strftime('%b')} ka {rupees(part)}")
    return f"{rupees(amount)} = " + " + ".join(bits) if bits else rupees(amount)


# ---------------------------------------------------------------- DB part


def skip_sundays(db: Session) -> bool:
    return (crud.get_setting(db, "skip_sundays") or "").lower() == "true"


def grace_days(db: Session) -> int:
    """Mahine ke end ke baad kitne din ki chhoot (owner apni taraf se 4-5 din deta hai). Setting, default 5."""
    return int(crud.get_setting(db, "grace_days") or 5)


def account_dues(db: Session, account: RdAccount) -> dict[date, Decimal]:
    return make_dues(account.dues_from, last_due_day(account.opening_date, account.maturity_date),
                     account.monthly_amount, account.daily_amount, skip_sundays(db))


def to_pay(p: Payment) -> Pay:
    data = p.period_data or {}
    return Pay(
        key=p.id, amount=p.amount, received_on=p.received_on,
        for_date=date.fromisoformat(data["for_date"]) if data.get("for_date") else p.received_on,
        mode=p.period_mode,
        dates=[date.fromisoformat(d) for d in data.get("dates", [])],
        month=date.fromisoformat(data["month"] + "-01") if data.get("month") else None,
    )


def reallocate_account(db: Session, account: RdAccount, strict_payment_id: int | None = None,
                       confirm_extra: bool = False) -> Result:
    """Recalculate allocations of one account from all its active payments and save only what changed.
    Also keeps the allocation flags of each payment up to date. Does not commit."""
    # Lock this account row: two entries of the same account saved at the same moment (two phones syncing)
    # wait for each other, so each sees the other's payment. Lock ends at commit/rollback.
    # "FOR NO KEY UPDATE" (key_share=True): does not clash with the light lock that saving a payment
    # already takes on the account (foreign key), so no deadlock.
    db.execute(select(RdAccount.id).where(RdAccount.id == account.id).with_for_update(key_share=True))
    payments = list(db.scalars(
        select(Payment).where(Payment.rd_account_id == account.id, Payment.active.is_(True))
        .order_by(Payment.received_on, Payment.id)
    ))
    dues = account_dues(db, account)
    result = allocate([to_pay(p) for p in payments], dues, strict_key=strict_payment_id,
                      confirm_extra=confirm_extra)

    old_rows = list(db.scalars(select(Allocation).where(Allocation.rd_account_id == account.id)))
    old_by_payment = defaultdict(list)
    for row in old_rows:
        old_by_payment[row.payment_id].append(row)

    for payment in payments:
        parts = result.parts[payment.id]
        old_rows_of_payment = old_by_payment.pop(payment.id, [])
        if sorted((r.for_date, r.amount) for r in old_rows_of_payment) != parts:
            for row in old_rows_of_payment:
                db.delete(row)
            for day, amount in parts:
                db.add(Allocation(payment_id=payment.id, rd_account_id=account.id, for_date=day, amount=amount))
        # allocation flags are recalculated; other flags (from sync) stay
        other = [f for f in (payment.flags or []) if f not in (FLAG_BEYOND_LIMIT, FLAG_OVER_ALL)]
        new_flags = other + result.flags[payment.id]
        if new_flags != (payment.flags or []):
            payment.flags = new_flags or None
    for rows in old_by_payment.values():  # payments that are no longer active
        for row in rows:
            db.delete(row)
    db.flush()
    return result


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


def paid_by_day(db: Session, account_id: int, start: date, end: date) -> dict[date, Decimal]:
    rows = db.execute(
        select(Allocation.for_date, Allocation.amount)
        .where(Allocation.rd_account_id == account_id, Allocation.for_date >= start, Allocation.for_date <= end)
    ).all()
    paid: dict[date, Decimal] = defaultdict(lambda: ZERO)
    for day, amount in rows:
        paid[day] += amount
    return paid
