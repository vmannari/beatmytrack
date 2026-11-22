# App and backend code review

18 November 2026 · Working tree based on `96f8a0d11`

Fix the result outbox first. A device with 16 pending races can stop retrying all of them while every upload is still on disk. Two other failures affected a player's saved work or access to a feature. A failed autosave discarded a completed track test, and a car with no flying laps made the app report that today's event had ended.

This review sampled the Godot app, local persistence, race submission, the client/API contract, backend read models and background workers. It used the working tree, including existing uncommitted changes. The suggested fixes below are review findings. The report is the only repository file added by this review.

## Correctness and performance

### R1 · High · Pending race uploads stop at a multiple of 16

The outbox reads at most 16 marker files per flush. When a batch ends on the last file, the *next* flush encounters the end of the directory and returns zero jobs. The caller takes that as proof that the whole outbox is empty. Every subsequent timer tick returns early, including after the jobs' backoff expires. Queuing a new race or invalidating the account's cache can wake it again. [Directory iterator](../game/backend/run_outbox.gd#L151) · [Empty-cache decision](../game/backend/run_outbox.gd#L588) · [Flush entry point](../game/backend/run_outbox.gd#L559)

In an isolated Godot profile I created valid pending job records in backoff and invoked four flushes. All marker files remained on disk.

| Pending jobs | Flushes that actually ran | Outbox marked empty |
| ---: | ---: | --- |
| 15 | 4 | No |
| 16 | 2 | Yes |
| 17 | 4 | No |
| 32 | 3 | Yes |

Track whether a **complete traversal** found active markers before setting the empty flag. A regression test should advance the retry deadline and observe a submission without adding a job or switching accounts.

### R2 · Medium · A failed editor autosave discards the previous draft's completed test

`save_wip()` deletes the completed-test snapshot as soon as the incoming document's fingerprint changes. The replacement WIP is written afterward and can still fail. The same ordering exists in `save_document()`. I saved and marked a copy of Storm Freight as tested, changed its name, and forced the temporary WIP write to fail. Reopening recovered the original name and content, but `is_tested()` had changed from true to false. The player must repeat the test to publish the previously tested draft. [WIP save](../game/persistence/track_library.gd#L203) · [Original save](../game/persistence/track_library.gd#L53) · [Receipt removal](../game/persistence/track_library.gd#L323)

Commit the draft and its test invalidation with recoverable ordering. Cover both a failed write and a crash between publishing the new file and retiring the old receipt. A successfully saved edit followed by Undo must still require a fresh test. [Existing Undo invariant](../game/tests/test_tyres_and_load.gd#L247)

### R3 · Medium · An empty car leaderboard expires the whole daily event

The API returns HTTP 409 with `NO_FLYING_LAP_TIMES` when the selected car has no qualifying lap population. It also uses 409 with `TRACK_OF_DAY_CHANGED` for an actual rollover. Both standings views treat every 409 as a rollover. In Godot, the empty-car response displayed “Today's track has changed” and switching to Kart left the dialog expired, so it could not load Kart's scores. [API responses](../backend/bmt_backend/daily_standings.py#L68) · [Standings dialog](../game/ui/daily_standings.gd#L253) · [Results view](../game/ui/daily_results_standings.gd#L126)

Use the error code to choose the state. Keep the car selector working for an empty field, refresh the contract for a build mismatch, and expire the event for a real rollover. Test switching from an empty car to a populated one in the same dialog.

### R4 · Medium · Ineligible rewards can stop the archive worker making progress

The reward archiver always selects the oldest batch. A disabled player without an archive key is ineligible for key creation, so their rows are skipped. When those rows fill the batch, the next pass selects them again. Using the default batch size, I seeded 500 older rewards for one disabled player and one later reward for an active player. Three passes archived zero of the 501 rows. Re-enabling the first player let the next two passes drain the backlog. This affects archival progress and hot-table growth. The reward receipts remained present. [Reward batch query](../backend/bmt_backend/cost_archives.py#L142) · [Key eligibility](../backend/bmt_backend/cost_archives.py#L29) · [Skipped rows and cursor handling](../backend/bmt_backend/cost_archives.py#L162)

Select eligible owners before applying the batch limit, or advance a stable reward cursor past temporarily ineligible rows and revisit them after a sweep. Keep the account-deletion and key-creation checks.

### R5 · Medium · A one-row daily standings page rebuilds the whole field's distribution

For a large leaderboard, the worker's compact snapshot omits the per-player map. On every flying-lap page request, the API then unions reference and daily scores, groups them by driver, groups again by lap time, reads every frequency, and hashes the full ticks and counts. Only the subsequent page query applies the requested limit. Paging through the same unchanged standings repeats this work. I forced the compact-snapshot path in SQLite and traced a successful one-row request. It issued two queries referencing the daily scores, including the unbounded frequency aggregation. Production latency has not been measured. [Snapshot boundary](../backend/bmt_backend/histogram_population.py#L10) · [Population rebuild](../backend/bmt_backend/daily_verified_laps.py#L60) · [Per-request hash](../backend/bmt_backend/daily_lap_standings.py#L35)

Reuse merged frequencies and a generation identifier across pages, keyed by the reference snapshot and a revision for daily PB or eligibility changes. Verify with a PostgreSQL query plan that the second page performs an indexed page read without recalculating the distribution.

## Obsolete code and compatibility

| Finding | Evidence and disposition |
| --- | --- |
| R6 · The editor save path has unreachable branches | The deferred path queues a commit and returns. Later in the same method, a second deferred enqueue and a “Saving...” branch can never run. Simplify the synchronous remainder. The write queue still has a live caller when a prepared commit completes. [Early return](../game/core/features/editor.gd#L1317) · [Unreachable enqueue](../game/core/features/editor.gd#L1348) · [Live queue caller](../game/core/features/editor.gd#L1289) |
| R7 · A test-only remote-draft mode changes production code paths | Settings reject `local_drafts_only=False` outside tests. The flag still changes ticket admission, run submission, profile listings, admin queries and telemetry. Move the historical setup into fixtures and exercise new requests under the shipping policy. Keep the small HTTP 410 response for old clients and the lookup for an already accepted submission. [Settings constraint](../backend/bmt_backend/config.py#L177) · [Admission branch](../backend/bmt_backend/runs.py#L217) · [HTTP 410 contract](../backend/bmt_backend/tracks.py#L108) · [Existing fixture](../backend/tests/legacy_authoring_fixture.py) |
| R8 · The Free Race browser retains a disconnected delete workflow | The track browser declares a delete signal and its controller connects it to a confirmation dialog. A search of app scripts and scenes found no emitter on this browser. The draft browser emits its own delete signal and uses a separate handler. Remove the unused Free Race signal, connection and handler chain together, preserving the draft browser action. [Track browser signal](../game/ui/track_browser.gd#L9) · [Connection](../game/core/features/tracks.gd#L40) · [Old dialog](../game/core/features/editor.gd#L2199) · [Active draft action](../game/ui/draft_browser.gd#L240) |

**Keep the compatibility that protects player data.** The Godot legacy suite exercised loading old personal bests, control layouts and paint, plus recovering an accepted upload after losing the server reply. It passed all 23 checks. Historical vehicle IDs also carry meaning in local achievement bit positions. The root README still describes five cars and includes three retired ones. The runtime catalog distinguishes six selectable IDs from nine persisted IDs. Updating that paragraph would help future reviewers make the right removal decision. [Recovery tests](../game/tests/test_legacy_cleanup.gd) · [Achievement bits](../game/persistence/achievement_progress.gd#L91) · [Vehicle catalog](../game/vehicle/vehicle_catalog.gd#L4) · [README](../README.md#L12)

## Architecture and readability

**App.** Selected-track preparation is the first boundary I would tighten. Its generation, job, browser reference, selected vehicle and cancellation state live on `App`. A separate feature accepts a generic `Node`, modifies those fields directly, and calls back through App wrappers into the same feature. Understanding whether a late download can still be applied requires following both files in both directions. Give the preparation controller ownership of that state and expose start, cancel and completion operations. Preserve lazy loading and the existing navigation, account and vehicle checks. [App state](../game/core/app.gd#L457) · [App forwarding](../game/core/app.gd#L1849) · [Feature state changes](../game/core/features/selected_track.gd#L11)

**Backend.** The histogram worker and daily competition modules import board and population queries from `runs.py`, which also serves tickets, submissions and leaderboard HTTP routes. The route module imports snapshot logic back inside request handlers. Extract board identity and population queries into a shared read module when addressing R5. That gives the worker and HTTP handlers one definition of eligibility and lets query-plan tests exercise it directly. [Worker dependency](../backend/bmt_backend/histogram_snapshots.py#L73) · [Daily dependency](../backend/bmt_backend/daily_fixed_limits.py#L8) · [Route dependency](../backend/bmt_backend/runs.py#L593) · [Shared query](../backend/bmt_backend/runs.py#L766)

## Verification at review time

| Command or check | Result |
| --- | --- |
| Pinned Godot 4.7.2, `--headless --path game --script res://tests/<script>`, with isolated app data | `test_editor_shipping_parse.gd` checked 599 scripts with 0 failures. `test_driving.gd` passed 72 checks, `test_daily_standings.gd` passed 42, and `test_legacy_cleanup.gd` passed 23. |
| `python -m pytest -q` on `test_daily_lap_standings.py`, `test_daily_standings_verified_overlay.py`, `test_daily_verified_laps.py`, `test_retired_authoring.py` and `test_discovery_v3.py` | 37 passed, 30 skipped. |
| `python -m pytest -q` on `test_cost_archives.py` and `test_cost_maintenance.py` | 17 passed. One PostgreSQL fixture errored during setup because the configured local test database timed out. |
| `python -m ruff check --no-cache --statistics backend/bmt_backend` | Passed under the repository lint configuration. |
| Temporary Godot and SQLite probes | Reproduced R1–R4 and traced R5. R1 used local job files and a stub network client. R3 used the real dialog with a simulated API reply. R4 used the real archive worker function. R5 exercised the indexed code path with a small fixture. |

The review did not include a physical Android test, a production traffic trace, a PostgreSQL scale benchmark or a full regression run. The implementation and its verification are recorded below.

## Fixes and verification

| Finding | Implemented change |
| --- | --- |
| R1 | The outbox caches an empty result only after a complete fresh directory scan. Regression tests observe a submission after backoff expires with both 16 and 32 jobs on disk. |
| R2 | A failed replacement preserves the previous draft's completed test. After the replacement commits, the test stays invalid across restart and Undo. Tests cover both original saves and WIP autosaves. |
| R3 | Both daily standings views handle an empty vehicle field, a changed contract and a day rollover separately. A changed contract gets one scoped refresh and retry. |
| R4 | The archiver filters eligible reward owners before taking its batch. A 501-row fixture verifies that the later eligible reward archives immediately and that rewards for the disabled owner drain after reactivation. |
| R5 | Daily standings cache merged frequencies by committed revision. A compact board seeks into the score indexes for each page. New or improved daily bests and driver eligibility changes invalidate stale cursors. |
| R6–R8 | Removed the unreachable editor save branches, the runtime remote-authoring switch and the unused Free Race delete flow. Historical authoring setup now lives in test fixtures. The active draft-delete action and recovery of already accepted runs retain regression coverage. |

Selected-track preparation now owns its job, generation, cancellation and selection state. The backend histogram worker and HTTP routes share board identity and population reads. The README lists the six playable vehicles and explains why the persisted IDs still matter. [Preparation controller](../game/core/features/selected_track.gd) · [Shared board reads](../backend/bmt_backend/board_reads.py) · [Vehicle roster](../README.md)

Godot parsed 601 production scripts. The outbox and draft recovery suite passed 186 checks, daily standings and results passed 66, and the editor save suite passed 75. Other focused tests exercised cold startup, track selection, race preparation, driving and historical saves. [Persistence tests](../game/tests/test_review_persistence.gd) · [Standings tests](../game/tests/test_daily_standings.gd)

The final daily standings and verified-lap suites passed 29 cases across SQLite and PostgreSQL 17. Four forward-migration cases also passed, including upgrading historical race data and resuming a bounded lap backfill. With 12,000 synthetic drivers and 8,000 rows in each score source, PostgreSQL used both score indexes for a one-row second page with its default planner settings. Neither query aggregated the field. This verifies the query plan on synthetic data. Physical Android behavior and production latency remain unmeasured. [Page and invalidation tests](../backend/tests/test_daily_lap_standings.py)

Backend deployment requires Alembic revision `0078_daily_lap_revisions`, which adds a daily score revision, its maintenance triggers and an owner index. The migration was exercised on disposable databases. [Migration](../backend/bmt_backend/migrations/versions/0078_daily_lap_revisions.py)

## Second pass

| Area | Failure and repair |
| --- | --- |
| Concurrent app reads | The first consumer of a shared GET or ghost recording could edit nested data before the next consumer resumed. Each consumer now gets an independent result when a request is shared. A single consumer avoids the extra copy. Recording requests also include the requested authorization mode in their shared-request key. |
| Failed Random selections | If a chosen track disappeared between selection and loading, the app cleared the current cards and carried that track ID into the next search. The app now keeps the current window until the replacement succeeds. The requested track ID belongs to that one request. |
| Discovery and offline browsing | Random and publication lookups can open a page in the middle of a catalog. These pages used to replace the saved first page of the same query. The query cache now keeps its ordinary first page and rejects old snapshots marked as anchored. The separate account index still reopens the player's last selection. Only a first-page response writes that index. Fetching 249 subsequent pages caused zero additional index writes. Missing or malformed cursors are rejected before a page is installed. |
| Track search | On a server that supports cursor paging but lacks the daily feed, the drawer compared its requested daily feed with the server's recommended feed and discarded the result. Both paths now use the same effective query. Closing the on-screen keyboard also restores the browse button when more results exist on the server. Removed the old exact-total display branch and the unused discovery snapshot field. |
| World rankings | A nearby request returned five rows for a leading driver in the 60-driver fixture and could return a 50-row page for an unranked viewer. The API now fills a nearby window of up to nine at either edge. An unranked viewer or a driver viewing another country gets up to nine from the top, with no continuation cursor. Ordinary 50-row pagination keeps its existing behavior. |
| Weekly point settlement | PostgreSQL rounded a fractional score up to 89 where SQLite and the sporting formula awarded 88. The worker now keeps the base award integral through scaling and division. Ten settlement cases passed across SQLite and PostgreSQL 17, including matched awards for every driver in fields of 1, 16, 127 and 128. This correction applies when standings are settled or rebuilt. Previously published awards have not been audited. [Worker calculation](../backend/bmt_backend/world_ranking_cars.py) · [Scoring regressions](../backend/tests/test_world_ranking_cars.py) |
| Configuration reporting | A newer report in one configuration group suppressed a delayed report in another group. Each group now tracks its own last successful application time. The overall status continues to reflect the latest observation, including a rejection. |

The new regression checks reproduced the shared-result mutation, discovery cache replacement, recommended-feed fallback, keyboard behavior, incorrect ranking window and lost configuration updates before the repairs. The ranking tests cover leading, trailing and unranked drivers and a request for another country. [App read tests](../game/tests/test_cost_downloads.gd) · [Discovery tests](../game/tests/test_discovery_windows.gd) · [Ranking tests](../backend/tests/test_world_ranking.py) · [Configuration tests](../backend/tests/test_game_config.py)

Godot 4.7.2 parsed 606 production scripts. Seven headless suites passed 864 checks across discovery, startup, Free Race preload, downloads, persistence and ranking views. The keyboard checks simulated opening and closing the on-screen keyboard. Physical Android input and production traffic remain untested.

The combined world ranking, multi-car ranking and game configuration suites passed 68 tests. The SQLite variant of the row-lock concurrency test skipped as designed, and its PostgreSQL variant passed. Three additional HTTP and reporting cases passed in an isolated PostgreSQL 17 database. Backend lint and the scoped whitespace check passed.
