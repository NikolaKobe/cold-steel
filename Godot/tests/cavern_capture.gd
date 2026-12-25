extends SceneTree
## 蛛巢大房间截图自检：按种子开局，逐间进房截图，并量帧时间。
## Godot --path Godot --resolution 1600x1000 --script res://tests/cavern_capture.gd -- <输出目录> [--seed=7] [--rooms=0,1] [--spots]

const Main = preload("res://Main.tscn")
const Run = preload("res://run.gd")
const Dungeon = preload("res://dungeon.gd")

var game: Node


func _initialize() -> void:
	call_deferred("_go")


func _wait(frames: int) -> void:
	for i in frames:
		await process_frame


func _shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)


func _go() -> void:
	preload("res://tests/test_saves.gd").isolate("cavern_capture")
	var out := "user://"
	var seed_value := 7
	var only := []
	var spots := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seed="):
			seed_value = int(arg.trim_prefix("--seed="))
		elif arg.begins_with("--rooms="):
			only = Array(arg.trim_prefix("--rooms=").split(",")).map(func(s: String) -> int: return int(s))
		elif arg == "--spots":
			spots = true
		elif not arg.begins_with("--"):
			out = arg
	game = Main.instantiate()
	root.add_child(game)
	await _wait(3)
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	game.set_physics_process(false)
	var run: Run = game.run
	run.meta.persist = false
	run.start(seed_value)
	run.ui_confirm_latch = false
	for i in run.dungeon.rooms.size():
		if not only.is_empty() and not i in only:
			continue
		run.dungeon.rooms[i].spawned = false
		run.dungeon.rooms[i].pickups.clear()
		var t0 := Time.get_ticks_usec()
		run._enter_room(i, run.dungeon.center(i) + Vector2(0, 70))
		var logic := Time.get_ticks_usec() - t0
		if run.mode == Run.Mode.EVENT:
			run.mode = Run.Mode.PLAY
		game.battlefield.update_walk_animation(-1)
		t0 = Time.get_ticks_usec()
		game.battlefield.refresh(0.016)
		var build := Time.get_ticks_usec() - t0
		await _wait(40)
		t0 = Time.get_ticks_usec()
		await _wait(60)
		var frame := (Time.get_ticks_usec() - t0) / 60000.0
		var layout := run.dungeon.layout
		print("room %d kind=%d %s size=%s floor=%d enemies=%d solids=%d eggs=%d decor=%d logic=%.1fms build=%.1fms frame=%.1fms gpu=%.1fms" % [i, run.dungeon.rooms[i].kind,
			layout.shape, layout.size, layout.floor_cells, run.enemies.size(), layout.obstacles.size(), run.dungeon.rooms[i].eggs.size(), layout.decor.size(),
			logic / 1000.0, build / 1000.0, frame, RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid())])
		await _shot("%s/s%d_r%d.png" % [out, seed_value, i])
		if spots:                                 # 四角和各扇门口
			var at := 0
			for direction: Vector2i in Dungeon.DIRECTIONS:
				if run.dungeon.neighbor_in(direction) < 0:
					continue
				run.player.pos = run.dungeon.door_bounds(direction).get_center() - Vector2(direction) * 60.0
				await _wait(70)
				await _shot("%s/s%d_r%d_d%d.png" % [out, seed_value, i, at])
				at += 1
	quit()
