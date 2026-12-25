extends SceneTree
## 魔族血怒「坠月」追击回归测试：血怒期间第四下普攻锁定面前 ±55°、220px 内最近敌人并贴近命中；非血怒不追击。

const Run = preload("res://run.gd")
const Dungeon = preload("res://dungeon.gd")
const Data = preload("res://data_registry.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("_test")


func _check(condition: bool, description: String) -> void:
	if not condition:
		failures += 1
		push_error(description)


func _make_run(seed_value: int) -> Run:
	var run := Run.new()
	run.meta.persist = false
	run.start(seed_value)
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
	run.player.next_move = 3
	return run


func _add_enemy(run: Run, offset: Vector2, hp := 1000.0) -> Run.Enemy:
	var enemy := Run.Enemy.new()
	enemy.type = Run.EnemyType.CORPSE
	enemy.pos = run.player.pos + offset
	enemy.radius = 12.0
	enemy.hp = hp
	enemy.max_hp = hp
	enemy.speed = 0.0
	enemy.damage = 0.0
	enemy.contact = 0.0
	run.enemies.append(enemy)
	return enemy


func _test() -> void:
	preload("res://tests/test_saves.gd").isolate("demon_rage_pursuit")
	Data.reload()
	var slam := Data.demon_move_index("demon_heavy_slam")
	_check(slam == 3, "demon_heavy_slam should be the 4th combo move (index 3)")

	# 1) 血怒中：面前 20°、137px 的敌人被锁定，坠月贴近并命中
	var run := _make_run(7101)
	run.player.buff_time = 20.0
	var target := _add_enemy(run, Vector2.from_angle(deg_to_rad(20.0)) * 137.0)
	run.start_swing(slam)
	_check(run.pursuit_target == target, "blood-rage slam should acquire enemy within +-55 deg / 220px")
	var start_dist := run.player.pos.distance_to(target.pos)
	var aim_point := run.player.pos + Vector2(160, 0)
	var guard := 0
	while run.swing.active and guard < 240:
		run.tick(Run.DT, Vector2.ZERO, aim_point, false, false, false, false, false, 0)
		guard += 1
	_check(target.hp < 1000.0, "blood-rage slam should chase and hit the target, hp=%.1f" % target.hp)
	_check(run.player.pos.distance_to(target.pos) < start_dist - 40.0,
		"hero should have dashed toward the target (start %.1f -> end %.1f)" % [start_dist, run.player.pos.distance_to(target.pos)])

	# 2) 非血怒：同样位置不触发追击，坠月原地前踏打不到 137px 外目标
	var calm := _make_run(7102)
	calm.player.buff_time = 0.0
	var calm_target := _add_enemy(calm, Vector2.from_angle(deg_to_rad(20.0)) * 137.0)
	calm.start_swing(slam)
	_check(calm.pursuit_target == null, "non-rage slam must not acquire a pursuit target")
	guard = 0
	while calm.swing.active and guard < 240:
		calm.tick(Run.DT, Vector2.ZERO, aim_point, false, false, false, false, false, 0)
		guard += 1
	_check(calm_target.hp >= 1000.0, "non-rage slam should not hit a 137px target, hp=%.1f" % calm_target.hp)

	# 3) 角度与距离限制：90° 侧面 / 260px 超距都不锁定
	var side := _make_run(7103)
	side.player.buff_time = 20.0
	_add_enemy(side, Vector2(0, 130))
	side.start_swing(slam)
	_check(side.pursuit_target == null, "enemy at 90 degrees must not be acquired (front cone only)")
	var far := _make_run(7104)
	far.player.buff_time = 20.0
	_add_enemy(far, Vector2(260, 0))
	far.start_swing(slam)
	_check(far.pursuit_target == null, "enemy beyond 220px must not be acquired")

	if failures == 0:
		print("PASS demon_rage_pursuit_test: blood-rage slam chases nearest enemy within front +-55 deg / 220px")
	else:
		print("FAIL demon_rage_pursuit_test: %d failures" % failures)
	quit(1 if failures > 0 else 0)
