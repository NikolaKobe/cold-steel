extends SceneTree
## 反击实机抓帧：真实 Main 场景里走完整套「蓄力 → 判定体 → 弹反突进 → 收招」，逐帧拍 960x600 画面并打印解析错误/状态。
## xvfb-run -a -s "-screen 0 1280x800x24" Godot --path Godot --fixed-fps 60 --resolution 960x600 --rendering-driver opengl3 --audio-driver Dummy --script res://tests/counter_capture.gd -- --out=<目录>

const Main = preload("res://Main.tscn")
const Run = preload("res://run.gd")
const Data = preload("res://data_registry.gd")

var game: Node
var run: Run
var out_dir := "user://counter_capture"
var aim := Vector2.ZERO
var shots: Array[String] = []


func _initialize() -> void:
	call_deferred("_go")


func _shot(name: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(out_dir.path_join(name + ".png"))
	shots.append(name)
	print("SHOT %s state=%d t=%.2f" % [name, run.player.counter_state, run.player.counter_time])


func _step(pressed := false, held := false) -> float:
	var dt: float = game.combat_feedback.advance(Run.DT)
	run.tick(dt, Vector2.ZERO, aim, false, false, false, false, false, 0,
		false, false, false, false, false, -1, pressed, held)
	await process_frame
	return dt


func _go() -> void:
	preload("res://tests/test_saves.gd").isolate("counter_capture")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out_dir = arg.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(out_dir)
	game = Main.instantiate()
	root.add_child(game)
	for i in 3:
		await process_frame
	print("CAPTURE main ready")
	run = game.run
	run.meta.persist = false
	run.start(5, 0)
	run.ui_confirm_latch = false
	run.enemies.clear()
	run.bullets.clear()
	run.dungeon.rooms[run.dungeon.index].cleared = true
	var center: Vector2 = run.dungeon.center()
	run.player.pos = center
	run.player.max_hp = 100.0
	run.player.hp = 100.0
	run.player.crit = 0.0
	run.player.damage = 1.0
	run.player.invulnerable = 0.0
	for i in 60:
		await physics_frame
	print("CAPTURE warmup done")
	# 选一个世界方向前方 160px 不撞墙的 8 向，再换算成屏幕瞄准点
	var angle := 0.0
	for i in 8:
		var a := float(i) * PI / 4.0
		var d := Vector2.from_angle(run._fan_angle(run.player.pos, a))
		if run.dungeon.move_circle(run.player.pos, run.PLAYER_RADIUS, d * 160.0).distance_to(run.player.pos) > 140.0:
			angle = a
			break
	aim = run.player.pos + Vector2.from_angle(angle) * 240.0
	game.set_physics_process(false)
	print("CAPTURE start counter aim=%s" % str(aim))

	# 1) 按住蓄力 0.7 秒
	await _step(true, true)
	for i in 40:
		await _step(false, true)
	await _shot("01_charge")
	# 2) 松手：前向判定体
	await _step(false, false)
	for i in 5:
		await _step(false, false)
	await _shot("02_guard")
	# 3) 判定体撞到敌人攻击判定 → 弹反突进
	var dir: Vector2 = run.player.counter_dir
	var foe := run.spawn_enemy(Run.EnemyType.WISP, run.player.pos + dir * 46.0)
	foe.max_hp = 500.0
	foe.hp = 500.0
	foe.speed = 0.0
	foe.radius = 16.0
	foe.ai = ""
	foe.contact = 0.0
	foe.phase = 0
	foe.fired = false
	await _step(false, false)
	await _shot("03_parry")
	var hp_before := foe.hp
	var dashed := false
	var shot_mid := false
	var shot_late := false
	for i in 100:
		var dt := await _step(false, false)
		if run.player.counter_state == Run.COUNTER_DASH and not dashed and run.player.counter_time > 0.02:
			dashed = true
		if dashed and not shot_mid and run.player.counter_time > 0.14:
			await _shot("04_dash_a")
			shot_mid = true
		if dashed and not shot_late and run.player.counter_time > 0.34:
			await _shot("05_dash_b")
			shot_late = true
		if run.player.counter_state == Run.COUNTER_NONE and i > 10:
			break
	await _shot("06_after_dash")
	print("CAPTURE_RESULT dash_shots=%s/%s foe_damage=%.1f dash_hits=%d" % [str(shot_mid), str(shot_late), hp_before - foe.hp, run.counter_dash_hits])

	# 4) 按住 1 秒不松：15 帧收招硬直
	for i in 8:
		await _step(false, false)
	await _step(true, true)
	for i in 70:
		await _step(false, true)
		if run.player.counter_state == Run.COUNTER_RECOVERY:
			break
	await _shot("07_recovery")
	for i in 40:
		await _step(false, false)
		if run.player.counter_state == Run.COUNTER_NONE:
			break
	await _shot("08_done")
	print("CAPTURE_DONE shots=%d" % shots.size())
	quit()
