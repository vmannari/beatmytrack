"""Board identity, consistent read sessions and eligible best-time populations."""
from typing import Annotated

from fastapi import Depends, HTTPException, Request
from sqlalchemy import func, literal, or_, select, text
from sqlalchemy.orm import Session

from .contracts import current_manifest
from .db import get_session
from .histogram_population import SNAPSHOT_OWN_LIMIT, HistogramPopulation
from .identity_models import Player
from .security import bearer, current_player
from .track_models import BoardTimeCount, PersonalBest, TrackVersion

PINNED_FIELDS = (
    "engine_version",
    "verifier_version",
    "rules_key",
    "physics_version",
    "compiler_version",
    "track_schema",
    "replay_schema",
    "tick_rate",
    "laps",
)


def leaderboard_session(request: Request, credentials=Depends(bearer), session=Depends(get_session)):
    """Every population/count/window projection observes one database snapshot."""
    if credentials is not None:
        current_player(request,credentials,session)
    # Share the authenticated request's one connection and transaction. The
    # later Auth dependency reuses the request-scoped validated identity.
    session.commit()
    engine = request.app.state.engine
    if engine.dialect.name == "postgresql":
        session.connection(execution_options={"isolation_level":"REPEATABLE READ"})
        session.execute(text("SET TRANSACTION READ ONLY"))
    elif engine.dialect.name == "sqlite":
        connection = session.connection()
        if not connection.connection.driver_connection.in_transaction:
            connection.exec_driver_sql("BEGIN")
    yield session


BoardDB = Annotated[Session, Depends(leaderboard_session)]


def board_manifest(version: TrackVersion, vehicle_id: str) -> dict:
    manifest = current_manifest(version.manifest)
    vehicle = manifest.get("vehicles", {}).get(vehicle_id)
    if vehicle is None:
        raise HTTPException(422, "Vehicle is not allowed by the server manifest")
    pinned = {
        **{field: manifest[field] for field in PINNED_FIELDS},
        "track_content_hash": manifest["track_content_hash"],
        "vehicle_id": vehicle_id,
        "handling_version": vehicle["handling_version"],
        "config_hash": vehicle["config_hash"],
    }
    return pinned


def best_lap_times(board_id, session, *, test_population=False, player_id=None):
    """Read one durable flying PB per eligible driver; never scan attempts."""
    from .track_models import LapBestState, LapPersonalBest
    state = session.get(LapBestState, board_id)
    if state is not None and not state.complete:
        raise RuntimeError("Flying-lap PB backfill is incomplete")
    statement = select(LapPersonalBest.player_id, LapPersonalBest.time_ticks).join(
        Player, Player.id == LapPersonalBest.player_id).join(PersonalBest,
        (PersonalBest.board_id == LapPersonalBest.board_id) & (PersonalBest.player_id == LapPersonalBest.player_id)).where(
        LapPersonalBest.board_id == board_id, Player.disabled.is_(False), Player.deleted_at.is_(None))
    if not test_population:
        statement = statement.where(Player.is_test_driver.is_(False))
    elif state is not None:
        statement = statement.where(or_(Player.is_test_driver.is_(False), LapPersonalBest.source_created_at >= state.cutoff))
    if player_id is not None:
        statement = statement.where(LapPersonalBest.player_id == player_id)
    return statement.subquery()


def comparison_statements(session, board_ids, public_id, test_id, include_artificial, player_id=None):
    """Identical eligibility/deduplication for distributions and personal markers."""
    race_statement = select(PersonalBest.player_id, func.min(PersonalBest.time_ticks).label("time_ticks")).join(
        Player, Player.id == PersonalBest.player_id).where(PersonalBest.board_id.in_(board_ids), Player.disabled.is_(False))
    if not include_artificial:
        race_statement = race_statement.where(Player.is_test_driver.is_(False))
    if player_id is not None:
        race_statement = race_statement.where(PersonalBest.player_id == player_id)
    races = race_statement.group_by(PersonalBest.player_id).subquery()
    public_laps = best_lap_times(public_id, session, player_id=player_id)
    laps = public_laps
    if include_artificial:
        test_laps = best_lap_times(test_id, session, test_population=True, player_id=player_id)
        combined = select(public_laps.c.player_id, public_laps.c.time_ticks).union_all(
            select(test_laps.c.player_id, test_laps.c.time_ticks)).subquery()
        laps = select(combined.c.player_id, func.min(combined.c.time_ticks).label("time_ticks")).group_by(combined.c.player_id).subquery()
    return races, laps


def comparison_own_times(session, *, board_ids, public_id, test_id, include_artificial, player_id, metrics):
    if not metrics:
        return {}
    from .track_models import LapBestState, LapPersonalBest
    queries = []
    if "race" in metrics:
        query = select(literal("race"), func.min(PersonalBest.time_ticks)).join(
            Player, Player.id == PersonalBest.player_id).where(PersonalBest.player_id == player_id,
                PersonalBest.board_id.in_(board_ids), Player.disabled.is_(False))
        if not include_artificial:
            query = query.where(Player.is_test_driver.is_(False))
        queries.append(query)
    if "best_lap" in metrics:
        query = select(literal("best_lap"), func.min(LapPersonalBest.time_ticks)).select_from(LapPersonalBest).join(
            Player, Player.id == LapPersonalBest.player_id).join(PersonalBest,
                (PersonalBest.board_id == LapPersonalBest.board_id) & (PersonalBest.player_id == LapPersonalBest.player_id))
        query = query.outerjoin(LapBestState, LapBestState.board_id == LapPersonalBest.board_id).where(
            LapPersonalBest.player_id == player_id, Player.disabled.is_(False), Player.deleted_at.is_(None))
        public = (LapPersonalBest.board_id == public_id) & Player.is_test_driver.is_(False)
        if include_artificial:
            private = (LapPersonalBest.board_id == test_id) & or_(Player.is_test_driver.is_(False),
                LapPersonalBest.source_created_at >= func.coalesce(LapBestState.cutoff, 0))
            query = query.where(or_(public, private))
        else:
            query = query.where(public)
        queries.append(query)
    statement = queries[0].union_all(*queries[1:]) if len(queries) > 1 else queries[0]
    return dict(session.execute(statement).all())


def comparison_populations(session, board_ids, public_id, test_id, include_artificial):
    """SQL aggregates return distinct ticks, never the unbounded driver mapping."""
    races, laps = comparison_statements(session, board_ids, public_id, test_id, include_artificial)
    fields = []
    for metric, source in (("race", races), ("best_lap", laps)):
        if metric == "race" and not include_artificial and board_ids == [public_id]:
            # Existing transactional PB triggers already maintain these counts.
            frequencies = session.execute(select(BoardTimeCount.time_ticks, BoardTimeCount.public_count)
                .where(BoardTimeCount.board_id == public_id, BoardTimeCount.public_count > 0)
                .order_by(BoardTimeCount.time_ticks)).all()
        else:
            frequencies = session.execute(select(source.c.time_ticks, func.count())
                .group_by(source.c.time_ticks).order_by(source.c.time_ticks)).all()
        population = sum(count for _ticks, count in frequencies)
        own = None
        if population <= SNAPSHOT_OWN_LIMIT and (not fields or fields[0].own is not None):
            rows = session.execute(select(source).limit(SNAPSHOT_OWN_LIMIT + 1)).all()
            if len(rows) <= SNAPSHOT_OWN_LIMIT:
                own = dict(rows)
        fields.append(HistogramPopulation.from_frequencies(frequencies, own))
    return tuple(fields)
