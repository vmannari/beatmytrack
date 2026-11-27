"""Omit only exact preview identities explicitly retained by the caller."""
import hashlib

from .storage import canonical_json

CARD_STATS = ("rating_count", "rating_average", "verified_finishers")


def compact_previews(result, known):
    known = set(known)
    for item in result.get("items", []):
        if "points" not in item:
            continue
        digest = hashlib.sha256(canonical_json(item["points"])).hexdigest()
        item["preview_hash"] = digest
        if digest in known:
            del item["points"]
    return result


def reuse_cards(page, known_cards):
    # compact_previews has already hashed every outline, including omitted ones.
    cards = [{key: value for key, value in row.items() if key != "points" and key not in CARD_STATS}
             for row in page["items"]]
    if not cards:
        return page
    signature = hashlib.sha256(canonical_json(cards)).hexdigest()
    page["cards_hash"] = signature
    if signature == known_cards:
        page["card_stats"] = [[row[key] for key in CARD_STATS] for row in page["items"]]
        page["items"] = []
    return page
