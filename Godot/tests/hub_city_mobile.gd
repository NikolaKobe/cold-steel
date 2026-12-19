extends SceneTree
## 主城手机端自检：以 --touch 启动 Main，全程用触屏事件驱动。
## 标题轻触「开始」进城 → 摇杆行走 / 推满奔跑 → 靠近交互点出现交互键 → 轻触打开页签 → 轻触底部页签切换、镜头跟随
## → 轻触「返回主城」收回 → 左右键切换地点 → 「返」回标题 → 再进城从回廊之门开局。
## 用法：Godot_v4.8-stable_win64_console.exe --path Godot --resolution 960x600 --script res://tests/hub_city_mobile.gd -- --touch [截图目录]
## （--headless 下只做逻辑检查，不截图）

const Run = preload("res://run.gd")
const Touch = preload("res://touch_controls.gd")

var main: Node
var failures: Array[String] = []
var out := ""


func _initialize() -> void:
	call_deferred("_run")


func _frames(n: int) -> void:
	for i in n:
		await physics_frame
		await process_frame


func _touch(pos: Vector2, down: bool, index := 0) -> void:
	var ev := InputEventScreenTouch.new()
	ev.index = index
	ev.position = pos
	ev.pressed = down
	root.push_input(ev, true)  # 直接按视口坐标送入：headless 下 parse_input_event 不派发到 _input，且窗口缩放会改坐标


func _drag(pos: Vector2, index := 0) -> void:
	var ev := InputEventScreenDrag.new()
	ev.index = index
	ev.position = pos
	root.push_input(ev, true)  # 直接按视口坐标送入：headless 下 parse_input_event 不派发到 _input，且窗口缩放会改坐标


func _tap(pos: Vector2) -> void:
	_touch(pos, true)
	await _frames(2)
	_touch(pos, false)
	await _frames(2)


func _check(ok: bool, what: String) -> void:
	if not ok:
		failures.append(what)
		print("FAIL ", what)


func _shot(name: String) -> void:
	if out.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(name + ".png"))


func _point(city: Node3D, id: String) -> Dictionary:
	for pt: Dictionary in city.layout.points:
		if pt.id == id:
			return pt
	return {}


func _run() -> void:
	for a in OS.get_cmdline_user_args():
		if not a.begins_with("--"):
			out = a
	if not out.is_empty():
		DirAccess.make_dir_recursive_absolute(out)
	main = (load("res://Main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await _frames(40)  # 等过开机输入屏蔽
	_check(main.touch != null, "touch controls active (--touch)")
	if main.touch == null:
		_finish()
		return
	var touch: Control = main.touch

	# 标题「开始」进城
	await _tap(main.MOBILE_MAIN_RECTS[0].get_center())
	await _frames(6)
	_check(main.run.mode == Run.Mode.META, "start enters META")
	_check(main.city != null, "start enters the city")
	if main.city == null:
		_finish()
		return
	var city: Node3D = main.city
	_check(touch.city_mode and not touch.ui_mode, "touch in city mode")
	_check(city.prompt_key == "", "prompt has no key name on touch")
	_check(not main.pc_hub.visible, "panel hidden while walking")

	# 摇杆：推到 0.79 走，推满跑
	var spawn: Vector3 = city.player.position
	var pad: Vector2 = Touch.PAD_CENTER
	_touch(pad + Vector2(0, -60), true)
	await _frames(25)
	_check(city.drive.y < -0.5 and not city.drive_run, "joystick walks (drive %s)" % city.drive)
	_check(city.player.position.z < spawn.z - 0.5, "hero walks up (z %.2f → %.2f)" % [spawn.z, city.player.position.z])
	_drag(pad + Vector2(0, -80))
	await _frames(15)
	_check(city.drive_run, "full push runs")
	await _shot("mobile_walk")
	_touch(pad + Vector2(0, -80), false)
	await _frames(4)
	_check(city.drive == Vector2.ZERO, "release stops")

	# 交互键：靠近祭坛出现，轻触打开传承页
	var altar := _point(city, "altar")
	city.place_player(altar.pos.x, altar.pos.y)
	await _frames(4)
	_check(touch.city_label == str(altar.name), "interact key shows %s (got '%s')" % [altar.name, touch.city_label])
	await _shot("mobile_near")
	await _tap(Touch.INTERACT_CENTER)
	await _frames(30)
	_check(city.focused == "altar", "tap interact focuses altar")
	_check(main.pc_hub.visible and main.pc_hub.tab_index == int(altar.tab), "panel opens on altar tab")
	_check(touch.ui_mode and not touch.city_mode, "touch hands taps to the panel")
	await _shot("mobile_panel")

	# 轻触底部页签：切到第 3 页（地图），镜头跟到石碑
	await _tap(main.pc_hub._tab_rect(3).get_center())
	await _frames(30)
	_check(main.pc_hub.tab_index == 3, "tap tab switches to 3 (got %d)" % main.pc_hub.tab_index)
	_check(city.focused == "stele", "camera follows tab to stele (got %s)" % city.focused)

	# 轻触「返回主城」
	await _tap(main.pc_hub.ACTION_TERTIARY_RECT.get_center())
	await _frames(30)
	_check(city.focused == "" and not main.pc_hub.visible, "back to city closes panel")
	_check(touch.city_mode, "joystick back after closing")

	# 左右切换地点
	var before: Vector3 = city.player.position
	await _tap(Touch.TRAVEL_NEXT)
	await _frames(30)
	_check(city.player.position.distance_to(before) > 1.0, "travel next moves hero")

	# 安卓系统返回键：面板开着先收回面板
	var near_id: String = city.near_point.get("id", "")
	if near_id != "" and int(city.near_point.tab) >= 0:
		await _tap(Touch.INTERACT_CENTER)
		await _frames(30)
		_check(city.focused == near_id, "reopen panel at %s" % near_id)
		main.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
		await _frames(30)
		_check(city.focused == "" and main.city != null, "system back closes panel, stays in city")

	# 「返」回标题
	await _tap(Touch.PAUSE_CENTER)
	await _frames(6)
	_check(main.run.mode == Run.Mode.TITLE and main.city == null, "back key returns to title")

	# 再进城，回廊之门开局
	await _tap(main.MOBILE_MAIN_RECTS[0].get_center())
	await _frames(6)
	city = main.city
	_check(city != null, "re-enter city")
	if city != null:
		var gate := _point(city, "gate")
		city.place_player(gate.pos.x, gate.pos.y)
		await _frames(4)
		_check(touch.city_label == "进入回廊", "gate key reads 进入回廊")
		await _tap(Touch.INTERACT_CENTER)
		await _frames(6)
		_check(main.run.mode == Run.Mode.PLAY and main.city == null, "gate starts run and frees city")
		_check(not touch.city_mode, "touch back to combat layout")
	# 局内系统返回键 = 暂停
	main.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await _frames(4)
	_check(main.run.mode == Run.Mode.PAUSE, "system back pauses in run (mode %d)" % main.run.mode)
	_finish()


func _finish() -> void:
	if failures.is_empty():
		print("PASS hub_city_mobile")
	else:
		print("FAIL hub_city_mobile: %d" % failures.size())
	quit(0 if failures.is_empty() else 1)
