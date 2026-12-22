extends Control
## 小镇俯视地图：主角自己随手画的那张纸（千问按布局数据画成，见 art/hub-city/modular/town_map_art.py）。
## 地名已经写在纸上；这里只叠主角位置，和指着地标时圈出来的红圈。

signal closed
signal travel_requested(id: String)

const ART: Texture2D = preload("res://town/town_map.png")
const MAP_SIZE := Vector2(920, 570)              ## 地图在界面里的大小（设计分辨率 960×600）
const INK := Color("#2c2018")
const PAPER := Color("#efe3c6")
const RED := Color("#b8382a")
const LABEL_OF := {"gate": "回廊之门", "forge": "刀匠工坊", "library": "藏经阁", "board": "告示板"}   ## 地标 → 纸上写的地名
const DIRS := {"front": Vector2.DOWN, "back": Vector2.UP, "left": Vector2.LEFT, "right": Vector2.RIGHT}

var city: Node3D
var font: Font
var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://town/town_map.json"))
var rect: Array = info.rect
var hover := ""


func _init() -> void:
	visible = false
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mouse_filter = Control.MOUSE_FILTER_STOP


func _process(_dt: float) -> void:
	if not visible:
		return
	size = get_viewport_rect().size
	queue_redraw()


func origin() -> Vector2:
	return ((size - MAP_SIZE) * 0.5).floor()


## 世界坐标 (x, z) → 屏幕
func to_map(p: Vector2) -> Vector2:
	return origin() + (p - Vector2(rect[0], rect[1])) / Vector2(rect[2] - rect[0], rect[3] - rect[1]) * MAP_SIZE


## 地标在纸上占的范围：建筑加上写在旁边的地名
func spot(pt: Dictionary) -> Rect2:
	var k := MAP_SIZE.x / float(rect[2] - rect[0])            # 每米多少像素
	var r := Rect2(to_map(pt.pos) - Vector2(14, 20), Vector2(28, 28))
	for l: Array in info.labels:
		if l[0] == LABEL_OF[pt.id]:
			var half: Vector2 = Vector2(l[0].length() * l[3], l[3]) * 0.5 / 8.0 * k       # 字号按每米 8 像素的原稿记
			r = r.merge(Rect2(to_map(Vector2(l[1], l[2])) - half, half * 2.0))
	return r


## 鼠标或手指落在哪个地标上
func hit(at: Vector2) -> String:
	for pt: Dictionary in city.layout.points:
		if spot(pt).grow(6).has_point(at):
			return pt.id
	return ""


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		hover = hit(e.position)
	elif (e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT) or (e is InputEventScreenTouch and e.pressed):
		accept_event()
		var id := hit(e.position)
		if id != "":
			travel_requested.emit(id)
		elif not Rect2(origin(), MAP_SIZE).has_point(e.position) or close_rect().has_point(e.position):
			closed.emit()


func close_rect() -> Rect2:
	return Rect2(origin() + Vector2(MAP_SIZE.x - 122, 14), Vector2(104, 30))


func _text(t: String, center: Vector2, fs: int, col: Color) -> void:
	var w := font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var at := (center + Vector2(-w * 0.5, fs * 0.36)).floor()
	draw_string_outline(font, at, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 5, Color(PAPER, 0.9))
	draw_string(font, at, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


## 随手圈的红圈：绕一圈多一点，首尾对不齐
func _scribble(r: Rect2) -> void:
	var pts := PackedVector2Array()
	for i in 41:
		var a := -2.2 + i / 40.0 * TAU * 1.12
		pts.append(r.get_center() + Vector2(cos(a), sin(a)) * r.size * (0.62 + 0.05 * sin(a * 1.7 + 1.0) + 0.0016 * i))
	draw_polyline(pts, Color(RED, 0.9), 2.5, true)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.03, 0.025, 0.04, 0.78))
	draw_texture_rect(ART, Rect2(origin(), MAP_SIZE), false)
	for pt: Dictionary in city.layout.points:
		if hover == pt.id:
			_scribble(spot(pt))
	# 主角：红墨箭头指向面朝方向，外面一圈慢慢扩散
	var h := to_map(Vector2(city.player.position.x, city.player.position.z))
	var t := fmod(Time.get_ticks_msec() / 1200.0, 1.0)
	draw_arc(h, 8.0 + 14.0 * t, 0, TAU, 28, Color(RED, 0.9 * (1.0 - t)), 2.0, true)
	var f: Vector2 = DIRS.get(city.facing, Vector2.DOWN)
	var s := f.orthogonal()
	var tri := PackedVector2Array([h + f * 12, h - f * 8 + s * 9, h - f * 3, h - f * 8 - s * 9])
	draw_colored_polygon(tri, RED)
	draw_polyline(tri + PackedVector2Array([tri[0]]), PAPER, 2.0, true)
	_text("点这里收起" if city.prompt_key == "" else "M / Esc 收起", close_rect().get_center(), 14, INK)
	_text("点地标直接过去", origin() + Vector2(MAP_SIZE.x * 0.5, MAP_SIZE.y - 18), 13, INK)
