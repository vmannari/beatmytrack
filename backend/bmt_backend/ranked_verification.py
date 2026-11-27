"""Select detailed checks at the point where a public race best would change."""
from sqlalchemy import select

from .economy_models import LeaderboardTieNode
from .track_models import Board, TrackVersion, VersionFinisher


def needs_detailed_check(session, board, player_id, ticks, previous_best):
    if previous_best and previous_best <= ticks:
        return False
    # Use public PB leaves in race-time order. Tied times have the same
    # displayed rank. At most twenty faster drivers need to be examined.
    leaf = LeaderboardTieNode
    faster = select(leaf.prefix).where(leaf.board_id == board.id, leaf.leaf.is_(True),
                                       leaf.time_ticks < ticks).order_by(leaf.time_ticks, leaf.prefix)
    if session.scalar(faster.offset(19).limit(1)) is not None:
        return False
    # Serialize qualification with concurrent first finishes, in the same
    # board -> version order used by the PB projection triggers.
    session.execute(select(Board.id).where(Board.id == board.id).with_for_update()).one()
    drivers = session.scalar(select(TrackVersion.verified_finishers)
                             .where(TrackVersion.id == board.version_id).with_for_update())
    if drivers < 1000:
        return False
    if drivers == 1000 and session.get(VersionFinisher, (board.version_id, player_id)) is not None:
        return False
    return session.scalar(faster.offset(19).limit(1)) is None
