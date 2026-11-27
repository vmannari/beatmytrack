"""Boundary and tie semantics for ranked replay admission."""
import uuid
from concurrent.futures import ThreadPoolExecutor
from threading import Event

import pytest
from test_domains import domain, ticket, upload  # noqa: F401

from bmt_backend.economy_models import LeaderboardTieNode
from bmt_backend.ranked_verification import needs_detailed_check
from bmt_backend.track_models import Board, TrackVersion, VersionFinisher


def test_population_boundary_and_shared_twentieth_rank(domain):  # noqa: F811
    version = upload(domain)
    issued = ticket(domain, version)
    with domain.factory() as session:
        board = session.get(Board, issued["board_id"])
        track = session.get(TrackVersion, board.version_id)
        existing, new = domain.players["Creator"], domain.players["Alice"]
        session.add(VersionFinisher(version_id=track.id, player_id=existing, board_count=2))
        track.verified_finishers = 999
        session.flush()
        assert not needs_detailed_check(session, board, new, 100, 0)
        track.verified_finishers = 1000
        session.flush()
        assert not needs_detailed_check(session, board, existing, 100, 0)
        assert needs_detailed_check(session, board, new, 100, 0)
        track.verified_finishers = 1001
        for i in range(20):
            session.add(LeaderboardTieNode(board_id=board.id, time_ticks=10+i, prefix=str(uuid.uuid4()),
                                           leaf=True, parent=None, total=1))
        session.flush()
        assert needs_detailed_check(session, board, existing, 29, 35)
        assert not needs_detailed_check(session, board, existing, 30, 35)
        assert not needs_detailed_check(session, board, existing, 28, 28)


def test_simultaneous_thousandth_and_next_finisher(domain):  # noqa: F811
    if not domain.postgres:
        pytest.skip("PostgreSQL row-lock concurrency")
    version = upload(domain)
    board_id = ticket(domain, version)["board_id"]
    with domain.factory.begin() as session:
        session.get(TrackVersion, version["version_id"]).verified_finishers = 999
    started = Event()

    def next_finisher():
        with domain.factory.begin() as session:
            board = session.get(Board, board_id)
            started.set()
            return needs_detailed_check(session, board, domain.players["Bob"], 100, 0)

    with ThreadPoolExecutor(max_workers=1) as pool:
        with domain.factory.begin() as session:
            board = session.get(Board, board_id)
            assert not needs_detailed_check(session, board, domain.players["Alice"], 105, 0)
            future = pool.submit(next_finisher)
            assert started.wait(timeout=5)
            session.get(TrackVersion, board.version_id).verified_finishers = 1000
        assert future.result(timeout=10)
