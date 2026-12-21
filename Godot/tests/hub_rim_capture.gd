extends SceneTree
## 主角轮廓光对比连拍：主角绕路灯走一圈，每个时刻分别截「轮廓光关 / 开」两张（同一帧），供合成对比 GIF。
## 输出 off_###.png / on_###.png 与 feet.txt（每帧主角脚底屏幕坐标），由 art/hub-city/rim_gif.py 裁切合成。
## 用法（需要窗口渲染，不能 --headless）：
##   Godot_v4.8-stable_win64_console.exe --path Godot --resolution 960x600 --script res://tests/hub_rim_capture.gd -- <输出目录> [--preset=night|dusk|day]

const HubCity = preload("res://hub_city.tscn")
const STEP_FRAMES := 4

var hub: Node3D


func _initialize() -> void:
	call_deferred("_run")


func _grab() -> Image:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 and not args[0].begins_with("--") else "user://hub_rim_capture"
	DirAccess.make_dir_recursive_absolute(out)
	hub = HubCity.instantiate()
	root.add_child(hub)
	for i in 30:
		await process_frame  # 体积雾收敛
	var mat: ShaderMaterial = hub._rim_mat
	if mat == null:
		print("FAIL hub_rim_capture: rim material missing (player_sprite.rim.strength = 0?)")
		quit(1)
		return
	# --toggle=<shader 参数名>：对比哪一项（默认 rim_strength；伪法线用 normal_amount），关 = 0，开 = 当前值
	var toggle := "rim_strength"
	for a in args:
		if a.begins_with("--toggle="):
			toggle = a.trim_prefix("--toggle=")
	var strength: float = mat.get_shader_parameter(toggle)
	if strength <= 0.0:
		print("FAIL hub_rim_capture: %s is 0, nothing to compare" % toggle)
		quit(1)
		return
	# 绕路灯 lamp_c (-5, 3) 走一圈：灯先在身后上方（背光），再到侧面、身前
	hub.place_player(-8.5, 4.6, 0.05)
	for _i in 4:
		await physics_frame
	# 基线：Sprite3D 自带受光材质，与 rim 关闭时对比，确认基础亮度一致
	hub.sprite.material_override = null
	hub.process_mode = Node.PROCESS_MODE_DISABLED
	(await _grab()).save_png(out + "/base_000.png")
	hub.sprite.material_override = mat
	mat.set_shader_parameter("rim_strength", 0.0)
	(await _grab()).save_png(out + "/base_rim0.png")
	mat.set_shader_parameter("rim_strength", strength)
	hub.process_mode = Node.PROCESS_MODE_INHERIT
	var legs := [[Vector2(1, 0), 32], [Vector2(0, -1), 18], [Vector2(-1, 0), 32], [Vector2(0, 1), 18]]
	var feet := PackedStringArray()
	var n := 0
	for leg in legs:
		hub.drive = leg[0]
		for k in int(leg[1]):
			for _i in STEP_FRAMES:
				await physics_frame
			hub.set_physics_process(false)
			hub.process_mode = Node.PROCESS_MODE_DISABLED  # 冻结动画与灯光闪烁，保证开/关两张是同一帧
			mat.set_shader_parameter(toggle, 0.0)
			(await _grab()).save_png(out + "/off_%03d.png" % n)
			mat.set_shader_parameter(toggle, strength)
			(await _grab()).save_png(out + "/on_%03d.png" % n)
			var fp: Vector2 = hub.camera.unproject_position(hub.player.position)
			feet.append("%d %d %s" % [fp.x, fp.y, hub.facing])
			hub.process_mode = Node.PROCESS_MODE_INHERIT
			hub.set_physics_process(true)
			n += 1
	hub.drive = Vector2.ZERO
	var f := FileAccess.open(out + "/feet.txt", FileAccess.WRITE)
	f.store_string("\n".join(feet))
	f.close()
	print("PASS hub_rim_capture frames=%d preset=%s toggle=%s" % [n, hub.preset, toggle])
	quit(0)
