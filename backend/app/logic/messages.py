"""Customer messages (WhatsApp/SMS phone se, bina paid API). Server text banata hai; app link kholti hai.

Templates: {naam} jaise khane bharte hain. Admin Settings me badal sakta hai (key: template_<type>).
Kab banta hai: entry (paisa_jama / kam_diya), entry edit/delete (entry_edit), naya account (naya_account),
admin "Reminder banao" (reminder). default_fee, po_jama, maturity: Post Office (B8).
"""
import re
from datetime import date
from urllib.parse import quote

from sqlalchemy.orm import Session

from app import crud
from app.auth import now_utc
from app.logic.allocation import BAND, ZERO, account_label, account_summaries, customer_accounts, rupees
from app.logic.dates import today_india
from app.logic.qr_code import ensure_customer_code
from app.models import Customer, Message, Payment, RdAccount, User

# type: (label, default text)
TEMPLATES = {
    "paisa_jama": ("Paisa jama",
                   "{naam} ji, RD me {amount} jama ({mode}), {date}. Liya: {liya}.\n{hisaab}\n"
                   "Is mahine: {mahina_jama} / {mahina_yog} · Baaki {mahina_shesh}"),
    "kam_diya": ("Kam diya",
                 "{naam} ji, RD me {amount} jama ({mode}), {date}. Liya: {liya}.\n{hisaab}\n"
                 "Aaj tak {baaki} baaki. Is mahine: {mahina_jama} / {mahina_yog}"),
    "reminder": ("Reminder",
                 "{naam} ji, aapke RD me aaj tak {baaki} baaki hai. Kripya jama karein. "
                 "QR se dein to note me {code} rahe."),
    "default_fee": ("Default fee",
                    "{naam} ji, RD A/c {code} ki {mahine} mahine ki kisht late hai. Post Office default fee "
                    "{fee} lagegi. Jaldi jama karein."),
    "po_jama": ("Post Office jama", "{naam} ji, RD A/c {code} ki {mahina} kisht Post Office me jama. Ref {ref}."),
    "naya_account": ("Naya account / QR",
                     "{naam} ji, naya RD khata khula: {code}, {monthly}/mahina ({daily}/din), {opening} se. "
                     "QR se paisa dein to note me {code} rahe."),
    "maturity": ("Maturity", "{naam} ji, RD A/c {code} {maturity} ko poora (maturity) ho raha hai. "
                             "Passbook ke saath milein."),
    "entry_edit": ("Entry badli",
                   "{naam} ji, RD ki {date} ki entry {old} se {new} ki gayi. "
                   "Is mahine: {mahina_jama} / {mahina_yog}"),
}
# app ke tabs: Sab / Jama / Reminder / Edited
GROUPS = {"jama": ["paisa_jama", "kam_diya"], "reminder": ["reminder"], "edited": ["entry_edit"],
          "post_office": ["default_fee", "po_jama", "maturity"], "account": ["naya_account"]}


# har template me chalne wale khane (account se); baaki type ke apne default text se
COMMON = ["naam", "code", "po_no", "monthly", "daily", "opening", "maturity", "mahina", "baaki", "aaj_baaki",
          "mahina_jama", "mahina_yog", "mahina_shesh"]


def allowed_placeholders(type_: str) -> list[str]:
    return sorted(set(COMMON) | set(placeholders(TEMPLATES[type_][1])))


def dmy(d: date) -> str:
    return d.strftime("%d-%m-%Y")


def template_text(db: Session, type_: str) -> str:
    return crud.get_setting(db, f"template_{type_}") or TEMPLATES[type_][1]


def placeholders(text: str) -> list[str]:
    return sorted(set(re.findall(r"\{(\w+)\}", text)))


def fill(text: str, values: dict) -> str:
    """{naam} -> value. Galat/anjaan khana jaisa hai waisa rehta hai (crash nahi)."""
    return re.sub(r"\{(\w+)\}", lambda m: str(values.get(m[1], m[0])), text)


def send_link(channel: str, mobile: str | None, text: str) -> str:
    """Mobile nahi => khaali link (app "Pehle mobile daalein" dikhati hai)."""
    if not mobile:
        return ""
    if channel == "sms":
        return f"sms:+91{mobile}?body={quote(text)}"
    return f"https://wa.me/91{mobile}?text={quote(text)}"


def account_values(db: Session, account: RdAccount, customer: Customer) -> dict:
    s = account_summaries(db, [account])[account.id]
    code = ensure_customer_code(db, customer) or account.qr_code or account_label(account)
    return {
        "naam": customer.name, "code": code, "po_no": account.po_account_no or "",
        "monthly": rupees(account.monthly_amount), "daily": rupees(account.daily_amount),
        "opening": dmy(account.opening_date), "maturity": dmy(account.maturity_date),
        "mahina": today_india().strftime("%b %Y"), "baaki": rupees(s["baaki"]),
        "aaj_baaki": rupees(max(s["today_due"] - s["today_paid"], ZERO)),
        "mahina_jama": rupees(s["month_jama"]), "mahina_yog": rupees(s["month_yog"]),
        "mahina_shesh": rupees(s["month_shesh"]),
        "_short": s["baaki"] > 0,  # aaj tak kuch baaki => "kam diya"
    }


def add_message(db: Session, customer: Customer, type_: str, values: dict, *, payment_id: int | None = None,
                sent_by: User | None = None) -> Message:
    """Pending message banao. sent_by diya => phone se turant bhej diya tha (status sent). Does not commit."""
    channel = customer.message_channel or "whatsapp"
    text = fill(template_text(db, type_), values)
    if channel == "sms":  # sada phone: poora khata dekhne ka link (bina login)
        from app.routers.share import share_url
        text += f" Khata: {share_url(db, customer)}"
    data = {"customer_id": customer.id, "payment_id": payment_id, "type": type_, "channel": channel, "text": text}
    if sent_by:
        data.update(status="sent", acted_by=sent_by.id, acted_at=now_utc())
    return crud.create(db, Message, data, commit=False)


def customer_values(db: Session, customer: Customer) -> dict:
    """Customer ke saare chalu khaton ka jod (entry / reminder message). code = customer ka QR code."""
    accounts = [a for a in customer_accounts(db, customer.id) if a.status not in BAND]
    sums = account_summaries(db, accounts)
    first = accounts[0] if accounts else None

    def total(key):
        return sum((sums[a.id][key] for a in accounts), ZERO)

    code = ensure_customer_code(db, customer) or (first and (first.qr_code or account_label(first))) or ""
    return {
        "naam": customer.name, "code": code, "po_no": ", ".join(a.po_account_no for a in accounts if a.po_account_no),
        "monthly": rupees(sum((a.monthly_amount for a in accounts), ZERO)),
        "daily": rupees(sum((a.daily_amount for a in accounts), ZERO)),
        "opening": dmy(first.opening_date) if first else "", "maturity": dmy(first.maturity_date) if first else "",
        "mahina": today_india().strftime("%b %Y"), "baaki": rupees(total("baaki")),
        "aaj_baaki": rupees(max(total("today_due") - total("today_paid"), ZERO)),
        "mahina_jama": rupees(total("month_jama")), "mahina_yog": rupees(total("month_yog")),
        "mahina_shesh": rupees(total("month_shesh")),
        "_short": total("baaki") > 0,  # aaj tak kuch baaki => "kam diya"
    }


def payment_values(db: Session, payment: Payment) -> tuple[Customer, dict]:
    customer = crud.get(db, Customer, payment.customer_id)
    liya = "Online"
    if payment.mode == "cash" and payment.collected_by:
        liya = crud.get(db, User, payment.collected_by).name
    values = customer_values(db, customer)
    from app.routers.payments import payment_bits
    from app.models import Allocation
    parts = crud.list_all(db, Allocation, filters={"payment_id": payment.id},
                          order_by=[Allocation.for_date, Allocation.rd_account_id])
    values.update(amount=rupees(payment.amount), mode="Cash" if payment.mode == "cash" else "Online",
                  date=dmy(payment.received_on), liya=liya,
                  hisaab="\n".join(payment_bits(db, payment, parts)))  # har khata alag line
    return customer, values


def payment_message(db: Session, payment: Payment, sent_by: User | None = None) -> Message:
    """Nayi entry ke baad: aaj ka due poora nahi hua (aaj ki entry) => kam_diya, warna paisa_jama."""
    customer, values = payment_values(db, payment)
    short = values.pop("_short") and payment.received_on == today_india()
    return add_message(db, customer, "kam_diya" if short else "paisa_jama", values, payment_id=payment.id,
                       sent_by=sent_by)


def payment_changed(db: Session, payment: Payment, old_amount, deleted: bool = False) -> None:
    """Admin ne entry badli/hatayi. Pehla message abhi bheja hi nahi tha => usi ka text naya (ya chhodo).
    Bhej diya tha => naya 'entry_edit' message."""
    pending = crud.list_all(db, Message, filters={"payment_id": payment.id, "status": "pending"},
                            where=[Message.type.in_(GROUPS["jama"])])
    sent = crud.count(db, Message, filters={"payment_id": payment.id, "status": "sent"})
    for m in pending:
        if deleted:
            crud.update(db, Message, m.id, {"status": "skipped"}, commit=False)
        else:
            _, values = payment_values(db, payment)
            values.pop("_short")
            crud.update(db, Message, m.id, {"text": fill(template_text(db, m.type), values)}, commit=False)
    if sent and (deleted or payment.amount != old_amount):
        customer, values = payment_values(db, payment)
        values.update(old=rupees(old_amount), new="₹0 (hata di)" if deleted else rupees(payment.amount))
        add_message(db, customer, "entry_edit", values, payment_id=payment.id)


def account_message(db: Session, account: RdAccount, type_: str = "naya_account", extra: dict | None = None) -> Message:
    """Account ka message (naya_account, po_jama, default_fee, maturity). extra = type ke apne khane."""
    customer = crud.get(db, Customer, account.customer_id)
    values = account_values(db, account, customer)
    values.pop("_short")
    values.update(extra or {})
    return add_message(db, customer, type_, values)


def make_reminders(db: Session) -> int:
    """Har customer jiske chalu khaton me aaj tak kuch baaki hai => ek reminder (sab khaton ka jod), agar us
    customer ka reminder pehle se pending nahi. Does not commit."""
    accounts = [a for a in crud.list_all(db, RdAccount) if a.status not in BAND]
    summaries = account_summaries(db, accounts)
    waiting = {m.customer_id for m in crud.list_all(db, Message, filters={"type": "reminder", "status": "pending"})}
    made = 0
    for customer_id in dict.fromkeys(a.customer_id for a in accounts if summaries[a.id]["baaki"] > 0):
        if customer_id in waiting:
            continue
        customer = crud.get(db, Customer, customer_id)
        if not customer.active:
            continue
        values = customer_values(db, customer)
        values.pop("_short")
        add_message(db, customer, "reminder", values)
        waiting.add(customer_id)
        made += 1
    return made
