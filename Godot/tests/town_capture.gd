extends SceneTree
## 小镇截图、走通检查与耗时（需要窗口渲染）：
##   Godot_v4.8-stable_win64_console.exe --path Godot --resolution 1920x1080 --script res://tests/town_capture.gd -- <输出目录> [--preset=day|dusk|night] [--walk] [--bench] [--fade] [--at=x,z;x,z]
var t: Node3D


func _initialize() -> void:
	_run.call_deferred()


func _go(goal: Vector2, limit := 1500) -> bool:
	var best := INF
	for i in limit:
		var d := goal - Vector2(t.player.position.x, t.player.position.z)
		best = minf(best, d.length())
		if d.length() < 0.6:
			t.drive = Vector2.ZERO
			return true
		t.drive = d.normalized()
		await physics_frame
	t.drive = Vector2.ZERO
	print("BLOCKED goal=", goal, " at=", t.player.position, " best=", best)
	return false


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	DirAccess.make_dir_recursive_absolute(args[0])
	var t0 := Time.get_ticks_msec()
	t = (load("res://town/town.tscn") as PackedScene).instantiate()
	root.add_child(t)
	print("LOAD ms=", Time.get_ticks_msec() - t0)
	for i in 30:
		await process_frame
	t._hud.visible = false
	var spots: Array = [[t.town.spawn[0], t.town.spawn[1], "plaza"], [-3, -36, "old_town"], [1, -51, "gate"], [-62, -10, "west"], [52, -3, "east"], [5, 26, "south"], [-29, -12, "bridge_w"]]
	for a in args:
		if a.begins_with("--at="):
			spots = []
			for s in a.trim_prefix("--at=").split(";"):
				spots.append([float(s.split(",")[0]), float(s.split(",")[1]), "at_%s" % s.replace(",", "_")])
	if not ("--walk" in args or "--bench" in args or "--fade" in args):
		for s: Array in spots:
			t.place_player(s[0], s[1])
			t.set_camera_x(s[0])
			for i in 90:
				await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("%s/%s_%s.png" % [args[0], s[2], t.preset])
	var ok := true
	if "--walk" in args:
		t.drive_run = true
		Engine.time_scale = 4.0                   # 加速走：物理步数同步加倍，步长不变
		Engine.physics_ticks_per_second = 240
		Engine.max_physics_steps_per_frame = 32
		var wb: Array = t.town.walk
		for r in t.town.routes.size():
			var pts: Array = t.town.routes[r].filter(func(p: Array) -> bool: return p[0] > wb[0] + 1 and p[0] < wb[2] - 1 and p[1] > wb[1] + 5 and p[1] < wb[3] - 1 and Vector2(p[0], p[1]).distance_to(Vector2(0, -4)) > 5.0 and Vector2(p[0], p[1]).distance_to(Vector2(-64, -15)) > 3.0)
			t.place_player(pts[0][0], pts[0][1])
			var done := true
			for p: Array in pts:
				done = await _go(Vector2(p[0], p[1]), 900) and done
				if not done:
					break
			print("ROUTE %d %s end=%s" % [r, "ok" if done else "BLOCKED", t.player.position.snappedf(0.1)])
			ok = ok and done
		Engine.time_scale = 1.0
	if "--fade" in args:                          # 遮挡淡出：挡住就淡到位、影子副本在；离开后全部复原
		for s: Array in spots:
			t.place_player(s[0], s[1])
			t.set_camera_x(s[0])
			for i in 90:
				await process_frame
			var on: Array = t.fader.items.filter(func(it: Dictionary) -> bool: return it.on)
			var settled: bool = on.all(func(it: Dictionary) -> bool: return is_equal_approx(it.a, t.fader.ALPHA))
			var u0 := Time.get_ticks_usec()
			for i in 200:
				t.fader.update(0.0, t.camera, t.player.position)
			print("FADE %s n=%d mesh=%d settled=%s cpu_us=%d" % [s[2], on.size(), on.filter(func(it: Dictionary) -> bool: return it.has("mesh")).size(), settled, (Time.get_ticks_usec() - u0) / 200])
			ok = ok and settled
		var n0: int = t.get_node("Town").get_child_count()
		t.place_player(0, 3)
		t.set_camera_x(0)
		for i in 120:
			await process_frame
		var left: int = t.fader.items.filter(func(it: Dictionary) -> bool: return it.on).size()
		var full: int = t.town.houses.size() + t.town.props.size() + t.life_data.props.size() + 1
		print("FADE restore left=%d town_children=%d->%d expected=%d" % [left, n0, t.get_node("Town").get_child_count(), full])
		ok = ok and left == 0 and t.get_node("Town").get_child_count() == full
	if "--bench" in args:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
		for s: Array in spots:
			t.place_player(s[0], s[1])
			t.set_camera_x(s[0])
			for i in 60:
				await process_frame
			var g: Array[float] = []
			var f0 := Time.get_ticks_usec()
			for i in 200:
				await process_frame
				g.append(RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()))
			var ms := (Time.get_ticks_usec() - f0) / 200000.0
			g.sort()
			print("BENCH %s frame_ms=%.2f gpu_ms=%.2f draws=%d tris=%d" % [s[2], ms, g[100],
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	print("%s town_capture preset=%s cards=%d" % ["PASS" if ok else "FAIL", t.preset, t.card_count])
	quit(0 if ok else 1)
