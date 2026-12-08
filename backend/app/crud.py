"""Common database functions. Every route uses these; they work for any table (model).

Example:
    from app import crud
    from app.models import Customer

    page = crud.list_page(db, Customer, filters={"collector_id": 5},
                          search="ram", search_fields=["name", "mobile"], page=1)
    # page = {"items": [...], "page": 1, "page_size": 20, "total": 37, "has_next": True}

`filters`  = {column_name: value}. A list/tuple value means "any of these" (IN).
`where`    = extra SQLAlchemy conditions for special cases, e.g. [Payment.received_on >= d].
Tables with an `active` column hide inactive rows unless only_active=False.
"""
from decimal import Decimal

from fastapi import HTTPException
from sqlalchemy import func, or_, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.config import settings
from app.models import AuditLog, Setting


def _conditions(model, filters: dict | None, where: list | None, only_active: bool) -> list:
    conds = []
    for name, value in (filters or {}).items():
        column = getattr(model, name)
        if isinstance(value, (list, tuple, set)):
            conds.append(column.in_(list(value)))
        else:
            conds.append(column == value)
    if only_active and hasattr(model, "active"):
        conds.append(model.active.is_(True))
    conds.extend(where or [])
    return conds


def _search_condition(model, search: str | None, search_fields: list[str]):
    text = (search or "").strip()
    if not text or not search_fields:
        return None
    return or_(*[getattr(model, f).ilike(f"%{text}%") for f in search_fields])


def clean_page(page: int | None, page_size: int | None) -> tuple[int, int]:
    """Page starts at 1. Page size default 20, max 100."""
    page = max(1, page or 1)
    size = page_size or settings.default_page_size
    size = max(1, min(size, settings.max_page_size))
    return page, size


# ---------------------------------------------------------------- read


def get(db: Session, model, id: int):
    """One row by id (or None)."""
    return db.get(model, id)


def get_or_404(db: Session, model, id: int, *, filters: dict | None = None):
    """One row by id, or a 404 error. `filters` must also match (used for collector scope)."""
    row = db.get(model, id)
    if row is None or any(getattr(row, k) != v for k, v in (filters or {}).items()):
        raise HTTPException(404, "Nahi mila")
    return row


def get_by(db: Session, model, **filters):
    """First row matching filters (or None). Example: get_by(db, User, mobile="98...")."""
    return db.scalars(select(model).filter_by(**filters).limit(1)).first()


def list_page(
    db: Session,
    model,
    *,
    filters: dict | None = None,
    where: list | None = None,
    search: str | None = None,
    search_fields: list[str] | None = None,
    order_by=None,
    page: int | None = 1,
    page_size: int | None = None,
    only_active: bool = True,
) -> dict:
    """List rows with filters + search + ordering + pagination.
    order_by: a column or list of columns, e.g. Customer.name or [Payment.received_on.desc()].
    Default order: newest first (id desc)."""
    page, size = clean_page(page, page_size)
    conds = _conditions(model, filters, where, only_active)
    search_cond = _search_condition(model, search, search_fields or [])
    if search_cond is not None:
        conds.append(search_cond)

    total = db.scalar(select(func.count()).select_from(model).where(*conds))

    if order_by is None:
        order_by = [model.id.desc()]
    elif not isinstance(order_by, (list, tuple)):
        order_by = [order_by]

    stmt = select(model).where(*conds).order_by(*order_by).offset((page - 1) * size).limit(size)
    items = list(db.scalars(stmt))
    return {
        "items": items,
        "page": page,
        "page_size": size,
        "total": total,
        "has_next": page * size < total,
    }


def list_all(db: Session, model, *, filters: dict | None = None, where: list | None = None, order_by=None,
             only_active: bool = True, limit: int = 5000) -> list:
    """All rows (no pages) for internal use, e.g. sync of a collector's ~100 customers. Hard cap `limit`."""
    conds = _conditions(model, filters, where, only_active)
    if order_by is None:
        order_by = [model.id]
    elif not isinstance(order_by, (list, tuple)):
        order_by = [order_by]
    return list(db.scalars(select(model).where(*conds).order_by(*order_by).limit(limit)))


def count(db: Session, model, *, filters: dict | None = None, where: list | None = None,
          only_active: bool = True) -> int:
    conds = _conditions(model, filters, where, only_active)
    return db.scalar(select(func.count()).select_from(model).where(*conds))


def sum_of(db: Session, model, column_name: str, *, filters: dict | None = None,
           where: list | None = None, only_active: bool = True) -> Decimal:
    """Total of one column, e.g. sum_of(db, Payment, "amount", filters={"mode": "cash"}).
    Returns Decimal("0") when there are no rows."""
    conds = _conditions(model, filters, where, only_active)
    column = getattr(model, column_name)
    total = db.scalar(select(func.coalesce(func.sum(column), 0)).where(*conds))
    return Decimal(total)


# ---------------------------------------------------------------- write
# commit=False is used when several changes must be saved together (e.g. payment + allocation
# + audit). Then the caller does db.commit() once at the end.


def create(db: Session, model, data: dict, *, commit: bool = True):
    obj = model(**data)
    db.add(obj)
    if commit:
        db.commit()
        db.refresh(obj)
    else:
        db.flush()  # gets the new id without committing
    return obj


def update(db: Session, model, id: int, changes: dict, *, commit: bool = True):
    """Change some columns of one row. Returns the row, or None if not found."""
    obj = db.get(model, id)
    if obj is None:
        return None
    for name, value in changes.items():
        setattr(obj, name, value)
    if commit:
        db.commit()
        db.refresh(obj)
    else:
        db.flush()
    return obj


def soft_delete(db: Session, model, id: int, *, commit: bool = True):
    """Mark a row as removed (active=False). Rows are never really deleted."""
    if not hasattr(model, "active"):
        raise ValueError(f"{model.__name__} has no 'active' column")
    return update(db, model, id, {"active": False}, commit=commit)


def upsert_by_client_id(db: Session, model, data: dict, *, commit: bool = True):
    """For rows made on a phone (offline). Same client_id sent twice => saved only once.
    Returns (row, created). created=False means it was already there (nothing changed)."""
    existing = get_by(db, model, client_id=data["client_id"])
    if existing is not None:
        return existing, False
    try:
        with db.begin_nested():  # savepoint: if another request saved it at the same moment
            obj = model(**data)
            db.add(obj)
    except IntegrityError:
        return get_by(db, model, client_id=data["client_id"]), False
    if commit:
        db.commit()
        db.refresh(obj)
    return obj, True


def add_audit(db: Session, *, user_id: int | None, table_name: str, row_id: int, action: str,
              old_values: dict | None = None, new_values: dict | None = None,
              reason: str | None = None, commit: bool = False):
    """One line in audit_log: who changed what (old -> new). Usually saved together with the change."""
    return create(db, AuditLog, {
        "user_id": user_id, "table_name": table_name, "row_id": row_id, "action": action,
        "old_values": old_values, "new_values": new_values, "reason": reason,
    }, commit=commit)


# ---------------------------------------------------------------- custom queries
# Special queries that the common functions above cannot do go here (added in later milestones).


def _fernet():
    from cryptography.fernet import Fernet

    return Fernet(settings.fernet_key.encode())


def get_setting(db: Session, key: str, default: str | None = None) -> str | None:
    """Value from the settings table (admin settings). Secret values are decrypted here."""
    row = get_by(db, Setting, key=key)
    if row is None or row.value is None:
        return default
    return _fernet().decrypt(row.value.encode()).decode() if row.is_secret else row.value


def set_setting(db: Session, key: str, value: str | None, *, secret: bool = False, commit: bool = True):
    """Save a setting. secret=True => stored encrypted (e.g. statement password). Never logged."""
    stored = _fernet().encrypt(value.encode()).decode() if (secret and value) else value
    row = get_by(db, Setting, key=key)
    if row is None:
        return create(db, Setting, {"key": key, "value": stored, "is_secret": secret}, commit=commit)
    return update(db, Setting, row.id, {"value": stored, "is_secret": secret}, commit=commit)


def _json_safe(value):
    if value is None or isinstance(value, (bool, int, float, str)):
        return value
    return str(value)  # Decimal, date, datetime -> text for the audit log


def audit_values(data: dict) -> dict:
    """A dict made safe for the audit log (Decimal/date become text)."""
    return {k: _json_safe(v) for k, v in data.items()}


def changed_values(obj, changes: dict) -> tuple[dict, dict]:
    """Which columns really change: returns (old_values, new_values) for the audit log."""
    old, new = {}, {}
    for name, value in changes.items():
        if getattr(obj, name) != value:
            old[name] = _json_safe(getattr(obj, name))
            new[name] = _json_safe(value)
    return old, new
