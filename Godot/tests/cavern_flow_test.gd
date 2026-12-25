extends SceneTree
## 真实流程：小镇 → 第 1 层大房间 → 打空 → 走过门 → 第 2 层单屏房 → 回小镇。需要窗口。
## Godot --path Godot --resolution 1600x1000 --script res://tests/cavern_flow_test.gd -- <输出目录> [--touch]

const Main = preload("res://Main.tscn")
const Run = preload("res://run.gd")
const Dungeon = preload("res://dungeon.gd")

var game: Node
var out := "user://"
var failed := false


func _initialize() -> void:
	call_deferred("_go")


func _check(ok: bool, text: String) -> void:
	if not ok:
		failed = true
		push_error(text)


func _wait(frames: int) -> void:
	for i in frames:
		await process_frame


## 等到条件成立；超时算失败
func _until(condition: Callable, frames: int, text: String) -> void:
	for i in frames:
		if condition.call():
			return
		await process_frame
	_check(false, text)


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])


func _view_state() -> Array:
	return [root.msaa_3d, root.use_taa, root.content_scale_mode, root.scaling_3d_scale]


func _go() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Use the desktop renderer")
		quit(1)
		return
	preload("res://tests/test_saves.gd").isolate("cavern_flow_%d" % OS.get_process_id())
	for arg in OS.get_cmdline_user_args():
		if not arg.begins_with("--"):
			out = arg
	game = Main.instantiate()
	root.add_child(game)
	await _wait(5)
	var run: Run = game.run
	run.meta.persist = false
	game._return_to_city()
	await _until(func() -> bool: return game.city != null and not game.loading, 900, "Town did not load")
	await _wait(20)
	var town_view := _view_state()
	await _shot("1_town")

	seed(5)
	game._on_city_point("gate", -1)
	await _until(func() -> bool: return run.mode == Run.Mode.PLAY and game.battlefield.cavern != null, 600, "Cavern did not open")
	await _wait(60)
	_check(root.get_camera_3d() != null, "Cavern has no camera")
	_check(root.find_children("*", "WorldEnvironment", true, false).size() == 1, "Town environment is still in the tree")
	await _shot("2_floor1")

	# 屏幕上对准敌人的点，换算回地图应当正好是敌人的位置
	for enemy in run.enemies:
		var back: Vector2 = game.battlefield.to_map(game.battlefield.to_screen(enemy.pos))
		_check(back.distance_to(enemy.pos) < 0.5, "Aim is off by %s" % back.distance_to(enemy.pos))
	# 走近沉睡的敌人：醒来并追过来
	run.player.max_hp = 999.0
	run.player.hp = 999.0
	var target: Run.Enemy = run.enemies[0]
	run.player.pos = target.pos + Vector2(60, 0)
	await _wait(20)
	_check(not target.asleep, "Enemy stayed asleep next to the player")
	await _shot("3_combat")
	for enemy in run.enemies.duplicate():
		run.damage_enemy(enemy, 99999.0, Vector2.RIGHT, false)
	await _until(func() -> bool: return run.dungeon.door_open, 240, "Doors did not open")
	await _wait(60)
	var way := Vector2i.ZERO
	for direction: Vector2i in Dungeon.DIRECTIONS:
		if run.dungeon.neighbor_in(direction) >= 0:
			way = direction
	run.player.pos = run.dungeon.door_bounds(way).get_center() - Vector2(way) * 55.0
	await _wait(40)
	await _shot("4_open_door")
	var room: int = run.dungeon.index
	var keys := {Vector2i.LEFT: KEY_A, Vector2i.RIGHT: KEY_D, Vector2i.UP: KEY_W, Vector2i.DOWN: KEY_S}
	var press := InputEventKey.new()
	press.physical_keycode = keys[way]
	press.keycode = keys[way]
	press.pressed = true
	Input.parse_input_event(press)
	await _until(func() -> bool: return run.dungeon.index != room, 240, "Could not walk through the door")
	var release := press.duplicate()
	release.pressed = false
	Input.parse_input_event(release)
	await _wait(50)
	_check(run.mode != Run.Mode.PLAY or game.battlefield.cavern != null, "Next room has no cavern")
	await _shot("5_next_room")

	run.mode = Run.Mode.PLAY
	run.next_floor()
	await _wait(40)
	_check(game.battlefield.cavern == null and run.dungeon.layout == null, "Floor 2 must stay a classic room")
	_check(game.battlefield.position.length() < 20.0 and game.battlefield.background.visible, "Classic room is offset or hidden")
	await _shot("6_floor2")

	# 再进一次大房间后直接回小镇：视口设置要还原
	run.start(9)
	await _wait(30)
	_check(game.battlefield.cavern != null, "Second run has no cavern")
	game._return_to_city()
	await _until(func() -> bool: return game.city != null and not game.loading, 900, "Town did not come back")
	await _wait(20)
	_check(game.battlefield.cavern == null, "Cavern survived the return to town")
	_check(_view_state() == town_view, "Viewport settings changed: %s -> %s" % [town_view, _view_state()])
	await _shot("7_town_again")
	if not failed:
		print("PASS cavern_flow")
	quit(1 if failed else 0)
