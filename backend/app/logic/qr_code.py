"""QR code: ek customer = ek QR (client 11/14-12-2026). Code UPI note me jata hai; statement me isi se paisa
us customer me judta hai (uske saare khaton me, purane din pehle).

Code (8 akshar), jo pehla khaali mile:
  1. mobile ke aakhri 4 + Aadhaar ke aakhri 4        -> 66411234
  2. mobile ke aakhri 4 + PO RD no. ke aakhri 4       -> 66415678
  3. mobile ke aakhri 8                               -> 76641193
  teeno kisi aur ke hon => mobile ke aakhri 7 + letter A, B, C...  -> 7664119A
Mobile nahi => QR nahi (mobile daalte hi banta hai). Ek baar bana code kabhi apne aap nahi badalta
(chhapa hua QR chalta rahe). Purane har-khate wale code (641193R1) bhi chalte rehte hain.
"""
import string
from urllib.parse import quote

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.models import Customer, RdAccount


def candidates(mobile: str, aadhaar_last4: str | None, po_no: str | None) -> list[str]:
    """Pure rule (easy to test): codes in order of preference."""
    m = mobile[-8:]
    out = []
    if aadhaar_last4:
        out.append(m[-4:] + aadhaar_last4)
    if po_no:
        out.append(m[-4:] + po_no[-4:])
    out.append(m)
    out += [m[:7] + letter for letter in string.ascii_uppercase]
    return list(dict.fromkeys(out))


def pick_code(options: list[str], taken: set[str]) -> str:
    for code in options:
        if code not in taken:
            return code
    raise ValueError("Is mobile ke liye koi code khaali nahi")


def make_customer_code(db: Session, customer: Customer) -> str:
    """Pehla khaali code (customers + purane account codes dono me unique)."""
    po_no = db.scalar(select(RdAccount.po_account_no).where(
        RdAccount.customer_id == customer.id, RdAccount.po_account_no.isnot(None))
        .order_by(RdAccount.opening_date, RdAccount.serial_no).limit(1))
    options = candidates(customer.mobile, customer.aadhaar_last4, po_no)
    taken = set(db.scalars(select(Customer.qr_code).where(Customer.qr_code.in_(options),
                                                          Customer.id != customer.id)))
    taken |= set(db.scalars(select(RdAccount.qr_code).where(RdAccount.qr_code.in_(options))))
    return pick_code(options, taken)


def ensure_customer_code(db: Session, customer: Customer) -> str | None:
    """Customer ka QR code (na ho aur mobile ho to abhi banao). Does not commit."""
    if customer.qr_code or not customer.mobile:
        return customer.qr_code
    customer.qr_code = make_customer_code(db, customer)
    db.flush()
    return customer.qr_code


def upi_link(upi_id: str, payee_name: str, code: str, amount=None) -> str:
    """Standard UPI link: payee = owner UPI ID, note (tn) = code, amount empty unless given."""
    link = f"upi://pay?pa={quote(upi_id, safe='@')}&pn={quote(payee_name)}&tn={code}&cu=INR"
    if amount is not None:
        link += f"&am={amount:.2f}"
    return link
