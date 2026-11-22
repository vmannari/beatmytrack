"""Invalidate daily standings when a daily PB or its owner's eligibility changes."""
import sqlalchemy as sa
from alembic import op

revision = "0078_daily_lap_revisions"
down_revision = "0077_telemetry_loss_sources"
branch_labels = None
depends_on = None


def triggers(sqlite):
    different = "IS NOT" if sqlite else "IS DISTINCT FROM"
    for event, refs in (("INSERT", "NEW.board_id"), ("DELETE", "OLD.board_id"),
                        ("UPDATE", "OLD.board_id,NEW.board_id")):
        changed = " OR ".join(f"OLD.{key} {different} NEW.{key}" for key in
                              ("day", "board_id", "player_id", "time_ticks")) if event == "UPDATE" else ""
        yield "daily_pb_" + event.lower(), event, "track_of_day_bests", changed, refs
    changed = " OR ".join(f"OLD.{key} {different} NEW.{key}" for key in ("disabled", "deleted_at", "is_test_driver"))
    yield "daily_owner_eligibility", "UPDATE OF disabled,deleted_at,is_test_driver", "players", changed, (
        "SELECT board_id FROM track_of_day_bests WHERE player_id=NEW.id")


def upgrade():
    sqlite = op.get_bind().dialect.name == "sqlite"
    op.add_column("boards", sa.Column("daily_lap_revision", sa.BigInteger(), nullable=False, server_default="0"))
    op.create_index("ix_daily_best_owner_board", "track_of_day_bests", ["player_id", "board_id"])
    for name, event, table, changed, refs in triggers(sqlite):
        action = f"UPDATE boards SET daily_lap_revision=daily_lap_revision+1 WHERE id IN ({refs});"
        condition = f" WHEN ({changed})" if changed else ""
        if sqlite:
            op.execute(f"CREATE TRIGGER {name} AFTER {event} ON {table}{condition} BEGIN {action} END")
        else:
            op.execute(f"CREATE FUNCTION bmt_{name}() RETURNS trigger LANGUAGE plpgsql AS $$ "
                       f"BEGIN {action} RETURN NULL; END $$")
            op.execute(f"CREATE TRIGGER {name} AFTER {event} ON {table} FOR EACH ROW{condition} "
                       f"EXECUTE FUNCTION bmt_{name}()")


def downgrade():
    sqlite = op.get_bind().dialect.name == "sqlite"
    for name, _event, table, _changed, _refs in triggers(sqlite):
        op.execute(f"DROP TRIGGER {name}" + ("" if sqlite else f" ON {table}"))
        if not sqlite:
            op.execute(f"DROP FUNCTION bmt_{name}()")
    op.drop_index("ix_daily_best_owner_board", table_name="track_of_day_bests")
    op.drop_column("boards", "daily_lap_revision")
