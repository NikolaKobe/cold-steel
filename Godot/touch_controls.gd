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
var tap_pos := Vector2(-1.0, -1.0)
var ui_mode := false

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
	tap_pos = Vector2(-1.0, -1.0)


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
	if pressed:
		if pos.distance_to(ATK_CENTER) <= ATK_RADIUS * 1.30:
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
	# 左摇杆
	draw_circle(PAD_CENTER, PAD_RADIUS, Color(0.05, 0.04, 0.08, 0.42))
	draw_arc(PAD_CENTER, PAD_RADIUS, 0.0, TAU, 56, Color(0.62, 0.57, 0.71, 0.55), 2.0, true)
	draw_arc(PAD_CENTER, PAD_RADIUS * 0.55, 0.0, TAU, 40, Color(0.62, 0.57, 0.71, 0.20), 1.0, true)
	var knob_color := Color(0.68, 0.63, 0.78, 0.34)
	if move_vec != Vector2.ZERO:
		knob_color = Color(0.85, 0.79, 0.93, 0.45)
	draw_circle(PAD_CENTER + _knob, 30.0, knob_color)
	draw_arc(PAD_CENTER + _knob, 30.0, 0.0, TAU, 32, Color(0.88, 0.83, 0.93, 0.70), 2.0, true)

	# 攻击盘
	var atk_alpha := 0.34 if attack_held else 0.18
	draw_circle(ATK_CENTER, ATK_RADIUS, Color(0.94, 0.77, 0.51, atk_alpha))
	draw_arc(ATK_CENTER, ATK_RADIUS, 0.0, TAU, 56, Color(0.94, 0.77, 0.51, 0.78), 2.0, true)
	if aim_vec != Vector2.ZERO:
		draw_line(ATK_CENTER, ATK_CENTER + aim_vec * ATK_RADIUS * 1.32, Color(0.62, 0.91, 0.93, 0.85), 3.0, true)
		draw_circle(ATK_CENTER + aim_vec * ATK_RADIUS * 1.32, 4.0, Color(0.62, 0.91, 0.93, 0.95))
	var label := "斩"
	var ls := FONT.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 34)
	draw_string(FONT, ATK_CENTER + Vector2(-ls.x * 0.5, ls.y * 0.34), label,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 34, Color(0.96, 0.92, 0.86, 0.92))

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

	# 暂停
	draw_circle(PAUSE_CENTER, PAUSE_RADIUS, Color(0.05, 0.04, 0.08, 0.42))
	draw_arc(PAUSE_CENTER, PAUSE_RADIUS, 0.0, TAU, 32, Color(0.62, 0.57, 0.71, 0.55), 2.0, true)
	draw_rect(Rect2(PAUSE_CENTER + Vector2(-7.0, -8.0), Vector2(4.0, 16.0)), Color(0.86, 0.81, 0.91, 0.85))
	draw_rect(Rect2(PAUSE_CENTER + Vector2(3.0, -8.0), Vector2(4.0, 16.0)), Color(0.86, 0.81, 0.91, 0.85))