"""Pin new ticket evidence requirements and record how a race was verified."""
import sqlalchemy as sa
from alembic import op

revision = "0079_tiered_verification"
down_revision = "0078_daily_lap_revisions"
branch_labels = None
depends_on = None


def upgrade():
    op.add_column("run_tickets", sa.Column("tiered_verification", sa.Boolean(),
                                          nullable=False, server_default=sa.false()))
    op.add_column("runs", sa.Column("verification_method", sa.String(32)))


def downgrade():
    op.drop_column("runs", "verification_method")
    op.drop_column("run_tickets", "tiered_verification")
