extends CanvasLayer
## 场景切换的黑场过渡：cover() 淡到全黑，reveal() 淡回画面；黑场之后还要加载时，用 spin() 在右下角转圈。
## 淡入淡出按帧累加并限制步长，加载造成的长帧不会让过渡直接跳到终点。

const FADE := 0.3                          ## 淡入、淡出各用时（秒）
const RADIUS := 16.0
const WIDTH := 4.0
const MARGIN := 40.0                       ## 圆心离右下角的距离
const TURNS := 1.1                         ## 每秒转几圈

var shade := ColorRect.new()
var spinner := Control.new()
var _angle := 0.0


func _init() -> void:
	layer = 100                            # 盖过小镇自己的界面和提示
	shade.color = Color.BLACK
	shade.modulate.a = 0.0
	shade.visible = false
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(shade)                       # 默认挡住鼠标，过渡中点不到下面的按钮
	spinner.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	spinner.position = -Vector2(MARGIN, MARGIN)
	spinner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spinner.visible = false
	spinner.draw.connect(_draw_spinner)
	shade.add_child(spinner)


func _process(dt: float) -> void:
	if spinner.visible:
		_angle = fposmod(_angle + minf(dt, 0.05) * TAU * TURNS, TAU)
		spinner.queue_redraw()


func cover() -> void:
	shade.visible = true
	await _fade_to(1.0)


func spin(on: bool) -> void:
	spinner.visible = on


func reveal() -> void:
	spin(false)
	await _fade_to(0.0)
	shade.visible = false


func _fade_to(goal: float) -> void:
	while shade.modulate.a != goal:
		await get_tree().process_frame
		shade.modulate.a = move_toward(shade.modulate.a, goal, minf(get_process_delta_time(), 1.0 / 30.0) / FADE)


func _draw_spinner() -> void:
	spinner.draw_arc(Vector2.ZERO, RADIUS, 0.0, TAU, 48, Color(1, 1, 1, 0.16), WIDTH, true)
	spinner.draw_arc(Vector2.ZERO, RADIUS, _angle, _angle + TAU * 0.28, 24, Color(1, 1, 1, 0.92), WIDTH, true)
