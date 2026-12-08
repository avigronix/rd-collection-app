"""Customers. Admin: sab. Vasuli wala: sirf apne customer dekhna + ghar ki location save karna."""
from fastapi import APIRouter, Depends, HTTPException, Query
from sqlalchemy.orm import Session

from app import crud
from app.auth import customer_scope, hash_secret, require_role
from app.db import get_db
from app.models import Customer, RdAccount, User
from app.routers.accounts import accounts_out
from app.routers.share import khata_url
from app.schemas import (
    CustomerCreate,
    CustomerDetail,
    CustomerListItem,
    CustomerPinIn,
    CustomerUpdate,
    LocationIn,
    OkOut,
    Page,
    PageParams,
)

router = APIRouter(prefix="/api/customers", tags=["customers"])
admin_only = require_role("admin")
staff = require_role("admin", "collector")


def check_collector(db: Session, collector_id: int | None) -> None:
    if collector_id is None:
        return
    collector = crud.get(db, User, collector_id)
    if collector is None or collector.role != "collector" or not collector.active:
        raise HTTPException(400, "Vasuli wala nahi mila")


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
        accounts=accounts,
    )
    return data


@router.get("", response_model=Page[CustomerListItem])
def list_customers(
    search: str | None = Query(None, description="naam ya mobile"),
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
    return crud.list_page(db, Customer, filters=filters, search=search, search_fields=["name", "mobile"],
                          order_by=Customer.name, page=p.page, page_size=p.page_size)


@router.post("", response_model=CustomerDetail, status_code=201)
def create_customer(body: CustomerCreate, admin: User = Depends(admin_only), db: Session = Depends(get_db)):
    if crud.get_by(db, Customer, mobile=body.mobile):
        raise HTTPException(409, "Is mobile se customer pehle se hai")
    check_collector(db, body.collector_id)
    customer = crud.create(db, Customer, body.model_dump(), commit=False)
    crud.add_audit(db, user_id=admin.id, table_name="customers", row_id=customer.id, action="create",
                   new_values={"name": customer.name, "mobile": customer.mobile})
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
        if crud.get_by(db, Customer, mobile=changes["mobile"]):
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
    db.commit()
    return customer_detail(db, customer)


@router.delete("/{customer_id}", response_model=OkOut)
def delete_customer(customer_id: int, admin: User = Depends(admin_only), db: Session = Depends(get_db)):
    """Customer hatao (data mitta nahi, sirf chhup jaata hai). Customer ka login bhi band."""
    customer = crud.get_or_404(db, Customer, customer_id)
    crud.soft_delete(db, Customer, customer.id, commit=False)
    login_user = crud.get_by(db, User, customer_id=customer.id, role="customer")
    if login_user:
        crud.update(db, User, login_user.id, {"active": False}, commit=False)
    crud.add_audit(db, user_id=admin.id, table_name="customers", row_id=customer.id, action="delete")
    db.commit()
    return {"ok": True, "message": "Customer hata diya"}


def set_location(db: Session, user: User, customer_id: int, lat, lng) -> Customer:
    """Ghar ki GPS. Vasuli wala ek baar save karega (khaali ho tab); badalna sirf admin. Sync bhi isi se.
    Same location dobara aaye (sync retry) to koi error nahi. Does not commit."""
    customer = crud.get_or_404(db, Customer, customer_id, filters=customer_scope(user))
    changes = {"home_lat": lat, "home_lng": lng}
    old, new = crud.changed_values(customer, changes)
    if not new:
        return customer
    if user.role == "collector" and customer.home_lat is not None:
        raise HTTPException(403, "Location pehle se saved hai. Badalne ke liye admin se kahein.")
    crud.update(db, Customer, customer.id, changes, commit=False)
    crud.add_audit(db, user_id=user.id, table_name="customers", row_id=customer.id, action="location",
                   old_values=old, new_values=new)
    return customer


@router.put("/{customer_id}/location", response_model=CustomerDetail)
def save_location(customer_id: int, body: LocationIn, user: User = Depends(staff),
                  db: Session = Depends(get_db)):
    """Ghar ki GPS location. Vasuli wala ek baar save karega (khaali ho tab); badalna sirf admin."""
    customer = set_location(db, user, customer_id, body.lat, body.lng)
    db.commit()
    return customer_detail(db, customer)


@router.post("/{customer_id}/pin", response_model=OkOut)
def set_customer_pin(customer_id: int, body: CustomerPinIn, admin: User = Depends(admin_only),
                     db: Session = Depends(get_db)):
    """Customer ka login chalu karo / PIN reset karo. Customer mobile + ye PIN se login karega."""
    customer = crud.get_or_404(db, Customer, customer_id)
    login_user = crud.get_by(db, User, customer_id=customer.id, role="customer")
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
