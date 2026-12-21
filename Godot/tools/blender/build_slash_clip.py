"""用 Blender 4.x headless 给《冷刃回廊》武士骨架做 3D 动作（拔刀斩 Slash_Released）的试验脚本。

前置：Blender 4.5 LTS 解压在 /home/user/opt/blender（blender 可执行文件）。
用法（在仓库根下）：
  /home/user/opt/blender/blender --background --factory-startup --python Godot/tools/blender/build_slash_clip.py -- \
      --glb-out /tmp/swordsman-slash-3d.glb --save-rig /tmp/swordsman-ik-rig.blend --render-dir /tmp/bl_render

做的事：
 1) 导入 res 里的 swordsman-armed-idle.glb（20 根 FK 骨：root/pelvis/spine/.../hand.R|L/foot.R|L + 武器节点 hand_R/Moonlit）；
 2) 在骨骼上新建 8 根不参与导出的 IK 控制骨（IK_hand.R/IK_elbow.R、IK_foot.L/R、IK_knee.L/R；左臂保持 FK），
    给 forearm.R、shin.L、shin.R 加 IK 约束（chain=2）+ 极向目标；极向角自动穷举校准；
 3) 用与 Godot 版烘焙脚本（tools/bake_swordsman_charge_slash.gd）同一套 KEYS（躯干欧拉 + 右手握点 grip/刀刃角 blade/刃口角 edge/肘极向 pole）
    逐帧摆姿势：躯干用局部轴 FK，右手用「IK 定位手腕 + 解析对齐刀刃朝向」两段求解；脚 IK 目标钉在待机站位（下蹲/前冲由腿自动弯膝）；
 4) 采样 16 帧约束后的骨架姿势 → 反算回局部 basis → 去掉约束与控制骨，写成纯 FK 动作 "Slash_Released"（30fps，0.5s，16 帧）；
 5) 导出 glb（20 骨 + Slash_Released 动画，可被 Godot 直接导入），可选把带 IK 控制骨的 .blend 存下来手工微调；
 6) 可选 --render-dir：用 Workbench 渲染 16 帧灰模预览（headless 无 GPU 也能出图）。

坐标系换算：Blender Z-up ↔ Godot Y-up：godot(x,y,z) = blender(x,-z,y)；角色面朝 Blender -Y（= Godot +Z），左手侧 +X。
"""
import bpy, mathutils, math
from mathutils import Vector, Matrix, Quaternion, Euler

DEFORM = ["root","pelvis","spine","chest","neck","head","hair_tie","scarf_tail",
          "upper_arm.L","forearm.L","hand.L","upper_arm.R","forearm.R","hand.R",
          "thigh.L","shin.L","foot.L","thigh.R","shin.R","foot.R"]
BLADE_LOCAL = Vector((0.0, 0.757, 0.085)).normalized()
EDGE_LOCAL = Vector((0.0, 0.0, -1.0))

# Godot k0 KEYS -> Blender。角度为屏幕角（0=角色前方/屏幕右，90=上，180=身后，270=下），逆袈裟（贴地扫上撩斩）
# grip/blade/edge 可带 *_out（Godot +X = 朝摄像机方向的分量，Blender +X），尾段收势对齐 Armed_Idle 首帧时用。
KEYS = [
	# f0 起手：对齐蓄力尾段（刀藏身后、微沉）
	{"f": 0, "spine": -4.0, "chest_x": -4.0, "chest_y": 8.0, "neck": -2.0, "head": -2.0, "pelvis": [0.015, 0.015],
		"grip": [-0.035, -0.12], "blade": 190.0, "edge": 280.0, "pole": [-0.3, -1.0]},
	# ① 沉身续势：重心往下坐，刀沿身后继续压低（顺时针往下走）
	{"f": 1, "spine": -6.0, "chest_x": -6.0, "chest_y": 10.0, "neck": -2.0, "head": -1.5, "pelvis": [0.004, 0.004],
		"grip": [-0.043, -0.125], "blade": 199.0, "edge": 279.0, "pole": [-0.3, -1.0]},
	{"f": 2, "spine": -8.0, "chest_x": -8.0, "chest_y": 12.0, "neck": -1.5, "head": -1.0, "pelvis": [-0.010, 0.0],
		"grip": [-0.050, -0.118], "blade": 216.0, "edge": 278.0, "pole": [-0.4, -0.95]},
	{"f": 3, "spine": -7.5, "chest_x": -7.5, "chest_y": 11.0, "neck": -1.5, "head": -1.0, "pelvis": [-0.016, 0.002],
		"grip": [-0.046, -0.108], "blade": 240.0, "edge": 276.0, "pole": [-0.5, -0.9]},
	# ② 贴地扫：刀从臀后甩到体侧下方（逆时针绕下半圈），手跟着往前送
	{"f": 4, "spine": -6.0, "chest_x": -6.0, "chest_y": 9.0, "neck": -1.5, "head": -1.0, "pelvis": [-0.020, 0.005],
		"grip": [-0.036, -0.102], "blade": 268.0, "edge": 274.0, "pole": [-0.55, -0.85]},
	{"f": 5, "spine": -3.5, "chest_x": -2.5, "chest_y": 5.0, "neck": -1.0, "head": -0.5, "pelvis": [-0.014, 0.020],
		"grip": [-0.012, -0.106], "blade": 302.0, "edge": 272.0, "pole": [-0.3, -1.0]},
	# ③ f6 上撩斩＝剑气出手帧：刀扫过前下方，躯干由合转开、重心前顶
	{"f": 6, "spine": 1.5, "chest_x": 1.5, "chest_y": -3.0, "neck": 0.0, "head": 0.0, "pelvis": [-0.002, 0.042],
		"grip": [0.038, -0.098], "blade": 340.0, "edge": 270.0, "pole": [0.0, -1.0]},
	{"f": 7, "spine": 5.0, "chest_x": 4.0, "chest_y": -9.0, "neck": 1.0, "head": 1.0, "pelvis": [0.006, 0.058],
		"grip": [0.078, -0.068], "blade": 375.0, "edge": 268.0, "pole": [0.12, -1.0]},
	# ④ 撩到前上方（随挥）→ 定势：身体挺起微后仰
	{"f": 8, "spine": 7.0, "chest_x": 5.0, "chest_y": -13.0, "neck": 1.5, "head": 1.5, "pelvis": [0.012, 0.068],
		"grip": [0.100, -0.020], "blade": 402.0, "edge": 267.0, "pole": [0.12, -0.95]},
	{"f": 9, "spine": 8.0, "chest_x": 5.5, "chest_y": -15.0, "neck": 1.5, "head": 1.5, "pelvis": [0.012, 0.070],
		"grip": [0.098, 0.022], "blade": 420.0, "edge": 266.0, "pole": [0.06, -0.95]},
	{"f": 10, "spine": 7.5, "chest_x": 5.0, "chest_y": -14.0, "neck": 1.2, "head": 1.2, "pelvis": [0.010, 0.066],
		"grip": [0.088, 0.034], "blade": 428.0, "edge": 265.0, "pole": [0.02, -0.95]},
	# ⑤ 收势：刀慢慢放回身体前侧，重心回正，贴近 Armed_Idle 首帧
	{"f": 12, "spine": 5.0, "chest_x": 3.0, "chest_y": -9.0, "neck": 0.5, "head": 0.5, "pelvis": [0.004, 0.048],
		"grip": [0.068, 0.006], "blade": 400.0, "edge": 262.0, "pole": [-0.1, -1.0]},
	{"f": 14, "spine": 2.0, "chest_x": 1.0, "chest_y": -4.0, "neck": -0.5, "head": -0.5, "pelvis": [-0.002, 0.028],
		"grip": [0.046, -0.055], "grip_out": -0.04, "blade": 376.0, "blade_out": -0.05, "edge": 258.0, "pole": [-0.25, -0.95]},
	{"f": 16, "spine": -0.5, "chest_x": -0.5, "chest_y": -1.0, "neck": -1.0, "head": -1.0, "pelvis": [-0.004, 0.010],
		"grip": [0.020, -0.135], "grip_out": -0.10, "blade": 357.0, "blade_out": -0.18, "edge": 253.0, "edge_out": 0.02, "pole": [-0.55, -0.5]},
	# 尾帧 f19：Armed_Idle 首帧（blade 346.52 = -13.48 mod 360，保持单调收刀不回拧）
	{"f": 19, "spine": 0.0, "chest_x": 0.0, "chest_y": 0.0, "neck": 0.0, "head": 0.0, "pelvis": [0.0, 0.0],
		"grip": [-0.0209, -0.1781], "grip_out": -0.1724, "blade": 346.52, "blade_out": -0.355, "edge": 250.2, "edge_out": 0.03, "pole": [-0.95, 0.02]},
]
FRAMES = 20

def lerp_keys(f):
    a_i = 0
    for i in range(len(KEYS) - 1):
        if f >= KEYS[i]["f"]: a_i = i
    b_i = min(a_i + 1, len(KEYS) - 1)
    fa, fb = KEYS[a_i]["f"], KEYS[b_i]["f"]
    t = 0.0 if fb == fa else max(0.0, min(1.0, (f - fa) / (fb - fa)))
    t = t * t * (3 - 2 * t)
    out = {}
    for nm in ["spine", "chest_x", "chest_y", "neck", "head", "blade", "edge", "blade_out", "edge_out", "grip_out"]:
        out[nm] = KEYS[a_i].get(nm, 0.0) + (KEYS[b_i].get(nm, 0.0) - KEYS[a_i].get(nm, 0.0)) * t
    for nm in ["pelvis", "grip", "pole"]:
        out[nm] = [KEYS[a_i][nm][0] + (KEYS[b_i][nm][0] - KEYS[a_i][nm][0]) * t,
                   KEYS[a_i][nm][1] + (KEYS[b_i][nm][1] - KEYS[a_i][nm][1]) * t]
    return out

def import_rig():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=GLB_PATH)
    rig = bpy.data.objects["ColdSteel_Player_Rig"]
    for pb in rig.pose.bones:
        pb.rotation_mode = 'QUATERNION'
    return rig

def load_action(rig, name):
    ad = rig.animation_data or rig.animation_data_create()
    act = bpy.data.actions[name]
    ad.action = act
    if hasattr(ad, "action_slot") and len(act.slots):
        ad.action_slot = act.slots[0]
    return act

def capture_base(rig, action="Armed_Idle", frame=0):
    load_action(rig, action)
    bpy.context.scene.frame_set(frame)
    bpy.context.view_layer.update()
    return {n: rig.pose.bones[n].matrix_basis.copy() for n in DEFORM}

def apply_base(rig, base):
    for n in DEFORM:
        rig.pose.bones[n].matrix_basis = base[n]
    bpy.context.view_layer.update()

def make_ctrl(rig, name, head):
    eb = rig.data.edit_bones
    b = eb.new(name)
    b.head = Vector(head)
    b.tail = Vector(head) + Vector((0, 0, 0.06))
    b.roll = 0.0
    b.use_deform = False
    b.parent = None
    return b

def setup_controls(rig, base):
    """Add IK control bones at idle-frame-0 positions + IK constraints on forearm/shin."""
    bpy.context.view_layer.objects.active = rig
    rig.select_set(True)
    bpy.ops.object.mode_set(mode='POSE')
    apply_base(rig, base)
    bpy.context.view_layer.update()
    pos = {}
    for n in ["upper_arm.R","forearm.R","hand.R","upper_arm.L","forearm.L","hand.L","thigh.L","shin.L","foot.L","thigh.R","shin.R","foot.R"]:
        pos[n] = rig.pose.bones[n].head.copy()
    # armature-space heads (pose) -> convert to armature local (same, identity world)
    bpy.ops.object.mode_set(mode='EDIT')
    make_ctrl(rig, "IK_hand.R", pos["hand.R"])
    make_ctrl(rig, "IK_elbow.R", pos["forearm.R"] + Vector((0, 0.25, 0.0)))
    make_ctrl(rig, "IK_hand.L", pos["hand.L"])
    make_ctrl(rig, "IK_elbow.L", pos["forearm.L"] + Vector((0, 0.25, 0.0)))
    make_ctrl(rig, "IK_foot.L", pos["foot.L"])
    make_ctrl(rig, "IK_knee.L", pos["shin.L"] + Vector((0, -0.30, 0.0)))
    make_ctrl(rig, "IK_foot.R", pos["foot.R"])
    make_ctrl(rig, "IK_knee.R", pos["shin.R"] + Vector((0, -0.30, 0.0)))
    bpy.ops.object.mode_set(mode='OBJECT')
    rig.animation_data.action = None
    for pb in rig.pose.bones:
        pb.rotation_mode = 'QUATERNION'
    # wrist/foot rest heads stored (for conversion world->local offsets)
    def add_ik(bone, target, pole, chain):
        c = rig.pose.bones[bone].constraints.new('IK')
        c.target = rig; c.subtarget = target
        c.chain_count = chain
        c.use_tail = True
        c.pole_target = rig; c.pole_subtarget = pole
        c.pole_angle = 0.0
        c.iterations = 60
        return c
    c1 = add_ik("forearm.R", "IK_hand.R", "IK_elbow.R", 2)
    c2 = add_ik("forearm.L", "IK_hand.L", "IK_elbow.L", 2)
    c3 = add_ik("shin.L", "IK_foot.L", "IK_knee.L", 2)
    c4 = add_ik("shin.R", "IK_foot.R", "IK_knee.R", 2)
    return pos, {"forearm.R": c1, "forearm.L": c2, "shin.L": c3, "shin.R": c4}

def calibrate_pole(rig, base, ctrls, bone, ctrl_pos, ctrl_key):
    c = ctrls[bone]
    best = (None, -1e9)
    pb = rig.pose.bones[bone]
    sfx = bone[-2:]
    up_name = ("upper_arm"+sfx) if bone.startswith("forearm") else ("thigh"+sfx)
    tip_name = ("hand"+sfx) if bone.startswith("forearm") else ("foot"+sfx)
    for ang in range(-180, 180, 15):
        c.pole_angle = math.radians(ang)
        apply_base(rig, base)
        bpy.context.view_layer.update()
        mid = pb.head.copy()
        s = rig.pose.bones[up_name].head.copy()
        e = rig.pose.bones[tip_name].head.copy()
        line = e - s
        if line.length < 1e-6: continue
        axis = line.normalized()
        perp = (mid - s) - axis * (mid - s).dot(axis)
        if perp.length < 1e-6: continue
        pt = rig.pose.bones[ctrl_key].head.copy() - s
        pt = pt - axis * pt.dot(axis)
        score = perp.normalized().dot(pt.normalized())
        if score > best[1]: best = (ang, score, perp.length)
    c.pole_angle = math.radians(best[0])
    print(f"  pole {bone}: angle={best[0]} score={best[1]:.3f} bend={best[2]:.3f}")
    return best[0]

def set_ctrl(rig, name, world_pos):
    pb = rig.pose.bones[name]
    rest_m3 = pb.bone.matrix_local.to_3x3()
    pb.location = rest_m3.inverted() @ (Vector(world_pos) - pb.bone.matrix_local.translation)

def rotate_bone_local(pb, base_basis, axis_xyz, deg):
    q = Quaternion(axis_xyz, math.radians(deg))
    pb.matrix_basis = base_basis @ q.to_matrix().to_4x4()

# ---------- pose solving for KEYS ----------
CENTER = Vector((0.0, -0.08, -0.032))
RIGHT = Vector((0.0, -1.0, 0.0))   # Godot +Z (character forward / screen right for k0)
UP = Vector((0.0, 0.0, 1.0))       # Godot +Y
DEPTH = Vector((1.0, 0.0, 0.0))    # Godot +X（远离摄像机为正；负值朝摄像机，Armed_Idle 的刀尖朝镜头一侧）
V0 = None  # (weapon - wrist) at rest pose, set by setup solver

def post_rot(pb, axis, deg):
    q = Quaternion(axis, math.radians(deg))
    m = pb.matrix_basis.copy()
    loc = m.translation.copy()
    r = m.to_quaternion() @ q
    nm = r.to_matrix().to_4x4(); nm.translation = loc
    pb.matrix_basis = nm

def set_root_offset(rig, base, delta_world):
    pb = rig.pose.bones["root"]
    b = base["root"]
    loc = b.translation.copy()
    rest_m3 = pb.bone.matrix_local.to_3x3()
    loc = loc + rest_m3.inverted() @ Vector(delta_world)
    m = b.copy(); m.translation = loc
    pb.matrix_basis = m

def align_hand(rig, moonlit, a_dir, e_dir):
    mw = moonlit.matrix_world
    M3 = mw.to_3x3()
    blade = (M3 @ BLADE_LOCAL).normalized()
    edge = (M3 @ EDGE_LOCAL)
    eo = (edge - blade * edge.dot(blade)).normalized()
    f_cur = Matrix((blade, eo, blade.cross(eo))).transposed()
    a = a_dir.normalized()
    ee = e_dir - a * e_dir.dot(a)
    if ee.length < 0.01: ee = UP - a * UP.dot(a)
    ee = ee.normalized()
    f_tgt = Matrix((a, ee, a.cross(ee))).transposed()
    R = (f_tgt @ f_cur.transposed()).to_4x4()
    pb = rig.pose.bones["hand.R"]
    M = pb.matrix.copy()
    w = M.translation.copy()
    pb.matrix = Matrix.Translation(w) @ R @ Matrix.Translation(-w) @ M
    return R.to_3x3()

def apply_key(rig, base, moonlit, k, verbose=False):
    apply_base(rig, base)
    # torso chain (local axes of spine/chest/neck/head are world-aligned: X=+X, Y=+Z(up), Z=-Y(forward))
    post_rot(rig.pose.bones["spine"], (1,0,0), -k["spine"])
    post_rot(rig.pose.bones["chest"], (1,0,0), -k["chest_x"])
    post_rot(rig.pose.bones["chest"], (0,1,0), k["chest_y"])
    post_rot(rig.pose.bones["neck"], (1,0,0), -k["neck"])
    post_rot(rig.pose.bones["head"], (1,0,0), -k["head"])
    # pelvis (root) offset: [dy up, dz forward]
    set_root_offset(rig, base, UP * k["pelvis"][0] + RIGHT * k["pelvis"][1])
    bpy.context.view_layer.update()
    # arm targets
    sx, sy = k["grip"]
    grip = CENTER + RIGHT * sx + UP * sy + DEPTH * k.get("grip_out", 0.0)
    bdeg = math.radians(k["blade"]); edeg = math.radians(k["edge"])
    a = RIGHT * math.cos(bdeg) + UP * math.sin(bdeg) + DEPTH * k.get("blade_out", 0.0)
    e = RIGHT * math.cos(edeg) + UP * math.sin(edeg) + DEPTH * k.get("edge_out", 0.0)
    px, py = k["pole"]
    p = (RIGHT * px + UP * py)
    shoulder = rig.pose.bones["upper_arm.R"].head.copy()
    set_ctrl(rig, "IK_elbow.R", shoulder + p.normalized() * 0.7)
    # wrist target iteration
    wrist = grip.copy()
    for _ in range(5):
        set_ctrl(rig, "IK_hand.R", wrist)
        bpy.context.view_layer.update()
        R = align_hand(rig, moonlit, a, e)
        bpy.context.view_layer.update()
        ww = moonlit.matrix_world.translation.copy()
        wh = rig.pose.bones["hand.R"].head.copy()
        err = (grip - ww).length
        if verbose: print("   wrist iter wrist", [round(v,3) for v in wrist], "weapon", [round(v,3) for v in ww], "grip", [round(v,3) for v in grip], "err", round(err,4))
        wrist = wh + (grip - ww)
        if err < 0.002: break
    # final solve & align
    set_ctrl(rig, "IK_hand.R", wrist); bpy.context.view_layer.update()
    align_hand(rig, moonlit, a, e); bpy.context.view_layer.update()
    return {"wrist_target": wrist.copy(), "grip": grip, "a": a, "e": e}

# ---------- render helpers ----------
def setup_render(scene, res=320, ortho=2.733):
    scene.render.engine = 'BLENDER_WORKBENCH'
    scene.display.shading.light = 'STUDIO'
    scene.display.shading.color_type = 'MATERIAL'
    scene.display.shading.show_cavity = True
    scene.display.shading.show_shadows = False
    scene.display.shading.show_object_outline = False
    scene.render.resolution_x = res; scene.render.resolution_y = res; scene.render.resolution_percentage = 100
    scene.render.fps = 30
    scene.render.film_transparent = False
    scene.view_settings.view_transform = 'Standard'
    wm = bpy.data.worlds.new("W"); scene.world = wm; wm.color = (0.06, 0.11, 0.09)
    cam = bpy.data.cameras.new("cam"); cam.type = 'ORTHO'; cam.ortho_scale = ortho
    co = bpy.data.objects.new("cam", cam); scene.collection.objects.link(co); scene.camera = co
    return co

def aim_cam(co, pos_godot, target_godot):
    """pos/target given in Godot (Y-up) coords -> Blender (x,-z,y)."""
    def to_b(v): return Vector((v[0], -v[2], v[1]))
    co.location = to_b(pos_godot)
    d = to_b(target_godot) - co.location
    co.rotation_euler = d.to_track_quat('-Z', 'Y').to_euler()


# ======================= main =======================
import os, sys
_here = os.path.dirname(os.path.abspath(__file__))
GLB_PATH = os.path.normpath(os.path.join(_here, "..", "..", "assets", "swordsman-armed-idle.glb"))

def parse_args():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    opt = {"glb_out": "/tmp/swordsman-slash-3d.glb", "save_rig": "", "render_dir": ""}
    m = {"--glb-out": "glb_out", "--save-rig": "save_rig", "--render-dir": "render_dir"}
    i = 0
    while i < len(argv):
        a = argv[i]
        for k, v in m.items():
            if a == k and i + 1 < len(argv): opt[v] = argv[i + 1]; i += 1
            elif a.startswith(k + "="): opt[v] = a[len(k) + 1:]
        i += 1
    return opt

def author(rig, base, moonlit, scene):
    """逐帧摆姿势并写入带 IK 控制骨的源动作 Slash_IK。"""
    act = bpy.data.actions.new("Slash_IK")
    ad = rig.animation_data
    ad.action = act
    slot = act.slots.new(id_type='OBJECT', name="Rig"); ad.action_slot = slot
    KEYED = ["root", "spine", "chest", "neck", "head", "hand.R",
             "IK_hand.R", "IK_elbow.R", "IK_foot.L", "IK_knee.L", "IK_foot.R", "IK_knee.R"]
    for f in range(FRAMES):
        scene.frame_set(f)
        apply_key(rig, base, moonlit, lerp_keys(f))
        bpy.context.view_layer.update()
        for n in KEYED:
            pb = rig.pose.bones[n]
            pb.keyframe_insert("location", frame=f)
            pb.keyframe_insert("rotation_quaternion", frame=f)
    return act

def bake_fk(rig, scene):
    """采样约束后的姿势 -> 去掉 IK/控制骨 -> 写纯 FK 动作 Slash_Released（返回每帧武器位置/刀刃误差日志）。"""
    baked = []
    for f in range(FRAMES):
        scene.frame_set(f); bpy.context.view_layer.update()
        pose = {n: rig.pose.bones[n].matrix.copy() for n in DEFORM}
        fb = {}
        for n in DEFORM:
            b = rig.data.bones[n]
            expect = (pose[b.parent.name] @ (b.parent.matrix_local.inverted() @ b.matrix_local)) if b.parent else b.matrix_local
            fb[n] = expect.inverted() @ pose[n]
        baked.append(fb)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode='POSE')
    for pb in rig.pose.bones:
        for c in list(pb.constraints): pb.constraints.remove(c)
    bpy.ops.object.mode_set(mode='EDIT')
    eb = rig.data.edit_bones
    for b in list(eb):
        if b.name.startswith("IK_"): eb.remove(b)
    bpy.ops.object.mode_set(mode='OBJECT')
    rig.animation_data.action = None
    act = bpy.data.actions.new("Slash_Released")
    rig.animation_data.action = act
    slot = act.slots.new(id_type='OBJECT', name="Rig"); rig.animation_data.action_slot = slot
    for pb in rig.pose.bones: pb.rotation_mode = 'QUATERNION'
    for f in range(FRAMES):
        for n in DEFORM:
            pb = rig.pose.bones[n]
            loc, rot, sca = baked[f][n].decompose()
            pb.location = loc; pb.rotation_quaternion = rot; pb.scale = (1, 1, 1)
        for n in DEFORM:
            pb = rig.pose.bones[n]
            pb.keyframe_insert("location", frame=f); pb.keyframe_insert("rotation_quaternion", frame=f); pb.keyframe_insert("scale", frame=f)
    scene.frame_start = 0; scene.frame_end = FRAMES - 1; scene.render.fps = 30
    moonlit = bpy.data.objects["Moonlit"]
    for f in range(FRAMES):
        scene.frame_set(f); bpy.context.view_layer.update()
        mw = moonlit.matrix_world
        blade = (mw.to_3x3() @ BLADE_LOCAL).normalized()
        kk = lerp_keys(f)
        a = (RIGHT * math.cos(math.radians(kk["blade"])) + UP * math.sin(math.radians(kk["blade"])) + DEPTH * kk.get("blade_out", 0.0)).normalized()
        print(f"  FK f{f:02d} weapon={[round(v,3) for v in mw.translation]} blade_err={math.degrees(blade.angle(a)):.2f}deg")
    return act

def export_glb(rig, path):
    for o in bpy.data.objects: o.select_set(False)
    for n in ["ColdSteel_Player_Rig", "Mesh_0", "Moonlit"]:
        bpy.data.objects[n].select_set(True)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', use_selection=True, export_animations=True,
        export_animation_mode='ACTIVE_ACTIONS', export_force_sampling=True, export_apply=False, export_yup=True)
    # ACTIVE_ACTIONS 导出的动画名固定叫 "Animation"，改写成 "Slash_Released"
    import json, struct
    d = open(path, "rb").read()
    magic, ver, _ = struct.unpack("<4sII", d[:12])
    clen, _ = struct.unpack("<II", d[12:20])
    js = json.loads(d[20:20 + clen]); rest = d[20 + clen:]
    for a in js.get("animations", []):
        if a.get("name") == "Animation": a["name"] = "Slash_Released"
    nj = json.dumps(js, separators=(",", ":")).encode(); nj += b" " * ((4 - len(nj) % 4) % 4)
    open(path, "wb").write(struct.pack("<4sII", magic, ver, 20 + len(nj) + len(rest)) + struct.pack("<II", len(nj), 0x4E4F534A) + nj + rest)
    print("EXPORTED", path, os.path.getsize(path))

def render_preview(scene, outdir, res=420, ortho=1.95):
    os.makedirs(outdir, exist_ok=True)
    bpy.data.objects["Mesh_0"].color = (0.62, 0.68, 0.82, 1.0)
    bpy.data.objects["Moonlit"].color = (0.55, 0.82, 1.0, 1.0)
    cam = setup_render(scene, res=res, ortho=ortho)
    scene.display.shading.color_type = 'OBJECT'
    scene.display.shading.show_cavity = True
    target = Vector((-0.02, -0.08, 0.04))
    cam.location = target + Vector((-4.0, 0.0, 0.72))
    cam.rotation_euler = (target - cam.location).to_track_quat('-Z', 'Y').to_euler()
    for f in range(FRAMES):
        scene.frame_set(f); bpy.context.view_layer.update()
        scene.render.filepath = os.path.join(outdir, f"f_{f:02d}.png")
        bpy.ops.render.render(write_still=True)
    print("RENDERED", outdir)

def main():
    opt = parse_args()
    rig = import_rig()
    base = capture_base(rig)
    pos, ctrls = setup_controls(rig, base)
    rig.pose.bones["forearm.L"].constraints.remove(ctrls["forearm.L"])   # 左臂保持 FK
    for bone, key in [("forearm.R", "IK_elbow.R"), ("shin.L", "IK_knee.L"), ("shin.R", "IK_knee.R")]:
        calibrate_pole(rig, base, ctrls, bone, pos, key)
    moonlit = bpy.data.objects["Moonlit"]
    scene = bpy.context.scene
    author(rig, base, moonlit, scene)
    if opt["save_rig"]:
        bpy.ops.wm.save_as_mainfile(filepath=opt["save_rig"]); print("SAVED_RIG", opt["save_rig"])
    bake_fk(rig, scene)
    export_glb(rig, opt["glb_out"])
    if opt["render_dir"]:
        render_preview(scene, opt["render_dir"])

main()
