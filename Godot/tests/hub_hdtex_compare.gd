extends SceneTree
## 环境贴图清晰度评估：同一机位、PC 画质（1920×1200 + MSAA 4× + TAA + 各向异性），
## 依次把主材质换成 20（现状）/ 40 / 80 / 160 纹素/米，各截一张。只在内存里换贴图，不改项目文件。
## 贴图来自 art/hub-city/hdtex/d40|d80|d160/<名>.png 与 <名>_n.png（由 prep_hdtex.py 生成）。
## 用法（需要窗口渲染，不能 --headless）：
##   Godot_v4.8-stable_win64_console.exe --path Godot --script res://tests/hub_hdtex_compare.gd -- <输出目录> <hdtex目录> [--preset=day|dusk|night] [--cam=-8]

const HubCity = preload("res://hub_city.tscn")
const NAMES := ["cobble", "flag", "ashlar", "ashlar_dark", "plaster", "roof", "wood", "planks", "rock", "sand", "grass"]

var hub: Node3D
var mats := {}  # 材质名 → StandardMaterial3D（同名材质 hub 里共用一份）


func _initialize() -> void:
	call_deferred("_run")


func _collect(n: Node) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		for s in mi.get_surface_override_material_count():
			var m := mi.get_surface_override_material(s)
			if m is StandardMaterial3D and m.resource_name in NAMES:
				mats[m.resource_name] = m
	for c in n.get_children():
		_collect(c)


func _tex(path: String) -> Texture2D:
	var img := Image.load_from_file(path)
	if img == null:
		push_error("缺贴图 " + path)
		return null
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _swap(dir: String) -> void:
	for name in mats:
		var m: StandardMaterial3D = mats[name]
		var a := _tex("%s/%s.png" % [dir, name])
		if a:
			m.albedo_texture = a
		if m.normal_enabled:
			var nm := _tex("%s/%s_n.png" % [dir, name])
			if nm:
				m.normal_texture = nm


func _shot(path: String) -> void:
	for i in 14:  # TAA 攒历史
		await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "user://hub_hdtex"
	var src := args[1] if args.size() > 1 else ""
	var cam_x := -8.0
	for a in args:
		if a.begins_with("--cam="):
			cam_x = float(a.trim_prefix("--cam="))
	DirAccess.make_dir_recursive_absolute(out)
	hub = HubCity.instantiate()
	root.add_child(hub)
	hub.follow_camera = false
	hub.set_physics_process(false)
	for i in 4:
		await process_frame
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1920, 1200)
	root.msaa_3d = Viewport.MSAA_4X
	root.use_taa = true
	_collect(hub)
	for k in mats:
		(mats[k] as BaseMaterial3D).texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var spawn: Vector2 = hub.layout.spawn
	var cx: float = hub.set_camera_x(cam_x)
	hub.place_player(cx, spawn.y, 0.05)
	for i in 20:
		await process_frame
	var tag := "%s_x%d" % [hub.preset, int(cam_x)]
	await _shot("%s/%s_d20.png" % [out, tag])
	for d in [40, 80, 160]:
		_swap("%s/d%d" % [src, d])
		await _shot("%s/%s_d%d.png" % [out, tag, d])
	print("HDTEX_COMPARE preset=%s mats=%d size=%s" % [hub.preset, mats.size(), root.get_texture().get_size()])
	quit(0)
