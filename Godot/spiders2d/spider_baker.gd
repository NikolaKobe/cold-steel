class_name SpiderBaker
extends RefCounted
## 把骨架动画拼成图集：行 = 动作 × 视角（前、后），列 = 帧；动作顺序见 SpiderRig.actions()。
## 全程真像素：部件图（spiders2d/skins/）1 点就是成品 1 点，颜色照搬、不混色、没有半透明。
## 关节和身体中心都落在整格上，身体转角分档，所以姿势没变时像素一点不动。

const VIEWS: Array[String] = ["front", "back"]
const INK := Color8(18, 14, 24)
const TURN := PI / 12.0                                # 身体转角一档 15 度，小幅摇摆不转图
const SHADE_PAD := Vector2i(32, 18)                    # 影子图每格比身子图四周多留的地方
const SIDES: Array[Vector2i] = [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]


## 图集里一格多大
static func cell_of(kind: String) -> Vector2i:
	var rig := DataRegistry.spider_kind(kind)
	return Vector2i(int(rig.cell[0]), int(rig.cell[1]))


static func row_of(kind: String, action: String, view: String) -> int:
	return SpiderRig.actions(kind).find(action) * VIEWS.size() + VIEWS.find(view)


static func columns(kind: String) -> int:
	var out := 0
	for action: String in SpiderRig.actions(kind):
		out = maxi(out, int(SpiderRig.spec_of(kind, action).frames))
	return out


static func frame_at(kind: String, action: String, time: float) -> int:
	var frames := int(SpiderRig.spec_of(kind, action).frames)
	var at := int(time / SpiderRig.seconds_of(kind, action) * frames)
	return posmod(at, frames) if SpiderRig.loops(kind, action) else clampi(at, 0, frames - 1)


## 蛛巢主光的方向：离地每高 1，影子往 (右, 朝镜头) 挪多少
static func light() -> Vector2:
	var key: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/cavern.json")).key
	var way := Basis.from_euler(Vector3(-deg_to_rad(key.pitch), deg_to_rad(key.yaw), 0.0)) * Vector3.FORWARD
	return Vector2(way.x, way.z) / -way.y


## 影子图集：行与身子图一致；左半边给朝右的，右半边给朝左的（画的时候左右翻，光的方向不能跟着翻）
static func bake_shade(kind: String) -> Image:
	var cell := cell_of(kind) + SHADE_PAD * 2
	var wide := columns(kind)
	var sheet := Image.create_empty(cell.x * wide * 2, cell.y * SpiderRig.actions(kind).size() * VIEWS.size(), false, Image.FORMAT_RGBA8)
	var art := _parts(kind)
	for view in VIEWS:
		var spider := SpiderRig.create(kind, view)
		for mirror in 2:
			spider.shade = light() * Vector2(-1.0 if mirror == 1 else 1.0, 1.0)
			for action: String in SpiderRig.actions(kind):
				var frames := int(SpiderRig.spec_of(kind, action).frames)
				for i in frames:
					spider.pose(action, float(i) / (frames if SpiderRig.loops(kind, action) else maxi(frames - 1, 1)))
					sheet.blit_rect(_shade(spider, art, cell), Rect2i(Vector2i.ZERO, cell), Vector2i(i + mirror * wide, row_of(kind, action, view)) * cell)
		spider.free()
	sheet.convert(Image.FORMAT_LA8)
	return sheet


## 一帧影子：腿照着关节画，头和肚子是压扁的椭圆，全黑一层，不分前后
static func _shade(spider: SpiderRig, art: Dictionary, cell: Vector2i) -> Image:
	var scale := float(spider.rig.scale)
	var anchor := Vector2(spider.rig.anchor[0], spider.rig.anchor[1]) + Vector2(SHADE_PAD)
	var out := Image.create_empty(cell.x, cell.y, false, Image.FORMAT_RGBA8)
	var spot := func(node: Node2D, at := Vector2.ZERO) -> Vector2i:
		return Vector2i((_whole(node, spider) * at * scale + anchor).round())
	for id: String in ["abdomen", "head"]:
		var part: Image = art[spider.parts[id].get_meta("part")]
		var half := Vector2(part.get_width() * 0.5, part.get_width() * 0.27) * _whole(spider.parts[id], spider).x.length()
		var mid := Vector2(spot.call(spider.bones[id]))
		for y in cell.y:
			for x in cell.x:
				if ((Vector2(x, y) - mid) / half).length_squared() <= 1.0:
					out.set_pixel(x, y, Color.BLACK)
	for side in 2:
		for i in spider.rig.legs.size():
			var id := "%d%d" % [side, i]
			var claw: Bone2D = spider.bones["claw" + id]
			var joints: Array[Vector2i] = [spot.call(spider.bones["femur" + id]), spot.call(spider.bones["tibia" + id]), spot.call(claw), spot.call(claw, Vector2(claw.get_length(), 0.0))]
			for k in 3:
				_limb(out, art[spider.parts[["femur", "tibia", "claw"][k] + id].get_meta("part")], joints[k], joints[k + 1])
	for y in cell.y:
		for x in cell.x:
			if out.get_pixel(x, y).a > 0.5:
				out.set_pixel(x, y, Color.BLACK)
	return out


static func bake(kind: String) -> Image:
	var cell := cell_of(kind)
	var sheet := Image.create_empty(cell.x * columns(kind), cell.y * SpiderRig.actions(kind).size() * VIEWS.size(), false, Image.FORMAT_RGBA8)
	var art := _parts(kind)
	var turned := {}
	for view in VIEWS:
		var spider := SpiderRig.create(kind, view)
		for action: String in SpiderRig.actions(kind):
			var frames := int(SpiderRig.spec_of(kind, action).frames)
			for i in frames:
				spider.pose(action, float(i) / (frames if SpiderRig.loops(kind, action) else maxi(frames - 1, 1)))
				sheet.blit_rect(_compose(spider, art, turned, cell), Rect2i(Vector2i.ZERO, cell), Vector2i(i, row_of(kind, action, view)) * cell)
		spider.free()
	return sheet


## 部件名 → 裁到内容的小图
static func _parts(kind: String) -> Dictionary:
	var rig := DataRegistry.spider_kind(kind)
	var skin := Image.load_from_file(ProjectSettings.globalize_path("res://spiders2d/skins/%s.png" % kind))
	var out := {}
	for part: String in rig.parts:
		var c: Array = rig.parts[part].cell
		var image := skin.get_region(Rect2i(int(c[0] / rig.density), int(c[1] / rig.density), int(c[2] / rig.density), int(c[3] / rig.density)))
		var used := image.get_used_rect()
		if used.has_area():
			out[part] = image.get_region(used)
	return out


## 拼一帧：由远到近一层层盖，每层自己描一圈墨边
static func _compose(spider: SpiderRig, art: Dictionary, turned: Dictionary, cell: Vector2i) -> Image:
	var scale := float(spider.rig.scale)
	var anchor := Vector2(spider.rig.anchor[0], spider.rig.anchor[1])
	var out := Image.create_empty(cell.x, cell.y, false, Image.FORMAT_RGBA8)
	var spot := func(node: Node2D, at := Vector2.ZERO) -> Vector2i:
		return Vector2i((_whole(node, spider) * at * scale + anchor).round())
	var layers := []                                       # [层次, 图, 明暗]
	for id: String in ["abdomen", "head"]:
		var layer: Node2D = spider.parts[id]
		var t := _whole(layer, spider)
		var step := posmod(roundi(t.x.angle() / TURN), 24)
		var grow := Vector2(_step(t.x.length()), _step(t.y.length()))
		var flip := t.determinant() < 0.0
		var key := [layer.get_meta("part"), step, grow, flip]
		if not turned.has(key):
			turned[key] = _turn(art[key[0]], step * TURN, grow, flip)
		var image := Image.create_empty(cell.x, cell.y, false, Image.FORMAT_RGBA8)
		image.blit_rect(turned[key], Rect2i(Vector2i.ZERO, turned[key].get_size()), spot.call(layer) - turned[key].get_size() / 2)
		layers.append([layer.z_index, image, layer.modulate.r])
	for side in 2:
		if spider.rig.fangs and spider.parts["fang%d" % side].visible:
			var bone: Node2D = spider.bones["fang%d" % side]
			var image := Image.create_empty(cell.x, cell.y, false, Image.FORMAT_RGBA8)
			_limb(image, art.fang, spot.call(bone), spot.call(bone, Vector2(float(spider.rig.parts.fang.length), 0.0)))
			layers.append([spider.parts["fang%d" % side].z_index, image, 1.0])
		for i in spider.rig.legs.size():
			var id := "%d%d" % [side, i]
			var claw: Bone2D = spider.bones["claw" + id]
			var joints: Array[Vector2i] = [spot.call(spider.bones["femur" + id]), spot.call(spider.bones["tibia" + id]), spot.call(claw), spot.call(claw, Vector2(claw.get_length(), 0.0))]
			var image := Image.create_empty(cell.x, cell.y, false, Image.FORMAT_RGBA8)
			for k in [2, 1, 0]:                               # 大腿压住小腿，小腿压住爪
				var layer: Node2D = spider.parts[["femur", "tibia", "claw"][k] + id]
				_limb(image, art[layer.get_meta("part")], joints[k], joints[k + 1])
			layers.append([spider.parts["femur" + id].z_index, image, spider.parts["femur" + id].modulate.r])
	layers.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for layer: Array in layers:
		var image: Image = layer[1]
		var used := image.get_used_rect()
		for y in range(maxi(used.position.y - 1, 0), mini(used.end.y + 1, cell.y)):
			for x in range(maxi(used.position.x - 1, 0), mini(used.end.x + 1, cell.x)):
				var c := image.get_pixel(x, y)
				if c.a > 0.5:
					out.set_pixel(x, y, Color(c.r * layer[2], c.g * layer[2], c.b * layer[2]))
				elif SIDES.any(func(d: Vector2i) -> bool: return used.has_point(Vector2i(x, y) + d) and image.get_pixel(x + d.x, y + d.y).a > 0.5):
					out.set_pixel(x, y, INK)
	return out


## 胀缩也分档：一成以内的呼吸不拉伸，免得花纹重排
static func _step(grow: float) -> float:
	return 1.0 + snappedf(grow - 1.0, 0.18)


## 节点相对整只蜘蛛的变换（不用进场景树）
static func _whole(node: Node2D, spider: SpiderRig) -> Transform2D:
	var out := node.transform
	var up := node.get_parent()
	while up != spider:
		out = (up as Node2D).transform * out
		up = up.get_parent()
	return out


## 身体的一节转到某一档：先按像素画的规则放大四倍再转，斜边不碎，颜色不变
static func _turn(part: Image, angle: float, grow: Vector2, flip: bool) -> Image:
	if angle == 0.0 and not flip and grow.is_equal_approx(Vector2.ONE):
		return part
	var big := _double(_double(part))
	var half := Vector2(part.get_size()) * 0.5
	var side := ceili(half.length() * maxf(grow.x, grow.y)) * 2 + 2
	if angle == 0.0:                                        # 奇偶要和原图一致，不然会错半格
		var size := Vector2i((Vector2(part.get_size()) * grow).round())
		var out := part.duplicate() as Image
		out.resize(size.x, size.y, Image.INTERPOLATE_NEAREST)
		if flip:
			out.flip_y()
		return out
	var turned := Image.create_empty(side, side, false, Image.FORMAT_RGBA8)
	for y in side:
		for x in side:
			var at := (Vector2(x + 0.5, y + 0.5) - Vector2(side, side) * 0.5).rotated(-angle) / grow
			if flip:
				at.y = -at.y
			var from := Vector2i(((at + half) * 4.0).floor())
			if Rect2i(Vector2i.ZERO, big.get_size()).has_point(from):
				turned.set_pixel(x, y, big.get_pixelv(from))
	return turned


## 像素画放大两倍（Scale2x）：只挑旁边已有的颜色，把阶梯接成斜线
static func _double(from: Image) -> Image:
	var size := from.get_size()
	var out := Image.create_empty(size.x * 2, size.y * 2, false, Image.FORMAT_RGBA8)
	for y in size.y:
		for x in size.x:
			var e := from.get_pixel(x, y)
			var b := from.get_pixel(x, maxi(y - 1, 0))
			var h := from.get_pixel(x, mini(y + 1, size.y - 1))
			var d := from.get_pixel(maxi(x - 1, 0), y)
			var f := from.get_pixel(mini(x + 1, size.x - 1), y)
			var mix := b != h and d != f
			out.set_pixel(x * 2, y * 2, d if mix and d == b else e)
			out.set_pixel(x * 2 + 1, y * 2, f if mix and b == f else e)
			out.set_pixel(x * 2, y * 2 + 1, d if mix and d == h else e)
			out.set_pixel(x * 2 + 1, y * 2 + 1, f if mix and h == f else e)
	return out


## 从整格 a 到整格 b 画一节腿：长度跟着两头走，粗细不变，受光的一边始终朝上
static func _limb(on: Image, part: Image, a: Vector2i, b: Vector2i) -> void:
	var size := part.get_size()
	var way := Vector2(b - a)
	var along := way.normalized() if way != Vector2.ZERO else Vector2.RIGHT
	var across := along.orthogonal() * -1.0
	if across.y < -0.001 or (absf(across.y) <= 0.001 and across.x > 0.0):
		across = -across
	var long := way.length() + 1.0
	var box := Rect2i(a, Vector2i.ZERO).expand(b).grow(ceili(size.y * 0.5) + 1).intersection(Rect2i(Vector2i.ZERO, on.get_size()))
	for y in range(box.position.y, box.end.y):
		for x in range(box.position.x, box.end.x):
			var at := Vector2(Vector2i(x, y) - a)
			var from := Vector2i(floori((at.dot(along) + 0.5) / long * size.x), floori(at.dot(across) + size.y * 0.5 + 0.001))
			if Rect2i(Vector2i.ZERO, size).has_point(from) and part.get_pixelv(from).a > 0.5:
				on.set_pixel(x, y, part.get_pixelv(from))
