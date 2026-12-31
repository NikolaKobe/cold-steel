extends SceneTree
## 按键布局界面实机抓帧（PC 与手机）：暂停菜单入口、布局编辑页、调整后的战斗 HUD/触屏按钮。
## xvfb-run -a ... --script res://tests/key_layout_capture.gd -- --out=<目录> [--touch]

const Main = preload("res://Main.tscn")
const Run = preload("res://run.gd")

var game: Node
var out_dir := "user://key_layout_capture"


func _initialize() -> void:
	call_deferred("_go")


func _shot(name: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out_dir.path_join(name + ".png"))
	print("SHOT " + name)


func _go() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out_dir = arg.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(out_dir)
	var mobile := "--touch" in OS.get_cmdline_user_args()
	game = Main.instantiate()
	game.settings_path = "user://test_saves/key_layout_capture/%s.cfg" % ("mobile" if mobile else "pc")
	root.add_child(game)
	for i in 3:
		await process_frame
	game.run.meta.persist = false
	game.run.start(5, 0)
	game.run.ui_confirm_latch = false
	game.run.enemies.clear()
	game.run.dungeon.rooms[game.run.dungeon.index].cleared = true
	game.run.player.pos = game.run.dungeon.center()
	game.set_physics_process(false)
	game.run.mode = Run.Mode.PAUSE
	await _shot(("mobile_" if mobile else "pc_") + "01_pause")
	game._open_layout_editor()
	await _shot(("mobile_" if mobile else "pc_") + "02_layout_default")
	if mobile:
		game.touch.apply_layout({
			"pad": Vector2(150, 430), "atk": Vector2(800, 430), "dash": Vector2(690, 500),
			"charge": Vector2(800, 320), "treasure": Vector2(650, 380),
			"counter": Vector2(690, 230), "pause": Vector2(910, 80),
		})
	else:
		game.pc_treasure_pos = Vector2(650, 210)
		game.pc_counter_pos = Vector2(650, 252)
		game.pc_skill_positions[0] = Vector2(180, 548)
		game.pc_skill_positions[1] = Vector2(420, 548)
		game.pc_skill_positions[2] = Vector2(600, 548)
	await _shot(("mobile_" if mobile else "pc_") + "03_layout_moved")
	game._close_layout_editor(false)
	game.run.mode = Run.Mode.PLAY
	if mobile:
		game.touch.layout_edit_mode = false
		game.touch.ui_mode = false
		game.touch.city_mode = false
		game.touch.clear_frame()
		game.touch.charge_unlocked = true
		game.touch.treasure_owned = true
	await _shot(("mobile_" if mobile else "pc_") + "04_play_hud")
	quit()
