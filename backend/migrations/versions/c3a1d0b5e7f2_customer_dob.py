"""customer dob (janm tithi) — client ne maangi, 09-12-2026

Revision ID: c3a1d0b5e7f2
Revises: 91bef3a76764
Create Date: 2026-12-09 12:00:00

"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa


revision: str = 'c3a1d0b5e7f2'
down_revision: Union[str, Sequence[str], None] = '91bef3a76764'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.add_column('customers', sa.Column('dob', sa.Date(), nullable=True))


def downgrade() -> None:
    op.drop_column('customers', 'dob')
