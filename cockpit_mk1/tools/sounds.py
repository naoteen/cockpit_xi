"""Generate mono, 16-bit PCM mechanical cues with the Python standard library."""
import math
import random
import struct
import wave
from pathlib import Path

OUT = Path(__file__).resolve().parents[1] / "apps/cockpit_mk1/assets"
OUT.mkdir(exist_ok=True)
RATE = 24000
rng = random.Random(425)
sin = lambda cycles: math.sin(2 * math.pi * cycles)


def build(name, duration, signal, loop=False):
    raw = bytearray()
    for i in range(round(RATE * duration)):
        t = i / RATE
        envelope = 1 if loop else min(1, t * 130, (duration - t) * 35)
        value = signal(t) * envelope
        raw.extend(struct.pack("<h", int(max(-1, min(1, value)) * 22500)))
    with wave.open(str(OUT / (name + ".wav")), "wb") as out:
        out.setparams((1, 2, RATE, 0, "NONE", "not compressed"))
        out.writeframes(raw)


build("switch", .08, lambda t: (sin(950*t)+.4*rng.uniform(-1, 1))*math.exp(-45*t))
build("denied", .20, lambda t: .65*sin(205*t)+.25*sin(195*t))
build("start", 2.6, lambda t: (.52*sin(55*t+48*t*t)+.18*sin(95*t+87*t*t))*min(1,t*1.6))
build("idle", 1, lambda t: .58*sin(81*t)+.22*sin(162*t)+.17*sin(245*t), True)
build("jet", 1, lambda t: .4*sin(55*t)+.3*sin(113*t)+.13*sin(308*t)+.17*rng.uniform(-1,1), True)
build("servo", 1, lambda t: .4*sin(185*t+.07*sin(5*t))+.25*sin(453*t)+.12*sin(930*t), True)
build("contact", .42, lambda t: (.6*sin(85*t-53*t*t)+.4*rng.uniform(-1,1))*math.exp(-9*t))
build("caution", .38, lambda t: .7*sin(606*t)+.2*sin(909*t))
build("warning", .48, lambda t: .72*sin((1010 if t<.24 else 760)*t))
print("Generated nine WAV cues.")
