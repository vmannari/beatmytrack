# Profile car picture startup and resume — 2026-11-18

PCB01: restore saved small car pictures while backgrounded when processing is available.
PCB02: show the selected saved picture before the header's first draw and on resume,
without waiting for a processing frame. PCB03: retain exact pixels, account/appearance
identity, race/loading exclusions, bounded work and shared Garage textures.

The earlier startup fix still required foreground for PNG reads and publication.
Its cache also waited for `_process` to dispatch/reap a worker. Backgrounding the
app therefore postponed a saved picture, and returning could draw a placeholder
before that queue completed. Android can suspend the process entirely; permitting
background work alone does not remove that dependency.

`core/app.gd` now permits the existing bounded PNG read path during backgrounded
menu/startup processing. It calls `header_car_appearance_cache.restore_selected()`
before attaching the profile widget, and directly during focus/resume notification
handling. That method restores only the selected, correctly keyed 512 × 288 PNG
using the existing size/header/decode validation and texture publication. It skips
stock and RAM hits, removes duplicate queued reads and cancels/reaps an already
admitted duplicate through the existing worker owner. It never joins a worker.
Other cars retain asynchronous loading. Active games, race loading and feature
loading still prohibit this work; 3D captures retain their foreground/idle policy.

The new regression uses a private records folder and a real-size PNG fixture based
on the packaged Kart picture, with one identifying corner pixel. Its declared paint
is synthetic: these checks prove IO, identity, exact pixels and scheduling, not
custom paint rendering. The real App header is inspected at its `ready` signal,
before its first draw. Cleared-cache pause/resume notifications then run without
any intervening process/draw frame. A paused SceneTree independently proves the
immediate restore has no processing-frame dependency. Duplicate workers, warm
repeats, race/loading exclusions, another account and a corrupt PNG are covered.

| Actual check | Result |
|---|---|
| New focused headless fixture | 22 checks, 0 failures |
| New focused Compatibility / desktop Mobile | 23 checks, 0 failures each; native profile captures |
| Same fixture with exact task-start App source, headless / Compatibility | Exactly 4 expected failures each: first picture, placeholder visibility, exact first texture and immediate resume |
| Existing startup/shared texture fixture, both desktop renderers | 16 checks, 0 failures each; 2 disk hits, 0 captures, 0 separate Garage renders |
| Former combined read gate, both desktop renderers | Exactly 2 expected failures each; both saved PNGs restore after that gate opens |
| Existing equipped-picture suite, Compatibility | 45 checks, 0 failures; original paint/parts rendering, reuse, disk and account checks |
| Production parser | 598 scripts, 0 failures |

Selected successful disk restores sampled approximately 2–5.2 ms on this PC,
including PNG decoding and texture upload. These are desktop samples, not an Android
latency guarantee. The paired focus/resume notifications do not duplicate a read.
Stock pictures and warm RAM hits perform no PNG read.

The first wrapper invocation retained a fixture failure: `tutorial_complete` is
not a supported saved preference, and an unauthenticated App starts on the account
screen, which has no profile header. The corrected fixture removes that preference
and opens the real Race menu before checking its first header. No production save
validation was changed. A first startup verifier attempt correctly observed two
old-gate failures, but still compared the process exit code against the failure
count; it now compares exit status and assertion count separately. All attempts
remain in the logs.

Commands actually run (the existing Python runner verifies the engine against
`godot-version.txt`, isolates APPDATA/LOCALAPPDATA and disables backend access):

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/dev.ps1 -Action TestScript -ScriptPath res://tests/test_profile_picture_background.gd -CommandTimeoutSeconds 90 -TestArgument --evidence-root=C:/Codes/Godot/Beat` my` track/docs/evidence/profile-picture-background-2026-11-18/headless
python scripts/run_shared_car_pictures.py headless-background-pictures-fixed res://tests/test_profile_picture_background.gd --direct
python scripts/run_shared_car_pictures.py gl_compatibility-background-pictures-final res://tests/test_profile_picture_background.gd --direct
python scripts/run_shared_car_pictures.py mobile-background-pictures-fixed res://tests/test_profile_picture_background.gd --direct
python scripts/run_shared_car_pictures.py headless-background-pictures-former-app res://tests/test_profile_picture_background.gd --direct --app-script=res://../build/profile-picture-background-2026-11-18/before/app.gd
python scripts/run_shared_car_pictures.py gl_compatibility-background-pictures-former-app res://tests/test_profile_picture_background.gd --direct --app-script=res://../build/profile-picture-background-2026-11-18/before/app.gd
python scripts/verify_profile_picture_startup.py gl_compatibility
python scripts/verify_profile_picture_startup.py mobile
python scripts/run_shared_car_pictures.py gl_compatibility-background-equipped res://tests/test_header_equipped_cache.gd --direct
python scripts/run_shared_car_pictures.py headless-background-production-parse res://tests/test_editor_shipping_parse.gd --direct
python scripts/checkpoint_profile_picture_background.py
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/clean_build.ps1 -Apply
```

[Task-start placeholder](evidence/shared-car-pictures-2026-11-15/gl_compatibility-background-pictures-former-app/restored-profile.png)
→ [restored profile](evidence/shared-car-pictures-2026-11-15/gl_compatibility-background-pictures-final/restored-profile.png);
[desktop Mobile](evidence/shared-car-pictures-2026-11-15/mobile-background-pictures-fixed/restored-profile.png).
[Compatibility report](evidence/shared-car-pictures-2026-11-15/gl_compatibility-background-pictures-final/report.json),
[Mobile report](evidence/shared-car-pictures-2026-11-15/mobile-background-pictures-fixed/report.json),
[former App failures](evidence/shared-car-pictures-2026-11-15/gl_compatibility-background-pictures-former-app/report.json),
[early PNG/shared texture Compatibility](evidence/profile-picture-startup-2026-11-16/gl_compatibility/5fd703b853/report.json),
[early PNG/shared texture Mobile](evidence/profile-picture-startup-2026-11-16/mobile/ea350f1595/report.json).

The [task-only patch](evidence/profile-picture-background-2026-11-18/source.patch)
and [checkpoint receipt](evidence/profile-picture-background-2026-11-18/source-checkpoint.json)
verify exact forward/reverse restoration in a small private Git repository. The
task-start App's preceding architecture/editor changes, other work and shared Git
index remain preserved. Generated build identity/project version updates from the
wrapper are excluded from this patch. Standard retention applies, without a task pin.

Reload/rebuild and owner/physical Android acceptance remain. No physical-device
query or test was performed. An absent, corrupt or obsolete PNG still needs a new
foreground capture; this change does not render while Android suspends the process.
No vehicle art/geometry, camera, handling, persistence schema, owner-save/process,
backend service, export, deployment or shared-index action was performed.
