"""QR code for each RD account (root CLAUDE.md 4.1).

Code = last 6 digits of mobile + letter + digit 1-9  ->  641193R1, 641193R2
Letter is R. If ANOTHER customer already uses a letter with the same 6 digits, the next letter: S, T, U...
After R9 the customer gets the next free letter: 641193R9 -> 641193S1 (no limit on accounts).
The code never changes by itself (even if the mobile changes). Always 8 characters, unique.
"""
from urllib.parse import quote

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.models import RdAccount

LETTERS = "RSTUVWXYZABCDEFGHIJKLMNOPQ"


def pick_code(six: str, serial_no: int, existing: dict[str, int], customer_id: int) -> str:
    """Pure rule (easy to test). existing = {code: customer_id} of all codes starting with these 6 digits."""
    digit = (serial_no - 1) % 9 + 1
    used_by_others = {code[6] for code, cust in existing.items() if cust != customer_id}
    for letter in LETTERS:
        code = f"{six}{letter}{digit}"
        if letter not in used_by_others and code not in existing:
            return code
    raise ValueError("In 6 digit ke liye koi code khaali nahi")


def make_code(db: Session, customer_id: int, mobile: str, serial_no: int) -> str:
    """Build a unique code for this customer's account number `serial_no`."""
    six = mobile[-6:]
    rows = db.execute(
        select(RdAccount.qr_code, RdAccount.customer_id).where(RdAccount.qr_code.like(f"{six}%"))
    ).all()
    return pick_code(six, serial_no, dict(rows), customer_id)


def upi_link(upi_id: str, payee_name: str, code: str, amount=None) -> str:
    """Standard UPI link: payee = owner UPI ID, note (tn) = code, amount empty unless given."""
    link = f"upi://pay?pa={quote(upi_id, safe='@')}&pn={quote(payee_name)}&tn={code}&cu=INR"
    if amount is not None:
        link += f"&am={amount:.2f}"
    return link
