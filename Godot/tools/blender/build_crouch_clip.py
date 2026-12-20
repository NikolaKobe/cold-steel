"""用 Blender 4.x headless 给《冷刃回廊》武士骨架做 3D 动作「低伏潜行/下蹲撑地 Crouch_Sneak」试验脚本。

参考：用户给的 UAL 风格 12 关键帧拆解图第 4 行（0.00s~1.57s，48 帧 @30fps）：
  f0      站姿（Armed_Idle）
  f4      骤然沉身下蹲，上身拱背前倾，双臂收在身前护住重心
  f9      蹲到最低，身体折叠，左手向下探到地面撑住，右手持刀自前向上抡起绕到身侧
  f13~30  低伏潜行定势：左腿在前屈膝踏平，右膝跪低在后、脚跟离地；上身前倾 ~42°，头抬起看前；
          左手撑地（指尖抓地），右手刀收到肩后蓄势（肘高抬）。f13~f30 保持并带轻微呼吸起伏
  f34     起身：抬头挺胸，左臂向前摆出，刀从肩后划过头顶到前方
  f38~43  继续起身，右臂持刀落回身侧，左手收回
  f47     回到站姿（Armed_Idle 首帧，可循环）
"""
import bpy, math, os, sys
from mathutils import Vector, Matrix, Quaternion

DEFORM = ["root","pelvis","spine","chest","neck","head","hair_tie","scarf_tail",
          "upper_arm.L","forearm.L","hand.L","upper_arm.R","forearm.R","hand.R",
          "thigh.L","shin.L","foot.L","thigh.R","shin.R","foot.R"]
BLADE_LOCAL = Vector((0.0, 0.757, 0.085)).normalized()
EDGE_LOCAL = Vector((0.0, 0.0, -1.0))
# ---- 手腕可动性修正（v4，方案 A）----
# 1) 肘部自动环绕：IK 只决定「肘在肩-腕轴上的哪个方向」，在肘部有自由度时把肘转到前臂尽量顺着手的朝向
# 2) 前臂扭转分配：手腕相对前臂的扭转超过阈值时，把扭转量转给 forearm.R（绕自身轴 roll，腕点/刀朝向不动）
AUTO_WRIST = True
POLE_BLEND = 1.0          # 1.0 = 完全用「顺手腕」的肘方向；0 = 保持作者 KEY 里的 pole
ROLL_MAX   = 85.0         # 前臂最多分担的扭转角（度）
DEBUG = "--debug" in sys.argv

def K(f, spine, cx, cy, neck, head, pel, grip, gout, blade, bout, edge, eo, pole, lh, lpol, fl, fr, fpl=0.0, fpr=0.0):
    return {"f": f, "spine": spine, "cx": cx, "cy": cy, "neck": neck, "head": head,
            "pel": pel, "grip": grip, "gout": gout, "blade": blade, "bout": bout,
            "edge": edge, "eout": eo, "pole": pole, "lh": lh, "lpol": lpol, "fl": fl, "fr": fr,
            "fpl": fpl, "fpr": fpr}

KEYS = [
    # K(f, spine, cx, cy, neck, head, pel[up,fwd], grip[sx,sy], gout, blade, bout, edge, eout, pole, lh[lx,ly,lo], lpol, fl[fwd,lift], fr[fwd,lift], fpl 左脚掌俯仰, fpr 右脚掌俯仰)
    # 脚掌俯仰：0 = 与站姿一样的平踏（世界朝向恒定，不随小腿歪）；正值 = 脚尖向下压（跪姿脚跟离地、脚背着地）
    # ---- f0 站姿 ----
    K(0,   0,  0,   0, 0, 0, [ 0.000, 0.000], [-0.0209,-0.1781], -0.1724, 346.52, -0.355, 250.2, 0.03, [-0.95, 0.02], [-0.018,-0.154,0.178], [ 0.80,-0.45], [0.000,0.000], [ 0.000,0.000], 0, 0),
    # ---- f4 骤然沉身：拱背前倾，右手刀平举到身前，左手前伸护住；右脚跟开始离地 ----
    K(4, -16,-12,  0, 12, 10, [-0.070, 0.010], [ 0.070,-0.090], -0.140,   8.0, -0.30, 278.0, 0.03, [-0.50,-0.85], [ 0.085,-0.085,0.120], [-0.20,-0.95], [0.020,0.000], [-0.018,0.010], 0, 35),
    # ---- f9 蹲到最低折叠：左手撑地，右手持刀上抡到身侧（刀竖指上），右膝下沉 ----
    K(9, -30,-28,  0, 14, 12, [-0.150, 0.035], [ 0.005,-0.025], -0.255,  82.0, -0.32, 352.0, 0.03, [-0.80, 0.55], [ 0.020,-0.190,0.150], [-0.80, 0.30], [0.055,0.000], [-0.062,0.030], 0, 70),
    # ---- f13 低伏定势：左腿前弓踏平、右膝跪低，左手撑地，刀收肩后（刀尖指向后上）----
    K(13,-20,-17, -6, 21, 21, [-0.155, 0.030], [-0.035, 0.080], -0.135, 155.0, -0.35,  65.0, 0.03, [-0.55, 0.80], [ 0.020,-0.176,0.150], [-0.75, 0.35], [0.070,0.000], [-0.108,0.055], 0, 95),
    # ---- f17~f30 定势保持：轻微呼吸起伏 ----
    K(17,-21,-18, -7, 23, 23, [-0.158, 0.034], [-0.032, 0.078], -0.132, 153.0, -0.35,  63.0, 0.03, [-0.55, 0.80], [ 0.020,-0.179,0.151], [-0.75, 0.35], [0.070,0.000], [-0.108,0.055], 0, 95),
    K(21,-20,-17, -6, 21, 21, [-0.154, 0.030], [-0.036, 0.083], -0.136, 158.0, -0.35,  68.0, 0.03, [-0.55, 0.80], [ 0.021,-0.177,0.149], [-0.75, 0.35], [0.070,0.000], [-0.108,0.055], 0, 95),
    K(26,-20,-17, -6, 21, 21, [-0.157, 0.033], [-0.034, 0.080], -0.134, 155.0, -0.35,  65.0, 0.03, [-0.55, 0.80], [ 0.020,-0.179,0.150], [-0.75, 0.35], [0.070,0.000], [-0.108,0.055], 0, 95),
    K(30,-19,-16, -5, 20, 20, [-0.152, 0.030], [-0.030, 0.078], -0.140, 152.0, -0.35,  62.0, 0.03, [-0.55, 0.80], [ 0.020,-0.179,0.150], [-0.75, 0.35], [0.070,0.000], [-0.108,0.055], 0, 95),
    # ---- f34 起身：抬头，左手向前摆，右手刀经右肩外侧抡到前上方 ----
    K(34,-14,-10, -3, 10, 10, [-0.085, 0.015], [ 0.125, 0.020], -0.215, 112.0, -0.30,  22.0, 0.03, [-0.55, 0.55], [ 0.100,-0.060,0.150], [-0.30,-0.90], [0.045,0.000], [-0.060,0.035], 0, 60),
    # ---- f38 快站直：右手刀落到胸前，左手收回身侧 ----
    K(38, -5, -3, -1,  3,  3, [-0.025, 0.004], [ 0.100,-0.070], -0.185,  15.0, -0.30, 285.0, 0.03, [-0.60,-0.50], [ 0.060,-0.120,0.170], [ 0.20,-0.90], [0.020,0.000], [-0.020,0.010], 0, 20),
    # ---- f43 站定：刀落到身侧 ----
    K(43, -1,  0,  0,  1,  1, [-0.004, 0.000], [ 0.020,-0.155], -0.170, 355.0, -0.34, 260.0, 0.03, [-0.80,-0.30], [ 0.010,-0.150,0.178], [ 0.70,-0.55], [0.004,0.000], [-0.004,0.001], 0, 5),
    # ---- f47 回到站姿 ----
    K(47,  0,  0,   0, 0, 0, [ 0.000, 0.000], [-0.0209,-0.1781], -0.1724, 346.52, -0.355, 250.2, 0.03, [-0.95, 0.02], [-0.018,-0.154,0.178], [ 0.80,-0.45], [0.000,0.000], [ 0.000,0.000], 0, 0),
]
FRAMES = 48
VEC_FIELDS = ["pel", "grip", "pole", "lh", "lpol", "fl", "fr"]
SCA_FIELDS = ["spine", "cx", "cy", "neck", "head", "gout", "blade", "bout", "edge", "eout", "fpl", "fpr"]

def lerp_keys(f):
    a_i = 0
    for i in range(len(KEYS) - 1):
        if f >= KEYS[i]["f"]: a_i = i
    b_i = min(a_i + 1, len(KEYS) - 1)
    fa, fb = KEYS[a_i]["f"], KEYS[b_i]["f"]
    t = 0.0 if fb == fa else max(0.0, min(1.0, (f - fa) / (fb - fa)))
    # 线性（逐帧采样已经足够密；旧脚本用的 smoothstep 也保留作可选）
    t = t * t * (3 - 2 * t)
    out = {}
    for nm in SCA_FIELDS:
        if nm in ("blade", "edge"):
            continue
        out[nm] = KEYS[a_i][nm] + (KEYS[b_i][nm] - KEYS[a_i][nm]) * t
    for nm in VEC_FIELDS:
        out[nm] = [KEYS[a_i][nm][j] + (KEYS[b_i][nm][j] - KEYS[a_i][nm][j]) * t for j in range(len(KEYS[a_i][nm]))]
    # 刀身/刀刃方向按三维向量插值（避免 (屏幕角, 深度) 参数化在正垂直屏幕时经过“正下方”穿地）
    for nm, onm in (("blade", "bout"), ("edge", "eout")):
        def _v(k):
            r_ = math.radians(k[nm]); return (math.cos(r_), math.sin(r_), k[onm])
        va, vb = _v(KEYS[a_i]), _v(KEYS[b_i])
        v = [va[j] + (vb[j] - va[j]) * t for j in range(3)]
        n_ = math.sqrt(sum(c * c for c in v)) or 1.0
        v = [c / n_ for c in v]
        hyp = math.hypot(v[0], v[1]) or 1e-6
        ang = math.degrees(math.atan2(v[1], v[0]))
        # 保持与关键帧角度同一“圈数”，避免 −180/180 跳变影响后续同字段读数
        ref = KEYS[a_i][nm]
        while ang - ref > 180: ang -= 360
        while ang - ref < -180: ang += 360
        out[nm] = ang
        out[onm] = v[2] / hyp
    return out

def insert_key(f, grip=None, gout=None):
    """在 f 处插入一个与当前插值完全一致的 KEY（只微调 grip/gout），给手臂路径加中间控制点。"""
    k = lerp_keys(f)
    k["f"] = f
    if grip is not None: k["grip"] = list(grip)
    if gout is not None: k["gout"] = gout
    KEYS.append(k); KEYS.sort(key=lambda kk: kk["f"])
    return k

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
    def add_ik(bone, target, pole, chain):
        c = rig.pose.bones[bone].constraints.new('IK')
        c.target = rig; c.subtarget = target
        c.chain_count = chain
        c.use_tail = True
        c.pole_target = rig; c.pole_subtarget = pole
        c.pole_angle = 0.0
        c.iterations = 60
        return c
    ctrls = {
        "forearm.R": add_ik("forearm.R", "IK_hand.R", "IK_elbow.R", 2),
        "forearm.L": add_ik("forearm.L", "IK_hand.L", "IK_elbow.L", 2),
        "shin.L": add_ik("shin.L", "IK_foot.L", "IK_knee.L", 2),
        "shin.R": add_ik("shin.R", "IK_foot.R", "IK_knee.R", 2),
    }
    return pos, ctrls

def calibrate_pole(rig, base, ctrls, bone, pos, ctrl_key):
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

CENTER = Vector((0.0, -0.08, -0.032))
RIGHT = Vector((0.0, -1.0, 0.0))   # Godot +Z（角色正前）
UP = Vector((0.0, 0.0, 1.0))       # Godot +Y
DEPTH = Vector((1.0, 0.0, 0.0))    # 左手侧（Godot +X）
FOOT_BASE = {}
FOOT_ORI = {}

def level_foot(rig, name, pitch_deg):
    """把脚掌的世界朝向固定为「站姿平踏朝向 @ 绕左右轴(X)俯仰 pitch」。
    0 = 平踏（不随小腿前倾而脚尖插地）；正值 = 脚尖向下压（跪姿脚跟离地、脚背贴地）。"""
    pb = rig.pose.bones[name]
    Rw = Matrix.Rotation(math.radians(pitch_deg), 3, 'X')
    W = Rw @ FOOT_ORI[name[-1]]
    M = W.to_4x4()
    M.translation = pb.head.copy()
    if DEBUG and not hasattr(level_foot, "_shown"):
        level_foot._shown = True
        print("FOOTDBG", name, "oriY", tuple(round(c,3) for c in (FOOT_ORI[name[-1]] @ Vector((0,1,0)))), "curY", tuple(round(c,3) for c in (pb.matrix.to_3x3() @ Vector((0,1,0)))), "wantY", tuple(round(c,3) for c in (W @ Vector((0,1,0)))))
    pb.matrix = M
    bpy.context.view_layer.update()
    if DEBUG and hasattr(level_foot, "_shown") and not hasattr(level_foot, "_shown2"):
        level_foot._shown2 = True
        print("FOOTDBG2", name, "nowY", tuple(round(c,3) for c in (pb.matrix.to_3x3() @ Vector((0,1,0)))), "head", tuple(round(c,3) for c in pb.head), "tail", tuple(round(c,3) for c in pb.tail))

def apply_key(rig, base, moonlit, k, verbose=False):
    apply_base(rig, base)
    # 躯干链（局部轴 = 世界对齐：X=左，Y=上，Z=前）
    post_rot(rig.pose.bones["spine"], (1,0,0), -k["spine"])
    post_rot(rig.pose.bones["chest"], (1,0,0), -k["cx"])
    post_rot(rig.pose.bones["chest"], (0,1,0), k["cy"])
    post_rot(rig.pose.bones["neck"], (1,0,0), -k["neck"])
    post_rot(rig.pose.bones["head"], (1,0,0), -k["head"])
    up, fwd = k["pel"]
    set_root_offset(rig, base, UP * up + RIGHT * fwd)
    body = RIGHT * fwd + UP * up   # 骨盆平移，手/脚目标都跟着它走
    bpy.context.view_layer.update()
    # 右手目标
    sx, sy = k["grip"]
    grip = CENTER + body + RIGHT * sx + UP * sy + DEPTH * k["gout"]
    bdeg = math.radians(k["blade"]); edeg = math.radians(k["edge"])
    a = RIGHT * math.cos(bdeg) + UP * math.sin(bdeg) + DEPTH * k["bout"]
    e = RIGHT * math.cos(edeg) + UP * math.sin(edeg) + DEPTH * k["eout"]
    def solve_wrist(pole_dir, wrist):
        sh = rig.pose.bones["upper_arm.R"].head.copy()
        set_ctrl(rig, "IK_elbow.R", sh + pole_dir.normalized() * 0.7)
        for _ in range(5):
            set_ctrl(rig, "IK_hand.R", wrist)
            bpy.context.view_layer.update()
            align_hand(rig, moonlit, a, e)
            bpy.context.view_layer.update()
            ww = moonlit.matrix_world.translation.copy()
            wh = rig.pose.bones["hand.R"].head.copy()
            err = (grip - ww).length
            wrist = wh + (grip - ww)
            if err < 0.002: break
        set_ctrl(rig, "IK_hand.R", wrist); bpy.context.view_layer.update()
        align_hand(rig, moonlit, a, e); bpy.context.view_layer.update()
        return wrist

    px, py = k["pole"]
    p = (RIGHT * px + UP * py).normalized()
    wrist = grip.copy()
    wrist = solve_wrist(p, wrist)
    if AUTO_WRIST:
        Lu = rig.data.bones["upper_arm.R"].length; Lf = rig.data.bones["forearm.R"].length
        for _ in range(4):
            s = rig.pose.bones["upper_arm.R"].head.copy()
            w = rig.pose.bones["hand.R"].head.copy()
            axis_v = w - s; D = axis_v.length
            if D >= Lu + Lf - 1e-4 or D < 1e-4: break
            u = axis_v / D
            a_off = (Lu * Lu - Lf * Lf + D * D) / (2 * D)
            r = math.sqrt(max(Lu * Lu - a_off * a_off, 0.0))
            c = s + u * a_off
            Mh = rig.pose.bones["hand.R"].matrix
            d = (Mh.to_3x3() @ Vector((0, 1, 0))).normalized()   # hand.R 骨轴（腕→指尖）= 手的朝向
            d_perp = d - u * d.dot(u)
            if d_perp.length < 0.12: break
            e_pos = c - d_perp.normalized() * r                   # 让前臂方向尽量贴近手的朝向
            p_opt = (e_pos - s).normalized()
            p_new = p_opt if POLE_BLEND >= 0.999 else (p * (1 - POLE_BLEND) + p_opt * POLE_BLEND).normalized()
            if (p_new - p).length < 0.01: break
            p = p_new
            wrist = solve_wrist(p, wrist)
    if DEBUG:
        F = rig.pose.bones["forearm.R"].matrix; H = rig.pose.bones["hand.R"].matrix
        rel = (F.to_quaternion().inverted() @ H.to_quaternion())
        rest_rel = (rig.data.bones["forearm.R"].matrix_local.to_quaternion().inverted() @ rig.data.bones["hand.R"].matrix_local.to_quaternion())
        dq = rest_rel.inverted() @ rel
        ax = (rig.data.bones["forearm.R"].matrix_local.inverted() @ rig.data.bones["hand.R"].matrix_local).to_3x3() @ Vector((0,1,0)); ax.normalize()
        proj = Vector((dq.x, dq.y, dq.z)).dot(ax)
        tw = math.degrees(2 * math.atan2(proj, dq.w))
        if tw > 180: tw -= 360
        if tw < -180: tw += 360
        s = rig.pose.bones["upper_arm.R"].head; w = rig.pose.bones["hand.R"].head
        Lu = rig.data.bones["upper_arm.R"].length; Lf = rig.data.bones["forearm.R"].length
        sw = dq @ Quaternion(ax, math.radians(tw)).inverted() if abs(tw) > 1e-6 else dq
        if DEBUG:
            d_h = (rig.pose.bones["hand.R"].matrix.to_3x3() @ Vector((0,1,0))).normalized()
            print("WRIST s=(%.3f,%.3f,%.3f) w=(%.3f,%.3f,%.3f) d=(%.2f,%.2f,%.2f) axis=(%.2f,%.2f,%.2f)" % (*s, *w, *d_h, *( (w-s).normalized() )))
        print("WR f%02d reach=%.3f total=%3.0f twist=%4.0f bend=%3.0f" % (k.get("f", -1), (w - s).length / (Lu + Lf), math.degrees(dq.angle), tw, math.degrees(sw.angle)))
    # 左手目标（扶刀鞘口）
    lx, ly, lo = k["lh"]
    lh_t = CENTER + body + RIGHT * lx + UP * ly + DEPTH * lo
    lpolx, lpup = k["lpol"]
    lsh = rig.pose.bones["upper_arm.L"].head.copy()
    set_ctrl(rig, "IK_elbow.L", lsh + (RIGHT * lpolx + UP * lpup).normalized() * 0.6)
    set_ctrl(rig, "IK_hand.L", lh_t)
    # 双脚目标
    flf, fll = k["fl"]; frf, frl = k["fr"]
    set_ctrl(rig, "IK_foot.L", FOOT_BASE["L"] + RIGHT * flf + UP * fll)
    set_ctrl(rig, "IK_foot.R", FOOT_BASE["R"] + RIGHT * frf + UP * frl)
    bpy.context.view_layer.update()
    # 脚掌朝向（补 Ik 后小腿带动脚跟着转的问题）
    level_foot(rig, "foot.L", k.get("fpl", 0.0))
    level_foot(rig, "foot.R", k.get("fpr", 0.0))

# ---------- render helpers ----------
def setup_render(scene, res=420, ortho=1.90):
    scene.render.engine = 'BLENDER_WORKBENCH'
    scene.display.shading.light = 'STUDIO'
    scene.display.shading.color_type = 'OBJECT'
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

def render_dir(scene, outdir, cam_pos, target, res=420, ortho=1.90):
    os.makedirs(outdir, exist_ok=True)
    cam = setup_render(scene, res=res, ortho=ortho)
    cam.location = cam_pos
    cam.rotation_euler = (target - cam.location).to_track_quat('-Z', 'Y').to_euler()
    for f in range(FRAMES):
        scene.frame_set(f); bpy.context.view_layer.update()
        scene.render.filepath = os.path.join(outdir, f"f_{f:02d}.png")
        bpy.ops.render.render(write_still=True)
    print("RENDERED", outdir)

def screenshot_stills(scene, outdir, frames, cam_pos, target, res=520, ortho=1.90, prefix="s_"):
    """白模预览：按 f 渲染指定帧（Workbench 用动作前的瞬时姿态，不依赖 action）。"""
    os.makedirs(outdir, exist_ok=True)
    cam = setup_render(scene, res=res, ortho=ortho)
    cam.location = cam_pos
    cam.rotation_euler = (target - cam.location).to_track_quat('-Z', 'Y').to_euler()

# ======================= main =======================
_here = os.path.dirname(os.path.abspath(__file__))
GLB_PATH = os.path.normpath(os.path.join(_here, "..", "..", "assets", "swordsman-armed-idle.glb"))

def parse_args():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    opt = {"glb_out": "", "save_rig": "", "render_dir": "", "render34_dir": "", "stills": "", "stills_dir": ""}
    m = {"--glb-out": "glb_out", "--save-rig": "save_rig", "--render-dir": "render_dir",
         "--render34-dir": "render34_dir", "--stills": "stills", "--stills-dir": "stills_dir"}
    i = 0
    while i < len(argv):
        a = argv[i]
        for k, v in m.items():
            if a == k and i + 1 < len(argv): opt[v] = argv[i + 1]; i += 1
            elif a.startswith(k + "="): opt[v] = a[len(k) + 1:]
        i += 1
    return opt

def author(rig, base, moonlit, scene):
    act = bpy.data.actions.new("Crouch_IK")
    ad = rig.animation_data
    ad.action = act
    slot = act.slots.new(id_type='OBJECT', name="Rig"); ad.action_slot = slot
    KEYED = ["root", "spine", "chest", "neck", "head", "hand.R",
             "IK_hand.R", "IK_elbow.R", "IK_hand.L", "IK_elbow.L",
             "IK_foot.L", "IK_knee.L", "IK_foot.R", "IK_knee.R"]
    for f in range(FRAMES):
        scene.frame_set(f)
        apply_key(rig, base, moonlit, lerp_keys(f))
        bpy.context.view_layer.update()
        for n in KEYED:
            pb = rig.pose.bones[n]
            pb.keyframe_insert("location", frame=f)
            pb.keyframe_insert("rotation_quaternion", frame=f)
    return act

def _wrist_twist(Fq, Hq, rest_q, ax):
    dq = rest_q.inverted() @ (Fq.inverted() @ Hq)
    proj = Vector((dq.x, dq.y, dq.z)).dot(ax)
    if abs(proj) < 1e-9: return 0.0
    tw = math.degrees(2 * math.atan2(proj, dq.w))
    if tw > 180: tw -= 360
    if tw < -180: tw += 360
    return tw

def _roll_forearm(F, H, rho):
    elbow = F.translation.copy()
    u = (H.translation - elbow).normalized()
    T = Matrix.Translation(elbow)
    return T @ Matrix.Rotation(math.radians(rho), 4, u) @ T.inverted() @ F

def bake_fk(rig, scene, action_name="Crouch_Sneak"):
    # ---- pass 1：IK 求值，缓存所有骨骼的 pose 矩阵 ----
    poses = []
    for f in range(FRAMES):
        scene.frame_set(f); bpy.context.view_layer.update()
        poses.append({n: rig.pose.bones[n].matrix.copy() for n in DEFORM})
    # ---- pass 2：前臂扭转分配（roll forearm.R 绕自身轴，腕点与 hand.R 世界朝向不变）----
    # 目标是让「手腕残差旋转角」最小：对每帧枚举 roll ∈ [-ROLL_MAX, ROLL_MAX]，
    # 用动态规划挑一条时间上连续的 roll 曲线（带跳变惩罚，防止腕扭转过 ±180 时前臂瞬翻）。
    if AUTO_WRIST:
        fb_m = rig.data.bones["forearm.R"].matrix_local; hb_m = rig.data.bones["hand.R"].matrix_local
        rest_q = (fb_m.to_quaternion().inverted() @ hb_m.to_quaternion())
        STEP = 5.0
        nS = int(round(2 * ROLL_MAX / STEP)) + 1
        grid = [-ROLL_MAX + i * STEP for i in range(nS)]
        E = []
        for f, pose in enumerate(poses):
            F = pose["forearm.R"]; H = pose["hand.R"]
            row = []
            for rho in grid:
                F2 = _roll_forearm(F, H, rho)
                dq = rest_q.inverted() @ (F2.to_quaternion().inverted() @ H.to_quaternion())
                a = math.degrees(dq.angle)
                row.append(min(a, 360.0 - a))          # 等效旋转角
            E.append(row)
        LAM = 0.05
        D = [[0.0] * nS for _ in range(FRAMES)]
        BP = [[0] * nS for _ in range(FRAMES)]
        D[0] = E[0][:]
        for f in range(1, FRAMES):
            for j in range(nS):
                best = None; bi = 0
                for i in range(nS):
                    c = D[f-1][i] + LAM * (grid[j] - grid[i]) ** 2
                    if best is None or c < best: best = c; bi = i
                D[f][j] = best + E[f][j]; BP[f][j] = bi
        j = min(range(nS), key=lambda k: D[-1][k])
        rolls = [0.0] * FRAMES
        for f in range(FRAMES - 1, -1, -1):
            rolls[f] = grid[j]; j = BP[f][j]
        for f, pose in enumerate(poses):
            rho = rolls[f]
            if abs(rho) > 0.05:
                pose["forearm.R"] = _roll_forearm(pose["forearm.R"], pose["hand.R"], rho)
        if DEBUG:
            print("WR-ROLL rolls=" + " ".join("%d:%+.0f" % (i, rolls[i]) for i in range(0, FRAMES, 2)))
            print("WR-RES  res=" + " ".join("%d:%+.0f" % (i, E[i][grid.index(rolls[i])]) for i in range(0, FRAMES, 2)))
    # ---- pass 3：转成 FK 局部基 ----
    baked = []
    for f in range(FRAMES):
        pose = poses[f]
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
    act = bpy.data.actions.new(action_name)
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
    return act

def export_glb(rig, path, action_name="Crouch_Sneak"):
    for o in bpy.data.objects: o.select_set(False)
    for n in ["ColdSteel_Player_Rig", "Mesh_0", "Moonlit"]:
        bpy.data.objects[n].select_set(True)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', use_selection=True, export_animations=True,
        export_animation_mode='ACTIVE_ACTIONS', export_force_sampling=True, export_apply=False, export_yup=True)
    import json, struct
    d = open(path, "rb").read()
    magic, ver, _ = struct.unpack("<4sII", d[:12])
    clen, _ = struct.unpack("<II", d[12:20])
    js = json.loads(d[20:20 + clen]); rest = d[20 + clen:]
    for a in js.get("animations", []):
        if a.get("name") == "Animation": a["name"] = action_name
    nj = json.dumps(js, separators=(",", ":")).encode(); nj += b" " * ((4 - len(nj) % 4) % 4)
    open(path, "wb").write(struct.pack("<4sII", magic, ver, 20 + len(nj) + len(rest)) + struct.pack("<II", len(nj), 0x4E4F534A) + nj + rest)
    print("EXPORTED", path, os.path.getsize(path))

def main():
    opt = parse_args()
    print("ARGS", opt)
    rig = import_rig()
    base = capture_base(rig)
    # 先记录站姿首帧的脚掌世界朝向（此时还没有加 IK 约束），供 level_foot 使用
    FOOT_ORI["L"] = rig.pose.bones["foot.L"].matrix.to_3x3().copy()
    FOOT_ORI["R"] = rig.pose.bones["foot.R"].matrix.to_3x3().copy()
    pos, ctrls = setup_controls(rig, base)
    FOOT_BASE["L"] = pos["foot.L"].copy()
    FOOT_BASE["R"] = pos["foot.R"].copy()
    for bone, key in [("forearm.R", "IK_elbow.R"), ("forearm.L", "IK_elbow.L"), ("shin.L", "IK_knee.L"), ("shin.R", "IK_knee.R")]:
        calibrate_pole(rig, base, ctrls, bone, pos, key)
    moonlit = bpy.data.objects["Moonlit"]
    scene = bpy.context.scene
    # 白模配色
    bpy.data.objects["Mesh_0"].color = (0.62, 0.68, 0.82, 1.0)
    bpy.data.objects["Moonlit"].color = (0.55, 0.82, 1.0, 1.0)
    author(rig, base, moonlit, scene)
    if opt["stills"]:
        # 先按 IK 摆指定帧出静帧（调试用）
        frames = [int(x) for x in opt["stills"].split(",")]
        outdir = opt["stills_dir"] or "/tmp/iai_stills"
        os.makedirs(outdir, exist_ok=True)
        cam = setup_render(scene, res=560, ortho=1.95)
        target = Vector((-0.02, -0.36, 0.03))
        cam.location = target + Vector((-4.0, 0.0, 0.72))
        cam.rotation_euler = (target - cam.location).to_track_quat('-Z', 'Y').to_euler()
        for f in frames:
            scene.frame_set(f); bpy.context.view_layer.update()
            scene.render.filepath = os.path.join(outdir, f"f_{f:02d}.png")
            bpy.ops.render.render(write_still=True)
        print("STILLS", outdir)
        return
    if opt["save_rig"]:
        bpy.ops.wm.save_as_mainfile(filepath=opt["save_rig"]); print("SAVED_RIG", opt["save_rig"])
    bake_fk(rig, scene, "Crouch_Sneak")
    if opt["glb_out"]:
        export_glb(rig, opt["glb_out"], "Crouch_Sneak")
    if opt["render_dir"]:
        target = Vector((-0.02, -0.14, -0.09))
        render_dir(scene, opt["render_dir"], target + Vector((-4.0, 0.0, 0.55)), target, res=480, ortho=1.55)
    if opt["render34_dir"]:
        target = Vector((-0.02, -0.12, -0.07))
        render_dir(scene, opt["render34_dir"], target + Vector((-2.5, -2.7, 1.05)), target, res=480, ortho=1.60)
    print("DONE")

main()
