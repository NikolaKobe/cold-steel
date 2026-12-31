extends SceneTree
## 小镇单独运行时的功能面板检查（正式游戏里的流程见 hub_city_p6.gd、hub_city_mobile.gd）：Tab 和按钮能打开六个页签、关得掉、地标按 J 打开对应页签、点亮传承不写真实存档。
## Godot --path Godot --resolution 1600x1000 --script res://tests/town_ui_test.gd -- <截图目录>
var ok := true
var t: Node3D


func _init() -> void:
	_go()


func _check(c: bool, what: String) -> void:
	ok = ok and c
	if not c:
		print("  false: ", what)


func _tick(n := 3) -> void:
	for i in n:
		await physics_frame
	await process_frame


func _tap(a: StringName) -> void:
	Input.action_press(a)
	await _tick()
	Input.action_release(a)
	await _tick(20)


func _shot(n: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await create_timer(0.8).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0] + "/ui_%s.png" % n)


func _saves() -> Array:
	var out := []
	for i in 3:
		out.append(FileAccess.get_md5("user://coldsteel_slot_%d.json" % (i + 1)))
	return out + [FileAccess.get_md5("user://coldsteel_meta.json")]


func _go() -> void:
	await process_frame
	var before := _saves()
	t = (load("res://town/town.tscn") as PackedScene).instantiate()
	root.add_child(t)
	await _tick(20)
	var ui: CanvasLayer = t.ui
	var here: Vector3 = t.player.position
	await _shot("bar")
	_check(ui.bar.visible and not ui.panel.visible, "bar shown at start")
	await _tap(&"hub")
	_check(ui.panel.visible and t.focused == "ui", "Tab opens panel")
	_check(not ui.bar.visible, "bar hidden under panel")
	for i in ui.panel.TABS.size():
		ui.panel._select_tab(i)
		await _tick()
		_check(ui.panel.tab_index == i and not ui.panel._current_items().is_empty(), "tab %d has entries" % i)
	_check(t.player.position.distance_to(here) < 0.1, "hero stays in place")
	await _tap(&"hub")
	_check(not ui.panel.visible and t.focused == "", "Tab closes panel")
	for i in ui.MENU.size():
		(ui.bar.get_child(i + 1) as Button).pressed.emit()
		await _tick(20)
		_check(ui.panel.visible and ui.panel.tab_index == ui.MENU[i][1], "button %s" % ui.MENU[i][0])
		await _shot("tab%d" % ui.MENU[i][1])
		if ui.MENU[i][1] == 1:
			ui.run.meta.ember = 99999
			var sum := func() -> int: return ui.run.meta.levels.values().reduce(func(a: int, b: int) -> int: return a + b, 0)
			var n: int = sum.call()
			for k in ui.panel._current_items().size():
				ui.panel.list_index = k
				ui.panel._activate_current_item()
			print("  legacy levels %d -> %d" % [n, sum.call()])
			_check(sum.call() > n or n > 0, "legacy node can be lit")
		await _tap(&"pause")
		_check(not ui.panel.visible, "Esc closes")
	for p: Dictionary in t.layout.points:
		t.place_player(p.pos.x, p.pos.y)
		await _tick(20)
		_check(t.near_point.get("id", "") == p.id, "near %s" % p.id)
		Input.action_press(&"confirm")               # J 同时是「交互」和「确认」
		await _tap(&"hub_interact")
		Input.action_release(&"confirm")
		await _tick()
		_check(ui.panel.visible and ui.panel.tab_index == (int(p.tab) if p.tab >= 0 else 3), "J opens %s" % p.name)
		if p.id == "gate":
			ui.panel.start_run_requested.emit()
			_check(ui.panel.notice_text != "", "start is refused with a notice")
		await _tap(&"pause")
	# 城镇地图：M 开关、开着时主角不动、点地标直接过去
	t.place_player(2.4, 1.6)
	await _tick(20)
	await _tap(&"hub_map")
	_check(ui.map.visible and not ui.bar.visible, "M opens town map")
	var at: Vector3 = t.player.position
	Input.action_press(&"move_right")
	await _tick(20)
	Input.action_release(&"move_right")
	_check(t.player.position.distance_to(at) < 0.1, "hero waits while map is open")
	await _tap(&"hub")
	_check(not ui.panel.visible, "Tab ignored while map is open")
	var frame := Rect2(ui.map.origin(), ui.map.MAP_SIZE)
	for p: Dictionary in t.layout.points:
		_check(frame.encloses(ui.map.spot(p)) and ui.map.hit(ui.map.to_map(p.pos)) == p.id, "%s on map" % p.name)
	ui.map.hover = "forge"
	await _shot("map")
	await _tap(&"pause")
	_check(not ui.map.visible and t.input_enabled, "Esc closes town map")
	(ui.bar.get_child(-1) as Button).pressed.emit()
	await _tick(20)
	_check(ui.map.visible, "button opens town map")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = ui.map.to_map(t.layout.points[-1].pos)
	root.push_input(click, true)
	await _tick(20)
	_check(not ui.map.visible and t.near_point.get("id", "") == t.layout.points[-1].id, "click travels to %s" % t.layout.points[-1].name)
	var n0: int = t.layout.points.size()
	for i in n0:
		_check(t.travel(1) != "", "travel")
	_check(n0 == 4, "four landmarks")
	preload("res://meta.gd").flush_writes()
	_check(_saves() == before, "real save untouched")
	print("PASS town_ui" if ok else "FAIL town_ui")
	quit(0 if ok else 1)
