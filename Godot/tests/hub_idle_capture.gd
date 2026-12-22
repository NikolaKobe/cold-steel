extends SceneTree
## 旧主界面（2D 面板右侧立绘）角色待机序列帧截图自检：标题「开始」→ 存档槽 1 → 主城，再退掉 3D 城景露出立绘，冻结计时，逐帧截图。
## 现在游戏里进的是 3D 主城，这个立绘舞台平时不显示。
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

func _confirm() -> void:
	for down: bool in [true, false]:
		var ev := InputEventAction.new()
		ev.action = &"confirm"
		ev.pressed = down
		Input.parse_input_event(ev)
		for i in 6:
			await physics_frame

func _run() -> void:
	preload("res://tests/test_saves.gd").isolate("hub_idle_capture")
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
	await _confirm()
	var picked: bool = scene.pc_slot_mode == "new"
	scene.pc_slot_index = 0
	scene._last_pc_hover_pos = scene.get_local_mouse_position()
	await _confirm()
	var hub = scene.pc_hub
	var ok: bool = picked and scene.run.mode == Run.Mode.META and scene.city != null and hub.hero_frames > 1
	scene.process_mode = Node.PROCESS_MODE_DISABLED
	scene._exit_city()
	hub.open(false, 0)
	hub.visible = true
	print("hub_open=", ok, " frames=", hub.hero_frames)
	hub.process_mode = Node.PROCESS_MODE_DISABLED
	for f in hub.hero_frames:
		hub.anim_time = (float(f) + 0.5) / hub.hero_fps
		hub.queue_redraw()
		await _shot(out + "/%03d.png" % f)
	quit(0 if ok else 1)
