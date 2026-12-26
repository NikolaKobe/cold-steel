extends SceneTree
## 五种蜘蛛的打法、状态和按名额刷怪。
## Godot --headless --path Godot --script res://tests/spider_combat_test.gd

const Run = preload("res://run.gd")
const Data = preload("res://data_registry.gd")

var failures := 0
var run: Run


func _initialize() -> void:
	call_deferred("_test")


func _check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL ", what)


## 空房间里放一只，玩家在它右下方 distance 远
func _duel(id: String, distance: float) -> Run.Enemy:
	run.enemies.clear()
	run.bullets.clear()
	run.hazards.clear()
	var p := run.player
	p.hp = 3.0
	p.invulnerable = 0.0
	p.stealth_time = 0.0
	p.dash_time = 0.0
	p.ailments.clear()
	p.resists.clear()
	p.pos = run.dungeon.center()
	var enemy := run.spawn_enemy(Data.enemy_index(id) as Run.EnemyType, p.pos - Vector2.ONE.normalized() * distance)
	enemy.heading = PI / 4.0
	enemy.facing = SpiderAi.diagonal(enemy.heading)
	enemy.shoot = 0.0
	return enemy


## 只推进怪物、弹体、毒雾和状态；done 返回真就停，返回用了几秒，超时返回 -1
func _until(limit: float, done: Callable) -> float:
	var t := 0.0
	while t < limit:
		run.player.invulnerable = maxf(0.0, run.player.invulnerable - Run.DT)
		run._update_ailments(Run.DT)
		run.update_enemies(Run.DT)
		run._update_bullets(Run.DT)
		run._update_hazards(Run.DT)
		t += Run.DT
		if done.call():
			return t
	return -1.0


func _test() -> void:
	preload("res://tests/test_saves.gd").isolate("spider_combat")
	_check(Data.validate().is_empty(), "数据有错 %s" % [Data.validate()])
	run = Run.new()
	run.meta.persist = false
	_spawns()
	_budgets()
	for seed_value in range(1, 200):                   # 找一间中间够空的
		run.start(seed_value, 1)
		var d := run.dungeon
		if range(-22, 23).all(func(i: int) -> bool: return not d.blocks_circle(d.center() + Vector2.ONE.normalized() * i * 10.0, 24.0)):
			break
	var p := run.player

	# 基础：扑上来咬一口，一次扑击只伤一次
	var basic := _duel("spider_basic", 110.0)
	_check(_until(2.0, func() -> bool: return p.hp < 3.0) > 0.6, "基础蛛要先蓄势再扑中")
	var after := p.hp
	_until(0.5, func() -> bool: return false)
	_check(is_equal_approx(p.hp, after), "一次扑击不能伤两次")
	_check(run.bullets.is_empty(), "基础蛛没有远程")

	# 吐丝：先抛网铺地，踩着才减速、走开就好；再直射一发缠身，一发就定住，然后冲上来咬
	var opened := {"silk_net": 0, "silk": 0}           # 铺网和缠身是两个技能，随机出
	var silk: Run.Enemy
	for k in 40:
		silk = _duel("spider_silk", 200.0)
		_until(2.0, func() -> bool: return not run.bullets.is_empty())
		opened[run.shot_attack(run.bullets[0]).shot] += 1
	_check(opened.silk_net > 8 and opened.silk > 8, "两个技能要随机出 %s" % [opened])
	silk = _duel("spider_silk", 200.0)
	p.resists.rooted = 99.0                            # 缠不了的时候只会铺网
	_check(_until(3.0, func() -> bool: return not run.hazards.is_empty()) > 0.0 and run.hazards[0].fx == "silk_web", "要在地上铺网")
	_until(0.05, func() -> bool: return false)
	_check(p.ailments.has("slowed") and not p.ailments.has("rooted") and run._ailment_drag() < 0.6 and is_equal_approx(p.hp, 3.0), "踩在网上只减速，不掉血")
	silk.shoot = 99.0
	p.pos += Vector2(60, 0)
	_until(0.05, func() -> bool: return false)
	_check(p.ailments.has("slowed"), "网要够大")
	p.pos += Vector2(90, 0)
	_until(0.3, func() -> bool: return false)
	_check(p.ailments.is_empty() and is_equal_approx(run._ailment_drag(), 1.0), "离开网就恢复")
	_check(_until(8.0, func() -> bool: return run.hazards.is_empty()) > 5.0, "网留 6 秒左右")
	silk = _duel("spider_silk", 200.0)
	_check(_until(6.0, func() -> bool: return p.ailments.has("rooted")) > 0.0 and is_zero_approx(run._ailment_drag()), "站着不动会被缠住")
	_check(_until(1.5, func() -> bool: return p.hp < 3.0) > 0.0, "定身期间要来得及冲上来咬")
	_check(not p.ailments.has("rooted"), "挨了咬就松绑")
	p.resists.clear()
	run.afflict("rooted")
	run._start_dash(Vector2.RIGHT)
	_check(not p.ailments.has("rooted"), "闪避要能挣脱")
	run.afflict("rooted")
	_check(not p.ailments.has("rooted"), "刚缠过不能马上再缠")
	p.dash_time = 0.0
	# 最坏情况：六只围着、站着不躲也不闪，也不能一直被定住
	_duel("spider_silk", 200.0)
	for k in 5:
		run.spawn_enemy(Data.enemy_index("spider_silk") as Run.EnemyType, p.pos + Vector2.from_angle(k * 1.2) * 180.0)
	var tally := {"stuck": 0.0, "run": 0.0, "longest": 0.0, "webs": 0, "bites": 0, "hp": 0.0}
	_until(40.0, func() -> bool:
		tally.webs = maxi(tally.webs, run.hazards.filter(func(h) -> bool: return h.fx == "silk_web" and h.age < h.active).size())
		if p.hp < tally.hp:
			tally.bites += 1
		p.hp = 3.0
		tally.hp = p.hp
		tally.run = tally.run + Run.DT if p.ailments.has("rooted") else 0.0
		tally.stuck += Run.DT if p.ailments.has("rooted") else 0.0
		tally.longest = maxf(tally.longest, tally.run)
		return false)
	print("六只织网蛛围 40 秒：定住共 %.1f 秒，最长一次 %.2f 秒，同时最多 %d 张网" % [tally.stuck, tally.longest, tally.webs])
	_check(tally.longest <= 1.6 and tally.stuck < 40.0 * 0.27 and tally.stuck > 3.0, "织网蛛不能把人困死")
	_check(tally.webs <= 4, "网太多了")
	silk = _duel("spider_silk", 60.0)
	silk.shoot = 99.0
	_until(2.5, func() -> bool: return false)
	_check(silk.pos.distance_to(p.pos) > 120.0, "吐丝蛛要慢慢退开，现在离 %.0f" % silk.pos.distance_to(p.pos))
	_check(silk.hp > 0.0 and is_equal_approx(p.hp, 3.0), "没定住时不近身咬")

	# 岩石：正面无效、背后有效、转身慢
	var rock := _duel("spider_rock", 60.0)
	run.damage_enemy(rock, 5.0, -Vector2.ONE * 50.0, false)
	_check(is_equal_approx(rock.hp, rock.max_hp), "岩石蛛正面无效")
	run.damage_enemy(rock, 5.0, Vector2.ONE * 50.0, false)
	_check(rock.hp < rock.max_hp, "岩石蛛背后有效")
	rock.knockback = Vector2.ZERO
	_check(_until(2.0, func() -> bool: return p.hp < 3.0) > 0.7, "岩石蛛要砸得到人")
	rock = _duel("spider_rock", 60.0)
	p.pos = rock.pos - Vector2.ONE.normalized() * 60.0
	var turned := _until(6.0, func() -> bool: return rock.facing.dot(Vector2.ONE) < -1.0)
	_check(turned > 1.4, "岩石蛛转身要慢，现在 %.2f 秒" % turned)

	# 火焰：喷火连续掉血、点着；离开后继续烧
	_duel("spider_fire", 90.0)
	_check(_until(2.0, func() -> bool: return p.ailments.has("burning")) > 0.4, "火焰蛛要点着人")
	_until(1.0, func() -> bool: return false)
	_check(p.hp < 2.8 and p.hp > 1.8, "喷火要持续掉血，剩 %.2f" % p.hp)
	run.enemies.clear()
	var lit := p.hp
	_until(4.0, func() -> bool: return p.ailments.is_empty())
	_check(p.hp < lit and p.ailments.is_empty(), "灼烧要继续掉血，然后熄灭")
	_duel("spider_fire", 90.0)
	_until(4.0, func() -> bool:
		p.invulnerable = 1.0
		return false)
	_check(is_equal_approx(p.hp, 3.0) and p.ailments.is_empty(), "无敌时喷火无效")

	# 毒液：远吐近咬，都中毒；落空的留一滩；死后毒雾
	_duel("spider_venom", 200.0)
	_check(_until(3.0, func() -> bool: return p.ailments.has("poisoned")) > 0.4, "毒液要让人中毒")
	_duel("spider_venom", 40.0)
	_until(1.2, func() -> bool: return p.ailments.has("poisoned"))
	_check(p.ailments.has("poisoned") and run.bullets.is_empty(), "离近了用咬的")
	_duel("spider_venom", 200.0)
	_until(1.5, func() -> bool: return not run.bullets.is_empty())
	p.pos += Vector2(0, 150)
	_check(_until(3.0, func() -> bool: return not run.hazards.is_empty()) > 0.0 and is_equal_approx(p.hp, 3.0) and p.ailments.is_empty(), "躲开的毒液落地成一滩")
	run.enemies.clear()
	p.pos = run.hazards[0].pos
	_until(0.1, func() -> bool: return false)
	_check(p.ailments.has("poisoned"), "踩进毒液滩要中毒")
	var venom := _duel("spider_venom", 50.0)
	run.damage_enemy(venom, 999.0, Vector2.RIGHT, false)
	_check(not p.ailments.has("poisoned"), "刚死时毒囊还没爆")
	_check(_until(1.0, func() -> bool: return p.ailments.has("poisoned")) > 0.3, "死后爆毒雾要中毒")

	# 存档：正在放的招、弹体的来历、身上的状态都留得住
	var saved := _duel("spider_venom", 200.0)
	_until(1.5, func() -> bool: return not run.bullets.is_empty())
	run.afflict("burning")
	var enemy_back := Run.Enemy.from_save_dict(JSON.parse_string(JSON.stringify(saved.to_save_dict())))
	_check(enemy_back.act == saved.act and enemy_back.attack == saved.attack and enemy_back.phase == saved.phase, "招式要能存档")
	var shot_back := Run.Shot.from_save_dict(JSON.parse_string(JSON.stringify(run.bullets[0].to_save_dict(run.enemies, []))), run.enemies, [])
	_check(not run.shot_attack(shot_back).is_empty(), "弹体要能存档")
	var hero_back := Run.Player.new()
	hero_back.from_save_dict(JSON.parse_string(JSON.stringify(p.to_save_dict())), Data.items().size())
	_check(hero_back.ailments.has("burning"), "状态要能存档")
	print("spider_combat_test: %s" % ("通过" if failures == 0 else "%d 处失败" % failures))
	quit(0 if failures == 0 else 1)


## 越靠近 Boss 房名额越多：都在 8～25 之间，紧挨着的到顶，刷出来的怪都站得下
func _budgets() -> void:
	var span := Data.theme_spawn_budget(1)
	var by_step := {}
	var most := 0
	var slowest := 0.0
	for seed_value in range(1, 25):
		run.start(seed_value, 1)
		var d := run.dungeon
		var boss := d.rooms.find_custom(func(r) -> bool: return r.kind == run.Dungeon.Kind.BOSS)
		var steps := d._steps_from(boss)
		var rows := []
		for i in d.rooms.size():
			if not d.rooms[i].kind in [run.Dungeon.Kind.START, run.Dungeon.Kind.FIGHT]:
				continue
			var budget: float = run._spawn_budget(i)
			_check(budget >= span.x and budget <= span.y, "名额 %.1f 超出范围" % budget)
			_check(steps[i] > 1 or budget >= span.y - 1.0, "种子 %d 紧挨 Boss 的房间只有 %.1f" % [seed_value, budget])
			rows.append([steps[i], budget])
			by_step.get_or_add(steps[i], []).append(budget)
			d.rooms[i].spawned = false
			d.rooms[i].cleared = false
			run._enter_room(i, d.center(i))
			most = maxi(most, run.enemies.size())
			for one in run.enemies:
				_check(not d.blocks_circle(one.pos, one.radius), "种子 %d 房 %d 有怪卡在墙里" % [seed_value, i])
				_check(one.pos.distance_to(run.player.pos) >= 170.0, "种子 %d 房 %d 有怪刷在脸上" % [seed_value, i])
				one.asleep = false
			if steps[i] == 1 and seed_value <= 6:
				run.player.hp = 999.0
				var began := Time.get_ticks_usec()
				for k in 60:
					run.update_enemies(Run.DT)
				slowest = maxf(slowest, (Time.get_ticks_usec() - began) / 60000.0)
		for a: Array in rows:
			for b: Array in rows:
				_check(a[0] >= b[0] or a[1] >= b[1], "种子 %d：离 Boss %d 步 %.1f，反而比 %d 步的 %.1f 少" % [seed_value, a[0], a[1], b[0], b[1]])
	var keys := by_step.keys()
	keys.sort()
	print("离 Boss 几步 → 平均名额 ", keys.map(func(k: int) -> String: return "%d步 %.1f" % [k, by_step[k].reduce(func(s: float, v: float) -> float: return s + v, 0.0) / by_step[k].size()]), "；一间最多 ", most, " 只，全醒着每帧 %.2f 毫秒" % slowest)


## 名额：总和不超、尽量用满、有上限的不超上限；五种都出得来，基础蛛最多
func _spawns() -> void:
	var total := {}
	run.start(3, 1)
	var least := INF
	var table := Data.theme_spawns(1)
	for row: Dictionary in table:
		least = minf(least, row.cost)
	for i in 400:
		var budget := 8.0 + i % 18
		var used := 0.0
		var here := {}
		for type in run._pick_spawns(budget):
			used += Data.enemy(type).spawn_cost
			here[type] = int(here.get(type, 0)) + 1
			total[type] = int(total.get(type, 0)) + 1
		_check(used <= budget + 0.001 and used > budget - least - 0.001, "名额 %.1f 用了 %.1f" % [budget, used])
		for row: Dictionary in table:
			_check(int(here.get(row.enemy, 0)) <= roundi(row.max * budget / 8.0), "%s 超过上限" % Data.enemy(row.enemy).name)
	var most := Data.enemy_index("spider_basic")
	for row: Dictionary in table:
		_check(total.has(row.enemy), "%s 从没刷出来" % Data.enemy(row.enemy).name)
		_check(row.enemy == most or total[row.enemy] < total[most], "基础蛛应该最多")
	print("400 间房各刷了 ", total.keys().map(func(k: int) -> String: return "%s %.1f" % [Data.enemy(k).name, total[k] / 400.0]))
