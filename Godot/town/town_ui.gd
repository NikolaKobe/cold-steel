extends CanvasLayer
## 小镇界面：右下角按钮（手机在左上角）、M 打开的小镇地图（town_map.gd）、进镇时的地名。
## 传承、招式、副本、卡牌在镇上没有对应建筑，从按钮或 Tab 打开；工坊、告示板、藏经阁、回廊之门走近按 J。
## 正式游戏里功能面板归 Main，这里只发 panel_requested；单独运行时自带一个面板，只读存档，不写回文件。

const PcHubUi = preload("res://pc_hub_ui.gd")
const Run = preload("res://run.gd")
const MENU := [["传承", 1], ["招式", 2], ["副本", 3], ["卡牌", 6]]     ## [按钮文字, 页签序号]
const REGION_TAB := 3
const KEYS := {&"confirm": [KEY_J, KEY_SPACE], &"pause": [KEY_P, KEY_ESCAPE], &"hub": [KEY_TAB], &"hub_map": [KEY_M], &"meta": [KEY_T], &"restart": [KEY_R]}

var city: Node3D
var panel: PcHubUi = null                        ## 单独运行时的功能面板；正式游戏里为空
var map: Control = preload("res://town/town_map.gd").new()   ## 城镇俯视地图
var bar := HBoxContainer.new()
var run: Run = null
var title := Label.new()                         ## 进镇时淡入淡出的地名
var title_t := 0.0
var _wait_release := false                       ## 打开或关闭面板的那次按键松开之前不再响应，免得一次按键触发两件事


func setup(p_city: Node3D) -> void:
	city = p_city
	layer = 2
	for action: StringName in KEYS:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		for key: Key in KEYS[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = key
			InputMap.action_add_event(action, ev)
		if action == &"confirm":
			var mouse := InputEventMouseButton.new()
			mouse.button_index = MOUSE_BUTTON_LEFT
			InputMap.action_add_event(action, mouse)
	var font: Font = preload("res://assets/fonts/coldsteel_font.ttf")
	if not city.hosted:
		_build_panel(font)
	map.city = city
	map.font = font
	map.closed.connect(close_map)
	map.travel_requested.connect(_travel_to)
	add_child(map)
	_build_bar(font)
	_build_title(font)


func _build_panel(font: Font) -> void:
	run = Run.new()
	run.meta.persist = false
	panel = PcHubUi.new()
	panel.setup(run, font, preload("res://assets/fonts/Almendra-Bold.ttf"))
	panel.city_mode = true
	panel.visible = false
	panel.close_requested.connect(close)
	panel.start_run_requested.connect(_no_start)
	panel.start_region_requested.connect(func(_theme: int) -> void: _no_start())
	add_child(panel)
	city.point_activated.connect(_on_point)


func _build_title(font: Font) -> void:
	title.text = city.NAME
	title.add_theme_font_override("font", font)
	title.add_theme_font_size_override("font_size", 40)
	title.add_theme_color_override("font_color", Color("#f4ead2"))
	title.add_theme_color_override("font_outline_color", Color(0.08, 0.05, 0.04, 0.85))
	title.add_theme_constant_override("outline_size", 10)
	title.modulate.a = 0.0
	add_child(title)


## 手机：引擎不把触摸转成鼠标，按钮自己判断；点中就吃掉，不再传给摇杆
func _touch_bar(at: Vector2) -> bool:
	if not bar.visible:
		return false
	for b: Button in bar.get_children():
		if b.get_global_rect().grow(4).has_point(at):
			b.pressed.emit()
			return true
	return false


func _build_bar(font: Font) -> void:
	bar.add_theme_constant_override("separation", 6)
	for m: Array in [["Tab  整备", -1]] + MENU + [["M  小镇地图", -2]]:
		var b := Button.new()
		b.text = m[0]
		b.focus_mode = Control.FOCUS_NONE          # 空格、回车留给城里的交互
		b.add_theme_font_override("font", font)
		b.add_theme_font_size_override("font_size", 14)
		b.add_theme_color_override("font_color", Color("#efeae0"))
		b.add_theme_color_override("font_hover_color", Color("#e4be73"))
		for state: String in ["normal", "hover", "pressed"]:
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color(0.04, 0.043, 0.06, 0.82)
			sb.border_color = Color("#5b4d3f") if state == "normal" else Color("#e4be73")
			sb.set_border_width_all(1)
			sb.set_content_margin_all(5)
			sb.content_margin_left = 12
			sb.content_margin_right = 12
			b.add_theme_stylebox_override(state, sb)
		b.pressed.connect(open_map if int(m[1]) == -2 else open.bind(int(m[1])))
		bar.add_child(b)
	add_child(bar)


## tab = -1：停在上次看的页签；at 为地标 id，空串表示留在原地打开
func open(tab := -1, at := "") -> void:
	if panel_open() or map.visible or city.focused != "":
		return
	if panel == null:
		city.panel_requested.emit(tab)
		return
	if at != "":
		city.focus_point(at)
	else:
		city.focus_here()
	panel.open(false, tab)
	panel.visible = true
	_wait_release = true


func close() -> void:
	panel.visible = false
	city.close_focus()
	city.set_return_guard(0.25)
	_wait_release = true


func panel_open() -> bool:
	return panel != null and panel.visible


## 这次按键松开之前不再响应
func hold_keys() -> void:
	_wait_release = true


func open_map() -> void:
	if map.visible or city.focused != "":
		return
	map.visible = true
	map.hover = ""
	city.input_enabled = false
	_wait_release = true


func close_map() -> void:
	map.visible = false
	city.input_enabled = true
	city.set_return_guard(0.25)
	_wait_release = true


func _travel_to(id: String) -> void:
	close_map()
	city.travel_to(id)


func _on_point(id: String, tab: int) -> void:
	open(tab if tab >= 0 else REGION_TAB, id)        # 回廊之门：先选副本再出发


func _no_start() -> void:
	panel._flash_notice("小镇还在预览，暂时不能从这里出发", panel.C_DEMON)


func _input(e: InputEvent) -> void:
	var mb := e as InputEventMouseButton
	if panel_open() and mb != null and mb.pressed and mb.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		panel.handle_wheel(-1 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 1)
	if on_touch():
		var tapped: bool = (e is InputEventScreenTouch and e.pressed) or (mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT)
		if tapped and _touch_bar(e.position):
			get_viewport().set_input_as_handled()


## Main 用触屏控件时会清空按键提示
func on_touch() -> bool:
	return city.prompt_key == ""


func _physics_process(dt: float) -> void:
	var view := get_viewport().get_visible_rect().size
	bar.visible = not panel_open() and not map.visible and city.focused == "" and city.hud_shown()
	if on_touch():
		_touch_layout()
		bar.position = Vector2(18, 16)
	else:
		bar.position = view - bar.size - Vector2(14, 14)
	_update_title(dt, view)
	if panel != null:
		panel.position.x = (view.x - panel.SIZE.x) * 0.5
		city._hud.modulate.a = 0.0 if panel.visible or map.visible else 1.0      # 调试文字不和面板叠在一起
	if _wait_release:
		_wait_release = KEYS.keys().any(func(a: StringName) -> bool: return Input.is_action_pressed(a))
		return
	if panel_open():
		panel.handle_input(panel.get_local_mouse_position(), Input.is_action_just_pressed(&"confirm"), Input.is_action_just_pressed(&"pause"))
	elif map.visible:
		if Input.is_action_just_pressed(&"hub_map") or (panel != null and Input.is_action_just_pressed(&"pause")):   # 正式游戏里 Esc 和返回键由 Main 转来
			close_map()
	elif city.focused == "" and Input.is_action_just_pressed(&"hub_map"):
		open_map()
	elif city.focused == "" and Input.is_action_just_pressed(&"hub"):
		open()


## 手机上按钮放大、去掉键名，鼠标点击也走 _touch_bar，免得触发两次
func _touch_layout() -> void:
	if bar.has_meta("touch"):
		return
	bar.set_meta("touch", true)
	for b: Button in bar.get_children():
		b.text = b.text.get_slice("  ", b.text.get_slice_count("  ") - 1)
		b.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.custom_minimum_size = Vector2(0, 40)
	bar.reset_size()


func _update_title(dt: float, view: Vector2) -> void:
	if title_t > 3.4:
		return
	title_t += minf(dt, 0.05)
	title.position = ((view - title.size) * Vector2(0.5, 0.2)).floor()
	title.modulate.a = clampf(title_t / 0.5, 0.0, 1.0) * clampf((3.4 - title_t) / 0.8, 0.0, 1.0) if city.hud_shown() and not map.visible and city.focused == "" else 0.0
