extends Node3D
## 蛛巢深渊的 HD-2D 场景：3D 洞窟、灯光、雾和整张图摆件。只管画面，碰撞和战斗仍在 dungeon.gd / run.gd。
## 1 单位 = 1 格 = 38 地图像素。地面纵向按 1 / sin(俯角) 拉长，斜着看下去正好与地图一样大，角色画布才能对齐。
## 参数在 data/cavern.json。

const Data = preload("res://data_registry.gd")
const Dungeon = preload("res://dungeon.gd")
const DIR := "res://cavern/"
const FIRE: Shader = preload("res://town/fire.gdshader")
const TALL_LAYER := 2                            ## 会挡住角色的高物额外画一遍用的渲染层
const DESIGN_HEIGHT := 600.0
const MAX_ENTITY_LIGHTS := 24

static var _shared := {}                         ## 贴图和材质跨房间共用

var look: Dictionary = Data.cavern_look()
var camera := Camera3D.new()
var pitch: float
var stretch: float                               ## 地面纵向拉伸
var reach: float                                 ## 镜头距离（格）
var talls: Array[Dictionary] = []                ## {node, at（地图像素）, half, height, on}
var over_view: SubViewport                       ## 单独画高物的一层，盖在被挡住的角色上面
var fplus := RenderingServer.get_current_rendering_method() == "forward_plus"

var _over_camera: Camera3D
var _room: Node3D
var _seals: Array[MeshInstance3D] = []
var _seal_open := 0.0
var _door_open := false
var _flicker: Array[Dictionary] = []
var _hero_light := OmniLight3D.new()
var _dust: GPUParticles3D
var _lights: Array[Dictionary] = []              ## 给角色染色用：{at, radius, color, energy, node}
var _saved := {}
var _clock := 0.0


func _ready() -> void:
	pitch = deg_to_rad(float(look.camera.pitch))
	stretch = 1.0 / sin(pitch)
	reach = distance_px() / Dungeon.TILE_SIZE
	_build_environment()
	_build_camera()
	_hero_light.light_color = Color(look.hero_light[0])
	_hero_light.light_energy = float(look.hero_light[1])
	_hero_light.omni_range = float(look.hero_light[2])
	_hero_light.light_volumetric_fog_energy = 0.0
	_hero_light.light_specular = 0.0
	add_child(_hero_light)
	_build_dust()
	var vp := get_viewport()
	_saved = {"msaa": vp.msaa_3d, "taa": vp.use_taa}
	if fplus:
		vp.msaa_3d = Viewport.MSAA_4X
		vp.use_taa = true


func _exit_tree() -> void:
	var vp := get_viewport()
	if vp != null and not _saved.is_empty():
		vp.msaa_3d = _saved.msaa
		vp.use_taa = _saved.taa


# ---------------------------------------------------------------- 镜头与坐标

func distance_px() -> float:
	return DESIGN_HEIGHT * 0.5 / tan(deg_to_rad(float(look.camera.fov)) * 0.5)


func slope() -> float:
	return 1.0 / tan(deg_to_rad(float(look.camera.pitch)))


## 地图像素 → 世界坐标（地面）
func world(at: Vector2, height := 0.0) -> Vector3:
	var p := (at - Dungeon.ORIGIN) / Dungeon.TILE_SIZE
	return Vector3(p.x, height, p.y * stretch)


## 镜头对准的地图位置：跟着玩家，夹在房间里，四周只露一圈岩壁
func camera_goal(target: Vector2, bounds: Rect2, view: Vector2) -> Vector2:
	var edge := float(look.camera.edge) * Dungeon.TILE_SIZE
	var lo := bounds.position + view * 0.5 - Vector2(edge, edge * 1.6)
	var hi := bounds.end - view * 0.5 + Vector2(edge, edge)
	var middle := bounds.get_center()
	return Vector2(clampf(target.x, lo.x, hi.x) if lo.x < hi.x else middle.x,
		clampf(target.y, lo.y, hi.y) if lo.y < hi.y else middle.y)


func aim_camera(focus: Vector2) -> void:
	camera.position = world(focus) + Vector3(0, sin(pitch), cos(pitch)) * reach
	_over_camera.global_transform = camera.global_transform
	_dust.position = world(focus, 2.0)


func _build_camera() -> void:
	camera.fov = float(look.camera.fov)
	camera.near = 4.0
	camera.far = reach + 60.0
	camera.rotation.x = -pitch
	if fplus:
		var dof: Dictionary = look.environment.dof
		var attr := CameraAttributesPractical.new()
		attr.dof_blur_far_enabled = true
		attr.dof_blur_far_distance = reach + float(dof.far_offset)
		attr.dof_blur_far_transition = float(dof.far_transition)
		attr.dof_blur_near_enabled = true
		attr.dof_blur_near_distance = reach - float(dof.near_offset)
		attr.dof_blur_near_transition = float(dof.near_transition)
		attr.dof_blur_amount = float(dof.amount)
		camera.attributes = attr
	add_child(camera)
	camera.make_current()
	# 高物层：同一个世界、同一个机位，只看 TALL_LAYER，背景透明
	over_view = SubViewport.new()
	over_view.transparent_bg = true
	over_view.msaa_3d = Viewport.MSAA_4X if fplus else Viewport.MSAA_2X
	over_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(over_view)
	_over_camera = Camera3D.new()
	_over_camera.fov = camera.fov
	_over_camera.near = camera.near
	_over_camera.far = camera.far
	_over_camera.cull_mask = 1 << (TALL_LAYER - 1)
	var env := _base_environment()
	env.background_mode = Environment.BG_CLEAR_COLOR
	_over_camera.environment = env
	over_view.add_child(_over_camera)
	_over_camera.make_current()


# ---------------------------------------------------------------- 光照

func _base_environment() -> Environment:
	var L: Dictionary = look.environment
	var env := Environment.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(L.ambient[0])
	env.ambient_light_energy = float(L.ambient[1])
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = float(L.exposure)
	return env


func _build_environment() -> void:
	var L: Dictionary = look.environment
	var env := _base_environment()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(L.background)
	env.glow_enabled = true
	env.glow_intensity = float(L.glow[0])
	env.glow_bloom = float(L.glow[1])
	env.glow_hdr_threshold = float(L.glow[2])
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.adjustment_enabled = true
	env.adjustment_brightness = float(L.grade[0])
	env.adjustment_contrast = float(L.grade[1])
	env.adjustment_saturation = float(L.grade[2])
	if fplus:
		env.ssao_enabled = true
		env.ssao_radius = float(L.ssao.radius)
		env.ssao_intensity = float(L.ssao.intensity)
		env.ssao_power = float(L.ssao.power)
		env.ssil_enabled = true
		env.ssil_radius = float(L.ssil.radius)
		env.ssil_intensity = float(L.ssil.intensity)
		# 镜头到地面 40 格，空气里不能有雾；只在洞窟范围放一块雾体积（见 _build_fog）
		env.volumetric_fog_enabled = true
		env.volumetric_fog_density = 0.0
		env.volumetric_fog_anisotropy = float(L.fog.anisotropy)
		env.volumetric_fog_length = reach + 24.0
		env.volumetric_fog_detail_spread = 1.0
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var key: Dictionary = look.key
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(key.color)
	sun.light_energy = float(key.energy)
	sun.rotation_degrees = Vector3(-float(key.pitch), float(key.yaw), 0.0)
	sun.light_angular_distance = float(key.angular)
	sun.light_volumetric_fog_energy = float(key.volumetric)
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = reach + 24.0
	add_child(sun)


func _build_fog(size: Vector2i) -> void:
	if not fplus:
		return
	var fog: Dictionary = look.environment.fog
	var fm := FogMaterial.new()
	fm.density = float(fog.density)
	fm.albedo = Color(fog.albedo)
	fm.emission = Color(fog.emission) * float(fog.emission_energy)
	fm.height_falloff = 0.25
	fm.edge_fade = 0.2
	var fv := FogVolume.new()
	fv.shape = RenderingServer.FOG_VOLUME_SHAPE_BOX
	fv.size = Vector3(size.x + 8.0, float(fog.height), (size.y + 8.0) * stretch)
	fv.position = Vector3(size.x * 0.5, float(fog.height) * 0.5 - 0.5, size.y * 0.5 * stretch)
	fv.material = fm
	_room.add_child(fv)


## 从洞顶裂缝落到水洼上的光柱
func _add_shaft(at: Vector3) -> void:
	var spec: Dictionary = look.shaft
	var spot := SpotLight3D.new()
	spot.light_color = Color(spec.color)
	spot.light_energy = float(spec.energy)
	spot.light_volumetric_fog_energy = float(spec.volumetric)
	spot.spot_angle = float(spec.angle)
	spot.spot_range = float(spec.height) + 5.0
	spot.spot_attenuation = 0.4
	spot.shadow_enabled = fplus
	_room.add_child(spot)
	spot.look_at_from_position(at + Vector3(-3.0, float(spec.height), -2.0), at, Vector3.RIGHT)


func _add_light(at: Vector2, spec: Array, phase: float) -> void:
	var o := OmniLight3D.new()
	o.position = world(at, float(spec[3])) + Vector3(0, 0, 0.45)
	o.light_color = Color(spec[0])
	o.light_energy = float(spec[1])
	o.omni_range = float(spec[2])
	o.omni_attenuation = 1.3
	o.light_volumetric_fog_energy = 0.8
	o.shadow_enabled = fplus and float(spec[2]) > 5.5
	o.shadow_blur = 1.5
	_room.add_child(o)
	_flicker.append({"node": o, "base": o.light_energy, "amp": float(spec[4]), "phase": phase})
	_lights.append({"at": at, "radius": float(spec[2]) * Dungeon.TILE_SIZE, "color": Color(spec[0]), "energy": float(spec[1]) * 0.16})


func _build_dust() -> void:
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(15, 2.2, 11)
	pm.direction = Vector3.UP
	pm.spread = 180.0
	pm.initial_velocity_min = 0.05
	pm.initial_velocity_max = 0.22
	pm.gravity = Vector3(0, 0.02, 0)
	pm.scale_min = 0.5
	pm.scale_max = 1.4
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 1, 1, 0))
	ramp.set_color(1, Color(1, 1, 1, 0))
	ramp.add_point(0.3, Color(1, 1, 1, 0.55))
	ramp.add_point(0.7, Color(1, 1, 1, 0.55))
	var fade := GradientTexture1D.new()
	fade.gradient = ramp
	pm.color_ramp = fade
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color("#9fdcea")
	var quad := QuadMesh.new()
	quad.size = Vector2(0.05, 0.05)
	quad.material = mat
	_dust = GPUParticles3D.new()
	_dust.amount = 90 if fplus else 40
	_dust.lifetime = 7.0
	_dust.preprocess = 7.0
	_dust.local_coords = false
	_dust.process_material = pm
	_dust.draw_pass_1 = quad
	_dust.visibility_aabb = AABB(Vector3(-20, -4, -16), Vector3(40, 10, 32))
	add_child(_dust)


# ---------------------------------------------------------------- 房间

func build(dungeon: Dungeon) -> void:
	if _room != null:
		_room.queue_free()
	_room = Node3D.new()
	add_child(_room)
	talls.clear()
	_seals.clear()
	_flicker.clear()
	_lights.clear()
	var layout := dungeon.layout
	_build_terrain(dungeon)
	_build_fog(layout.size)
	for ob in layout.obstacles:
		var area: Rect2i = ob.area
		var at := Dungeon.ORIGIN + (Vector2(area.position) + Vector2(area.size.x * 0.5, area.size.y * 0.82)) * Dungeon.TILE_SIZE
		_add_prop(str(ob.kind), at, posmod(area.position.x * 7 + area.position.y * 3, 2) == 0, 1.0)
	for item in layout.decor:
		_add_prop(str(item.kind), Dungeon.ORIGIN + (item.pos as Vector2) * Dungeon.TILE_SIZE, bool(item.flip), float(item.scale))
	for i in mini(2, layout.pools.size()):
		var pool := layout.pools[i]
		_add_shaft(Vector3(pool.x, 0.0, pool.y * stretch))
	for direction: Vector2i in Dungeon.DIRECTIONS:
		if dungeon.neighbor_in(direction) >= 0:
			_build_door(dungeon, direction)
	_door_open = dungeon.door_open
	_seal_open = 1.0 if _door_open else 0.0
	_apply_seals()


## 每格一个像素：岩石、高度、水洼、明暗
func _build_terrain(dungeon: Dungeon) -> void:
	var layout := dungeon.layout
	var margin := int(look.margin)
	var span := layout.size + Vector2i(margin, margin) * 2
	var open := PackedByteArray()
	open.resize(span.x * span.y)
	var dark := PackedFloat32Array()
	dark.resize(span.x * span.y)
	for y in layout.size.y:
		for x in layout.size.x:
			open[(y + margin) * span.x + x + margin] = layout.floor_mask[y * layout.size.x + x]
	for direction: Vector2i in Dungeon.DIRECTIONS:            # 门外接一段渐暗的通道
		if dungeon.neighbor_in(direction) < 0:
			continue
		for cell: Vector2i in dungeon._door_cells(direction):
			for i in range(0, margin):
				var c := cell + direction * i + Vector2i(margin, margin)
				open[c.y * span.x + c.x] = 1
				dark[c.y * span.x + c.x] = clampf(i * 0.17, 0.0, 0.96)
	# 离地面几格：越往岩石深处越暗
	var steps := PackedInt32Array()
	steps.resize(open.size())
	steps.fill(99)
	var queue := PackedInt32Array()
	for k in open.size():
		if open[k] == 1:
			steps[k] = 0
			queue.append(k)
	var cursor := 0
	while cursor < queue.size():
		var k := queue[cursor]
		cursor += 1
		var x := k % span.x
		for step: int in [-1, 1, -span.x, span.x]:
			var n := k + step
			if n < 0 or n >= steps.size() or (step == -1 and x == 0) or (step == 1 and x == span.x - 1) or steps[n] <= steps[k] + 1:
				continue
			steps[n] = steps[k] + 1
			queue.append(n)
	var tall := float(look.wall_height)
	var image := Image.create(span.x, span.y, false, Image.FORMAT_RGBA8)
	for x in span.x:
		var gap := 99                                       # 往画面上方数，隔几格才是地面
		for y in span.y:
			var k := y * span.x + x
			gap = 0 if open[k] == 1 else gap + 1
			# 北边有地面的岩壁会挡住那块地面：矮到只遮住一点点，离得越远越高
			var high := minf(tall, (0.30 + (gap - 1) * 0.9) / cos(pitch)) if gap > 0 else 0.0
			var at := Vector2(x + 0.5 - margin, y + 0.5 - margin)
			var wet := 0.0
			for pool in layout.pools:
				wet = maxf(wet, clampf(1.0 - (at.distance_to(Vector2(pool.x, pool.y)) - pool.z + 0.8) / 1.6, 0.0, 1.0))
			var shade := dark[k] if open[k] == 1 else clampf((steps[k] - 1) * 0.2, 0.0, 0.9)
			image.set_pixel(x, y, Color(0.0 if open[k] == 1 else 1.0, high / 4.0, wet, shade))
	var plane := PlaneMesh.new()
	var per := 4 if fplus else 3
	plane.size = Vector2(span.x, span.y * stretch)
	plane.subdivide_width = span.x * per - 1
	plane.subdivide_depth = span.y * per - 1
	plane.center_offset = Vector3(span.x * 0.5 - margin, 0.0, (span.y * 0.5 - margin) * stretch)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://cavern/terrain.gdshader")
	mat.set_shader_parameter("cells", ImageTexture.create_from_image(image))
	mat.set_shader_parameter("area", Vector4(-margin, -margin, span.x, span.y))
	mat.set_shader_parameter("stretch", stretch)
	mat.set_shader_parameter("noise", _noise())
	for key: String in ["floor_tint", "wall_tint", "soil_tint", "water"]:
		mat.set_shader_parameter(key, Color(look.terrain[key]))
	mat.set_shader_parameter("tile_span", float(look.terrain.tile_span))
	for t: Array in [["floor_tex", "floor"], ["floor_nrm", "floor_n"], ["wall_tex", "wall"], ["wall_nrm", "wall_n"]]:
		mat.set_shader_parameter(t[0], load(DIR + "tex/%s.png" % t[1]))
	mat.set_shader_parameter("soil_tex", load("res://town/tex/sand.png"))
	var ground := MeshInstance3D.new()
	ground.mesh = plane
	ground.material_override = mat
	ground.custom_aabb = AABB(Vector3(-margin, -1.0, -margin * stretch), Vector3(span.x, tall * 1.4 + 2.0, span.y * stretch))
	_room.add_child(ground)


static func _noise() -> Texture2D:
	return load(DIR + "tex/noise.png")


# ---------------------------------------------------------------- 摆件

func _add_prop(kind: String, at: Vector2, flip: bool, scale_by: float) -> void:
	var spec: Dictionary = look.props[kind]
	var tex: Texture2D = load(DIR + "props/%s.png" % spec.tex)
	var high := float(spec.height) * scale_by
	var wide := high * tex.get_width() / tex.get_height()
	var mi := MeshInstance3D.new()
	mi.mesh = _unit_quad()
	mi.material_override = _prop_material(kind, spec, tex)
	var phase := fposmod(at.x * 0.0137 + at.y * 0.0171, 1.0)
	mi.set_instance_shader_parameter("phase", phase)
	var mirror := -1.0 if flip else 1.0
	if spec.get("flat", false):
		# 先在图上转个角度，再按地面拉伸：同一张蛛丝不会一眼看出是重复的
		var turn := Transform3D(Basis(Vector3.UP, phase * TAU) * Basis(Vector3.RIGHT, -PI * 0.5) * Basis.from_scale(Vector3(wide * mirror, high, 1.0)))
		turn.origin = turn.basis * Vector3(0, -0.5, 0)
		mi.transform = Transform3D(Basis.from_scale(Vector3(1, 1, stretch)), world(at, 0.06 + phase * 0.02)) * turn
	else:
		# 竖着的面片从 pitch 角看下去会变矮，先拉高，画面上才是原来的比例
		mi.scale = Vector3(wide * mirror, high / cos(pitch), 1.0)
		var base := world(at)
		if spec.has("hang"):
			base += Vector3(0, float(spec.hang), 0.32)
			if spec.get("corner", false):
				base.x += wide * 0.5 * mirror - 0.15 * mirror
		mi.position = base
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if spec.has("web") else GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	_room.add_child(mi)
	if spec.get("tall", false):
		talls.append({"node": mi, "at": at, "half": wide * 0.30 * Dungeon.TILE_SIZE, "height": high * 0.92 * Dungeon.TILE_SIZE, "on": false})
	if spec.has("light"):
		_add_light(at, spec.light, phase)
	if spec.get("fire", false):
		_add_fire(at, high, phase)


## 底边中点为原点、宽高各 1 的面片
static func _unit_quad() -> QuadMesh:
	if not _shared.has("quad"):
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE
		quad.center_offset = Vector3(0, 0.5, 0)
		_shared["quad"] = quad
	return _shared["quad"]


static func _prop_material(kind: String, spec: Dictionary, tex: Texture2D) -> ShaderMaterial:
	if _shared.has(kind):
		return _shared[kind]
	var mat := ShaderMaterial.new()
	mat.set_shader_parameter("tex", tex)
	if spec.has("web"):
		mat.shader = preload("res://cavern/web.gdshader")
		mat.set_shader_parameter("tint", Color(0.82, 0.88, 0.92, float(spec.web)))
	else:
		mat.shader = preload("res://cavern/card.gdshader")
		mat.set_shader_parameter("sway", float(spec.get("sway", 0.0)))
		if spec.has("glow"):
			mat.set_shader_parameter("glow", float(spec.glow[0]))
			mat.set_shader_parameter("glow_color", Color(spec.glow[1]))
	_shared[kind] = mat
	return mat


func _add_fire(at: Vector2, base: float, phase: float) -> void:
	if not _shared.has("fire"):
		var mat := ShaderMaterial.new()
		mat.shader = FIRE
		mat.set_shader_parameter("sheet", load("res://assets/hub_city/tex/fire_forge.png"))
		_shared["fire"] = mat
	var mi := MeshInstance3D.new()
	mi.mesh = _unit_quad()
	mi.material_override = _shared["fire"]
	mi.scale = Vector3(0.62, 0.95 / cos(pitch), 1.0)
	mi.position = world(at, base * 0.74 / cos(pitch)) + Vector3(0, 0, 0.03)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.set_instance_shader_parameter("phase", phase)
	_room.add_child(mi)


# ---------------------------------------------------------------- 门

## 门两侧立石柱，北门加一道门楣；战斗没打完时蛛丝封住门洞
func _build_door(dungeon: Dungeon, direction: Vector2i) -> void:
	var bounds := dungeon.door_bounds(direction)
	var mid := bounds.get_center()
	var across := Vector2(absi(direction.y), absi(direction.x))
	var tall := 2.5 if direction.y < 0 else (0.9 if direction.y > 0 else 1.5)
	for side: float in [-1.0, 1.0]:
		var foot := world(mid + across * side * Dungeon.TILE_SIZE * 1.16 - Vector2(direction) * 21.0)
		_box(foot + Vector3(0, 0.15, 0), Vector3(0.78, 0.36, 0.78))
		_box(foot + Vector3(0, tall * 0.5, 0), Vector3(0.52, tall, 0.52))
		_box(foot + Vector3(0, tall, 0), Vector3(0.74, 0.26, 0.74))
	if direction.y < 0:
		_box(world(mid - Vector2(direction) * 21.0, tall + 0.32), Vector3(3.5, 0.42, 0.62))
	if not _shared.has("seal"):
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://cavern/web.gdshader")
		mat.set_shader_parameter("tex", load(DIR + "props/web_round.png"))
		mat.set_shader_parameter("tint", Color(0.88, 0.93, 1.0, 0.95))
		mat.set_shader_parameter("seal", 1.0)
		_shared["seal"] = mat
	var web := MeshInstance3D.new()
	web.mesh = _unit_quad()
	web.material_override = _shared["seal"]
	web.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if direction.y != 0:
		web.scale = Vector3(2.5, 2.3 if direction.y < 0 else 1.7, 1.0)
		web.position = world(mid - Vector2(direction) * 8.0, 0.02)
	else:
		# 左右的门正对镜头侧面：蛛丝从门槛斜着搭到门洞里，俯视才看得见
		var out := Vector3(direction.x, 0, 0)
		var rise := (out * 1.1 + Vector3.UP * 1.3)
		var along := Vector3(0, 0, 2.3 * stretch)
		web.transform = Transform3D(Basis(along, rise, along.cross(rise).normalized()),
			world(mid - Vector2(direction) * 16.0, 0.03))
	_room.add_child(web)
	_seals.append(web)


func _box(at: Vector3, extent: Vector3) -> void:
	if not _shared.has("stone"):
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://cavern/stone.gdshader")
		mat.set_shader_parameter("tex", load(DIR + "tex/wall.png"))
		mat.set_shader_parameter("nrm", load(DIR + "tex/wall_n.png"))
		mat.set_shader_parameter("tint", Color("#eef0ea"))
		_shared["stone"] = mat
	var box := BoxMesh.new()
	box.size = extent
	var mi := MeshInstance3D.new()
	mi.mesh = box
	mi.material_override = _shared["stone"]
	mi.position = at
	_room.add_child(mi)


func _apply_seals() -> void:
	for web in _seals:
		web.visible = _seal_open < 1.0
		web.set_instance_shader_parameter("open", _seal_open * 1.15)


# ---------------------------------------------------------------- 每帧

func update(dt: float, door_open: bool, hero: Vector2) -> void:
	_clock += dt
	if door_open != _door_open:
		_door_open = door_open
	var goal := 1.0 if _door_open else 0.0
	if _seal_open != goal:
		_seal_open = move_toward(_seal_open, goal, dt / 0.7)
		_apply_seals()
	_hero_light.position = world(hero, 1.7) + Vector3(0, 0, 1.2)
	for f in _flicker:
		var wave := sin(_clock * 9.0 + f.phase * 40.0) * 0.6 + sin(_clock * 23.0 + f.phase * 90.0) * 0.4
		(f.node as OmniLight3D).light_energy = f.base * (1.0 + wave * f.amp)


## 哪些高物正挡在角色前面：放进高物层，由 battlefield 半透明地盖在角色身上
func update_occluders(hero: Vector2, others: Array[Vector2]) -> bool:
	var any := false
	for t in talls:
		var on := _behind(t, hero)
		if not on:
			for p in others:
				if _behind(t, p):
					on = true
					break
			# 玩家正站在它前面时不盖，免得反过来把玩家遮住
			if on and absf(hero.x - t.at.x) < t.half + 22.0 and hero.y >= t.at.y and hero.y - t.at.y < 60.0:
				on = false
		if on != t.on:
			t.on = on
			(t.node as MeshInstance3D).set_layer_mask_value(TALL_LAYER, on)
		any = any or on
	return any


func _behind(t: Dictionary, p: Vector2) -> bool:
	var ahead: float = t.at.y - p.y
	return ahead > 0.0 and ahead < t.height and absf(p.x - t.at.x) < t.half + 14.0


## 离画面近的灯，给角色画布染色：[位置半径强度, 颜色]，位置为地图像素
func entity_lights(focus: Vector2) -> Array[Dictionary]:
	var near := _lights.filter(func(l: Dictionary) -> bool:
		return absf(l.at.x - focus.x) < 720.0 and absf(l.at.y - focus.y) < 480.0)
	return near.slice(0, MAX_ENTITY_LIGHTS)
