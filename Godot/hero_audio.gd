class_name HeroAudio
extends Node
## 主角动作音效播放器：所有条目、变体数、音量、音高与冷却均读取 data/hero_sounds.json。
## 同一动作使用 AudioStreamRandomizer 随机轮换，避免连续重复；并列幻影复读时自动降音量并略升调。

const Data = preload("res://data_registry.gd")

var _players: Dictionary = {}
var _specs: Dictionary = {}
var _last_played: Dictionary = {}
var _config: Dictionary = {}
var _clock := 0.0
var _step_timer := 0.0
var _last_half := -1
var _last_city_frame := -1
var played_count := {}  # 测试用：记录每个 id 触发次数


func _ready() -> void:
	_config = Data.hero_sounds_config()
	for spec: Dictionary in Data.hero_sounds():
		var id := str(spec.id)
		_specs[id] = spec
		var stream := _build_stream(spec)
		if stream == null:
			continue
		var voice := AudioStreamPlayer.new()
		voice.stream = stream
		voice.max_polyphony = 2
		voice.volume_db = float(spec.volume_db)
		add_child(voice)
		_players[id] = voice


func _build_stream(spec: Dictionary) -> AudioStream:
	var takes := Array(Data.hero_sound_paths(spec)).filter(func(p: String) -> bool: return ResourceLoader.exists(p))
	if takes.is_empty():
		return null
	if takes.size() == 1:
		return load(takes[0]) as AudioStream
	var mixed := AudioStreamRandomizer.new()
	mixed.playback_mode = AudioStreamRandomizer.PLAYBACK_RANDOM_NO_REPEATS
	for path: String in takes:
		mixed.add_stream(-1, load(path))
	return mixed


func advance(dt: float) -> void:
	_clock += dt


func on_hero_action(action_id: String, phantom := false) -> void:
	var spec: Dictionary = _specs.get(action_id, {})
	var voice: AudioStreamPlayer = _players.get(action_id, null)
	if spec.is_empty() or voice == null or voice.stream == null:
		return
	var cd := float(spec.cooldown)
	var prev := float(_last_played.get(action_id, -999.0))
	if not phantom and _clock - prev < cd:
		return
	var p_min := float(spec.pitch_min)
	var p_max := float(spec.pitch_max)
	var pitch := randf_range(p_min, p_max) if p_max > p_min else p_min
	var vol := float(spec.volume_db)
	if phantom:
		vol += float(_config.get("phantom_volume_db", -6.5))
		pitch *= float(_config.get("phantom_pitch_scale", 1.14))
	else:
		_last_played[action_id] = _clock
	voice.volume_db = vol
	voice.pitch_scale = pitch
	voice.play()
	played_count[action_id] = int(played_count.get(action_id, 0)) + 1


## 地牢相位同步：跟 ArmedMotion._phase（半圈 0.0 / 0.5 一步），移速加成、蛛网减速、撞墙停步全部严格同步。
func update_footstep_phase(active: bool, phase: float) -> void:
	if not active:
		_last_half = -1
		return
	var foot: Dictionary = _config.get("footstep", {})
	var offset := float(foot.get("phase_offset", 0.0))
	var half := posmod(floori(fposmod(phase - offset, 1.0) * 2.0), 2)
	if _last_half >= 0 and half != _last_half:
		on_hero_action(str(foot.get("sound_id", "step_stone")), false)
	_last_half = half


## 小镇精灵帧同步：跟 hub_city.anim_frame（默认第 0 / 6 帧落脚），避免定时器长时间漂移。
func update_city_footstep(active: bool, frame: int) -> void:
	if not active:
		_last_city_frame = -1
		return
	var foot: Dictionary = _config.get("footstep", {})
	var frames: Array = foot.get("city_step_frames", [0, 6])
	if frame != _last_city_frame and frame in frames:
		on_hero_action(str(foot.get("sound_id", "step_stone")), false)
	_last_city_frame = frame


## 地牢 / 小镇脚步节拍（回退模式：无动画实例时使用）。
func update_footstep(dt: float, speed: float, min_speed: float, running: bool, in_city := false) -> void:
	if dt <= 0.0 or speed < min_speed:
		_step_timer = 0.08
		return
	var foot: Dictionary = _config.get("footstep", {})
	var sound_id := str(foot.get("sound_id", "step_stone"))
	var walk_key := "city_walk_interval" if in_city else "walk_interval"
	var run_key := "city_run_interval" if in_city else "run_interval"
	var interval := float(foot.get(run_key, 0.21) if running else foot.get(walk_key, 0.30))
	_step_timer -= dt
	if _step_timer <= 0.0:
		on_hero_action(sound_id, false)
		_step_timer = interval


func footstep_cfg() -> Dictionary:
	return _config.get("footstep", {})


func clear() -> void:
	_step_timer = 0.08
	_last_half = -1
	_last_city_frame = -1
	for voice: AudioStreamPlayer in _players.values():
		voice.stop()
