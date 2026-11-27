# Cloud Run verifier deployment, 23 November 2026

The retained `beat-my-track` backend in `europe-west1` serves the validated backend and rules release. The API passed a 5% canary and serves 100% of traffic on `bmt-stg-e7a444ab-api-00095-mx7`. Studio serves `bmt-stg-e7a444ab-studio-00021-2x2`. The worker runs `bmt-stg-e7a444ab-worker-00055-xg2`.

Database backup `1795459824383` succeeded before migration. The live schema is `0079_tiered_verification`. The public bootstrap advertises `tiered_race_verification_version = 1`. New ranked submissions use the light verifier. A new qualifying personal best requires a full replay when its track version has more than 1,000 distinct public drivers and its vehicle leaderboard rank is at most 20, including tied times. Existing submissions receive no retrospective audit.

All 33 visible published track heads, including the player-created track, passed native validation and received compatible immutable revisions. The refresh also advanced the current daily discovery pins. The catalog acceptance reports 33 compatible tracks and all six vehicles.

Cloud Run's kernel rejected the original Landlock requirement. The launcher now uses Landlock where ABI 3 is available and an unprivileged user and mount namespace on Cloud Run. The private root contains the pinned engine, required libraries, game files and the current job's input and output files. Read-only mounts protect the runtime and input. The launcher clears capabilities, locks out root capability gains, clears inherited descriptors and installs the existing syscall filter before executing Godot. The engine environment and CPU, address-space, file-size and descriptor limits remain explicitly bounded.

The API uses a 512 MiB backend container and a 768 MiB verifier container, each with one CPU. Studio uses two 768 MiB containers, each with one CPU. Their verifier containers use a 1 MiB shared socket volume and a 64 MiB temporary volume. Include those allocations in the cloud cost model.

The two-container worker revision could not see its managed database socket. The deployed worker instead supervises the verifier broker inside its single-container allocation of one CPU and 768 MiB. The broker receives only `HOME` and `LANG` in its environment. The supervisor monitors broker failure and keeps it alive during application-worker shutdown grace. Each engine launch receives the same kernel filesystem and syscall restrictions. The deployed worker passed database connectivity and verifier-availability checks.

The final focused deployment and channel selection passed 48 tests, including credential clearing. Actual Linux process supervision passed 17 tests, including broker failure, exit-zero failure and shutdown ordering. Both filesystem backends passed local restriction checks. Cloud Run passed the namespace restriction checks, the 12,757-tick five-lap replay, the ten-second rewind replay and verification through the Unix socket using the planned memory volumes. The real storage smoke passed with two diagnostic objects. Final public health, readiness and bootstrap checks passed, and the worker reported available.

The API and Studio image is `sha256:ed915aa1d648880cd0e86f483a3d94448529c8cd0983a816e6885bde8b227e2d`. The worker image is `sha256:2d0707df267a6ffe12fc50768e28f4274c9f755b1381633a394ef0f236ac51f2`. Workload-specific digests and final configurations are recorded in the private deployment receipts.

The runtime rules use the tested snapshot captured before concurrent edits to `game/editor/road_pieces.gd` and `game/editor/road_piece_catalog.gd`. The worker image adds the tested supervisor change to that canonical snapshot. Game clients must match the deployed rules contract.

The kernel mechanisms follow the Linux user namespace and capability interfaces. The managed database configuration follows Cloud Run's Cloud SQL volume interface. [Linux user namespaces](https://www.man7.org/linux/man-pages/man7/user_namespaces.7.html), [Linux capabilities](https://www.man7.org/linux/man-pages/man7/capabilities.7.html), [Cloud Run volumes](https://docs.cloud.google.com/run/docs/reference/rest/v2/Volume).
