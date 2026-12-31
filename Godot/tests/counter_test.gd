extends SceneTree
## 反击：按住蓄力最多 1 秒、松手后 20 帧前向判定体、弹反成功触发带位移的 40 帧突进斩（全程无敌）、
## 按住被打断成受击并锁操作、按满 1 秒未松 15 帧收招硬直；以及 moves.json counter 段的打击感配置。
## Godot --headless --path Godot --script res://tests/counter_test.gd

const Run = preload("res://run.gd")
const Data = preload("res://data_registry.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("_go")


func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error("FAIL " + message)


func _fresh_run() -> Run:
	var run := Run.new()
	run.meta.persist = false
	run.start(11)
	run.enemies.clear()
	run.bullets.clear()
	run.player.hp = 100.0
	run.player.max_hp = 100.0
	run.player.crit = 0.0
	run.player.damage = 1.0
	run.player.attack_speed = 1.0
	run.player.sp_active = false
	run.player.invulnerable = 0.0
	run.player.hurt = 0.0
	run.player.input_lock = 0.0
	run.player.stealth_time = 0.0
	return run


func _aim_point(run: Run, angle: float) -> Vector2:
	return run.player.pos + Vector2.from_angle(angle) * 240.0


## 在当前房间为主角找一个前方 170px 内不撞墙的 8 向朝向
func _open_angle(run: Run) -> float:
	var pos := run.player.pos
	for i in 8:
		var angle := float(i) * PI / 4.0
		var dir := Vector2.from_angle(angle)
		var moved := run.dungeon.move_circle(pos, run.PLAYER_RADIUS, dir * 170.0)
		if moved.distance_to(pos) > 140.0:
			return angle
	return 0.0


func _tick(run: Run, dt: float, aim_point: Vector2, counter_pressed := false, counter_held := false, attack := false, movement := Vector2.ZERO, dash_pressed := false) -> void:
	run.tick(dt, movement, aim_point, attack, false, false, false, false, 0, dash_pressed, false, false, false, false, -1, counter_pressed, counter_held)


func _spawn_dummy(run: Run, at: Vector2, ai := "contact") -> Run.Enemy:
	var enemy := run.spawn_enemy(Run.EnemyType.SPIDER_BASIC, at)
	enemy.hp = 500.0
	enemy.max_hp = 500.0
	enemy.speed = 0.0
	enemy.radius = 16.0
	enemy.asleep = false
	enemy.ai = "" if ai == "contact" else ai
	enemy.phase = 2 if ai == "spider" else 0
	enemy.fired = false
	enemy.contact = 0.0
	return enemy


func _go() -> void:
	preload("res://tests/test_saves.gd").isolate("counter_test")

	# 配置：moves.json counter 段已进入 DataRegistry，重量落在重击档之上
	var cfg := Data.counter_config()
	_check(is_equal_approx(float(cfg.get("damage", 0.0)), 40.0), "counter damage config loaded")
	_check(float(cfg.get("weight", 0.0)) >= 2.0 and Data.impact_tier(float(cfg.weight)).id == "heavy",
		"counter weight lands in the heavy impact tier")
	_check(is_equal_approx(float(cfg.get("parry_weight", 0.0)), 1.35) and str(cfg.get("parry_material", "")) == "shield",
		"counter parry feel uses shield material")

	# 1) 按下蓄力：站定、锁朝向、1 秒内不松仍为蓄力
	var run := _fresh_run()
	var angle := _open_angle(run)
	var aim := _aim_point(run, angle)
	var charge_start := run.player.pos
	_tick(run, Run.DT, aim, true, true)
	_check(run.player.counter_state == Run.COUNTER_CHARGE, "press starts charge")
	_check(run.player.counter_angle == angle, "charge locks 8-way facing")
	for i in 20:
		_tick(run, Run.DT, _aim_point(run, angle + PI * 0.5), false, true, true, Vector2.RIGHT)
	_check(run.player.counter_state == Run.COUNTER_CHARGE and run.player.counter_time > 0.3, "holding keeps charge for up to 1s")
	_check(run.player.counter_angle == angle and run.player.aim == angle, "charge ignores later aim changes")
	_check(run.player.pos.distance_to(charge_start) < 0.01, "charge stays rooted")

	# 2) 提前松手 → 20 帧前向判定体，没碰到攻击约 0.667 秒后自然结束
	_tick(run, Run.DT, aim, false, false)
	_check(run.player.counter_state == Run.COUNTER_GUARD, "release enters guard")
	var dir: Vector2 = run.player.counter_dir
	_check(dir.dot(Vector2.from_angle(angle)) > 0.99, "guard faces locked direction")
	var guard_ticks := 0
	while run.player.counter_state == Run.COUNTER_GUARD and guard_ticks < 80:
		_tick(run, Run.DT, aim, false, false)
		guard_ticks += 1
	_check(guard_ticks >= 39 and guard_ticks <= 41, "guard window lasts 20 animation frames (got %d ticks at 60Hz)" % guard_ticks)
	_check(run.player.counter_state == Run.COUNTER_NONE, "guard ends when window expires")

	# 3) 判定体撞到敌人攻击判定 → 突进斩：全程无敌、位移、路径伤害只吃一次、触发弹反火花与重手感
	run = _fresh_run()
	angle = _open_angle(run)
	aim = _aim_point(run, angle)
	run.player.crit = 0.0
	_tick(run, Run.DT, aim, true, true)
	for i in 6:
		_tick(run, Run.DT, aim, false, true)
	_tick(run, Run.DT, aim, false, false)
	_check(run.player.counter_state == Run.COUNTER_GUARD, "second release enters guard")
	dir = run.player.counter_dir
	var start_pos := run.player.pos
	var dummy := _spawn_dummy(run, run.player.pos + dir * 40.0)
	var hp_before := dummy.hp
	_tick(run, Run.DT, aim, false, false)
	_check(run.player.counter_state == Run.COUNTER_DASH, "front guard contact triggers counter dash")
	_check(run.counter_parry_time >= 0.0, "parry flash starts")
	var hp_after_guard := run.player.hp
	for i in 90:
		_tick(run, Run.DT, aim, false, false)
		if i == 10:
			run.hurt_player(30.0, "", run.player.pos - dir * 30.0)
			_check(is_equal_approx(run.player.hp, hp_after_guard), "counter dash ignores damage (invulnerable)")
	_check(run.player.counter_state == Run.COUNTER_NONE, "counter dash ends after 40 animation frames")
	var moved := run.player.pos.distance_to(start_pos)
	_check(moved > 100.0, "counter dash moves the player forward (%.1fpx)" % moved)
	_check(run.player.pos.distance_to(start_pos + dir * 150.0) < 20.0, "counter dash travels configured 150px")
	_check(is_equal_approx(dummy.hp, hp_before - 40.0), "path hit deals configured 40 damage once (hp %.1f)" % dummy.hp)
	_check(run.counter_dash_hits == 1, "enemy along path is hit exactly once")

	# 3b) 位移走完（0.42 秒）后不再锁操作：有方向输入立刻能走，有闪避输入能闪避；没有输入才继续播完 40 帧随挥
	run = _fresh_run()
	angle = _open_angle(run)
	aim = _aim_point(run, angle)
	_tick(run, Run.DT, aim, true, true)
	_tick(run, Run.DT, aim, false, false)
	dir = run.player.counter_dir
	var dummy2 := _spawn_dummy(run, run.player.pos + dir * 40.0)
	_tick(run, Run.DT, aim, false, false)
	_check(run.player.counter_state == Run.COUNTER_DASH, "dash starts for cancel-window test")
	var released_early := false
	var dash_frames_locked := 0
	while run.player.counter_state == Run.COUNTER_DASH:
		_tick(run, Run.DT, aim, false, false, false, dir)
		if run.player.counter_state == Run.COUNTER_DASH:
			dash_frames_locked += 1
		else:
			released_early = true
	_check(released_early, "movement input cancels dash follow-through")
	_check(run.player.counter_time == 0.0, "counter state ends cleanly after cancel")
	_check(dash_frames_locked >= 23 and dash_frames_locked <= 27, "slide stays locked until 0.42s (got %d ticks at 60Hz)" % dash_frames_locked)
	_check(run.player.invulnerable <= 0.09, "invulnerability ends with the slide when follow-through is cancelled")
	var stop_pos := run.player.pos
	for i in 6:
		_tick(run, Run.DT, aim, false, false, false, dir)
	_check(run.player.pos.distance_to(stop_pos) > 8.0, "player can move immediately after the slide ends")

	# 闪避：位移结束后按闪避能直接闪出去
	run = _fresh_run()
	angle = _open_angle(run)
	aim = _aim_point(run, angle)
	_tick(run, Run.DT, aim, true, true)
	_tick(run, Run.DT, aim, false, false)
	dir = run.player.counter_dir
	_spawn_dummy(run, run.player.pos + dir * 40.0)
	_tick(run, Run.DT, aim, false, false)
	run.player.invulnerable = 0.0
	var dodged := false
	for i in 60:
		var press_dash := run.player.counter_time >= 0.42
		_tick(run, Run.DT, aim, false, false, false, dir if press_dash else Vector2.ZERO, press_dash)
		if press_dash and run.player.counter_state == Run.COUNTER_NONE and run.player.dash_time > 0.0:
			dodged = true
			break
	_check(dodged, "dodge input works once dash slide ends")
	_check(run.player.dash_time > 0.0, "dodge starts instead of being swallowed by follow-through")

	# 3c) 普通攻击挥砍中随时可以按反击：当帧立即进入蓄力并中断当前这一刀，不再等到攻击动作结束，也不会迟一帧补伤害
	run = _fresh_run()
	angle = _open_angle(run)
	aim = _aim_point(run, angle)
	var attack_dir := Vector2.from_angle(angle)
	_tick(run, Run.DT, aim, false, false, true)
	_check(run.swing.active, "normal attack starts for counter-cancel test")
	for i in 2:
		_tick(run, Run.DT, aim, false, false)
	_check(run.swing.active, "normal attack is mid-swing before pressing counter")
	var dummy_atk := _spawn_dummy(run, run.player.pos + attack_dir * 40.0)
	_tick(run, Run.DT, aim, true, true, true)
	_check(run.player.counter_state == Run.COUNTER_CHARGE, "counter starts immediately during normal attack")
	_check(not run.swing.active, "pressing counter cancels the current swing")
	_check(run.swing.hits.is_empty() and run.swing.egg_hits.is_empty(), "cancelled swing drops pending hit lists")
	for i in 30:
		_tick(run, Run.DT, aim, false, true)
	_check(is_equal_approx(dummy_atk.hp, dummy_atk.max_hp), "cancelled normal attack deals no delayed damage")
	_check(run.player.counter_state == Run.COUNTER_CHARGE, "counter charge continues after cancelling swing")

	# 判定体直接拦下正面打来的伤害（例如法术弹体/落石同帧命中）
	run = _fresh_run()
	angle = _open_angle(run)
	aim = _aim_point(run, angle)
	_tick(run, Run.DT, aim, true, true)
	_tick(run, Run.DT, aim, false, false)
	dir = run.player.counter_dir
	run.hurt_player(25.0, "", run.player.pos + dir * 30.0)
	_check(run.player.hp == 100.0, "front hit during guard is parried without damage")
	_check(run.player.counter_state == Run.COUNTER_DASH, "front hit during guard triggers counter dash")

	# 背后来刀不能被前方判定体挡下
	run = _fresh_run()
	angle = _open_angle(run)
	aim = _aim_point(run, angle)
	_tick(run, Run.DT, aim, true, true)
	_tick(run, Run.DT, aim, false, false)
	dir = run.player.counter_dir
	run.hurt_player(25.0, "", run.player.pos - dir * 30.0)
	_check(run.player.hp == 75.0, "back hit during guard still damages")
	_check(run.player.counter_state == Run.COUNTER_NONE, "back hit aborts guard")

	# 只有敌人真正处于攻击判定时才算"撞到攻击"；走位/idle/前摇/收势/施法都不触发弹反
	run = _fresh_run()
	angle = _open_angle(run)
	aim = _aim_point(run, angle)
	_tick(run, Run.DT, aim, true, true)
	_tick(run, Run.DT, aim, false, false)
	dir = run.player.counter_dir
	var idle_enemy := _spawn_dummy(run, run.player.pos + dir * 40.0, "reaper")
	idle_enemy.ai = "reaper"
	idle_enemy.type = Run.EnemyType.SPIDER_REAPER
	idle_enemy.phase = 0
	idle_enemy.hp = 500.0
	_check(not run._counter_enemy_attack_active(idle_enemy), "reaper roaming is not an attack hitbox")
	_check(run._counter_guard_contacts().is_empty(), "guard does not parry a roaming reaper")
	# 葬刀蛛：前摇 0.75s（剪刀）期间不能弹反；hit_on 前 0.06s 到 hit_off 才是命中窗口；收势也不行
	idle_enemy.phase = 1
	idle_enemy.act = "scissor"
	idle_enemy.act_age = 0.2
	_check(not run._counter_enemy_attack_active(idle_enemy), "reaper windup is not an attack hitbox")
	_check(run._counter_guard_contacts().is_empty(), "guard does not parry reaper windup")
	idle_enemy.act_age = 0.70
	_check(run._counter_enemy_attack_active(idle_enemy), "reaper active hit window is parryable")
	_check(not run._counter_guard_contacts().is_empty(), "guard contacts reaper in active hit window")
	idle_enemy.act_age = 0.90
	_check(not run._counter_enemy_attack_active(idle_enemy), "reaper recovery after hit_off is not parryable")

	# 小蜘蛛：前摇阶段不算；扑击冲到 25% 之后才算
	run = _fresh_run()
	angle = _open_angle(run)
	aim = _aim_point(run, angle)
	_tick(run, Run.DT, aim, true, true)
	_tick(run, Run.DT, aim, false, false)
	dir = run.player.counter_dir
	var spider_e := _spawn_dummy(run, run.player.pos + dir * 40.0, "spider")
	spider_e.attack = 0
	spider_e.phase = 1
	spider_e.act = "pounce_windup"
	spider_e.act_age = 0.2
	_check(not run._counter_enemy_attack_active(spider_e), "spider windup is not an attack hitbox")
	_check(run._counter_guard_contacts().is_empty(), "guard does not parry spider windup")
	var spider_attack: Dictionary = Data.enemy(spider_e.type).spider.attacks[0]
	var pounce_len := SpiderRig.seconds_of(str(Data.enemy(spider_e.type).spider.skin), str(spider_attack.act))
	spider_e.phase = 2
	spider_e.act = str(spider_attack.act)
	spider_e.act_age = 0.0
	_check(not run._counter_enemy_attack_active(spider_e), "spider pounce startup is not yet an attack hitbox")
	spider_e.act_age = pounce_len * 0.5
	_check(run._counter_enemy_attack_active(spider_e), "spider pounce mid-dash is parryable")
	_check(not run._counter_guard_contacts().is_empty(), "guard contacts spider mid-pounce")

	# 负岳蛛：震地前摇/落石/钻地不算，落地命中帧附近与冲锋途中才算
	run = _fresh_run()
	angle = _open_angle(run)
	aim = _aim_point(run, angle)
	_tick(run, Run.DT, aim, true, true)
	_tick(run, Run.DT, aim, false, false)
	dir = run.player.counter_dir
	var col_e := _spawn_dummy(run, run.player.pos + dir * 40.0, "contact")
	col_e.ai = "colossus"
	col_e.type = Run.EnemyType.SPIDER_COLOSSUS
	col_e.phase = 1
	col_e.act = "quake_leap"
	col_e.act_age = 0.3
	_check(not run._counter_enemy_attack_active(col_e), "colossus quake windup is not an attack hitbox")
	col_e.act = "rock_throw"
	col_e.act_age = 1.30
	_check(not run._counter_enemy_attack_active(col_e), "colossus rock throw windup is not a body attack hitbox")
	col_e.act = "charge_windup"
	col_e.act_age = 0.2
	_check(not run._counter_enemy_attack_active(col_e), "colossus charge windup is not an attack hitbox")
	col_e.act = "charge_run"
	col_e.act_age = 0.05
	_check(run._counter_enemy_attack_active(col_e), "colossus charge rush is parryable")
	col_e.act = "quake_leap"
	col_e.act_age = 1.34
	_check(run._counter_enemy_attack_active(col_e), "colossus landing hit window is parryable")
	col_e.act_age = 0.5
	_check(not run._counter_enemy_attack_active(col_e), "colossus mid-leap is not parryable")

	# 士兵/守卫/冲锋兽同样只看真正出手阶段，前摇不触发
	col_e.ai = "soldier"
	col_e.type = Run.EnemyType.SKELETON
	col_e.phase = 1
	col_e.contact = 0.0
	_check(not run._counter_enemy_attack_active(col_e), "soldier windup is not parryable")
	col_e.phase = 2
	_check(run._counter_enemy_attack_active(col_e), "soldier strike phase is parryable")
	col_e.contact = 1.0
	_check(not run._counter_enemy_attack_active(col_e), "spent soldier swing is not parryable")
	col_e.ai = "boss"
	col_e.type = Run.EnemyType.BOSS
	col_e.phase = 1
	col_e.slam_time = 0.0
	_check(not run._counter_enemy_attack_active(col_e), "boss windup is not parryable")
	col_e.phase = 2
	_check(run._counter_enemy_attack_active(col_e), "boss pounce phase is parryable")
	col_e.phase = 0
	col_e.slam_time = 0.0
	_check(not run._counter_enemy_attack_active(col_e), "boss idle/ranged phase is not a melee hitbox")
	col_e.ai = "charger"
	col_e.phase = 1
	_check(not run._counter_enemy_attack_active(col_e), "charger windup is not parryable")
	col_e.phase = 2
	_check(run._counter_enemy_attack_active(col_e), "charger dash phase is parryable")

	# 4) 按住蓄力期间被攻击：打断反击、播受击动画、受击期间不可操作
	run = _fresh_run()
	angle = _open_angle(run)
	aim = _aim_point(run, angle)
	_tick(run, Run.DT, aim, true, true)
	for i in 5:
		_tick(run, Run.DT, aim, false, true)
	run.hurt_player(12.0, "", run.player.pos + Vector2(0.0, 30.0))
	_check(run.player.counter_state == Run.COUNTER_NONE, "hit while charging aborts counter")
	_check(run.player.hurt == 1.0, "hit while charging plays hurt animation")
	_check(run.player.input_lock > 0.0, "hurt animation locks controls")
	var locked_pos := run.player.pos
	for i in 6:
		_tick(run, Run.DT, aim, true, true, true, Vector2.RIGHT)
	_check(run.player.counter_state == Run.COUNTER_NONE, "cannot start counter during hurt lock")
	_check(run.player.pos.distance_to(locked_pos) < 0.01, "cannot move during hurt lock")

	# 5) 按住满 1 秒仍未松开：进入 15 帧收招硬直（期间不出现判定体/突进），结束后回到自由状态
	run = _fresh_run()
	angle = _open_angle(run)
	aim = _aim_point(run, angle)
	_tick(run, Run.DT, aim, true, true)
	var saw_guard := false
	var recovery_ticks := 0
	var entered_recovery := false
	for i in 140:
		var t := float(i + 1) * Run.DT
		var held := t < 1.12
		_tick(run, Run.DT, aim, false, held)
		if run.player.counter_state == Run.COUNTER_GUARD:
			saw_guard = true
		if run.player.counter_state == Run.COUNTER_RECOVERY:
			entered_recovery = true
			recovery_ticks += 1
	_check(entered_recovery, "holding 1s enters recovery")
	_check(not saw_guard, "holding past 1s never opens the guard hitbox")
	_check(recovery_ticks >= 29 and recovery_ticks <= 31, "recovery lasts 15 animation frames (got %d ticks)" % recovery_ticks)
	_check(run.player.counter_state == Run.COUNTER_NONE, "recovery returns to free state")

	if failures == 0:
		print("PASS counter_test: counter state machine, parry dash, hurt interrupt, timeout recovery")
	else:
		print("FAILED counter_test: %d" % failures)
	quit(1 if failures > 0 else 0)
