extends SceneTree
## P6 主城交互接入自检：从 Main 进入局外主城，全程用真实按键事件驱动。
## 逐个交互点：站到点上 → J 打开对应页签（面板可见、页签正确、镜头推近并把交互点放到 focus_screen 附近）→ Esc 收回；
## 面板打开时 E 切页签，镜头跟到对应交互点；自由行走时 Q / E 快速移动；回廊之门 J 开局并释放主城；Esc 回标题。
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
		var fs: Vector2 = ir.focus_screen
		_check(sp.distance_to(fs) < 40.0, "%s lands near focus_screen (%s vs %s)" % [pt.id, sp.round(), fs])
		print("point=%s tab=%d screen=%s" % [pt.id, pt.tab, sp.round()])
		await _shot("p6_" + str(pt.id))
		await _key(KEY_ESCAPE)
		await _frames(int(ceil(float(ir.glide) * 60.0)) + 6)
		_check(not main.pc_hub.visible, "%s Esc closes panel" % pt.id)
		_check(city.focused == "", "%s Esc releases focus" % pt.id)
		_check(absf(_cam_dist(city) - float(layout.camera.distance)) < 0.05, "%s camera back to default" % pt.id)
		_check(main.city != null and main.run.mode == Run.Mode.META, "%s Esc stays in city" % pt.id)

	# 面板打开时 E 切到下一个页签，镜头跟到该页签的交互点
	var forge: Dictionary = city._point("forge")
	city.place_player(forge.pos.x, forge.pos.y)
	await _frames(3)
	await _key(KEY_J)
	await _frames(4)
	await _key(KEY_E)
	await _frames(int(ceil(float(ir.glide) * 60.0)) + 6)
	var want := posmod(int(forge.tab) + 1, 6)
	_check(main.pc_hub.tab_index == want, "E switches tab to %d" % want)
	var target := ""
	for pt: Dictionary in layout.points:
		if int(pt.tab) == want:
			target = pt.id
	_check(city.focused == target, "camera follows tab to %s (got %s)" % [target, city.focused])
	await _key(KEY_ESCAPE)
	await _frames(int(ceil(float(ir.glide) * 60.0)) + 6)

	# 自由行走时 Q / E 按 order 快速移动
	var order: Array = ir.order
	var first: Dictionary = city._point(str(order[0]))
	city.place_player(first.pos.x, first.pos.y)
	await _frames(3)
	for i in range(1, order.size()):
		await _key(KEY_E)
		var here := Vector2(city.player.position.x, city.player.position.z)
		_check(here.distance_to(city._point(str(order[i])).pos) < 0.3, "E travels to %s" % order[i])
	await _key(KEY_Q)
	var back := Vector2(city.player.position.x, city.player.position.z)
	_check(back.distance_to(city._point(str(order[order.size() - 2])).pos) < 0.3, "Q travels back")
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
	_check(city != null and city.focused == "altar" and main.pc_hub.visible and main.pc_hub.tab_index == 1, "title T enters city at altar")
	await _key(KEY_ESCAPE)
	await _frames(int(ceil(float(ir.glide) * 60.0)) + 6)

	# 回廊之门：J 直接开局，主城释放
	var gate: Dictionary = city._point("gate")
	city.place_player(gate.pos.x, gate.pos.y)
	await _frames(3)
	await _key(KEY_J)
	await _frames(4)
	_check(main.city == null, "gate frees city")
	_check(main.run.mode == Run.Mode.PLAY, "gate starts run (mode %d)" % main.run.mode)
	_check(main.battlefield.visible, "battlefield visible in run")
	_check(not main.pc_hub.city_mode, "panel leaves city mode")

	if failures.is_empty():
		print("PASS hub_city_p6")
		quit(0)
	else:
		print("FAIL hub_city_p6: ", failures.size())
		quit(1)
