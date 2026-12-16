"""Customers. Admin: sab. Collector: apne customer dekhna, naya customer kholna (apne naam), mobile daalna
(sirf jab khaali ho). QR ek customer = ek (logic/qr_code.py)."""
from fastapi import APIRouter, Depends, HTTPException, Query
from sqlalchemy.orm import Session

from app import crud
from decimal import Decimal

from sqlalchemy import or_, select

from app.auth import customer_scope, hash_secret, require_role
from app.db import get_db
from app.logic.matching import claims_left
from app.logic.qr_code import ensure_customer_code
from app.logic.allocation import BAND
from app.models import Customer, Payment, RdAccount, User
from app.routers.accounts import accounts_out, qr_out
from app.routers.share import khata_url
from app.schemas import (
    CustomerCreate,
    CustomerDetail,
    CustomerListItem,
    CustomerMobileIn,
    CustomerPinIn,
    CustomerUpdate,
    Money,
    OkOut,
    Page,
    PageParams,
    QrOut,
)

router = APIRouter(prefix="/api/customers", tags=["customers"])
admin_only = require_role("admin")
staff = require_role("admin", "collector")


def check_collector(db: Session, collector_id: int | None) -> None:
    if collector_id is None:
        return
    collector = crud.get(db, User, collector_id)
    if collector is None or collector.role != "collector" or not collector.active:
        raise HTTPException(400, "Collector nahi mila")


def claims_pending(db: Session, customer_ids: list[int]) -> dict[int, Decimal]:
    """Collector ne "Online diya" bataya par statement me abhi nahi aaya (customer id => ₹)."""
    out: dict[int, Decimal] = {}
    for claim, got in claims_left(db, customer_ids):  # sirf bacha hua: ₹500 bataya, ₹300 aaya => ₹200
        out[claim.customer_id] = out.get(claim.customer_id, Decimal("0")) + claim.amount - got
    return out


def customer_detail(db: Session, customer: Customer) -> dict:
    collector = crud.get(db, User, customer.collector_id) if customer.collector_id else None
    login_user = crud.get_by(db, User, customer_id=customer.id, role="customer")
    accounts = accounts_out(db, crud.list_page(db, RdAccount, filters={"customer_id": customer.id},
                                               order_by=RdAccount.serial_no, page_size=100)["items"])
    data = CustomerDetail.model_validate(customer).model_dump()
    data.update(
        collector_name=collector.name if collector else None,
        login_enabled=bool(login_user and login_user.pin_hash and login_user.active),
        khata_url=khata_url(customer),
        claims_pending=claims_pending(db, [customer.id]).get(customer.id, Decimal("0")),
        accounts=accounts,
    )
    return data


@router.get("", response_model=Page[CustomerListItem])
def list_customers(
    search: str | None = Query(None, description="naam, mobile ya khata-dharak ka naam"),
    collector_id: int | None = None,
    village: str | None = None,
    p: PageParams = Depends(),
    user: User = Depends(staff),
    db: Session = Depends(get_db),
):
    filters = {}
    if collector_id:
        filters["collector_id"] = collector_id
    if village:
        filters["village"] = village
    filters.update(customer_scope(user))  # vasuli wala: sirf apne
    where = None
    if search and search.strip():  # "Sita" likho => uska head customer (Ram Prasad) bhi mile
        like = f"%{search.strip()}%"
        holders = select(RdAccount.customer_id).where(RdAccount.holder_name.ilike(like))
        where = [or_(Customer.name.ilike(like), Customer.mobile.ilike(like), Customer.id.in_(holders))]
    return crud.list_page(db, Customer, filters=filters, where=where, order_by=Customer.name,
                          page=p.page, page_size=p.page_size)


def mobile_taken(db: Session, mobile: str | None, customer_id: int | None = None) -> Customer | None:
    if not mobile:
        return None
    other = crud.get_by(db, Customer, mobile=mobile)
    return other if other and other.id != customer_id else None


def create_customer_row(db: Session, user: User, body: CustomerCreate) -> Customer:
    """Naya customer (admin / collector / phone se sync). Collector: customer uska hi hota hai. Does not commit."""
    if body.client_id and (old := crud.get_by(db, Customer, client_id=body.client_id)):
        return old  # phone ne dobara bheja
    if mobile_taken(db, body.mobile):
        raise HTTPException(409, "Is mobile se customer pehle se hai")
    data = body.model_dump()
    if user.role == "collector":
        data["collector_id"] = user.id
    check_collector(db, data.get("collector_id"))
    customer = crud.create(db, Customer, data, commit=False)
    crud.add_audit(db, user_id=user.id, table_name="customers", row_id=customer.id, action="create",
                   new_values={"name": customer.name, "mobile": customer.mobile})
    return customer


@router.post("", response_model=CustomerDetail, status_code=201)
def create_customer(body: CustomerCreate, user: User = Depends(staff), db: Session = Depends(get_db)):
    """Naya customer. Mobile khaali chalega. Collector banaye to customer usi ka."""
    customer = create_customer_row(db, user, body)
    db.commit()
    return customer_detail(db, customer)


@router.get("/{customer_id}", response_model=CustomerDetail)
def get_customer(customer_id: int, user: User = Depends(staff), db: Session = Depends(get_db)):
    customer = crud.get_or_404(db, Customer, customer_id, filters=customer_scope(user))
    return customer_detail(db, customer)


@router.patch("/{customer_id}", response_model=CustomerDetail)
def update_customer(customer_id: int, body: CustomerUpdate, admin: User = Depends(admin_only),
                    db: Session = Depends(get_db)):
    """Sirf jo field bhejo wahi badlega. Mobile badalne se QR code NAHI badalta."""
    customer = crud.get_or_404(db, Customer, customer_id)
    changes = body.model_dump(exclude_unset=True)
    if changes.get("mobile") and changes["mobile"] != customer.mobile:
        if mobile_taken(db, changes["mobile"], customer.id):
            raise HTTPException(409, "Is mobile se customer pehle se hai")
        login_user = crud.get_by(db, User, customer_id=customer.id, role="customer")
        if login_user:  # customer ka login mobile bhi badlo
            if crud.get_by(db, User, mobile=changes["mobile"]):
                raise HTTPException(409, "Is mobile se ek user pehle se hai")
            crud.update(db, User, login_user.id, {"mobile": changes["mobile"]}, commit=False)
    if "collector_id" in changes:
        check_collector(db, changes["collector_id"])
    old, new = crud.changed_values(customer, changes)
    crud.update(db, Customer, customer.id, changes, commit=False)
    if new:
        crud.add_audit(db, user_id=admin.id, table_name="customers", row_id=customer.id, action="update",
                       old_values=old, new_values=new)
    if crud.count(db, RdAccount, filters={"customer_id": customer.id}):
        ensure_customer_code(db, customer)  # mobile aaya => QR ab ban sakta hai
    db.commit()
    return customer_detail(db, customer)


@router.delete("/{customer_id}", response_model=OkOut)
def delete_customer(customer_id: int, admin: User = Depends(admin_only), db: Session = Depends(get_db)):
    """Customer hatao (data mitta nahi, sirf chhup jaata hai). Customer ka login bhi band."""
    customer = crud.get_or_404(db, Customer, customer_id)
    # paisa kabhi nazar se gayab na ho (purana QR chalta rehta hai): chalu khata / jama paisa => mana
    if any(a.status not in BAND for a in crud.list_all(db, RdAccount, filters={"customer_id": customer.id})):
        raise HTTPException(400, "Is customer ke chalu khate hain — pehle khate band karein")
    if crud.count(db, Payment, filters={"customer_id": customer.id}):
        raise HTTPException(400, "Is customer ka paisa jama hai — hata nahi sakte. Khate 'closed' kar dein "
                                 "(list se hat jayega, hisaab audit ke liye rahega)")
    crud.soft_delete(db, Customer, customer.id, commit=False)
    login_user = crud.get_by(db, User, customer_id=customer.id, role="customer")
    if login_user:
        crud.update(db, User, login_user.id, {"active": False}, commit=False)
    crud.add_audit(db, user_id=admin.id, table_name="customers", row_id=customer.id, action="delete")
    db.commit()
    return {"ok": True, "message": "Customer hata diya"}


def set_mobile(db: Session, user: User, customer_id: int, mobile: str) -> Customer:
    """Collector vasuli par mobile daale: sirf jab khaali ho (badalna admin ka kaam). Sync bhi isi se.
    Same mobile dobara aaye (sync retry) to koi error nahi. Does not commit."""
    customer = crud.get_or_404(db, Customer, customer_id, filters=customer_scope(user))
    if customer.mobile == mobile:
        return customer
    if customer.mobile and user.role != "admin":
        raise HTTPException(403, "Mobile pehle se hai. Badalne ke liye admin se kahein.")
    if mobile_taken(db, mobile, customer.id):
        raise HTTPException(409, "Is mobile se customer pehle se hai")
    old = customer.mobile
    crud.update(db, Customer, customer.id, {"mobile": mobile}, commit=False)
    crud.add_audit(db, user_id=user.id, table_name="customers", row_id=customer.id, action="mobile",
                   old_values={"mobile": old}, new_values={"mobile": mobile})
    if crud.count(db, RdAccount, filters={"customer_id": customer.id}):
        ensure_customer_code(db, customer)
    return customer


@router.put("/{customer_id}/mobile", response_model=CustomerDetail)
def save_mobile(customer_id: int, body: CustomerMobileIn, user: User = Depends(staff),
                db: Session = Depends(get_db)):
    """Collector: customer ka mobile (sirf jab khaali ho). Isi se QR banta hai."""
    customer = set_mobile(db, user, customer_id, body.mobile)
    db.commit()
    return customer_detail(db, customer)


@router.get("/{customer_id}/qr", response_model=QrOut)
def customer_qr(customer_id: int,
                amount: Money | None = Query(None, description="Khaali = normal QR. Amount do = sirf is payment ka QR"),
                user: User = Depends(staff), db: Session = Depends(get_db)):
    """Customer ka EK QR (saare khaton ka). Mobile nahi => 400 'mobile daalein'."""
    return qr_out(db, crud.get_or_404(db, Customer, customer_id, filters=customer_scope(user)), amount)


@router.post("/{customer_id}/regenerate-qr", response_model=CustomerDetail)
def regenerate_qr(customer_id: int, admin: User = Depends(admin_only), db: Session = Depends(get_db)):
    """Sirf jaan-boojh kar: naya code (abhi ke mobile / Aadhaar / PO no. se). PURANA CHHAPA QR BAND ho jayega."""
    customer = crud.get_or_404(db, Customer, customer_id)
    old_code = customer.qr_code
    customer.qr_code = None
    code = ensure_customer_code(db, customer)
    if not code:
        raise HTTPException(400, "Customer ka mobile nahi hai")
    crud.add_audit(db, user_id=admin.id, table_name="customers", row_id=customer.id, action="regenerate_qr",
                   old_values={"qr_code": old_code}, new_values={"qr_code": code})
    db.commit()
    return customer_detail(db, customer)


@router.post("/{customer_id}/pin", response_model=OkOut)
def set_customer_pin(customer_id: int, body: CustomerPinIn, admin: User = Depends(admin_only),
                     db: Session = Depends(get_db)):
    """Customer ka login chalu karo / PIN reset karo. Customer mobile + ye PIN se login karega."""
    customer = crud.get_or_404(db, Customer, customer_id)
    login_user = crud.get_by(db, User, customer_id=customer.id, role="customer")
    if not customer.mobile:
        raise HTTPException(400, "Pehle customer ka mobile daalein")
    if login_user is None:
        other = crud.get_by(db, User, mobile=customer.mobile)
        if other:
            raise HTTPException(409, f"Is mobile se ek {other.role} user pehle se hai")
        login_user = crud.create(db, User, {
            "name": customer.name, "mobile": customer.mobile, "role": "customer",
            "customer_id": customer.id, "pin_hash": hash_secret(body.pin),
        }, commit=False)
    else:
        crud.update(db, User, login_user.id, {
            "pin_hash": hash_secret(body.pin), "failed_attempts": 0, "locked_until": None, "active": True,
        }, commit=False)
    crud.add_audit(db, user_id=admin.id, table_name="users", row_id=login_user.id, action="set_customer_pin")
    db.commit()
    return {"ok": True, "message": "Customer ka PIN set ho gaya"}
