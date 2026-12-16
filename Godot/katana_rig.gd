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
const STROKES: Array[Vector2] = [
	Vector2(0.14, 0.43), Vector2(0.14, 0.48), Vector2(0.14, 0.57), Vector2(0.14, 0.47),
]
const SWEEP_OFFSETS: Array[Vector2] = [
	Vector2(-1.30, 1.10), Vector2(-0.19, 0.008), Vector2(-1.10, TAU - 1.10), Vector2(-1.72, 1.45),
]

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
	var angle := attack_angle(move, aim, side, progress)
	var axis := Vector2.from_angle(lerpf(aim, angle, 1.0 if move == 2 else 0.72))
	var reach := 21.0 if move == 1 else 18.0
	var extended := origin + Vector2(axis.x, axis.y * 0.83) * reach
	var raise_arm := smoothstep(STRIKE_FRAME_START, 0.26 if move == 2 else 0.23, progress)
	var lower_arm := smoothstep(0.52 if move == 2 else 0.43, STRIKE_FRAME_END, progress)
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
	canvas.draw_set_transform(canvas.to_local(blade.global_position),
		blade.global_rotation - canvas.global_rotation, projection)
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
	canvas.draw_set_transform(Vector2.ZERO)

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
	var stroke := STROKES[move]
	var sweep := SWEEP_OFFSETS[move]
	if move == 1:
		return aim + side * lerpf(sweep.x, sweep.y, smoothstep(0.0, stroke.x + 0.04, progress))
	var offset: float
	if progress < stroke.x:
		offset = lerpf(sweep.x * 0.82, sweep.x, smoothstep(0.0, stroke.x, progress))
	elif progress < stroke.y:
		var cutting := inverse_lerp(stroke.x, stroke.y, progress)
		offset = lerpf(sweep.x, sweep.y, smoothstep(0.0, 1.0, cutting))
	else:
		var settled := TAU - 0.25 if move == 2 else sweep.y * 0.45
		offset = lerpf(sweep.y, settled, smoothstep(stroke.y + 0.05, 1.0, progress))
	return aim + side * offset

static func smear_radius(move: int) -> float:
	return BLADE_LENGTH + (4.0 if move == 3 else 1.0)

func draw_smear(canvas: Node2D, move: int, aim: float, side: float, progress: float,
		tint_override := Color(0.0, 0.0, 0.0, 0.0), grip_at := Callable()) -> void:
	var stroke := STROKES[move]
	var fade := 1.0 - smoothstep(stroke.y, stroke.y + 0.14, progress)
	if progress <= stroke.x or fade <= 0.0:
		return
	var use_shared_grip := grip_at.is_valid()
	if move == 1:
		var pivot: Vector2 = grip_at.call(progress) if use_shared_grip else canvas.to_local(blade.global_position)
		var strength := smoothstep(stroke.x, stroke.x + 0.09, progress) * fade
		canvas.draw_set_transform(pivot, attack_angle(move, aim, side, progress))
		var thrust_tint := Color(1.0, 1.0, 1.0, strength)
		if tint_override.a > 0.0:
			thrust_tint = Color(tint_override.r, tint_override.g, tint_override.b, strength)
		canvas.draw_texture_rect(THRUST_SMEAR, Rect2(12.0, -12.0, 54.0, 24.0), false, thrust_tint)
		canvas.draw_set_transform(Vector2.ZERO)
		return

	var finish := minf(progress, stroke.y)
	var begin := maxf(stroke.x, finish - (0.22 if move == 2 else 0.13))
	var first := attack_angle(move, aim, side, begin)
	var last := attack_angle(move, aim, side, finish)
	var span := absf(last - first)
	if span < 0.04:
		return
	var opacity := fade * smoothstep(0.04, 0.49, span)
	var outer := smear_radius(move)
	var tint := Color(0.57, 1.0, 0.84, opacity) if move == 3 else Color(0.9, 0.98, 1.0, opacity)
	if tint_override.a > 0.0:
		tint = Color(tint_override.r, tint_override.g, tint_override.b, opacity)
	var colors := PackedColorArray([tint])
	# Project one texture onto short quads following the swept blade.
	var count := ceili(span / 0.13)
	var direction := Vector2.from_angle(first)
	var previous_grip: Vector2 = grip_at.call(begin) if use_shared_grip else _attack_grip(move, aim, side, begin)
	for i in count:
		var u0 := float(i) / count
		var u1 := float(i + 1) / count
		var time := lerpf(begin, finish, u1)
		var next := Vector2.from_angle(attack_angle(move, aim, side, time))
		var next_grip: Vector2 = grip_at.call(time) if use_shared_grip else _attack_grip(move, aim, side, time)
		var inner0 := lerpf(outer - 5.0, 12.0, u0)
		var inner1 := lerpf(outer - 5.0, 12.0, u1)
		var a := previous_grip + direction * inner0
		var b := previous_grip + direction * outer
		var c := next_grip + next * outer
		var d := next_grip + next * inner1
		canvas.draw_primitive(PackedVector2Array([a, b, c]), colors,
			PackedVector2Array([Vector2(u0, 0), Vector2(u0, 1), Vector2(u1, 1)]), SLASH_SMEAR)
		canvas.draw_primitive(PackedVector2Array([a, c, d]), colors,
			PackedVector2Array([Vector2(u0, 0), Vector2(u1, 1), Vector2(u1, 0)]), SLASH_SMEAR)
		direction = next
		previous_grip = next_grip
