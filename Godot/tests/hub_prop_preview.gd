extends SceneTree
## 主城道具预览：运行时载入一个 glb（不进 assets），摆进池塘（kind: canal）水面，截两张图对比贴图精度：
##   <out>/prop_hd.png     原样（烘焙贴图，线性过滤）
##   <out>/prop_pixel.png  贴图缩到主城像素贴图的密度（20 纹素/米，最近邻），即按现有美术规格入库的样子
## 只用于评估，不改 hub_city.json。用法（需要窗口渲染，不能 --headless）：
##   Godot_v4.8-stable_win64_console.exe --path Godot --resolution 1440x810 --script res://tests/hub_prop_preview.gd -- <模型.glb> <输出目录> [--preset=day|dusk|night] [--texel=200] [--game=1920x1080]
## 默认按项目设置的 viewport 模式截图（960×600 渲染再放大，只是单独运行场景时的样子）。
## --game=宽x高：按正式游戏 PC 主城的显示方式截图——窗口为该分辨率，content_scale_mode = canvas_items
##   （UI 按 960×600 或 1067×600 缩放，3D 按窗口像素渲染，同 Main.gd），用来按真实分辨率评估贴图精度。

const HubCity = preload("res://hub_city.tscn")
const POND := "pond"
const PIXEL_TEXEL := 20.0

var hub: Node3D


func _initialize() -> void:
	call_deferred("_run")


func _shot(path: String) -> void:
	for i in 3:
		await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)


func _load_glb(path: String) -> Node3D:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(path, state) != OK:
		push_error("cannot load %s" % path)
		return null
	return doc.generate_scene(state) as Node3D


func _materials(n: Node, out: Array) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		for s in mi.mesh.get_surface_count():
			var m := mi.get_active_material(s)
			if m is BaseMaterial3D:
				out.append([mi, s, m])
	for c in n.get_children():
		_materials(c, out)


## 把贴图缩到 PIXEL_TEXEL 纹素/米（烘焙时是 texel 纹素/米），最近邻过滤
func _pixelize(model: Node3D, texel: float) -> void:
	var mats := []
	_materials(model, mats)
	for e: Array in mats:
		var m: BaseMaterial3D = (e[2] as BaseMaterial3D).duplicate()
		print("PREVIEW_MAT ao=%s normal=%s" % [m.ao_enabled, m.normal_enabled])
		for slot in [BaseMaterial3D.TEXTURE_ALBEDO, BaseMaterial3D.TEXTURE_NORMAL, BaseMaterial3D.TEXTURE_AMBIENT_OCCLUSION]:
			var tex := m.get_texture(slot)
			if tex == null:
				continue
			var img := tex.get_image()
			img.decompress()
			var w := maxi(8, int(round(img.get_width() * PIXEL_TEXEL / texel)))
			img.resize(w, w, Image.INTERPOLATE_LANCZOS)
			m.set_texture(slot, ImageTexture.create_from_image(img))
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
		(e[0] as MeshInstance3D).set_surface_override_material(e[1], m)


## 正式游戏 PC 主城的显示方式（同 Main.gd 的 _sync_pc_title_scale_mode / _aspect_viewport_size）：
## canvas_items 缩放，逻辑尺寸按宽高比取 1067×600（≥1.7）或 960×600，3D 按窗口像素渲染
func _apply_game_mode(size: Vector2i) -> void:
	var wide := float(size.x) / float(size.y) >= 1.7
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_size = Vector2i(1067, 600) if wide else Vector2i(960, 600)
	root.size = size
	if hub.has_method("update_camera_aspect"):
		hub.update_camera_aspect()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		push_error("usage: -- <model.glb> <out_dir> [--preset=...] [--texel=200]")
		quit(1)
		return
	var glb := args[0]
	var out := args[1]
	var texel := 200.0
	for a in args:
		if a.begins_with("--texel="):
			texel = float(a.trim_prefix("--texel="))
	DirAccess.make_dir_recursive_absolute(out)
	var game_size := Vector2i.ZERO
	for a in args:
		if a.begins_with("--game="):
			var wh := a.trim_prefix("--game=").split("x")
			game_size = Vector2i(int(wh[0]), int(wh[1]))
	hub = HubCity.instantiate()
	root.add_child(hub)
	hub.follow_camera = false
	hub.set_physics_process(false)
	for i in 4:
		await process_frame
	if game_size != Vector2i.ZERO:
		_apply_game_mode(game_size)
		for i in 4:
			await process_frame
	var pond: Dictionary = {}
	for b: Dictionary in hub.layout.boxes:
		if b.id == POND:
			pond = b
	if pond.is_empty():
		push_error("no pond box")
		quit(1)
		return
	var model := _load_glb(glb)
	if model == null:
		quit(1)
		return
	hub.add_child(model)
	# 船底在原点、船长沿 x：吃水 0.3 米，略斜着停在水面
	model.position = Vector3(pond.pos.x, float(pond.water_y) - 0.3, pond.pos.y)
	model.rotation.y = deg_to_rad(-12.0)
	hub.set_camera_x(pond.pos.x)
	hub.place_player(pond.pos.x - 3.2, pond.pos.y + 2.4, 0.05)
	for i in 30:
		await process_frame
	await _shot(out + "/prop_hd.png")
	_pixelize(model, texel)
	await _shot(out + "/prop_pixel.png")
	print("PREVIEW preset=%s pond=%s cam_x=%.2f size=%s scale3d=%.2f" % [hub.preset, pond.pos, pond.pos.x,
		root.get_texture().get_image().get_size(), root.scaling_3d_scale])
	quit(0)
