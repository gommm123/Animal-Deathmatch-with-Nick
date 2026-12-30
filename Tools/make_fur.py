"""Turns the Godot bear's hair strands into a skinned mesh of thin ribbons that
bends with the bear. Only needs plain Python.
Run: python Tools/make_fur.py Bear     (reads and writes SourceAssets/bear)

Each strand is a ribbon of three pieces. The material turns every ribbon to face
the lens, so what is stored is the middle line and, per corner:
  NORMAL the skin's own direction at the root     TANGENT the way the hair runs
  UV0 the skin's paint at the root   UV1 (side -1..1, along 0..1)   UV2 (random, width)"""
import json, math, os, random, struct, sys, time

NAME = sys.argv[1] if len(sys.argv) > 1 else "Bear"
HERE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "SourceAssets", NAME.lower())
PER_GUIDE = 2 if NAME in ("Kangaroo", "Lion") else 3  # It has more guides to begin with.
# The Godot strands, and this many less one laid in between.
SPREAD = 0.012       # Metres.
random.seed(11)
t0 = time.time()

data = open(os.path.join(HERE, "SK_%s.glb" % NAME), "rb").read()
size = struct.unpack("<I", data[12:16])[0]
doc = json.loads(data[20:20 + size])
blob = data[28 + size:]
KIND = {5121: ("B", 1), 5123: ("H", 2), 5125: ("I", 4), 5126: ("f", 4)}
WIDE = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}


def read(i):
    a = doc["accessors"][i]
    v = doc["bufferViews"][a["bufferView"]]
    code, step = KIND[a["componentType"]]
    n = WIDE[a["type"]]
    at = v.get("byteOffset", 0) + a.get("byteOffset", 0)
    stride = v.get("byteStride", step * n)
    if stride == step * n:
        flat = struct.unpack_from("<%d%s" % (a["count"] * n, code), blob, at)
        return [flat[k:k + n] for k in range(0, len(flat), n)]
    return [struct.unpack_from("<%d%s" % (n, code), blob, at + k * stride) for k in range(a["count"])]


skin = doc["meshes"][0]["primitives"][0]["attributes"]
pos, nor, uv = read(skin["POSITION"]), read(skin["NORMAL"]), read(skin["TEXCOORD_0"])
joints, weights = read(skin["JOINTS_0"]), read(skin["WEIGHTS_0"])
CELL = 0.03
grid = {}
used = {i for (i,) in read(doc["meshes"][0]["primitives"][0]["indices"])}  # Not the crumbs that were dropped.
for i, p in ((i, pos[i]) for i in used):
    grid.setdefault((int(p[0] // CELL), int(p[1] // CELL), int(p[2] // CELL)), []).append(i)


def nearest(p):
    c = [int(v // CELL) for v in p]
    for reach in (1, 2, 5):
        best, far = -1, 1e9
        for x in range(c[0] - reach, c[0] + reach + 1):
            for y in range(c[1] - reach, c[1] + reach + 1):
                for z in range(c[2] - reach, c[2] + reach + 1):
                    for i in grid.get((x, y, z), ()):
                        q = pos[i]
                        d = (q[0] - p[0]) ** 2 + (q[1] - p[1]) ** 2 + (q[2] - p[2]) ** 2
                        if d < far:
                            best, far = i, d
        if best >= 0:
            return best, math.sqrt(far)
    return -1, 1e9


pts = [tuple(map(float, l.split()[1:4])) for l in open(os.path.join(HERE, "Hair_%s_strands.obj" % NAME)) if l.startswith("v ")]
strands = [pts[i:i + 4] for i in range(0, len(pts), 4)]
lost, worst = 0, 0.0
class Mesh:
    """What goes into one file."""
    def __init__(self):
        self.out, self.count, self.lo, self.hi, self.n = {k: bytearray() for k in ("P", "N", "T", "A", "B", "C", "J", "W", "I")}, 0, [1e9] * 3, [-1e9] * 3, 0

    def hair(self, line, along, i, rnd, wide):
        """One ribbon through these points; along says how far up the hair each one is."""
        out, base, last = self.out, self.count, len(line) - 1
        n = nor[i]
        for k in range(last + 1):
            a, b = line[max(k - 1, 0)], line[min(k + 1, last)]
            t = [b[x] - a[x] for x in range(3)]
            m = math.sqrt(sum(v * v for v in t)) or 1.0
            t = [v / m for v in t]
            # A hair's width apart, so no importer throws the ribbon away.
            c = (t[1] * n[2] - t[2] * n[1], t[2] * n[0] - t[0] * n[2], t[0] * n[1] - t[1] * n[0])
            for side in ((-1, 1) if k < last else (0,)):
                p = [line[k][x] + c[x] * side * 0.0002 for x in range(3)]
                for x in range(3):
                    self.lo[x], self.hi[x] = min(self.lo[x], p[x]), max(self.hi[x], p[x])
                out["P"] += struct.pack("<3f", *p)
                out["N"] += struct.pack("<3f", *n)
                out["T"] += struct.pack("<4f", t[0], t[1], t[2], 1.0)
                out["A"] += struct.pack("<2f", *uv[i])
                out["B"] += struct.pack("<2f", side, along[k])
                out["C"] += struct.pack("<2f", rnd, wide)
                out["J"] += struct.pack("<4" + j_code, *joints[i])
                out["W"] += struct.pack("<4f", *weights[i])
                self.count += 1
        for a in range(0, 2 * (last - 1), 2):
            out["I"] += struct.pack("<6I", base + a, base + a + 1, base + a + 2, base + a + 2, base + a + 1, base + a + 3)
        a = base + 2 * (last - 1)
        out["I"] += struct.pack("<3I", a, a + 1, a + 2)
        self.n += 1


near, far = Mesh(), Mesh()
j_code = KIND[doc["accessors"][skin["JOINTS_0"]]["componentType"]][0]
for guide in strands:
    for child in range(PER_GUIDE):
        line = guide
        i, d = nearest(line[0])
        if child:
            n = nor[i]
            # Somewhere beside its guide, on the skin, a little longer or shorter.
            r = [random.gauss(0, SPREAD * 0.6) for _ in range(3)]
            k = sum(a * b for a, b in zip(r, n))
            shift = [a - b * k for a, b in zip(r, n)]
            long = random.uniform(0.65, 1.12)
            root = [a + b for a, b in zip(guide[0], shift)]
            i, d = nearest(root)
            n2 = nor[i]
            sink = sum((a - b) * c for a, b, c in zip(root, pos[i], n2))
            root = [a - b * sink for a, b in zip(root, n2)]  # Back down onto the skin.
            bow = [random.gauss(0, 0.0022) for _ in range(3)]
            line = [tuple(root[a] + (q[a] - guide[0][a]) * long + bow[a] * k2 for a in range(3)) for k2, q in enumerate(guide)]
        if i < 0 or d > 0.06:
            lost += 1
            continue
        worst = max(worst, d)
        rnd, wide = random.random(), random.uniform(0.75, 1.3)
        cm = 100 * sum(math.dist(line[k], line[k + 1]) for k in range(3))
        if NAME == "Eagle": # Feathers: as broad as they are long would have it.
            wide = random.uniform(0.85, 1.15) * min(0.12 + 0.20 * cm, 1.5)
        if NAME in ("Lion", "Titanis") and cm > 9: # A mane: the material makes it broader, and lets it swing.
            wide += 2 * min(int(cm), 30)
        near.hair(line, (0, 1 / 3.0, 2 / 3.0, 1), i, rnd, wide)
        # From where a hair is thinner than a pixel every other one covers the skin just as well,
        # and one bend in it is as good as two. Not in a mane: that is long enough to see.
        if near.n % 2:
            if cm > 9:
                far.hair(line, (0, 1 / 3.0, 2 / 3.0, 1), i, rnd, wide)
            else:
                far.hair([line[0], [(a + b) / 2 for a, b in zip(line[1], line[2])], line[3]], (0, 0.5, 1), i, rnd, wide)

# The same bones and binding as the skin; only the mesh is new.
bind = doc["accessors"][doc["skins"][0]["inverseBindMatrices"]]
bv = doc["bufferViews"][bind["bufferView"]]
at = bv.get("byteOffset", 0) + bind.get("byteOffset", 0)
for mesh, kind_of in ((near, "Fur"), (far, "FurFar")):
    out = mesh.out
    out["M"] = bytearray(blob[at:at + bind["count"] * 64])
    binary, views, accessors, where = bytearray(), [], [], {}
    for key, kind, comp, n in (("P", "VEC3", 5126, 12), ("N", "VEC3", 5126, 12), ("T", "VEC4", 5126, 16), ("A", "VEC2", 5126, 8), ("B", "VEC2", 5126, 8), ("C", "VEC2", 5126, 8),
                               ("J", "VEC4", doc["accessors"][skin["JOINTS_0"]]["componentType"], 4 * KIND[doc["accessors"][skin["JOINTS_0"]]["componentType"]][1]), ("W", "VEC4", 5126, 16), ("I", "SCALAR", 5125, 4), ("M", "MAT4", 5126, 64)):
        while len(binary) % 4:
            binary.append(0)
        views.append({"buffer": 0, "byteOffset": len(binary), "byteLength": len(out[key])})
        accessors.append({"bufferView": len(views) - 1, "componentType": comp, "count": len(out[key]) // n, "type": kind})
        where[key] = len(views) - 1
        binary += out[key]
    accessors[where["P"]].update(min=mesh.lo, max=mesh.hi)
    while len(binary) % 4:
        binary.append(0)
    new = {"asset": {"version": "2.0", "generator": "make_fur.py"}, "scene": 0, "scenes": doc["scenes"], "nodes": doc["nodes"], "buffers": [{"byteLength": len(binary)}], "bufferViews": views, "accessors": accessors,
           "materials": [{"name": "M_%s_Fur" % NAME, "doubleSided": True}],
           "skins": [dict(doc["skins"][0], inverseBindMatrices=where["M"])],
           "meshes": [{"name": "SK_%s_%s" % (NAME, kind_of), "primitives": [{"attributes": {"POSITION": where["P"], "NORMAL": where["N"], "TANGENT": where["T"], "TEXCOORD_0": where["A"], "TEXCOORD_1": where["B"], "TEXCOORD_2": where["C"], "JOINTS_0": where["J"], "WEIGHTS_0": where["W"]}, "indices": where["I"], "material": 0}]}]}
    for node in new["nodes"]:
        if "mesh" in node:
            node["name"] = "SK_%s_%s" % (NAME, kind_of)
    text = json.dumps(new).encode()
    text += b" " * (-len(text) % 4)
    path = os.path.join(HERE, "SK_%s_%s.glb" % (NAME, kind_of))
    with open(path, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, 28 + len(text) + len(binary)))
        f.write(struct.pack("<II", len(text), 0x4E4F534A) + text)
        f.write(struct.pack("<II", len(binary), 0x004E4942) + binary)
print("%d strands from %d guides, %d corners, %d left out, furthest root %.1f cm off the skin, %.0f MB, %.0f s" % (near.n, len(strands), near.count, lost, worst * 100, len(binary) / 1e6, time.time() - t0))
print("%d of them, %d corners, for further off" % (far.n, far.count))
