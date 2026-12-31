extends SceneTree
## 打击反馈逐帧截图：真实按键出刀，从命中那一帧起连拍，拼成一张长图，看闪白、顿帧、粒子和震屏。
## Godot --path Godot --fixed-fps 60 --script res://tests/hit_feel_capture.gd -- --out=<目录> [--only=spider_basic,skeleton]

const Main = preload("res://Main.tscn")
const Run = preload("res://run.gd")
const Data = preload("res://data_registry.gd")
## [怪, 地牢主题, 第几招, 从背后打]
const CASES := [
	["spider_basic", 1, 0, false], ["spider_basic", 1, 2, false], ["spider_rock", 1, 1, false], ["spider_rock", 1, 1, true],
	["skeleton", 0, 0, false], ["skeleton", 0, 2, true], ["spider_reaper", 1, 2, false], ["caster", 0, 0, false], ["wisp", 0, 1, false]]
const SHOTS := [0, 1, 2, 3, 4, 6, 8, 11, 15, 20, 28, 40]   # 命中后第几帧拍一张
const CROP := Vector2i(260, 200)

var game: Node
var run: Run
var out_dir := "user://hit_feel"
var only := PackedStringArray()


func _initialize() -> void:
	call_deferred("_go")


func _go() -> void:
	preload("res://tests/test_saves.gd").isolate("hit_feel_capture")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out_dir = arg.trim_prefix("--out=")
		elif arg.begins_with("--only="):
			only = arg.trim_prefix("--only=").split(",")
	DirAccess.make_dir_recursive_absolute(out_dir)
	game = Main.instantiate()
	root.add_child(game)
	for i in 3:
		await process_frame
	run = game.run
	run.meta.persist = false
	for one: Array in CASES:
		if only.is_empty() or one[0] in only:
			await _shoot(one)
	quit()


func _shoot(one: Array) -> void:
	run.start(5, one[1])
	run.ui_confirm_latch = false
	run.enemies.clear()
	run.dungeon.rooms[run.dungeon.index].cleared = true
	run.player.pos = run.dungeon.center() + Vector2(0, 20)
	run.player.crit = 0.0
	run.player.invulnerable = 60.0
	for i in 60:                                       # 等场景建好、镜头停稳
		await physics_frame
	var foe := run.spawn_enemy(Data.enemy_index(one[0]) as Run.EnemyType, run.player.pos + Vector2(46.0, 0.0))
	foe.max_hp = 9999.0
	foe.hp = 9999.0
	foe.speed = 0.0
	foe.facing = Vector2.RIGHT if one[3] else Vector2.LEFT
	for i in 90:                                       # Boss 的骨架要后台读
		foe.pos = run.player.pos + Vector2(46.0, 0.0)
		foe.act = ""
		foe.phase = 0
		foe.facing = Vector2.RIGHT if one[3] else Vector2.LEFT
		await physics_frame
	game.set_physics_process(false)
	var hits := [0]
	var mark := func(_t: RefCounted, _p: Vector2, _d: Vector2, _m: String, _s: bool, _w := 1.0, _c := false, _k := false) -> void: hits[0] += 1
	run.material_hit.connect(mark)
	run.player.aim = 0.0
	run.swing.active = false
	run.start_swing(one[2])
	run.swing.angle = 0.0
	var strip := Image.create(CROP.x * SHOTS.size(), CROP.y, false, Image.FORMAT_RGB8)
	var since := -1
	var stamp := 0.0
	var frozen := 0
	for i in 160:
		var before := run.time
		if since < 0:                                  # 命中前钉住怪，免得走位
			foe.facing = Vector2.RIGHT if one[3] else Vector2.LEFT
		run.tick(game.combat_feedback.advance(Run.DT), Vector2.ZERO, run.player.pos + Vector2(80, 0), false, false, false, false, false, 0)
		if since >= 0 and run.time - before < 0.0001:
			frozen += 1
		if since < 0 and hits[0] > 0:
			since = 0
			stamp = run.time
		await process_frame
		await RenderingServer.frame_post_draw
		if since >= 0:
			var slot := SHOTS.find(since)
			if slot >= 0:
				var shot := root.get_texture().get_image()
				shot.convert(Image.FORMAT_RGB8)
				var zoom := float(shot.get_width()) / 960.0
				var at: Vector2 = (game.battlefield.to_screen(run.player.pos) + game.position + Vector2(24, -14)) * zoom
				var part := Rect2i(Vector2i(at) - CROP / 2, CROP).intersection(Rect2i(Vector2i.ZERO, shot.get_size()))
				strip.blit_rect(shot, part, Vector2i(slot * CROP.x, 0))
			if since >= SHOTS[-1]:
				break
			since += 1
	run.material_hit.disconnect(mark)
	var name_ := "%s_%d%s" % [one[0], one[2], "_back" if one[3] else ""]
	strip.save_png(out_dir.path_join(name_ + ".png"))
	print("%s hits=%d frozen_frames=%d time_at_hit=%.3f" % [name_, hits[0], frozen, stamp])
	game.combat_feedback.clear()
	game.set_physics_process(true)
