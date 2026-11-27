"""Master the Super Rally engine from the CC0 Cobra and Nox exhaust recordings."""
import hashlib
import wave
from pathlib import Path

import numpy as np

from audio_loop_mastering import crossfade, level_texture
from compact_audio_mastering import seam_loop

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "build/vehicle_audio_sources/0534.wav"
SOURCE_HASH = "bdb932dfe8990afc584cd0d579fba068ce6b23c87d7389724e89567e2d0020a8"
REAR_SOURCE = SOURCE.with_name("Vehicle_Car_Engine_2000_RPM_Rear_Exterior_Loop_Mono.wav")
REAR_HASH = "41a2ad2784f3f4f8516ffacc96e23af6323ec16b6ab96e4fba8b0b8983e61f9c"
OUT = ROOT / "game/assets/audio/vehicles"
RATE = 44100

# Seconds in the original take. Avoid the clipped opening rev and the fade-out.
# Each band has its own passage so their exhaust pulses vary independently.
CUTS = {
    "load": ((3.05, 5.15), (5.55, 9.30), (7.00, 11.65)),
    "coast": ((15.10, 19.95), (12.90, 17.05), (16.30, 20.65)),
}
ANCHORS = (1200, 3120, 6000)


def high_load_sustain(cobra):
    if hashlib.sha256(REAR_SOURCE.read_bytes()).hexdigest() != REAR_HASH:
        raise ValueError("Unexpected steady rear exhaust master")
    with wave.open(str(REAR_SOURCE), "rb") as recording:
        rate = recording.getframerate()
        raw = np.frombuffer(recording.readframes(recording.getnframes()), np.uint8)
    octets = raw.reshape(-1, 3).astype(np.int32)
    pcm = octets[:, 0] | (octets[:, 1] << 8) | (octets[:, 2] << 16)
    rear = ((pcm ^ 0x800000) - 0x800000) / 8388608.0
    # Keep a continuous held rev, including its individual exhaust strokes.
    # Align the join on the recorded firing order before matching the Cobra pitch.
    rear = seam_loop(rear[round(.2 * rate):round(7.95 * rate)], rate, 52.1875)
    hz = np.fft.rfftfreq(len(rear), 1 / rate)
    color = (1 - np.exp(-(hz / 75) ** 2)) * np.exp(-(hz / 5200) ** 4)
    rear = np.fft.irfft(np.fft.rfft(rear) * color, n=len(rear))
    frames = 2 * len(cobra)
    positions = np.arange(frames) * (len(rear) / frames)
    rear = np.interp(positions, np.arange(len(rear) + 1), np.r_[rear, rear[0]])
    # Keep the Cobra's upper exhaust texture clear of the steady firing note.
    hz = np.fft.rfftfreq(len(cobra), 1 / RATE)
    rasp = np.fft.irfft(np.fft.rfft(cobra) * (1 - np.exp(-(hz / 480) ** 4)), n=len(cobra))
    rear /= np.sqrt(np.mean(rear ** 2))
    rasp /= np.sqrt(np.mean(rasp ** 2))
    return level_texture(rear + .26 * np.tile(rasp, 2), RATE)


def render(source, source_rate, band, mode):
    start, end = CUTS[mode][band]
    section = source[round(start * source_rate):round(end * source_rate)]
    loop = crossfade(section, source_rate, .18)
    # Match the game's gentler pitch travel for this microphone recording.
    speed = .88 * np.sqrt(ANCHORS[band] / ANCHORS[0])
    hz = np.fft.rfftfreq(len(loop), 1 / source_rate)
    low_cut = 1 - np.exp(-(hz / 32) ** 4)
    high_cut = np.exp(-(hz / min(14000, .42 * RATE / speed)) ** 8)
    filtered = np.fft.irfft(np.fft.rfft(loop) * low_cut * high_cut, n=len(loop))
    frames = round(len(loop) * RATE / (source_rate * speed))
    positions = np.arange(frames) * (len(loop) / frames)
    mix = np.interp(positions, np.arange(len(loop) + 1), np.r_[filtered, filtered[0]])
    if mode == "load" and band == 2:
        mix = high_load_sustain(mix)
    elif mode == "load":
        # Remove the donor driver's slow throttle swells from the sustain.
        # The in-game pedal supplies this envelope. Keep the individual strokes.
        mix = .20 * mix + .80 * level_texture(mix, RATE)
    target_rms = .202 if mode == "load" else .126
    gain = min(target_rms / np.sqrt(np.mean(mix ** 2)), .82 / np.max(np.abs(mix)))
    return mix * gain


def main():
    if hashlib.sha256(SOURCE.read_bytes()).hexdigest() != SOURCE_HASH:
        raise ValueError("Unexpected AC Cobra master. Restore it with fetch_vehicle_audio.py.")
    with wave.open(str(SOURCE), "rb") as recording:
        source_rate = recording.getframerate()
        source = np.frombuffer(recording.readframes(recording.getnframes()), dtype="<i2") / 32768
    for band in range(len(ANCHORS)):
        for mode in ("load", "coast"):
            mix = render(source, source_rate, band, mode)
            if np.max(np.abs(mix)) > .84:
                raise ValueError(f"Insufficient headroom in band {band} on {mode}")
            target = OUT / f"super_rally_{band}_{mode}.wav"
            with wave.open(str(target), "wb") as output:
                output.setparams((1, 2, RATE, 0, "NONE", "not compressed"))
                output.writeframes(np.rint(mix * 32767).astype("<i2").tobytes())


if __name__ == "__main__":
    main()
