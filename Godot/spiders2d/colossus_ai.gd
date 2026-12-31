class_name ColossusAi
extends RefCounted
## 负岳蛛（重型 Boss）的打法。共用葬刀蛛的骨架、部位和地面坐标（reaper_ai.gd），数值在 enemies.json 的 spider_colossus，
## 招式的时长和时刻在 colossus_boss.json。一招可能由几段动作接成（冲锋 = 压身 → 奔跑 → 砸地），由这里往下接。
## 石甲按部位算：enemy.armor[部位] 磨到 0 那块就碎，露出血肉并僵直；僵直完分泌液体重新凝成石头。血掉到 rage_at 就蜷起来憋一阵，把身上的石头全炸开（伤人），不再长回来。

const PEEK := ["burrow_bite", "burrow_bite_end"]       # 只探出头和前爪，其余部位在土里：看不见也打不到
const FALL_AFTER := 0.12                                # 爬出来、落地后过这么久才许死
## 遁地时哪些时刻震一下：[多重, 多久]。冲击越大的越重，其余时间靠地面持续抖动
const JOLTS := {"dig": [3.0, 0.35], "sunk": [4.0, 0.40], "burst": [6.0, 0.50], "bite": [5.0, 0.35], "land": [6.5, 0.55]}
const RATED := ["charge_slam", "rock_throw", "quake_leap", "burrow_in", "burrow_out"]   # 蜕壳后走得更快的动作；冲锋压身另有 windup_rate，咬保持两秒一口


static func ready(enemy) -> void:
	ReaperAi.ready(enemy)
	enemy.rests = {"quake_leap": 2.0, "burrow": 1.0}
	for zone: Dictionary in ReaperAi.spec_of(enemy).hitzones:
		enemy.armor[zone.id] = armor_full(enemy, zone)


## 这个部位的石甲满的时候有多少：跟着层数和血量一起涨
static func armor_full(enemy, zone: Dictionary) -> float:
	return zone.stone.hp * enemy.max_hp / float(DataRegistry.enemy(enemy.type).hp)


## 读档：招式从走位重来，所以碎着的部位直接长好（二阶段除外）
static func restore(enemy, saved: Dictionary) -> void:
	for zone: Dictionary in ReaperAi.spec_of(enemy).hitzones:
		var full := armor_full(enemy, zone)
		var left := clampf(float(saved.get(zone.id, full)), 0.0, full)
		enemy.armor[zone.id] = 0.0 if enemy.raged else (left if left > 0.0 else full)


static func exposed(enemy, part: String) -> bool:
	return float(enemy.armor.get(part, 0.0)) <= 0.0


## 砍中这个部位时按什么材质、几倍伤害算
static func zone_now(enemy, zone: Dictionary, at: Vector2) -> Dictionary:
	var open := exposed(enemy, zone.id)
	var skin: Dictionary = zone if open else zone.stone
	var gain: float = ReaperAi.spec_of(enemy).colossus.stun_damage if open and enemy.act == "stun" else 1.0
	return {"id": zone.id, "name": zone.name, "material": skin.material, "multiplier": skin.multiplier * gain, "impact_pos": at, "stone": not open}


## 石甲挨了一下；磨穿就碎这一块，僵直
static func chip(run, enemy, part: String, damage: float) -> void:
	if exposed(enemy, part):
		return
	enemy.armor[part] = maxf(0.0, enemy.armor[part] - damage)
	if enemy.armor[part] > 0.0:
		return
	run.camera_shake.emit(Vector2.DOWN, 4.0, 0.30)
	run.notice.emit(enemy.pos, "破甲", Color.ORANGE)
	if enemy.act != "stun" and enemy.act != "shed":    # 僵直里又打碎一块不重新计时；要炸石头时打断不了
		_enter(enemy, "stun")


## 这一刻是不是整个在地下：打不到它，也看不见
static func buried(enemy) -> bool:
	var spec := ReaperAi.spec_of(enemy)
	if not str(enemy.act).begins_with("burrow"):
		return false
	var sunk := ReaperAi.time_of(enemy.act, "sunk", spec)
	return enemy.act_age < ReaperAi.time_of(enemy.act, "burst", spec) or (sunk >= 0.0 and enemy.act_age >= sunk)


## 这个部位此刻在土里
static func hidden(enemy, part: String) -> bool:
	return enemy.act in PEEK and not (part == "head" or part.begins_with("arm"))


## 遁地到爬出来站稳为止不会死：挨了致命一击先记着（enemy.doomed）
static func locked(enemy) -> bool:
	if not str(enemy.act).begins_with("burrow"):
		return false
	return not (enemy.act in ["burrow_out", "burrow_leap"] and enemy.act_age >= ReaperAi.time_of(enemy.act, "land", ReaperAi.spec_of(enemy)) + FALL_AFTER)


## 遁地时地面一直在抖：往下钻越来越猛，在地下离主角越近越明显，要冲出来前猛地加剧，出来后慢慢平息
static func _rumble(run, enemy, spec: Dictionary) -> void:
	var age: float = enemy.act_age
	var level := 0.0
	if enemy.act == "burrow_in":
		level = lerpf(1.5, 5.0, clampf(age / ReaperAi.time_of("burrow_in", "sunk", spec), 0.0, 1.0))
	else:
		var burst := ReaperAi.time_of(enemy.act, "burst", spec)
		var close: float = 1.0 - clampf(ReaperAi.to_ground(run.player.pos - enemy.pos, spec).length() / 700.0, 0.0, 1.0)
		if buried(enemy):
			level = lerpf(1.2, 2.6, close)
			if age < burst:
				level = maxf(level, lerpf(2.0, 6.0, smoothstep(burst - 0.55, burst, age)))
		else:
			level = 4.0 * (1.0 - smoothstep(burst, burst + 0.7, age))
	if level > 0.3:
		run.ground_rumble.emit(level, 0.10)


## 走一步，返回想要的速度。delta 被岩壁挡住时是绕行方向
static func step(run, enemy, delta: Vector2, dt: float) -> Vector2:
	var spec := ReaperAi.spec_of(enemy)
	for act: String in enemy.rests:
		enemy.rests[act] -= dt
	if not enemy.raged and enemy.hp <= enemy.max_hp * spec.rage_at and enemy.act in ["", "regrow", "charge_windup", "rock_throw"]:   # 冲到一半、跳在半空的先做完
		_enter(enemy, "shed")
	if enemy.phase != 0:
		_perform(run, enemy, spec, dt)
		return Vector2.ZERO
	enemy.shoot -= dt
	var ground := ReaperAi.to_ground(delta, spec)
	turn(enemy, ground.angle(), _turn_wait(enemy, spec.colossus), dt)
	var target := ReaperAi.to_ground(run.player.pos - enemy.pos, spec)
	if enemy.shoot <= 0.0 and run.player.hp > 0.0 and run.player.stealth_time <= 0.0 \
			and run.dungeon.sight(enemy.pos, run.player.pos, run.PLAYER_RADIUS):
		var pick := _choose(run, enemy, spec, target.length())
		if pick >= 0:
			enemy.attack = pick
			var act: String = spec.attacks[pick].act
			enemy.rests[act] = spec.attacks[pick].rest
			_enter(enemy, {"charge": "charge_windup", "burrow": "burrow_in"}.get(act, act))
			return Vector2.ZERO
	if ground.length() <= spec.near:
		return Vector2.ZERO
	return delta.normalized() * enemy.speed * (spec.rage_pace if enemy.raged else 1.0)


## 隔多久才能再转 45°：驮着石头很笨，蜕了壳和葬刀蛛一样快
static func _turn_wait(enemy, c: Dictionary) -> float:
	return c.turn_rage if enemy.raged else c.turn


## 蜕壳后这个动作此刻走多快；一阶段都是 1
static func _rate(enemy, spec: Dictionary) -> float:
	if not enemy.raged:
		return 1.0
	if enemy.act == "charge_windup":                   # 留给主角跑开的时间，不跟着全身一起加快
		return spec.colossus.windup_rate
	if enemy.act in RATED or (enemy.act == "burrow_leap" and enemy.act_age >= ReaperAi.time_of("burrow_leap", "land", spec)):
		return spec.colossus.rage_rate
	return 1.0


## 每隔 wait 秒才转 45°
static func turn(enemy, angle: float, wait: float, dt: float) -> void:
	enemy.turn_wait -= dt
	enemy.heading = angle
	var off := angle_difference(enemy.charge_angle, angle)
	if absf(off) > deg_to_rad(32.0) and enemy.turn_wait <= 0.0:
		enemy.charge_angle = wrapf(roundf((enemy.charge_angle + signf(off) * PI / 4.0) / (PI / 4.0)) * PI / 4.0, -PI, PI)
		enemy.turn_wait = wait
	enemy.facing = Vector2.from_angle(enemy.charge_angle)


## 按权重随机挑一个够得着、歇够了的招，刚用过的减半
static func _choose(run, enemy, spec: Dictionary, distance: float) -> int:
	var odds := PackedFloat32Array()
	for i in spec.attacks.size():
		var attack: Dictionary = spec.attacks[i]
		var able: bool = distance >= attack.range[0] and distance <= attack.range[1] and (enemy.raged or not attack.rage) and enemy.rests.get(attack.act, 0.0) <= 0.0
		odds.append(attack.weight * (0.5 if i == enemy.attack else 1.0) if able else 0.0)
	return run.rng.rand_weighted(odds)


static func _enter(enemy, act: String) -> void:
	enemy.phase = 1
	enemy.act = act
	enemy.act_age = 0.0
	enemy.fired = false


static func _rest(run, enemy, spec: Dictionary) -> void:
	enemy.phase = 0
	enemy.act = ""
	enemy.shoot = spec.attacks[enemy.attack].cooldown * run.rng.randf_range(0.8, 1.2) * (spec.rage_cooldown if enemy.raged else 1.0)


## 把身上的石头全炸开，近处的主角挨炸；从此进二阶段
static func _blast(run, enemy, spec: Dictionary) -> void:
	enemy.raged = true
	for part: String in enemy.armor:
		enemy.armor[part] = 0.0
	_ring(run, enemy, spec, enemy.pos, spec.colossus.blast.radius, spec.colossus.blast.damage, 1.8)


static func _perform(run, enemy, spec: Dictionary, dt: float) -> void:
	var act: String = enemy.act
	var c: Dictionary = spec.colossus
	var move := ReaperAi.move_of(act, spec)
	var before: float = enemy.act_age
	var step_time := dt * _rate(enemy, spec)
	enemy.act_age += step_time
	var now: float = enemy.act_age
	match act:
		"charge_windup":
			if before < ReaperAi.time_of(act, "lock", spec):       # 之后路线定死，主角有时间跑
				_aim_charge(run, enemy, spec)
		"charge_run":
			_rush(run, enemy, spec)
			return
		"rock_throw":
			if before < ReaperAi.time_of(act, "release", spec):
				turn(enemy, ReaperAi.to_ground(run.player.pos - enemy.pos, spec).angle(), _turn_wait(enemy, c), dt)
		"burrow_bite", "burrow_bite_end":
			_tunnel(run, enemy, spec, step_time)
		"burrow_leap":
			_pounce(run, enemy, spec)
	var digging := act.begins_with("burrow")
	if digging:
		_rumble(run, enemy, spec)
		if enemy.doomed and not locked(enemy):         # 爬出来了，把欠着的那口气还上
			run.damage_enemy(enemy, enemy.hp, Vector2.ZERO, false, false, false)
			return
	for e: Dictionary in move.events:
		if e.t < before or e.t >= now:
			continue
		if digging and JOLTS.has(e.name):
			run.camera_shake.emit(Vector2.DOWN, JOLTS[e.name][0], JOLTS[e.name][1])
		match [act, e.name]:
			["charge_slam", "slam"]:
				_ring(run, enemy, spec, enemy.pos, c.charge.radius, _damage_of(spec, "charge"), 1.4)
			["shed", "blast"]:
				_blast(run, enemy, spec)
			["quake_leap", "land"]:
				_ring(run, enemy, spec, enemy.pos, spec.slam_wave.radius, _damage_of(spec, "quake_leap"), 2.0)
				_shake_loose(run, enemy, spec)
			["burrow_leap", "land"]:
				_ring(run, enemy, spec, enemy.pos, c.burrow.leap_radius, c.burrow.leap_damage)
			["rock_throw", "release"]:
				_throw(run, enemy, spec)
			["rock_throw", "free"]:                    # 石头还在天上，已经压低身子要冲了
				if run.player.hp > 0.0 and run.rng.randf() < c.throw.follow and run.dungeon.sight(enemy.pos, run.player.pos, run.PLAYER_RADIUS):
					for i in spec.attacks.size():
						if spec.attacks[i].act == "charge":
							enemy.attack = i
					_enter(enemy, "charge_windup")
					return
			["burrow_bite", "bite"], ["burrow_bite_end", "bite"]:
				if ReaperAi._wave_reaches(run, spec, enemy.mark, c.burrow.radius):
					run.hurt_player(enemy.damage * c.burrow.damage, "", enemy.mark)
			["regrow", "harden"]:
				for zone: Dictionary in spec.hitzones:
					if exposed(enemy, zone.id):
						enemy.armor[zone.id] = armor_full(enemy, zone)
	if now >= move.seconds:
		_next(run, enemy, spec, now - float(move.seconds))


## 这一段放完接哪一段
static func _next(run, enemy, spec: Dictionary, over: float) -> void:
	match enemy.act:
		"charge_windup":
			_enter(enemy, "charge_run")
		"stun":
			_enter(enemy, "shed" if not enemy.raged and enemy.hp <= enemy.max_hp * spec.rage_at else "regrow")
		"burrow_in":
			var b: Dictionary = spec.colossus.burrow
			var far: bool = ReaperAi.to_ground(run.player.pos - enemy.pos, spec).length() > b.leap_from
			var leap_chance: float = b.leap_chance_far if far else b.leap_chance_near
			enemy.chain = int(b.bites)
			if enemy.doomed:
				_enter(enemy, "burrow_out")
				return
			_enter(enemy, "burrow_leap") if run.rng.randf() < leap_chance else _bite(enemy, over)
		"burrow_bite":
			_bite(enemy, over) if not enemy.doomed else _enter(enemy, "burrow_out")     # 快死了就不再咬，直接爬出来
		"burrow_bite_end":
			_enter(enemy, "burrow_out")
		_:
			_rest(run, enemy, spec)


## 下一口；最后一口咬完卡在洞口喘一阵，再爬出来。多走的零头接着算，两口之间才正好两秒
static func _bite(enemy, over: float) -> void:
	enemy.chain -= 1
	_enter(enemy, "burrow_bite" if enemy.chain > 0 else "burrow_bite_end")
	enemy.leap_from = enemy.pos
	enemy.leap_to = enemy.pos
	enemy.act_age = over


static func _damage_of(spec: Dictionary, act: String) -> float:
	for attack: Dictionary in spec.attacks:
		if attack.act == act:
			return attack.damage
	return 1.0


## 震动圈：击飞、倒地、震屏的力道用 slam_wave 的，半径和伤害各招自己定
static func _ring(run, enemy, spec: Dictionary, center: Vector2, radius: float, damage: float, shake := 1.0) -> void:
	var wave: Dictionary = spec.slam_wave
	run.camera_shake.emit(Vector2.DOWN, wave.shake_scale * shake, wave.shake_duration * shake)
	if ReaperAi._wave_reaches(run, spec, center, radius):
		ReaperAi._wave_strike(run, enemy, spec, wave, center, damage)


## 冲锋停在哪：路上的石头直接撞穿，只看终点站不站得下，站不下就往回收。冲过头的那截不许隔着岩壁
static func _charge_end(run, enemy, way: Vector2) -> Vector2:
	var steps := maxi(1, ceili(way.length() / 6.0))
	var past: float = enemy.pos.distance_to(run.player.pos) + 8.0
	for i in range(steps, 0, -1):
		var spot: Vector2 = enemy.pos + way * float(i) / steps
		if run.dungeon.blocks_circle(spot, enemy.radius) or not run.dungeon.bounds().has_point(spot):
			continue
		if enemy.pos.distance_to(spot) <= past or run.dungeon.sight(run.player.pos, spot, run.PLAYER_RADIUS):
			return spot
	return enemy.pos


## 冲锋瞄准：终点是主角脚下，太近就冲过头
static func _aim_charge(run, enemy, spec: Dictionary) -> void:
	var charge: Dictionary = spec.colossus.charge
	var ground := ReaperAi.to_ground(run.player.pos - enemy.pos, spec)
	if ground.length() < 1.0:
		ground = Vector2.from_angle(enemy.charge_angle)
	ReaperAi.face(enemy, ground.angle(), 24.0)
	enemy.leap_from = enemy.pos
	enemy.leap_to = _charge_end(run, enemy, ReaperAi.to_map(ground.normalized() * clampf(ground.length(), charge.least, charge.most), spec))
	enemy.mark = enemy.leap_to


static func _rush(run, enemy, spec: Dictionary) -> void:
	var charge: Dictionary = spec.colossus.charge
	var way: Vector2 = enemy.leap_to - enemy.leap_from
	var need: float = ReaperAi.to_ground(way, spec).length() / float(charge.speed_rage if enemy.raged else charge.speed)
	var k: float = clampf(enemy.act_age / maxf(need, 0.01), 0.0, 1.0)
	var last: Vector2 = enemy.pos
	enemy.pos = enemy.leap_from + way * k
	var hit := false                                   # 一帧能跨出去几十像素，沿途逐段查，不会从人身上穿过去
	var parts := maxi(1, ceili(last.distance_to(enemy.pos) / 24.0))
	for i in range(1, parts + 1):
		hit = hit or ReaperAi._wave_reaches(run, spec, last.lerp(enemy.pos, float(i) / parts), charge.half_width)
	if hit and not enemy.fired:
		enemy.fired = true
		var side: Vector2 = ReaperAi.to_ground(way, spec).normalized().orthogonal()
		if side.dot(ReaperAi.to_ground(run.player.pos - enemy.pos, spec)) < 0.0:
			side = -side
		run.hurt_player(enemy.damage * charge.damage, "", enemy.pos)
		run.knock_player(ReaperAi.to_map(side * spec.slam_wave.knock_speed * 0.6, spec), spec.slam_wave.knock_drag, 0.15)
	if k >= 1.0:                                       # 到点就震，不等下一帧
		_enter(enemy, "charge_slam")
		_perform(run, enemy, spec, ReaperAi.time_of("charge_slam", "slam", spec) + 0.001)


## 两只爪子中间那块石头在哪：[地图位置, 离地多高（像素）]
static func held_at(enemy, spec: Dictionary) -> Array:
	var frame := ReaperAi._pose_frame(enemy)
	if frame.is_empty():
		return [enemy.pos, 0.0]
	var sum := Vector3.ZERO
	for group in [6, 7]:                               # 腕和刃尖各取一点，夹在刃身中间
		for part: Array in [[2, 0.55], [3, 0.45]]:
			var j: int = (group * ReaperAi.LIMB_JOINTS + part[0]) * 3
			sum += Vector3(frame[j], frame[j + 1], frame[j + 2]) * 0.1 * part[1] * 0.5
	return [enemy.pos + ReaperAi.to_map(Vector2(sum.x, sum.y).rotated(enemy.charge_angle) * spec.scale, spec), maxf(sum.z, 0.0) * spec.scale]


static func _throw(run, enemy, spec: Dictionary) -> void:
	var c: Dictionary = spec.colossus.throw
	var hand := held_at(enemy, spec)
	var rock = _rock(run, enemy, spec, c.radius, _damage_of(spec, "rock_throw"), c.flight)
	rock.at = run.player.pos
	rock.thrown = true
	rock.from = hand[0]
	rock.lift = hand[1]


static func _rock(run, enemy, spec: Dictionary, radius: float, damage: float, warn: float):
	var rock = run.Rockfall.new()
	rock.owner = enemy
	rock.radius = radius
	rock.damage = enemy.damage * damage
	rock.warn = warn
	rock.depth = spec.depth
	run.rocks.append(rock)
	return rock


## 天花板落石：near_share 这么多砸在主角身边（开始预警时才定位置，连他正走去的方向一起罩住），均匀夹在整场里；其余在画面范围里随便落，允许叠在一起
static func _shake_loose(run, enemy, spec: Dictionary) -> void:
	var c: Dictionary = spec.colossus.rocks
	var count := int(c.count_rage if enemy.raged else c.count)
	for i in count:
		var rock = _rock(run, enemy, spec, c.radius, c.damage, c.warn)
		rock.wait = maxf(c.first - c.warn + c.spread * i / maxf(count - 1, 1.0), 0.01)
		if floori((i + 1) * c.near_share) > floori(i * c.near_share):
			rock.near = c.near
		rock.at = rock_spot(run, run.player.pos, 0.0, spec.depth)


## 找一块落得下石头的空地：around 大于 0 在 center 周围这么远以内，否则在一屏范围里
static func rock_spot(run, center: Vector2, around: float, depth: float) -> Vector2:
	for i in 12:
		var off := Vector2(run.rng.randf_range(-430.0, 430.0), run.rng.randf_range(-250.0, 250.0))
		if around > 0.0:
			off = Vector2.from_angle(run.rng.randf() * TAU) * around * run.rng.randf() * Vector2(1.0, depth)     # 越靠近主角越密
		if run.dungeon.bounds().has_point(center + off) and not run.dungeon.blocks_circle(center + off, 10.0):
			return center + off
	return center


## 在地下追着主角走；锁定后咬哪里就不变了，从主角身边钻出来
static func _tunnel(run, enemy, spec: Dictionary, dt: float) -> void:
	var c: Dictionary = spec.colossus.burrow
	var lock := ReaperAi.time_of(enemy.act, "lock", spec)
	var burst := ReaperAi.time_of(enemy.act, "burst", spec)
	if enemy.act_age < lock:
		enemy.mark = run.player.pos
		var way := ReaperAi.to_ground(enemy.mark - enemy.pos, spec)
		if way.length() > c.stand:
			enemy.pos += ReaperAi.to_map(way.limit_length(c.speed * dt), spec)
		enemy.leap_from = enemy.pos
		enemy.leap_to = _beside(run, enemy, spec, c.stand)
		ReaperAi.face(enemy, ReaperAi.to_ground(enemy.mark - enemy.leap_to, spec).angle(), 0.0)
	elif enemy.act_age <= burst + 0.05:
		enemy.pos = enemy.leap_from.lerp(enemy.leap_to, clampf((enemy.act_age - lock) / (burst - lock), 0.0, 1.0))


## 主角身边哪里站得下：先挑来的那一侧
static func _beside(run, enemy, spec: Dictionary, stand: float) -> Vector2:
	var back := ReaperAi.to_ground(enemy.pos - enemy.mark, spec).angle()
	for turn_ in [0, 1, -1, 2, -2, 3, -3, 4]:
		var spot: Vector2 = enemy.mark + ReaperAi.to_map(Vector2.from_angle(back + turn_ * PI / 4.0) * stand, spec)
		if not run.dungeon.blocks_circle(spot, enemy.radius) and run.dungeon.bounds().has_point(spot):
			return spot
	return enemy.mark                                  # 四周都挤不下：主角站得住的地方总能站


## 破土跃击：锁定前落点跟着主角，之后定死；离地到落地之间推过去
static func _pounce(run, enemy, spec: Dictionary) -> void:
	var lock := ReaperAi.time_of(enemy.act, "lock", spec)
	var leap := ReaperAi.time_of(enemy.act, "leap", spec)
	var land := ReaperAi.time_of(enemy.act, "land", spec)
	if enemy.act_age < lock:
		var path := ReaperAi.to_map(ReaperAi.to_ground(run.player.pos - enemy.pos, spec).limit_length(spec.colossus.burrow.leap_most), spec)
		enemy.leap_from = enemy.pos
		enemy.leap_to = enemy.pos
		for i in 12:                                   # 落点压着墙就往回收，直到站得下
			var spot: Vector2 = enemy.pos + path * (1.0 - i / 12.0)
			if not run.dungeon.blocks_circle(spot, enemy.radius) and run.dungeon.bounds().has_point(spot):
				enemy.leap_to = spot
				break
		enemy.mark = enemy.leap_to
		ReaperAi.face(enemy, ReaperAi.to_ground(path, spec).angle(), 0.0)
	elif enemy.act_age >= leap and enemy.act_age < land + 0.05:
		enemy.pos = enemy.leap_from.lerp(enemy.leap_to, clampf((enemy.act_age - leap) / (land - leap), 0.0, 1.0))
