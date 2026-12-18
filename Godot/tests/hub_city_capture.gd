extends SceneTree
## 主城灰盒镜头自检：按 hub_city.json 的镜头参数，在左、中、右三个机位截图，
## 并把关键体块角点的 Camera3D 投影与设计稿（art/hub-city/design-v1.html）的透视公式逐点对照。
## 用法（需要窗口渲染，不能 --headless）：
##   Godot_v4.8-stable_win64_console.exe --path Godot --resolution 960x600 --script res://tests/hub_city_capture.gd -- <输出目录> [--preset=night|dusk|day]

const HubCity = preload("res://hub_city.tscn")
const MAX_ERR_PX := 0.5

var hub: Node3D


func _initialize() -> void:
	call_deferred("_run")


func _shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)


## 设计稿里的投影公式（与页面 proj() 相同），用于确认 Godot 相机摆放与设计一致
func _design_proj(cam: Dictionary, cx: float, p3: Vector3, size: Vector2) -> Vector3:
	var pitch := deg_to_rad(float(cam.pitch))
	var cy := float(cam.target_y) + float(cam.distance) * sin(pitch)
	var cz := float(cam.target_z) + float(cam.distance) * cos(pitch)
	var dx := p3.x - cx
	var dy := p3.y - cy
	var dz := p3.z - cz
	var yc := dy * cos(pitch) - dz * sin(pitch)
	var zc := -dy * sin(pitch) - dz * cos(pitch)
	var s := (size.y * 0.5) / tan(deg_to_rad(float(cam.fov)) * 0.5)
	return Vector3(size.x * 0.5 + dx / zc * s, size.y * 0.5 - yc / zc * s, zc)


## GPU 渲染耗时：中屏连续 120 帧取平均与最大值（毫秒），写入日志便于对比时段和渲染器
var gpu_ms := []
func _measure_frame_time() -> void:
	var vp := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	gpu_ms.clear()
	for i in 120:
		await RenderingServer.frame_post_draw
		if i >= 10:
			gpu_ms.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
	var total := 0.0
	var peak := 0.0
	for v: float in gpu_ms:
		total += v
		peak = maxf(peak, v)
	print("preset=%s renderer=%s gpu_ms avg=%.2f max=%.2f normal_maps=%d particles=%d shafts=%d" % [hub.preset,
		RenderingServer.get_current_rendering_method(), total / gpu_ms.size(), peak, hub.normal_maps, hub.particle_systems, hub.shafts_built])


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "user://hub_city_capture"
	DirAccess.make_dir_recursive_absolute(out)
	hub = HubCity.instantiate()
	root.add_child(hub)
	hub.follow_camera = false
	hub.set_physics_process(false)
	for i in 4:
		await process_frame
	var cam: Dictionary = hub.layout.camera
	var size := Vector2(root.get_visible_rect().size)
	var lim: float = hub.camera_x_limit()
	var spawn: Vector2 = hub.layout.spawn
	var max_err := 0.0
	var checked := 0
	var ok := size == Vector2(960, 600)
	for stop in [["left", -lim], ["center", 0.0], ["right", lim]]:
		var cx: float = hub.set_camera_x(stop[1])
		hub.place_player(cx, spawn.y, 0.0)
		await process_frame
		for b: Dictionary in hub.layout.boxes:
			var bs: Vector3 = b.size
			var bp: Vector2 = b.pos
			for corner in [Vector3(-0.5, 1, 0.5), Vector3(0.5, 1, 0.5), Vector3(-0.5, 0, 0.5), Vector3(0.5, 1, -0.5)]:
				var p3 := Vector3(bp.x + corner.x * bs.x, float(b.y0) + corner.y * bs.y, bp.y + corner.z * bs.z)
				var d := _design_proj(cam, cx, p3, size)
				if d.z <= 0.5 or d.x < 0 or d.y < 0 or d.x > size.x or d.y > size.y:
					continue
				var g: Vector2 = hub.camera.unproject_position(p3)
				max_err = maxf(max_err, g.distance_to(Vector2(d.x, d.y)))
				checked += 1
		for _i in 20:
			await process_frame  # 体积雾按时间累积，等它收敛再截
		await _shot(out + "/hub_%s.png" % stop[0])
		print("shot ", stop[0], " camera_x=", snappedf(cx, 0.01))
		if stop[0] == "center":
			await _measure_frame_time()
	# 遮挡与朝向：主角站在左侧门柱后方，应被门柱挡住下半身；再站到路灯下侧身，检查受光
	hub.set_camera_x(-6.0)
	hub.place_player(-10.3, -8.9, 0.0)
	hub._set_facing("back")
	await _shot(out + "/hub_occlusion.png")
	hub.place_player(-5.6, 3.6, 0.0)
	hub._set_facing("left")
	await _shot(out + "/hub_lamp.png")
	var feet: Vector2 = hub.camera.unproject_position(hub.player.position)
	var head: Vector2 = hub.camera.unproject_position(hub.player.position + Vector3(0, 1.8, 0))
	print("sprite_height_px=", snappedf(feet.y - head.y, 0.1), " (36 纹素 × pixel_size 0.05 = 1.8 米)")
	# 序列帧：向右走、再奔跑，连拍若干张（主角取景处由 art/hub-city/sprite_pipeline 合成动画预览）
	hub.place_player(-2.0, 3.6, 0.05)
	hub.follow_camera = true
	hub.set_physics_process(true)
	var seen := {}
	for phase: String in ["walk", "run"]:
		hub.drive_run = phase == "run"
		hub.drive = Vector2(1, 0)
		for k in 6:
			for _i in 4:
				await physics_frame
			await _shot(out + "/hub_%s_%d.png" % [phase, k])
			seen["%s:%d" % [hub.anim, hub.anim_frame]] = true
			var fp: Vector2 = hub.camera.unproject_position(hub.player.position)
			print("%s_%d anim=%s frame=%d facing=%s feet_px=(%d,%d)" % [phase, k, hub.anim, hub.anim_frame, hub.facing, fp.x, fp.y])
	hub.drive = Vector2.ZERO
	hub.drive_run = false
	ok = ok and seen.size() >= 6 and hub.facing == "right"
	ok = ok and checked > 50 and max_err <= MAX_ERR_PX
	print("viewport=", size, " camera_limit=", snappedf(lim, 0.01), " corners=", checked, " max_err_px=", snappedf(max_err, 0.001))
	print(("PASS" if ok else "FAIL") + " hub_city_capture")
	quit(0 if ok else 1)
