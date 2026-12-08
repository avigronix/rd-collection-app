"""Small date helpers. Server stores UTC; "today" for business rules is India time."""
import calendar
from datetime import date, datetime, timedelta
from zoneinfo import ZoneInfo

INDIA = ZoneInfo("Asia/Kolkata")


def today_india() -> date:
    return datetime.now(INDIA).date()


def add_months(d: date, months: int) -> date:
    """31 Jan + 1 month = 28/29 Feb (month end is kept inside the month)."""
    month_index = d.month - 1 + months
    year = d.year + month_index // 12
    month = month_index % 12 + 1
    last_day = calendar.monthrange(year, month)[1]
    return date(year, month, min(d.day, last_day))


def month_start(d: date) -> date:
    return d.replace(day=1)


def month_end(d: date) -> date:
    return d.replace(day=calendar.monthrange(d.year, d.month)[1])


def end_of_next_month(d: date) -> date:
    """Advance limit: entry on 6 Dec -> 31 Jan."""
    return month_end(add_months(month_start(d), 1))


def month_days(d: date) -> list[date]:
    """All dates of the month of d (1 to 28/29/30/31)."""
    start = month_start(d)
    return [start + timedelta(days=i) for i in range(month_end(d).day)]


def parse_month(text: str) -> date:
    """'2026-12' -> date(2026, 12, 1)."""
    year, month = text.split("-")
    return date(int(year), int(month), 1)


def maturity_from(opening: date) -> date:
    """RD maturity = opening date + 5 years (60 months)."""
    return add_months(opening, 60)
