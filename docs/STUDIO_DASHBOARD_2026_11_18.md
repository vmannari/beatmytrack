# Backend Studio monitoring redesign

18 November 2026 · Existing private Studio at `/admin`

The overview brings signed-in activity, estimated ad earnings, current verification work, incidents and recently updated support cases into one workspace. Operators can change the reporting window, switch activity measures and open the underlying report or record. Current queues retain their own time semantics. The five-minute verification link carries the exact terminal-time bounds.

The overview requests each source independently after authentication. A failed read clears the affected values and leaves the other panels available. The freshness disclosure shows the activity watermark, latest financial import and monitor coverage. The rail groups player, commercial and operational workflows, and the narrow layout retains search, dates, refresh and lock.

| Area | Implementation |
| --- | --- |
| Game activity | Window-wide distinct players come from the behaviour report. The chart switches between daily players, starts and accepted results, marks partial coverage, leaves gaps and provides a daily table. |
| Monetisation | The existing finance endpoint accepts `daily=true` for currency-specific AdMob estimates. Signed ledger deltas aggregate on the original provider date. Imported zero, negative adjustments and missing dates have distinct presentations. The overview requests the existing summary only. |
| Support | The existing cases endpoint accepts `priority` alongside status and paging. It joins each case to its triage and staff records. A case awaiting first triage has normal priority. Operators see the assignee and deadline before opening it and can return to their filtered queue or save that view. |
| Verification | The pulse reads terminal statuses in one query and the current queue and bounded publication counts in a second query. The two publication bounds still detect counts above 5,000. |
| Access | The sign-in screen uses the service's configured staff provider or legacy credential policy. A failed sign-in bootstrap offers a retry. Browser tests exercise Google sign-in, MFA, cancellation and locking with a simulated provider. |

**Requirement references** include STUDIO-MONITOR-01 and the pulse, behaviour, finance and support portions of BMT-020, BMT-021, BMT-041 and BMT-055.

## Views

All captures use a local synthetic fixture. [Desktop overview](evidence/studio-dashboard-2026-11-18/overview-desktop.png) · [Phone-width overview](evidence/studio-dashboard-2026-11-18/overview-mobile.png) · [Monetisation](evidence/studio-dashboard-2026-11-18/monetisation.png) · [Support](evidence/studio-dashboard-2026-11-18/support.png) · [Usage and costs](evidence/studio-dashboard-2026-11-18/usage-costs.png) · [Managed sign-in](evidence/studio-dashboard-2026-11-18/staff-sign-in.png) · [Legacy sign-in](evidence/studio-dashboard-2026-11-18/sign-in.png).

## Source

- The shell, sign-in and report rendering live in `backend/bmt_backend/admin_ui/`. Changed files are `index.html`, `app.js`, `dashboard.js`, `workspace.css`, `operations.js`, `platform.js` and `signin.js`. The local JPEG is an encoding of the game's existing Blacktop Thunder artwork. [Original artwork](../game/assets/music_covers_v2/blacktop_thunder.png) · [Artwork provenance](../game/assets/music_covers_v2/provenance.json).
- `admin.py` serves the new assets and reads the verification snapshot. `studio_finance.py`, `studio_cases.py` and `studio_governance.py` implement the additive report and saved-view fields.
- `backend/tests/test_studio_dashboard_browser.py` covers the new reports and interactions. `test_studio_signin_browser.py` observes the simulated pending popup through the DOM so the test can run under the shipped content security policy.

## Verification

The selected backend and browser regression finished with **147 passed, 5 skipped and 7 deselected**. Two additional managed sign-in browser variants passed. The loopback Usage & costs suite passed all 14 checks with zero page errors. The dashboard browser exercised all ten primary destinations, chart switching, a filtered case round trip, two currencies, a provider correction, missing data, source failure and recovery, and 1440, 960, 390 and 320 pixel widths. Node syntax checks for the five changed scripts and Ruff for the changed Python sources passed.

An early browser attempt used a Playwright wait incompatible with the shipped content security policy. DOM-based assertions corrected the test. The priority selector gained an explicit accessible name. The first broad performance run recorded four queries for the verification pulse. The final two-query and explicit publication-count tests both passed.

Commands below ran from the repository root. The managed sign-in test ran from a task-local copy so its existing screenshot writer used a fresh output directory.

```powershell
$env:PYTHONPATH = (Resolve-Path backend).Path
$env:BMT_STUDIO_SCREENSHOTS = Join-Path (Get-Location) 'docs/evidence/studio-dashboard-2026-11-18'
.tools/backend-venv/Scripts/python.exe -m pytest -q backend/tests/test_admin.py backend/tests/test_studio_platform.py backend/tests/test_studio_operations.py backend/tests/test_studio_moderation.py backend/tests/test_studio_shared_reporting.py backend/tests/test_studio_reported_tracks.py backend/tests/test_studio_usage.py backend/tests/test_studio_identity.py backend/tests/test_studio_performance.py backend/tests/test_studio_reporting.py backend/tests/test_studio_dashboard_browser.py backend/tests/test_race_statistics.py::test_operator_queue_counts_explicit_publication_work_and_oldest_age -m 'not postgres' -k 'not postgres' --disable-warnings --tb=short --junitxml=build/studio-redesign-final.xml
.tools/backend-venv/Scripts/python.exe scripts/test_studio_usage_console.py --output build/studio-redesign-check/usage-browser
$env:PYTHONPATH = ((Resolve-Path backend).Path, (Resolve-Path backend/tests).Path) -join [IO.Path]::PathSeparator
.tools/backend-venv/Scripts/python.exe -m pytest -q build/studio-redesign-check/backend/tests/test_studio_signin_browser.py --disable-warnings --tb=short
```

Validation used SQLite, Edge and local fixture data. Deployment, live provider and reporting-reader verification, owner acceptance and physical-device testing remain pending. PostgreSQL-specific checks were outside this run.
