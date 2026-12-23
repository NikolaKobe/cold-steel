extends RefCounted
## 小镇的一天：太阳、月亮、天色、雾、水色、路灯和窗灯随设备时间连续变化。数据在 data/town_sky.json。
## 场景只建一次，灯全部先建好；这里每秒按当前钟点把参数写进去。

const Data = preload("res://data_registry.gd")
const STEP := 1.0                                ## 每隔几秒对一次表；太阳一秒只走约 0.005°
## 从时段预设里取用的项（其余如光束分组不适合插值，小镇也不用）
const LOOK_KEYS := ["ambient", "exposure", "background", "fog", "glow", "grade", "rim_strength", "lamp_fog", "compat"]

var hour := 12.0
var fixed := -1.0                                ## >= 0：停在这个钟点，不跟设备时间（预览和截图用）
var look := {}
var city: Node3D
var _cfg := {}
var _looks := {}
var _env: Environment
var _fog: FogMaterial
var _lamps: Array[Dictionary] = []               ## {rec: 灯的明灭记录, full: 满亮度}
var _halos := {}                                 ## 光晕材质 → 原色
var _halo_nodes: Array[Node3D] = []
var _emit := {}                                  ## 灯罩、窗：贴图名 → 满亮度自发光
var _wait := 0.0


## 在场景全部建好之后调用。建的时候灯按 lamp_scale = 1 建，这里再乘当前亮度
func setup(p_city: Node3D) -> void:
	city = p_city
	_cfg = _colors(Data.town_sky())
	for name: String in _cfg.looks:
		var over: Dictionary = _cfg.looks[name]
		var base: Dictionary = _colors(city.layout.lighting.presets[over.base])
		var l := {}
		for k: String in LOOK_KEYS:
			l[k] = base[k]
		l.merge(over, true)
		l.fog = (base.fog as Dictionary).merged(over.get("fog", {}), true)
		_looks[name] = l
	_env = (city.find_children("*", "WorldEnvironment", false, false)[0] as WorldEnvironment).environment
	if city.has_node("CityFog"):
		_fog = (city.get_node("CityFog") as FogVolume).material
	for f: Dictionary in city._flicker:
		_lamps.append({"rec": f, "full": float(f.base)})
	for m: StandardMaterial3D in city._halo_mats.values():
		_halos[m] = m.albedo_color
	for mi in city.get_children():
		if mi is MeshInstance3D and _halos.has(mi.material_override):
			_halo_nodes.append(mi)
	for base: String in ["lamp", "glass"]:
		if city._mats.has(base):
			_emit[base] = city._mats[base].get_shader_parameter("emit")
	refresh()


func update(dt: float) -> void:
	_wait -= dt
	if _wait <= 0.0:
		refresh()


## 立即对表
func refresh() -> void:
	_wait = STEP
	apply(fixed if fixed >= 0.0 else device_hour())


static func device_hour() -> float:
	var t := Time.get_time_dict_from_system()     # 设备本地时间，时区随系统
	return t.hour + t.minute / 60.0 + t.second / 3600.0


func apply(h: float) -> void:
	hour = fposmod(h, 24.0)
	look = _look_at(hour)
	var key := key_at(hour)
	_apply_key(key)
	_apply_env()
	_apply_lamps(float(sample(_cfg.lamps, hour)[0]), float(sample(_cfg.windows, hour)[0]))
	_apply_surfaces()
	_apply_player(key)


## 主光此刻的 [yaw, pitch, 颜色, 亮度, 雾中亮度]：白天是太阳，其余时间是月亮
func key_at(h: float) -> Array:
	if h >= _cfg.sun[0][0] and h < _cfg.sun[-1][0]:
		return sample(_cfg.sun, h)
	return sample(_cfg.moon, h if h >= _cfg.moon[0][0] else h + 24.0)


## 按钟点在相邻两行之间插值，返回去掉钟点的那几列
static func sample(rows: Array, h: float) -> Array:
	var i := 0
	while i < rows.size() - 2 and h >= rows[i + 1][0]:
		i += 1
	var t := clampf((h - rows[i][0]) / (rows[i + 1][0] - rows[i][0]), 0.0, 1.0)
	return _mix(rows[i], rows[i + 1], t).slice(1)


func _look_at(h: float) -> Dictionary:
	var rows: Array = _cfg.timeline
	var i := 0
	while i < rows.size() - 2 and h >= rows[i + 1][0]:
		i += 1
	return _mix(_looks[rows[i][1]], _looks[rows[i + 1][1]], smoothstep(rows[i][0], rows[i + 1][0], h))


static func _mix(a: Variant, b: Variant, t: float) -> Variant:
	if a is Color:
		return (a as Color).lerp(b, t)
	if a is float:
		return lerpf(a, b, t)
	if a is Array:
		var out := []
		for i in a.size():
			out.append(_mix(a[i], b[i], t))
		return out
	if a is Dictionary:
		var out := {}
		for k in a:
			out[k] = _mix(a[k], b.get(k, a[k]), t)
		return out
	return a


## 深拷贝，顺便把 "#rrggbb" 换成 Color
static func _colors(v: Variant) -> Variant:
	if v is String and v.begins_with("#"):
		return Color(v)
	if v is Array:
		return v.map(_colors)
	if v is Dictionary:
		var out := {}
		for k in v:
			out[k] = _colors(v[k])
		return out
	return v


# ---------------------------------------------------------------- 写进场景

func _apply_key(key: Array) -> void:
	var l: DirectionalLight3D = city.key_light
	l.rotation_degrees = Vector3(-key[1], -key[0], 0.0)
	l.light_color = key[2]
	l.light_energy = key[3]
	l.light_volumetric_fog_energy = key[4]
	l.visible = key[3] > 0.001


func _apply_env() -> void:
	var grade: Array = look.grade
	_env.background_color = look.background
	_env.ambient_light_color = look.ambient[0]
	_env.ambient_light_energy = look.ambient[1]
	_env.tonemap_exposure = look.exposure
	_env.glow_intensity = look.glow[0]
	_env.glow_bloom = look.glow[1]
	_env.glow_hdr_threshold = look.glow[2]
	if _fog != null:
		_fog.density = look.fog.density
		_fog.albedo = look.fog.albedo
		_fog.emission = look.fog.emission * look.fog.emission_energy
		_env.volumetric_fog_anisotropy = look.fog.anisotropy
	else:                                        # 手机和网页：普通高度雾，另有一套调色
		var cp: Dictionary = look.compat
		_env.background_color = cp.background
		_env.fog_light_color = cp.fog_color
		_env.fog_light_energy = cp.fog_energy
		_env.fog_sun_scatter = cp.sun_scatter
		_env.fog_density = cp.fog_density
		_env.fog_height = cp.fog_height
		_env.fog_height_density = cp.fog_height_density
		grade = cp.grade
	_env.adjustment_brightness = grade[0]
	_env.adjustment_contrast = grade[1]
	_env.adjustment_saturation = grade[2]
	(city.post_rect.material as ShaderMaterial).set_shader_parameter("vignette", look.vignette)


## 只改亮度、不改照射半径：改半径会让所有路灯重画阴影
func _apply_lamps(lamp: float, window: float) -> void:
	var on := lamp > 0.01
	var k := clampf(lamp / 1.4, 0.0, 1.0)        # 灯罩、光晕、火焰：黄昏起就是满亮
	for l in _lamps:
		var o: OmniLight3D = l.rec.node
		l.rec.base = l.full * lamp
		o.light_volumetric_fog_energy = look.lamp_fog
		o.visible = on
	for m: StandardMaterial3D in _halos:
		m.albedo_color = Color(_halos[m] * k, 1.0)
	for n in _halo_nodes:
		n.visible = on
	for i in city.fire_cards.size():              # 火盆一只接一只点着，不会同时冒火
		city.fire_cards[i].visible = k > 0.1 + 0.6 * fposmod(i * 0.37, 1.0)
	for base: String in _emit:
		city.fader.set_param(city._mats[base], "emit", _emit[base] * (k if base == "lamp" else window))
	var near: PackedVector4Array = city.river_lamps.duplicate()
	for i in near.size():
		near[i].w *= k
	city.river_mat.set_shader_parameter("lamps", near)
	city.river_mat.set_shader_parameter("lamp_count", near.size() if on else 0)


func _apply_surfaces() -> void:
	for m: ShaderMaterial in city.water_mats:
		for k: String in look.water:
			m.set_shader_parameter(k, look.water[k])
	if city._mats.has("glass"):
		var g: ShaderMaterial = city._mats["glass"]
		city.fader.set_param(g, "glass", look.glass[0])
		city.fader.set_param(g, "glass_sky", look.glass[1])
		city.fader.set_param(g, "glass_hi", look.glass[2])
	# 树冠的亮面朝向主光；主光越暗越回到头顶天光，日月交接时才不会突然翻面
	var sun: Vector3 = city.key_light.basis.z
	var w := smoothstep(0.0, 0.9, city.key_light.light_energy)
	var toward := Vector3(0.0, 0.8, 0.6).lerp(sun, w).normalized()
	for m: ShaderMaterial in city.crown_mats:
		city.fader.set_param(m, "sun_off", toward * 3.2)
		city.fader.set_param(m, "crown_back", lerpf(0.45, 5.0, smoothstep(0.0, -0.35, sun.z) * w))   # 光从树后面来：叶子透亮


func _apply_player(key: Array) -> void:
	city.aim_player_shadow(key[3])
	if city._rim_mat != null:
		city._rim_mat.set_shader_parameter("rim_strength", look.rim_strength)
	city.hero_light.light_energy = look.hero
	city.hero_light.visible = look.hero > 0.01
