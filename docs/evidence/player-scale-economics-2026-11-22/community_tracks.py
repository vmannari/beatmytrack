"""Reproduce the community-track sensitivity using the November 22 EUR price snapshot."""
import json
from pathlib import Path
from statistics import mean

prices = json.loads(Path(__file__).with_name("regional-costs.json").read_text(encoding="utf-8"))
rates = prices["price_tiers"]
GIB = 1024**3
DAU = 1_000_000
RACES_PER_DAY = DAU * 10
MONTH = 30
EU_DELIVERY = "0C22-3157-F0C9"
COMMUNITY_BYTES = [2732, 3032, 3142, 3346, 5917, 6864]


def charge(sku, quantity):
    tiers = rates[sku]["tiers"]
    return sum(max(0, min(quantity, tiers[i+1][0] if i+1 < len(tiers) else quantity) - start) * price
               for i, (start, price) in enumerate(tiers))


def retention_delta(fraction, hot_days, replica):
    # Replace the 1% retained for a year in the baseline, leaving other costs fixed.
    extra_daily_runs = RACES_PER_DAY * (fraction - .01)
    sql_gib = extra_daily_runs * (365 - hot_days) * 3 * 1024 / GIB
    object_gib = extra_daily_runs * (365 - hot_days - 7) * 50 * 1024 / GIB
    disks = charge("D901-4910-1FD2", 1.3 * sql_gib)
    if replica:
        disks += charge("B14E-2B60-F10B", 1.3 * sql_gib)
    return disks + charge("FB45-227E-BC1B", 2 * sql_gib) + charge("A703-5CB6-E0BF", object_gib)


if __name__ == "__main__":
    for opens in (1, 10, 30):
        for size in (mean(COMMUNITY_BYTES), 64*1024, 256*1024):
            gib = DAU * MONTH * opens * size / GIB
            print(f"{opens:2} downloads/day, {size:9.1f} bytes: {gib:9.0f} GiB, EUR {charge(EU_DELIVERY, gib):,.0f}")
    for case in prices["cases"]:
        if case["dau"] != DAU or case["profile"] != "reference":
            continue
        high = case["sizing"] == "higher"
        assert retention_delta(.01, 90, high) == 0
        for share in (.01, .1, .5, 1):
            total = case["cost_eur_month"] + 1.2 * retention_delta(share, 90, high)
            print(f"{case['sizing']:6} {share:4.0%} retained: EUR {total:,.0f} / month; 5x net receipts EUR {5*total:,.0f}")
    for seconds in (.1, 1.58):
        slots = RACES_PER_DAY / 86400 * seconds / .6
        seconds_allocated = slots * MONTH * 86400
        worker_cost = charge("F7DC-B124-640A", seconds_allocated) + charge("F30E-913C-E55A", seconds_allocated * .75)
        print(f"{seconds}s per race: {slots:.1f} average workers, {slots*5:.1f} at 5x peak, EUR {worker_cost:,.0f} / month")
