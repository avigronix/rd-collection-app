"""All database tables in one file.

Every table gets: id, created_at, updated_at (updated_at is used as the sync cursor).
Money is always Numeric(12,2) (exact), never float.
Times are stored in UTC (timezone-aware).
Allowed text values (like role, mode, status) are written in the comment next to each column;
they are checked in schemas.py when data comes in.
"""
import uuid
from datetime import date, datetime
from decimal import Decimal

from sqlalchemy import (
    JSON,
    Boolean,
    Date,
    DateTime,
    ForeignKey,
    Index,
    Integer,
    Numeric,
    String,
    Text,
    UniqueConstraint,
    Uuid,
    func,
)
from sqlalchemy.orm import Mapped, mapped_column

from app.db import Base

Money = Numeric(12, 2)


class Common:
    """Columns that every table has."""

    id: Mapped[int] = mapped_column(primary_key=True)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now(), onupdate=func.now(), index=True
    )


# ---------------------------------------------------------------- users & devices


class User(Common, Base):
    __tablename__ = "users"

    name: Mapped[str] = mapped_column(String(100))
    mobile: Mapped[str] = mapped_column(String(15), unique=True)
    role: Mapped[str] = mapped_column(String(20))  # admin | collector | customer
    password_hash: Mapped[str | None] = mapped_column(String(200))  # admin / collector
    pin_hash: Mapped[str | None] = mapped_column(String(200))
    # customer role only. use_alter: users and customers point to each other (see migration)
    customer_id: Mapped[int | None] = mapped_column(
        ForeignKey("customers.id", use_alter=True, name="fk_users_customer_id")
    )
    failed_attempts: Mapped[int] = mapped_column(Integer, default=0)
    locked_until: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    active: Mapped[bool] = mapped_column(Boolean, default=True)  # False = blocked by admin
    # +1 on password reset/change => all old tokens stop working
    token_version: Mapped[int] = mapped_column(Integer, default=0, server_default="0")
    must_change_password: Mapped[bool] = mapped_column(Boolean, default=False, server_default="false")

    @property
    def pin_set(self) -> bool:
        return self.pin_hash is not None


class Device(Common, Base):
    __tablename__ = "devices"
    __table_args__ = (UniqueConstraint("user_id", "device_id"),)

    user_id: Mapped[int] = mapped_column(ForeignKey("users.id"), index=True)
    device_id: Mapped[str] = mapped_column(String(100))
    model: Mapped[str | None] = mapped_column(String(100))
    approved: Mapped[bool] = mapped_column(Boolean, default=False)
    last_seen_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    blocked: Mapped[bool] = mapped_column(Boolean, default=False)
    # set when a new phone of the same collector is approved => this phone is sync-only for 7 days
    replaced_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    # reported by the app at each sync (filled in B5)
    last_sync_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    last_receipt_no: Mapped[str | None] = mapped_column(String(30))
    pending_count: Mapped[int | None] = mapped_column(Integer)


# ---------------------------------------------------------------- customers & RD accounts


class Customer(Common, Base):
    __tablename__ = "customers"

    name: Mapped[str] = mapped_column(String(100), index=True)
    # khaali chal sakta hai: collector vasuli par baad me daal deta hai. Ek mobile = ek customer.
    mobile: Mapped[str | None] = mapped_column(String(15), unique=True)  # unique => index too
    # customer ka EK QR code (sab khaton ka). Mobile hone par banta hai; ek baar bana to kabhi nahi badalta.
    qr_code: Mapped[str | None] = mapped_column(String(8), unique=True)
    client_id: Mapped[uuid.UUID | None] = mapped_column(Uuid, unique=True)  # phone par (offline) bana customer
    village: Mapped[str | None] = mapped_column(String(100))
    address: Mapped[str | None] = mapped_column(Text)
    aadhaar_last4: Mapped[str | None] = mapped_column(String(4))
    dob: Mapped[date | None] = mapped_column(Date)  # janm tithi (client ne maangi)
    photo_url: Mapped[str | None] = mapped_column(String(300))
    collector_id: Mapped[int | None] = mapped_column(ForeignKey("users.id"), index=True)
    message_channel: Mapped[str] = mapped_column(String(10), default="whatsapp")  # whatsapp | sms
    rd_passbook_with: Mapped[str | None] = mapped_column(String(50))
    sb_status: Mapped[str | None] = mapped_column(String(50))
    sb_account_no: Mapped[str | None] = mapped_column(String(30))
    sb_passbook_with: Mapped[str | None] = mapped_column(String(50))
    notes: Mapped[str | None] = mapped_column(Text)
    # bina login khata dekhne ka link /s/<token> (sada phone wale ko SMS me). Naya token = purana link band.
    share_token: Mapped[str | None] = mapped_column(String(40), unique=True)
    active: Mapped[bool] = mapped_column(Boolean, default=True)


class RdAccount(Common, Base):
    __tablename__ = "rd_accounts"
    __table_args__ = (UniqueConstraint("customer_id", "serial_no"),)

    customer_id: Mapped[int] = mapped_column(ForeignKey("customers.id"), index=True)
    po_account_no: Mapped[str | None] = mapped_column(String(12))
    aslaas_no: Mapped[str | None] = mapped_column(String(30))
    # Post Office me khata kiske naam hai, jab customer (head, paisa dene wala) se alag ho — jaise biwi/bhai.
    # Khaali = customer ka hi naam. Label, raseed, message aur Post Office list me dikhta hai.
    holder_name: Mapped[str | None] = mapped_column(String(100))
    post_office_name: Mapped[str | None] = mapped_column(String(100))
    # purana (har khate ka) QR code, e.g. 641193R1. Naye khate me khaali — ab QR customer ka hai.
    # Purane chhape QR chalte rehte hain: is code ka paisa is customer me jata hai.
    qr_code: Mapped[str | None] = mapped_column(String(8), unique=True)
    client_id: Mapped[uuid.UUID | None] = mapped_column(Uuid, unique=True)  # phone par (offline) bana khata
    created_by: Mapped[int | None] = mapped_column(ForeignKey("users.id"))
    serial_no: Mapped[int] = mapped_column(Integer)  # 1, 2, 3... per customer (never reused)
    monthly_amount: Mapped[Decimal] = mapped_column(Money)
    daily_amount: Mapped[Decimal] = mapped_column(Money)
    opening_date: Mapped[date] = mapped_column(Date)
    maturity_date: Mapped[date | None] = mapped_column(Date)
    # app se pehle Post Office me kitni kisht jama ho chuki (purana khata). Un mahino ka due poora maana jaata hai.
    old_installments: Mapped[int] = mapped_column(Integer, default=0, server_default="0")
    status: Mapped[str] = mapped_column(String(20), default="active")
    band_on: Mapped[date | None] = mapped_column(Date)  # band (discontinued/matured/closed) kab hua: due yahin tak
    # saved status (admin ke haath se): active | discontinued | matured | closed.
    # "defaulted" is NEVER saved: it is calculated from dues when read (logic/allocation.account_summary).
    active: Mapped[bool] = mapped_column(Boolean, default=True)

    @property
    def warnings(self) -> list[str]:
        """Sirf warning, rokna nahi: roz x 30 < mahina."""
        if self.daily_amount * 30 < self.monthly_amount:
            return ["Is hisaab se mahina poora nahi hoga"]
        return []

    @property
    def dues_from(self) -> date:
        """Due kis din se: opening date, ya purane khate me 'kisht pehle jama' ke baad wale mahine ki 1 tarikh."""
        if not self.old_installments:
            return self.opening_date
        from app.logic.dates import add_months, month_start
        return add_months(month_start(self.opening_date), self.old_installments)

    @property
    def po_no_missing(self) -> bool:
        """No PO no. => not in Post Office 'Ready' list; app shows 'PO no. baaki' chip."""
        return not self.po_account_no


# ---------------------------------------------------------------- payments


class Payment(Common, Base):
    __tablename__ = "payments"
    __table_args__ = (
        Index("ix_payments_account_received", "rd_account_id", "received_on"),
        Index("ix_payments_collector_received", "collected_by", "received_on"),
    )

    client_id: Mapped[uuid.UUID] = mapped_column(Uuid, unique=True)  # made by the phone, for no-double sync
    # purani entry: ek khate ki. Nayi entry customer ki hoti hai (khaali) — paisa allocations se khaton me bat-ta hai.
    rd_account_id: Mapped[int | None] = mapped_column(ForeignKey("rd_accounts.id"))
    customer_id: Mapped[int] = mapped_column(ForeignKey("customers.id"), index=True)
    amount: Mapped[Decimal] = mapped_column(Money)
    mode: Mapped[str] = mapped_column(String(10))  # cash | online
    received_on: Mapped[date] = mapped_column(Date)  # dashboard counts by this date
    received_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    collected_by: Mapped[int | None] = mapped_column(ForeignKey("users.id"))
    device_id: Mapped[str | None] = mapped_column(String(100))
    device_time: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    server_received_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())
    receipt_no: Mapped[str | None] = mapped_column(String(30))
    # purane niyam ke column (din/mahina chunna). Ab hamesha "auto" — ek hi niyam, kuch chuna nahi jaata.
    period_mode: Mapped[str] = mapped_column(String(10), default="auto")
    period_data: Mapped[dict | None] = mapped_column(JSON)
    bank_txn_id: Mapped[int | None] = mapped_column(ForeignKey("bank_txns.id"), unique=True)
    note: Mapped[str | None] = mapped_column(Text)
    # parivaar ke khate: aaj paisa kisne diya (head ke alawa, jaise biwi). Sirf likha rehta hai — paisa FIFO se.
    paid_by_name: Mapped[str | None] = mapped_column(String(100))
    edited: Mapped[bool] = mapped_column(Boolean, default=False)
    edited_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))  # aakhri baar kab badli
    # alerts for admin, e.g. ["kisht_se_zyada", "time_farak"] (see routers/reports.py FLAG_LABELS)
    flags: Mapped[list | None] = mapped_column(JSON(none_as_null=True))
    active: Mapped[bool] = mapped_column(Boolean, default=True)


class Visit(Common, Base):
    """Vasuli wala customer ke ghar gaya, paisa nahi liya: customer ne "online (QR) diya" bataya,
    ya "nahi diya" (₹0). Cash milne par Payment banta hai, ye nahi.
    Online claim paisa NAHI hai — bank statement aane par match hota hai (status matched / not_found)."""

    __tablename__ = "visits"
    __table_args__ = (Index("ix_visits_collector_on", "collector_id", "visit_on"),)

    client_id: Mapped[uuid.UUID] = mapped_column(Uuid, unique=True)
    customer_id: Mapped[int] = mapped_column(ForeignKey("customers.id"), index=True)
    rd_account_id: Mapped[int | None] = mapped_column(ForeignKey("rd_accounts.id"), index=True)
    collector_id: Mapped[int] = mapped_column(ForeignKey("users.id"))
    result: Mapped[str] = mapped_column(String(20))  # online | nahi_diya
    amount: Mapped[Decimal | None] = mapped_column(Money)  # online: customer ne kitna bataya
    visit_on: Mapped[date] = mapped_column(Date)
    device_id: Mapped[str | None] = mapped_column(String(100))
    device_time: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    note: Mapped[str | None] = mapped_column(Text)
    claim_status: Mapped[str | None] = mapped_column(String(20))  # online: pending | matched | not_found
    bank_txn_id: Mapped[int | None] = mapped_column(ForeignKey("bank_txns.id"))
    flags: Mapped[list | None] = mapped_column(JSON(none_as_null=True))


class Allocation(Common, Base):
    """Which day (for_date) got how much from a payment."""

    __tablename__ = "allocations"
    __table_args__ = (Index("ix_allocations_account_date", "rd_account_id", "for_date"),)

    payment_id: Mapped[int] = mapped_column(ForeignKey("payments.id"), index=True)
    rd_account_id: Mapped[int] = mapped_column(ForeignKey("rd_accounts.id"))
    for_date: Mapped[date] = mapped_column(Date)
    amount: Mapped[Decimal] = mapped_column(Money)


class AuditLog(Common, Base):
    __tablename__ = "audit_log"

    user_id: Mapped[int | None] = mapped_column(ForeignKey("users.id"))
    table_name: Mapped[str] = mapped_column(String(50))
    row_id: Mapped[int] = mapped_column(Integer)
    action: Mapped[str] = mapped_column(String(20))  # create | update | delete | ...
    old_values: Mapped[dict | None] = mapped_column(JSON)
    new_values: Mapped[dict | None] = mapped_column(JSON)
    reason: Mapped[str | None] = mapped_column(Text)
    at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())


# ---------------------------------------------------------------- bank statement & matching


class Statement(Common, Base):
    """One uploaded bank statement (summary only; the file is not stored)."""

    __tablename__ = "statements"

    uploaded_by: Mapped[int] = mapped_column(ForeignKey("users.id"))
    file_name: Mapped[str] = mapped_column(String(200))
    bank: Mapped[str] = mapped_column(String(20))
    period_from: Mapped[date | None] = mapped_column(Date)
    period_to: Mapped[date | None] = mapped_column(Date)
    credits_count: Mapped[int] = mapped_column(Integer, default=0)
    credits_total: Mapped[Decimal] = mapped_column(Money, default=0)
    new_count: Mapped[int] = mapped_column(Integer, default=0)
    matched_count: Mapped[int] = mapped_column(Integer, default=0)
    unknown_count: Mapped[int] = mapped_column(Integer, default=0)


class BankTxn(Common, Base):
    """One credit row from a bank statement."""

    __tablename__ = "bank_txns"

    bank: Mapped[str] = mapped_column(String(20))
    utr: Mapped[str] = mapped_column(String(30), unique=True)  # unique => index too
    amount: Mapped[Decimal] = mapped_column(Money)
    txn_date: Mapped[date] = mapped_column(Date)
    payer_name: Mapped[str | None] = mapped_column(String(100))
    payer_bank: Mapped[str | None] = mapped_column(String(20))
    payer_vpa_masked: Mapped[str | None] = mapped_column(String(100))
    note: Mapped[str | None] = mapped_column(String(100))
    raw_narration: Mapped[str | None] = mapped_column(Text)
    source: Mapped[str] = mapped_column(String(20), default="statement")  # statement | manual | gateway
    status: Mapped[str] = mapped_column(String(20), default="unknown", index=True)  # matched | unknown | not_rd
    suggested_customer_id: Mapped[int | None] = mapped_column(ForeignKey("customers.id"))
    suggested_account_id: Mapped[int | None] = mapped_column(ForeignKey("rd_accounts.id"))
    match_note: Mapped[str | None] = mapped_column(String(200))  # kyun juda / kyun nahi, e.g. "Account band hai"
    # use_alter: payments and bank_txns point to each other, so this link is added after both tables exist
    payment_id: Mapped[int | None] = mapped_column(
        ForeignKey("payments.id", use_alter=True, name="fk_bank_txns_payment_id")
    )
    possible_duplicate: Mapped[bool] = mapped_column(Boolean, default=False)
    statement_id: Mapped[int | None] = mapped_column(ForeignKey("statements.id"))


class Payer(Common, Base):
    """A known online sender linked to a customer (for auto matching next time)."""

    __tablename__ = "payers"
    __table_args__ = (UniqueConstraint("payer_name", "payer_bank", "payer_vpa_masked"),)

    customer_id: Mapped[int] = mapped_column(ForeignKey("customers.id"), index=True)
    payer_name: Mapped[str] = mapped_column(String(100))
    payer_bank: Mapped[str] = mapped_column(String(20))
    payer_vpa_masked: Mapped[str] = mapped_column(String(100))
    active: Mapped[bool] = mapped_column(Boolean, default=True)


# ---------------------------------------------------------------- messages, handover, complaints


class Message(Common, Base):
    __tablename__ = "messages"

    customer_id: Mapped[int] = mapped_column(ForeignKey("customers.id"), index=True)
    payment_id: Mapped[int | None] = mapped_column(ForeignKey("payments.id"))
    type: Mapped[str] = mapped_column(String(30))  # paisa_jama, kam_diya, reminder, ...
    channel: Mapped[str] = mapped_column(String(10))  # whatsapp | sms
    text: Mapped[str] = mapped_column(Text)
    status: Mapped[str] = mapped_column(String(10), default="pending", index=True)  # pending | sent | skipped
    acted_by: Mapped[int | None] = mapped_column(ForeignKey("users.id"))
    acted_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))


class Handover(Common, Base):
    """Cash given by a collector to the admin. Vasuli wala maangta hai (amount); admin confirm karta hai
    kitna asal me mila (received_amount). Farak = amount - received_amount (laal dikhta hai, rok nahi)."""

    __tablename__ = "handovers"

    collector_id: Mapped[int] = mapped_column(ForeignKey("users.id"), index=True)
    amount: Mapped[Decimal] = mapped_column(Money)  # vasuli wale ne kitna diya bataya
    given_on: Mapped[date] = mapped_column(Date)
    status: Mapped[str] = mapped_column(String(20), default="pending", index=True)  # pending|confirmed|rejected
    received_amount: Mapped[Decimal | None] = mapped_column(Money)  # admin ko asal me mila
    acted_by: Mapped[int | None] = mapped_column(ForeignKey("users.id"))
    acted_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    note: Mapped[str | None] = mapped_column(Text)
    admin_note: Mapped[str | None] = mapped_column(Text)


class Complaint(Common, Base):
    """'Shikayat' from a customer."""

    __tablename__ = "complaints"

    customer_id: Mapped[int] = mapped_column(ForeignKey("customers.id"), index=True)
    payment_id: Mapped[int | None] = mapped_column(ForeignKey("payments.id"))
    text: Mapped[str] = mapped_column(Text)
    status: Mapped[str] = mapped_column(String(20), default="open", index=True)  # open | resolved
    resolved_by: Mapped[int | None] = mapped_column(ForeignKey("users.id"))
    resolved_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    reply: Mapped[str | None] = mapped_column(Text)  # admin ka jawab, customer ko dikhta hai


# ---------------------------------------------------------------- post office


class PoSchedule(Common, Base):
    """One deposit made at the Post Office (agent portal schedule)."""

    __tablename__ = "po_schedules"

    month: Mapped[str] = mapped_column(String(7))  # YYYY-MM (jis mahine jama kiya)
    reference_no: Mapped[str | None] = mapped_column(String(50))
    deposited_on: Mapped[date | None] = mapped_column(Date)
    mode: Mapped[str | None] = mapped_column(String(20))
    created_by: Mapped[int | None] = mapped_column(ForeignKey("users.id"))
    active: Mapped[bool] = mapped_column(Boolean, default=True, server_default="true")  # galti => hatao


class PoScheduleItem(Common, Base):
    __tablename__ = "po_schedule_items"

    schedule_id: Mapped[int] = mapped_column(ForeignKey("po_schedules.id"), index=True)
    rd_account_id: Mapped[int] = mapped_column(ForeignKey("rd_accounts.id"), index=True)
    from_month: Mapped[str] = mapped_column(String(7), server_default="")  # pehli kisht ka mahina YYYY-MM
    months_count: Mapped[int] = mapped_column(Integer, default=1)
    amount: Mapped[Decimal] = mapped_column(Money)
    default_fee: Mapped[Decimal] = mapped_column(Money, default=0)


# ---------------------------------------------------------------- settings


class Setting(Common, Base):
    """Admin settings: owner UPI ID, payee name, statement password (encrypted), templates..."""

    __tablename__ = "settings"

    key: Mapped[str] = mapped_column(String(50), unique=True)
    value: Mapped[str | None] = mapped_column(Text)
    is_secret: Mapped[bool] = mapped_column(Boolean, default=False)  # True => value is encrypted
