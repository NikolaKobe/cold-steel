extends SceneTree
## 按键布局设置：暂停菜单入口、拖动、边界夹取、保存/读取、重置；PC 改 HUD 按钮，手机改触屏按钮。
## Godot --headless --path Godot --script res://tests/key_layout_test.gd
## Godot --headless --path Godot --script res://tests/key_layout_test.gd -- --touch

const Main = preload("res://Main.tscn")

var failures := 0
var game: Node
var cfg_path := "user://test_saves/key_layout/settings.cfg"


func _initialize() -> void:
	call_deferred("_go")


func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error("FAIL " + message)


func _load_cfg() -> ConfigFile:
	var cfg := ConfigFile.new()
	cfg.load(cfg_path)
	return cfg


func _go() -> void:
	preload("res://tests/test_saves.gd").isolate("key_layout")
	DirAccess.make_dir_recursive_absolute("user://test_saves/key_layout")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(cfg_path))
	game = Main.instantiate()
	game.settings_path = cfg_path
	root.add_child(game)
	await process_frame
	await process_frame
	game.set_physics_process(false)
	if game.touch != null:
		_test_mobile()
	else:
		_test_pc()
	if failures == 0:
		print("PASS key_layout_test: %s layout drag / clamp / persist / reset" % ("mobile" if game.touch != null else "pc"))
	else:
		print("FAILED key_layout_test: %d" % failures)
	quit(1 if failures > 0 else 0)


func _test_pc() -> void:
	var panel: Rect2 = game.PAUSE_PANEL
	var layout_btn: Rect2 = game.PAUSE_LAYOUT_BUTTON
	_check(panel.encloses(layout_btn), "pause panel contains the layout button")
	_check(game._pc_treasure_rect() == Rect2(82, 118, 216, 36), "default treasure button rect")
	_check(game._pc_counter_rect() == Rect2(82, 160, 216, 36), "default counter button rect")
	_check(game._skill_rect(1) == Rect2(422, 552, 116, 40), "default skill slot rect")

	game._open_layout_editor()
	_check(game.layout_editing, "opening layout editor")
	_check(game._layout_hit_test(Vector2(90, 124)) == "treasure", "hit test treasure")

	# 拖动宝物按钮：(20,10) 抓取，移动 (+420,+80)
	var grab := Vector2(102, 128)
	game._layout_editor_pointer({"pos": grab, "held": true, "pressed": true}, false)
	_check(game.layout_drag_id == "treasure", "press grabs treasure")
	var moved_pos := grab + Vector2(420, 80)
	game._layout_editor_pointer({"pos": moved_pos, "held": true, "pressed": false}, false)
	_check(game.pc_treasure_pos == Vector2(502, 198), "drag moves treasure to (502,198): %s" % game.pc_treasure_pos)
	game._layout_editor_pointer({"pos": moved_pos, "held": false, "pressed": false}, false)
	_check(game.layout_drag_id == "", "release ends drag")
	_check(game._pc_treasure_rect().has_point(Vector2(560, 212)), "new treasure hit area works")
	_check(not game._pc_treasure_rect().has_point(Vector2(90, 124)), "old treasure position no longer clickable")
	_check(_load_cfg().get_value("layout_pc", "treasure", Vector2.ZERO) == Vector2(502, 198), "treasure saved to settings.cfg")

	# 边界夹取：拖到屏幕外会被夹回可点范围内
	game._layout_editor_pointer({"pos": Vector2(520, 208), "held": true, "pressed": true}, false)
	game._layout_editor_pointer({"pos": Vector2(6000, -500), "held": true, "pressed": false}, false)
	_check(game.pc_treasure_pos == Vector2(740, 74), "treasure clamped inside screen: %s" % game.pc_treasure_pos)
	game._layout_editor_pointer({"pos": Vector2(6000, -500), "held": false, "pressed": false}, false)

	# 技能槽可单独拖动
	var skill_pos: Vector2 = game._layout_item_pos("skill_1")
	game._layout_editor_pointer({"pos": skill_pos + Vector2(10, 10), "held": true, "pressed": true}, false)
	game._layout_editor_pointer({"pos": Vector2(133, 466), "held": true, "pressed": false}, false)
	game._layout_editor_pointer({"pos": Vector2(133, 466), "held": false, "pressed": false}, false)
	_check(game._skill_rect(1) == Rect2(123, 456, 116, 40), "skill slot 1 moved: %s" % game._skill_rect(1))

	# 重新读取配置：盖回内存里乱改的值
	game.pc_treasure_pos = Vector2(1, 1)
	game.pc_skill_positions[1] = Vector2(2, 2)
	game._load_layout_settings()
	_check(game.pc_treasure_pos == Vector2(740, 74), "load restores saved treasure")
	_check(game._skill_rect(1) == Rect2(123, 456, 116, 40), "load restores saved skill slot")

	# 重置默认
	game._layout_editor_pointer({"pos": game.LAYOUT_RESET_BUTTON.get_center(), "held": true, "pressed": true}, false)
	_check(game.pc_treasure_pos == Vector2(82, 118), "reset restores treasure default")
	_check(game.pc_counter_pos == Vector2(82, 160), "reset restores counter default")
	_check(game._skill_rect(1) == Rect2(422, 552, 116, 40), "reset restores skill default")
	_check(_load_cfg().get_value("layout_pc", "skill_1", Vector2.ZERO) == Vector2(422, 552), "reset saved")
	game._layout_editor_pointer({"pos": game.LAYOUT_RESET_BUTTON.get_center(), "held": false, "pressed": false}, false)

	# 完成关闭；Esc/返回键同样只退出编辑不解除暂停
	game._layout_editor_pointer({"pos": game.LAYOUT_DONE_BUTTON.get_center(), "held": true, "pressed": true}, false)
	_check(not game.layout_editing, "done closes layout editor")
	game._open_layout_editor()
	game._layout_editor_pointer({"pos": Vector2(480, 300), "held": false, "pressed": false}, true)
	_check(not game.layout_editing, "exit key closes layout editor")
	game.run.mode = game.Run.Mode.PAUSE
	_check(game.run.mode == game.Run.Mode.PAUSE, "closing editor keeps the game paused")


func _test_mobile() -> void:
	var touch = game.touch
	_check(game.PAUSE_PANEL.encloses(game.PAUSE_LAYOUT_BUTTON), "pause panel contains layout button")
	var lp0: Dictionary = touch.layout_positions()
	_check(lp0["counter"] == Vector2(732, 278), "default mobile counter center")
	_check(lp0["pad"] == Vector2(148, 446), "default mobile pad center")

	game._open_layout_editor()
	_check(game.layout_editing and touch.layout_edit_mode, "mobile layout editor enabled")
	# 编辑模式下按「反」原位置只进入拖拽，不触发反击
	touch._handle_touch(3, Vector2(732, 278), true)
	_check(touch.layout_held and touch.layout_just_pressed, "layout pointer tracks press")
	_check(not touch.counter_pressed and not touch.counter_held, "editing does not trigger counter")
	var sample: Dictionary = game._layout_pointer_sample(Vector2.ZERO)
	_check(sample["pressed"] and sample["held"], "sample reports press edge")
	game._layout_editor_pointer(sample, false)
	touch.layout_just_pressed = false
	_check(game.layout_drag_id == "counter", "mobile press grabs counter")
	# 拖动到 (300,220)
	touch._handle_drag(3, Vector2(300, 220))
	sample = game._layout_pointer_sample(Vector2.ZERO)
	_check(not sample["pressed"] and sample["held"], "sample reports drag")
	game._layout_editor_pointer(sample, false)
	_check(touch.layout_positions()["counter"] == Vector2(300, 220), "counter follows finger: %s" % touch.layout_positions()["counter"])
	touch._handle_touch(3, Vector2(300, 220), false)
	sample = game._layout_pointer_sample(Vector2.ZERO)
	_check(not sample["held"], "release clears held")
	game._layout_editor_pointer(sample, false)
	_check(_load_cfg().get_value("layout_mobile", "counter", Vector2.ZERO) == Vector2(300, 220), "mobile counter saved")

	# 边界夹取：拖到屏幕外仍留在可点范围内
	game._layout_editor_pointer({"pos": Vector2(300, 220), "held": true, "pressed": true}, false)
	game._layout_editor_pointer({"pos": Vector2(-400, 9999), "held": true, "pressed": false}, false)
	var clamped: Vector2 = touch.layout_positions()["counter"]
	_check(clamped.x >= 8.0 and clamped.y <= 600.0 and clamped.x <= 960.0, "mobile button clamped on screen: %s" % clamped)
	game._layout_editor_pointer({"pos": Vector2(-400, 9999), "held": false, "pressed": false}, false)
	touch.apply_layout({"counter": Vector2(300, 220)})

	# 退出编辑后新位置真的能按到，旧位置不再触发
	game._layout_editor_pointer({"pos": game.LAYOUT_DONE_BUTTON.get_center(), "held": true, "pressed": true}, false)
	_check(not game.layout_editing and not touch.layout_edit_mode, "mobile done closes editor")
	touch.ui_mode = false
	touch.city_mode = false
	touch.clear_frame()
	touch._handle_touch(0, Vector2(300, 220), true)
	_check(touch.counter_pressed, "counter hit area moved to new position")
	touch._handle_touch(0, Vector2(300, 220), false)
	touch.clear_frame()
	touch._handle_touch(0, Vector2(732, 278), true)
	_check(not touch.counter_pressed, "old counter position no longer triggers")
	touch._handle_touch(0, Vector2(732, 278), false)
	touch.clear_frame()

	# 攻击键移动后，主城交互键与快速移动箭头跟着走
	game._open_layout_editor()
	game._layout_set_item_pos("atk", Vector2(400, 300))
	_check(touch.atk_center == Vector2(400, 300), "atk moved")
	_check(touch._travel_prev_pos() == Vector2(324, 184), "travel arrows follow attack key")
	game._layout_editor_pointer({"pos": game.LAYOUT_DONE_BUTTON.get_center(), "held": true, "pressed": true}, false)
	touch.city_mode = true
	touch.city_label = "旅馆"
	touch.clear_frame()
	touch._handle_touch(0, Vector2(400, 300), true)
	_check(touch.interact_pressed, "city interact button moved with attack key")
	touch._handle_touch(0, Vector2(400, 300), false)
	touch.clear_frame()
	touch._handle_touch(0, Vector2(836, 446), true)
	_check(not touch.interact_pressed, "old city interact position no longer works")
	touch._handle_touch(0, Vector2(836, 446), false)
	touch.city_mode = false
	touch.city_label = ""
	touch.clear_frame()

	# 重启读取：把内存布局清空后再读回保存值
	game._open_layout_editor()
	game._layout_set_item_pos("treasure", Vector2(520, 180))
	game._layout_editor_pointer({"pos": game.LAYOUT_DONE_BUTTON.get_center(), "held": true, "pressed": true}, false)
	touch.apply_layout({})
	game._load_layout_settings()
	_check(touch.layout_positions()["treasure"] == Vector2(520, 180), "mobile layout reloaded from cfg")
	_check(touch.atk_center == Vector2(400, 300), "mobile atk layout reloaded from cfg")

	# 重置默认
	game._open_layout_editor()
	game._layout_editor_pointer({"pos": game.LAYOUT_RESET_BUTTON.get_center(), "held": true, "pressed": true}, false)
	var lp1: Dictionary = touch.layout_positions()
	for key: String in ["pad", "atk", "dash", "charge", "treasure", "counter", "pause"]:
		_check(lp1[key] == game._mobile_layout_home(key), "reset restores mobile %s" % key)
	game._layout_editor_pointer({"pos": Vector2(480, 300), "held": false, "pressed": false}, true)
	_check(not game.layout_editing, "exit key closes mobile editor")
