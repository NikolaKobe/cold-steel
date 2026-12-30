extends SceneTree
## 负岳蛛的规则测试，不需要 Spine 运行库。Godot --headless --path Godot --script res://tests/spider_colossus_test.gd

const Run = preload("res://run.gd")
const Data = preload("res://data_registry.gd")
const DT := 1.0 / 60.0

var checks := 0
var failed := 0


func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		push_error(what)
		print("失败 ", what)


func _arena() -> Array:
	var run := Run.new()
	run.meta.persist = false
	run.start(5, 1)
	var room := range(run.dungeon.rooms.size()).filter(func(i: int) -> bool: return run.dungeon.rooms[i].kind == run.Dungeon.Kind.FIGHT)
	run._enter_room(room[0], run.dungeon.center(room[0]))
	run.enemies.clear()
	run.dungeon.rooms[run.dungeon.index].cleared = true
	run.mode = Run.Mode.PLAY
	var boss := run.spawn_enemy(Data.enemy_index("spider_colossus") as Run.EnemyType, run.dungeon.center())
	boss.charge_angle = 0.0
	boss.shoot = 99.0
	run.player.max_hp = 100.0
	run.player.hp = 100.0
	return [run, boss]


## 从 Boss 往哪边走这么远都是空地
func _open_way(run: Run, boss, length: float) -> Vector2:
	for octant in 8:
		var way := Vector2.from_angle(octant * PI / 4.0) * Vector2(1.0, 0.46)
		if run.dungeon.sight(boss.pos, boss.pos + way * length, boss.radius) and not run.dungeon.blocks_circle(boss.pos + way * length, boss.radius):
			return way
	_check(false, "房间里没有 %.0f 像素的空地" % length)
	return Vector2.RIGHT


func _tick(run: Run, times := 1) -> void:
	for i in times:
		run.mode = Run.Mode.PLAY
		run.tick(DT, Vector2.ZERO, run.player.pos + Vector2.RIGHT, false, false, false, false, false, 0, false)


func _far(run: Run, boss) -> void:
	run.player.pos = boss.pos + Vector2(230, 0)


## 打某个部位：直接把判定结果交给受击函数
func _strike(run: Run, boss, part: String, damage: float) -> void:
	for zone: Dictionary in ReaperAi.spec_of(boss).hitzones:
		if zone.id == part:
			run.damage_enemy(boss, damage, Vector2.RIGHT * 60.0, false, false, false, ColossusAi.zone_now(boss, zone, boss.pos))


func _initialize() -> void:
	call_deferred("_go")


func _go() -> void:
	preload("res://tests/test_saves.gd").isolate("spider_colossus_test")
	_armor()
	_rage()
	_attacks()
	_burrow()
	_last_breath()
	_harmless_break()
	_save()
	_bare_speed()
	_brawl()
	_guards_third_floor()
	print("负岳蛛规则：%d 项，失败 %d" % [checks, failed])
	quit(1 if failed > 0 else 0)


func _armor() -> void:
	var a := _arena()
	var run: Run = a[0]
	var boss = a[1]
	_far(run, boss)
	var spec := ReaperAi.spec_of(boss)
	_check(boss.armor.size() == 6 and spec.hitzones.size() == 6, "应当有六个部位")
	for zone: Dictionary in spec.hitzones:
		_check(boss.armor[zone.id] == ColossusAi.armor_full(boss, zone) and ColossusAi.zone_now(boss, zone, boss.pos).material == "stone", "%s 一开始应当是满的石甲" % zone.id)
	var hp: float = boss.hp
	var full: float = boss.armor.arm_r
	_strike(run, boss, "arm_r", full - 1.0)
	_check(boss.hp == hp and boss.phase == 0 and boss.armor.arm_r > 0.0, "石甲没碎前不掉血、不僵直")
	ColossusAi._enter(boss, "rock_throw")
	_strike(run, boss, "arm_r", 5.0)
	_check(boss.act == "stun" and boss.armor.arm_r == 0.0, "打到阈值应当碎掉并打断招式")
	_check(boss.armor.values().filter(func(v: float) -> bool: return v <= 0.0).size() == 1, "只碎打的那一块")
	_check(not run.rocks.size(), "被打断的投石不该扔出来")
	hp = boss.hp
	_strike(run, boss, "arm_r", 10.0)
	_check(is_equal_approx(hp - boss.hp, 10.0 * 0.8 * 1.25), "碎了的部位掉血，僵直里再乘 1.25")
	_strike(run, boss, "head", 20.0)
	_check(boss.armor.head < ColossusAi.armor_full(boss, spec.hitzones[0]) and boss.hp == hp - 10.0, "没碎的部位照旧只磨石头")
	var took := 0.0
	while boss.act == "stun" and took < 7.0:
		_check(boss.armor.arm_r == 0.0, "僵直里不长石头") if fmod(took, 1.0) < DT else null
		_tick(run)
		took += DT
	_check(absf(took - 4.5) < 0.05, "僵直应当是 4.5 秒，实际 %.2f" % took)
	_check(boss.act == "regrow", "僵直完应当重新凝结石头")
	_tick(run, 100)
	_check(boss.act == "regrow" and boss.armor.arm_r == 0.0 and ColossusLook.growth(boss) > 0.5 and ColossusLook.growth(boss) < 1.0, "石头应当慢慢长，长到一半还不算石甲")
	_check(ColossusLook.hardness(boss) == 1.0, "腹部还裹着石头，应当是硬的")
	var shell: float = boss.armor.abdomen
	boss.armor.abdomen = 0.0
	_check(ColossusLook.hardness(boss) == ColossusLook.growth(boss), "腹部结壳时应当跟着一点点变硬")
	boss.armor.abdomen = shell
	_tick(run, 70)
	_check(boss.armor.arm_r == full and boss.armor.head < ColossusAi.armor_full(boss, spec.hitzones[0]), "碎掉的长满，没碎的保留磨损")
	_check(boss.phase == 0, "凝结完应当回到走位")
	_strike(run, boss, "head", 9999.0)
	_tick(run, 60)
	_strike(run, boss, "arm_l", 9999.0)
	took = 1.0
	while boss.act == "stun" and took < 6.0:
		_tick(run)
		took += DT
	_check(absf(took - 4.5) < 0.06, "僵直里再碎一块不重新计时，实际 %.2f" % took)
	_tick(run, 170)
	_check(boss.armor.values().all(func(v: float) -> bool: return v > 0.0), "两块都应当长回来")


func _rage() -> void:
	# 四成血：憋一阵把石头炸开；留在圈里挨炸，走出去没事
	for flee in [false, true]:
		var a := _arena()
		var run: Run = a[0]
		var boss = a[1]
		run.player.pos = boss.pos + Vector2(60, 0)
		boss.hp = boss.max_hp * 0.41
		_tick(run)
		_check(boss.act == "", "高于四成血不该炸")
		boss.hp = boss.max_hp * 0.39
		_tick(run)
		_check(boss.act == "shed" and not boss.raged and boss.armor.head > 0.0, "四成血应当开始憋劲，石头还在")
		_strike(run, boss, "head", 9999.0)
		_check(boss.act == "shed", "憋劲时打碎部位不会打断")
		var spent := 0.0
		while not boss.raged and spent < 4.0:
			run.player.hp = 100.0
			if flee:                                   # 走路就跑得掉
				run.player.pos.x += 148.0 * DT
			_tick(run)
			spent += DT
		_check(absf(spent - 1.9) < 0.05, "留给主角跑的时间应当约 1.9 秒，实际 %.2f" % spent)
		_check((run.player.hp == 100.0) == flee, "炸开时圈里挨炸、圈外没事，剩 %.2f" % run.player.hp)
		_check(boss.armor.values().all(func(v: float) -> bool: return v == 0.0), "炸完身上没有石头")
		_far(run, boss)
		_tick(run, 130)
		_check(boss.phase == 0 and boss.armor.values().all(func(v: float) -> bool: return v == 0.0), "二阶段石头不再长回来")
	var a := _arena()
	var run: Run = a[0]
	var boss = a[1]
	_far(run, boss)
	_strike(run, boss, "head", 9999.0)
	_tick(run, 60)
	boss.hp = boss.max_hp * 0.3
	_tick(run)
	_check(boss.act == "stun", "僵直中掉到四成血，先躺完")
	_tick(run, 211)
	_check(boss.act == "shed", "躺完接着炸石头，不再凝结")


func _attacks() -> void:
	# 冲锋：锁定后换位置不再跟，终点出圈
	var a := _arena()
	var run: Run = a[0]
	var boss = a[1]
	var way := _open_way(run, boss, 260.0)
	run.player.pos = boss.pos + way * 260.0
	var start: Vector2 = boss.pos
	ColossusAi._enter(boss, "charge_windup")
	_tick(run, 23)                                     # 0.35 秒锁定
	var goal: Vector2 = boss.leap_to
	var left := 0.0
	while boss.act == "charge_windup":                 # 锁定后主角一直走，路线不许跟
		run.player.pos += Vector2(way.y, -way.x).normalized() * 0.5
		_tick(run)
		left += DT
	_check(boss.leap_to == goal and left > 0.7, "锁定后落点不该再变，起跑前应当留出 0.7 秒以上，实际 %.2f" % left)
	run.player.pos = start - way * 230.0
	var dash := 0.0
	while boss.act == "charge_run":
		_tick(run)
		dash += DT
	_check(dash < 0.17, "260 像素应当一闪就到，实际 %.2f 秒" % dash)
	_check(run.player.hp == 100.0 and boss.act_age >= ReaperAi.time_of("charge_slam", "slam", ReaperAi.spec_of(boss)), "冲到的同一帧就该震开")
	_check(boss.act == "charge_slam" and boss.pos.distance_to(goal) < 1.0 and goal.distance_to(start + way * 260.0) < 4.0, "冲锋应当停在锁定的地方：起 %s 终 %s 停 %s %s" % [start, goal, boss.pos, boss.act])
	_check(run.player.hp == 100.0, "离开路线不挨打")
	a = _arena()
	run = a[0]
	boss = a[1]
	run.player.pos = boss.pos + way * 260.0
	ColossusAi._enter(boss, "charge_windup")
	_tick(run, 24)
	run.player.pos += Vector2(way.y, -way.x).normalized() * 55.0      # 让开路线，但还在终点圈里
	while boss.act != "charge_slam":
		_tick(run)
	_check(is_equal_approx(run.player.hp, 100.0 - boss.damage * 0.8) or is_equal_approx(run.player.hp, 100.0 - boss.damage * 0.6), "终点震动圈应当伤人，剩 %.2f" % run.player.hp)
	# 冲锋路上撞到只算一次
	a = _arena()
	run = a[0]
	boss = a[1]
	run.player.pos = boss.pos + way * 260.0
	ColossusAi._enter(boss, "charge_windup")
	_tick(run, 24)
	run.player.pos = boss.pos + way * 150.0
	while boss.act != "charge_slam":
		_tick(run)
	_check(is_equal_approx(run.player.hp, 100.0 - boss.damage * 0.6), "冲锋撞人只算一次，剩 %.2f" % run.player.hp)
	# 路上的石头挡不住：找一处中间夹着岩块、两头站得下的地方冲过去
	var through := false
	for i in 4000:
		var from := run.dungeon.bounds().position + Vector2(run.rng.randf(), run.rng.randf()) * run.dungeon.bounds().size
		var to := from + Vector2.from_angle(run.rng.randf() * TAU) * 300.0 * Vector2(1.0, 0.46)
		if run.dungeon.blocks_circle(from, boss.radius) or run.dungeon.blocks_circle(to, boss.radius) or not run.dungeon.bounds().has_point(to) or run.dungeon.sight(from, to, boss.radius):
			continue
		through = true
		boss.pos = from
		run.player.pos = to
		run.player.knock = Vector2.ZERO
		ColossusAi._enter(boss, "charge_windup")
		while boss.act != "charge_slam":
			_tick(run)
		_check(boss.pos.distance_to(to) < 8.0, "应当撞穿路上的石头冲到主角那里，差 %.0f：起 %s 终 %s 主角 %s 停 %s" % [boss.pos.distance_to(to), boss.leap_from, boss.leap_to, to, boss.pos])
		break
	_check(through, "没找到夹着石头的路线")
	# 投石：预警圈走满才落地，走开就没事
	for dodge in [false, true]:
		a = _arena()
		run = a[0]
		boss = a[1]
		run.player.pos = boss.pos + Vector2(230, 0)
		ColossusAi._enter(boss, "rock_throw")
		while run.rocks.is_empty():
			_tick(run)
		_check(run.rocks.size() == 1 and run.rocks[0].thrown and run.rocks[0].lift > 40.0, "应当从头顶扔出一块石头")
		if dodge:
			run.player.pos += Vector2(0, 70)
		_tick(run, 46)
		_check(run.player.hp == 100.0, "石头没落地前不伤人")
		_tick(run, 6)
		_check((run.player.hp == 100.0) == dodge, "落点圈里挨砸、圈外没事")
	# 震地：圈 + 天花板落石
	a = _arena()
	run = a[0]
	boss = a[1]
	run.player.pos = boss.pos + Vector2(200, 0)
	ColossusAi._enter(boss, "quake_leap")
	while run.rocks.is_empty():
		_tick(run)
	_check(run.rocks.size() == 18 and is_equal_approx(run.player.hp, 100.0 - boss.damage * 0.8), "落地震伤并抖下 18 块石头")
	var first := INF
	var fell := 0
	var close := 0
	var seen := {}
	for i in 260:
		run.player.knock = Vector2.ZERO
		_tick(run)
		for rock in run.rocks:
			if rock.wait <= 0.0 and not rock.landed:
				_check(rock.age <= 1.0 + DT, "每块落地前应当只预警 1 秒")
			if rock.landed and not seen.has(rock):
				seen[rock] = true
				fell += 1
				close += 1 if ReaperAi.to_ground(rock.at - run.player.pos, ReaperAi.spec_of(boss)).length() <= 170.0 else 0
				first = minf(first, i * DT)
	_check(close >= 12, "七成石头应当砸在主角身边，实际 %d 块" % close)
	_check(fell == 18 and absf(first - 1.3) < 0.05, "18 块都该落地，第一块在 1.3 秒，实际 %d 块、%.2f 秒" % [fell, first])
	_check(run.rocks.is_empty(), "落完应当清干净")


func _burrow() -> void:
	var a := _arena()
	var run: Run = a[0]
	var boss = a[1]
	boss.raged = true
	for part: String in boss.armor:
		boss.armor[part] = 0.0
	run.player.pos = boss.pos + Vector2(150, 0)
	_enter_burrow_as(run, boss, "burrow_bite")
	var bites := PackedFloat32Array()
	var clock := 0.0
	var hp := run.player.hp
	var hidden := 0
	var peeked := {}
	var came_out := false
	while boss.phase != 0 and clock < 12.0:
		_tick(run)
		clock += DT
		if ColossusAi.buried(boss):
			hidden += 1
			_check(ReaperAi.hit_in_arc(boss, boss.pos, 0.0, 400.0, PI).is_empty(), "在地下不该打得到") if hidden % 20 == 0 else null
		elif boss.act in ColossusAi.PEEK:              # 只探头：围着身子哪边打都只碰得到头和前爪
			for k in 8:
				var from: Vector2 = boss.pos + Vector2.from_angle(k * PI / 4.0) * 90.0
				var got := ReaperAi.hit_in_arc(boss, from, from.angle_to_point(boss.pos), 140.0, 1.2)
				if not got.is_empty():
					peeked[got.id] = true
		elif boss.act == "burrow_out":
			came_out = true
		if run.player.hp < hp:
			hp = run.player.hp
			bites.append(clock)
		run.player.invulnerable = 0.0
		run.hurt_slowdown = 0.0                        # 挨打的慢动作不算进节奏里
	_check(bites.size() == 3, "应当连咬三口，实际 %d" % bites.size())
	if bites.size() == 3:
		_check(absf(bites[1] - bites[0] - 2.0) < 0.03 and absf(bites[2] - bites[1] - 2.0) < 0.03, "每口隔两秒，实际 %s" % str(bites))
	_check(hidden > 60, "两口之间应当在地下")
	_check(not peeked.is_empty() and peeked.keys().all(func(id: String) -> bool: return id == "head" or id.begins_with("arm")), "探头时只该打到头和前爪，实际 %s" % str(peeked.keys()))
	_check(came_out, "咬完三口应当爬出来")
	# 远处：破土跃击
	a = _arena()
	run = a[0]
	boss = a[1]
	boss.raged = true
	run.player.pos = boss.pos + Vector2(330, 0)
	_enter_burrow_as(run, boss, "burrow_leap")
	_check(boss.act == "burrow_leap", "应当能接破土跃击")
	while boss.act_age < ReaperAi.time_of("burrow_leap", "land", ReaperAi.spec_of(boss)) + DT:
		_tick(run)
	_check(boss.pos.distance_to(run.player.pos) < 60.0 or run.player.hp < 100.0, "应当扑到主角身上")
	_check(is_equal_approx(run.player.hp, 100.0 - boss.damage), "落地伤害")
	var spec := ReaperAi.spec_of(boss)
	_check(ReaperAi.time_of("burrow_leap", "land", spec) - ReaperAi.time_of("burrow_leap", "leap", spec) < ReaperAi.time_of("leap_scissor", "land") - ReaperAi.time_of("leap_scissor", "leap"), "应当比葬刀蛛的跃斩快")
	# 近远都保留随机性，不能靠卡身位固定诱导出招
	var near_leaps := _count_burrow_leaps(150.0, 200)
	var far_leaps := _count_burrow_leaps(330.0, 200)
	_check(near_leaps > 0 and near_leaps < 200, "近处遁地不应被卡死为单一招式，跃击 %d/200" % near_leaps)
	_check(far_leaps > 0 and far_leaps < 200, "远处遁地不应被卡死为单一招式，跃击 %d/200" % far_leaps)
	_check(far_leaps > near_leaps, "远处跃击概率应高于近处：近 %d/200，远 %d/200" % [near_leaps, far_leaps])


## 遁地后跳砸带随机性：换种子跑直到抽中目标分支，方便单独测三连咬和跳砸的手感
func _enter_burrow_as(run: Run, boss, want: String) -> void:
	var home: Vector2 = boss.pos
	for try_seed in range(1, 64):
		run.rng.seed = try_seed
		boss.pos = home
		ColossusAi._enter(boss, "burrow_in")
		while boss.act == "burrow_in":
			_tick(run)
		if boss.act == want:
			return
	_check(false, "连续换种子 63 次都没抽到 %s" % want)


func _count_burrow_leaps(dist: float, trials: int) -> int:
	var a := _arena()
	var run: Run = a[0]
	var boss = a[1]
	boss.raged = true
	var home: Vector2 = boss.pos
	run.player.pos = home + Vector2(dist, 0.0)
	run.rng.seed = 42
	var leaps := 0
	for _i in trials:
		boss.pos = home
		ColossusAi._enter(boss, "burrow_in")
		while boss.act == "burrow_in":
			_tick(run)
		if boss.act == "burrow_leap":
			leaps += 1
	return leaps


## 在土里挨致命一击：留一口气，不再接着咬，爬出来站稳才死
func _last_breath() -> void:
	for act in ["burrow_in", "burrow_bite", "burrow_bite_end", "burrow_leap"]:
		var a := _arena()
		var run: Run = a[0]
		var boss = a[1]
		boss.raged = true
		for part: String in boss.armor:
			boss.armor[part] = 0.0
		run.player.pos = boss.pos + Vector2(150, 0)
		var shook := [0, 0]
		run.camera_shake.connect(func(_d: Vector2, _s: float, _t: float) -> void: shook[0] += 1)
		run.ground_rumble.connect(func(_s: float, _t: float) -> void: shook[1] += 1)
		ColossusAi._enter(boss, act)
		boss.chain = 3
		boss.leap_from = boss.pos
		boss.leap_to = boss.pos
		_tick(run, 60 if act != "burrow_in" else 6)
		_strike(run, boss, "head", 99999.0)
		_check(boss.hp == 1.0 and boss.doomed, "%s 时挨致命一击应当留一口气" % act)
		var kills: int = run.kills
		var seen := {}
		var clock := 0.0
		var where := ""
		while boss.hp > 0.0 and clock < 8.0:
			seen[boss.act] = true
			where = boss.act
			_tick(run)
			clock += DT
		_check(boss.hp <= 0.0 and where in ["burrow_out", "burrow_leap"] and not ColossusAi.hidden(boss, "abdomen"), "%s 之后应当爬出来再死，实际死在 %s" % [act, where])
		_check(run.kills == kills + 1, "死亡应当只结算一次")
		_check(act != "burrow_in" or not seen.has("burrow_bite"), "快死了不该再咬")
		_check(shook[0] >= 2 and shook[1] > 20, "%s 应当一路震屏，实际 %s" % [act, str(shook)])


## 石甲碎开只是好看：贴身站着也不掉血
func _harmless_break() -> void:
	for part in ["head", "abdomen", "legs_r", "legs_l", "arm_r", "arm_l"]:
		var a := _arena()
		var run: Run = a[0]
		var boss = a[1]
		run.player.pos = boss.pos + Vector2(30, 20)
		_strike(run, boss, part, 9999.0)
		_check(boss.armor[part] <= 0.0 and boss.act == "stun", "%s 应当碎开并僵直" % part)
		_tick(run, 60)
		_check(run.player.hp == 100.0, "%s 碎开不该伤人，剩 %.2f" % [part, run.player.hp])


func _save() -> void:
	var a := _arena()
	var boss = a[1]
	boss.armor.head = 0.0
	boss.armor.legs_l -= 30.0
	var back = Run.Enemy.from_save_dict(JSON.parse_string(JSON.stringify(boss.to_save_dict())))
	_check(back.armor.head > 0.0 and is_equal_approx(back.armor.legs_l, boss.armor.legs_l), "读档：碎的长好，磨损保留")
	boss.raged = true
	back = Run.Enemy.from_save_dict(JSON.parse_string(JSON.stringify(boss.to_save_dict())))
	_check(back.armor.values().all(func(v: float) -> bool: return v == 0.0), "读档：二阶段没有石甲")


## 蜕壳后：走得和二阶段葬刀蛛一样快，转身一样勤；冲锋快 1.2 倍；破土跃击比葬刀蛛的跃斩快
func _bare_speed() -> void:
	var a := _arena()
	var run: Run = a[0]
	var boss = a[1]
	var spec: Dictionary = ReaperAi.spec_of(boss)
	var reaper: Dictionary = DataRegistry.enemy(DataRegistry.enemy_index("spider_reaper"))
	boss.shoot = 99.0
	run.player.pos = boss.pos + Vector2(400, 0)
	var slow: float = ColossusAi.step(run, boss, Vector2(400, 0), DT).length()
	boss.raged = true
	var fast: float = ColossusAi.step(run, boss, Vector2(400, 0), DT).length()
	_check(absf(fast / slow * DataRegistry.enemy(boss.type).speed - reaper.speed * reaper.reaper.rage_pace) < 0.5, "蜕壳后应当走得和二阶段葬刀蛛一样快")
	var turns := 0
	boss.charge_angle = 0.0
	for i in 30:
		var was: float = boss.charge_angle
		ColossusAi.step(run, boss, Vector2(-400, 1), DT)
		turns += 1 if boss.charge_angle != was else 0
		if turns == 4:
			_check(i <= 20, "蜕壳后转身 180° 应当在三分之一秒内，用了 %d 帧" % i)
			break
	_check(turns == 4, "蜕壳后应当转得过来")
	_check(is_equal_approx(spec.colossus.charge.speed_rage, spec.colossus.charge.speed * 1.2), "蜕壳后冲锋快 1.2 倍")
	var out: float = ReaperAi.time_of("burrow_leap", "land", spec) - ReaperAi.time_of("burrow_leap", "leap", spec)
	var cut: float = ReaperAi.time_of("p2_leap_scissor", "land", reaper.reaper) - ReaperAi.time_of("p2_leap_scissor", "leap", reaper.reaper)
	_check(out < cut * 0.75, "破土跃击滞空 %.2f 秒，应当明显比葬刀蛛的 %.2f 秒短" % [out, cut])


## 放开打 60 秒：每个招都用过，不卡墙、不报错
func _brawl() -> void:
	var a := _arena()
	var run: Run = a[0]
	var boss = a[1]
	boss.shoot = 0.5
	var used := {}
	for i in 3600:
		run.player.hp = 100.0
		var way: Vector2 = Vector2.from_angle(i * 0.004)
		run.mode = Run.Mode.PLAY
		run.tick(DT, way, boss.pos, false, false, false, false, false, 0, false)
		if boss.act != "":
			used[boss.act] = true
		if i == 1800:
			boss.hp = boss.max_hp * 0.39
		_check(not run.dungeon.blocks_circle(boss.pos, boss.radius * 0.5), "卡进墙里 %s %s" % [boss.act, boss.pos]) if i % 30 == 0 and boss.act != "charge_run" else null
	for act in ["charge_slam", "rock_throw", "quake_leap", "shed", "burrow_in"]:
		_check(used.has(act), "一分钟里没用过 %s" % act)


## 蛛巢第三层：下层之门那间由它守着，打死才开门
func _guards_third_floor() -> void:
	for seed_value in 6:
		var run := Run.new()
		run.meta.persist = false
		run.start(300 + seed_value, 1)
		run._start_floor(2)
		var maze := run.dungeon
		_check(range(maze.rooms.size()).filter(func(i: int) -> bool: return not maze.rooms[i].guard.is_empty()) == [maze.gate], "第三层守关的只能是门那间")
		var side: Vector2i = maze.rooms[maze.rooms[maze.gate].links[0]].cell - maze.rooms[maze.gate].cell
		run._enter_room(maze.gate, maze.center(maze.gate))
		run.player.pos = maze.door_bounds(side).get_center() - Vector2(side) * 70.0
		run.enemies.clear()                            # 从门口走进来再刷一次，位置才是真的
		maze.rooms[maze.gate].spawned = false
		run._enter_room(maze.gate, run.player.pos)
		_check(run.enemies.size() == 1 and run.enemies[0].id == "spider_colossus", "第三层门那间应当只有负岳蛛")
		var boss: Run.Enemy = run.enemies[0]
		_check(boss.display_name == "负岳蛛" and not maze.blocks_circle(boss.pos, boss.radius) and boss.pos.distance_to(run.player.pos) > 300.0, "负岳蛛站的地方不对 %s" % boss.pos)
		_check(boss.pos == maze.center(), "负岳蛛应当守在房间正中")
		_check(boss.max_hp > float(Data.enemy(boss.type).hp) * 1.5 and is_equal_approx(boss.armor.head, ColossusAi.armor_full(boss, ReaperAi.spec_of(boss).hitzones[0])), "血量和石甲没跟着层数涨")
		var hurt := false
		for i in 60 * 15:                              # 主角站在门口不动，它得打得过来
			var before: float = 3.0
			run.player.hp = before
			run.tick(DT, Vector2.ZERO, boss.pos, false, false, false, false, false, 0)
			hurt = hurt or run.player.hp < before
			if not maze.bounds().grow(2.0).has_point(boss.pos):
				_check(false, "负岳蛛出了房间 %s" % boss.pos)
				break
		_check(hurt, "种子 %d：主角站在门口，负岳蛛 15 秒没打到" % (300 + seed_value))
		_check(not maze.door_open and not run._floor_has_gate(), "负岳蛛还活着，门就开了")
		var back := Run.Dungeon.new()
		_check(back.from_save_dict(JSON.parse_string(JSON.stringify(maze.to_save_dict()))) and back.rooms[back.gate].guard == "spider_colossus" and back.tiles == maze.tiles, "存读档后守关房变了")
		for i in 60 * 20:                              # 在土里挨致命一击要爬出来才死，所以一直打到它倒下
			if boss.hp <= 0.0:
				break
			run.damage_enemy(boss, 99999.0, Vector2.RIGHT, false)
			run.player.hp = 3.0
			run.tick(DT, Vector2.ZERO, boss.pos, false, false, false, false, false, 0)
		run.tick(DT, Vector2.ZERO, boss.pos, false, false, false, false, false, 0)
		_check(boss.hp <= 0.0 and run._floor_has_gate(), "负岳蛛死了，下层之门没开")
