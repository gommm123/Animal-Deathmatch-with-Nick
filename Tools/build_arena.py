"""Builds the test arena and the bear's materials from nothing. Safe to run again.
Run: bash Tools/ue.sh -run=pythonscript -script=C:/.../Tools/build_arena.py"""
import unreal, math

BASE = "/Game/AnimalDeathmatch"
assets = unreal.EditorAssetLibrary
mel = unreal.MaterialEditingLibrary
tools = unreal.AssetToolsHelpers.get_asset_tools()


def fresh_material(path):
    if assets.does_asset_exist(path):
        m = unreal.load_asset(path)
        mel.delete_all_material_expressions(m)
        return m
    folder, name = path.rsplit("/", 1)
    return tools.create_asset(name, folder, unreal.Material, unreal.MaterialFactoryNew())


def node(m, cls, x, y, **props):
    n = mel.create_material_expression(m, cls, x, y)
    for k, v in props.items():
        n.set_editor_property(k, v)
    return n


P = unreal.MaterialProperty
ST = unreal.MaterialSamplerType


def skin():
    """Colour, relief, occlusion and roughness from the Godot paint; light bleeds
    a little through thin wet flesh (the Masks blue channel marks bare skin)."""
    m = fresh_material(BASE + "/Materials/M_AnimalSkin")
    m.set_editor_property("used_with_skeletal_mesh", True)
    m.set_editor_property("shading_model", unreal.MaterialShadingModel.MSM_SUBSURFACE)
    def tex(name, t, kind, y):
        return node(m, unreal.MaterialExpressionTextureSampleParameter2D, -700, y, parameter_name=name,
                    texture=unreal.load_asset(BASE + "/Textures/Bear/T_Bear_" + t), sampler_type=kind)
    bc = tex("BaseColor", "BC", ST.SAMPLERTYPE_COLOR, -400)
    nm = tex("Normal", "N", ST.SAMPLERTYPE_NORMAL, 0)
    orm = tex("ORM", "ORM", ST.SAMPLERTYPE_MASKS, 400)
    masks = tex("Masks", "Masks", ST.SAMPLERTYPE_MASKS, 800)
    mel.connect_material_property(bc, "RGB", P.MP_BASE_COLOR)
    mel.connect_material_property(nm, "RGB", P.MP_NORMAL)
    mel.connect_material_property(orm, "R", P.MP_AMBIENT_OCCLUSION)
    mel.connect_material_property(orm, "G", P.MP_ROUGHNESS)
    # The skin's own colour, a little redder: light through a lip, not lipstick.
    flesh = node(m, unreal.MaterialExpressionMultiply, -500, 1150)
    warm = node(m, unreal.MaterialExpressionVectorParameter, -700, 1250, parameter_name="FleshGlow", default_value=unreal.LinearColor(0.55, 0.22, 0.16, 1))
    mel.connect_material_expressions(bc, "RGB", flesh, "A")
    mel.connect_material_expressions(warm, "", flesh, "B")
    bleed = node(m, unreal.MaterialExpressionMultiply, -350, 1050)
    mel.connect_material_expressions(flesh, "", bleed, "A")
    mel.connect_material_expressions(masks, "B", bleed, "B")
    mel.connect_material_property(bleed, "", P.MP_SUBSURFACE_COLOR)
    solid = node(m, unreal.MaterialExpressionConstant, -350, 1250, r=0.92)
    mel.connect_material_property(solid, "", P.MP_OPACITY)
    mel.recompile_material(m)
    assets.save_loaded_asset(m)
    return m


def plain(name, color, rough, scale=0.004, skeletal=False, bump=0.35):
    """A flat colour broken up by world-space noise, for the graybox and for teeth."""
    m = fresh_material(BASE + "/Materials/" + name)
    m.set_editor_property("used_with_skeletal_mesh", skeletal)
    if skeletal:
        c = node(m, unreal.MaterialExpressionConstant3Vector, -400, 0, constant=unreal.LinearColor(*color, 1))
        mel.connect_material_property(c, "", P.MP_BASE_COLOR)
    else:
        a = node(m, unreal.MaterialExpressionConstant3Vector, -700, -200, constant=unreal.LinearColor(*[v * (1 - bump) for v in color], 1))
        b = node(m, unreal.MaterialExpressionConstant3Vector, -700, 0, constant=unreal.LinearColor(*[min(1, v * (1 + bump)) for v in color], 1))
        n = node(m, unreal.MaterialExpressionNoise, -700, 200, scale=scale, levels=5, output_min=0.0, output_max=1.0)
        mix = node(m, unreal.MaterialExpressionLinearInterpolate, -350, 0)
        mel.connect_material_expressions(a, "", mix, "A")
        mel.connect_material_expressions(b, "", mix, "B")
        mel.connect_material_expressions(n, "", mix, "Alpha")
        mel.connect_material_property(mix, "", P.MP_BASE_COLOR)
    r = node(m, unreal.MaterialExpressionConstant, -350, 300, r=rough)
    mel.connect_material_property(r, "", P.MP_ROUGHNESS)
    mel.recompile_material(m)
    assets.save_loaded_asset(m)
    return m


M_SKIN = skin()
M_TEETH = plain("M_TeethClaws", (0.42, 0.33, 0.2), 0.35, skeletal=True)
M_EYE = plain("M_Eye", (0.03, 0.008, 0.004), 0.08, skeletal=True)
M_GROUND = plain("M_ArenaGround", (0.11, 0.075, 0.05), 0.88)
M_STONE = plain("M_ArenaStone", (0.16, 0.16, 0.15), 0.8, 0.01)
M_CRATE = plain("M_ArenaLog", (0.2, 0.11, 0.055), 0.75, 0.03)

mesh = unreal.load_asset(BASE + "/Characters/Bear/SK_Bear/SkeletalMeshes/SK_Bear")
slots = []
for old in mesh.get_editor_property("materials"):
    name = str(old.get_editor_property("material_slot_name"))
    new = unreal.SkeletalMaterial()
    new.set_editor_property("material_slot_name", name)
    new.set_editor_property("material_interface", M_EYE if "Eye" in name else M_TEETH if "Teeth" in name else M_SKIN)
    slots.append(new)
mesh.set_editor_property("materials", slots)
for s in mesh.get_editor_property("materials"):
    unreal.log_warning("SLOT %s %s" % (s.get_editor_property("material_slot_name"), s.get_editor_property("material_interface").get_name()))
assets.save_loaded_asset(mesh)

# ---------------------------------------------------------------- the arena
LEVEL = BASE + "/Environments/L_TestArena"
levels = unreal.get_editor_subsystem(unreal.LevelEditorSubsystem)
actors = unreal.get_editor_subsystem(unreal.EditorActorSubsystem)
if assets.does_asset_exist(LEVEL):
    levels.load_level(LEVEL)
    for a in actors.get_all_level_actors():
        if not isinstance(a, unreal.WorldSettings) and type(a) is not unreal.Brush:
            actors.destroy_actor(a)
else:
    levels.new_level(LEVEL)

V, R = unreal.Vector, unreal.Rotator
SHAPES = "/Engine/BasicShapes/"


def block(shape, label, at, size, mat, yaw=0.0, pitch=0.0, roll=0.0, folder="Arena"):
    a = actors.spawn_actor_from_class(unreal.StaticMeshActor, at, R(roll, pitch, yaw))
    c = a.static_mesh_component
    c.set_static_mesh(unreal.load_asset(SHAPES + shape))
    c.set_material(0, mat)
    a.set_actor_scale3d(V(size.x / 100.0, size.y / 100.0, size.z / 100.0))
    a.set_actor_label(label)
    a.set_folder_path(folder)
    return a


RADIUS = 1050.0
block("Cube", "Floor", V(0, 0, -50), V(30000, 30000, 100), M_GROUND)
SIDES = 28
for i in range(SIDES):
    t = 2 * math.pi * i / SIDES
    d = RADIUS + 150
    # Low enough at the camera's side to see over, too heavy to climb.
    tall = 120 + 70 * math.sin(i * 2.3)
    w = block("Cube", "Wall_%02d" % i, V(math.cos(t) * d, math.sin(t) * d, tall / 2 - 10), V(300, 300, tall), M_STONE, math.degrees(t) + 6 * math.sin(i * 5.1), pitch=4 * math.sin(i * 1.7))
    w.tags = ["Scenery"]  # The camera hides whichever of these it is looking through.
for i in range(SIDES):  # An invisible wall right round, as in the Godot arena.
    t = 2 * math.pi * i / SIDES
    d = RADIUS + 100
    a = block("Cube", "Bound_%02d" % i, V(math.cos(t) * d, math.sin(t) * d, 600), V(200, 2 * math.pi * d / SIDES + 40, 1400), M_STONE, math.degrees(t), folder="Arena/Bounds")
    a.set_actor_hidden_in_game(True)
    a.static_mesh_component.set_visibility(False)
    a.static_mesh_component.set_editor_property("cast_shadow", False)
    a.tags = ["Bound"]

# Loose things to walk into and knock about.
for i, (x, y, w) in enumerate([(0, 420, 60), (-520, -330, 45), (560, -260, 60), (-250, 520, 45), (620, 330, 70)]):
    a = block("Cube" if i % 2 else "Cylinder", "Loose_%d" % i, V(x, y, w / 2 + 2), V(w, w, w), M_CRATE, i * 23, folder="Arena/Loose")
    c = a.static_mesh_component
    c.set_mobility(unreal.ComponentMobility.MOVABLE)
    c.set_simulate_physics(True)
    c.set_mass_override_in_kg("None", [18, 10, 18, 10, 26][i], True)

# ---------------------------------------------------------------- light and air
def spawn(cls, label, at=V(0, 0, 300), rot=R(0, 0, 0)):
    a = actors.spawn_actor_from_class(cls, at, rot)
    a.set_actor_label(label)
    a.set_folder_path("Light")
    return a

sun = spawn(unreal.DirectionalLight, "Sun", rot=R(0, -36, -128)).get_component_by_class(unreal.DirectionalLightComponent)
sun.set_mobility(unreal.ComponentMobility.MOVABLE)
for k, v in dict(intensity=7.0, light_color=unreal.Color(r=255, g=226, b=184), light_source_angle=1.2, atmosphere_sun_light=True, forward_shading_priority=1, volumetric_scattering_intensity=1.6).items():
    sun.set_editor_property(k, v)
rim = spawn(unreal.DirectionalLight, "Rim", rot=R(0, -28, 62)).get_component_by_class(unreal.DirectionalLightComponent)
rim.set_mobility(unreal.ComponentMobility.MOVABLE)
for k, v in dict(intensity=1.6, light_color=unreal.Color(r=159, g=220, b=255), cast_shadows=False, atmosphere_sun_light=False, forward_shading_priority=0).items():
    rim.set_editor_property(k, v)
spawn(unreal.SkyAtmosphere, "Sky")
sky = spawn(unreal.SkyLight, "SkyLight").get_component_by_class(unreal.SkyLightComponent)
sky.set_mobility(unreal.ComponentMobility.MOVABLE)
sky.set_editor_property("real_time_capture", True)
sky.set_editor_property("intensity", 1.3)
fog = spawn(unreal.ExponentialHeightFog, "Haze", V(0, 0, 0)).get_component_by_class(unreal.ExponentialHeightFogComponent)
for k, v in dict(fog_density=0.018, fog_height_falloff=0.18).items():
    fog.set_editor_property(k, v)
fog.set_volumetric_fog(True)
post = spawn(unreal.PostProcessVolume, "Look")
post.set_editor_property("unbound", True)
s = post.get_editor_property("settings")
for k, v in dict(auto_exposure_method=unreal.AutoExposureMethod.AEM_MANUAL, auto_exposure_bias=0.0, auto_exposure_apply_physical_camera_exposure=False,
                 bloom_intensity=0.35, ambient_occlusion_intensity=0.7, vignette_intensity=0.35, motion_blur_amount=0.0).items():
    try:
        s.set_editor_property("override_" + k, True)
        s.set_editor_property(k, v)
    except Exception as e:
        unreal.log_warning("post: %s" % e)
post.set_editor_property("settings", s)
levels.save_current_level()
unreal.log_warning("ARENA done, %d actors" % len(actors.get_all_level_actors()))

# This game's own tuning, where it should differ from the Godot numbers.
tuning = unreal.load_asset(BASE + "/Data/DA_Tuning")
v = tuning.get_editor_property("values")
v.set_editor_property("bad_leg_drain", 1.5)  # Godot 1.15: a shattered foot has to make it stumble.
tuning.set_editor_property("values", v)
assets.save_loaded_asset(tuning)
unreal.log_warning("TUNING bad_leg_drain %s" % unreal.load_asset(BASE + "/Data/DA_Tuning").get_editor_property("values").get_editor_property("bad_leg_drain"))

# ---------------------------------------------------------------- Blueprints for the designer
def blueprint(name, parent, **values):
    path = BASE + "/Blueprints/" + name
    if assets.does_asset_exist(path):
        bp = unreal.load_asset(path)  # Keep whatever has been set by hand.
    else:
        f = unreal.BlueprintFactory()
        f.set_editor_property("parent_class", parent)
        bp = tools.create_asset(name, BASE + "/Blueprints", unreal.Blueprint, f)
        cdo = unreal.get_default_object(bp.generated_class())
        for k, v in values.items():
            cdo.set_editor_property(k, v)
        assets.save_loaded_asset(bp)
    unreal.log_warning("BLUEPRINT " + name)
    return bp.generated_class()

bear = unreal.load_asset(BASE + "/Data/DA_Bear")
sounds = {n: unreal.load_asset(BASE + "/Audio/S_" + n) for n in ["thud", "smash", "slash", "chomp", "bone", "snap", "grunt", "whoosh", "crack"]}
director = blueprint("BP_FightDirector", unreal.FightDirector, left_animal=bear, right_animal=bear, tuning=tuning, sounds=sounds)
camera = blueprint("BP_FightCamera", unreal.FightCamera)
blueprint("BP_AnimalGameMode", unreal.AnimalGameMode, director_class=director, camera_class=camera)
