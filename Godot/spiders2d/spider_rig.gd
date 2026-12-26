class_name SpiderRig
extends Skeleton2D
## 蜘蛛的 2D 分层骨架：每个部件挂在自己的骨骼上，这里只算位置，像素由 SpiderBaker 拼。
## 落脚点在地面上按 3D 算，再用镜头俯角投到画面，所以斜着走时远近两侧的腿步幅自然不同。
## 公共骨架、步态和每种蜘蛛的差异在 data/spider_rig.json，合并后的结果由 DataRegistry.spider_kind() 给出。

const VIEWS := {"front": PI / 4.0, "back": -PI / 4.0}   # 地面上的朝向：右下、右上

var view := "front"
var rig: Dictionary                                     # 这一种合并后的骨架
var extra_power := 1.0                                # 附加特效剩几成
var bones := {}
var parts := {}
var shade := Vector2.ZERO                             # 不为零时摆的是影子：每个点按离地高度顺着光挪到地面上，单位高度挪 (右, 朝镜头)
var _squash: float
var _rise: float
var _yaw := 0.0
var _pitch := 0.0
var _roll := 0.0
var _hop := 0.0
var _flipped := false
var _head := Vector3.ZERO


const ROLL_AXIS := 8.0                                  # 翻滚轴离地高度
## 关键姿势的通道和默认值，含义见 spider_rig.json 的说明
const CHANNELS := {
	"move": [0.0, 0.0], "pitch": 0.0, "roll": 0.0, "hop": 0.0, "abdomen": [0.0, 0.0, 1.0], "fang": 0.0, "curl": 0.0,
	"legs": [[0, 0, 0], [0, 0, 0], [0, 0, 0], [0, 0, 0]], "right": [[0, 0, 0], [0, 0, 0], [0, 0, 0], [0, 0, 0]],
}


static func create(kind: String, facing: String) -> SpiderRig:
	var out := SpiderRig.new()
	out.rig = DataRegistry.spider_kind(kind)
	out.view = facing
	out._build()
	return out


func _build() -> void:
	var pitch := deg_to_rad(float(rig.pitch))
	_squash = sin(pitch)
	_rise = cos(pitch)
	var root := _bone("root", self)
	_bone("head", root)
	_layer("head", "head_" + view)
	_bone("abdomen", root)
	_layer("abdomen", "abdomen_" + view)
	for i in rig.extras.size():
		var id := "extra%d" % i
		_bone(id, bones[rig.extras[i].on])
	for side in 2:
		if rig.fangs:
			_bone("fang%d" % side, bones.head)
			_layer("fang%d" % side, "fang")
		for i in rig.legs.size():
			var id := "%d%d" % [side, i]
			_bone("femur" + id, root)
			_bone("tibia" + id, bones["femur" + id])
			_bone("claw" + id, bones["tibia" + id])
			for part: String in ["femur", "tibia", "claw"]:
				_layer(part + id, rig.legs[i].get("tip", part) if part == "claw" else part)


func _bone(id: String, parent: Node) -> Bone2D:
	var bone := Bone2D.new()
	bone.name = id
	bone.set_autocalculate_length_and_angle(false)
	bone.set_length(4.0)
	bone.rest = Transform2D.IDENTITY
	parent.add_child(bone)
	bones[id] = bone
	return bone


## 一个部件的位置、层次和明暗；像素由 SpiderBaker 拼
func _layer(id: String, part: String) -> void:
	var layer := Node2D.new()
	layer.name = "layer"
	layer.z_as_relative = false
	layer.set_meta("part", part)
	bones[id].add_child(layer)
	parts[id] = layer


## 身体坐标（前、右、高）→ 画面
func _project(at: Vector3, yaw: float) -> Vector2:
	var x := at.x * cos(yaw) - at.y * sin(yaw)
	var z := at.x * sin(yaw) + at.y * cos(yaw)
	if shade != Vector2.ZERO:
		return Vector2(x + at.z * shade.x, (z + at.z * shade.y) * _squash)
	return Vector2(x, z * _squash - at.z * _rise)


## 一条腿在步相 p 时脚的前后位移和离地高度
static func foot_at(p: float, gait: Dictionary) -> Vector2:
	p = fposmod(p, 1.0)
	var duty := float(gait.duty)
	if p < duty:                                          # 着地：匀速向后，脚钉在地上
		return Vector2(lerpf(0.5, -0.5, p / duty) * float(gait.stride), 0.0)
	var t := (p - duty) / (1.0 - duty)
	return Vector2(-cos(t * PI) * 0.5 * float(gait.stride), sin(pow(t, 0.8) * PI) * float(gait.lift))


## 不打滑时身体前进的速度（最终像素/秒）
static func speed_of(kind: String, gait_name: String) -> float:
	var spec := DataRegistry.spider_kind(kind)
	var gait: Dictionary = spec.gaits[gait_name]
	return float(gait.stride) * float(spec.scale) / (float(gait.duty) * float(gait.period))


## 这种蜘蛛会用到的动作；图集的行按这个顺序排
static func actions(kind: String) -> Array:
	return DataRegistry.spider_kind(kind).actions


static func spec_of(kind: String, action: String) -> Dictionary:
	var spec := DataRegistry.spider_kind(kind)
	return spec.gaits[action] if spec.gaits.has(action) else spec.clips[action]


## 播完一遍的秒数
static func seconds_of(kind: String, action: String) -> float:
	var spec := spec_of(kind, action)
	return float(spec.get("period", spec.get("seconds", 1.0)))


static func loops(kind: String, action: String) -> bool:
	var spec := spec_of(kind, action)
	return spec.has("period") or bool(spec.get("loop", false))


## 摆到某个动作的第 t（0～1）处
func pose(action: String, t: float) -> void:
	if rig.gaits.has(action):
		_pose_gait(rig.gaits[action], t)
	else:
		_pose_clip(rig.clips[action], t)


func _pose_gait(gait: Dictionary, t: float) -> void:
	var body: Dictionary = rig.body
	var beat := t * TAU
	var bob := -cos(beat * 2.0) * float(gait.bob) - float(gait.crouch)   # 一个循环换两次脚，身体起伏两次
	var late := -cos(beat * 2.0 - 1.1) * float(gait.bob) * 1.3 - float(gait.crouch)
	var sway := sin(beat) * deg_to_rad(float(gait.sway))
	_begin(0.0, 0.0, 0.0)
	_head = Vector3(float(body.head[0]) + float(gait.lean), sin(beat) * float(gait.sway) * 0.08, float(body.head[1]) + bob)
	_put_body("head", _head, sway * 0.5, 1.0)
	# 腹部绕腰摆，比头慢半拍
	var tail := Vector3(float(body.abdomen[0]), -sin(beat - 0.7) * float(gait.sway) * 0.22, float(body.abdomen[1]) + late)
	_put_body("abdomen", tail, -sin(beat - 0.7) * deg_to_rad(float(gait.sway)) * 0.8, 1.0)
	_put_extras(1.0)
	for side in 2:
		var sign_ := 1.0 if side == 0 else -1.0            # 0 = 右侧
		_pose_fang(side, sign_, (8.0 + sin(beat * 2.0 + side) * 7.0) * (1.0 + float(gait.reach) * 0.2))
		for i in rig.legs.size():
			var leg: Dictionary = rig.legs[i]
			var step := foot_at(t + float(leg.phase[side]) + i * float(gait.lag), gait)
			var foot := Vector3(float(leg.foot[0]) + step.x + float(gait.reach) * (1.0 - i * 0.5), sign_ * float(leg.foot[1]), step.y)
			var hip := Vector3(float(leg.hip[0]) + float(gait.lean), sign_ * float(leg.hip[1]), float(leg.hip[2]) + bob)
			_pose_leg(side, i, hip.rotated(Vector3(0, 0, 1), sway * 0.6), foot, clampf(step.y / maxf(float(gait.lift), 0.01), 0.0, 1.0), 0.0)


## 关键姿势之间插值。没写的通道就是默认值；ease 决定到达这个姿势的快慢
static func sample(clip: Dictionary, t: float) -> Dictionary:
	var keys: Array = clip.keys
	var b := 0
	while b < keys.size() - 1 and float(keys[b].t) < t:
		b += 1
	var a := maxi(b - 1, 0)
	var span := float(keys[b].t) - float(keys[a].t)
	var k := clampf((t - float(keys[a].t)) / span, 0.0, 1.0) if span > 0.0 else 1.0
	match str(keys[b].get("ease", "smooth")):
		"in": k = k * k
		"out": k = 1.0 - (1.0 - k) * (1.0 - k)
		_: k = smoothstep(0.0, 1.0, k)
	var out := {}
	for channel: String in CHANNELS:
		out[channel] = _mix(keys[a].get(channel, CHANNELS[channel]), keys[b].get(channel, CHANNELS[channel]), k)
	return out


static func _mix(a: Variant, b: Variant, k: float) -> Variant:
	if a is Array:
		var out := []
		for i in a.size():
			out.append(_mix(a[i], b[i], k))
		return out
	return lerpf(float(a), float(b), k)


func _pose_clip(clip: Dictionary, t: float) -> void:
	var at := sample(clip, t)
	var body: Dictionary = rig.body
	var move := Vector3(at.move[0], 0.0, at.move[1])
	_begin(deg_to_rad(at.pitch), deg_to_rad(at.roll), at.hop)
	_head = _tip(Vector3(float(body.head[0]), 0.0, float(body.head[1]))) + move
	_put_body("head", _head, 0.0, 1.0)
	var tail := _tip(Vector3(float(body.abdomen[0]) + at.abdomen[0], 0.0, float(body.abdomen[1]) + at.abdomen[1])) + move
	_put_body("abdomen", tail, 0.0, at.abdomen[2])
	_put_extras(1.0 - at.curl)
	for side in 2:
		var sign_ := 1.0 if side == 0 else -1.0
		_pose_fang(side, sign_, 8.0 + at.fang)
		for i in rig.legs.size():
			var leg: Dictionary = rig.legs[i]
			var shift := Vector3(at.legs[i][0], at.legs[i][1], at.legs[i][2])
			if side == 0:
				shift += Vector3(at.right[i][0], at.right[i][1], at.right[i][2])
			var rest := Vector3(float(leg.foot[0]) + shift.x, sign_ * (float(leg.foot[1]) + shift.y), shift.z)
			var folded := Vector3(float(leg.foot[0]) * 0.35 + 2.0, sign_ * 3.0, -2.0 - (i % 2) * 2.0)   # 死后脚收到肚子下面
			var hip := _tip(Vector3(float(leg.hip[0]), sign_ * float(leg.hip[1]), float(leg.hip[2]))) + move
			_pose_leg(side, i, hip, rest.lerp(folded + move, at.curl), clampf(shift.z / 6.0, 0.0, 1.0), at.curl)


## 整只的姿态：仰头、绕前后轴翻滚、离地。front/back 的前后层次也在这里定
func _begin(pitch: float, roll: float, hop: float) -> void:
	_yaw = VIEWS[view]
	_pitch = pitch
	_roll = roll
	_hop = hop
	_flipped = cos(roll) < 0.0
	bones.root.position = Vector2.ZERO
	parts.abdomen.z_index = 20 if view == "front" else 60
	parts.head.z_index = 50


## 绕腰仰俯
func _tip(at: Vector3) -> Vector3:
	var pivot := Vector2(2.0, 7.5)
	var p := (Vector2(at.x, at.z) - pivot).rotated(_pitch) + pivot
	return Vector3(p.x, at.y, p.y)


## 身体坐标 → 画面，带上翻滚和离地
func _place(at: Vector3) -> Vector2:
	var p := Vector2(at.y, at.z - ROLL_AXIS).rotated(_roll)
	return _project(Vector3(at.x, p.x, p.y + ROLL_AXIS + _hop), _yaw)


## 身体的一节。仰俯时跟着前后轴在画面里的倾角转；翻过去以后沿前后轴上下颠倒，肚皮压暗
func _put_body(id: String, at: Vector3, angle: float, grow: float) -> void:
	var axis := _project(Vector3(1, 0, 0), _yaw).angle()
	var tilt := angle_difference(axis, _project(Vector3(cos(_pitch), 0, sin(_pitch)), _yaw).angle())
	_put(bones[id], _place(at), angle + tilt * (-1.0 if _flipped else 1.0))
	var layer: Node2D = parts[id]
	var thin := lerpf(0.82, 1.0, absf(cos(_roll)))
	layer.rotation = axis * 2.0 if _flipped else 0.0
	layer.scale = Vector2(grow, grow * thin * (-1.0 if _flipped else 1.0))
	var shift: Array = rig.parts[id + "_" + view].get("offset", [0.0, 0.0])
	layer.position = Vector2(shift[0], float(shift[1]) * (-1.0 if _flipped else 1.0)).rotated(layer.rotation) * grow
	var shade := float(rig.belly_shade) if _flipped else 1.0
	layer.modulate = Color(shade, shade, shade)


## 挂在身体上的特效（背火）跟着那一节走；power 是剩几成，死后熄灭
func _put_extras(power: float) -> void:
	extra_power = power
	for i in rig.extras.size():
		var at: Array = rig.extras[i][view]
		_put(bones["extra%d" % i], Vector2(at[0], at[1]).rotated(-bones[rig.extras[i].on].rotation), 0.0)


## 某个动作第 frame 帧时各个附加特效的 [特效名, 位置（最终像素，已乘体型）, 剩几成]
static func extras_of(kind: String, action: String, facing: String) -> Array:
	var spider := create(kind, facing)
	var frames := int(spec_of(kind, action).frames)
	var out := []
	for f in frames:
		spider.pose(action, float(f) / (frames if loops(kind, action) else maxi(frames - 1, 1)))
		var now := []
		for i in spider.rig.extras.size():
			var body: Bone2D = spider.bones[spider.rig.extras[i].on]
			var at: Vector2 = spider.bones.root.transform * body.transform * spider.bones["extra%d" % i].position
			now.append([spider.rig.extras[i].fx, at * float(spider.rig.scale), spider.extra_power])
		out.append(now)
	spider.free()
	return out


## 嘴的位置（体型 1 的像素，相对脚下中心），远程弹从这里出来
func mouth() -> Vector2:
	var spec: Array = rig.body.fang
	var ahead := Vector2(float(spec[0]) + 1.5 - float(rig.body.head[0]), float(spec[2]) - float(rig.body.head[1])).rotated(_pitch)
	return _place(_head + Vector3(ahead.x, 0.0, ahead.y))


## 某个动作出手那一刻嘴的位置（最终像素，已乘体型）
static func muzzle_of(kind: String, action: String, facing: String) -> Vector2:
	var spider := create(kind, facing)
	spider.pose(action, float(spec_of(kind, action).get("release", 0.0)))
	var out := spider.mouth() * float(spider.rig.scale)
	spider.free()
	return out


func _pose_fang(side: int, sign_: float, open: float) -> void:
	if not rig.fangs:
		return
	var spec: Array = rig.body.fang
	var ahead := Vector2(float(spec[0]) - float(rig.body.head[0]), float(spec[2]) - float(rig.body.head[1])).rotated(_pitch)
	var at := _head + Vector3(ahead.x, sign_ * float(spec[1]), ahead.y)
	var bone: Bone2D = bones["fang%d" % side]
	var angle := deg_to_rad(78.0) + sign_ * deg_to_rad(open) * 0.6
	if _flipped:
		angle = _project(Vector3(1, 0, 0), _yaw).angle() * 2.0 - angle
	angle += angle_difference(_project(Vector3(1, 0, 0), _yaw).angle(), _project(Vector3(cos(_pitch), 0, sin(_pitch)), _yaw).angle())
	bone.position = (_place(at) - bones.head.position).rotated(-bones.head.rotation)
	bone.rotation = angle - bones.head.rotation
	bone.rest = bone.transform
	parts["fang%d" % side].z_index = 48 if view == "front" else 10
	parts["fang%d" % side].visible = view == "front"


func _pose_leg(side: int, i: int, hip: Vector3, foot: Vector3, tuck: float, curl: float) -> void:
	var len_: Dictionary = rig.legs[i].get("bones", rig.bones)
	var near := _project(Vector3(0, 1.0 if side == 0 else -1.0, 0), _yaw).y > 0.0
	# 腿在“髋到脚”的竖直平面里弯：r 是离髋的水平距离
	var flat := Vector2(foot.x - hip.x, foot.y - hip.y)
	var out := flat.normalized()
	if curl > 0.0:                                        # 脚收到身下以后，膝盖仍朝外
		var leg: Dictionary = rig.legs[i]
		var outward := Vector2(float(leg.foot[0]) - float(leg.hip[0]), (1.0 if side == 0 else -1.0) * (float(leg.foot[1]) - float(leg.hip[1])))
		out = out.lerp(outward.normalized(), minf(curl * 2.0, 1.0)).normalized()
	var r := flat.dot(out)
	var claw := float(len_.claw)
	var tilt := lerpf(lerpf(0.42, 0.10, tuck), -0.9, curl)   # 爪节向外斜，抬脚时收直，蜷缩时朝里勾
	tilt = lerpf(tilt, float(rig.legs[i].get("raise", 2.3)), smoothstep(8.0, 16.0, foot.z) * (1.0 - curl))   # 举过头顶时爪尖朝外朝上，作势要扑
	var ankle := Vector2(r - sin(tilt) * claw, foot.z + cos(tilt) * claw)
	var from := Vector2(0.0, hip.z)
	var a := float(len_.femur)
	var b := float(len_.tibia)
	var reach := ankle - from
	var d := clampf(reach.length(), absf(a - b) + 0.1, a + b - 0.1)
	var lift := acos(clampf((a * a + d * d - b * b) / (2.0 * a * d), -1.0, 1.0))
	var knee := from + Vector2.from_angle(reach.angle() + lift) * a
	var points: Array[Vector2] = []
	for p: Vector2 in [from, knee, ankle, Vector2(r, foot.z)]:
		points.append(_place(Vector3(hip.x + out.x * p.x, hip.y + out.y * p.x, p.y)))
	var id := "%d%d" % [side, i]
	var base := 70 if near else 0                          # 远侧腿 → 身体（20～60）→ 近侧腿
	# 同一侧里离镜头近的腿在上面
	var depth := i if view == "back" else 3 - i
	var angle := 0.0
	for k in 3:
		var part: String = ["femur", "tibia", "claw"][k]
		var bone: Bone2D = bones[part + id]
		var span := points[k + 1] - points[k]
		bone.position = points[0] if k == 0 else Vector2(points[k].distance_to(points[k - 1]), 0.0)
		bone.rotation = span.angle() - angle
		bone.rest = bone.transform
		bone.set_length(span.length())
		angle = span.angle()
		var layer: Node2D = parts[part + id]
		layer.z_index = base + depth * 3 + (2 - k)
		var shade := 1.0 if near else float(rig.far_shade)
		layer.modulate = Color(shade, shade, shade)


func _put(bone: Bone2D, at: Vector2, angle: float) -> void:
	bone.position = at
	bone.rotation = angle
	bone.rest = bone.transform
