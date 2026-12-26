extends SceneTree
## 蛛巢大房间：种子可复现、面积达标、每扇门都通、怪物和玩家不会刷进岩壁、存档能还原、旧存档照旧。
## Godot --headless --path Godot --script res://tests/cavern_layout_test.gd

const Run = preload("res://run.gd")
const Dungeon = preload("res://dungeon.gd")
const Data = preload("res://data_registry.gd")
const Battlefield = preload("res://battlefield.gd")
const OLD_FLOOR := 190.0

var failures := 0


func _initialize() -> void:
	call_deferred("_test")


func _check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		if failures < 25:
			push_error(what)


## 半径 radius 的圆从房间中心能走到哪些格
func _reach(d: Dungeon, radius: float) -> Dictionary:
	var start := d.cell_at(d.center())
	var seen := {start: true}
	var queue: Array[Vector2i] = [start]
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_back()
		for step: Vector2i in Dungeon.DIRECTIONS:
			var next := cell + step
			if seen.has(next) or d.tile_at(next) == Dungeon.Tile.WALL:
				continue
			if d.blocks_circle(Dungeon.ORIGIN + (Vector2(next) + Vector2(0.5, 0.5)) * Dungeon.TILE_SIZE, radius):
				continue
			seen[next] = true
			queue.append(next)
	return seen


func _test() -> void:
	preload("res://tests/test_saves.gd").isolate("cavern_layout")
	_check(Data.validate().is_empty(), "Data must validate: %s" % [Data.validate()])
	var rooms := 0
	var shapes := {}
	var fills := {}                              ## 外形 → 地面占外框的几成 [最少, 最多]
	var ratio := {"fight": [9.0, 0.0], "boss": [9.0, 0.0], "small": [9.0, 0.0]}
	for seed_value in range(1, 61):
		var run := Run.new()
		run.meta.persist = false
		run.start(seed_value)
		var d := run.dungeon
		var here := {}
		for i in d.rooms.size():
			d.door_open = true
			run._enter_room(i, d.center(i))
			d.door_open = true
			rooms += 1
			var tag := "seed %d room %d" % [seed_value, i]
			var layout := d.layout
			_check(layout != null, tag + " must be a cavern room")
			shapes[layout.shape] = int(shapes.get(layout.shape, 0)) + 1
			_check(not here.has(layout.shape), tag + " repeats shape %s on the same floor" % layout.shape)
			here[layout.shape] = true
			var fill := layout.floor_cells / float(layout.size.x * layout.size.y)
			var span: Array = fills.get(layout.shape, [1.0, 0.0])
			fills[layout.shape] = [minf(span[0], fill), maxf(span[1], fill)]
			if layout.shape == "ring":
				_check(not layout.open(layout.size / 2), tag + " ring must have rock in the middle")
			for direction: Vector2i in Dungeon.DIRECTIONS:
				if d.neighbor_in(direction) >= 0:
					_check(layout.open(d._door_cells(direction)[0]), tag + " door must join the floor")
			var role := d._room_role(d.rooms[i])
			var k := layout.floor_cells / OLD_FLOOR
			ratio[role] = [minf(ratio[role][0], k), maxf(ratio[role][1], k)]
			_check(k >= (3.0 if role == "boss" else 2.0) - 0.05 and k <= (4.0 if role == "boss" else 3.0) + 0.05, tag + " floor is %.2f x of the old room" % k)
			_check(not d.blocks_circle(d.center(), 40.0), tag + " center must be free")
			_check(not d.blocks_circle(d.start_position(), 12.0) and not run._egg_blocks(d.start_position()), tag + " start must be free")
			var walk := _reach(d, Run.PLAYER_RADIUS)
			for direction: Vector2i in Dungeon.DIRECTIONS:
				var next := d.neighbor_in(direction)
				if next < 0:
					continue
				var inside: Vector2i = d._door_cells(direction)[0] - direction
				_check(walk.has(inside), tag + " door %s must be reachable" % direction)
				var spawn := Dungeon.ORIGIN + (Vector2(inside) + Vector2(0.5, 0.5)) * Dungeon.TILE_SIZE
				_check(not run._egg_blocks(spawn), tag + " door must not be blocked by eggs")
				# 过门：到达点在对面房间的门内侧
				var arrival := d.arrival_position(-direction, d.door_bounds(direction).get_center(), Run.PLAYER_RADIUS)
				d.enter(next)
				_check(not d.blocks_circle(arrival, Run.PLAYER_RADIUS) and d.door_destination(arrival) == -1, tag + " arrival must be clear")
				d.enter(i)
			for enemy in run.enemies:
				_check(not d.blocks_circle(enemy.pos, enemy.radius), tag + " enemy in rock")
				_check(walk.has(d.cell_at(enemy.pos)) or enemy.type == Run.EnemyType.BOSS, tag + " enemy unreachable")
				if enemy.type == Run.EnemyType.BOSS:
					var big := _reach(d, enemy.radius)
					_check(big.size() > layout.floor_cells * 0.35, tag + " boss is boxed in: %d of %d" % [big.size(), layout.floor_cells])
			_check(d.rooms[i].obstacles.size() + d.rooms[i].eggs.size() + layout.decor.size() + run.enemies.size() >= layout.floor_cells / 14, tag + " looks empty")
	print("shapes ", shapes)
	print("fill ", fills)
	for shape: String in ["cross", "ring", "twin", "gallery"]:
		_check(fills[shape][1] < 0.60, "%s must be carved deep enough to read: %s" % [shape, fills[shape]])
	_check(shapes.size() == 8, "All shapes should appear, got %s" % [shapes.keys()])
	_test_repeat()
	_test_wake_and_chase()
	_test_saves()
	_test_projection()
	if failures == 0:
		print("PASS cavern_layout_test: %d rooms, floor vs old room %s" % [rooms, ratio])
	else:
		print("FAIL cavern_layout_test: %d failures" % failures)
	quit(1 if failures > 0 else 0)


func _snapshot(seed_value: int) -> Array:
	var run := Run.new()
	run.meta.persist = false
	run.start(seed_value)
	var out := []
	for i in run.dungeon.rooms.size():
		run.dungeon.enter(i)
		out.append([run.dungeon.size, run.dungeon.tiles.duplicate(), run.dungeon.layout.decor.duplicate(true)])
	return out


func _test_repeat() -> void:
	_check(_snapshot(42) == _snapshot(42), "Same seed must give the same rooms")
	_check(_snapshot(42) != _snapshot(43), "Different seeds must differ")


func _test_wake_and_chase() -> void:
	var stuck := 0
	var chased := 0
	for seed_value in range(1, 25):
		var run := Run.new()
		run.meta.persist = false
		run.start(seed_value)
		var far := run.enemies.filter(func(e: Run.Enemy) -> bool: return e.pos.distance_to(run.player.pos) > 345.0)
		var before := far.map(func(e: Run.Enemy) -> Vector2: return e.pos)
		run.update_enemies(Run.DT)
		for i in far.size():
			if far[i].asleep:
				_check(far[i].pos == before[i], "Sleeping enemies must stay put")
		var last := run.enemies[0]
		run.damage_enemy(last, 0.5, Vector2.ZERO, false)
		_check(not last.asleep, "Hitting an enemy must wake it")
		for enemy in run.enemies:
			enemy.asleep = false
		run.player.max_hp = 1e6
		run.player.hp = 1e6
		for i in 1500:
			run.time += Run.DT
			run.update_enemies(Run.DT)
		for enemy in run.enemies:
			if enemy.ai in ["chaser", "wisp", "spider"]:
				chased += 1
				var stance: float = Data.enemy(enemy.type).get("spider", {}).get("far", 0.0)
				if enemy.pos.distance_to(run.player.pos) > maxf(110.0, stance + 60.0):   # 蜘蛛在自己的站位附近就算追到了
					stuck += 1
	_check(chased > 40 and stuck <= chased / 20, "Chasers must find their way around rock: %d of %d stuck" % [stuck, chased])


func _test_saves() -> void:
	var run := Run.new()
	run.meta.persist = false
	run.start(77)
	run.dungeon.door_open = true
	run._enter_room(run.dungeon.rooms[0].links[0], run.dungeon.center(run.dungeon.rooms[0].links[0]))
	var saved: Dictionary = JSON.parse_string(JSON.stringify(run.dungeon.to_save_dict()))
	var back := Dungeon.new()
	_check(back.from_save_dict(saved), "Cavern save must load")
	_check(back.size == run.dungeon.size and back.tiles == run.dungeon.tiles and back.layout.decor == run.dungeon.layout.decor, "Cavern save must restore the same room")
	# 旧格局的存档：地形按新规则重算，人和怪不能陷在岩壁里
	run.save_crash_snapshot()
	var crash: Dictionary = JSON.parse_string(JSON.stringify(run.meta.crash_run))
	crash.dungeon.erase("cavern_version")
	var rock := Vector2(run.dungeon.ORIGIN) + Vector2(0.5, 0.5) * Dungeon.TILE_SIZE
	var moved := Run.new()
	moved.meta.persist = false
	moved.meta.crash_run = crash
	for raw: Dictionary in crash.enemies:
		raw.asleep = true
	_check(moved.restore_from_crash_save(), "Old layout save must load")
	moved.player.pos = rock
	crash.player = moved.player.to_save_dict()
	var again := Run.new()
	again.meta.persist = false
	again.meta.crash_run = crash
	_check(again.restore_from_crash_save() and again.dungeon.relaid and not again.dungeon.blocks_circle(again.player.pos, 4.0), "Player must be moved out of rock")
	_check(again.dungeon.tiles == run.dungeon.tiles, "Old layout save must be rebuilt")
	for enemy in again.enemies:
		_check(not again.dungeon.blocks_circle(enemy.pos, 4.0), "Enemies must be moved out of rock")
	# 旧存档：房间没有 size，仍是 21×12
	for room: Dictionary in saved.rooms:
		room.erase("size")
		room.eggs = []                             # 小房间的旧存档里不会有大房间坐标的卵
	saved.tiles = ""
	var old := Dungeon.new()
	_check(old.from_save_dict(saved) and old.size == Dungeon.SIZE and old.layout == null and not old.blocks_circle(Dungeon.START, 12.0), "Old saves must keep the single-screen room")


## 鼠标瞄准的坐标换算与画面透视互逆
func _test_projection() -> void:
	var field := Battlefield.new()
	field.cavern = Battlefield.Cavern.new()
	field.position = Vector2(-210, 95)
	for p: Vector2 in [Vector2(480, 300), Vector2(20, 40), Vector2(930, 580), Vector2(700, 90)]:
		_check(field.to_screen(field.to_map(p)).distance_to(p) < 0.05, "Aim mapping must invert the view at %s" % p)
	field.cavern.free()
	field.cavern = null
	field.free()
