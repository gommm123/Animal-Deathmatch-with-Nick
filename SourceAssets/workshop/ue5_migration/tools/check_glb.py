"""Checks exported .glb files without Godot or Unreal. python check_glb.py <files...>
Says what is structurally right; it cannot say what Unreal will make of them."""
import json, math, struct, sys
SIZE = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}
FMT = {5126: "f", 5123: "H", 5125: "I"}

def mul(a, b): return [sum(a[k*4+r]*b[c*4+k] for k in range(4)) for c in range(4) for r in range(4)]

def trs(n):
    x, y, z, w = n.get("rotation", [0, 0, 0, 1]); t = n.get("translation", [0, 0, 0])
    return [1-2*(y*y+z*z), 2*(x*y+z*w), 2*(x*z-y*w), 0, 2*(x*y-z*w), 1-2*(x*x+z*z), 2*(y*z+x*w), 0,
            2*(x*z+y*w), 2*(y*z-x*w), 1-2*(x*x+y*y), 0, t[0], t[1], t[2], 1]

def check(path):
    raw = open(path, "rb").read(); bad = []
    magic, ver, total, jl, jt = struct.unpack_from("<5I", raw)
    if magic != 0x46546C67 or ver != 2 or total != len(raw): bad.append("header")
    g = json.loads(raw[20:20+jl]); off = 20+jl+8
    if struct.unpack_from("<I", raw, 20+jl)[0] != g["buffers"][0]["byteLength"]: bad.append("buffer length")
    def read(i):
        a = g["accessors"][i]; v = g["bufferViews"][a["bufferView"]]; n = a["count"]*SIZE[a["type"]]
        if n*struct.calcsize(FMT[a["componentType"]]) != v["byteLength"]: bad.append(f"accessor {i} size")
        return struct.unpack_from(f"<{n}{FMT[a['componentType']]}", raw, off+v["byteOffset"])
    joints = 0; tree = ""
    if "skins" in g:
        s = g["skins"][0]; joints = len(s["joints"]); world = {}
        parent = {c: i for i, n in enumerate(g["nodes"]) for c in n.get("children", [])}
        def glob(i):
            if i not in world: world[i] = mul(glob(parent[i]), trs(g["nodes"][i])) if i in parent else trs(g["nodes"][i])
            return world[i]
        roots = [j for j in s["joints"] if j not in parent]
        if len(roots) != 1: bad.append(f"{len(roots)} root joints")
        ibm = read(s["inverseBindMatrices"]); worst = 0
        for k, j in enumerate(s["joints"]):
            m = mul(glob(j), ibm[k*16:k*16+16])
            worst = max(worst, max(abs(m[i]-(i % 5 == 0)) for i in range(16)))
        if worst > 1e-3: bad.append(f"rest pose is not the bind pose ({worst:.4f})")
        if len({g['nodes'][j]['name'] for j in s['joints']}) != joints: bad.append("duplicate bone names")
    tris = verts = 0; lo = [9e9]*3; hi = [-9e9]*3; vol = 0.0
    for m in g["meshes"]:
        for p in m["primitives"]:
            A = p["attributes"]; pos = read(A["POSITION"]); nor = read(A["NORMAL"]); idx = read(p["indices"]); n = len(pos)//3
            verts += n; tris += len(idx)//3
            if max(idx) >= n: bad.append("index out of range")
            if any(not math.isfinite(x) for x in pos): bad.append("non-finite position")
            if any(abs(math.sqrt(sum(c*c for c in nor[i:i+3]))-1) > 0.01 for i in range(0, len(nor), 3)): bad.append("normals not unit length")
            for k in range(3): lo[k] = min(lo[k], min(pos[k::3])); hi[k] = max(hi[k], max(pos[k::3]))
            agree = 0; seen = 0
            for t in range(0, len(idx), 3*41):
                a, b, c = (pos[i*3:i*3+3] for i in idx[t:t+3])
                u = [b[k]-a[k] for k in range(3)]; w = [c[k]-a[k] for k in range(3)]
                f = [u[1]*w[2]-u[2]*w[1], u[2]*w[0]-u[0]*w[2], u[0]*w[1]-u[1]*w[0]]
                seen += 1; agree += sum(f[k]*nor[idx[t]*3+k] for k in range(3)) > 0
            if agree < seen*0.95: bad.append(f"faces wound against their normals ({agree}/{seen}) in material {p.get('material')}")
            if "WEIGHTS_0" in A:
                w = read(A["WEIGHTS_0"]); j = read(A["JOINTS_0"])
                if max(abs(sum(w[i:i+4])-1) for i in range(0, len(w), 4)) > 1e-3: bad.append("weights do not sum to 1")
                if max(j) >= joints: bad.append("joint out of range")
            if "TEXCOORD_0" in A:
                uv = read(A["TEXCOORD_0"])
                if min(uv) < -1e-4 or max(uv) > 1.0001: bad.append("UVs outside 0..1")
    print(f"{'BAD ' if bad else 'ok  '}{path.replace(chr(92),'/').split('/')[-1]:28} {verts:7} points {tris:7} tris {joints:3} joints  size x {hi[0]-lo[0]:.2f} y {hi[1]-lo[1]:.2f} z {hi[2]-lo[2]:.2f} m, lowest {lo[1]:+.3f}  {'; '.join(sorted(set(bad)))}")
    return not bad

sys.exit(0 if all([check(p) for p in sys.argv[1:]]) else 1)
