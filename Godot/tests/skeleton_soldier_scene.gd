extends SceneTree
## 骷髅兵实机渲染检查（需要桌面渲染器）：各动作、八个朝向都要画出来且不出 64×64 格。
## 用法：--script res://tests/skeleton_soldier_scene.gd -- <截图目录>；末尾打印 0/1/8 只时的视口耗时。

const Run = preload("res://run.gd")
const Dungeon = preload("res://dungeon.gd")
const STEP := 1.0 / 60.0
var game: Node
var failed := false
var out := ""
var tiles: Array[Image] = []

func _initialize() -> void:
	call_deferred("_test")

func _check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		push_error(message)

func _squad() -> SkeletonSquad:
	return game.battlefield.skeleton_squad

func _cells(label: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var squad := _squad()
	var atlas: Image = squad._pixel_view.get_texture().get_image()
	for i in squad._slots.size():
		if squad._slots[i].enemy == null:
			continue
		var cell := atlas.get_region(Rect2i(squad._cell(i) * 64, Vector2i(64, 64)))
		var box := cell.get_used_rect()
		_check(box.has_area(), label + " did not render")
		_check(Rect2i(1, 1, 62, 62).encloses(box), "%s leaves its cell: %s" % [label, box])
		tiles.append(cell)

func _spawn(count: int) -> Array:
	var run: Run = game.run
	run.enemies.clear()
	game.battlefield.refresh(0.0)
	var list := []
	for i in count:
		var angle := TAU * i / count
		var enemy: Run.Enemy = run.spawn_enemy(Run.EnemyType.SKELETON, run.player.pos + Vector2.from_angle(angle) * 120.0)
		enemy.facing = -Vector2.from_angle(angle)
		list.append(enemy)
	return list

func _test() -> void:
	preload("res://tests/test_saves.gd").isolate("skeleton_soldier_scene")
	if DisplayServer.get_name() == "headless":
		push_error("Use the desktop renderer")
		quit(1)
		return
	var args := OS.get_cmdline_user_args()
	out = args[0] if not args.is_empty() else ""
	game = preload("res://Main.tscn").instantiate()
	root.add_child(game)
	game.set_physics_process(false)
	game.set_process(false)
	game.run.meta.persist = false
	game.run.start(4567)
	game.run.player.pos = Dungeon.CENTER
	var melee: Dictionary = Run.Data.enemy(Run.EnemyType.SKELETON).melee
	var list := _spawn(8)
	# 每个状态在 8 个朝向上各取几帧
	for state: String in ["idle", "walk", "windup", "strike", "recover", "hit", "death"]:
		for k in 4:
			for enemy: Run.Enemy in list:
				enemy.stride = 1.0 if state == "walk" else 0.0
				enemy.hurt = 0.2 if state == "hit" else 0.0
				enemy.phase = {"windup": 1, "strike": 2, "recover": 3}.get(state, 0)
				if enemy.phase != 0:
					enemy.phase_time = melee[state] * (1.0 - k / 3.0)
				if state == "death":
					enemy.hp = 0.0
			for step in 12:
				game.battlefield.refresh(STEP)
			await _cells("%s %d" % [state, k])
	# 定格节奏：每秒换 POSE_FPS 格；进入攻击和出手时立刻换格，不等下一格
	var one: Run.Enemy = _spawn(1)[0]
	game.battlefield.refresh(STEP)
	var slot: SkeletonSquad.Slot
	for each: SkeletonSquad.Slot in _squad()._slots:
		if each.enemy == one:
			slot = each
	var poses := 0
	var seen := slot.player.current_animation_position
	for step in 60:
		game.battlefield.refresh(STEP)
		poses += int(slot.player.current_animation_position != seen)
		seen = slot.player.current_animation_position
	_check(absf(poses - SkeletonSquad.POSE_FPS) <= 1.0, "pose rate is %d per second" % poses)
	game.battlefield.refresh(STEP)
	one.phase = 1
	one.phase_time = melee.windup
	game.battlefield.refresh(STEP)
	_check(slot.clip == &"chop", "windup waits for the next pose")
	one.phase = 2
	one.phase_time = melee.strike
	game.battlefield.refresh(STEP)
	_check(slot.player.current_animation_position > SkeletonSquad.CHOP_RAISED, "strike pose lags behind the hit")
	# 实战截图：前摇、出手、死亡同框
	list = _spawn(6)
	for i in 6:
		list[i].phase = [0, 1, 2, 3, 0, 0][i]
		list[i].phase_time = [1.0, 0.15, 0.03, 0.3, 1.0, 1.0][i]
		list[i].charge_angle = (game.run.player.pos - list[i].pos).angle()
		list[i].stride = 1.0 if i == 0 else 0.0
		if i == 4: list[i].hp *= 0.5
		if i == 5:
			list[i].hp = 0.0
			list[i].death = 0.8
	for step in 30:
		game.battlefield.refresh(STEP)
	game.pc_title_art.visible = false
	game.hud.queue_redraw()
	for i in 3:
		await RenderingServer.frame_post_draw
	if not out.is_empty():
		root.get_texture().get_image().save_png(out.path_join("scene.png"))
		var sheet := Image.create_empty(64 * 32, 64 * 7, false, Image.FORMAT_RGBA8)
		sheet.fill(Color("#4a4650"))
		for i in tiles.size():
			tiles[i].convert(Image.FORMAT_RGBA8)
			sheet.blend_rect(tiles[i], Rect2i(0, 0, 64, 64), Vector2i(i % 32, i / 32) * 64)
		sheet.save_png(out.path_join("cells.png"))
	# 性能：关闭垂直同步，量整帧与两个视口的耗时
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	for count: int in [0, 1, 8]:
		_spawn(count)
		var squad := _squad()
		for view: SubViewport in [squad._model_view, squad._pixel_view]:
			RenderingServer.viewport_set_measure_render_time(view.get_viewport_rid(), true)
		var gpu := 0.0
		var script := 0
		for i in 60:
			await process_frame
		var start := Time.get_ticks_usec()
		for i in 240:
			var t := Time.get_ticks_usec()
			game.battlefield.refresh(STEP)
			script += Time.get_ticks_usec() - t
			await process_frame
			for view: SubViewport in [squad._model_view, squad._pixel_view]:
				gpu += RenderingServer.viewport_get_measured_render_time_gpu(view.get_viewport_rid())
		print("PERF count=%d frame=%.3fms refresh_cpu=%.3fms squad_gpu=%.3fms" % [count,
			(Time.get_ticks_usec() - start) / 240000.0, script / 240000.0, gpu / 240.0 if count > 0 else 0.0])
	if not failed:
		print("PASS skeleton soldier: 7 states, 8 facings, all inside 64x64 cells")
	quit(1 if failed else 0)
