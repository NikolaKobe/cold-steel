extends Node2D

enum BladePart { WHOLE, HANDLE, GUARD_AND_EDGE }

const BLADE = preload("res://assets/katana-player.png")
const STRIKE = preload("res://assets/swordsman-strike.png")
const SLASH_SMEAR = preload("res://assets/katana-slash-smear.png")
const THRUST_SMEAR = preload("res://assets/katana-thrust-smear.png")
const GRIP_PIVOT := Vector2(9.5, 7.5)
const GUARD_START_X := 13.0
const FIST_PIVOTS := [
	Vector2(6, 4), Vector2(6, 5), Vector2(6, 5), Vector2(6, 5),
	Vector2(6, 4), Vector2(6.5, 5), Vector2(6, 5), Vector2(5.5, 5),
]
const HELD_ANGLES := [-0.55, 0.66, PI * 0.5 - 0.55, PI - 0.66, PI + 0.55, PI + 0.65, 0.60, -0.65]
const BLADE_LENGTH := 44.0
const STRIKE_FRAME_START := 0.14
const STRIKE_FRAME_END := 0.58
const RETURN_TO_HELD := 0.82
# Windup ends at x, the cutting stroke ends at y.
# 与 Quaternius UAL2 Regular 三连逐帧对齐的刀光窗口（x = 起挥，y = 收刀）：
# A 斜撩 / B 横抹 / C 大劈，均由右手正手向身前左侧（俯视逆时针）扫过。
const STROKES: Array[Vector2] = [
	Vector2(0.42, 0.64), Vector2(0.36, 0.54), Vector2(0.295, 0.36), Vector2(0.48, 0.63),
]
const SWEEP_OFFSETS: Array[Vector2] = [
	Vector2(0.82, -2.65), Vector2(-1.90, 1.58), Vector2(2.35, -2.45), Vector2(2.10, -2.70),
]
# 刀光像素块边长（世界像素）：与像素主角同网格，整条刀光由方形像素块拼成，不再用平滑矢量渐变
const SMEAR_PIXEL := 2.0
const SMEAR_ALPHA_LEVELS: Array[float] = [0.0, 0.12, 0.24, 0.40, 0.56, 0.72]

var base := Transform2D.IDENTITY          ## 斜视场景里整个角色的透视缩放，由 battlefield.plant() 设置
var skeleton := Skeleton2D.new()
var shoulder: Bone2D
var elbow: Bone2D
var hand: Bone2D
var blade: Bone2D
var windup_grip := Vector2.ZERO
var recovery_grip := Vector2.ZERO

func _ready() -> void:
	add_child(skeleton)
	shoulder = _add_bone(skeleton, "Shoulder", 9.0)
	elbow = _add_bone(shoulder, "Elbow", 9.0)
	elbow.position.x = shoulder.get_length()
	elbow.rest = elbow.transform
	hand = _add_bone(elbow, "Wrist", 5.0)
	hand.position.x = elbow.get_length()
	hand.rest = hand.transform
	blade = _add_bone(hand, "Katana", BLADE_LENGTH)

func _add_bone(parent: Node2D, bone_name: String, length: float) -> Bone2D:
	var bone := Bone2D.new()
	bone.name = bone_name
	bone.set_autocalculate_length_and_angle(false)
	bone.set_length(length)
	bone.rest = Transform2D.IDENTITY
	parent.add_child(bone)
	return bone

func pose(grip: Vector2, angle: float) -> void:
	shoulder.position = grip
	shoulder.rotation = 0.0
	elbow.position = Vector2.ZERO
	elbow.rotation = 0.0
	hand.position = Vector2.ZERO
	hand.rotation = angle

func pose_attack(origin: Vector2, windup: Vector2, recovery: Vector2,
		move: int, aim: float, side: float, progress: float, blade_angle: float) -> void:
	shoulder.position = origin
	windup_grip = windup
	recovery_grip = recovery
	var wrist := _attack_grip(move, aim, side, progress)
	var upper_to_wrist := wrist - origin
	var bend := upper_to_wrist.normalized().orthogonal() * side
	var joint := origin.lerp(wrist, 0.48) + bend * maxf(1.4, 5.0 - upper_to_wrist.length() * 0.19)
	shoulder.rotation = origin.angle_to_point(joint)
	elbow.position = Vector2(origin.distance_to(joint), 0.0)
	var forearm_angle := joint.angle_to_point(wrist)
	elbow.rotation = forearm_angle - shoulder.rotation
	hand.position = Vector2(joint.distance_to(wrist), 0.0)
	hand.rotation = angle_difference(forearm_angle, blade_angle)

func _attack_grip(move: int, aim: float, side: float, progress: float) -> Vector2:
	return attack_grip(shoulder.position, windup_grip, recovery_grip, move, aim, side, progress)

static func attack_grip(origin: Vector2, windup: Vector2, recovery: Vector2,
		move: int, aim: float, side: float, progress: float) -> Vector2:
	var move_index := clampi(move, 0, STROKES.size() - 1)
	var angle := attack_angle(move_index, aim, side, progress)
	var axis := Vector2.from_angle(lerpf(aim, angle, 0.72))
	var extended := origin + Vector2(axis.x, axis.y * 0.83) * 18.0
	var stroke := STROKES[move_index]
	var raise_arm := smoothstep(0.0, stroke.x, progress)
	var lower_arm := smoothstep(stroke.y, 0.95, progress)
	return windup.lerp(extended, raise_arm).lerp(recovery, lower_arm)

static func held_angle(direction: int) -> float:
	return HELD_ANGLES[direction]

static func held_projection(direction: int) -> Vector2:
	if direction == 6:
		return Vector2(0.76, -1.0)
	if direction in [5, 7]:
		return Vector2(0.84, -1.0 if direction == 5 else 1.0)
	return Vector2(1.0, -1.0 if direction in [3, 4] else 1.0)

static func blade_in_front(direction: int) -> bool:
	return direction < 5

func draw_blade(canvas: Node2D, projection: Vector2, part: BladePart = BladePart.WHOLE,
		tint := Color(1.0, 1.0, 1.0, 1.0)) -> void:
	canvas.draw_set_transform_matrix(base * Transform2D(blade.global_rotation - canvas.global_rotation, projection, 0.0,
		canvas.to_local(blade.global_position)))
	if part == BladePart.WHOLE:
		canvas.draw_texture_rect(BLADE, Rect2(-GRIP_PIVOT, BLADE.get_size()), false, tint)
	else:
		var source := Rect2(Vector2.ZERO, BLADE.get_size())
		if part == BladePart.HANDLE:
			source.size.x = GUARD_START_X
		else:
			source.position.x = GUARD_START_X
			source.size.x -= GUARD_START_X
		canvas.draw_texture_rect_region(BLADE, Rect2(source.position - GRIP_PIVOT, source.size), source, tint)
	canvas.draw_set_transform_matrix(base)

func draw_arm(canvas: Node2D, tint: Color) -> void:
	var root := canvas.to_local(shoulder.global_position).round()
	var joint := canvas.to_local(elbow.global_position).round()
	var wrist := canvas.to_local(hand.global_position).round()
	var outline := Color("#131c33") * tint
	canvas.draw_line(root, joint, outline, 10.0)
	canvas.draw_circle(root, 4.5, Color("#244b9b") * tint)
	canvas.draw_circle(joint, 4.0, outline)
	canvas.draw_line(joint, wrist, outline, 8.0)
	canvas.draw_line(root, joint, Color("#296abc") * tint, 6.0)
	canvas.draw_circle(joint, 2.6, Color("#286abd") * tint)
	canvas.draw_line(joint, wrist, Color("#306cbd") * tint, 4.2)
	canvas.draw_line(root - Vector2(0, 2), joint - Vector2(0, 2), Color("#399ce3") * tint, 2.0)

func draw_fist(canvas: Node2D, direction: int, tint: Color) -> void:
	var wrist := canvas.to_local(hand.global_position).round()
	var pivot: Vector2 = FIST_PIVOTS[direction]
	canvas.draw_texture_rect_region(STRIKE, Rect2(wrist - pivot, Vector2(12, 12)),
		Rect2(72, direction * 72, 12, 12), tint)

static func attack_angle(move: int, aim: float, side: float, progress: float) -> float:
	# 新三连为右手固定握法，不再按 direction 左右镜像；side 保留参数兼容旧调用。
	var move_index := clampi(move, 0, STROKES.size() - 1)
	var stroke := STROKES[move_index]
	var sweep := SWEEP_OFFSETS[move_index]
	var offset: float
	if progress < stroke.x:
		offset = lerpf(sweep.x * 0.78, sweep.x, smoothstep(0.0, stroke.x, progress))
	elif progress < stroke.y:
		var cutting := inverse_lerp(stroke.x, stroke.y, progress)
		offset = lerpf(sweep.x, sweep.y, smoothstep(0.0, 1.0, cutting))
	else:
		var settle_end: float = minf(1.0, stroke.y + 0.55)
		offset = lerpf(sweep.y, sweep.y * 0.42, smoothstep(stroke.y + 0.04, settle_end, progress))
	return aim + offset

static func smear_radius(move: int) -> float:
	return BLADE_LENGTH + [2.0, 3.0, 8.0, 10.0][clampi(move, 0, 3)]

func draw_smear(canvas: Node2D, move: int, aim: float, side: float, progress: float,
		tint_override := Color(0.0, 0.0, 0.0, 0.0), grip_at := Callable()) -> void:
	var move_index := clampi(move, 0, STROKES.size() - 1)
	var stroke := STROKES[move_index]
	var fade := 1.0 - smoothstep(stroke.y, stroke.y + 0.14, progress)
	if progress <= stroke.x or fade <= 0.0:
		return
	var use_shared_grip := grip_at.is_valid()
	var finish := minf(progress, stroke.y)
	var begin := maxf(stroke.x, finish - 0.13)
	var first := attack_angle(move, aim, side, begin)
	var last := attack_angle(move, aim, side, finish)
	var span := absf(last - first)
	if span < 0.04:
		return
	var opacity := fade * smoothstep(0.04, 0.49, span)
	var outer := smear_radius(move)
	# 第三式大劈命中时刀光偏青绿，与前两式的冷白刀光区分
	var bright := Color(0.92, 0.99, 1.0) if move != 2 else Color(0.82, 1.0, 0.92)
	var middle := Color(0.66, 0.86, 1.0) if move != 2 else Color(0.55, 0.94, 0.82)
	var dim := Color(0.45, 0.64, 0.9) if move != 2 else Color(0.36, 0.74, 0.66)
	if tint_override.a > 0.0:
		bright = Color(tint_override.r, tint_override.g, tint_override.b).lightened(0.35)
		middle = Color(tint_override.r, tint_override.g, tint_override.b)
		dim = Color(tint_override.r, tint_override.g, tint_override.b).darkened(0.28)
	# 把原来连续的弧形刀光贴图光栅化到 2×2 世界像素的方块网格上：
	# 每列沿半径逐像素采样原贴图剖面（外缘亮月牙约径向 73%~97%，内侧保留淡扫痕），
	# 同一格取最亮的一次采样，再按 5 档固定透明度量化 —— 形状与原弧光一致，但边缘是实打实的像素台阶。
	var step := SMEAR_PIXEL
	var cols := maxi(3, ceili(span * outer / step))
	var cells: Dictionary = {}
	for j in range(cols - 1, -1, -1):
		var u := (float(j) + 0.5) / float(cols)
		var time := lerpf(begin, finish, u)
		var angle := attack_angle(move, aim, side, time)
		var direction := Vector2.from_angle(angle)
		var grip: Vector2 = grip_at.call(time) if use_shared_grip else _attack_grip(move, aim, side, time)
		var inner := lerpf(outer - 5.0, 12.0, u)
		var samples := maxi(2, ceili(outer - inner))
		for k in samples:
			var v := (float(k) + 0.5) / float(samples)
			var radius := lerpf(inner, outer, v)
			var point := grip + direction * radius
			var cell := Vector2i(floori(point.x / step), floori(point.y / step))
			# 原贴图剖面：亮月牙峰在径向约 85%，内侧有约 12% 的淡扫痕
			var core := clampf(1.0 - absf(v - 0.84) / 0.15, 0.0, 1.0)
			var profile := 0.32 + 0.75 * core
			var strength := clampf(opacity * u * profile, 0.0, 1.0)
			if strength <= 0.008:
				continue
			if cells.has(cell) and float(cells[cell][0]) >= strength:
				continue
			var color: Color
			if core > 0.55:
				color = bright
			elif core > 0.2 or v > 0.45:
				color = middle
			else:
				color = dim
			cells[cell] = [strength, color]
		# 亮月牙峰值位置（径向 85%）每列强制落一格：即使尾段亮带不足 1 像素宽，
		# 也能在像素网格上连成一条完整的亮弧线，而不是断断续续的点
		var peak_cell := Vector2i(floori((grip.x + direction.x * lerpf(inner, outer, 0.85)) / step),
			floori((grip.y + direction.y * lerpf(inner, outer, 0.85)) / step))
		var peak_strength := clampf(opacity * u, 0.0, 1.0)
		if not cells.has(peak_cell) or float(cells[peak_cell][0]) < peak_strength:
			cells[peak_cell] = [peak_strength, bright if u > 0.55 else middle]
	# 斜向相邻的两块只在角上相碰时，补一块边相邻的桥接格，让细月牙在像素网格上真正连成台阶
	for cell: Vector2i in cells.keys():
		for diag in [Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]:
			var other: Vector2i = cell + diag
			if not cells.has(other):
				continue
			var side_a := Vector2i(cell.x + diag.x, cell.y)
			if cells.has(side_a):
				continue
			var side_b := Vector2i(cell.x, cell.y + diag.y)
			if cells.has(side_b):
				continue
			var a_strength: float = cells[cell][0]
			var b_strength: float = cells[other][0]
			cells[side_a] = [minf(a_strength, b_strength),
				cells[cell][1] if a_strength >= b_strength else cells[other][1]]
	for cell: Vector2i in cells:
		var raw: float = cells[cell][0]
		var cell_color: Color = cells[cell][1]
		cell_color.a = SMEAR_ALPHA_LEVELS[clampi(ceili(raw * 5.0), 1, 5)]
		canvas.draw_rect(Rect2(Vector2(cell) * step, Vector2(step, step)), cell_color, true)
