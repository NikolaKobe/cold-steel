extends "res://town/town_flora.gd"
## 蔓芭小镇：正式主城，由 Main 进入；也可以单独运行来看效果（只读存档）。欧洲河畔小镇（可走范围约 156 × 92 米）。布局全部来自 town.json（art/hub-city/modular/town_layout.py 生成），房屋和部件来自 town_kit.glb。
## 运行：Godot --path Godot res://town/town.tscn（WASD 走动，Shift 跑；时间跟随设备：1 白天 2 黄昏 3 夜晚 4 清晨，按住 , . 拨快拨慢，0 回到设备时间；也可用 -- --hour=17.5；Q / E 在地标间移动；J 进入地标；Tab 打开功能面板；H 显示 / 隐藏 2D 层）

const NAME := "蔓芭小镇"
const TOWN := "res://town/"
const SOLID: Shader = preload("res://town/solid.gdshader")
const GROUND: Shader = preload("res://town/ground.gdshader")
const RIVER: Shader = preload("res://town/river.gdshader")
## 每栋房子的配色：[灰泥, 石板瓦, 百叶窗]
const LOOKS := [["#ddd5c3", "#49586b", "#3f6656"], ["#e0cfa6", "#525a68", "#7c4035"], ["#d9d3c8", "#414f63", "#47627c"],
	["#d8b48c", "#56545c", "#4f6b4a"], ["#cfd2c4", "#4b5a5f", "#8a5a34"], ["#dcbfa6", "#44505f", "#5b5678"]]
const COLORS := {"petal_w": "#efe8dc", "petal_v": "#8169ad", "rope": "#a58a5c", "water": "#2b6d70", "spray": "#dcecf0"}
## 需要跟随调色的贴图：[贴图, 贴图平均亮度（线性）]
const TINTED := {"plaster": ["plaster_w", 0.75], "slate": ["slate_w", 0.3], "shutter": ["wood_w", 0.35], "cloth_r": ["plaster_w", 0.75], "cloth_w": ["plaster_w", 0.75]}

const FIRE_Y := 0.86                             ## 火焰底边高度（盆口）
## 主角随身光：[颜色, 半径]；放在主角身前上方，不投影、不照亮雾；亮度随时段变
const HERO_LIGHT := ["#ffe6c4", 4.2]

var town: Dictionary
var life_data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://town/town_life.json"))
var river: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://town/town_river.json"))   ## 沿河坐标、流速、水中石头和睡莲
var life: Node = preload("res://town/town_life.gd").new()   ## 会动的小动物
## 会挡住主角、需要整体淡出的部件（路灯、路牌等细杆不算）
const FADE_PROPS := ["stall", "board", "well", "cart", "haystack", "laundry"]

## 镇上不设建筑、只从界面打开的功能
const UI_ONLY := ["altar", "stele", "dojo"]

const LAWN_ROWS := 26                          ## 草坪密度：每 8 米一排多少簇
var lawn: Node3D
var _lawn_mat: ShaderMaterial
var _trail: Array[Vector4] = []                 ## 主角走过的位置和草的压倒程度，新的在前
var ui: CanvasLayer                              ## 右下角按钮、小镇地图；单独运行时还带功能面板
var hosted := false                              ## 由 Main 接管（正式游戏）
var fader: Node
var sky: RefCounted = preload("res://town/town_sky.gd").new()   ## 随设备时间变化的光照
var hero_light: OmniLight3D
var river_mat: ShaderMaterial
var river_lamps: PackedVector4Array              ## 倒影会落在河里的灯（满亮度）
var water_mats: Array[ShaderMaterial] = []       ## 河和喷泉
var crown_mats: Array[ShaderMaterial] = []       ## 树冠
var fire_cards: Array[MeshInstance3D] = []       ## 火盆里的火
var _placed: Array = []                          ## [节点, 布局数据]：建好后给它们挂花草
var _group: Array = []                           ## 正在登记的这棵树的面片：[种类, 序号]
var _mats := {}
var _shadow_only_mat: StandardMaterial3D
var _spot := 0


func _ready() -> void:
	if staged:                                    # 没搭完之前不跑逐帧逻辑
		set_process(false)
		set_physics_process(false)
		set_process_unhandled_key_input(false)
	hosted = not point_activated.get_connections().is_empty()
	town = JSON.parse_string(FileAccess.get_file_as_string(TOWN + "town.json"))
	layout = Data.hub_city().duplicate(true)
	layout.boxes = []
	layout.points = []
	for p: Dictionary in town.points:             # 只留有建筑的地标；传承、招式、地图从界面打开
		if not p.id in UI_ONLY:
			layout.points.append({"id": p.id, "tab": int(p.tab), "name": p.name, "pos": Vector2(p.pos[0], p.pos[1])})
	layout.fires = []
	var w: Array = town.walk
	layout.spawn = Vector2(town.spawn[0], town.spawn[1])
	layout.walk_bounds = Rect2(w[0], w[1], w[2] - w[0], w[3] - w[1])
	layout.camera.bounds_x = 84.0
	layout.camera.bounds_z = Vector2(-50, 24)
	var fb: Array = layout.lighting.fog_box
	layout.lighting.fog_box = [-104.0, fb[1], -90.0, 104.0, fb[4], 44.0]
	layout.lights = []
	for l: Array in town.lights:
		layout.lights.append(_lamp("lamp_%d" % layout.lights.size(), Vector3(l[0], l[1], l[2])))
	for f: Array in river.fires:                  # 火盆：比路灯更红、更跳
		var l := _lamp("lamp_fire_%d" % layout.lights.size(), Vector3(f[0], 1.55, f[1] + 0.12))
		l.merge({"color": Color("#ff9a45"), "range": 7.5, "energy": 2.6, "flicker": Vector2(0.16, 9.0)}, true)
		layout.lights.append(l)
	for p: Dictionary in town.props:
		if p.kind == "fountain":
			FOUNTAIN = Vector3(p.x, 0, p.z)
	fplus = RenderingServer.get_current_rendering_method() == "forward_plus"
	mobile_r = RenderingServer.get_current_rendering_method() == "mobile"
	preset = "clock"
	for arg in OS.get_cmdline_user_args():      # 截图和测试用：停在某个钟点
		if arg.begins_with("--preset="):
			preset = arg.trim_prefix("--preset=")
			sky.fixed = Data.town_sky().preset_hours[preset]
		elif arg.begins_with("--hour="):
			preset = "h" + arg.trim_prefix("--hour=")
			sky.fixed = fposmod(float(arg.trim_prefix("--hour=")), 24.0)
	lit = layout.lighting.presets.night         # 按夜晚把灯全部建好，实际亮度由 sky 按钟点给
	lit.lamp_scale = 1.0
	if not hosted:                              # 正式游戏里由 Main 管
		get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	_ensure_actions()
	fader = preload("res://town/occlusion_fade.gd").new()
	add_child(fader)
	await _breathe()
	await _build_town()
	await _build_ground()
	_build_environment()
	_build_post()
	_build_lights()
	for o in find_children("Light_*", "OmniLight3D", false, false):   # 画面外的路灯不算光照和投影
		o.distance_fade_enabled = true
		o.distance_fade_begin = 52.0
		o.distance_fade_shadow = 46.0
		o.distance_fade_length = 8.0
	_build_collision()
	await _breathe()
	_build_player()
	await _breathe()
	hero_light = OmniLight3D.new()
	hero_light.name = "HeroLight"
	hero_light.position = Vector3(0, 1.7, 1.6)
	hero_light.light_color = Color(HERO_LIGHT[0])
	hero_light.omni_range = HERO_LIGHT[1]
	hero_light.light_volumetric_fog_energy = 0.0
	hero_light.light_specular = 0.0
	player.add_child(hero_light)
	_build_camera()
	flora = Node3D.new()
	flora.name = "Flora2D"
	add_child(flora)
	_r.seed = 20
	_build_plants()
	await _breathe()
	_build_fountain_water()
	_build_fires()
	_build_prompt()
	sky.setup(self)
	_apply_render_pc()
	if not hosted:
		_build_hud()
	ui = preload("res://town/town_ui.gd").new()
	add_child(ui)
	ui.setup(self)
	if DisplayServer.get_name() != "headless":
		fader.warm(camera)
	if staged:
		set_process(true)
		set_physics_process(true)
		set_process_unhandled_key_input(true)
	_finish_build()


func hud_shown() -> bool:
	return _hud == null or _hud.visible


## 留在原地打开面板：主角不动，镜头推近，把主角让到面板右侧
func focus_here() -> void:
	focused = "ui"
	_glide(_focus_goal())


## 镇子大，切页签时主角留在原地，不跳去对应的建筑
func focus_tab(_tab: int) -> void:
	if focused == "":
		focus_here()


func close_focus() -> void:
	super()
	ui.hold_keys()


## 回廊之门先打开区域页，选好从哪里出发
func activate(id: String) -> void:
	var pt := _point(id)
	if hosted and not pt.is_empty() and int(pt.tab) < 0:
		point_activated.emit(id, ui.REGION_TAB)
	else:
		super(id)


func overlay_open() -> bool:
	return ui.map.visible


func close_overlay() -> void:
	ui.close_map()


func _unhandled_key_input(e: InputEvent) -> void:
	var k := e as InputEventKey
	if hosted or focused != "" or not input_enabled or k == null or not k.pressed:   # 拨时间只用于单独预览；面板或地图打开时，数字键归面板
		return
	var at: String = {KEY_1: "day", KEY_2: "dusk", KEY_3: "night", KEY_4: "dawn"}.get(k.physical_keycode, "")
	var step: float = {KEY_COMMA: -0.1, KEY_PERIOD: 0.1}.get(k.physical_keycode, 0.0)
	if at != "":
		sky.fixed = Data.town_sky().preset_hours[at]
	elif step != 0.0:
		sky.fixed = fposmod(sky.hour + step, 24.0)
	elif k.physical_keycode == KEY_0:
		sky.fixed = -1.0
	else:
		if k.physical_keycode == KEY_H and not k.echo:
			flora.visible = not flora.visible
		return
	sky.refresh()


# ---------------------------------------------------------------- 房屋与部件

func _build_town() -> void:
	var kit: Node3D = (load(TOWN + "town_kit.glb") as PackedScene).instantiate()
	var meshes := {}
	for mi: MeshInstance3D in kit.find_children("*", "MeshInstance3D", true, false):
		meshes[String(mi.name)] = mi.mesh
	kit.free()
	var root := Node3D.new()
	root.name = "Town"
	add_child(root)
	for h: Dictionary in town.houses:
		_place(root, meshes[h.kind], h, int(h.look) if h.look != null else 0, meshes.get(h.kind + "__sh"))
		await _breathe()
	var banks: Node3D = (load(TOWN + "town_banks.glb") as PackedScene).instantiate()   # 连续驳岸，坐标已是世界坐标
	for mi: MeshInstance3D in banks.find_children("*", "MeshInstance3D", true, false):
		if String(mi.name).ends_with("__sh"):
			_shadow_only(mi)
			banks.find_child(String(mi.name).trim_suffix("__sh"), true, false).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			continue
		for i in mi.mesh.get_surface_count():
			mi.set_surface_override_material(i, _town_material(mi.mesh.surface_get_material(i).resource_name, 0))
	root.add_child(banks)
	for p: Dictionary in town.props:
		_place(root, meshes[p.kind], p, 0, meshes.get(p.kind + "__sh"))
		await _breathe()
	var lk: Node3D = (load(TOWN + "town_life.glb") as PackedScene).instantiate()       # 旗杆、幡架、石座
	for mi: MeshInstance3D in lk.find_children("*", "MeshInstance3D", true, false):
		meshes[String(mi.name)] = mi.mesh
	lk.free()
	for p: Dictionary in life_data.props:
		_place(root, meshes[p.kind], p, 0)


## 只投影、不显示的简模（slim.py 导出，名字以 __sh 结尾）
func _shadow_only(mi: MeshInstance3D) -> void:
	if _shadow_only_mat == null:
		_shadow_only_mat = StandardMaterial3D.new()
		_shadow_only_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = _shadow_only_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY


## 影子简模里没有单块石头，石缝不再被石块的影子压暗，用更深的灰浆补回来
func _joint_material() -> ShaderMaterial:
	if not _mats.has("mortar_joint"):
		var m: ShaderMaterial = _town_material("mortar", 0).duplicate()
		m.set_shader_parameter("tint", (m.get_shader_parameter("tint") as Vector3) * 0.45)
		_mats["mortar_joint"] = m
	return _mats["mortar_joint"]


func _place(root: Node3D, mesh: Mesh, d: Dictionary, look: int, shadow: Mesh = null) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = Vector3(d.x, d.y, d.z)
	mi.rotation.y = d.yaw
	for i in mesh.get_surface_count():
		var base: String = mesh.surface_get_material(i).resource_name
		mi.set_surface_override_material(i, _joint_material() if shadow != null and base == "mortar" else _town_material(base, look))
	root.add_child(mi)
	if shadow != null:
		var sh := MeshInstance3D.new()
		sh.name = "Shadow"
		sh.mesh = shadow
		_shadow_only(sh)
		mi.add_child(sh)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_placed.append([mi, d])
	if d.has("look") or FADE_PROPS.any(func(k: String) -> bool: return String(d.kind).begins_with(k)):
		fader.add_mesh(mi)


var _pots := {}


func _process(dt: float) -> void:
	super(dt)
	_bend_lawn(dt)
	fader.update(dt, camera, player.position)
	life.update(dt, player.position)
	sky.update(dt)
	if _hud != null:
		_hud.text = "WASD 走动 · Shift 跑 · 1 白天 2 黄昏 3 夜晚 4 清晨 · 按住 , . 拨时间 · 0 设备时间 · H 显示/隐藏 2D 层\n%02d:%02d%s · %d FPS · 面片 %d 张" % [
			int(sky.hour), int(fposmod(sky.hour, 1.0) * 60.0), "" if sky.fixed < 0.0 else "（手动）", Engine.get_frames_per_second(), card_count]


## 草被主角拨开：脚下一直压着，走过的地方约 1.5 秒弹回来
func _bend_lawn(dt: float) -> void:
	var p := player.position
	for i in _trail.size():
		_trail[i].w -= dt / 1.6
	while not _trail.is_empty() and _trail[-1].w <= 0.0:
		_trail.pop_back()
	if _trail.is_empty() or Vector2(p.x - _trail[0].x, p.z - _trail[0].z).length() > 0.7:
		_trail.push_front(Vector4(p.x, p.y, p.z, 1.0))
		if _trail.size() > 11:
			_trail.pop_back()
	var out := PackedVector4Array([Vector4(p.x, p.y, p.z, 1.0)])
	for v: Vector4 in _trail:
		out.append(Vector4(v.x, v.y, v.z, smoothstep(0.0, 1.0, v.w)))
	out.resize(12)
	_lawn_mat.set_shader_parameter("trail", out)


func _town_material(base: String, look: int) -> ShaderMaterial:
	var k := {"plaster": 0, "slate": 1, "shutter": 2}
	var key := "%s@%d" % [base, look] if k.has(base) else base
	if _mats.has(key):
		return _mats[key]
	var m := ShaderMaterial.new()
	m.shader = SOLID
	var c := Color.WHITE
	if TINTED.has(base):
		c = Color(LOOKS[look][k[base]] if k.has(base) else {"cloth_r": "#a8443a", "cloth_w": "#e3d9c2"}[base]).srgb_to_linear() / float(TINTED[base][1])
		m.set_shader_parameter("tex", load(TOWN + "tex/%s.png" % TINTED[base][0]))
		m.set_shader_parameter("nrm", load(DIR + "tex/%s.png" % NORMALS.get(base, "plaster_n")))
	elif COLORS.has(base) or base == "portal":
		c = Color(COLORS.get(base, "#1b1030")).srgb_to_linear()
		if base == "portal":
			m.set_shader_parameter("emit", Vector3(0.05, 0.025, 0.22))
	else:
		var s := _set_material(base)              # 其余沿用小样场景的材质参数
		c = s.albedo_color.srgb_to_linear()
		if s.albedo_texture != null:
			m.set_shader_parameter("tex", s.albedo_texture)
			m.set_shader_parameter("nrm", s.normal_texture)
		if s.emission_enabled:
			var e := s.emission.srgb_to_linear() * s.emission_energy_multiplier
			m.set_shader_parameter("emit", Vector3(e.r, e.g, e.b))
	m.set_shader_parameter("tint", Vector3(c.r, c.g, c.b))
	_mats[key] = m
	return m


# ---------------------------------------------------------------- 地面与河

func _build_ground() -> void:
	var a: Array = town.area
	var nx := int(a[2] - a[0]) + 1
	var nz := int(a[3] - a[1]) + 1
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in nz:
		for i in nx:
			st.add_vertex(Vector3(a[0] + i, town.height[j][i], a[1] + j))
	for j in nz - 1:
		for i in nx - 1:
			var k := j * nx + i
			for v: int in [k, k + 1, k + nx, k + 1, k + nx + 1, k + nx]:
				st.add_index(v)
	st.generate_normals()
	var mat := ShaderMaterial.new()
	mat.shader = GROUND
	mat.set_shader_parameter("mask", load(TOWN + "mask.png"))
	mat.set_shader_parameter("area", Vector4(a[0], a[1], a[2] - a[0], a[3] - a[1]))
	for t: Array in [["cobble", DIR + "tex/cobble"], ["cobble_n", DIR + "tex/cobble_n"], ["dirt", TOWN + "tex/sand"], ["dirt_n", TOWN + "tex/grass_n"]]:
		mat.set_shader_parameter(t[0], load(t[1] + ".png"))
	var g := MeshInstance3D.new()
	g.name = "Ground"
	g.mesh = st.commit()
	g.material_override = mat
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(g)
	await _breathe()
	await _build_lawn()
	_build_river()


static var _lawn_cache := {}                      ## 每块草坪算好的位置 [数据, 最高点]：再次进镇时不重算


## 草坪：密铺的小草簇，按 8 米一块分组，镜头外的整块不画。精确边界在 lawn.gdshader 里判断，这里只粗筛
func _build_lawn() -> void:
	var a: Array = town.area
	var img: Image = (load(TOWN + "mask.png") as Texture2D).get_image()
	var per := img.get_width() / float(a[2] - a[0])
	var blocked := []                             # 房子占地：[中心, 半宽深, 朝向]
	for h: Dictionary in town.houses:
		var k: Dictionary = town.kit[h.kind]
		var c := Vector3((k.x[0] + k.x[1]) * 0.5, 0, -(k.y[1] + k.y[0]) * 0.5).rotated(Vector3.UP, h.yaw)
		blocked.append([Vector2(h.x + c.x, h.z + c.z), Vector2(k.x[1] - k.x[0], k.y[1] - k.y[0]) * 0.5 - Vector2(0.25, 0.25), float(h.yaw)])
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://town/lawn.gdshader")
	_lawn_mat = mat
	mat.set_shader_parameter("mask", load(TOWN + "mask.png"))
	mat.set_shader_parameter("area", Vector4(a[0], a[1], a[2] - a[0], a[3] - a[1]))
	mat.set_shader_parameter("blades", load(TOWN + "tex/blades.png"))
	var quad := QuadMesh.new()
	quad.size = Vector2(28, 14) / TEXEL
	quad.center_offset = Vector3(0, 7.0 / TEXEL, 0)
	quad.material = mat
	lawn = Node3D.new()
	lawn.name = "Lawn"
	add_child(lawn)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var w: Array = town.walk
	for bz in range(int(w[1]) - 32, int(w[3]) + 12, 8):
		for bx in range(int(w[0]) - 24, int(w[2]) + 24, 8):
			var key := Vector2i(bx, bz)
			if not _lawn_cache.has(key):
				_lawn_cache[key] = _lawn_block(bx, bz, img, per, blocked, rng)
				await _breathe()
			var buf: PackedFloat32Array = _lawn_cache[key][0]
			var top: float = _lawn_cache[key][1]
			if buf.is_empty():
				continue
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = quad
			mm.instance_count = buf.size() / 12
			mm.buffer = buf
			var node := MultiMeshInstance3D.new()
			node.multimesh = mm
			node.custom_aabb = AABB(Vector3(bx - 0.5, -0.2, bz - 0.5), Vector3(9, top + 1.0, 9))
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			lawn.add_child(node)


func _lawn_block(bx: int, bz: int, img: Image, per: float, blocked: Array, rng: RandomNumberGenerator) -> Array:
	var a: Array = town.area
	var near := blocked.filter(func(b: Array) -> bool: return b[0].distance_to(Vector2(bx + 4, bz + 4)) < 6.0 + b[1].length())
	var buf := PackedFloat32Array()
	var top := 0.0
	for j in LAWN_ROWS:
		for i in LAWN_ROWS:
			var x := bx + (i + rng.randf()) * 8.0 / LAWN_ROWS
			var z := bz + (j + rng.randf()) * 8.0 / LAWN_ROWS
			var m := img.get_pixel(clampi(int((x - a[0]) * per), 0, img.get_width() - 1), clampi(int((z - a[1]) * per), 0, img.get_height() - 1))
			if m.b > 0.6 or m.g > 0.85 or m.r > 0.75:
				continue
			var inside := false
			for b: Array in near:
				var d := (Vector2(x, z) - (b[0] as Vector2)).rotated(b[2])
				if absf(d.x) < b[1].x and absf(d.y) < b[1].y:
					inside = true
					break
			if inside:
				continue
			var gx := clampf(x - a[0], 0.0, a[2] - a[0] - 1.01)
			var gz := clampf(z - a[1], 0.0, a[3] - a[1] - 1.01)
			var r0: Array = town.height[int(gz)]
			var r1: Array = town.height[int(gz) + 1]
			var y := lerpf(lerpf(r0[int(gx)], r0[int(gx) + 1], fmod(gx, 1.0)), lerpf(r1[int(gx)], r1[int(gx) + 1], fmod(gx, 1.0)), fmod(gz, 1.0))
			top = maxf(top, y)
			buf.append_array([1, 0, 0, x, 0, 1, 0, y - 0.03, 0, 0, 1, z])
	return [buf, top]


## 河面：沿河条带网格，自带沿河坐标、流速档位和流向；水的全部观感在 river.gdshader 里算
func _build_river() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n: int = river.line.size()
	for r: Array in river.line:
		var l := Vector2(r[2], r[3])
		var m := Vector2(r[4], r[5])
		var mid := (l + m) * 0.5
		var half := l.distance_to(m) * 0.5
		for i in 5:
			var u := (i - 2) * 0.5 * (half + 0.35) / half        # 两边各多出 0.35 米，藏进驳岸里
			var p := mid + (l - mid) * u
			st.set_uv(Vector2(r[0], u * half))
			st.set_uv2(Vector2(r[1], 0))
			st.set_normal(Vector3.UP)
			st.set_tangent(Plane(r[6], 0, r[7], 1))
			st.add_vertex(Vector3(p.x, -1.0, p.y))
	for j in n - 1:
		for i in 4:
			var k := j * 5 + i
			for v: int in [k, k + 5, k + 1, k + 1, k + 5, k + 6]:
				st.add_index(v)
	var wm := _water_material()
	var a: Array = town.area
	wm.set_shader_parameter("ctrl", load(TOWN + "tex/river_ctrl.png"))
	wm.set_shader_parameter("area", Vector4(a[0], a[1], a[2] - a[0], a[3] - a[1]))
	wm.set_shader_parameter("speed", Vector2(river.speed[0], river.speed[1]))
	river_mat = wm
	river_lamps = _river_lamps()
	var water := MeshInstance3D.new()
	water.name = "River"
	water.mesh = st.commit()
	water.material_override = wm
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water)


## 倒影会落在河里、且没被房子挡住的灯
func _river_lamps() -> PackedVector4Array:
	var out := PackedVector4Array()
	var mask := (load(TOWN + "mask.png") as Texture2D).get_image()
	var a: Array = town.area
	var c: Dictionary = layout.camera
	var pitch := deg_to_rad(float(c.pitch))
	var up := float(c.distance) * sin(pitch) + 1.0
	var all: Array = river.fires.map(func(f: Array) -> Array: return [f[0], 1.6, f[1], 1.9]) + town.lights
	for l: Array in all:
		var at := Vector3(l[0], l[1], l[2])
		var k := (at.y + 1.0) / (at.y + 1.0 + up)
		var hit := Vector3(at.x, -1.0, at.z + k * float(c.distance) * cos(pitch))     # 镜头正对这盏灯时的倒影点
		var wet := false
		for dz: float in [-3.0, -1.5, 0.0, 1.5, 3.0]:
			var px := Vector2i(int((hit.x - a[0]) / (a[2] - a[0]) * mask.get_width()), int((hit.z + dz - a[1]) / (a[3] - a[1]) * mask.get_height()))
			wet = wet or (Rect2i(Vector2i.ZERO, mask.get_size()).has_point(px) and mask.get_pixelv(px).b > 0.5)
		if wet and out.size() < 32 and not fader.blocked(hit, at):
			out.append(Vector4(at.x, at.y, at.z, l[3] if l.size() > 3 else 1.0))
	return out


## 火盆里的火（天黑点着，白天只有木炭）
func _build_fires() -> void:
	var m := ShaderMaterial.new()
	m.shader = preload("res://town/fire.gdshader")
	m.set_shader_parameter("sheet", load(DIR + "tex/fx_fire.png"))
	var q := QuadMesh.new()
	q.size = Vector2(30.0, 46.0) / TEXEL
	for i in river.fires.size():
		var f: Array = river.fires[i]
		var mi := MeshInstance3D.new()
		mi.mesh = q
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3(f[0], FIRE_Y + q.size.y * 0.5, f[1] + 0.03)
		flora.add_child(mi)
		fire_cards.append(mi)
		mi.set_instance_shader_parameter("phase", fposmod(i * 0.37, 1.0))


func _water_material() -> ShaderMaterial:
	var wm := ShaderMaterial.new()
	wm.render_priority = -10                      # 水读屏幕，要赶在半透明的淡出房屋之前画
	wm.shader = RIVER
	wm.set_shader_parameter("noise", load(TOWN + "tex/water_noise.png"))
	wm.set_shader_parameter("bed", load(TOWN + "tex/riverbed.png"))
	water_mats.append(wm)
	return wm


## 喷泉两层水盘换成同一套水的静水模式
func _build_fountain_water() -> void:
	super()
	for mi: MeshInstance3D in flora.get_children().filter(func(c: Node) -> bool: return c is MeshInstance3D and c.mesh is CylinderMesh):
		var wm := _water_material()
		wm.set_shader_parameter("pool", true)
		wm.set_shader_parameter("pool_shape", Vector3(FOUNTAIN.x, FOUNTAIN.z, mi.mesh.top_radius))
		mi.material_override = wm


# ---------------------------------------------------------------- 碰撞

func _solid(center: Vector3, size: Vector3, yaw: float) -> void:
	_add_box($Collision, center, size)
	($Collision.get_child(-1) as Node3D).rotation.y = yaw


func _build_collision() -> void:
	super()
	_solid(Vector3(0, -0.5, 0), Vector3(220, 1, 200), 0)
	for h: Dictionary in town.houses:
		if int(h.row) == 0:
			var k: Dictionary = town.kit[h.kind]
			var depth: float = k.y[1] - k.y[0]
			var c := Vector3(0, 2, -(k.y[1] + k.y[0]) * 0.5).rotated(Vector3.UP, h.yaw)
			_solid(Vector3(h.x, 0, h.z) + c, Vector3(k.x[1] - k.x[0], 4, depth), h.yaw)
	for p: Dictionary in town.props:
		if p.solid != null:
			_solid(Vector3(p.x, 1, p.z), Vector3(p.solid[0], 2, p.solid[1]), p.yaw)
	for t: Dictionary in town.trees:
		if t.kind in ["willow", "broadleaf"]:
			_solid(Vector3(t.x, 1, t.z), Vector3(0.7, 2, 0.6), 0)
	for f: Array in river.fires:
		_solid(Vector3(f[0], 1, f[1]), Vector3(0.8, 2, 0.6), 0)
	for s: Array in life_data.solids:
		_solid(Vector3(s[0], 1, s[1]), Vector3(s[2], 2, s[3]), 0)
	for w: Array in town.walls:                   # 沿河岸的空气墙，桥头已留口
		var d := Vector3(w[2] - w[0], 0, w[3] - w[1])
		_solid(Vector3(w[0] + w[2], 4, w[1] + w[3]) * 0.5, Vector3(d.length() + 0.1, 4, 0.3), -atan2(d.z, d.x))
	# 桥面按拱形铺斜板（与 town_props.bridge 的 deck 一致），两侧拦住
	for b: Array in town.bridges:
		var xf := Transform3D(Basis(Vector3.UP, b[2]), Vector3(b[0], 0, b[1]))
		for i in 12:
			var x0 := -5.0 + 10.0 * i / 12.0
			var x1 := x0 + 10.0 / 12.0
			var y0 := 1.35 * (1.0 - x0 * x0 / 25.0) + 0.03
			var y1 := 1.35 * (1.0 - x1 * x1 / 25.0) + 0.03
			_add_box($Collision, Vector3.ZERO, Vector3(Vector2(x1 - x0, y1 - y0).length() + 0.04, 0.3, 3.4))
			($Collision.get_child(-1) as Node3D).transform = xf * Transform3D(Basis(Vector3.BACK, atan2(y1 - y0, x1 - x0)), Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5 - 0.15, 0))
		for s: float in [-1.0, 1.0]:
			_add_box($Collision, Vector3.ZERO, Vector3(10.4, 6, 0.3))
			($Collision.get_child(-1) as Node3D).transform = xf * Transform3D(Basis(), Vector3(0, 2, s * 1.62))


# ---------------------------------------------------------------- 植物

func _card(kind: String, pos: Vector3, shade := 1.0, phase := -1.0, sway := 1.0, flip := -1) -> void:
	super(kind, pos, shade, phase, sway, flip)
	_group.append([kind, cards[kind].size() - 1])


func _build_plants() -> void:
	var trees := []
	for t: Dictionary in town.trees:
		_group = []
		var at := Vector3(t.x, t.y, t.z)
		match t.kind:
			"broadleaf": broadleaf(at, int(t.seed))
			"willow": willow(at, int(t.seed))
			_:
				_r.seed = int(t.seed)
				_tint = _leaf_tint(_r)
				_card(t.kind, at, 1.0)
				_tint = Color.WHITE
		if t.kind != "shrub":
			trees.append(_group)
	_group = []                                  # 收尾：后面的花草不属于最后那棵树
	for p: Array in town.plants:
		_card(p[0], Vector3(p[1], p[2], p[3]), _r.randf_range(0.9, 1.08), fposmod(float(p[1]) * 0.09, 1.0))
	var big := _build_life()
	var hung := _hang_plants()
	_commit_cards()
	life.start(flora)
	for m in card_mats:
		m.set_shader_parameter("fade_r", 0.0)     # 不用圆形镂空，改由 fader 整棵淡出
		if m.get_shader_parameter("crown") != null:
			crown_mats.append(m)
	for g: Array in trees + big:
		fader.add_cards(_card_refs(g))
	for h: Array in hung:
		fader.attach_cards(h[0], _card_refs(h[1]))


## 雕像、彩旗、长幡、货物和小动物（位置由 town_life.py 生成）。返回要跟主角遮挡一起淡出的大件
func _build_life() -> Array:
	add_child(life)
	var big := []
	_r.seed = 55
	for i in life_data.cards.size():
		var c: Array = life_data.cards[i]
		_group = []
		_card(c[0], Vector3(c[1], c[2], c[3]), 1.0, 0.0 if String(c[0]).begins_with("polflag") else _r.randf(), 1.0, 0)
		if float(i) in life_data.tall:
			big.append(_group)
	for f: Array in river.fires:
		_card("brazier", Vector3(f[0], 0, f[1]), 1.0)
	for c: Array in river.cards:                 # 水里的石头和睡莲
		_card(c[0], Vector3(c[1], -1.06, c[2]), 1.0)
	var colors := ["pen_r", "pen_w", "pen_y", "pen_b", "pen_w", "pen_g"]
	for s: Array in life_data.swags:             # 绳子按下垂曲线走，每 10 个像素一面旗
		var a := Vector3(s[0][0], s[0][1], s[0][2])
		var b := Vector3(s[1][0], s[1][1], s[1][2])
		var n := maxi(2, roundi(a.distance_to(b) * TEXEL / 10.0))
		for k in n:
			var t := (k + 0.5) / n
			var p := a.lerp(b, t) - Vector3(0, float(s[2]) * 4.0 * t * (1.0 - t), 0)
			_card(colors[k % 6], p - Vector3(0, 14.0 / TEXEL, 0), 1.0, fposmod(t * n * 0.11, 1.0), 1.0, 0)
	life.register(life_data, func(kind: String, at: Vector3) -> void: _card(kind, at, 1.0, _r.randf(), 1.0, 0))
	_group = []
	return big


## 屋顶烟囱的陶管口（房子自己的坐标）；没有就返回空
func _chimney(mesh: Mesh) -> Array:
	if not _pots.has(mesh):
		var top := Vector3(0, 3.5, 0)
		var found := false
		for i in mesh.get_surface_count():
			if mesh.surface_get_material(i).resource_name == "pot":
				for v: Vector3 in mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
					if v.y > top.y + 0.02:
						top = v
						found = true
		_pots[mesh] = [top] if found else []
	return _pots[mesh]


func _card_refs(group: Array) -> Array:
	return group.map(func(c: Array) -> Array:
		var mi: MultiMeshInstance3D = flora.get_node(c[0])
		return [mi, c[1], (mi.multimesh.mesh as QuadMesh).size])


## 窗台花箱、墙上常春藤、摊位蔬菜、石缝藤草：模型只给种植点（town_flora.json / bank_flora.json），这里摆序列帧面片。
## 返回 [[房子节点, 面片], ...]，房子淡出时一起淡。
func _hang_plants() -> Array:
	var out := []
	var points: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(TOWN + "town_flora.json"))
	for i in _placed.size():
		var mi: MeshInstance3D = _placed[i][0]
		var kind: String = _placed[i][1].kind
		if points.has(kind):
			_group = []
			_r.seed = 7000 + i
			var color: String = ["r", "r", "p", "w"][_r.randi() % 4]          # 一户一种花色
			for a: Array in points[kind]:
				_hang(a, mi.transform, color)
			if i % 5 < 3 and _placed[i][1].has("look"):       # 六成人家在生火
				for v: Vector3 in _chimney(mi.mesh):
					_card("smoke", mi.transform * v + Vector3(0.25, -0.08, 0.05), 1.0, _r.randf(), 1.0, 0)
			if not _group.is_empty():
				out.append([mi, _group])
	_r.seed = 90
	for a: Array in JSON.parse_string(FileAccess.get_file_as_string(TOWN + "bank_flora.json")):
		_hang(a, Transform3D.IDENTITY, "")
	return out


func _hang(a: Array, xf: Transform3D, color: String) -> void:
	var out := xf.basis * Vector3(a[4], 0, a[5])
	if out.z < -0.1:       # 背对镜头的墙，永远看不到
		return
	var kind: String = {"box": "box_" + color, "ivy": "ivy_", "creep": "creep_", "veg": "veg"}[a[0]]
	if kind != "veg":
		kind += "a" if _r.randf() < 0.5 else "b"
	var below: float = {"box": 9.0, "ivy": 9.0, "creep": 14.0, "veg": 0.0}[a[0]]       # 种植点以下的像素数
	var p: Vector3 = xf * Vector3(a[1], a[2], a[3])
	if a[0] == "box":                              # 斜墙上面片伸出箱沿会显得偏向一侧，横向拉回箱子中间
		p.x -= out.x * 0.3
	_card(kind, p - Vector3(0, below / TEXEL, 0) + Vector3(0, 0, _r.randf_range(0.0, 0.03)), _r.randf_range(0.88, 1.08), _r.randf(), 1.0)


# ---------------------------------------------------------------- 地标间快速移动

func travel(step: int) -> String:
	var pts: Array = layout.points
	_spot = posmod(_spot + step, pts.size())
	travel_to(pts[_spot].id)
	return pts[_spot].id


## 直接到某个地标门前
func travel_to(id: String) -> void:
	for i in layout.points.size():
		var pt: Dictionary = layout.points[i]
		if pt.id == id:
			_spot = i
			place_player(pt.pos.x, pt.pos.y + 0.6)
			set_camera_x(player.position.x)
