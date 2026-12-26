class_name CombatFx
extends Node2D
## 播战斗特效序列帧的一层：每帧由别人 put() 进来，画完即清。图集和数据见 data/combat_fx.json。
## 图集是预乘透明的（颜色 × 透明度 + 光），所以整层用预乘混合；贴图导入要关掉 fix_alpha_border，否则纯发光的像素会被改色。

static var _blend: ShaderMaterial
static var _textures := {}                              # 必须留着引用：画完就放掉的贴图，显卡画出来是白块
var _queue: Array[Array] = []


func _init() -> void:
	if _blend == null:
		_blend = ShaderMaterial.new()
		_blend.shader = preload("res://combat_fx/combat_fx.gdshader")
	material = _blend
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


static func texture_of(id: String) -> Texture2D:
	if not _textures.has(id):
		_textures[id] = load("res://combat_fx/%s.png" % id)
	return _textures[id]


static func seconds_of(id: String) -> float:
	var spec := DataRegistry.combat_fx(id)
	return float(spec.frames) / float(spec.fps)


## 循环特效收尾那段有几秒，没有就是 0
static func ending_of(id: String) -> float:
	var spec := DataRegistry.combat_fx(id)
	return float(spec.outro) / float(spec.fps)


## base 以最终像素为单位、原点是特效原点；heading 是画面上的朝向，朝左的翻转；alpha 整体淡入淡出，有收尾动画的换成播收尾；
## ending 不小于 0 时播收尾的第几秒；
## blur 是跟着场景景深虚多少。图集是真像素：base 只该整数倍放大、对齐屏幕像素，朝向挑最近的预转角度，不现转
func put(id: String, base: Transform2D, heading: Vector2, age: float, alpha := 1.0, blur := -1.0, ending := -1.0) -> void:
	var spec := DataRegistry.combat_fx(id)
	var frames := int(spec.frames)
	var at := int(age * float(spec.fps))
	var intro := int(spec.intro)
	if alpha < 1.0 and spec.outro > 0:
		ending = (1.0 - alpha) * ending_of(id)
		alpha = 1.0
	if ending >= 0.0:
		at = int(ending * float(spec.fps))
		if at >= int(spec.outro):
			return
		at += intro + frames
	elif spec.loop:
		at = maxi(at, 0) if at < intro else intro + posmod(at, frames)
	elif at < 0 or at >= frames:
		return
	if alpha <= 0.0:
		return
	var left := heading.x < 0.0
	var angle := rad_to_deg(Vector2(absf(heading.x), heading.y).angle())
	var turn := 0
	for i in spec.angles.size():
		if absf(float(spec.angles[i]) - angle) < absf(float(spec.angles[turn]) - angle):
			turn = i
	var box: Dictionary = spec.turns[turn]
	var columns := int(box.columns)
	var cell := Vector2(box.cell[0], box.cell[1])
	var corner := Vector2(at % columns, floori(float(at) / columns)) * cell + Vector2(0.0, box.top)
	var pad := SpiderArt.SOFT_PAD if blur >= 0.0 else 0.0
	var packed := SpiderArt.pack_alpha(alpha, blur) if blur >= 0.0 else alpha
	_queue.append([texture_of(id), base * Transform2D(0.0, Vector2(-1.0 if left else 1.0, 1.0), 0.0, Vector2.ZERO),
		Rect2(-Vector2(box.origin[0], box.origin[1]), cell).grow(pad), Rect2(corner, cell).grow(pad), Color(alpha, alpha, alpha, packed)])


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	for item in _queue:
		draw_set_transform_matrix(item[1])
		draw_texture_rect_region(item[0], item[2], item[3], item[4])
	_queue.clear()
