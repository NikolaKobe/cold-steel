extends SceneTree
## 葬刀蛛的规则测试，不需要 Spine 运行库。Godot --headless --path Godot --script res://tests/spider_reaper_test.gd

const Run = preload("res://run.gd")
const Data = preload("res://data_registry.gd")
const DT := 1.0 / 60.0
var failed := 0
var checks := 0
var hits: Array[float] = []


func _initialize() -> void:
	call_deferred("_go")


func _check(ok: bool, text: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		push_error(text)
		print("失败 ", text)


## 空房间里一只 Boss，主角在它的 (前, 右) 方向 at 像素处；octant 是朝哪个方向
func _arena(at: Vector2, octant := 0, rage := false) -> Run:
	var run := Run.new()
	run.meta.persist = false
	run.start(3, 1)
	run.enemies.clear()
	run.mode = Run.Mode.PLAY
	var boss := run.spawn_enemy(Data.enemy_index("spider_reaper") as Run.EnemyType, run.dungeon.center())
	boss.charge_angle = wrapf(octant * PI / 4.0, -PI, PI)
	boss.raged = rage
	# 规则用例把 Boss 伤害压到 1.0、血池设成 9.0 做自归一化（只验证命中次数与倍率），不依赖 50 血制的全局数值
	boss.damage = 1.0
	run.player.max_hp = 9.0
	run.player.hp = 9.0
	run.player.invulnerable = 0.0
	run.player.pos = boss.pos + ReaperAi.to_map(at.rotated(boss.charge_angle), ReaperAi.spec_of(boss))
	return run


## 从房间中间往哪个方向走这么远还站得下、看得见
func _open_way(length: float) -> int:
	var run := _arena(Vector2.ZERO)
	var from: Vector2 = run.enemies[0].pos
	for octant in 8:
		var at := from + ReaperAi.to_map(Vector2.from_angle(octant * PI / 4.0) * length, ReaperAi.spec_of(run.enemies[0]))
		if not run.dungeon.blocks_circle(at, 26.0) and run.dungeon.sight(from, at, 26.0):
			return octant
	_check(false, "房间里没有 %.0f 像素的空地" % length)
	return 0


func _play(run: Run, act: String, watch: Callable = Callable()) -> void:
	var boss: Run.Enemy = run.enemies[0]
	var spec := ReaperAi.spec_of(boss)
	for i in spec.attacks.size():
		if act.contains(spec.attacks[i].act):
			boss.attack = i
	ReaperAi._enter(boss, act)
	hits.clear()
	var hp := run.player.hp
	for i in 400:
		var age := boss.act_age
		run.player.invulnerable = maxf(0.0, run.player.invulnerable - DT)
		run.update_enemies(DT)
		if run.player.hp < hp - 0.001:
			hits.append(age)
			hp = run.player.hp
		if watch.is_valid():
			watch.call(boss)
		if boss.phase == 0:
			break


func _go() -> void:
	preload("res://tests/test_saves.gd").isolate("spider_reaper_test")
	_check(Data.validate().is_empty(), "数据校验：%s" % str(Data.validate()))
	var spec: Dictionary = Data.enemy_by_id("spider_reaper").reaper
	var unit: float = spec.scale
	# 横剪：前方 180 度都中，背后不中，八个方向一样
	for octant in 8:
		for degrees in [-80, -40, 0, 40, 80]:
			var run := _arena(Vector2.from_angle(deg_to_rad(degrees)) * 36.0 * unit, octant)
			_play(run, "scissor")
			_check(hits.size() == 1, "横剪 朝向 %d 角度 %d 命中 %d 次" % [octant, degrees, hits.size()])
		var behind := _arena(Vector2(-30.0 * unit, 0), octant)
		_play(behind, "scissor")
		_check(hits.is_empty(), "横剪 朝向 %d 打到了背后" % octant)
	# 前刺横扫：右爪刺完向左扫，左爪相反；受击保护让一套最多中一下
	for claw in [["R", -45], ["L", 45]]:
		var side := _arena(Vector2.from_angle(deg_to_rad(claw[1])) * 36.0 * unit)
		side.enemies[0].speed = 0.0
		_play(side, "thrust_sweep_" + claw[0])
		_check(hits.size() == 1, "前刺横扫 %s 自己那侧命中 %s" % [claw[0], str(hits)])
		var front := _arena(Vector2(50.0 * unit, 0))
		_play(front, "thrust_sweep_" + claw[0])
		_check(hits.size() == 1 and hits[0] < ReaperAi.time_of("thrust_sweep_" + claw[0], "hit_off") + 0.02, "前刺 %s 正前方命中 %s" % [claw[0], str(hits)])
	# 跃斩：落地瞬间震荡波即有伤害并震飞；绕到圈外背后则躲开
	var far := _arena(Vector2(45.0 * unit, 0), _open_way(45.0 * unit))
	var start: Vector2 = far.enemies[0].pos
	_play(far, "leap_scissor")
	_check(hits.size() == 1 and hits[0] >= ReaperAi.time_of("leap_scissor", "land") - 0.02, "跃斩命中 %s" % str(hits))
	_check(far.enemies[0].pos.distance_to(start) > (45.0 * unit - spec.leap_short) * spec.depth * 0.9, "跃斩只跳了 %.0f 像素" % far.enemies[0].pos.distance_to(start))
	var dodge := _arena(Vector2(85.0 * unit, 0))
	_play(dodge, "leap_scissor", func(boss: Run.Enemy) -> void:
		if boss.act_age > ReaperAi.time_of("leap_scissor", "leap"): dodge.player.pos = boss.leap_to - (boss.leap_to - boss.leap_from).normalized() * (spec.slam_wave.radius + 45.0))
	_check(hits.is_empty(), "跃斩：退到落点圈外背后还是挨了 %s" % str(hits))
	# 滞空要短，但锁定落点之后仍留得出闪避的时间
	for act: String in ["leap_scissor", "p2_leap_scissor"]:
		var air := ReaperAi.time_of(act, "land") - ReaperAi.time_of(act, "leap")
		var react := ReaperAi.time_of(act, "hit_on") - ReaperAi.time_of(act, "leap") + ReaperAi.LOCK
		_check(air > 0.2 and air < 0.3 and react > 0.35, "%s 滞空 %.2f 秒，锁定后 %.2f 秒出刀" % [act, air, react])
	# 二阶段：快 1.2 倍、带毒
	for act: String in ["scissor", "thrust_sweep_R", "thrust_sweep_L", "leap_scissor"]:
		var fast: float = ReaperAi.move_of(act).seconds / ReaperAi.move_of("p2_" + act).seconds
		_check(absf(fast - 1.2) < 0.01, "%s 二阶段快了 %.3f 倍" % [act, fast])
	var venom := _arena(Vector2(36.0 * unit, 0), 0, true)
	_play(venom, "p2_scissor")
	_check(venom.player.ailments.has("poisoned"), "二阶段横剪没有挂毒")
	var plain := _arena(Vector2(36.0 * unit, 0))
	_play(plain, "scissor")
	_check(not plain.player.ailments.has("poisoned"), "一阶段横剪不该挂毒")
	# 投技：钉住、三连、甩开；躲过就卡住
	var grab := _arena(Vector2(50.0 * unit, 0), 0, true)
	var seen := {}
	_play(grab, "grab_thrust", func(boss: Run.Enemy) -> void:
		seen[boss.act] = true
		if grab.player.held: seen.held = true)
	_check(hits.size() == 4 and seen.has("held") and not seen.has("grab_miss"), "投技命中 %d 下（钉住 1 + 三连）" % hits.size())
	_check(not grab.player.held, "投技放完主角还被钉着")
	_check(is_equal_approx(9.0 - grab.player.hp, 0.25 * 5.0), "投技总伤害 %.2f" % (9.0 - grab.player.hp))
	var miss := _arena(Vector2(50.0 * unit, 0), 0, true)
	var missed := {}
	_play(miss, "grab_thrust", func(boss: Run.Enemy) -> void:
		missed[boss.act] = true
		miss.player.invulnerable = 0.5)
	_check(hits.is_empty() and missed.has("grab_miss"), "闪避无敌时不该被钉住")
	var slain := _arena(Vector2(50.0 * unit, 0), 0, true)
	_play(slain, "grab_thrust", func(boss: Run.Enemy) -> void:
		if boss.act == "grab_hit" and boss.act_age > 0.5: boss.hp = 0.0)
	_check(not slain.player.held, "Boss 死了主角还被钉着")
	# 主角紧贴着墙站，Boss 的身子比这条缝宽，照样要出手
	var cornered := _arena(Vector2(30.0 * unit, 0), _open_way(30.0 * unit))
	var wall := cornered.dungeon.move_circle(cornered.player.pos, 13.0, Vector2(0, 600))
	cornered.player.pos = wall
	var struck := false
	for i in 60 * 12:
		cornered.player.hp = 9.0
		cornered.player.held = false
		cornered.player.pos = wall
		cornered.update_enemies(DT)
		struck = struck or cornered.enemies[0].act != ""
	_check(struck, "主角贴墙站着，Boss 12 秒没出手")
	# 自己打 90 秒：半血转阶段，不出房间。出哪招是随机的，换几个种子各打一场，合起来每招都要出过
	var acts := {}
	var boss: Run.Enemy
	for trial in 4:
		var fight := _arena(Vector2(40.0 * unit, 0), _open_way(40.0 * unit))
		fight.rng.seed = 100 + trial                   # 生成房间用掉多少随机数，不影响这里
		boss = fight.enemies[0]
		for i in 60 * 90:
			if i == 60 * 30:
				boss.hp = boss.max_hp * 0.45
			fight.player.hp = 9.0
			var away := boss.pos.direction_to(fight.player.pos)
			if not fight.player.held:
				fight.player.invulnerable = maxf(0.0, fight.player.invulnerable - DT)
				fight.player.pos = fight.dungeon.move_circle(fight.player.pos, 13.0, (away.orthogonal() + away * (1.0 if i % 600 < 300 else -0.6)) * 2.2)
			fight.update_enemies(DT)
			acts[boss.act] = true
			if not fight.dungeon.bounds().grow(2.0).has_point(boss.pos):
				_check(false, "Boss 出了房间 %s" % boss.pos)
				break
		_check(boss.raged, "半血没转阶段")
	for act: String in ["scissor", "leap_scissor", "phase2_enter", "p2_scissor", "p2_leap_scissor", "grab_thrust"]:
		_check(acts.has(act), "四场里没出过 %s：%s" % [act, str(acts.keys())])
	_check(acts.has("thrust_sweep_L") or acts.has("thrust_sweep_R"), "四场里没出过前刺横扫")
	# 存读档：打到一半的招式从走位重来
	boss.act = "grab_hit"
	boss.phase = 1
	var back := Run.Enemy.from_save_dict(boss.to_save_dict())
	_check(back.act == "" and back.phase == 0 and back.raged, "读档后状态不对")
	_guards_first_floor()
	_hitzones()
	_slam_wave()
	_landings()
	print("葬刀蛛规则：%d 项，失败 %d" % [checks, failed])
	quit(1 if failed else 0)


## 分部位肉质与碰撞材质：镰刀臂 0.05/metal，腿 0.15/metal，头 0.6/chitin，腹 1.3/chitin
func _hitzones() -> void:
	var run := _arena(Vector2.ZERO, 0)
	var boss: Run.Enemy = run.enemies[0]
	var spec := ReaperAi.spec_of(boss)
	var by_id := {}
	for z: Dictionary in spec.hitzones:
		by_id[z.id] = z
	_check(by_id.has("arm") and is_equal_approx(float(by_id.arm.multiplier), 0.05) and by_id.arm.material == "metal", "镰刀臂配置不对")
	_check(by_id.has("leg") and is_equal_approx(float(by_id.leg.multiplier), 0.15) and by_id.leg.material == "metal", "蜘蛛腿配置不对")
	_check(by_id.has("head") and is_equal_approx(float(by_id.head.multiplier), 0.6) and by_id.head.material == "chitin", "头部配置不对")
	_check(by_id.has("abdomen") and is_equal_approx(float(by_id.abdomen.multiplier), 1.3) and by_id.abdomen.material == "flesh", "腹部配置不对")
	# 挥砍四部位：朝东 idle 时直接取 shade.json 的关节位置校验
	var s := float(spec.scale)
	var arm_pt: Vector2 = boss.pos + ReaperAi.to_map(Vector2(28.8, 4.6) * s, spec)
	var leg_pt: Vector2 = boss.pos + ReaperAi.to_map(Vector2(-19.5, 31.0) * s, spec)
	var head_pt: Vector2 = boss.pos + ReaperAi.to_map(Vector2(12.1, 0.7) * s, spec)
	var abd_pt: Vector2 = boss.pos + ReaperAi.to_map(Vector2(-16.1, 1.3) * s, spec)
	var hz_arm := ReaperAi.hit_in_arc(boss, arm_pt + Vector2(35, 0), PI, 60.0, deg_to_rad(50.0))
	var hz_leg := ReaperAi.hit_in_arc(boss, leg_pt + Vector2(0, 35), -PI * 0.5, 60.0, deg_to_rad(50.0))
	var hz_head := ReaperAi.hit_in_arc(boss, head_pt + Vector2(20, 0), PI, 35.0, deg_to_rad(45.0))
	var hz_abd := ReaperAi.hit_in_arc(boss, abd_pt + Vector2(-45, 0), 0.0, 60.0, deg_to_rad(50.0))
	_check(hz_arm.get("id", "") == "arm", "挥砍镰刀尖应命中镰刀臂，实际 %s" % str(hz_arm))
	_check(hz_leg.get("id", "") == "leg", "挥砍外侧腿应命中蜘蛛腿，实际 %s" % str(hz_leg))
	_check(hz_head.get("id", "") == "head", "贴脸砍正前应命中头部，实际 %s" % str(hz_head))
	_check(hz_abd.get("id", "") == "abdomen", "绕后砍背后应命中腹部，实际 %s" % str(hz_abd))
	# 影袭与剑气命中
	var seg_leg := ReaperAi.hit_on_segment(boss, leg_pt + Vector2(-30, 18), leg_pt + Vector2(30, 18), 12.0)
	var seg_abd := ReaperAi.hit_on_segment(boss, abd_pt + Vector2(-80, 0), abd_pt, 12.0)
	_check(seg_leg.get("id", "") == "leg", "影袭掠过腿应命中蜘蛛腿，实际 %s" % str(seg_leg))
	_check(seg_abd.get("id", "") == "abdomen", "影袭从背后刺入应命中腹部，实际 %s" % str(seg_abd))
	var poly := PackedVector2Array([leg_pt + Vector2(-12, 16), leg_pt + Vector2(12, 16), leg_pt + Vector2(12, -16), leg_pt + Vector2(-12, -16)])
	var wave_leg := ReaperAi.hit_in_polygons(boss, [poly], leg_pt + Vector2(0, 40))
	_check(wave_leg.get("id", "") == "leg", "剑气扫到腿应命中蜘蛛腿，实际 %s" % str(wave_leg))
	# 伤害倍率与 material_hit 绑定
	var got_mats: Array[String] = []
	run.material_hit.connect(func(_t, _p, _d, mat_id: String, _stop: bool, _weight: float, _crit: bool, _killed: bool) -> void: got_mats.append(mat_id))
	var expected := [[hz_arm, 0.05, "metal"], [hz_leg, 0.15, "metal"], [hz_head, 0.6, "chitin"], [hz_abd, 1.3, "flesh"]]
	for item in expected:
		var before := boss.hp
		got_mats.clear()
		run.damage_enemy(boss, 100.0, Vector2.RIGHT, false, false, true, item[0])
		_check(is_equal_approx(before - boss.hp, 100.0 * float(item[1])), "%s 倍率伤害应为 %.1f，实际 %.2f" % [item[0].id, 100.0 * float(item[1]), before - boss.hp])
		_check(got_mats == [item[2]], "%s 材质信号应为 %s，实际 %s" % [item[0].id, item[2], str(got_mats)])


## 逐帧图的目录：每帧都解得开，落脚和规则里的落地时刻对得上，关节和图一样多
func _landings() -> void:
	var spec: Dictionary = Data.enemy_by_id("spider_reaper").reaper
	var book := ReaperSprites.book_of(spec.sprites)
	var meta: Dictionary = book.meta
	var moves: Dictionary = Data.boss_shade(spec.poses).moves
	for act: String in Data.spider_boss().moves:
		var root := act.trim_prefix("p2_")
		_check(meta.frames.has(root) and meta.frames[root].size() == 8 and moves.has(act), "%s 缺图或缺关节" % act)
		for view in 8:
			_check(meta.frames[root][view].size() == moves[root].size(), "%s 朝向 %d 图 %d 张、关节 %d 帧" % [act, view, meta.frames[root][view].size(), moves[root].size()])
		if act == root:
			for view in 8:
				var bad := 0
				for row: Array in meta.frames[root][view]:
					var raw: PackedByteArray = book.bytes.slice(int(row[4]), int(row[4]) + int(row[5])).decompress(int(row[2]) * int(row[3]), FileAccess.COMPRESSION_DEFLATE)
					if raw.size() != int(row[2]) * int(row[3]): bad += 1
				_check(bad == 0, "%s 朝向 %d 有 %d 帧解不开" % [root, view, bad])
	for view in 8:
		var legs := {}
		for step: Array in meta.steps.walk[view]: legs[int(step[1])] = true
		_check(meta.steps.walk[view].size() == 6 and legs.size() == 6, "走路一圈六只脚应各落一次，朝向 %d" % view)
	for act: String in ["leap_scissor", "p2_leap_scissor"]:
		var land := ReaperAi.time_of(act, "land")
		var at := ReaperSprites.frame_at(spec.sprites, act, land)
		var down: Array = meta.steps.leap_scissor.filter(func(step: Array) -> bool: return int(step[0]) == at.frame)
		_check(down.size() == 6, "%s 落地那一刻应六只脚同时踩实，实际 %d 只" % [act, down.size()])


## 正常流程里它守在蛛巢第 1 层的下层之门：那间只有它，打死才开门；第 2、3 层没有
func _guards_first_floor() -> void:
	for seed_value in 6:
		var run := Run.new()
		run.meta.persist = false
		run.start(200 + seed_value, 1)
		var maze := run.dungeon
		_check(range(maze.rooms.size()).filter(func(i: int) -> bool: return not maze.rooms[i].guard.is_empty()) == [maze.gate], "守关的只能是门那间")
		var side: Vector2i = maze.rooms[maze.rooms[maze.gate].links[0]].cell - maze.rooms[maze.gate].cell
		run._enter_room(maze.gate, maze.center(maze.gate))
		run.player.pos = maze.door_bounds(side).get_center() - Vector2(side) * 70.0
		run.enemies.clear()                            # 从门口走进来再刷一次，位置才是真的
		maze.rooms[maze.gate].spawned = false
		run._enter_room(maze.gate, run.player.pos)
		_check(run.enemies.size() == 1 and run.enemies[0].id == "spider_reaper", "门那间应当只有葬刀蛛")
		var boss: Run.Enemy = run.enemies[0]
		_check(boss.display_name == "葬刀蛛" and not maze.blocks_circle(boss.pos, boss.radius) and boss.pos.distance_to(run.player.pos) > 300.0, "葬刀蛛站的地方不对 %s" % boss.pos)
		var acted := false
		for i in 60 * 20:                              # 主角站在门口不动，它得走得过来
			run.player.hp = 100.0
			run.tick(DT, Vector2.ZERO, boss.pos, false, false, false, false, false, 0)
			acted = acted or boss.act.contains("scissor") or boss.act.contains("thrust")
		_check(acted, "种子 %d：主角站在门口，葬刀蛛 20 秒没打过来" % (200 + seed_value))
		_check(not maze.door_open and not run._floor_has_gate(), "葬刀蛛还活着，门就开了")
		var back := Run.Dungeon.new()
		_check(back.from_save_dict(JSON.parse_string(JSON.stringify(maze.to_save_dict()))) and back.rooms[back.gate].guard == "spider_reaper" and back.tiles == maze.tiles, "存读档后守关房变了")
		run.damage_enemy(boss, 99999.0, Vector2.RIGHT, false)
		run.player.hp = 100.0
		run.tick(DT, Vector2.ZERO, boss.pos, false, false, false, false, false, 0)
		_check(run._floor_has_gate(), "葬刀蛛死了，下层之门没开")
		for depth in [1, 2]:
			run.dungeon.generate(depth, run.rng, true)
			_check(run.dungeon.rooms.all(func(r) -> bool: return r.guard != "spider_reaper"), "第 %d 层不该有葬刀蛛" % (depth + 1))


func _slam_wave() -> void:
	var wave: Dictionary = Data.enemy(Data.enemy_index("spider_reaper")).reaper.slam_wave
	_check(not wave.is_empty() and float(wave.radius) > 0.0 and float(wave.knock_speed) > 0.0, "slam_wave 配置缺失")
	var r := float(wave.radius)
	# 1. 圈内吃中震荡波并被向外震飞（且产生硬直）
	var hit_run := _arena(Vector2(r * 0.55, 0.0), 0)
	var before_hp := hit_run.player.hp
	var before_pos := hit_run.player.pos
	var knocked := false
	var locked := false
	var downed := false
	var shook := []
	hit_run.camera_shake.connect(func(dir: Vector2, sc: float, dur: float) -> void: shook.append([dir, sc, dur]))
	var boss: Run.Enemy = hit_run.enemies[0]
	boss.phase = 1
	boss.act = "leap_scissor"
	boss.act_age = 0.0
	boss.leap_from = boss.pos
	boss.leap_to = boss.pos
	for i in 120:
		hit_run.tick(DT, Vector2.ZERO, hit_run.player.pos, false, false, false, false, false, 0)
		if hit_run.player.knock.length() > 10.0:
			knocked = true
		if hit_run.player.input_lock > 0.0:
			locked = true
		if hit_run.player.knockdown > 0.0:
			downed = true
		if boss.act == "":
			break
	var moved := hit_run.player.pos.x - before_pos.x
	var dealt := before_hp - hit_run.player.hp
	_check(absf(dealt - 1.5) < 0.001, "正面吃跃斩落地应优先结算横剪 1.5，实际扣血 %.2f" % dealt)
	_check(knocked and locked and downed, "震荡波未触发击飞/硬直/倒地 knocked=%s locked=%s downed=%s" % [knocked, locked, downed])
	_check(not shook.is_empty(), "震荡波未触发屏幕震动")
	_check(moved > 50.0, "震荡波击飞距离不足：%.1f px" % moved)
	_check(not hit_run.dungeon.blocks_circle(hit_run.player.pos, hit_run.PLAYER_RADIUS), "击飞后穿墙")
	# 1b. 背面在震荡波圈内但不在横剪扇形内：只吃震荡波 0.5 并被震飞
	var back_run := _arena(Vector2(-r * 0.55, 0.0), 0)
	var back_hp := back_run.player.hp
	var back_boss: Run.Enemy = back_run.enemies[0]
	back_boss.phase = 1
	back_boss.act = "leap_scissor"
	back_boss.act_age = ReaperAi.time_of("leap_scissor", "land") - DT * 0.5
	back_boss.leap_from = back_boss.pos
	back_boss.leap_to = back_boss.pos
	back_run.tick(DT, Vector2.ZERO, back_run.player.pos, false, false, false, false, false, 0)
	_check(absf((back_hp - back_run.player.hp) - 0.5) < 0.001 and back_run.player.knock.x < -10.0, "背面圈内应结算震荡波 0.5 并向后震飞")
	# 2. 无敌帧可躲过震荡波（不扣血不击飞）
	var ifr := _arena(Vector2(r * 0.5, 0.0), 0)
	var ifr_pos := ifr.player.pos
	var ifr_boss: Run.Enemy = ifr.enemies[0]
	ifr_boss.phase = 1
	ifr_boss.act = "leap_scissor"
	ifr_boss.act_age = ReaperAi.time_of("leap_scissor", "land") - DT * 0.5
	ifr_boss.leap_from = ifr_boss.pos
	ifr_boss.leap_to = ifr_boss.pos
	ifr.player.invulnerable = 0.5
	ifr.tick(DT, Vector2.ZERO, ifr.player.pos, false, false, false, false, false, 0)
	_check(ifr.player.hp == ifr.player.max_hp and ifr.player.knock.is_zero_approx() and ifr.player.pos.distance_to(ifr_pos) < 0.1, "无敌帧没躲过震荡波")
	# 3. 圈外不受影响
	var out_run := _arena(Vector2(r + 45.0, 0.0), 0)
	var out_boss: Run.Enemy = out_run.enemies[0]
	out_boss.phase = 1
	out_boss.act = "leap_scissor"
	out_boss.act_age = ReaperAi.time_of("leap_scissor", "land") - DT * 0.5
	out_boss.leap_from = out_boss.pos
	out_boss.leap_to = out_boss.pos
	out_run.tick(DT, Vector2.ZERO, out_run.player.pos, false, false, false, false, false, 0)
	_check(out_run.player.hp == out_run.player.max_hp and out_run.player.knock.is_zero_approx(), "圈外也被震荡波击中")
	# 4. phase2_enter 咆哮砸地同样震飞，death 砸地不震人
	var p2 := _arena(Vector2(r * 0.5, 0.0), 0, true)
	var p2_boss: Run.Enemy = p2.enemies[0]
	p2_boss.phase = 1
	p2_boss.act = "phase2_enter"
	p2_boss.act_age = ReaperAi.time_of("phase2_enter", "slam") - DT * 0.5
	p2.tick(DT, Vector2.ZERO, p2.player.pos, false, false, false, false, false, 0)
	_check(p2.player.hp < p2.player.max_hp and p2.player.knock.length() > 10.0, "phase2_enter 砸地没震飞主角")
	var die_run := _arena(Vector2(r * 0.5, 0.0), 0)
	var die_boss: Run.Enemy = die_run.enemies[0]
	die_boss.phase = 1
	die_boss.act = "death"
	die_boss.act_age = ReaperAi.time_of("death", "slam") - DT * 0.5
	die_run.tick(DT, Vector2.ZERO, die_run.player.pos, false, false, false, false, false, 0)
	_check(die_run.player.hp == die_run.player.max_hp and die_run.player.knock.is_zero_approx(), "death 砸地不该震伤主角")
