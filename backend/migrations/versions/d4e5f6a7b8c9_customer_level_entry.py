"""client round 3 (11/14-12-2026): entry customer ki, ek customer = ek QR, mobile baad me, location hatao

- payments.rd_account_id khaali chal sakta hai (nayi entry customer ki; khaton me allocations se batti hai)
- payments.edited_at (kab badli)
- customers: mobile khaali chal sakta hai, qr_code (customer ka QR), client_id (phone par bana)
- rd_accounts: qr_code khaali chal sakta hai (naye khate), band_on, client_id, created_by
- GPS hataya (client: location kahin nahi): customers.home_lat/lng, payments.lat/lng, visits.lat/lng — data bhi gaya

Deploy ke baad ek baar:  python -m app.reallocate_all   (purani entries naye niyam se dobara)

Revision ID: d4e5f6a7b8c9
Revises: c3a1d0b5e7f2
Create Date: 2026-12-14 09:00:00

"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa


revision: str = 'd4e5f6a7b8c9'
down_revision: Union[str, Sequence[str], None] = 'c3a1d0b5e7f2'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.alter_column('payments', 'rd_account_id', existing_type=sa.Integer(), nullable=True)
    op.add_column('payments', sa.Column('edited_at', sa.DateTime(timezone=True), nullable=True))

    op.alter_column('customers', 'mobile', existing_type=sa.String(15), nullable=True)
    op.add_column('customers', sa.Column('qr_code', sa.String(8), nullable=True))
    op.create_unique_constraint('uq_customers_qr_code', 'customers', ['qr_code'])
    op.add_column('customers', sa.Column('client_id', sa.Uuid(), nullable=True))
    op.create_unique_constraint('uq_customers_client_id', 'customers', ['client_id'])

    op.alter_column('rd_accounts', 'qr_code', existing_type=sa.String(8), nullable=True)
    op.add_column('rd_accounts', sa.Column('band_on', sa.Date(), nullable=True))
    op.add_column('rd_accounts', sa.Column('client_id', sa.Uuid(), nullable=True))
    op.create_unique_constraint('uq_rd_accounts_client_id', 'rd_accounts', ['client_id'])
    op.add_column('rd_accounts', sa.Column('created_by', sa.Integer(), nullable=True))
    op.create_foreign_key('fk_rd_accounts_created_by', 'rd_accounts', 'users', ['created_by'], ['id'])
    # pehle se band khate: jis din aakhri baar badle, usi din band maano
    op.execute("UPDATE rd_accounts SET band_on = (updated_at AT TIME ZONE 'Asia/Kolkata')::date "
               "WHERE status IN ('discontinued', 'matured', 'closed')")

    for table, cols in (('customers', ('home_lat', 'home_lng')), ('payments', ('lat', 'lng')),
                        ('visits', ('lat', 'lng'))):
        for col in cols:
            op.drop_column(table, col)


def downgrade() -> None:
    for table, cols in (('customers', ('home_lat', 'home_lng')), ('payments', ('lat', 'lng')),
                        ('visits', ('lat', 'lng'))):
        for col in cols:
            op.add_column(table, sa.Column(col, sa.Numeric(9, 6), nullable=True))
    op.drop_constraint('fk_rd_accounts_created_by', 'rd_accounts', type_='foreignkey')
    op.drop_column('rd_accounts', 'created_by')
    op.drop_constraint('uq_rd_accounts_client_id', 'rd_accounts', type_='unique')
    op.drop_column('rd_accounts', 'client_id')
    op.drop_column('rd_accounts', 'band_on')
    op.drop_constraint('uq_customers_client_id', 'customers', type_='unique')
    op.drop_column('customers', 'client_id')
    op.drop_constraint('uq_customers_qr_code', 'customers', type_='unique')
    op.drop_column('customers', 'qr_code')
    op.drop_column('payments', 'edited_at')
    # (mobile / qr_code / rd_account_id phir se "zaroori" nahi kiye: khaali rows ho sakti hain)
