"""Exercise Studio through /admin with the real local reports and an isolated fixture."""

import os
from datetime import datetime, timezone
from pathlib import Path
from urllib.parse import parse_qs, urlsplit
from uuid import uuid4

import pytest
from test_studio_platform import ANALYST, MONITOR, OWNER, observation

from bmt_backend.studio_finance import import_admob
from bmt_backend.studio_platform_models import AnalysisDay, AnalysisState, StudioStaff
from bmt_backend.track_models import now

browser_tools = pytest.importorskip("playwright.sync_api")
pytest_plugins = ("test_studio_platform",)


def create_case(client, title):
    response = client.post("/v1/admin/cases", headers=OWNER,
                           json={"command_id": str(uuid4()), "title": title})
    assert response.status_code == 200, response.text
    return response.json()["id"]


def seed_reports(app, client, player):
    stamp = now()
    day = stamp // 86400
    with app.state.session_factory() as db:
        state = db.get(AnalysisState, 1)
        db.add(StudioStaff(id="support-operator", display_name="Case reviewer", role="owner"))
        state.started_at = (day - 6) * 86400
        state.processed_through = state.latest_client_at = stamp
        for offset, count in enumerate([7, 11, 9, 14, 12, 16, 10]):
            for person in range(count):
                db.add(AnalysisDay(day=day - 6 + offset, player_id=player if not person else f"driver-{person}",
                                   dimension="mobile", platform="android", build_id="review-build",
                                   counters={"active": 1, "race_started": 3, "race_accepted": 2},
                                   first_at=(day - 6 + offset) * 86400, last_at=(day - 6 + offset) * 86400))
        db.commit()
        for index, (offset, currency, micros) in enumerate([
            (5, "EUR", 0), (4, "EUR", 2500000), (3, "EUR", 3500000), (2, "EUR", 7500000),
            (2, "EUR", 7000000), (1, "EUR", -500000), (1, "USD", 3500000),
        ]):
            date = datetime.fromtimestamp(stamp - offset * 86400, timezone.utc).strftime("%Y%m%d")
            import_admob(db, "accounts/pub-12345678", [
                {"header": {"localizationSettings": {"currencyCode": currency}}},
                {"row": {"dimensionValues": {"DATE": {"value": date}, "APP": {"value": "fixture"}},
                         "metricValues": {"ESTIMATED_EARNINGS": {"microsValue": str(micros)}}}},
                {"footer": {"matchingRowCount": 1}}], stamp - 10 + index)
    ticket = create_case(client, "Purchase completed, item missing")
    create_case(client, "Race result still pending")
    triage = client.post(f"/v1/admin/cases/{ticket}/triage", headers=OWNER, json={
        "command_id": str(uuid4()), "expected_revision": 0, "priority": "urgent",
        "due_at": stamp + 3600, "assignee": "support-operator", "reason": "Test the response queue"})
    assert triage.status_code == 200, triage.text
    assert client.post("/v1/monitor/fixture/observations", headers=MONITOR,
                       json=observation(stamp, True)).status_code == 200
    return ticket


def test_case_priority_and_daily_earnings(platform):
    app, client, player, _ = platform
    ticket = seed_reports(app, client, player)
    for priority, title in [("urgent", "Purchase completed, item missing"), ("normal", "Race result still pending")]:
        items = client.get("/v1/admin/cases", params={"priority": priority}, headers=ANALYST).json()["items"]
        assert [item["title"] for item in items] == [title]
        assert items[0]["priority"] == priority
    assert client.get("/v1/admin/cases?priority=invalid", headers=ANALYST).status_code == 422
    assert client.get("/v1/admin/cases?priority=urgent").status_code == 401
    summary = client.get("/v1/admin/finance", headers=ANALYST).json()
    assert "daily_ads" not in summary
    daily = client.get("/v1/admin/finance?daily=true", headers=ANALYST).json()["daily_ads"]
    for total in summary["money"]:
        amounts = [r for r in daily if r["currency"] == total["currency"]]
        assert sum(r["amount_micros"] for r in amounts) == total["amount_micros"]
        assert sum(r["entries"] for r in amounts) == total["entries"]
    saved = client.post("/v1/admin/saved-views", headers=ANALYST, json={
        "command_id": str(uuid4()), "id": str(uuid4()), "expected_revision": 0,
        "route": "cases/" + ticket, "filters": {"priority": "urgent"}, "name": "Urgent case"})
    assert saved.status_code == 200, saved.text
    view = client.get("/v1/admin/saved-views", headers=ANALYST).json()["items"][0]
    assert view["route"] == "cases/" + ticket and view["filters"] == {"priority": "urgent"}


def test_dashboard_monitoring_and_triage(platform):
    app, client, player, _ = platform
    ticket = seed_reports(app, client, player)
    evidence = os.environ.get("BMT_STUDIO_SCREENSHOTS")
    if evidence:
        Path(evidence).mkdir(parents=True, exist_ok=True)
    with browser_tools.sync_playwright() as pw:
        browser = pw.chromium.launch(channel="msedge" if os.name == "nt" else None)
        page = browser.new_page(viewport={"width": 1440, "height": 950})
        failures, writes, errors = set(), [], []
        page.on("pageerror", lambda e: errors.append(str(e)))
        base = "http://studio.test"

        def request(route):
            req = route.request
            assert req.url.startswith(base + "/")
            path = req.url[len(base):]
            if req.method != "GET":
                writes.append(path)
            if path.split("?")[0] in failures:
                route.fulfill(status=503, json={"detail": "SOURCE_UNAVAILABLE"})
                return
            response = client.request(req.method, path, headers={"Authorization": req.headers.get("authorization", "")},
                                      content=req.post_data_buffer)
            headers = {k: v for k, v in response.headers.items() if k not in ("content-length", "content-encoding")}
            route.fulfill(status=response.status_code, headers=headers, body=response.content)

        def capture(name):
            if evidence:
                page.screenshot(path=str(Path(evidence) / (name + ".png")), full_page=True)

        def settled():
            expect(page.locator("#main .console-intro")).to_be_visible()
            expect(page.locator("#main")).not_to_have_attribute("aria-busy", "true")
            assert not page.locator("#retry").count(), page.locator("#main").inner_text()

        expect = browser_tools.expect
        page.route("**/*", request)
        page.goto(base + "/admin")
        expect(page.locator("#key")).to_be_visible()
        capture("sign-in")
        page.locator("#key").fill(ANALYST["Authorization"].removeprefix("Bearer "))
        page.locator("#login button").click()
        settled()
        expect(page.locator("#desk-players")).to_have_text("16")
        expect(page.locator("#desk-starts")).to_have_text(str(3 * sum([7, 11, 9, 14, 12, 16, 10])))
        expect(page.locator("#desk-alerts")).to_have_text("1")
        for value in ("EUR 12.50", "USD 3.50"):
            expect(page.locator("#desk-earnings")).to_contain_text(value)
        expect(page.locator("#desk-cases")).to_contain_text("urgent")
        expect(page.locator("#desk-incidents")).to_contain_text("Players are waiting")
        verified = page.locator("#desk-pulse a").filter(has_text="Verified in 5 min")
        bounds = parse_qs(verified.get_attribute("href").split("?", 1)[1])
        assert bounds["time_field"] == ["finished_at"] and int(bounds["until"][0]) - int(bounds["since"][0]) == 301
        capture("overview-desktop")
        page.get_by_role("button", name="Race starts", exact=True).click()
        expect(page.locator(".desk-chart")).to_have_attribute("aria-label", "Race starts by UTC day. Exact values in daily evidence.")
        page.get_by_text("Daily evidence", exact=True).click()
        expect(page.locator(".trend-foot tbody tr")).to_have_count(7)
        page.get_by_role("link", name="Case queue", exact=True).click()
        settled()
        page.get_by_label("Priority", exact=True).select_option("urgent")
        page.locator("#case-filters button").click()
        settled()
        expect(page.locator(".case-list-table tbody tr")).to_have_count(1)
        expect(page.locator(".case-list-table")).to_contain_text("Case reviewer")
        expect(page.locator("[data-case-action=create]")).to_have_count(0)
        capture("support")
        page.get_by_role("link", name="Purchase completed, item missing").click()
        settled()
        assert ticket in page.url
        expect(page.locator("#main")).to_contain_text("urgent")
        page.get_by_role("link", name="All support cases", exact=False).click()
        settled()
        expect(page.get_by_label("Priority", exact=True)).to_have_value("urgent")
        assert "priority=urgent" in urlsplit(page.url).fragment
        page.locator('#nav [data-route=economy]').click()
        settled()
        expect(page.locator(".finance-groups .platform-stat")).to_have_count(2)
        capture("monetisation")
        chart = page.locator("[data-earnings-chart]:visible")
        chart.locator("summary").click()
        expect(chart.locator("tbody")).to_contain_text("EUR 0.00")
        expect(chart.locator("tbody")).to_contain_text("EUR 7.00")
        expect(chart.locator("tbody")).to_contain_text("No import")
        expect(chart.locator(".debit")).to_have_count(1)
        page.locator("#earnings-currency").select_option("USD")
        expect(chart).to_have_attribute("data-earnings-chart", "USD")
        expect(chart.locator(".debit")).to_have_count(0)
        for route in ("usage", "quality", "alarms", "tracks", "reported-tracks", "studio"):
            page.locator(f'#nav [data-route="{route}"]').click()
            settled()
            expect(page.locator(f'#nav [data-route="{route}"]')).to_have_attribute("aria-current", "page")
            expect(page.locator("#main h1")).to_be_visible()
        page.locator('#nav [data-route=overview]').click()
        settled()
        page.locator("#days").select_option("30")
        settled()
        expect(page.locator(".trend-foot")).to_contain_text("of 30 days")
        expect(page.locator("#desk-trend")).to_contain_text("7 of 30 days observed")
        page.locator("#days").select_option("7")
        expect(page.locator(".trend-foot")).to_contain_text("of 7 days")
        for width in (960, 390, 320):
            page.set_viewport_size({"width": width, "height": 844})
            assert page.evaluate("document.documentElement.scrollWidth <= innerWidth")
            if width == 390:
                capture("overview-mobile")
                page.locator("#menu").click()
                expect(page.locator("#sidebar")).to_be_visible()
                page.locator('#nav [data-route=product]').click()
                settled()
                expect(page.locator(".desk-chart")).to_be_visible()
                expect(page.locator("#sidebar")).not_to_be_visible()
                page.locator("#menu").click()
                page.locator('#nav [data-route=overview]').click()
                settled()
        failures.add("/v1/admin/finance")
        page.locator("#refresh").click()
        expect(page.locator("#desk-earnings")).to_have_text("Unavailable")
        expect(page.locator("#desk-players")).to_have_text("16")
        failures.clear()
        page.locator("#refresh").click()
        expect(page.locator("#desk-earnings")).to_contain_text("EUR 12.50")
        page.locator("#days").select_option("custom")
        page.locator("#report-from").fill("2026-01-01")
        page.locator("#report-through").fill("2026-01-02")
        page.get_by_role("button", name="Apply dates").click()
        expect(page.locator("#desk-earnings-note")).to_have_text("No AdMob entries in this window")
        expect(page.locator("#desk-players")).to_have_text("Unavailable")
        expect(page.locator("#desk-trend")).to_contain_text("No observed days")
        expect(page.locator("#desk-alerts")).to_have_text("1")
        page.locator("#logout").click()
        expect(page.locator("#key")).to_be_visible()
        expect(page.locator("#desk-cases")).to_have_count(0)
        assert not errors, errors
        assert not writes, writes
        browser.close()
