# Driving sounds · 22 November 2026

## Listen

**Super Rally at full speed.** These nine-second excerpts hold 198 km/h in fifth gear at full throttle. The revised high-load loop uses a steady rear exhaust recording with the upper rasp of the Cobra take. In the isolated engine mix, the spread between the quiet and loud 20 ms windows fell from 6.4 to 1.9 dB (5th to 95th percentile). Both previews use the full race mix at game volume. [Current exhaust at 198 km/h](evidence/super-rally-exhaust-2026-11-22/steady-speed-after.wav) · [Previous exhaust at the same speed](evidence/super-rally-exhaust-2026-11-22/steady-speed-before.wav)

**Super Rally acceleration.** The Cobra exhaust follows the car’s forward or reverse speed in its current gear. The three loaded microphone takes have steadier volume, so opening and releasing the accelerator controls the swell. The 12-second clip shows the simulated speed, gear and pedal alongside the race mix. [Watch the launch, four shifts and lift-off](evidence/super-rally-exhaust-2026-11-22/acceleration-sync.mp4) · [Hear the previous timing](evidence/super-rally-exhaust-2026-11-22/recorded-exhaust.wav)

The earlier vehicle and contact reels below retain the relative in-game levels. Each edit has a 12 ms fade and 350 ms between examples. The six-vehicle reel includes the previous Super Rally sound.

| Recording | Excerpt starts |
| --- | --- |
| [Six vehicles](evidence/driving-sounds-2026-11-22/six-vehicles.wav) | 0:00 Rally, 0:05.5 Super Rally, 0:11 Kart, 0:16.5 Forklift, 0:22 Volt, 0:27.5 Hovercraft. Each accelerates and then lifts off. |
| [Kerbs and collisions](evidence/driving-sounds-2026-11-22/kerbs-and-collisions.wav) | 0:00 crossing a kerb, 0:03 riding it at three speeds, 0:06 sliding along a fence, 0:09 oblique hit, 0:12 head-on crash. |

## Changes

| Requirement | Implementation | Audible result |
| --- | --- | --- |
| SFX01 · Powertrain | `game/vehicle/vehicle_audio_model.gd`, `game/vehicle/vehicle_audio.gd`, `scripts/build_electric_audio.py`, the three `electric_*_coast.wav` files and `electric_manifest.json` | Rally's recorded exhaust comes back progressively after a shift. Super Rally uses the existing Cobra recording with a 7,800 RPM redline and a 75 ms shift cut. The Kart flares as its clutch takes up. The Forklift pulls into a low working band under load. Volt's lift-off tone brings out the octave during regeneration. The Hovercraft fan spins down more slowly than it spools up. |
| SFX02 · Kerbs | `game/vehicle/surface_audio_model.gd` and `game/vehicle/vehicle_audio.gd` | Front and rear axle entries have different thumps. Contacts within 45 ms merge. The recorded rumble follows speed, wheel coverage and upward suspension travel. A sustained crossing produced two thumps in the actual race callback. |
| SFX03 · Collisions | `game/vehicle/vehicle_audio.gd` and `game/vehicle/vehicle_audio_model.gd` | Taps have a quieter, higher attack and hard impacts have a lower, longer decay. Each body has its own resonance. The Hovercraft hull now produces sliding friction against a barrier. |

## Verification

The follow-up SFX02 mix lowers rolling contact and both axle strikes by 2.5 dB. The kerb excerpts above use that mix. The desktop kerb suite passed all 103 checks twice. The first run reported a resource still in use during shutdown. A fresh verbose run exited cleanly. Both race crossings produced two thumps.

The following scripts ran with Godot 4.7.2. Desktop captures used Compatibility and the Dummy audio driver to record the mixer. The native Windows output test used WASAPI. Runs used separate local test profiles. The command form was `python scripts/run_no_crash_dialog.py -- <godot-console> --path game --audio-driver <driver> <display-flags> --script res://tests/<script>.gd -- --evidence-dir=<run-directory>`. All seven final runs passed.

| Script | Mode | Checks |
| --- | --- | ---: |
| `test_vehicle_audio` | Desktop capture | 1,725 |
| `test_grass_kerb_audio` | Desktop capture | 103 |
| `test_directional_collision_audio` | Desktop capture | 287 |
| `test_surface_impact_audio` | Headless | 72 |
| `test_bridge_scrape_audio` | Headless | 722 |
| `test_desert_soft_sand_audio` | Headless | 75 |
| `test_windows_impact_audio` | Desktop WASAPI | 18 |

Updated the vehicle, grass/kerb, directional collision, surface impact and desert soft-sand test scripts. Initial grass/kerb and desert runs exposed obsolete wheel-noise expectations for the Hovercraft. The raster-only surface test inherited the ellipse track's authored grass shoulder. The corrected fixtures check air-cushion silence and distinguish the bare raster shoulder from an authored verge. A first preview also captured resumed menu music. The final vehicle takes mute the music bus and check the paused tail for silence.

Ran `python scripts/build_electric_audio.py` and imported the three changed coast loops using the pinned headless editor. The six electric source hashes match the updated manifest and all three coast import checksums match their WAVs. FFT measurements put the octave 8.52 dB below the fundamental under power and 3.78 dB above it on lift-off. The desktop previews peak at −5.59 dBFS for the vehicles and −2.10 dBFS for the contacts. Physical Android listening and player preference remain unverified.
