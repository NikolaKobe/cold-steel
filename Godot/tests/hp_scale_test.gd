extends SceneTree
## 50 血制数值回归：主角 100 血池、怪物总伤害 -50%（14~34 → 7~17）、深度成长上限 25、血石通用 BOSS 近战 17、
## 吸血按 100/3 折算、血怒自损 1.84/s 且下限 4.0、事件/血瓶/铁护心与上限。
## Godot --headless --path Godot --script res://tests/hp_scale_test.gd

const Run = preload("res://run.gd")
const Dungeon = preload("res://dungeon.gd")
const Data = preload("res://data_registry.gd")
const DT := 1.0 / 60.0

var _fails := 0


func _check(ok: bool, msg: String) -> void:
	if not ok:
		_fails += 1
		push_error("FAIL: " + msg)


func _fresh() -> Run:
	var run := Run.new()
	run.meta.persist = false
	run.meta.reset_all()
	run.start(3, 1)
	run.enemies.clear()
	run.bullets.clear()
	run.waves.clear()
	run.mode = Run.Mode.PLAY
	run.player.invulnerable = 0.0
	return run


func _initialize() -> void:
	# 1. 口径常量
	_check(is_equal_approx(Run.PLAYER_HP_BASE, 100.0) and is_equal_approx(Run.HEART_POINTS, 34.0)
		and is_equal_approx(Run.PLAYER_HP_HARD_CAP, 334.0) and is_equal_approx(Run.BLOOD_VIAL_HEAL, 34.0)
		and is_equal_approx(Run.PLAYER_HP_SCALE, 100.0 / 3.0), "100 血制常量不对")
	var run := _fresh()
	_check(is_equal_approx(run.player.max_hp, 100.0) and is_equal_approx(run.player.hp, 100.0),
		"新开局应为 100/100（实际 %.1f/%.1f）" % [run.player.hp, run.player.max_hp])

	# 局外「坚盾」每级 +34
	var g2 := Run.new()
	g2.meta.persist = false
	g2.meta.reset_all()
	g2.meta.levels["G2"] = 2
	g2.start(3, 1)
	_check(is_equal_approx(g2.player.max_hp, 100.0 + 34.0 * 2.0) and is_equal_approx(g2.player.hp, g2.player.max_hp),
		"坚盾 2 级应为 168/168（实际 %.1f）" % g2.player.max_hp)

	# 2. 怪物总伤害下降 50% 后的基础接触伤害（7~17 点）
	var expect := {"wisp": 8.0, "charger": 13.0, "caster": 8.0, "boss": 17.0, "corpse": 8.0, "splitter": 8.0,
		"guardian": 17.0, "mini": 7.0, "skeleton": 13.0, "spider_basic": 8.0, "spider_silk": 8.0,
		"spider_rock": 17.0, "spider_fire": 8.0, "spider_venom": 8.0, "spider_reaper": 17.0, "spider_colossus": 17.0}
	for id: String in expect:
		var idx := Data.enemy_index(id)
		_check(idx >= 0, "缺少敌人 %s" % id)
		var def := Data.enemy(idx)
		_check(is_equal_approx(float(def.damage), expect[id]), "%s 基础伤害应为 %.0f，实际 %.2f" % [id, expect[id], float(def.damage)])
		var foe := run.spawn_enemy(idx as Run.EnemyType, run.dungeon.center() + Vector2(60, 0))
		_check(is_equal_approx(foe.damage, expect[id]), "%s 深度 0 实际伤害 %.2f" % [id, foe.damage])
		run.enemies.erase(foe)

	# 3. 深度成长：+12%/层，上限 25
	run.dungeon.depth = 1
	var w1 := run.spawn_enemy(Data.enemy_index("wisp") as Run.EnemyType, run.dungeon.center())
	_check(is_equal_approx(w1.damage, 8.0 * 1.12), "wisp 深度 1 应为 8.96，实际 %.2f" % w1.damage)
	run.enemies.clear()
	run.dungeon.depth = 30
	var w30 := run.spawn_enemy(Data.enemy_index("wisp") as Run.EnemyType, run.dungeon.center())
	_check(is_equal_approx(w30.damage, 25.0), "深度 30 应封顶 25，实际 %.2f" % w30.damage)
	run.enemies.clear()

	# 4. 血石地窟（主题 0 共 3 层，第 3 层才有 BOSS 房）通用 BOSS 近战为 17，不再是旧 1.0
	var stone := Run.new()
	stone.meta.persist = false
	stone.meta.reset_all()
	stone.start(5, 0)
	stone.dungeon.generate(2, stone.rng, true)
	_check(stone.dungeon.theme == 0 and stone.dungeon.has_boss(), "血石地窟第 3 层应刷 BOSS 房")
	var boss_room := -1
	for i in stone.dungeon.rooms.size():
		var r = stone.dungeon.rooms[i]
		if r.kind == Dungeon.Kind.BOSS and not r.lair:
			boss_room = i
			break
	_check(boss_room >= 0, "血石地窟没有 BOSS 房")
	if boss_room >= 0:
		stone.enemies.clear()
		stone._enter_room(boss_room, stone.dungeon.center())
		var boss: Run.Enemy = null
		for e in stone.enemies:
			if e.type == Run.EnemyType.BOSS:
				boss = e
		_check(boss != null, "BOSS 房没刷出通用 BOSS")
		if boss != null:
			_check(is_equal_approx(boss.damage, 17.0), "血石通用 BOSS 近战应为 17，实际 %.2f" % boss.damage)

	# 5. 接触伤害实测：小精灵贴脸一次扣 8 点
	var hit := _fresh()
	var wisp := hit.spawn_enemy(Data.enemy_index("wisp") as Run.EnemyType, hit.player.pos)
	wisp.contact = 0.0
	hit.player.invulnerable = 0.0
	hit.update_enemies(DT)
	_check(is_equal_approx(hit.player.hp, 100.0 - wisp.damage), "小精灵接触应扣 %.0f，实际剩 %.2f" % [wisp.damage, hit.player.hp])

	# 6. 吸血：5% × 伤害 × 100/3（保持旧 3 格血制回血占比）
	var leech := _fresh()
	leech.player.lifesteal = 0.05
	leech.player.hp = 20.0
	var flesh := leech.spawn_enemy(Data.enemy_index("caster") as Run.EnemyType, leech.dungeon.center() + Vector2(60, 0))
	flesh.hp = 100.0
	flesh.max_hp = 100.0
	leech.damage_enemy(flesh, 16.0, Vector2.RIGHT * 80.0, false)
	var expected_heal := 16.0 * 0.05 * Run.PLAYER_HP_SCALE
	_check(is_equal_approx(leech.player.hp, 20.0 + expected_heal),
		"吸血 16 伤害 ×5%% 应回 %.2f，实际回 %.2f" % [expected_heal, leech.player.hp - 20.0])

	# 7. 血怒自损：1.84/s，下限 4.0
	var rage := _fresh()
	rage.player.buff_time = 5.0
	rage.player.hp = 100.0
	for i in 60:
		rage.tick(DT, Vector2.ZERO, rage.player.pos + Vector2(10, 0), false, false, false, false, false, 0)
	var drained := 100.0 - rage.player.hp
	_check(drained > 1.6 and drained < 2.1, "血怒 1 秒应自损约 1.84，实际 %.2f" % drained)
	rage.player.hp = 4.2
	for i in 30:
		rage.tick(DT, Vector2.ZERO, rage.player.pos + Vector2(10, 0), false, false, false, false, false, 0)
	_check(is_equal_approx(rage.player.hp, 4.0), "血怒自损下限应为 4.0，实际 %.2f" % rage.player.hp)

	# 8. 事件：涉及生命的选项都是 ±34
	for ev in Data.events():
		for opt in ev.opts:
			if not is_zero_approx(float(opt.hp)):
				_check(is_equal_approx(absf(float(opt.hp)), 34.0), "事件 %s 生命选项应为 ±34，实际 %.1f" % [ev.id, float(opt.hp)])

	# 9. 铁护心：+34 回满，硬上限 334
	var heart := _fresh()
	heart.player.max_hp = 300.0
	heart.player.hp = 200.0
	heart.apply_item(Data.item_index("iron_heart"))
	_check(is_equal_approx(heart.player.max_hp, 334.0) and is_equal_approx(heart.player.hp, 334.0),
		"铁护心应到 334 并回满（实际 %.1f/%.1f）" % [heart.player.hp, heart.player.max_hp])
	heart.player.max_hp = 100.0
	heart.player.hp = 1.0
	heart.apply_item(Data.item_index("iron_heart"))
	_check(is_equal_approx(heart.player.max_hp, 134.0) and is_equal_approx(heart.player.hp, 134.0),
		"铁护心 100→134 并回满（实际 %.1f/%.1f）" % [heart.player.hp, heart.player.max_hp])

	# 10. 固定弹道伤害同步减半（施法者 8→4，BOSS 弹幕 8→4）
	var caster := _fresh()
	caster.enemies.clear()
	var caster_foe := caster.spawn_enemy(Data.enemy_index("caster") as Run.EnemyType, caster.dungeon.center() + Vector2(180, 0))
	caster_foe.age = 1.7
	caster_foe.telegraph = 0.01
	caster.update_enemies(0.05)
	_check(not caster.bullets.is_empty() and is_equal_approx(caster.bullets[0].damage, 4.0),
		"施法者子弹伤害应降为 4.0（实际 %s）" % (str(caster.bullets[0].damage) if not caster.bullets.is_empty() else "无子弹"))

	if _fails == 0:
		print("PASS hp_scale_test: 100 血池、怪物伤害 7~17、成长上限 25、血石 BOSS 17、吸血折算、血怒自损、事件/铁护心")
	else:
		print("FAIL hp_scale_test: %d failures" % _fails)
	quit(1 if _fails > 0 else 0)