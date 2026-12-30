"""Imports fur and skeletons and builds every material that shows damage:
blood, bruises, torn flesh, fur, the bones in an X-ray moment, drops, stains, dust.
Safe to run again. Colours and thresholds are the Godot shaders' own.
Run: bash Tools/ue.sh -run=pythonscript -script=C:/.../Tools/build_looks.py -AllowCommandletRendering"""
import unreal, os

BASE = "/Game/AnimalDeathmatch"
ROOT = unreal.Paths.convert_relative_path_to_full(unreal.Paths.project_dir())
assets = unreal.EditorAssetLibrary
mel = unreal.MaterialEditingLibrary
tools = unreal.AssetToolsHelpers.get_asset_tools()
E = unreal
P = unreal.MaterialProperty
ST = unreal.MaterialSamplerType
OT = unreal.CustomMaterialOutputType

# ---------------------------------------------------------------- meshes
ANIMALS = ["Bear", "Gorilla", "Tiger", "Crocodile", "Kangaroo", "Direwolf", "Lion", "Hippo", "Titanis", "Eagle"]
FEATHERED = ("Eagle",)  # Wings and tail of real feathers (make_feathers.py), folded by their material.
BALD = ("Crocodile", "Hippo")

# Fur is rooted on the skin and looks up its paint there: a new skin needs its new fur with it.
FRESH = ["SK_%s_%s" % (n, k) for n in os.environ.get("REFRESH", "").split(",") if n for k in ("Fur", "FurFar", "Feathers")]

def bring(name, dest):
    path = "%s/%s/%s/SkeletalMeshes/%s" % (BASE, dest, name, name)
    if not assets.does_asset_exist(path) or name in FRESH or "-reimport" in unreal.SystemLibrary.get_command_line():
        t = unreal.AssetImportTask()
        t.filename = os.path.join(ROOT, "SourceAssets", dest.split("/")[-1].lower(), name + ".glb")
        t.destination_path = BASE + "/" + dest
        t.automated = True; t.replace_existing = True; t.save = True
        tools.import_asset_tasks([t])
        unreal.log_warning("IMPORTED %s -> %s" % (name, list(t.get_editor_property("imported_object_paths"))))
    mesh = unreal.load_asset(path)
    if mesh is None:
        raise RuntimeError("no mesh at " + path)
    return mesh

FUR = {n: bring("SK_%s_Fur" % n, "Characters/" + n) for n in ANIMALS if n not in BALD}
FAR = {n: bring("SK_%s_FurFar" % n, "Characters/" + n) for n in FUR}  # Fewer hairs, for when each is thinner than a pixel.
QUILLS = {n: bring("SK_%s_Feathers" % n, "Characters/" + n) for n in ANIMALS if n in FEATHERED}
BONES = {n: bring("SK_%s_Bones" % n, "Characters/" + n) for n in ANIMALS}
sub = unreal.get_editor_subsystem(unreal.SkeletalMeshEditorSubsystem)
for mesh in list(FUR.values()) + list(FAR.values()) + list(QUILLS.values()):
    b = sub.get_lod_build_settings(mesh, 0)
    if not b.get_editor_property("recompute_normals"):
        continue
    for k, v in dict(recompute_normals=False, recompute_tangents=False, remove_degenerates=False, use_full_precision_u_vs=True, use_high_precision_tangent_basis=True).items():
        b.set_editor_property(k, v)
    sub.set_lod_build_settings(mesh, 0, b)

# ---------------------------------------------------------------- helpers
def fresh(name, **props):
    path = BASE + "/Materials/" + name
    if assets.does_asset_exist(path):
        m = unreal.load_asset(path)
        mel.delete_all_material_expressions(m)
    else:
        m = tools.create_asset(name, BASE + "/Materials", unreal.Material, unreal.MaterialFactoryNew())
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
    def tex(self, name, asset, kind):
        return self.node(E.MaterialExpressionTextureSampleParameter2D, parameter_name=name, texture=unreal.load_asset(asset), sampler_type=kind)
    def vec(self, name, *v):
        return self.node(E.MaterialExpressionVectorParameter, parameter_name=name, default_value=unreal.LinearColor(*(v or (0, 0, 0, 0))))
    def num(self, name, v=0.0):
        return self.node(E.MaterialExpressionScalarParameter, parameter_name=name, default_value=v)
    def const(self, v):
        return self.node(E.MaterialExpressionConstant, r=v)
    def across(self, src, out=""):
        """Works something out per corner and hands it to the pixels."""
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
        if not mel.connect_material_property(src, pin, prop):
            raise RuntimeError("%s: cannot connect %s" % (self.m.get_name(), prop))
    def done(self):
        mel.layout_material_expressions(self.m)
        mel.recompile_material(self.m)
        assets.save_loaded_asset(self.m)
        unreal.log_warning("MATERIAL %s" % self.m.get_name())
        return self.m

# One collection both animals' materials read: where the X-ray is open.
MPC = BASE + "/Materials/MPC_Fight"
if not assets.does_asset_exist(MPC):
    c = tools.create_asset("MPC_Fight", BASE + "/Materials", unreal.MaterialParameterCollection, unreal.MaterialParameterCollectionFactoryNew())
    v = unreal.CollectionVectorParameter()
    v.set_editor_property("parameter_name", "XrayAt")
    v.set_editor_property("default_value", unreal.LinearColor(0, 0, 0, 0))
    c.set_editor_property("vector_parameters", [v])
    assets.save_loaded_asset(c)
MPC = unreal.load_asset(MPC)
SKY = unreal.load_asset(BASE + "/Materials/MPC_Weather")  # Made by build_jungle.py.

def wetness(g):
    return g.node(E.MaterialExpressionCollectionParameter, collection=SKY, parameter_name="Wetness") if SKY else g.const(0.0)

# ---------------------------------------------------------------- shared shader text
FN = """
struct Fn {
	float h(float3 p) { return frac(sin(dot(p, float3(127.1, 311.7, 74.7))) * 43758.5453); }
	float3 h3(float3 p) { return frac(sin(float3(dot(p, float3(127.1, 311.7, 74.7)), dot(p, float3(269.5, 183.3, 246.1)), dot(p, float3(113.5, 271.9, 124.6)))) * 43758.5453); }
	float n(float3 p) {
		float3 i = floor(p), f = frac(p); f = f * f * (3.0 - 2.0 * f);
		return lerp(lerp(lerp(h(i), h(i + float3(1,0,0)), f.x), lerp(h(i + float3(0,1,0)), h(i + float3(1,1,0)), f.x), f.y),
			lerp(lerp(h(i + float3(0,0,1)), h(i + float3(1,0,1)), f.x), lerp(h(i + float3(0,1,1)), h(i + float3(1,1,1)), f.x), f.y), f.z);
	}
	float shards(float3 p) {
		float3 i = floor(p), f = frac(p); float a = 8.0, b = 8.0;
		for (int z = -1; z <= 1; z++) for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
			float3 o = float3(x, y, z);
			float d = length(f - o - 0.5 - (h3(i + o) - 0.5) * 0.85);
			if (d < a) { b = a; a = d; } else if (d < b) { b = d; }
		}
		return b - a;
	}
	float ragged(float3 w) { w *= 0.01; return (sin(w.x * 31.0 + w.y * 17.0) * sin(w.y * 41.0 - w.z * 23.0) + sin(w.z * 67.0 + w.x * 53.0) * 0.5) * 2.4; }
	// 1 where the flesh is there, 0 where the X-ray has opened it.
	float whole(float3 w, float3 cam, float4 at, float role) {
		if (at.w <= 0.1 || role < 0.5) { return 1.0; }
		float edge = ragged(w);
		if (role < 1.5 && distance(w, at.xyz) + edge < at.w) { return 0.0; }
		float3 to = at.xyz - cam; float len = max(length(to), 1.0); to /= len;
		float along = dot(w - cam, to); float off = length(w - cam - to * along);
		if (role > 2.5) { return distance(w, at.xyz) + edge < at.w * 0.72 || (along < len && off + edge < at.w * lerp(0.6, 1.1, saturate(along / len))) ? 0.0 : 1.0; }
		float slack = role < 1.5 ? at.w * 0.5 : at.w * 0.95;
		return along < len - slack && off + edge < at.w * lerp(0.55, 1.05, saturate(along / len)) ? 0.0 : 1.0;
	}
} fn;
"""
SOAK = """
float3 q = (P.xyz - Lo.xyz) / max(Lo.w, 0.01);
float2 wh = Dim.xy; float cols = Dim.w; float2 sheet = wh * float2(cols, ceil(Dim.z / cols));
float s = clamp(q.x - 0.5, 0.0, Dim.z - 1.001); float s0 = floor(s), s1 = s0 + 1.0;
float2 uv = clamp(q.yz, 0.5, wh - 0.5);
float r0 = floor((s0 + 0.5) / cols), r1 = floor((s1 + 0.5) / cols);
float4 a = Tex.SampleLevel(TexSampler, (uv + float2(s0 - r0 * cols, r0) * wh) / sheet, 0);
float4 b = Tex.SampleLevel(TexSampler, (uv + float2(s1 - r1 * cols, r1) * wh) / sheet, 0);
return lerp(a, b, s - s0);
"""
DEFORM = """
float3 o = 0;
if (RecoilAt.w > 0.01 && RecoilPush.w < 1.4) {
	float d = distance(P.xyz, RecoilAt.xyz) * 0.01, t = RecoilPush.w;
	float dent = exp(-d * d * 22.0) * exp(-t * 11.0);
	float ring = sin(clamp(t * 34.0 - d * 17.0, 0.0, 12.57)) * exp(-d * 3.2 - t * 7.5) * 0.42;
	o += RecoilPush.xyz * RecoilAt.w * (dent + ring);
}
float4 at[4] = { BreakAt0, BreakAt1, BreakAt2, BreakAt3 };
float4 ax[4] = { BreakAxis0, BreakAxis1, BreakAxis2, BreakAxis3 };
float4 push[4] = { BreakPush0, BreakPush1, BreakPush2, BreakPush3 };
float4 out_by[4] = { BreakFar0, BreakFar1, BreakFar2, BreakFar3 };
for (int i = 0; i < 4; i++) {
	if (dot(ax[i].xyz, ax[i].xyz) < 0.5) { continue; }
	float3 r = P.xyz - at[i].xyz; float t = dot(r, ax[i].xyz);
	float away = length(r - ax[i].xyz * t);
	o += push[i].xyz * out_by[i].x * max(0.0, 1.0 - abs(t) / max(at[i].w, 1.0)) * smoothstep(34.0, 20.0, away);
}
o += N * (Gore.a * 5.0 - smoothstep(0.34, 0.80, Gore.b) * 3.4);
"""
FLESH = FN + """
float3 c = lerp(Base, dot(Base, float3(0.3, 0.5, 0.2)) * float3(0.85, 0.88, 0.95), Pale * (1.0 - Enamel));
float g1 = fn.n(P * 0.27), g2 = fn.n(P * 0.83 + 7.0);
Rough = RoughIn; Spec = 0.35;
c = lerp(c, c * float3(0.52, 0.22, 0.28), saturate(Gore.g) * 0.85);
if (Gore.r > 0.02) {
	float k = Gore.r + (Relief - 0.5) * 0.55 + (g1 - 0.5) * 0.60 + (g2 - 0.5) * 0.35;
	float cover = smoothstep(0.30, 0.44, k), wet = smoothstep(0.46, 0.85, k);
	c = lerp(c, lerp(float3(0.090, 0.0022, 0.0035), float3(1.0, 0.46, 0.03), Clean) * lerp(0.30, 1.0, wet) * (0.72 + 0.5 * Relief), cover * lerp(0.94, 0.55, Enamel));
	Rough = lerp(Rough, lerp(0.55, 0.22, wet), cover); Spec = lerp(Spec, 0.5, cover);
}
// Torn open: wet muscle in strands, pale sheath between, and at the worst dull ivory.
if (Gore.b > 0.12 && Enamel < 0.5) {
	float ragged = Gore.b + (g1 - 0.5) * 0.30 + (g2 - 0.5) * 0.22;
	float open = smoothstep(0.40, 0.52, ragged), lip = smoothstep(0.27, 0.40, ragged) * (1.0 - open);
	float strand = fn.n(float3(P.x * 1.1, P.y * 0.16, P.z * 1.1)) * 0.65 + fn.n(float3(P.x * 2.6, P.y * 0.3, P.z * 2.6)) * 0.35;
	float3 meat = lerp(float3(0.075, 0.005, 0.006), float3(0.36, 0.040, 0.030), smoothstep(0.25, 0.75, strand));
	meat = lerp(meat, float3(0.50, 0.28, 0.21), smoothstep(0.68, 0.84, strand) * 0.8);
	meat = lerp(meat, float3(0.62, 0.55, 0.42), smoothstep(0.78, 0.98, ragged) * smoothstep(0.45, 0.65, fn.n(P * 0.35 + 3.0)) * 0.9);
	c = lerp(c, float3(0.030, 0.004, 0.004), lip * 0.9);
	c = lerp(c, meat, open);
	Rough = lerp(Rough, 0.26, max(open, lip * 0.7)); Spec = lerp(Spec, 0.5, open);
}
// Rain darkens the hide and makes it shine.
float soaked = Wet * smoothstep(0.3, 0.9, Wet) * (1.0 - Enamel);
c = lerp(c, c * (0.62 + 0.25 * c), soaked * 0.75); Rough = lerp(Rough, min(Rough, 0.36), soaked); Spec = lerp(Spec, 0.5, soaked);
Mask = fn.whole(World, Cam, Xray, Role);
return c;
"""

def body(g):
    """The inputs every fleshy material shares, for corners and for pixels."""
    pre = g.node(E.MaterialExpressionPreSkinnedPosition)
    soak = g.node(E.MaterialExpressionTextureObjectParameter, parameter_name="Soak", texture=unreal.load_asset("/Engine/EngineResources/Black"), sampler_type=ST.SAMPLERTYPE_LINEAR_COLOR)
    lo, dim = g.vec("SoakLo", -200, -200, -200, 10), g.vec("SoakDim", 1, 1, 1, 1)
    at = g.across(pre)
    v = g.code(SOAK, {"Tex": soak, "P": pre, "Lo": (lo, "RGBA"), "Dim": (dim, "RGBA")}, OT.CMOT_FLOAT4)
    p = g.code(SOAK, {"Tex": soak, "P": at, "Lo": (lo, "RGBA"), "Dim": (dim, "RGBA")}, OT.CMOT_FLOAT4)
    shape = {"P": pre, "Sway": (g.vec("Sway"), "RGBA"), "ClawL": (g.vec("ClawL"), "RGBA"), "ClawR": (g.vec("ClawR"), "RGBA"), "N": g.node(E.MaterialExpressionVertexNormalWS), "Gore": v, "RecoilAt": (g.vec("RecoilAt"), "RGBA"), "RecoilPush": (g.vec("RecoilPush", 0, 0, 0, 10), "RGBA")}
    for i in range(4):
        for k in ("BreakAt", "BreakAxis", "BreakPush", "BreakFar"):
            shape["%s%d" % (k, i)] = (g.vec("%s%d" % (k, i)), "RGBA")
    look = {"World": g.node(E.MaterialExpressionWorldPosition), "Cam": g.node(E.MaterialExpressionCameraPositionWS),
            "Xray": g.node(E.MaterialExpressionCollectionParameter, collection=MPC, parameter_name="XrayAt"), "Role": g.num("XrayRole")}
    return at, p, shape, look

def masked(name, **more):
    return fresh(name, used_with_skeletal_mesh=True, blend_mode=unreal.BlendMode.BLEND_MASKED, **more)

# ---------------------------------------------------------------- skin, claws, eyes
def skin():
    m = masked("M_AnimalSkin", shading_model=unreal.MaterialShadingModel.MSM_SUBSURFACE)
    g = Graph(m)
    T = BASE + "/Textures/Bear/T_Bear_"
    bc, nm, orm, masks = g.tex("BaseColor", T + "BC", ST.SAMPLERTYPE_COLOR), g.tex("Normal", T + "N", ST.SAMPLERTYPE_NORMAL), g.tex("ORM", T + "ORM", ST.SAMPLERTYPE_MASKS), g.tex("Masks", T + "Masks", ST.SAMPLERTYPE_MASKS)
    at, gore, shape, look = body(g)
    f = g.code(FLESH, dict(Base=(bc, "RGB"), RoughIn=(orm, "G"), Relief=(masks, "R"), P=at, Gore=gore, Pale=g.num("Pale"), Clean=g.num("Clean"), Wet=wetness(g), Enamel=g.const(0.0), **look), OT.CMOT_FLOAT3,
               (("Rough", OT.CMOT_FLOAT1), ("Spec", OT.CMOT_FLOAT1), ("Mask", OT.CMOT_FLOAT1)))
    g.out(f, P.MP_BASE_COLOR, "return"); g.out(f, P.MP_ROUGHNESS, "Rough"); g.out(f, P.MP_SPECULAR, "Spec"); g.out(f, P.MP_OPACITY_MASK, "Mask")
    g.out(nm, P.MP_NORMAL, "RGB"); g.out(orm, P.MP_AMBIENT_OCCLUSION, "R")
    # The skin's own colour, a little redder: light through a lip, not lipstick.
    glow = g.code("return C * Warm.rgb * Bare;", {"C": (f, "return"), "Warm": g.vec("FleshGlow", 0.55, 0.22, 0.16, 1), "Bare": (masks, "B")}, OT.CMOT_FLOAT3)
    g.out(glow, P.MP_SUBSURFACE_COLOR)
    g.out(g.const(0.92), P.MP_OPACITY)
    # Where the hair is long the skin under it swings too: a mane moves as one thing.
    long = g.node(E.MaterialExpressionTextureObjectParameter, parameter_name="Masks", texture=unreal.load_asset(T + "Masks"), sampler_type=ST.SAMPLERTYPE_MASKS)
    uv = g.node(E.MaterialExpressionTextureCoordinate)
    g.out(g.code(DEFORM + "o += Sway.xyz * smoothstep(0.5, 0.88, Long.SampleLevel(LongSampler, UV, 0).g) * 0.35; return o;", dict(shape, Long=long, UV=uv), OT.CMOT_FLOAT3), P.MP_WORLD_POSITION_OFFSET)
    return g.done()

def hard(name, color, rough, enamel):
    m = masked(name)
    g = Graph(m)
    at, gore, shape, look = body(g)
    base = g.code("return C.rgb * (P.z < 42.0 ? Nail : 1.0);", {"C": (g.vec("Color", *color, 1), "RGBA"), "P": at, "Nail": g.num("Nail", 1.0)}, OT.CMOT_FLOAT3) # Teeth are ivory; what is on the feet need not be.
    f = g.code(FLESH, dict(Base=base, RoughIn=g.const(rough), Relief=g.const(0.5), P=at, Gore=gore, Pale=g.num("Pale"), Clean=g.num("Clean"), Wet=wetness(g), Enamel=g.const(enamel), **look), OT.CMOT_FLOAT3,
               (("Rough", OT.CMOT_FLOAT1), ("Spec", OT.CMOT_FLOAT1), ("Mask", OT.CMOT_FLOAT1)))
    if enamel > 0.9 and rough > 0.2:
        # Stained and scratched, never clean.
        stain = g.code(FN + "float a = fn.n(P * float3(1.4, 0.3, 1.4)); return C * (0.62 + 0.6 * a);", {"C": (f, "return"), "P": at}, OT.CMOT_FLOAT3)
        g.out(stain, P.MP_BASE_COLOR)
    else:
        g.out(f, P.MP_BASE_COLOR, "return")
    g.out(f, P.MP_ROUGHNESS, "Rough"); g.out(f, P.MP_SPECULAR, "Spec"); g.out(f, P.MP_OPACITY_MASK, "Mask")
    # Front claws draw back into the paw. The mesh faces +Y with its right at -X, so where a corner was made says whose it is.
    g.out(g.code(DEFORM + "if (P.z < 30.0 && P.y > 70.0) { o += P.x < 0.0 ? ClawR.xyz : ClawL.xyz; } return o;", shape, OT.CMOT_FLOAT3), P.MP_WORLD_POSITION_OFFSET)
    return g.done()

def eyes():
    """A small wet animal eye: dark iris, bloodshot rim, a hard glint, and lids that bear
    down toward the nose. The eyeball's own normal says where on it we are."""
    m = masked("M_Eye")
    g = Graph(m)
    pre = g.across(g.node(E.MaterialExpressionPreSkinnedPosition))
    n = g.across(g.node(E.MaterialExpressionPreSkinnedNormal))
    look = {"World": g.node(E.MaterialExpressionWorldPosition), "Cam": g.node(E.MaterialExpressionCameraPositionWS),
            "Xray": g.node(E.MaterialExpressionCollectionParameter, collection=MPC, parameter_name="XrayAt"), "Role": g.num("XrayRole")}
    f = g.code(FN + """
// Mesh space: the animal faces +Y, its right is -X.
float side = P.x < 0.0 ? 1.0 : -1.0;
float3 aim = normalize(float3(-Look.z * side, Look.x, -Look.y));
float3 away = normalize(aim * aim.y - float3(0, 1, 0)); // Away from the nose.
float3 up = normalize(float3(0, 0, 1) - aim * aim.z);
float3 d = normalize(N); float ahead = dot(d, aim);
float2 p = float2(dot(d, away), dot(d, up)) / max(ahead, 0.05);
float front = step(0.0, ahead); float3 ink = float3(0.006, 0.004, 0.004);
float2 e = p;
if (Mood < 2.5 && Daze > 0.05) {
	float slip = frac(Time * 0.9 + side * 0.13), drift = lerp(slip, 0.0, smoothstep(0.82, 0.95, slip));
	e -= float2(drift * 0.55 - 0.18 + side * 0.10, 0.10 + 0.30 * sin(Time * 1.3 + side) * Daze) * Daze;
}
if (Mood > 2.5) { e -= float2(0.05, 0.75); }
float r = length(e), a = atan2(e.y, e.x);
float3 white = float3(0.34, 0.26, 0.19);
white = lerp(white, float3(0.42, 0.03, 0.02), smoothstep(0.72, 0.95, sin(a * 23.0 + r * 9.0) * 0.5 + 0.5) * smoothstep(0.55, 1.1, r) * 0.75);
white = lerp(white * (1.0 - 0.45 * smoothstep(0.7, 1.4, length(p))), float3(0.30, 0.03, 0.02), Daze * 0.55);
float size = Mood > 0.5 && Mood < 1.5 ? 0.64 : 0.74;
float3 c = lerp(white, Iris * lerp(0.15, 1.25, smoothstep(size, 0.30, r)) * (0.72 + 0.28 * sin(a * 31.0)), smoothstep(size + 0.04, size - 0.03, r));
c = lerp(c, ink, smoothstep(0.10, 0.0, abs(r - size)) * 0.85);
float open = 0.32 * (1.0 + Daze * (side > 0.0 ? 0.75 : -0.35)); // One blown pupil.
c = lerp(c, ink, smoothstep(open + 0.02, open - 0.03, length(float2(e.x * lerp(1.0, 3.6, Slit), e.y * lerp(1.0, 0.72, Slit)))));
float glow = (Mood > 0.5 && Mood < 1.5 ? 0.45 : 0.16) * smoothstep(size + 0.05, size - 0.1, r) * (1.0 - Droop);
if (Mood > 2.5) { glow = 0.0; c = lerp(c, float3(0.36, 0.34, 0.30), 0.55); }
float upper = lerp(0.46 + p.x * 0.36, -0.10, Droop) - p.x * p.x * 0.16;
if (Mood > 2.5) { upper = -0.02 - p.x * p.x * 0.1; }
float lower = -0.80 + p.x * p.x * 0.25;
float shut = max(smoothstep(upper - 0.03, upper + 0.03, p.y), smoothstep(lower + 0.03, lower - 0.03, p.y));
c *= 1.0 - 0.6 * smoothstep(upper - 0.35, upper, p.y);
float rim = min(abs(p.y - upper), abs(p.y - lower));
c = lerp(c, Lid * Lid * (0.35 + 0.35 * smoothstep(0.9, 0.0, rim)), shut);
c = lerp(c, ink, smoothstep(0.14, 0.06, rim)); c = lerp(ink, c, front);
Glow = c * glow * (1.0 - shut); Rough = lerp(0.08, 0.7, shut);
Mask = fn.whole(World, Cam, Xray, Role);
return c;""", dict(P=pre, N=n, Look=g.vec("Look", 1, 0.05, 0.42, 0), Iris=g.vec("Iris", 0.147, 0.025, 0.0037, 1), Slit=g.num("Slit"), Lid=g.vec("Lid", 0.04, 0.023, 0.014, 1),
                       Mood=g.num("Mood"), Daze=g.num("Daze"), Droop=g.num("Droop"), Time=g.node(E.MaterialExpressionTime), **look),
               OT.CMOT_FLOAT3, (("Glow", OT.CMOT_FLOAT3), ("Rough", OT.CMOT_FLOAT1), ("Mask", OT.CMOT_FLOAT1)))
    g.out(f, P.MP_BASE_COLOR, "return"); g.out(f, P.MP_EMISSIVE_COLOR, "Glow"); g.out(f, P.MP_ROUGHNESS, "Rough"); g.out(f, P.MP_OPACITY_MASK, "Mask")
    return g.done()

# ---------------------------------------------------------------- fur
def fur():
    m = masked("M_AnimalFur", two_sided=True, tangent_space_normal=False)
    g = Graph(m)
    at, gore, shape, look = body(g)
    uv1, uv2 = g.node(E.MaterialExpressionTextureCoordinate, coordinate_index=1), g.node(E.MaterialExpressionTextureCoordinate, coordinate_index=2)
    bc = g.tex("BaseColor", BASE + "/Textures/Bear/T_Bear_BC", ST.SAMPLERTYPE_COLOR)
    # Each hair is a line that turns its flat side to the viewer.
    turn = dict(T=g.node(E.MaterialExpressionVertexTangentWS), Eye=g.node(E.MaterialExpressionCameraPositionWS), W=g.node(E.MaterialExpressionWorldPosition), Hair=uv1, Own=uv2, Width=g.num("HairWidth", 0.15), Wet=wetness(g))
    text = DEFORM + """
float3 to = Eye - W; float far = length(to);
float3 side = normalize(cross(T, to / far) + 1e-5);
float matted = smoothstep(0.22, 0.55, Gore.r + (Own.x - 0.5) * 0.3);
float bald = smoothstep(0.24, 0.40, Gore.b + (frac(Own.x * 71.0) - 0.5) * 0.22);
float cm = floor(Own.y * 0.5), wide = Own.y - cm * 2.0; // Long hair carries its length with it.
float w = Width * wide * (1.0 + cm * 0.055) * lerp(1.0, 0.5, Hair.y) * lerp(1.0, 1.35, matted) * (1.0 - bald);
// Never thinner than most of a pixel, or distant hair would sparkle.
w = max(w, far * 0.00030 * step(bald, 0.9));
Lit = normalize(N + side * Hair.x * 0.35);
o += Sway.xyz * (smoothstep(10.0, 17.6, cm) * 0.35 + pow(Hair.y, 1.5) * min(cm / 16.0, 1.2));
return o + side * Hair.x * w * lerp(1.0, 1.35, Wet) - N * Hair.y * (bald * 5.0 + matted * 1.2 + Wet * smoothstep(0.3, 0.9, Wet) * 0.9);
"""
    v = g.code(text, dict(shape, **turn), OT.CMOT_FLOAT3, (("Lit", OT.CMOT_FLOAT3),))
    g.out(v, P.MP_WORLD_POSITION_OFFSET, "return")
    g.out(g.across(v, "Lit"), P.MP_NORMAL)
    f = g.code(FN + """
float matted = smoothstep(0.22, 0.55, Gore.r + (Own.x - 0.5) * 0.3);
float3 c = lerp(Base, dot(Base, float3(0.3, 0.5, 0.2)), Pale * 0.6);
c *= lerp(0.72 + 0.62 * frac(Own.x * 37.0), 0.42, step(Own.x, Dark));
c = lerp(c, Grizzle.rgb * (0.4 + dot(c, 1.6)), step(1.0 - Grizzle.a, Own.x) * 0.7);
c *= lerp(Root, 1.12, Hair.y);
c = lerp(c, c * float3(0.5, 0.24, 0.28), saturate(Gore.g) * 0.8);
c = lerp(c, lerp(float3(0.090, 0.0022, 0.0035), float3(1.0, 0.46, 0.03), Clean) * lerp(0.5, 1.3, frac(Own.x * 53.0)), matted * 0.93);
float soaked = Wet * smoothstep(0.3, 0.9, Wet); c *= lerp(1.0, 0.62, soaked);
Rough = lerp(lerp(0.86, 0.5, soaked), 0.34, matted); Mask = fn.whole(World, Cam, Xray, Role);
return c;""", dict(Base=(bc, "RGB"), Gore=gore, Hair=uv1, Own=uv2, Grizzle=(g.vec("Grizzle", 0.45, 0.32, 0.19, 0.12), "RGBA"), Dark=g.num("DarkShare", 0.18), Root=g.num("RootShade", 0.30), Pale=g.num("Pale"), Clean=g.num("Clean"), Wet=wetness(g), **look), OT.CMOT_FLOAT3, (("Rough", OT.CMOT_FLOAT1), ("Mask", OT.CMOT_FLOAT1)))
    g.out(f, P.MP_BASE_COLOR, "return"); g.out(f, P.MP_ROUGHNESS, "Rough"); g.out(f, P.MP_OPACITY_MASK, "Mask")
    g.out(g.const(0.09), P.MP_SPECULAR)
    return g.done()

# ---------------------------------------------------------------- flight feathers
def feather():
    """Quills and coverts. make_feathers.py stores each corner in the frame of its wing (b back, o out, n up),
    open; NORMAL is n and TANGENT is b, so a feather folds about its own turning point without being told where
    the wrist is. WingL.w and WingR.w: 0 open .. 1 folded. TailFan: 0 shut .. 1 spread. WingBend: x left, y right."""
    m = masked("M_Feather", two_sided=True, tangent_space_normal=False, shading_model=unreal.MaterialShadingModel.MSM_TWO_SIDED_FOLIAGE)
    g = Graph(m)
    uv = [g.node(E.MaterialExpressionTextureCoordinate, coordinate_index=i) for i in range(4)]
    at, gore, shape, look = body(g)
    # Blood is looked up, and blows are felt, where the feather is rooted: its far end hangs outside the map.
    ROOT = """
float code = abs(Id.x), bone = floor(code / 10.0), side = Id.x < 0.0 ? -1.0 : 1.0;
float rest = radians(bone < 0.5 ? (side > 0.0 ? -24.0 : -26.0) : bone < 1.5 ? (side > 0.0 ? 44.0 : 40.0) : bone < 2.5 ? -8.0 : -4.0);
float3 b = float3(0.0, -cos(rest), sin(rest));
float3 o = bone < 1.5 ? float3(0.0, -sin(rest), -cos(rest)) : float3(-1.0, 0.0, 0.0);
"""
    pre = shape["P"]
    root = g.code(ROOT + "return P - b * Off.x * 0.9 - o * Off.y * 0.9;", {"P": pre, "Off": uv[0], "Id": uv[3]}, OT.CMOT_FLOAT3)
    soak = g.node(E.MaterialExpressionTextureObjectParameter, parameter_name="Soak", texture=unreal.load_asset("/Engine/EngineResources/Black"), sampler_type=ST.SAMPLERTYPE_LINEAR_COLOR)
    grid = {"Tex": soak, "Lo": (g.vec("SoakLo", -200, -200, -200, 10), "RGBA"), "Dim": (g.vec("SoakDim", 1, 1, 1, 1), "RGBA")}
    shape = dict(shape, P=root, Gore=g.code(SOAK, dict(grid, P=root), OT.CMOT_FLOAT4))
    gore = g.code(SOAK, dict(grid, P=g.across(root)), OT.CMOT_FLOAT4)
    v = g.code(DEFORM.replace("o += N * (Gore.a", "float3 swell = N * (Gore.a") + """
float code = abs(Id.x), bone = floor(code / 10.0), side = Id.x < 0.0 ? -1.0 : 1.0;
bool tail = bone > 1.5;
float fold = tail ? 1.0 - saturate(Fan) : saturate(side > 0.0 ? WingR.w : WingL.w);
float3 up = normalize(N), back = normalize(T - up * dot(T, up)), away = cross(back, up) * side;
float s, c; sincos(Turn.x * fold, s, c);
float2 q = float2(Off.x * c + Off.y * s, Off.y * c - Off.x * s);
o += back * (q.x - Off.x) + away * (q.y - Off.y) + up * Turn.y * fold;
// Air under the wing: the far ends give most.
float far = length(Off) / 130.0, lift = tail ? 0.0 : (side > 0.0 ? Bend.y : Bend.x) * (1.0 - fold);
o += up * lift * far * far;
float phi = frac(Id.y) * 6.2831853 + Turn.x * fold; sincos(phi, s, c);
Dir = normalize(back * s + away * c + up * lift * far * 0.015);
Side = back * c - away * s; Up = normalize(cross(Dir, Side)); Up *= dot(Up, up) < 0.0 ? -1.0 : 1.0;
return o;""", dict(shape, T=g.node(E.MaterialExpressionVertexTangentWS), Off=uv[0], Turn=uv[2], Id=uv[3], WingL=(g.vec("WingL", 0, 0, 0, 1), "RGBA"), WingR=(g.vec("WingR", 0, 0, 0, 1), "RGBA"), Fan=g.num("TailFan", 0.2), Bend=(g.vec("WingBend"), "RGBA")),
        OT.CMOT_FLOAT3, (("Dir", OT.CMOT_FLOAT3), ("Side", OT.CMOT_FLOAT3), ("Up", OT.CMOT_FLOAT3)))
    g.out(v, P.MP_WORLD_POSITION_OFFSET, "return")
    f = g.code(FN + """
float code = abs(Id.x), bone = floor(code / 10.0), kind = floor(code - bone * 10.0), rnd = saturate((code - bone * 10.0 - kind) / 0.9);
float len = floor(Id.y), a = UV.x, s = UV.y, cm = s * len, wide = abs(a);
float under = Face < 0.0 ? 1.0 : 0.0;
float r1 = frac(rnd * 37.0), r2 = frac(rnd * 91.0);
// Barbs run out and forward from the shaft.
float barb = cm - wide * 3.4;
float wob = fn.n(float3(barb * 0.22, a * 1.3, rnd * 50.0));
float fine = fn.n(float3(barb * 5.0, a * 1.2, rnd * 90.0));
float close = saturate(1.0 - fwidth(barb) * 2.6);
bool primary = kind < 1.5, second = kind < 3.5 && !primary, covert = kind > 3.5 && kind < 6.5, tail = kind > 6.5 && kind < 7.5;
float end = primary ? 1.0 : sqrt(saturate(1.0 - pow(saturate((s - 0.74) / 0.26), 2.0))); // Round tips.
float bars = smoothstep(0.50, 0.68, frac((cm - wide * 1.6) / (tail ? 9.0 : 8.5) + (wob - 0.5) * 0.65 + r1 * 0.30));
float3 c;
if (primary) {
	float finger = smoothstep(0.40, 0.56, s + (wob - 0.5) * 0.10);
	float3 top = lerp(Brown.rgb * 0.62, Dark.rgb, max(finger, bars * 0.7));
	float3 pale = lerp(Pale.rgb * lerp(0.75, 1.15, a > 0.0 ? wide : 0.0), Brown.rgb * 0.9, bars * 0.55);
	c = lerp(top, lerp(pale, Dark.rgb * 1.5, finger), under);
} else if (second || tail) {
	float band = smoothstep(0.76, 0.84, s + (wob - 0.5) * 0.06), rim = smoothstep(0.965, 0.995, s);
	float3 top = lerp(Brown.rgb * (tail ? 0.95 : 0.80), Dark.rgb, max(band * 0.9, bars * 0.72));
	float3 pale = lerp(Pale.rgb * (tail ? 0.80 : 0.95), Brown.rgb * 0.9, max(band * 0.92, bars * (tail ? 0.70 : 0.50)));
	if (kind > 2.5 && kind < 3.5) { pale = lerp(pale, Brown.rgb, 0.75); } // Next to the body they are dark on both sides.
	c = lerp(top, pale, under); c = lerp(c, Rim.rgb, rim * 0.7);
} else {
	// Coverts: dark along the shaft, worn pale round the edge, so that rows of them read as scales.
	float edge = smoothstep(0.62, 0.98, max(wide / max(end, 0.05) * smoothstep(0.2, 0.6, s), s) + (wob - 0.5) * 0.12);
	float3 mid = lerp(Dark.rgb * 1.5, Brown.rgb * 0.9, 0.2 + 0.7 * r1);
	if (kind > 5.5 && kind < 6.5) { mid = lerp(Brown.rgb * 0.9, Rust.rgb, r1 * 0.6); }
	if (kind > 8.5) { mid = lerp(Pale.rgb * 0.7, Rust.rgb, 0.3 + 0.3 * r1); }
	c = lerp(mid * lerp(0.55, 1.0, smoothstep(0.1, 0.7, s)), Rim.rgb, edge * 0.38);
	c = lerp(c, c * 0.45, bars * 0.35 * (1.0 - edge)) * 0.85;
}
c *= 0.78 + 0.44 * r2;
c *= lerp(1.0, 0.72 + 0.56 * fine, close);
float shaft = smoothstep(0.085, 0.045, wide * lerp(1.0, 1.0 + s, 1.0)) * (1.0 - 0.6 * s);
c = lerp(c, lerp(Dark.rgb * 1.3, Pale.rgb * 1.2, under * (1.0 - s * 0.6)), shaft * 0.75);
c *= 0.45 + 0.55 * smoothstep(0.0, 0.22, s); // Down among the others it is dark.
c = lerp(c, dot(c, float3(0.3, 0.5, 0.2)), PaleSkin * 0.6);
float k = Gore.r * (1.0 - 0.55 * s) + (fine - 0.5) * 0.25 + (wob - 0.5) * 0.35 * step(0.02, Gore.r);
float matted = smoothstep(0.24, 0.50, k);
c = lerp(c, c * float3(0.5, 0.24, 0.28), saturate(Gore.g) * 0.6);
c = lerp(c, lerp(float3(0.090, 0.0022, 0.0035), float3(1.0, 0.46, 0.03), Clean) * lerp(0.5, 1.3, fine), matted * 0.93);
float soaked = Wet * smoothstep(0.3, 0.9, Wet); c *= lerp(1.0, 0.60, soaked);
Rough = lerp(lerp(0.62, 0.42, soaked), 0.32, matted);
// Barbs unhooked here and there, and feathers missing where flesh is torn.
float slot = barb / 2.6 + rnd * 7.0, cell = floor(slot);
float torn = fn.h(float3(cell, floor(rnd * 997.0), a < 0.0 ? 3.0 : 8.0));
float cut = step(0.90 - saturate(Gore.b) * 0.4, torn) * step(frac(slot), 0.13 * (wide - 0.35 - 0.4 * frac(torn * 57.0)) * 2.2);
Mask = fn.whole(World, Cam, Xray, Role) * (1.0 - cut) * step(wide, end + (fine - 0.5) * 0.10 * close) * step(Gore.b * 1.3 - 0.35, rnd);
float ridge = (fine - 0.5) * 0.35 * close;
float3 n = normalize(Up) + normalize(Side) * (a * 0.34 + ridge * (a < 0.0 ? -1.0 : 1.0)) + normalize(Dir) * (0.10 * s + ridge * 0.6);
Bent = normalize(n);
Light = c * float3(1.0, 0.72, 0.45) * lerp(0.65, 0.15, matted) * (1.0 - shaft * 0.8);
return c;""", dict(UV=uv[1], Id=uv[3], Gore=gore, Face=g.node(E.MaterialExpressionTwoSidedSign), Dir=g.across(v, "Dir"), Side=g.across(v, "Side"), Up=g.across(v, "Up"),
                       Dark=(g.vec("FeatherDark", 0.0110, 0.0072, 0.0052, 1), "RGBA"), Brown=(g.vec("FeatherBrown", 0.062, 0.034, 0.018, 1), "RGBA"), Rust=(g.vec("FeatherRust", 0.150, 0.070, 0.030, 1), "RGBA"),
                       Pale=(g.vec("FeatherPale", 0.31, 0.262, 0.205, 1), "RGBA"), Rim=(g.vec("FeatherRim", 0.115, 0.062, 0.030, 1), "RGBA"), PaleSkin=g.num("Pale"), Clean=g.num("Clean"), Wet=wetness(g), **look), OT.CMOT_FLOAT3,
               (("Rough", OT.CMOT_FLOAT1), ("Mask", OT.CMOT_FLOAT1), ("Bent", OT.CMOT_FLOAT3), ("Light", OT.CMOT_FLOAT3)))
    g.out(f, P.MP_BASE_COLOR, "return"); g.out(f, P.MP_ROUGHNESS, "Rough"); g.out(f, P.MP_OPACITY_MASK, "Mask"); g.out(f, P.MP_NORMAL, "Bent"); g.out(f, P.MP_SUBSURFACE_COLOR, "Light")
    g.out(g.const(0.08), P.MP_SPECULAR)
    return g.done()

# ---------------------------------------------------------------- bones, and what is left of the flesh round them
def bones():
    m = masked("M_XrayBone", shading_model=unreal.MaterialShadingModel.MSM_UNLIT)
    g = Graph(m)
    pre = g.node(E.MaterialExpressionPreSkinnedPosition)
    at = g.across(pre)
    breaks = {}
    for i in range(4):
        for k in ("BreakAt", "BreakAxis", "BreakPush"):
            breaks["%s%d" % (k, i)] = (g.vec("%s%d" % (k, i)), "RGBA")
    ARR = """
float4 at[4] = { BreakAt0, BreakAt1, BreakAt2, BreakAt3 };
float4 ax[4] = { BreakAxis0, BreakAxis1, BreakAxis2, BreakAxis3 };
float4 push[4] = { BreakPush0, BreakPush1, BreakPush2, BreakPush3 };
"""
    move = g.code(FN + ARR + """
float3 o = 0;
for (int i = 0; i < 4; i++) {
	float how = ax[i].w; if (how <= 0.001) { continue; }
	float3 r = P.xyz - at[i].xyz; float d2 = dot(r, r) * 0.0001;
	if (dot(ax[i].xyz, ax[i].xyz) > 0.5) {
		// The shaft parts: the ends slide past each other and splinters lift.
		float t = dot(r, ax[i].xyz), off = length(r - ax[i].xyz * t);
		float part = max(0.0, 1.0 - abs(t) / max(at[i].w, 1.0)) * smoothstep(20.0, 13.0, off);
		o += push[i].xyz * how * part * (t > 0.0 ? 3.4 : -1.2);
		o += (fn.h3(floor(P.xyz * 0.45)) - 0.5) * exp(-d2 * 420.0) * how * 1.6;
	} else {
		float wide = push[i].w, near = exp(-d2 / ((0.006 + 0.007 * how) * wide));
		o += push[i].xyz * near * how * 2.6 * wide + (fn.h3(floor(P.xyz * (wide > 1.5 ? 0.12 : 0.24))) - 0.5) * near * how * 2.0 * wide;
	}
}
return o;""", dict(P=pre, **breaks), OT.CMOT_FLOAT3)
    g.out(move, P.MP_WORLD_POSITION_OFFSET)
    f = g.code(FN + ARR + """
float away = distance(W, Xray.xyz) + fn.ragged(W);
Mask = away < Xray.w ? 1.0 : 0.0;
float facing = saturate(dot(normalize(N), V));
float pores = fn.n(P * 0.96) * 0.6 + fn.n(P * 0.32) * 0.4;
float edge = pow(1.0 - facing, 1.6);
float3 c = lerp(float3(0.085, 0.150, 0.185), float3(0.50, 0.66, 0.72), pow(facing, 2.2) * 0.55 + edge * 0.75);
float3 right = normalize(cross(float3(0, 0, 1), V));
float3 key = normalize(right * -0.45 + float3(0, 0, 0.85) + V * 0.30);
c *= 0.42 + 0.80 * saturate(dot(N, key));
c += float3(0.75, 0.90, 0.95) * pow(saturate(dot(reflect(-V, N), key)), 26.0) * 0.55;
c *= 0.70 + 0.55 * pores;
c = lerp(c, float3(0.004, 0.010, 0.014), (1.0 - smoothstep(0.12, 0.5, Paint)) * 0.95);
float marrow = 0.0;
for (int i = 0; i < 4; i++) {
	float how = ax[i].w; if (how <= 0.001) { continue; }
	float3 r = P - at[i].xyz; float d2 = dot(r, r) * 0.0001; float gap = 1.0, size = 0.0;
	if (dot(ax[i].xyz, ax[i].xyz) > 0.5) {
		float t = dot(r, ax[i].xyz);
		if (length(r - ax[i].xyz * t) > 18.0) { continue; }
		gap = abs(t * 0.01 + (fn.n(P * 0.67) - 0.5) * 0.055 + (fn.n(P * 1.66) - 0.5) * 0.020);
		size = 0.0045 * how;
		float reach = exp(-d2 / (0.0035 * how * how));
		if (reach > 0.12) { gap = min(gap, fn.shards(P * lerp(0.34, 0.11, abs(ax[i].xyz))) * 0.055 / reach); }
	} else {
		float wide = push[i].w, reach = exp(-d2 / ((0.010 + 0.012 * how) * wide));
		if (reach > 0.10) { gap = fn.shards(P * (wide > 1.5 ? 0.13 : 0.21)) * 0.050 / reach; }
		size = 0.0034 * how * (wide > 1.5 ? 1.7 : 1.0);
	}
	if (gap < size) { Mask = 0.0; }
	c = lerp(c, float3(0.16, 0.010, 0.012), smoothstep(size + 0.009, size, gap) * 0.92);
	marrow = max(marrow, exp(-d2 * lerp(130.0, 60.0, how * 0.5)) * min(how, 1.0));
}
// Blood gathering where it broke, or where the brain hit the wall.
c = lerp(c, c * float3(1.5, 0.20, 0.17) + float3(0.075, 0.003, 0.003), marrow * 0.68);
float pool = Inside.w * smoothstep(Xray.w * 0.62, 2.0, distance(W, Inside.xyz) + (pores - 0.5) * 12.0);
c = lerp(c, c * float3(1.45, 0.26, 0.22) + float3(0.05, 0.002, 0.002), pool * 0.7);
return c * smoothstep(Xray.w, Xray.w * 0.86, away);""",
        dict(P=at, W=g.node(E.MaterialExpressionWorldPosition), N=g.node(E.MaterialExpressionVertexNormalWS), V=g.node(E.MaterialExpressionCameraVectorWS), Paint=(g.node(E.MaterialExpressionVertexColor), "R"),
             Xray=g.node(E.MaterialExpressionCollectionParameter, collection=MPC, parameter_name="XrayAt"), Inside=(g.vec("InsideAt"), "RGBA"), **breaks), OT.CMOT_FLOAT3, (("Mask", OT.CMOT_FLOAT1),))
    g.out(f, P.MP_EMISSIVE_COLOR, "return"); g.out(f, P.MP_OPACITY_MASK, "Mask")
    return g.done()

def ghost():
    m = fresh("M_XrayGhost", used_with_skeletal_mesh=True, blend_mode=unreal.BlendMode.BLEND_TRANSLUCENT, shading_model=unreal.MaterialShadingModel.MSM_UNLIT, two_sided=True)
    g = Graph(m)
    at, gore, shape, look = body(g)
    f = g.code(FN + """
float away = distance(World, Xray.xyz) + fn.ragged(World);
float edge = pow(1.0 - abs(dot(normalize(N), V)), 2.4);
float rim = smoothstep(Xray.w * 0.90, Xray.w, away);
Opacity = away > Xray.w ? 0.0 : (Front > 0.0 ? lerp(0.08, 0.60, edge) : 0.5);
return Front > 0.0 ? lerp(float3(0.006, 0.012, 0.018), float3(0.16, 0.25, 0.30), edge * 0.55) + float3(0.10, 0.012, 0.010) * rim : float3(0.004, 0.009, 0.013);""",
        dict(World=look["World"], Xray=look["Xray"], N=g.node(E.MaterialExpressionVertexNormalWS), V=g.node(E.MaterialExpressionCameraVectorWS), Front=g.node(E.MaterialExpressionTwoSidedSign)), OT.CMOT_FLOAT3, (("Opacity", OT.CMOT_FLOAT1),))
    g.out(f, P.MP_EMISSIVE_COLOR, "return"); g.out(f, P.MP_OPACITY, "Opacity")
    g.out(g.code(DEFORM + "return o;", shape, OT.CMOT_FLOAT3), P.MP_WORLD_POSITION_OFFSET)
    return g.done()

# ---------------------------------------------------------------- blood, splinters, dust
def bit(name, rough, spec):
    g = Graph(fresh(name, used_with_instanced_static_meshes=True))
    g.out(g.node(E.MaterialExpressionPerInstanceCustomData3Vector, data_index=0), P.MP_BASE_COLOR)
    g.out(g.const(rough), P.MP_ROUGHNESS); g.out(g.const(spec), P.MP_SPECULAR)
    return g.done()

def splat():
    g = Graph(fresh("M_BloodSplat", used_with_instanced_static_meshes=True, blend_mode=unreal.BlendMode.BLEND_MASKED, tangent_space_normal=False))
    f = g.code("""
float2 at = (UV - 0.5) * 2.6; float s = Seed * 40.0, a = atan2(at.y, at.x), r = length(at);
float rag = 0.74 + 0.10 * sin(a * 2.0 + s) + 0.06 * sin(a * 3.0 + s * 2.3) + 0.035 * sin(a * 7.0 - s * 1.7) + 0.02 * sin(a * 13.0 + s);
float lip = smoothstep(rag - 0.30, rag - 0.04, r);
Mask = r < rag ? 1.0 : 0.0; float2 d = at / max(r, 0.001);
Up = normalize(float3(d * lip * 0.55, 1.0));
return Tone * lerp(0.62, 0.95, lip);""", {"UV": g.node(E.MaterialExpressionTextureCoordinate), "Tone": g.node(E.MaterialExpressionPerInstanceCustomData3Vector, data_index=0), "Seed": g.node(E.MaterialExpressionPerInstanceCustomData, data_index=3)},
        OT.CMOT_FLOAT3, (("Mask", OT.CMOT_FLOAT1), ("Up", OT.CMOT_FLOAT3)))
    g.out(f, P.MP_BASE_COLOR, "return"); g.out(f, P.MP_OPACITY_MASK, "Mask"); g.out(f, P.MP_NORMAL, "Up")
    g.out(g.const(0.46), P.MP_ROUGHNESS); g.out(g.const(0.07), P.MP_SPECULAR)
    return g.done()

def puff():
    g = Graph(fresh("M_Puff", used_with_instanced_static_meshes=True, blend_mode=unreal.BlendMode.BLEND_TRANSLUCENT, two_sided=True, translucency_lighting_mode=unreal.TranslucencyLightingMode.TLM_VOLUMETRIC_NON_DIRECTIONAL))
    data = [g.node(E.MaterialExpressionPerInstanceCustomData, data_index=i) for i in range(6)]
    f = g.code(FN + """
float2 at = (UV - 0.5) * 2.0; float r = length(at);
float k = fn.n(float3(at * 1.7, Seed * 31.0)) * 0.55 + fn.n(float3(at * 4.1, Seed * 57.0)) * 0.30 + fn.n(float3(at * 9.0, Seed * 13.0)) * 0.15;
float body = smoothstep(1.0, 0.15, r) * smoothstep(0.22 + Gone * 0.42, 0.75, k + (1.0 - r) * 0.4);
Opacity = saturate(body * A * (1.0 - Gone));
return float3(R, G, B);""", {"UV": g.node(E.MaterialExpressionTextureCoordinate), "R": data[0], "G": data[1], "B": data[2], "A": data[3], "Gone": data[4], "Seed": data[5]}, OT.CMOT_FLOAT3, (("Opacity", OT.CMOT_FLOAT1),))
    soft = g.node(E.MaterialExpressionDepthFade, fade_distance_default=20.0)
    mel.connect_material_expressions(f, "Opacity", soft, "Opacity")
    g.out(f, P.MP_BASE_COLOR, "return"); g.out(soft, P.MP_OPACITY); g.out(g.const(1.0), P.MP_ROUGHNESS)
    return g.done()

def backdrop():
    """Behind a poster: rays in the animal's own colour, turning slowly."""
    g = Graph(fresh("M_Backdrop", shading_model=unreal.MaterialShadingModel.MSM_UNLIT, two_sided=True))
    f = g.code("""
float2 p = UV - 0.5; float a = atan2(p.y, p.x) + Time * 0.12, r = length(p);
float ray = smoothstep(-0.12, 0.12, sin(a * 14.0));
return Accent.rgb * lerp(0.030, 0.085, ray) * (1.25 - r * 1.2);""", {"UV": g.node(E.MaterialExpressionTextureCoordinate), "Time": g.node(E.MaterialExpressionTime), "Accent": (g.vec("Accent", 0.8, 0.3, 0.1, 1), "RGBA")}, OT.CMOT_FLOAT3)
    g.out(f, P.MP_EMISSIVE_COLOR)
    return g.done()

SKIN = skin()
backdrop()
TEETH = hard("M_TeethClaws", (0.42, 0.33, 0.2), 0.35, 1.0)
EYE = eyes()
HAIR, BONE, GHOST = fur(), bones(), ghost()
PLUME = feather()
bit("M_BloodDrop", 0.12, 0.6); bit("M_Chip", 0.75, 0.3); splat(); puff()

def dress(mesh, pick):
    slots = []
    for old in mesh.get_editor_property("materials"):
        name = str(old.get_editor_property("material_slot_name"))
        new = unreal.SkeletalMaterial()
        new.set_editor_property("material_slot_name", name)
        new.set_editor_property("material_interface", pick(name))
        slots.append(new)
    mesh.set_editor_property("materials", slots)
    assets.save_loaded_asset(mesh)

def lin(h, a=1.0):
    v = [int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)]
    return unreal.LinearColor(*[((c + 0.055) / 1.055) ** 2.4 if c > 0.04045 else c / 12.92 for c in v], a)

def variant(name, parent, textures={}, vectors={}, scalars={}):
    path = BASE + "/Materials/Animals/" + name
    if assets.does_asset_exist(path):
        m = unreal.load_asset(path)
    else:
        m = tools.create_asset(name, BASE + "/Materials/Animals", unreal.MaterialInstanceConstant, unreal.MaterialInstanceConstantFactoryNew())
    mel.set_material_instance_parent(m, parent)
    for k, v in textures.items(): mel.set_material_instance_texture_parameter_value(m, k, unreal.load_asset(v))
    for k, v in vectors.items(): mel.set_material_instance_vector_parameter_value(m, k, v)
    for k, v in scalars.items(): mel.set_material_instance_scalar_parameter_value(m, k, v)
    mel.update_material_instance(m)
    assets.save_loaded_asset(m)
    return m

# What differs from animal to animal, from the Godot models.
LOOKS = {
    "Bear": dict(iris="6b2c0c", slit=0.0, look=(1, 0.05, 0.42), lid="3a2a20", grizzle=("b39a78", 0.12), hair="3a2a1c", glow=(0.55, 0.22, 0.16)),
    "Gorilla": dict(iris="43200d", slit=0.0, look=(1, 0.03, 0.22), lid="3a3432", grizzle=("bab6ae", 0.16), hair="3b3733", glow=(0.35, 0.2, 0.17)),
    "Tiger": dict(iris="8a6a16", slit=0.35, look=(1, 0.04, 0.40), lid="4a3020", grizzle=("e6c48e", 0.10), hair="7a4620", glow=(0.55, 0.22, 0.16)),
    "Kangaroo": dict(iris="5a3413", slit=0.0, look=(1, 0.05, 0.72), lid="4a3428", grizzle=("d8b48c", 0.10), hair="6b3820", glow=(0.6, 0.24, 0.17)),
    "Direwolf": dict(iris="8f6a1c", slit=0.0, look=(1, 0.04, 0.34), lid="2a2624", grizzle=("a8a49c", 0.13), hair="35302c", glow=(0.5, 0.2, 0.15)),
    "Lion": dict(iris="a8741a", slit=0.0, look=(1, 0.05, 0.42), lid="3a2818", grizzle=("b98d52", 0.05), hair="7a4a22", glow=(0.45, 0.24, 0.15), dark=0.0, root=0.62),
    "Hippo": dict(iris="8a5a1e", slit=0.0, look=(0.62, -0.04, 0.80), lid="4a3434", grizzle=None, hair="5c4b4c", glow=(0.20, 0.15, 0.15), nail=0.16),
    "Titanis": dict(iris="d08a1c", slit=0.0, look=(0.62, 0.05, 0.78), lid="2c211a", grizzle=("8f7d62", 0.05), hair="5a4836", glow=(0.55, 0.16, 0.12), nail=0.13, dark=0.10, root=0.42, wide=0.42),
    "Crocodile": dict(iris="8f7012", slit=0.9, look=(0.75, 0.0, 0.72), lid="3c4028", grizzle=None, hair="3c4028", glow=(0.2, 0.2, 0.1)),
    "Eagle": dict(iris="d9a93c", slit=0.0, look=(0.45, 0.03, 1), lid="2a1f16", grizzle=("8a6c46", 0.03), hair="4a3222", glow=(0.40, 0.22, 0.10), dark=0.22, root=0.42, wide=0.62, nail=0.05),
}
for name in ANIMALS:
    k = LOOKS[name]
    T = BASE + "/Textures/%s/T_%s_" % (name, name)
    skin_i = variant("MI_%s_Skin" % name, SKIN, {"BaseColor": T + "BC", "Normal": T + "N", "ORM": T + "ORM", "Masks": T + "Masks"}, {"FleshGlow": unreal.LinearColor(*k["glow"], 1)})
    eye_i = variant("MI_%s_Eye" % name, EYE, {}, {"Iris": lin(k["iris"]), "Lid": lin(k["lid"]), "Look": unreal.LinearColor(*k["look"], 0)}, {"Slit": k["slit"]})
    teeth_i = variant("MI_%s_TeethClaws" % name, TEETH, scalars={"Nail": k["nail"]}) if "nail" in k else TEETH
    body_mesh = unreal.load_asset(BASE + "/Characters/%s/SK_%s/SkeletalMeshes/SK_%s" % (name, name, name))
    dress(body_mesh, lambda n: eye_i if "Eye" in n else teeth_i if "Teeth" in n else skin_i)
    if name in FUR:
        fur_i = variant("MI_%s_Fur" % name, HAIR, {"BaseColor": T + "BC"}, {"Grizzle": lin(*k["grizzle"])}, dict({"DarkShare": k.get("dark", 0.18), "RootShade": k.get("root", 0.30)}, **({"HairWidth": k["wide"]} if "wide" in k else {})))
        dress(FUR[name], lambda n: fur_i)
        dress(FAR[name], lambda n: fur_i)
    dress(BONES[name], lambda n: BONE)
    if name in QUILLS:
        plume_i = variant("MI_%s_Feathers" % name, PLUME)
        dress(QUILLS[name], lambda n: plume_i)
    species = unreal.load_asset(BASE + "/Data/DA_" + name)
    if species is None:
        unreal.log_error("no DA_%s: run BuildAnimal first" % name)
        continue
    for p, v in dict(fur_mesh=FUR.get(name), fur_far_mesh=FAR.get(name), bones_mesh=BONES[name], ghost_material=GHOST, hair_color=lin(k["hair"])).items():
        species.set_editor_property(p, v)
    if name in QUILLS:
        try:
            species.set_editor_property("feather_mesh", QUILLS[name])
        except Exception:
            unreal.log_warning("AnimalSpecies has no FeatherMesh yet: %s wears none in the game" % name)
    assets.save_loaded_asset(species)
    unreal.log_warning("DRESSED " + name)

# Sounds the first version left out, and a loop for the forest.
amb = unreal.load_asset(BASE + "/Audio/S_ambience")
amb.set_editor_property("looping", True)
assets.save_loaded_asset(amb)
director = unreal.load_asset(BASE + "/Blueprints/BP_FightDirector")
cdo = unreal.get_default_object(director.generated_class())
sounds = dict(cdo.get_editor_property("sounds"))
for n in ("splat", "skull", "boom", "gong", "ring", "ambience"):
    sounds[n] = unreal.load_asset(BASE + "/Audio/S_" + n)
for n in ANIMALS:
    sounds["roar_" + n.lower()] = unreal.load_asset(BASE + "/Audio/S_roar_" + n.lower())
for n in ("thunder", "tick", "select"):
    sounds[n] = unreal.load_asset(BASE + "/Audio/S_" + n)
cdo.set_editor_property("sounds", sounds)
assets.save_loaded_asset(director)
unreal.log_warning("LOOKS done")
