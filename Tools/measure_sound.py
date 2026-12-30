"""Measures the recordings Tools/sound.sh makes: is anything clipped, is every kind of
blow heard over the forest, do hard blows sound harder than soft ones."""
import math, os, re, struct, wave
HERE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "Saved")
db = lambda x: 20 * math.log10(max(x, 1e-9))

def load(name):
    w = wave.open(os.path.join(HERE, "Sound", name + ".wav"))
    n, c, r = w.getnframes(), w.getnchannels(), w.getframerate()
    d = struct.unpack("<%dh" % (n * c), w.readframes(n))
    return [max(abs(d[i + k]) for k in range(c)) / 32768.0 for i in range(0, n * c, c)], r

def loud(d, r, a, b):
    part = d[max(0, int(a * r)):int(b * r)]
    return math.sqrt(sum(x * x for x in part) / max(1, len(part)))

bad = 0
def check(ok, text):
    global bad
    bad += not ok
    print(("PASS " if ok else "FAIL ") + text)

quiet, r = load("sound_quiet")
check(abs(len(quiet) / r - 4) < 0.5, "the recording keeps time with the fight: %.1f s for 4 s" % (len(quiet) / r))
hush = db(loud(quiet, r, 1.0, 3.5))
check(-60 < hush < -25, "the forest alone is a quiet bed: %.1f dB" % hush)
d, r = load("sound_fight")
peak, full = db(max(d)), sum(x > 0.985 for x in d)
check(full == 0 and peak < -0.3, "nothing clips in a whole fight: loudest sample %.1f dB, %d at full scale" % (peak, full))
print("INFO fight %.0f s, average %.1f dB" % (len(d) / r, db(loud(d, r, 0, len(d) / r))))
KINDS = ["blow", "claws", "bite", "crush", "wrench", "ground", "bite that misses", "swing that misses", "fall", "getting up", "leap", "landing", "pounce", "knockout", "waking", "defeat", "hold", "death roll", "kick", "charge", "head swing", "torn grip", "takedown"]
seen = {}
for line in open(os.path.join(HERE, "Logs", "sound.log"), encoding="utf8", errors="replace"):
    m = re.search(r"SOUND ([\d.]+) (\d+) ([\d.]+) (\d+)", line)
    if m:
        seen.setdefault(int(m[2]), []).append((float(m[1]), float(m[3]), int(m[4])))
times = sorted(t for v in seen.values() for t, _, _ in v)
for k in sorted(seen):
    if k in (9, 11, 14, 15):
        continue  # Silent on purpose.
    # Only the ones with a clear moment before them can be told from what came before.
    alone = [(t, w) for t, w, _ in seen[k] if not any(0.001 < t - o < 0.30 for o in times)]
    rise = [db(loud(d, r, t, t + 0.15)) - hush for t, _ in alone]
    if rise:
        check(sorted(rise)[len(rise) // 2] > 6, "%s: heard %.0f dB above the forest (%d of %d stood alone)" % (KINDS[k], sorted(rise)[len(rise) // 2], len(rise), len(seen[k])))
    else:
        print("INFO %s: %d, none far enough from other sounds to measure" % (KINDS[k], len(seen[k])))
hits = [(w, db(loud(d, r, t, t + 0.15))) for k in (0, 1, 2) for t, w, _ in seen.get(k, []) if not any(0.001 < t - o < 0.15 for o in times)]
hits.sort()
if len(hits) >= 8:
    q = len(hits) // 3
    soft, hard = sum(v for _, v in hits[:q]) / q, sum(v for _, v in hits[-q:]) / q
    check(hard > soft + 1, "hard blows are louder than soft ones: %.1f dB against %.1f" % (hard, soft))
print("%d problems" % bad)
