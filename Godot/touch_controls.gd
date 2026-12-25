extends Control
# 手机虚拟按键：左摇杆移动 + 右侧「斩」攻击盘（拖动定向，轻触自动瞄准）+ 右上暂停
# 仅在触屏设备上显示；主场景通过 move_vec / aim_vec / attack_held / attack_pressed / pause_pressed / tap_pos 读取状态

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
## 主城自由行走（city_mode）：左摇杆走（推到外圈奔跑），右侧交互键，交互键上方左右切换交互点，右上返回标题
const INTERACT_CENTER := Vector2(836.0, 446.0)
const INTERACT_RADIUS := 58.0
const TRAVEL_PREV := Vector2(760.0, 330.0)
const TRAVEL_NEXT := Vector2(912.0, 330.0)
const TRAVEL_RADIUS := 28.0
const RUN_THRESHOLD := 0.9

var move_vec := Vector2.ZERO
var aim_vec := Vector2.ZERO
var charge_aim_vec := Vector2.ZERO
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
var _aim_finger := -1
var _dash_finger := -1
var _charge_finger := -1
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
	treasure_pressed = false
	interact_pressed = false
	travel_step = 0
	tap_pos = Vector2(-1.0, -1.0)

## 血脉觉醒全屏动画期间清空所有手指状态，防止隐藏前的按住在动画结束后残留
func reset_all() -> void:
	_move_finger = -1
	_aim_finger = -1
	_dash_finger = -1
	_charge_finger = -1
	_knob = Vector2.ZERO
	move_vec = Vector2.ZERO
	aim_vec = Vector2.ZERO
	charge_aim_vec = Vector2.ZERO
	attack_held = false
	dash_held = false
	charge_held = false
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
		if _move_finger == 0 or _aim_finger == 0:
			_handle_drag(0, (event as InputEventMouseMotion).position)


func _handle_touch(index: int, pos: Vector2, pressed: bool) -> void:
	if pressed and ui_mode:
		tap_pos = pos
		return
	if city_mode:
		_handle_city_touch(index, pos, pressed)
		return
	if pressed:
		if pos.distance_to(TREASURE_CENTER) <= TREASURE_RADIUS * 1.32:
			treasure_pressed = true
		elif pos.distance_to(ATK_CENTER) <= ATK_RADIUS * 1.30:
			_aim_finger = index
			attack_held = true
			attack_pressed = true
			_update_aim(pos)
		elif pos.distance_to(PAUSE_CENTER) <= PAUSE_RADIUS * 1.70:
			pause_pressed = true
		elif charge_unlocked and pos.distance_to(CHARGE_CENTER) <= CHARGE_RADIUS * 1.32:
			_charge_finger = index
			charge_held = true
			charge_pressed = true
		elif pos.distance_to(DASH_CENTER) <= DASH_RADIUS * 1.28:
			_dash_finger = index
			dash_held = true
			dash_pressed = true
		elif pos.distance_to(PAD_CENTER) <= PAD_RADIUS * 1.85 or (pos.x < 430.0 and pos.y > 290.0):
			_move_finger = index
			_update_move(pos)
		else:
			tap_pos = pos
	else:
		if index == _move_finger:
			_move_finger = -1
			move_vec = Vector2.ZERO
		if index == _aim_finger:
			_aim_finger = -1
			attack_held = false
			aim_vec = Vector2.ZERO
		if index == _dash_finger:
			_dash_finger = -1
			dash_held = false
		if index == _charge_finger:
			_charge_finger = -1
			charge_held = false
			charge_aim_vec = Vector2.ZERO


func _handle_city_touch(index: int, pos: Vector2, pressed: bool) -> void:
	if not pressed:
		if index == _move_finger:
			_move_finger = -1
			move_vec = Vector2.ZERO
		return
	if city_label != "" and pos.distance_to(INTERACT_CENTER) <= INTERACT_RADIUS * 1.25:
		interact_pressed = true
	elif pos.distance_to(PAUSE_CENTER) <= PAUSE_RADIUS * 1.70:
		pause_pressed = true
	elif pos.distance_to(TRAVEL_PREV) <= TRAVEL_RADIUS * 1.4:
		travel_step = -1
	elif pos.distance_to(TRAVEL_NEXT) <= TRAVEL_RADIUS * 1.4:
		travel_step = 1
	elif pos.distance_to(PAD_CENTER) <= PAD_RADIUS * 1.85 or (pos.x < 430.0 and pos.y > 290.0):
		_move_finger = index
		_update_move(pos)


## 摇杆推到外圈视为奔跑
func is_running() -> bool:
	return move_vec.length() >= RUN_THRESHOLD


func _handle_drag(index: int, pos: Vector2) -> void:
	if index == _move_finger:
		_update_move(pos)
	elif index == _aim_finger:
		_update_aim(pos)
	elif index == _charge_finger:
		_update_charge_aim(pos)


func _update_move(pos: Vector2) -> void:
	var v := (pos - PAD_CENTER) / PAD_RADIUS
	var clamped := v.limit_length(1.0)
	if clamped.length() < 0.16:
		move_vec = Vector2.ZERO
	else:
		move_vec = clamped


func _update_charge_aim(pos: Vector2) -> void:
	# 按住「蓄」也能当摇杆使：从按钮往外拖，剑气就朝那个方向
	var offset := pos - CHARGE_CENTER
	if offset.length() > 22.0:
		charge_aim_vec = offset.normalized()


func _update_aim(pos: Vector2) -> void:
	var offset := pos - ATK_CENTER
	if offset.length() < 20.0:
		aim_vec = Vector2.ZERO
	else:
		aim_vec = offset.normalized()


func _draw() -> void:
	if ui_mode:
		return
	if city_mode:
		_draw_city()
		return
	# 左摇杆
	draw_circle(PAD_CENTER, PAD_RADIUS, Color(0.05, 0.04, 0.08, 0.42))
	draw_arc(PAD_CENTER, PAD_RADIUS, 0.0, TAU, 56, Color(0.62, 0.57, 0.71, 0.55), 2.0, true)
	draw_arc(PAD_CENTER, PAD_RADIUS * 0.55, 0.0, TAU, 40, Color(0.62, 0.57, 0.71, 0.20), 1.0, true)
	var knob_color := Color(0.68, 0.63, 0.78, 0.34)
	if move_vec != Vector2.ZERO:
		knob_color = Color(0.85, 0.79, 0.93, 0.45)
	draw_circle(PAD_CENTER + _knob, 30.0, knob_color)
	draw_arc(PAD_CENTER + _knob, 30.0, 0.0, TAU, 32, Color(0.88, 0.83, 0.93, 0.70), 2.0, true)

	# 攻击盘：靠近商品时变形为「购买」按钮
	var atk_alpha := 0.34 if attack_held else 0.18
	var atk_ring := Color(0.94, 0.77, 0.51, 0.78)
	var atk_text := Color(0.96, 0.92, 0.86, 0.92)
	if buy_mode:
		atk_alpha = 0.42 if attack_held else 0.30
		atk_ring = Color(0.94, 0.77, 0.51, 0.98) if buy_affordable else Color(0.78, 0.52, 0.56, 0.85)
		atk_text = Color(1.0, 0.95, 0.84, 0.98) if buy_affordable else Color(0.90, 0.72, 0.74, 0.90)
	draw_circle(ATK_CENTER, ATK_RADIUS, Color(0.94, 0.77, 0.51, atk_alpha))
	draw_arc(ATK_CENTER, ATK_RADIUS, 0.0, TAU, 56, atk_ring, 2.0, true)
	if buy_mode:
		draw_arc(ATK_CENTER, ATK_RADIUS - 6.0, 0.0, TAU, 48, Color(atk_ring.r, atk_ring.g, atk_ring.b, 0.42), 1.5, true)
	elif aim_vec != Vector2.ZERO:
		draw_line(ATK_CENTER, ATK_CENTER + aim_vec * ATK_RADIUS * 1.32, Color(0.62, 0.91, 0.93, 0.85), 3.0, true)
		draw_circle(ATK_CENTER + aim_vec * ATK_RADIUS * 1.32, 4.0, Color(0.62, 0.91, 0.93, 0.95))
	if buy_mode:
		_text_center("购买", ATK_CENTER + Vector2(0, -7.0), 28, atk_text)
		var sub := "%d 金" % buy_price if buy_affordable else "金币不足"
		_text_center(sub, ATK_CENTER + Vector2(0, 20.0), 14,
			Color(1.0, 0.88, 0.62, 0.92) if buy_affordable else Color(0.92, 0.66, 0.68, 0.92))
	else:
		var label := "斩"
		var ls := FONT.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 34)
		draw_string(FONT, ATK_CENTER + Vector2(-ls.x * 0.5, ls.y * 0.34), label,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 34, atk_text)

	# 闪避 / 奔跑（冷却时整体压暗，并画出恢复进度）
	var heat := 0.35 + 0.65 * dash_ratio
	var dash_alpha := (0.27 if dash_held else 0.13) * heat
	draw_circle(DASH_CENTER, DASH_RADIUS, Color(0.62, 0.91, 0.93, dash_alpha))
	draw_arc(DASH_CENTER, DASH_RADIUS, 0.0, TAU, 48, Color(0.62, 0.91, 0.93, 0.61 * heat), 2.0, true)
	if dash_ratio < 0.999:
		draw_arc(DASH_CENTER, DASH_RADIUS - 5.0, -PI * 0.5, -PI * 0.5 + TAU * dash_ratio, 40,
			Color(0.90, 0.97, 1.0, 0.75), 3.0, true)
	var dash_label := "闪"
	var dash_size := FONT.get_string_size(dash_label, HORIZONTAL_ALIGNMENT_LEFT, -1, 26)
	draw_string(FONT, DASH_CENTER + Vector2(-dash_size.x * 0.5, dash_size.y * 0.34), dash_label,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color(0.90, 0.97, 1.0, 0.36 + 0.38 * heat))

	# 蓄力（九级解锁）：按住蓄力，圆环读进度
	if charge_unlocked:
		var glow := 0.20 + 0.55 * charge_ratio
		var charge_alpha := (0.34 if charge_held else 0.16) + 0.20 * charge_ratio
		# 血怒生效时按钮整圈发亮，冷却中只剩一条细进度弧
		var ring: Color = Color(0.62, 0.91, 0.93) if not charge_ready else Color(1.0, 0.55, 0.48)
		draw_circle(CHARGE_CENTER, CHARGE_RADIUS, Color(ring.r, ring.g, ring.b, charge_alpha))
		draw_arc(CHARGE_CENTER, CHARGE_RADIUS, 0.0, TAU, 48, Color(ring.r, ring.g, ring.b, glow + 0.25), 2.0, true)
		if charge_ratio > 0.001:
			draw_arc(CHARGE_CENTER, CHARGE_RADIUS - 5.0, -PI * 0.5, -PI * 0.5 + TAU * charge_ratio, 44,
				Color(0.90, 0.97, 1.0, 0.85), 3.0, true)
		if charge_aim_vec != Vector2.ZERO:
			draw_line(CHARGE_CENTER, CHARGE_CENTER + charge_aim_vec * CHARGE_RADIUS * 1.55,
				Color(0.70, 0.94, 1.0, 0.80), 3.0, true)
			draw_circle(CHARGE_CENTER + charge_aim_vec * CHARGE_RADIUS * 1.55, 4.0,
				Color(0.82, 0.97, 1.0, 0.92))
		if charge_ratio >= 0.999:
			draw_arc(CHARGE_CENTER, CHARGE_RADIUS + 3.0, -PI * 0.5, PI * 1.5, 44,
				Color(1.0, 1.0, 1.0, 0.70), 2.0, true)
		var charge_label := "血" if demon_mode else "蓄"
		var charge_size := FONT.get_string_size(charge_label, HORIZONTAL_ALIGNMENT_LEFT, -1, 26)
		draw_string(FONT, CHARGE_CENTER + Vector2(-charge_size.x * 0.5, charge_size.y * 0.34), charge_label,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color(0.90, 0.97, 1.0, 0.40 + 0.45 * charge_ratio))

	# 宝物按钮：拥有隐身烟雾后常亮（永久宝物，不消耗次数）；生效中显示隐身进度环与剩余秒数，
	# 冷却中显示恢复进度环与冷却剩余秒数
	var has_treasure := treasure_owned
	var tcol := Color(0.62, 0.91, 0.86)
	var t_cooling := has_treasure and treasure_cd > 0.0
	var t_ready := has_treasure and not t_cooling and not treasure_active
	var t_ring_alpha := 0.90 if (t_ready or treasure_active) else (0.58 if has_treasure else 0.28)
	var t_fill_alpha := 0.34 if (t_ready or treasure_active) else (0.18 if has_treasure else 0.07)
	draw_circle(TREASURE_CENTER, TREASURE_RADIUS, Color(tcol.r, tcol.g, tcol.b, t_fill_alpha))
	draw_arc(TREASURE_CENTER, TREASURE_RADIUS, 0.0, TAU, 44, Color(tcol.r, tcol.g, tcol.b, t_ring_alpha), 2.0, true)
	if treasure_active:
		draw_arc(TREASURE_CENTER, TREASURE_RADIUS - 5.0, -PI * 0.5,
			-PI * 0.5 + TAU * clampf(treasure_ratio, 0.0, 1.0), 40, Color(0.92, 1.0, 0.97, 0.92), 3.0, true)
		draw_arc(TREASURE_CENTER, TREASURE_RADIUS + 3.0, 0.0, TAU, 44, Color(0.92, 1.0, 0.97, 0.58), 1.4, true)
	elif t_cooling:
		draw_arc(TREASURE_CENTER, TREASURE_RADIUS - 5.0, -PI * 0.5,
			-PI * 0.5 + TAU * clampf(treasure_cd_ratio, 0.0, 1.0), 40, Color(tcol.r, tcol.g, tcol.b, 0.85), 2.6, true)
	_text_center("宝", TREASURE_CENTER + Vector2(0.0, -5.0), 24, Color(0.92, 1.0, 0.97, 0.96 if has_treasure else 0.34))
	if has_treasure:
		if treasure_active:
			_text_center("%.1fs" % treasure_time, TREASURE_CENTER + Vector2(0.0, 17.0), 11, Color(0.92, 1.0, 0.97, 0.96))
		elif t_cooling:
			_text_center("%.1fs" % treasure_cd, TREASURE_CENTER + Vector2(0.0, 17.0), 11, Color(tcol.r, tcol.g, tcol.b, 0.92))

	# 暂停
	draw_circle(PAUSE_CENTER, PAUSE_RADIUS, Color(0.05, 0.04, 0.08, 0.42))
	draw_arc(PAUSE_CENTER, PAUSE_RADIUS, 0.0, TAU, 32, Color(0.62, 0.57, 0.71, 0.55), 2.0, true)
	draw_rect(Rect2(PAUSE_CENTER + Vector2(-7.0, -8.0), Vector2(4.0, 16.0)), Color(0.86, 0.81, 0.91, 0.85))
	draw_rect(Rect2(PAUSE_CENTER + Vector2(3.0, -8.0), Vector2(4.0, 16.0)), Color(0.86, 0.81, 0.91, 0.85))

func _text_center(txt: String, center: Vector2, size: int, color: Color) -> void:
	var ts := FONT.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, size)
	draw_string(FONT, center + Vector2(-ts.x * 0.5, ts.y * 0.34), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


func _draw_city() -> void:
	# 摇杆：外圈在奔跑时变亮
	var running := is_running()
	draw_circle(PAD_CENTER, PAD_RADIUS, Color(0.05, 0.04, 0.08, 0.36))
	draw_arc(PAD_CENTER, PAD_RADIUS, 0.0, TAU, 56,
		Color(0.94, 0.77, 0.51, 0.80) if running else Color(0.62, 0.57, 0.71, 0.55), 3.0 if running else 2.0, true)
	draw_arc(PAD_CENTER, PAD_RADIUS * RUN_THRESHOLD * 0.55 + 18.0, 0.0, TAU, 40, Color(0.62, 0.57, 0.71, 0.16), 1.0, true)
	draw_circle(PAD_CENTER + _knob, 30.0, Color(0.85, 0.79, 0.93, 0.45) if move_vec != Vector2.ZERO else Color(0.68, 0.63, 0.78, 0.32))
	draw_arc(PAD_CENTER + _knob, 30.0, 0.0, TAU, 32, Color(0.88, 0.83, 0.93, 0.70), 2.0, true)
	if running:
		_text_center("奔跑", PAD_CENTER + Vector2(0, -PAD_RADIUS - 16.0), 16, Color(0.94, 0.77, 0.51, 0.9))
	# 交互键：靠近交互点才出现，按钮上写地点名
	if city_label != "":
		draw_circle(INTERACT_CENTER, INTERACT_RADIUS, Color(0.94, 0.77, 0.51, 0.22))
		draw_arc(INTERACT_CENTER, INTERACT_RADIUS, 0.0, TAU, 56, Color(0.94, 0.77, 0.51, 0.85), 2.0, true)
		var label := city_label
		var fs := 22 if label.length() <= 3 else (18 if label.length() <= 4 else 15)
		_text_center(label, INTERACT_CENTER, fs, Color(0.98, 0.94, 0.86, 0.95))
	# 交互点快速移动
	for c: Vector2 in [TRAVEL_PREV, TRAVEL_NEXT]:
		draw_circle(c, TRAVEL_RADIUS, Color(0.05, 0.04, 0.08, 0.36))
		draw_arc(c, TRAVEL_RADIUS, 0.0, TAU, 32, Color(0.62, 0.57, 0.71, 0.55), 2.0, true)
		var d := -1.0 if c == TRAVEL_PREV else 1.0
		draw_colored_polygon(PackedVector2Array([c + Vector2(9.0 * d, 0), c + Vector2(-6.0 * d, -9.0), c + Vector2(-6.0 * d, 9.0)]),
			Color(0.86, 0.81, 0.91, 0.85))
	_text_center("切换地点", (TRAVEL_PREV + TRAVEL_NEXT) * 0.5, 14, Color(0.86, 0.81, 0.91, 0.70))
	# 返回标题
	draw_circle(PAUSE_CENTER, PAUSE_RADIUS, Color(0.05, 0.04, 0.08, 0.42))
	draw_arc(PAUSE_CENTER, PAUSE_RADIUS, 0.0, TAU, 32, Color(0.62, 0.57, 0.71, 0.55), 2.0, true)
	_text_center("返", PAUSE_CENTER, 20, Color(0.86, 0.81, 0.91, 0.9))
