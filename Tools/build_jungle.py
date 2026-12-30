"""Builds the jungle arena from nothing: imports its meshes and noise, makes its materials
and lays out /Game/AnimalDeathmatch/Environments/L_Jungle. Safe to run again; it clears the
level first. The look and the layout are the Godot arena's (scripts/arena/jungle.gd), and so
is most of the shader text. Godot metres are centimetres here, and Godot's z is our y.
Run: bash Tools/jungle.sh"""
import unreal, json, math, os, random, struct

BASE = "/Game/AnimalDeathmatch"
SCENE = BASE + "/Environments/Jungle"
ROOT = unreal.Paths.convert_relative_path_to_full(unreal.Paths.project_dir())
SRC = os.path.join(ROOT, "SourceAssets")
assets = unreal.EditorAssetLibrary
mel = unreal.MaterialEditingLibrary
tools = unreal.AssetToolsHelpers.get_asset_tools()
ARGS = unreal.SystemLibrary.get_command_line()
E = unreal
P = unreal.MaterialProperty
ST = unreal.MaterialSamplerType
OT = unreal.CustomMaterialOutputType
ONLY_LEVEL = "-onlylevel" in ARGS  # Leave the materials alone and lay out the level again.


def hexed(s, a=1.0):
    """A colour as written in the Godot scripts, in linear light."""
    out = []
    for i in (0, 2, 4):
        v = int(s[i:i + 2], 16) / 255.0
        out.append(v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4)
    return unreal.LinearColor(out[0], out[1], out[2], a)

# ---------------------------------------------------------------- meshes and noise
def bring(path, dest, name):
    t = unreal.AssetImportTask()
    t.filename, t.destination_path, t.destination_name = path, dest, name
    t.automated = True; t.replace_existing = True; t.save = True
    tools.import_asset_tasks([t])

def write_blade(path, length, width, arch, segments):
    """One fallen leaf, the way plant_kit.gd grows a blade."""
    pos, uv, col, idx = [], [], [], []
    for i in range(segments + 1):
        t = i / segments
        w = width * math.sin(math.pi * (0.12 + 0.88 * t)) * (1 - t * 0.35)
        c = (0, length * (t - arch * t * t * 0.55), -length * arch * t * t)
        for x in (-1, 0, 1):
            pos.append((c[0] + x * w, c[1] + abs(x) * w * 0.35, c[2])); uv.append((x, t)); col.append((t, 0, 0, 1))
        if i:
            for k in (0, 1):
                a, b = (i - 1) * 3 + k, i * 3 + k
                idx += [a, b, a + 1, a + 1, b, b + 1]
    nrm = [(0, 0.3, 0.95)] * len(pos)
    blobs, views, accs = b"", [], []
    for rows, fmt, kind, comp in ((pos, "3f", "VEC3", 5126), (nrm, "3f", "VEC3", 5126), (uv, "2f", "VEC2", 5126), (col, "4f", "VEC4", 5126), ([(i,) for i in idx], "I", "SCALAR", 5125)):
        data = b"".join(struct.pack("<" + fmt, *r) for r in rows)
        views.append({"buffer": 0, "byteOffset": len(blobs), "byteLength": len(data)})
        acc = {"bufferView": len(views) - 1, "componentType": comp, "count": len(rows), "type": kind}
        if rows is pos:
            acc["min"] = [min(r[k] for r in pos) for k in range(3)]; acc["max"] = [max(r[k] for r in pos) for k in range(3)]
        accs.append(acc); blobs += data
    j = json.dumps({"asset": {"version": "2.0"}, "scene": 0, "scenes": [{"nodes": [0]}], "nodes": [{"mesh": 0, "name": "SM_Litter"}], "buffers": [{"byteLength": len(blobs)}], "bufferViews": views, "accessors": accs,
        "meshes": [{"name": "SM_Litter", "primitives": [{"attributes": {"POSITION": 0, "NORMAL": 1, "TEXCOORD_0": 2, "COLOR_0": 3}, "indices": 4}]}]}).encode()
    j += b" " * (-len(j) % 4)
    with open(path, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, 28 + len(j) + len(blobs)) + struct.pack("<II", len(j), 0x4E4F534A) + j + struct.pack("<II", len(blobs), 0x004E4942) + blobs)

if not os.path.exists(os.path.join(SRC, "scenery", "SM_Litter.glb")):
    write_blade(os.path.join(SRC, "scenery", "SM_Litter.glb"), 1.0, 0.36, 0.25, 2)

def mesh(name):
    dest = SCENE + "/Meshes"
    for path in ("%s/%s/StaticMeshes/%s" % (dest, name, name), "%s/%s" % (dest, name)):
        if assets.does_asset_exist(path) and "-reimport" not in ARGS:
            return unreal.load_asset(path)
    bring(os.path.join(SRC, "scenery", name + ".glb"), dest, "")
    found = [a for a in assets.list_assets(dest, True) if a.split("/")[-1].split(".")[0] == name]
    for a in found:
        m = unreal.load_asset(a)
        if isinstance(m, unreal.StaticMesh):
            n = m.get_editor_property("nanite_settings"); n.set_editor_property("enabled", False); m.set_editor_property("nanite_settings", n)
            assets.save_loaded_asset(m)
            unreal.log_warning("MESH %s %s" % (a, m.get_bounding_box()))
            return m
    raise RuntimeError("no mesh %s in %s" % (name, found))

NAMES = ["Boulder_A", "Boulder_B", "Boulder_C", "BroadLeaf", "Crown_A", "Crown_B", "Fern", "GrassTuft", "LeafClump", "Mushroom", "Trunk_A", "Trunk_B", "Trunk_C", "Trunk_D", "Litter", "Skull"]
M = {n: mesh("SM_" + n) for n in NAMES}
SHAPE = {n: unreal.load_asset("/Engine/BasicShapes/" + n) for n in ("Cube", "Sphere", "Cylinder", "Cone", "Plane")}

def noise(name):
    path = SCENE + "/Textures/T_Noise_" + name
    if not assets.does_asset_exist(path):
        bring(os.path.join(SRC, "textures", "T_Noise_%s.png" % name), SCENE + "/Textures", "T_Noise_" + name)
        t = unreal.load_asset(path)
        t.set_editor_property("srgb", False)
        t.set_editor_property("compression_settings", unreal.TextureCompressionSettings.TC_NORMALMAP if name.endswith("_n") else unreal.TextureCompressionSettings.TC_MASKS)
        assets.save_loaded_asset(t)
    t = unreal.load_asset(path)
    if not t.get_editor_property("never_stream"):  # Always in full view: fetching it bit by bit only makes the picture stop.
        t.set_editor_property("never_stream", True); assets.save_loaded_asset(t)
    return path

NOISE = {n: noise(n) for n in ("rough", "rough_n", "cell", "cell_n", "broad")}

# ---------------------------------------------------------------- numbers every material shares
def collection(name, scalars, vectors):
    path = BASE + "/Materials/" + name
    c = unreal.load_asset(path) if assets.does_asset_exist(path) else tools.create_asset(name, BASE + "/Materials", unreal.MaterialParameterCollection, unreal.MaterialParameterCollectionFactoryNew())
    have = [str(p.get_editor_property("parameter_name")) for k in ("scalar_parameters", "vector_parameters") for p in c.get_editor_property(k)]
    if have != [k for k, _ in scalars] + [k for k, _ in vectors]:
        for kind, cls, rows in (("scalar_parameters", unreal.CollectionScalarParameter, scalars), ("vector_parameters", unreal.CollectionVectorParameter, vectors)):
            out = []
            for k, v in rows:
                p = cls(); p.set_editor_property("parameter_name", k); p.set_editor_property("default_value", unreal.LinearColor(*v) if isinstance(v, tuple) else v); out.append(p)
            c.set_editor_property(kind, out)
        assets.save_loaded_asset(c)
    return c

MPC_WEATHER = collection("MPC_Weather", [("Wetness", 0.2), ("Wind", 0.8), ("Dark", 0.0)], [])
MPC_JUNGLE = collection("MPC_Jungle", [("Rain", 0.0), ("RainShare", 1.0), ("Flash", 0.0)],
    [("FlashFrom", (0, -1, 0.35, 0)), ("Fight", (0, 0, 90, 0)), ("Lens", (0, 800, 135, 1)), ("Drift", (0, 0, 80, 40))])

# ---------------------------------------------------------------- materials
def fresh(name, **props):
    path = SCENE + "/Materials/" + name
    if assets.does_asset_exist(path):
        m = unreal.load_asset(path)
        mel.delete_all_material_expressions(m)
    else:
        m = tools.create_asset(name, SCENE + "/Materials", unreal.Material, unreal.MaterialFactoryNew())
    for k, v in props.items():
        m.set_editor_property(k, v)
    return m

class Graph:
    def __init__(self, m):
        self.m, self.n = m, 0
    def node(self, cls, **props):
        self.n += 1
        e = mel.create_material_expression(self.m, cls, -1600 + (self.n % 6) * 250, -900 + (self.n // 6) * 220)
        for k, v in props.items():
            e.set_editor_property(k, v)
        return e
    def noise(self, *names):
        return {n: self.node(E.MaterialExpressionTextureObjectParameter, parameter_name=n, texture=unreal.load_asset(NOISE[n]), sampler_type=ST.SAMPLERTYPE_NORMAL if n.endswith("_n") else ST.SAMPLERTYPE_MASKS) for n in names}
    def vec(self, name, *v):
        return (self.node(E.MaterialExpressionVectorParameter, parameter_name=name, default_value=v[0] if v and isinstance(v[0], unreal.LinearColor) else unreal.LinearColor(*(v or (0, 0, 0, 0)))), "RGBA")
    def num(self, name, v=0.0):
        return self.node(E.MaterialExpressionScalarParameter, parameter_name=name, default_value=v)
    def const(self, v):
        return self.node(E.MaterialExpressionConstant, r=v)
    def shared(self, name):
        return self.node(E.MaterialExpressionCollectionParameter, collection=MPC_WEATHER if name in ("Wetness", "Wind", "Dark") else MPC_JUNGLE, parameter_name=name)
    def place(self):
        """World position before anything is moved by the wind."""
        return self.node(E.MaterialExpressionWorldPosition, world_position_shader_offset=unreal.WorldPositionIncludedOffsets.WPT_EXCLUDE_ALL_SHADER_OFFSETS)
    def root(self):
        """Where this copy of the mesh stands."""
        t = self.node(E.MaterialExpressionTransformPosition, transform_source_type=unreal.MaterialPositionTransformSource.TRANSFORMPOSSOURCE_INSTANCE, transform_type=unreal.MaterialPositionTransformSource.TRANSFORMPOSSOURCE_WORLD)
        mel.connect_material_expressions(self.node(E.MaterialExpressionConstant3Vector), "", t, "")
        return t
    def own(self, i):
        return self.node(E.MaterialExpressionPerInstanceCustomData, data_index=i)
    def across(self, src, out=""):
        i = self.node(E.MaterialExpressionVertexInterpolator)
        mel.connect_material_expressions(src, out, i, "")
        return i
    def code(self, text, inputs, out, extra=()):
        c = self.node(E.MaterialExpressionCustom, code=text, output_type=out)
        rows = []
        for k in inputs:
            r = unreal.CustomInput(); r.set_editor_property("input_name", k); rows.append(r)
        c.set_editor_property("inputs", rows)
        if extra:
            rows = []
            for k, t in extra:
                r = unreal.CustomOutput(); r.set_editor_property("output_name", k); r.set_editor_property("output_type", t); rows.append(r)
            c.set_editor_property("additional_outputs", rows)
        for k, v in inputs.items():
            src, pin = v if isinstance(v, tuple) else (v, "")
            if not mel.connect_material_expressions(src, pin, c, k):
                raise RuntimeError("%s: cannot connect %s" % (self.m.get_name(), k))
        return c
    def out(self, src, prop, pin=""):
        if isinstance(src, tuple):
            src = src[0]
        if not mel.connect_material_property(src, pin, prop):
            raise RuntimeError("%s: cannot connect %s" % (self.m.get_name(), prop))
    def done(self):
        mel.layout_material_expressions(self.m)
        mel.recompile_material(self.m)
        assets.save_loaded_asset(self.m)
        unreal.log_warning("MATERIAL %s" % self.m.get_name())
        return self.m

F1, F2, F3, F4 = OT.CMOT_FLOAT1, OT.CMOT_FLOAT2, OT.CMOT_FLOAT3, OT.CMOT_FLOAT4
OPAQUE = dict(used_with_instanced_static_meshes=True, tangent_space_normal=False)

# World-space triplanar maps, moss and wetness, for every hard surface. In here places are
# in Godot's metres, y up, so that the numbers of the Godot shaders hold.
FN = """
struct Fn {
	float h(float2 p) { return frac(sin(dot(p, float2(127.1, 311.7))) * 43758.5453); }
	float3 weights(float3 n) { float3 w = pow(abs(n), 4.0); return w / (w.x + w.y + w.z); }
	float tri(Texture2D t, SamplerState s, float3 p, float3 w) { return t.Sample(s, p.zy).r * w.x + t.Sample(s, p.xz).r * w.y + t.Sample(s, p.xy).r * w.z; }
	float3 bend(Texture2D t, SamplerState s, float3 p, float3 w, float3 n, float k) {
		float3 x = float3((t.Sample(s, p.zy).xy * 2.0 - 1.0) * k + n.zy, n.x);
		float3 y = float3((t.Sample(s, p.xz).xy * 2.0 - 1.0) * k + n.xz, n.y);
		float3 z = float3((t.Sample(s, p.xy).xy * 2.0 - 1.0) * k + n.xy, n.z);
		return normalize(x.zyx * w.x + y.xzy * w.y + z.xyz * w.z);
	}
	void soak(inout float3 c, inout float r, float wet, float porous) {
		c = lerp(c, c * c * 0.9 + c * 0.28, wet * porous);
		r = lerp(r, lerp(0.22, 0.42, porous), wet);
	}
} fn;
"""

GROUND = FN + """
struct Slabs {
	float h(float2 p) { return frac(sin(dot(p, float2(127.1, 311.7))) * 43758.5453); }
	// Rings of slabs. Returns the height of the stone; which one it is and how far to the gap come out too.
	float top(float2 p, out float id, out float gap) {
		float r = length(p), a = atan2(p.y, p.x);
		float band = floor(r / 1.55), count = 6.0 + band * 6.0;
		float turn = a / 6.2831853 * count + band * 0.37;
		float across = frac(turn), arc = r * 6.2831853 / count, inward = frac(r / 1.55);
		gap = min(min(across, 1.0 - across) * arc, min(inward, 1.0 - inward) * 1.55);
		id = h(float2(floor(turn), band));
		return smoothstep(0.018, 0.085, gap) + id * 0.35;
	}
	// Rings spreading from raindrops, as a slope.
	float2 ripples(float2 p, float t) {
		float2 sum = 0;
		for (int i = 0; i < 2; i++) {
			float2 q = p * (2.3 + i * 1.4) + i * 17.3, cell = floor(q);
			float seed = h(cell), life = frac(t * (0.8 + seed * 0.5) + seed * 7.0);
			float2 d = frac(q) - 0.5 - (float2(h(cell + 2.0), h(cell + 5.0)) - 0.5) * 0.5;
			float dist = length(d);
			sum += d / max(dist, 0.01) * sin((dist - life * 0.55) * 46.0) * smoothstep(0.10, 0.0, abs(dist - life * 0.5)) * (1.0 - life);
		}
		return sum;
	}
} sl;
const float ring = 10.5;
float2 p = At.xy * 0.01;
float r = length(p), far = smoothstep(9.0, 34.0, distance(At, Cam) * 0.01);
// Three scales of variation, none a multiple of another.
float big = broad.Sample(broadSampler, p * 0.031).r;
float mid = rough.Sample(roughSampler, p * 0.113 + 0.31).r;
float fine = rough.Sample(roughSampler, p * 0.47).r;
float grit = cell.Sample(cellSampler, p * 0.83).r;
float3 soil = lerp(float3(0.125, 0.074, 0.043), float3(0.265, 0.172, 0.105), smoothstep(0.25, 0.75, mid * 0.6 + fine * 0.4));
soil = lerp(soil, float3(0.335, 0.250, 0.175), smoothstep(0.55, 0.85, grit) * 0.35);
float soil_rough = lerp(0.96, 0.82, grit);
float2 sn = rough_n.Sample(rough_nSampler, p * 0.47).xy * 2.0 - 1.0;
float2 gn = cell_n.Sample(cell_nSampler, p * 0.83).xy * 2.0 - 1.0;
float2 mn = rough_n.Sample(rough_nSampler, p * 1.9).xy * 2.0 - 1.0;
float2 slope = sn * 0.85 + gn * 0.55 + mn * 0.35;
float height = mid * 0.5 + fine * 0.3 + grit * 0.12;
// Worn paving
float id = 0.0, gap = 1.0, idx, gx, idz, gz, top = 1.0;
float2 bevel = 0.0;
[branch] if (r < ring) { // None of it further out: see bare.
	top = sl.top(p, id, gap);
	bevel = float2(sl.top(p + float2(0.022, 0), idx, gx) - top, sl.top(p + float2(0, 0.022), idz, gz) - top);
	bevel *= step(abs(idx - id) + abs(idz - id), 0.001) * 0.75;
}
float3 stone = lerp(float3(0.120, 0.150, 0.140), float3(0.255, 0.275, 0.235), id) * (0.60 + 0.46 * fine);
stone = lerp(stone, float3(0.30, 0.31, 0.26), smoothstep(0.62, 0.8, mid) * 0.45);
stone = lerp(stone, stone * 0.35, smoothstep(0.075, 0.015, gap));
float crack = smoothstep(0.055, 0.015, cell.SampleLevel(cellSampler, p * 0.21 + id * 3.0, 0).r) * step(0.45, id);
stone *= 1.0 - crack * 0.6;
float2 stone_slope = -bevel + sn * 0.28 + mn * 0.22 + gn * crack * 0.7;
float stone_height = 0.42 + id * 0.16 + fine * 0.12 - smoothstep(0.08, 0.01, gap) * 0.4;
// Stone shows where the dirt has been scuffed away; the heavier layer wins.
float cover = big * 1.1 + mid * 0.35 - 0.14;
float bare = smoothstep(0.02, 0.14, stone_height + 0.42 - cover - height * 0.35) * smoothstep(ring, ring * 0.82, r);
float3 c = lerp(soil, stone, bare);
float ro = lerp(soil_rough, 0.70 + fine * 0.18, bare);
slope = lerp(slope, stone_slope, bare);
height = lerp(height * 0.8 + 0.1, stone_height, bare);
// Moss and leaf mould outside the ring, creeping in along the joints.
float moss = smoothstep(ring * 0.86, ring * 1.10, r + (mid - 0.5) * 4.0);
moss = max(moss, smoothstep(0.10, 0.02, gap) * bare * smoothstep(0.42, 0.6, big) * 0.85);
c = lerp(c, lerp(float3(0.035, 0.085, 0.030), float3(0.105, 0.175, 0.050), fine), moss * 0.92);
ro = lerp(ro, 0.95, moss);
slope = lerp(slope, sn * 0.9 + mn * 0.8, moss * 0.8);
// Water finds the low ground and rises with the rain.
float level = lerp(0.15, 0.475, Wet), basin = height * 0.62 + smoothstep(0.30, 0.68, big) * 0.36;
float water = smoothstep(0.035, 0.0, basin - level) * (1.0 - moss * 0.75);
float shore = smoothstep(0.17, 0.0, basin - level), damp = saturate(max(shore, Wet * 0.85));
fn.soak(c, ro, damp * (1.0 - water), lerp(0.9, 0.55, bare));
c = lerp(c, float3(0.070, 0.045, 0.030), shore * (1.0 - bare) * (1.0 - water) * 0.6);
ro = lerp(ro, 0.30, shore * (1.0 - water) * 0.6);
slope *= lerp(1.0, 0.55, damp);
float2 wave = (rough_n.Sample(rough_nSampler, p * 0.35 + T * float2(0.012, 0.007)).xy * 2.0 - 1.0) * 0.045;
[branch] if (Rain * water > 0.002) { wave += sl.ripples(p, T) * 0.30 * Rain; }
c = lerp(c, c * 0.32 + float3(0.006, 0.014, 0.013), water);
ro = lerp(ro, 0.05, water);
slope = lerp(slope * (1.0 - far * 0.7), wave, water);
N = normalize(float3(-slope.x, -slope.y, 1.0));
Rough = ro; Spec = lerp(0.35, 0.5, damp);
Occ = lerp(1.0, smoothstep(-0.1, 0.10, gap) * 0.6 + 0.4, bare * (1.0 - water));
return c;
"""

BARK = FN + """
float3 p = At.xzy * 0.01, n = normalize(Nw.xzy);
float3 w = fn.weights(float3(n.x, n.y * 0.4, n.z)), q = p * float3(0.62, 0.12, 0.62), q2 = p * float3(0.42, 0.15, 0.42);
float furrow = fn.tri(rough, roughSampler, q, w), plate = fn.tri(cell, cellSampler, q2, w), fine = fn.tri(rough, roughSampler, p * 0.9, w);
float3 c = Tint.rgb * 0.85;
c *= lerp(0.30, 1.35, smoothstep(0.30, 0.68, furrow)) * lerp(0.55, 1.1, smoothstep(0.02, 0.22, plate));
c = lerp(c, float3(0.26, 0.27, 0.23), smoothstep(0.66, 0.8, fine) * 0.35);
float3 b = fn.bend(rough_n, rough_nSampler, q, w, n, 1.9);
b = fn.bend(cell_n, cell_nSampler, q2, w, b, 1.1);
float climb = smoothstep(3.6, 0.0, p.y + (fine - 0.5) * 3.0);
float moss = saturate(climb * 0.85 + smoothstep(0.3, 0.8, b.y) * 0.8) * smoothstep(0.35, 0.6, fn.tri(broad, broadSampler, p * 0.11, w) + 0.12);
c = lerp(c, lerp(float3(0.028, 0.070, 0.020), float3(0.095, 0.160, 0.040), fine), moss);
float r = lerp(0.93, 0.97, moss);
float run = Wet * smoothstep(0.25, 0.6, fn.tri(rough, roughSampler, p * float3(0.8, 0.03, 0.8), w));
fn.soak(c, r, max(run, Wet * 0.5), 0.85);
Rough = r; Occ = lerp(0.45, 1.0, smoothstep(0.25, 0.6, furrow)); N = b.xzy;
return c;
"""

ROCK = FN + """
float3 p = At.xzy * 0.01, n = normalize(Nw.xzy), w = fn.weights(n);
float big = fn.tri(broad, broadSampler, p * 0.06, w), fine = fn.tri(rough, roughSampler, p * 0.33, w), crack = fn.tri(cell, cellSampler, p * 0.24, w);
float3 c = Tint.rgb * (0.42 + 0.60 * fine);
c = lerp(c, c * float3(1.35, 1.25, 1.0), smoothstep(0.5, 0.75, big) * 0.5);
c *= lerp(0.45, 1.0, smoothstep(0.02, 0.14, crack));
float3 b = fn.bend(rough_n, rough_nSampler, p * 0.33, w, n, 1.1);
b = fn.bend(cell_n, cell_nSampler, p * 0.24, w, b, 0.8);
float ao = smoothstep(0.0, 0.2, crack) * 0.5 + 0.5;
if (Blocks > 0.0) {
	float row = floor(p.y / Blocks);
	float along = (abs(n.x) > abs(n.z) ? p.z : p.x) / (Blocks * 2.1) + fn.h(float2(row, 3.0));
	float gap = min(min(frac(along), 1.0 - frac(along)) * Blocks * 2.1, min(frac(p.y / Blocks), 1.0 - frac(p.y / Blocks)) * Blocks);
	float joint = smoothstep(0.09, 0.02, gap) * (1.0 - smoothstep(0.5, 0.9, abs(n.y)));
	c *= lerp(0.75 + 0.5 * fn.h(float2(floor(along), row)), 0.25, joint);
	ao *= 1.0 - joint * 0.5;
}
float moss = smoothstep(0.35, 0.85, b.y + (fine - 0.5) * 0.9 + (big - 0.5) * 0.7) * Moss;
c = lerp(c, lerp(float3(0.030, 0.075, 0.025), float3(0.10, 0.165, 0.045), fine), moss);
float r = lerp(0.80 + 0.15 * fine, 0.97, moss);
fn.soak(c, r, Wet * lerp(1.0, 0.55, moss), 0.7);
Rough = r; Occ = ao; N = b.xzy;
return c;
"""

# Every plant sways from its own foot. What stands between the lens and the fight is
# pressed down below the line of sight instead of being cut away.
SWAY = """
float pick = frac(sin(dot(floor(Root.xy * 0.07) + floor(Root.z * 0.03), float2(127.1, 311.7))) * 43758.5453);
float3 w = P * 0.01, root = Root * 0.01;
float gust = sin(T * 0.7 + root.x * 0.25 + root.y * 0.2) * 0.5 + 0.7;
float s = sin(T * 1.7 + w.x * 0.8 + w.y * 0.6 + pick * 6.0) + 0.45 * sin(T * 4.3 + w.x * 2.3 + pick * 9.0);
float3 o = float3(s, s * 0.6, 0.0) * Sway * Wind * gust * 0.045 * min(distance(P, Root), 220.0);
if (Clear > 0.5 && Fight.w > 50.0) {
	float2 ahead = normalize(Fight.xy - Lens.xy);
	float along = dot(P.xy - Lens.xy, ahead) / Fight.w;
	float sill = lerp(Lens.z * 0.45, 12.0, saturate(along * 1.15));
	o.z -= max(P.z - sill, 0.0) * smoothstep(0.86, 0.70, along);
}
return o;
"""
LEAF = """
float3 c = lerp(Tint.rgb, TintB.rgb, Pick * 0.7) * 0.85;
float height = Shade, rib = Uv.x;
c *= lerp(0.42, 1.12, height);
c = lerp(c, c * 1.5 + 0.01, smoothstep(0.10, 0.0, abs(rib)) * 0.5);
c *= 1.0 - (1.0 - smoothstep(0.02, 0.12, abs(frac(Uv.y * 9.0 + abs(rib) * 0.8) - 0.5))) * 0.16;
Rough = lerp(Shine, 0.52, Wet); Spec = lerp(0.10, 0.13, Wet); Occ = lerp(0.5, 1.0, height);
// Light through the blade.
Thru = TintB.rgb * Through * lerp(0.5, 1.0, height);
// A folded blade catches the light on one half and loses it on the other.
float3 right = normalize(cross(float3(0, 0, 1), At - Cam) + 0.0001);
N = normalize(lerp(Nw * Facing, float3(0, 0, 1), Flat) + float3(0, 0, 0.35) + right * rib * 0.35);
return lerp(c, c * 0.78, Wet);
"""

# Cards that carry themselves: the four numbers of each copy say where, the clock says when.
RAIN_AT = """
float3 box = float3(2200.0, 2200.0, 900.0);
float speed = lerp(1150.0, 1450.0, D.w);
float3 p = D.xyz * box + float3(Drift.xy, 0.0) - float3(0, 0, T * speed);
float3 mid = float3(lerp(Lens.xy, Fight.xy, 0.6), 450.0);
p = mid + (frac((p - mid) / box + 0.5) - 0.5) * box;
float3 way = normalize(float3(Drift.zw, -speed));
float3 side = normalize(cross(way, Lens.xyz - p));
float show = step(frac(D.x * 7.31 + D.y * 3.17), Rain * Share);
return p + (side * (Uv.x - 0.5) * 1.8 + way * (Uv.y - 0.5) * lerp(45.0, 80.0, D.z)) * show - P;
"""
SPLASH_AT = """
float t = T * lerp(2.6, 3.8, D.w) + D.z * 9.0, n = floor(t);
float2 r = frac(sin(float2(dot(D.xy + n * 0.137, float2(127.1, 311.7)), dot(D.yx + n * 0.173, float2(269.5, 183.3)))) * 43758.5453);
float3 p = float3(lerp(Lens.xy, Fight.xy, 0.8) + (r - 0.5) * 1600.0, 0.6);
float3 side = normalize(cross(float3(0, 0, 1), Lens.xyz - p));
float size = lerp(9.0, 16.0, D.x) * step(D.y, Rain * Share);
return p + side * (Uv.x - 0.5) * size + float3(0, 0, (1.0 - Uv.y) * size * 0.8) - P;
"""
SPLASH = """
float f = frac(T * lerp(2.6, 3.8, D.w) + D.z * 9.0), a = 0.0;
float2 q = float2(Uv.x * 2.0 - 1.0, (1.0 - Uv.y) * 1.6);
for (int i = 0; i < 5; i++) {
	float k = frac(D.x * 13.0 + i * 0.618), v = lerp(1.9, 3.1, frac(k * 7.3));
	float2 at = float2((i - 2) * 0.36 * f + (k - 0.5) * 0.15, v * f - 2.9 * f * f);
	a += smoothstep(0.11, 0.03, length(q - at));
}
a += smoothstep(0.08, 0.0, abs(q.y - 0.05)) * smoothstep(0.35, 0.0, abs(abs(q.x) - f * 0.8)) * 0.6;
return saturate(a) * (1.0 - f);
"""
FIREFLY_AT = """
float3 p = float3((D.x - 0.5) * 3000.0, (D.y - 0.5) * 3000.0, 30.0 + D.z * 420.0);
float t = T * 0.35 + D.w * 60.0;
p += float3(sin(t * 1.3 + D.x * 9.0) + 0.4 * sin(t * 3.1), sin(t * 1.1 + D.y * 7.0) + 0.4 * sin(t * 2.7 + 1.0), 0.5 * sin(t * 1.7 + D.z * 5.0)) * 90.0;
float3 to = normalize(Lens.xyz - p), side = normalize(cross(float3(0, 0, 1), to)), up = cross(to, side);
return p + (side * (Uv.x - 0.5) + up * (Uv.y - 0.5)) * 7.0 - P;
"""
BEAM_AT = """
float3 axis = normalize(SunWay.xyz);
float3 foot = float3(D.xy, 0.0) + axis * D.z * 0.46;
float3 side = normalize(cross(axis, Lens.xyz - foot));
return foot + side * (Uv.x - 0.5) * D.w + axis * (0.5 - Uv.y) * D.z - P;
"""
BEAM = """
float seed = frac(D.x * 0.037 + D.y * 0.053), x = Uv.x * 2.0 - 1.0;
float band = 0.62 + 0.38 * sin(x * 9.0 + seed * 40.0 + T * 0.10) * sin(x * 21.0 + seed * 90.0 - T * 0.07);
float edge = (1.0 - x * x) * (1.0 - x * x), ends = smoothstep(0.0, 0.25, Uv.y) * smoothstep(1.0, 0.45, Uv.y);
// Melts into whatever it touches, and is gone well before it could cover the fight.
float soft = smoothstep(0.0, 250.0, Depth - Mine), breathe = 0.7 + 0.3 * sin(T * 0.35 + seed * 30.0);
float reach = max(Fight.w, 500.0);
return Tint.rgb * Strength * band * edge * ends * soft * breathe * smoothstep(reach + 150.0, reach + 600.0, Mine);
"""
FLAME_AT = """
float3 to = normalize(float3(Lens.xy - Root.xy, 0.0)), side = cross(float3(0, 0, 1), to);
return Root + side * (Uv.x - 0.5) * 62.0 + float3(0, 0, (1.0 - Uv.y) * 92.0 - 16.0) - P;
"""
FLAME = """
float y = 1.0 - Uv.y, seed = frac(Root.x * 0.013 + Root.y * 0.029), x = Uv.x * 2.0 - 1.0;
float n = rough.Sample(roughSampler, float2(x * 0.16 + seed, Uv.y * 0.32 + T * 0.85)).r * 0.65 + rough.Sample(roughSampler, float2(x * 0.42 + seed * 3.0, Uv.y * 0.7 + T * 1.5)).r * 0.35;
x += (n - 0.5) * 1.5 * y + sin(T * 5.0 + seed * 20.0 + y * 3.0) * 0.12 * y * Wind;
float wide = 0.46 * smoothstep(-0.05, 0.20, y) * pow(saturate(1.0 - y), 0.75);
float body = smoothstep(0.0, 0.30, wide - abs(x) + (n - 0.5) * 0.35 * y);
float core = smoothstep(0.12, 0.42, wide - abs(x)) * (1.0 - y);
float halo = exp(-dot(float2(x, (y - 0.32) * 1.5), float2(x, (y - 0.32) * 1.5)) * 5.0) * 0.10 * (1.0 - smoothstep(0.7, 1.0, max(abs(x), abs(Uv.y * 2.0 - 1.0))));
return (float3(1.0, 0.23, 0.035) * body * 5.0 + float3(1.0, 0.62, 0.20) * core * 9.0 + float3(1.0, 0.35, 0.08) * halo) * (1.0 - Dark * 0.7);
"""
SKY = """
struct Deck {
	float at(Texture2D t, SamplerState s, float2 p) { return t.SampleLevel(s, p, 0).r * 0.55 + t.SampleLevel(s, p * 2.7 + 0.37, 0).r * 0.3 + t.SampleLevel(s, p * 6.1 + 0.11, 0).r * 0.15; }
} deck;
float3 d = normalize(At - Cam), s = normalize(SunWay.xyz);
float up = max(d.z, 0.0), mu = max(dot(d, s), 0.0);
// The way through the air is longer toward the horizon.
float3 c = lerp(Zenith.rgb, Horizon.rgb, 1.0 - exp(-0.33 / (up + 0.13)));
c *= lerp(0.85, 1.12, 0.75 * (1.0 + mu * mu) - 0.75);
c += SunTint.rgb * (1.0 - 0.5776) / pow(1.5776 - 1.52 * mu, 1.5) * 0.08 * Disc;
c += SunTint.rgb * smoothstep(0.99925, 0.99965, dot(d, s)) * 9.0 * Disc;
if (d.z > 0.02) {
	float2 p = d.xy / (d.z + 0.22) * 0.055 + T * float2(0.0011, 0.0006);
	float n = deck.at(rough, roughSampler, p), m = deck.at(rough, roughSampler, p + s.xy * 0.018);
	float body = smoothstep(1.0 - Cover - 0.13, 1.0 - Cover + 0.22, n + 0.18);
	float3 cloud = lerp(CloudDark.rgb, CloudLit.rgb, saturate(0.5 + (n - m) * 4.5)) + SunTint.rgb * pow(mu, 9.0) * 0.55 * Disc;
	// Lightning lights them from inside.
	float near_bolt = pow(max(dot(d, normalize(FlashFrom.xyz + float3(0, 0, 0.35))), 0.0), 5.0);
	cloud += float3(0.62, 0.72, 1.0) * Flash * (0.18 + near_bolt * 1.5) * (0.5 + n);
	c = lerp(c, cloud, body * smoothstep(0.02, 0.16, d.z));
}
c += float3(0.30, 0.38, 0.60) * Flash * 0.35;
return lerp(c, Haze.rgb * (1.0 + Flash * 0.6), smoothstep(0.16, 0.0, d.z) * 0.85) * Level;
"""
HAZE = """
float a = Depth > 100000.0 ? OnSky : pow(smoothstep(Begin, End, Depth), 0.8);
return lerp(Scene.rgb, Color.rgb, a * Amount);
"""
FALLS = """
float2 lp = float2(At.x - 1700.0, At.z - 570.0) * 0.01;
float2 p = float2(lp.x * 0.35, lp.y * 0.055 + T * 0.42);
float a = rough.Sample(roughSampler, p).r, b = rough.Sample(roughSampler, p * float2(2.3, 1.6) + float2(0.4, T * 0.25)).r;
float foam = smoothstep(0.42, 0.72, a * 0.6 + b * 0.5);
Mask = smoothstep(1.35, 1.0, abs(lp.x) + (b - 0.5) * 0.5);
Rough = lerp(0.15, 0.6, foam);
return lerp(float3(0.06, 0.13, 0.13), float3(0.62, 0.72, 0.70), foam);
"""

def solid(name, text, textures, **extra):
    g = Graph(fresh(name, **OPAQUE))
    e = {k: (v(g) if callable(v) else v) for k, v in extra.items()}
    f = g.code(text, dict(At=g.place(), Nw=g.node(E.MaterialExpressionVertexNormalWS), Wet=g.shared("Wetness"), **g.noise(*textures), **e), F3, (("N", F3), ("Rough", F1), ("Occ", F1)))
    g.out(f, P.MP_BASE_COLOR, "return"); g.out(f, P.MP_NORMAL, "N"); g.out(f, P.MP_ROUGHNESS, "Rough"); g.out(f, P.MP_AMBIENT_OCCLUSION, "Occ"); g.out(g.const(0.4), P.MP_SPECULAR)
    return g.done()

def ground():
    g = Graph(fresh("M_JungleGround", **OPAQUE))
    f = g.code(GROUND, dict(At=g.place(), Cam=g.node(E.MaterialExpressionCameraPositionWS), T=g.node(E.MaterialExpressionTime), Wet=g.shared("Wetness"), Rain=g.shared("Rain"),
        **g.noise("rough", "rough_n", "cell", "cell_n", "broad")), F3, (("N", F3), ("Rough", F1), ("Spec", F1), ("Occ", F1)))
    g.out(f, P.MP_BASE_COLOR, "return"); g.out(f, P.MP_NORMAL, "N"); g.out(f, P.MP_ROUGHNESS, "Rough"); g.out(f, P.MP_SPECULAR, "Spec"); g.out(f, P.MP_AMBIENT_OCCLUSION, "Occ")
    return g.done()

def leaf():
    g = Graph(fresh("M_JungleLeaf", shading_model=unreal.MaterialShadingModel.MSM_TWO_SIDED_FOLIAGE, two_sided=True, **OPAQUE))
    root, tint, tint_b = g.root(), g.vec("Tint", hexed("2c6b38")), g.vec("TintB", hexed("6d9a3c"))
    pick = g.across(g.code("return frac(sin(dot(floor(Root.xy * 0.07) + floor(Root.z * 0.03), float2(127.1, 311.7))) * 43758.5453);", {"Root": root}, F1))
    g.out(g.code(SWAY, dict(P=g.place(), Root=root, T=g.node(E.MaterialExpressionTime), Wind=g.shared("Wind"), Sway=g.num("Sway", 0.35), Clear=g.num("Clear", 0.0), Lens=g.shared("Lens"), Fight=g.shared("Fight")), F3), P.MP_WORLD_POSITION_OFFSET)
    f = g.code(LEAF, dict(Tint=tint, TintB=tint_b, Pick=pick, Shade=(g.node(E.MaterialExpressionVertexColor), "R"), Uv=g.node(E.MaterialExpressionTextureCoordinate), Shine=g.num("Shine", 0.66), Flat=g.num("Flat", 0.0), Through=g.num("Through", 0.55), Wet=g.shared("Wetness"),
        At=g.node(E.MaterialExpressionWorldPosition), Cam=g.node(E.MaterialExpressionCameraPositionWS), Nw=g.node(E.MaterialExpressionVertexNormalWS), Facing=g.node(E.MaterialExpressionTwoSidedSign)), F3,
        (("Rough", F1), ("Spec", F1), ("Occ", F1), ("Thru", F3), ("N", F3)))
    g.out(f, P.MP_BASE_COLOR, "return"); g.out(f, P.MP_ROUGHNESS, "Rough"); g.out(f, P.MP_SPECULAR, "Spec"); g.out(f, P.MP_AMBIENT_OCCLUSION, "Occ"); g.out(f, P.MP_SUBSURFACE_COLOR, "Thru"); g.out(f, P.MP_NORMAL, "N")
    g.out(g.code("return C * Glow;", dict(C=(f, "return"), Glow=g.num("Glow", 0.0)), F3), P.MP_EMISSIVE_COLOR)
    return g.done()

def card(name, where, color, blend, wants, more=(), alpha=None):
    """A see-through card that puts itself in place."""
    g = Graph(fresh(name, shading_model=unreal.MaterialShadingModel.MSM_UNLIT, blend_mode=blend, two_sided=True, used_with_instanced_static_meshes=True))
    things = {
        "P": g.place, "Root": g.root, "T": lambda: g.node(E.MaterialExpressionTime), "Uv": lambda: g.node(E.MaterialExpressionTextureCoordinate),
        "Depth": lambda: g.node(E.MaterialExpressionSceneDepth), "Mine": lambda: g.node(E.MaterialExpressionPixelDepth),
        "D": lambda: g.code("return float4(A, B, C, D);", dict(A=g.own(0), B=g.own(1), C=g.own(2), D=g.own(3)), F4), "Share": lambda: g.shared("RainShare"),
        "SunWay": lambda: g.vec("SunWay", -0.74, 0.30, 0.60, 0), "Tint": lambda: g.vec("Tint", 1, 0.85, 0.6, 1), "Strength": lambda: g.num("Strength", 0.0)}
    made = {}
    def pull(names):
        for n in names:
            if n not in made:
                made[n] = things[n]() if n in things else g.shared(n)
        return {n: made[n] for n in names}
    if where:
        g.out(g.code(where, pull(wants), F3), P.MP_WORLD_POSITION_OFFSET)
    # Pixels get their copy's numbers handed over from the corners.
    inputs = pull(more)
    for n in ("D", "Root"):
        if n in inputs:
            inputs[n] = g.across(inputs[n])
    if "rough" in color:
        inputs.update(g.noise("rough"))
    g.out(g.code(color, inputs, F3), P.MP_EMISSIVE_COLOR)
    if alpha:
        g.out(g.code(alpha, inputs, F1), P.MP_OPACITY)
    return g.done()

def simple_materials():
    add, mix = unreal.BlendMode.BLEND_ADDITIVE, unreal.BlendMode.BLEND_TRANSLUCENT
    # Rain takes its brightness from the sky, more or less: pale by day, blue-gray in a storm. Close to the lens it fades out.
    near = "smoothstep(250.0, 600.0, Mine)"
    card("M_JungleRain", RAIN_AT, "return lerp(float3(0.50, 0.58, 0.62), float3(0.30, 0.37, 0.46), saturate(Rain * 4.0 - 3.0)) * (1.0 + Flash * 1.5) * (1.0 - Dark * 0.75);", mix,
        ("P", "D", "Drift", "Lens", "Fight", "Rain", "Share", "T", "Uv"), ("Rain", "Flash", "Dark", "Uv", "Mine"),
        "return 0.6 * smoothstep(0.0, 0.35, Uv.y) * smoothstep(1.0, 0.75, Uv.y) * (1.0 - abs(Uv.x * 2.0 - 1.0)) * %s;" % near)
    card("M_JungleSplash", SPLASH_AT, "return float3(0.52, 0.60, 0.66) * (1.0 + Flash * 1.5) * (1.0 - Dark * 0.75);", mix,
        ("P", "D", "Lens", "Fight", "Rain", "Share", "T", "Uv"), ("Flash", "Dark", "D", "T", "Uv", "Mine"), SPLASH.replace("(1.0 - f);", "(1.0 - f) * 0.5 * %s;" % near))
    card("M_JungleFirefly", FIREFLY_AT, "float d = length(Uv - 0.5) * 2.0; return float3(1.0, 0.72, 0.16) * (exp(-d * d * 22.0) * 9.0 + exp(-d * d * 5.0) * 0.5) * smoothstep(1.0, 0.6, d) * smoothstep(-0.2, 0.7, sin(T * 1.9 + D.w * 40.0)) * smoothstep(-50.0, 250.0, Mine - Fight.w) * (1.0 - Dark * 0.75);", add,
        ("P", "D", "Lens", "T", "Uv"), ("D", "T", "Uv", "Mine", "Fight", "Dark"))
    card("M_JungleBeam", BEAM_AT, BEAM, add, ("P", "D", "Lens", "SunWay", "Uv"), ("D", "T", "Uv", "Depth", "Mine", "Tint", "Strength", "Fight"))
    card("M_JungleFlame", FLAME_AT, FLAME, add, ("P", "Root", "Lens", "Uv"), ("Root", "T", "Uv", "Wind", "Dark"))

    g = Graph(fresh("M_JungleBolt", shading_model=unreal.MaterialShadingModel.MSM_UNLIT, blend_mode=add, two_sided=True, used_with_instanced_static_meshes=True))
    g.out(g.code("float x = abs(Uv.x * 2.0 - 1.0); return lerp(float3(0.30, 0.42, 1.0) * 0.16 * (1.0 - x) * (1.0 - x), float3(1.6, 1.9, 2.8) * 6.0 * smoothstep(1.0, 0.4, x), Core) * Glow;",
        dict(Uv=g.node(E.MaterialExpressionTextureCoordinate), Core=g.own(0), Glow=g.num("Glow", 1.0)), F3), P.MP_EMISSIVE_COLOR)
    g.done()

    g = Graph(fresh("M_JungleSky", shading_model=unreal.MaterialShadingModel.MSM_UNLIT, two_sided=True, is_sky=True))
    g.out(g.code(SKY, dict(At=g.node(E.MaterialExpressionWorldPosition), Cam=g.node(E.MaterialExpressionCameraPositionWS), T=g.node(E.MaterialExpressionTime), Flash=g.shared("Flash"), FlashFrom=g.shared("FlashFrom"),
        SunWay=g.vec("SunWay", -0.74, 0.30, 0.60, 0), Zenith=g.vec("Zenith", hexed("24546a")), Horizon=g.vec("Horizon", hexed("8fb09a")), CloudLit=g.vec("CloudLit", hexed("f3e4c4")), CloudDark=g.vec("CloudDark", hexed("6d8a8c")),
        SunTint=g.vec("SunTint", hexed("ffd79a")), Haze=g.vec("Haze", hexed("5f9a8c")), Cover=g.num("Cover", 0.5), Disc=g.num("Disc", 0.85), Level=g.num("Level", 1.0), **g.noise("rough")), F3), P.MP_EMISSIVE_COLOR)
    g.done()

    g = Graph(fresh("M_JungleHaze", material_domain=unreal.MaterialDomain.MD_POST_PROCESS, blendable_location=unreal.BlendableLocation.BL_SCENE_COLOR_BEFORE_DOF))
    g.out(g.code(HAZE, dict(Scene=(g.node(E.MaterialExpressionSceneTexture, scene_texture_id=unreal.SceneTextureId.PPI_POST_PROCESS_INPUT0), "Color"), Depth=g.node(E.MaterialExpressionSceneDepth),
        Begin=g.num("Begin", 1100), End=g.num("End", 4600), Amount=g.num("Amount", 0.8), OnSky=g.num("OnSky", 0.06), Color=g.vec("Color", hexed("5f9a8c"))), F3), P.MP_EMISSIVE_COLOR)
    g.done()

    g = Graph(fresh("M_JungleFalls", blend_mode=unreal.BlendMode.BLEND_MASKED, two_sided=True))
    f = g.code(FALLS, dict(At=g.place(), T=g.node(E.MaterialExpressionTime), **g.noise("rough")), F3, (("Rough", F1), ("Mask", F1)))
    g.out(f, P.MP_BASE_COLOR, "return"); g.out(f, P.MP_ROUGHNESS, "Rough"); g.out(f, P.MP_OPACITY_MASK, "Mask")
    g.done()

    g = Graph(fresh("M_JunglePool", **OPAQUE))
    g.out(g.code("""float2 p = At.xy * 0.01;
float2 a = rough_n.Sample(rough_nSampler, p * 0.16 + T * float2(0.02, 0.045)).xy * 2.0 - 1.0, b = rough_n.Sample(rough_nSampler, p * 0.41 - T * float2(0.03, 0.02)).xy * 2.0 - 1.0;
return normalize(float3((a + b) * 0.16, 1.0));""", dict(At=g.place(), T=g.node(E.MaterialExpressionTime), **g.noise("rough_n")), F3), P.MP_NORMAL)
    g.out(g.node(E.MaterialExpressionConstant3Vector, constant=unreal.LinearColor(0.012, 0.050, 0.048, 1)), P.MP_BASE_COLOR)
    g.out(g.code("return 0.08 + Rain * 0.1;", dict(Rain=g.shared("Rain")), F1), P.MP_ROUGHNESS)
    g.done()

    g = Graph(fresh("M_JungleGlow", used_with_instanced_static_meshes=True))
    g.out(g.vec("Tint", hexed("2f7f86")), P.MP_BASE_COLOR); g.out(g.const(0.4), P.MP_ROUGHNESS)
    g.out(g.code("return Light.rgb * Light.a * (1.0 - Dark * 0.75);", dict(Light=g.vec("Light", hexed("4fe0d0", 1.5)), Dark=g.shared("Dark")), F3), P.MP_EMISSIVE_COLOR)
    g.done()

if not ONLY_LEVEL:
    ALL = ("rough", "rough_n", "cell", "cell_n", "broad")
    ground(); leaf(); simple_materials()
    solid("M_JungleBark", BARK, ALL, Tint=lambda g: g.vec("Tint", hexed("6f5642")))
    solid("M_JungleRock", ROCK, ALL, Tint=lambda g: g.vec("Tint", hexed("8c958a")), Blocks=lambda g: g.num("Blocks", 0.0), Moss=lambda g: g.num("Moss", 0.6))

def material(name):
    m = unreal.load_asset(SCENE + "/Materials/" + name)
    if m is None:
        raise RuntimeError("no material " + name)
    return m

def shade(name, parent, colors=None, **numbers):
    """The same material in other colours."""
    path = SCENE + "/Materials/" + name
    mi = unreal.load_asset(path) if assets.does_asset_exist(path) else tools.create_asset(name, SCENE + "/Materials", unreal.MaterialInstanceConstant, unreal.MaterialInstanceConstantFactoryNew())
    mel.set_material_instance_parent(mi, material(parent))
    for k, v in (colors or {}).items():
        mel.set_material_instance_vector_parameter_value(mi, k, v)
    for k, v in numbers.items():
        mel.set_material_instance_scalar_parameter_value(mi, k, v)
    mel.update_material_instance(mi)
    assets.save_loaded_asset(mi)
    return mi

def plant(name, a, b, sway, glow=0.0, through=0.55, clear=0.0, flat=0.0):
    return shade("MI_" + name, "M_JungleLeaf", dict(Tint=hexed(a), TintB=hexed(b)), Sway=sway, Glow=glow, Through=through, Clear=clear, Flat=flat)

def rock(name, tint, moss, blocks=0.0):
    return shade("MI_" + name, "M_JungleRock", dict(Tint=hexed(tint)), Moss=moss, Blocks=blocks)

BARK_MI = shade("MI_Bark", "M_JungleBark", dict(Tint=hexed("5c4838")))
WOOD = shade("MI_TorchWood", "M_JungleBark", dict(Tint=hexed("6b4a30")))
# Deeper greens than Godot's: humid and shut in, never cheerful.
CANOPY = plant("Canopy", "1f4d28", "55752c", 0.35)
CORE = plant("CanopyCore", "16361e", "224526", 0.0, through=0.1)  # The dark inside a crown, seen between its leaves.
HEDGE = plant("Hedge", "1d4a2e", "3b6b33", 0.3)
FUNGUS = material("M_JungleGlow")
COAL = shade("MI_Coal", "M_JungleGlow", dict(Tint=hexed("ff7a2a"), Light=hexed("ff5a12", 1.6)))

# ---------------------------------------------------------------- the level
LEVEL = BASE + "/Environments/L_Jungle"
levels = unreal.get_editor_subsystem(unreal.LevelEditorSubsystem)
actors = unreal.get_editor_subsystem(unreal.EditorActorSubsystem)
if assets.does_asset_exist(LEVEL):
    levels.load_level(LEVEL)
    for a in actors.get_all_level_actors():
        if not isinstance(a, unreal.WorldSettings) and type(a) is not unreal.Brush:
            actors.destroy_actor(a)
else:
    levels.new_level(LEVEL)

V, R, X = unreal.Vector, unreal.Rotator, unreal.Transform
ML = unreal.MathLibrary
dice = random.Random(77)
RADIUS = 1050.0
TEMPLE, FALLS_AT = (-950.0, -2700.0), (1700.0, -2500.0)
PI2 = math.tau

def turn(yaw):
    return R(roll=0, pitch=0, yaw=yaw)

def away(x, y, spot):
    return math.hypot(x - spot[0], y - spot[1])

def settle(a, label, folder, tags=()):
    a.set_actor_label(label); a.set_folder_path("Jungle/" + folder)
    if tags:
        a.tags = list(tags)
    return a

def bed(label, folder, kinds, at=V(0, 0, 0), rot=R(0, 0, 0), scale=V(1, 1, 1), tags=()):
    """One actor with up to three kinds of thing: (mesh, material, places, how far drawn, casts shadows, reflects light)."""
    a = settle(actors.spawn_actor_from_class(unreal.ArenaPlants, at, rot), label, folder, tags)
    a.set_actor_scale3d(scale)
    for i, (me, ma, places, far, shadows, bounces) in enumerate(kinds):
        a.plant(i, me, ma, places, far, shadows, bounces)
    return a

def block(shape, label, at, size, mat, yaw=0.0, folder="Ground"):
    a = settle(actors.spawn_actor_from_class(unreal.StaticMeshActor, at, turn(yaw)), label, folder)
    c = a.static_mesh_component
    c.set_static_mesh(SHAPE[shape]); c.set_material(0, mat)
    a.set_actor_scale3d(V(size.x / 100.0, size.y / 100.0, size.z / 100.0))
    return a

# The floor and the wall are exactly those of L_TestArena.
floor = block("Cube", "Floor", V(0, 0, -50), V(30000, 30000, 100), material("M_JungleGround"))
floor.static_mesh_component.set_editor_property("cast_shadow", False)
SIDES = 28
for i in range(SIDES):
    t, d = PI2 * i / SIDES, RADIUS + 100
    a = block("Cube", "Bound_%02d" % i, V(math.cos(t) * d, math.sin(t) * d, 600), V(200, PI2 * d / SIDES + 40, 1400), material("M_JungleGround"), math.degrees(t), folder="Bounds")
    a.set_actor_hidden_in_game(True)
    a.static_mesh_component.set_visibility(False)
    a.static_mesh_component.set_editor_property("cast_shadow", False)
    a.tags = ["Bound"]

# ---- trees
def lobes(name):
    """The seven balls a crown is made of: middle and radii, cm."""
    d = open(os.path.join(SRC, "scenery", "SM_%s.glb" % name), "rb").read()
    n = struct.unpack("<I", d[12:16])[0]
    j = json.loads(d[20:20 + n]); body = d[28 + n:]
    acc = j["accessors"][j["meshes"][0]["primitives"][0]["attributes"]["POSITION"]]
    view = j["bufferViews"][acc["bufferView"]]
    step, start = view.get("byteStride", 12), view.get("byteOffset", 0) + acc.get("byteOffset", 0)
    pts = [struct.unpack_from("<3f", body, start + i * step) for i in range(acc["count"])]
    size, out = len(pts) // 7, []
    for i in range(7):
        part = pts[i * size:(i + 1) * size]
        lo, hi = [min(p[k] for p in part) for k in range(3)], [max(p[k] for p in part) for k in range(3)]
        mid = [(lo[k] + hi[k]) * 50 for k in (0, 2, 1)]
        out.append((mid, (hi[1] - lo[1]) * 50 / 0.70))  # They are three quarters as tall as wide.
    return out

def leaf_seats(name, count, size=370.0):
    balls, out = lobes(name), []
    while len(out) < count:
        c, r = balls[dice.randrange(7)]
        d = [dice.gauss(0, 1) for _ in range(3)]
        n = math.sqrt(sum(v * v for v in d)); d = [v / n for v in d]
        at = [c[0] + d[0] * r * 0.95, c[1] + d[1] * r * 0.95, c[2] + d[2] * 0.75 * r * 0.95]
        if any((o, q) != (c, r) and math.sqrt((at[0] - o[0]) ** 2 + (at[1] - o[1]) ** 2 + ((at[2] - o[2]) * 1.33) ** 2) < q * 0.86 for o, q in balls):
            continue
        lean = ML.make_rot_from_z(V(d[0], d[1], d[2] - 0.35))
        s = dice.uniform(0.7, 1.3) * size * 0.0017
        out.append(X(V(*at), ML.compose_rotators(turn(dice.uniform(0, 360)), lean), V(s, s, s)))
    return out

TRUNKS = [M["Trunk_" + c] for c in "ABCD"]
CROWNS = [(M["Crown_A"], leaf_seats("Crown_A", 900)), (M["Crown_B"], leaf_seats("Crown_B", 900))]
on = ML.compose_transforms  # First, then.

for i in range(15):  # Near ones, each its own actor, so the camera can look through it.
    a = PI2 * i / 15 + dice.uniform(-0.1, 0.1)
    d = dice.uniform(RADIUS + 320, RADIUS + 600)
    s = dice.uniform(0.82, 1.18)
    crowns, leaves = {0: [], 1: []}, []
    for k in range(3):
        t = dice.uniform(0, 360); th = math.radians(t)
        c = X(V(math.cos(th) * 170, math.sin(th) * 170, 900 + k * 80), turn(t), V(1, 1, 1))
        which = i % 2
        crowns[which].append(c)
        leaves += [on(p, c) for p in CROWNS[which][1]]
    for v in range(5):  # Vines, leafed all the way down.
        th = dice.uniform(0, PI2)
        for k in range(int(dice.uniform(14, 28))):
            at = V(math.cos(th) * 220 + math.sin(k * 0.5 + v) * 6, math.sin(th) * 220 + math.cos(k * 0.4) * 6, 870 - k * 19)
            leaves.append(X(at, R(roll=145, pitch=0, yaw=math.degrees(k * 2.4)), V(0.26, 0.26, 0.26)))
    bed("Tree_%02d" % i, "Near trees", [(TRUNKS[i % 4], BARK_MI, [X()], 0, True, True), (CROWNS[i % 2][0], CORE, crowns[i % 2], 0, False, True), (M["LeafClump"], CANOPY, leaves, 0, False, False)],
        V(math.cos(a) * d, math.sin(a) * d, 0), turn(dice.uniform(0, 360)), V(s, s, dice.uniform(0.9, 1.12)), ["Scenery"])

trunk_at, crown_at, far_leaves = [[], [], [], []], [[], []], []
for i in range(34):  # Far ones.
    a = PI2 * i / 34 + dice.uniform(-0.08, 0.08)
    d = dice.uniform(RADIUS + 1100, RADIUS + 2500)
    x, y = math.cos(a) * d, math.sin(a) * d
    if away(x, y, TEMPLE) < 800 or away(x, y, FALLS_AT) < 500:
        continue
    s = dice.uniform(1.1, 1.65)
    base = X(V(x, y, 0), turn(dice.uniform(0, 360)), V(s, s, s * dice.uniform(0.95, 1.15)))
    trunk_at[i % 4].append(base)
    for j in range(2):
        t = dice.uniform(0, 360); th = math.radians(t)
        c = on(X(V(math.cos(th) * 160, math.sin(th) * 160, 900 + j * 80), turn(t), V(1, 1, 1)), base)
        crown_at[(i + j) % 2].append(c)
        big = X(V(0, 0, 0), R(0, 0, 0), V(1.5, 1.5, 1.5))
        far_leaves += [on(on(big, p), c) for p in CROWNS[(i + j) % 2][1][::5]]
for k in range(4):
    bed("FarTrunks_%d" % k, "Far trees", [(TRUNKS[k], BARK_MI, trunk_at[k], 0, True, True)])
bed("FarCrowns", "Far trees", [(CROWNS[0][0], CORE, crown_at[0], 0, False, True), (CROWNS[1][0], CORE, crown_at[1], 0, False, True), (M["LeafClump"], CANOPY, far_leaves, 0, False, False)])

# ---- a hedge of leafy mounds far back, so the forest never thins to bare horizon
mounds, leaves = [], []
for i in range(76):
    a = PI2 * i / 76 + dice.uniform(-0.05, 0.05)
    d = dice.uniform(RADIUS + 1000, RADIUS + 2200)
    x, y = math.cos(a) * d, math.sin(a) * d
    if away(x, y, TEMPLE) < 1100 or away(x, y, (1700, -2300)) < 650:
        continue
    s = dice.uniform(0.7, 1.25) * 0.865
    t = X(V(x, y, 0), turn(dice.uniform(0, 360)), V(s * 1.2, s * 1.2, s * 0.95))
    mounds.append(t)
    leaves += [on(on(X(V(0, 0, 0), R(0, 0, 0), V(1.4, 1.4, 1.4)), p), t) for p in CROWNS[i % 2][1][i % 5::5]]
back = []
for i in range(44):
    a = PI2 * i / 44 + dice.uniform(-0.04, 0.04)
    d = dice.uniform(RADIUS + 2600, RADIUS + 3100)
    s = dice.uniform(1.5, 2.3) * 0.865
    back.append(X(V(math.cos(a) * d, math.sin(a) * d, 0), turn(dice.uniform(0, 360)), V(s * 1.3, s * 1.3, s)))
    leaves += [on(on(X(V(0, 0, 0), R(0, 0, 0), V(1.5, 1.5, 1.5)), p), back[-1]) for p in CROWNS[1][1][i % 7::7]]
bed("Thicket", "Undergrowth", [(M["Crown_A"], HEDGE, mounds, 0, False, True), (M["Crown_B"], HEDGE, back, 0, False, True), (M["LeafClump"], HEDGE, leaves, 0, False, False)])

# ---- undergrowth
def seats(count, r0, r1, s0, s1, z=0.0, tilt=False):
    out = []
    for _ in range(count):
        a, d, s = dice.uniform(0, PI2), math.sqrt(dice.uniform(r0 * r0, r1 * r1)), dice.uniform(s0, s1)
        rot = turn(dice.uniform(0, 360))
        if tilt:  # Lying flat, near enough.
            rot = ML.compose_rotators(R(roll=83 + dice.uniform(-7, 7), pitch=0, yaw=0), rot)
        out.append(X(V(math.cos(a) * d, math.sin(a) * d, z), rot, V(s, s, s * (1.0 if tilt else dice.uniform(0.8, 1.25)))))
    return out

LOTS = (0.4, 0.3, 0.3, 0.35)  # Detail0 .. Detail3: the first three make the Godot arena's number.
def sow(label, me, ma, count, far, *where, **how):
    for lot, share in enumerate(LOTS):
        bed("%s_%d" % (label, lot), "Undergrowth", [(M[me], ma, seats(int(count * share), *where, **how), far, False, False)], tags=["Detail%d" % lot])

sow("Grass", "GrassTuft", plant("Grass", "3d6b28", "71893a", 1.7, clear=1), 4200, 3000, RADIUS * 0.93, RADIUS + 650, 0.7, 1.6)
sow("DryGrass", "GrassTuft", plant("DryGrass", "6d8038", "a59a55", 1.7), 260, 2400, 400, RADIUS * 0.95, 0.35, 0.75)
sow("Ferns", "Fern", plant("Fern", "1f5a2b", "467a33", 0.8, clear=1), 430, 4000, RADIUS + 110, RADIUS + 900, 0.85, 1.7)
sow("Broad", "BroadLeaf", plant("Broad", "1a4a2f", "386b34", 0.6, clear=1), 190, 0, RADIUS + 300, RADIUS + 1400, 0.8, 1.6)
for n, a, b in (("Red", "8f1a22", "c2402e"), ("Amber", "9c5a1a", "c98a34"), ("Violet", "4f2468", "8a4aa6")):
    bed("Flowers" + n, "Undergrowth", [(M["LeafClump"], plant("Flower" + n, a, b, 0.8, 0.05, clear=1), seats(26, RADIUS + 50, RADIUS + 450, 0.2, 0.34), 3000, False, False)])
sow("Litter", "Litter", plant("Litter", "7a4a22", "a8863a", 0.0, through=0.1, flat=1), 520, 1800, 200, RADIUS + 400, 0.07, 0.15, 1.2, tilt=True)
sow("Pebbles", "Boulder_C", rock("Pebble", "8a8674", 0.1), 420, 1600, 100, RADIUS + 300, 0.018, 0.06)
spots = []
for i in range(22):  # Glowing fungus at the feet of the big trees: small, dim, blooming a little.
    a, d = dice.uniform(0, PI2), dice.uniform(RADIUS + 160, RADIUS + 500)
    for k in range(dice.randint(3, 7)):
        s = dice.uniform(0.6, 1.6)
        spots.append(X(V(math.cos(a) * d + dice.gauss(0, 22), math.sin(a) * d + dice.gauss(0, 22), 0), turn(dice.uniform(0, 360)), V(s, s, s)))
bed("Fungus", "Undergrowth", [(M["Mushroom"], FUNGUS, spots, 3400, False, False)])

# ---- the ring: stones, and eight torches
STONE = rock("RingStone", "8c958a", 0.75)
for i in range(22):
    a, r = PI2 * i / 22 + dice.uniform(-0.05, 0.05), dice.uniform(35, 85)
    d = RADIUS + 90 + r * 0.4
    bed("Stone_%02d" % i, "Ring", [(M["Boulder_" + "ABC"[i % 3]], STONE, [X()], 0, True, True)], V(math.cos(a) * d, math.sin(a) * d, r * 0.25), turn(dice.uniform(0, 360)), V(1.25 * r, 0.95 * r, 1.15 * r) * 0.01, ["Scenery"])
for i in range(8):
    a, d = PI2 * (i + 0.5) / 8, RADIUS + 55
    at = V(math.cos(a) * d, math.sin(a) * d, 0)
    bed("Torch_%d" % i, "Ring", [(SHAPE["Cylinder"], WOOD, [X(V(0, 0, 115), R(0, 0, 0), V(0.17, 0.17, 2.3))], 0, True, True), (SHAPE["Cylinder"], COAL, [X(V(0, 0, 228), R(0, 0, 0), V(0.2, 0.2, 0.06))], 0, False, False), (SHAPE["Plane"], material("M_JungleFlame"), [X(V(0, 0, 236), R(0, 0, 0), V(0.6, 0.6, 0.6))], 0, False, False)], at, tags=["Scenery"])
    # The light stays on when the post is hidden, so it is an actor of its own.
    l = settle(actors.spawn_actor_from_class(unreal.PointLight, V(at.x, at.y, 262)), "TorchLight_%d" % i, "Ring", ["Torch"])
    c = l.point_light_component
    c.set_mobility(unreal.ComponentMobility.MOVABLE)
    for k, v in dict(intensity_units=unreal.LightUnits.CANDELAS, intensity=12.0, attenuation_radius=900.0, light_color=unreal.Color(r=255, g=166, b=92), cast_shadows=False, source_radius=9.0, volumetric_scattering_intensity=2.0, max_draw_distance=4500.0, max_distance_fade_range=800.0).items():
        c.set_editor_property(k, v)

# ---- the skull temple
tx, ty = TEMPLE
BLOCKS, DARK, BONE = rock("Temple", "8b9488", 0.85, 0.63), rock("TempleDark", "4a544d", 0.4), rock("Bone", "ded9bd", 0.45)
def box(x, y, z, sx, sy, sz):
    return X(V(x, y, z), R(0, 0, 0), V(sx * 0.01, sy * 0.01, sz * 0.01))
TIERS = 3  # Godot has five, which put the skull behind the canopy where nobody ever saw it.
steps = [box(0, 0, 95 + i * 190, 1400 - i * 240, 1400 - i * 240, 190) for i in range(TIERS)] + [box(0, 1060 - i * 40, 17 + i * 34, 360, 90, 34) for i in range(10)]
trims = [box(0, 0, 180 + i * 190, 1430 - i * 240, 1430 - i * 240, 22) for i in range(TIERS)] + [box(0, 680, 170, 260, 100, 340)]
bed("Temple", "Temple", [(SHAPE["Cube"], BLOCKS, steps, 0, True, True), (SHAPE["Cube"], DARK, trims, 0, True, True)], V(tx, ty, 0))
# The skull that has watched every one of these fights.
hz = TIERS * 190 + 262
bed("Skull", "Temple", [(M["Skull"], BONE, [X(V(0, 60, hz), R(0, 0, 0), V(1.9, 1.9, 1.9))], 0, True, True),
    (SHAPE["Sphere"], shade("MI_Eyes", "M_JungleGlow", dict(Tint=hexed("ff7a2a"), Light=hexed("ff4a0c", 9.0))), [box(s * 72, 60 + 98, hz + 8, 32, 28, 24) for s in (-1, 1)], 0, False, False)], V(tx, ty, 0))

# ---- waterfall and pool
fx, fy = FALLS_AT
cliff = []
for i in range(7):
    r = dice.uniform(2.6, 4.0)
    cliff.append(X(V(dice.uniform(-400, 400), dice.uniform(-300, -100), i * 160), turn(dice.uniform(0, 360)), V(r, r, r)))
bed("Cliff", "Waterfall", [(M["Boulder_A"], rock("Cliff", "6f7d74", 0.8), cliff, 0, False, True)], V(fx, fy, 0))
sheet = settle(actors.spawn_actor_from_class(unreal.StaticMeshActor, V(fx, fy + 200, 570), R(roll=90, pitch=0, yaw=0)), "Falls", "Waterfall")
sheet.static_mesh_component.set_static_mesh(SHAPE["Plane"]); sheet.static_mesh_component.set_material(0, material("M_JungleFalls"))
sheet.set_actor_scale3d(V(2.8, 11.5, 1)); sheet.static_mesh_component.set_editor_property("cast_shadow", False)
pool = block("Cylinder", "Pool", V(fx, fy + 400, 5), V(840, 840, 5), material("M_JunglePool"), folder="Waterfall")
for a in (sheet, pool):
    a.static_mesh_component.set_collision_enabled(unreal.CollisionEnabled.NO_COLLISION)

# ---- the weather, which owns the sun, the sky, the air and the lens
w = settle(actors.spawn_actor_from_class(unreal.ArenaWeather, V(0, 0, 0)), "Weather", "Weather")
for k, v in dict(card_mesh=SHAPE["Plane"], sky_material=material("M_JungleSky"), haze_material=material("M_JungleHaze"), rain_material=material("M_JungleRain"), splash_material=material("M_JungleSplash"),
                 beam_material=material("M_JungleBeam"), firefly_material=material("M_JungleFirefly"), bolt_material=material("M_JungleBolt"), shared=MPC_WEATHER, arena=MPC_JUNGLE).items():
    w.set_editor_property(k, v)
dome = [c for c in w.get_components_by_class(unreal.StaticMeshComponent) if c.get_name() == "Dome"][0]
dome.set_static_mesh(SHAPE["Sphere"]); dome.set_material(0, material("M_JungleSky"))
levels.save_current_level()
unreal.log_warning("JUNGLE done, %d actors" % len(actors.get_all_level_actors()))
