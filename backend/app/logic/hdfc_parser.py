"""HDFC statement -> transactions (see docs/BANK_FORMATS.md).

Columns: Date | Narration | Chq./Ref.No. | Value Dt | Withdrawal Amt. | Deposit Amt. | Closing Balance
- Header row is found by its TEXT, never by fixed position.
- PDF: a transaction starts with a line beginning with a date (dd/mm/yy); narration wraps to next lines;
  every page repeats the account header block (ignored). Only page 1 has the column header; later pages start
  the table after the "From : .. To : .." line. The "Narration" heading is centred, so the narration column
  is everything between the date and the Ref. column. Credit/debit: closing balance went up = credit
  (main check); column position is used only when the balance cannot tell.
- Summary on the last page (Opening Balance ... Credits ...) is used to verify the credits total.
"""
import hashlib
import re
from dataclasses import dataclass, field
from datetime import date, datetime
from decimal import Decimal, InvalidOperation

from app.logic.statement_reader import Opened, StatementError, first_lines, group_lines

DATE_RE = re.compile(r"^\d{2}/\d{2}/(\d{2}|\d{4})$")
AMOUNT_RE = re.compile(r"^-?[\d,]+\.\d{2}$")
UPI_RE = re.compile(r"^UPI-(?P<rest>.+?)-(?P<ifsc>[A-Z]{4}0[A-Z0-9]{6})-(?P<utr>\d{12})(?:-(?P<note>.*))?$")
FROM_LINE_RE = re.compile(r"^FROM\s*:")
NAME_ONLY_RE = re.compile(r"^UPI-[A-Z. ]+$")
ZERO = Decimal("0")


@dataclass
class Txn:
    date: date
    narration: str
    ref: str
    amount: Decimal
    credit: bool
    balance: Decimal | None = None


@dataclass
class Parsed:
    txns: list[Txn]
    period_from: date | None = None
    period_to: date | None = None
    warnings: list[str] = field(default_factory=list)


@dataclass
class Credit:
    """One credit, ready for bank_txns."""

    utr: str
    amount: Decimal
    txn_date: date
    payer_name: str | None
    payer_bank: str | None  # first 4 letters of IFSC, e.g. PUNB
    payer_vpa_masked: str | None
    note: str | None
    raw_narration: str


# ---------------------------------------------------------------- small helpers


def to_date(value) -> date | None:
    if isinstance(value, datetime):
        return value.date()
    if isinstance(value, date):
        return value
    text = str(value or "").strip()
    if not DATE_RE.match(text):
        return None
    fmt = "%d/%m/%y" if len(text) == 8 else "%d/%m/%Y"
    return datetime.strptime(text, fmt).date()


def to_amount(value) -> Decimal:
    if value is None or value == "":
        return ZERO
    if isinstance(value, (int, float)):
        return Decimal(str(value)).quantize(Decimal("0.01"))
    try:
        return Decimal(str(value).replace(",", "").strip() or "0").quantize(Decimal("0.01"))
    except InvalidOperation:
        return ZERO


def finish(txns: list[Txn], warnings: list[str], summary_credits: Decimal | None) -> Parsed:
    if not txns:
        raise StatementError("unknown_format", "Statement me koi transaction nahi mila")
    credits = sum((t.amount for t in txns if t.credit), ZERO)
    if summary_credits is not None and credits != summary_credits:
        warnings.append(f"Statement ke summary me credits {summary_credits}, padhe gaye {credits}. "
                        f"Kuch line chhoot sakti hai — sample file developer ko bhejein.")
    dates = [t.date for t in txns]
    return Parsed(txns=txns, period_from=min(dates), period_to=max(dates), warnings=warnings)


# ---------------------------------------------------------------- XLS / XLSX / CSV


def parse_table(rows: list[list]) -> Parsed:
    header_at, cols = None, {}
    for i, row in enumerate(rows):
        texts = [str(c or "").strip().lower() for c in row]
        if any(t == "date" for t in texts) and any("narration" in t for t in texts):
            header_at = i
            for j, t in enumerate(texts):
                for key, word in (("narration", "narration"), ("ref", "ref"), ("withdrawal", "withdrawal"),
                                  ("deposit", "deposit"), ("balance", "closing")):
                    if word in t and key not in cols:
                        cols[key] = j
                if t == "date":
                    cols["date"] = j
            break
    if header_at is None or not {"date", "narration", "deposit"} <= cols.keys():
        raise StatementError("unknown_format", "HDFC ka header (Date, Narration, Deposit) nahi mila. Pehli lines: "
                             + " / ".join(first_lines(Opened(kind="table", rows=rows))))

    txns, started = [], False
    for row in rows[header_at + 1:]:
        first = str(row[cols["date"]] if len(row) > cols["date"] else "").strip()
        if first.startswith("*"):  # row of asterisks: before data = separator, after data = end
            if started:
                break
            continue
        day = to_date(row[cols["date"]] if len(row) > cols["date"] else None)
        if day is None:
            if started and any(str(c or "").strip() for c in row):  # wrapped narration in next row
                txns[-1].narration += str(row[cols["narration"]] or "").strip()
            continue
        started = True
        get = lambda key: row[cols[key]] if key in cols and len(row) > cols[key] else None  # noqa: E731
        deposit, withdrawal = to_amount(get("deposit")), to_amount(get("withdrawal"))
        txns.append(Txn(date=day, narration=str(get("narration") or "").strip(),
                        ref=str(get("ref") or "").strip().removesuffix(".0"),
                        amount=deposit if deposit > 0 else withdrawal, credit=deposit > 0,
                        balance=to_amount(get("balance")) if get("balance") not in (None, "") else None))
    return finish(txns, [], None)


# ---------------------------------------------------------------- PDF


def _columns(line: list[dict]) -> dict | None:
    """Column x positions from the header line (found by text)."""
    found = {}
    for w in line:
        t = w["text"].lower()
        if t == "date" and "date" not in found:
            found["date"] = w
        elif t.startswith("narration"):
            found["narration"] = w
        elif t.startswith("chq") or t.startswith("ref"):
            found["ref"] = w
        elif t.startswith("value"):
            found["value"] = w
        elif t.startswith("withdrawal"):
            found["withdrawal"] = w
        elif t.startswith("deposit"):
            found["deposit"] = w
        elif t.startswith("closing"):
            found["balance"] = w
    if not {"date", "narration", "ref", "withdrawal", "deposit", "balance"} <= found.keys():
        return None
    # amount headers are 2 words ("Withdrawal Amt."): take the right edge of the word after them
    for key in ("withdrawal", "deposit", "balance"):
        idx = line.index(found[key])
        right = line[idx + 1]["x1"] if idx + 1 < len(line) and line[idx + 1]["text"].lower().startswith(
            ("amt", "balance")) else found[key]["x1"]
        found[key] = {**found[key], "right": right}
    return found


def parse_pdf(pages: list[list[dict]]) -> Parsed:
    txns: list[dict] = []
    cols = None
    opening = summary_credits = None
    in_summary = False

    for words in pages:
        on_table = False  # page header block (name, address, Page No) comes before the column header
        for line in group_lines(words):
            text = " ".join(w["text"] for w in line)
            upper = text.upper()
            header = _columns(line)
            if header:
                cols, on_table = header, True
                continue
            if cols is not None and FROM_LINE_RE.match(upper):  # later pages: table starts after this line
                on_table = True
                continue
            compact = upper.replace(" ", "")  # real PDF words come without spaces ("STATEMENTSUMMARY")
            if "STATEMENTSUMMARY" in compact or compact.startswith("OPENINGBALANCE"):
                in_summary, on_table = True, False
                continue
            if in_summary:
                nums = [to_amount(w["text"]) for w in line if AMOUNT_RE.match(w["text"]) or w["text"].isdigit()]
                if len(nums) >= 6 and opening is None:
                    opening, summary_credits = nums[0], nums[4]
                continue
            if not on_table or cols is None:
                continue
            narr_x, ref_x = cols["date"]["x1"] + 2, cols["ref"]["x0"]
            if DATE_RE.match(line[0]["text"]) and line[0]["x0"] < narr_x:
                amounts = [w for w in line if AMOUNT_RE.match(w["text"]) and w["x0"] > cols["value"]["x0"]]
                if len(amounts) < 2:
                    continue
                amount_word, balance_word = amounts[-2], amounts[-1]
                by_column = min(("withdrawal", "deposit"),
                                key=lambda k: abs(cols[k]["right"] - amount_word["x1"]))
                txns.append({
                    "date": to_date(line[0]["text"]),
                    "narration": " ".join(w["text"] for w in line[1:] if w["x0"] < ref_x - 1),
                    "ref": " ".join(w["text"] for w in line if ref_x - 1 <= w["x0"] < cols["value"]["x0"] - 1),
                    "amount": to_amount(amount_word["text"]), "balance": to_amount(balance_word["text"]),
                    "column_credit": by_column == "deposit",
                })
            elif txns and all(narr_x <= w["x0"] and w["x1"] <= ref_x + 1 for w in line):
                # wrapped narration: bank cuts at a fixed width, so join without a space -- except when only
                # "UPI-<first name>" is on the line so far (the name itself was broken at its space)
                gap = " " if NAME_ONLY_RE.match(txns[-1]["narration"]) else ""
                txns[-1]["narration"] += gap + " ".join(w["text"] for w in line)

    if cols is None:
        raise StatementError("unknown_format", "HDFC ka header (Date, Narration, Deposit) nahi mila. Pehli lines: "
                             + " / ".join(first_lines(Opened(kind="pdf", pages=pages))))
    warnings, out, prev = [], [], opening
    for t in txns:
        credit = t["column_credit"]
        if prev is not None:
            if t["balance"] - prev == t["amount"]:
                credit = True
            elif prev - t["balance"] == t["amount"]:
                credit = False
            else:
                warnings.append(f"{t['date']:%d-%m-%Y} ki ek line ka balance mel nahi khaya (column se tay kiya)")
        prev = t["balance"]
        out.append(Txn(date=t["date"], narration=t["narration"], ref=t["ref"], amount=t["amount"], credit=credit,
                       balance=t["balance"]))
    return finish(out, warnings, summary_credits)


def parse(opened: Opened) -> Parsed:
    return parse_pdf(opened.pages) if opened.kind == "pdf" else parse_table(opened.rows)


# ---------------------------------------------------------------- narration -> payer details


def credit_details(t: Txn) -> Credit:
    """UPI-<NAME>-<masked UPI ID>-<IFSC>-<UTR 12 digits>-<note>. Other credits keep ref/narration."""
    narration = re.sub(r"\s+", " ", t.narration).strip().upper()
    m = UPI_RE.match(narration)
    if m:
        rest = m["rest"]
        cut = rest.find("-*")  # masked UPI ID starts with stars; it may itself contain '-'
        if cut < 0:
            cut = rest.find("-")
        name, vpa = (rest[:cut], rest[cut + 1:]) if cut >= 0 else (rest, None)
        return Credit(utr=m["utr"], amount=t.amount, txn_date=t.date, payer_name=name.strip() or None,
                      payer_bank=m["ifsc"][:4], payer_vpa_masked=vpa, note=(m["note"] or "").strip() or None,
                      raw_narration=t.narration)
    ref = t.ref.lstrip("0")
    utr = ref if ref else "X" + hashlib.sha1(
        f"{t.date}|{narration}|{t.amount}|{t.balance}".encode()).hexdigest()[:20]
    return Credit(utr=utr[:30], amount=t.amount, txn_date=t.date, payer_name=None, payer_bank=None,
                  payer_vpa_masked=None, note=None, raw_narration=t.narration)
