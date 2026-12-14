extends Node2D

const WALK = preload("res://assets/swordsman-qwen-chibi-walk.png")
const BODY = preload("res://assets/swordsman-qwen-chibi.png")
const CYCLE_DISTANCE := 40.0
const FRAME_DISTANCE := 2.0
const CELL_ANCHOR := Vector2(18, 27.5)
const PIXEL_ANCHOR := CELL_ANCHOR - Vector2(0.5, 0.5)
const WAIST := Vector2(17, 22)
const HANDS := [Vector2i(17, 24), Vector2i(17, 24), Vector2i(20, 23), Vector2i(21, 22)]
const LEG_PALETTES := [
	[Color("#101422"), Color("#202c43"), Color("#2a3d61"), Color("#805244"), Color("#c6936b")],
	[Color("#121625"), Color("#253652"), Color("#3c5682"), Color("#b67c53"), Color("#e5b885")],
]

var skeleton := Skeleton2D.new()
var pelvis: Bone2D
var torso: Bone2D
var hand: Bone2D
var thighs: Array[Bone2D] = []
var shins: Array[Bone2D] = []
var feet: Array[Bone2D] = []
var frame := 0
var plant := 1
var push := 0.0

func _ready() -> void:
	texture_filter = TEXTURE_FILTER_NEAREST
	add_child(skeleton)
	pelvis = _bone(skeleton, "Pelvis", WAIST - PIXEL_ANCHOR, 2.0)
	torso = _bone(pelvis, "Torso", Vector2.ZERO, 16.0)
	torso.set_bone_angle(-PI * 0.5)
	hand = _bone(torso, "SwordHand", Vector2.ZERO, 2.0)
	for side in ["Far", "Near"]:
		var thigh := _bone(pelvis, side + "Thigh", Vector2(-1, -1), 4.0)
		var shin := _bone(thigh, side + "Shin", Vector2(4, 0), 4.0)
		var foot := _bone(shin, side + "Foot", Vector2(4, 0), 2.0)
		thighs.append(thigh)
		shins.append(shin)
		feet.append(foot)
	pose(0.0, Vector2.ZERO)

func _bone(parent: Node2D, bone_name: String, offset: Vector2, length: float) -> Bone2D:
	var bone := Bone2D.new()
	bone.name = bone_name
	bone.position = offset
	bone.set_autocalculate_length_and_angle(false)
	bone.set_length(length)
	bone.rest = bone.transform
	parent.add_child(bone)
	return bone

func pose(distance: float, grip: Vector2) -> void:
	var cycle := fposmod(distance, CYCLE_DISTANCE) / FRAME_DISTANCE
	frame = floori(cycle)
	var step := fposmod(cycle, 10.0)
	var progress := step / 10.0
	plant = int(cycle < 10.0)
	push = smoothstep(0.55, 1.0, progress)
	torso.rotation = deg_to_rad(5.0 + 3.0 * push)
	hand.position = grip / 2.0 - pelvis.position
	for index in 2:
		_pose_leg(index, step, progress)
	queue_redraw()

func grip_offset() -> Vector2:
	return _joint(hand) * 2.0

func _pose_leg(index: int, step: float, progress: float) -> void:
	var planted := index == plant
	var lift := sin(PI * progress)
	var recovery := smoothstep(0.14, 1.0, progress)
	var stride := lerpf(-5.0, 5.0, recovery) - 1.25 * sin(TAU * progress) * maxf(0.0, 1.0 - progress * 2.0)
	var ground := Vector2(17.0 + (4.5 - step if planted else stride), 26.0 if index == 0 else 31.0)
	var heel: Vector2
	var toe: Vector2
	var hip := WAIST + Vector2(-1.0, -1.0 if index == 0 else 1.0)
	if planted:
		# Keep the ball of the foot fixed in world space as the heel rolls up and back.
		toe = ground + Vector2(1.7, 0.0)
		heel = ground - Vector2(2.7, 2.8) * push
	else:
		heel = ground - Vector2(0.0, 4.6 * pow(lift, 0.8))
		toe = heel + Vector2(1.7, 1.5 * (1.0 - progress))
	var ankle := heel - Vector2(0.0, 2.0)
	var knee := Vector2(lerpf(hip.x, heel.x, 0.57), lerpf(hip.y, ankle.y, 0.59))
	if planted:
		knee.x += lerpf(0.6, -0.35, push)
	else:
		knee += Vector2(0.6 + 1.8 * lift, -lift)
	var thigh := thighs[index]
	var shin := shins[index]
	var foot := feet[index]
	thigh.position = hip - WAIST
	thigh.rotation = (knee - hip).angle()
	shin.position.x = hip.distance_to(knee)
	thigh.set_length(shin.position.x)
	shin.rotation = (ankle - knee).angle() - thigh.rotation
	foot.position.x = knee.distance_to(ankle)
	shin.set_length(foot.position.x)
	foot.rotation = (toe - ankle).angle() - thigh.rotation - shin.rotation
	foot.set_length(ankle.distance_to(toe))

func _joint(bone: Bone2D) -> Vector2:
	return to_local(bone.global_position)

func _draw() -> void:
	for index in 2:
		_draw_leg(index)
	var waist := _joint(torso)
	draw_set_transform(waist, torso.rotation)
	var body_origin := -CELL_ANCHOR - waist
	draw_texture_rect_region(WALK, Rect2(body_origin, Vector2(36, 23)),
		Rect2(frame * 72, 0, 72, 46))
	# The original four poses keep any pixels from the fist that extend below the waist.
	var body_frame := frame / 5
	var fist: Vector2i = HANDS[body_frame]
	var cuff := Rect2(Vector2(fist.x - 1, 23), Vector2(4, fist.y - 20))
	draw_texture_rect_region(BODY, Rect2(body_origin + cuff.position, cuff.size),
		Rect2(Vector2((body_frame + 1) * 72, 0) + cuff.position * 2.0, cuff.size * 2.0))
	draw_set_transform(Vector2.ZERO)

func _draw_leg(index: int) -> void:
	var hip := _joint(thighs[index])
	var knee := _joint(shins[index])
	var foot := feet[index]
	var ankle := _joint(foot)
	var heel := ankle + Vector2(0, 2)
	var toe := ankle + Vector2.from_angle(foot.global_rotation) * foot.get_length()
	var colors: Array = LEG_PALETTES[index]
	var width := 3.0 - (0.8 * push if index == plant else 0.0)
	_draw_segment(hip, knee, 2.0, width, colors[0])
	_draw_segment(knee, ankle, width, 1.15, colors[0])
	draw_circle(knee, width, colors[0])
	_draw_segment(hip, knee, 1.0, width - 0.9, colors[1])
	_draw_segment(knee, ankle, width - 0.9, 0.5, colors[1])
	draw_circle(knee, width - 0.9, colors[1])
	draw_line(hip, knee + Vector2(-1, 1), colors[2], 1.0)
	draw_line(heel, toe, colors[0], 3.0)
	draw_line(heel - Vector2.DOWN, toe - Vector2.DOWN, colors[3], 1.6)
	draw_rect(Rect2(ankle, Vector2.ONE), colors[4])

func _draw_segment(from: Vector2, to: Vector2, start_width: float, end_width: float, color: Color) -> void:
	var across := from.direction_to(to).orthogonal()
	draw_colored_polygon(PackedVector2Array([from + across * start_width, to + across * end_width,
		to - across * end_width, from - across * start_width]), color)
