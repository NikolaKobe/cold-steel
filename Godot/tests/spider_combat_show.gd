extends SceneTree
## 五种蜘蛛的实战演示：逐种和脚本操作的主角过招，最后打一间按名额随机刷出来的房间。真实规则，只把主角的血调厚。
## Godot --path Godot --resolution 960x640 --fixed-fps 60 --write-movie <出>.avi --script res://tests/spider_combat_show.gd -- [--seed=5] [--from=0] [--to=6]

const Main = preload("res://Main.tscn")
const Run = preload("res://run.gd")
const Data = preload("res://data_registry.gd")
## [标题, 秒数, [[种类, 相对主角的位置]...], 主角怎么动]
const ACTS := [
	["猎杀幼蛛 · 占 0.5 名额：绕着找机会扑", 7.0, [["basic", Vector2(-190, -90)], ["basic", Vector2(-170, 90)], ["basic", Vector2(200, -60)]], "late"],
	["织网蛛 · 占 1 名额：地上铺网减速；缠身弹打中就定住，冲上来咬", 12.0, [["silk", Vector2(210, -110)]], "stand"],
	["岩甲蛛 · 占 2 名额：正面砍不动，要绕到背后", 9.0, [["rock", Vector2(-120, -60)]], "flank"],
	["熔火蛛 · 占 1.5 名额：贴近持续喷火，离开后继续灼烧", 7.0, [["fire", Vector2(180, 90)]], "late"],
	["毒囊蛛 · 占 1 名额：远处吐毒，贴近撕咬，死后爆毒雾", 10.0, [["venom", Vector2(230, -80)]], "late"],
	["按名额随机刷出的一间房", 26.0, [], "fight"]]

var game: Node
var run: Run
var label := Label.new()
var act := -1
var left := 0.0
var clock := 0.0
var seed_value := 5
var going := false
var last := ACTS.size()                                # 只录第几段到第几段之前：--from=0 --to=3


func _initialize() -> void:
	call_deferred("_go")


func _go() -> void:
	preload("res://tests/test_saves.gd").isolate("spider_combat_show")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seed="):
			seed_value = int(arg.trim_prefix("--seed="))
		elif arg.begins_with("--from="):
			act = int(arg.trim_prefix("--from=")) - 1
		elif arg.begins_with("--to="):
			last = int(arg.trim_prefix("--to="))
	game = Main.instantiate()
	root.add_child(game)
	for i in 3:
		await process_frame
	game.set_physics_process(false)
	run = game.run
	run.meta.persist = false
	run.start(seed_value, 1)
	run.ui_confirm_latch = false
	var layer := CanvasLayer.new()
	layer.layer = 120
	root.add_child(layer)
	label.position = Vector2(110, 556)
	label.add_theme_font_size_override("font_size", 20)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 6)
	layer.add_child(label)
	_next()
	going = true


func _next() -> bool:
	act += 1
	if act >= last:
		return false
	var spec: Array = ACTS[act]
	left = spec[1]
	clock = 0.0
	label.text = spec[0]
	run.enemies.clear()
	run.bullets.clear()
	run.hazards.clear()
	run.player.ailments.clear()
	run.player.resists.clear()
	run.player.pos = run.dungeon.center() + Vector2(0, 20)
	run.dungeon.rooms[run.dungeon.index].cleared = true
	if spec[2].is_empty():
		var fights := range(run.dungeon.rooms.size()).filter(func(i: int) -> bool: return run.dungeon.rooms[i].kind == run.Dungeon.Kind.FIGHT)
		fights.sort_custom(func(a: int, b: int) -> bool: return run.dungeon.boss_nearness(a) > run.dungeon.boss_nearness(b))
		var room: int = fights[0]                    # 最靠近 Boss 的那间，怪最多
		run.dungeon.rooms[room].spawned = false
		run.dungeon.rooms[room].cleared = false
		run._enter_room(room, run.dungeon.center(room))
		var names := run.enemies.map(func(e: Run.Enemy) -> String: return Data.enemy(e.type).name)
		var used: float = run.enemies.reduce(func(sum: float, e: Run.Enemy) -> float: return sum + Data.enemy(e.type).spawn_cost, 0.0)
		label.text += "：%d 只，共 %.1f 名额" % [names.size(), used]
		print(label.text, names)
	for one: Array in spec[2]:
		var enemy := run.spawn_enemy(Data.enemy_index("spider_" + one[0]) as Run.EnemyType, run.player.pos + one[1])
		enemy.heading = (-one[1] as Vector2).angle()
		enemy.facing = SpiderAi.diagonal(enemy.heading)
	return true


func _physics_process(dt: float) -> bool:
	if not going:
		return false
	left -= dt
	clock += dt
	var alive := run.enemies.filter(func(e: Run.Enemy) -> bool: return e.hp > 0.0)
	if left <= 0.0:
		return not _next()
	var p := run.player
	p.max_hp = 5.0
	p.hp = maxf(p.hp, 1.5)
	run.mode = Run.Mode.PLAY
	var move := Vector2.ZERO
	var aim := p.pos + Vector2.RIGHT * 50.0
	var hit := false
	var dash := false
	if not alive.is_empty():
		alive.sort_custom(func(a: Run.Enemy, b: Run.Enemy) -> bool: return a.pos.distance_to(p.pos) < b.pos.distance_to(p.pos))
		var foe: Run.Enemy = alive[0]
		var away := foe.pos - p.pos
		aim = foe.pos
		var how: String = ACTS[act][3]
		if how == "flank" or (how == "fight" and foe.id == "spider_rock"):
			var goal := foe.pos - foe.facing * 34.0      # 先硬砍两下正面，再绕背
			if clock < 2.5 and how == "flank":
				hit = away.length() < 60.0
				move = away if away.length() > 50.0 else Vector2.ZERO
			else:
				var behind := foe.facing.dot(-away.normalized()) < -0.3
				hit = behind and away.length() < 60.0
				move = Vector2.ZERO if hit else (goal - p.pos if behind else foe.pos + (away.orthogonal().normalized() * 60.0) - p.pos)
				dash = foe.act == "slam_windup" and foe.act_age > 0.45
		elif how == "stand":
			hit = clock > 9.0 and away.length() < 60.0
		elif how == "fight" or clock > ACTS[act][1] * 0.55:
			hit = away.length() < 58.0
			move = away if away.length() > 46.0 else Vector2.ZERO
			dash = p.ailments.has("rooted") or (foe.act == "breath" and foe.act_age > 0.5)
	run.tick(game.combat_feedback.advance(dt), move.normalized(), aim, hit, false, false, false, false, 0, dash)
	return false
