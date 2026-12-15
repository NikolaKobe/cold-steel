extends Node2D

const Run = preload("res://run.gd")
const Dungeon = preload("res://dungeon.gd")
const Data = preload("res://data_registry.gd")
const Battlefield = preload("res://battlefield.gd")
const CombatFeedback = preload("res://combat_feedback.gd")
const TouchControls = preload("res://touch_controls.gd")
const SIZE := Vector2(960, 600)
const INK := Color("#11101b")
const TEXT := Color("#ede7f1")
const MUTED := Color("#b4a9c1")
const EDGE := Color("#42374e")
const CYAN := Color("#9ee7ed")
const GOLD := Color("#edc581")
const ROOM_COLORS := [Color("#82b4e4"), Color("#9b88bb"), GOLD,
	Color("#9fd2a9"), Color("#e4828b"), CYAN]
const CARD_RECTS := [Rect2(173, 221, 286, 204), Rect2(501, 221, 286, 204)]

var run := Run.new()
var battlefield := Battlefield.new()
var hud := Node2D.new()
var touch: Control = null
var font: Font = preload("res://assets/fonts/coldsteel_font.ttf")
@onready var combat_feedback: CombatFeedback = $CombatFeedback

func _ready() -> void:
	_register_keys(&"move_left", [KEY_A, KEY_LEFT])
	_register_keys(&"move_right", [KEY_D, KEY_RIGHT])
	_register_keys(&"move_up", [KEY_W, KEY_UP])
	_register_keys(&"move_down", [KEY_S, KEY_DOWN])
	_register_keys(&"confirm", [KEY_J, KEY_SPACE])
	_register_keys(&"buy", [KEY_J])
	_register_keys(&"pause", [KEY_P, KEY_ESCAPE])
	_register_keys(&"restart", [KEY_R])
	_register_keys(&"dash", [KEY_SHIFT])
	_register_keys(&"charge", [KEY_K])
	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_LEFT
	InputMap.action_add_event(&"confirm", mouse)
	battlefield.font = font
	battlefield.run = run
	battlefield.combat_feedback = combat_feedback
	run.knockback_scale = combat_feedback.knockback_scale
	run.material_hit.connect(combat_feedback.on_material_hit)
	add_child(battlefield)
	hud.draw.connect(_draw_hud)
	add_child(hud)
	if OS.has_feature("mobile") or DisplayServer.is_touchscreen_available() \
			or "--touch" in OS.get_cmdline_args() or "--touch" in OS.get_cmdline_user_args():
		var layer := CanvasLayer.new()
		layer.layer = 32
		add_child(layer)
		touch = TouchControls.new()
		layer.add_child(touch)

func _register_keys(action: StringName, keys: Array) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action)
	for key: Key in keys:
		var event := InputEventKey.new()
		event.physical_keycode = key
		InputMap.action_add_event(action, event)

func _physics_process(dt: float) -> void:
	var movement := Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")
	var choice := int(Input.is_action_just_pressed(&"move_right")) - int(Input.is_action_just_pressed(&"move_left"))
	var confirm := Input.is_action_just_pressed(&"confirm")
	var attack := Input.is_action_pressed(&"confirm")
	var buy := Input.is_action_just_pressed(&"buy")
	var pause := Input.is_action_just_pressed(&"pause")
	var restart := Input.is_action_just_pressed(&"restart")
	var dash_pressed := Input.is_action_just_pressed(&"dash")
	var dash_held := Input.is_action_pressed(&"dash")
	var charge_held := Input.is_action_pressed(&"charge") \
		or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
	var mouse_pos := get_local_mouse_position()
	var aim_point := mouse_pos
	var tap := Vector2(-1.0, -1.0)
	if touch != null:
		touch.ui_mode = run.mode != Run.Mode.PLAY
		if touch.move_vec != Vector2.ZERO:
			movement = touch.move_vec
		if touch.attack_pressed:
			confirm = true
		if touch.attack_held:
			attack = true
		if touch.pause_pressed:
			pause = true
		if touch.dash_pressed:
			dash_pressed = true
		if touch.dash_held:
			dash_held = true
		touch.dash_ratio = clampf(1.0 - run.player.dash_cooldown / Run.DASH_COOLDOWN, 0.0, 1.0)
		touch.charge_unlocked = run.player.level >= Data.move(3).level
		touch.demon_mode = run.player.branch == Run.BRANCH_DEMON
		if run.player.branch == Run.BRANCH_DEMON:
			# 魔族的蓄力键改成血怒：冷却条按 30 秒 CD 走，血怒生效时按钮保持满亮
			if run.player.buff_cd > 0.0:
				touch.charge_ratio = clampf(1.0 - run.player.buff_cd / 30.0, 0.0, 1.0)
				touch.charge_ready = false
			else:
				touch.charge_ratio = 1.0 if run.player.buff_time > 0.0 else 0.0
				touch.charge_ready = run.player.buff_time > 0.0
		else:
			touch.charge_ratio = clampf(run.player.charge_time / Run.CHARGE_TIME, 0.0, 1.0)
			touch.charge_ready = run.player.charge_time >= Run.CHARGE_TIME
		if touch.charge_held:
			charge_held = true
		tap = touch.tap_pos
		var aim_dir: Vector2 = touch.aim_vec
		if aim_dir == Vector2.ZERO:
			aim_dir = touch.charge_aim_vec
		if aim_dir == Vector2.ZERO and run.player.charging:
			# 蓄力时摇杆往哪推，剑气就朝哪放
			aim_dir = touch.move_vec
		if run.player.charging:
			# 蓄力时方向只听玩家的，别被最近敌人拽走
			aim_point = run.player.pos + Vector2.from_angle(run.player.aim) * 240.0 \
				if aim_dir == Vector2.ZERO else _resolve_aim(aim_dir)
		else:
			aim_point = _resolve_aim(aim_dir)
		if tap.x >= 0.0:
			if run.mode == Run.Mode.PAUSE:
				pause = true
			elif run.mode == Run.Mode.OVER or run.mode == Run.Mode.WIN:
				restart = true
			elif run.mode == Run.Mode.TITLE:
				confirm = true
			elif run.mode == Run.Mode.PLAY:
				run.buy_target = tap
	if run.mode == Run.Mode.BRANCH:
		var hit2 := Vector2(-1.0, -1.0)
		if tap.x >= 0.0:
			hit2 = tap
		elif confirm and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			hit2 = mouse_pos
		if hit2.x >= 0.0:
			confirm = false
			for card_index in CARD_RECTS.size():
				if CARD_RECTS[card_index].has_point(hit2):
					choice = -1 if card_index == 0 else 1
					confirm = true
					break
	if run.mode == Run.Mode.REWARD:
		var hit := Vector2(-1.0, -1.0)
		if tap.x >= 0.0:
			hit = tap
		elif confirm and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			hit = mouse_pos
		if hit.x >= 0.0:
			confirm = false
			for card_index in CARD_RECTS.size():
				if CARD_RECTS[card_index].has_point(hit):
					choice = -1 if card_index == 0 else 1
					confirm = true
					break
	var previous_room_revision := run.room_revision
	var simulation_dt := combat_feedback.advance(dt)
	run.tick(simulation_dt, movement, aim_point, attack, confirm, buy, pause, restart, choice,
		dash_pressed, dash_held, charge_held)
	if touch != null:
		touch.clear_frame()
	var room_changed := previous_room_revision != run.room_revision
	if room_changed:
		combat_feedback.clear()
	if simulation_dt > 0.0 or room_changed or run.mode != Run.Mode.PLAY:
		battlefield.update_walk_animation(previous_room_revision)


func _resolve_aim(dir: Vector2) -> Vector2:
	if dir.length() > 0.05:
		return run.player.pos + dir.normalized() * 240.0
	var best := INF
	var target := Vector2.ZERO
	var found := false
	for e in run.enemies:
		if e.hp <= 0.0:
			continue
		var dist: float = run.player.pos.distance_squared_to(e.pos)
		if dist < best:
			best = dist
			target = e.pos
			found = true
	if found:
		return target
	return run.player.pos + Vector2.from_angle(run.player.aim) * 240.0

func _process(dt: float) -> void:
	battlefield.position = combat_feedback.shake_offset()
	battlefield.refresh(dt)
	hud.queue_redraw()

func _draw_hud() -> void:
	if run.mode == Run.Mode.TITLE:
		_draw_title()
		return
	var p := run.player
	_panel(Rect2(80, 18, 260, 44))
	_panel(Rect2(620, 18, 260, 44))
	_label("生命", Vector2(92, 45), 14, MUTED)
	for i in int(p.max_hp):
		var slot := Rect2(130 + i * 19, 31, 15, 14)
		hud.draw_rect(slot, Color("#392b3f"))
		slot.size.x *= clampf(p.hp - i, 0.0, 1.0)
		if slot.size.x > 0:
			hud.draw_rect(slot, Color("#d97683"))
		if i < p.hp:
			hud.draw_line(slot.position, slot.position + Vector2(slot.size.x, 0), Color("#fac3b9"), 1)
	_draw_atlas_icon(Vector2i(2, 7), Vector2(644, 40), 24.0)
	_label(str(p.coins), Vector2(662, 46), 18, GOLD)
	_label("Lv.%d" % p.level, Vector2(728, 45), 15, TEXT)
	var xp := Rect2(778, 35, 88, 8)
	hud.draw_rect(xp, EDGE)
	xp.size.x *= p.xp / p.xp_need
	if xp.size.x > 0:
		hud.draw_rect(xp, CYAN)
	_center("第 %d 层 · %s" % [run.dungeon.depth + 1,
		Data.theme_name(run.dungeon.theme_at(run.dungeon.depth))],
		Vector2(480, 48), 23, TEXT)
	_draw_minimap()
	_draw_moves()
	_draw_shop_hint()
	for enemy in run.enemies:
		if enemy.type == Run.EnemyType.BOSS and enemy.hp > 0.0:
			var boss_bar := Rect2(279, 508, 402, 10)
			hud.draw_rect(boss_bar.grow(2), INK)
			hud.draw_rect(boss_bar, EDGE)
			boss_bar.size.x *= enemy.hp / enemy.max_hp
			hud.draw_rect(boss_bar, Color("#d97683"))
			if not enemy.display_name.is_empty():
				_center(enemy.display_name, Vector2(480, 504), 16, TEXT)
			break
	if run.banner_time > 0.0:
		_panel(Rect2(366, 88, 228, 35))
		_center(run.banner, Vector2(480, 111), 17, CYAN)
	match run.mode:
		Run.Mode.PAUSE:
			_modal("暂停", "轻触屏幕继续" if touch != null else "按 P 或 Esc 继续")
		Run.Mode.REWARD:
			_draw_rewards()
		Run.Mode.BRANCH:
			_draw_branch()
		Run.Mode.OVER, Run.Mode.WIN:
			_draw_results()

func _draw_minimap() -> void:
	var anchor := Vector2(754, 96)
	const STEP := Vector2(20, 16)
	_panel(Rect2(anchor - Vector2(10, 10), Vector2(106, 52)))
	for i in run.dungeon.rooms.size():
		var room = run.dungeon.rooms[i]
		var center := anchor + Vector2(room.cell) * STEP
		for link: int in room.links:
			if link <= i:
				continue
			var neighbor = run.dungeon.rooms[link]
			var color := Color("#665a78") if room.visited and neighbor.visited else EDGE
			hud.draw_line(center, anchor + Vector2(neighbor.cell) * STEP, color, 2)
	for i in run.dungeon.rooms.size():
		var room = run.dungeon.rooms[i]
		var center := anchor + Vector2(room.cell) * STEP
		var rect := Rect2(center - Vector2(5, 4), Vector2(10, 8))
		var color: Color = ROOM_COLORS[room.kind]
		if not room.visited:
			color = color.darkened(0.50)
		hud.draw_rect(rect, color)
		if i == run.dungeon.index:
			hud.draw_rect(rect.grow(2), TEXT, false, 1)

func _draw_moves() -> void:
	var moves := Data.moves()
	for i in moves.size():
		var move: Dictionary = moves[i]
		var rect := Rect2(219 + i * 133, 550, 124, 33)
		var unlocked: bool = run.player.level >= move.level
		var active := unlocked and run.swing.active and run.swing.move == i
		# 龙族不练突刺，魔族第四下改成血环斩，这里跟着换名字
		var name: String = move.name
		var sealed := false
		match i:
			1:
				if run.player.branch == Run.BRANCH_DRAGON:
					name = "龙息"
					sealed = false
			3:
				if run.player.branch == Run.BRANCH_DEMON:
					name = "血环斩"
				if run.player.branch == Run.BRANCH_DRAGON:
					name = "龙吟剑气"
		_panel(rect, CYAN if active else EDGE)
		_label(name, rect.position + Vector2(11, 22), 16, TEXT if unlocked and not sealed else MUTED.darkened(0.32))
		_label("Lv.%d" % move.level, rect.position + Vector2(79, 22), 12, CYAN if active else MUTED)

func _draw_shop_hint() -> void:
	if run.mode != Run.Mode.PLAY or run.dungeon.rooms.is_empty():
		return
	var best: Dictionary = {}
	var best_distance := 140.0
	for pickup in run.dungeon.rooms[run.dungeon.index].pickups:
		var item: int = pickup.item
		if item < 0:
			continue
		var distance := run.player.pos.distance_to(pickup.pos)
		if distance < best_distance:
			best_distance = distance
			best = pickup
	if best.is_empty():
		return
	var data: Dictionary = Data.item(best.item)
	var affordable: bool = run.player.coins >= best.price
	var text := "%s　%s　%d 金币" % [data.name, data.effect, best.price]
	if affordable:
		text += "　轻触购买"
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 38.0
	_panel(Rect2(480.0 - width * 0.5, 464, width, 34), GOLD if affordable else EDGE)
	_center(text, Vector2(480, 487), 16, GOLD if affordable else Color("#d97683"))

func _draw_title() -> void:
	hud.draw_rect(Rect2(Vector2.ZERO, SIZE), Color("#12101a"))
	for i in 13:
		var origin := Vector2(90 + i * 58, 424 + i % 3 * 19)
		hud.draw_line(origin, origin + Vector2(178, -291), Color(0.42, 0.57, 0.66, 0.08), 1)
	_draw_atlas_icon(Vector2i(1, 2), Vector2(480, 139), 75.0)
	_center("冷刃回廊", Vector2(480, 247), 66, TEXT)
	_center("COLD STEEL CORRIDOR", Vector2(480, 284), 17, CYAN)
	hud.draw_line(Vector2(349, 311), Vector2(611, 311), EDGE, 1)
	if touch != null:
		_center("左下摇杆移动  ·  右下「斩」出刀  ·  「闪」闪避", Vector2(480, 367), 17, MUTED)
		_center("按住「闪」奔跑  ·  轻触自动瞄最近的敌人", Vector2(480, 398), 16, MUTED)
		_panel(Rect2(370, 442, 220, 43), GOLD)
		_center("轻触开始", Vector2(480, 469), 20, GOLD)
	else:
		_center("WASD 移动  ·  鼠标瞄准  ·  J / 空格 / 左键出刀", Vector2(480, 367), 17, MUTED)
		_center("Shift 闪避 / 按住奔跑  ·  P / Esc 暂停", Vector2(480, 398), 16, MUTED)
		_panel(Rect2(370, 442, 220, 43), GOLD)
		_center("按 J 开始", Vector2(480, 469), 20, GOLD)

func _draw_rewards() -> void:
	_overlay()
	_center("二选一", Vector2(480, 155), 32, TEXT)
	if touch != null:
		_center("点击卡片即可领取", Vector2(480, 187), 16, MUTED)
	else:
		_center("A / D 选择  ·  J 确认  ·  也可直接点击卡片", Vector2(480, 187), 16, MUTED)
	for i in run.offers.size():
		var item: int = run.offers[i]
		var rect: Rect2 = CARD_RECTS[i]
		var center := rect.get_center()
		var selected := i == run.selected
		_panel(rect, CYAN if selected else EDGE)
		if Data.has_item_art(item):
			_draw_atlas_icon(Data.item_art_cell(item), Vector2(center.x, 283), 65)
		else:
			hud.draw_circle(Vector2(center.x, 283), 26, EDGE)
			_center(Data.item(item).name.substr(0, 1), Vector2(center.x, 291), 25, CYAN)
		_center(Data.item(item).name, Vector2(center.x, 354), 26, TEXT)
		_center(Data.item(item).effect, Vector2(center.x, 389), 17, CYAN if selected else MUTED)

const BRANCH_CARDS := [
	{"name": "龙族血脉", "line1": "剑气贯穿万物", "line2": "蓄力更快 · 剑气更宽",
		"line3": "十五级起双发剑气", "color": Color("#e8c06a")},
	{"name": "魔族后裔", "line1": "蓄力化为血怒", "line2": "攻速 +50% · 击中回血",
		"line3": "十五级起闪避更远", "color": Color("#d1605c")}]

func _draw_branch() -> void:
	_overlay()
	_center("血脉觉醒 · 十级", Vector2(480, 132), 32, TEXT)
	_center("选择一条走到二十级的路，选完不可更改", Vector2(480, 168), 17, MUTED)
	for i in 2:
		var card: Dictionary = BRANCH_CARDS[i]
		var rect: Rect2 = CARD_RECTS[i]
		var center := rect.get_center()
		var selected := i == run.branch_pick
		var accent: Color = card.color
		_panel(rect, accent if selected else EDGE)
		hud.draw_circle(Vector2(center.x, 272), 30, Color(accent.r, accent.g, accent.b, 0.22))
		hud.draw_arc(Vector2(center.x, 272), 30, 0.0, TAU, 32, accent, 2.0, true)
		_center(card.name.substr(0, 1), Vector2(center.x, 283), 30, accent)
		_center(card.name, Vector2(center.x, 330), 28, accent if selected else TEXT)
		_center(card.line1, Vector2(center.x, 362), 16, MUTED)
		_center(card.line2, Vector2(center.x, 385), 16, MUTED)
		_center(card.line3, Vector2(center.x, 407), 15, Color(accent.r, accent.g, accent.b, 0.75))

func _draw_results() -> void:
	_overlay()
	_panel(Rect2(312, 161, 336, 283))
	_center("登顶" if run.mode == Run.Mode.WIN else "刀折", Vector2(480, 230), 42, GOLD)
	_center("第 %d 层  ·  斩杀 %d  ·  Lv.%d" % [run.dungeon.depth + 1, run.kills, run.player.level],
		Vector2(480, 293), 18, TEXT)
	var seconds := int(run.time)
	_center("用时 %02d:%02d" % [floori(seconds / 60.0), seconds % 60], Vector2(480, 334), 18, MUTED)
	if touch != null:
		_center("轻触屏幕重开", Vector2(480, 395), 21, CYAN)
	else:
		_center("按 R 重开", Vector2(480, 395), 21, CYAN)

func _modal(title: String, subtitle: String) -> void:
	_overlay()
	_panel(Rect2(312, 211, 336, 175))
	_center(title, Vector2(480, 284), 42, TEXT)
	_center(subtitle, Vector2(480, 335), 18, CYAN)

func _overlay() -> void:
	hud.draw_rect(Rect2(Vector2.ZERO, SIZE), Color(0.03, 0.02, 0.05, 0.82))

func _panel(rect: Rect2, outline := EDGE) -> void:
	hud.draw_rect(rect, INK)
	hud.draw_rect(rect, outline, false, 1)

func _draw_atlas_icon(cell: Vector2i, center: Vector2, size: float) -> void:
	hud.draw_texture_rect_region(Battlefield.ATLAS,
		Rect2(center - Vector2.ONE * size * 0.5, Vector2.ONE * size),
		Rect2(Vector2(cell) * 64, Vector2.ONE * 64))

func _label(label: String, position: Vector2, size: int, color: Color) -> void:
	hud.draw_string(font, position, label, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)

func _center(label: String, position: Vector2, size: int, color: Color) -> void:
	_label(label, position - Vector2(font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x * 0.5, 0),
		size, color)
