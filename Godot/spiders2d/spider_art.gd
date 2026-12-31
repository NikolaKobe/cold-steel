class_name SpiderArt
extends RefCounted
## 一种蜘蛛的烘好图集，和每个动作里嘴、背火的位置。图集由 tests/spider2d_bake.gd 用骨架烘出，存在 baked/。

const SOFT_PAD := 6.0                                  # 与 shaders/sprite_soften.gdshaderinc 一致
const COVERED := 8.0                                   # 加在模糊半径上：被身前的高物挡住
const COVER_ONLY := 16.0                               # 没有贴图的色块（影子）：只挡，不虚

static var _all := {}
var kind: String
var rig: Dictionary
var atlas := CanvasTexture.new()                         
var shades: Texture2D                                  # 影子图集
var muzzle := {}                                       # [动作, 视角] → 出手时嘴的位置
var extras := {}                                       # [动作, 视角] → 每帧的附加特效


static func of(kind_: String) -> SpiderArt:
	if not _all.has(kind_):
		var art := SpiderArt.new()
		art.setup(kind_, load("res://spiders2d/baked/%s.png" % kind_))
		art.shades = load("res://spiders2d/baked/%s_shade.png" % kind_)
		_all[kind_] = art
	return _all[kind_]


func setup(kind_: String, atlas_: Texture2D) -> void:
	kind = kind_
	atlas.diffuse_texture = atlas_
	atlas.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	rig = DataRegistry.spider_kind(kind)
	for action: String in SpiderRig.actions(kind):
		for view: String in SpiderBaker.VIEWS:
			muzzle[[action, view]] = SpiderRig.muzzle_of(kind, action, view)
			if not rig.extras.is_empty():
				extras[[action, view]] = SpiderRig.extras_of(kind, action, view)


static func view_of(facing: Vector2) -> String:
	return "front" if facing.y >= 0.0 else "back"


static func side_of(facing: Vector2) -> Vector2:
	return Vector2(-1.0 if facing.x < 0.0 else 1.0, 1.0)


## base 以最终像素为单位、原点在脚下中心；朝左的翻转。time 是这个动作播到第几秒
func stamp(on: CanvasItem, base: Transform2D, facing: Vector2, action: String, time: float, tint := Color.WHITE, blur := -1.0) -> void:
	var cell := Vector2(SpiderBaker.cell_of(kind))
	var pad := Vector2.ZERO
	if blur >= 0.0:
		pad = Vector2.ONE * SOFT_PAD
		tint.a = pack_alpha(tint.a, blur)
	var part := Rect2(Vector2(SpiderBaker.frame_at(kind, action, time), SpiderBaker.row_of(kind, action, view_of(facing))) * cell - pad, cell + pad * 2.0)
	on.draw_set_transform_matrix(base * Transform2D(0.0, side_of(facing), 0.0, Vector2.ZERO))
	on.draw_texture_rect_region(atlas, Rect2(-Vector2(rig.anchor[0], rig.anchor[1]) - pad, part.size), part, tint)


## 同一帧投在地上的影子
func stamp_shade(on: CanvasItem, base: Transform2D, facing: Vector2, action: String, time: float, alpha: float, blur := -1.0) -> void:
	var cell := Vector2(SpiderBaker.cell_of(kind) + SpiderBaker.SHADE_PAD * 2)
	var column := SpiderBaker.frame_at(kind, action, time) + (SpiderBaker.columns(kind) if facing.x < 0.0 else 0)
	var pad := Vector2.ONE * SOFT_PAD if blur >= 0.0 else Vector2.ZERO
	var part := Rect2(Vector2(column, SpiderBaker.row_of(kind, action, view_of(facing))) * cell - pad, cell + pad * 2.0)
	on.draw_set_transform_matrix(base * Transform2D(0.0, side_of(facing), 0.0, Vector2.ZERO))
	on.draw_texture_rect_region(shades, Rect2(-Vector2(rig.anchor[0], rig.anchor[1]) - Vector2(SpiderBaker.SHADE_PAD) - pad, part.size), part,
		Color(0.0, 0.0, 0.0, pack_alpha(alpha, blur) if blur >= 0.0 else alpha))


## 模糊半径（图集像素）和透明度一起塞进颜色，着色器再拆开
static func pack_alpha(alpha: float, blur: float) -> float:
	return clampf(alpha, 0.0, 1.0) + 2.0 * (1.0 + roundf(blur * 8.0))


## 闪白的强度（0～1）塞进颜色的红，着色器再拆开（shaders/hit_flash.gdshaderinc）。乘法提亮照不白深色的怪，只能这样混成白
static func pack_flash(tint: Color, amount: float) -> Color:
	tint.r += 8.0 * roundf(clampf(amount, 0.0, 1.0) * 15.0)
	return tint


func mouth(action: String, facing: Vector2) -> Vector2:
	return muzzle[[action, view_of(facing)]] * side_of(facing)


## 身上一直带着的特效（背火）；clock 是它自己循环的时间
func stamp_extras(over: CombatFx, base: Transform2D, facing: Vector2, action: String, time: float, clock: float, alpha := 1.0, blur := -1.0) -> void:
	if extras.is_empty():
		return
	for item: Array in extras[[action, view_of(facing)]][SpiderBaker.frame_at(kind, action, time)]:
		over.put(item[0], base * Transform2D(0.0, item[1] * side_of(facing)), side_of(facing), clock, item[2] * alpha, blur)
