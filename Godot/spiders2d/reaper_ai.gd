class_name ReaperAi
extends RefCounted
## 葬刀蛛（精英 Boss）的打法。站位、伤害、冷却在 enemies.json 的 reaper，招式的时长和判定时刻在 spider_boss.json。
## enemy.act 是正在放的动作，act_age 是第几秒，画面（reaper_troop.gd）照着播；phase 0 走位，1 出招。
## charge_angle 是身子朝哪：地面坐标里的角度，只取八向。画面把地面前后压扁，所以先除以 depth 再算角度和距离。

const LOCK := 0.12                                     # 出手前这么久不再跟着主角调整，留给玩家躲
const LIMB_JOINTS := 4                                 # shade.json 每条腿 / 镰刀臂占几个关节点


static func ready(enemy) -> void:
	enemy.shoot = 1.0
	enemy.charge_angle = PI * 0.5
	enemy.pounce_time = 2.0                            # 一开场别马上跳脸


static func spec_of(enemy) -> Dictionary:
	return DataRegistry.enemy(enemy.type).reaper


## 用 Spine 骨架、分部位挨打的 Boss：葬刀蛛和负岳蛛（colossus_ai.gd）
static func rigged(enemy) -> bool:
	return enemy.ai == "reaper" or enemy.ai == "colossus"


## 不给 spec 就查葬刀蛛的时间表
static func move_of(act: String, spec := {}) -> Dictionary:
	return DataRegistry.boss_moves(spec.get("moves", "spider_boss.json"))[act]


static func to_ground(v: Vector2, spec: Dictionary) -> Vector2:
	return Vector2(v.x, v.y / spec.depth)


static func to_map(v: Vector2, spec: Dictionary) -> Vector2:
	return Vector2(v.x, v.y * spec.depth)


## 二阶段换成带毒、加快的那一套
static func act_for(enemy, act: String) -> String:
	return "p2_" + act if enemy.raged and DataRegistry.boss_moves(spec_of(enemy).moves).has("p2_" + act) else act


static func holding(enemy) -> bool:
	return enemy.ai == "reaper" and enemy.hp > 0.0 and enemy.act == "grab_hit"


## at 在不在这一招的判定里。shape 的长度是骨架单位，origin 是出招时站的地方
static func covers(shape: Dictionary, at: Vector2, origin: Vector2, angle: float, spec: Dictionary, pad: float) -> bool:
	var local: Vector2 = to_ground(at - origin, spec).rotated(-angle) / spec.scale
	pad /= spec.scale
	if shape.shape == "line":
		return local.x > -pad and local.x <= shape.reach + pad and absf(local.y) <= shape.width * 0.5 + pad
	if local.length() > shape.reach + pad * 0.5:
		return false
	return local.length() < pad or absf(angle_difference(deg_to_rad(shape.facing), local.angle())) <= deg_to_rad(shape.degrees) * 0.5


## 走一步，返回想要的速度。delta 被岩壁挡住时是绕行方向
static func step(run, enemy, delta: Vector2, dt: float) -> Vector2:
	var spec := spec_of(enemy)
	enemy.pounce_time -= dt
	if enemy.phase != 0:
		return _perform(run, enemy, spec, dt)
	if not enemy.raged and enemy.hp <= enemy.max_hp * spec.rage_at:
		enemy.raged = true
		_enter(enemy, "phase2_enter")
		return Vector2.ZERO
	enemy.shoot -= dt
	var ground := to_ground(delta, spec)
	face(enemy, ground.angle())
	var target := to_ground(run.player.pos - enemy.pos, spec)
	if enemy.shoot <= 0.0 and run.player.hp > 0.0 and run.player.stealth_time <= 0.0 \
			and run.dungeon.sight(enemy.pos, run.player.pos, run.PLAYER_RADIUS):   # 隔着墙不出手；按主角的宽度看，贴着墙站躲不掉
		var pick := _choose(run, enemy, spec, target)
		if pick >= 0:
			enemy.attack = pick
			face(enemy, target.angle(), 0.0)
			_enter(enemy, _variant(enemy, spec.attacks[pick].act, target))
			return Vector2.ZERO
	if ground.length() <= spec.near:
		return Vector2.ZERO
	return delta.normalized() * enemy.speed * (spec.rage_pace if enemy.raged else 1.0)


## 换朝向带迟滞：偏过 slack 度才换，免得在两个方向之间来回跳
static func face(enemy, angle: float, slack := 32.0) -> void:
	if absf(angle_difference(enemy.charge_angle, angle)) > deg_to_rad(slack):
		enemy.charge_angle = wrapf(roundf(angle / (PI / 4.0)) * PI / 4.0, -PI, PI)
	enemy.heading = angle
	enemy.facing = Vector2.from_angle(enemy.charge_angle)


## 按权重随机挑一个够得着的招，刚用过的减半
static func _choose(run, enemy, spec: Dictionary, target: Vector2) -> int:
	var total := 0.0
	var odds: Array[float] = []
	for i in spec.attacks.size():
		var attack: Dictionary = spec.attacks[i]
		var distance := target.length()
		var weight := 0.0
		if distance >= attack.range[0] and distance <= attack.range[1] and (enemy.raged or not attack.rage) \
				and (attack.rest <= 0.0 or enemy.pounce_time <= 0.0):
			weight = attack.weight * (0.5 if i == enemy.attack else 1.0)
		odds.append(weight)
		total += weight
	if total <= 0.0:
		return -1
	var roll: float = run.rng.randf() * total
	for i in odds.size():
		roll -= odds[i]
		if odds[i] > 0.0 and roll <= 0.0:
			return i
	return -1


## 前刺横扫分左右：主角偏左就用右爪，刺完正好扫过去
static func _variant(enemy, act: String, target: Vector2) -> String:
	if act == "thrust_sweep":
		act += "_L" if angle_difference(enemy.charge_angle, target.angle()) > 0.0 else "_R"
	return act_for(enemy, act)


static func _enter(enemy, act: String) -> void:
	enemy.phase = 1
	enemy.act = act
	enemy.act_age = 0.0
	enemy.fired = false
	enemy.leap_to = enemy.pos
	enemy.leap_from = enemy.pos


static func _rest(run, enemy, spec: Dictionary) -> void:
	enemy.phase = 0
	enemy.act = ""
	enemy.shoot = spec.attacks[enemy.attack].cooldown * run.rng.randf_range(0.8, 1.2) * (spec.rage_cooldown if enemy.raged else 1.0)
	if spec.attacks[enemy.attack].rest > 0.0:
		enemy.pounce_time = spec.attacks[enemy.attack].rest


## 这个动作里某个事件的时刻，没有就是 -1
static func time_of(act: String, event: String, spec := {}) -> float:
	for e: Dictionary in move_of(act, spec).events:
		if e.name == event:
			return e.t
	return -1.0


static func _perform(run, enemy, spec: Dictionary, dt: float) -> Vector2:
	var act: String = enemy.act
	var move := move_of(act)
	var before: float = enemy.act_age
	enemy.act_age += dt
	var now: float = enemy.act_age
	var attack: Dictionary = spec.attacks[enemy.attack]
	var velocity := Vector2.ZERO
	var leap := time_of(act, "leap")
	if leap >= 0.0:
		_leap(run, enemy, spec, leap, time_of(act, "land"))
	for e: Dictionary in move.events:
		if e.t < before or e.t >= now:
			continue
		match e.name:
			"hit_on":
				enemy.fired = false
			"land":
				_slam_wave(run, enemy, spec, enemy.leap_to)
			"slam":
				if act == "phase2_enter":
					_slam_wave(run, enemy, spec, enemy.pos)
			"stab":
				run.gore_player(enemy.damage * attack.damage * (spec.heavy_stab if e.get("heavy", false) else 1.0), spec.ailment)
			"dropped":
				run.player.held = false
				run.player.hurt = 1.0
				run.player.invulnerable = 1.0
	if act == "grab_hit":
		if run.player.held:
			_carry(run, enemy, spec, move)
	elif not enemy.fired:
		var hot := {}                                  # 判定正开着的那一段
		for e: Dictionary in move.events:
			if e.t > now:
				if e.name == "hit_on" and e.shape == "line" and hot.is_empty() and now < e.t - LOCK:
					velocity = _line_up(run, enemy, spec)
				break
			if e.name == "hit_on":
				hot = e
			elif e.name == "hit_off":
				hot = {}
		if not hot.is_empty() and covers(hot, run.player.pos, enemy.pos, enemy.charge_angle, spec, run.PLAYER_RADIUS):
			enemy.fired = true
			if act == "grab_thrust":
				if _seize(run, enemy, spec, attack):
					return Vector2.ZERO
				enemy.fired = false
			else:
				run.hurt_player(enemy.damage * attack.damage, spec.ailment if enemy.raged else "", enemy.pos)
	if now >= move.seconds:
		if act == "grab_thrust":
			_enter(enemy, "grab_miss")
		else:
			_rest(run, enemy, spec)
	return velocity


## 直刺只有八个方向：蓄力时横着挪步，把主角对到刀尖的线上
static func _line_up(run, enemy, spec: Dictionary) -> Vector2:
	var side := Vector2.from_angle(enemy.charge_angle).orthogonal()
	var off: float = to_ground(run.player.pos - enemy.pos, spec).dot(side)
	return to_map(side * clampf(off * 7.0, -spec.sidestep, spec.sidestep), spec)


## 落地震荡波：半径按地面坐标计算（与 ground_slam 外圈一致），触发屏震，未处于无敌/隐身/被钉住的主角会被震伤并震飞倒地；
## 若同时处于紧接着的跃斩横剪扇形内，优先按横剪伤害结算（由 0.85s 无敌保护防止后续 hit_on 重复扣血）
static func _slam_wave(run, enemy, spec: Dictionary, center: Vector2) -> void:
	var wave: Dictionary = spec.get("slam_wave", {})
	if wave.is_empty() or float(wave.radius) <= 0.0:
		return
	if float(wave.get("shake_scale", 0.0)) > 0.0:
		run.camera_shake.emit(Vector2.DOWN, float(wave.shake_scale), float(wave.get("shake_duration", 0.25)))
	var player = run.player
	if not _wave_reaches(run, spec, center, float(wave.radius)):
		return
	var mult := float(wave.damage)
	if enemy.act != "phase2_enter":
		for e: Dictionary in move_of(enemy.act).events:
			if e.name == "hit_on" and covers(e, player.pos, center, enemy.charge_angle, spec, run.PLAYER_RADIUS):
				var base_act: String = enemy.act.trim_prefix("p2_")
				var hit_dmg := float(spec.attacks[enemy.attack].damage)
				for atk: Dictionary in spec.attacks:
					if atk.act == base_act:
						hit_dmg = float(atk.damage)
						break
				mult = maxf(mult, hit_dmg)
				break
	_wave_strike(run, enemy, spec, wave, center, mult, spec.ailment if enemy.raged else "")


## 主角在不在这一圈里、挡不挡得住（闪避、受击保护、隐身、被钉着）
static func _wave_reaches(run, spec: Dictionary, center: Vector2, radius: float) -> bool:
	var player = run.player
	if player.hp <= 0.0 or player.held or player.invulnerable > 0.0 or player.stealth_time > 0.0:
		return false
	return to_ground(player.pos - center, spec).length() <= radius + run.PLAYER_RADIUS


## 震伤并从圆心往外震飞倒地
static func _wave_strike(run, enemy, spec: Dictionary, wave: Dictionary, center: Vector2, mult: float, ailment := "") -> void:
	var ground := to_ground(run.player.pos - center, spec)
	var dir := ground.normalized() if not ground.is_zero_approx() else Vector2.from_angle(enemy.charge_angle)
	run.hurt_player(enemy.damage * mult, ailment, center)
	run.knock_player(to_map(dir * float(wave.knock_speed), spec), float(wave.knock_drag), float(wave.lock), float(wave.get("knockdown", 0.0)))


## 跃斩：起跳前落点跟着主角，离地后就定死。落在主角身前，剪刀正好合在他身上
static func _leap(run, enemy, spec: Dictionary, leap: float, land: float) -> void:
	if enemy.act_age < leap - LOCK:
		var way := to_map(Vector2.from_angle(enemy.charge_angle), spec)
		var goal: Vector2 = run.player.pos - way * spec.leap_short
		var path: Vector2 = (goal - enemy.pos).limit_length(spec.leap_most)
		enemy.leap_from = enemy.pos
		enemy.leap_to = enemy.pos
		for i in 12:                                   # 落点压着墙就往回收，直到站得下
			var spot: Vector2 = enemy.pos + path * (1.0 - i / 12.0)
			if not run.dungeon.blocks_circle(spot, enemy.radius) and run.dungeon.bounds().has_point(spot):
				enemy.leap_to = spot
				break
	elif enemy.act_age >= leap and enemy.act_age < land + 0.05:
		enemy.pos = enemy.leap_from.lerp(enemy.leap_to, clampf((enemy.act_age - leap) / (land - leap), 0.0, 1.0))


## 刺中了：钉住。躲得开普通攻击的情况（闪避、受击保护、隐身）也躲得开这一下
static func _seize(run, enemy, spec: Dictionary, attack: Dictionary) -> bool:
	var player = run.player
	if player.hp <= 0.0 or player.invulnerable > 0.0 or player.stealth_time > 0.0:
		return false
	player.held = true
	player.charging = false
	player.charge_time = 0.0
	player.dash_time = 0.0
	run.swing.active = false
	run.gore_player(enemy.damage * attack.damage, spec.ailment)
	_enter(enemy, "grab_hit")
	_carry(run, enemy, spec, move_of("grab_hit"))
	return true


static func _carry(run, enemy, spec: Dictionary, move: Dictionary) -> void:
	var track: Array = move.victim
	var at: Array = track[mini(int(enemy.act_age * 30.0), track.size() - 1)]
	var spot: Vector2 = enemy.pos + to_map(Vector2(at[0], at[1]).rotated(enemy.charge_angle) * spec.scale, spec)
	run.player.pos = run.dungeon.move_circle(run.player.pos, run.PLAYER_RADIUS, spot - run.player.pos)
	run.player.input_lock = maxf(run.player.input_lock, 0.1)
	run.player.invulnerable = maxf(run.player.invulnerable, 0.1)


static func has_hitzones(enemy) -> bool:
	if not rigged(enemy):
		return false
	return not spec_of(enemy).get("hitzones", []).is_empty()


static func _pose_frame(enemy) -> Array:
	if enemy.ai == "colossus" and ColossusAi.buried(enemy):        # 在地下：哪种刀都碰不到
		return []
	var shade := DataRegistry.boss_shade(spec_of(enemy).bones)
	var moves: Dictionary = shade.get("moves", {})
	if moves.is_empty():
		return []
	var act: String = enemy.act if enemy.act != "" and moves.has(enemy.act) else act_for(enemy, "idle")
	var frames: Array = moves.get(act, [])
	if frames.is_empty():
		return []
	var fps := float(shade.get("fps", 24.0))
	var idx := clampi(roundi(enemy.act_age * fps), 0, frames.size() - 1) if enemy.act != "" and not move_of(act, spec_of(enemy)).loop else posmod(roundi(enemy.act_age * fps), frames.size()) if enemy.act != "" else posmod(roundi(enemy.walk_time * fps), frames.size())
	return frames[idx]


static func _world_joint(frame: Array, index: int, enemy, spec: Dictionary) -> Vector2:
	var base := index * 3
	if base + 1 >= frame.size():
		return enemy.pos
	var local := Vector2(float(frame[base]), float(frame[base + 1])) * 0.1
	return enemy.pos + to_map(local.rotated(enemy.charge_angle) * float(spec.scale), spec)


## 眼下打得到的部位：负岳蛛只探头咬的时候，其余部位在土里
static func _reachable(enemy, spec: Dictionary) -> Array:
	return spec.hitzones.filter(func(zone: Dictionary) -> bool: return not ColossusAi.hidden(enemy, zone.id)) if enemy.ai == "colossus" else spec.hitzones


static func _pack_zone(enemy, zone: Dictionary, impact_pos: Vector2) -> Dictionary:
	if enemy.ai == "colossus":                         # 石甲还在不在，材质和倍率都不一样
		return ColossusAi.zone_now(enemy, zone, impact_pos)
	return {
		"id": str(zone.id),
		"name": str(zone.name),
		"material": str(zone.material),
		"multiplier": float(zone.multiplier),
		"impact_pos": impact_pos,
	}


static func _point_in_arc(point: Vector2, radius: float, origin: Vector2, center: float, reach: float, half_arc: float) -> bool:
	var offset := point - origin
	var dist := offset.length()
	if dist > reach + radius:
		return false
	if dist <= radius:
		return true
	var arc_pad := 0.12 + asin(clampf(radius / maxf(dist, radius + 0.001), 0.0, 0.5))
	return absf(angle_difference(center, offset.angle())) <= half_arc + arc_pad


static func _point_touches_poly(poly: PackedVector2Array, point: Vector2, radius: float) -> bool:
	if Geometry2D.is_point_in_polygon(point, poly):
		return true
	var r2 := radius * radius
	var n := poly.size()
	for i in n:
		var closest := Geometry2D.get_closest_point_to_segment(point, poly[i], poly[(i + 1) % n])
		if point.distance_squared_to(closest) <= r2:
			return true
	return false


## 挥砍扇形命中的葬刀蛛部位（按带符号表面距离取最近的那一块：越深入部位内部或挡在前面的先吃刀）
static func hit_in_arc(enemy, origin: Vector2, angle: float, reach: float, half_arc: float, arc_offset := 0.0) -> Dictionary:
	var spec := spec_of(enemy)
	var frame := _pose_frame(enemy)
	if frame.is_empty():
		return {}
	var center := angle + deg_to_rad(arc_offset)
	var scale := float(spec.scale)
	var best_dist := INF
	var best := {}
	for zone: Dictionary in _reachable(enemy, spec):
		var r := float(zone.radius) * scale
		if zone.shape == "point":
			var p := _world_joint(frame, int(zone.point), enemy, spec)
			if _point_in_arc(p, r, origin, center, reach, half_arc):
				var dist := origin.distance_to(p)
				var surf := dist - r
				if surf < best_dist:
					best_dist = surf
					var impact := p + (p.direction_to(origin) * minf(r, dist) if dist > 0.001 else Vector2.ZERO)
					best = _pack_zone(enemy, zone, impact)
		elif zone.shape == "capsules":
			for group: int in zone.groups:
				for k in LIMB_JOINTS - 1:
					var a := _world_joint(frame, group * LIMB_JOINTS + k, enemy, spec)
					var b := _world_joint(frame, group * LIMB_JOINTS + k + 1, enemy, spec)
					var samples: Array[Vector2] = [Geometry2D.get_closest_point_to_segment(origin, a, b), a, a.lerp(b, 0.33), a.lerp(b, 0.67), b]
					for pt in samples:
						if _point_in_arc(pt, r, origin, center, reach, half_arc):
							var dist := origin.distance_to(pt)
							var surf := dist - r
							if surf < best_dist:
								best_dist = surf
								var impact := pt + (pt.direction_to(origin) * minf(r, dist) if dist > 0.001 else Vector2.ZERO)
								best = _pack_zone(enemy, zone, impact)
	return best


## 直线突进斩（影袭）命中的葬刀蛛部位，取沿途最先撞到的那一块
static func hit_on_segment(enemy, from_pt: Vector2, to_pt: Vector2, pad: float) -> Dictionary:
	var spec := spec_of(enemy)
	var frame := _pose_frame(enemy)
	if frame.is_empty():
		return {}
	var scale := float(spec.scale)
	var best_dist := INF
	var best := {}
	for zone: Dictionary in _reachable(enemy, spec):
		var r := float(zone.radius) * scale + pad
		var r2 := r * r
		if zone.shape == "point":
			var p := _world_joint(frame, int(zone.point), enemy, spec)
			var q := Geometry2D.get_closest_point_to_segment(p, from_pt, to_pt)
			if p.distance_squared_to(q) <= r2:
				var d := from_pt.distance_to(q) - r
				if d < best_dist:
					best_dist = d
					best = _pack_zone(enemy, zone, p)
		elif zone.shape == "capsules":
			for group: int in zone.groups:
				for k in LIMB_JOINTS - 1:
					var a := _world_joint(frame, group * LIMB_JOINTS + k, enemy, spec)
					var b := _world_joint(frame, group * LIMB_JOINTS + k + 1, enemy, spec)
					var cross: Variant = Geometry2D.segment_intersects_segment(from_pt, to_pt, a, b)
					if cross is Vector2:
						var hit_pt: Vector2 = cross
						var d := from_pt.distance_to(hit_pt) - r
						if d < best_dist:
							best_dist = d
							best = _pack_zone(enemy, zone, hit_pt)
						continue
					for candidate: Vector2 in [a, b, Geometry2D.get_closest_point_to_segment(from_pt, a, b), Geometry2D.get_closest_point_to_segment(to_pt, a, b)]:
						var q := Geometry2D.get_closest_point_to_segment(candidate, from_pt, to_pt)
						if candidate.distance_squared_to(q) <= r2:
							var d := from_pt.distance_to(q) - r
							if d < best_dist:
								best_dist = d
								best = _pack_zone(enemy, zone, candidate)
	return best


## 剑气扫掠多边形命中的葬刀蛛部位，取表面离上一帧起点最近的那一块
static func hit_in_polygons(enemy, polys: Array[PackedVector2Array], near_from: Vector2) -> Dictionary:
	var spec := spec_of(enemy)
	var frame := _pose_frame(enemy)
	if frame.is_empty():
		return {}
	var scale := float(spec.scale)
	var best_dist := INF
	var best := {}
	for zone: Dictionary in _reachable(enemy, spec):
		var r := float(zone.radius) * scale
		if zone.shape == "point":
			var p := _world_joint(frame, int(zone.point), enemy, spec)
			for poly in polys:
				if _point_touches_poly(poly, p, r):
					var d := near_from.distance_to(p) - r
					if d < best_dist:
						best_dist = d
						best = _pack_zone(enemy, zone, p)
					break
		elif zone.shape == "capsules":
			for group: int in zone.groups:
				for k in LIMB_JOINTS - 1:
					var a := _world_joint(frame, group * LIMB_JOINTS + k, enemy, spec)
					var b := _world_joint(frame, group * LIMB_JOINTS + k + 1, enemy, spec)
					for step_i in 5:
						var pt := a.lerp(b, float(step_i) * 0.25)
						for poly in polys:
							if _point_touches_poly(poly, pt, r):
								var d := near_from.distance_to(pt) - r
								if d < best_dist:
									best_dist = d
									best = _pack_zone(enemy, zone, pt)
								break
	return best
