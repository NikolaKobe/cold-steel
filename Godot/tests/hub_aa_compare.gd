extends SceneTree
## 摩尔纹排查：同一机位按四种设置各截一张，只用于评估，不改项目设置。
##   a_now        现状：960×600 渲染、无抗锯齿、贴图最近邻 + mipmap
##   b_taa        加 TAA + MSAA 4×
##   c_aniso      贴图改线性 + 各向异性过滤（仍是 960×600）
##   d_hires_all  1920×1200 渲染 + TAA + MSAA 4× + 各向异性
## 用法（需要窗口渲染，不能 --headless）：
##   Godot_v4.8-stable_win64_console.exe --path Godot --script res://tests/hub_aa_compare.gd -- <输出目录> [--preset=day]

const HubCity = preload("res://hub_city.tscn")

var hub: Node3D


func _initialize() -> void:
	call_deferred("_run")


func _shot(path: String) -> void:
	# TAA 要攒几帧历史
	for i in 12:
		await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)


func _set_filter(n: Node, f: int) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		for s in mi.get_surface_override_material_count():
			var m := mi.get_surface_override_material(s)
			if m is BaseMaterial3D:
				(m as BaseMaterial3D).texture_filter = f
	for c in n.get_children():
		_set_filter(c, f)


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "user://hub_aa"
	DirAccess.make_dir_recursive_absolute(out)
	hub = HubCity.instantiate()
	root.add_child(hub)
	hub.follow_camera = false
	hub.set_physics_process(false)
	for i in 4:
		await process_frame
	var spawn: Vector2 = hub.layout.spawn
	var cx: float = hub.set_camera_x(-8.0)
	hub.place_player(cx, spawn.y, 0.05)
	for i in 20:
		await process_frame
	await _shot(out + "/a_now.png")
	root.msaa_3d = Viewport.MSAA_4X
	root.use_taa = true
	await _shot(out + "/b_taa.png")
	root.msaa_3d = Viewport.MSAA_DISABLED
	root.use_taa = false
	_set_filter(hub, BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC)
	await _shot(out + "/c_aniso.png")
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1920, 1200)
	root.msaa_3d = Viewport.MSAA_4X
	root.use_taa = true
	for i in 10:
		await process_frame
	await _shot(out + "/d_hires_all.png")
	print("AA_COMPARE preset=%s size=%s" % [hub.preset, root.get_texture().get_size()])
	quit(0)
