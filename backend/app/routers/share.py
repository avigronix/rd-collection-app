"""Bina login 'khata dekho' link: /s/<token> — sada phone wale customer ko SMS me (SRS 2).
Sirf dekhna: naam, khate, is mahine, baaki, kisht, aakhri 10 entry. Mobile/pata nahi dikhta.
Admin naya link banaye to purana band (token badal jaata hai)."""
import html
import secrets

from fastapi import APIRouter, Depends, HTTPException, Query
from fastapi.responses import HTMLResponse
from sqlalchemy.orm import Session

from app import crud
from app.auth import require_role
from app.config import settings
from app.db import get_db
from app.logic.allocation import account_label, account_summaries, rupees
from app.logic.dates import today_india
from app.models import Customer, Payment, RdAccount, User
from app.routers.payments import with_names
from app.schemas import ShareLinkOut

router = APIRouter(tags=["customer link (bina login)"])
admin_only = require_role("admin")


def share_url(db: Session, customer: Customer, new: bool = False) -> str:
    """Customer ka link (nahi hai to banao). Does not commit."""
    if new or not customer.share_token:
        crud.update(db, Customer, customer.id, {"share_token": secrets.token_urlsafe(16)}, commit=False)
    return f"{settings.public_url.rstrip('/')}/s/{customer.share_token}"


def khata_url(customer: Customer) -> str | None:
    """Pehle se bana link (naya nahi banata) — phone SMS message me jodta hai."""
    return f"{settings.public_url.rstrip('/')}/s/{customer.share_token}" if customer.share_token else None


@router.post("/api/customers/{customer_id}/share-link", response_model=ShareLinkOut)
def make_link(customer_id: int, new: bool = Query(False, description="true = naya link, purana band"),
              admin: User = Depends(admin_only), db: Session = Depends(get_db)):
    """Customer ka 'khata dekho' link. SMS wale customer ke message me ye apne aap judta hai."""
    customer = crud.get_or_404(db, Customer, customer_id, filters={"active": True})
    url = share_url(db, customer, new)
    crud.add_audit(db, user_id=admin.id, table_name="customers", row_id=customer.id,
                   action="share_link_new" if new else "share_link")
    db.commit()
    return {"url": url}


PAGE = """<!doctype html><html lang="hi"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1"><meta name="robots" content="noindex">
<title>RD khata</title><style>
body{{font-family:Roboto,Arial,sans-serif;background:#F4F6F5;color:#0F172A;margin:0;padding:16px;font-size:15px}}
.card{{background:#fff;border:1px solid #E3E7EA;border-radius:16px;padding:14px;margin:0 0 12px}}
h1{{font-size:20px;margin:4px 0 12px}} h2{{font-size:16px;margin:0 0 8px}} .muted{{color:#5B6474;font-size:13px}}
.row{{display:flex;justify-content:space-between;padding:4px 0}} .baaki{{color:#991B1B;font-weight:600}}
.ok{{color:#166534;font-weight:600}} table{{width:100%;border-collapse:collapse;font-size:14px}}
td{{padding:6px 0;border-top:1px solid #E3E7EA}} .r{{text-align:right}}
</style></head><body><h1>{name} ji ka RD khata</h1>{accounts}
<div class="card"><h2>Aakhri entries</h2><table>{entries}</table></div>
<p class="muted">Sirf dekhne ke liye · {today} · Galti lage to agent se baat karein</p></body></html>"""


@router.get("/s/{token}", response_class=HTMLResponse, include_in_schema=False)
def public_khata(token: str, db: Session = Depends(get_db)):
    customer = crud.get_by(db, Customer, share_token=token, active=True) if len(token) >= 16 else None
    if customer is None:
        raise HTTPException(404, "Link band hai ya galat hai")
    e = html.escape
    accounts = crud.list_all(db, RdAccount, filters={"customer_id": customer.id}, order_by=RdAccount.serial_no)
    summaries = account_summaries(db, accounts)
    blocks = []
    for a in accounts:
        s = summaries[a.id]
        baaki = (f'<span class="baaki">{rupees(s["baaki"])}</span>' if s["baaki"] > 0
                 else '<span class="ok">Kuch baaki nahi</span>')
        blocks.append(
            f'<div class="card"><h2>{e(account_label(a))}</h2>'
            f'<div class="row"><span>Har mahina</span><b>{rupees(a.monthly_amount)}</b></div>'
            f'<div class="row"><span>Is mahine jama</span><b>{rupees(s["month_jama"])} / {rupees(s["month_yog"])}</b>'
            f'</div><div class="row"><span>Aaj tak baaki</span>{baaki}</div>'
            f'<div class="row"><span>Kisht</span><b>{e(s["installments_done"])}</b></div>'
            f'<div class="row"><span>Kul jama</span><b>{rupees(s["total_jama"])}</b></div></div>')
    pays = crud.list_all(db, Payment, filters={"customer_id": customer.id},
                         order_by=[Payment.received_on.desc(), Payment.id.desc()], limit=10)
    rows = [f'<tr><td>{p["received_on"].strftime("%d-%m-%Y")}</td><td>{e(p["collector_name"] or "")}'
            f'{" · Edited" if p["edited"] else ""}</td><td class="r">{rupees(p["amount"])}</td></tr>'
            for p in with_names(db, pays)]
    return PAGE.format(name=e(customer.name), accounts="".join(blocks) or '<div class="card">Koi khata nahi</div>',
                       entries="".join(rows) or "<tr><td>Abhi koi entry nahi</td></tr>",
                       today=today_india().strftime("%d-%m-%Y"))
