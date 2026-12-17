extends Node2D

const Run = preload("res://run.gd")
const Dungeon = preload("res://dungeon.gd")
const Data = preload("res://data_registry.gd")
const Meta = preload("res://meta.gd")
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
	Color("#9fd2a9"), Color("#e4828b"), CYAN, Color("#d9a6f0")]
const CARD_RECTS := [Rect2(173, 221, 286, 204), Rect2(501, 221, 286, 204)]
const EVENT_RECTS := [Rect2(150, 324, 310, 104), Rect2(500, 324, 310, 104)]
const START_BUTTON := Rect2(370, 442, 220, 43)
const META_BUTTON := Rect2(340, 494, 280, 38)
const PAUSE_END_BUTTON := Rect2(360, 348, 240, 44)
const META_BACK := Rect2(360, 548, 240, 36)
const META_CARDS := [
	Rect2(52, 118, 404, 56), Rect2(52, 186, 404, 56), Rect2(52, 254, 404, 56), Rect2(52, 322, 404, 56),
	Rect2(504, 118, 404, 56), Rect2(504, 186, 404, 56), Rect2(504, 254, 404, 56), Rect2(504, 322, 404, 56),
	Rect2(52, 404, 404, 56), Rect2(504, 404, 404, 56),
]

var run := Run.new()
var battlefield := Battlefield.new()
var hud := Node2D.new()
var touch: Control = null
var meta_msg := ""
var boot_guard := 0.3
var meta_msg_time := 0.0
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
	_register_keys(&"meta", [KEY_T])
	_register_keys(&"toggle_armed_motion", [KEY_F6])
	_register_keys(&"dash", [KEY_SHIFT])
	_register_keys(&"charge", [KEY_K])
	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_LEFT
	InputMap.action_add_event(&"confirm", mouse)
	battlefield.font = font
	battlefield.run = run
	battlefield.armed_motion_enabled = "--classic-idle" not in OS.get_cmdline_user_args()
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
	if Input.is_action_just_pressed(&"toggle_armed_motion"):
		battlefield.armed_motion_enabled = not battlefield.armed_motion_enabled
	var movement := Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")
	var choice := int(Input.is_action_just_pressed(&"move_right")) - int(Input.is_action_just_pressed(&"move_left"))
	var confirm := Input.is_action_just_pressed(&"confirm")
	var attack := Input.is_action_pressed(&"confirm")
	var buy := Input.is_action_just_pressed(&"buy")
	var pause := Input.is_action_just_pressed(&"pause")
	var restart := Input.is_action_just_pressed(&"restart")
	var meta_pressed := Input.is_action_just_pressed(&"meta")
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
				if not PAUSE_END_BUTTON.has_point(tap):
					pause = true
			elif run.mode == Run.Mode.OVER or run.mode == Run.Mode.WIN:
				restart = true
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
	if run.mode == Run.Mode.EVENT:
		var hit_event := Vector2(-1.0, -1.0)
		if tap.x >= 0.0:
			hit_event = tap
		elif confirm and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			hit_event = mouse_pos
		if hit_event.x >= 0.0:
			confirm = false
			for card_index in EVENT_RECTS.size():
				if EVENT_RECTS[card_index].has_point(hit_event):
					choice = -1 if card_index == 0 else 1
					confirm = true
					break
	# 启动最初几帧屏蔽输入，避免点窗口 / 模拟事件直接把开局点掉
	if boot_guard > 0.0:
		boot_guard -= dt
		movement = Vector2.ZERO
		choice = 0
		confirm = false
		attack = false
		buy = false
		pause = false
		restart = false
		meta_pressed = false
		dash_pressed = false
		dash_held = false
		charge_held = false
		tap = Vector2(-1.0, -1.0)
	var entered_meta := false
	if run.mode == Run.Mode.TITLE:
		var hit_title := Vector2(-1.0, -1.0)
		if tap.x >= 0.0:
			hit_title = tap
		elif confirm and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			hit_title = mouse_pos
		if meta_pressed or (hit_title.x >= 0.0 and META_BUTTON.has_point(hit_title)):
			run.mode = Run.Mode.META
			confirm = false
			entered_meta = true
		elif hit_title.x >= 0.0:
			# 只认「开始」按钮，点标题别处（例如点窗口获取焦点）不开局
			confirm = START_BUTTON.has_point(hit_title)
		elif confirm and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			confirm = false
	if run.mode == Run.Mode.META and not entered_meta:
		if meta_pressed or pause:
			run.mode = Run.Mode.TITLE
			meta_msg = ""
			meta_msg_time = 0.0
		else:
			var hit_meta := Vector2(-1.0, -1.0)
			if tap.x >= 0.0:
				hit_meta = tap
			elif confirm and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
				hit_meta = mouse_pos
			if hit_meta.x >= 0.0:
				_meta_click(hit_meta)
		pause = false
		confirm = false
	if run.mode == Run.Mode.PAUSE:
		var hit_pause := Vector2(-1.0, -1.0)
		if tap.x >= 0.0:
			hit_pause = tap
		elif confirm and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			hit_pause = mouse_pos
		if restart or (hit_pause.x >= 0.0 and PAUSE_END_BUTTON.has_point(hit_pause)):
			run.end_run()
			pause = false
			confirm = false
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
	if meta_msg_time > 0.0:
		meta_msg_time -= dt
		if meta_msg_time <= 0.0:
			meta_msg = ""
	battlefield.position = combat_feedback.shake_offset()
	battlefield.refresh(dt)
	hud.queue_redraw()

func _draw_hud() -> void:
	if run.mode == Run.Mode.META:
		_draw_meta()
		return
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
	if p.branch == 0:
		_draw_breath_bar(Rect2(128, 68, 204, 9), p.breath_dragon, Color("#f0c66b"), "龙息")
		_draw_breath_bar(Rect2(664, 68, 208, 9), p.breath_demon, Color("#dd6259"), "魔息")
	_draw_items()
	_draw_minimap()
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
			_draw_pause()
		Run.Mode.REWARD:
			_draw_rewards()
		Run.Mode.BRANCH:
			_draw_branch()
		Run.Mode.EVENT:
			_draw_event()
		Run.Mode.OVER, Run.Mode.WIN:
			_draw_results()

func _draw_items() -> void:
	var inventory: Array[int] = run.player.inventory
	if inventory.is_empty():
		return
	var counts := {}
	for item in inventory:
		counts[item] = int(counts.get(item, 0)) + 1
	var kinds: Array = counts.keys()
	kinds.sort()
	for index in kinds.size():
		var item: int = kinds[index]
		var cell := Rect2(82 + index * 28, 84, 26, 26)
		hud.draw_rect(cell, Color(0.07, 0.06, 0.10, 0.78))
		hud.draw_rect(cell, EDGE, false, 1)
		var center := cell.get_center()
		if Data.has_item_art(item):
			_draw_atlas_icon(Data.item_art_cell(item), center, 21.0)
		else:
			_center(Data.item(item).name.substr(0, 1), center + Vector2(0, 5), 13, CYAN)
		var count: int = counts[item]
		if count > 1:
			var badge := "x%d" % count
			var bw := font.get_string_size(badge, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
			var bx := cell.end.x - bw - 1.0
			hud.draw_rect(Rect2(bx - 2.0, cell.end.y - 12.0, bw + 4.0, 12.0), Color(0.07, 0.06, 0.10, 0.95))
			_label(badge, Vector2(bx, cell.end.y - 2.0), 11, GOLD)

func _draw_breath_bar(bar: Rect2, value: float, color: Color, title: String) -> void:
	_label(title, bar.position + Vector2(-34, 10), 13, Color(color.r, color.g, color.b, 0.88))
	hud.draw_rect(bar, Color("#1b1725"))
	var fill := bar.size.x * clampf(value / 100.0, 0.0, 1.0)
	if fill > 0.0:
		var shown := color if value < Run.BREATH_THRESHOLD else color.lightened(0.28)
		hud.draw_rect(Rect2(bar.position, Vector2(fill, bar.size.y)), shown)
	hud.draw_rect(bar, EDGE, false, 1)
	# 气息达到阈值即觉醒，画一道刻度
	var mark_x := bar.position.x + bar.size.x * (Run.BREATH_THRESHOLD / 100.0)
	hud.draw_line(Vector2(mark_x, bar.position.y - 2), Vector2(mark_x, bar.position.y + bar.size.y + 2),
		Color(1.0, 1.0, 1.0, 0.6), 1)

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
		_panel(START_BUTTON, GOLD)
		_center("开始游戏", Vector2(480, 469), 20, GOLD)
	else:
		_center("WASD 移动  ·  鼠标瞄准  ·  J / 空格 / 左键出刀", Vector2(480, 367), 17, MUTED)
		_center("Shift 闪避 / 奔跑  ·  P / Esc 暂停  ·  F6 切换角色画面", Vector2(480, 398), 16, MUTED)
		_center("按 J / 空格 或点击下方按钮开始", Vector2(480, 426), 14, MUTED)
		_panel(START_BUTTON, GOLD)
		_center("开始游戏", Vector2(480, 469), 20, GOLD)
	_panel(META_BUTTON, CYAN)
	_center("血脉传承 (T)  ·  余烬 %d" % run.meta.ember, Vector2(480, META_BUTTON.position.y + 25), 17, CYAN)

func _draw_event() -> void:
	if run.event_index < 0:
		return
	var ev: Dictionary = Data.event(run.event_index)
	_overlay()
	_panel(Rect2(120, 118, 720, 348))
	_center("奇遇", Vector2(480, 154), 17, CYAN)
	_center(ev.title, Vector2(480, 204), 32, TEXT)
	_center(ev.desc, Vector2(480, 250), 18, MUTED)
	for i in 2:
		var opt: Dictionary = ev.opts[i]
		var rect: Rect2 = EVENT_RECTS[i]
		var selected := i == run.event_pick
		_panel(rect, CYAN if selected else EDGE)
		_center(("A · " if i == 0 else "B · ") + str(opt.text),
			Vector2(rect.get_center().x, rect.position.y + 46), 22, TEXT)
		_center(str(opt.fx), Vector2(rect.get_center().x, rect.position.y + 78), 16, GOLD if selected else MUTED)
	if touch != null:
		_center("轻触一项作出抉择", Vector2(480, 448), 15, MUTED)
	else:
		_center("A / D 选择  ·  J 确认  ·  或直接点击", Vector2(480, 448), 15, MUTED)

func _draw_meta() -> void:
	hud.draw_rect(Rect2(Vector2.ZERO, SIZE), Color("#12101a"))
	_center("血脉传承", Vector2(480, 48), 34, TEXT)
	_center("余烬 %d" % run.meta.ember, Vector2(480, 80), 20, GOLD)
	_center("登顶 %d 次  ·  最深第 %d 层  ·  累计斩杀 %d" % [
		int(run.meta.stats.get("wins", 0)), int(run.meta.stats.get("best_floor", 0)),
		int(run.meta.stats.get("kills", 0))], Vector2(480, 102), 14, MUTED)
	var nodes := Data.meta_nodes()
	for i in nodes.size():
		var def: Dictionary = nodes[i]
		var rect: Rect2 = META_CARDS[i]
		var lv: int = run.meta.level_of(def.id)
		var max_lv: int = def.costs.size()
		var owned := lv > 0
		var affordable: bool = run.meta.can_buy(def.id)
		var accent: Color = Color("#e8c06a") if int(def.branch) == 1 \
			else (Color("#d1605c") if int(def.branch) == 2 else CYAN)
		var edge: Color = GOLD if affordable else (accent if owned else EDGE)
		_panel(rect, edge)
		_label(str(def.name), rect.position + Vector2(14, 24), 18,
			TEXT if owned or affordable else MUTED)
		_label("Lv.%d/%d" % [lv, max_lv], rect.position + Vector2(112, 23), 13,
			accent if owned or affordable else MUTED.darkened(0.35))
		_label(str(def.desc), rect.position + Vector2(14, 45), 13,
			MUTED if owned else (TEXT.darkened(0.12) if affordable else MUTED.darkened(0.35)))
		var status := ""
		var status_color := MUTED
		if lv >= max_lv:
			status = "已满"
			status_color = accent
		elif not run.meta.req_ok(def):
			status = "需 " + str(def.req)
			status_color = Color("#776c88")
		else:
			status = "余烬 %d" % int(def.costs[lv])
			status_color = GOLD if affordable else Color("#a8646c")
		var text_w := font.get_string_size(status, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
		_label(status, rect.position + Vector2(rect.size.x - text_w - 14, 31), 15, status_color)
	if not meta_msg.is_empty():
		_center(meta_msg, Vector2(480, 486), 16, Color("#e4828b") if meta_msg.contains("不足") else GOLD)
	else:
		_center("点击节点消耗余烬解锁  ·  局外只解锁机制，选了对应血脉才生效", Vector2(480, 486), 14, MUTED)
	_panel(META_BACK, CYAN)
	_center("返回 (T / Esc)" if touch == null else "轻触返回", Vector2(480, META_BACK.position.y + 24), 17, CYAN)

func _meta_click(pos: Vector2) -> void:
	if META_BACK.has_point(pos):
		run.mode = Run.Mode.TITLE
		meta_msg = ""
		meta_msg_time = 0.0
		return
	var nodes := Data.meta_nodes()
	for i in nodes.size():
		if not META_CARDS[i].has_point(pos):
			continue
		var def: Dictionary = nodes[i]
		if run.meta.buy(def.id):
			meta_msg = "%s 已解锁至 Lv.%d" % [def.name, run.meta.level_of(def.id)]
			meta_msg_time = 2.4
		elif not run.meta.req_ok(def):
			meta_msg = "需要先解锁前置节点 %s" % def.req
			meta_msg_time = 2.2
		elif run.meta.level_of(def.id) >= def.costs.size():
			meta_msg = "%s 已满级" % def.name
			meta_msg_time = 2.0
		else:
			meta_msg = "余烬不足，还差 %d" % maxi(0, run.meta.next_cost(def.id) - run.meta.ember)
			meta_msg_time = 2.0
		return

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
	_center("血脉觉醒", Vector2(480, 132), 32, TEXT)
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
	if run.ember_kept > 0:
		_center("余烬 +%d  ·  现有 %d" % [run.ember_kept, run.meta.ember], Vector2(480, 362), 16, GOLD)
	if touch != null:
		_center("轻触返回主界面", Vector2(480, 395), 21, CYAN)
	else:
		_center("按 R / J 返回主界面", Vector2(480, 395), 21, CYAN)

func _draw_pause() -> void:
	_overlay()
	_panel(Rect2(312, 196, 336, 238))
	_center("暂停", Vector2(480, 268), 42, TEXT)
	_center("轻触屏幕继续" if touch != null else "按 P 或 Esc 继续", Vector2(480, 314), 18, CYAN)
	_panel(PAUSE_END_BUTTON, Color("#e4828b"))
	_center("结束游戏" if touch != null else "结束游戏（按 R）",
		Vector2(480, PAUSE_END_BUTTON.position.y + 29), 20, Color("#f0a0a6"))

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
