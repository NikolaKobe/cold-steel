extends SceneTree
## 「并列」宝物回归测试：按 N 激活 10 秒、在同位置生成、移动/攻击按 0.5 秒前复读、伤害为主角 20%、到期消散。

const Run = preload("res://run.gd")
const Dungeon = preload("res://dungeon.gd")
const Data = preload("res://data_registry.gd")
const Battlefield = preload("res://battlefield.gd")
const CombatFeedback = preload("res://combat_feedback.gd")
const JID := "juxtaposition"

var failures := 0


func _initialize() -> void:
	call_deferred("_test")


func _check(condition: bool, description: String) -> void:
	if not condition:
		failures += 1
		push_error(description)


func _step(run: Run, movement := Vector2.ZERO, aim_point := Vector2(600, 300), attack := false,
		treasure := false) -> void:
	run.tick(Run.DT, movement, aim_point, attack, false, false, false, false, 0, false, false, false, treasure)


func _make_run(seed_value: int) -> Run:
	var run := Run.new()
	run.meta.persist = false
	run.start(seed_value, 0)
	run._start_floor(1)
	run.banner = ""
	run.banner_time = 0.0
	run.enemies.clear()
	run.bullets.clear()
	run.waves.clear()
	run.player.pos = Dungeon.CENTER
	run.player.hp = run.player.max_hp
	run.player.invulnerable = 0.0
	run.player.crit = 0.0
	run._enter_room(0, Dungeon.CENTER)
	run.enemies.clear()
	run.bullets.clear()
	run.waves.clear()
	run.player.pos = Dungeon.CENTER
	run.player.aim = 0.0
	run.player.move_dir = Vector2.RIGHT
	return run


func _test() -> void:
	preload("res://tests/test_saves.gd").isolate("jux_phantom")
	Data.reload()
	_check(Data.validate().is_empty(), "Data.validate must be clean with 2 treasures")
	var gi := Data.treasure_index(JID)
	_check(gi == 1, "juxtaposition treasure should be index 1")
	var data := Data.treasure_by_id(JID)
	_check(str(data.name) == "并列" and not bool(data.passive) and is_equal_approx(float(data.delay), 0.5)
		and is_equal_approx(float(data.active_duration), 10.0) and is_equal_approx(float(data.cooldown), 30.0),
		"并列 must be an active treasure: 10s duration / 30s cooldown / 0.5s replay delay")

	# --- A. 未按 N 不生成幻影；按 N 后才激活 10 秒，并且移动按 0.5 秒前轨迹而不是贴在主角身上 ---
	var run := _make_run(4242)
	run.apply_treasure(gi)
	_check(run.has_treasure(JID), "apply_treasure should grant 并列")
	_check(is_equal_approx(run.phantom_delay(), 0.5), "phantom_delay should read 0.5s from treasures.json")
	for i in 10:
		_step(run, Vector2.ZERO, run.player.pos + Vector2(160, 0), false, false)
	_check(not run.phantom_active, "并列 must stay inactive until activated with N")
	_check(run.player.jux_time <= 0.0, "jux_time should be 0 before activation")
	var start_pos := run.player.pos
	_step(run, Vector2.ZERO, run.player.pos + Vector2(160, 0), false, true)
	_check(run.player.jux_time > 9.9 and run.player.jux_time <= 10.0, "N should activate 并列 for 10s, got %.2f" % run.player.jux_time)
	_check(absf(run.treasure_cooldown(JID) - 30.0) < 0.1, "N should start the 30s cooldown")
	_step(run, Vector2.ZERO, run.player.pos + Vector2(160, 0), false, false)
	_check(run.phantom_active, "phantom should appear right after activation")
	_check(run.phantom_pos.distance_to(run.player.pos) < 0.5, "phantom must spawn at hero position")
	# 主角向右移动 0.75 秒：前 0.5 秒幻影留在生成点，之后沿主角的轨迹向右移动（不黏在主角身上）
	var active_ticks := 1
	for i in 45:
		_step(run, Vector2.RIGHT, run.player.pos + Vector2(160, 0), false, false)
		active_ticks += 1
	_check(run.player.pos.x > start_pos.x + 90.0, "hero should have moved right, dx=%.1f" % (run.player.pos.x - start_pos.x))
	_check(run.phantom_pos.x > start_pos.x + 15.0, "phantom should walk the same path after the 0.5s delay, dx=%.1f" % (run.phantom_pos.x - start_pos.x))
	_check(run.phantom_pos.x < run.player.pos.x - 25.0, "phantom should trail 0.5s behind, not stick to hero (hero %.1f phantom %.1f)" % [run.player.pos.x, run.phantom_pos.x])
	# 主角停下再走 0.6 秒：幻影沿轨迹走到主角停下的位置后停住
	for i in 36:
		_step(run, Vector2.ZERO, run.player.pos + Vector2(160, 0), false, false)
		active_ticks += 1
	_check(run.phantom_pos.distance_to(run.player.pos) < 1.0, "phantom should settle at hero's stop position after 0.5s delay")
	# 持续时间 10 秒：从激活起约 600 tick 后自动消散
	var guard := 0
	while run.player.jux_time > 0.0 and guard < 700:
		_step(run, Vector2.ZERO, run.player.pos + Vector2(160, 0), false, false)
		guard += 1
		active_ticks += 1
	_check(active_ticks >= 598 and active_ticks <= 602, "并列 should last ~600 ticks (10s) after activation, got %d" % active_ticks)
	_check(run.player.jux_time <= 0.0, "jux_time should reach zero after 10s")
	_check(not run.phantom_active, "phantom must disappear when 并列 expires")
	_check(run.treasure_cooldown(JID) > 19.5 and run.treasure_cooldown(JID) <= 20.5,
		"30s cooldown should still have ~20s left when the 10s duration ends, got %.2f" % run.treasure_cooldown(JID))
	_check(run.has_treasure(JID), "treasure ownership persists after it expires")
	# 冷却未好时按 N 不能重新激活
	_step(run, Vector2.ZERO, run.player.pos + Vector2(160, 0), false, true)
	_step(run, Vector2.ZERO, run.player.pos + Vector2(160, 0), false, false)
	_check(run.player.jux_time <= 0.0 and not run.phantom_active, "N must not reactivate 并列 while the 30s cooldown is running")
	var cd_guard := 0
	while run.treasure_cooldown(JID) > 0.0 and cd_guard < 1500:
		_step(run, Vector2.ZERO, run.player.pos + Vector2(160, 0), false, false)
		cd_guard += 1
	_check(cd_guard >= 1198 and cd_guard <= 1202, "remaining cooldown after 10s active should be ~1200 ticks (20s), got %d" % cd_guard)
	_check(run.treasure_cooldown(JID) <= 0.001, "30s cooldown should finish after the remaining 20s")
	_step(run, Vector2.ZERO, run.player.pos + Vector2(160, 0), false, true)
	_step(run, Vector2.ZERO, run.player.pos + Vector2(160, 0), false, false)
	_check(run.player.jux_time > 9.9 and run.phantom_active, "并列 should be activatable again after the 30s cooldown")

	# --- B. 0.5 秒前攻击复读 + 20% 伤害 ---
	var run2 := _make_run(4343)
	var enemy := Run.Enemy.new()
	enemy.type = Run.EnemyType.CORPSE
	enemy.pos = run2.player.pos + Vector2(44, 0)
	enemy.radius = 12.0
	enemy.hp = 1000.0
	enemy.max_hp = 1000.0
	enemy.speed = 0.0
	enemy.damage = 0.0
	enemy.contact = 0.0
	run2.enemies.append(enemy)
	run2.apply_treasure(gi)
	run2._try_use_treasure(run2.player.pos + Vector2(160, 0))
	var hero_hits: Array[Dictionary] = []
	var phantom_hits: Array[Dictionary] = []
	for f in 110:
		var attack := f == 2
		var before := enemy.hp
		_step(run2, Vector2.ZERO, run2.player.pos + Vector2(160, 0), attack, false)
		if enemy.hp < before:
			var ev := {"t": run2.time, "dmg": before - enemy.hp}
			if run2.last_damage_source == "phantom":
				phantom_hits.append(ev)
			else:
				hero_hits.append(ev)
	_check(hero_hits.size() == 1, "hero single swing should hit once, got %d" % hero_hits.size())
	_check(phantom_hits.size() == 1, "phantom should replay the attack once, got %d" % phantom_hits.size())
	if hero_hits.size() == 1 and phantom_hits.size() == 1:
		var hd: float = float(hero_hits[0].dmg)
		var pd: float = float(phantom_hits[0].dmg)
		_check(absf(hd - 16.0) < 0.01, "hero hit damage sanity check failed: %.2f" % hd)
		_check(absf(pd - hd * 0.2) < 0.01, "phantom damage must be 20%% of hero: hero %.2f phantom %.2f" % [hd, pd])
		var dt: float = float(phantom_hits[0].t) - float(hero_hits[0].t)
		_check(absf(dt - 0.5) < 0.04, "phantom replay should lag hero by 0.5s, got %.3fs" % dt)

	# --- C. 宝物只能存在一个：拥有新的会顶掉旧的（连同冷却与生效状态） ---
	var slot := _make_run(4545)
	slot.apply_treasure(0)
	_check(slot.has_treasure(Run.TREASURE_SMOKE), "slot test: should own smoke first")
	slot.apply_treasure(gi)
	_check(slot.has_treasure(JID) and not slot.has_treasure(Run.TREASURE_SMOKE),
		"acquiring 并列 must replace the previously owned smoke treasure")
	_check(slot.player.treasures.size() == 1, "only one treasure may be owned at a time")
	_check(slot.player.treasure_cds.is_empty(), "replacing a treasure must clear the old treasure's cooldown")
	slot._try_use_treasure(slot.player.pos + Vector2(160, 0))
	slot.tick(Run.DT, Vector2.ZERO, slot.player.pos + Vector2(160, 0), false, false, false, false, false, 0)
	_check(slot.player.jux_time > 0.0 and slot.phantom_active, "slot test: 并列 should be active before being replaced")
	slot.apply_treasure(0)
	_check(slot.has_treasure(Run.TREASURE_SMOKE) and not slot.has_treasure(JID),
		"acquiring smoke must replace the previously owned 并列")
	_check(slot.player.jux_time <= 0.0 and slot.player.treasure_cds.is_empty(),
		"replacing active 并列 must end its effect and clear its 30s cooldown")
	slot.tick(Run.DT, Vector2.ZERO, slot.player.pos + Vector2(160, 0), false, false, false, false, false, 0)
	_check(not slot.phantom_active, "replaced 并列 phantom must vanish")
	# --- D. 蓄力已取消：按住旧蓄力键，主角和幻影都不蓄力；化魔后幻影按 0.5 秒前的样子变身 ---
	var srun := _make_run(4646)
	srun.apply_treasure(gi)
	srun._try_use_treasure(srun.player.pos + Vector2(160, 0))
	var field := Battlefield.new()
	field.run = srun
	field.armed_motion_enabled = true
	field.combat_feedback = CombatFeedback.new()
	get_root().add_child(field)
	var srun_aim := srun.player.pos + Vector2(160, 0)
	var charged := false
	for i in 65:
		srun.tick(Run.DT, Vector2.ZERO, srun_aim, false, false, false, false, false, 0, false, false, true, false)
		field.update_walk_animation(srun.room_revision)
		field.refresh(Run.DT)
		charged = charged or srun.player.charging or srun.player.charge_time > 0.0 or field.phantom_charge_breath
	_check(not charged, "holding the retired charge key must not charge the hero or the phantom")
	srun.player.sp_kills = Run.SP_KILLS_REQUIRED
	var turned := -1
	for i in 60:
		srun.tick(Run.DT, Vector2.ZERO, srun_aim, false, false, false, false, false, 0, false, false, false, false, i == 0)
		field.update_walk_animation(srun.room_revision)
		field.refresh(Run.DT)
		if i == 0:
			_check(srun.player.sp_active and srun.player.branch == Run.BRANCH_DEMON, "SP test: hero should turn demon on the key press")
		if turned < 0 and field.phantom_replay_run.player.branch == Run.BRANCH_DEMON:
			turned = i
	_check(srun.phantom_active, "turning demon must not end 并列")
	_check(absf(turned * Run.DT - 0.5) < 0.04, "phantom must turn demon 0.5s after the hero, got tick %d" % turned)
	_check(is_equal_approx(field.PHANTOM_OPACITY_SCALE, 0.5), "phantom opacity scale must be 0.5 (50%% lower than before)")
	field.queue_free()
	if failures == 0:
		print("PASS jux_phantom_test: active 10s 并列 (30s cd), same-position spawn, 0.5s delayed movement/attack replay, 20% damage, single treasure slot, no charging, demon turn replayed after 0.5s, 50% opacity")
	else:
		print("FAIL jux_phantom_test: %d failures" % failures)
	quit(1 if failures > 0 else 0)
