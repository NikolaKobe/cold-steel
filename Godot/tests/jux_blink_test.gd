extends SceneTree
## 「并列」幻影复读影袭回归测试：魔族闪避触发影袭时幻影按 0.5 秒延迟进入消失阶段，完成影袭后现身并结算 20% 路径伤害。

const Run = preload("res://run.gd")
const Dungeon = preload("res://dungeon.gd")
const Data = preload("res://data_registry.gd")
const JID := "juxtaposition"

var failures := 0


func _initialize() -> void:
	call_deferred("_test")


func _check(condition: bool, description: String) -> void:
	if not condition:
		failures += 1
		push_error(description)


func _test() -> void:
	preload("res://tests/test_saves.gd").isolate("jux_blink")
	Data.reload()
	var gi := Data.treasure_index(JID)
	var run := Run.new()
	run.meta.persist = false
	run.meta.levels = {"M1": 1, "M3": 1, "M4": 1}
	run.start(5252)
	run._start_floor(1)
	run.banner = ""
	run.banner_time = 0.0
	run.enemies.clear()
	run.bullets.clear()
	run.waves.clear()
	run._enter_room(0, Dungeon.CENTER)
	run.enemies.clear()
	run.bullets.clear()
	run.waves.clear()
	run.player.pos = Dungeon.CENTER
	run.player.hp = run.player.max_hp
	run.player.invulnerable = 0.0
	run.player.crit = 0.0
	run.player.branch = Run.BRANCH_DEMON
	run.player.level = 10
	run.player.aim = 0.0
	run.player.move_dir = Vector2.RIGHT
	var enemy := Run.Enemy.new()
	enemy.type = Run.EnemyType.CORPSE
	enemy.pos = run.player.pos + Vector2(110, 0)
	enemy.radius = 12.0
	enemy.hp = 1000.0
	enemy.max_hp = 1000.0
	enemy.speed = 0.0
	enemy.damage = 0.0
	enemy.contact = 0.0
	run.enemies.append(enemy)
	run.apply_treasure(gi)
	# 通过 N 键（treasure_pressed）激活并列
	run.tick(Run.DT, Vector2.ZERO, run.player.pos + Vector2(160, 0), false, false, false, false, false, 0, false, false, false, true)
	run.tick(Run.DT, Vector2.ZERO, run.player.pos + Vector2(160, 0), false, false, false, false, false, 0)
	_check(run.phantom_active, "并列 phantom should be active before the blink test")
	# 魔族闪避：冲刺结束 → 0.5 秒消失 → 影袭路径斩击（主角 30 × 倍率）
	run._start_dash(Vector2.RIGHT)
	var hero_hits: Array[Dictionary] = []
	var phantom_hits: Array[Dictionary] = []
	var hero_blink_frames := 0
	var phantom_hidden_frames := 0
	var hidden_event_after_hero := false
	var phantom_damage_while_hidden := false
	var hero_hit_frame := -1
	var phantom_hit_frame := -1
	var hidden_start_frame := -1
	var hidden_end_frame := -1
	for f in 150:
		var before := enemy.hp
		run.tick(Run.DT, Vector2.ZERO, run.player.pos + Vector2(160, 0), false, false, false, false, false, 0)
		if run.player.blink > 0.0:
			hero_blink_frames += 1
		if run.phantom_hidden:
			phantom_hidden_frames += 1
			if hidden_start_frame < 0:
				hidden_start_frame = f
			hidden_end_frame = f
			if hero_blink_frames > 0:
				hidden_event_after_hero = true
		if enemy.hp < before:
			var ev := {"t": run.time, "dmg": before - enemy.hp, "frame": f}
			if run.last_damage_source == "phantom":
				phantom_hits.append(ev)
				phantom_hit_frame = f
				if run.phantom_hidden:
					phantom_damage_while_hidden = true
			else:
				hero_hits.append(ev)
				if hero_hit_frame < 0:
					hero_hit_frame = f
	_check(hero_blink_frames >= 28 and hero_blink_frames <= 32, "hero blink invisibility should last ~0.5s (30 ticks), got %d" % hero_blink_frames)
	_check(hidden_event_after_hero, "phantom should also go through the blink invisibility phase")
	_check(phantom_hidden_frames >= 28 and phantom_hidden_frames <= 32, "phantom should stay hidden ~0.5s during its 影袭, got %d" % phantom_hidden_frames)
	_check(hidden_start_frame >= 0 and hidden_start_frame >= 20, "phantom hide should start after the 0.5s replay delay (frame %d)" % hidden_start_frame)
	_check(hero_hits.size() == 1, "hero 影袭 should hit the path enemy once, got %d" % hero_hits.size())
	_check(phantom_hits.size() == 1, "phantom 影袭 should also hit the path enemy once, got %d" % phantom_hits.size())
	_check(not phantom_damage_while_hidden, "phantom must not deal 影袭 damage while still hidden")
	_check(not run.phantom_hidden, "phantom must reappear after completing its 影袭")
	if hero_hits.size() == 1 and phantom_hits.size() == 1:
		var hd: float = float(hero_hits[0].dmg)
		var pd: float = float(phantom_hits[0].dmg)
		_check(absf(hd - 30.0 * run.player.damage) < 0.01, "hero 影袭 damage sanity check failed: %.2f" % hd)
		_check(absf(pd - hd * 0.2) < 0.01, "phantom 影袭 damage must be 20%% of hero: hero %.2f phantom %.2f" % [hd, pd])
		var dt: float = float(phantom_hits[0].t) - float(hero_hits[0].t)
		_check(absf(dt - 0.5) < 0.04, "phantom 影袭 should lag hero by 0.5s, got %.3fs" % dt)
		_check(phantom_hit_frame >= hidden_end_frame, "phantom 影袭 hit should land when it reappears (hit f%d, hidden end f%d)" % [phantom_hit_frame, hidden_end_frame])
	_check(run.phantom_slash_time <= 0.34, "phantom slash timer should be within range")
	if failures == 0:
		print("PASS jux_blink_test: phantom replays 影袭 after 0.5s, hides during blink, reappears with 20% path damage")
	else:
		print("FAIL jux_blink_test: %d failures" % failures)
	quit(1 if failures > 0 else 0)
