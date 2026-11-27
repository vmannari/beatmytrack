# Backend and Google Cloud costs, 22 November 2026

The retained game API in `europe-west1` now serves all default traffic with **512 MiB** per instance, down from 1 GiB. At the usage observed during 14–20 November, halving its warm memory allocation saves an estimated **€2.88 gross per 30 days**. Credits covered the reviewed week. The first billing export covering the new configuration will be needed to measure the realized saving.

## What the service costs

The project-filtered detailed billing export for seven completed UTC dates, 14 November inclusive through 21 November exclusive, returned €20.075522 gross and −€20.075980 in credits. Net rounded to €0.00. The aggregate queries used a 100 MiB maximum billed size each. The 30-day column extrapolates the same usage and rates before credits.

| Component | Seven days | 30-day equivalent |
|---|---:|---:|
| Cloud SQL, including backups and storage | €10.6061 | €45.45 |
| Cloud Run worker pool | €6.6043 | €28.30 |
| Cloud Run minimum instance CPU and memory | €2.6900 | €11.53 |
| Other Cloud Run usage | €0.1202 | €0.52 |
| Artifact Registry and Cloud Storage | €0.0550 | €0.24 |
| **Total** | **€20.0755** | **€86.04** |

The minimum-instance memory SKU contributed €1.344977 in seven days. Half of that amount at the same duty cycle gives the €2.88 estimate, reducing the equivalent gross run rate to about **€83.16 per 30 days**. The API keeps one warm instance because a previous cold first request took 15.9 seconds. [Cloud Run pricing](https://cloud.google.com/run/pricing) · [Measured cold-start delay](RIVALRY_LOADING_2026_10_06.md)

Cloud SQL is already at the dedicated Enterprise custom minimum of one vCPU and 3.75 GiB. In the 24 hours sampled on 21–22 November it averaged 12.9% CPU and 32.2% memory, with up to 12 observed connections against a configured 40. A further compute reduction would require moving to a different machine class. The worker runs the verifier and publication service on one vCPU and 768 MiB. Its highest occupied memory bucket over 14 days reached an upper edge of 64% (492 MiB), leaving little margin at 512 MiB. [Cloud SQL instance settings](https://docs.cloud.google.com/sql/docs/postgres/instance-settings)

## API rollout and rollback

Across the same 14 days, the revision serving players had an observed memory bucket upper edge of 30% of 1 GiB, approximately 307 MiB. This is a sampled bound. Brief peaks can occur between samples. The preceding 24 hours included 951 API requests.

The candidate used the serving revision's immutable image. Its container specification matched the serving revision after accounting for the memory limit. CPU, concurrency of 16, minimum of one and maximum of two instances were verified. The website preview has its own image and retained its separate tag.

The candidate started at zero traffic. Its direct endpoint matched the original on health, readiness, bootstrap and the racing manifest. The first 10% trial automatically rolled back when the probe compared the dynamic bootstrap field `server_now` for equality. Repeated calls to the original revision reproduced the difference. The corrected probe checked that clock against current time within 15 seconds and compared every other field exactly.

The subsequent **10%, 50% and 100%** stages each passed 12 direct and 12 public reads at up to four concurrent requests. Two track catalogue pages also matched, and the preview health check returned HTTP 200. At 20:45 Helsinki, after removal of the temporary canary tag, all default traffic routed to `bmt-stg-e7a444ab-api-mem512-1122`. Health, readiness, bootstrap, manifest and the 12-track catalogue all returned HTTP 200 on the default URL. These checks cover the sampled workload. A full-capacity race burst remains unmeasured.

At 20:46 Helsinki, Cloud Monitoring had reported 89 HTTP 200 responses for the candidate, including verification traffic. The highest occupied memory bucket had an upper edge of 40% of 512 MiB. Cloud Logging returned zero candidate errors or HTTP 5xx records in the rollout window. Both sources have ingestion lag.

The previous 1 GiB revision remains available. To restore it on the retained service, route default traffic back with the following command and set `api_memory_mib` back to 1024 in the retained local configuration.

```powershell
gcloud.cmd run services update-traffic bmt-stg-e7a444ab-api --project=beat-my-track --region=europe-west1 --to-revisions=bmt-stg-e7a444ab-api-tel77-main-3dfe23=100
```

## Telemetry worker improvement

The reporting worker fetched six ownership records per telemetry partition in a sorted SQL union and reconstructed the progress vectors in Python. The revised query joins the same records by partition ID, reducing the result from **1,536 to 256 rows per summary**. The actor and shared fold positions retain their persisted order. Missing partition data aborts the summary transaction. The reporting cadence and schema stay the same.

| Local empty-queue summary publication | Original median | Revised median |
|---|---:|---:|
| PostgreSQL 17 | 17.47 ms | 14.98 ms |
| SQLite | 9.42 ms | 7.57 ms |

Each database ran 65 paired publications with alternating execution order. Medians exclude the first five pairs. The measurements include the whole summary transaction on a migrated local database. The telemetry, product analytics and GCP staging suites passed **100 tests**, including PostgreSQL concurrency and persisted reporting barriers. The worker improvement is in the workspace for its next release. The €2.88 estimate covers only the live API allocation.
