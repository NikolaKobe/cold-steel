extends SceneTree
## 主界面角色待机序列帧截图自检：从 Main.tscn 进入主界面，冻结计时，逐帧截图。
## 用法（需要窗口渲染，不能 --headless）：
##   Godot_v4.8-stable_win64_console.exe --path Godot --resolution 960x600 --script res://tests/hub_idle_capture.gd -- <输出目录>

const Main = preload("res://Main.tscn")
const Run = preload("res://run.gd")

func _initialize() -> void:
	call_deferred("_run")

func _shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "user://hub_capture"
	DirAccess.make_dir_recursive_absolute(out)
	var scene := Main.instantiate()
	root.add_child(scene)
	while scene.boot_guard > 0.0:
		await physics_frame
	# 窗口初始鼠标位置可能悬停在继续游戏，固定本次键盘确认的选项。
	scene.pc_menu_index = 0
	scene._last_pc_hover_pos = scene.get_local_mouse_position()
	var ev := InputEventAction.new()
	ev.action = &"confirm"; ev.pressed = true
	Input.parse_input_event(ev)
	for i in 4:
		await physics_frame
	ev = InputEventAction.new(); ev.action = &"confirm"; ev.pressed = false
	Input.parse_input_event(ev)
	for i in 10:
		await process_frame
	var hub = scene.pc_hub
	var ok: bool = scene.run.mode == Run.Mode.META and hub.visible and hub.hero_frames > 1
	print("hub_open=", ok, " frames=", hub.hero_frames)
	hub.process_mode = Node.PROCESS_MODE_DISABLED
	for f in hub.hero_frames:
		hub.anim_time = (float(f) + 0.5) / hub.hero_fps
		hub.queue_redraw()
		await _shot(out + "/%03d.png" % f)
	quit(0 if ok else 1)
