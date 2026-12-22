extends "res://town/town_flora.gd"
## 2D 植物 + 喷泉水序列帧样板场景：光照、雾、镜头、主角和小镇一致，只换一小块布景。
## 运行：Godot --path Godot res://tests/flora2d/flora2d_test.tscn（WASD 走动，Shift 跑；1 白天 2 黄昏 3 夜晚；H 显示 / 隐藏 2D 层）
## 布景 set.glb 由 art/hub-city/flora2d/export_scene.py 导出。

const ORIGIN := Vector3(0, 0, -4.0)              ## 布景整体后移，喷泉中心落在 z = 2


func _ready() -> void:
	layout = Data.hub_city().duplicate(true)
	layout.boxes = []
	layout.points = []
	layout.fires = []
	layout.spawn = Vector2(2.6, 4.7)
	layout.walk_bounds = Rect2(-13, -3.4, 26, 10.4)
	layout.camera.bounds_z = Vector2(-4, 4)
	layout.lights = [_lamp("lamp_a", Vector3(-5.8, 2.6, 3.6)), _lamp("lamp_b", Vector3(-4.6, 2.6, 3.6)), _lamp("lamp_c", Vector3(6.0, 2.6, 3.2))]
	fplus = RenderingServer.get_current_rendering_method() == "forward_plus"
	mobile_r = RenderingServer.get_current_rendering_method() == "mobile"
	preset = want_preset if want_preset != "" else "day"
	for arg in OS.get_cmdline_user_args():
		if want_preset == "" and arg.begins_with("--preset="):
			preset = arg.trim_prefix("--preset=")
	lit = layout.lighting.presets[preset]
	get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS  # 与正式游戏 PC 主城一致：3D 按窗口像素渲染
	_ensure_actions()
	_build_set()
	_build_environment()
	_build_post()
	_build_lights()
	_build_collision()
	var body: StaticBody3D = $Collision
	for t: Array in [[FOUNTAIN, 5.2], [Vector3(-3.9, 0, -1.6), 0.6], [Vector3(8.6, 0, 1.2), 0.6]]:
		_add_box(body, t[0] + Vector3(0, 1, 0), Vector3(t[1], 2, t[1] * (0.8 if t[1] > 1.0 else 1.0)))
	_build_player()
	_build_camera()
	flora = Node3D.new()
	flora.name = "Flora2D"
	add_child(flora)
	_r.seed = 20
	_build_plants()
	_build_fountain_water()
	_build_prompt()
	_apply_render_pc()
	_build_hud()


func travel(_step: int) -> String:
	return ""                                    # 没有交互点


func _build_set() -> void:
	var root: Node3D = (load("res://tests/flora2d/set.glb") as PackedScene).instantiate()
	root.position = ORIGIN
	add_child(root)
	var cache := {}
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var key: String = mi.mesh.surface_get_material(i).resource_name
			if not cache.has(key):
				cache[key] = _set_material(key)
			mi.set_surface_override_material(i, cache[key])
	var g := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(70, 50)
	g.mesh = pm
	var gm := _set_material("cobble")
	gm.uv1_scale = Vector3(70 / 3.2, 50 / 3.2, 1)
	g.material_override = gm
	add_child(g)


func _build_plants() -> void:
	broadleaf(Vector3(-3.9, 0, -1.6))
	willow(Vector3(8.6, 0, 1.2))
	patch("hydrangea", -8.4, -6.2, -3.5, -3.3, 3)
	patch("lavender", -2.6, -0.4, -3.4, -2.9, 5)
	patch("hydrangea", 3.0, 5.4, -3.5, -3.3, 3)
	patch("lavender", 6.2, 8.8, -3.3, -2.8, 6)
	patch("daisy", -8.6, -5.0, -3.1, -2.7, 7)
	patch("daisy", -5.0, -2.8, -1.7, -1.1, 6)
	patch("daisy", 7.3, 10.4, 1.3, 2.2, 9)
	patch("daisy", -11.5, -8.5, 4.6, 5.6, 7)
	patch("lavender", -11.2, -9.0, 4.1, 4.5, 5)
	patch("daisy", -4.6, -2.6, 7.6, 8.2, 5)
	patch("hydrangea", 5.6, 8.4, 7.4, 7.8, 3)
	patch("daisy", 8.2, 10.4, 7.6, 8.1, 5)
	_commit_cards()
