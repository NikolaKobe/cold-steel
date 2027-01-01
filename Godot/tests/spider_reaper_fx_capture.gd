extends SceneTree
## 葬刀蛛逐帧图实机抓帧，要开窗口。Boss 按规则自己出招，预警、落脚尘土、落地震波都是游戏画的。
## Godot --path Godot --resolution 1067x600 --fixed-fps 60 --script res://tests/spider_reaper_fx_capture.gd -- --act=leap_scissor --face=1 --out=目录 [--rage] [--every=3] [--from=0] [--count=40]

const Main = preload("res://Main.tscn")
const Data = preload("res://data_registry.gd")
var opt := {"act": "walk", "face": "1", "every": "3", "from": "0", "count": "40"}


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		var kv := arg.trim_prefix("--").split("=")
		opt[kv[0]] = kv[1] if kv.size() > 1 else "1"
	call_deferred("_go")


func _go() -> void:
	preload("res://tests/test_saves.gd").isolate("reaper_fx_%d" % OS.get_process_id())
	seed(7)
	var game := Main.instantiate()
	root.add_child(game)
	for i in 60:
		await process_frame
	var run = game.run
	run.meta.persist = false
	run.start(5, 1)
	run.ui_confirm_latch = false
	run._enter_room(run.dungeon.gate, run.dungeon.center(run.dungeon.gate))
	run.enemies.clear()
	run.rocks.clear()
	run.banner_time = 0.0
	run.dungeon.rooms[run.dungeon.index].cleared = true
	game.set_physics_process(false)
	var mid: Vector2 = run.dungeon.center()
	var boss = run.spawn_enemy(Data.enemy_index("spider_reaper"), mid)
	var spec := ReaperAi.spec_of(boss)
	var way := ReaperAi.to_map(Vector2.from_angle(int(opt.face) * PI / 4.0), spec)
	boss.charge_angle = wrapf(int(opt.face) * PI / 4.0, -PI, PI)
	boss.raged = opt.has("rage")
	var gap := 300.0 if opt.act.contains("leap") else 250.0
	boss.pos = mid - way * gap * 0.5
	run.player.pos = mid + way * gap * 0.5
	var spot: Vector2 = run.player.pos
	var begun := false
	var shot := 0
	var step := 0
	while shot < int(opt.count):
		await physics_frame
		run.mode = run.Mode.PLAY
		run.player.hp = run.player.max_hp
		run.time += 1.0 / 60.0
		step += 1
		if step < 40:
			boss.shoot = 9.0
			continue
		if opt.act == "walk":
			boss.pos += way * 100.0 / 60.0
		elif opt.act == "death":
			boss.hp = 0.0
			boss.death = Data.enemy(boss.type).death_time - (step - 40) / 60.0
		else:
			if not begun:
				begun = true
				for i in spec.attacks.size():
					if opt.act.contains(spec.attacks[i].act): boss.attack = i
				ReaperAi._enter(boss, opt.act)
			if not run.player.held and opt.act != "grab_thrust":
				run.player.pos = spot
				run.player.invulnerable = 1.0
			elif opt.act == "grab_thrust" and not run.player.held:
				run.player.invulnerable = 0.0
			if boss.phase == 1:
				var push := ReaperAi._perform(run, boss, spec, 1.0 / 60.0)   # 跃斩在里面直接改 pos，先算完再加
				boss.pos += push / 60.0
		if step - 40 >= int(opt.from) and (step - 40) % int(opt.every) == 0:
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("%s/%03d.png" % [opt.out, shot])
			shot += 1
	print("SAVED ", opt.act, " ", root.get_texture().get_size())
	quit()
