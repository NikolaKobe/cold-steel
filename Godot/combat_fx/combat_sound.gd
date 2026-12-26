class_name CombatSound
extends Node2D
## 战斗特效的出招声：谁在播特效，就每帧用 follow() 报一次播到第几秒，声音按 data/combat_sounds.json 里的时间点响。
## 不再报了就当特效结束：循环的收掉，end 的响一下。左右声道和远近按位置来，本节点要放在画面坐标系里。

const VOICES := 20                                     # 总共最多几个声音一起响
const SAME := 2                                        # 同一个声音最多叠几个，蜘蛛一多才不会吵成一片
const GAP := 0.07                                      # 同一个声音至少隔多久（秒）
const WOBBLE := 0.02                                   # 每次音高随机差一点
const LATE := 0.12                                     # 半路才报进来的，早于这个时间点的就不补响了

static var _streams := {}                              # [路径, 是否循环] → 声音
var _tracks := {}                                      # 谁在播 → {id, age, at, seen, loops}
var _voices: Array[AudioStreamPlayer2D] = []
var _last := {}                                        # 声音 → 上次响的时刻
var _time := 0.0
var played := {}                                       # 声音 → 响过几次（测试用）


## key 认出是谁的哪个特效；age 播到第几秒；at 在本节点坐标系里的位置；landed 打中了没有（没打中就没有接触声）
func follow(id: String, key: Variant, age: float, at: Vector2, landed := true, layers := DataRegistry.combat_sounds(id)) -> void:
	if layers.is_empty():
		return
	var track: Dictionary = _tracks.get(key, {})
	if not track.is_empty() and age < track.age:       # 又从头放了
		_finish(track)
		track = {}
	var before: float = track.get("age", -1.0 if age <= LATE else age)
	if track.is_empty():
		track = {"id": id, "loops": {}}
		_tracks[key] = track
	track.age = age
	track.at = at
	track.seen = Engine.get_process_frames()
	for i in layers.size():
		var layer: Dictionary = layers[i]
		var due := float(layer.get("at", 0.0))
		if layer.get("loop", false):
			if age >= due and not track.loops.has(i):
				track.loops[i] = _play(layer, at)
			var voice: AudioStreamPlayer2D = track.loops.get(i)
			if voice != null:
				voice.position = at
		elif not layer.get("end", false) and before < due and age >= due and (landed or not (layer.has("material") or layer.get("landed", false))):
			_play(layer, at)


func _process(delta: float) -> void:
	_time += delta
	for key: Variant in _tracks.keys():
		if _tracks[key].seen < Engine.get_process_frames() - 1:
			_finish(_tracks[key])
			_tracks.erase(key)


func _finish(track: Dictionary) -> void:
	for voice: AudioStreamPlayer2D in track.loops.values():
		if voice != null:
			var fade := create_tween()
			fade.tween_property(voice, "volume_db", -40.0, 0.1)
			fade.tween_callback(voice.stop)
	for layer: Dictionary in DataRegistry.combat_sounds(track.id):
		if layer.get("end", false):
			_play(layer, track.at)


## 有几个变体的随机挑一个
static func path_of(layer: Dictionary) -> String:
	if layer.has("material"):
		var hits := DataRegistry.material_sounds(DataRegistry.material(layer.material))
		return hits[randi() % hits.size()]
	var takes := int(layer.get("takes", 0))
	return "res://combat_fx/sounds/%s%s.ogg" % [layer.file, "_%d" % randi_range(1, takes) if takes > 0 else ""]


static func _stream(path: String, loop: bool) -> AudioStream:
	if not _streams.has([path, loop]):
		var stream: AudioStream = load(path)
		if loop:
			stream = stream.duplicate()
			stream.set("loop", true)
		_streams[[path, loop]] = stream
	return _streams[[path, loop]]


## 太挤就不响，返回 null
func _play(layer: Dictionary, at: Vector2) -> AudioStreamPlayer2D:
	var name_: String = layer.get("file", layer.get("material", ""))   # 几个变体算同一个声音
	var stream := _stream(path_of(layer), layer.get("loop", false))
	var free_: AudioStreamPlayer2D = null
	var same := 0
	for voice in _voices:
		if not voice.playing:
			free_ = voice
		elif voice.get_meta("sound") == name_:
			same += 1
	if same >= SAME or _time - float(_last.get(name_, -1.0)) < GAP:
		return null
	if free_ == null:
		if _voices.size() >= VOICES:
			return null
		free_ = AudioStreamPlayer2D.new()
		free_.max_distance = 2400.0
		free_.panning_strength = 0.7
		add_child(free_)
		_voices.append(free_)
	_last[name_] = _time
	played[name_] = int(played.get(name_, 0)) + 1
	free_.set_meta("sound", name_)
	free_.stream = stream
	free_.position = at
	free_.volume_db = float(layer.get("volume", 0.0))
	free_.pitch_scale = float(layer.get("pitch", 1.0)) * randf_range(1.0 - WOBBLE, 1.0 + WOBBLE)
	free_.play()
	return free_
