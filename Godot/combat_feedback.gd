extends Node

const Data = preload("res://data_registry.gd")

@export_group("Hit Sparks")
@export_range(0.0, 0.25, 0.001, "suffix:s") var spark_duration := 0.110
@export_range(0.0, 40.0, 1.0, "suffix:px") var spark_size := 25.0
@export_group("Blood Spray")
@export_range(0.0, 0.40, 0.001, "suffix:s") var blood_duration := 0.180
@export_range(0.0, 48.0, 1.0, "suffix:px") var blood_reach := 26.0
@export_group("Hit Stop")
@export_range(0.0, 0.15, 0.001, "suffix:s") var stop_duration := 0.090
@export_range(0.0, 0.15, 0.001, "suffix:s") var armored_stop_duration := 0.110
@export_range(0.0, 0.15, 0.001, "suffix:s") var recovery_duration := 0.060
@export_range(0.0, 1.0, 0.01) var recovery_initial_speed := 0.45
@export_range(0.0, 0.4, 0.005, "suffix:s") var stop_limit := 0.20                       # 再重也不停更久
@export_range(0.0, 0.4, 0.005, "suffix:s") var chain_window := 0.12                     # 刚停完这么快又打中：横扫一群怪，是同一刀
@export_range(0.0, 1.0, 0.05) var chain_stop := 0.4                                     # 这种只停几成，不然一路卡过去
@export_group("Hit Flash")
@export_range(0.0, 0.2, 0.005, "suffix:s") var flash_hold := 0.05
@export_range(0.0, 0.3, 0.005, "suffix:s") var flash_duration := 0.12
@export_range(0.0, 8.0, 0.5, "suffix:px") var jolt_distance := 3.0                      # 定住时挨打的来回颤多远
@export_group("Hit Mark")
@export_range(0.0, 0.3, 0.005, "suffix:s") var mark_duration := 0.12
@export_range(0.0, 80.0, 1.0, "suffix:px") var mark_length := 44.0
@export_group("Performance")
@export_range(1, 32, 1) var max_visible_impacts := 12
@export_group("Knockback")
@export_range(0.0, 2.0, 0.05) var knockback_scale := 1.0
@export_group("Screen Shake")
@export_range(0.0, 0.25, 0.001, "suffix:s") var shake_duration := 0.100
@export_range(0.0, 12.0, 0.1, "suffix:px") var shake_distance := 2.0
@export_group("Hit Audio")
@export var flesh_sound: AudioStream
@export var metal_sound: AudioStream
@export var material_sounds: Dictionary = {}
@export_range(-40.0, 0.0, 0.5, "suffix:dB") var sound_volume := -3.0
@export_range(0.0, 0.20, 0.001, "suffix:s") var sound_interval := 0.042

class Impact:
	var position: Vector2
	var direction: Vector2
	var material_id: String
	var armored: bool
	var spark: bool
	var spark_scale: float
	var spark_color: Color
	var spark_core_color: Color
	var blood: bool
	var blood_color: Color
	var blood_dark_color: Color
	var blood_drop_color: Color
	var age := 0.0                                     # 顿帧时走得慢
	var clock := 0.0                                   # 真实时间：闪白和颤动不跟着停
	var hold := 0.0
	var flash := 1.0
	var mark := 1.0                                    # 刀痕、火花、血柱放大几倍
	var mark_angle := 0.0
	var jolt_amp := 1.0                                # 受击颤动幅度倍率（材质性格）
	var jolt_hz := 15.0                                # 受击颤动频率
	var shake_time := 1.0                              # 震屏时长倍率

	func _init(at: Vector2, heading: Vector2, mat: Dictionary) -> void:
		position = at
		direction = heading
		material_id = str(mat.get("id", "flesh"))
		armored = bool(mat.get("armored", false))
		spark = bool(mat.get("spark", true))
		spark_scale = float(mat.get("spark_scale", 1.20 if armored else 0.90))
		spark_color = mat.get("spark_color", Color("#f5a52a"))
		spark_core_color = mat.get("spark_core_color", Color("#fff4bd"))
		blood = bool(mat.get("blood", not armored))
		blood_color = mat.get("blood_color", Color("#e3314c"))
		blood_dark_color = mat.get("blood_dark_color", Color("#8c1631"))
		blood_drop_color = mat.get("blood_drop_color", Color("#c62643"))
		flash = float(mat.get("flash", 1.0))
		mark_angle = heading.angle() + PI * 0.5 + randf_range(-0.65, 0.65)      # 每一刀斜得不一样
		jolt_amp = float(mat.get("jolt_amp", 1.0))
		jolt_hz = float(mat.get("jolt_hz", 15.0))
		shake_time = float(mat.get("shake_time", 1.0))

# Fan angle, relative distance and width of each streak.
const SPARK_RAYS := [Vector3(-0.31, 1.0, 2.5), Vector3(0.34, 0.66, 1.5),
	Vector3(-0.95, 0.46, 1.5), Vector3(1.02, 0.37, 1.0), Vector3(2.55, 0.30, 1.0)]
const BLOOD_RAYS := [Vector3(0.0, 0.91, 5.0), Vector3(0.49, 0.71, 4.0),
	Vector3(-0.65, 0.76, 3.0), Vector3(0.96, 0.54, 3.0), Vector3(-1.23, 0.44, 2.0),
	Vector3(1.62, 0.39, 2.0), Vector3(-2.47, 0.34, 2.0)]

var _impacts: Dictionary[RefCounted, Impact] = {}
var _stop_remaining := 0.0
var _recovery_remaining := 0.0
var _shake_remaining := 0.0
var _shake_total := 0.100
var _shake_axis := Vector2.RIGHT
var _shake_scale := 1.0
var _shake_oscillate := false
var _rumble := 0.0                                     # 地面持续抖动：幅度（像素）、还剩多久、走到哪
var _rumble_remaining := 0.0
var _rumble_clock := 0.0
var _sound_remaining := 0.0
var _flesh_player := AudioStreamPlayer.new()
var _metal_player := AudioStreamPlayer.new()
var _sound_players: Dictionary = {}
var _layer_players: Dictionary = {}                    # 重量、暴击、击杀的叠加声：materials.json 的 impact
var _accent_remaining := 0.0
var _since_stop := 1.0
var debris := HitDebris.new()

const HIT_BUS := &"Hit"

func _ready() -> void:
	_open_bus()
	_flesh_player.stream = flesh_sound
	_metal_player.stream = metal_sound
	_register_player("flesh", _flesh_player)
	_register_player("metal", _metal_player)
	for mat: Dictionary in Data.materials():
		var key := str(mat.get("sound_key", mat.get("id", "")))
		if key.is_empty():
			continue
		var stream: AudioStream = material_sounds.get(key, null)
		if stream == null:
			stream = _material_stream(mat)
		if _sound_players.has(key):
			var existing: AudioStreamPlayer = _sound_players[key]
			if existing.stream == null and stream != null:
				existing.stream = stream
		elif stream != null:
			var voice := AudioStreamPlayer.new()
			voice.stream = stream
			_register_player(key, voice)
	for entry: Dictionary in Data.impact_tiers() + [Data.impact_extra("crit"), Data.impact_extra("kill")]:
		var stream := _material_stream(entry)
		if stream != null:
			var voice := AudioStreamPlayer.new()
			voice.stream = stream
			voice.bus = HIT_BUS
			voice.max_polyphony = 2
			add_child(voice)
			_layer_players[entry.id] = voice

## 打击声走自己的总线：几层叠在一起会超过满幅，用限幅器压住，不削波
func _open_bus() -> void:
	if AudioServer.get_bus_index(HIT_BUS) >= 0:
		return
	AudioServer.add_bus()
	var index := AudioServer.bus_count - 1
	AudioServer.set_bus_name(index, HIT_BUS)
	AudioServer.set_bus_send(index, &"Master")
	var limiter := AudioEffectHardLimiter.new()
	limiter.ceiling_db = -1.0
	AudioServer.add_bus_effect(index, limiter)

## 只有一个文件就直接用，有几个变体就每次随机换一个
func _material_stream(mat: Dictionary) -> AudioStream:
	var takes := Array(Data.material_sounds(mat)).filter(func(path: String) -> bool: return ResourceLoader.exists(path))
	if takes.is_empty():
		return null
	if takes.size() == 1:
		return load(takes[0]) as AudioStream
	var mixed := AudioStreamRandomizer.new()
	mixed.playback_mode = AudioStreamRandomizer.PLAYBACK_RANDOM_NO_REPEATS
	for path: String in takes:
		mixed.add_stream(-1, load(path))
	return mixed

func _register_player(key: String, voice: AudioStreamPlayer) -> void:
	voice.volume_db = sound_volume
	voice.max_polyphony = 3
	voice.bus = HIT_BUS
	if voice.get_parent() != self:
		add_child(voice)
	_sound_players[key] = voice

func on_enemy_hit(target: RefCounted, position: Vector2, direction: Vector2, armored: bool) -> void:
	on_material_hit(target, position, direction, "metal" if armored else "flesh")

## weight 是这一下有多重，落在 materials.json 的 impact 哪一档，就按哪档放大材质自己的反馈
func on_material_hit(target: RefCounted, position: Vector2, direction: Vector2,
		material_id: String, apply_hit_stop := true, weight := 1.0, crit := false, killed := false) -> void:
	var mat := Data.material(material_id)
	var tier := Data.impact_tier(weight)
	var extras: Array[Dictionary] = []
	if crit:
		extras.append(Data.impact_extra("crit"))
	if killed:
		extras.append(Data.impact_extra("kill"))
	var feel := {"shake": tier.shake, "debris": tier.debris, "mark": tier.mark}
	for extra in extras:
		for key: String in feel:
			feel[key] *= extra[key]
	var axis := direction.normalized() if not direction.is_zero_approx() else Vector2.RIGHT
	var hold := _hold_of(mat, material_id, tier, extras) if apply_hit_stop else 0.0
	var impact := Impact.new(position, axis, mat)
	impact.hold = hold
	impact.flash *= tier.flash
	impact.mark = feel.mark
	_impacts[target] = impact
	debris.burst(position, axis, mat.debris, feel.debris)
	if hold > 0.0:
		_stop_remaining = maxf(_stop_remaining, hold)
		_recovery_remaining = recovery_duration
	var kick: float = float(mat.get("shake_scale", 1.0)) * feel.shake
	if _shake_remaining <= 0.0 or kick > _shake_scale * _shake_decay():      # 更猛的一下顶掉还没停的
		_shake_oscillate = tier.shake >= 3.0                                  # 重击来回震，普通一刀只往前顶
		_shake_total = shake_duration * (1.8 if _shake_oscillate else 1.0) * float(mat.get("shake_time", 1.0))
		_shake_remaining = _shake_total
		_shake_axis = axis
		_shake_scale = kick
	_play_hit(mat, tier, extras)

func _hold_of(mat: Dictionary, material_id: String, tier: Dictionary, extras: Array[Dictionary]) -> float:
	var armored := bool(mat.get("armored", false))
	var hold := float(mat.get("stop_duration", -1.0))
	if hold < 0.0:
		hold = armored_stop_duration if armored else stop_duration
	hold *= tier.stop
	for extra in extras:
		hold += extra.stop_add
	if _stop_remaining <= 0.0 and _since_stop < chain_window:
		hold *= chain_stop
	return minf(hold, stop_limit)

func _play_hit(mat: Dictionary, tier: Dictionary, extras: Array[Dictionary]) -> void:
	if _sound_remaining <= 0.0:
		var voice := _resolve_voice(mat)
		if voice != null and voice.stream != null:
			voice.pitch_scale = randf_range(float(mat.get("pitch_min", 1.0)), float(mat.get("pitch_max", 1.0))) * tier.pitch
			voice.volume_db = sound_volume + tier.volume_db + randf_range(-1.2, 0.4)
			for extra in extras:
				voice.pitch_scale *= extra.pitch
				voice.volume_db += extra.volume_db
			voice.play()
			_play_layer(tier, mat)
			_sound_remaining = sound_interval
	if _accent_remaining <= 0.0 and not extras.is_empty():      # 一刀砍死好几只只响一次
		for extra in extras:
			_play_layer(extra, mat)
		_accent_remaining = 0.07

func _play_layer(entry: Dictionary, mat: Dictionary) -> void:
	var voice: AudioStreamPlayer = _layer_players.get(entry.id)
	if voice == null or (entry.cut_only and not mat.get("cuttable", false)):      # 刀切进去的声音，石头铁甲切不动，不叠
		return
	voice.pitch_scale = randf_range(0.93, 1.07)
	voice.volume_db = sound_volume + entry.layer_db + randf_range(-1.0, 0.5)
	voice.play()

func _resolve_voice(mat: Dictionary) -> AudioStreamPlayer:
	for key in [str(mat.get("sound_key", "")), str(mat.get("fallback_sound_key", "")), "flesh"]:
		if key.is_empty() or not _sound_players.has(key):
			continue
		var voice: AudioStreamPlayer = _sound_players[key]
		if voice.stream != null:
			return voice
	return null

func advance(dt: float) -> float:
	var frozen_dt := minf(_stop_remaining, dt)
	_stop_remaining -= frozen_dt
	var simulation_dt := dt - frozen_dt
	if _recovery_remaining > 0.0 and recovery_duration > 0.0:
		var ramp_dt := minf(_recovery_remaining, simulation_dt)
		var average_remaining := _recovery_remaining - ramp_dt * 0.5
		simulation_dt -= ramp_dt * (1.0 - recovery_initial_speed) * average_remaining / recovery_duration
		_recovery_remaining -= ramp_dt
	_shake_remaining = maxf(0.0, _shake_remaining - dt)
	_rumble_remaining = maxf(0.0, _rumble_remaining - dt)
	_rumble_clock = fposmod(_rumble_clock + dt, 100.0)
	_sound_remaining = maxf(0.0, _sound_remaining - dt)
	_accent_remaining = maxf(0.0, _accent_remaining - dt)
	_since_stop = dt - frozen_dt if frozen_dt > 0.0 else _since_stop + dt
	debris.advance(dt - frozen_dt * 0.6)              # 定住时碎屑还在慢慢飞，看得清溅开的样子
	for target: RefCounted in _impacts.keys():
		var impact: Impact = _impacts[target]
		# Sparks still move through the hold, then carry through the follow-through.
		impact.age += dt - frozen_dt * 0.45
		impact.clock += dt
		var spark_life := spark_duration if impact.spark else 0.0
		var blood_life := blood_duration if impact.blood else 0.0
		var duration := maxf(maxf(spark_life, blood_life), maxf(mark_duration, flash_duration))
		if impact.age >= duration and _stop_remaining <= 0.0:
			_impacts.erase(target)
	return simulation_dt

func holds_impact_target(target: RefCounted) -> bool:
	return _stop_remaining > 0.0 and _impacts.has(target)

func frozen() -> bool:
	return _stop_remaining > 0.0

## 这个目标现在该白到几成：先全白一小会儿，再退掉
func flash_of(target: RefCounted) -> float:
	var impact: Impact = _impacts.get(target)
	return impact.flash * (1.0 - smoothstep(flash_hold, flash_duration, impact.clock)) if impact != null else 0.0

## 定住时挨打的那个沿着刀的方向来回颤，越颤越小；只动画面，不动判定
func jolt_of(target: RefCounted) -> Vector2:
	var impact: Impact = _impacts.get(target)
	if impact == null or impact.clock >= impact.hold or not frozen():
		return Vector2.ZERO
	var phase := clampf(impact.clock / maxf(impact.hold, 0.001), 0.0, 1.0)
	var decay := 1.0 - 0.6 * phase
	var wave := cos(TAU * impact.jolt_hz * impact.clock)
	return impact.direction * (jolt_distance * impact.jolt_amp * sqrt(impact.mark) * decay * wave)

## 地上的血迹：在任何角色之前画
func draw_ground(canvas: Node2D) -> void:
	debris.draw_ground(canvas)

func draw_impacts(canvas: Node2D) -> void:
	# 同屏多目标命中时只画最新的一批命中特效，防止手机端多边形绘制瞬间暴涨
	var visible := 0
	var pending: Array = _impacts.values()
	for i in range(pending.size() - 1, -1, -1):
		var impact: Impact = pending[i]
		var has_blood := impact.blood and blood_reach > 0.0 and impact.age < blood_duration
		var has_spark := impact.spark and impact.spark_scale > 0.0 and spark_size > 0.0 and impact.age < spark_duration
		var has_mark := impact.age < mark_duration
		if not has_blood and not has_spark and not has_mark:
			continue
		if canvas.has_method("plant"):
			canvas.plant(impact.position)
		if has_blood:
			_draw_blood(canvas, impact)
		if has_spark:
			_draw_sparks(canvas, impact)
		if has_mark:
			_draw_mark(canvas, impact)
		visible += 1
		if visible >= max_visible_impacts:
			break
	debris.draw(canvas)

## 刀咬进去的那一下：软的划一道长口子，硬的迸一个十字星
func _draw_mark(canvas: Node2D, impact: Impact) -> void:
	var progress := impact.age / mark_duration
	var reach := mark_length * impact.mark * (0.6 + 0.4 * ease(progress, 0.3))
	var width := 11.0 * impact.mark * pow(1.0 - progress, 1.4)
	var center := impact.position + impact.direction * 6.0
	var glow := impact.spark_color if impact.spark else impact.blood_color
	var arms := [[impact.mark_angle, 1.0]] if not impact.armored else [[impact.mark_angle, 0.8], [impact.mark_angle + PI * 0.5, 0.45]]
	for arm: Array in arms:
		var along: Vector2 = Vector2.from_angle(arm[0]) * reach * arm[1]
		_draw_needle(canvas, center, along, width, Color(glow, 0.75 * (1.0 - progress)))
	for arm: Array in arms:
		var along: Vector2 = Vector2.from_angle(arm[0]) * reach * arm[1]
		_draw_needle(canvas, center, along * 0.86, width * 0.5, Color.WHITE)

## 两头尖、中间粗的一道光
func _draw_needle(canvas: Node2D, center: Vector2, along: Vector2, width: float, tint: Color) -> void:
	if width < 0.6:
		return
	var side := along.normalized().orthogonal() * width * 0.5
	canvas.draw_colored_polygon(PackedVector2Array([center - along, center + side, center + along, center - side]), tint)

func _draw_sparks(canvas: Node2D, impact: Impact) -> void:
	var progress := impact.age / spark_duration
	var opacity := 1.0 - smoothstep(0.32, 1.0, progress)
	var size := spark_size * impact.spark_scale * impact.mark
	for ray: Vector3 in SPARK_RAYS:
		var axis := impact.direction.rotated(ray.x)
		var distance := size * ray.y
		var tail := impact.position + axis * distance * (0.05 + 0.95 * progress)
		var tip := impact.position + axis * distance * (0.82 + 0.62 * progress)
		_draw_streak(canvas, tail, tip, ray.z, Color(impact.spark_color, opacity))
		_draw_streak(canvas, tail, tail.lerp(tip, 0.77), ray.z * 0.58, Color(impact.spark_core_color, opacity))

func _draw_blood(canvas: Node2D, impact: Impact) -> void:
	var progress := impact.age / blood_duration
	var opacity := 1.0 - smoothstep(0.50, 1.0, progress)
	var fall := Vector2.DOWN * (6.0 * progress * progress)
	for ray: Vector3 in BLOOD_RAYS:
		var axis := impact.direction.rotated(ray.x)
		var distance := blood_reach * impact.mark * ray.y
		var tip := impact.position + axis * distance * (0.45 + 0.85 * progress) + fall
		var length := distance * lerpf(0.38, 0.12, progress)
		var tail := tip - axis * length
		_draw_streak(canvas, tail, tip, ray.z, Color(impact.blood_dark_color, opacity))
		_draw_streak(canvas, tail.lerp(tip, 0.24), tip, ray.z * 0.63, Color(impact.blood_color, opacity))
		var drop := tip + axis * (2.0 + 4.0 * progress)
		canvas.draw_rect(Rect2(drop.round(), Vector2.ONE * 2.0), Color(impact.blood_drop_color, opacity))

func _draw_streak(canvas: Node2D, tail: Vector2, tip: Vector2, width: float, tint: Color) -> void:
	var edge := tail.direction_to(tip).orthogonal() * width * 0.5
	canvas.draw_colored_polygon(PackedVector2Array([tail - edge, tip, tail + edge]), tint)

## 重击/Boss 砸地用的独立振荡屏震（不改动常规受击的单向短震）
func trigger_shake(direction: Vector2, scale := 1.0, duration := -1.0) -> void:
	var use_duration := shake_duration if duration <= 0.0 else duration
	if use_duration <= 0.0 or scale <= 0.0:
		return
	var dir := direction.normalized() if not direction.is_zero_approx() else Vector2.DOWN
	if _shake_remaining > 0.0 and _shake_scale * _shake_decay() > scale:   # 上一下还更猛，别打断它
		return
	_shake_scale = scale
	_shake_remaining = use_duration
	_shake_total = use_duration
	_shake_axis = dir
	_shake_oscillate = true


## 地面持续抖动，一帧一帧续着；和单下的震动叠在一起
func rumble(strength: float, duration: float) -> void:
	_rumble = strength
	_rumble_remaining = duration


func _shake_decay() -> float:
	return 1.0 - smoothstep(0.08, 1.0, 1.0 - _shake_remaining / _shake_total)


func shake_offset() -> Vector2:
	var shiver := Vector2.ZERO
	if _rumble_remaining > 0.0:                        # 两个不合拍的波叠起来，左右小、上下大
		shiver = Vector2(sin(_rumble_clock * 97.0) * 0.6, sin(_rumble_clock * 71.0) * 0.6 + sin(_rumble_clock * 131.0) * 0.4) * _rumble
	if _shake_remaining <= 0.0 or _shake_total <= 0.0:
		return shiver.round()
	var elapsed := 1.0 - _shake_remaining / _shake_total
	var wave := cos(elapsed * PI * 7.0) if _shake_oscillate else 1.0
	var displacement := shake_distance * _shake_scale * _shake_decay() * wave
	# Whole viewport pixels avoid resampling the pixel art as the world settles.
	return (_shake_axis * displacement + shiver).round()

func clear() -> void:
	_impacts.clear()
	debris.clear()
	_since_stop = 1.0
	_accent_remaining = 0.0
	_stop_remaining = 0.0
	_recovery_remaining = 0.0
	_shake_remaining = 0.0
	_rumble_remaining = 0.0
	_shake_total = shake_duration
	_shake_scale = 1.0
	_shake_oscillate = false
	_sound_remaining = 0.0
	for voice: AudioStreamPlayer in _sound_players.values() + _layer_players.values():
		voice.stop()
