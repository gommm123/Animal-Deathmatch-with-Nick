"""Models the great skull on the jungle temple and writes SourceAssets/scenery/SM_Skull.glb.
Plain Python, nothing to install:  python Tools/make_skull.py
Bones are added together as rounded solids, sockets are taken away, and the surface is
walked over a grid. One unit is one metre; y is up and it looks along z, as glTF has it."""
import json, math, os, struct

def capsule(a, b, ra, rb):
    d = [b[i] - a[i] for i in range(3)]; dd = sum(v * v for v in d)
    def f(p):
        t = max(0.0, min(1.0, sum((p[i] - a[i]) * d[i] for i in range(3)) / dd))
        return math.sqrt(sum((p[i] - a[i] - d[i] * t) ** 2 for i in range(3))) - (ra + (rb - ra) * t)
    return f

def ball(c, r):
    k = min(r)
    return lambda p: (math.sqrt(sum(((p[i] - c[i]) / r[i]) ** 2 for i in range(3))) - 1.0) * k

def join(a, b, k):
    h = max(0.0, min(1.0, 0.5 + 0.5 * (b - a) / k))
    return b + (a - b) * h - k * h * (1 - h)

# x is only ever positive here: the skull is the same on both sides.
BONE = [(ball((0, .50, -.28), (.80, .66, .98)), .10), (ball((0, .98, -.35), (.07, .30, .72)), .16),
        (capsule((.78, .50, .42), (.12, .20, .80), .17, .15), .12), (ball((0, -.30, .52), (.43, .42, .50)), .14),
        (capsule((.42, -.22, .70), (.88, -.02, .22), .12, .11), .10), (capsule((.88, -.02, .22), (.76, .10, -.45), .10, .10), .08),
        (capsule((0, .12, .80), (0, -.02, .98), .10, .07), .10), (capsule((.74, -.15, -.20), (.60, -.98, -.02), .13, .15), .08),
        (capsule((.60, -.98, -.02), (.30, -1.22, .72), .15, .14), .08), (capsule((.30, -1.22, .72), (0, -1.24, .84), .14, .15), .08)]
HOLES = [(ball((.40, .04, .86), (.27, .19, .46)), .06), (ball((.30, .10, .90), (.18, .12, .40)), .06), (ball((.08, -.24, 1.02), (.10, .19, .32)), .04), (ball((.70, .14, .06), (.12, .22, .34)), .06), (ball((0, -.95, .05), (.42, .26, .55)), .06)]
TEETH = [capsule((.30, -.56, .84), (.33, -1.10, 1.00), .105, .012), capsule((.16, -.62, .96), (.16, -.80, 1.01), .06, .03), capsule((.05, -.64, .99), (.05, -.80, 1.03), .05, .03),
         capsule((.38, -.56, .62), (.39, -.78, .64), .08, .035), capsule((.40, -.54, .42), (.41, -.72, .43), .08, .04),
         capsule((.22, -1.14, .84), (.24, -.72, .97), .09, .012), capsule((.08, -1.14, .92), (.08, -.98, .96), .05, .03), capsule((.34, -1.12, .60), (.36, -.94, .62), .07, .03), capsule((.42, -1.06, .38), (.43, -.90, .39), .07, .035)]

def field(x, y, z):
    p = (abs(x), y, z)
    d = 9.0
    for f, k in BONE:
        d = join(f(p), d, k)
    for f, k in HOLES:
        d = -join(-d, f(p), k)
    for f in TEETH:
        d = join(f(p), d, .02)
    return d

STEP, LO, N = .045, (-1.125, -1.48, -1.38), (51, 64, 60)
half = {}
def value(i, j, k):
    i = min(i, N[0] - 1 - i)  # Mirror image.
    v = half.get((i, j, k))
    if v is None:
        v = half[(i, j, k)] = field(LO[0] + i * STEP, LO[1] + j * STEP, LO[2] + k * STEP)
    return v

verts, index, tris = [], {}, []
CORNERS = [(a, b, c) for a in (0, 1) for b in (0, 1) for c in (0, 1)]
EDGES = [(a, b) for a in range(8) for b in range(a + 1, 8) if sum(x != y for x, y in zip(CORNERS[a], CORNERS[b])) == 1]
for i in range(N[0] - 1):
    for j in range(N[1] - 1):
        for k in range(N[2] - 1):
            v = [value(i + a, j + b, k + c) for a, b, c in CORNERS]
            if min(v) >= 0 or max(v) < 0:
                continue
            at, n = [0.0] * 3, 0
            for a, b in EDGES:
                if (v[a] < 0) != (v[b] < 0):
                    t = v[a] / (v[a] - v[b]); n += 1
                    for q in range(3):
                        at[q] += CORNERS[a][q] + (CORNERS[b][q] - CORNERS[a][q]) * t
            index[(i, j, k)] = len(verts)
            verts.append(tuple(LO[q] + ((i, j, k)[q] + at[q] / n) * STEP for q in range(3)))
for (i, j, k) in list(index):
    for axis in range(3):
        u, w = (axis + 1) % 3, (axis + 2) % 3
        c = [i, j, k]; e = list(c); e[axis] += 1
        inside = value(*c) < 0
        if inside == (value(*e) < 0):
            continue
        quad = []
        for du, dw in ((0, 0), (1, 0), (1, 1), (0, 1)):
            q = list(c); q[u] -= du; q[w] -= dw
            quad.append(index.get(tuple(q)))
        if None in quad:
            continue
        a, b, c2, d = quad if inside else quad[::-1]
        tris += [(a, b, c2), (a, c2, d)]
volume = sum(verts[a][0] * (verts[b][1] * verts[c][2] - verts[b][2] * verts[c][1]) + verts[a][1] * (verts[b][2] * verts[c][0] - verts[b][0] * verts[c][2]) + verts[a][2] * (verts[b][0] * verts[c][1] - verts[b][1] * verts[c][0]) for a, b, c in tris) / 6
if volume < 0:
    tris = [(a, c, b) for a, b, c in tris]
normal = [[0.0, 0.0, 0.0] for _ in verts]
for t in tris:
    a, b, c = (verts[q] for q in t)
    u, w = [b[q] - a[q] for q in range(3)], [c[q] - a[q] for q in range(3)]
    n = (u[1] * w[2] - u[2] * w[1], u[2] * w[0] - u[0] * w[2], u[0] * w[1] - u[1] * w[0])
    for q in t:
        for r in range(3):
            normal[q][r] += n[r]
normal = [tuple(v / max(math.sqrt(sum(x * x for x in n)), 1e-9) for v in n) for n in normal]

blob, views, accs = b"", [], []
for rows, fmt, kind, comp in ((verts, "3f", "VEC3", 5126), (normal, "3f", "VEC3", 5126), ([(q,) for t in tris for q in t], "I", "SCALAR", 5125)):
    data = b"".join(struct.pack("<" + fmt, *r) for r in rows)
    views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": len(data)})
    acc = {"bufferView": len(views) - 1, "componentType": comp, "count": len(rows), "type": kind}
    if rows is verts:
        acc["min"] = [min(v[q] for v in verts) for q in range(3)]; acc["max"] = [max(v[q] for v in verts) for q in range(3)]
    accs.append(acc); blob += data
head = json.dumps({"asset": {"version": "2.0"}, "scene": 0, "scenes": [{"nodes": [0]}], "nodes": [{"mesh": 0, "name": "SM_Skull"}], "buffers": [{"byteLength": len(blob)}], "bufferViews": views, "accessors": accs,
    "meshes": [{"name": "SM_Skull", "primitives": [{"attributes": {"POSITION": 0, "NORMAL": 1}, "indices": 2}]}]}).encode()
head += b" " * (-len(head) % 4)
path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "SourceAssets", "scenery", "SM_Skull.glb")
with open(path, "wb") as f:
    f.write(struct.pack("<III", 0x46546C67, 2, 28 + len(head) + len(blob)) + struct.pack("<II", len(head), 0x4E4F534A) + head + struct.pack("<II", len(blob), 0x004E4942) + blob)
print("skull: %d corners, %d triangles, volume %.2f" % (len(verts), len(tris), abs(volume)))
