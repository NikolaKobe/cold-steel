class_name ReaperSprites
extends Node2D
## 葬刀蛛的逐帧像素图，画进 ReaperTroop 的离屏画布。图和关节由 art/spider-boss/redesign_preview/m3d/v2/pack.py 导出。
## 所有帧压在一个 frames.bin 里，播到哪帧解哪帧：八个朝向近四千帧，全展开要占几百 MB 显存。
## 二阶段和一阶段同一套图，播快一点，刀刃换成毒液色。刀光、被钉住的主角也在这里画。

const LEG_TIP := 3                                     # 每条腿 4 个关节，最后一个是脚尖
const ARM := {"R": 6, "L": 7}                          # 关节点里第几组
const TRAIL := 0.085                                   # 刀光拖多久
const TRAIL_STEPS := 12
const TRAIL_COLORS := [Color("f8f8f4"), Color("ccccc3"), Color("92918d")]      # 从新到旧
const VENOM_TRAIL := [Color("bceb35"), Color("6e9411"), Color("54730d")]
const VENOM := {"ccccc3": "bceb35", "9e9d98": "6e9411", "66645d": "54730d"}    # 刃面的中间几档换成毒液，最亮的刃口留着
const COAT := 15.0                                     # 离刀身连线多少格以内算刀（刀是弯的）
const SPARK := 0.10
const HERO := 48.0                                     # hero.png 每格多大

static var _books := {}                                # 目录 → {meta, bytes, normal, venom, hero}

var book := {}
var joints_of := Callable()                            # (动作, 秒, 朝向) → 这一刻的关节
var act := ""
var base := ""
var time := 0.0                                        # 按一阶段的快慢算的秒数
var frame := -1
var facing := 0
var venom := false
var pinned := false
var _picture := Sprite2D.new()
var _under := Node2D.new()                             # 刀光；朝上时还有主角
var _over := Node2D.new()                              # 主角和穿过他的刀尖、火花


static func book_of(dir: String) -> Dictionary:
	if not _books.has(dir):
		var meta: Variant = JSON.parse_string(FileAccess.get_file_as_string(dir + "frames.json"))
		var bytes := FileAccess.get_file_as_bytes(dir + "frames.bin")
		if not meta is Dictionary or bytes.is_empty():
			push_error("Boss sprites %s failed to load" % dir)
			_books[dir] = {}
			return {}
		var normal := PackedColorArray([Color.TRANSPARENT])
		var green := PackedColorArray([Color.TRANSPARENT])
		for hex: String in meta.palette:
			normal.append(Color(hex))
			green.append(Color(VENOM.get(hex, hex)))
		normal.resize(40)
		green.resize(40)
		_books[dir] = {"meta": meta, "bytes": bytes, "normal": normal, "venom": green, "hero": load(dir + "hero.png")}
	return _books[dir]


## 这个动作用哪一套图、这一秒是第几帧。二阶段按一阶段的图加快播
static func frame_at(dir: String, act_: String, seconds: float) -> Dictionary:
	var meta: Dictionary = book_of(dir).meta
	var root := act_.trim_prefix("p2_")
	var count: int = meta.frames[root][0].size()
	if root == "walk":
		return {"act": root, "time": seconds, "frame": posmod(floori(seconds / float(meta.walk.seconds) * count), count), "count": count, "loop": true}
	var moves := DataRegistry.boss_moves()
	var t: float = seconds * float(moves[root].seconds) / float(moves[act_].seconds)
	var at := roundi(t * float(meta.fps))
	var loop: bool = moves[root].loop
	return {"act": root, "time": t, "frame": posmod(at, count) if loop else clampi(at, 0, count - 1), "count": count, "loop": loop}


## 三维关节（骨架单位：前、右、上）在画布上离脚下中心多远
static func flat(at: Vector3, facing_: int, cell: float) -> Vector2:
	var ground := Vector2(at.x, at.y).rotated(facing_ * PI / 4.0)
	return Vector2(ground.x, ground.y * ReaperTroop.TILT - at.z * sqrt(1.0 - ReaperTroop.TILT * ReaperTroop.TILT)) * cell


static func joint(row: Array, index: int) -> Vector3:
	return Vector3(row[index * 3], row[index * 3 + 1], row[index * 3 + 2]) * 0.1


func setup(dir: String, joints: Callable) -> void:
	book = book_of(dir)
	joints_of = joints
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var look := ShaderMaterial.new()
	look.shader = preload("res://spiders2d/reaper_sprites.gdshader")
	_picture.material = look
	_picture.centered = false
	look.set_shader_parameter("palette", book.normal)
	look.set_shader_parameter("venom", book.venom)
	_picture.texture = ImageTexture.new()
	_under.draw.connect(_draw_under)
	_over.draw.connect(_draw_over)
	for child: Node in [_under, _picture, _over]:
		add_child(child)


func show_frame(act_: String, at: Dictionary, facing_: int, venom_: bool, pinned_: bool) -> void:
	if act_ != act or at.frame != frame or facing_ != facing or _picture.texture.get_width() == 0:
		var row: Array = book.meta.frames[at.act][facing_][at.frame]
		var raw: PackedByteArray = book.bytes.slice(int(row[4]), int(row[4]) + int(row[5])).decompress(int(row[2]) * int(row[3]), FileAccess.COMPRESSION_DEFLATE)
		_picture.texture.set_image(Image.create_from_data(int(row[2]), int(row[3]), false, Image.FORMAT_L8, raw))
		_picture.position = Vector2(row[0] - book.meta.anchor[0], row[1] - book.meta.anchor[1])
	act = act_
	base = at.act
	time = at.time
	frame = at.frame
	facing = facing_
	venom = venom_
	pinned = pinned_
	_picture.material.set_shader_parameter("coat", COAT if venom else 0.0)
	if venom:
		var row: Array = joints_of.call(base, time, facing)
		var lines := PackedVector4Array()
		for side: String in ARM:
			var a := _flat(joint(row, ARM[side] * 4 + 2)) - _picture.position
			var b := _flat(joint(row, ARM[side] * 4 + 3)) - _picture.position
			lines.append(Vector4(a.x, a.y, b.x, b.y))
		_picture.material.set_shader_parameter("blades", lines)
	_under.queue_redraw()
	_over.queue_redraw()


func _flat(at: Vector3) -> Vector2:
	return flat(at, facing, float(book.meta.cell))


## 镰刀的腕和尖在某一秒的位置：帧与帧之间绕着身子转过去，弧线才圆
func _blade(side: String, seconds: float) -> Array[Vector3]:
	var fps := float(book.meta.fps)
	var k := seconds * fps
	var a: Array = joints_of.call(base, floorf(k) / fps, facing)
	var b: Array = joints_of.call(base, ceilf(k) / fps, facing)
	var out: Array[Vector3] = []
	for i: int in [ARM[side] * 4 + 2, ARM[side] * 4 + 3]:
		var p := joint(a, i)
		var q := joint(b, i)
		var part := k - floorf(k)
		var spot := Vector2.from_angle(lerp_angle(Vector2(p.x, p.y).angle(), Vector2(q.x, q.y).angle(), part)) * lerpf(Vector2(p.x, p.y).length(), Vector2(q.x, q.y).length(), part)
		out.append(Vector3(spot.x, spot.y, lerpf(p.z, q.z, part)))
	return out


func _draw_under() -> void:
	if facing >= 5:                                    # 朝上时刀在身子前方＝画面更远处，都垫到身后
		_draw_sparks()
		_draw_hero()
	var colors: Array = VENOM_TRAIL if venom else TRAIL_COLORS
	for row: Array in book.meta.trails.get(base, []):
		if time < row[0] or time > float(row[1]) + TRAIL:
			continue
		var last: Array[Vector2] = []
		for i in TRAIL_STEPS + 1:
			var age := float(i) / TRAIL_STEPS              # 0 在刀上，1 在尾巴
			var when := time - age * TRAIL
			if when < row[0]:
				break
			if when > row[1]:
				continue
			var blade := _blade(row[2], when)
			var edge: Array[Vector2] = [_flat(blade[0].lerp(blade[1], lerpf(0.55, 1.0, age))), _flat(blade[1])]
			if not last.is_empty():
				var color: Color = colors[mini(int(age * colors.size()), colors.size() - 1)]
				_under.draw_primitive(PackedVector2Array([last[0], last[1], edge[1], edge[0]]), PackedColorArray([color, color, color, color]), PackedVector2Array())
			last = edge


func _draw_over() -> void:
	if facing < 5:
		_draw_sparks()
		_draw_hero()


func _draw_sparks() -> void:
	for e: Dictionary in DataRegistry.boss_moves()[base].events:      # 双镰相击迸火花
		if e.name == "clash" and time >= e.t and time < float(e.t) + SPARK:
			var k: float = (time - float(e.t)) / SPARK
			var now: Array = joints_of.call(base, float(e.t), facing)
			var at := _flat((joint(now, ARM.R * 4 + 3) + joint(now, ARM.L * 4 + 3)) * 0.5)
			for i in 8:
				var way := Vector2.from_angle(TAU * (i + 0.5) / 8.0)
				_over_or_under().draw_line((at + way * (3.0 + 12.0 * k)).round(), (at + way * (9.0 + 12.0 * k)).round(), TRAIL_COLORS[0] if k < 0.5 else TRAIL_COLORS[1], 2.0 if k < 0.5 else 1.0)


## 投技：主角穿在右镰尖上，甩出去以后飞出去落地。真身这时不画（battlefield._draw_player）
func _draw_hero() -> void:
	if not pinned or base != "grab_hit":
		return
	var v: Dictionary = book.meta.victim
	var p: Array = v.at[frame]
	var flash := float(v.flash[frame])
	_over_or_under().draw_set_transform(_flat(Vector3(p[0], p[1], p[2])).round(), deg_to_rad(-float(v.angle[facing][frame])))
	_over_or_under().draw_texture_rect_region(book.hero, Rect2(-HERO * 0.5, -HERO * 0.5, HERO, HERO), Rect2(posmod(facing + 4, 8) * HERO, 0.0, HERO, HERO), Color(1.0, 1.0 - 0.59 * flash, 1.0 - 0.65 * flash))
	_over_or_under().draw_set_transform(Vector2.ZERO)
	if facing < 5 and frame < int(v.release):              # 穿过身子的那截刀尖
		var row: Array = joints_of.call(base, time, facing)
		var wrist := _flat(joint(row, ARM.R * 4 + 2))
		var tip := _flat(joint(row, ARM.R * 4 + 3))
		var root := wrist.lerp(tip, 0.80)
		var side := (tip - wrist).normalized().orthogonal() * 2.5
		var light: Color = TRAIL_COLORS[0]
		var dark: Color = VENOM_TRAIL[1] if venom else Color("9e9d98")
		_over.draw_primitive(PackedVector2Array([root + side, root, tip]), PackedColorArray([light, light, light]), PackedVector2Array())
		_over.draw_primitive(PackedVector2Array([root, root - side, tip]), PackedColorArray([dark, dark, dark]), PackedVector2Array())


func _over_or_under() -> Node2D:
	return _over if facing < 5 else _under
