extends SceneTree
## P6 主城交互接入自检：从 Main 进入局外主城，全程用真实按键事件驱动。
## 逐个交互点：站到点上 → J 打开对应页签（面板可见、页签正确、镜头推近并把交互点放到 focus_screen 附近）→ Esc 收回；
## 面板打开时 E 切页签，主角留在原地；自由行走时 Q / E 快速移动；Tab / 按钮原地开面板；M 小镇地图；回廊之门 J 选区域、F 开局并释放主城；Esc 回标题。
## 用法：Godot_v4.8-stable_win64_console.exe --path Godot --resolution 960x600 --script res://tests/hub_city_p6.gd -- [截图目录]
## （--headless 下只做逻辑检查，不截图）

const Run = preload("res://run.gd")

var main: Node
var failures: Array[String] = []
var out := ""


func _initialize() -> void:
	call_deferred("_run")


func _frames(n: int) -> void:
	for i in n:
		await physics_frame
		await process_frame


func _key(code: Key) -> void:
	for down: bool in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = code
		ev.physical_keycode = code
		ev.pressed = down
		Input.parse_input_event(ev)
		Input.flush_buffered_events()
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


func _cam_dist(city: Node3D) -> float:
	return float(city.get("_cam").z)


func _run() -> void:
	preload("res://tests/test_saves.gd").isolate("hub_city_p6")
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() > 0 else ""
	if not out.is_empty():
		DirAccess.make_dir_recursive_absolute(out)
	main = (load("res://Main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await _frames(30)  # 等过开机输入屏蔽
	main.run.mode = Run.Mode.META
	main._enter_city(0)
	await _frames(10)
	var city: Node3D = main.city
	_check(city != null, "city instantiated")
	_check(not main.battlefield.visible, "battlefield hidden in city")
	_check(not main.pc_hub.visible, "panel hidden while walking")
	var layout: Dictionary = city.layout
	var ir: Dictionary = layout.interact
	var cam: Camera3D = city.camera
	await _shot("p6_walk")

	for pt: Dictionary in layout.points:
		if int(pt.tab) < 0:
			continue
		var pos: Vector2 = pt.pos
		city.place_player(pos.x, pos.y)
		await _frames(3)
		_check(not city.near_point.is_empty() and city.near_point.id == pt.id, "%s prompt shows" % pt.id)
		await _key(KEY_J)
		await _frames(int(ceil(float(ir.glide) * 60.0)) + 6)
		_check(main.pc_hub.visible, "%s opens panel" % pt.id)
		_check(main.pc_hub.tab_index == int(pt.tab), "%s opens tab %d (got %d)" % [pt.id, pt.tab, main.pc_hub.tab_index])
		_check(city.focused == pt.id, "%s focused" % pt.id)
		_check(absf(_cam_dist(city) - float(ir.focus_distance)) < 0.05, "%s camera pushed in" % pt.id)
		var sp := cam.unproject_position(city.player.position + Vector3(0, 0.9, 0))
		_check(absf(city.player.position.y - (city._ground_y(pos.x, pos.y))) < 0.15, "%s hero stands on the ground (y %.2f)" % [pt.id, city.player.position.y])
		var fs: Vector2 = ir.focus_screen + Vector2((root.get_visible_rect().size.x - 960.0) * 0.5, 0.0)   # 16:9 等更宽的画面里主角跟着右移
		_check(sp.distance_to(fs) < 40.0, "%s lands near focus_screen (%s vs %s)" % [pt.id, sp.round(), fs])
		print("point=%s tab=%d screen=%s" % [pt.id, pt.tab, sp.round()])
		await _shot("p6_" + str(pt.id))
		await _key(KEY_ESCAPE)
		await _frames(int(ceil(float(ir.glide) * 60.0)) + 6)
		_check(not main.pc_hub.visible, "%s Esc closes panel" % pt.id)
		_check(city.focused == "", "%s Esc releases focus" % pt.id)
		_check(absf(_cam_dist(city) - float(layout.camera.distance)) < 0.05, "%s camera back to default" % pt.id)
		_check(main.city != null and main.run.mode == Run.Mode.META, "%s Esc stays in city" % pt.id)

	# 面板打开时 E 切到下一个页签，主角和镜头留在原地
	var forge: Dictionary = city._point("forge")
	city.place_player(forge.pos.x, forge.pos.y)
	await _frames(3)
	await _key(KEY_J)
	await _frames(int(ceil(float(ir.glide) * 60.0)) + 6)
	var stay: Vector3 = city.player.position
	await _key(KEY_E)
	await _frames(10)
	var want := posmod(int(forge.tab) + 1, 6)
	_check(main.pc_hub.tab_index == want, "E switches tab to %d" % want)
	_check(city.player.position.distance_to(stay) < 0.05, "hero stays while switching tabs")
	await _key(KEY_ESCAPE)
	await _frames(int(ceil(float(ir.glide) * 60.0)) + 6)

	# Tab 在原地打开、再按关闭且不会立刻重开；右下角按钮打开指定页签
	await _key(KEY_TAB)
	await _frames(30)
	_check(main.pc_hub.visible and city.focused == "ui" and not city.ui.bar.visible, "Tab opens panel in place")
	await _key(KEY_TAB)
	await _frames(30)
	_check(not main.pc_hub.visible and city.focused == "" and city.ui.bar.visible, "Tab closes panel")
	for i in city.ui.MENU.size():
		(city.ui.bar.get_child(i + 1) as Button).pressed.emit()
		await _frames(30)
		_check(main.pc_hub.visible and main.pc_hub.tab_index == int(city.ui.MENU[i][1]), "button opens %s" % city.ui.MENU[i][0])
		_check(city.player.position.distance_to(stay) < 0.3, "button keeps hero in place")
		await _shot("p6_tab%d" % int(city.ui.MENU[i][1]))
		await _key(KEY_ESCAPE)
		await _frames(30)

	# 小镇地图：M 打开，Esc 只收起地图、不回标题；开着时不能走动
	await _key(KEY_M)
	await _frames(4)
	_check(city.overlay_open() and not main.pc_hub.visible, "M opens town map")
	await _shot("p6_map")
	await _key(KEY_J)
	await _key(KEY_T)
	_check(city.overlay_open() and not main.pc_hub.visible and main.run.mode == Run.Mode.META, "J and T do nothing under the map")
	await _key(KEY_ESCAPE)
	await _frames(20)
	_check(not city.overlay_open() and main.city == city and main.run.mode == Run.Mode.META, "Esc closes the map and stays in town")
	city.ui._travel_to("library")
	await _frames(24)
	_check(city.near_point.get("id", "") == "library", "map travels to library")

	# 自由行走时 Q / E 在地标间移动
	var seen := {}
	for i in layout.points.size():
		await _key(KEY_E)
		await _frames(3)
		seen[city.near_point.get("id", "")] = true
	_check(seen.size() == layout.points.size() and not seen.has(""), "E visits every landmark (%s)" % [seen.keys()])
	await _frames(40)
	await _shot("p6_travel")

	# Esc 回标题并释放主城，再进一次
	await _key(KEY_ESCAPE)
	await _frames(3)
	_check(main.city == null and main.run.mode == Run.Mode.TITLE, "Esc while walking returns to title")
	main.run.mode = Run.Mode.META
	main._enter_city(1)
	await _frames(int(ceil(float(ir.glide) * 60.0)) + 6)
	city = main.city
	_check(city != null and city.focused == "ui" and main.pc_hub.visible and main.pc_hub.tab_index == 1, "title T enters city with legacy open")
	await _key(KEY_ESCAPE)
	await _frames(int(ceil(float(ir.glide) * 60.0)) + 6)

	# 回廊之门：J 打开区域页，F 开局，主城释放
	var gate: Dictionary = city._point("gate")
	city.place_player(gate.pos.x, gate.pos.y)
	await _frames(3)
	var depart_pos: Vector3 = city.player.position
	await _key(KEY_J)
	await _frames(30)
	_check(main.pc_hub.visible and main.pc_hub.tab_index == 3, "gate opens region tab")
	await _shot("p6_gate")
	depart_pos = city.player.position
	await _key(KEY_F)
	await _frames(4)
	_check(main.city == null, "gate frees city")
	_check(main.run.mode == Run.Mode.PLAY, "gate starts run (mode %d)" % main.run.mode)
	_check(main.battlefield.visible, "battlefield visible in run")
	_check(not main.pc_hub.city_mode, "panel leaves city mode")

	# 死亡结算按 J 返回主城：回到出发前的回廊之门位置，且残留按键不会立即再次进回廊
	main.run.mode = Run.Mode.OVER
	await _key(KEY_J)
	await _frames(4)
	city = main.city
	_check(city != null and main.run.mode == Run.Mode.META, "death settlement returns to city (mode %d)" % main.run.mode)
	_check(not main.battlefield.visible and main.pc_hub.city_mode, "battlefield hidden and panel in city mode after return")
	_check(city != null and city.focused == "" and not main.pc_hub.visible, "returns to free walk in city")
	if city != null:
		var back_pos: Vector3 = city.player.position
		_check(Vector2(back_pos.x, back_pos.z).distance_to(Vector2(depart_pos.x, depart_pos.z)) < 0.05,
			"death return restores depart pos %s (got %s)" % [depart_pos, back_pos])
		_check(city.camera.position.distance_to(Vector3(city._cam.x, float(layout.camera.target_y) + city._cam.z * sin(deg_to_rad(float(layout.camera.pitch))), city._cam.y + city._cam.z * cos(deg_to_rad(float(layout.camera.pitch))))) < 0.05,
			"death return snaps camera to depart pos")

	# 通关结算按 R 也返回主城并恢复上次出发前位置（比如从铁匠铺出发）
	await _frames(20)
	if city != null:
		var forge2: Dictionary = city._point("forge")
		city.place_player(forge2.pos.x, forge2.pos.y)
		await _frames(3)
		var forge_depart: Vector3 = city.player.position
		main._on_hub_start_run()
		await _frames(3)
		_check(main.city == null and main.run.mode == Run.Mode.PLAY, "forge start enters run")
		main.run.mode = Run.Mode.WIN
		await _key(KEY_R)
		await _frames(4)
		city = main.city
		_check(city != null and main.run.mode == Run.Mode.META, "win settlement returns to city")
		if city != null:
			_check(Vector2(city.player.position.x, city.player.position.z).distance_to(Vector2(forge_depart.x, forge_depart.z)) < 0.05,
				"win return restores forge depart pos %s (got %s)" % [forge_depart, city.player.position])

	# 中途暂停：取消返回主城保留本局进度；确认返回主城放弃本局奖励并回到出发前位置
	if city != null:
		var altar2: Dictionary = city._point("board")
		city.place_player(altar2.pos.x, altar2.pos.y)
		await _frames(3)
		var altar_depart: Vector3 = city.player.position
		main._on_hub_start_run()
		await _frames(3)
		main.run.meta.persist = false
		var ember_before: int = main.run.meta.ember
		main.run.ember_gained = 12
		main.run.player.level = 5
		main.run.mode = Run.Mode.PAUSE
		await _key(KEY_T)
		await _frames(3)
		_check(main.pause_confirm_action == "city", "pause T opens return-to-city confirm")
		await _key(KEY_ESCAPE)
		await _frames(3)
		_check(main.pause_confirm_action == "" and main.run.mode == Run.Mode.PAUSE and main.run.ember_gained == 12,
			"Esc cancels confirm without forfeiting run")
		await _key(KEY_T)
		await _frames(3)
		await _key(KEY_J)
		await _frames(4)
		city = main.city
		_check(city != null and main.run.mode == Run.Mode.META, "confirm return-to-city enters city")
		_check(main.run.meta.ember == ember_before and main.run.ember_kept == 0 and not main.run.meta.has_crash_run(),
			"mid-run return to city discards run rewards and clears crash snapshot")
		if city != null:
			_check(Vector2(city.player.position.x, city.player.position.z).distance_to(Vector2(altar_depart.x, altar_depart.z)) < 0.05,
				"mid-run return restores altar depart pos %s (got %s)" % [altar_depart, city.player.position])

	# 中途暂停：确认结束游戏放弃本局奖励并回到标题页
	await _frames(20)
	main._on_hub_start_run()
	await _frames(3)
	var ember_before_quit: int = main.run.meta.ember
	main.run.ember_gained = 10
	main.run.mode = Run.Mode.PAUSE
	await _key(KEY_R)
	await _frames(3)
	_check(main.pause_confirm_action == "title", "pause R opens end-game confirm")
	await _key(KEY_J)
	await _frames(4)
	_check(main.city == null and main.run.mode == Run.Mode.TITLE, "confirm end-game returns to title")
	_check(main.run.meta.ember == ember_before_quit and main.run.ember_kept == 0 and not main.run.meta.has_crash_run(),
		"mid-run end-game discards run rewards and clears crash snapshot")

	if failures.is_empty():
		print("PASS hub_city_p6")
		quit(0)
	else:
		print("FAIL hub_city_p6: ", failures.size())
		quit(1)
