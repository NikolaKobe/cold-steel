class_name SpiderTroop
extends Node2D
## 战斗里全部蜘蛛的画面：身子由 battlefield 按前后顺序叫 draw_enemy() 画，招式特效、弹体、毒雾和主角身上的状态由本层每帧播。
## 只读 run 的状态，不改玩法。

const FADE := 0.4                                      # 尸体最后这么久淡出
const SHADE := 0.62                                    # 影子多黑
const RUSH := 1.5                                      # 走得比走路步速快这么多就换跑步

var field: Node2D                                      # battlefield
var under := CombatFx.new()                            # 垫在所有角色脚下，挂在 battlefield 上
var over := CombatFx.new()
var sound := CombatSound.new()
var _gaits := {}                                       # 敌人 → {pos, action, time, still, act, age}
var _bursts: Array[Dictionary] = []                    # 放出去就留在原地的一次性特效
var _since := {}                                       # 主角身上的特效 → 播到第几秒
var _serial := 0                                       # 每个一次性特效的编号，播声音时认它
var _clock := -1.0
var _revision := -1


func _ready() -> void:
	under.show_behind_parent = true
	field.add_child(under)
	add_child(over)
	add_child(sound)


## 以最终像素为单位、站在 at 上的坐标系
func base_at(at: Vector2) -> Transform2D:
	var zoom: float = 2.0 * (field._near(at) if field.cavern != null else 1.0)
	return Transform2D(0.0, Vector2(zoom, zoom), 0.0, field.to_screen(at) - (field.position if field.cavern != null else Vector2.ZERO))


## 同上，但固定 dot 倍（1 点合几个游戏单位）、对齐屏幕像素：真像素只有整数倍才每个点一样大，所以不随远近缩放
func grid_at(at: Vector2, dot := 2.0) -> Transform2D:
	var origin := base_at(at).origin
	var screen: Transform2D = field.get_global_transform_with_canvas()
	return Transform2D(0.0, Vector2(dot, dot), 0.0, screen.affine_inverse() * (screen * origin).round())


## 画面上半边身子连腿有多宽（地图像素）
func half_width(enemy) -> float:
	return 44.0 * float(SpiderArt.of(DataRegistry.enemy(enemy.type).spider.skin).rig.scale)


## 这只蜘蛛的画法：虚多少，加上要不要被身前的高物挖掉一块
func soft_of(enemy) -> float:
	if field.cavern == null:
		return -1.0
	return maxf(blur_at(enemy.pos), 0.0) + (SpiderArt.COVERED if field.cavern.covers(enemy.pos, half_width(enemy)) else 0.0)


## 站在 at 上的东西虚多少（图集像素，1 个是 2 个屏幕像素）：和场景的镜头景深走同一条曲线，焦点在主角身上。
## 没有镜头景深时返回 -1：手机版整个画面由后期一起虚化，不必再虚一遍
func blur_at(at: Vector2) -> float:
	var cavern = field.cavern
	if cavern == null or not cavern.fplus:
		return -1.0
	var dof: Dictionary = cavern.look.environment.dof
	var away: float = (field.run.player.pos.y - at.y) * cavern.slope() / field.run.Dungeon.TILE_SIZE
	var part: float = (away - dof.far_offset) / dof.far_transition if away > 0.0 else (-away - dof.near_offset) / dof.near_transition
	return maxf(0.0, clampf(part, 0.0, 1.0) * float(cavern.look.entity_blur) - 0.5) * 0.5   # 不到半个屏幕像素的虚就不要了，主角身边保持硬边


func _process(_d: float) -> void:
	var run = field.run
	if not field.visible or run.dungeon.rooms.is_empty() or not run.mode in [run.Mode.PLAY, run.Mode.OVER]:
		return
	var dt := clampf(run.time - _clock, 0.0, 0.1) if _clock >= 0.0 else 0.0   # 顿帧和暂停时画面跟着停
	_clock = run.time
	if _revision != run.room_revision:
		_revision = run.room_revision
		_gaits.clear()
		_bursts.clear()
	var seen := {}
	for enemy in run.enemies:
		if enemy.ai == "spider":
			seen[enemy] = true
			_follow(enemy, dt)
	for enemy in _gaits.keys():
		if not seen.has(enemy):
			_gaits.erase(enemy)
	for i in range(_bursts.size() - 1, -1, -1):
		var burst := _bursts[i]
		burst.age += dt
		var ending: float = burst.age if burst.get("ending", false) else -1.0
		if burst.age >= (CombatFx.ending_of(burst.fx) if ending >= 0.0 else CombatFx.seconds_of(burst.fx)):
			_bursts.remove_at(i)
			continue
		(under if burst.under else over).put(burst.fx, grid_at(burst.at) * Transform2D(0.0, burst.offset.round()), burst.heading, burst.age, 1.0, blur_at(burst.at), ending)
		if not burst.quiet:
			sound.follow(burst.fx, burst.key, burst.age, base_at(burst.at).origin)
	for hazard in run.hazards:
		under.put(hazard.fx, grid_at(hazard.pos), Vector2.RIGHT, hazard.fx_age(), 1.0, blur_at(hazard.pos))
		sound.follow(hazard.fx, hazard, hazard.age, base_at(hazard.pos).origin)
	for shot in run.bullets:
		if shot.shooter != "":
			_fly(run, shot)
	_afflicted(run, dt)


## 走位、招式和招式特效
func _follow(enemy, dt: float) -> void:
	var spec: Dictionary = DataRegistry.enemy(enemy.type)
	var art := SpiderArt.of(spec.spider.skin)
	var now: Dictionary = _gaits.get(enemy, {"pos": enemy.pos, "pace": 0.0, "action": "idle", "time": randf() * 2.0, "act": "", "age": 0.0, "clock": randf() * 3.0})
	_gaits[enemy] = now
	now.clock += dt
	if dt > 0.0:
		var moved: Vector2 = enemy.pos - now.pos
		now.pos = enemy.pos
		now.pace = lerpf(now.pace, moved.length() / dt, 1.0 - exp(-12.0 * dt))
		var walk := SpiderRig.speed_of(art.kind, "walk") * 2.0
		var gait := "idle"
		if now.pace > 9.0:
			gait = "run" if "run" in art.rig.actions and now.pace > walk * RUSH else "walk"
		now.action = gait
		if gait == "idle":
			now.time += dt
		else:                                              # 步子快慢跟着实际走速，脚才不打滑；后退就倒着放
			var back: float = -1.0 if moved.dot(enemy.facing) < 0.0 else 1.0
			now.time += dt * back * clampf(now.pace / (SpiderRig.speed_of(art.kind, gait) * 2.0), 0.4, 1.8)
	var action := enemy.act as String
	var age := enemy.act_age as float
	if enemy.hp <= 0.0:
		action = "death"
		age = spec.death_time - enemy.death
	elif enemy.block_flash > 0.0 and action == "":
		action = "block"
		age = 0.25 - enemy.block_flash
	var base := grid_at(enemy.pos)
	var jet: Dictionary = now.get("jet", {})               # 上一帧还在喷的火
	now.jet = {}
	if action != "":
		var attack: Dictionary = spec.spider.attacks[enemy.attack]
		var release := float(SpiderRig.spec_of(art.kind, action).get("release", 0.0)) * SpiderRig.seconds_of(art.kind, action)
		var before: float = now.age if now.act == action and age >= now.age else -1.0
		for cue: Dictionary in art.rig.fx:
			if cue.on != action or action == "death":      # 死后的毒雾由 run.hazards 播
				continue
			var aim := Vector2.from_angle(enemy.charge_angle)
			if cue.get("hold", false):                     # 喷火：跟着嘴走
				if age < attack.hold:
					var at := art.mouth(action, enemy.facing).round()
					var below: bool = enemy.facing.y < 0.0
					(under if below else over).put(cue.fx, base * Transform2D(0.0, at), aim, age, 1.0, soft_of(enemy))
					sound.follow(cue.fx, enemy, age, base * at)
					now.jet = {"key": 0, "fx": cue.fx, "at": enemy.pos, "offset": at, "heading": aim, "age": 0.0, "under": below, "quiet": true, "ending": true}
			elif before < release and age >= release:
				if action == "block":
					aim = enemy.facing
				_serial += 1
				_bursts.append({"key": _serial, "fx": cue.fx, "at": enemy.pos, "offset": aim * Vector2(1.0, SpiderAi.DEPTH) * float(cue.at[0]) - Vector2(0, cue.at[1]),
					"heading": aim, "age": age - release, "under": cue.get("under", false), "quiet": action == "block"})   # 格挡声由受击材质响
	if now.jet.is_empty() and not jet.is_empty():          # 刚停（喷完、被打断或死了）：剩下的火往前飘散
		_bursts.append(jet)
	now.act = action
	now.age = age
	var pose := pose_of(enemy)
	_follow_sfx(enemy, art, spec, now, action, age, base.origin)
	art.stamp_extras(over, base, enemy.facing, pose[0], pose[1], now.clock, _alpha(enemy, spec), soft_of(enemy))


## 蜘蛛自身的爬行脚步、前摇嘶叫与死亡声：全部走 CombatSound（自带 2D 声道和 SAME=2 / GAP 限流，扎堆不吵）
func _follow_sfx(enemy, art, spec: Dictionary, now: Dictionary, action: String, age: float, at: Vector2) -> void:
	if enemy.hp <= 0.0:
		if not now.get("dead_sfx", false) and age < 0.2:
			now.dead_sfx = true
			var pitch := clampf(1.0 / float(art.rig.scale), 0.78, 1.15)
			var heavy := str(art.kind) == "rock"
			var layers := [
				{"file": "spider_death_cry_heavy" if heavy else "spider_death_cry", "takes": 3, "volume": -1.5, "pitch": 0.96 if heavy else pitch},
				{"file": "spider_death", "takes": 3, "at": 0.08, "volume": -3.0, "pitch": pitch},
			]
			sound.follow("spider_death", [enemy, "death"], age, at, true, layers)
		return
	if action in ["pounce_windup", "spit_windup", "bite_windup"] and now.get("hiss_act", "") != action:
		now.hiss_act = action
		var hiss := [{"file": "spider_hiss", "takes": 3, "volume": -4.0, "pitch": clampf(1.05 / float(art.rig.scale), 0.80, 1.20)}]
		sound.follow("spider_hiss", [enemy, "hiss"], age, at, true, hiss)
	elif not (action in ["pounce_windup", "spit_windup", "bite_windup"]):
		now.hiss_act = ""
	if action == "" and (now.action == "walk" or now.action == "run"):
		var period := float(SpiderRig.spec_of(art.kind, now.action).get("period", 0.72))
		var half := floori(now.time / (period * 0.5))
		if int(now.get("step_half", half)) != half:
			var heavy := str(art.kind) == "rock"
			var step_layers := [{
				"file": "spider_step_heavy" if heavy else "spider_step",
				"takes": 3,
				"volume": -4.0 if heavy else -6.0,
				"pitch": 0.92 if heavy else clampf(1.0 / float(art.rig.scale), 0.85, 1.22),
			}]
			sound.follow("spider_step", [enemy, "step", half], 0.0, at, true, step_layers)
		now.step_half = half
	else:
		now.erase("step_half")


func _alpha(enemy, spec: Dictionary) -> float:
	return clampf(enemy.death / FADE, 0.0, 1.0) if enemy.hp <= 0.0 else 1.0


## 现在该画哪个动作的第几秒
func pose_of(enemy) -> Array:
	var now: Dictionary = _gaits.get(enemy, {"action": "idle", "time": 0.0})
	if enemy.hp <= 0.0:
		return ["death", DataRegistry.enemy(enemy.type).death_time - enemy.death]
	if enemy.act != "":
		return [enemy.act, enemy.act_age]
	if enemy.block_flash > 0.0:
		return ["block", 0.25 - enemy.block_flash]
	if enemy.hurt > 0.0:
		return ["hurt", 0.22 - enemy.hurt]
	return [now.action, now.time]


## 所有蜘蛛的影子，在任何角色之前画：影子落在地上，不会盖到别人身上
func draw_shades(on: CanvasItem) -> void:
	for enemy in field.run.enemies:
		if enemy.ai != "spider":
			continue
		var spec: Dictionary = DataRegistry.enemy(enemy.type)
		var pose := pose_of(enemy)
		var soft := soft_of(enemy)
		SpiderArt.of(spec.spider.skin).stamp_shade(on, grid_at(enemy.pos), enemy.facing, pose[0], pose[1], SHADE * _alpha(enemy, spec), soft + 0.6 if soft >= 0.0 else -1.0)


## 由 battlefield._draw 叫：预警圈、身子、血条
func draw_enemy(on: CanvasItem, enemy) -> void:
	var spec: Dictionary = DataRegistry.enemy(enemy.type)
	var art := SpiderArt.of(spec.spider.skin)
	var base := grid_at(enemy.pos)
	var alpha := _alpha(enemy, spec)
	var size := float(art.rig.scale)
	if enemy.phase == 1 and enemy.hp > 0.0:
		var attack: Dictionary = spec.spider.attacks[enemy.attack]
		if attack.radius > 0.0:
			_warn(on, SpiderAi.slam_center(enemy, attack), attack.radius, enemy.act_age / SpiderRig.seconds_of(art.kind, enemy.act), Color("#f2b06a"))
	var soft := soft_of(enemy)
	var gain := float(field.cavern.look.enemy_boost) if field.cavern != null else 1.0
	gain *= 1.0 + 0.5 * clampf(enemy.hurt / 0.22, 0.0, 1.0)
	var pose := pose_of(enemy)
	var tint := SpiderArt.pack_flash(Color(gain, gain, gain, alpha), field.combat_feedback.flash_of(enemy))
	art.stamp(on, grid_at(enemy.pos + field.combat_feedback.jolt_of(enemy)), enemy.facing, pose[0], pose[1], tint, soft)
	if enemy.hp > 0.0 and enemy.hp < enemy.max_hp:
		on.draw_set_transform_matrix(base)
		var bar := Rect2(Vector2(-9.0 * size, -31.0 * size), Vector2(18.0 * size, 1.5))
		on.draw_rect(bar, Color("#100e17"))
		bar.size.x *= enemy.hp / enemy.max_hp
		on.draw_rect(bar, spec.color_val)


## 地上的预警圈，大小就是判定范围；progress 0～1 从中间铺满
func _warn(on: CanvasItem, at: Vector2, radius: float, progress: float, color: Color) -> void:
	on.draw_set_transform_matrix(base_at(at) * Transform2D(0.0, Vector2(0.5, 0.5 * SpiderAi.DEPTH), 0.0, Vector2.ZERO))
	on.draw_circle(Vector2.ZERO, radius * clampf(progress, 0.0, 1.0), Color(color, 0.16))
	on.draw_arc(Vector2.ZERO, radius, 0.0, TAU, 40, Color(color, 0.55), 2.0)


## 弹体的落点圈，画在角色下面
## 被身前高物挡住的那部分身子：X 光层用（白色剪影，着色器按高物层 alpha 只留被挡像素）
func draw_xray(on: CanvasItem, enemy) -> void:
	var spec: Dictionary = DataRegistry.enemy(enemy.type)
	var art := SpiderArt.of(spec.spider.skin)
	var pose := pose_of(enemy)
	art.stamp(on, grid_at(enemy.pos), enemy.facing, pose[0], pose[1], Color(1.0, 1.0, 1.0, _alpha(enemy, spec)), -1.0)


func draw_marks(on: CanvasItem) -> void:
	for shot in field.run.bullets:
		var attack: Dictionary = field.run.shot_attack(shot)
		if not attack.is_empty() and attack.lob:
			_warn(on, shot.pos + shot.velocity * shot.life, attack.pool.radius, 1.0 - shot.life / shot.max_life, DataRegistry.ailment(attack.ailment).color)


## 弹体：从嘴的高度飞出，抛射的划一道弧落到地上，直飞的保持在胸口高度
func _fly(run, shot) -> void:
	var attack: Dictionary = run.shot_attack(shot)
	var spec: Dictionary = DataRegistry.spider_rig().shots[attack.shot]
	var t := clampf(1.0 - shot.life / shot.max_life, 0.0, 1.0)
	var height := 9.0
	var climb := 0.0                                   # 弹头随弧线抬头低头
	if attack.lob:
		var arc: float = shot.velocity.length() * shot.max_life * 0.09
		height = 9.0 * (1.0 - t) + 4.0 * arc * t * (1.0 - t)
		climb = (4.0 * arc * (1.0 - 2.0 * t) - 9.0) / shot.max_life * 2.0
	var art := SpiderArt.of(DataRegistry.enemy_by_id(shot.shooter).spider.skin)
	var way: Vector2 = shot.velocity.normalized()
	var facing := SpiderAi.diagonal(way.angle())
	var start := art.mouth("spit", facing) - way * float(DataRegistry.enemy_by_id(shot.shooter).radius) * 0.5 + Vector2(0.0, 9.0)
	var lift := start * (1.0 - smoothstep(0.0, 0.3, shot.age)) - Vector2(0.0, height)   # 从嘴里出来，再并到弹道上
	var base := grid_at(shot.pos) * Transform2D(0.0, lift.round())
	var aim: Vector2 = shot.velocity - Vector2(0.0, climb)
	var mouth: Vector2 = grid_at(shot.pos - shot.velocity * shot.age) * (start - Vector2(0.0, 9.0))
	var flown := maxf(0.0, (base.origin - mouth).dot(aim.normalized())) * 0.5   # 画面上离嘴多远，尾巴就只长出多长
	(under if facing.y < 0.0 and shot.age < 0.35 else over).put(spec.fx, base, aim, minf(shot.age, flown / float(DataRegistry.combat_fx(spec.fx).launch)), 1.0, blur_at(shot.pos))
	sound.follow(spec.fx, shot, shot.age, base.origin)


## 主角身上的状态特效。挣脱或到时间后，缠身的特效接着播断开那段，循环的直接收掉
func _afflicted(run, dt: float) -> void:
	var wanted := {}
	for id: String in run.player.ailments:
		var spec := DataRegistry.ailment(id)
		if spec.fx == "":                                  # 踩在网上的减速：网本身就看得见，身上不另挂特效
			continue
		wanted[spec.fx] = maxf(wanted.get(spec.fx, 0.0), spec.fade)
		if not DataRegistry.combat_fx(spec.fx).loop:
			_since[spec.fx] = {"age": spec.seconds - float(run.player.ailments[id].left), "fade": wanted[spec.fx], "tail": spec.seconds}
		elif not _since.has(spec.fx):
			_since[spec.fx] = {"age": 0.0, "fade": spec.fade, "tail": 0.0}
	var base := grid_at(run.player.pos)
	for fx: String in _since.keys():
		var now: Dictionary = _since[fx]
		var loop: bool = DataRegistry.combat_fx(fx).loop
		if not wanted.has(fx) or loop:
			now.age += dt
		var ending := -1.0
		if wanted.has(fx):
			now.erase("off")
		else:
			now.age = maxf(now.age, now.tail)
			now.off = now.get("off", 0.0) + dt
			if loop:
				ending = now.off
			if run.player.hp <= 0.0 or (now.off >= CombatFx.ending_of(fx) if loop else now.age >= CombatFx.seconds_of(fx)):
				_since.erase(fx)
				continue
		over.put(fx, base, Vector2.RIGHT, now.age, now.fade, -1.0, ending)
		if ending < 0.0:
			sound.follow(fx, fx, now.age, base.origin)
