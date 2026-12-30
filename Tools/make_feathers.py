"""Lays the flight feathers of a bird: quills and coverts of both wings, and the tail.
Only needs plain Python. Run: python Tools/make_feathers.py Eagle
Reads the bones and binding of SK_<Name>.glb, writes SK_<Name>_Feathers.glb beside it.

Every feather is a cupped strip of real geometry tied to ONE bone and modelled with the wing OPEN,
in the frame of that bone's wing plane:
  b  back, toward the trailing edge (the part's own -X)
  o  out, the way the limb runs (shoulder to wrist); on the tail: to the bird's right
  n  up, out of the upper side of the wing (away from the body when the wing hangs folded)
A feather points along (sin phi, cos phi) in (b, o): 0 is straight out, 90 straight back.
The material folds the fan. It rebuilds that frame from the corner itself, so what is stored is:
  NORMAL n   TANGENT b   (o follows from the two)
  UV0 from the feather's turning point to this corner: (b, o) in cm, open. First, because the importer
      works tangents out again from this one, and so gets b.
  UV1 across -1..1 (+ is the trailing vane), along 0..1
  UV2 how far it turns when folded (radians, phi grows), how far it moves along n when folded (cm)
  UV3 side * (kind + 10 * bone + 0.9 * random), whole cm of length + phi / 2 pi
kinds: 1 primary 2 secondary 3 tertial 4 greater covert 5 lesser covert 6 under covert 7 tail 8 upper 9 under tail covert
bones: 0 forearm 1 upper arm 2 tail_1 3 tail_2;  side: +1 right, -1 left, tail +1"""
import json, math, os, random, struct, sys

NAME = sys.argv[1] if len(sys.argv) > 1 else "Eagle"
HERE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "SourceAssets", NAME.lower())
random.seed(5)
data = open(os.path.join(HERE, "SK_%s.glb" % NAME), "rb").read()
size = struct.unpack("<I", data[12:16])[0]
doc = json.loads(data[20:20 + size])
blob = data[28 + size:]
joints = [doc["nodes"][j]["name"] for j in doc["skins"][0]["joints"]]
bind = doc["accessors"][doc["skins"][0]["inverseBindMatrices"]]
bv = doc["bufferViews"][bind["bufferView"]]
at = bv.get("byteOffset", 0) + bind.get("byteOffset", 0)


def frame(bone, side):
    """Where the bone was while the skin was modelled: its joint, and b, o and n as directions."""
    m = struct.unpack_from("<16f", blob, at + joints.index(bone) * 64)
    # The inverse of a turn is its transpose: rows of the inverse are the bone's own axes.
    ax = [[m[0], m[4], m[8]], [m[1], m[5], m[9]], [m[2], m[6], m[10]]]
    t = m[12:15]
    p = [-sum(ax[k][i] * t[k] for k in range(3)) for i in range(3)]
    # A bone's own axes are x right, y up along the limb, z back.
    neg = lambda v: [-c for c in v]
    if bone.startswith("tail"):
        return p, ax[2], ax[0], ax[1]
    return p, ax[2], neg(ax[1]), ax[0] if side > 0 else neg(ax[0])


def smooth(a, b, x):
    t = min(max((x - a) / (b - a), 0.0), 1.0)
    return t * t * (3 - 2 * t)


out = {k: bytearray() for k in ("P", "N", "T", "A", "B", "C", "D", "J", "W", "I")}
count, lo, hi, made = 0, [1e9] * 3, [-1e9] * 3, {}


def feather(bone, side, kind, pivot, phi, long, wide, turn, fold_n, start=0.0, lead=1.0, trail=1.0, notch=0.0, point=0.0, sweep=0.0, camber=0.05, roll=5.0, rows=9, fine=True):
    """pivot (b, o, n) in cm; phi and turn in degrees; fold_n(d) is its height over the wing plane when folded."""
    global count
    p0, B, O, N = frame(bone + ("" if bone.startswith("tail") else "_r" if side > 0 else "_l"), side)
    a0 = math.radians(phi)
    d, x = (math.sin(a0), math.cos(a0)), (math.cos(a0), -math.sin(a0))
    cols = [-1, -0.55, -0.10, 0, 0.10, 0.55, 1] if fine else [-1, -0.5, 0, 0.5, 1]
    base, code = count, side * (kind + 10 * {"forearm": 0, "upper_arm": 1, "tail_1": 2, "tail_2": 3}[bone] + 0.9 * random.random())
    own = random.uniform(-0.6, 0.6)
    for r in range(rows + 1):
        s = r / rows
        s = s if s < 0.5 else 1 - (1 - s) ** 1.25 * 0.5 ** -0.25  # Rows close up toward the tip.
        tip = 1.0 if kind > 1 else math.sqrt(  # Only quills of the hand are cut to shape; round ends are the material's.
            max(1 - max((s - (0.80 - 0.25 * point)) / (0.20 + 0.25 * point), 0) ** 2, 0.0))
        body = smooth(-0.02, 0.16, s) * 0.85 + 0.15
        along = start + long * s
        for c in cols:
            vane = (trail if c > 0 else lead) * wide * body * max(tip, 0.02)
            if notch:  # Fingers: the vane steps in past the middle.
                vane *= 1 - notch * smooth(0.40, 0.56, s) * (0.78 if c > 0 else 1.0)
            v = c * vane
            off = v + sweep * long * s * s + own * s * s
            b, o = d[0] * along + x[0] * off, d[1] * along + x[1] * off
            shape = -camber * long * s * s - 0.30 * abs(c) ** 1.5 * vane * 0.55 + (0.16 if c == 0 else 0.0) - v * math.tan(math.radians(roll))
            n = pivot[2] + shape
            flat = fold_n(along) - 0.10 * abs(c) ** 1.5 * vane + (0.12 if c == 0 else 0.0) - v * math.tan(math.radians(roll * 0.35))
            q = [p0[i] + 0.01 * (B[i] * (pivot[0] + b) + O[i] * (pivot[1] + o) + N[i] * n) for i in range(3)]
            for i in range(3):
                lo[i], hi[i] = min(lo[i], q[i]), max(hi[i], q[i])
            out["P"] += struct.pack("<3f", *q)
            out["N"] += struct.pack("<3f", *N)
            out["T"] += struct.pack("<4f", *B, 1.0)
            out["A"] += struct.pack("<2f", b, o)
            out["B"] += struct.pack("<2f", c, s)
            out["C"] += struct.pack("<2f", math.radians(turn), flat - n)
            out["D"] += struct.pack("<2f", code, int(round(long)) + (a0 % (2 * math.pi)) / (2 * math.pi))
            out["J"] += struct.pack("<4H", joints.index(bone + ("" if bone.startswith("tail") else "_r" if side > 0 else "_l")), 0, 0, 0)
            out["W"] += struct.pack("<4f", 1, 0, 0, 0)
            count += 1
    k = len(cols)
    # Seen from the upper side the corners run the other way round on the left wing.
    flip = side < 0
    for r in range(rows):
        for c in range(k - 1):
            i = base + r * k + c
            t = [i, i + 1, i + k, i + 1, i + k + 1, i + k]
            out["I"] += struct.pack("<6I", *(t[::-1] if flip else t))
    made[kind] = made.get(kind, 0) + 1


# How high the folded wing lies over its own arm: out past the drumstick, in again toward the tail.
def hug(low, high, far=None):
    return lambda d: low + (high - low) * smooth(0, 34, d) - ((high - far) * smooth(70, 135, d) if far is not None else 0)


for side in (1, -1):
    # Primaries, outermost first, all from the hand.
    reach = [113, 127, 134, 134, 129, 120, 107, 93, 80, 71]
    phi = [5, 11, 17.5, 24.5, 32, 40, 48.5, 57.5, 67, 76]
    for i in range(10):
        folded = 135 + i * 1.5
        grade = smooth(0, 9, i)
        feather("forearm", side, 1, (1.0, 56.5 - i * 0.7, 0.1 * i), phi[i], reach[i] - 2, 6.7 + 0.5 * grade, folded - phi[i], hug(0.4 + 0.12 * i, 8.6 + 0.2 * i, 6.0 + 0.2 * i), start=2,
                lead=0.52 + 0.30 * grade, trail=1.12, notch=0.50 * (1 - smooth(5, 8.5, i)), point=0.9 - 0.7 * grade, sweep=0.055 * (1 - grade), camber=0.035, rows=16)
        feather("forearm", side, 4, (-0.6, 56 - i * 1.1, 2.6 + 0.08 * i), phi[i] + 3, 43 - i * 1.6, 3.6, folded - phi[i] - 2, hug(3.4 + 0.1 * i, 11.4 + 0.1 * i), start=1, lead=0.8, point=0.3, camber=0.03, rows=7, fine=False)
        feather("forearm", side, 6, (0.0, 55.5 - i * 1.0, -2.0), phi[i] + 4, 36 - i * 0.9, 3.6, folded - phi[i] - 4, hug(-1.0, 6.4), start=1, point=0.2, camber=0.0, roll=-5, rows=6, fine=False)
        if i % 2 == 0:
            feather("forearm", side, 5, (-2.6, 56 - i * 1.3, 4.0), phi[i] + 8, 22, 3.4, folded - phi[i] - 6, hug(5.0, 12.2), start=0, point=0.1, camber=0.05, rows=6, fine=False)
    # Secondaries along the hand's own bone, elbow last.
    for i in range(13):
        t = i / 12
        o, p = 50.5 - 47.5 * t, 80 + 13 * t
        f = 143 - 21 * t
        long = 67 - 6 * math.sin(math.pi * min(t * 1.3, 1)) - 5 * t
        feather("forearm", side, 2, (2.0, o, 1.0 + 0.04 * i), p, long, 5.7, f - p, hug(2.4 + 0.10 * i, 10.6 + 0.10 * i), start=0.5, lead=0.85, trail=1.05, point=0.0, camber=0.10, rows=10)
        feather("forearm", side, 4, (0.2, o, 4.2), p + 1, 30, 4.0, f - p, hug(5.4 + 0.05 * i, 12.2 + 0.08 * i), start=0, camber=0.10, rows=7, fine=False)
        feather("forearm", side, 5, (-3.2, o + 1.9, 5.2), p + 2, 21, 3.7, f - p, hug(6.4, 12.6), start=0, camber=0.09, rows=6, fine=False)
        feather("forearm", side, 5, (-6.0, o + 0.6, 5.0), p + 2, 14, 3.6, f - p, hug(6.0, 10.0), start=0, camber=0.10, rows=5, fine=False)
        feather("forearm", side, 6, (-5.6, o + 0.6, -4.8), p + 3, 12, 3.6, f - p, hug(-4.0, 1.0), start=0, camber=-0.06, roll=-5, rows=5, fine=False)
        feather("forearm", side, 6, (0.0, o, -3.8), p + 2, 27, 4.0, f - p, hug(-2.2, 7.0), start=0, camber=-0.05, roll=-5, rows=6, fine=False)
        feather("forearm", side, 6, (-3.0, o + 1.9, -4.8), p + 3, 17, 3.6, f - p, hug(-3.4, 5.0), start=0, camber=-0.04, roll=-5, rows=5, fine=False)
    # Tertials on the upper arm close the wing against the body.
    for i in range(9):
        t = i / 8
        o, p = 46.0 - 42 * t, 93 + 8 * t
        f = 41 - 16 * t
        long = 60 - 17 * t
        feather("upper_arm", side, 3, (2.6, o, 1.4 + 0.05 * i), p, long, 5.9, f - p, hug(4.0 + 0.1 * i, 9.6 - 0.45 * i), start=0.5, lead=0.95, point=0.0, camber=0.10, rows=10)
        feather("upper_arm", side, 4, (0.4, o, 5.6), p + 1, 29 - 4 * t, 4.3, f - p, hug(7.0 + 0.05 * i, 11.4 - 0.3 * i), start=0, camber=0.12, rows=7, fine=False)
        feather("upper_arm", side, 5, (-3.6, o - 1.5, 6.4), p, 21, 3.9, f - p, hug(7.4, 11.6 - 0.2 * i), start=0, camber=0.10, rows=6, fine=False)
        feather("upper_arm", side, 5, (-7.6, o + 0.8, 6.0), p, 15, 4.2, f - p, hug(6.8, 10.5), start=0, camber=0.12, rows=5, fine=False)
        feather("upper_arm", side, 6, (-7.0, o + 0.8, -5.8), p + 2, 13, 4.2, f - p, hug(-5.0, -1.0), start=0, camber=-0.06, roll=-5, rows=5, fine=False)
        feather("upper_arm", side, 6, (0.0, o, -5.0), p + 1, 27, 4.4, f - p, hug(-3.0, 4.0), start=0, camber=-0.05, roll=-5, rows=6, fine=False)
        feather("upper_arm", side, 6, (-3.4, o - 1.5, -6.0), p + 2, 18, 3.9, f - p, hug(-4.4, 2.0), start=0, camber=-0.04, roll=-5, rows=5, fine=False)
# Tail: twelve, spread; shut they lie one under the other, the middle pair on top.
for i in range(12):
    k = i - 5.5
    a = abs(k)
    phi = 90 - k * 11.6
    feather("tail_2", 1, 7, (9 - a * 0.5, k * 0.75, 0.6 - 0.28 * a), phi, 66 - 0.55 * a * a * 0.4, 5.6, k * 11.6 - k * 1.7, lambda d, a=a: 0.6 - 0.30 * a, start=1, lead=1.0, trail=1.0, point=0.15, camber=0.03, roll=0, rows=12)
for i in range(9):
    k = i - 4
    a = abs(k)
    phi = 90 - k * 12
    feather("tail_1", 1, 8, (13 + a * 0.4, k * 1.6, 5.2 - 0.35 * a), phi, 42 - 1.6 * a, 4.4, k * 8, lambda d, a=a: 5.2 - 0.35 * a - 0.10 * d, camber=0.09, roll=0, rows=7, fine=False)
    if a < 4:
        feather("tail_1", 1, 9, (12 + a * 0.4, k * 1.7, -4.6 + 0.35 * a), phi, 38 - 1.6 * a, 4.4, k * 8, lambda d, a=a: -4.6 + 0.35 * a + 0.08 * d, camber=-0.08, roll=0, rows=6, fine=False)

out["M"] = bytearray(blob[at:at + bind["count"] * 64])
binary, views, accessors, where = bytearray(), [], [], {}
for key, kind, comp, n in (("P", "VEC3", 5126, 12), ("N", "VEC3", 5126, 12), ("T", "VEC4", 5126, 16), ("A", "VEC2", 5126, 8), ("B", "VEC2", 5126, 8), ("C", "VEC2", 5126, 8), ("D", "VEC2", 5126, 8),
                           ("J", "VEC4", 5123, 8), ("W", "VEC4", 5126, 16), ("I", "SCALAR", 5125, 4), ("M", "MAT4", 5126, 64)):
    while len(binary) % 4:
        binary.append(0)
    views.append({"buffer": 0, "byteOffset": len(binary), "byteLength": len(out[key])})
    accessors.append({"bufferView": len(views) - 1, "componentType": comp, "count": len(out[key]) // n, "type": kind})
    where[key] = len(views) - 1
    binary += out[key]
accessors[where["P"]].update(min=lo, max=hi)
while len(binary) % 4:
    binary.append(0)
new = {"asset": {"version": "2.0", "generator": "make_feathers.py"}, "scene": 0, "scenes": doc["scenes"], "nodes": doc["nodes"], "buffers": [{"byteLength": len(binary)}], "bufferViews": views, "accessors": accessors,
       "materials": [{"name": "M_%s_Feathers" % NAME, "doubleSided": True}],
       "skins": [dict(doc["skins"][0], inverseBindMatrices=where["M"])],
       "meshes": [{"name": "SK_%s_Feathers" % NAME, "primitives": [{"attributes": {"POSITION": where["P"], "NORMAL": where["N"], "TANGENT": where["T"], "TEXCOORD_0": where["A"], "TEXCOORD_1": where["B"], "TEXCOORD_2": where["C"], "TEXCOORD_3": where["D"], "JOINTS_0": where["J"], "WEIGHTS_0": where["W"]}, "indices": where["I"], "material": 0}]}]}
for node in new["nodes"]:
    if "mesh" in node:
        node["name"] = "SK_%s_Feathers" % NAME
text = json.dumps(new).encode()
text += b" " * (-len(text) % 4)
with open(os.path.join(HERE, "SK_%s_Feathers.glb" % NAME), "wb") as f:
    f.write(struct.pack("<III", 0x46546C67, 2, 28 + len(text) + len(binary)))
    f.write(struct.pack("<II", len(text), 0x4E4F534A) + text)
    f.write(struct.pack("<II", len(binary), 0x004E4942) + binary)
print("%d feathers %s, %d corners, %d triangles" % (sum(made.values()), dict(sorted(made.items())), count, len(out["I"]) // 12))
