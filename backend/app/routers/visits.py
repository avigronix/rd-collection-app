"""Visit: vasuli wala gaya, cash nahi mila. Do tarah:
- "online"    — customer ne bataya ki QR/UPI se bheja (amount ke saath). Ye PAISA NAHI hai; bank statement
                aane par B6 me match hota hai (claim_status: pending -> matched / not_found).
- "nahi_diya" — ₹0, customer ne nahi diya (note me wajah). Tracking ke liye: vasuli wala gaya tha.
Cash mila to /api/payments se entry hoti hai.
create_visit() is the ONE function that saves a visit; sync push uses it too."""
from datetime import date

from fastapi import APIRouter, Depends, HTTPException, Query
from sqlalchemy.orm import Session

from app import crud
from app.auth import account_scope, customer_scope, device_id_header, require_role
from app.db import get_db
from app.logic.allocation import FLAG_SCOPE, ZERO
from app.logic.matching import claim_progress
from app.logic.dates import today_india
from app.models import Customer, RdAccount, User, Visit
from app.schemas import Page, PageParams, VisitIn, VisitOut

router = APIRouter(prefix="/api/visits", tags=["visits (online bataya / nahi diya)"])
staff = require_role("admin", "collector")


def create_visit(db: Session, user: User, body: VisitIn, device_id: str | None, from_sync: bool = False,
                 flags: list[str] | None = None) -> dict:
    """Save one visit (same client_id twice = one visit). Does not commit."""
    existing = crud.get_by(db, Visit, client_id=body.client_id)
    if existing is not None:
        return {**VisitOut.model_validate(existing).model_dump(), "already_saved": True}

    flags = list(flags or [])
    if from_sync:
        customer = crud.get_or_404(db, Customer, body.customer_id)
        if user.role == "collector" and customer.collector_id != user.id:
            flags.append(FLAG_SCOPE)
    else:
        customer = crud.get_or_404(db, Customer, body.customer_id, filters=customer_scope(user))

    visit_on = body.visit_on or today_india()
    if visit_on > today_india():
        raise HTTPException(400, "Visit ki date aage ki nahi ho sakti")
    if body.rd_account_id is not None:
        account = crud.get_or_404(db, RdAccount, body.rd_account_id)
        if account.customer_id != customer.id:
            raise HTTPException(400, "Ye account is customer ka nahi hai")
    if body.result == "online":
        if body.amount is None:
            raise HTTPException(400, "Online ke liye amount zaroori")
    elif body.amount:
        raise HTTPException(400, "'Nahi diya' me amount nahi hota")

    visit, _ = crud.upsert_by_client_id(db, Visit, {
        "client_id": body.client_id, "customer_id": customer.id, "rd_account_id": body.rd_account_id,
        "collector_id": user.id, "result": body.result, "amount": body.amount, "visit_on": visit_on,
        "device_id": device_id, "device_time": body.device_time,
        "note": body.note, "claim_status": "pending" if body.result == "online" else None,
        "flags": flags or None,
    }, commit=False)
    return VisitOut.model_validate(visit).model_dump()


@router.post("", response_model=VisitOut, status_code=201)
def new_visit(body: VisitIn, device_id: str = Depends(device_id_header), user: User = Depends(staff),
              db: Session = Depends(get_db)):
    """Online bataya (amount ke saath) ya Nahi diya (₹0). Same client_id dobara = wahi visit."""
    out = create_visit(db, user, body, device_id)
    db.commit()
    return out


@router.get("", response_model=Page[VisitOut])
def list_visits(
    customer_id: int | None = None,
    collector_id: int | None = None,
    result: str | None = Query(None, description="online | nahi_diya"),
    claim_status: str | None = Query(None, description="pending | matched | not_found"),
    date_from: date | None = None,
    date_to: date | None = None,
    p: PageParams = Depends(),
    user: User = Depends(staff),
    db: Session = Depends(get_db),
):
    filters = {k: v for k, v in {"customer_id": customer_id, "collector_id": collector_id, "result": result,
                                 "claim_status": claim_status}.items() if v}
    where = account_scope(user, Visit.customer_id)
    if date_from:
        where.append(Visit.visit_on >= date_from)
    if date_to:
        where.append(Visit.visit_on <= date_to)
    page = crud.list_page(db, Visit, filters=filters, where=where,
                          order_by=[Visit.visit_on.desc(), Visit.id.desc()], page=p.page, page_size=p.page_size)
    page["items"] = visits_out(db, page["items"])
    return page


def visits_out(db: Session, visits: list[Visit]) -> list[dict]:
    """Naam + online dave ka 'kitna mila' (₹500 bataya · ₹300 mila)."""
    names = {c.id: c.name for c in crud.list_all(db, Customer, filters={"id": {v.customer_id for v in visits}},
                                                 only_active=False)} if visits else {}
    users = {u.id: u.name for u in crud.list_all(db, User, filters={"id": {v.collector_id for v in visits}},
                                                 only_active=False)} if visits else {}
    mila = {}
    for cid in {v.customer_id for v in visits if v.result == "online" and v.claim_status != "matched"}:
        mila.update({c.id: got for c, got in claim_progress(db, cid)})
    out = []
    for v in visits:
        data = VisitOut.model_validate(v).model_dump()
        data.update(customer_name=names.get(v.customer_id), collector_name=users.get(v.collector_id))
        if v.result == "online":
            data["mila"] = v.amount if v.claim_status == "matched" else mila.get(v.id, ZERO)
        out.append(data)
    return out
