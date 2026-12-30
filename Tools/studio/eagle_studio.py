"""Pictures of the eagle in the editor, with its wings where we want them: a studio of its own, no fight.
Run: SHOTS=open_top,open_under,fold_side bash Tools/ue.sh -run=pythonscript -script=.../Tools/eagle_studio.py -AllowCommandletRendering
Writes Saved/Shots/<LABEL>_<shot>.png"""
import unreal, os, math
BASE = "/Game/AnimalDeathmatch"
ROOT = unreal.Paths.convert_relative_path_to_full(unreal.Paths.project_dir())
LABEL = os.environ.get("LABEL", "studio")
V, R = unreal.Vector, unreal.Rotator
lib, mel = unreal.MathLibrary, unreal.MaterialEditingLibrary
les = unreal.get_editor_subsystem(unreal.LevelEditorSubsystem)
for v in ("Editor.AsyncTextureCompilation 0", "Editor.AsyncSkinnedAssetCompilation 0", "Editor.AsyncAssetCompilation 0"):
    unreal.SystemLibrary.execute_console_command(None, v)
les.new_level("/Temp/EagleStudio")
act = unreal.get_editor_subsystem(unreal.EditorActorSubsystem)
world = unreal.get_editor_subsystem(unreal.UnrealEditorSubsystem).get_editor_world()

def spawn(cls, at, rot=None):
    return act.spawn_actor_from_class(cls, at, rot or R(0, 0, 0))

sun = spawn(unreal.DirectionalLight, V(0, 0, 500), R(roll=0, pitch=-42, yaw=-125))
c = sun.light_component; c.set_mobility(unreal.ComponentMobility.MOVABLE); c.set_intensity(6.0); c.set_light_color(unreal.LinearColor(1.0, 0.95, 0.86)); c.set_editor_property("atmosphere_sun_light", True)
spawn(unreal.SkyAtmosphere, V(0, 0, 0))
unreal.SystemLibrary.execute_console_command(world, "r.TextureStreaming 0")
for yaw, much in ((60, 1.2), (170, 0.9), (-20, 0.8)): # Fill, and light from below so that undersides can be read.
    f = spawn(unreal.DirectionalLight, V(0, 0, 500), R(roll=0, pitch=-10 if yaw != 170 else 50, yaw=yaw)); c = f.light_component; c.set_mobility(unreal.ComponentMobility.MOVABLE); c.set_intensity(much); c.set_cast_shadows(False); c.set_light_color(unreal.LinearColor(0.75, 0.86, 1.0)); c.set_editor_property("atmosphere_sun_light", False)
sky = spawn(unreal.SkyLight, V(0, 0, 300)); c = sky.light_component; c.set_mobility(unreal.ComponentMobility.MOVABLE); c.set_editor_property("source_type", unreal.SkyLightSourceType.SLS_SPECIFIED_CUBEMAP); c.set_cubemap(unreal.load_asset("/Engine/MapTemplates/Sky/DaylightAmbientCubemap")); c.set_intensity(1.0)
floor = spawn(unreal.StaticMeshActor, V(0, 0, 0)); floor.static_mesh_component.set_static_mesh(unreal.load_asset("/Engine/BasicShapes/Plane")); floor.set_actor_scale3d(V(60, 60, 1))
floor.static_mesh_component.set_material(0, unreal.load_asset("/Engine/BasicShapes/BasicShapeMaterial")); floor.static_mesh_component.create_dynamic_material_instance(0).set_vector_parameter_value("Color", unreal.LinearColor(0.16, 0.14, 0.10, 1))

DIR = BASE + "/Characters/Eagle/"
host = spawn(unreal.Actor, V(0, 0, 0))
sub = unreal.get_engine_subsystem(unreal.SubobjectDataSubsystem)
PARTS = {}
for name in ("SK_Eagle", "SK_Eagle_Fur", "SK_Eagle_Feathers", "SK_Eagle_Bones"):
    a = spawn(unreal.Actor, V(0, 0, 0))
    root = sub.k2_gather_subobject_data_for_instance(a)[0]
    h, why = sub.add_new_subobject(unreal.AddNewSubobjectParams(parent_handle=root, new_class=unreal.PoseableMeshComponent, blueprint_context=None))
    comp = a.get_components_by_class(unreal.PoseableMeshComponent)[0]
    comp.set_skinned_asset_and_update(unreal.load_asset("%s%s/SkeletalMeshes/%s" % (DIR, name, name)))
    comp.set_editor_property("bounds_scale", 4.05)
    if name.endswith("Fur"): comp.set_cast_shadow(False)
    if name.endswith("Bones"): comp.set_visibility(False)
    PARTS[name] = comp
main = PARTS["SK_Eagle"]
for n in ("BC", "N", "ORM", "Masks"):
    unreal.load_asset("%s/Textures/Eagle/T_Eagle_%s" % (BASE, n)).set_editor_property("never_stream", True)
sms = unreal.get_editor_subsystem(unreal.SkeletalMeshEditorSubsystem)
unreal.log_warning("BONE uv channels %s, corners %s" % ([sms.get_num_uv_channels(PARTS[k].get_editor_property("skinned_asset"), 0) for k in PARTS] if hasattr(sms, "get_num_uv_channels") else "?", [sms.get_num_verts(PARTS[k].get_editor_property("skinned_asset"), 0) for k in PARTS]))
CS = unreal.BoneSpaces.COMPONENT_SPACE
NAMES = [str(main.get_bone_name(i)) for i in range(main.get_num_bones())]
REST = {n: main.get_bone_transform_by_name(n, CS) for n in NAMES}
PARENT = {n: str(main.get_parent_bone(n)) for n in NAMES}
if os.environ.get("DBG"):
    m = unreal.AssetToolsHelpers.get_asset_tools().create_asset("M_Dbg%d" % os.getpid(), "/Game/Debug", unreal.Material, unreal.MaterialFactoryNew())
    m.set_editor_property("used_with_skeletal_mesh", True); m.set_editor_property("two_sided", True); m.set_editor_property("shading_model", unreal.MaterialShadingModel.MSM_UNLIT)
    c = mel.create_material_expression(m, unreal.MaterialExpressionCustom, 0, 0); rows = []
    c.set_editor_property("output_type", unreal.CustomMaterialOutputType.CMOT_FLOAT3)
    for k in ("T", "N", "U0", "U1", "U2", "U3"):
        r = unreal.CustomInput(); r.set_editor_property("input_name", k); rows.append(r)
    c.set_editor_property("inputs", rows); c.set_editor_property("code", os.environ["DBG"])
    mel.connect_material_expressions(mel.create_material_expression(m, unreal.MaterialExpressionVertexTangentWS, -300, 0), "", c, "T")
    mel.connect_material_expressions(mel.create_material_expression(m, unreal.MaterialExpressionVertexNormalWS, -300, 0), "", c, "N")
    for i in range(4):
        u = mel.create_material_expression(m, unreal.MaterialExpressionTextureCoordinate, -300, 100 * i); u.set_editor_property("coordinate_index", i)
        mel.connect_material_expressions(u, "", c, "U%d" % i)
    mel.connect_material_property(c, "", unreal.MaterialProperty.MP_EMISSIVE_COLOR); mel.recompile_material(m)
    PARTS["SK_Eagle_Feathers"].set_material(0, m)
quills = PARTS["SK_Eagle_Feathers"].create_dynamic_material_instance(0)

X, Y, Z = V(1, 0, 0), V(0, 1, 0), V(0, 0, 1)
def set_wings(up, fa_up, sweep, turns, lift):
    """Everything by its parent, then the arms put straight where a flying wing has them."""
    now = {}
    order = NAMES
    for n in order:
        p = PARENT[n]
        t = REST[n]
        if p in now:
            t = lib.compose_transforms(lib.compose_transforms(REST[n], lib.invert_transform(REST[p])), now[p])
        for axis, deg in turns.get(n, []):
            q = lib.rotator_from_axis_and_angle(axis, deg)
            t = unreal.Transform(t.translation, lib.compose_rotators(t.rotation.rotator(), q), t.scale3d)
        for side, s in (("r", 1), ("l", -1)):
            if up is not None and n in ("upper_arm_" + side, "forearm_" + side):
                rest = {"upper_arm_r": 44, "upper_arm_l": 40, "forearm_r": -24, "forearm_l": -26}[n]
                a = up if n.startswith("upper") else fa_up
                back = 0.0 if n.startswith("upper") else sweep
                # Mesh faces +Y: turning about X by +rest lifts what the spec leaned; then out about Y; then swept about Z.
                q = lib.rotator_from_axis_and_angle(X, SIGN * rest)
                q = lib.compose_rotators(q, lib.rotator_from_axis_and_angle(Y, OUTS * s * (90 + a)))
                q = lib.compose_rotators(q, lib.rotator_from_axis_and_angle(Z, s * back))
                t = unreal.Transform(t.translation, lib.compose_rotators(REST[n].rotation.rotator(), q), t.scale3d)
        now[n] = t
    for comp in PARTS.values():
        for n in NAMES:
            t = now[n]
            comp.set_bone_transform_by_name(n, unreal.Transform(V(t.translation.x, t.translation.y, t.translation.z + lift), t.rotation.rotator(), t.scale3d), CS)
    global flip
    flip = not flip
    for comp in PARTS.values(): # Nothing ticks in here; registering a part anew makes it take its pose.
        comp.set_editor_property("bounds_scale", 4.0 if flip else 4.1)
    for side in "rl" if os.environ.get("BONES") else "":
        for n in ("upper_arm_", "forearm_", "hand_"):
            unreal.log_warning("BONE %s%s %s" % (n, side, now[n + side].translation))
flip = False
SIGN, OUTS = float(os.environ.get("SIGN", "1")), float(os.environ.get("OUTS", "1"))

# The stand-in blood map is opaque, which the skin reads as a swelling: give it an empty one, as a fight does.
none = unreal.RenderingLibrary.create_render_target2d(world, 8, 8, unreal.TextureRenderTargetFormat.RTF_RGBA8, unreal.LinearColor(0, 0, 0, 0))
unreal.RenderingLibrary.clear_render_target2d(world, none, unreal.LinearColor(0, 0, 0, 0))
for comp in PARTS.values():
    for i in range(comp.get_num_materials()):
        m = quills if comp == PARTS["SK_Eagle_Feathers"] else comp.create_dynamic_material_instance(i)
        m.set_texture_parameter_value("Soak", none)


if os.environ.get("SOAKED"): # "r,g,b,a": blood, bruise, torn, swelling, everywhere at once
    unreal.RenderingLibrary.clear_render_target2d(world, none, unreal.LinearColor(*[float(v) for v in os.environ["SOAKED"].split(",")]))
if os.environ.get("WET"):
    unreal.MaterialLibrary.set_scalar_parameter_value(world, unreal.load_asset(BASE + "/Materials/MPC_Weather"), "Wetness", float(os.environ["WET"]))
if os.environ.get("XRAY"): # "x,y,z,radius,role"
    x = [float(v) for v in os.environ["XRAY"].split(",")]
    unreal.MaterialLibrary.set_vector_parameter_value(world, unreal.load_asset(BASE + "/Materials/MPC_Fight"), "XrayAt", unreal.LinearColor(*x[:4]))
    for comp in PARTS.values():
        for i in range(comp.get_num_materials()):
            comp.get_material(i).set_scalar_parameter_value("XrayRole", x[4])
    PARTS["SK_Eagle_Bones"].set_visibility(True)

def wings(fold_l, fold_r, tail, bend=(0, 0)):
    quills.set_vector_parameter_value("WingL", unreal.LinearColor(0, 0, 0, fold_l))
    quills.set_vector_parameter_value("WingR", unreal.LinearColor(0, 0, 0, fold_r))
    quills.set_vector_parameter_value("WingBend", unreal.LinearColor(bend[0], bend[1], 0, 0))
    quills.set_scalar_parameter_value("TailFan", tail)

W, H = 1600, 1000
rt = unreal.RenderingLibrary.create_render_target2d(world, W, H, unreal.TextureRenderTargetFormat.RTF_RGBA8_SRGB)
cam = spawn(unreal.SceneCapture2D, V(0, 0, 0)); cap = cam.capture_component2d
cap.set_editor_property("texture_target", rt); cap.set_editor_property("capture_source", unreal.SceneCaptureSource.SCS_FINAL_COLOR_LDR)
cap.set_editor_property("capture_every_frame", False); cap.set_editor_property("capture_on_movement", False); cap.set_editor_property("always_persist_rendering_state", True)
pp = cap.get_editor_property("post_process_settings")
for k, v in dict(override_auto_exposure_method=True, auto_exposure_method=unreal.AutoExposureMethod.AEM_MANUAL, override_auto_exposure_apply_physical_camera_exposure=True, auto_exposure_apply_physical_camera_exposure=False, override_auto_exposure_bias=True, auto_exposure_bias=float(os.environ.get("EV", "-0.6")), override_motion_blur_amount=True, motion_blur_amount=0.0).items():
    pp.set_editor_property(k, v)
cap.set_editor_property("post_process_settings", pp)

# Everything here is seen in mesh space: it faces +Y, its right is -X.
SHOTS = {
    "open_top": ("open", V(-60, -330, 520), V(0, 0, 160), 62), "open_under": ("open", V(-120, 330, 20), V(0, 0, 200), 78), "open_front": ("open", V(-160, 560, 230), V(0, 0, 170), 55),
    "open_side": ("open", V(-640, 120, 260), V(0, 0, 170), 45), "strike": ("strike", V(-420, 420, 190), V(0, 0, 190), 58), "half": ("half", V(-300, -420, 420), V(0, 0, 170), 55),
    "fold_side": ("stand", V(-430, 20, 95), V(0, 0, 72), 36), "fold_front": ("stand", V(-240, 330, 120), V(0, 0, 75), 36), "fold_back": ("stand", V(-250, -330, 210), V(0, -10, 70), 38), "fold_top": ("stand", V(-10, -40, 480), V(0, 0, 60), 36),
    "face": ("stand", V(-135, 180, 142), V(0, 92, 122), 24), "face_side": ("stand", V(-200, 92, 128), V(0, 92, 122), 22), "face_front": ("stand", V(-20, 300, 124), V(0, 90, 120), 18), "feet": ("stand", V(-130, 130, 50), V(-8, 30, 14), 30),
    "below": ("open", V(0, 40, 6), V(0, 10, 200), 96), "above": ("open", V(0, -60, 640), V(0, 0, 150), 52),
    "shoulder": ("open", V(-150, 120, 215), V(-25, 45, 165), 40), "armpit": ("open", V(-140, 110, 90), V(-25, 45, 160), 40), "shoulder_up": ("strike", V(-160, 60, 130), V(-15, 45, 175), 42), "back": ("open", V(-60, -150, 260), V(0, 20, 160), 40),
    "bones_side": ("bones", V(-430, 20, 95), V(0, 0, 72), 36), "bones_face": ("bones", V(-135, 180, 142), V(0, 92, 122), 24),
    "one": ("one", V(-60, -420, 430), V(0, 0, 170), 58),
    "wing_close": ("open", V(-190, -170, 330), V(-130, -20, 160), 45), "under_close": ("open", V(-170, 60, 20), V(-120, -10, 170), 60),
}
last = None
if os.environ.get("BARE"): PARTS["SK_Eagle_Fur"].set_visibility(False); PARTS["SK_Eagle_Feathers"].set_visibility(os.environ["BARE"] != "2")
wanted = os.environ.get("SHOTS", "open_top,open_under,fold_side,fold_front").split(",")
for name in wanted:
    kind, at, to, fov = SHOTS[name]
    if kind != last:
        legs = {"thigh_r": [(X, float(os.environ.get("LEG", "-40")))], "thigh_l": [(X, float(os.environ.get("LEG", "-40")))]}
        PARTS["SK_Eagle_Bones"].set_visibility(kind == "bones" or bool(os.environ.get("XRAY")))
        if kind == "bones":
            for k in ("SK_Eagle", "SK_Eagle_Fur", "SK_Eagle_Feathers"): PARTS[k].set_visibility(False)
            PARTS["SK_Eagle_Bones"].set_material(0, unreal.load_asset("/Engine/BasicShapes/BasicShapeMaterial"))
        if kind in ("stand", "bones"):
            set_wings(None, 0, 0, {}, 0); wings(1, 1, 0.12)
        elif kind == "open":
            set_wings(4, 9, 6, legs, 70); wings(0, 0, 1.0, (10, 10))
        elif kind == "one":
            set_wings(4, 9, 6, legs, 70); wings(1, 0, 0.0, (0, 45))
        elif kind == "half":
            set_wings(4, 4, 30, legs, 70); wings(0.5, 0.5, 0.5)
        else:
            set_wings(38, 48, 10, legs, 80); wings(0, 0, 1.0, (22, 22))
        last = kind
    cam.set_actor_location_and_rotation(at, lib.find_look_at_rotation(at, to), False, True)
    cap.set_editor_property("fov_angle", fov)
    for i in range(int(os.environ.get("FRAMES", "12"))):
        cap.capture_scene()
    unreal.RenderingLibrary.export_render_target(world, rt, os.path.join(ROOT, "Saved", "Shots"), "%s_%s.png" % (LABEL, name))
    unreal.log_warning("SHOT " + name)
