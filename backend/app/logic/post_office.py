"""Post Office ka hisaab (root CLAUDE.md 4.5 + owner ke niyam):

- Kisht mahina X: customer ka paisa X ke din (1 se 28/30/31) me aata hai. Owner 4-5 din ki chhoot deta hai
  (setting grace_days, default 5). Paisa us din tak poora nahi => wo mahina "late".
- Owner mahina X ki kisht agle mahine (X+1, aam taur par 13-15 tarikh) Post Office me jama karta hai => on time.
  Usse jitne mahine baad jama ho, har mahine ₹100 par ₹1 default fee (admin jama karte waqt badal sakta hai).
- Ready: agli jama na hui kisht(ein) jinka paisa poora aa gaya (aaj ke mahine tak). Kam aaya: jama ka time aa gaya
  (mahina beet gaya) par paisa poora nahi.
- Lagatar 3 mahine late => warning (4th mahine Post Office khata band kar sakta hai). Niyam sirf late_streak() me.
- Purane khate ki 'kisht pehle jama' mahine: jama maane jaate hain, late nahi.
"""
from collections import defaultdict
from datetime import date, timedelta
from decimal import Decimal

from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.logic.allocation import BAND, ZERO, due_months, grace_days
from app.logic.dates import add_months, month_end, month_start, today_india
from app.models import Allocation, Payment, PoSchedule, PoScheduleItem, RdAccount

LATE_WARNING = 3  # lagatar itne mahine late => warning
SPLIT_LIMIT = Decimal("20000")  # Agent Portal: ek reference me muldhan itne tak (default fee upar ja sakti hai)
CLOSE_AFTER = 36  # itni kisht (3 saal) => "band karwane layak" list


def ym(d: date) -> str:
    return d.strftime("%Y-%m")


def months_between(a: date, b: date) -> int:
    return (b.year - a.year) * 12 + b.month - a.month


def instalment_months(account: RdAccount) -> list[date]:
    """App wale kisht mahine (purane 'pehle jama' wale chhod ke)."""
    return [m for m in due_months(account.opening_date, account.maturity_date) if m >= month_start(account.dues_from)]


def default_fee(monthly: Decimal, months: list[date], deposit_on: date) -> Decimal:
    """₹100 par ₹1 har late mahina. Mahina X ki kisht X+1 me jama = on time."""
    late = sum(max(months_between(m, deposit_on) - 1, 0) for m in months)
    return (monthly / 100 * late).quantize(Decimal("0.01"))


def late_streak(account: RdAccount, money: dict, today: date, grace: int) -> int:
    """Pichhle beete mahino me se lagatar kitne late (aakhiri wale se peeche ki taraf).
    Late = mahine ka paisa (mahine ka aakhiri din + grace din) tak poora nahi hua."""
    streak = 0
    for m in reversed(instalment_months(account)):
        deadline = month_end(m) + timedelta(days=grace)
        if deadline >= today:
            continue  # abhi time hai
        _, complete_on = money.get(m, (ZERO, None))
        if complete_on is not None and complete_on <= deadline:
            break
        streak += 1
    return streak


# ---------------------------------------------------------------- data (few grouped queries for all accounts)


def deposited_months(db: Session, account_ids: list[int]) -> dict[int, set[date]]:
    rows = db.execute(
        select(PoScheduleItem.rd_account_id, PoScheduleItem.from_month, PoScheduleItem.months_count)
        .join(PoSchedule, PoSchedule.id == PoScheduleItem.schedule_id)
        .where(PoSchedule.active.is_(True), PoScheduleItem.rd_account_id.in_(account_ids))
    ).all()
    out: dict[int, set[date]] = defaultdict(set)
    for acc_id, from_month, count in rows:
        start = date.fromisoformat(from_month + "-01")
        out[acc_id] |= {add_months(start, i) for i in range(count)}
    return out


def month_money(db: Session, accounts: list[RdAccount], since: date) -> dict[int, dict[date, tuple]]:
    """{account: {mahina: (kitna aaya, kis din poora hua ya None)}} — paisa milne ki date ke kram se."""
    month = func.date_trunc("month", Allocation.for_date)
    rows = db.execute(
        select(Allocation.rd_account_id, month, Payment.received_on, func.sum(Allocation.amount))
        .join(Payment, Payment.id == Allocation.payment_id)
        .where(Allocation.rd_account_id.in_([a.id for a in accounts]), Allocation.for_date >= since)
        .group_by(Allocation.rd_account_id, month, Payment.received_on)
        .order_by(Allocation.rd_account_id, month, Payment.received_on)
    ).all()
    monthly = {a.id: a.monthly_amount for a in accounts}
    out: dict[int, dict[date, tuple]] = defaultdict(dict)
    for acc_id, m, received_on, amount in rows:
        m = m.date() if hasattr(m, "date") else m
        got, done = out[acc_id].get(m, (ZERO, None))
        got += amount
        if done is None and got >= monthly[acc_id]:
            done = received_on
        out[acc_id][m] = (got, done)
    return out


def po_states(db: Session, accounts: list[RdAccount], on: date | None = None) -> dict[int, dict]:
    """Har account ki Post Office haalat: agli kisht, ready mahine, kam aaya, late streak, fee."""
    on = on or today_india()
    accounts = [a for a in accounts if a.status not in BAND]
    if not accounts:
        return {}
    deposited = deposited_months(db, [a.id for a in accounts])
    nexts = {}
    for a in accounts:
        months = instalment_months(a)
        nexts[a.id] = next((m for m in months if m not in deposited.get(a.id, set())), None)
    starts = [m for m in nexts.values() if m] + [add_months(month_start(on), -6)]
    money = month_money(db, accounts, min(starts))
    grace = grace_days(db)
    current = month_start(on)
    out = {}
    for a in accounts:
        months, done = instalment_months(a), deposited.get(a.id, set())
        acc_money = money.get(a.id, {})
        ready = []
        for m in months:
            if m in done:
                continue
            if m > current or acc_money.get(m, (ZERO, None))[0] < a.monthly_amount:
                break  # kram se hi jama hoti hai
            ready.append(m)
        nxt = nexts[a.id]
        short = None
        if nxt and nxt < current and nxt not in ready:  # mahina beet gaya, jama baaki, paisa kam
            got = acc_money.get(nxt, (ZERO, None))[0]
            short = {"month": nxt, "collected": got, "short": a.monthly_amount - got}
        out[a.id] = {
            "next_month": nxt, "ready_months": ready, "short": short,
            "late_streak": late_streak(a, acc_money, on, grace),
            "default_fee": default_fee(a.monthly_amount, ready, on),
            "deposited_count": (a.old_installments or 0) + len(done),
        }
    return out


# ---------------------------------------------------------------- split (₹20,000 ke group)


def split_months(next_month: date, on: date) -> int:
    """Agli jama baaki kisht se pichhle mahine tak kitni kisht (mahina X ki kisht X+1 me jama hoti hai)."""
    return months_between(next_month, add_months(month_start(on), -1)) + 1


def split_groups(items: list[dict], limit: Decimal) -> list[list[dict]]:
    """Kam se kam group, har group me item["amount"] ka jod <= limit (bade pehle, jis group me jagah ho)."""
    groups: list[list[dict]] = []
    room: list[Decimal] = []
    for item in sorted(items, key=lambda r: (-r["amount"], r["po_account_no"])):
        for i, left in enumerate(room):
            if item["amount"] <= left:
                groups[i].append(item)
                room[i] -= item["amount"]
                break
        else:
            groups.append([item])
            room.append(limit - item["amount"])
    return groups
