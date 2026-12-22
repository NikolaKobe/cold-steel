extends SceneTree
## 2D 植物测试场景的截图与耗时测量（需要窗口渲染，不能 --headless）：
##   Godot_v4.8-stable_win64_console.exe --path Godot --resolution 1920x1080 --script res://tests/flora2d_capture.gd -- <输出目录> [--preset=day|dusk|night] [--gif] [--bench] [--compare3d=<glb>]
## --gif：另存 32 张连续帧（每秒 12 张）；--bench：测 2D 层隐藏 / 显示 / 再加 40 棵树时每帧的 GPU、CPU 渲染耗时；
## --compare3d：再测同样 40 棵 3D 建模的树。

const Scene := preload("res://tests/flora2d/flora2d_test.tscn")
var hub: Node3D


func _initialize() -> void:
	_run.call_deferred()


func _shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)


func _measure(tag: String) -> void:
	for i in 40:
		await process_frame
	var g: Array[float] = []
	var c: Array[float] = []
	for i in 240:
		await process_frame
		g.append(RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()))
		c.append(RenderingServer.viewport_get_measured_render_time_cpu(root.get_viewport_rid()))
	g.sort()
	c.sort()
	print("BENCH %s gpu_ms=%.2f cpu_ms=%.2f draws=%d tris=%d" % [tag, g[120], c[120],
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])


func _spots() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for i in 40:
		out.append(Vector3(-9.0 + (i % 10) * 2.0, 0, -3.0 + (i / 10) * 2.2))
	return out


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0]
	DirAccess.make_dir_recursive_absolute(out)
	hub = Scene.instantiate()
	root.add_child(hub)
	for i in 40:
		await process_frame
	hub._hud.visible = false
	await _shot("%s/%s.png" % [out, hub.preset])
	if "--gif" in args:
		Engine.max_fps = 60
		var t0 := Time.get_ticks_msec()
		var n := 0
		while n < 32:
			await RenderingServer.frame_post_draw
			if Time.get_ticks_msec() - t0 >= n * 1000.0 / 12.0:
				root.get_texture().get_image().save_png("%s/f_%02d.png" % [out, n])
				n += 1
	if "--close" in args:
		hub.set_physics_process(false)
		hub.follow_camera = false
		for s: Array in [["fountain", 0.0, 0.9, 13.0], ["tree", -3.9, -2.6, 17.0], ["willow", 8.6, 0.2, 17.0], ["flowers", -1.0, -3.4, 9.0]]:
			hub._cam = Vector3(s[1], s[2], s[3])
			hub._apply_camera()
			for i in 12:
				await process_frame
			await _shot("%s/%s_%s.png" % [out, s[0], hub.preset])
	if "--bench" in args:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
		hub.flora.visible = false
		await _measure("none")
		hub.flora.visible = true
		await _measure("sample")
		var before: int = hub.flora.get_child_count()
		for p in _spots():
			hub.broadleaf(p)
		hub._commit_cards()
		await _measure("plus40_2d")
		for i in range(hub.flora.get_child_count() - 1, before - 1, -1):
			hub.flora.get_child(i).free()
		for a in args:
			if a.begins_with("--compare3d="):
				var doc := GLTFDocument.new()
				var st := GLTFState.new()
				doc.append_from_file(a.trim_prefix("--compare3d="), st)
				var src := doc.generate_scene(st)
				for p in _spots():
					var d: Node3D = src.duplicate()
					d.position = p
					hub.add_child(d)
				src.free()
				await _measure("plus40_3d")
	print("PASS flora2d_capture preset=%s cards=%d" % [hub.preset, hub.card_count])
	quit(0)
