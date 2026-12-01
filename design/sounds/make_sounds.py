#!/usr/bin/env python3
"""Writes Parallax's own game-event sounds (SSS-360).

Original sounds made from plain sine and soft square waves, and seeded noise,
so the studio owns them outright: red alert, message received, entering a
ship, self destruct, and shields up or cloaking. Standard library only. Run from anywhere:

    python3 design/sounds/make_sounds.py

The WAV files go to Shared/Sounds/ (16-bit mono, 22,050 Hz, under 1 s each).
"""

import math
import os
import random
import struct
import wave

RATE = 22050
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "Shared", "Sounds")


def tone(freq_start, freq_end, seconds, shape="sine", attack=0.01, release=0.05, tremolo=0.0):
    """One note gliding from freq_start to freq_end, with a soft envelope."""
    count = int(RATE * seconds)
    phase = 0.0
    out = []
    for i in range(count):
        t = i / RATE
        freq = freq_start + (freq_end - freq_start) * (i / max(count - 1, 1))
        phase += 2 * math.pi * freq / RATE
        if shape == "sine":
            value = math.sin(phase)
        else:
            # A square wave rounded off by its first three harmonics: buzzy
            # like a klaxon, without the harsh edge of a true square.
            value = (math.sin(phase) + math.sin(3 * phase) / 3 + math.sin(5 * phase) / 5) * 0.8
        envelope = min(1.0, t / attack) if attack > 0 else 1.0
        envelope *= min(1.0, (seconds - t) / release) if release > 0 else 1.0
        if tremolo:
            envelope *= 0.75 + 0.25 * math.sin(2 * math.pi * tremolo * t)
        out.append(value * envelope)
    return out


def bell(freq, seconds, decay=6.0):
    """A chime: a sine plus a quieter octave, dying away."""
    out = []
    for i in range(int(RATE * seconds)):
        t = i / RATE
        value = math.sin(2 * math.pi * freq * t) + 0.3 * math.sin(4 * math.pi * freq * t)
        out.append(value * math.exp(-decay * t) * min(1.0, t / 0.005))
    return out


def silence(seconds):
    return [0.0] * int(RATE * seconds)


def mix_at(base, extra, start_seconds):
    start = int(RATE * start_seconds)
    needed = start + len(extra)
    if len(base) < needed:
        base = base + [0.0] * (needed - len(base))
    for i, value in enumerate(extra):
        base[start + i] += value
    return base


def write(name, samples, peak=0.7):
    top = max(abs(s) for s in samples) or 1.0
    frames = b"".join(struct.pack("<h", int(s / top * peak * 32767)) for s in samples)
    path = os.path.normpath(os.path.join(OUT, name))
    with wave.open(path, "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes(frames)
    print(f"{path}  {os.path.getsize(path)} bytes")


def red_alert():
    # Three rising klaxon whoops.
    samples = []
    for _ in range(3):
        samples += tone(420, 820, 0.22, shape="square", attack=0.01, release=0.03)
        samples += silence(0.04)
    return samples


def message():
    # Two quick chimes, a fifth apart.
    samples = bell(988, 0.4)
    return mix_at(samples, bell(1480, 0.35), 0.09)


def enter_ship():
    # A rising four-note call, C E G C, with the last note held.
    samples = []
    for i, freq in enumerate([523.25, 659.25, 783.99, 1046.5]):
        last = i == 3
        samples += tone(freq, freq, 0.24 if last else 0.07, attack=0.005, release=0.15 if last else 0.02)
    return samples


def self_destruct():
    # A falling warble, then two low warning beeps.
    samples = tone(900, 180, 0.55, shape="square", attack=0.01, release=0.08, tremolo=14)
    samples += silence(0.05)
    for _ in range(2):
        samples += tone(220, 220, 0.09, shape="square", attack=0.005, release=0.02)
        samples += silence(0.05)
    return samples



def shield():
    # Shields up or cloaking: a soft whoosh. Noise through a low-pass filter
    # whose cutoff sweeps up and back down, over a faint rising tone. The
    # noise is seeded, so the file comes out the same every run.
    rng = random.Random(1201)
    seconds = 0.5
    count = int(RATE * seconds)
    low = 0.0
    phase = 0.0
    out = []
    for i in range(count):
        t = i / RATE
        x = i / (count - 1)
        cutoff = 300 + 2700 * math.sin(math.pi * x) ** 1.5
        a = 1 - math.exp(-2 * math.pi * cutoff / RATE)
        low += a * (rng.uniform(-1.0, 1.0) - low)
        phase += 2 * math.pi * (250 + 450 * x) / RATE
        envelope = min(1.0, t / 0.12) * min(1.0, (seconds - t) / 0.25)
        out.append((low * 0.85 + math.sin(phase) * 0.15) * envelope)
    return out

if __name__ == "__main__":
    write("parallax-red-alert.wav", red_alert())
    write("parallax-message.wav", message(), peak=0.55)
    write("parallax-enter-ship.wav", enter_ship(), peak=0.6)
    write("parallax-self-destruct.wav", self_destruct())
    write("parallax-shield.wav", shield(), peak=0.6)
