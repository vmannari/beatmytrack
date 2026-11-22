"""Small pages and nearby flying-lap comparisons from the existing snapshot."""
from bisect import bisect_left, bisect_right
from functools import cache

from fastapi import HTTPException
from sqlalchemy import select, tuple_

from .board_reads import best_lap_times, comparison_statements
from .cursors import decode_cursor, encode_cursor
from .daily_verified_laps import board_id, overlay, scores
from .identity_models import Player
from .track_models import Board, digest


def build(session, context, population, player, *, limit, cursor, around, candidate, artificial):
    public_id = digest({"version_id": context["version_id"], **context["manifest"]})
    test_id = digest({"version_id": context["version_id"], **context["manifest"], "test_population": True})
    day_board = board_id(context)
    board_ids = [public_id, test_id] if artificial else [public_id]
    rows = session.execute(select(Board.id, Board.stats_revision, Board.lap_revision, Board.daily_lap_revision)
                           .where(Board.id.in_([*board_ids, day_board])).order_by(Board.id))
    revisions = [(row.id, row.daily_lap_revision) if row.id == day_board else
                 (row.id, row.stats_revision, row.lap_revision) for row in rows]
    generation = digest([context["generation"], context["day"], public_id, artificial, revisions])

    @cache
    def lap_sources():
        sources = [best_lap_times(public_id, session), scores(context).subquery()]
        if artificial:
            sources.append(best_lap_times(test_id, session, test_population=True))
        return sources

    population = overlay(session, context, population, lap_sources, generation, artificial)
    owner = player.id if player else ""
    if owner and population.own is not None:
        # Read only the authenticated driver's accepted PB while the shared
        # snapshot catches up; client comparison ticks never enter this map.
        _, latest = comparison_statements(session, board_ids,
                                         public_id, test_id, artificial, player_id=owner)
        verified = session.scalar(select(latest.c.time_ticks))
        previous = population.own.get(owner)
        if verified is not None and (previous is None or verified < previous):
            generation = digest([generation, owner, verified])
            from .histogram_population import HistogramPopulation
            population = HistogramPopulation.from_rows({**population.own, owner: verified}.items(),
                                                       population.stored_grid)
    own = population.own.get(owner) if population.own is not None else None
    # Nearby pages reserve one slot for the candidate drawn by the client.
    neighbours = max(0, limit-1)
    context = {**context, "generation": generation}
    anchor = None
    if cursor:
        anchor = decode_cursor(cursor)
        if (anchor.get("generation") != context["generation"] or anchor.get("board") != public_id
                or anchor.get("day") != context["day"] or type(anchor.get("ticks")) is not int
                or not isinstance(anchor.get("player"), str)):
            raise HTTPException(422, "LAP_STANDINGS_CHANGED")
    if population.own is not None:
        ordered = sorted((ticks, identity) for identity, ticks in population.own.items())
        start = bisect_right(ordered, (anchor["ticks"], anchor["player"])) if anchor else 0
        if around and candidate:
            ordered = [row for row in ordered if row[1] != owner]
            start = max(0, min(bisect_left(ordered, (candidate, ""))-neighbours//2,
                               len(ordered)-neighbours))
            rows = ordered[start:start+neighbours]
        else:
            rows = ordered[start:start+limit+1]
        identities = {identity for _, identity in rows} | ({owner} if owner else set())
        names = {row.id: (row.display_name, row.country_code) for row in session.execute(
            select(Player.id, Player.display_name, Player.country_code).where(
            Player.id.in_(identities), Player.disabled.is_(False), Player.deleted_at.is_(None)))}
        raw = [(ticks, identity, *names[identity]) for ticks, identity in rows if identity in names]
    else:
        sources = lap_sources()
        if owner:
            own_queries = [select(source.c.time_ticks).where(source.c.player_id == owner) for source in sources]
            own = min(session.scalars(own_queries[0].union_all(*own_queries[1:])), default=None)
        if around and candidate:
            before = window(session, sources, neighbours, candidate=candidate, owner=owner, before=True)
            after = window(session, sources, neighbours, candidate=candidate, owner=owner)
            before_count = min(len(before), max(neighbours//2, neighbours-len(after)))
            raw = list(reversed(before[:before_count])) + after[:neighbours-before_count]
        else:
            raw = window(session, sources, limit+1, anchor=anchor)
        names = {row.id: (row.display_name, row.country_code) for row in session.execute(
            select(Player.id, Player.display_name, Player.country_code).where(Player.id == owner))}
    count = population.cumulative[-1]
    leader = population.ticks[0] if population.ticks else 0

    def row(ticks, identity, name, country):
        faster = population.cumulative[bisect_left(population.ticks, ticks)]
        if around and candidate and identity != owner:
            faster += int(candidate < ticks) - int(own is not None and own < ticks)
        return {"player_id": identity, "display_name": name, "country_code": country, "time_ticks": ticks,
                "rank": max(1, 1+faster),
                "gap_ticks": max(0, ticks-leader)}

    items = [row(*item) for item in raw[:limit]]
    comparison = population.position(candidate, own) if candidate else None
    if candidate and comparison is None:
        comparison = {"position": 1, "population": max(1, count), "top_percent": 1, "candidate_ticks": candidate}
    return {**context, "board_id": public_id, "starts_at": context["day"]*86400,
            "population": comparison["population"] if comparison else count,
            "items": items, "player": row(own, owner, *names[owner]) if own and owner in names else None,
            "comparison": comparison,
            "next_cursor": encode_cursor({"generation": context["generation"], "board": public_id,
                "day": context["day"], "ticks": raw[limit-1][0], "player": raw[limit-1][1]})
                if not around and len(raw) > limit else None}

def window(session, sources, size, *, anchor=None, candidate=None, owner="", before=False):
    """Seek in each PB index. Only the fastest eligible source represents each player."""
    rows = []
    for index, source in enumerate(sources):
        ticks, player = source.c.time_ticks, source.c.player_id
        query = select(ticks, player, Player.display_name, Player.country_code).join(
            Player, Player.id == player).where(Player.deleted_at.is_(None))
        if anchor:
            query = query.where(tuple_(ticks, player) > (anchor["ticks"], anchor["player"]))
        if candidate is not None:
            query = query.where(player != owner, ticks < candidate if before else ticks >= candidate)
        for other_index, other in enumerate(sources):
            if other_index == index:
                continue
            better = other.c.time_ticks <= ticks if other_index < index else other.c.time_ticks < ticks
            query = query.where(~select(other.c.player_id).where(other.c.player_id == player, better)
                                .correlate(source).exists())
        ordering = (ticks.desc(), player.desc()) if before else (ticks, player)
        rows.extend(session.execute(query.order_by(*ordering).limit(size)))
    return sorted(rows, key=lambda row: (row[0], row[1]), reverse=before)[:size]
