"""Build an isolated historical database and carry its race records through the real migrations."""
from contextlib import contextmanager
from uuid import uuid4

from alembic import command
from sqlalchemy import MetaData, Table, create_engine, select

from bmt_backend.db import Base, make_engine
from bmt_backend.migrate import configuration, upgrade


@contextmanager
def upgraded_race_database(domain, tmp_path, revision):
    original = domain.app.state.engine
    schema = "test_races_" + uuid4().hex if original.dialect.name == "postgresql" else ""
    if schema:
        with original.begin() as connection:
            connection.exec_driver_sql("CREATE SCHEMA " + schema)
        engine = create_engine(original.url, connect_args={"options": "-c search_path=" + schema})
    else:
        engine = make_engine("sqlite:///" + (tmp_path / "legacy-races.sqlite").as_posix())
    try:
        command.upgrade(configuration(engine), revision)
        metadata = MetaData()
        tables = ("players", "tracks", "track_versions", "boards", "run_tickets", "runs", "personal_bests")
        with domain.factory() as source, engine.begin() as target:
            for name in tables:
                legacy = Table(name, metadata, autoload_with=target)
                current = Base.metadata.tables[name]
                rows = source.execute(select(*(current.c[column.name] for column in legacy.columns))).mappings()
                for row in rows:
                    target.execute(legacy.insert().values(dict(row)))
        upgrade(engine)
        yield engine
    finally:
        engine.dispose()
        if schema:
            with original.begin() as connection:
                connection.exec_driver_sql("DROP SCHEMA " + schema + " CASCADE")
