extends Node3D
## 蛛巢深渊的 HD-2D 场景，制作标准同小镇：崖壁、残墙、石柱等硬质物件是 Blender 模块（cavern_kit.glb，贴图 80 纹素/米）；
## 菌菇、蛛丝、幡布、骨头是 2D 像素面片（32 纹素/米，会动的 8 帧循环）；水洼用小镇的河水着色器。只管画面，碰撞和战斗仍在 dungeon.gd / run.gd。
## 1 单位 = 1 格 = 38 地图像素。地面纵向按 1 / sin(俯角) 拉长，斜着看下去正好与地图一样大，角色画布才能对齐。
## 参数在 data/cavern.json。

const Data = preload("res://data_registry.gd")
const Dungeon = preload("res://dungeon.gd")
const DIR := "res://cavern/"
const TEXEL := 32.0                              ## 2D 面片的纹素/格，与主角一致
const FIRE: Shader = preload("res://town/fire.gdshader")
const WATER: Shader = preload("res://town/river.gdshader")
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
var _seals: Array[MeshInstance3D] = []           ## 封门的蛛丝
var _seal_open := 0.0
var _door_open := false
var _eggs: Array[Array] = []                      ## 可击碎的卵：[Dungeon.Egg, 面片]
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
	# 斜着看：画面上半截看到的地面比下半截远；北边多露一段岩壁，拱门才不会被顶上的界面挡住
	var half := view.y * 0.5
	var far := distance_px()
	var lo := bounds.position + Vector2(view.x * 0.5 - edge, half * far / (far - half * slope()) - (float(look.wall_height) * cos(pitch) + 6.6) * Dungeon.TILE_SIZE)
	var hi := bounds.end - Vector2(view.x * 0.5 - edge, half * far / (far + half * slope()) - Dungeon.TILE_SIZE * 0.5)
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
	camera.far = reach + 110.0
	camera.rotation.x = -pitch
	if fplus:
		var dof: Dictionary = look.environment.dof
		var attr := CameraAttributesPractical.new()
		attr.dof_blur_far_enabled = true
		attr.dof_blur_far_distance = reach + float(dof.far_offset) * slope()
		attr.dof_blur_far_transition = float(dof.far_transition) * slope()
		attr.dof_blur_near_enabled = true
		attr.dof_blur_near_distance = reach - float(dof.near_offset) * slope()
		attr.dof_blur_near_transition = float(dof.near_transition) * slope()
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
		env.volumetric_fog_length = reach + 45.0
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
	sun.directional_shadow_max_distance = reach + 45.0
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
	_eggs.clear()
	_flicker.clear()
	_lights.clear()
	var layout := dungeon.layout
	_build_terrain(dungeon)
	_build_fog(layout.size)
	for ob in layout.obstacles:
		var area: Rect2i = ob.area
		var at := Dungeon.ORIGIN + (Vector2(area.position) + Vector2(area.size.x * 0.5, area.size.y * 0.82)) * Dungeon.TILE_SIZE
		_add_prop(str(ob.kind), at, posmod(area.position.x * 7 + area.position.y * 3, 2) == 0, 1.0)
	var spec: Dictionary = look.props["eggs"]
	for egg: Dungeon.Egg in dungeon.rooms[dungeon.index].eggs:
		var tex: Texture2D = load(DIR + "flora/eggs.png")
		var mi := _stand(spec, "eggs", world(egg.pos + Vector2(0, egg.side * 0.30)), 0.0, false, egg.side * 1.05 / Dungeon.TILE_SIZE * TEXEL / tex.get_width())
		if not _shared.has("egg"):                 # 比布景里的卵堆偏黄，一眼认得出能打碎
			_shared["egg"] = _shared["eggs"].duplicate()
			_shared["egg"].set_shader_parameter("tint", Color(look.egg_tint))
			_shared["egg"].set_shader_parameter("gain", 0.85)
		mi.material_override = _shared["egg"]
		mi.visible = not egg.broken
		_eggs.append([egg, mi])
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


## 地面、水洼和四周的崖壁。格子图每格一个像素：R 岩石、A 变暗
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
			dark[n] = maxf(dark[n], dark[k])
			queue.append(n)
	var image := Image.create(span.x, span.y, false, Image.FORMAT_RGBA8)
	for y in span.y:
		for x in span.x:
			var k := y * span.x + x
			image.set_pixel(x, y, Color(0.0 if open[k] == 1 else 1.0, 0.0, 0.0, dark[k] if open[k] == 1 else 0.5))
	var plane := PlaneMesh.new()
	plane.size = Vector2(span.x, span.y * stretch)
	plane.center_offset = Vector3(span.x * 0.5 - margin, 0.0, (span.y * 0.5 - margin) * stretch)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://cavern/ground.gdshader")
	mat.set_shader_parameter("cells", ImageTexture.create_from_image(image))
	mat.set_shader_parameter("area", Vector4(-margin, -margin * stretch, span.x, span.y * stretch))
	mat.set_shader_parameter("noise", load(DIR + "tex/noise.png"))
	mat.set_shader_parameter("floor_tint", Color(look.terrain.floor_tint))
	mat.set_shader_parameter("soil_tint", Color(look.terrain.soil_tint))
	for t: Array in [["floor_tex", "floor"], ["floor_nrm", "floor_n"], ["soil_tex", "soil"], ["soil_nrm", "soil_n"]]:
		mat.set_shader_parameter(t[0], load(DIR + "tex/%s.png" % t[1]))
	_build_pools(layout, mat)
	var ground := MeshInstance3D.new()
	ground.mesh = plane
	ground.material_override = mat
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_room.add_child(ground)
	var bays := _ruin_bays(dungeon)
	_build_cliffs(layout, span, margin, open, steps, dark, bays)


## 水洼：地面镂空，露出低一截的水面。控制图记离岸距离和水深，水面着色器与小镇的河相同
func _build_pools(layout: Dungeon.CavernLayout.Layout, ground: ShaderMaterial) -> void:
	const PER := 4
	var wide := layout.size.x * PER
	var deep := int(layout.size.y * stretch) * PER
	var ctrl := Image.create(wide, deep, false, Image.FORMAT_RGBA8)
	ctrl.fill(Color(0, 0, 0, 0))
	var wave := FastNoiseLite.new()
	wave.seed = layout.size.x * 31 + layout.floor_cells
	wave.frequency = 0.32
	for pool in layout.pools:
		var c := Vector2(pool.x, pool.y * stretch)
		var reach_px := Vector2i(int((pool.z + 2.5) * PER), int((pool.z + 2.5) * PER * 1.5))
		var mid := Vector2i(c * PER)
		for y in range(maxi(0, mid.y - reach_px.y), mini(deep, mid.y + reach_px.y)):
			for x in range(maxi(0, mid.x - reach_px.x), mini(wide, mid.x + reach_px.x)):
				var p := (Vector2(x, y) + Vector2(0.5, 0.5)) / PER
				var d := pool.z - ((p - c) * Vector2(1.0, 0.68)).length() + wave.get_noise_2d(p.x, p.y) * 0.9
				var old := ctrl.get_pixel(x, y)
				ctrl.set_pixel(x, y, Color(maxf(old.r, clampf(d * 0.5, 0.0, 1.0)), maxf(old.g, clampf(d * 0.42, 0.0, 0.85)), 0.0,
					maxf(old.a, clampf(1.0 + d / 0.9, 0.0, 1.0))))
	var tex := ImageTexture.create_from_image(ctrl)
	var area := Vector4(0, 0, wide / float(PER), deep / float(PER))
	ground.set_shader_parameter("ctrl", tex)
	ground.set_shader_parameter("pool_area", area)
	if layout.pools.is_empty():
		return
	var W: Dictionary = look.water
	var wm := ShaderMaterial.new()
	wm.shader = WATER
	wm.render_priority = -10
	wm.set_shader_parameter("ctrl", tex)
	wm.set_shader_parameter("area", area)
	wm.set_shader_parameter("noise", load("res://town/tex/water_noise.png"))
	wm.set_shader_parameter("bed", load("res://town/tex/riverbed.png"))
	wm.set_shader_parameter("speed", Vector2(0.02, 1.0))
	for key: String in ["deep", "shallow", "sky", "glint"]:
		wm.set_shader_parameter(key, Color(W[key]))
	for key: String in ["sky_mix", "caustic", "glow", "mirror"]:
		wm.set_shader_parameter(key, float(W[key]))
	# 近处的火光和荧光在水里的倒影
	var lamps := PackedVector4Array()
	for ob in layout.obstacles:
		if ob.kind == "brazier" and lamps.size() < 32:
			var at := (Vector2(ob.area.position) + Vector2(0.5, 0.82))
			lamps.append(Vector4(at.x, 1.4, at.y * stretch, 1.0))
	wm.set_shader_parameter("lamp_count", lamps.size())
	lamps.resize(32)
	wm.set_shader_parameter("lamps", lamps)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for pool in layout.pools:
		var r := Vector2(pool.z + 1.2, (pool.z + 1.2) * 1.5)
		var c := Vector2(pool.x, pool.y * stretch)
		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			var p := c + corner * r
			st.set_uv(p)
			st.set_uv2(Vector2.ZERO)
			st.set_normal(Vector3.UP)
			st.set_tangent(Plane(1, 0, 0, 1))
			st.add_vertex(Vector3(p.x, -0.12, p.y))
	var water := MeshInstance3D.new()
	water.mesh = st.commit()
	water.material_override = wm
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_room.add_child(water)


## 北墙上够直、离门够远的一段：嵌一面神殿残墙，说明这里原来是座地下神殿。返回被占的岩石格
func _ruin_bays(dungeon: Dungeon) -> Dictionary:
	var layout := dungeon.layout
	var taken := {}
	var spots: Array[Vector2i] = []
	for y in range(1, layout.size.y - 1):
		for x in range(1, layout.size.x - 5):
			var fits := true
			for i in 4:
				fits = fits and layout.open(Vector2i(x + i, y)) and not layout.open(Vector2i(x + i, y - 1)) and not layout.open(Vector2i(x + i, y - 2)) \
					and not layout.open(Vector2i(x + i, y - 3))
			if not fits:
				continue
			for direction: Vector2i in Dungeon.DIRECTIONS:
				if dungeon.neighbor_in(direction) >= 0:
					for cell: Vector2i in dungeon._door_cells(direction):
						fits = fits and (absi(cell.x - x - 2) > 5 or absi(cell.y - y) > 3)
			for ob in layout.obstacles:
				fits = fits and not Rect2i(x, y, 4, 1).intersects(ob.area)
			if fits:
				spots.append(Vector2i(x, y))
	var pick := layout.floor_cells * 7 + layout.size.x
	for n in 2:
		if spots.is_empty():
			break
		var at: Vector2i = spots[(pick + n * 13) % spots.size()]
		var mid := Vector3(at.x + 2.0, 0.0, at.y * stretch - 0.12)
		_place("ruin_%d" % ((pick + n) % 2), mid)
		_stand(look.props["eggs_b"], "eggs_b", mid + Vector3(0, 0.92, -0.02), 0.3, false, 1.0)       # 壁龛被蜘蛛占了
		for i in 4:
			taken[at + Vector2i(i, -1)] = true
		for i in range(spots.size() - 1, -1, -1):
			if absi(spots[i].x - at.x) < 9 and absi(spots[i].y - at.y) < 6:
				spots.remove_at(i)
	return taken


## 崖壁：每个岩石格摆岩块模块。北边有地面的岩石会挡住那块地面，所以贴着地面的一圈很矮，离得越远越高
func _build_cliffs(layout: Dungeon.CavernLayout.Layout, span: Vector2i, margin: int, open: PackedByteArray, steps: PackedInt32Array,
		dark: PackedFloat32Array, bays: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = layout.floor_cells * 7919 + layout.size.x * 101 + layout.size.y
	var tall := float(look.wall_height)
	var sets := {}                                          # 模块名 → [[变换, 变暗], ...]
	var put := func(part: String, basis: Basis, at: Vector3, dim: float) -> void:
		if not sets.has(part):
			sets[part] = []
		sets[part].append([Transform3D(basis, at), dim])
	for x in span.x:
		var gap := 99                                       # 往画面上方数，隔几格才是地面
		for y in span.y:
			var k := y * span.x + x
			if open[k] == 1:
				gap = 0
				var above := y > 0 and open[k - span.x] == 0
				var beside := (x > 0 and open[k - 1] == 0) or (x < span.x - 1 and open[k + 1] == 0)
				if (above or beside) and dark[k] < 0.1 and rng.randf() < (0.55 if above else 0.3):
					var side := -0.42 if x > 0 and open[k - 1] == 0 else 0.42
					var at := Vector3(x + 0.5 - margin + (0.0 if above else side), 0.0, (y - margin + (0.05 if above else 0.5)) * stretch)
					put.call("scree_%d" % rng.randi_range(0, 3), Basis(Vector3.UP, rng.randf_range(-0.3, 0.3) + (0.0 if above else PI * 0.5)).scaled(Vector3.ONE * rng.randf_range(0.7, 1.05)), at, 0.0)
				continue
			gap += 1
			var ring := steps[k]
			if ring > 5:
				continue
			var cell := Vector2i(x - margin, y - margin)
			var high := minf(tall + (ring - 1) * 0.9, (0.30 + (gap - 1) * 0.9) / cos(pitch)) * rng.randf_range(0.86, 1.1)
			var bare := 0                                   # 四面有几面临空：拐角矮一截、往里收，轮廓才不方
			var pull := Vector2.ZERO
			for d: Vector2i in Dungeon.DIRECTIONS:
				var n := Vector2i(x, y) + d
				if n.x >= 0 and n.y >= 0 and n.x < span.x and n.y < span.y and open[n.y * span.x + n.x] == 1:
					bare += 1
					pull -= Vector2(d)
			if bare >= 2:
				high *= rng.randf_range(0.5, 0.78)
				pull *= 0.16
			else:
				pull = Vector2.ZERO
			var dim := clampf(maxf(dark[k], (ring - 1) * 0.19), 0.0, 0.95)
			if ring > 2:
				put.call("cap_%d" % rng.randi_range(0, 2), Basis.from_scale(Vector3(rng.randf_range(0.8, 1.0), high, rng.randf_range(0.9, 1.1))),
					Vector3(cell.x + 0.5, 0.0, (cell.y + 0.5) * stretch), dim)
				continue
			var kind: Array = ["hi", 5.2] if high > 3.4 else (["mid", 2.7] if high > 1.5 else ["low", 1.15])
			# 朝向：正面对着最近的地面
			var face := 0.0
			if y < span.y - 1 and open[k + span.x] == 0:
				if x > 0 and open[k - 1] == 1:
					face = -PI * 0.5
				elif x < span.x - 1 and open[k + 1] == 1:
					face = PI * 0.5
			for half: float in [-0.25, 0.25]:
				if half > 0.0 and bays.has(cell):
					continue
				var at := Vector3(cell.x + 0.5 + pull.x + rng.randf_range(-0.14, 0.14), 0.0, (cell.y + 0.5 + half * (0.7 if bare >= 2 else 1.0) + pull.y) * stretch + rng.randf_range(-0.18, 0.12))
				var lift := high * (rng.randf_range(0.92, 1.06))
				put.call("%s_%d" % [kind[0], rng.randi_range(0, 3)],
					Basis(Vector3.UP, face + rng.randf_range(-0.28, 0.28)).scaled(Vector3(rng.randf_range(0.78, 0.92), lift / float(kind[1]), 0.86)), at, dim)
	for part: String in sets:
		var list: Array = sets[part]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = _kit()[part]
		mm.instance_count = list.size()
		for i in list.size():
			mm.set_instance_transform(i, list[i][0])
			mm.set_instance_custom_data(i, Color(list[i][1], 0, 0, 0))
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		_room.add_child(mi)


# ---------------------------------------------------------------- 摆件

func _add_prop(kind: String, at: Vector2, flip: bool, scale_by: float) -> void:
	var spec: Dictionary = look.props[kind]
	if spec.has("model"):
		_add_model(spec, at, flip, scale_by)
		return
	var phase := fposmod(at.x * 0.0137 + at.y * 0.0171, 1.0)
	var names: Array = spec.tex
	var tex_name := str(names[int(phase * 89.0) % names.size()])
	if spec.get("flat", false):
		# 平铺在真实地面上，转个角度：同一张蛛丝不会一眼看出是重复的
		var side := float(spec.get("size", 4.5)) * scale_by
		var web := _quad(tex_name, spec, phase, flip)
		web.transform = Transform3D(Basis(Vector3.UP, phase * TAU) * Basis(Vector3.RIGHT, -PI * 0.5) * Basis.from_scale(Vector3(side, side, 1.0)), Vector3.ZERO)
		web.position = world(at, 0.05 + phase * 0.02) + web.basis * Vector3(0, -0.5, 0)
		return
	var base := world(at)
	if spec.has("hang"):
		base += Vector3(0, float(spec.hang), 0.42)
	var mi := _stand(spec, tex_name, base, phase, flip, 1.0)
	if spec.get("corner", false):
		mi.position.x += mi.scale.x * (-0.5 if flip else 0.5) + (0.2 if flip else -0.2)
	if spec.get("tall", false):
		talls.append({"node": mi, "at": at, "half": mi.scale.x * 0.30 * Dungeon.TILE_SIZE, "height": mi.scale.y * cos(pitch) * 0.95 * Dungeon.TILE_SIZE, "on": false})
	if spec.has("light"):
		_add_light(at, spec.light, phase)


## 竖着的像素面片：不缩放，纹素密度才与主角一致；at 为底边中点
func _stand(spec: Dictionary, tex_name: String, at: Vector3, phase: float, flip: bool, grow: float) -> MeshInstance3D:
	var mi := _quad(tex_name, spec, phase, flip)
	var tex: Texture2D = load(DIR + "flora/%s.png" % tex_name)
	mi.scale = Vector3(tex.get_width() / float(spec.get("frames", 1)), tex.get_height(), TEXEL) / TEXEL * grow
	mi.position = at
	return mi


func _quad(tex_name: String, spec: Dictionary, phase: float, flip: bool) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _unit_quad()
	mi.material_override = _card_material(tex_name, spec)
	mi.set_instance_shader_parameter("phase", phase)
	mi.set_instance_shader_parameter("mirror", 1.0 if flip and (spec.has("web") or spec.has("sway")) else 0.0)   # 其余贴图画死了左上受光，不翻
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if spec.has("web") else GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	_room.add_child(mi)
	return mi


## 底边中点为原点、宽高各 1 的面片
static func _unit_quad() -> QuadMesh:
	if not _shared.has("quad"):
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE
		quad.center_offset = Vector3(0, 0.5, 0)
		_shared["quad"] = quad
	return _shared["quad"]


static func _card_material(tex_name: String, spec: Dictionary) -> ShaderMaterial:
	if _shared.has(tex_name):
		return _shared[tex_name]
	var mat := ShaderMaterial.new()
	var tex: Texture2D = load(DIR + "flora/%s.png" % tex_name)
	mat.set_shader_parameter("tex", tex)
	if spec.has("web"):
		mat.shader = preload("res://cavern/web.gdshader")
		mat.set_shader_parameter("soft", tex)
		mat.set_shader_parameter("flat_web", spec.get("flat", false))
		mat.set_shader_parameter("frames", float(spec.get("frames", 1)))
		mat.set_shader_parameter("tint", Color(1, 1, 1, float(spec.web)))
		mat.set_shader_parameter("seal", float(spec.get("seal", 0.0)))
	else:
		mat.shader = preload("res://cavern/card.gdshader")
		mat.set_shader_parameter("nrm", load(DIR + "flora/%s_n.png" % tex_name))
		for key: String in ["frames", "fps", "sway_px", "gain", "sat", "up_light"]:
			if spec.has(key):
				mat.set_shader_parameter(key, float(spec[key]))
		if spec.has("glow"):
			mat.set_shader_parameter("glow", float(spec.glow[0]))
			mat.set_shader_parameter("glow_color", Color(spec.glow[1]))
	_shared[tex_name] = mat
	return mat


## 硬质物件：从部件库里按位置挑一款，转个角度摆上
func _add_model(spec: Dictionary, at: Vector2, flip: bool, scale_by: float) -> void:
	var phase := fposmod(at.x * 0.0137 + at.y * 0.0171, 1.0)
	var names: Array = spec.model
	var yaw := (fposmod(phase * 7.3, 1.0) * 2.0 - 1.0) * float(spec.get("turn", 0.0)) + (PI if flip and names.size() > 1 else 0.0)
	var grow := float(spec.get("size", 1.0)) * scale_by
	var mi := _place(str(names[int(phase * 97.0) % names.size()]), world(at), yaw, grow)
	if spec.get("tall", false):
		var box := mi.mesh.get_aabb()
		talls.append({"node": mi, "at": at, "half": box.size.x * grow * 0.32 * Dungeon.TILE_SIZE,
			"height": box.end.y * grow * cos(pitch) * Dungeon.TILE_SIZE, "on": false})
	if spec.has("light"):
		_add_light(at, spec.light, phase)
	for f: Array in spec.get("flames", []):
		_add_fire(mi.transform * Vector3(f[0], f[1], f[2]), float(f[3]), fposmod(phase + float(f[0]) * 0.37 + float(f[2]) * 0.71, 1.0))


func _place(part: String, at: Vector3, yaw := 0.0, grow := 1.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _kit()[part]
	mi.transform = Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * grow), at)
	_room.add_child(mi)
	return mi


## 部件库（art/cavern/cavern_kit.py 生成），材质按名字赋，所有部件共用
func _kit() -> Dictionary:
	if _shared.has("kit"):
		return _shared["kit"]
	var kit := {}
	var mats := {}
	var root: Node3D = (load(DIR + "cavern_kit.glb") as PackedScene).instantiate()
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var id := mi.mesh.surface_get_material(i).resource_name
			if not mats.has(id):
				mats[id] = _kit_material(look.kit_materials[id])
			mi.mesh.surface_set_material(i, mats[id])
		kit[String(mi.name)] = mi.mesh
	root.free()
	_shared["kit"] = kit
	return kit


static func _kit_material(spec: Dictionary) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://cavern/kit.gdshader")
	mat.set_shader_parameter("tint", Color(spec.tint))
	mat.set_shader_parameter("gain", float(spec.get("gain", 1.0)))
	mat.set_shader_parameter("uv_scale", float(spec.get("uv", 1.0)))
	mat.set_shader_parameter("moss_amount", float(spec.get("moss", 0.0)))
	mat.set_shader_parameter("glow", float(spec.get("glow", 0.0)))
	mat.set_shader_parameter("rough", float(spec.get("rough", 0.9)))
	mat.set_shader_parameter("metal", float(spec.get("metal", 0.0)))
	mat.set_shader_parameter("triplanar", spec.get("triplanar", false))
	if spec.has("tex"):
		mat.set_shader_parameter("tex", load(spec.tex))
		mat.set_shader_parameter("nrm", load(str(spec.tex).replace(".png", "_n.png")))
	return mat


## 火苗：2D 序列帧面片，at 为火苗底部
func _add_fire(at: Vector3, size: float, phase: float) -> void:
	if not _shared.has("fire"):
		var mat := ShaderMaterial.new()
		mat.shader = FIRE
		mat.set_shader_parameter("sheet", load("res://assets/hub_city/tex/fire_forge.png"))
		_shared["fire"] = mat
	var mi := MeshInstance3D.new()
	mi.mesh = _unit_quad()
	mi.material_override = _shared["fire"]
	mi.scale = Vector3(0.72, 1.0, 1.0) * Vector3(size, size, 1.0)
	mi.position = at + Vector3(0, 0, 0.03)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.set_instance_shader_parameter("phase", phase)
	_room.add_child(mi)


# ---------------------------------------------------------------- 门

## 门两侧立石墩，北门加一道拱；战斗没打完时蛛丝封住门洞
func _build_door(dungeon: Dungeon, direction: Vector2i) -> void:
	var bounds := dungeon.door_bounds(direction)
	var mid := bounds.get_center()
	var across := Vector2(absi(direction.y), absi(direction.x))
	var part := "pier_high" if direction.y < 0 else ("pier_low" if direction.y > 0 else "pier_mid")
	for side: float in [-1.0, 1.0]:
		_place(part, world(mid + across * side * Dungeon.TILE_SIZE * 1.16 - Vector2(direction) * 21.0), 0.0 if side < 0.0 else PI)
	if direction.y < 0:
		_place("arch", world(mid - Vector2(direction) * 21.0))
		# 门洞上方压着岩石，拱门才像是开在崖壁里
		for i in 3:
			var lintel := _place("mid_%d" % i, world(mid + Vector2(direction) * 14.0) + Vector3((i - 1) * 1.05, 2.9, -0.5 - 0.3 * (i % 2)), 0.2 * (i - 1))
			lintel.scale.y *= 1.05
		# 拱门两侧挂旧神殿的长幡：铁架是模型，布是 2D 序列帧
		var sill := Vector2i(((mid - Dungeon.ORIGIN) / Dungeon.TILE_SIZE).floor())
		for side: float in [-1.0, 1.0]:
			if not (dungeon.layout.open(sill + Vector2i(int(side * 3.0), 1)) and dungeon.layout.open(sill + Vector2i(int(side * 2.0), 1))):
				continue                       # 崖壁在这里往外凸，幡会埋进石头
			var at := world(mid - Vector2(direction) * 4.0) + Vector3(side * 2.55, 3.9, 1.25)
			_place("bracket", at + Vector3(0, 0, 0.0))
			var cloth := "banner_a" if side < 0.0 else "banner_b"
			var tex: Texture2D = load(DIR + "flora/%s.png" % cloth)
			_stand(look.props["banner"], cloth, at + Vector3(0, -tex.get_height() / TEXEL, 0.25), 0.2 + side * 0.17, false, 1.0)
	var spec: Dictionary = look.props["seal"]
	var web := _quad("web_seal", spec, 0.3, false)
	if direction.y != 0:
		web.scale = Vector3(2.75, 2.6 if direction.y < 0 else 1.7, 1.0)
		web.position = world(mid - Vector2(direction) * 8.0, 0.02)
	else:
		# 左右的门正对镜头侧面：蛛丝从门槛斜着搭到门洞里，斜看才看得见
		var out := Vector3(direction.x, 0, 0)
		var rise := (out * 1.1 + Vector3.UP * 1.6)
		var along := Vector3(0, 0, 2.3 * stretch)
		web.transform = Transform3D(Basis(along, rise, along.cross(rise).normalized()), world(mid - Vector2(direction) * 16.0, 0.03))
	_seals.append(web)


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
	for pair in _eggs:
		pair[1].visible = not pair[0].broken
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
