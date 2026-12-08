"""Pehla admin (owner) banane ki command. Backend folder me chalao:

    python -m app.create_admin

Naam, mobile aur password poochega. Password screen par nahi dikhega.
"""
from getpass import getpass

from app import crud
from app.auth import hash_secret
from app.db import SessionLocal
from app.models import User
from app.schemas import clean_mobile


def create_admin(db, name: str, mobile: str, password: str) -> User:
    mobile = clean_mobile(mobile)
    if len(password) < 6:
        raise ValueError("Password kam se kam 6 akshar ka ho")
    if crud.get_by(db, User, mobile=mobile):
        raise ValueError("Is mobile se user pehle se hai")
    return crud.create(db, User, {
        "name": name.strip(), "mobile": mobile, "role": "admin", "password_hash": hash_secret(password),
    })


def main():
    name = input("Admin ka naam: ")
    mobile = input("Mobile (10 digit): ")
    password = getpass("Password (kam se kam 6 akshar): ")
    if password != getpass("Password dobara: "):
        print("Dono password alag hain. Dobara chalao.")
        return
    with SessionLocal() as db:
        try:
            user = create_admin(db, name, mobile, password)
        except ValueError as e:
            print(f"Galti: {e}")
            return
    print(f"Admin ban gaya: {user.name} ({user.mobile}). Ab app/docs me login karo.")


if __name__ == "__main__":
    main()
