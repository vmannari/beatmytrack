<!-- TELEMETRY-BACKEND-DEPLOYMENT-20261112 -->
## Telemetry reliability backend deployed (2026-11-12)
TDP01-TDP05: Owner-authorized schema0075->0077, including dormant0076 dependency, runs on four separately preserved/tested parent images. Counter-v2, UTF-8 ingress, scoped loss state/erasure, safe product diagnostics and admin counters ship. Fresh backup1794501880825; 7391 PB/7394 lap PB/860 Rivalry/467 track-version aggregate fingerprints exact. Each image qualifies250 cases with retained fixture findings and successful corrected gates; PostgreSQL migration/grants, live API/Studio/preview, matching worker/product startup and native12757-tick/zero-player-write storage smoke pass. Canonical racing manifest, ranking-v1 configuration, credentials/resources/probes and worker count retained; temporary tags/lock removed. [Changes, digests, commands, controls, receipts and limits](../../docs/TELEMETRY_BACKEND_DEPLOYMENT_2026_11_12.md). Client/device rollout remains separate; no device query/test, APK, owner-save/process change, score reset or main-index write.
<!-- /TELEMETRY-BACKEND-DEPLOYMENT-20261112 -->

<!-- CHECKPOINT-RESULT-PRESERVING-DEPLOY-20261103 -->
## Checkpoint backend deployed with existing results retained (2026-11-03)
CPD01-CPD03/Q01: Owner requires result preservation. Competitive manifest stays exactly rules23/physics0.77; separate layout24 and geom:24 cache namespace refresh gates without changing boards, Rivalry or Daily identities. Six-file patch over deployed image; API/Studio/worker/jobs and separate website preview updated. Managed backup1793728518369; all13 checked result/catalogue table counts match, including7358PBs/7361lapPBs/20556runs. Local63pass, coverage2787/0, hairpin65/0 and exact Linux12757+rewind/47712 proof with nine cuts rejected pass; live one-worker/native/storage checks pass. No migration, republication, deletion or historical rescore. Receipts, credential-diagnostic incident and limits: [../../docs/CHECKPOINT_RESULTS_PRESERVING_DEPLOYMENT_2026_11_03.md](../../docs/CHECKPOINT_RESULTS_PRESERVING_DEPLOYMENT_2026_11_03.md). Reload/rebuild client and owner/device acceptance remain. No phone query/test, APK, owner-save/process change, PC backend replacement or main-index write; concurrent work preserved.
<!-- /CHECKPOINT-RESULT-PRESERVING-DEPLOY-20261103 -->

<!-- BACKEND-LOCAL-RACES-20261028 -->
Artificial generation runs locally on demand: `./scripts/artificial-races.ps1` handles one attempt from the current batch; `-ListRivalries` and `-RivalryId <id>` handle existing artificial weekly fields. Cloud workers verify normal uploads. See [commands, recovery, measurements and release evidence](../../docs/BACKEND_RESOURCE_OPTIMISATION_2026_10_28.md).
<!-- /BACKEND-LOCAL-RACES-20261028 -->

<!-- FULL-BACKEND-DEPLOY-20261026 -->
2026-10-26 full retained cloud rollout: API, worker, private Studio and all seven existing job definitions now use the common tested image at schema0070. Native/schema/GCS, live authority, discovery and original table-count checks pass; managed backup1793045662757 is retained. Private-record fingerprint export was rejected before execution; no such hashes or player records were exported. PC remains unchanged. See [the actual release, commands and acceptance limits](../../docs/FULL_BACKEND_DEPLOY_2026_10_26.md).
<!-- /FULL-BACKEND-DEPLOY-20261026 -->

<!-- SEC09-SEC10-FIXES-20261024 -->
SEC09/SEC10 are repaired in source: all deployment HTTP entry points select `python -m bmt_backend.http_server`; retained Google updates also replace old command overrides. Production PostgreSQL startup verifies effective table/column/schema/sequence/function grants against the provisioning policy. Apply reviewed owner grants after migrations and verify production-mode startup during an authorized rollout. No deployment occurred for these fixes. See [actual tests, current-schema correction and rollout limits](../../docs/SEC09_SEC10_FIXES_2026_10_24.md).
<!-- /SEC09-SEC10-FIXES-20261024 -->

2026-10-24 cloud rollout: schema0062 and separate API/worker identities are active; public Studio is disabled. PC remains unchanged pending private backup approval. See [actual security deployment, validation and remaining acceptance](../../docs/SECURITY_DEPLOYMENT_2026_10_24.md).

2026-10-24 cost optimisation: [implementation and rollout gates](../../docs/COST_OPTIMISATION_IMPLEMENTATION_2026_10_24.md) cover explicit packing/archival enablement, matching0065/0066 migrations and workload grants, compatible readers/supervisor, pack-aware restore and PostgreSQL calibration. The offline Google profile proposes billing/log choices without applying provider changes.

<!-- SECURITY-FIXES-20261024 -->
Security update2026-10-24: SEC06/SEC07/SEC03/SEC08/SEC04 require matching client/API/worker sources, migration0061 and separate workload credentials. The retained cloud backend has completed its authority cutover at schema0062; public Studio is disabled and ad-preview resumes are off. PC/client rollout remains pending. Other existing deployments still require their own authority cutover. See [the deployment receipt](../../docs/SECURITY_DEPLOYMENT_2026_10_24.md) and [implementation requirements](../../docs/SECURITY_FIXES_2026_10_24.md).
<!-- /SECURITY-FIXES-20261024 -->

2026-10-14 final combined backend review covers the current 0033/0034 source, including real publication upload/account-deletion fencing and cross-process restart recovery. Reused discovery snapshots report their actual remaining lifetime. Local checks pass; coordinated approved migrations, matching API/worker images and deployment-host reboot/restore/load acceptance remain. No production operation was performed. Evidence: ../../docs/evidence/backend-final-review-2026-10-14/review.json.

2026-10-14 backend attack fixes BA01-BA04 prepare migration `0033_attack_resource_bounds`: migrate the approved schema before running matching API/worker code. No production migration or deployment was performed. Large authenticated routes reject invalid sessions before body IO; unsupported methods/bodies never enter large parsing. Discovery uses an independent slot, shared frozen order vectors and database/creation budgets. Defaults are `BMT_PUBLICATION_EVIDENCE_BYTES=67108864`, `BMT_PUBLICATION_EVIDENCE_COUNT=128`, `BMT_DISCOVERY_CATALOGUE_LIMIT=100000`, `BMT_DISCOVERY_SNAPSHOT_IDS=1000000`, `BMT_DISCOVERY_SNAPSHOT_COUNT=2048`, `BMT_DISCOVERY_CREATE_PER_MINUTE=20`; these are hosting limits to assess against measured load. Full creation budgets return explicit 429/503 while cached pages remain usable. Incomplete/failed publication evidence stays charged across crashes; matching delivery reuses its reservation. Run recurring bounded `maintenance --retention --apply-retention --online` through the authorized operations workflow (or `--offline` with every writer stopped). At the existing retention age, terminal rejected evidence and expired incomplete uploads become small permanent retry tombstones; published content and recoverable validator/build/slot failures remain protected. Legacy nonpublished rows are conservatively charged at 2.5 MiB each, so review old rejected evidence and quotas before rollout. Full privacy/account-feature integration and deployment-host reboot/restore/load acceptance remain separate. Tests/task-only checkpoint: ../../docs/evidence/backend-attack-fixes-2026-10-14/fixes.json.

2026-10-13 backend second pass BR07-BR10: shared storage integrity checks now reject exponent-overflow numbers (1e400), duplicate keys, invalid Unicode and excessive nesting on every object backend and archive restore. Reusing an existing immutable object repeats directory durability flushes, including recovery after a link succeeded but its flush failed. Names exceeding the normalized database comparison-key limit return validation errors before SQL. Server/client ghost components are bounded before rendering while race proof remains independent. Tests, scope and remaining target-host reboot/restore/blocked-IO acceptance: ../../docs/evidence/backend-robustness-second-pass-2026-10-13/report.json.

2026-10-13 backend robustness repairs BR01-BR06: numeric validation rejects overflow; optional ghost data/storage failures cannot determine race acceptance. Finalization locks Player before Run, and publication retries commit owner/target-bound idempotency receipts. The app saves an unknown retry key until acknowledgement. Local archives verify the exact bounded gzip/JSON bytes against their SHA256 names before backup/restore publication. New temporary uploads hold OS-released sidecar guards through publication; startup scans at most 1,000 entries, and reference-aware retention continues with its existing cursor. Only files at least 24 hours old and unlocked are candidates. Legacy files without guards require --offline with every writer stopped; do not infer that an old deployed writer is inactive from file age. Maintenance reports temporary_files/temporary_bytes (logical name sizes, which can include a hardlink alias); its reference lookup is one bounded UNION query, retaining publication proofs and the original two-query test ceiling. S3 raw-stream exceptions map to STORAGE_UNAVAILABLE/503, invalidate readiness and keep Retry-After/request IDs. Unknown errors and database SQLSTATE/class diagnostics exclude bodies, credentials and exception text. No new migration or dependency is required by these repairs. Deploy matching backend/client artifacts only through the separately authorized rollout process; production reboot/power-loss and restore drills remain deployment-host acceptance. Tests and task-only checkpoint: ../../docs/evidence/backend-robustness-fixes-2026-10-13/fixes.json.

2026-10-05 native GCS and GCP staging: the Google adapter uses existing google-auth/HTTP dependencies, runtime ADC and immutable generation preconditions. Provider archives accept GCS. The [staging runbook](gcp/README.md) targets the owner-supplied `beat-my-track` project with explicit application/migration identities, pinned image digests, bounded replicas/DB pools, expiry and owned cleanup. Local image/contract/SQL tests are verified; Google CLI/ADC are not configured, so live bucket/deployment acceptance and pricing review remain. No credits or existing services were used/changed. [Evidence and limits](../../docs/BACKEND_GCS_STAGING_2026_10_05.md).

2026-10-05 readiness/replica failures: `/healthz` performs no dependency IO; `/readyz` coalesces requests with a two-second HTTP deadline, two-second success cache and 30-second on-demand deep-storage interval. API storage errors invalidate caches immediately. `BMT_READINESS_CACHE_SECONDS`, `BMT_READINESS_STORAGE_CACHE_SECONDS` and `BMT_READINESS_TIMEOUT_SECONDS` configure these bounded defaults. Keep external probe timeouts above the application's deadline. Synthetic separate-process tests cover shared sessions, concurrent retries/resource consumption, storage faults, killed/stale workers and SQL finalization recovery. No existing services were restarted/migrated. [Actual checks and limits](../../docs/BACKEND_READINESS_REPLICAS_2026_10_05.md).

2026-10-05 worker lifecycle: SIGTERM/SIGINT stop claims and mark draining, with a configurable five-second canonical finish grace, cooperative cancellation and verifier/pool cleanup including `--once`. Set `BMT_WORKER_SHUTDOWN_GRACE_SECONDS` below the platform termination allowance, reserving time for existing bounded database/object IO and cleanup. PC Compose grants 30 seconds; the NAS template retains 210 seconds. An unavailable heartbeat DB or SIGKILL relies on stale-heartbeat/lease expiry. This source change did not restart existing services. [Actual checks and acceptance](../../docs/BACKEND_WORKER_LIFECYCLE_2026_10_05.md).

2026-10-05 scalability repairs: current head is `0014_storage_lifecycle`. Online retention uses publication/read pins; the default backup pauses only GC and streams immutable objects while writers continue. Explicit `BMT_BACKUP_MODE=offline` retains the stopped-writer path. Role pool budgets and optional S3 configuration are documented in [the repair report](../../docs/BACKEND_SCALABILITY_FIXES_2026_10_05.md) and [load tooling](../LOAD_TESTING.md). No existing service was migrated or deployed.

2026-10-04 artificial test drivers require migration `0012_test_drivers` and matching API/worker/verifier artifacts. They are explicitly gated by `BMT_TEST_DRIVERS_ENABLED=true` plus development authentication. Production configuration rejects this flag. The local PC launcher accepts `BackendStart -TestDrivers`; fill/fleet/tick/watch tools run through normal verified race uploads into isolated test boards and groups. No existing service or production rollout was performed. See [setup, actual verification and limits](../../docs/TEST_DRIVERS.md).

2026-10-04 Weekly Rivalry requires migration `0011_weekly_rivalry` and matching
API/worker images. The standalone verifier now includes derived ghost recording
and the pure bridge elevation sampler. Keep the existing rules v18 / physics
0.50 contract; no driving rule changes accompany rivalry. Migrate a backed-up
database to the current head using the existing deployment procedure, then run
the rebuilt API and worker together. Existing official tracks are identified by
the reserved `developer` identity, not the creator's display name. New weekly
groups need five eligible published tracks; no sample player field is seeded.
This task tested disposable local services only and did not rebuild/restart the
existing services, migrate their database or deploy to the NAS/production.
See [implementation and actual verification](../../docs/WEEKLY_RIVALRY.md).

2026-10-03 launch-start update: the current source uses rules v18 / physics 0.50.
Rebuild API and verifier together before online client acceptance; existing running
services were not rebuilt by this task. v18 adds a tick-zero launch input marker,
reaction assistance and early-pedal delay. Historical board rows remain pinned.
See [launch start](../../docs/LAUNCH_START.md) for actual tests and limits.

# DS925+ deployment and cloud migration

The [second/third review repairs](../../docs/CODE_REVIEW_REPAIRS_2_3_2026_10_03.md) require the archive/head endpoints and complete worker heartbeat contract alongside migration `0010_archive_drafts`. Competition health checks Python compatibility against the raw verifier and every pinned build/vehicle field; an old heartbeat cannot establish readiness. Retention inspects at most 1,000 entries per batch and returns `next_object_cursor`; pass its JSON through `--object-cursor` for the next batch. Applying uses `--online` with the pinned adapter; `--offline` remains available with stopped writers. Directory cursors are best-effort; begin another cycle after directory-changing cleanup. Actual SQLite/engine/client results and unavailable PostgreSQL/device/NAS acceptance are recorded in that repair document. This repair task did not restart or deploy services.

The October reliability fixes require migration to the current Alembic head
(currently `0014_storage_lifecycle`, including `0013_scalability`, `0012_test_drivers`, including `0011_weekly_rivalry`, `0008_review_reliability`,
`0009_track_lifecycle` and `0010_archive_drafts`) and a matching rules-v18 canonical verifier image. Keep historical boards pinned; an
old in-flight contract fails explicitly instead of being rescored with new rules.

The [bridge-exit checkpoint repair](../../docs/BRIDGE_EXIT_CHECKPOINTS.md) adds
v17 gate orientation near ramp ends while retaining the v16 exact-crossing layer
checks. The local PC API/worker were rebuilt successfully on 2026-10-03; both
contain the exact workspace checkpoint source. Live readiness/manifest and
desktop/Linux verification of actual Over and under and Dust cloud five-lap
recordings pass with unchanged ticks. This supersedes the earlier WSL lock and
mixed-build observations. No NAS/production rollout was performed.

The earlier [Dust cloud repair](../../docs/DUST_CLOUD_CHECKPOINTS.md) introduced
route-continuous bridge gate layers in v15, and the
[fast bridge repair](../../docs/BRIDGE_ENTRY_CHECKPOINTS.md) introduced crossing
layer validation in v16. Both remain covered by the current verifier.
Migrations and canonical verification were tested locally. The release image needs
rebuilding with the matching verifier before rollout; no NAS/production rollout was
performed. See [review fixes and acceptance](../../docs/CODE_REVIEW_FIXES_2026_10_03.md).

The authenticated `/v1/admin/competition-health` endpoint and console System page
report worker freshness/build, race and track-validation backlog, oldest job age,
recent arrivals/completions/failure codes, an explicitly approximate wait estimate
and object-volume free space. API readiness remains independent of workers.
Defaults are `BMT_MAX_QUEUED_RUNS=128`, `BMT_WORKER_STALE_SECONDS=300` and
`BMT_RETENTION_DAYS=90`; tune against deployed measurements. A stopped worker must
trigger an operational alert even when `/readyz` succeeds. Optional
`BMT_BACKUP_MARKER_PATH` points to a read-only mounted latest successful `COMPLETE`
marker. Add that mount and environment value in a Compose override; without them,
backup status is honestly `not_configured`. Marker freshness does not prove restore.

Discovery stores compact preview projections. For an existing installation, repeat
`python -m bmt_backend.maintenance --backfill-discovery` until `backfilled` is zero;
each invocation processes at most 100 legacy versions. Optional
[`search-indexes.sql`](search-indexes.sql) adds PostgreSQL lower-case trigram indexes
matching substring search. It requires authorized database-owner extension setup;
execute outside a transaction because indexes build concurrently. No application
runtime database privilege is expanded. Short terms and broad combined searches
can still scan metadata; verify actual plans after backfill.

Reference-aware race retention is opt-in. `python -m bmt_backend.maintenance
--retention` reports candidates without changing records or files. After a backup,
review the counts and run the same command with `--apply-retention --online` to
coordinate with shared publication/read pins while writers continue. Repeat bounded
batches and pass the returned cursor. The explicit `--offline` alternative requires
stopping API and every worker, then restarting writers after maintenance. Retention protects every immutable track version, current PB
replay, creator publication proof and permanent resume grant/wallet. It retires old
terminal non-PB attempts and expired expendable tickets/races/receipts, retains
legacy idempotency tombstones, and removes only aged unreferenced SHA256 JSON objects
inside the resolved object root. Only coordinated `--online` GC may run with active writers.
No player data or deployed objects were pruned during this repair.

Local PC development: `powershell -NoProfile -ExecutionPolicy Bypass -File scripts/dev.ps1 -Action BackendStart` builds the shared API/worker image before starting services. Python is bind-mounted, but canonical Godot validation code is baked into the image. The build checks the pinned engine and exact golden replay before replacing services; a failed build leaves the running backend intact. Accounts and tracks remain in existing volumes. See [bridge validation follow-up](../../docs/BACKEND_BRIDGE_VALIDATION.md).

Account-menu follow-up: migrate to `0005_unique_username` and set
`BMT_GOOGLE_WEB_CLIENT_ID` as well as `BMT_GOOGLE_CLIENT_IDS` for browser sign-in.
The game's API URL and `BMT_PUBLIC_BASE_URL` must be the same origin registered in
Google's Authorized JavaScript origins. See [account setup](../../docs/ACCOUNT_SIGN_IN.md).

This is a deployment package, not evidence of a deployed server. Run commands from
the repository root on the Linux container host unless stated otherwise. The NAS
must have Synology Container Manager and a Compose version supporting health-based
dependencies, one-shot migration completion and resource limits. Confirm with
`docker compose version` and `docker compose --env-file backend/deploy/.env -f backend/deploy/compose.yaml config --quiet`.
Do not expose `docker compose config` output: it includes database passwords.

## Prepare the pinned verifier

The repository pins **4.7.2.stable.official.ed1daf0bf**. Obtain a trusted **Linux
x86_64 standard Godot binary** matching that entire string and independently verify
its published checksum. Put the executable at `backend/deploy/vendor/godot` (ignored
by Git). Set `GODOT_SHA256` in `.env` to the verified executable SHA256. If no trusted
matching build is available, server verification deployment is blocked: a different
engine must not be substituted. No download URL or current release is assumed.

The initial build was tested using the [official 4.7.2 release](https://github.com/godotengine/godot-builds/releases/tag/4.7.2-stable),
with archive SHA256 and SHA512 verified before extraction. Its Linux executable
SHA256 is `8d106cbe6144c2dc7e881d61d2429c1a8a76e6b22ef48bd5e48dcf934953f71e`.
See [actual container/replay/restore results](../../docs/BACKEND_V1.md); these do not
claim a physical NAS deployment.

Both the API (track validation) and worker (race verification) use that engine.
`stage_verifier.py` copies an explicit canonical source/resource set into a minimal
project, excluding menus, textures, the native music extension and legacy content.
The image build checks the binary checksum, exact version, Godot import output and
the Windows-recorded five-lap regression (12,757 ticks with matching per-lap ticks).
Script errors or cross-platform replay divergence fail the build even if Godot exits
zero. Export templates are not
required because the server runs source scripts headlessly, without exporting.

## Configure and start

```sh
python3 backend/deploy/init_env.py
# Edit backend/deploy/.env privately:
# BMT_PUBLIC_BASE_URL=https://your-api-domain
# BMT_GOOGLE_CLIENT_IDS=allowed-client-id.apps.googleusercontent.com
# GODOT_SHA256=<independently verified executable checksum>
chmod 600 backend/deploy/.env
docker compose --env-file backend/deploy/.env -f backend/deploy/compose.yaml config --quiet
docker compose --env-file backend/deploy/.env -f backend/deploy/compose.yaml build
docker compose --env-file backend/deploy/.env -f backend/deploy/compose.yaml up -d
docker compose --env-file backend/deploy/.env -f backend/deploy/compose.yaml ps
curl --fail http://127.0.0.1:8080/readyz
```

Generate the configuration on the NAS, or copy it securely from an administration
machine with Python. Keep it outside backups that are publicly accessible. The init
script uses exclusive creation and never overwrites credentials. The API runtime
database role owns its schema for migrations but has no superuser, database-creation
or role-creation privileges. Postgres initialization scripts run only on an empty
volume; changing `.env` passwords later also requires rotating database roles.

Set up a DSM reverse proxy rule: HTTPS on the chosen public hostname and port 443 to
`http://127.0.0.1:8080`. Install a valid certificate for that hostname. Permit inbound
443 only as needed; keep DSM administration, Docker and PostgreSQL off the public
internet. The API binds loopback; PostgreSQL has no host port; the verifier has only
the internal network. The API also has an egress network to fetch Google's signing
certificates. `BMT_TRUSTED_PROXY_NETWORKS` defaults to `127.0.0.1` in Compose; set it to the exact
immediate DSM proxy address(es) visible inside the API container (often the Docker
bridge gateway for a host reverse proxy). Never use `*` or trust the whole internet.
Configure DSM to overwrite forwarded client headers and verify spoofed headers from
an untrusted peer are ignored. The API walks the forwarded chain from the trusted
socket peer toward the first untrusted client, ignoring earlier supplied addresses.
Uvicorn does not rewrite the socket peer. Legacy `BMT_TRUSTED_PROXY_IPS` is retained
as a Compose configuration fallback. Share URLs come from the fixed HTTPS origin.

Configure reverse-proxy request size and read timeouts to cover the API's bounded
track/replay payloads and track validation (up to 90 seconds). Apply edge/IP request
limits before broad public registration. Until the immediate proxy address is trusted,
all proxied requests share the proxy's IP quota; confirm client IP/rate behavior and
tune edge/application limits together before public load. The direct-image command
uses the same application resolver with an empty allowlist unless configured.
The Cloud Run deployment template pins only the immediate loopback/link-local
frontend networks; `trusted_proxy_networks` can explicitly pin additional load
balancer hops. Before promotion, check the actual proxy chain and compare two
distinct clients plus a supplied spoofed prefix. No internet-wide trust is allowed.

Unseen bearer credentials share the bounded `BMT_PRE_AUTH_LIMIT_PER_MINUTE`
admission budget (default 600) before authentication SQL. Previously validated
credentials may use the existing generous peer ceiling, but are authenticated and
checked for revocation and per-player limits on every request. Anonymous denial
does not consume a different valid player's account budget. Rejected peer/token
budgets are cached only until the next fixed minute window. Tune admission and
edge limits together after measuring the real carrier-NAT/proxy workload.

The starting resource limits are API 640 MiB/1 CPU, worker 768 MiB/1 CPU, PostgreSQL
768 MiB/1.5 CPU, and migration 256 MiB/0.5 CPU. One replay runs per worker. These are
initial limits for a 4 GB NAS, not capacity claims. Account for DSM, storage services,
backups, peak track compilation and any other applications before increasing limits.
Read-only API/worker root filesystems, nonroot users, dropped capabilities, bounded
temporary space and rotating logs are set in Compose. Database and objects live in
separate named volumes, surviving container/image replacement.

## Verify the installation

Check `/healthz`, `/readyz`, migration success, API and worker logs. Then use a real
configured Google ID token with the nonce challenge flow, publish a track with its
creator completion proof, download it from another account, submit a complete replay,
wait for validation, query the exact rules-key leaderboard, and update a rating from
the other account. Also submit a forged/incomplete race and confirm it never appears
as verified. `/readyz` alone cannot prove this flow. Use the current `/docs` request
schemas instead of copying credentials into shell history.

No production development-auth bypass is enabled. For an isolated development server
see [the backend README](../README.md); never share its database with production.

## Backup and restore

The supplied scripts use Docker Compose, POSIX `sh`, `sha256sum`, `sed` and standard
host utilities. The default online mode pauses only object GC before PostgreSQL's
custom-format snapshot dump, then streams the immutable objects needed by that dump.
API reads, writes and workers continue. A crash before cleanup leaves GC paused until the
matching private recovery token releases it. Explicit `BMT_BACKUP_MODE=offline`
stops API/workers and restarts only previously running writers, including after failure.

```sh
sh backend/deploy/backup.sh /volume1/backup/bmt/2026-09-28T220000Z
```

The destination must be new. A completed backup has `database.dump`, `objects.tar`,
`backup.info`, `SHA256SUMS` and `COMPLETE`. The completion marker is written only after guard cleanup (or offline writer
restart) succeeds. A missing completion marker is an unaccepted backup. No secrets or live PostgreSQL data-directory files are copied. Keep release
image digests, canonical game sources, the verified Godot binary and encrypted
deployment credentials separately so the matching version can be recovered.

The restore script verifies checksums and restores only into an explicitly named
**different, empty Compose project**. It refuses existing application containers,
nonempty database schemas and nonempty object volumes. It does not start API/worker.
Archive extraction rejects absolute paths, traversal, symlinks, hard links, special
files and duplicate file entries. A restore failure can leave data in the new target;
investigate and use another fresh target name instead of rerunning over it.

```sh
sh backend/deploy/restore.sh /volume1/backup/bmt/2026-09-28T220000Z bmt-restore-check
# Choose an unused port, then start the restored deployment explicitly:
BMT_PORT=18080 docker compose --env-file backend/deploy/.env -f backend/deploy/compose.yaml -p bmt-restore-check up -d
curl --fail http://127.0.0.1:18080/readyz
```

Use an isolated restore test with the original image/version first. Verify accounts,
immutable hashes, published tracks, PB rows, replay downloads and queue state before
switching proxy traffic. Test the restore procedure after every schema/storage change.
Schedule nightly backups initially, copy encrypted backups off the NAS, monitor
completion/disk capacity and retain multiple generations. A proposed nightly schedule
has up to 24 hours of data loss; no RPO/RTO is promised until measured and accepted.
Use PostgreSQL WAL archiving/managed point-in-time recovery when that objective needs
to improve. NAS RAID and snapshots alone are not a tested offsite recovery plan.

## Updates, monitoring and recovery

Build release images from a reviewed commit, record resolved base-image and release
digests, and retest before rollout. Tags in this initial manifest pin major families;
freeze tested digests in a release override for production reproducibility, and update
deliberately for security patches. Back up before migration; future migrations must
preserve rolling compatibility if zero-downtime updates become a requirement. A code
rollback across an incompatible schema requires the matching backup/image pair.

Watch HTTP error rate/p95 latency, process restarts, DB connections/slow queries,
volume free space, pending/expired verification jobs, validation duration/rejection
rate and backup age. Container `running` does not prove worker progress: inspect queue
age and logs. Alert when the oldest pending job exceeds the chosen service objective.
Uvicorn access logging is disabled to avoid logging raw paths/query strings; application
logs use allowlisted route/status/duration/request fields. PostgreSQL slow-query logs
omit parameter values. Do not log tokens or full replay/request bodies. Public launch still
needs a measured load test, external health alerting, a recovery drill and abuse review.

Schedule the bounded maintenance command hourly through DSM Task Scheduler to purge
expired request-rate buckets, login challenges and session records:

```sh
docker compose --env-file backend/deploy/.env -f backend/deploy/compose.yaml run --rm migrate python -m bmt_backend.maintenance
```

This default authentication cleanup does not delete track or race history. Opt-in
reference-aware race/object retention is described above. Account deletion and
shared-content retirement still require separate policies.

Identity expiry commits batches of at most 1,000 rows per class, including session
tokens before their empty expired families. The CLI performs at most 100 batches
by default; `--identity-batches` accepts 1–1,000. Check `more` and
`budget_exhausted` in its JSON receipt and schedule another invocation promptly
while work remains. Size that schedule from measured expiry arrivals and drain
rate; the budget is a work limit, not a daily capacity guarantee. Expired sessions
are rejected immediately even while their records await cleanup.

## Migration to cloud

1. Keep player UUIDs, track/version IDs, rules keys and SHA256 object keys unchanged.
   Provision managed PostgreSQL 17, a container service/VM and private storage/networking.
   Use verified database TLS (`sslmode=verify-full` with the provider CA) across hosts.
2. Run the tested image on the cloud host; restore a NAS backup into an isolated
   database and object volume, exercise real authentication and canonical verification,
   and measure the workload. The first cloud move can keep the filesystem adapter on
   one durable volume and one API replica.
3. Implement/test the S3-compatible storage adapter behind the object-store interface;
   upload existing objects using identical keys and verify every checksum. Do not mount
   a FUSE bucket and assume the local adapter's atomic hard-link/filesystem semantics.
4. Switch the storage adapter only after backfill verification and rollback tests. Then
   place stateless API replicas behind a load balancer and scale replay workers against
   queue age. Keep a bounded connection pool per replica; use a pooler when measured
   connection pressure warrants it. Separate worker pools by pinned rules/engine version.
5. Quiesce NAS writes, take the final consistent backup/copy, restore/catch up, run checks,
   switch the stable DNS origin and resume traffic. Keep the NAS snapshot read-only until
   rollback retention expires. A later near-zero-downtime move can use managed logical
   replication after a rehearsed compatibility design.

At larger scale, use query measurements to add leaderboard/discovery caches and
histogram aggregates, CDN delivery for public immutable tracks, object retention/GC,
partitioned race history and dedicated asynchronous workers. Keep private ghosts
authorized. Add an external broker only when the PostgreSQL job queue becomes the
measured bottleneck. Real-time multiplayer belongs in a separately deployed session
service; it does not run inside HTTP handlers or this replay worker. Neither 100k nor
1M registered players determines capacity without concurrency, request mix, replay
lengths, retention and load measurements.

## Sources used for these decisions

The DS925+ has a 64-bit Ryzen V1500B and 4 GB base memory according to
[Synology's specification](https://www.synology.com/en-global/products/DS925%2B).
Compose waits for dependencies only when their health/completion conditions are
declared; see [Docker startup ordering](https://docs.docker.com/compose/how-tos/startup-order/).
The plain Python image and one process per container follow
[FastAPI container guidance](https://fastapi.tiangolo.com/deployment/docker/).
Custom PostgreSQL dumps are portable logical backups suitable for restore into
another PostgreSQL host; see [PostgreSQL 17 pg_dump](https://www.postgresql.org/docs/17/app-pgdump.html).


## Scalability configuration and backups

API pools default to four connections with zero overflow; worker pools use two. Connection/pool waits are three seconds; PostgreSQL statements are bounded. Budget all API/worker/migration/backup/admin pools against the configured 40 database connections before scaling. A worker caches only immutable tracks; its pinned engine is recycled and its process remains separate from HTTP. Measure verification service time and queue age on the NAS before selecting worker count. Increasing replicas without enough CPU or memory reduces capacity.

`BMT_TELEMETRY_HTTP_CONCURRENCY` defaults to four and accepts 1–16. Each API process
uses the smaller of that value and `max(1, BMT_DATABASE_POOL_SIZE - 1)` telemetry
slots, independent of the race-upload allowance. Requests retain the 64 KiB
decoded-body limit and hold their slot through response serialization. This
removes the unconditional single-handler ceiling while bounding live trees;
measure CPU, memory and pool contention before increasing either setting.
Small discovery requests have a separate bounded query pool; large bodies and
expensive searches retain their narrower allowances.

The default `BMT_STUDIO_ANALYSIS_MODE=replica` requires broad Studio behaviour/release reports and their CSV exports to use `BMT_STUDIO_ANALYSIS_DATABASE_URL` pointing
to a dedicated PostgreSQL hot standby with matching database/schema and a read-only
credential. There is no primary fallback: an unconfigured, mismatched, catching-up or
unavailable replica produces an actionable 503. The reader allows one report per
API process with its own one-connection pool. The total SQL budget is
`BMT_STUDIO_ANALYSIS_STATEMENT_TIMEOUT_MS` (default 5,000; range 100–30,000).
Connection checkout/connect waits have their separate bounded timeouts, so this
is an SQL budget rather than a strict HTTP wall-clock deadline.
Before the report snapshot opens, a constant-size primary WAL-insertion-position read
fences replica replay so an already committed privacy deletion is visible.
Primary and standby system identifier, database and current schema must match.
Grant both the API role and reporting reader `EXECUTE ON FUNCTION
pg_catalog.pg_control_system()` on the primary; the grants replicate to the
standby. The reporting reader also needs schema `USAGE` and `SELECT` on
`studio_analysis_state`, `studio_analysis_people`, `studio_analysis_days`,
`studio_analysis_sessions`, `race_statistics_days` and `product_state`; configure its search path to
match the API schema. An absent privilege fails closed. Last replayed transaction
age is coverage metadata; a quiet, fully caught-up replica remains available.
Exact arbitrary-window distinct/cohort queries still do linear
analytical work on the replica and can hit the deadline; they no longer consume
gameplay-database scan resources. Provision and load-test this replica separately.

Early-stage exception approved and deployed 2026-10-25: the private Studio service may explicitly use `BMT_STUDIO_ANALYSIS_MODE=shared_limited` with the separate `bmt_studio_report` read-only credential on the existing database. This mode requires matching database/cluster/schema, no writer privileges or inherited roles, a seven-calendar-day population window, a total SQL budget capped at1,500ms, one report at a time and manual refresh. A one-connection reader pool, role connection limit, cross-process advisory lock, small work memory and disabled parallel query bound its resource use. Each report opens a fresh read-only snapshot; no aggregate cache or privacy-fence weakening is introduced. Replica mode remains the default and still rejects a primary. Only the private Studio service receives the reporting secret; game API/worker remain unchanged. [Actual SQL/browser/live checks and limitations](../../docs/STUDIO_SHARED_REPORTING_2026_10_25.md).

For the 2026-10-24 Studio items 1–4 update, roll out matching API and admin assets
together: directory cursors include the selected timestamp field; CSV schemas now
carry provenance and support report-specific views. The default activity CSV keeps
its dimensional rows. Downloads are new queries, not durable frozen snapshots.
Saved record/subroute locations use the existing JSON filters column; no migration
is introduced by this Studio change. Current source still requires its independently
managed World Ranking and concurrent schema migrations.

Roll out the matching ranking worker to record its bounded metadata heartbeat
between batches (at most once per 15 seconds), and the matching independent watchdog
to inspect ranking and achievement queue coverage. Ranking status reads do not
execute settlement. A heartbeat older than 180 seconds or unchanged progress for
600 seconds while settlement is pending raises a warning; queued week settlement
uses a 3,600-second initial warning allowance. Rarity work has no enqueue timestamp
and remains unknown-age rather than inferred healthy. Historical correction rebuilds
also have unknown schedule age; heartbeat/progress evidence supplies their worker
check. New projection counts cap at 10,000 and expose independent cap flags.
Calibrate these warnings against the deployed worker and workload before operational
acceptance. Validate a controlled outage/recovery and notification delivery through
the separately configured monitoring chain. No monitoring host, notification receiver,
launch date, provider account or rollout was activated by the local implementation.

Migrations `0055_bounded_rank_reads` and `0056_bounded_retention` must precede the
matching API/worker rollout. The rank migration seeds exact public/all time
counts and compressed UUID tie trees from existing PBs while writers are
quiesced; rehearse its duration, locks and storage on a representative copy.
Tie trees store between N and 2N−1 nodes for N visible PBs, rather than one node
per UUID prefix. The retention migration adds indexed last-activity deadlines;
workers upgrade legacy NULL deadlines in bounded batches without changing
first-observed cohort dates. Verification admissions use independent transactional
slots as their exact shared-capacity fence and no longer count all reservations
in preflight. Before external object writes, preflight probes at most 64 randomly
sampled slot keys. A full queue rejects immediately; an occupied sample on a
larger queue returns retryable 503 even if an unsampled vacancy exists. With one
vacancy, a 64-slot sample succeeds with probability `64 / capacity`; size queues
from measured worker service capacity to avoid retry amplification near saturation.
The database trigger remains the exact admission fence. Slot allocation still
depends on the configured finite queue size;
measure it before materially increasing `BMT_MAX_QUEUED_RUNS`.

Public track validation always queues. `BMT_ALLOW_SYNC_TRACK_VALIDATION=true` is only for explicitly configured non-production tests/development. Current clients require discovery v3 and trajectory verification from bootstrap. Ordinary uploads use trajectory records; a service without those capabilities requires a matching update. Gzip and batched status remain capability-negotiated. Update API/worker together, then verify the client contract; no deployment is included in this task.

`python -m bmt_backend.maintenance --retention --apply-retention --online` uses shared publication pins and bounded resumable batches. Closed weeks archive after the retention interval, keeping scores and membership while releasing optional evidence; public PBs, creator proofs and immutable track versions stay protected. `--offline` remains an alternative with all writers stopped. Dry-run remains the default. Run another complete object scan after a changing-directory cleanup. Timestamped v2 retry keys expire; legacy keys and permanent fulfillment/grant identities remain protected.

Local object pagination prepares one disk-backed manifest before opening maintenance database transactions. This first step visits the directories once (O(n) time, bounded memory); subsequent batches seek directly to a byte offset and inspect at most 1,000 candidates. Preparation may take time on a large volume and requires roughly 73 bytes of temporary disk space per ordinary object per active scan. Startup cleanup retains its independent 1,000-entry cap and does not prepare a manifest. Pass `next_object_cursor` back through `--object-cursor` to continue across process restarts. Deletion does not require adjusting the cursor. Old `{shard,offset}` cursors safely start one fresh scan. Manifests live in `.object-scans-v1`, expire after seven days, and allow at most four unfinished scans per volume; finish an existing scan instead of repeatedly starting another. Completed manifests remain retryable until a new scan reclaims them. An expired/missing cursor requires restarting without a cursor. Interrupted preparation is rebuilt on retry. New or concurrently changing objects may wait for the next full scan; current file age/type, references, active upload guards and publication pins are rechecked before deletion. Portable object backups exclude these rebuildable manifests. GCS/S3 continuation tokens and object paths are unchanged.

Preparation collects candidate names without per-entry type queries; the current regular-file and directory-link checks run when each page is consumed. Startup requests metadata only for temporary-upload candidates within its 1,000-entry enumeration allowance. Manifest writes use one bounded 256 KiB buffer. Pages use the immutable manifest's known length instead of explicitly reading ahead to test for another page. These reduce work while retaining the existing cursor format, manifest byte layout, reference checks and upload guards. They do not remove the initial linear scan or its temporary disk requirement.

`backup.sh` defaults to `BMT_BACKUP_MODE=online`. It acquires the shared GC guard before `pg_dump`, streams immutable objects, writes checksums/completion, then releases the guard. A crash leaves GC paused, while API and workers continue. Recover using the private `GC_RECOVERY_TOKEN` with `python -m bmt_backend.backup_guard end --token <saved-token>`; the token must match the active guard. The completion marker is written after successful cleanup; guard-release or writer-restart failures keep it absent. Rehearse restore into a different empty project with the matching image/schema before switching traffic. The task tested pg_dump/archive/restore with live synthetic writes; the complete Compose wrapper needs target-host acceptance.

The optional `compose.cloud.yaml` selects an explicitly configured private HTTPS S3-compatible endpoint, bucket/prefix and credentials. Use it only after provider integration, access controls and backup/restore have been tested. `BMT_COMPOSE_CLOUD=1` adds that override to backup/restore helper commands. Provider backups stream bounded verified objects into the same portable archive; restore to a fresh **local** object volume (`BMT_COMPOSE_CLOUD=0`) first, verify hashes/PBs, then rehearse a separate verified transfer to the chosen provider before enabling its runtime configuration. Credentials are supplied privately and never included in artifacts. Default NAS configuration retains the local adapter and isolated worker network.

## Exception recovery rollout

Migrate a backed-up database through `0015_exception_recovery` before matching API/worker/client rollout. See [repair policies and actual tests](../../docs/BACKEND_EXCEPTION_FIXES_2026_10_05.md). This task did not deploy/restart existing services.

`BMT_TRANSPORT_PROFILE=compact` is the only accepted transport profile. The retired `legacy` value is rejected at startup. Deploy the matching API/client and migration `0062_retire_discovery_cache` with its 0060/0061 prerequisites. Bootstrap must advertise `submission_recovery_version: 1`: before resending a pre-update job, the client privately reads `/v1/run-tickets/{ticket_id}/submission` and retains an already accepted result without changing its body or key. Unaccepted input-only saved jobs use a bounded canonical-input recovery path; ordinary race submissions remain trajectory-only. A lost recovery reply or conflicting older in-flight body is reconciled by the same ticket lookup. Original recorded files and operation keys survive recovery. If that capability is absent, the original job stays pending until the service is updated. Retain compatible original worker cohorts until their accepted jobs drain; claims now filter actual pinned build/config. `BMT_WORKER_CONTRACT_WAIT_SECONDS=7200` bounds absent-compatible-capacity waiting without spending verification attempts; evidence stays retryable with its original contract. `BMT_REFRESH_RECOVERY_SECONDS=120` (maximum 300) bounds private same-operation refresh retransmission; distinct-operation/legacy reuse still revokes. Trusted proxy configuration, readiness/worker health and synthetic verification remain necessary.

Resume recovery never replays an abandoned charge. It permanently closes an unsubmitted attempt before refunding its requested unsettled banked/same-day resource. Submitted attempts cannot refund; daily allowance never rolls over and ad_preview never mints banked rewards. Bounded old-unsettled retention returns eligible banked resources before pruning. No ad/store fulfillment configuration was added.


## Native verifier isolation

The API, Studio and worker send track and replay JSON to the verifier over a Unix socket. The Compose verifier runs as UID 10001 with a read-only root filesystem, no network, no capabilities and no database or object-store configuration. It processes one native job at a time. Each job starts the pinned engine with a fresh home, a fixed script and an environment containing only its home, locale and allocator setting.

The Linux launcher requires Landlock ABI 3 or newer and libseccomp. Godot can read its staged project, runtime libraries and the job input. Its writable files are created before startup. Each file is limited to 8 MiB, the job has a 512 MiB address-space limit and verification has a 90-second wall-clock and CPU budget. Compose caps the entire verifier at one CPU, 768 MiB of memory, 96 tasks and 64 MiB of temporary storage. A rejected submission and a verifier outage take different worker paths. Loss of the socket or a required kernel control makes verification unavailable.

Run `python /app/deploy/check_verifier_isolation.py` inside the built Linux image under the deployment's security settings to check the actual filesystem, socket and resource restrictions. Run the same command with `--socket` from a client container to verify the five-lap fixture and its rewind through the live sidecar. Development-only test-driver generation and one-shot operator jobs use the same confined launcher in the shipping image. Direct native development tests using trusted fixtures can still run outside the Linux deployment.
