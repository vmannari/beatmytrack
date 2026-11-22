# Architecture ownership and lifecycle changes

Profile storage, editor state, race attempts and retained Garage resources now have explicit owners. App binds their services and presentation requests. The editor, race coordinator, Garage controller and Garage preloader no longer take an App object or read its private fields. App retains the entrypoints still used by other features and tests; 41 editor forwarding methods without callers have been removed.

Direct references to App members changed from 87 to zero in the editor controller, 133 to zero in race coordination and 52 to zero in Garage. The Garage preloader changed from 17 to zero. Their outward requests use named callbacks and their state comes from explicit owners.

| Requirement | Ownership and implementation |
| --- | --- |
| ARC01 Profile binding | `core/profile_coordinator.gd` saves the outgoing draft and emits invalidation before rebinding storage. `ProfileContext` captures origin, player, epoch, records and library through read-only properties. Failed drafts remain associated with their original profile. |
| ARC02 Editor boundary | `core/features/editor.gd` receives `EditorState`, navigation, attempt state and named services. Internal UI callbacks bind to controller methods. Presentation helpers consume editor state. Navigation, dialogs, practice and publication have explicit boundaries. |
| ARC03 Race coordination | `core/features/race.gd` owns preparation, start, cancellation, retry and return. `race/launch_request.gd` captures selection and profile ownership before asynchronous preparation. The lightweight `RaceLoadingFlow` owns covers, deadlines and cancellation checks. Result presentation lives in `core/features/race_results.gd`. |
| ARC04 Page and Garage lifetimes | `NavigationState` owns menu location and selection. The existing swipe component retains modal/input policy. `GarageState` owns the page, parking container, preloader, suspension, disposal and resource accounting. Garage services receive explicit eligibility predicates, including separate OS and application foreground checks. Menu exits detach Game from its actual parent. |
| ARC05 Client and outbox boundaries | `backend/http_transport.gd` owns HTTP nodes, routing, cancellation and bounded reuse. `coalesced_reads.gd` owns shared reads within a captured origin/player/session. BackendClient retains authentication, wire validation and endpoint effects. CloudTracks inherits the independently usable `RunOutbox` service; discovery and track presentation remain in CloudTracks. Publication retains its existing TrackLifecycle service. |
| ARC06 Background work | WorkJob exposes running, successful, cancelled and start-failure outcomes. Owned work cancels when its owner exits or its selection predicate becomes false, and the tree still joins the worker. Selected-track preparation uses this contract. Records writers and completed-result queues retain their existing durable ownership and retry behavior. |
| ARC07 Backend request lifetime | RequestBoundary retains admission and authentication order. `request_body.py` owns bounded receiving and gzip decoding, `request_response.py` owns error envelopes/headers/accounting, and `request_lifetime.py` releases leases through validation, endpoint execution and serialization. |

Callbacks into the shell request navigation, mounting and presentation. Shared state is passed by reference to its named owner. Authentication, navigation and selection generations retain their separate meanings. The remaining result presenter and other feature adapters still use App entrypoints; they are explicit remaining shell dependencies.

Saved-data schemas, submission identities and canonical simulation contracts retain their existing behavior. Persisted-data migrations remain supported. Forwarding methods can be retired after their actual callers migrate; saved-data support requires an explicit supported-version policy.

Verification uses the pinned Godot 4.7.2 console, isolated application-data directories and disabled online access, except for disposable loopback HTTP fixtures. The complete command/result history, initial failures, baseline controls, source hashes and private checkpoint are recorded in [verification.json](../build/architecture-2026-11-17/verification.json).

| Check | Result |
| --- | --- |
| Original startup assertions | 22/0 headless and on both desktop renderers; assertion source retained |
| Editor workflow | 253/0 headless, Compatibility and desktop Mobile |
| Editor UX architecture control | 126/0 with task-start UI dependencies; combined current UI remains unqualified below |
| Garage preload | 440/0 headless; 441/0 on each desktop renderer |
| Native race loading | Compatibility 419/0; desktop Mobile 488/0; 32 native views retained |
| Complete script parser | 2,376 scripts, zero failures |
| Profile ownership and recovery | 13/0, including an outgoing asynchronous save and failed-draft recovery |
| Job ownership and menu scene disposal | 7/0 and 5/0 |
| Records, outbox and memory checks | Asynchronous records 14/0; mission outbox 11/0; memory loading 72/0 |
| Backend security and transport run | 73 passed, one skipped; includes real HTTP reuse and cancellation |
| Expanded backend run | 115 passed; six test-setup cases were corrected for their framework/module boundaries and subsequently passed together |

Representative commands actually executed:

```powershell
python build/architecture-2026-11-17/task.py test_architecture_boundaries.gd test_garage_preload.gd test_startup_shell.gd test_script_parse.gd
python build/architecture-2026-11-17/native.py
python build/architecture-2026-11-17/native_final.py
```

From `backend`, the repository's secure Python environment ran pytest over communication boundaries, request tracing, transport costs, readiness, security fixes, discovery resources/admission/hardening, review followups/reliability and the new transport/request-lifetime cases. The detailed logs retain both the original timing-sensitive failures and their passing focused repeats. Scoped Ruff checks pass for the middleware, its new helpers and the new Python tests.

Existing failures remain visible in the controls. Task-start sources reproduce the account HTTP suite's two UI failures and missing-control error, the draft-privacy suite's three attribution failures, the older communication suites' four/six failures, and the mixed-transport fixture's invalid-schema access. The result suite passes 532 assertions while emitting the same five freed-lambda diagnostics with both source versions. These results are not a claim that the entire historical test suite is green.

The Rivalry ready-entry suite stalled after App readiness with both source versions. The current run was stopped at 300 seconds; its task-start control was stopped at 60 seconds. This suite remains unqualified.

Parallel editor UI changes share the controller and layout files, including tool strips, material controls and gesture cancellation. They remain in the working tree and combined checkpoint. The architecture patch uses the reproducible conversion of the task-start controller/layout files and excludes those UI diffs. A private control with the new architecture and task-start UI dependencies passes 126 UX checks. The current combined source passes 253 workflow checks, but its UX fixture fails at `Category_Props`/`Asset_crate` and stops on a missing control rectangle. Combined UI acceptance remains outstanding.

Physical Android testing and PostgreSQL verification remain outstanding. The configured local PostgreSQL endpoint timed out. Concurrent editor styling, native geometry, generated identities, project settings and documentation changes remain outside this source scope. The checkpoint and scoped patch use private indices; shared staged entries are compared separately from Git's refreshed index metadata. Native renderer checks do not establish Android performance or a whole-project release qualification.
