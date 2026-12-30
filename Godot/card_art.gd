extends RefCounted
## 卡牌立绘：战场上的掉落物、HUD、弹窗、整备界面都从这里画。
## 正式图是埃及壁画风格，路径填进 data/cards.json 的 art 就会用上；没填的画一块砂岩占位。

const Data = preload("res://data_registry.gd")
const FONT: Font = preload("res://assets/fonts/coldsteel_font.ttf")
const STONE := Color("#c9aa76")
const CARVED := Color("#5a4028")
const FULL := 90.0                         ## 窄于这个宽度只画石底和大字，花纹挤在一起看不清

static var _textures := {}                 ## 每帧都在画，图留着不重复读盘


static func big(on: CanvasItem, rect: Rect2, card: Dictionary) -> void:
	var def := Data.big_card(card.card)
	_paint(on, rect, def.murals[card.mural].art, def.glyph, def.color_val, int(card.mural))


static func small(on: CanvasItem, rect: Rect2, id: String) -> void:
	var def := Data.small_card(id)
	_paint(on, rect, def.art, def.glyph, def.color_val, 0)


static func _paint(on: CanvasItem, rect: Rect2, art: String, glyph: String, ink: Color, variant: int) -> void:
	if art != "":
		if not _textures.has(art):
			_textures[art] = load(art)
		on.draw_texture_rect(_textures[art], rect, false)
		return
	var deep := ink.darkened(clampf(ink.get_luminance() * 0.9, 0.25, 0.7))      # 颜色浅的多压暗些，在石头上才看得清
	on.draw_rect(rect, STONE.darkened(0.06 * variant))
	var middle := rect.get_center()
	if rect.size.x >= FULL:
		var band := rect.size.y * 0.07
		var teeth := int(rect.size.x / 16.0)
		var wide := rect.size.x / teeth
		for y: float in [rect.position.y + 6.0, rect.end.y - 6.0 - band]:
			on.draw_rect(Rect2(rect.position.x, y, rect.size.x, band), CARVED)
			for i in teeth:
				var x := rect.position.x + i * wide
				on.draw_colored_polygon(PackedVector2Array([Vector2(x, y + band), Vector2(x + wide * 0.5, y + 2.0), Vector2(x + wide, y + band)]),
					deep if (i + variant) % 2 == 0 else STONE)
		var step := 22.0
		var top := rect.position.y + band + 26.0
		var rows := int((rect.size.y - band * 2.0 - 44.0) / step)
		for i in rows:
			_sign(on, Vector2(rect.position.x + 15.0, top + i * step), (i * 5 + variant * 2) % 6)
			_sign(on, Vector2(rect.end.x - 15.0, top + i * step), (i * 7 + variant * 3 + 1) % 6)
		on.draw_circle(middle, rect.size.x * 0.27, Color(deep, 0.22))
		on.draw_arc(middle, rect.size.x * 0.27, 0.0, TAU, 40, deep, 2.0)
		_text(on, "占位", Vector2(middle.x, rect.end.y - band - 16.0), 12, CARVED)
	_text(on, glyph, middle, int(rect.size.x * (0.36 if rect.size.x >= FULL else 0.62)), deep)
	on.draw_rect(rect, CARVED, false, 2.0 if rect.size.x >= FULL else 1.0)


## 伪象形文字：日、水、鸟、眼、安卡、杖
static func _sign(on: CanvasItem, at: Vector2, kind: int) -> void:
	match kind:
		0:
			on.draw_arc(at, 5.0, 0.0, TAU, 16, CARVED, 1.5)
			on.draw_circle(at, 1.5, CARVED)
		1:
			for y: float in [-3.0, 3.0]:
				on.draw_polyline(PackedVector2Array([at + Vector2(-7, y), at + Vector2(-3.5, y - 3), at + Vector2(0, y), at + Vector2(3.5, y - 3), at + Vector2(7, y)]), CARVED, 1.5)
		2:
			on.draw_colored_polygon(PackedVector2Array([at + Vector2(-6, 2), at + Vector2(2, -6), at + Vector2(6, -4), at + Vector2(1, 4)]), CARVED)
			on.draw_line(at + Vector2(0, 3), at + Vector2(0, 7), CARVED, 1.5)
		3:
			on.draw_polyline(PackedVector2Array([at + Vector2(-7, 0), at + Vector2(0, -5), at + Vector2(7, 0), at + Vector2(0, 4), at + Vector2(-7, 0)]), CARVED, 1.5)
			on.draw_circle(at, 2.0, CARVED)
		4:
			on.draw_arc(at + Vector2(0, -4), 3.0, 0.0, TAU, 12, CARVED, 1.5)
			on.draw_line(at + Vector2(0, -1), at + Vector2(0, 7), CARVED, 1.5)
			on.draw_line(at + Vector2(-4, 1), at + Vector2(4, 1), CARVED, 1.5)
		5:
			on.draw_line(at + Vector2(0, -7), at + Vector2(0, 7), CARVED, 1.5)
			on.draw_line(at + Vector2(0, -7), at + Vector2(5, -4), CARVED, 1.5)


static func _text(on: CanvasItem, text: String, center: Vector2, size: int, color: Color) -> void:
	var wide := FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	on.draw_string(FONT, center + Vector2(-wide * 0.5, size * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)
