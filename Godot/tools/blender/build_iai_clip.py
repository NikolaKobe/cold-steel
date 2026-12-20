"""用 Blender 4.x headless 给《冷刃回廊》武士骨架做 3D 动作「居合斩 Iai_Slash」的试验脚本。

前置：Blender 4.5 LTS 解压在 /home/user/opt/blender。
用法（在仓库根下）：
  /home/user/opt/blender/blender --background --factory-startup --python Godot/tools/blender/build_iai_clip.py -- \
      --glb-out /tmp/swordsman-iai-3d.glb --save-rig /tmp/swordsman-iai-rig.blend --render-dir /tmp/bl_iai

动作设计（参考怪物猎人太刀「居合拔刀斩」：特殊纳刀 → 居合架势 → 突进拔刀两连斩 → 残心 → 纳刀）：
  f0~f10  起势：从 Armed_Idle 站姿开始，左脚踏前、沉身拧腰，右手跨身握住左腰刀柄、左手扶鞘口，刀尖绕身侧转到身后
  f14~f20 居合架势：重心压到最低、上身前倾并向左拧紧，刀横指身后偏左（蓄势）
  f22~f28 拔刀斩：左脚上步、重心前冲 0.15m，刀从身后左下贴着地面转向前方，再斜向右上撩起（逆袈裟）——第一刀
  f30~f36 横劈（第二刀）：刀身保持水平笔直，绕竖直轴自右侧后方经正前扫到左前（f28→f32 收刀蓄势 2×26°，
          f32→f36 出刀 4 帧扫 93.6°，上身由右拧 +26 甩到左拧 -20）
  f36~f39 残心：刀停在左前略沉（定势 3 帧）
  f39~f55 举刀（收招上半段）：刀尖上挑经前方举过头顶（87.6°/16帧），重心后移收步
  f55~f69 收招（下半段）：刀自头顶经右前缓慢落回身侧，起身回到 Armed_Idle 首帧（循环回待机）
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
# ---- 绑定侧修正（v5，方案 B）：手掌刚性权重 ----
# 原绑定：手腕一圈 hand.R / forearm.R 权重 0.4/0.6 ~ 0.65/0.35 混着，线性蒙皮下腕部一拧就被前臂拽扁。
# 这里在导入后直接把「沿手骨轴线 t >= HAND_CUT」的一圈顶点改成 100% hand.L/R（手是整块刚性跟着手骨），
# 腕线以外的顶点去掉那点 hand 权重后把 forearm/upper_arm 重新归一化。
RIGID_HAND = ("--no-rigid-hand" not in sys.argv)
# ---- v9：把 f00~f20 的起势/架势整段换成游戏现用的 3D 蓄力动作 Charge_Stand（1.0s ≡ Run.CHARGE_TIME）----
# 时间轴（30fps）：0..29 帧 = Charge_Stand 的 t=0..0.9667s（1.0 秒蓄满），30..78 帧 = 原居合斩 f21..f69（释放剑气）。
# 默认关闭（v8 = 70 帧纯居合斩）；加 --charge-lead 才启用这条 Charge_Stand 前置的实验分支（v9）。
CHARGE_LEAD = ("--charge-lead" in sys.argv)
CHARGE_SOURCE = "Charge_Stand"
CHARGE_SOURCE_FPS = 24.0
CHARGE_LEAD_FRAMES = 30
RELEASE_FROM = 21
# 衔接过渡：蓄力段最后 5 帧（k=25..29）用 smoothstep 把举刀定格姿态混向释放首帧 f21，避免 29→30 硬切跳变
CHARGE_BLEND_FRAMES = 5
HAND_CUT   = -0.08        # 沿手骨轴线的归一化坐标：0 = 腕关节(hand 骨 head)，1 = 指尖(骨 tail)
DEBUG = "--debug" in sys.argv
CHARGE_SAMPLES = None

def K(f, spine, cx, cy, neck, head, pel, grip, gout, blade, bout, edge, eo, pole, lh, lpol, fl, fr):
    return {"f": f, "spine": spine, "cx": cx, "cy": cy, "neck": neck, "head": head,
            "pel": pel, "grip": grip, "gout": gout, "blade": blade, "bout": bout,
            "edge": edge, "eout": eo, "pole": pole, "lh": lh, "lpol": lpol, "fl": fl, "fr": fr}

KEYS = [
    # ---- 起势：Armed_Idle 站姿 → 踏出左脚、沉身、右手跨身握柄、左手扶鞘口，刀自前下方向上举过顶、再落到身后（屏幕平面内划弧，不绕身侧、不穿地） ----
    K(0,   0,  0,   0, 0, 0, [ 0.000, 0.000], [-0.0209,-0.1781], -0.1724, 346.52, -0.355, 250.2, 0.03, [-0.95, 0.02], [-0.018,-0.154,0.178], [0.80,-0.45], [0.00,0.000], [ 0.00,0.000]),
    K(4,  -3, -2,  -4, 2, 2, [-0.026,-0.004], [ 0.004,-0.166], -0.120, 408,   -0.200, 258, 0.025, [-0.76,-0.40], [-0.002,-0.152,0.172], [0.79,-0.49], [0.03,0.025], [ 0.00,0.000]),
    K(8,  -5, -5,  -9, 4, 4, [-0.048,-0.007], [ 0.046,-0.148],  0.055, 470,    0.050, 266, 0.012, [-0.60,-0.60], [ 0.045,-0.128,0.150], [0.77,-0.52], [0.06,0.045], [-0.02,0.015]),
    K(11, -6, -6, -12, 5, 5, [-0.064,-0.003], [ 0.056,-0.152],  0.115, 518,    0.260, 272, 0.005, [-0.42,-0.80], [ 0.075,-0.118,0.132], [0.75,-0.55], [0.10,0.020], [-0.035,0.000]),
    K(14,  -7, -7, -13, 5, 5, [-0.075, 0.000], [0.045,-0.155],  0.135, 188,  0.40, 278, 0.0, [-0.35,-0.85], [0.085,-0.115,0.125], [0.75,-0.55], [0.10,0.00], [-0.04,0.00]),
    K(17, -10, -9, -17, 7, 6, [-0.095,-0.012], [0.052,-0.162],  0.145, 193,  0.43, 283, 0.0, [-0.35,-0.85], [0.085,-0.115,0.125], [0.75,-0.55], [0.10,0.00], [-0.04,0.00]),
    K(20, -12,-11, -21, 8, 7, [-0.105,-0.022], [0.058,-0.158],  0.150, 196,  0.46, 286, 0.0, [-0.40,-0.82], [0.088,-0.112,0.125], [0.75,-0.55], [0.10,0.00], [-0.04,0.00]),
    # ---- 拔刀斩（第一刀：逆袈裟上撩）----
    # v6：f22~f26 改为「贴地水平绕右侧拔付」——刀保持近水平，用深度分量 bout(负=角色右侧) 绕身侧扫出，不再经过竖直向下的 270°（原版刀尖最低插到地下 0.435m）
    K(22,  -9, -8, -12, 6, 5, [-0.085, 0.050], [0.130,-0.110],  0.000, 188.5, -0.99, 0.0, -1.0, [-0.20,-0.90], [0.090,-0.140,0.120], [0.75,-0.55], [0.20,0.05], [-0.04,0.02]),
    K(23, -8, -6, -5, 4.5, 3.5, [-0.0925, 0.0775], [0.1825, -0.085], -0.030, 268.2, -7.57, 90.0, 0.0, [-0.05,-0.925], [0.095,-0.150,0.110], [0.725,-0.575], [0.22,0.035], [ 0.01,0.02]),  # v8: f22→f24 滚转过渡键（刀刃经朝上）
    K(24, -7, -4, 2, 3, 2, [-0.100, 0.105], [0.235,-0.060], -0.060, 348.1, -1.69, 183.90, -0.5540, [ 0.10,-0.95], [0.100,-0.160,0.100], [0.70,-0.60], [0.24,0.02], [ 0.06,0.02]),
    K(26, -6, 0, 12, 0, -1, [-0.125, 0.135], [0.330,-0.030], -0.140, 18.3, -0.167, 610.00, 0.0, [ 0.30,-0.90], [-0.010,-0.100,0.170], [0.20,-0.90], [0.26,0.00], [ 0.08,0.00]),
    K(28, -5, 3, 20, -3, -3, [-0.128, 0.145], [0.360, 0.020], -0.200, 382, -0.42, 652.00, 0.0, [ 0.35,-0.85], [-0.075,-0.060,0.195], [-0.15,-0.95], [0.26,0.00], [ 0.08,0.00]),
    # ---- 横劈（第二刀）：刀身保持水平笔直，只绕竖直轴自右侧后方经正前向右扫到左前（横薙ぎ）----
    # 收刀蓄势 f28→f32：刀由右上放平、收到右侧后方（分两段各约 26°/2帧，峰值慢于出刀）
    K(30, -4, 2, 24, -2, -2, [-0.124, 0.142], [0.020,-0.045], -0.175, 15.69, -1.115, 180.00, -0.8630, [ 0.55,-0.80], [0.030, 0.030,0.195], [0.45,-0.80], [0.26,0.00], [ 0.08,0.00]),
    K(32, -4, 2, 26, -1, -1, [-0.124, 0.142], [0.015,-0.048], -0.178, 342.92, -2.626, 180.00, -0.3640, [ 0.55,-0.80], [0.025, 0.038,0.195], [0.45,-0.80], [0.26,0.00], [ 0.08,0.00]),
    # 横劈出刀 f32→f36：4 帧扫过 93.6°（右侧后方 → 正前 → 左前 25°），右手沿弧线自右腰拉到左腰，上身 +26 → -20 甩开
    K(36, -5, -1, 4, 1, 1, [-0.126, 0.140], [0.105,-0.060], -0.020, 346.80, 0.454, 360.00, -2.1450, [ 0.10,-0.95], [0.050,-0.060,0.140], [0.70,-0.62], [0.26,0.00], [ 0.08,0.00]),
    # ---- 残心（刀停在左前，略沉；f36~f39 定势 3 帧）----
    K(39, -6, -4, -18, 4, 4, [-0.118, 0.130], [0.105,-0.078], 0.135, 346.80, 0.454, 360.00, -2.1450, [-0.32,-0.85], [-0.065,-0.080,0.190], [-0.22,-0.93], [0.26,0.00], [ 0.08,0.00]),
    # ---- 举刀（收招上半段）：刀尖上挑经前方举过头顶（f39→f55，87.6°/16帧），重心后移、双脚收步 ----
    # v7：f39→f55 举刀途中手从身前摆到脑后，原来两点直插会穿过胸口和整颗头（f45 剑网格与头部面重叠 1489 对）
    # 现改成绕角色右侧外弧：f44 手在右肩外侧前方、f49 抬到头部右后外侧，刀同步提前竖起；手柄/刀身绕开头（头半宽~0.17）
    K(44, -5.69,-3.69,-15.5, 3.69,3.69, [-0.0983, 0.0988], [ 0.0312, 0.1503], -0.250, 30, -0.55, 174.14, 1.454, [-0.351,-0.841], [-0.018,-0.091,0.170], [0.083,-0.811], [0.21,0.00], [ 0.064,0.00]),
    K(49, -5.375,-3.375,-13.0, 3.375,3.375, [-0.0786, 0.0675], [-0.0875, 0.2106], -0.245, 60, -0.35, 168.20, 0.7396, [-0.3825,-0.831], [0.0294,-0.1025,0.150], [0.386,-0.6925], [0.16,0.00], [ 0.049,0.00]),
    K(55, -5, -3, -10, 3, 3, [-0.055, 0.030], [-0.160, 0.212], -0.115,  71.15, -0.118, 161.15,-0.118, [-0.42,-0.82], [0.086,-0.116,0.126], [0.75,-0.55], [0.10,0.00], [ 0.03,0.00]),
    # ---- 收招下半段：刀自头顶经正前缓慢落回身侧，起身回到 Armed_Idle 首帧（f55→f69，103°/14帧）----
    K(69,  0,  0,   0, 0, 0, [ 0.000, 0.000], [-0.0209,-0.1781], -0.1724, 706.52, -0.355, 610.2, 0.03, [-0.95,0.02], [-0.018,-0.154,0.178], [0.80,-0.45], [0.00,0.00], [ 0.00,0.000]),
]
FRAMES = 70
VEC_FIELDS = ["pel", "grip", "pole", "lh", "lpol", "fl", "fr"]
SCA_FIELDS = ["spine", "cx", "cy", "neck", "head", "gout", "blade", "bout", "edge", "eout"]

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

def fix_hand_weights(rig):
    """方案 B：把两只手的手掌区域改成 100% 手骨权重（刚性），腕线以外的 hand 残余权重并回 forearm/upper_arm。"""
    mesh = bpy.data.objects["Mesh_0"]; me = mesh.data
    to_arm = rig.matrix_world.inverted() @ mesh.matrix_world
    stats = {}
    for sfx in ("R", "L"):
        hand = "hand." + sfx; fore = "forearm." + sfx; up = "upper_arm." + sfx
        b = rig.data.bones[hand]
        H = b.head_local.copy(); T = b.tail_local.copy(); L = (T - H).length; ax = (T - H) / L
        vg = mesh.vertex_groups
        idx = {g.name: g.index for g in vg}
        rigid = []; cuff = []; rigid_bad = 0
        for v in me.vertices:
            ws = {g.group: g.weight for g in v.groups if g.weight > 1e-4}
            if ws.get(idx[hand], 0.0) <= 1e-4: continue      # 只看原本带手骨权重的顶点（手 + 腕线一圈）
            co = to_arm @ v.co
            t = (co - H).dot(ax) / L
            if t >= HAND_CUT:
                rigid.append(v.index)
                others = [g for g in ws if g != idx[hand]]
                if others: rigid_bad += 1
            else:
                cuff.append(v.index)
        for g in vg:
            if g.name != hand and rigid: g.remove(rigid)
        if rigid: vg[hand].add(rigid, 1.0, 'REPLACE')
        # 腕线以外：把 hand 权重删掉，剩下的权重重新归一化
        for i in cuff:
            v = me.vertices[i]
            ws = {g.group: g.weight for g in v.groups if g.weight > 0}
            ws.pop(idx[hand], None)
            tot = sum(ws.values())
            if tot < 1e-6: continue
            for gi_, w_ in ws.items():
                vg[gi_].add([i], w_ / tot, 'REPLACE')
            vg[hand].remove([i])
        stats[sfx] = (len(rigid), len(cuff), rigid_bad)
    if DEBUG:
        print("RIGID_HAND", " ".join("%s: rigid=%d cuff=%d (cleaned %d)" % (k, *v) for k, v in stats.items()))
    return stats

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

def sample_charge(rig, scene, name="Charge_Stand", count=30, src_fps=24.0):
    """按 30fps 采样源动作（每帧 t=k/30 秒 → 源 24fps 时间轴），取每根变形骨的局部 loc/quat/scale。"""
    load_action(rig, name)
    out = []
    for k in range(count):
        fsrc = (k / 30.0) * src_fps
        fr = int(math.floor(fsrc + 1e-6)); sub = max(0.0, fsrc - fr)
        scene.frame_set(fr, subframe=sub)
        bpy.context.view_layer.update()
        row = {}
        for n in DEFORM:
            pb = rig.pose.bones[n]
            row[n] = (pb.location.copy(), pb.rotation_quaternion.copy(), pb.scale.copy())
        out.append(row)
    return out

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
_here = "/home/user/Doubao/chats/38459956899981570/冷刃回廊-godot/Godot/tools/blender"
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
    act = bpy.data.actions.new("Iai_IK")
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

def _spherical_dir(az, el):
    return Vector((math.cos(el) * math.cos(az), math.cos(el) * math.sin(az), math.sin(el)))

def apply_charge_bridge(rig, scene, moonlit, first_release_frame):
    """过渡段刀向修正：混合帧里的手骨旋转不让四元数直线插值把刀尖甩到身前左侧/地下，
    而是把刃向按「方位角走最短弧（经角色右侧）+ 仰角线性」重定向到释放首帧的刀向。手的位置仍用混合结果。"""
    n = CHARGE_BLEND_FRAMES
    k0 = CHARGE_LEAD_FRAMES - n          # 第一个混合帧
    k_ref = k0 - 1                       # 最后一个纯蓄力帧
    k_rel = first_release_frame          # 释放首帧（原 f21）
    dg = bpy.context.evaluated_depsgraph_get()

    def tip_idx_at(frame):
        scene.frame_set(frame); bpy.context.view_layer.update()
        dg2 = bpy.context.evaluated_depsgraph_get()
        ev = moonlit.evaluated_get(dg2)
        mw = ev.matrix_world
        hr = rig.matrix_world @ rig.pose.bones["hand.R"].head
        return max(range(len(moonlit.data.vertices)), key=lambda i: ((mw @ moonlit.data.vertices[i].co) - hr).length)

    tip_i = tip_idx_at(k_ref)
    tip_local = moonlit.data.vertices[tip_i].co.copy()

    def blade_dir_and_hand(frame):
        scene.frame_set(frame); bpy.context.view_layer.update()
        dg2 = bpy.context.evaluated_depsgraph_get()
        ev = moonlit.evaluated_get(dg2)
        tip = rig.matrix_world.inverted() @ (ev.matrix_world @ tip_local)
        pb = rig.pose.bones["hand.R"]
        return (tip - pb.head).normalized(), pb

    d0, pb_ref = blade_dir_and_hand(k_ref)
    d1, _ = blade_dir_and_hand(k_rel)
    az0 = math.atan2(d0.y, d0.x); el0 = math.asin(max(-1.0, min(1.0, d0.z)))
    az1 = math.atan2(d1.y, d1.x); el1 = math.asin(max(-1.0, min(1.0, d1.z)))
    daz = az1 - az0
    while daz > math.pi: daz -= 2.0 * math.pi
    while daz < -math.pi: daz += 2.0 * math.pi
    print("BRIDGE az %.0f→%.0f (Δ%.0f) el %.0f→%.0f" % (math.degrees(az0), math.degrees(az1), math.degrees(daz), math.degrees(el0), math.degrees(el1)))
    hb = rig.data.bones["hand.R"]; fb = hb.parent
    rel_rest = fb.matrix_local.inverted() @ hb.matrix_local
    prev_q = None
    for k in range(k0, CHARGE_LEAD_FRAMES):
        w = (k - k0 + 1) / float(n + 1)
        w = w * w * (3.0 - 2.0 * w)
        des = _spherical_dir(az0 + daz * w, el0 + (el1 - el0) * w)
        cur, pb = blade_dir_and_hand(k)
        q = cur.rotation_difference(des)
        M_cur = pb.matrix.copy()
        M_des = Matrix.Translation(M_cur.translation) @ (q.to_matrix() @ M_cur.to_3x3()).to_4x4()
        expect_pre = pb.parent.matrix @ rel_rest
        basis = expect_pre.inverted() @ M_des
        loc, rot, _sc = basis.decompose()
        if prev_q is not None and prev_q.dot(rot) < 0.0:
            rot = -rot
        prev_q = rot.copy()
        pb.rotation_quaternion = rot
        pb.keyframe_insert("rotation_quaternion", frame=k)
        bpy.context.view_layer.update()
        print("  blend f%02d w=%.2f des=(%+.2f,%+.2f,%+.2f)" % (k, w, des.x, des.y, des.z))

def bake_fk(rig, scene, action_name="Iai_Slash"):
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
    if CHARGE_LEAD and CHARGE_SAMPLES is not None:
        # v9：蓄力段（Charge_Stand 采样，矩阵即父骨相对局部基）替换掉起势/居合架势，后接原 f21..f69 释放段
        lead = []
        for row in CHARGE_SAMPLES:
            d = {}
            for n in DEFORM:
                loc, quat, sca = row[n]
                d[n] = Matrix.LocRotScale(loc, quat, Vector((1.0, 1.0, 1.0)))
            lead.append(d)
        if CHARGE_BLEND_FRAMES > 0:
            # 释放首帧（原 f21）的局部 loc/quat
            tgt = {}
            for n in DEFORM:
                loc_b, rot_b, _s = baked[RELEASE_FROM][n].decompose()
                tgt[n] = (loc_b, rot_b)
            for idx in range(CHARGE_LEAD_FRAMES - CHARGE_BLEND_FRAMES, CHARGE_LEAD_FRAMES):
                s_lin = (idx - (CHARGE_LEAD_FRAMES - CHARGE_BLEND_FRAMES) + 1) / float(CHARGE_BLEND_FRAMES + 1)
                w = s_lin * s_lin * (3.0 - 2.0 * s_lin)
                for n in DEFORM:
                    loc_a, rot_a, _sa = row_decompose = lead[idx][n].decompose()
                    loc_b, rot_b = tgt[n]
                    lead[idx][n] = Matrix.LocRotScale(loc_a.lerp(loc_b, w), rot_a.slerp(rot_b, w), Vector((1.0, 1.0, 1.0)))
        release = [baked[f] for f in range(RELEASE_FROM, FRAMES)]
        baked = lead + release
        print("CHARGE_LEAD frames=%d (lead %d + release %d)" % (len(baked), len(lead), len(release)))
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
    prev_q = {}
    total = len(baked)
    for f in range(total):
        for n in DEFORM:
            pb = rig.pose.bones[n]
            loc, rot, sca = baked[f][n].decompose()
            if n in prev_q and prev_q[n].dot(rot) < 0.0:
                rot = -rot            # 相邻键四元数同半球，避免插值绕远路
            prev_q[n] = rot.copy()
            pb.location = loc; pb.rotation_quaternion = rot; pb.scale = (1, 1, 1)
        for n in DEFORM:
            pb = rig.pose.bones[n]
            pb.keyframe_insert("location", frame=f); pb.keyframe_insert("rotation_quaternion", frame=f); pb.keyframe_insert("scale", frame=f)
    scene.frame_start = 0; scene.frame_end = total - 1; scene.render.fps = 30
    if CHARGE_LEAD and CHARGE_SAMPLES is not None and CHARGE_BLEND_FRAMES > 0:
        apply_charge_bridge(rig, scene, bpy.data.objects["Moonlit"], CHARGE_LEAD_FRAMES)
        scene.frame_set(0)
    return act

def export_glb(rig, path, action_name="Iai_Slash"):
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
    if RIGID_HAND:
        fix_hand_weights(rig)
    base = capture_base(rig)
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
    # v4 举刀中段（f39→f55）手部路径中间控制点：绕开肩部、避免手臂折叠（只改手的位置）
    # v7：原 insert_key(47, grip=(-0.057, 0.188), gout=0.031) 是把举刀手位硬拽到胸口正中（穿过头），已由 f44/f49 的右外弧关键帧取代
    insert_key(47, grip=(-0.0400, 0.1865), gout=-0.247)
    global CHARGE_SAMPLES
    if CHARGE_LEAD:
        CHARGE_SAMPLES = sample_charge(rig, scene, CHARGE_SOURCE, CHARGE_LEAD_FRAMES, CHARGE_SOURCE_FPS)
        print("SAMPLED", CHARGE_SOURCE, len(CHARGE_SAMPLES))
        base = capture_base(rig)      # 把骨架恢复回 Armed_Idle f0，author() 依赖这个动作状态
        apply_base(rig, base)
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
    bake_fk(rig, scene, "Iai_Slash")
    if opt["glb_out"]:
        export_glb(rig, opt["glb_out"], "Iai_Slash")
    if opt["render_dir"]:
        target = Vector((-0.02, -0.36, 0.03))
        render_dir(scene, opt["render_dir"], target + Vector((-4.0, 0.0, 0.72)), target, res=480, ortho=1.78)
    if opt["render34_dir"]:
        target = Vector((-0.02, -0.30, 0.03))
        render_dir(scene, opt["render34_dir"], target + Vector((2.2, -2.8, 1.15)), target, res=480, ortho=1.78)
    print("DONE")

if __name__ == "__main__":
    main()
