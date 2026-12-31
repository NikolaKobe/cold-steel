extends Control
# 手机虚拟按键：左摇杆移动 + 右侧「斩」攻击键（只负责出招，不再拖动瞄准：普攻/蓄力方向由主角当前面朝方向决定）+ 右上暂停
# 仅在触屏设备上显示；主场景通过 move_vec / attack_held / attack_pressed / pause_pressed / tap_pos 读取状态

const FONT := preload("res://assets/fonts/coldsteel_font.ttf")

const PAD_CENTER := Vector2(148.0, 446.0)
const PAD_RADIUS := 76.0
const ATK_CENTER := Vector2(836.0, 446.0)
const ATK_RADIUS := 64.0
const PAUSE_CENTER := Vector2(918.0, 88.0)
const PAUSE_RADIUS := 24.0
const DASH_CENTER := Vector2(714.0, 498.0)
const DASH_RADIUS := 44.0
const CHARGE_CENTER := Vector2(836.0, 342.0)
const CHARGE_RADIUS := 38.0
## 宝物按钮（右下「宝」）：在「蓄」键左下方、「闪」键左上方，不与其他按键命中区重叠
const TREASURE_CENTER := Vector2(692.0, 392.0)
const TREASURE_RADIUS := 34.0
## 反击按钮（「反」）：在「魔」键左下方、「宝」键上方，按住蓄力最多 1 秒，松手后前向判定体弹反
const COUNTER_CENTER := Vector2(732.0, 278.0)
const COUNTER_RADIUS := 40.0
## 主城自由行走（city_mode）：左摇杆走（推到外圈奔跑），右侧交互键，交互键上方左右切换交互点，右上返回标题
const INTERACT_CENTER := Vector2(836.0, 446.0)
const INTERACT_RADIUS := 58.0
const TRAVEL_PREV := Vector2(760.0, 330.0)
const TRAVEL_NEXT := Vector2(912.0, 330.0)
const TRAVEL_RADIUS := 28.0
const RUN_THRESHOLD := 0.9

var move_vec := Vector2.ZERO
## 按键布局：运行时可拖拽位置（默认仍是上面的常量）；Main 在设置里加载/保存并同步给这里
var pad_center := PAD_CENTER
var atk_center := ATK_CENTER
var pause_center := PAUSE_CENTER
var dash_center := DASH_CENTER
var charge_center := CHARGE_CENTER
var treasure_center := TREASURE_CENTER
var counter_center := COUNTER_CENTER
## 暂停界面的"按键布局"编辑模式：只上报原始指针，不触发战斗按钮
var layout_edit_mode := false
var layout_pos := Vector2.ZERO
var layout_held := false
var layout_just_pressed := false
var layout_just_released := false
var _layout_finger := -1

var attack_held := false
var attack_pressed := false
var pause_pressed := false
var dash_held := false
var dash_pressed := false
var dash_ratio := 1.0
var charge_held := false
var charge_pressed := false
var charge_unlocked := false
var charge_ratio := 0.0
var charge_ready := false
var demon_mode := false
## 宝物按钮：treasure_owned = 永久拥有（不消耗次数）；treasure_active / treasure_ratio = 隐身剩余时间与进度；
## treasure_cd / treasure_cd_ratio = 冷却剩余秒数与冷却恢复进度（0→1）
var treasure_pressed := false
var treasure_owned := false
var treasure_active := false
var treasure_time := 0.0
var treasure_ratio := 0.0
var treasure_cd := 0.0
var treasure_cd_ratio := 1.0
## 反击按钮：counter_held = 手指按住（松手触发判定体）；counter_ratio = 当前动作阶段进度
var counter_pressed := false
var counter_held := false
var counter_ratio := 0.0
var counter_state := 0
## 靠近商店商品时由 Main 置位：攻击盘变形为「购买」按钮，按下走购买而不是出刀
var buy_mode := false
var buy_price := 0
var buy_affordable := true
var tap_pos := Vector2(-1.0, -1.0)
var ui_mode := false
var city_mode := false
var city_label := ""   ## 附近交互点名称；空串时交互键不显示
var interact_pressed := false
var travel_step := 0

var _move_finger := -1
var _attack_finger := -1
var _dash_finger := -1
var _charge_finger := -1
var _counter_finger := -1
var _knob := Vector2.ZERO


func _ready() -> void:
	size = Vector2(960.0, 600.0)
	position = Vector2.ZERO
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process_input(true)


func clear_frame() -> void:
	attack_pressed = false
	pause_pressed = false
	dash_pressed = false
	charge_pressed = false
	counter_pressed = false
	treasure_pressed = false
	interact_pressed = false
	travel_step = 0
	tap_pos = Vector2(-1.0, -1.0)

## 血脉觉醒全屏动画期间清空所有手指状态，防止隐藏前的按住在动画结束后残留
func reset_all() -> void:
	_move_finger = -1
	_attack_finger = -1
	_dash_finger = -1
	_charge_finger = -1
	_counter_finger = -1
	_knob = Vector2.ZERO
	move_vec = Vector2.ZERO
	attack_held = false
	dash_held = false
	charge_held = false
	counter_held = false
	clear_frame()


func _process(_dt: float) -> void:
	_knob = move_vec * PAD_RADIUS * 0.55
	queue_redraw()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		_handle_touch(touch.index, touch.position, touch.pressed)
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		_handle_drag(drag.index, drag.position)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_handle_touch(0, mb.position, mb.pressed)
	elif event is InputEventMouseMotion:
		if layout_edit_mode:
			if layout_held:
				layout_pos = (event as InputEventMouseMotion).position
		elif _move_finger == 0:
			_handle_drag(0, (event as InputEventMouseMotion).position)


## 布局编辑模式只跟踪一个指针：按下沿、按住拖动、松开都在这里上报，不碰任何战斗按钮
func _handle_layout_pointer(index: int, pos: Vector2, pressed: bool) -> void:
	if pressed:
		if _layout_finger < 0:
			_layout_finger = index
			layout_pos = pos
			layout_held = true
			layout_just_pressed = true
			layout_just_released = false
	elif index == _layout_finger:
		_layout_finger = -1
		layout_pos = pos
		layout_held = false
		layout_just_released = true


func reset_layout_pointer() -> void:
	_layout_finger = -1
	layout_held = false
	layout_just_pressed = false
	layout_just_released = false


## 布局读写：键名与 Main 的 [layout_mobile] 配置段一致
func layout_positions() -> Dictionary:
	return {
		"pad": pad_center, "atk": atk_center, "dash": dash_center,
		"charge": charge_center, "treasure": treasure_center,
		"counter": counter_center, "pause": pause_center,
	}


func apply_layout(data: Dictionary) -> void:
	pad_center = _layout_vec(data, "pad", PAD_CENTER)
	atk_center = _layout_vec(data, "atk", ATK_CENTER)
	dash_center = _layout_vec(data, "dash", DASH_CENTER)
	charge_center = _layout_vec(data, "charge", CHARGE_CENTER)
	treasure_center = _layout_vec(data, "treasure", TREASURE_CENTER)
	counter_center = _layout_vec(data, "counter", COUNTER_CENTER)
	pause_center = _layout_vec(data, "pause", PAUSE_CENTER)


func _layout_vec(data: Dictionary, key: String, fallback: Vector2) -> Vector2:
	var v: Variant = data.get(key, fallback)
	return v if v is Vector2 else fallback


func _travel_prev_pos() -> Vector2:
	return atk_center + (TRAVEL_PREV - ATK_CENTER)


func _travel_next_pos() -> Vector2:
	return atk_center + (TRAVEL_NEXT - ATK_CENTER)


func _handle_touch(index: int, pos: Vector2, pressed: bool) -> void:
	if layout_edit_mode:
		_handle_layout_pointer(index, pos, pressed)
		return
	if pressed and ui_mode:
		tap_pos = pos
		return
	if city_mode:
		_handle_city_touch(index, pos, pressed)
		return
	if pressed:
		if pos.distance_to(counter_center) <= COUNTER_RADIUS * 1.32:
			_counter_finger = index
			counter_held = true
			counter_pressed = true
		elif pos.distance_to(treasure_center) <= TREASURE_RADIUS * 1.32:
			treasure_pressed = true
		elif pos.distance_to(atk_center) <= ATK_RADIUS * 1.30:
			_attack_finger = index
			attack_held = true
			attack_pressed = true
		elif pos.distance_to(pause_center) <= PAUSE_RADIUS * 1.70:
			pause_pressed = true
		elif charge_unlocked and pos.distance_to(charge_center) <= CHARGE_RADIUS * 1.32:
			_charge_finger = index
			charge_held = true
			charge_pressed = true
		elif pos.distance_to(dash_center) <= DASH_RADIUS * 1.28:
			_dash_finger = index
			dash_held = true
			dash_pressed = true
		elif pos.distance_to(pad_center) <= PAD_RADIUS * 1.85 or (pos.x < 430.0 and pos.y > 290.0):
			_move_finger = index
			_update_move(pos)
		else:
			tap_pos = pos
	else:
		if index == _move_finger:
			_move_finger = -1
			move_vec = Vector2.ZERO
		if index == _attack_finger:
			_attack_finger = -1
			attack_held = false
		if index == _dash_finger:
			_dash_finger = -1
			dash_held = false
		if index == _charge_finger:
			_charge_finger = -1
			charge_held = false
		if index == _counter_finger:
			_counter_finger = -1
			counter_held = false


func _handle_city_touch(index: int, pos: Vector2, pressed: bool) -> void:
	if not pressed:
		if index == _move_finger:
			_move_finger = -1
			move_vec = Vector2.ZERO
		return
	if city_label != "" and pos.distance_to(atk_center) <= INTERACT_RADIUS * 1.25:
		interact_pressed = true
	elif pos.distance_to(pause_center) <= PAUSE_RADIUS * 1.70:
		pause_pressed = true
	elif pos.distance_to(_travel_prev_pos()) <= TRAVEL_RADIUS * 1.4:
		travel_step = -1
	elif pos.distance_to(_travel_next_pos()) <= TRAVEL_RADIUS * 1.4:
		travel_step = 1
	elif pos.distance_to(pad_center) <= PAD_RADIUS * 1.85 or (pos.x < 430.0 and pos.y > 290.0):
		_move_finger = index
		_update_move(pos)


## 摇杆推到外圈视为奔跑
func is_running() -> bool:
	return move_vec.length() >= RUN_THRESHOLD


func _handle_drag(index: int, pos: Vector2) -> void:
	if layout_edit_mode:
		if index == _layout_finger:
			layout_pos = pos
		return
	if index == _move_finger:
		_update_move(pos)


func _update_move(pos: Vector2) -> void:
	var v := (pos - pad_center) / PAD_RADIUS
	var clamped := v.limit_length(1.0)
	if clamped.length() < 0.16:
		move_vec = Vector2.ZERO
	else:
		move_vec = clamped


func _draw() -> void:
	if ui_mode:
		return
	if city_mode:
		_draw_city()
		return
	# 左摇杆
	draw_circle(pad_center, PAD_RADIUS, Color(0.05, 0.04, 0.08, 0.42))
	draw_arc(pad_center, PAD_RADIUS, 0.0, TAU, 56, Color(0.62, 0.57, 0.71, 0.55), 2.0, true)
	draw_arc(pad_center, PAD_RADIUS * 0.55, 0.0, TAU, 40, Color(0.62, 0.57, 0.71, 0.20), 1.0, true)
	var knob_color := Color(0.68, 0.63, 0.78, 0.34)
	if move_vec != Vector2.ZERO:
		knob_color = Color(0.85, 0.79, 0.93, 0.45)
	draw_circle(pad_center + _knob, 30.0, knob_color)
	draw_arc(pad_center + _knob, 30.0, 0.0, TAU, 32, Color(0.88, 0.83, 0.93, 0.70), 2.0, true)

	# 攻击盘：靠近商品时变形为「购买」按钮
	var atk_alpha := 0.34 if attack_held else 0.18
	var atk_ring := Color(0.94, 0.77, 0.51, 0.78)
	var atk_text := Color(0.96, 0.92, 0.86, 0.92)
	if buy_mode:
		atk_alpha = 0.42 if attack_held else 0.30
		atk_ring = Color(0.94, 0.77, 0.51, 0.98) if buy_affordable else Color(0.78, 0.52, 0.56, 0.85)
		atk_text = Color(1.0, 0.95, 0.84, 0.98) if buy_affordable else Color(0.90, 0.72, 0.74, 0.90)
	draw_circle(atk_center, ATK_RADIUS, Color(0.94, 0.77, 0.51, atk_alpha))
	draw_arc(atk_center, ATK_RADIUS, 0.0, TAU, 56, atk_ring, 2.0, true)
	if buy_mode:
		draw_arc(atk_center, ATK_RADIUS - 6.0, 0.0, TAU, 48, Color(atk_ring.r, atk_ring.g, atk_ring.b, 0.42), 1.5, true)
	if buy_mode:
		_text_center("购买" if buy_price > 0 else "拾取", atk_center + Vector2(0, -7.0), 28, atk_text)
		var sub := "卡牌" if buy_price == 0 else ("%d 金" % buy_price if buy_affordable else "金币不足")
		_text_center(sub, atk_center + Vector2(0, 20.0), 14,
			Color(1.0, 0.88, 0.62, 0.92) if buy_affordable else Color(0.92, 0.66, 0.68, 0.92))
	else:
		var label := "斩"
		var ls := FONT.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 34)
		draw_string(FONT, atk_center + Vector2(-ls.x * 0.5, ls.y * 0.34), label,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 34, atk_text)

	# 闪避 / 奔跑（冷却时整体压暗，并画出恢复进度）
	var heat := 0.35 + 0.65 * dash_ratio
	var dash_alpha := (0.27 if dash_held else 0.13) * heat
	draw_circle(dash_center, DASH_RADIUS, Color(0.62, 0.91, 0.93, dash_alpha))
	draw_arc(dash_center, DASH_RADIUS, 0.0, TAU, 48, Color(0.62, 0.91, 0.93, 0.61 * heat), 2.0, true)
	if dash_ratio < 0.999:
		draw_arc(dash_center, DASH_RADIUS - 5.0, -PI * 0.5, -PI * 0.5 + TAU * dash_ratio, 40,
			Color(0.90, 0.97, 1.0, 0.75), 3.0, true)
	var dash_label := "闪"
	var dash_size := FONT.get_string_size(dash_label, HORIZONTAL_ALIGNMENT_LEFT, -1, 26)
	draw_string(FONT, dash_center + Vector2(-dash_size.x * 0.5, dash_size.y * 0.34), dash_label,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color(0.90, 0.97, 1.0, 0.36 + 0.38 * heat))

	# SP 按钮：圆环读 SP 进度（杀满 20 只积满），按下化魔；化魔期间显示剩余时间
	if charge_unlocked:
		var glow := 0.20 + 0.55 * charge_ratio
		var charge_alpha := (0.34 if charge_held else 0.16) + 0.20 * charge_ratio
		# 血怒生效时按钮整圈发亮，冷却中只剩一条细进度弧
		var ring: Color = Color(0.86, 0.52, 0.44) if not charge_ready else Color(1.0, 0.42, 0.34)
		draw_circle(charge_center, CHARGE_RADIUS, Color(ring.r, ring.g, ring.b, charge_alpha))
		draw_arc(charge_center, CHARGE_RADIUS, 0.0, TAU, 48, Color(ring.r, ring.g, ring.b, glow + 0.25), 2.0, true)
		if charge_ratio > 0.001:
			draw_arc(charge_center, CHARGE_RADIUS - 5.0, -PI * 0.5, -PI * 0.5 + TAU * charge_ratio, 44,
				Color(0.90, 0.97, 1.0, 0.85), 3.0, true)
		if charge_ratio >= 0.999:
			draw_arc(charge_center, CHARGE_RADIUS + 3.0, -PI * 0.5, PI * 1.5, 44,
				Color(1.0, 1.0, 1.0, 0.70), 2.0, true)
		var charge_label := "魔" if demon_mode else "SP"
		var charge_size := FONT.get_string_size(charge_label, HORIZONTAL_ALIGNMENT_LEFT, -1, 26)
		draw_string(FONT, charge_center + Vector2(-charge_size.x * 0.5, charge_size.y * 0.34), charge_label,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color(0.90, 0.97, 1.0, 0.40 + 0.45 * charge_ratio))

	# 宝物按钮：拥有隐身烟雾后常亮（永久宝物，不消耗次数）；生效中显示隐身进度环与剩余秒数，
	# 冷却中显示恢复进度环与冷却剩余秒数
	var has_treasure := treasure_owned
	var tcol := Color(0.62, 0.91, 0.86)
	var t_cooling := has_treasure and treasure_cd > 0.0
	var t_ready := has_treasure and not t_cooling and not treasure_active
	var t_ring_alpha := 0.90 if (t_ready or treasure_active) else (0.58 if has_treasure else 0.28)
	var t_fill_alpha := 0.34 if (t_ready or treasure_active) else (0.18 if has_treasure else 0.07)
	draw_circle(treasure_center, TREASURE_RADIUS, Color(tcol.r, tcol.g, tcol.b, t_fill_alpha))
	draw_arc(treasure_center, TREASURE_RADIUS, 0.0, TAU, 44, Color(tcol.r, tcol.g, tcol.b, t_ring_alpha), 2.0, true)
	if treasure_active:
		draw_arc(treasure_center, TREASURE_RADIUS - 5.0, -PI * 0.5,
			-PI * 0.5 + TAU * clampf(treasure_ratio, 0.0, 1.0), 40, Color(0.92, 1.0, 0.97, 0.92), 3.0, true)
		draw_arc(treasure_center, TREASURE_RADIUS + 3.0, 0.0, TAU, 44, Color(0.92, 1.0, 0.97, 0.58), 1.4, true)
	elif t_cooling:
		draw_arc(treasure_center, TREASURE_RADIUS - 5.0, -PI * 0.5,
			-PI * 0.5 + TAU * clampf(treasure_cd_ratio, 0.0, 1.0), 40, Color(tcol.r, tcol.g, tcol.b, 0.85), 2.6, true)
	_text_center("宝", treasure_center + Vector2(0.0, -5.0), 24, Color(0.92, 1.0, 0.97, 0.96 if has_treasure else 0.34))
	if has_treasure:
		if treasure_active:
			_text_center("%.1fs" % treasure_time, treasure_center + Vector2(0.0, 17.0), 11, Color(0.92, 1.0, 0.97, 0.96))
		elif t_cooling:
			_text_center("%.1fs" % treasure_cd, treasure_center + Vector2(0.0, 17.0), 11, Color(tcol.r, tcol.g, tcol.b, 0.92))

	# 反击按钮：按住蓄力，松开后进入前向判定体；蓄力/判定/突进期间亮环与进度条
	var counter_lit := counter_held or counter_state != 0
	var cfill := 0.30 if counter_lit else 0.16
	draw_circle(counter_center, COUNTER_RADIUS, Color(0.72, 0.92, 1.0, cfill))
	draw_arc(counter_center, COUNTER_RADIUS, 0.0, TAU, 44,
		Color(0.78, 0.95, 1.0, 0.88 if counter_lit else 0.48), 2.0, true)
	if counter_ratio > 0.001:
		draw_arc(counter_center, COUNTER_RADIUS - 5.0, -PI * 0.5,
			-PI * 0.5 + TAU * clampf(counter_ratio, 0.0, 1.0), 40, Color(0.94, 0.99, 1.0, 0.88), 3.0, true)
	_text_center("反", counter_center + Vector2(0.0, -4.0), 26, Color(0.93, 0.98, 1.0, 0.94 if counter_lit else 0.52))
	if counter_state != 0:
		var sub := "蓄" if counter_state == 1 else ("判" if counter_state == 2 else ("斩" if counter_state == 3 else "硬"))
		_text_center(sub, counter_center + Vector2(0.0, 17.0), 11, Color(0.90, 0.98, 1.0, 0.92))

	# 暂停
	draw_circle(pause_center, PAUSE_RADIUS, Color(0.05, 0.04, 0.08, 0.42))
	draw_arc(pause_center, PAUSE_RADIUS, 0.0, TAU, 32, Color(0.62, 0.57, 0.71, 0.55), 2.0, true)
	draw_rect(Rect2(pause_center + Vector2(-7.0, -8.0), Vector2(4.0, 16.0)), Color(0.86, 0.81, 0.91, 0.85))
	draw_rect(Rect2(pause_center + Vector2(3.0, -8.0), Vector2(4.0, 16.0)), Color(0.86, 0.81, 0.91, 0.85))

func _text_center(txt: String, center: Vector2, size: int, color: Color) -> void:
	var ts := FONT.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, size)
	draw_string(FONT, center + Vector2(-ts.x * 0.5, ts.y * 0.34), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


func _draw_city() -> void:
	# 摇杆：外圈在奔跑时变亮
	var running := is_running()
	draw_circle(pad_center, PAD_RADIUS, Color(0.05, 0.04, 0.08, 0.36))
	draw_arc(pad_center, PAD_RADIUS, 0.0, TAU, 56,
		Color(0.94, 0.77, 0.51, 0.80) if running else Color(0.62, 0.57, 0.71, 0.55), 3.0 if running else 2.0, true)
	draw_arc(pad_center, PAD_RADIUS * RUN_THRESHOLD * 0.55 + 18.0, 0.0, TAU, 40, Color(0.62, 0.57, 0.71, 0.16), 1.0, true)
	draw_circle(pad_center + _knob, 30.0, Color(0.85, 0.79, 0.93, 0.45) if move_vec != Vector2.ZERO else Color(0.68, 0.63, 0.78, 0.32))
	draw_arc(pad_center + _knob, 30.0, 0.0, TAU, 32, Color(0.88, 0.83, 0.93, 0.70), 2.0, true)
	if running:
		_text_center("奔跑", pad_center + Vector2(0, -PAD_RADIUS - 16.0), 16, Color(0.94, 0.77, 0.51, 0.9))
	# 交互键：靠近交互点才出现，按钮上写地点名
	if city_label != "":
		draw_circle(atk_center, INTERACT_RADIUS, Color(0.94, 0.77, 0.51, 0.22))
		draw_arc(atk_center, INTERACT_RADIUS, 0.0, TAU, 56, Color(0.94, 0.77, 0.51, 0.85), 2.0, true)
		var label := city_label
		var fs := 22 if label.length() <= 3 else (18 if label.length() <= 4 else 15)
		_text_center(label, atk_center, fs, Color(0.98, 0.94, 0.86, 0.95))
	# 交互点快速移动（跟随攻击键移动，保持相对布局）
	var travel_prev := _travel_prev_pos()
	var travel_next := _travel_next_pos()
	for c: Vector2 in [travel_prev, travel_next]:
		draw_circle(c, TRAVEL_RADIUS, Color(0.05, 0.04, 0.08, 0.36))
		draw_arc(c, TRAVEL_RADIUS, 0.0, TAU, 32, Color(0.62, 0.57, 0.71, 0.55), 2.0, true)
		var d := -1.0 if c == travel_prev else 1.0
		draw_colored_polygon(PackedVector2Array([c + Vector2(9.0 * d, 0), c + Vector2(-6.0 * d, -9.0), c + Vector2(-6.0 * d, 9.0)]),
			Color(0.86, 0.81, 0.91, 0.85))
	_text_center("切换地点", (travel_prev + travel_next) * 0.5, 14, Color(0.86, 0.81, 0.91, 0.70))
	# 返回标题
	draw_circle(pause_center, PAUSE_RADIUS, Color(0.05, 0.04, 0.08, 0.42))
	draw_arc(pause_center, PAUSE_RADIUS, 0.0, TAU, 32, Color(0.62, 0.57, 0.71, 0.55), 2.0, true)
	_text_center("返", pause_center, 20, Color(0.86, 0.81, 0.91, 0.9))
