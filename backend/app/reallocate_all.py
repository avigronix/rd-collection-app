"""Ek baar chalao (deploy ke baad): saari purani entries naye niyam se dobara batti hain
(customer ki entry, purane din pehle, sab khaton me). Paisa kabhi nahi khota — sirf din badalte hain.
Jis customer ka mobile hai aur QR code nahi, uska customer QR bhi ban jaata hai (purane khaton ke QR chalte rahte hain).

    python -m app.reallocate_all
"""
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.db import engine
from app.logic.allocation import reallocate_customer
from app.logic.qr_code import ensure_customer_code
from app.models import Customer


def main() -> None:
    with Session(engine) as db:
        ids = list(db.scalars(select(Customer.id).order_by(Customer.id)))
        for customer_id in ids:
            reallocate_customer(db, customer_id)
            ensure_customer_code(db, db.get(Customer, customer_id))
            db.commit()
        print(f"{len(ids)} customer ka hisaab dobara ho gaya")


if __name__ == "__main__":
    main()
