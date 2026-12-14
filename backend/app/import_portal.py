"""Post Office Agent Portal ki Excel se customer + RD khate app me daalo (ek baar, shuru me).

Backend folder me (venv chalu):

    python -m app.import_portal "/path/post_office_accounts.xlsx"          # sirf jaanch (kuch save nahi)
    python -m app.import_portal "/path/post_office_accounts.xlsx" --save   # sab theek ho to save

Sheet "RD accounts (portal)" ke khane naam se padhe jaate hain (kram se nahi):
  PO account no., Naam (portal), Khulne ki tareekh, Mahine ki kisht (₹), Kisht bhari (Month paid up to),
  ASLAAS no., Maturity (5 saal), Mobile (10 ank), Roz ka amount (₹), Collector ka naam,
  Ek hi aadmi? (same naam), Note (loan / band / etc.), Is mahine ka jama (₹), Head naam (paisa dene wala)

Niyam:
- Ek mobile = ek customer (us mobile ke saare khate usi ke). Mobile khaali: same naam + "Ek hi aadmi?" = Haan
  => ek customer, warna har khata alag customer. Mobile baad me app se daal sakte hain.
- "Kisht bhari" = Post Office me jama kishtein (un mahino ka due nahi). "Is mahine ka jama (₹)" = chal rahe
  mahine me ab tak mila paisa => 'Purana jama' entry.
- PO account no. pehle se app me hai => wo khata chhod diya (dobara chalane par double nahi).
- Ek bhi galti => --save par bhi kuch save nahi (pehle Excel theek karein).
- Naya khata message nahi banta (151 message ek saath nahi chahiye).
- Ek mobile par parivaar ke khate (biwi, bhai, sasur ke naam) => ek customer. Customer ka naam = "Head naam
  (paisa dene wala)" (khaali => pehle khate ka naam). Jis khate ka portal naam head se alag ho, us khate par
  khata-dharak (holder_name) => app me "RD ..0021 · Sita Devi".
- App me pehle se us mobile ka customer ho aur uska koi khata bina PO no. ho => WARNING (ho sakta hai wahi khata
  haath se bana ho; import naya khata bana dega). Save rokta nahi, pehle app me PO no. daal dein.
"""
import sys
from datetime import date, datetime
from decimal import ROUND_HALF_UP, Decimal

from openpyxl import load_workbook
from pydantic import ValidationError

from app import crud
from app.db import SessionLocal
from app.models import Customer, RdAccount, User
from app.routers.accounts import create_account_row
from app.routers.customers import create_customer_row
from app.schemas import AccountCreate, CustomerCreate, clean_mobile

NEEDED = ["PO account no.", "Naam (portal)", "Khulne ki tareekh", "Mahine ki kisht (₹)",
          "Kisht bhari (Month paid up to)"]


def text(value) -> str:
    return "" if value is None else str(value).strip()


def money(value) -> Decimal | None:
    if value in (None, ""):
        return None
    return Decimal(str(value).replace(",", "").replace("₹", "").strip())


def day(value) -> date | None:
    if isinstance(value, datetime):
        return value.date()
    if isinstance(value, date):
        return value
    if text(value):
        return datetime.strptime(text(value), "%d-%m-%Y").date()
    return None


def read_rows(path: str) -> list[dict]:
    """Jis sheet me zaroori khane hain, uski har line ek dict (khane ke naam => value)."""
    wb = load_workbook(path, data_only=True, read_only=True)
    for ws in wb.worksheets:
        lines = list(ws.iter_rows(values_only=True))
        for n, line in enumerate(lines[:10]):
            header = [text(v) for v in line]
            if all(name in header for name in NEEDED):
                return [dict(zip(header, row), _line=n + i + 2) for i, row in enumerate(lines[n + 1:])
                        if any(v not in (None, "") for v in row)]
    raise SystemExit(f"Excel me ye khane nahi mile: {', '.join(NEEDED)}")


def plan(db, rows: list[dict]) -> tuple[list[dict], list[str], int]:
    """Har line jaancho => (banane wale khate, galtiyan, pehle se app me). Kuch save nahi."""
    collectors = {u.name.strip().lower(): u.id for u in crud.list_all(db, User, filters={"role": "collector"})}
    known_po = {a.po_account_no for a in crud.list_all(db, RdAccount, only_active=False) if a.po_account_no}
    seen_po, todo, errors, skipped = set(), [], [], 0
    for r in rows:
        where = f"Line {r['_line']}"
        try:
            po_no = text(r["PO account no."])
            if po_no in known_po:
                skipped += 1
                continue
            if po_no in seen_po:
                raise ValueError(f"PO no. {po_no} do baar")
            seen_po.add(po_no)
            name = text(r["Naam (portal)"]).title()
            monthly = money(r["Mahine ki kisht (₹)"])
            daily = money(r.get("Roz ka amount (₹)")) or (monthly / 30).quantize(Decimal("0.01"), ROUND_HALF_UP)
            done = int(r["Kisht bhari (Month paid up to)"] or 0)
            if done >= 60:
                raise ValueError("60 kisht poori — app me daalne ki zaroorat nahi")
            mobile = clean_mobile(text(r.get("Mobile (10 ank)"))) if text(r.get("Mobile (10 ank)")) else None
            collector = text(r.get("Collector ka naam"))
            if collector and collector.lower() not in collectors:
                raise ValueError(f"collector '{collector}' app me nahi (pehle Users me banayein)")
            same_person = text(r.get("Ek hi aadmi? (same naam)")).lower().startswith(("h", "y"))
            head = text(r.get("Head naam (paisa dene wala)")).title()
            account = AccountCreate(customer_id=0, po_account_no=po_no, aslaas_no=text(r.get("ASLAAS no.")) or None,
                                    monthly_amount=monthly, daily_amount=daily, opening_date=day(r["Khulne ki tareekh"]),
                                    maturity_date=day(r.get("Maturity (5 saal)")), old_installments=done,
                                    opening_jama=money(r.get("Is mahine ka jama (₹)")))
            if account.daily_amount > account.monthly_amount:
                raise ValueError("roz ka amount mahine ki kisht se zyada")
            key = ("mobile", mobile) if mobile else ("naam", name.lower()) if same_person else ("line", r["_line"])
            todo.append({"key": key, "name": name, "head": head, "line": r["_line"], "mobile": mobile, "note": text(r.get("Note (loan / band / etc.)")),
                         "collector_id": collectors.get(collector.lower()), "account": account})
        except (ValueError, ValidationError, KeyError) as e:
            errors.append(f"{where}: {e}")
    heads: dict = {}
    for item in todo:  # ek customer ke do alag head naam => galti
        if item["head"] and heads.setdefault(item["key"], item["head"]).lower() != item["head"].lower():
            errors.append(f"Line {item['line']}: ek mobile ke do head naam ({heads[item['key']]} / {item['head']})")
    return todo, errors, skipped


def warnings(db, todo: list[dict]) -> list[str]:
    """App me pehle se is mobile ka customer + uska khata bina PO no. => shayad wahi khata (double ka darr)."""
    out = []
    for mobile in sorted({t["mobile"] for t in todo if t["mobile"]}):
        customer = crud.get_by(db, Customer, mobile=mobile)
        if customer and any(not a.po_account_no for a in crud.list_all(db, RdAccount,
                                                                         filters={"customer_id": customer.id})):
            out.append(f"{customer.name} (..{mobile[-4:]}): app me pehle se khata bina PO no. — wahi khata ho to "
                       f"pehle app me uska PO no. daalein, warna import naya khata banayega")
    return out


def save(db, admin: User, todo: list[dict]) -> int:
    """Customer (mobile / naam se ek) + khate banao. Does not commit."""
    made: dict = {}
    heads, collector_of = {}, {}
    for item in todo:  # ek customer (mobile) ki saari lines dekh ke: head naam + collector
        heads.setdefault(item["key"], item["head"] or item["name"])
        if item["head"]:
            heads[item["key"]] = item["head"]
        if item["collector_id"]:
            collector_of.setdefault(item["key"], item["collector_id"])
    for item in todo:
        customer = made.get(item["key"])
        if customer is None and item["mobile"]:
            customer = crud.get_by(db, Customer, mobile=item["mobile"])  # app me pehle se
        if customer is None:
            customer = create_customer_row(db, admin, CustomerCreate(
                name=heads[item["key"]], mobile=item["mobile"], collector_id=collector_of.get(item["key"]),
                notes=item["note"] or None))
            db.flush()
        made[item["key"]] = customer
        holder = item["name"] if item["name"].lower() != customer.name.lower() else None  # parivaar ka khata
        create_account_row(db, admin, item["account"].model_copy(update={"customer_id": customer.id,
                                                                         "holder_name": holder}),
                           customer, message=False)
    return len(made)


def main() -> None:
    args = [a for a in sys.argv[1:] if a != "--save"]
    if len(args) != 1:
        raise SystemExit(__doc__)
    rows = read_rows(args[0])
    with SessionLocal() as db:
        admin = crud.get_by(db, User, role="admin", active=True)
        if admin is None:
            raise SystemExit("Pehle admin banayein: python -m app.create_admin")
        todo, errors, skipped = plan(db, rows)
        people = len({t["key"] for t in todo})
        print(f"Excel: {len(rows)} line · naye khate {len(todo)} · customer lagbhag {people} · "
              f"pehle se app me {skipped} · bina mobile {sum(1 for t in todo if not t['mobile'])}")
        for e in errors:
            print("  GALTI", e)
        for w in warnings(db, todo):
            print("  WARNING", w)
        if errors:
            raise SystemExit(f"{len(errors)} galti — Excel theek karke dobara chalayein. Kuch save nahi hua.")
        if "--save" not in sys.argv:
            print("Sirf jaanch thi. Save karne ke liye --save lagayein.")
            return
        count = save(db, admin, todo)
        db.commit()
        print(f"Save ho gaya: {count} customer, {len(todo)} khate.")


if __name__ == "__main__":
    main()
