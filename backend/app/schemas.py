"""All request/response shapes (Pydantic). Money goes out as a decimal string, e.g. "500.00"."""
import re
import uuid
from datetime import date, datetime
from decimal import Decimal
from typing import Annotated, Generic, Literal, TypeVar

from fastapi import Query
from pydantic import AfterValidator, BaseModel, ConfigDict, Field

T = TypeVar("T")


# ---------------------------------------------------------------- common


class Page(BaseModel, Generic[T]):
    """Shape of every list API response."""

    items: list[T]
    page: int
    page_size: int
    total: int
    has_next: bool


class PageParams:
    """?page=1&page_size=20 on every list API. Use: p: PageParams = Depends()."""

    def __init__(self, page: int = Query(1, ge=1), page_size: int = Query(20, ge=1, le=100)):
        self.page = page
        self.page_size = page_size


class ORMModel(BaseModel):
    """Base for responses built from database rows."""

    model_config = ConfigDict(from_attributes=True)


class OkOut(BaseModel):
    ok: bool = True
    message: str = ""


class HealthOut(BaseModel):
    status: str
    db: str
    server_time_utc: datetime


def clean_mobile(value: str) -> str:
    """Keep digits only; '+91 98765 43221' -> '9876543221'. Must be 10 digits."""
    digits = re.sub(r"\D", "", value or "")
    if len(digits) == 12 and digits.startswith("91"):
        digits = digits[2:]
    if len(digits) != 10:
        raise ValueError("Mobile number 10 digit ka hona chahiye")
    return digits


def check_pin(value: str) -> str:
    if not re.fullmatch(r"\d{4}", value or ""):
        raise ValueError("PIN 4 digit ka hona chahiye")
    return value


Mobile = Annotated[str, AfterValidator(clean_mobile)]
Pin = Annotated[str, AfterValidator(check_pin)]
Password = Annotated[str, Field(min_length=6, max_length=72)]


# ---------------------------------------------------------------- auth


class UserOut(ORMModel):
    id: int
    name: str
    mobile: str
    role: str
    customer_id: int | None
    pin_set: bool
    active: bool
    locked_until: datetime | None
    must_change_password: bool  # True => app pehle "naya password" screen dikhaye


class UserListOut(UserOut):
    """Admin ki users list: phone se aakhri sync + phone me kitni entry sync baaki."""

    last_sync_at: datetime | None = None
    sync_pending: int = 0


class LoginIn(BaseModel):
    """Admin / vasuli wala: mobile + password. Customer: mobile + pin."""

    mobile: Mobile
    password: str | None = None
    pin: str | None = None
    device_model: str | None = Field(None, max_length=100)


class TokenOut(BaseModel):
    access_token: str
    refresh_token: str
    token_type: str = "bearer"
    user: UserOut


class ChangePasswordIn(BaseModel):
    old_password: str
    new_password: Password


class RefreshIn(BaseModel):
    refresh_token: str


class SetPinIn(BaseModel):
    pin: Pin
    old_pin: str | None = None  # needed when a PIN is already set


class VerifyPinIn(BaseModel):
    pin: str


# ---------------------------------------------------------------- users & devices (admin)


class CollectorCreate(BaseModel):
    name: str = Field(min_length=2, max_length=100)
    mobile: Mobile
    password: Password


class ResetPasswordIn(BaseModel):
    password: Password


# ---------------------------------------------------------------- customers + RD accounts (B2)

def two_places(value: Decimal) -> Decimal:
    """Paisa hamesha 2 decimal: 300 => 300.00 (JSON me "300.00")."""
    return value.quantize(Decimal("0.01"))


Money = Annotated[Decimal, Field(gt=0, max_digits=12, decimal_places=2), AfterValidator(two_places)]  # 0 se zyada
Amount = Annotated[Decimal, Field(max_digits=12, decimal_places=2), AfterValidator(two_places)]  # 0 bhi chalega


def check_dob(value: date | None) -> date | None:
    """Janm tithi: aaj ke baad ki ya 1900 se pehle ki nahi."""
    if value is not None and not (date(1900, 1, 1) <= value <= date.today()):
        raise ValueError("Janm tithi sahi daalein")
    return value


def check_aadhaar4(value: str | None) -> str | None:
    """Sirf aakhri 4 digit (poora Aadhaar kabhi save nahi). Khaali => None."""
    if value in (None, ""):
        return None
    if not re.fullmatch(r"\d{4}", value):
        raise ValueError("Aadhaar ke aakhri 4 digit hi daalo")
    return value


def check_po_no(value: str | None) -> str | None:
    """Post Office account no.: 12 digit. Khaali => None (baad me bhar sakte hain)."""
    if value in (None, ""):
        return None
    if not re.fullmatch(r"\d{12}", value):
        raise ValueError("PO account no. 12 digit ka hona chahiye")
    return value


class CustomerBase(BaseModel):
    name: str = Field(min_length=2, max_length=100)
    mobile: Mobile | None = Field(None, description="Khaali chalega — collector baad me daal sakta hai")
    village: str | None = Field(None, max_length=100)
    address: str | None = None
    aadhaar_last4: Annotated[str | None, AfterValidator(check_aadhaar4)] = None
    dob: Annotated[date | None, AfterValidator(check_dob)] = None  # janm tithi
    photo_url: str | None = Field(None, max_length=300)
    collector_id: int | None = None
    message_channel: Literal["whatsapp", "sms"] = "whatsapp"
    rd_passbook_with: str | None = Field(None, max_length=50)
    sb_status: str | None = Field(None, max_length=50)
    sb_account_no: str | None = Field(None, max_length=30)
    sb_passbook_with: str | None = Field(None, max_length=50)
    notes: str | None = None


class CustomerCreate(CustomerBase):
    client_id: uuid.UUID | None = Field(None, description="Phone par (bina net) bana customer: same id = ek hi")


class CustomerUpdate(CustomerBase):
    """Send only the fields you want to change."""

    name: str | None = Field(None, min_length=2, max_length=100)
    message_channel: Literal["whatsapp", "sms"] | None = None


class CustomerMobileIn(BaseModel):
    """Collector vasuli par mobile daale (sirf jab khaali ho). Admin kabhi bhi badal sakta hai (PATCH)."""

    mobile: Mobile


class CustomerListItem(ORMModel):
    id: int
    name: str
    mobile: str | None
    qr_code: str | None = None  # customer ka QR code (mobile aane par banta hai)
    village: str | None
    collector_id: int | None
    message_channel: str
    active: bool


class CustomerPinIn(BaseModel):
    pin: Pin


# ---------------------------------------------------------------- RD accounts

SavedStatus = Literal["active", "discontinued", "matured", "closed"]


class AccountCreate(BaseModel):
    customer_id: int
    po_account_no: Annotated[str | None, AfterValidator(check_po_no)] = None
    aslaas_no: str | None = Field(None, max_length=30)
    holder_name: str | None = Field(None, max_length=100, description="Khata-dharak (PO me jiske naam). Khaali = "
                                                                       "customer ka naam")
    post_office_name: str | None = Field(None, max_length=100)
    monthly_amount: Money
    daily_amount: Money
    opening_date: date
    maturity_date: date | None = None  # empty => opening date + 5 years
    old_installments: int = Field(0, ge=0, le=59, description="Post Office me kitni kisht jama hai (purana khata): "
                                                                "un mahino ka due nahi")
    opening_jama: Amount | None = Field(None, ge=0, description="Purana khata: chal rahe mahine me ab tak kitna "
                                                                "jama (₹). Utna 'Purana jama' entry se bhar jata hai")
    client_id: uuid.UUID | None = Field(None, description="Phone par (bina net) bana khata: same id = ek hi")


class AccountUpdate(BaseModel):
    """Send only the fields you want to change. QR code is never changed here."""

    po_account_no: Annotated[str | None, AfterValidator(check_po_no)] = None
    aslaas_no: str | None = Field(None, max_length=30)
    holder_name: str | None = Field(None, max_length=100)
    post_office_name: str | None = Field(None, max_length=100)
    monthly_amount: Money | None = None
    daily_amount: Money | None = None
    opening_date: date | None = None
    maturity_date: date | None = None
    old_installments: int | None = Field(None, ge=0, le=59, description="Kisht pehle jama (purana khata)")
    status: SavedStatus | None = Field(None, description="'defaulted' apne aap hisaab se aata hai. 'closed' => "
                                                         "khata saari lists se hat jaata hai (data rehta hai)")
    reason: str | None = Field(None, description="Kyun badla (audit log me jayega)")


class AccountOut(ORMModel):
    id: int
    customer_id: int
    po_account_no: str | None
    po_no_missing: bool
    aslaas_no: str | None
    holder_name: str | None
    post_office_name: str | None
    qr_code: str | None  # purana har-khate wala code (naye khate me khaali)
    label: str = ""  # chhota naam: "RD ..1234" / purana code / "Khata 2" (+ " · khata-dharak")
    serial_no: int
    monthly_amount: Decimal
    daily_amount: Decimal
    opening_date: date
    maturity_date: date | None
    old_installments: int = 0  # app se pehle jama kisht
    dues_from: date  # due is din se (opening, ya purane khate me pehli baaki kisht ka mahina)
    status: str  # active | defaulted (hisaab se) | discontinued | matured | closed
    band_on: date | None = None  # band kab hua (due yahin tak)
    created_by: int | None = None
    active: bool = True  # false = closed/hataya: phone se hata do
    warnings: list[str] = []
    # hisaab (aaj tak) — har baar padhte waqt nikalta hai
    baaki: Decimal = Decimal("0")
    today_due: Decimal = Decimal("0")
    today_paid: Decimal = Decimal("0")
    month_jama: Decimal = Decimal("0")
    month_yog: Decimal = Decimal("0")
    month_shesh: Decimal = Decimal("0")
    advance: Decimal = Decimal("0")
    all_paid: bool = False
    installments_done: str = ""  # "23/60" (pehle ki kisht bhi gini)
    total_jama: Decimal = Decimal("0")  # pehle ka + app me aaya
    jama_app: Decimal = Decimal("0")  # sirf app me aaya (phone ka offline hisaab isi se)


class CustomerDetail(CustomerListItem):
    address: str | None
    dob: date | None = None
    aadhaar_last4: str | None
    photo_url: str | None
    collector_name: str | None = None
    rd_passbook_with: str | None
    sb_status: str | None
    sb_account_no: str | None
    sb_passbook_with: str | None
    notes: str | None
    login_enabled: bool = False  # customer ka PIN set hai ya nahi
    khata_url: str | None = None  # bina login khata link (bana ho tab)
    claims_pending: Decimal = Decimal("0")  # collector: "Online diya" — statement aana baaki
    accounts: list[AccountOut] = []


class QrOut(BaseModel):
    code: str
    upi_link: str
    payee_name: str
    upi_id: str
    amount: Decimal | None = None


# ---------------------------------------------------------------- payments

MonthText = Annotated[str, Field(pattern=r"^\d{4}-(0[1-9]|1[0-2])$", examples=["2026-12"])]


class PaymentIn(BaseModel):
    """Nayi entry — CUSTOMER ki (uske saare khaton me purane din pehle bharti hai). Collector: sirf cash, aaj ki
    date. Admin: date, cash/online, collector. Purana phone rd_account_id bheje to usi ka customer maana jata hai."""

    client_id: uuid.UUID = Field(default_factory=uuid.uuid4, description="Phone banata hai; same id = same entry")
    customer_id: int | None = None
    customer_client_id: uuid.UUID | None = Field(None, description="Phone par bina net bana customer (sync)")
    rd_account_id: int | None = Field(None, description="Purane app ke liye: is khate ka customer")
    amount: Money
    mode: Literal["cash", "online"] = "cash"
    received_on: date | None = Field(None, description="Paisa kab mila (khaali = aaj). Collector: hamesha aaj")
    collected_by: int | None = Field(None, description="Admin: kis collector ne liya (khaali = khud)")
    reason: str | None = None
    receipt_no: str | None = Field(None, max_length=30)
    device_time: datetime | None = None
    note: str | None = None
    paid_by_name: str | None = Field(None, max_length=100, description="Parivaar: aaj paisa kisne diya (khaali = "
                                                                       "customer khud). Sirf likha rehta hai")
    message_sent: bool = Field(False, description="Raseed screen se WhatsApp/SMS bhej diya => 'Message baaki' me nahi")


class PaymentEdit(BaseModel):
    """Sirf jo field bhejo wahi badlega. Wajah zaroori (app me dropdown). Collector: sirf amount."""

    amount: Money | None = None
    mode: Literal["cash", "online"] | None = None
    received_on: date | None = None
    collected_by: int | None = None
    note: str | None = None
    paid_by_name: str | None = Field(None, max_length=100, description="Paisa kisne diya")
    reason: str = Field(min_length=3, description="Kyun badla")


class AllocationOut(ORMModel):
    rd_account_id: int
    for_date: date
    amount: Decimal


class PaymentOut(ORMModel):
    id: int
    client_id: uuid.UUID
    rd_account_id: int | None  # purani entry; nayi customer ki (khaali)
    customer_id: int
    amount: Decimal
    mode: str
    received_on: date
    collected_by: int | None
    collector_name: str | None = None  # online => "Online"
    receipt_no: str | None
    period_mode: str
    period_data: dict | None
    note: str | None
    paid_by_name: str | None = None  # parivaar: kisne diya (khaali = customer khud)
    edited: bool
    edited_at: datetime | None = None
    flags: list[str] | None = None
    active: bool
    device_time: datetime | None
    server_received_at: datetime
    updated_at: datetime
    account_amount: Decimal | None = None  # khate ki list me: is entry ka kitna is khate me gaya
    shares: dict[int, Decimal] = {}  # {khata id: kitna gaya} — khata page par "is khate me ₹X"


class PaymentDetail(PaymentOut):
    allocations: list[AllocationOut] = []
    allocation_text: str = ""
    already_saved: bool = False  # same client_id pehle aa chuka tha


class PaymentHistoryRow(BaseModel):
    """Entry ki history: kisne, kab, pehle kya tha, ab kya hai, kyun."""

    at: datetime
    user_name: str | None
    action: str  # create | update | delete
    old_values: dict | None
    new_values: dict | None
    reason: str | None


class DayOut(BaseModel):
    date: date
    weekday: str  # Monday ... Sunday
    due: Decimal
    paid: Decimal
    status: str  # poora | adhoora | chhoota | aage | no_due
    is_today: bool
    received_on: list[date] = []  # is din ka paisa kis tareekh ko mila
    online: Decimal = Decimal("0")  # "Online diya" (statement baaki) ka andaza — pakka nahi, baaki kam nahi hota


class MonthOut(BaseModel):
    rd_account_id: int
    month: str
    jama: Decimal  # is mahine ke dino me aaya
    yog: Decimal  # is mahine ka target
    shesh: Decimal  # yog - jama
    days: list[DayOut]
    online: Decimal = Decimal("0")  # is mahine ke dino me statement baaki online ka andaza


# ---------------------------------------------------------------- visits (online bataya / nahi diya)


class VisitIn(BaseModel):
    client_id: uuid.UUID = Field(default_factory=uuid.uuid4)
    customer_id: int
    rd_account_id: int | None = Field(None, description="Purana app; ab dava customer ka hota hai")
    result: Literal["online", "nahi_diya"]
    amount: Money | None = Field(None, description="Online: customer ne kitna bataya")
    visit_on: date | None = Field(None, description="Khaali = aaj")
    device_time: datetime | None = None
    note: str | None = Field(None, max_length=300, description="Jaise: ghar band, baad me dega")


class VisitOut(ORMModel):
    id: int
    client_id: uuid.UUID
    customer_id: int
    rd_account_id: int | None
    collector_id: int
    result: str
    amount: Decimal | None
    visit_on: date
    note: str | None
    claim_status: str | None
    flags: list[str] | None
    created_at: datetime
    already_saved: bool = False
    mila: Decimal | None = None  # online dava: statement me ab tak kitna mila (list me)
    customer_name: str | None = None
    collector_name: str | None = None


# ---------------------------------------------------------------- sync


class SyncItem(BaseModel):
    client_id: uuid.UUID
    # customer = naya customer (+ khate) bina net; account = naya khata; customer_mobile = mobile daala;
    # customer_location = purane phone se (ab GPS nahi — chupchap ok)
    type: Literal["payment", "visit", "customer", "account", "customer_mobile", "customer_location"]
    data: dict
    device_time: datetime | None = None


class SyncPushIn(BaseModel):
    device_now: datetime = Field(description="Phone ki abhi ki ghadi (time farak check)")
    pending_count: int | None = Field(None, ge=0, description="Is push ke baad phone me kitni baaki")
    last_receipt_no: str | None = Field(None, max_length=30)
    items: list[SyncItem] = Field(default_factory=list, max_length=100)


class SyncItemResult(BaseModel):
    client_id: uuid.UUID
    ok: bool
    retry: bool = False  # true => phone entry rakhe aur agli sync me dobara bheje (data galat nahi hai)
    server_id: int | None = None
    error: str | None = None
    flags: list[str] | None = None


class SyncPushOut(BaseModel):
    results: list[SyncItemResult]
    server_time: datetime


class CustomerSync(ORMModel):
    id: int
    client_id: uuid.UUID | None = None
    name: str
    mobile: str | None
    qr_code: str | None = None
    village: str | None
    address: str | None
    dob: date | None = None
    photo_url: str | None
    collector_id: int | None
    collector_name: str | None = None
    khata_url: str | None = None  # SMS message me judta hai (link bana ho tab)
    message_channel: str
    aadhaar_last4: str | None = None
    rd_passbook_with: str | None = None
    sb_status: str | None = None
    sb_account_no: str | None = None
    sb_passbook_with: str | None = None
    notes: str | None = None
    active: bool
    updated_at: datetime


class SyncPullOut(BaseModel):
    payments: list[PaymentOut]
    has_more: bool  # true => dobara bulao, after=next_after ke saath
    next_after: str | None = None
    # neeche wale sirf aakhri page (has_more=false) par aate hain
    cursor: str | None = None  # agli baar since=cursor
    customers: list[CustomerSync] = []
    accounts: list[AccountOut] = []
    visits: list[VisitOut] = []
    scope_customer_ids: list[int] | None = None  # phone me sirf yahi customer rakho (baaki hatao)
    templates: dict[str, str] = {}  # paisa_jama / kam_diya: phone bina net message bana sake
    skip_sundays: bool = False  # phone ka offline hisaab isi se
    claims: dict[int, Decimal] = {}  # customer id => "Online diya" jo statement me aana baaki
    server_time: datetime


class AlertOut(BaseModel):
    payment: PaymentOut
    labels: list[str]  # Hinglish, jaise "Collector ne entry badli"


# ---------------------------------------------------------------- bank statement (B6)


class UploadOut(BaseModel):
    statement_id: int
    period_from: date | None
    period_to: date | None
    credits_count: int  # statement ke saare credit
    credits_total: Amount
    new_count: int  # naye (pehle nahi the)
    already_count: int  # pehle se the (UTR same) => chhod diye
    matched_count: int  # apne aap jud gaye
    unknown_count: int  # "Pehchaan baaki"
    duplicate_count: int  # "check karein"
    claims_not_found: int  # vasuli wale ne "online diya" bataya, bank me nahi mila
    warnings: list[str] = []
    message: str


class StatementOut(ORMModel):
    id: int
    file_name: str
    bank: str
    period_from: date | None
    period_to: date | None
    credits_count: int
    credits_total: Amount
    new_count: int
    matched_count: int
    unknown_count: int
    created_at: datetime


class BankTxnOut(ORMModel):
    id: int
    utr: str
    amount: Money
    txn_date: date
    payer_name: str | None
    payer_bank: str | None
    payer_vpa_masked: str | None
    note: str | None
    status: str  # matched | unknown | not_rd
    match_note: str | None
    possible_duplicate: bool
    payment_id: int | None
    suggested_customer_id: int | None
    suggested_account_id: int | None
    customer_name: str | None = None  # matched: jis customer me gaya; unknown: sujhav
    account_code: str | None = None


class LinkIn(BaseModel):
    customer_id: int | None = None
    rd_account_id: int | None = Field(None, description="Purana app: is khate ka customer")
    save_payer: bool = Field(True, description="Agli baar is bhejne wale ka paisa apne aap isi customer me")
    reason: str | None = Field(None, description="Band account me jodna ho to wajah zaroori")


class UndoIn(BaseModel):
    reason: str = Field(min_length=3)
    forget_payer: bool = Field(False, description="Bhejne wala galat customer se juda tha => bhool jao")


class TabSumOut(BaseModel):
    count: int
    amount: Amount


class BankSummaryOut(BaseModel):
    """Online aaya ki upar wali patti: har tab ki ginti + ₹ rakam."""

    unknown: TabSumOut
    matched: TabSumOut
    not_rd: TabSumOut


class BankDayOut(BaseModel):
    """Ek din ke statement credit. din_band = sab credit jud gaye ya 'RD nahi' (sirf ✓ badge)."""

    txn_date: date
    credits: int
    total: Amount
    matched: int
    not_rd: int
    unknown: int
    din_band: bool


class PayerOut(ORMModel):
    id: int
    customer_id: int
    customer_name: str | None = None
    payer_name: str
    payer_bank: str
    payer_vpa_masked: str


# ---------------------------------------------------------------- messages (B7)


class MessageOut(ORMModel):
    id: int
    customer_id: int
    customer_name: str | None = None
    mobile: str | None = None  # khaali => link nahi (pehle mobile daalein)
    payment_id: int | None
    type: str
    type_label: str = ""
    channel: str  # whatsapp | sms
    text: str
    status: str  # pending | sent | skipped
    link: str = ""  # app ye link kholti hai (WhatsApp / SMS app me text bhara hua)
    created_at: datetime
    acted_at: datetime | None


class MessageCountsOut(BaseModel):
    """Tabs: Sab / Jama / Reminder / Edited ... (sirf pending gine)."""

    sab: int
    jama: int
    reminder: int
    edited: int
    post_office: int
    account: int


class CountOut(BaseModel):
    count: int
    message: str


# ---------------------------------------------------------------- handover (B7)


class HandoverIn(BaseModel):
    amount: Money = Field(description="0 se zyada")
    note: str | None = Field(None, max_length=300)
    collector_id: int | None = Field(None, description="Sirf admin: kis collector se liya (turant confirm)")
    received_amount: Amount | None = Field(None, description="Sirf admin: asal me kitna mila (khaali = amount). "
                                                             "Kam mila => farak laal")


class HandoverConfirmIn(BaseModel):
    received_amount: Amount = Field(description="Asal me kitna mila (farak ho to laal dikhega)")
    admin_note: str | None = Field(None, max_length=300)


class HandoverRejectIn(BaseModel):
    admin_note: str = Field(min_length=3, max_length=300)


class HandoverOut(ORMModel):
    id: int
    collector_id: int
    collector_name: str | None = None
    amount: Money
    given_on: date
    status: str  # pending | confirmed | rejected
    received_amount: Amount | None
    farak: Amount | None = None  # amount - received_amount (0 se alag => laal)
    note: str | None
    admin_note: str | None
    created_at: datetime
    acted_at: datetime | None


class CashOut(BaseModel):
    """Vasuli wale ke haath me cash = uski saari cash entry − admin ne confirm kiya hua."""

    collector_id: int
    collector_name: str
    today_cash: Amount  # aaj liya (paisa milne ki date se)
    total_cash: Amount
    handed_over: Amount  # admin ne confirm kiya
    pending_handover: Amount  # maanga, admin ka confirm baaki
    cash_in_hand: Amount


# ---------------------------------------------------------------- customer app + shikayat (B7)


class ComplaintIn(BaseModel):
    text: str = Field(min_length=3, max_length=1000)
    payment_id: int | None = Field(None, description="Kisi ek entry ke baare me ho to")


class ComplaintReplyIn(BaseModel):
    reply: str = Field(min_length=2, max_length=1000)


class ComplaintOut(ORMModel):
    id: int
    customer_id: int
    customer_name: str | None = None
    payment_id: int | None
    text: str
    status: str  # open | resolved
    reply: str | None
    created_at: datetime
    resolved_at: datetime | None
    reply_link: str | None = None  # admin: jawab WhatsApp/SMS se bhejne ka link


class MyPaymentOut(BaseModel):
    """Customer ko dikhne wali entry (kisne li, kab, cash/online, Edited)."""

    id: int
    rd_account_id: int | None
    amount: Money
    mode: str
    received_on: date
    collector_name: str | None
    receipt_no: str | None
    edited: bool


class MeOut(BaseModel):
    name: str
    mobile: str | None
    qr_code: str | None = None
    village: str | None
    claims_pending: Decimal = Decimal("0")
    accounts: list[AccountOut]


# ---------------------------------------------------------------- settings (B7)


class TemplateOut(BaseModel):
    type: str
    label: str
    text: str
    default_text: str
    is_default: bool
    placeholders: list[str]  # jaise naam, code, amount — text me {naam} likhein


class SettingsOut(BaseModel):
    owner_upi_id: str | None
    payee_name: str | None
    statement_password_saved: bool  # password kabhi wapas nahi dikhaya jaata
    skip_sundays: bool
    claim_alert_days: int
    grace_days: int  # mahine ke end ke baad chhoot (din) — iske baad hi "defaulted"/late
    time_alert_on: bool
    time_alert_minutes: int
    templates: list[TemplateOut]


class SettingsIn(BaseModel):
    """Sirf jo bhejo wahi badlega."""

    owner_upi_id: str | None = Field(None, pattern=r"^[A-Za-z0-9.\-_]{2,256}@[A-Za-z0-9]{2,64}$",
                                     examples=["owner@hdfcbank"])
    payee_name: str | None = Field(None, min_length=2, max_length=50)
    statement_password: str | None = Field(None, max_length=100, description="Khaali string = hata do")
    skip_sundays: bool | None = Field(None, description="Badalne par saare account ka hisaab dobara chalta hai")
    claim_alert_days: int | None = Field(None, ge=1, le=30)
    grace_days: int | None = Field(None, ge=0, le=15)
    time_alert_on: bool | None = None
    time_alert_minutes: int | None = Field(None, ge=1, le=1440)
    templates: dict[str, str | None] | None = Field(None, description="{type: text}; null = default wapas")


# ---------------------------------------------------------------- post office (B8)


class PoRow(BaseModel):
    """Agent Portal list ki ek line (PO account no. ke kram me)."""

    rd_account_id: int
    customer_name: str
    qr_code: str | None
    po_account_no: str | None
    aslaas_no: str | None
    post_office_name: str | None
    from_month: str  # YYYY-MM
    months_count: int
    amount: Amount
    default_fee: Amount


class PoReadyOut(Page[PoRow]):
    total_amount: Amount
    total_fee: Amount
    po_no_missing: int  # ready hain par PO no. nahi — list me nahi aaye ("PO no. baaki")


class PoShortRow(BaseModel):
    rd_account_id: int
    customer_name: str
    qr_code: str | None
    po_account_no: str | None
    month: str  # YYYY-MM
    collected: Amount
    short: Amount


class PoWarningRow(BaseModel):
    rd_account_id: int
    customer_name: str
    qr_code: str | None
    po_account_no: str | None
    late_streak: int  # lagatar kitne mahine late
    message: str


class PoClosingRow(BaseModel):
    rd_account_id: int
    customer_name: str
    qr_code: str | None
    po_account_no: str | None
    installments_done: str
    maturity_date: date | None
    reason: str  # "3 saal poore — band karwa sakte hain" / "Maturity 30 din me"


class DepositItemIn(BaseModel):
    rd_account_id: int
    months_count: int = Field(1, ge=1, le=12)
    default_fee: Amount | None = Field(None, description="Khaali = apne aap (₹100 par ₹1 har late mahina)")


class DepositIn(BaseModel):
    deposited_on: date | None = Field(None, description="Khaali = aaj")
    reference_no: str = Field(min_length=2, max_length=50, description="Agent Portal ka ref / schedule no.")
    mode: str | None = Field(None, max_length=20, description="cash / DOP / ...")
    items: list[DepositItemIn] = Field(min_length=1, max_length=300)


class DepositItemOut(BaseModel):
    rd_account_id: int
    customer_name: str | None = None
    po_account_no: str | None = None
    from_month: str
    months_count: int
    amount: Amount
    default_fee: Amount


class DepositOut(ORMModel):
    id: int
    month: str
    reference_no: str | None
    deposited_on: date | None
    mode: str | None
    active: bool
    items_count: int = 0
    total_amount: Amount = Decimal("0")
    total_fee: Amount = Decimal("0")
    items: list[DepositItemOut] = []
    created_at: datetime


class SplitRow(BaseModel):
    """Split ke liye ek khata: agli jama na hui kisht se. months = kitne mahine (pichhle mahine wale me badal
    sakte hain)."""

    rd_account_id: int
    customer_name: str
    po_account_no: str
    aslaas_no: str | None
    monthly_amount: Amount
    from_month: str  # agli jama baaki kisht (YYYY-MM)
    months: int  # sujhav: pichhle mahine tak ki saari baaki kisht (kam se kam 1)
    overdue: bool  # due date is mahine se pehle ki => "kitne mahine" box


class SplitItemIn(BaseModel):
    rd_account_id: int
    months: int = Field(1, ge=1, le=12)


class SplitIn(BaseModel):
    items: list[SplitItemIn] = Field(min_length=1, max_length=500)
    on: date | None = Field(None, description="Jama ki date (fee isi se). Khaali = aaj")


class SplitGroupItem(BaseModel):
    rd_account_id: int
    customer_name: str
    po_account_no: str
    aslaas_no: str | None
    from_month: str
    months: int
    amount: Amount  # muldhan (mahine x kisht)
    default_fee: Amount


class SplitGroup(BaseModel):
    no: int
    items: list[SplitGroupItem]
    amount: Amount  # muldhan jod (max 20,000)
    default_fee: Amount  # fee upar ja sakti hai
    total: Amount


class SplitOut(BaseModel):
    groups: list[SplitGroup]
    limit: Amount
    total_amount: Amount
    total_fee: Amount


class PoMessageIn(BaseModel):
    rd_account_id: int
    type: Literal["default_fee", "maturity"]


# ---------------------------------------------------------------- reports (B8)


class MoneyTotals(BaseModel):
    cash: Amount
    online: Amount
    total: Amount
    entries: int


class DashboardOut(BaseModel):
    """Admin Home. Paisa milne ki date se."""

    today: MoneyTotals
    month: MoneyTotals
    today_expected: Amount  # aaj ka kul due (chalu khate)
    sync_pending: int  # vasuli walon ke phone me kitni entry sync baaki (phone ne bataya)
    alerts_7_days: int  # flag wali entries (pichhle 7 din)
    messages_pending: int
    bank_unknown: int  # online milan: pehchaan baaki
    complaints_open: int
    handovers_pending: int
    defaulted_accounts: int
    po_ready: int  # Post Office jama ke liye ready khate
    # alag card (client 11-12-2026)
    statement_matched_today: Amount = Decimal("0")  # aaj ki tareekh ke bank credit jo jud gaye
    bank_unknown_amount: Amount = Decimal("0")  # pehchaan baaki ka ₹
    claims_pending: Amount = Decimal("0")  # collector "Online diya" — statement aana baaki
    claims_pending_count: int = 0
    new_accounts_month: int = 0  # is mahine khule naye khate
    collectors: list["DashCollectorRow"] = []


class DashCollectorRow(BaseModel):
    """Aaj: collector kitna laya / admin ko kitna mila / farak; aur kul haath me."""

    collector_id: int
    collector_name: str
    laya: Amount  # aaj ki cash entry
    mila: Amount  # aaj admin ko mila (confirm)
    farak: Amount  # laya - mila
    cash_in_hand: Amount


class DayMoneyOut(MoneyTotals):
    day: date


class MonthMoneyOut(MoneyTotals):
    month: str
    expected: Amount  # kitna aana chahiye tha (due din se)


class CollectorReportOut(BaseModel):
    collector_id: int
    collector_name: str
    cash: Amount
    entries: int
    expected: Amount
    percent: int  # liya / expected
    customers: int
    visited: int
    missed: int  # due tha par na entry na visit
    online_claims: int
    nahi_diya: int
    time_farak: int
    cash_in_hand: Amount = Decimal("0")


class CollectorDayRow(BaseModel):
    customer_id: int
    customer_name: str
    result: str  # cash | online | nahi_diya | chhoota
    cash: Amount
    baaki: Amount


class BaakiRow(BaseModel):
    rd_account_id: int
    customer_id: int
    customer_name: str
    mobile: str | None
    qr_code: str | None
    status: str
    baaki: Amount
    late_streak: int


class KhataRow(BaseModel):
    """RD / SB khata Post Office me khula ya baaki (report)."""

    rd_account_id: int
    customer_id: int
    customer_name: str
    mobile: str | None
    qr_code: str | None
    po_account_no: str | None
    sb_account_no: str | None
    rd_passbook_with: str | None
    sb_passbook_with: str | None
    missing: list[str]  # jo khulna baaki: "RD", "SB"


class GrowthRow(BaseModel):
    month: str
    new_accounts: int
    new_customers: int
    running_accounts: int
    monthly_target: Amount


class AuditOut(ORMModel):
    id: int
    user_id: int | None
    user_name: str | None = None
    table_name: str
    row_id: int
    action: str
    old_values: dict | None
    new_values: dict | None
    reason: str | None
    at: datetime


class ShareLinkOut(BaseModel):
    url: str  # bina login khata dekhne ka link


DashboardOut.model_rebuild()


class NewAccountRow(BaseModel):
    """Is mahine khule naye khate (Home card par tap)."""

    rd_account_id: int
    customer_id: int
    customer_name: str
    label: str
    monthly_amount: Amount
    opening_date: date
    created_by_name: str | None
