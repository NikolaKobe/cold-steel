extends SceneTree
## 复古屏幕滤镜实机对比：同一画面关、开各拍一张，地点为标题设置页、主城、洞穴房间、普通战斗房间。
## 各地点互不依赖，可用 --only 分成几个进程同时跑；--bench 改为量显卡耗时，要单独跑才准。
## Godot --path Godot --resolution 1600x900 --script res://tests/crt_capture.gd -- --out=<目录> [--only=title,city,cavern,room] [--bench]

const Main = preload("res://Main.tscn")
const Run = preload("res://run.gd")
const Data = preload("res://data_registry.gd")

var game: Node
var out_dir := "user://crt_capture"
var only := PackedStringArray()
var bench := false
var ok := true


func _initialize() -> void:
	call_deferred("_go")


func _wait(frames: int) -> void:
	for i in frames:
		await process_frame


func _go() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out_dir = arg.trim_prefix("--out=")
		elif arg.begins_with("--only="):
			only = arg.trim_prefix("--only=").split(",")
		elif arg == "--bench":
			bench = true
	var box := "crt_capture_" + "_".join(only)                       # 同时跑的几个进程各用各的存档目录
	preload("res://tests/test_saves.gd").isolate(box)
	DirAccess.make_dir_recursive_absolute(out_dir)
	game = Main.instantiate()
	game.settings_path = "user://test_saves/%s/settings.cfg" % box
	DirAccess.remove_absolute(game.settings_path)
	root.add_child(game)
	if bench:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0
		RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	await _wait(30)
	ok = ok and not game.pc_crt and not game.crt_filter.visible      # 默认关
	var run: Run = game.run
	run.meta.persist = false
	if _wants("title"):
		game.pc_language = "zh"
		game.pc_option_open = true
		await _wait(60)
		_check_option()
		await _pair("title")
		game.pc_option_open = false
	if _wants("city"):
		run.mode = Run.Mode.META
		game._enter_city(0)
		await _wait(240)
		game.city.set_physics_process(false)
		await _pair("city")
		game._exit_city()
	if _wants("cavern"):
		await _room(1)
		await _pair("cavern")
	if _wants("room"):
		await _room(0)
		await _pair("room")
	print("%s crt_capture" % ("PASS" if ok else "FAIL"))
	quit(0 if ok else 1)


## 设置里点「复古屏幕」要能开、能存、重开游戏还在；点最后一行仍是返回
func _check_option() -> void:
	var rects: Array = game.PC_OPTION_RECTS
	for want: bool in [true, false]:
		_click(rects[5].get_center())
		game.pc_crt = not want                                       # 弄反内存里的值，确认读回来的是存档
		game._load_display_settings()
		ok = ok and game.pc_crt == want and game.pc_option_open
	_click(rects[6].get_center())
	ok = ok and not game.pc_option_open
	print("option saved=%s back=%s" % [FileAccess.get_file_as_string(game.settings_path).contains("crt=false"), not game.pc_option_open])
	game.pc_option_open = true
	game.pc_option_index = 5


func _click(at: Vector2) -> void:
	game.boot_guard = 0.0
	Input.action_press(&"confirm")
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	Input.parse_input_event(press)
	Input.flush_buffered_events()
	game._handle_pc_title_input(at, true, false, false)
	press = press.duplicate()
	press.pressed = false
	Input.parse_input_event(press)
	Input.action_release(&"confirm")
	Input.flush_buffered_events()


func _wants(place: String) -> bool:
	return only.is_empty() or place in only


## 进一间房，主角身边放几只怪，走几步后定住
func _room(theme: int) -> void:
	var run: Run = game.run
	run.start(7, theme)
	run.ui_confirm_latch = false
	run.player.invulnerable = 60.0
	if run.mode == Run.Mode.EVENT:
		run.mode = Run.Mode.PLAY
	run.player.pos = run.dungeon.center() + Vector2(0, 60)
	var foes := ["spider_basic", "spider_rock", "spider_venom"] if theme == 1 else ["skeleton", "caster", "skeleton"]
	var spots := [Vector2(-120, -40), Vector2(125, -45), Vector2(-10, 75)]      # 贴着主角站：洞穴里远处会被景深虚化
	for i in foes.size():
		run.spawn_enemy(Data.enemy_index(foes[i]) as Run.EnemyType, run.player.pos + spots[i])
	await _wait(50)


func _pair(place: String) -> void:
	game.set_physics_process(false)            # 定住画面，两张只差滤镜
	if bench:
		await _measure(place)
	else:
		var bright: Array[float] = []
		for on: bool in [false, true]:
			await _switch(on)
			await RenderingServer.frame_post_draw
			var shot := root.get_texture().get_image()
			var native := shot.get_size()
			if root.content_scale_mode == Window.CONTENT_SCALE_MODE_VIEWPORT:      # 低分辨率房间按窗口里的样子放大
				shot.resize(root.size.x, root.size.y, Image.INTERPOLATE_NEAREST)
			shot.save_png(out_dir.path_join("%s_%s.png" % [place, "on" if on else "off"]))
			bright.append(_brightness(shot))
			print("%s crt=%s window=%s rendered=%s brightness=%.3f" % [place, on, root.size, native, bright[-1]])
		var ratio := bright[1] / bright[0]
		print("%s on/off=%.3f" % [place, ratio])
		ok = ok and ratio > 0.85 and ratio < 1.0             # 显像管应略暗；着色器编译失败会整屏变白
	await _switch(false)
	game.set_physics_process(true)


func _brightness(shot: Image) -> float:
	var small := shot.duplicate() as Image
	small.generate_mipmaps()
	small.resize(32, 18, Image.INTERPOLATE_TRILINEAR)
	var sum := 0.0
	for y in 18:
		for x in 32:
			sum += small.get_pixel(x, y).get_luminance()
	return sum / (32.0 * 18.0)


func _switch(on: bool) -> void:
	game.pc_crt = on
	await _wait(10)
	ok = ok and game.crt_filter.visible == on


## 关、开交替量四轮取中位数，抵消显卡升降频
func _measure(place: String) -> void:
	var ms := {false: [], true: []}
	for round_ in 4:
		for on: bool in [false, true]:
			await _switch(on)
			for i in 60:
				await process_frame
				ms[on].append(RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()))
	for on: bool in ms:
		ms[on].sort()
	print("BENCH %s window=%s gpu_ms off=%.2f on=%.2f" % [place, root.size, ms[false][120], ms[true][120]])
