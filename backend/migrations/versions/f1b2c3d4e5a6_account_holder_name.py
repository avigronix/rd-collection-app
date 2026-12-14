"""rd_accounts.holder_name (khata-dharak) + payments.paid_by_name (aaj paisa kisne diya) — parivaar ke khate
ek head customer me, client 14-12-2026

Revision ID: f1b2c3d4e5a6
Revises: d4e5f6a7b8c9
Create Date: 2026-12-14 12:00:00

"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa


revision: str = 'f1b2c3d4e5a6'
down_revision: Union[str, Sequence[str], None] = 'd4e5f6a7b8c9'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.add_column('rd_accounts', sa.Column('holder_name', sa.String(length=100), nullable=True))
    op.add_column('payments', sa.Column('paid_by_name', sa.String(length=100), nullable=True))


def downgrade() -> None:
    op.drop_column('payments', 'paid_by_name')
    op.drop_column('rd_accounts', 'holder_name')
