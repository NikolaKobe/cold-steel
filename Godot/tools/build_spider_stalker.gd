extends SceneTree
## 程序化生成小怪蜘蛛（背卵猎蛛）的 3D 模型 + Skeleton3D 骨架 + Walk 走路动画，并导出 .glb。
## 第 2 步：只产出资产，不改游戏里的蜘蛛绘制。
##
## 运行：
##   godot --headless --path Godot --script res://tools/build_spider_stalker.gd
## 产出：
##   Godot/assets/spiders/stalker.glb  （模型 + 骨架 + AnimationPlayer: Walk）
##
## 设计与规格见 docs/蜘蛛三渲二资产规格-v2.md：
##   - 正交斜 45° 俯视，模型头朝 -X（屏幕左）
##   - 身体中心在原点，脚底约 y = -0.55
##   - 八条腿（每侧四条），每条 3 节：基节/腿节/胫节
##   - Walk：8 帧循环 @12fps。腿命名 L1..L4 / R1..R4（左/右侧从前到后）：
##   R1/L1 像人走路一样左右交替；R4/L4 与 R1/L1 同频但摆动方向相反、比 R1/L1 推后 1 帧；
##   R3/L3 跟随 R1/L1 推后 2 帧；R2/L2 跟随 R4/L4 再推后 1 帧（共 2 帧）。

const OUT_GLB := "res://assets/spiders/stalker.glb"
const OUT_TSCN := "res://assets/spiders/stalker_rig.tscn"
const WALK_LENGTH := 8.0 / 12.0
const WALK_KEYS := 8

# 配色（暗处也能从地砖里辨出来，烘焙时再被像素化着色器分层）
const COL_BODY := Color("#4f544e")
const COL_ABDOMEN := Color("#3b3f3b")
const COL_STRIPE := Color("#9aa08f")
const COL_LEG_A := Color("#5a6059")
const COL_LEG_B := Color("#484e48")
const COL_JOINT := Color("#737a70")
const COL_EYE := Color("#d1292b")
const COL_FANG := Color("#cdd0bb")

# 八条腿：side +1 = +Z 侧（左），-1 = -Z 侧（右）；slot 0 前 1 中前 2 中后 3 后
const LEG_X := [-0.36, -0.12, 0.12, 0.38]
const LEG_SPREAD := [-1.15, -0.45, 0.30, 1.05]   # 前腿朝前(-X)伸，后腿朝后(+X)伸
const LEG_ROOTS := [
	[0, 1], [1, 1], [2, 1], [3, 1],      # leg0..3 = L1..L4（+Z 一侧，从前到后）
	[0, -1], [1, -1], [2, -1], [3, -1],  # leg4..7 = R1..R4（-Z 一侧，从前到后）
]
# 每条腿的步态参数：[相位偏移(周期比例), 推后帧数(8帧循环里), 摆动方向反转]
# 规则：R1/L1 左右反相像人走路；R4/L4 与 R1/L1 同频、反向、推后 1 帧；
#       R3/L3 跟随 R1/L1 推后 2 帧；R2/L2 跟随 R4/L4 再推后 1 帧。
const LEG_GAIT := [
	[0.5, 0.0, false],  # L1
	[0.5, 2.0, true],   # L2 = L4 再推后 1 帧（R4/L4 本身推后 1 帧）
	[0.5, 2.0, false],  # L3 = L1 推后 2 帧
	[0.5, 1.0, true],   # L4 反向，推后 1 帧
	[0.0, 0.0, false],  # R1
	[0.0, 2.0, true],   # R2 = R4 再推后 1 帧
	[0.0, 2.0, false],  # R3 = R1 推后 2 帧
	[0.0, 1.0, true],   # R4 反向，推后 1 帧
]

var _verts := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()
var _bones := PackedInt32Array()
var _weights := PackedFloat32Array()
var _indices := PackedInt32Array()

var _skeleton: Skeleton3D
var _bone_names: Array[String] = []
var _leg_bone_idx: Array = []        # [leg][0..2] bone index
var _bone_rest_global: Array[Transform3D] = []


func _init() -> void:
	var root_node := Node3D.new()
	root_node.name = "StalkerRig"
	_build_skeleton()
	root_node.add_child(_skeleton)
	_skeleton.owner = root_node
	_build_mesh_node(root_node)
	_add_walk_animation(root_node)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://assets/spiders"))
	# 保留一份可编辑的 .tscn 源文件，方便后续人工微调骨骼/动画
	var packed := PackedScene.new()
	packed.pack(root_node)
	ResourceSaver.save(packed, OUT_TSCN)
	_export_glb(root_node)
	quit(0)


# ---------- 骨架 ----------

func _build_skeleton() -> void:
	_skeleton = Skeleton3D.new()
	_skeleton.name = "Skeleton3D"
	_bone_names.clear()
	_bone_rest_global.clear()
	_add_bone("body", -1, Transform3D(Basis.IDENTITY, Vector3.ZERO))
	_leg_bone_idx.clear()
	var seg_lens: Array[float] = [0.17, 0.42, 0.64]
	for leg in LEG_ROOTS.size():
		var x: float = LEG_X[LEG_ROOTS[leg][0]]
		var s: float = float(LEG_ROOTS[leg][1])
		var spread: float = LEG_SPREAD[LEG_ROOTS[leg][0]]
		var hip := Vector3(x, -0.06, s * 0.26)
		# 三节方向：基节水平向外；腿节斜上外；胫节斜下外落地
		# x 分量只由槽位(spread)决定，不能乘 s，否则右侧腿的前后会反
		var d0 := Vector3(spread * 0.22, 0.02, s * 0.97).normalized()
		var d1 := Vector3(spread * 0.30, 0.95, s * 0.72).normalized()
		var d2 := Vector3(spread * 0.26, -0.88, s * 0.56).normalized()
		var p0 := hip
		var p1 := p0 + d0 * seg_lens[0]
		var p2 := p1 + d1 * seg_lens[1]
		var chain: Array[int] = []
		var prev := 0
		var origins := [p0, p1, p2]
		var dirs := [d0, d1, d2]
		var names := ["coxa", "femur", "tibia"]
		for k in 3:
			var idx := _add_bone("leg%d_%s" % [leg, names[k]], prev,
				Transform3D(_aim_basis(dirs[k]), origins[k]))
			chain.append(idx)
			prev = idx
		_leg_bone_idx.append(chain)
	# 统一把“全局 rest”换算成相对父骨骼的 local rest 写回 Skeleton3D
	for i in _bone_names.size():
		var parent := _skeleton.get_bone_parent(i)
		var local := _bone_rest_global[i]
		if parent >= 0:
			local = _bone_rest_global[parent].affine_inverse() * local
		_skeleton.set_bone_rest(i, local)
	# 关键：glTF 导出读取的是骨骼 pose 而非 rest；不 reset 会把所有骨骼导出在原点
	_skeleton.reset_bone_poses()


func _add_bone(bone_name: String, parent: int, global_rest: Transform3D) -> int:
	var idx := _skeleton.add_bone(bone_name)
	_bone_names.append(bone_name)
	_skeleton.set_bone_parent(idx, parent)
	_bone_rest_global.append(global_rest)
	return idx


func _aim_basis(dir: Vector3) -> Basis:
	# 骨骼 Y 轴沿腿节方向；X 轴尽量贴近世界 X，抬腿时绕它转
	var y := dir.normalized()
	var x := Vector3.RIGHT - y * y.dot(Vector3.RIGHT)
	if x.length() < 0.05:
		x = Vector3.FORWARD - y * y.dot(Vector3.FORWARD)
	x = x.normalized()
	var z := x.cross(y).normalized()
	return Basis(x, y, z)


# ---------- 网格 ----------

func _build_mesh_node(root_node: Node3D) -> void:
	_build_body()
	_build_legs()
	var mesh := ArrayMesh.new()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _verts
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_BONES] = _bones
	arrays[Mesh.ARRAY_WEIGHTS] = _weights
	arrays[Mesh.ARRAY_INDEX] = _indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.92
	mat.metallic = 0.0
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	mesh.surface_set_material(0, mat)
	var mi := MeshInstance3D.new()
	mi.name = "SpiderMesh"
	mi.mesh = mesh
	mi.skeleton = NodePath("../Skeleton3D")
	mi.skin = _make_skin()
	root_node.add_child(mi)
	mi.owner = root_node


func _make_skin() -> Skin:
	var skin := Skin.new()
	for i in _bone_names.size():
		skin.add_bind(i, _bone_rest_global[i].affine_inverse())
	return skin


func _emit_tri(a: Vector3, b: Vector3, c: Vector3, color: Color, bone: int) -> void:
	var n := (b - a).cross(c - a).normalized()
	# 面朝内时翻转绕序，保证法线朝外
	var base := _verts.size()
	for p in [a, b, c]:
		_verts.append(p)
		_normals.append(n)
		_colors.append(color)
		_bones.append(bone)
		_bones.append(0)
		_bones.append(0)
		_bones.append(0)
		_weights.append(1.0)
		_weights.append(0.0)
		_weights.append(0.0)
		_weights.append(0.0)
	_indices.append_array([base, base + 1, base + 2])


func _emit_quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color, bone: int, flip := false) -> void:
	if flip:
		_emit_tri(a, c, b, color, bone)
		_emit_tri(a, d, c, color, bone)
	else:
		_emit_tri(a, b, c, color, bone)
		_emit_tri(a, c, d, color, bone)


func _build_body() -> void:
	# 头胸部（-X 方向）与腹部（+X），低面数平直着色
	_emit_ellipsoid(Vector3(-0.30, 0.02, 0.0), Vector3(0.30, 0.22, 0.27), COL_BODY, 0, 8, 10, -1.0)
	_emit_ellipsoid(Vector3(0.24, 0.09, 0.0), Vector3(0.44, 0.30, 0.38), COL_ABDOMEN, 0, 8, 12, 0.24)
	# 腹背浅色横纹（按 x 分段着色，像素化后是清楚的背纹）
	_emit_ellipsoid(Vector3(0.10, 0.11, 0.0), Vector3(0.40, 0.305, 0.385), COL_STRIPE, 0, 6, 12, 0.24, true)
	# 螯肢与毒牙（头前下方）
	_emit_ellipsoid(Vector3(-0.56, -0.10, 0.10), Vector3(0.09, 0.07, 0.07), COL_FANG, 0, 4, 6, -1.0)
	_emit_ellipsoid(Vector3(-0.56, -0.10, -0.10), Vector3(0.09, 0.07, 0.07), COL_FANG, 0, 4, 6, -1.0)
	# 四只红眼（头前两侧各两只）
	for ex in [-0.56, -0.48]:
		for ez in [0.10, 0.17, -0.10, -0.17]:
			_emit_ellipsoid(Vector3(ex, 0.05, ez), Vector3(0.038, 0.038, 0.038), COL_EYE, 0, 3, 5, -1.0)


func _build_legs() -> void:
	var seg_lens: Array[float] = [0.17, 0.42, 0.64]
	for leg in LEG_ROOTS.size():
		var chain: Array = _leg_bone_idx[leg]
		var pts: Array[Vector3] = []
		for k in 3:
			pts.append(_bone_rest_global[chain[k]].origin)
		# 脚底 = 胫节末端
		var foot: Vector3 = pts[2] + _bone_rest_global[chain[2]].basis.y * seg_lens[2]
		var radii := [0.075, 0.062, 0.048, 0.016]
		var colors := [COL_JOINT, COL_LEG_A, COL_LEG_B, COL_LEG_B]
		for k in 3:
			var a: Vector3 = pts[k]
			var b: Vector3 = foot if k == 2 else pts[k + 1]
			_emit_prism(a, b, radii[k], radii[k + 1], colors[k], chain[k])
			# 关节球，转动时不露缝
			if k > 0:
				_emit_ellipsoid(a, Vector3.ONE * radii[k] * 1.25, COL_JOINT, chain[k], 4, 6, -1.0)


func _emit_ellipsoid(center: Vector3, radii: Vector3, color: Color, bone: int, rings: int, segs: int, stripe_axis := -1.0, stripe_only := false) -> void:
	var grid: Array = []
	for r in rings + 1:
		var v := float(r) / float(rings)
		var phi := v * PI
		var row: Array[Vector3] = []
		for s in segs:
			var theta := TAU * float(s) / float(segs)
			var p := Vector3(sin(phi) * cos(theta), cos(phi), sin(phi) * sin(theta))
			row.append(center + Vector3(p.x * radii.x, p.y * radii.y, p.z * radii.z))
		grid.append(row)
	for r in rings:
		for s in segs:
			var a: Vector3 = grid[r][s]
			var b: Vector3 = grid[r][(s + 1) % segs]
			var c: Vector3 = grid[r + 1][(s + 1) % segs]
			var d: Vector3 = grid[r + 1][s]
			var mid := (a + b + c + d) * 0.25
			if stripe_only:
				# 只在腹部背面画条纹：y 高于中心、且 x 落在两段亮纹区间
				var top := mid.y > center.y + radii.y * 0.45
				var band := absf(mid.x - (center.x + 0.06)) < 0.075 \
					or absf(mid.x - (center.x + 0.22)) < 0.075 \
					or absf(mid.x - (center.x + 0.36)) < 0.055
				if not top or not band:
					continue
				# 条纹略微浮在腹部表面外，避免与腹部共面闪烁
				var outward := Vector3(mid.x - center.x, mid.y - center.y, mid.z - center.z).normalized()
				a += outward * 0.012
				b += outward * 0.012
				c += outward * 0.012
				d += outward * 0.012
			_emit_quad(b, a, d, c, color, bone)
	# 条纹 mesh 稍微外扩，法线朝外即可


func _emit_prism(a: Vector3, b: Vector3, ra: float, rb: float, color: Color, bone: int, sides := 6) -> void:
	var axis := (b - a).normalized()
	var ref := Vector3.RIGHT if absf(axis.dot(Vector3.RIGHT)) < 0.85 else Vector3.FORWARD
	var u := axis.cross(ref).normalized()
	var v := axis.cross(u).normalized()
	var ring_a: Array[Vector3] = []
	var ring_b: Array[Vector3] = []
	for i in sides:
		var ang := TAU * float(i) / float(sides)
		var dir := u * cos(ang) + v * sin(ang)
		ring_a.append(a + dir * ra)
		ring_b.append(b + dir * rb)
	for i in sides:
		var j := (i + 1) % sides
		_emit_quad(ring_a[i], ring_a[j], ring_b[j], ring_b[i], color, bone)
	# 末端封口
	for i in sides:
		var j := (i + 1) % sides
		_emit_tri(ring_a[0], ring_a[j], ring_a[i], color.darkened(0.1), bone)
		_emit_tri(ring_b[0], ring_b[i], ring_b[j], color.darkened(0.1), bone)


# ---------- 动画 ----------

func _add_walk_animation(root_node: Node3D) -> void:
	var player := AnimationPlayer.new()
	player.name = "AnimationPlayer"
	root_node.add_child(player)
	player.owner = root_node
	var lib := AnimationLibrary.new()
	player.add_animation_library("", lib)

	var anim := Animation.new()
	anim.length = WALK_LENGTH
	anim.loop_mode = Animation.LOOP_LINEAR
	# 身体：轻微上下起伏 + 左右小幅摇摆
	var body_pos := anim.add_track(Animation.TYPE_POSITION_3D)
	anim.track_set_path(body_pos, NodePath("Skeleton3D:body"))
	var body_rot := anim.add_track(Animation.TYPE_ROTATION_3D)
	anim.track_set_path(body_rot, NodePath("Skeleton3D:body"))

	# 八条腿的根节（整条腿抬起+前后摆）和胫节（屈伸）
	var leg_tracks: Array = []
	for leg in LEG_ROOTS.size():
		var root_idx: int = _leg_bone_idx[leg][0]
		var tibia_idx: int = _leg_bone_idx[leg][2]
		var t_root := anim.add_track(Animation.TYPE_ROTATION_3D)
		anim.track_set_path(t_root, NodePath("Skeleton3D:" + _bone_names[root_idx]))
		var t_tibia := anim.add_track(Animation.TYPE_ROTATION_3D)
		anim.track_set_path(t_tibia, NodePath("Skeleton3D:" + _bone_names[tibia_idx]))
		leg_tracks.append([leg, t_root, t_tibia])

	for k in WALK_KEYS + 1:
		var t := float(k) / float(WALK_KEYS)
		var time := t * WALK_LENGTH
		# 身体起伏：一个步态周期起伏两次
		var bob := sin(t * TAU * 2.0) * 0.028
		anim.position_track_insert_key(body_pos, time, Vector3(0.0, bob, 0.0))
		var sway := Basis(Vector3.RIGHT, sin(t * TAU) * 0.035)
		anim.rotation_track_insert_key(body_rot, time, sway.get_rotation_quaternion())
		for entry in leg_tracks:
			var leg: int = entry[0]
			var t_root: int = entry[1]
			var t_tibia: int = entry[2]
			var side: float = float(LEG_ROOTS[leg][1])
			var gait: Array = LEG_GAIT[leg]
			# 相位 = 当前周期位置 + 左右反相偏移 - 推后帧数/8
			var phase := (t + float(gait[0]) - float(gait[1]) / float(WALK_KEYS)) * TAU
			var reversed: bool = gait[2]
			var lift_wave := sin(phase)
			# 正常腿：抬脚时向前摆（-X）；反向腿：抬脚时向后摆
			var forward := -cos(phase) * (-1.0 if reversed else 1.0)
			var lift := maxf(0.0, lift_wave)
			# 绕世界 X 抬腿：+Z 侧腿需要负角才向上
			var rot_x := Basis(Vector3.RIGHT, -side * lift * 0.55)
			# 绕世界 Y 前后摆：+Z 侧腿正角向后，所以向前给负角
			var rot_y := Basis(Vector3.UP, -side * forward * 0.30)
			var world_rot := rot_y * rot_x
			var root_bone: int = _leg_bone_idx[leg][0]
			var root_rest := _bone_rest_global[root_bone].basis
			var pose_basis := world_rot * root_rest
			anim.rotation_track_insert_key(t_root, time, pose_basis.get_rotation_quaternion())
			# 胫节：抬脚时往下折一点（相对腿节反向弯）
			var bend := maxf(0.0, lift_wave) * 0.42
			var tib_bone: int = _leg_bone_idx[leg][2]
			var tib_rest := _bone_rest_global[tib_bone].basis
			var tib_rot := Basis(Vector3.RIGHT, side * bend * 0.9)
			var tib_pose := tib_rot * tib_rest
			anim.rotation_track_insert_key(t_tibia, time, tib_pose.get_rotation_quaternion())
	# glTF 要求循环动画首尾一致，上面 k=WALK_KEYS 时 t=1.0 自动回到起点
	lib.add_animation("Walk", anim)
	_add_hit_animation(lib)
	_add_death_animation(lib)
	_add_windup_animation(lib)
	_add_attack_animation(lib)


# ---------- 招式/状态动画：受击 Hit（2 帧 @15fps）、死亡 Death（6 帧 @12fps） ----------
const ACTION_SCALE := 0.7

func _leg_root_bone(leg: int) -> int:
	return _leg_bone_idx[leg][0]

func _leg_tibia_bone(leg: int) -> int:
	return _leg_bone_idx[leg][2]

func _add_hit_animation(lib: AnimationLibrary) -> void:
	# 受击：身体被向后（+X，头朝 -X 的反方向）顶退并下沉侧倾，八腿同时缩一下，第 2 帧回弹
	var anim := Animation.new()
	anim.length = 2.0 / 15.0
	anim.loop_mode = Animation.LOOP_NONE
	var body_pos := anim.add_track(Animation.TYPE_POSITION_3D)
	anim.track_set_path(body_pos, NodePath("Skeleton3D:body"))
	var body_rot := anim.add_track(Animation.TYPE_ROTATION_3D)
	anim.track_set_path(body_rot, NodePath("Skeleton3D:body"))
	var leg_tracks: Array = []
	for leg in LEG_ROOTS.size():
		var t_root := anim.add_track(Animation.TYPE_ROTATION_3D)
		anim.track_set_path(t_root, NodePath("Skeleton3D:" + _bone_names[_leg_root_bone(leg)]))
		var t_tibia := anim.add_track(Animation.TYPE_ROTATION_3D)
		anim.track_set_path(t_tibia, NodePath("Skeleton3D:" + _bone_names[_leg_tibia_bone(leg)]))
		leg_tracks.append([leg, t_root, t_tibia])
	for k in 2:
		var time := float(k) / 15.0
		var peak := 1.0 if k == 0 else 0.0
		var pos := Vector3(0.13 * ACTION_SCALE * peak, -0.07 * ACTION_SCALE * peak, 0.0)
		if k == 1:
			pos = Vector3(-0.025 * ACTION_SCALE, 0.012 * ACTION_SCALE, 0.0)
		anim.position_track_insert_key(body_pos, time, pos)
		var roll := 0.16 * peak - 0.04 * (1.0 - peak)
		var pitch := -0.14 * peak + 0.04 * (1.0 - peak)
		var basis := Basis(Vector3.RIGHT, roll) * Basis(Vector3(0, 0, 1), pitch)
		anim.rotation_track_insert_key(body_rot, time, basis.get_rotation_quaternion())
		for entry in leg_tracks:
			var leg: int = entry[0]
			var side: float = float(LEG_ROOTS[leg][1])
			var root_bone := _leg_root_bone(leg)
			var rest := _bone_rest_global[root_bone].basis
			var lift_angle := (0.30 * peak - 0.10 * (1.0 - peak))
			var world_rot := Basis(Vector3.RIGHT, -side * lift_angle)
			anim.rotation_track_insert_key(entry[1], time,
				(world_rot * rest).get_rotation_quaternion())
			var tib_bone := _leg_tibia_bone(leg)
			var tib_rest := _bone_rest_global[tib_bone].basis
			# 胫节受击时往里屈一下（第 1 帧回弹略反向）
			var bend := side * (0.55 * peak - 0.18 * (1.0 - peak))
			anim.rotation_track_insert_key(entry[2], time,
				(Basis(Vector3.RIGHT, bend) * tib_rest).get_rotation_quaternion())
	lib.add_animation("Hit", anim)


func _add_death_animation(lib: AnimationLibrary) -> void:
	# 死亡：身体侧翻并沉到地面，八条腿先僵直外张再蜷缩收拢（蜘蛛死后的收腿姿态）
	var anim := Animation.new()
	anim.length = 6.0 / 12.0
	anim.loop_mode = Animation.LOOP_NONE
	var body_pos := anim.add_track(Animation.TYPE_POSITION_3D)
	anim.track_set_path(body_pos, NodePath("Skeleton3D:body"))
	var body_rot := anim.add_track(Animation.TYPE_ROTATION_3D)
	anim.track_set_path(body_rot, NodePath("Skeleton3D:body"))
	
	var leg_tracks: Array = []
	for leg in LEG_ROOTS.size():
		var t_root := anim.add_track(Animation.TYPE_ROTATION_3D)
		anim.track_set_path(t_root, NodePath("Skeleton3D:" + _bone_names[_leg_root_bone(leg)]))
		var t_tibia := anim.add_track(Animation.TYPE_ROTATION_3D)
		anim.track_set_path(t_tibia, NodePath("Skeleton3D:" + _bone_names[_leg_tibia_bone(leg)]))
		leg_tracks.append([leg, t_root, t_tibia])
	for k in 6:
		var time := float(k) / 12.0
		var u := float(k) / 5.0
		var drop := u * u
		var roll := 0.95 * smoothstep(0.0, 1.0, u)
		var pitch := 0.16 * u
		var yaw := -0.10 * u
		anim.position_track_insert_key(body_pos, time,
			Vector3(0.05 * ACTION_SCALE * u, -0.36 * ACTION_SCALE * drop, 0.0))
		var basis := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, roll) * Basis(Vector3(0, 0, 1), pitch)
		anim.rotation_track_insert_key(body_rot, time, basis.get_rotation_quaternion())
		
		for entry in leg_tracks:
			var leg: int = entry[0]
			var side: float = float(LEG_ROOTS[leg][1])
			var curl := smoothstep(0.05, 0.85, u)
			var root_bone := _leg_root_bone(leg)
			var rest := _bone_rest_global[root_bone].basis
			# 先微微外张（0~0.2），再整体向上向内收紧
			var twitch := sin(u * PI) * 0.12
			var lift := 1.05 * curl + twitch
			var forward := 0.35 * curl
			var world_rot := Basis(Vector3.UP, side * forward) * Basis(Vector3.RIGHT, -side * lift)
			anim.rotation_track_insert_key(entry[1], time,
				(world_rot * rest).get_rotation_quaternion())
			var tib_bone := _leg_tibia_bone(leg)
			var tib_rest := _bone_rest_global[tib_bone].basis
			var bend := side * (1.45 * curl + 0.10 * twitch)
			anim.rotation_track_insert_key(entry[2], time,
				(Basis(Vector3.RIGHT, bend) * tib_rest).get_rotation_quaternion())
	lib.add_animation("Death", anim)


# ---------- 前摇 Windup（4 帧 @12fps）与扑击 Attack（6 帧 @12fps） ----------
func _make_state_anim(length: float) -> Animation:
	var anim := Animation.new()
	anim.length = length
	anim.loop_mode = Animation.LOOP_NONE
	return anim

func _add_state_tracks(anim: Animation) -> Array:
	var body_pos := anim.add_track(Animation.TYPE_POSITION_3D)
	anim.track_set_path(body_pos, NodePath("Skeleton3D:body"))
	var body_rot := anim.add_track(Animation.TYPE_ROTATION_3D)
	anim.track_set_path(body_rot, NodePath("Skeleton3D:body"))
	var leg_tracks: Array = []
	for leg in LEG_ROOTS.size():
		var t_root := anim.add_track(Animation.TYPE_ROTATION_3D)
		anim.track_set_path(t_root, NodePath("Skeleton3D:" + _bone_names[_leg_root_bone(leg)]))
		var t_tibia := anim.add_track(Animation.TYPE_ROTATION_3D)
		anim.track_set_path(t_tibia, NodePath("Skeleton3D:" + _bone_names[_leg_tibia_bone(leg)]))
		leg_tracks.append([leg, t_root, t_tibia])
	return [body_pos, body_rot, leg_tracks]


func _add_windup_animation(lib: AnimationLibrary) -> void:
	# 前摇：身体后缩下压、前半身微抬仰头，前两对腿高高抬起张开，后两对腿撑地蓄力
	var anim := _make_state_anim(4.0 / 12.0)
	var tracks: Array = _add_state_tracks(anim)
	var body_pos: int = tracks[0]
	var body_rot: int = tracks[1]
	var leg_tracks: Array = tracks[2]
	for k in 4:
		var time := float(k) / 12.0
		var u := float(k) / 3.0
		var e := smoothstep(0.0, 1.0, u)
		anim.position_track_insert_key(body_pos, time,
			Vector3(0.12 * ACTION_SCALE * e, -0.10 * ACTION_SCALE * e, 0.0))
		var basis := Basis(Vector3(0, 0, 1), -0.18 * e) * Basis(Vector3.RIGHT, 0.04 * e)
		anim.rotation_track_insert_key(body_rot, time, basis.get_rotation_quaternion())
		for entry in leg_tracks:
			var leg: int = entry[0]
			var slot: int = LEG_ROOTS[leg][0]
			var side: float = float(LEG_ROOTS[leg][1])
			var front := slot <= 1
			var root_bone := _leg_root_bone(leg)
			var rest := _bone_rest_global[root_bone].basis
			var lift := (0.62 if front else 0.14) * e
			var forward := (0.30 if front else -0.14) * e
			var world_rot := Basis(Vector3.UP, side * forward) * Basis(Vector3.RIGHT, -side * lift)
			anim.rotation_track_insert_key(entry[1], time, (world_rot * rest).get_rotation_quaternion())
			var tib_bone := _leg_tibia_bone(leg)
			var tib_rest := _bone_rest_global[tib_bone].basis
			var bend := side * ((0.55 if front else -0.18) * e)
			anim.rotation_track_insert_key(entry[2], time, (Basis(Vector3.RIGHT, bend) * tib_rest).get_rotation_quaternion())
	lib.add_animation("Windup", anim)


func _add_attack_animation(lib: AnimationLibrary) -> void:
	# 扑击/撕咬：前压俯冲，身体前探先跃起再砸下，前两对腿向前下方抓咬，后两对腿向后蹬
	var anim := _make_state_anim(6.0 / 12.0)
	var tracks: Array = _add_state_tracks(anim)
	var body_pos: int = tracks[0]
	var body_rot: int = tracks[1]
	var leg_tracks: Array = tracks[2]
	# 每帧的 (前探量, 跃起高度, 俯冲角, 前腿抓咬量, 后腿蹬踏量)
	# 6 帧依次：蓄势下压 → 蹬地起跳前探 → 腾空俯冲 → 落地重砸（压到最低、头朝下） → 回弹 → 归位
	var keys := [
		[0.10, -0.16, 0.04, 0.15, 0.05],
		[0.62, 0.40, 0.22, 0.55, 0.30],
		[1.00, 0.70, 0.52, 0.95, 0.50],
		[1.08, -0.28, 0.60, 1.10, 0.62],
		[0.68, -0.14, 0.28, 0.60, 0.32],
		[0.22, -0.02, 0.04, 0.18, 0.08],
	]
	for k in 6:
		var time := float(k) / 12.0
		var u := float(k) / 5.0
		var d: Array = keys[k]
		anim.position_track_insert_key(body_pos, time,
			Vector3(-float(d[0]) * ACTION_SCALE, float(d[1]) * ACTION_SCALE, 0.0))
		var basis := Basis(Vector3(0, 0, 1), float(d[2])) * Basis(Vector3.RIGHT, 0.05 * sin(u * PI))
		anim.rotation_track_insert_key(body_rot, time, basis.get_rotation_quaternion())
		for entry in leg_tracks:
			var leg: int = entry[0]
			var slot: int = LEG_ROOTS[leg][0]
			var side: float = float(LEG_ROOTS[leg][1])
			var front := slot <= 1
			var root_bone := _leg_root_bone(leg)
			var rest := _bone_rest_global[root_bone].basis
			var strike := float(d[3]) if front else float(d[4])
			var lift := (0.30 if front else 0.10) * strike
			var forward := (0.62 if front else -0.38) * strike
			var world_rot := Basis(Vector3.UP, side * forward) * Basis(Vector3.RIGHT, -side * lift)
			anim.rotation_track_insert_key(entry[1], time, (world_rot * rest).get_rotation_quaternion())
			var tib_bone := _leg_tibia_bone(leg)
			var tib_rest := _bone_rest_global[tib_bone].basis
			var bend := side * ((0.30 if front else -0.15) * strike)
			anim.rotation_track_insert_key(entry[2], time, (Basis(Vector3.RIGHT, bend) * tib_rest).get_rotation_quaternion())
	lib.add_animation("Attack", anim)


func _export_glb(root_node: Node3D) -> void:
	var gltf := GLTFDocument.new()
	var state := GLTFState.new()
	var err := gltf.append_from_scene(root_node, state)
	if err != OK:
		push_error("GLTF append_from_scene 失败: %d" % err)
		return
	err = gltf.write_to_filesystem(state, OUT_GLB)
	print("EXPORT GLB err=%d -> %s" % [err, OUT_GLB])