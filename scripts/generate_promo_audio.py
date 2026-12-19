#!/usr/bin/env python3
"""
Generates a clean, pleasant Apple Keynote-style ambient electro-piano & marimba soundtrack (36s stereo)
with synchronized subtle UI hover clicks matching the RingoRing motion video timeline.
"""
import math
import os
import struct
import subprocess
import tempfile
import wave

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_DIR = os.path.join(ROOT, "deliverables")
os.makedirs(OUT_DIR, exist_ok=True)
OUT_M4A = os.path.join(OUT_DIR, "promo_audio.m4a")

SR = 44100
DURATION = 36.0
N = int(SR * DURATION)

# Warm Apple-style progression: Fmaj7 -> G6 -> Em7 -> Am9 (in Hz)
CHORDS = [
    [174.61, 220.00, 261.63, 329.63, 392.00],  # Fmaj7(9)
    [196.00, 246.94, 293.66, 329.63, 440.00],  # G6(9)
    [164.81, 246.94, 293.66, 392.00, 493.88],  # Em7
    [220.00, 261.63, 329.63, 392.00, 493.88],  # Am9
]

# Delicate pentatonic marimba/bell motif (relative beat offsets inside each 4-beat bar)
ARP_NOTES = [
    (0.0, 523.25), (0.5, 659.25), (1.0, 783.99), (1.75, 659.25),
    (2.5, 587.33), (3.0, 659.25), (3.5, 523.25),
]

# Exact UI click/hover timestamps synchronized with MotionPromoRenderer.swift scenes
CLICK_TIMES = [
    4.9, 6.0, 6.8, 7.6, 8.4,       # Scene 2: Option press + 4 ring sector hovers
    11.4, 13.4,                     # Scene 3: Share Safely scan + done chime
    16.2, 18.6,                     # Scene 4: Video slider + PDF sign tick
    21.1, 22.0, 22.9, 23.8, 24.6,   # Scene 5: Starter ring ⌥⌘ + 4 hovers
    27.0, 28.0, 29.0, 30.0, 30.8,   # Scene 6: 5 styles showcase clicks
]


def main():
    left = [0.0] * N
    right = [0.0] * N

    bpm = 112.0
    beat_sec = 60.0 / bpm
    bar_sec = beat_sec * 4.0

    # 1. Warm airy pad + Rhodes-like chord swells per bar
    num_bars = int(DURATION / bar_sec) + 1
    for b in range(num_bars):
        t0 = b * bar_sec
        chord = CHORDS[b % len(CHORDS)]
        i0 = int(t0 * SR)
        i1 = min(N, int((t0 + bar_sec + 0.4) * SR))
        for i in range(i0, i1):
            dt = (i - i0) / SR
            # Soft attack & smooth decay
            env = min(1.0, dt / 0.22) * math.exp(-dt * 0.48)
            val_l = 0.0
            val_r = 0.0
            for idx, f in enumerate(chord):
                pan = (idx / max(1, len(chord) - 1)) * 0.6 - 0.3
                # Fundamental + gentle 2nd harmonic (Rhodes warmth)
                s = 0.75 * math.sin(2 * math.pi * f * dt) + 0.18 * math.sin(2 * math.pi * (2 * f) * dt) * math.exp(-dt * 1.4)
                val_l += s * (0.5 - pan * 0.4)
                val_r += s * (0.5 + pan * 0.4)
            gain = 0.065 * env
            left[i] += val_l * gain
            right[i] += val_r * gain

        # 2. Gentle sparkling marimba pluck arpeggio (bars 1..num_bars-2)
        if 1 <= b < num_bars - 1:
            for beat_off, freq in ARP_NOTES:
                nt = t0 + beat_off * beat_sec
                if nt >= DURATION - 2.5:
                    continue
                ni0 = int(nt * SR)
                ni1 = min(N, int((nt + 0.35) * SR))
                pan = 0.22 if int(beat_off * 2) % 2 == 0 else -0.22
                for i in range(ni0, ni1):
                    dt = (i - ni0) / SR
                    env = min(1.0, dt / 0.006) * math.exp(-dt * 11.5)
                    s = math.sin(2 * math.pi * freq * dt) + 0.22 * math.sin(2 * math.pi * freq * 3.0 * dt) * math.exp(-dt * 30.0)
                    left[i] += s * env * 0.048 * (0.5 - pan)
                    right[i] += s * env * 0.048 * (0.5 + pan)

        # 3. Very subtle deep soft pulse on beats 0 and 2 (Apple minimalism)
        if 1 <= b < num_bars - 1:
            for beat_off in (0.0, 2.0):
                kt = t0 + beat_off * beat_sec
                if kt >= DURATION - 3.0:
                    continue
                ki0 = int(kt * SR)
                ki1 = min(N, int((kt + 0.14) * SR))
                phase = 0.0
                for i in range(ki0, ki1):
                    dt = (i - ki0) / SR
                    f = 95.0 * math.exp(-dt * 24.0) + 46.0
                    phase += 2 * math.pi * f / SR
                    env = min(1.0, dt / 0.004) * math.exp(-dt * 18.0)
                    s = math.sin(phase) * env * 0.09
                    left[i] += s
                    right[i] += s

    # 4. Crisp UI hover clicks at scene interaction beats
    for ct in CLICK_TIMES:
        ci0 = int(ct * SR)
        ci1 = min(N, int((ct + 0.024) * SR))
        for i in range(ci0, ci1):
            dt = (i - ci0) / SR
            env = math.exp(-dt * 210.0)
            s = (0.55 * math.sin(2 * math.pi * 2600.0 * dt) + 0.30 * math.sin(2 * math.pi * 4100.0 * dt)) * env * 0.14
            left[i] += s
            right[i] += s

    # 5. Master fade-in (0.8s) and smooth fade-out (2.5s) + soft limiting
    fade_in_n = int(0.8 * SR)
    fade_out_n = int(2.5 * SR)
    for i in range(N):
        g = 1.0
        if i < fade_in_n:
            g = i / fade_in_n
        elif i > N - fade_out_n:
            g = max(0.0, (N - i) / fade_out_n)
        left[i] = math.tanh(left[i] * g * 1.35)
        right[i] = math.tanh(right[i] * g * 1.35)

    with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as tf:
        wav_path = tf.name
    try:
        with wave.open(wav_path, "wb") as wf:
            wf.setnchannels(2)
            wf.setsampwidth(2)
            wf.setframerate(SR)
            buf = bytearray()
            for i in range(N):
                li = int(max(-1.0, min(1.0, left[i])) * 32767.0)
                ri = int(max(-1.0, min(1.0, right[i])) * 32767.0)
                buf += struct.pack("<hh", li, ri)
            wf.writeframes(bytes(buf))
        subprocess.run(
            ["/opt/homebrew/bin/ffmpeg", "-y", "-i", wav_path, "-c:a", "aac", "-b:a", "192k", OUT_M4A],
            check=True,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
        print(f"Generated promo soundtrack: {OUT_M4A}")
    finally:
        if os.path.exists(wav_path):
            os.remove(wav_path)


if __name__ == "__main__":
    main()
