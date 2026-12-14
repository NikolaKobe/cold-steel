extends Node2D

const Dungeon = preload("res://dungeon.gd")
const Run = preload("res://run.gd")
const SideRun = preload("res://side_run.gd")
const KatanaRig = preload("res://katana_rig.gd")
const CombatFeedback = preload("res://combat_feedback.gd")
const ATLAS = preload("res://tilemap/RPG_Fantasy_Starter_Pack.png")
const BLOODSTONE_ROOM = preload("res://assets/bloodstone-room.png")
const BLOODSTONE_PROPS = preload("res://assets/bloodstone-obstacles.png")
const BLOODSTONE_SMALL_PROPS = preload("res://assets/bloodstone-small-obstacles.png")
const PRISON_GATES = preload("res://assets/prison-gates.png")
const SWORDSMAN = preload("res://assets/swordsman-qwen-chibi.png")
const SWORDSMAN_WALK = preload("res://assets/swordsman-qwen-chibi-walk.png")
const SWORDSMAN_CELL := 72
const SWORDSMAN_ANCHOR := Vector2(36, 55)
const WALK_FRAME_COUNT := 20
const WALK_DISTANCE_PER_FRAME := 2.0
const WALK_FRAMES_PER_POSE := 5
# Sword-hand offsets from the character pivot for idle, four run poses and windup.
const SWORDSMAN_GRIPS := [
	[Vector2(4, -7), Vector2(-2, -7), Vector2(-2, -7), Vector2(4, -9), Vector2(6, -11), Vector2(2, -7)],
	[Vector2(-6, -9), Vector2(-6, -7), Vector2(-6, -9), Vector2(-6, -7), Vector2(-6, -7), Vector2(-8, -7)],
	[Vector2(-14, -9), Vector2(-14, -15), Vector2(-12, -11), Vector2(-14, -9), Vector2(-12, -15), Vector2(-16, -8)],
	[Vector2(4, -9), Vector2(4, -7), Vector2(4, -9), Vector2(4, -7), Vector2(4, -7), Vector2(8, -7)],
	[Vector2(-6, -7), Vector2(0, -7), Vector2(0, -7), Vector2(-6, -9), Vector2(-8, -11), Vector2(-2, -7)],
	[Vector2(-9.5, -7.5), Vector2(-14, -9), Vector2(-18, -15), Vector2(-18, -15), Vector2(-16, -15), Vector2(-9.5, -5.5)],
	# In the first upward run pose, the sleeve hides the hand at its outer edge.
	[Vector2(12, -14), Vector2(12.5, -18.5), Vector2(10.5, -10), Vector2(10.5, -16), Vector2(12.5, -13.5), Vector2(10, -12)],
	[Vector2(9.5, -7.5), Vector2(12, -9), Vector2(16, -15), Vector2(16, -15), Vector2(14, -15), Vector2(9.5, -5.5)],
]
const ATTACK_SHOULDERS := [
	Vector2(5, -18), Vector2(-5, -18), Vector2(-8, -17), Vector2(3, -18),
	Vector2(-5, -18), Vector2(-7, -20), Vector2(8, -22), Vector2(7, -20),
]
const ITEM_ART := {
	2: Vector2i(0, 4), 4: Vector2i(1, 4), 7: Vector2i(2, 3),
	Run.Pickup.CHEST: Vector2i(1, 7), Run.Pickup.REST: Vector2i(5, 3)
}
const ENEMY_COLORS := [Color("#b489da"), Color("#dc675f"), Color("#81b9d4"),
	Color("#df725f"), Color("#a9c198"), Color("#b68ec0"), Color("#ccac82"), Color("#dbb6e4")]
const FLOOR_COLORS := [Color("#201a2d"), Color("#172421"), Color("#27231e"),
	Color("#281c1a"), Color("#18232f"), Color("#211b30"), Color("#151d2b")]

var run: Run
var combat_feedback: CombatFeedback
var font: Font
var background := Node2D.new()
var revision := -1
var open_doors := false
var messages: Array[Dictionary] = []
var katana := KatanaRig.new()
var walk_distance := 0.0
var walking := false
var player_facing_row := 2
var side_run_distance := 0.0
var side_run := SideRun.new()
var side_run_view := SubViewport.new()
var side_run_active := false

func _ready() -> void:
	texture_filter = TEXTURE_FILTER_NEAREST
	background.texture_filter = TEXTURE_FILTER_LINEAR
	background.z_index = -1
	add_child(background)
	background.draw.connect(_draw_room)
	add_child(katana)
	# Rasterize the rig at the source pixel scale, then upscale like the frame atlas.
	side_run_view.size = Vector2i(72, 44)
	side_run_view.transparent_bg = true
	side_run_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(side_run_view)
	side_run.position = Vector2(36, 34)
	side_run_view.add_child(side_run)
	run.notice.connect(_add_message)

func update_walk_animation(previous_room_revision: int) -> void:
	if previous_room_revision != run.room_revision:
		walk_distance = 0.0
		side_run_distance = 0.0
		walking = false
		player_facing_row = 2
		return
	var displacement := run.movement_delta
	var distance := displacement.length()
	walking = run.mode == Run.Mode.PLAY and distance > 0.01
	if walking:
		var previous_facing := player_facing_row
		player_facing_row = _facing_row(displacement.angle())
		walk_distance = fposmod(walk_distance + distance, WALK_FRAME_COUNT * WALK_DISTANCE_PER_FRAME)
		if player_facing_row in [0, 4]:
			if previous_facing != player_facing_row:
				side_run_distance = 0.0
			side_run_distance = fposmod(side_run_distance + absf(displacement.x), SideRun.CYCLE_DISTANCE)

func refresh(dt: float) -> void:
	if revision != run.room_revision:
		revision = run.room_revision
		messages.clear()
		background.queue_redraw()
	if open_doors != run.dungeon.door_open:
		open_doors = run.dungeon.door_open
		background.queue_redraw()
	if run.mode in [Run.Mode.PLAY, Run.Mode.OVER, Run.Mode.WIN]:
		for i in range(messages.size() - 1, -1, -1):
			messages[i].age += dt
			if messages[i].age >= 0.8:
				messages.remove_at(i)
	_refresh_side_run()
	queue_redraw()

func _refresh_side_run() -> void:
	var active := walking and run.mode == Run.Mode.PLAY and run.player.hp > 0.0 \
		and not _show_attack_pose() and player_facing_row in [0, 4]
	if active != side_run_active:
		side_run_active = active
		side_run_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS if active else SubViewport.UPDATE_DISABLED
	if active:
		var frame := 1 + floori(side_run_distance / (SideRun.FRAME_DISTANCE * WALK_FRAMES_PER_POSE))
		var grip: Vector2 = SWORDSMAN_GRIPS[player_facing_row][frame]
		if player_facing_row == 4:
			grip.x = -grip.x
		side_run.pose(side_run_distance, grip)

func _draw_room() -> void:
	if run.dungeon.rooms.is_empty():
		return
	var base: Color = FLOOR_COLORS[run.dungeon.depth]
	var tile_size := Vector2.ONE * Dungeon.TILE_SIZE
	var bounds := Rect2(Dungeon.ORIGIN, Vector2(Dungeon.SIZE) * tile_size)
	background.draw_rect(bounds.grow(2), base.lightened(0.24), false, 2)
	var bloodstone := run.dungeon.depth == 0
	if bloodstone:
		background.draw_texture_rect(BLOODSTONE_ROOM, bounds, false)
		for obstacle: Dungeon.Obstacle in run.dungeon.rooms[run.dungeon.index].obstacles:
			var area := obstacle.area
			var prop_size := Vector2(area.size) * tile_size
			var destination := Rect2(Dungeon.ORIGIN + Vector2(area.position) * tile_size, prop_size)
			var atlas := BLOODSTONE_PROPS if area.size.y == 2 else BLOODSTONE_SMALL_PROPS
			var source := Rect2(Vector2(obstacle.variant * prop_size.x * 2, 0), prop_size * 2)
			background.draw_texture_rect_region(atlas, destination, source)
	for y in Dungeon.SIZE.y:
		for x in Dungeon.SIZE.x:
			var cell := Vector2i(x, y)
			var tile := run.dungeon.tile_at(cell)
			if bloodstone or tile == Dungeon.Tile.DOOR:
				continue
			var origin := Dungeon.ORIGIN + Vector2(cell) * tile_size
			var rect := Rect2(origin, tile_size)
			var variation := float((x * 13 + y * 17) % 7) * 0.008
			background.draw_rect(rect, base.lightened(variation))
			match tile:
				Dungeon.Tile.WALL:
					background.draw_rect(rect.grow(-1), base.lightened(0.09))
					background.draw_rect(Rect2(origin + Vector2(1, 1), Vector2(36, 5)), base.lightened(0.18))
					background.draw_line(origin + Vector2(2, 33), origin + Vector2(36, 33), base.darkened(0.25), 3)
				_:
					background.draw_rect(rect, base.darkened(0.15), false, 1)
					if (x * 3 + y * 11) % 9 == 0:
						background.draw_rect(Rect2(origin + Vector2(8, 24), Vector2(6, 2)), base.lightened(0.08))
	for side: Vector2i in Dungeon.DIRECTIONS:
		if run.dungeon.neighbor_in(side) < 0:
			continue
		var doorway := run.dungeon.door_bounds(side)
		var state := int(run.dungeon.door_open)
		var source_origin := Vector2(Dungeon.DIRECTIONS.find(side), state) * Dungeon.TILE_SIZE * 4
		background.draw_texture_rect_region(PRISON_GATES, doorway, Rect2(source_origin, doorway.size * 2))

func _draw() -> void:
	if run.dungeon.rooms.is_empty():
		return
	for pickup: Dictionary in run.dungeon.rooms[run.dungeon.index].pickups:
		_draw_pickup(pickup)
	for enemy in run.enemies:
		_draw_enemy(enemy)
	for bullet in run.bullets:
		if bullet.life > 0.0:
			draw_circle(bullet.pos, 8, Color(bullet.color, 0.20), true, -1, true)
			draw_circle(bullet.pos, 5, bullet.color, true, -1, true)
	for wave in run.waves:
		var angle := wave.velocity.angle()
		draw_arc(wave.pos - wave.velocity.normalized() * 15.0, 27, angle - 1.15, angle + 1.15,
			18, Color("#497d9b"), 8, true)
		draw_arc(wave.pos - wave.velocity.normalized() * 15.0, 28, angle - 1.0, angle + 1.0,
			18, wave.color, 3, true)
	_draw_player()
	combat_feedback.draw_impacts(self)
	for message in messages:
		var color := Color(message.color, 1.0 - message.age / 0.8)
		var position: Vector2 = message.pos - Vector2(0, 22 + message.age * 30)
		_caption(message.text, position, color, 16)

func _draw_player() -> void:
	var player := run.player
	var pos := player.pos
	draw_ellipse_shadow(pos + Vector2(0, 3), 14)
	var direction := _player_direction()
	if player.hp <= 0.0:
		draw_set_transform(pos + Vector2(-11, 0), PI * 0.5)
		_draw_swordsman(Vector2.ZERO, direction, 0, Color("#957b8c"))
		draw_set_transform(Vector2.ZERO)
		return
	if player.invulnerable > 0.0 and int(player.invulnerable * 20) % 2 == 0:
		draw_arc(pos, 17, 0, TAU, 24, Color("#da7377"), 2, true)
	if side_run_active:
		var mirror := -1.0 if direction == 4 else 1.0
		var center := pos.round()
		var grip := center + side_run.grip_offset() * Vector2(mirror, 1.0)
		katana.pose(grip, KatanaRig.held_angle(direction))
		var projection := KatanaRig.held_projection(direction)
		katana.draw_blade(self, projection, KatanaRig.BladePart.HANDLE)
		draw_set_transform(center, 0.0, Vector2(mirror, 1.0))
		draw_texture_rect(side_run_view.get_texture(),
			Rect2(-side_run.position * 2.0, Vector2(side_run_view.size) * 2.0), false, _player_tint())
		draw_set_transform(Vector2.ZERO)
		katana.draw_blade(self, projection, KatanaRig.BladePart.GUARD_AND_EDGE)
		return
	var frame := _swordsman_frame()
	var tint := _player_tint()
	if not _show_attack_pose():
		var grip: Vector2 = SWORDSMAN_GRIPS[direction][frame]
		katana.pose(pos.round() + grip, KatanaRig.held_angle(direction))
		_draw_armed_pose(pos, direction, frame, tint, KatanaRig.held_projection(direction))
		return
	_draw_attack(pos.round(), direction, frame, tint)

func _draw_armed_pose(pos: Vector2, direction: int, frame: int, tint: Color, projection: Vector2) -> void:
	if not KatanaRig.blade_in_front(direction):
		katana.draw_blade(self, projection)
		_draw_swordsman(pos, direction, frame, tint)
		return
	# The hand covers the handle while the guard and edge pass in front of the body.
	katana.draw_blade(self, projection, KatanaRig.BladePart.HANDLE)
	_draw_swordsman(pos, direction, frame, tint)
	katana.draw_blade(self, projection, KatanaRig.BladePart.GUARD_AND_EDGE)

func _draw_attack(pos: Vector2, direction: int, frame: int, tint: Color) -> void:
	var side := float(run.swing.direction)
	var move := run.swing.move
	var aim := run.swing.angle
	var progress := run.swing_progress()
	var shoulder: Vector2 = pos + ATTACK_SHOULDERS[direction]
	var windup: Vector2 = pos + SWORDSMAN_GRIPS[direction][5]
	# The atlas uses the idle artwork for its recovery frame.
	var recovery: Vector2 = pos + SWORDSMAN_GRIPS[direction][0]
	var windup_weight := smoothstep(0.0, KatanaRig.STRIKE_FRAME_START, progress)
	var return_weight := smoothstep(KatanaRig.STRIKE_FRAME_END, KatanaRig.RETURN_TO_HELD, progress)
	var stroke_time := clampf(progress, KatanaRig.STRIKE_FRAME_START, KatanaRig.STRIKE_FRAME_END)
	var stroke_angle := KatanaRig.attack_angle(move, aim, side, stroke_time)
	var raised_angle := lerp_angle(KatanaRig.held_angle(direction), stroke_angle, windup_weight)
	var angle := lerp_angle(raised_angle, KatanaRig.held_angle(player_facing_row), return_weight)
	var projection := KatanaRig.held_projection(direction).lerp(Vector2(1.0, side), windup_weight)
	projection = projection.lerp(KatanaRig.held_projection(player_facing_row), return_weight)
	projection.y = maxf(absf(projection.y), 0.34) * (-1.0 if projection.y < 0.0 else 1.0)
	katana.pose_attack(shoulder, windup, recovery, move, aim, side, progress, angle)
	katana.draw_smear(self, move, aim, side, progress)
	if frame != 6:
		_draw_armed_pose(pos, direction, frame, tint, projection)
		return
	var weapon_behind := not KatanaRig.blade_in_front(direction)
	if weapon_behind:
		katana.draw_blade(self, projection)
		katana.draw_arm(self, tint)
		katana.draw_fist(self, direction, tint)
	draw_texture_rect_region(KatanaRig.STRIKE,
		Rect2(pos - SWORDSMAN_ANCHOR, Vector2.ONE * SWORDSMAN_CELL),
		Rect2(0, direction * SWORDSMAN_CELL, SWORDSMAN_CELL, SWORDSMAN_CELL), tint)
	if not weapon_behind:
		katana.draw_arm(self, tint)
		katana.draw_blade(self, projection)
		katana.draw_fist(self, direction, tint)

func _player_tint() -> Color:
	return Color.WHITE.lerp(Color("#ff7780"), run.player.hurt * 0.72)

func _facing_row(angle: float) -> int:
	return posmod(roundi(angle / (TAU / 8.0)), 8)

func _player_direction() -> int:
	return _facing_row(run.swing.angle) if _show_attack_pose() else player_facing_row

func _show_attack_pose() -> bool:
	return run.swing.active and run.swing_progress() < KatanaRig.RETURN_TO_HELD

func _swordsman_frame() -> int:
	if _show_attack_pose():
		var progress := run.swing_progress()
		if progress < KatanaRig.STRIKE_FRAME_START:
			return 5
		return 6 if progress < KatanaRig.STRIKE_FRAME_END else 7
	return 1 + floori(walk_distance / (WALK_FRAMES_PER_POSE * WALK_DISTANCE_PER_FRAME)) if walking else 0

func _walk_frame() -> int:
	return floori(walk_distance / WALK_DISTANCE_PER_FRAME)

func _draw_swordsman(pos: Vector2, direction: int, frame: int, tint: Color) -> void:
	var cell_size := Vector2.ONE * SWORDSMAN_CELL
	var destination := Rect2(pos.round() - SWORDSMAN_ANCHOR, cell_size)
	# The walking sheet moves the planted sandal back one source pixel per two world pixels.
	var is_walk_pose := frame >= 1 and frame <= 4
	var texture := SWORDSMAN_WALK if is_walk_pose else SWORDSMAN
	var column := _walk_frame() if is_walk_pose else frame
	var source := Rect2(Vector2(column, direction) * cell_size, cell_size)
	draw_texture_rect_region(texture, destination, source, tint)

func _draw_enemy(enemy: Run.Enemy) -> void:
	var r := enemy.radius
	var pos := enemy.pos
	var color: Color = ENEMY_COLORS[enemy.type]
	if enemy.hp <= 0.0 and not combat_feedback.holds_impact_target(enemy):
		draw_arc(pos, r * (1.5 - enemy.death), 0, TAU, 14, Color(color, enemy.death), 3, true)
		return
	if enemy.hp > 0.0 and enemy.phase == 1:
		draw_line(pos, pos + Vector2.from_angle(enemy.charge_angle) * (130 if r > 20 else 78),
			Color("#d96970"), 2, true)
	elif enemy.hp > 0.0 and enemy.telegraph > 0.0:
		draw_arc(pos, r + 7, 0, TAU, 22, Color("#fac086"), 2, true)
	draw_ellipse_shadow(pos, r)
	var points := PackedVector2Array()
	var sides: int = [5, 4, 6, 8, 5, 6, 4, 5][enemy.type]
	for i in sides:
		var angle := -PI * 0.5 + TAU * i / sides
		points.append(pos + Vector2.from_angle(angle) * r)
	draw_colored_polygon(points, color.darkened(0.52))
	points.append(points[0])
	draw_polyline(points, color, 2, true)
	var toward := pos.direction_to(run.player.pos)
	draw_line(pos + toward * r * 0.44 - toward.orthogonal() * r * 0.28,
		pos + toward * r * 0.44 + toward.orthogonal() * r * 0.28, Color("#f9e2c5"), 2, true)
	if enemy.hp > 0.0 and enemy.hp < enemy.max_hp and enemy.type != Run.EnemyType.BOSS:
		var bar := Rect2(pos + Vector2(-r, -r - 8), Vector2(r * 2, 3))
		draw_rect(bar, Color("#100e17"))
		bar.size.x *= enemy.hp / enemy.max_hp
		draw_rect(bar, color)

func draw_ellipse_shadow(pos: Vector2, radius: float) -> void:
	draw_set_transform(pos + Vector2(0, radius * 0.45), 0.0, Vector2(1.0, 0.46))
	draw_circle(Vector2.ZERO, radius, Color(0.03, 0.02, 0.05, 0.7))
	draw_set_transform(Vector2.ZERO)

func _draw_pickup(pickup: Dictionary) -> void:
	var pos: Vector2 = pickup.pos
	var item: int = pickup.item
	var bob := sin(run.time * 4.0) * 3.0
	if item == Run.Pickup.GATE:
		draw_circle(pos, 23 + bob, Color("#232939"))
		draw_arc(pos, 23 + bob, 0, TAU, 30, Color("#8ae4e7"), 3, true)
	else:
		draw_ellipse_shadow(pos, 20)
		_draw_item_icon(item, pos + Vector2(0, bob), 42.0)
	if pos.distance_to(run.player.pos) > 92:
		return
	var label: String
	match item:
		Run.Pickup.GATE: label = "下一层"
		Run.Pickup.CHEST: label = "宝箱"
		Run.Pickup.REST: label = "休整"
		_: label = "%s  ·  %d 金币  ·  J 购买" % [Run.ITEMS[item].name, pickup.price]
	_caption(label, pos + Vector2(0, 37), Color("#f2dfbf"), 15)

func _draw_item_icon(item: int, pos: Vector2, size: float) -> void:
	if ITEM_ART.has(item):
		var source := Rect2(Vector2(ITEM_ART[item]) * 64.0, Vector2.ONE * 64.0)
		draw_texture_rect_region(ATLAS, Rect2(pos - Vector2.ONE * size * 0.5, Vector2.ONE * size), source)
	else:
		var colors := [Color("#de7a81"), Color("#d1a477"), Color.SKY_BLUE, Color("#de7a81"),
			Color.VIOLET, Color("#99c898"), Color("#a6cee2")]
		draw_circle(pos, size * 0.31, Color("#282333"), true, -1, true)
		draw_arc(pos, size * 0.31, 0, TAU, 24, colors[item], 2, true)
		_caption(Run.ITEMS[item].name.substr(0, 1), pos + Vector2(0, size * 0.14), colors[item], roundi(size * 0.38))

func _caption(label: String, pos: Vector2, color: Color, size: int) -> void:
	var origin := pos - Vector2(font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x * 0.5, 0)
	draw_string_outline(font, origin, label, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 5, Color("#11101a"))
	draw_string(font, origin, label, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)

func _add_message(position: Vector2, message: String, color: Color) -> void:
	messages.append({"pos": position, "text": message, "color": color, "age": 0.0})
