class_name SpiderAi
extends RefCounted
## 五种蜘蛛的打法。每种的站位和招式在 enemies.json 的 spider 里，招式时长取自骨架动作（spider_rig.json）。
## 一招分三段：phase 1 前摇（<act>_windup）→ 2 出手（<act>，到 release 那一刻才生效）→ 3 收势；0 是走位。
## enemy.act 是正在放的动作，act_age 是放到第几秒，画面（spider_troop.gd）照着播。

const TURN_AT := 0.96                                  # 偏离当前斜向 55° 以上才换朝向，免得来回跳（弧度）
const DEPTH := 0.6                                     # 地面上的一圈在画面里前后压扁多少，判定跟着画面走


static func ready(run, enemy) -> void:
	enemy.heading = run.rng.randf_range(-PI, PI)
	enemy.facing = diagonal(enemy.heading)
	enemy.last_flip = 1.0 if run.rng.randf() < 0.5 else -1.0
	enemy.shoot = run.rng.randf_range(0.3, 1.2)
	enemy.contact = 0.0


static func diagonal(angle: float) -> Vector2:
	return Vector2(1.0 if cos(angle) >= 0.0 else -1.0, 1.0 if sin(angle) >= 0.0 else -1.0).normalized()


static func turn(enemy, goal: float, degrees: float, dt: float) -> void:
	enemy.heading = rotate_toward(enemy.heading, goal, deg_to_rad(degrees) * dt)
	if absf(angle_difference(enemy.facing.angle(), enemy.heading)) > TURN_AT:
		enemy.facing = diagonal(enemy.heading)


## at 是不是在以 center 为中心、半径 radius 的一圈地面里
static func in_zone(at: Vector2, center: Vector2, radius: float) -> bool:
	return ((at - center) / Vector2(1.0, DEPTH)).length() < radius


## 走一步，返回想要的速度。delta 指向玩家；被岩壁挡住时是绕行方向，长度不小于 320，所以不会隔墙出手
static func step(run, enemy, delta: Vector2, dt: float) -> Vector2:
	var spec: Dictionary = DataRegistry.enemy(enemy.type).spider
	if enemy.phase != 0:
		return _perform(run, enemy, spec, delta, dt)
	enemy.shoot -= dt
	var angle := delta.angle()
	var distance := delta.length()
	turn(enemy, angle, spec.turn, dt)
	var sees: bool = run.player.hp > 0.0 and run.player.stealth_time <= 0.0
	var hunting := false                               # 玩家被定住，冲上去咬
	var usable: Array[int] = []
	for i in spec.attacks.size():
		var attack: Dictionary = spec.attacks[i]
		if attack.when != "":
			if not run.player.ailments.has(attack.when):
				continue
			hunting = sees
			if enemy.contact > 0.0:
				continue
		elif hunting or enemy.shoot > 0.0:             # 定住人了就别再吐丝
			continue
		if attack.unless != "" and (run.player.ailments.has(attack.unless) or run.player.resists.has(attack.unless)):
			continue                                   # 刚被缠过，这段时间谁都缠不了
		if not attack.pool.is_empty() and not run.can_lay(attack.pool):
			continue                                   # 网够多了，或玩家已经踩着一张，就不铺
		if sees and distance >= attack.range[0] and distance <= attack.range[1] \
				and absf(angle_difference(enemy.heading, angle)) <= deg_to_rad(attack.aim_degrees):
			usable.append(i)
			if attack.when != "":
				break
	if not usable.is_empty():
		# 只从当前令牌池有空位的招式里随机；吐丝/吐毒用远程令牌，咬/扑/砸/喷火用近战令牌
		var ready: Array[int] = []
		for i in usable:
			if run.attack_token_available(run.attack_kind_for(enemy, i)):
				ready.append(i)
		if not ready.is_empty():
			enemy.attack = ready[0] if ready.size() == 1 else ready[run.rng.randi_range(0, ready.size() - 1)]
			if run.try_acquire_attack_token(enemy, run.attack_kind_for(enemy, enemy.attack)):
				_enter(enemy, 1, spec.attacks[enemy.attack].act + "_windup")
				enemy.avoid_time = 0.0
				return Vector2.ZERO
	var toward := Vector2.from_angle(angle)
	if hunting:
		return toward * enemy.speed * spec.rush if distance > 34.0 else Vector2.ZERO
	var side: Vector2 = toward.orthogonal() * enemy.last_flip
	if distance > spec.far and (spec.near >= 100.0 or enemy.shoot > 0.0) or spec.near <= 0.0 and distance > 30.0:
		return Vector2.from_angle(enemy.heading) * enemy.speed
	if spec.near < 100.0 and enemy.shoot <= 0.0:        # 近战：能出手了就贴上去
		return toward * enemy.speed
	if distance < spec.near:                           # 太近：边退边绕
		return (-toward + side * 0.4).normalized() * enemy.speed * spec.retreat
	return side * enemy.speed * spec.strafe


static func _enter(enemy, phase: int, action: String) -> void:
	enemy.phase = phase
	enemy.act = action
	enemy.act_age = 0.0
	enemy.fired = false


static func _perform(run, enemy, spec: Dictionary, delta: Vector2, dt: float) -> Vector2:
	var attack: Dictionary = spec.attacks[enemy.attack]
	enemy.act_age += dt
	var length := attack.recover as float
	if enemy.phase != 3 or enemy.act != "idle":
		length = SpiderRig.seconds_of(spec.skin, enemy.act)
	match enemy.phase:
		1:
			if enemy.act_age < length * 0.7:           # 前摇的后三成锁定方向，留给玩家躲
				turn(enemy, delta.angle(), spec.turn, dt)
			enemy.charge_angle = enemy.heading
			if enemy.act_age >= length:
				_enter(enemy, 2, attack.act)
				enemy.contact = 0.0
		2:
			if attack.hold > 0.0:
				length = attack.hold
			var done := _strike(run, enemy, spec, attack, delta, length, dt)
			if enemy.act_age >= length:
				var tail: String = attack.act + "_recover"
				_enter(enemy, 3, tail if tail in SpiderRig.actions(spec.skin) else "idle")
				enemy.shoot = attack.cooldown * run.rng.randf_range(0.85, 1.25)
				if attack.when != "":                      # 只有「定住才用」的招走这个冷却；吐完丝不能耽误冲上去咬
					enemy.contact = attack.cooldown
				if run.rng.randf() < 0.4:
					enemy.last_flip = -enemy.last_flip
			return done
		3:
			if enemy.act_age >= length:
				_enter(enemy, 0, "")
				run.release_attack_token(enemy)
	return Vector2.ZERO


## 出手的一帧，返回这一帧的位移速度
static func _strike(run, enemy, spec: Dictionary, attack: Dictionary, delta: Vector2, length: float, dt: float) -> Vector2:
	var forward := Vector2.from_angle(enemy.charge_angle)
	var release := float(SpiderRig.spec_of(spec.skin, attack.act).get("release", 0.0)) * SpiderRig.seconds_of(spec.skin, attack.act)
	if attack.hold > 0.0:                              # 喷火：慢慢跟着玩家转，隔一会儿烧一下
		turn(enemy, delta.angle(), attack.turn, dt)
		enemy.charge_angle = enemy.heading
		if enemy.contact <= 0.0 and enemy.act_age > 0.15:
			enemy.contact = attack.tick
			if _reaches(enemy, attack, delta):
				run.scorch_player(enemy.damage * attack.damage, attack.ailment)
		return Vector2.ZERO
	if attack.dash > 0.0:                              # 扑击：整段都在往前冲，碰到就算
		if not enemy.fired and enemy.act_age > length * 0.25 and delta.length() < enemy.radius + run.PLAYER_RADIUS + 14.0:
			enemy.fired = true
			run.hurt_player(enemy.damage * attack.damage, attack.ailment, enemy.pos)
		return forward * attack.dash / length
	if enemy.fired or enemy.act_age < release:
		return Vector2.ZERO
	enemy.fired = true
	if attack.shot != "":
		run.spit(enemy, enemy.attack, delta)
	elif attack.radius > 0.0:
		if in_zone(run.player.pos, slam_center(enemy, attack), attack.radius):
			run.hurt_player(enemy.damage * attack.damage, attack.ailment, enemy.pos)
	elif _reaches(enemy, attack, delta):
		run.hurt_player(enemy.damage * attack.damage, attack.ailment, enemy.pos)
	return Vector2.ZERO


static func _reaches(enemy, attack: Dictionary, delta: Vector2) -> bool:
	return delta.length() <= attack.reach and absf(angle_difference(enemy.charge_angle, delta.angle())) <= deg_to_rad(attack.arc_degrees) * 0.5


static func slam_center(enemy, attack: Dictionary) -> Vector2:
	return enemy.pos + Vector2.from_angle(enemy.charge_angle) * attack.ahead
