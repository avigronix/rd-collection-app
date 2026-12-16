"""Post Office (sirf admin): Ready list (Agent Portal, PO no. ke kram me, CSV bhi), Kam aaya, Late warning
(lagatar 3 mahine), 3 saal poore / maturity, jama form (ref no. => "Jama ✓" + customer message), jama hatao.
Niyam: logic/post_office.py."""
import csv
import io
from datetime import date, timedelta
from decimal import Decimal

from fastapi import APIRouter, Depends, HTTPException, Query
from fastapi.responses import Response
from sqlalchemy.orm import Session

from app import crud
from app.auth import require_role
from app.db import get_db
from app.logic import messages, post_office as po
from app.logic.allocation import BAND, account_label, account_summaries, rupees
from app.logic.dates import add_months, today_india
from app.models import Customer, PoSchedule, PoScheduleItem, RdAccount, User
from app.schemas import (DepositIn, DepositOut, MessageOut, OkOut, Page, PageParams, PoClosingRow, PoMessageIn,
                         PoReadyOut, PoShortRow, PoWarningRow, SplitIn, SplitOut, SplitRow)
from app.routers.messages import messages_out

router = APIRouter(prefix="/api/post-office", tags=["post office"])
admin_only = require_role("admin")


def chosen_accounts(db: Session, post_office: str | None) -> tuple[list[RdAccount], dict[int, str]]:
    """Chalu accounts (band/closed nahi), post office ke naam se filter, + customer naam."""
    where = [RdAccount.post_office_name.ilike(f"%{post_office.strip()}%")] if post_office else None
    accounts = [a for a in crud.list_all(db, RdAccount, where=where) if a.status not in BAND]
    names = {c.id: c.name for c in crud.list_all(db, Customer, filters={"id": {a.customer_id for a in accounts}},
                                                 only_active=False)}
    return accounts, names


def po_name(account: RdAccount, names: dict[int, str]) -> str:
    """Post Office ki list me naam: khata-dharak (PO me jiske naam), warna customer ka naam."""
    return account.holder_name or names.get(account.customer_id, "")


def page_of(rows: list, p: PageParams) -> dict:
    start = (p.page - 1) * p.page_size
    return {"items": rows[start:start + p.page_size], "page": p.page, "page_size": p.page_size,
            "total": len(rows), "has_next": start + p.page_size < len(rows)}


def by_po_no(a: RdAccount):
    return (a.po_account_no is None, a.po_account_no or "", a.id)


@router.get("/ready", response_model=PoReadyOut)
def ready(post_office: str | None = Query(None, description="Post office ke naam se"),
          on: date | None = Query(None, description="Jama ki date (fee isi se). Khaali = aaj"),
          format: str | None = Query(None, pattern="^csv$", description="csv => Agent Portal ke liye file"),
          p: PageParams = Depends(), admin: User = Depends(admin_only), db: Session = Depends(get_db)):
    """Jama ke liye ready: jin kisht ka paisa poora aa gaya. PO account no. chadhte kram me.
    PO no. nahi => list me nahi (po_no_missing me gini)."""
    on = on or today_india()
    accounts, names = chosen_accounts(db, post_office)
    states = po.po_states(db, accounts, on)
    rows, missing = [], 0
    for a in sorted(accounts, key=by_po_no):
        s = states[a.id]
        if not s["ready_months"]:
            continue
        if not a.po_account_no:
            missing += 1
            continue
        n = len(s["ready_months"])
        rows.append({"rd_account_id": a.id, "customer_name": po_name(a, names), "qr_code": account_label(a),
                     "po_account_no": a.po_account_no, "aslaas_no": a.aslaas_no,
                     "post_office_name": a.post_office_name, "from_month": po.ym(s["ready_months"][0]),
                     "months_count": n, "amount": a.monthly_amount * n, "default_fee": s["default_fee"]})
    if format == "csv":
        buf = io.StringIO()
        w = csv.writer(buf)
        w.writerow(["PO account no.", "ASLAAS no.", "Customer naam", "Mahine", "Amount", "Default fee"])
        for r in rows:
            w.writerow([r["po_account_no"], r["aslaas_no"] or "", r["customer_name"], r["months_count"],
                        f"{r['amount']:.2f}", f"{r['default_fee']:.2f}"])
        return Response(buf.getvalue(), media_type="text/csv",
                        headers={"Content-Disposition": f'attachment; filename="po_ready_{on}.csv"'})
    return {**page_of(rows, p), "total_amount": sum((r["amount"] for r in rows), 0),
            "total_fee": sum((r["default_fee"] for r in rows), 0), "po_no_missing": missing}


@router.get("/short", response_model=Page[PoShortRow])
def short(post_office: str | None = None, p: PageParams = Depends(), admin: User = Depends(admin_only),
          db: Session = Depends(get_db)):
    """Kam aaya: mahina beet gaya, Post Office me jama baaki, par paisa poora nahi (sabse kam aaya pehle nahi —
    sabse purana mahina pehle)."""
    accounts, names = chosen_accounts(db, post_office)
    states = po.po_states(db, accounts)
    rows = [{"rd_account_id": a.id, "customer_name": po_name(a, names), "qr_code": account_label(a),
             "po_account_no": a.po_account_no, "month": po.ym(s["short"]["month"]),
             "collected": s["short"]["collected"], "short": s["short"]["short"]}
            for a in accounts if (s := states[a.id])["short"]]
    rows.sort(key=lambda r: (r["month"], r["customer_name"]))
    return page_of(rows, p)


@router.get("/warnings", response_model=Page[PoWarningRow])
def warnings(p: PageParams = Depends(), admin: User = Depends(admin_only), db: Session = Depends(get_db)):
    """Lagatar 3 (ya zyada) mahine late: 4th mahine Post Office khata band kar sakta hai — customer se baat karein."""
    accounts, names = chosen_accounts(db, None)
    states = po.po_states(db, accounts)
    rows = []
    for a in accounts:
        n = states[a.id]["late_streak"]
        if n >= po.LATE_WARNING:
            rows.append({"rd_account_id": a.id, "customer_name": po_name(a, names), "qr_code": account_label(a),
                         "po_account_no": a.po_account_no, "late_streak": n,
                         "message": f"Lagatar {n} mahine late — agle mahine khata band ho sakta hai"})
    rows.sort(key=lambda r: (-r["late_streak"], r["customer_name"]))
    return page_of(rows, p)


@router.get("/closing", response_model=Page[PoClosingRow])
def closing(p: PageParams = Depends(), admin: User = Depends(admin_only), db: Session = Depends(get_db)):
    """3 saal (36 kisht) poore => Post Office me band karwa sakte hain; ya maturity 30 din me.
    Band karwane ke baad account ka status 'closed' karein — khata app ki lists se hat jayega."""
    accounts, names = chosen_accounts(db, None)
    summaries = account_summaries(db, accounts)
    soon = today_india() + timedelta(days=30)
    rows = []
    for a in sorted(accounts, key=by_po_no):
        done = int(summaries[a.id]["installments_done"].split("/")[0])
        reason = None
        if a.maturity_date and a.maturity_date <= soon:
            reason = "Maturity 30 din me"
        elif done >= po.CLOSE_AFTER:
            reason = "3 saal poore — band karwa sakte hain"
        if reason:
            rows.append({"rd_account_id": a.id, "customer_name": po_name(a, names), "qr_code": account_label(a),
                         "po_account_no": a.po_account_no, "installments_done": summaries[a.id]["installments_done"],
                         "maturity_date": a.maturity_date, "reason": reason})
    return page_of(rows, p)


# ---------------------------------------------------------------- split (₹20,000 ke group, Agent Portal ke liye)


@router.get("/split-list", response_model=Page[SplitRow])
def split_list(p: PageParams = Depends(), admin: User = Depends(admin_only), db: Session = Depends(get_db)):
    """Split ke liye saare chalu khate (PO no. wale), PO no. ke kram me. Har khate ki agli jama baaki kisht se
    pichhle mahine tak kitne mahine (sujhav). overdue = due date is mahine se pehle ki (mahine badal sakte hain).
    Jinki pichhle mahine tak ki kisht jama ho chuki (ya advance) wo nahi aate."""
    on = today_india()
    accounts, names = chosen_accounts(db, None)
    states = po.po_states(db, accounts, on)
    rows = []
    for a in sorted(accounts, key=by_po_no):
        s = states[a.id]
        if not a.po_account_no or not s["next_month"]:
            continue
        months = po.split_months(s["next_month"], on)
        if months < 1:
            continue  # pichhle mahine tak sab jama (advance nahi)
        rows.append({"rd_account_id": a.id, "customer_name": po_name(a, names),
                     "po_account_no": a.po_account_no, "aslaas_no": a.aslaas_no, "monthly_amount": a.monthly_amount,
                     "from_month": po.ym(s["next_month"]), "months": months, "overdue": months > 1})
    return page_of(rows, p)


@router.post("/split", response_model=SplitOut)
def split(body: SplitIn, admin: User = Depends(admin_only), db: Session = Depends(get_db)):
    """'Split karo': chune khate (mahine ke saath) => kam se kam group, har group ka muldhan (mahine x kisht)
    ₹20,000 tak; default fee upar ja sakti hai. Kuch save nahi hota — portal par ref no. milne ke baad har
    group /deposit se "Jama" karein. Ek hi khate ka muldhan ₹20,000 se zyada => 400 (mahine kam karein)."""
    on = body.on or today_india()
    if len({i.rd_account_id for i in body.items}) != len(body.items):
        raise HTTPException(400, "Ek khata ek hi baar chunein")
    accounts = {a.id: a for a in crud.list_all(db, RdAccount, filters={"id": {i.rd_account_id for i in body.items}})}
    names = {c.id: c.name for c in crud.list_all(db, Customer, filters={"id": {a.customer_id for a in accounts.values()}},
                                                 only_active=False)}
    deposited = po.deposited_months(db, list(accounts))
    items, too_big = [], []
    for i in body.items:
        a = accounts.get(i.rd_account_id)
        if a is None or a.status in BAND or not a.po_account_no:
            raise HTTPException(400, f"Khata {i.rd_account_id}: band hai ya PO no. nahi")
        left = [m for m in po.instalment_months(a) if m not in deposited.get(a.id, set())]
        if len(left) < i.months:
            raise HTTPException(400, f"{account_label(a)}: sirf {len(left)} kisht jama ke liye baaki hain")
        months = left[:i.months]
        amount = a.monthly_amount * i.months
        if amount > po.SPLIT_LIMIT:
            too_big.append(f"{po_name(a, names)} ({a.po_account_no}) {rupees(amount)}")
        items.append({"rd_account_id": a.id, "customer_name": po_name(a, names),
                      "po_account_no": a.po_account_no, "aslaas_no": a.aslaas_no, "from_month": po.ym(months[0]),
                      "months": i.months, "amount": amount,
                      "default_fee": po.default_fee(a.monthly_amount, months, on)})
    if too_big:
        raise HTTPException(400, f"In khaton ka muldhan {rupees(po.SPLIT_LIMIT)} se zyada hai — mahine kam karein: "
                                 + "; ".join(too_big))
    groups = []
    for n, rows in enumerate(po.split_groups(items, po.SPLIT_LIMIT), start=1):
        rows.sort(key=lambda r: r["po_account_no"])
        amount = sum((r["amount"] for r in rows), Decimal("0"))
        fee = sum((r["default_fee"] for r in rows), Decimal("0"))
        groups.append({"no": n, "items": rows, "amount": amount, "default_fee": fee, "total": amount + fee})
    return {"groups": groups, "limit": po.SPLIT_LIMIT, "total_amount": sum((g["amount"] for g in groups), 0),
            "total_fee": sum((g["default_fee"] for g in groups), 0)}


# ---------------------------------------------------------------- jama (deposit)


def deposit_out(db: Session, schedule: PoSchedule, with_items: bool = True) -> dict:
    items = crud.list_all(db, PoScheduleItem, filters={"schedule_id": schedule.id})
    accounts = {a.id: a for a in crud.list_all(db, RdAccount, filters={"id": {i.rd_account_id for i in items}},
                                               only_active=False)}
    names = {c.id: c.name for c in crud.list_all(
        db, Customer, filters={"id": {a.customer_id for a in accounts.values()}}, only_active=False)}
    data = DepositOut.model_validate(schedule).model_dump()
    data.update(items_count=len(items), total_amount=sum((i.amount for i in items), 0),
                total_fee=sum((i.default_fee for i in items), 0))
    if with_items:
        data["items"] = [{"rd_account_id": i.rd_account_id, "from_month": i.from_month,
                          "months_count": i.months_count, "amount": i.amount, "default_fee": i.default_fee,
                          "po_account_no": accounts[i.rd_account_id].po_account_no,
                          "customer_name": po_name(accounts[i.rd_account_id], names)} for i in items]
    return data


@router.post("/deposit", response_model=DepositOut, status_code=201)
def deposit(body: DepositIn, admin: User = Depends(admin_only), db: Session = Depends(get_db)):
    """Post Office me jama kiya: ref no. + accounts. Har account ki agli kisht(ein) "Jama ✓" ho jaati hain aur
    customer ko 'PO jama' message banta hai. Paisa poora na ho tab bhi jama ho sakta hai (owner ne apni jeb se
    diya) — rok nahi."""
    on = body.deposited_on or today_india()
    if on > today_india():
        raise HTTPException(400, "Jama ki date aage ki nahi ho sakti")
    if crud.count(db, PoSchedule, filters={"reference_no": body.reference_no.strip()}) > 0:
        # "Jama" do baar daba (net slow) => agli kisht galti se jama na ho
        raise HTTPException(400, f"Ref {body.reference_no.strip()} pehle hi save hai — dobara jama nahi")
    if len({i.rd_account_id for i in body.items}) != len(body.items):
        raise HTTPException(400, "Ek account ek hi baar likhein (mahine badha dein)")
    accounts = {a.id: a for a in crud.list_all(db, RdAccount, filters={"id": {i.rd_account_id for i in body.items}})}
    deposited = po.deposited_months(db, list(accounts))
    plan = []  # pehle sab check, phir hi kuch likho
    for item in body.items:
        a = accounts.get(item.rd_account_id)
        if a is None:
            raise HTTPException(404, f"Account {item.rd_account_id} nahi mila")
        if a.status in BAND:
            raise HTTPException(400, f"{account_label(a)}: khata band hai")
        if not a.po_account_no:
            raise HTTPException(400, f"{account_label(a)}: PO account no. baaki hai — pehle daalein")
        left = [m for m in po.instalment_months(a) if m not in deposited.get(a.id, set())]
        if len(left) < item.months_count:
            raise HTTPException(400, f"{account_label(a)}: sirf {len(left)} kisht jama ke liye baaki hain")
        months = left[:item.months_count]
        if months != [add_months(months[0], i) for i in range(len(months))]:
            raise HTTPException(400, f"{account_label(a)}: kisht kram se hi jama hoti hain")
        fee = item.default_fee if item.default_fee is not None else po.default_fee(a.monthly_amount, months, on)
        plan.append((a, months, fee))

    schedule = crud.create(db, PoSchedule, {"month": po.ym(on), "reference_no": body.reference_no.strip(),
                                            "deposited_on": on, "mode": body.mode, "created_by": admin.id},
                           commit=False)
    for a, months, fee in plan:
        crud.create(db, PoScheduleItem, {"schedule_id": schedule.id, "rd_account_id": a.id,
                                         "from_month": po.ym(months[0]), "months_count": len(months),
                                         "amount": a.monthly_amount * len(months), "default_fee": fee},
                    commit=False)
        label = months[0].strftime("%b %Y") if len(months) == 1 else \
            f"{months[0].strftime('%b')}–{months[-1].strftime('%b %Y')}"
        messages.account_message(db, a, "po_jama", {"mahina": label, "ref": body.reference_no.strip()})
    crud.add_audit(db, user_id=admin.id, table_name="po_schedules", row_id=schedule.id, action="create",
                   new_values={"reference_no": body.reference_no, "deposited_on": str(on), "items": len(body.items)})
    db.commit()
    return deposit_out(db, schedule)


@router.get("/done", response_model=Page[DepositOut])
def done(p: PageParams = Depends(), admin: User = Depends(admin_only), db: Session = Depends(get_db)):
    """Pehle kiye gaye jama (naye pehle). Detail ke liye /done/{id}."""
    page = crud.list_page(db, PoSchedule, order_by=[PoSchedule.deposited_on.desc(), PoSchedule.id.desc()],
                          page=p.page, page_size=p.page_size)
    page["items"] = [deposit_out(db, s, with_items=False) for s in page["items"]]
    return page


@router.get("/done/{schedule_id}", response_model=DepositOut)
def done_one(schedule_id: int, admin: User = Depends(admin_only), db: Session = Depends(get_db)):
    return deposit_out(db, crud.get_or_404(db, PoSchedule, schedule_id, filters={"active": True}))


@router.delete("/done/{schedule_id}", response_model=OkOut)
def undo_deposit(schedule_id: int, reason: str = Query(..., min_length=3), admin: User = Depends(admin_only),
                 db: Session = Depends(get_db)):
    """Galat jama likha => hatao (kisht phir se 'ready' me). Audit me record."""
    schedule = crud.get_or_404(db, PoSchedule, schedule_id, filters={"active": True})
    crud.soft_delete(db, PoSchedule, schedule.id, commit=False)
    crud.add_audit(db, user_id=admin.id, table_name="po_schedules", row_id=schedule.id, action="delete",
                   old_values={"reference_no": schedule.reference_no}, reason=reason)
    db.commit()
    return {"ok": True, "message": "Jama hata diya"}


@router.post("/message", response_model=MessageOut, status_code=201)
def po_message(body: PoMessageIn, admin: User = Depends(admin_only), db: Session = Depends(get_db)):
    """Warning / maturity list se customer ko message: default_fee (late) ya maturity."""
    a = crud.get_or_404(db, RdAccount, body.rd_account_id, filters={"active": True})
    extra = {}
    if body.type == "default_fee":
        state = po.po_states(db, [a]).get(a.id)
        if not state:
            raise HTTPException(400, "Khata band hai")
        today = today_india()
        late = [m for m in po.instalment_months(a)
                if state["next_month"] and state["next_month"] <= m < add_months(today.replace(day=1), -1)]
        extra = {"mahine": max(state["late_streak"], len(late)),
                 "fee": rupees(po.default_fee(a.monthly_amount, late, today))}
    m = messages.account_message(db, a, body.type, extra)
    db.commit()
    return messages_out(db, [m])[0]
