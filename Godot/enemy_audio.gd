class_name EnemyAudio
extends Node
## 现有怪物与 Boss 动作音效播放器：读取 data/enemy_sounds.json。
## 每个音效使用 AudioStreamRandomizer 随机轮换，max_polyphony = 2 + 冷却时间防止怪群同时触发炸麦。

const Data = preload("res://data_registry.gd")

var _players: Dictionary = {}
var _specs: Dictionary = {}
var _last_played: Dictionary = {}
var _clock := 0.0
var played_count := {}  # 测试用


func _ready() -> void:
	for spec: Dictionary in Data.enemy_sounds():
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


func on_enemy_action(action_id: String, _position := Vector2.ZERO) -> void:
	var spec: Dictionary = _specs.get(action_id, {})
	var voice: AudioStreamPlayer = _players.get(action_id, null)
	if spec.is_empty() or voice == null or voice.stream == null:
		return
	var cd := float(spec.cooldown)
	var prev := float(_last_played.get(action_id, -999.0))
	if _clock - prev < cd:
		return
	var p_min := float(spec.pitch_min)
	var p_max := float(spec.pitch_max)
	voice.volume_db = float(spec.volume_db)
	voice.pitch_scale = randf_range(p_min, p_max) if p_max > p_min else p_min
	voice.play()
	_last_played[action_id] = _clock
	played_count[action_id] = int(played_count.get(action_id, 0)) + 1


func clear() -> void:
	for voice: AudioStreamPlayer in _players.values():
		voice.stop()
