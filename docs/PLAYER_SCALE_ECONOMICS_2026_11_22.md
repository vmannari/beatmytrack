# What one million players would cost

**The reference workload costs €31k–€38k per 30 days at one million daily active players.** It assumes 1% of race evidence stays protected for a year. If everyone finishes unfamiliar tracks and nearly every run stays a personal best, the same model reaches €39k–€47k. In the higher sizing, a full input replay for every finish at the locally sampled speed takes that stress case to about €57k. The lean workload models at €4.9k–€8.1k. These are months after one year of steady activity with European delivery. Capacity, worldwide traffic mix and player revenue still need measurement. At today's volume, the projected gross run rate is about €83 per 30 days. [Community-track analysis](#when-everyone-tries-community-tracks) · [Staging bill and allocation](BACKEND_CLOUD_COSTS_2026_11_22.md)

| Audience | Average DAU | Monthly accepted online races | Lean cloud cost | Reference cloud cost |
|---|---:|---:|---:|---:|
| 1M monthly players, each active 3 days/month | 100k | 30M | €889–€1,756 | €3,699–€4,920 |
| 1M daily players, assumed 5M distinct monthly players | 1M | 300M | €4,884–€8,090 | €30,834–€37,527 |

Three active days is an assumption about repeat play. For example, six active days among one million monthly players doubles average DAU and monthly races. The fixed database and volume-tiered charges make total cost grow at a different rate. Registered accounts chiefly add stored history and identity data. Active player-days drive requests, uploads and advertising opportunities.

## Where the money goes

Both profiles assume ten accepted online races per active player-day, two sessions, a fivefold peak, same-region services and a regional high-availability PostgreSQL primary. Lower and higher estimates vary API CPU time, total worker occupancy, primary sizing, reporting replica and working data. Growth continues after year one for protected recordings and permanent account and reward history.

| Per active player-day unless stated | Lean | Reference |
|---|---:|---:|
| Dynamic API calls | 60 | 150 |
| Compressed backend downloads | 0.5 MiB | 5 MiB |
| Hot, unprotected race detail | 7 days | 90 days |
| Routine telemetry events | 20 | 100 |
| Object writes | 32–128 records per pack, plus overhead | Two writes per race |
| Older exact receipts | Private compressed archive | Indexed SQL history |

At 1M DAU, player delivery alone moves from **€1,282 to €10,755/month** between profiles. In the reference case, SQL disks and backups add **€5,861–€8,267**, GCS bytes and operations add **€3,698–€3,806**, and log ingestion adds **€1,969** before contingency. The cheap case depends on cache reuse, proven packing, a working archive and retention that keeps up with incoming data. The live worker uses the default packing-off configuration. Preserve personal bests, challenge references, recoverable results and durable reward deduplication when changing retention. [Measured storage and cache trade-offs](BACKEND_LOCAL_COST_SIMULATION_2026_10_26.md)

I repriced the existing workload equations using 21 Google EUR SKUs on 22 November. The calculation uses the serving API's 512 MiB allocation, request-based billing throughout, the model's 60% utilization target, and 20% contingency. For 100k DAU it includes identity storage for the full 1M monthly users. The 1M DAU case uses 5M monthly identities. Neither infrastructure range includes acquisition, store fees, staffing, support, tax or exceptional incidents. The earlier €1,800 goal remains an engineering target. [Rate tiers and itemized results](evidence/player-scale-economics-2026-11-22/regional-costs.json) · [Original workload equations](evidence/backend-comprehensive-audit-2026-10-26/cost_model.py) · [Google Cloud Run pricing](https://cloud.google.com/run/pricing)

## What revenue would make growth worthwhile?

I propose a scale-up threshold of **€5 of net player receipts for every €1 of gross cloud cost**. That leaves 80% of receipts after cloud for acquisition, payroll, support, other operating costs and profit. A business can still lose money at this ratio. Also require positive acquisition contribution after those variable costs, and fund the gap between Google Cloud charges and provider payouts.

| Upper modeled cost used for planning | Receipts/month needed for 5× | Net receipts per 1,000 active player-days |
|---|---:|---:|
| 1M MAU, lean | €8,780 | €2.93 |
| 1M MAU, reference | €24,601 | €8.20 |
| 1M DAU, lean | €40,449 | €1.35 |
| 1M DAU, reference | €187,633 | €6.25 |

Use publisher ad revenue after adjustments plus net purchase proceeds after fees, refunds and applicable taxes. Divide by **all** active player-days, including ad-free players and non-payers. Track separately by acquisition cohort and country. Demo ads, ad opportunities and in-game coins generate no bankable receipts. The Android bridge contains Google's demo rewarded and interstitial units. [Android bridge](../native/admob/src/org/beatmytrack/admob/BmtAdMob.java) · [Google test ad documentation](https://developers.google.com/admob/android/test-ads)

For example, 0.5 **paid impressions** per active player-day at €5 publisher eCPM generates €75,000/month at 1M DAU, before purchases. That covers the upper lean bill 9.3 times and the upper reference bill 2.0 times. At 0.1 paid impressions and €2 eCPM, the same audience generates €6,000 and loses €2,090/month against the upper lean cloud bill alone. These inputs illustrate sensitivity. Use settled provider results for an investment decision.

## Garage data use during Weekly Rivalry

In the latest 5,000 staging API requests sampled on November 22, garage appearance reads accounted for 1,492,526 of 4,208,203 response bytes (35.5%, 2,052 requests). Current Rivalry standings used 1,040,071 bytes across 1,983 requests. Track discovery pages used 913,172 bytes across 105 requests. These Cloud Run totals include HTTP overhead. The sample spans November 20–22 and reflects staging traffic.

With the local client change, a clean garage in Weekly Rivalry rechecks every five minutes while standings keep their 30-second interval. Pending local edits still trigger reconciliation. A changed appearance on a second device can take up to five minutes to appear through the Rivalry poll. The backend now sends an empty 304 response when the client already has the current collection.

| Five minutes in Rivalry with six saved, unchanged cars | Previous | Updated |
|---|---:|---:|
| Garage reads from entry through the five-minute refresh | 11 | 2 |
| Full garage responses | 11 | 1 |
| Compressed garage response bodies | 3,201 bytes | 291 bytes |

The local API fixture used six stock designs, gzip and a cold first read. Each full response was 291 bytes compressed. The second request in the updated flow returned a zero-byte body. At one million daily players, **if every player completes one such session per day**, this example saves 270 million garage requests and 87.3 GB of response bodies per 30 days, plus the headers on skipped requests. Actual savings depend on Rivalry participation, session length, edits and cache reuse. The cost table above retains its original assumptions until released-client measurements establish bytes per active player-day.

## Data used to reopen track discovery

The game now sends a signature for the first page saved under the same account and filters. The backend checks current visibility and card order, then sends current ratings, finisher counts and fresh cursors. If artwork, membership, order or other card details have changed, it returns a full page with the existing outline-cache support. Both the current and older track-list endpoints also read only the canonical hash they need from each race manifest, avoiding transfer of the full manifest from SQL to the API.

| Body bytes for one 20-track page | Previous request | Updated request | Previous response | Updated response |
|---|---:|---:|---:|---:|
| First visit | 66 | 83 | 13,402 | 13,447 |
| Return with all outlines cached and the same cards | 467 | 548 | 3,426 | 892 |

Measured against the local API with distinct track identities, varying stats and six shipped route outlines. Totals use the actual response encoding and exclude HTTP headers. On the return visit, downloaded bytes fell 74% and combined body bytes fell 63%. A first visit added 62 combined bytes. One matching return per daily player at 1M DAU saves about 76 GB of outbound data per 30 days, around €5 in direct European delivery at the model’s marginal €0.071848/GiB. Cached visits still make one API request. The SQL change reduces internal data movement. Its financial impact has not been measured. [Regional price assumptions](evidence/player-scale-economics-2026-11-22/regional-costs.json)

**Race recording writes offer a larger opportunity.** With ten races per daily player and two object writes per race, 1M DAU generates 600 million writes per 30 days. Grouping 32 records per object and allowing 15% extra writes gives about 21.6 million writes. At the model’s regional Class A price of €4.49 per million operations, the gross difference is about €2,600 per month. The local packing test cut 512 writes to 16 and generated 46 MiB of additional PostgreSQL write-ahead log during the packed run. A net saving depends on database costs, pack occupancy and the time to confirm a race under load. [Measured packing trade-off](BACKEND_LOCAL_COST_SIMULATION_2026_10_26.md) · [Regional price assumptions](evidence/player-scale-economics-2026-11-22/regional-costs.json)

## When everyone tries community tracks

The important counts are **distinct documents downloaded per device**, **accepted finishes on new player/board combinations**, and **versions submitted by creators**. A million players can each pay for a first download of the same popular track. A thousand subsequent visitors can reuse the server’s copy, but each device still needs its own first copy. A player who tries and abandons ten tracks can generate downloads and tickets without generating ten personal bests.

### First visits and heavy tracks

On November 22 the public staging catalogue listed 33 tracks. Six credited a creator other than the house display name. I fetched those six public documents with gzip and measured response bodies of 2,732, 3,032, 3,142, 3,346, 5,917 and 6,864 bytes (mean 4,172). Uncompressed documents ranged from 6,348 to 20,484 bytes. A separate 30-day staging log query found 1,113 successful document GETs for 66 version URLs across the catalogue, averaging 3,325 bytes as reported by Cloud Run, including HTTP overhead. Neither sample establishes launch traffic or a size ceiling. The editor allows up to 4,096 authored objects and a 1 MiB uncompressed document. [Creator limits](CREATOR_CAPACITY_2026_10_23.md)

| Uncached documents per daily player | Monthly downloads at 1M DAU | Delivery at the six-track mean | At 64 KiB compressed | At 256 KiB compressed |
|---:|---:|---:|---:|---:|
| 1 | 30M | €11 | €173 | €691 |
| 10 | 300M | €110 | €1,545 | €5,492 |
| 30 | 900M | €330 | €4,177 | €14,829 |

These are standalone European delivery charges for document bodies over 30 days. The total game budget already includes 5 MiB of downloads per active player-day in the reference case. Ten 256 KiB documents consume 2.5 MiB of that allowance. Thirty consume 7.5 MiB before other traffic. Discovery pages, selected ghosts, tickets and results use additional bytes. At 300M downloads the variable API request charge is about €108 at the modeled marginal rate. If every request also misses the server cache and reads one GCS object, those reads add about €108 before compute, SQL or logging. Count only usage beyond the existing allowances when revising the total. [EUR price tiers](evidence/player-scale-economics-2026-11-22/regional-costs.json) · [Google Cloud Run pricing](https://cloud.google.com/run/pricing) · [Google Cloud Storage pricing](https://cloud.google.com/storage/pricing)

The browser can show published cards from metadata. Preparing a chosen online track checks the device and bundled documents for the exact content hash before fetching the full design. A new revision or new device can miss again. On the API, each document request checks visibility. Each instance shares concurrent fetches of the same immutable content, retains up to 256 entries or 32 MiB and admits four distinct preparations at once. A broad spread of cold tracks exercises SQL, object reads and admission differently from a popular shared track. At ten cold opens per day, the mean is 116 document requests/second, about 579/second at the modeled fivefold peak, before other endpoints. [Client download](../game/backend/cloud_tracks.gd) · [Document endpoint](../backend/bmt_backend/tracks.py) · [API cache and admission](../backend/bmt_backend/immutable_payloads.py)

### Finished races and retained bests

A player’s first verified ranked finish for a particular board creates a personal best. Boards are specific to a track version, vehicle and rules. Cleanup preserves race-best and lap-best source runs, as well as referenced competition results and creator proofs. One run can protect both bests. Repeating a familiar board can replace an old best or allow a non-improving run to skip verification. A first finish has no previous result to beat. The protected fraction is the share of unique source runs that remain referenced as they age. [Acceptance](../backend/bmt_backend/worker.py) · [Non-improving runs](../backend/bmt_backend/non_improving_runs.py) · [Retention rules](../backend/bmt_backend/maintenance.py)

| Runs that remain protected | Reference monthly cloud cost at year one | Net monthly receipts for the proposed 5× target |
|---:|---:|---:|
| 1% | €30.8k–€37.5k | €154k–€188k |
| 10% | €31.5k–€38.4k | €158k–€192k |
| 50% | €34.7k–€42.3k | €173k–€211k |
| 100% | €38.6k–€47.2k | €193k–€236k |

This changes only retention in the original reference model: ten accepted races per DAU per day, 3 KiB of SQL and 50 KiB of proof plus ghost per race, 90 days of ordinary history, and 20% contingency. The 100% case corresponds to up to 3.65 billion distinct protected finishes after one year. Those assumptions imply about 170 TiB of race objects alone. One year is the modeling horizon. A still-referenced best can survive beyond it, and extra player-board rows, indexes, backup growth or larger recordings may raise costs further. [Reproducible sensitivity calculation](evidence/player-scale-economics-2026-11-22/community_tracks.py)

**Verification can add another €9.7k/month including contingency.** Staging's public bootstrap advertised trajectory verification on November 22. The ranked path in the current checkout re-simulates recorded driving inputs. In a local persistent Godot worker, the 12,757-tick five-lap oval verified in 1.606, 1.455, 1.582 and 1.584 seconds, using the same geometry with three document IDs. These are desktop verifier timings, excluding queue and storage, with one physical layout. At 300M full checks/month and 60% utilization, 1.58 seconds per check implies about 305 continuously provisioned one-vCPU workers on average, versus 19 at the reference upper assumption of 0.10 seconds. At a sustained fivefold peak the on-time requirement is about 1,524 equivalents. Using the original 768 MiB worker price gives €8,635/month versus €546 for the worker component. Replacing that component once in the high-retention upper model gives about **€56.9k/month**, or **€284k in net monthly receipts** at 5×. This is a stress scenario. Confirm the deployed verification path, skip fraction, actual worker occupancy and database capacity before increasing traffic. [Ranked verifier](../backend/bmt_backend/verifier.py) · [Timing fixture](../backend/tests/fixtures/verified_oval.json) · [Capacity model](evidence/player-scale-economics-2026-11-22/community_tracks.py)

### Creation, publication and margin

Editing and testing one’s own draft, including repeated test laps, happen on-device. Explicit publication uploads the document and a creator-lap proof, checks both, and on success creates a version, a verified creator run and associated records. Retrieval and verification of a new ranked finish have separate costs. The admission limit is 1 MiB for the document and 2 MiB for the submitted proof. Unretired outstanding evidence is limited by default to 64 MiB or 128 entries per creator. Publishing slots are consumed once per eligible published version. An account starts with one slot and the listed single additional slot is €0.99 gross. Revenue from that slot does not scale with downloads of a popular track. [Local tests and publication](../game/backend/track_lifecycle.gd) · [Publication path](../backend/bmt_backend/publications.py) · [Evidence budgets](../backend/bmt_backend/publication_storage.py) · [Slots](../backend/bmt_backend/commerce.py)

For example, if 1% of 1M DAU successfully publish one new version each day, the catalogue gains **300,000 versions per 30 days** or **3.65M per year**, requiring sufficient slots. At the sample mean, a month’s new documents alone total about 1.25 GB of compressed downloads if each is fetched once. The permanent records and creator proofs grow separately. A previous local test completed a fresh oval publication in about 0.50 seconds with a warm engine. At 10,000 publications/day that timing implies roughly 1.4 busy worker-hours/day before failed attempts, retries, more complex layouts or peaks. The entitlement check that actually consumes the slot occurs at commit, after verification. A slot balance therefore does not bound the cost of unsuccessful requests. [Publication measurements](PUBLICATION_SPEED_2026_10_18.md) · [Publication transaction](../backend/bmt_backend/publications.py)

**Rollout decision.** Keep draft practice local. Compare two cohorts at the same race count, one rotating through unfamiliar community boards and one repeating familiar boards. Measure successful and abandoned cold opens, compressed bytes per open, simple and complex verification time, queue age, and net receipts per 1,000 player-days. Track unique protected runs and actual SQL/object bytes in aged cohorts, deduplicating race-best and lap-best references. Prioritize reducing duplicate stored evidence and retaining compact timing records where the game can do so without losing replay, ghost or dispute functionality. Gate acquisition on the higher measured cost per player-day. At the €56.9k stress point the proposed 5× threshold is **€9.48 net per 1,000 player-days**.

### Measured optimisations for community races on November 23

The workspace implementation reuses the immutable track’s hazard index throughout each ranked replay. Fluids are checked near the car and jump ramps along its movement since the previous tick. These are the same spatial queries used during play. The server still runs every recorded driving input through the pinned physics.

| Local five-lap verification, seconds | Previous first run | Updated first run | Previous warm median | Updated warm median |
|---|---:|---:|---:|---:|
| Original oval | 1.837 | 1.863 | 1.645 | 1.587 |
| Same oval with 240 distant oil patches | 17.050 | 1.945 | 17.451 | 1.832 |

Each warm median uses three repeats in a persistent Godot process. The benchmark added oil patches in a cluster near (56, 56) on the same layout. The complete returned result matched across implementations for each track, including all 2,130 ghost poses. Native checks also cover overlapping fluids and a driven crossing of a rotated ramp. The 89.5% warm improvement applies to the 240-patch fixture. Dense hazards actually encountered by the car, other layouts and cloud hardware need cohort measurements. If 1% of 300M monthly finishes saw this improvement, the earlier one-vCPU, 768 MiB, 60%-utilization model implies about **€854/month of avoided worker capacity** before contingency. Realizing that saving requires fewer billed worker-hours. [Replay runner](../game/backend/runner.gd) · [Frozen track](../game/backend/verification_track.gd) · [Regional worker rates](evidence/player-scale-economics-2026-11-22/regional-costs.json)

The ordinary public track-document request now reads current visibility, ownership and the content hash in one SQL query. Local anonymous requests previously issued four SELECTs and loaded the race manifest. Both full downloads and unchanged responses now issue one. Signed-in access and quarantined tracks retain their additional checks. At 300M ordinary downloads this removes up to 900M SELECTs in the measured request path. SQL instance savings depend on actual utilization. [Document endpoint](../backend/bmt_backend/tracks.py)

New ranked driving-input objects use gzip level 6. The measured 12,757-tick replay fell from 9,868 to 6,560 stored bytes (33.5%) and retained its original SHA-256 identity. Local compression averaged 0.39 versus 1.01 ms over 200 encodes at each setting. Older objects are still readable. At this sample size, one million distinct retained replays save 3.31 GB. Ghost bytes, SQL records and client uploads have separate costs. [Object storage](../backend/bmt_backend/storage.py) · [Replay fixture](../backend/tests/fixtures/verified_oval.json)

## Replay time and a sampled trajectory alternative (November 23)

The full verifier simulates 12,757 inputs for a 106-second race. An instrumented warm oval run spent roughly 1,000 ms in vehicle physics, 510 ms in race progression and 47 ms each in incident checks and ghost capture. The verifier now skips driver-facing checkpoint feedback after preserving the projection that arms the finish. It still checks ordered crossings and the finish on each tick. Wheel probes reuse their scratch state, clear sweeps can skip kerb sampling, and an empty speed-bump list resets the suspension response immediately.

| Five-lap test through the Python verifier | Before, elapsed | After, elapsed | After, Godot CPU |
| --- | ---: | ---: | ---: |
| Oval, compiled version cached | 1,570 ms | 903 ms | 875 ms |
| Oval, version new to the worker | 1,830 ms | 1,184 ms | 1,125 ms |
| Oval with 240 distant oil patches, cached | 1,626 ms | 1,145 ms | 1,078 ms |
| Same oil layout, new version | 1,923 ms | 1,238 ms | 1,188 ms |

Times are local Windows medians from three measured pairs per case after warmup, using a persistent worker and the staged server project. Different document IDs force compilation of the same physical layout. All 16 before/after result pairs matched, including the 2,130 ghost poses. At 300M full checks in 30 days and 60% worker utilization, 903 ms implies about 174 continuously provisioned one-vCPU workers, and 1,238 ms implies 239. Production hardware, layout diversity, utilization and traffic peaks determine actual capacity.

A separate feasibility probe decoded the full local trajectory, ran the existing ordered-gate check, compared displacement with average endpoint velocity, measured longitudinal and lateral acceleration and sampled the ground raster every 25 cm. The ordinary oval needed 2,130 samples and 5,773 raster reads. The peak displacement residual was 4.2 mm and all five lap tick counts matched. These observations describe one clean drive. Production thresholds need calibration for each car, legal off-road excursions, collisions, jumps and bridge layers. The probe measures a centreline and uses the ground layer. A footprint sweep and server-derived layer transitions would cost additional time. Preparing the track and gate descriptor from scratch took 184 ms once on this fixture. Geometry can be prepared once per immutable version and physics/rules build. [Reproducible probe](evidence/player-scale-economics-2026-11-22/trajectory_screen.py)

Across 100 warm local checks the probe took 7.8 ms at the median and 12.2 ms at p95, including JSON decoding. Queue, storage, network and one-time geometry preparation are excluded. Screening all submissions at 7.8 ms and replaying a further 1% at 903 ms gives about 17 ms of average worker time per submission. Each additional percentage point of full replays adds about 9 ms on this fixture.

The compact path upload carries tick, position and layer. Successive positions already yield interval velocity. If endpoint velocity materially improves classification, two signed 16-bit components would add 8,520 bytes for this race before transport encoding or compression. The ranked path still requires canonical driving inputs in this checkout. A product policy that accepts plausible casual results and fully verifies competitive results can reduce average compute while retaining input evidence for audits. [Path encoding](../game/backend/backend_client.gd) · [Existing trajectory check](../backend/bmt_backend/trajectory_verifier.py) · [Ranked verifier](../backend/bmt_backend/verifier.py)

The focused native verifier passed 30,196 checks, as did the three-rewind integration test and the driving, soil, kerb and checkpoint-forgiveness suites. The broader backend run had five failures covering historical rules, physics and vehicle manifests. The archived rules omit a layout constant used by the current runner. The baseline and updated build return the same manifests in the comparison. The speed-bump suite also reported one editor-resize failure, reproduced in an editor-only run.

## New ranked submissions use a light check (November 23)

New public race personal bests use sampled movement by default. Once a track version has more than 1,000 distinct public finishers across vehicles, a new personal best at displayed rank 1–20 on its vehicle and rules board must also pass the full input replay before publication or rewards. A first finish that brings the count to 1,001 qualifies. A returning driver's additional car does not increase the track's driver count. A tie for twentieth qualifies. Previously accepted entries receive no retrospective audit.

The client journals one immutable recording with sampled motion and the controls needed for a later audit. A 21-byte binary sample contains the tick, two position components, two velocity components and the road layer. The worker reads these directly, checks speed, departure acceleration, displacement, ground obstacles, bridge position and ordered gate crossings, and reuses the compiled geometry across drivers. Clear 8×8-cell tiles let it skip raster reads for whole segments. Elevated sections use bridge spans and ordered layer-aware gates. Off-road driving remains legal. Optional ghosts are presentation data. An incident-free award still requires the detailed simulation.

On the five-lap oval, the 2,130-sample motion proof used **59,696 bytes** including its JSON wrapper, compared with **214,734 bytes** for eight-number JSON samples before transport compression. Across 100 local checks, decoding and checking the packed proof took **2.85 ms median and 3.71 ms p95**, versus **5.47 ms median** for JSON samples through the same checker. Both produced identical lap ticks. These figures exclude inputs, ghosts, queueing, cold geometry preparation and storage. Controls remain packed in storage and expand to individual frames only for a full replay or an owner download. At a measured 903 ms per full replay, every percentage point of submissions escalated adds about 9 ms to the average worker time. The escalation share depends on how often players set a qualifying best.

The Godot client also shares positions between motion and ghost samples. It sends pose channels separately where needed and the complete pose at a fractional finish. With Godot gzip, the fixture's complete replay body was **67,356 bytes** with the ghost and **47,608 bytes** without it. The preceding controls-only body was **6,471 bytes**. All 2,130 ghost poses reconstructed in the cross-language check. At 300M identical submissions, the complete body would add roughly 18.3 TB of monthly uploads relative to controls alone. Stored bytes, retention, and billed egress depend on which objects are retained and downloaded. The worker stores scored ghosts independently. [Client encoding](../game/backend/path_wire.gd) · [Server decoding](../backend/bmt_backend/path_wire.py)

The rollout requires database migration `0079_tiered_verification`, the backend and worker, and the game client that sends both motion and controls. Pre-migration tickets retain their evidence contract. An older client submitting controls alone on a newly issued ranked ticket receives an update-required result. Creator publication and the separate daily flying-lap competition keep their own verification rules. Run the trajectory benchmark with `--ranked` to compare the two motion encodings. [Rank selection](../backend/bmt_backend/ranked_verification.py) · [Worker](../backend/bmt_backend/worker.py) · [Light check](../backend/bmt_backend/trajectory_verifier.py) · [Benchmark](evidence/player-scale-economics-2026-11-22/trajectory_screen.py)

## Controls before opening the next player cohort

1. **Keep an absolute cash budget for launch.** The visible project budget is €10/month, excludes all credits and alerts at 50%, 80% and 100% of actual spend. A single reviewed week cost €20.08 gross. Set stage-specific actual and forecast alerts, plus daily spend-rate and anomaly alerts, against an amount the owner can fund even at zero revenue. Ordinary alerts do not enforce a ceiling. Cloud Run supports a separate service spend cap with delayed enforcement and a possible service pause. SQL, persistent storage and in-flight work can continue accruing charges. [Google budgets](https://docs.cloud.google.com/billing/docs/how-to/budgets) · [Spend cap scope and limitations](https://docs.cloud.google.com/billing/docs/how-to/budgets-spend-caps)
2. **Measure the variables that move the bill daily.** Reconcile gross billing export by service and SKU to unique active player-days, accepted races, compressed bytes delivered, object operations, SQL/WAL growth, oldest unprocessed retention item and log bytes. Track euros per 1,000 active player-days and per 1,000 accepted races. Show promo credits separately. Alert on changes to these ratios and on a backlog even while the budget is below threshold. Use near-real-time service metrics for early warnings while cost exports and revenue settlements catch up.
3. **Exercise the peak before raising limits.** At 1M DAU the modeled fivefold peak is about 579 accepted races/s and 3,472–8,681 API requests/s. Today's service has at most two API instances, one worker and 128 queued verification slots. Scaling replicas also consumes database connections. Run staged open-loop tests on representative PostgreSQL history, including one popular track, a weekly rollover, cold downloads and a worker interruption. Require the queue and retention backlog to drain, acceptable player latency, and published costs per successful race. A recent canonical local check verified three races. A million-player capacity result remains open. [Capacity lab](../backend/LOAD_TESTING.md) · [Canonical check](BACKEND_PERFORMANCE_FIXES_2026_11_07.md)
4. **Tie expansion to receipts and cash.** At 1k, 10k and 100k DAU, reconcile two complete weekly cohorts with provider revenue, regional delivery costs and refunds, then repeat at the next tier. Hold acquisition or invitations when conservative receipts miss 5× projected cloud cost, cash spend approaches the owner's limit or reliability targets fail. Prioritize paid entitlements, purchases and already accepted results. Limit speculative ghost downloads, optional telemetry detail and artificial races first.
