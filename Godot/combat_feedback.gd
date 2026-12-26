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
	var spark_scale: float
	var spark_color: Color
	var spark_core_color: Color
	var blood: bool
	var blood_color: Color
	var blood_dark_color: Color
	var blood_drop_color: Color
	var age := 0.0

	func _init(at: Vector2, heading: Vector2, mat: Dictionary) -> void:
		position = at
		direction = heading
		material_id = str(mat.get("id", "flesh"))
		armored = bool(mat.get("armored", false))
		spark_scale = float(mat.get("spark_scale", 1.20 if armored else 0.90))
		spark_color = mat.get("spark_color", Color("#f5a52a"))
		spark_core_color = mat.get("spark_core_color", Color("#fff4bd"))
		blood = bool(mat.get("blood", not armored))
		blood_color = mat.get("blood_color", Color("#e3314c"))
		blood_dark_color = mat.get("blood_dark_color", Color("#8c1631"))
		blood_drop_color = mat.get("blood_drop_color", Color("#c62643"))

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
var _shake_axis := Vector2.RIGHT
var _shake_scale := 1.0
var _sound_remaining := 0.0
var _flesh_player := AudioStreamPlayer.new()
var _metal_player := AudioStreamPlayer.new()
var _sound_players: Dictionary = {}

func _ready() -> void:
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
	voice.max_polyphony = 2
	if voice.get_parent() != self:
		add_child(voice)
	_sound_players[key] = voice

func on_enemy_hit(target: RefCounted, position: Vector2, direction: Vector2, armored: bool) -> void:
	on_material_hit(target, position, direction, "metal" if armored else "flesh")

func on_material_hit(target: RefCounted, position: Vector2, direction: Vector2,
		material_id: String, apply_hit_stop := true) -> void:
	var mat := Data.material(material_id)
	var axis := direction if not direction.is_zero_approx() else Vector2.RIGHT
	var armored := bool(mat.get("armored", false))
	var configured_stop := float(mat.get("stop_duration", -1.0))
	var hold := 0.0
	if apply_hit_stop:
		if material_id == "flesh":
			hold = stop_duration
		elif material_id == "metal":
			hold = armored_stop_duration
		elif configured_stop >= 0.0:
			hold = configured_stop
		else:
			hold = armored_stop_duration if armored else stop_duration
	var has_blood := bool(mat.get("blood", false))
	if hold > 0.0 or spark_duration > 0.0 or (has_blood and blood_duration > 0.0):
		_impacts[target] = Impact.new(position, axis, mat)
	if hold > 0.0:
		_stop_remaining = maxf(_stop_remaining, hold)
		_recovery_remaining = recovery_duration
	if _shake_remaining <= 0.0:
		_shake_remaining = shake_duration
		_shake_axis = axis
		_shake_scale = float(mat.get("shake_scale", 1.0))
	if _sound_remaining <= 0.0:
		var voice := _resolve_voice(mat)
		if voice != null and voice.stream != null:
			var pitch_min := float(mat.get("pitch_min", 1.0))
			var pitch_max := float(mat.get("pitch_max", 1.0))
			voice.pitch_scale = randf_range(pitch_min, pitch_max) if pitch_max > pitch_min else pitch_min
			voice.play()
			_sound_remaining = sound_interval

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
	_sound_remaining = maxf(0.0, _sound_remaining - dt)
	for target: RefCounted in _impacts.keys():
		var impact: Impact = _impacts[target]
		# Sparks still move through the hold, then carry through the follow-through.
		impact.age += dt - frozen_dt * 0.45
		var duration := maxf(spark_duration, blood_duration) if impact.blood else spark_duration
		if impact.age >= duration and _stop_remaining <= 0.0:
			_impacts.erase(target)
	return simulation_dt

func holds_impact_target(target: RefCounted) -> bool:
	return _stop_remaining > 0.0 and _impacts.has(target)

func draw_impacts(canvas: Node2D) -> void:
	# 同屏多目标命中时只画最新的一批命中特效，防止手机端多边形绘制瞬间暴涨
	var visible := 0
	var pending: Array = _impacts.values()
	for i in range(pending.size() - 1, -1, -1):
		var impact: Impact = pending[i]
		var has_blood := impact.blood and blood_reach > 0.0 and impact.age < blood_duration
		var has_spark := spark_size > 0.0 and impact.age < spark_duration
		if not has_blood and not has_spark:
			continue
		if canvas.has_method("plant"):
			canvas.plant(impact.position)
		if has_blood:
			_draw_blood(canvas, impact)
		if has_spark:
			_draw_sparks(canvas, impact)
		visible += 1
		if visible >= max_visible_impacts:
			break

func _draw_sparks(canvas: Node2D, impact: Impact) -> void:
	var progress := impact.age / spark_duration
	var opacity := 1.0 - smoothstep(0.32, 1.0, progress)
	var size := spark_size * impact.spark_scale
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
		var distance := blood_reach * ray.y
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

func shake_offset() -> Vector2:
	if _shake_remaining <= 0.0 or shake_duration <= 0.0:
		return Vector2.ZERO
	var elapsed := 1.0 - _shake_remaining / shake_duration
	var displacement := shake_distance * _shake_scale * (1.0 - smoothstep(0.08, 1.0, elapsed))
	# Whole viewport pixels avoid resampling the pixel art as the world settles.
	return (_shake_axis * displacement).round()

func clear() -> void:
	_impacts.clear()
	_stop_remaining = 0.0
	_recovery_remaining = 0.0
	_shake_remaining = 0.0
	_shake_scale = 1.0
	_sound_remaining = 0.0
	for voice: AudioStreamPlayer in _sound_players.values():
		voice.stop()
