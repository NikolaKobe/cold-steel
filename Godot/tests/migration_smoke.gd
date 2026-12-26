extends SceneTree

const Main = preload("res://Main.tscn")
const Run = preload("res://run.gd")
const Dungeon = preload("res://dungeon.gd")
const Data = preload("res://data_registry.gd")

var failures := 0

func _initialize() -> void:
	call_deferred("_test")

func _check(condition: bool, description: String) -> void:
	if not condition:
		failures += 1
		push_error(description)

func _press(action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	for i in 3:
		await physics_frame
	var release := InputEventAction.new()
	release.action = action
	release.pressed = false
	Input.parse_input_event(release)
	Input.flush_buffered_events()
	for i in 2:
		await physics_frame

func _test() -> void:
	preload("res://tests/test_saves.gd").isolate("migration_smoke")
	var scene := Main.instantiate()
	root.add_child(scene)
	await process_frame
	_check(not ClassDB.class_exists(&"CorridorCore"), "Native extension loaded")
	_check(Engine.max_fps == 60 and Engine.physics_ticks_per_second == 60
		and is_equal_approx(Run.DT, 1.0 / float(Engine.physics_ticks_per_second)),
		"Render cap and physics step must both use 60 Hz")
	_check(scene.run.mode == Run.Mode.TITLE, "Main scene should open on the title")
	while scene.boot_guard > 0.0:
		await physics_frame
	scene.run.meta.persist = false
	await _press(&"confirm")
	_check(scene.pc_slot_mode == "new", "Start input on PC should open the new-game slot picker")
	await _press(&"confirm")
	if scene.pc_slot_mode == "new":
		await _press(&"confirm") # overwrite confirmation if all slots already exist
	_check(scene.run.mode == Run.Mode.META and scene.city != null and not scene.pc_hub.visible,
		"Confirming a slot on PC should enter the hub city first")
	var gate: Dictionary = scene.city._point("gate")
	scene.city.place_player(gate.pos.x, gate.pos.y)
	await physics_frame
	await _press(&"hub_interact")
	_check(scene.pc_hub.visible and scene.pc_hub.tab_index == 3, "Interacting with the gate should open the region tab")
	scene.pc_hub.list_index = 3 # 熔铁铸庭
	await _press(&"confirm")
	_check(scene.run.mode == Run.Mode.PLAY and scene.run.dungeon.theme == 3, "Selecting a region in Map tab should enter that region")
	var initial: Vector2 = scene.run.player.pos
	await _press(&"move_right")
	_check(scene.run.player.pos.x > initial.x, "Movement input failed")
	await _press(&"pause")
	_check(scene.run.mode == Run.Mode.PAUSE, "Pause input failed")
	await _press(&"pause")
	_check(scene.run.mode == Run.Mode.PLAY, "Resume input failed")
	for direction in 8:
		_check(scene.battlefield._facing_row(wrapf(direction * TAU / 8.0, -PI, PI)) == direction,
			"Swordsman facing does not match the aim octant")
	_test_walk_animation(scene, false)
	_test_walk_animation(scene, true)
	scene.run.player.aim = PI
	scene.run.start_swing(0)
	_check(scene.battlefield._player_direction() == 4, "Attack pose must face the aim")
	_check(scene.battlefield._swordsman_frame() == 5, "Swordsman windup frame missing")
	scene.run.swing.elapsed = Data.move(0).duration * 0.3
	_check(scene.battlefield._swordsman_frame() == 6, "Swordsman strike frame missing")
	scene.run.swing.elapsed = Data.move(0).duration * 0.7
	_check(scene.battlefield._swordsman_frame() == 7, "Swordsman recovery frame missing")
	if "--capture" in OS.get_cmdline_user_args():
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		if image != null:
			_check(image.save_png("res://.godot/migration-preview.png") == OK, "Could not save preview")
	_test_swing_handoff(scene)
	_test_hit_feedback(scene)
	scene.free()
	_test_combat()
	var doors := _test_doors()
	_test_progression()
	if failures == 0:
		print("PASS startup, eight directions, walk and swing handoff, combat, hit feedback, rewards, floor progression, %d door checks" % doors)
	quit(0 if failures == 0 else 1)

func _test_walk_animation(scene: Node2D, diagonal: bool) -> void:
	var original_speed: float = scene.run.player.speed
	scene.run.player.speed = original_speed * (0.6 if diagonal else 1.0)
	scene.run.dungeon.tiles.fill(Dungeon.Tile.FLOOR)   # 只测招式：铺平场地，不受房间格局影响
	scene.run.player.pos = Dungeon.CENTER
	scene.run.swing.active = false
	scene.run.enemies.clear()
	scene.battlefield.walk_distance = 0.0
	var walk_frames := {}
	var stride_frames := {}
	Input.action_press(&"move_right")
	if diagonal:
		Input.action_press(&"move_down")
	for i in (66 if diagonal else 40):
		scene._physics_process(Run.DT)
		scene.run.player.aim = PI
		scene.battlefield.refresh(Run.DT * 0.5)
		_check(scene.battlefield.side_run_active == (not diagonal),
			"Only sideways running should show the skeletal sprite")
		var frame: int = scene.battlefield._swordsman_frame()
		walk_frames[frame] = true
		var stride_frame: int = scene.battlefield._walk_frame()
		stride_frames[stride_frame] = true
		var distance: float = Dungeon.CENTER.distance_to(scene.run.player.pos)
		var distance_at_frame_center := stride_frame * 2.0 + 1.0
		_check(absf(wrapf(distance - distance_at_frame_center, -20.0, 20.0)) <= 1.01,
			"Walk frame must match the distance travelled")
		scene.battlefield.refresh(Run.DT * 0.5)
		_check(scene.battlefield._walk_frame() == stride_frame,
			"An extra render frame changed the walk pose between physics ticks")
	Input.action_release(&"move_right")
	Input.action_release(&"move_down")
	scene.run.player.speed = original_speed
	var facing := 1 if diagonal else 0
	_check(scene.battlefield._player_direction() == facing, "Walk pose must face displacement")
	_check(not walk_frames.has(0) and walk_frames.size() == 4,
		"Continuous movement must use all four walk poses without showing idle")
	_check(stride_frames.size() == 20, "Walk cycle must sample all twenty stride frames")
	scene._physics_process(Run.DT)
	scene.battlefield.refresh(Run.DT)
	_check(not scene.battlefield.side_run_active, "Stopping must hide the skeletal sprite")
	_check(scene.battlefield._swordsman_frame() == 0, "Stopping must restore the idle pose")
	_check(scene.battlefield._player_direction() == facing, "Idle pose must retain the last facing")

func _test_swing_handoff(scene: Node2D) -> void:
	var run: Run = scene.run
	var view = scene.battlefield
	for scenario in 4:
		var previous_revision := run.room_revision
		run.start(1337)
		view.update_walk_animation(previous_revision)
		run.enemies.clear()
		run.dungeon.tiles.fill(Dungeon.Tile.FLOOR)   # 只测招式：铺平场地，不受房间格局影响
		run.player.pos = Dungeon.CENTER
		var aim := Dungeon.CENTER + (Vector2(240, 0) if scenario == 0 else Vector2(160, -160))
		var movement := Vector2.RIGHT if scenario == 3 else Vector2.UP
		if scenario == 0:
			movement = Vector2.LEFT
		var revision := run.room_revision
		run.tick(Run.DT, movement, aim, false, false, false, false, false, 0)
		view.update_walk_animation(revision)
		if scenario == 0:
			movement = Vector2.ZERO
		if scenario == 2:
			run.player.level = 3
			run.player.next_move = 1
			run.player.last_attack = run.time
		run.tick(Run.DT, movement, aim, true, false, false, false, false, 0)
		view.update_walk_animation(revision)
		var attack_facing := 0 if scenario == 0 else 7
		_check(run.swing.active and view._player_direction() == attack_facing,
			"Scenario %d: windup must face the attack target" % scenario)
		if scenario == 0:
			aim = Dungeon.CENTER + Vector2(-240, 0)
		var resumed := false
		for i in ceili(Data.move(run.swing.move).duration / Run.DT) + 3:
			if scenario == 2 and i == 5:
				movement = Vector2.ZERO
			run.tick(Run.DT, movement, aim, false, false, false, false, false, 0)
			view.update_walk_animation(revision)
			view.refresh(Run.DT)
			if run.swing.active:
				# 出招期间移动键不生效：按着移动键也不能挪位，仍然摆挥砍姿势
				_check(movement == Vector2.ZERO or run.movement_delta.length() < 0.001,
					"Scenario %d: movement input must be ignored until the attack finishes" % scenario)
				continue
			if movement != Vector2.ZERO and run.movement_delta.length() < 0.01:
				# 招式收完的这一帧移动还没恢复，下一帧才交接给走姿
				continue
			resumed = true
			var expected_facing := [0, 6, 7, 0][scenario] as int
			_check(view._player_direction() == expected_facing,
				"Scenario %d: recovery facing was %d, expected %d" % [scenario, view._player_direction(), expected_facing])
			_check((view._swordsman_frame() == 0) == (movement == Vector2.ZERO),
				"Swing recovery must resume walking only while the player moves")
			_check(view.side_run_active == (scenario == 3 and movement != Vector2.ZERO),
				"Swing recovery must resume the sideways rig")
		_check(resumed and not run.swing.active, "The locomotion pose must settle after the attack ends")
		if movement == Vector2.ZERO:
			run.tick(Run.DT, Vector2.LEFT, aim, false, false, false, false, false, 0)
			view.update_walk_animation(revision)
			_check(view._player_direction() == 4, "New movement input must replace stored attack facing")

func _test_hit_feedback(scene: Node2D) -> void:
	var run: Run = scene.run
	var feedback = scene.combat_feedback
	run.start(1337)
	run.enemies.clear()
	run.dungeon.tiles.fill(Dungeon.Tile.FLOOR)   # 只测招式：铺平场地，不受房间格局影响
	run.player.pos = Dungeon.CENTER
	run.player.crit = 0.0
	feedback.clear()
	var aim := Dungeon.CENTER.direction_to(scene.get_local_mouse_position())
	var enemy := run.spawn_enemy(Run.EnemyType.WISP, run.player.pos + aim * 42.0)
	enemy.hit_material = "flesh"                        # 这里要验血肉的顿帧和流血
	enemy.speed = 0.0
	enemy.hp = 100.0
	run.damage_enemy(enemy, 0.0, Vector2.RIGHT, false)
	_check(not feedback._impacts.has(enemy), "Zero damage must not trigger feedback")
	Input.action_press(&"confirm")
	scene._physics_process(Run.DT)
	Input.action_release(&"confirm")
	_check(not feedback._impacts.has(enemy), "Swing windup must not trigger feedback")
	for i in 20:
		scene._physics_process(Run.DT)
		if enemy.hp < 100.0:
			break
	var impact = feedback._impacts.get(enemy)
	_check(enemy.hp == 84.0 and impact != null and not impact.armored,
		"A flesh hit must register a blood and spark impact")
	_check(scene.battlefield._swordsman_frame() == 6, "First hit must show the cutting pose")
	_check(feedback._flesh_player.playing, "Unarmored hit must play the flesh stream")
	scene._process(0.0)
	var initial_shake: Vector2 = scene.battlefield.position
	_check(initial_shake.length() > 0.0 and scene.hud.position == Vector2.ZERO,
		"Shake must move the battlefield but leave the HUD stable")
	var time := run.time
	var swing_progress := run.swing_progress()
	var enemy_position := enemy.pos
	var previous_shake := initial_shake
	var frozen_steps := floori(0.090 / Run.DT)
	for i in frozen_steps:
		scene._physics_process(Run.DT)
		var offset: Vector2 = feedback.shake_offset()
		_check(offset == offset.round() and offset.dot(initial_shake) >= 0.0
			and offset.length_squared() <= previous_shake.length_squared(),
			"Shake must settle without subpixel motion or a reverse kick")
		previous_shake = offset
	_check(run.time == time and enemy.pos == enemy_position and run.swing_progress() == swing_progress,
		"Hit stop must freeze combat and hold the cutting pose")
	scene._physics_process(Run.DT)
	var first_recovery_dt := Run.DT * (frozen_steps + 1) - 0.090
	_check(is_equal_approx(run.time - time, first_recovery_dt * 0.45
		+ 0.55 * first_recovery_dt * first_recovery_dt / 0.120),
		"Normal impact must hold for 90 ms and then resume at reduced speed")
	_check((enemy.pos - enemy_position).dot(aim) > 0.0, "Hit knockback must move away from the attacker")
	for i in 18:
		scene._physics_process(Run.DT)
	scene._process(0.0)
	_check(not feedback._impacts.has(enemy) and scene.battlefield.position == Vector2.ZERO,
		"Impact and shake must expire")
	var guardian := run.spawn_enemy(Run.EnemyType.GUARDIAN, Dungeon.CENTER + Vector2(0.0, 90.0))
	run.damage_enemy(guardian, 1.0, Vector2.DOWN * 96.0, false)
	var metal_impact = feedback._impacts.get(guardian)
	_check(metal_impact != null and metal_impact.armored, "An armored hit must register a metal spark impact")
	_check(feedback._metal_player.playing, "Armored hit must play the metal stream")
	_check(guardian.knockback.length() < 48.0, "Armored targets must take reduced knockback")
	_check(feedback.advance(0.109) == 0.0 and feedback.holds_impact_target(guardian),
		"Armored hit must still be held at 109 ms")
	_check(is_equal_approx(feedback.advance(0.061), 0.060 * (0.45 + 1.0) / 2.0)
		and is_equal_approx(feedback.advance(Run.DT), Run.DT),
		"Armored hit must hold for 110 ms and recover to full speed over 60 ms")
	var defeated := run.spawn_enemy(Run.EnemyType.CORPSE, Dungeon.CENTER + Vector2.RIGHT * 60.0)
	run.damage_enemy(defeated, defeated.hp, Vector2.RIGHT * 96.0, false)
	_check(defeated.hp <= 0.0 and feedback.holds_impact_target(defeated), "A lethal hit must hold the target pose")
	feedback.advance(0.091)
	_check(not feedback.holds_impact_target(defeated), "The defeat effect must start as soon as the hold ends")

func _test_combat() -> void:
	var run := Run.new()
	run.start(42)
	run.enemies.clear()
	run.dungeon.tiles.fill(Dungeon.Tile.FLOOR)   # 只测招式：铺平场地，不受房间格局影响
	run.player.pos = Dungeon.CENTER
	run.player.aim = 0.0
	run.player.crit = 0.0
	var enemy := run.spawn_enemy(Run.EnemyType.WISP, run.player.pos + Vector2(30, 0))
	enemy.hp = 100.0
	var bullet := run.spawn_bullet(run.player.pos + Vector2(25, 0), 0.0, 0.0, 0.5, Color.WHITE)
	run.start_swing(0)
	for i in 60:
		run.update_swing(Run.DT)
	_check(enemy.hp == 84.0 and run.swing.hits.size() == 1 and bullet.life == 0.0,
		"Moon slash must deal 16 damage once and cut the bullet")

	enemy.pos = run.player.pos + Vector2(60, 0)
	run.start_swing(1)
	for i in 60:
		run.update_swing(Run.DT)
	_check(enemy.hp == 60.0 and run.swing.hits.size() == 1 and run.swing.direction == -1,
		"Sweep timing or damage changed")

	run.enemies.clear()
	enemy = run.spawn_enemy(Run.EnemyType.WISP, run.player.pos + Vector2(200, 0))
	enemy.hp = 200.0
	run.start_swing(2)
	for i in 40:
		run.update_swing(Run.DT)
	_check(run.waves.size() == 1, "Sword wave should fire once")
	for i in 60:
		run.update_waves(Run.DT)
	_check(is_equal_approx(enemy.hp, 200.0 - 32.0 * 1.15), "Sword wave should hit once")

	run.enemies.clear()
	var splitter := run.spawn_enemy(Run.EnemyType.SPLITTER, Vector2(700, 300))
	run.damage_enemy(splitter, 100.0, Vector2.ZERO, false)
	for i in 2:
		run.update_enemies(Run.DT)
	_check(run.enemies.size() == 3 and run.enemies[1].type == Run.EnemyType.MINI,
		"Splitter should summon two enemies exactly once")
	run.player.invulnerable = 0.0
	run.hurt_player(0.5)
	_check(run.player.hp == 2.5, "Half-heart damage changed")

func _test_doors() -> int:
	var checks := 0
	for seed_value in range(1, 33):
		var run := Run.new()
		run.start(seed_value)
		var own := Data.theme_spawns(run.dungeon.theme)
		_check(not run.dungeon.door_open and (run.enemies.size() in [4, 5] or not own.is_empty()), "Opening room rules changed")
		_check(run.enemies.reduce(func(sum: float, enemy: Run.Enemy) -> float: return sum + Data.enemy(enemy.type).spawn_cost, 0.0) <= maxf(5.0, Data.theme_spawn_budget(run.dungeon.theme).y), "Opening room spends too much spawn budget")
		for enemy in run.enemies:
			_check((enemy.type in [Run.EnemyType.WISP, Run.EnemyType.CORPSE] if own.is_empty() else own.any(func(row: Dictionary) -> bool: return row.enemy == enemy.type)) and
				enemy.pos.distance_to(run.player.pos) >= 170.0 and
				not run.dungeon.blocks_circle(enemy.pos, enemy.radius), "Unsafe opening spawn")
			enemy.hp = 0.0
		run.tick(Run.DT, Vector2.ZERO, Vector2.ZERO, false, false, false, false, false, 0)
		_check(run.dungeon.door_open, "Clearing the opening room should unlock it")
		for depth in run.dungeon.floor_count():
			var dungeon := run.dungeon
			dungeon.generate(depth, run.rng)
			for room_index in dungeon.rooms.size():
				dungeon.enter(room_index)
				for direction: Vector2i in Dungeon.DIRECTIONS:
					var neighbor := dungeon.neighbor_in(direction)
					var exit_cells := dungeon._door_cells(direction)
					var entry_cells := dungeon._door_cells(-direction, neighbor)
					for lane in exit_cells.size():
						var cell := exit_cells[lane]
						var approach := Dungeon.ORIGIN + (Vector2(cell - direction) + Vector2.ONE * 0.5) * Dungeon.TILE_SIZE
						dungeon.door_open = false
						_check(dungeon.solid(cell), "Closed door or wall must be solid")
						dungeon.door_open = true
						var pos := dungeon.move_circle(approach, Run.PLAYER_RADIUS, Vector2(direction) * Dungeon.TILE_SIZE)
						_check(dungeon.door_destination(pos) == neighbor, "Door and graph disagree")
						if neighbor >= 0:
							var arrival := dungeon.arrival_position(-direction, pos, Run.PLAYER_RADIUS)
							_check(dungeon.cell_at(arrival) == entry_cells[lane] + direction,
								"Door arrival must preserve the lane one tile into the opposite side")
							dungeon.enter(neighbor)
							_check(not dungeon.blocks_circle(arrival, Run.PLAYER_RADIUS)
								and dungeon.door_destination(arrival) == -1,
								"Corresponding doorway must have a clear spawn without an immediate return")
							dungeon.enter(room_index)
						checks += 1
	return checks

func _step(run: Run, confirm := false, buy := false, restart := false) -> void:
	run.tick(Run.DT, Vector2.ZERO, Vector2.ZERO, false, confirm, buy, false, restart, 0)

func _test_progression() -> void:
	var run := Run.new()
	run.start(1337)
	for enemy in run.enemies:
		enemy.hp = 0.0
	_step(run)
	var destination: int = run.dungeon.rooms[0].links[0]
	var direction: Vector2i = run.dungeon.rooms[destination].cell - run.dungeon.rooms[0].cell
	var door: Vector2i = run.dungeon._door_cells(direction)[0]
	run.player.pos = Dungeon.ORIGIN + (Vector2(door) + Vector2.ONE * 0.5) * Dungeon.TILE_SIZE
	_step(run)
	_check(run.dungeon.index == destination and run.dungeon.rooms[destination].visited,
		"Walking into a cleared doorway should enter and visit the linked room")
	_check(run.dungeon.cell_at(run.player.pos) == run.dungeon._door_cells(-direction)[0] + direction,
		"Room transition must spawn on the inside of the door connected to the previous room")
	if run.mode == Run.Mode.EVENT:
		_step(run, true)
	var bloodstone_floors := 0
	for depth in run.dungeon.floor_count():
		if depth == 0:
			_check(run.dungeon.theme == 1 and run.dungeon.has_boss(), "Floor 1 must be Cobweb with boss")
		else:
			_check(run.dungeon.theme != 1, "Cobweb must only appear on floor 1")
		if run.dungeon.theme == 0:
			bloodstone_floors += 1
		for i in run.dungeon.rooms.size():
			if run.dungeon.rooms[i].kind == Dungeon.Kind.TREASURE:
				run._enter_room(i, run.dungeon.center(i))
				_step(run)
				_check(run.mode == Run.Mode.REWARD and run.offers.size() == 2 and run.offers[0] != run.offers[1],
					"Treasure should offer two different items")
				var inventory_size := run.player.inventory.size()
				_step(run, true)
				_check(run.mode == Run.Mode.PLAY and run.player.inventory.size() == inventory_size + 1,
					"Confirming a reward should apply it once")
				break
		for i in run.dungeon.rooms.size():
			if run.dungeon.rooms[i].kind == Dungeon.Kind.SHOP:
				run._enter_room(i, run.dungeon.center(i))
				run.player.coins = 100
				_check(run.dungeon.rooms[i].pickups.size() == 5, "Shop should stock 3 items + 2 treasures")
				var treasure_slots := 0
				var treasure_ids: Dictionary = {}
				for pk: Dictionary in run.dungeon.rooms[i].pickups:
					if int(pk.item) == Run.Pickup.TREASURE:
						treasure_slots += 1
						treasure_ids[int(pk.treasure)] = true
				_check(treasure_slots == 2 and treasure_ids.size() == 2, "Shop must always include two distinct treasure pickups")
				var price: int = run.dungeon.rooms[i].pickups[1].price
				_step(run, false, true)
				_check(run.player.coins == 100 - price and run.dungeon.rooms[i].pickups.size() == 4,
					"Shop purchase should charge and consume one item")
				run._enter_room(0, Dungeon.START)
				run._enter_room(i, run.dungeon.center(i))
				_check(run.dungeon.rooms[i].pickups.size() == 4, "Reentering should keep remaining shop items")
				break
		if not run.dungeon.has_boss():
			var gate_room := -1
			var gate_pos := Vector2.ZERO
			for i in run.dungeon.rooms.size():
				var r := run.dungeon.rooms[i]
				_check(r.kind != Dungeon.Kind.BOSS, "Bloodstone floors 1-2 must not spawn a BOSS room")
				if r.kind in [Dungeon.Kind.START, Dungeon.Kind.FIGHT] and not r.cleared:
					run._enter_room(i, Dungeon.START)
					while not r.cleared:
						for enemy in run.enemies:
							if enemy.hp > 0.0:
								run.damage_enemy(enemy, 10000.0, Vector2.ZERO, false)
								if run.mode == Run.Mode.BRANCH:
									_step(run, true)
						run.player.hp = run.player.max_hp
						_step(run)
					for pickup in run.dungeon.rooms[i].pickups:
						if int(pickup.item) == Run.Pickup.GATE:
							gate_room = i
							gate_pos = pickup.pos
			_check(gate_room >= 0, "Clearing all combat rooms on floors 1-2 must spawn a gate")
			run._enter_room(gate_room, gate_pos)
			_step(run)
			_check(run.dungeon.depth == depth + 1 and run.dungeon.door_open, "Floor-clear gate failed to advance")
		else:
			for i in run.dungeon.rooms.size():
				if run.dungeon.rooms[i].kind == Dungeon.Kind.BOSS:
					run._enter_room(i, run.dungeon.center(i))
					var boss := run.enemies[0]
					_check(not run.dungeon.blocks_circle(boss.pos, boss.radius), "Boss spawned in a wall")
					for attempt in 720:
						run.update_enemies(Run.DT)
					run.damage_enemy(boss, 10000.0, Vector2.ZERO, false)
					if run.mode == Run.Mode.BRANCH:
						_step(run, true)
					run.player.hp = run.player.max_hp
					run.player.pos = boss.pos
					_step(run)
					if depth < run.dungeon.floor_count() - 1:
						_check(run.dungeon.depth == depth + 1 and run.dungeon.door_open, "Boss gate failed to advance")
					else:
						_check(run.mode == Run.Mode.WIN, "Last boss gate failed to finish the run")
					break
	_check(bloodstone_floors == 3, "Bloodstone must span exactly 3 floors in the random pool")
	_step(run, false, false, true)
	_check(run.mode == Run.Mode.TITLE, "Victory settlement should return to the title")
	_step(run, true)
	_check(run.mode == Run.Mode.PLAY and run.dungeon.depth == 0, "Restart after victory failed")
