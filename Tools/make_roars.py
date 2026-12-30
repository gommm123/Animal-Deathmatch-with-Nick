"""Synthesises voices for animals the first game never had, to SourceAssets/audio. Plain Python.
Run: python Tools/make_roars.py [lion hippo eagle titanis]
A voice is a rough buzz (the folds) through a few resonances (throat and mouth) plus breath."""
import math, os, random, struct, sys, wave
RATE = 22050
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "SourceAssets", "audio")

def bump(t, a, b, rise, fall):
    if t < a or t > b: return 0.0
    return min(1.0, (t - a) / rise) * min(1.0, (b - t) / fall)

def voice(length, pitch, loud, tract, breath, rough, seed):
    rng = random.Random(seed); n = int(length * RATE); out = []; phase = 0.0; low = 0.0; jit = 0.0
    state = [[0.0, 0.0] for _ in tract(0.0)]
    for i in range(n):
        t = i / RATE
        jit += (rng.uniform(-1, 1) - jit) * 0.02
        f = pitch(t) * (1.0 + jit * rough)
        phase += f / RATE
        p = phase % 1.0
        # Folds that slap shut every other time a little weaker: that is what makes it a roar and not a horn.
        slap = 1.0 if int(phase) % 2 == 0 else 0.55
        buzz = (math.exp(-p * 7.0) - 0.14) * slap
        noise = rng.uniform(-1, 1); low += (noise - low) * 0.35
        x = (buzz + low * breath(t) * (0.45 + 0.55 * math.exp(-p * 4.0))) * loud(t)
        y = 0.0
        for k, (hz, wide, gain) in enumerate(tract(t)):
            r = math.exp(-math.pi * wide / RATE); a = 2 * r * math.cos(2 * math.pi * hz / RATE)
            s = state[k]; v = x * (1 - r) + a * s[0] - r * r * s[1]
            s[1], s[0] = s[0], v; y += v * gain
        out.append(y + x * 0.12)
    # As loud as the other animals' (0.21), with the peaks rounded off instead of clipped.
    level = math.sqrt(sum(v * v for v in out) / n) or 1.0
    out = [math.tanh(v / level * 0.24) for v in out]
    fade = int(0.02 * RATE)
    return [v * min(1.0, (n - i) / fade, i / 40 if i < 40 else 1.0) for i, v in enumerate(out)]

def lion(): # One long roar that opens, sags, and ends in a grunt.
    return voice(1.75, lambda t: 62 + 46 * math.sin(math.pi * min(t / 1.25, 1.0)) ** 0.8 - 10 * max(0.0, t - 1.0),
        lambda t: bump(t, 0.0, 1.32, 0.10, 0.45) + 0.7 * bump(t, 1.38, 1.72, 0.03, 0.22),
        lambda t: [(330 + 260 * math.sin(math.pi * min(t / 1.2, 1.0)), 110, 3.2), (900 + 260 * math.sin(math.pi * min(t / 1.2, 1.0)), 170, 1.6), (2100, 320, 0.5), (110, 70, 1.8)],
        lambda t: 0.55 + 0.35 * bump(t, 0.2, 1.1, 0.2, 0.4), 0.30, 3)

def hippo(): # The wheeze-honk: a bellow with a wheeze over it, then three grunts running down.
    beats = [(0.0, 0.72, 1.0), (0.80, 1.02, 0.85), (1.09, 1.30, 0.75), (1.37, 1.60, 0.62)]
    loud = lambda t: sum(v * bump(t, a, b, 0.035, 0.11) for a, b, v in beats)
    return voice(1.65, lambda t: (58 + 16 * math.sin(math.pi * min(t / 0.7, 1.0))) if t < 0.76 else 50 - 5 * (t - 0.8),
        loud, lambda t: [(230 if t < 0.76 else 290, 70, 3.6), (560 if t < 0.76 else 480, 120, 1.5), (1250, 260, 0.45), (85, 50, 2.6)],
        lambda t: 0.75 * bump(t, 0.05, 0.65, 0.2, 0.3) + 0.22, 0.22, 8)

def eagle(): # A scream that starts high, breaks, and falls away; then two short cries.
    top = lambda t: 1.0 if t < 0.95 else 0.92
    return voice(1.45, lambda t: (640 + 420 * min(t / 0.06, 1.0) - 330 * min(t / 0.9, 1.0) ** 1.4 + 26 * math.sin(t * 190)) if t < 0.92 else 820 - 500 * ((t - 0.92) % 0.25),
        lambda t: bump(t, 0.0, 0.88, 0.02, 0.34) + 0.75 * bump(t, 0.94, 1.12, 0.015, 0.08) + 0.6 * bump(t, 1.19, 1.38, 0.015, 0.10),
        lambda t: [(1900 * top(t), 420, 3.0), (3100, 600, 2.0), (4600, 900, 0.9), (900, 260, 0.9)],
        lambda t: 0.50 + 0.30 * bump(t, 0.3, 0.88, 0.2, 0.2), 0.55, 11)

def titanis(): # A drum of a chest: a boom through a shut beak, then the beak opens on a harsh bark.
    return voice(1.6, lambda t: 46 + 14 * math.sin(math.pi * min(t / 0.62, 1.0)) if t < 0.66 else 150 + 70 * math.sin(math.pi * min((t - 0.66) / 0.5, 1.0)) - 40 * (t - 0.66),
        lambda t: 0.8 * bump(t, 0.0, 0.62, 0.08, 0.16) + bump(t, 0.66, 1.28, 0.025, 0.30) + 0.55 * bump(t, 1.34, 1.58, 0.02, 0.14),
        lambda t: [(105, 40, 3.4), (240, 90, 1.4), (700, 240, 0.2)] if t < 0.65 else [(760, 170, 3.0), (1450, 260, 1.9), (2700, 480, 0.8)],
        lambda t: 0.25 if t < 0.65 else 0.70, 0.36, 21)

for name in (sys.argv[1:] or ["lion", "hippo", "eagle", "titanis"]):
    data = globals()[name]()
    with wave.open(os.path.join(OUT, "S_roar_%s.wav" % name), "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(RATE)
        w.writeframes(b"".join(struct.pack("<h", int(v * 30000)) for v in data))
    rms = math.sqrt(sum(v * v for v in data) / len(data))
    print("%s: %.2f s, loudness %.3f" % (name, len(data) / RATE, rms))
