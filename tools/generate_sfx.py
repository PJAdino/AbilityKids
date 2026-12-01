"""Synthesise the app's small sound effects into app/assets/sfx/ (pure Python, no downloads).

Usage:
    python tools/generate_sfx.py

Design rules (docs/01 §3.4): soft and warm, nothing that sounds like a buzzer or "failure".
The "gentle" sound for a wrong answer is a quiet, neutral two-note boop.
"""

import math
import struct
import sys
import wave
from pathlib import Path

RATE = 22050
OUT = Path(__file__).resolve().parents[1] / "app" / "assets" / "sfx"


def note(freq: float, dur: float, vol: float = 0.5, decay: float = 6.0, sweep_to: float | None = None):
    """A soft bell/marimba-like tone: sine + a quiet octave, quick attack, exponential decay."""
    n = int(RATE * dur)
    out = []
    phase = 0.0
    for i in range(n):
        t = i / RATE
        f = freq if sweep_to is None else freq + (sweep_to - freq) * (i / n)
        phase += 2 * math.pi * f / RATE
        attack = min(1.0, t / 0.005)
        env = attack * math.exp(-decay * t)
        out.append(vol * env * (math.sin(phase) + 0.25 * math.sin(2 * phase)))
    return out


def silence(dur: float):
    return [0.0] * int(RATE * dur)


def mix(*tracks_at: tuple[float, list[float]]):
    """Overlay tracks, each starting at a time offset in seconds."""
    length = max(int(at * RATE) + len(tr) for at, tr in tracks_at)
    buf = [0.0] * length
    for at, tr in tracks_at:
        start = int(at * RATE)
        for i, v in enumerate(tr):
            buf[start + i] += v
    return buf


def write(name: str, samples: list[float]) -> None:
    peak = max(1e-9, max(abs(s) for s in samples))
    scale = min(1.0, 0.9 / peak)
    # Short fade-out so nothing clicks.
    fade = int(RATE * 0.01)
    for i in range(1, fade + 1):
        samples[-i] *= i / fade
    OUT.mkdir(parents=True, exist_ok=True)
    with wave.open(str(OUT / f"{name}.wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(b"".join(struct.pack("<h", int(s * scale * 32767)) for s in samples))
    print(f"wrote {name}.wav ({len(samples) / RATE:.2f}s)")


C5, E5, G5, C6, E6, G6, C7 = 523.25, 659.25, 783.99, 1046.5, 1318.5, 1568.0, 2093.0


def main() -> int:
    write("tap", note(620, 0.09, vol=0.45, decay=40, sweep_to=900))
    write("place", note(330, 0.16, vol=0.45, decay=18, sweep_to=660))
    write("correct", mix((0, note(C6, 0.5, decay=7)), (0.09, note(E6, 0.5, decay=7)), (0.18, note(G6, 0.6, decay=6))))
    # Neutral, quiet, falling two-note "hmm-mm": never a buzzer.
    write("gentle", mix((0, note(G5, 0.22, vol=0.3, decay=12)), (0.13, note(E5, 0.28, vol=0.3, decay=10))))
    notes = [C5, E5, G5, C6, E6, G6, C7]
    write("celebrate", mix(*[(i * 0.08, note(f, 0.7, vol=0.4, decay=5)) for i, f in enumerate(notes)],
                           (0.6, note(C7, 0.9, vol=0.25, decay=4)), (0.6, note(G6, 0.9, vol=0.25, decay=4))))
    write("pop", mix((0, note(880, 0.12, vol=0.4, decay=30, sweep_to=1400)), (0.12, silence(0.02))))
    return 0


if __name__ == "__main__":
    sys.exit(main())
