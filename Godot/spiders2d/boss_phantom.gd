class_name BossPhantom
extends Node2D
## 大卡技能的 Boss 虚影：像从异世界把它召来，只有出招的头和前爪现出实形，后面的身体碎成粒子。借那只 Boss 自己的骨架和动作
## （cards.json 的 skill.phantom）。只读 run.cards，不改玩法。
## 不进 run.enemies，也不走 ReaperTroop：那边的转身、惯性、受击、影子都用不上，这里只按技能进行到哪一秒摆姿势。
## 没装 Spine 运行库、骨架还没读完时什么都不画，battlefield 的范围圈照常。

const CORE := ["head", "eyes", "fang_", "arm_", "forearm_", "scythe", "trail_", "spark_"]   # 现出实形的槽位开头；其余都归身体
const CORE_BONES := ["head", "arm_L", "forearm_L", "scythe_L", "scythe_tip_L", "arm_R", "forearm_R", "scythe_R", "scythe_tip_R"]
const BODY_BONES := ["body", "abdomen", "belly_tail", "belly_top", "belly_low", "belly_L", "belly_R",
	"femur_L1", "tibia_L1", "femur_L2", "tibia_L2", "claw_L2", "femur_L3", "tibia_L3", "claw_L3",
	"femur_R1", "tibia_R1", "femur_R2", "tibia_R2", "claw_R2", "femur_R3", "tibia_R3", "claw_R3"]
const FADE_IN := 0.12
const FADE_OUT := 0.28
const LEAD := 0.16                                     # 回响那一下提前多久现形
const NEAR := 4.0                                      # 身体离头多远开始碎、多远碎光（骨架单位）
const FAR := 32.0
const FLOW := 46.0                                     # 碎粒每秒往后流多远（像素）
const BODY := 0.70                                     # 身体和核心各多不透明、多亮
const EDGE := 0.96
const GLOW := 1.15
const MOTES := 560.0                                   # 每秒冒多少粒
const MOST := 420
const KICK := 52.0                                     # 冲锋每冲出这么远（像素）蹬起一股土，和负岳蛛一样

var field: Node2D
var sound := CombatSound.new()
var _rigs := {}                                        # 大卡 id → Rig
var _poses := {}                                       # 大卡 id → 这一帧的 {at, way, gone, stage}
var _motes: Array[Dictionary] = []                     # 飞着的粒子：{at 地图位置, off 离那里多少像素, speed, age, life, size, color}
var _due := 0.0                                        # 攒着还没冒的粒数
var _clock := -1.0
var _rng := RandomNumberGenerator.new()                # 只管画面，不动 run 的随机源
var _seen := 0                                         # 已经放过特效和声音的最后一下
var _kicked := Vector2.INF                             # 冲锋的上一股土在哪


class Rig:
	var scale := 0.0
	var spec := {}
	var soul := Color.WHITE
	var ahead := 0.0                                   # 整只往前探多少，头和前爪好露在主角身前
	var anchor := Vector2.ZERO                         # 脚下中心在画布的哪个点
	var layers: Array[SubViewport] = []                # 身体、核心
	var looks: Array[ShaderMaterial] = []
	var sprites: Array[Dictionary] = []                # 每层：朝向 → SpineSprite
	var view := ""
	var act := ""


func _ready() -> void:
	add_child(sound)


func ready_for(card: String) -> bool:
	return _rigs.has(card)


func _process(_d: float) -> void:
	var run = field.run
	for big: Dictionary in run.meta.deck_cards():      # 骨架要读一两秒，人还在镇上就先读，免得开局头一下没有虚影
		if not DataRegistry.big_card(big.card).skill.phantom.is_empty():
			ReaperTroop.preload_bones(DataRegistry.big_card(big.card).boss, true)
	if not field.visible or run.dungeon.rooms.is_empty():
		return
	var dt := clampf(run.time - _clock, 0.0, 0.1) if _clock >= 0.0 else 0.0   # 顿帧和暂停时画面跟着停
	_clock = run.time
	_sync(run)
	_poses.clear()
	for burst: Dictionary in run.cards.bursts:
		var p: Dictionary = burst.skill.phantom
		if not p.is_empty():
			_put(run, burst.skill, p.strike, p.hit_at + burst.age, burst.angle, burst.pos, 1.0 - (run.cards.BURST_TIME - burst.age) / FADE_OUT, "scatter")
	for echo: Dictionary in run.cards.echoes:
		if echo.left < LEAD:
			_wind_up(run, echo.skill, echo.angle, echo.left, LEAD - echo.left)
	if not run.cards.rush.is_empty():
		var rush: Dictionary = run.cards.rush
		if not rush.skill.phantom.is_empty():
			_put(run, rush.skill, rush.skill.phantom.run, rush.age, rush.angle, run.player.pos, 0.0, "trail")
	if not run.cards.cast.is_empty():
		var cast: Dictionary = run.cards.cast
		_wind_up(run, cast.skill, cast.angle, cast.left, cast.skill.windup - cast.left)
	_drift(dt)
	_effects(run)


## 出战的大卡先把骨架读好、画布开好，按下去那一刻不卡；范围变了就按新大小重开
func _sync(run) -> void:
	if not ReaperTroop.supported():
		return
	var worn := {}
	for big: Dictionary in run.cards.deck:
		var def := DataRegistry.big_card(big.card)
		if def.skill.phantom.is_empty():
			continue
		worn[big.card] = true
		var scale: float = def.skill.phantom.scale * run.cards.skill_of(big).radius / def.skill.radius
		if _rigs.has(big.card) and is_equal_approx(_rigs[big.card].scale, scale):
			continue
		ReaperTroop.preload_bones(def.boss, true)
		var spec: Dictionary = DataRegistry.enemy_by_id(def.boss).reaper
		var bones: Dictionary = ReaperTroop.bones_of(spec.bones)
		if not bones.is_empty():
			_close(big.card)
			_rigs[big.card] = _open(spec, bones, scale, def)
	for card: String in _rigs.keys():
		if not worn.has(card):
			_close(card)


func _close(card: String) -> void:
	if _rigs.has(card):
		for layer: SubViewport in _rigs[card].layers:
			layer.queue_free()
		_rigs.erase(card)


func _open(spec: Dictionary, bones: Dictionary, scale: float, def: Dictionary) -> Rig:
	var rig := Rig.new()
	rig.scale = scale
	rig.spec = spec
	var dot: float = scale / spec.dot
	rig.anchor = (-spec.span.position * dot).round()
	rig.soul = Color.from_hsv(def.color_val.h, clampf(def.color_val.s * 1.15, 0.55, 0.72), 0.90)
	rig.ahead = def.skill.phantom.ahead
	for core: bool in [false, true]:
		var look := ShaderMaterial.new()
		look.shader = preload("res://spiders2d/phantom_pixel.gdshader")
		look.set_shader_parameter("soul", rig.soul)
		look.set_shader_parameter("light", def.skill.phantom.light)
		if not core:
			look.set_shader_parameter("near", NEAR * dot)
			look.set_shader_parameter("far", FAR * dot)
		var layer := SubViewport.new()
		layer.size = Vector2i((spec.span.size * dot).ceil())
		layer.transparent_bg = true
		layer.disable_3d = true
		layer.render_target_update_mode = SubViewport.UPDATE_ONCE
		add_child(layer)
		var sprites := {}
		for view: String in ReaperTroop.VIEWS:
			var sprite: Node2D = ClassDB.instantiate("SpineSprite")
			sprite.set("skeleton_data_res", bones[view])
			sprite.set("update_mode", ReaperTroop.MANUAL)
			sprite.set("normal_material", look)
			sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			sprite.scale = Vector2.ONE * dot / float(DataRegistry.spider_boss().ppu)
			sprite.position = rig.anchor
			sprite.visible = false
			sprite.connect("before_world_transforms_change", _split.bind(core))
			layer.add_child(sprite)
			sprites[view] = sprite
		rig.layers.append(layer)
		rig.looks.append(look)
		rig.sprites.append(sprites)
	return rig


## 这一层只留核心，或者只留核心以外的部分：不要的槽位颜色写成全透明，着色器整点丢掉
func _split(sprite: Object, core: bool) -> void:
	for slot: Object in sprite.call("get_skeleton").call("get_slots"):
		var data: Object = slot.call("get_data")
		var name: String = data.call("get_slot_name") if data.has_method("get_slot_name") else data.call("get_name")
		if CORE.any(func(head: String) -> bool: return name.begins_with(head)) != core:
			slot.call("get_pose").call("set_color", Color(1.0, 1.0, 1.0, 0.0))


## 起手：播到打中的前一刻，倒着从剩余时间推
func _wind_up(run, skill: Dictionary, angle: float, left: float, age: float) -> void:
	var p: Dictionary = skill.phantom
	if not p.is_empty():
		_put(run, skill, p.windup, lerpf(p.to, p.from, clampf(left / skill.windup, 0.0, 1.0)), angle, run.player.pos, 1.0 - age / FADE_IN, "gather")


## 把某张卡的虚影摆成 act 的第 time 秒，gone 是散掉几成，stage 是粒子怎么飞（见 _emit）。同一张卡一帧只有一个，后叫的盖掉先叫的
func _put(run, skill: Dictionary, act: String, time: float, angle: float, at: Vector2, gone: float, stage: String) -> void:
	if not _rigs.has(skill.card):
		return
	var rig: Rig = _rigs[skill.card]
	var move: Dictionary = DataRegistry.boss_moves(rig.spec.moves)[act]
	var way := Vector2.from_angle(run._fan_angle(at, angle))
	var heading := ReaperAi.to_ground(way, rig.spec).angle()
	var view: String = ReaperTroop.VIEWS[posmod(roundi(heading / (PI / 4.0)), 8)]
	for sprites: Dictionary in rig.sprites:
		var sprite: Node2D = sprites[view]
		var state: Object = sprite.call("get_animation_state")
		if rig.view != view or rig.act != act:
			if rig.view != "":
				sprites[rig.view].visible = false
			sprite.visible = true
			state.call("clear_tracks")
			sprite.call("get_skeleton").call("set_to_setup_pose")
			state.call("set_animation", act, bool(move.loop), 0)
		state.call("get_track", 0).call("set_track_time", time if move.loop else minf(time, move.seconds - 0.001))
		sprite.call("update_skeleton", 0.0)
	rig.view = view
	rig.act = act
	gone = clampf(gone, 0.0, 1.0)
	for i in 2:
		rig.layers[i].render_target_update_mode = SubViewport.UPDATE_ONCE
		rig.looks[i].set_shader_parameter("gone", gone)
		rig.looks[i].set_shader_parameter("heart", _bone(rig, "head") + rig.anchor)
		rig.looks[i].set_shader_parameter("flow", (_back(way) * FLOW * fposmod(_clock, 60.0)).round())
	_poses[skill.card] = {"at": at + way * rig.ahead, "way": way, "gone": gone, "stage": stage}


## 骨头离脚下多远（画布的点）
func _bone(rig: Rig, bone: String) -> Vector2:
	return rig.sprites[0][rig.view].call("get_global_bone_transform", bone).origin - rig.anchor


## 画面上身后是哪边
static func _back(way: Vector2) -> Vector2:
	return (way * Vector2(-1.0, -0.6)).normalized()


## 粒子往前飞一步，再补新的
func _drift(dt: float) -> void:
	for i in range(_motes.size() - 1, -1, -1):
		var mote := _motes[i]
		mote.age += dt
		mote.off += mote.speed * dt
		if mote.age >= mote.life:
			_motes.remove_at(i)
	if _poses.is_empty():
		_due = 0.0
		return
	_due += MOTES * dt
	while _due >= 1.0:
		_due -= 1.0
		for card: String in _poses:
			if _motes.size() < MOST:
				_emit(_rigs[card], _poses[card])


## 冒一粒。gather 起手：从身后更远处聚到身体上；trail 冲锋：留在原地慢慢散；scatter 打完：往后往上飞走，核心散的时候也从头和爪子上冒
func _emit(rig: Rig, pose: Dictionary) -> void:
	var core: bool = pose.stage == "scatter" and _rng.randf() < pose.gone
	var names: Array = CORE_BONES if core else BODY_BONES
	var loose := (3.0 if core else 7.0) * rig.scale
	var spot := _bone(rig, names[_rng.randi_range(0, names.size() - 1)]) * float(rig.spec.dot)
	spot += Vector2.from_angle(_rng.randf() * TAU) * sqrt(_rng.randf()) * loose
	var back := _back(pose.way)
	var mote := {"at": pose.at, "off": spot, "speed": Vector2.ZERO, "age": 0.0, "life": _rng.randf_range(0.18, 0.34), "size": float(_rng.randi_range(1, 3)) * 2.0,
		"color": rig.soul.lerp(Color.WHITE, _rng.randf_range(0.05, 0.6))}
	match pose.stage:
		"gather":
			mote.off += back * _rng.randf_range(30.0, 95.0) + Vector2(_rng.randf_range(-16.0, 16.0), _rng.randf_range(-34.0, 6.0))
			mote.speed = (spot - mote.off) / mote.life
		"trail":
			mote.speed = back * _rng.randf_range(10.0, 60.0) + Vector2(0.0, _rng.randf_range(-40.0, 0.0))
			mote.life *= 1.5
		_:
			mote.speed = back * _rng.randf_range(30.0, 130.0) + Vector2(_rng.randf_range(-20.0, 20.0), _rng.randf_range(-80.0, -10.0))
			mote.life *= 1.7
	_motes.append(mote)


## 冲锋蹬起的土、砸地的冲击波、剪到和砸到的那一声，都用那只 Boss 自己的
func _effects(run) -> void:
	var troop: ReaperTroop = field.reapers
	var rush: Dictionary = run.cards.rush
	if rush.is_empty() or not rush.skill.phantom.get("fx", {}).has("trail"):
		_kicked = Vector2.INF
	else:
		if not _kicked.is_finite():
			_kicked = run.player.pos
			if rush.skill.phantom.fx.has("start"):
				troop.burst(rush.skill.phantom.fx.start, _kicked)
		while _kicked.distance_to(run.player.pos) >= KICK:
			_kicked = _kicked.move_toward(run.player.pos, KICK)
			troop.burst(rush.skill.phantom.fx.trail, _kicked)
	_seen = mini(_seen, run.cards.strikes)
	for burst: Dictionary in run.cards.bursts:
		var p: Dictionary = burst.skill.phantom
		if burst.id <= _seen or p.is_empty():
			continue
		_seen = burst.id
		for key: String in ["strike", "debris"]:         # 都垫在脚下：盖在身上会把主角和虚影一起埋住
			if p.fx.has(key):
				troop.burst(p.fx[key], burst.pos, burst.skill.radius / ColossusLook.FX_RADIUS.get(p.fx[key], burst.skill.radius))
		var layers: Array = DataRegistry.enemy_by_id(DataRegistry.big_card(burst.skill.card).boss).reaper.sounds.get(p.hit, [])
		sound.follow("card_" + p.hit, ["card", burst.id], 0.0, burst.pos, true, layers)


## 由 battlefield._draw 叫，主角前后各一次：粒子和身体垫在后面；头和前爪盖在前面，朝上打时它们比主角远，也垫到后面
func draw(on: CanvasItem, front: bool) -> void:
	if not front:
		_draw_motes(on)
	for card: String in _poses:
		var rig: Rig = _rigs[card]
		var pose: Dictionary = _poses[card]
		var far: bool = pose.way.y < -0.3
		for i in 2:
			if front != (i == 1 and not far):
				continue
			on.draw_set_transform_matrix(field.spiders.grid_at(pose.at, rig.spec.dot))
			on.draw_texture(rig.layers[i].get_texture(), -rig.anchor, Color(GLOW, GLOW, GLOW, EDGE if i == 1 else BODY))


func _draw_motes(on: CanvasItem) -> void:
	var bases := {}                                    # 同一处冒的共用一个变换
	for mote in _motes:
		if not bases.has(mote.at):
			bases[mote.at] = field.spiders.grid_at(mote.at, 1.0)
		var t: float = mote.age / mote.life
		var size: float = maxf(2.0, roundf(mote.size * (1.0 - t * 0.6)))
		on.draw_set_transform_matrix(bases[mote.at])
		on.draw_rect(Rect2((mote.off * 0.5).round() * 2.0, Vector2(size, size)), Color(mote.color.r * GLOW, mote.color.g * GLOW, mote.color.b * GLOW, minf(1.0, minf(t * 6.0, (1.0 - t) * 2.0))))
