extends Node3D
## HD-2D 主城场景（P2：中屏样张，像素贴图 + 移轴景深）。布局、灯光、交互点和镜头参数全部来自 res://data/hub_city.json；
## 可见几何来自 Blender 按同一份数据生成的 hub_blockout.glb（工作区 art/hub-city/blockout.py），碰撞在这里按数据重建。
## 单独运行：Godot --path Godot res://hub_city.tscn（WASD / 方向键移动，Shift 奔跑，J / 空格交互，Q / E 在交互点间快速移动，Esc 收回镜头）。
## P6 起由 Main 在局外实例化：交互点触发 point_activated，Main 打开对应页签面板（叠在左侧），本场景把镜头推近到该点。
## 主角为 2D 像素序列帧（Sprite3D 公告板），规格见 hub_city.json 的 player_sprite。
## 光影（P2.5）见 hub_city.json 的 lighting：桌面 Forward+ 用体积雾光束、SSAO/SSIL、相机景深、像素法线和粒子；
## Web 回退 Compatibility 时这些不生效，改用 post 的移轴模糊。时段可用 -- --preset=night|dusk|day 覆盖。

const Data = preload("res://data_registry.gd")
const BLOCKOUT: PackedScene = preload("res://assets/hub_city/hub_blockout.glb")
const TILT_SHIFT: Shader = preload("res://shaders/hub_tilt_shift.gdshader")
const WATER: Shader = preload("res://shaders/hub_water.gdshader")
const FLORA: Shader = preload("res://shaders/hub_flora.gdshader")
const SHADOW: Shader = preload("res://shaders/hub_shadow.gdshader")
const SPRITE_RIM: Shader = preload("res://shaders/hub_sprite_rim.gdshader")

const PLAYER_RADIUS := 0.35
const PLAYER_HEIGHT := 1.7
const COLLIDE_KINDS := ["solid", "fore", "bed", "bush", "hedge", "prop"]

signal point_activated(id: String, tab: int)

var layout: Dictionary = {}
## 主城界面请求打开功能面板（tab = -1 表示上次看的页签），由 Main 打开
signal panel_requested(tab: int)

var camera: Camera3D
var player: CharacterBody3D
var follow_camera := true
## 测试或自动行走时覆盖键盘输入（x 向右，y 朝镜头）；为零时读键盘
var drive := Vector2.ZERO
## 测试或自动行走时强制奔跑
var drive_run := false
## 交互提示前的按键名；手机上为空（由右下交互键代替）
var prompt_key := "J"
var _cam_limit := 0.0
var sprite: Sprite3D
var facing := "front"
var anim := "idle"
var anim_frame := 0
var _anim_t := 0.0
var _base_tex: Texture2D
var _fidget_tex: Texture2D
var _fidget_name := ""
var _fidget_last := ""
var _idle_wait := 5.0
var _rng := RandomNumberGenerator.new()
var post_rect: ColorRect
var ui_font: Font = null            ## Main 注入的界面字体；单独运行时用默认字体
var input_enabled := true
var _return_guard := 0.0
var focused := ""                   ## 当前推近的交互点 id，空串表示自由行走
var near_point: Dictionary = {}     ## 主角 radius 内最近的交互点
var _cam := Vector3.ZERO            ## 镜头状态：x = 横向位置，y = 注视点 z，z = 距离
var _glide_from := Vector3.ZERO
var _glide_to := Vector3.ZERO
var _glide_t := 1.0
var _prompt: Label
var _prompt_box: PanelContainer
var _dof: CameraAttributesPractical
var _shadow_mat: ShaderMaterial
signal built                         ## 场景搭好了
var staged := false                  ## Main 切场景时置 true：搭建分段进行，每段之间让出一帧，加载圈才转得动
var is_built := false
var _breath := 0


## 分段搭建时，距上次让帧超过 30 毫秒就再让一帧；平时直接返回
func _breathe() -> void:
	if staged and Time.get_ticks_msec() - _breath > 30:
		await get_tree().process_frame
		_breath = Time.get_ticks_msec()


func _finish_build() -> void:
	is_built = true
	built.emit()
var _rim_mat: ShaderMaterial  # 主角轮廓光材质（rim.strength 为 0 时不建，回退 Sprite3D 自带受光材质）
var _base_normal: Texture2D  # 伪法线表（与 _base_tex / _fidget_tex 同布局，可为空）
var _fidget_normal: Texture2D
var textured_materials := 0
var _halo_mats := {}
## 当前时段名与它的参数（lighting.presets 里的一项）
var preset := ""
var lit: Dictionary = {}
## Forward+ 才有体积雾、SSAO、SSIL 和相机景深
var fplus := false
## 安卓默认的 Mobile 渲染器：没有体积雾、SSAO、SSIL（走与 Web 相同的近似），但支持法线贴图
var mobile_r := false
var key_light: DirectionalLight3D
var particle_systems := 0
var normal_maps := 0


func _ready() -> void:
	layout = Data.hub_city().duplicate(true)      # 触屏版会改镜头，不能动共用的数据
	fplus = RenderingServer.get_current_rendering_method() == "forward_plus"
	mobile_r = RenderingServer.get_current_rendering_method() == "mobile"
	preset = str(layout.lighting.preset)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--preset=") and layout.lighting.presets.has(arg.trim_prefix("--preset=")):
			preset = arg.trim_prefix("--preset=")
	lit = layout.lighting.presets[preset]
	_ensure_actions()
	var model := BLOCKOUT.instantiate()
	add_child(model)
	_apply_textures(model)
	_build_environment()
	_build_post()
	_build_lights()
	_build_collision()
	_build_player()
	_build_camera()
	_build_particles()
	_build_beams()
	_build_water()
	_build_scatter()
	_build_fires()
	_build_prompt()
	_apply_render_pc()
	_finish_build()


## PC 抗锯齿（render.pc）：只在 Forward+ 下生效；记下原值，离开主城时恢复
var _render_saved := {}
func _apply_render_pc() -> void:
	if not fplus or DisplayServer.get_name() == "headless":
		return
	var spec: Dictionary = layout.render_pc
	var vp := get_viewport()
	_render_saved = {"msaa": vp.msaa_3d, "taa": vp.use_taa, "scale": vp.scaling_3d_scale}
	vp.msaa_3d = {0: Viewport.MSAA_DISABLED, 2: Viewport.MSAA_2X, 4: Viewport.MSAA_4X, 8: Viewport.MSAA_8X}[int(spec.msaa)]
	vp.use_taa = bool(spec.taa)
	_update_render_scale()
	if not vp.size_changed.is_connected(_update_render_scale):
		vp.size_changed.connect(_update_render_scale)


## 3D 内部宽度 = 视口宽度 × scaling_3d_scale，不足 min_width 时超采样（Forward+ 双线性缩放上限 2 倍）
func _update_render_scale() -> void:
	var vp := get_viewport()
	var w := float(vp.size.x)  # canvas_items 模式（正式游戏里的 PC 主城）下 3D 按窗口像素渲染
	if vp is Window and (vp as Window).content_scale_mode == Window.CONTENT_SCALE_MODE_VIEWPORT:
		w = vp.get_visible_rect().size.x  # viewport 模式（单独运行、测试）下按 960×600 渲染再放大
	var want := float(layout.render_pc.min_width)
	vp.scaling_3d_scale = clampf(want / maxf(w, 1.0), 1.0, 2.0) if want > 0.0 else 1.0


func _exit_tree() -> void:
	var vp := get_viewport()
	if vp != null and vp.size_changed.is_connected(update_camera_aspect):
		vp.size_changed.disconnect(update_camera_aspect)
	if _render_saved.is_empty():
		return
	if vp.size_changed.is_connected(_update_render_scale):
		vp.size_changed.disconnect(_update_render_scale)
	vp.msaa_3d = _render_saved.msaa
	vp.use_taa = _render_saved.taa
	vp.scaling_3d_scale = _render_saved.scale


func _physics_process(dt: float) -> void:
	if _return_guard > 0.0:
		_return_guard = maxf(0.0, _return_guard - dt)
	var free := focused == "" and input_enabled
	var dir := drive
	if dir == Vector2.ZERO and free:
		dir = Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")
	if focused != "":
		dir = Vector2.ZERO
	var spec: Dictionary = layout.player_sprite
	var running := drive_run or (free and Input.is_action_pressed(&"hub_run"))
	var speed: float = spec.run_speed if running else spec.walk_speed
	var v := player.velocity
	v.x = dir.x * speed
	v.z = dir.y * speed
	v.y = 0.0 if player.is_on_floor() else v.y - 20.0 * dt
	player.velocity = v
	player.move_and_slide()
	_update_facing(dir)
	var moving := dir.length_squared() > 0.01
	_play(("run" if running else "walk") if moving else "idle", dt)
	_update_near()
	if _return_guard <= 0.0:
		if free:
			if Input.is_action_just_pressed(&"hub_interact") and not near_point.is_empty():
				activate(str(near_point.id))
			elif Input.is_action_just_pressed(&"hub_prev"):
				travel(-1)
			elif Input.is_action_just_pressed(&"hub_next"):
				travel(1)
		elif focused != "" and point_activated.get_connections().is_empty() and Input.is_action_just_pressed(&"ui_cancel"):
			close_focus()  # 单独运行时没有面板，Esc 直接收回镜头
	_update_camera(dt)
	_update_prompt()


## 把镜头横移到 x（按可见宽度夹在城市边界内），返回夹住后的值；立即生效，打断推近 / 过渡
func set_camera_x(x: float) -> float:
	var cam: Dictionary = layout.camera
	var cx := clampf(x, -_cam_limit, _cam_limit)
	_cam = Vector3(cx, float(cam.target_z), float(cam.distance))
	_glide_t = 1.0
	_apply_camera()
	return cx


## 镜头沿固定俯角架在注视点 (x, target_y, 注视 z) 后方 distance 处；景深对焦距离随 distance 变
func _apply_camera() -> void:
	var cam: Dictionary = layout.camera
	var p := deg_to_rad(float(cam.pitch))
	camera.position = Vector3(_cam.x, float(cam.target_y) + _cam.z * sin(p), _cam.y + _cam.z * cos(p))
	if _dof != null:
		var dof: Dictionary = layout.lighting.dof
		var focus := _cam.z
		if follow_camera:                        # 对焦在主角胸口；走到城边、镜头停住时主角也不会虚
			focus = (player.position + Vector3(0, 0.9, 0) - camera.position).dot(Vector3(0, -sin(p), -cos(p)))
		_dof.dof_blur_far_distance = focus + float(dof.far_offset)
		_dof.dof_blur_near_distance = focus - float(dof.near_offset)


## 自由行走：主角胸口保持在屏幕水平中线、竖直位置 = 移轴清晰带中心（post.focus_center），城市整体平移；
## 到城市边界时镜头停住（x 夹在 ±_cam_limit，注视点 z 夹在 camera.bounds_z），主角才离开中心
func _follow_goal() -> Vector3:
	var cam: Dictionary = layout.camera
	var vrect := get_viewport().get_visible_rect().size
	var sy := float(layout.post.focus_center) * vrect.y
	var g := _screen_goal(player.position + Vector3(0, 0.9, 0), Vector2(vrect.x * 0.5, sy), float(cam.distance))
	var bz: Vector2 = cam.bounds_z
	return Vector3(clampf(g.x, -_cam_limit, _cam_limit), clampf(g.y, bz.x, bz.y), g.z)


## 推近目标：把交互点上的主角胸口放在屏幕 focus_screen 处
func _focus_goal() -> Vector3:
	var ir: Dictionary = layout.interact
	var vrect := get_viewport().get_visible_rect().size
	var target_screen: Vector2 = ir.focus_screen + Vector2((vrect.x - 960.0) * 0.5, 0.0)
	return _screen_goal(player.position + Vector3(0, 0.9, 0), target_screen, float(ir.focus_distance))


## 求镜头状态（x, 注视 z, 距离 d），使世界点 at 精确落在屏幕 screen 处。俯角、视场不变，
## 镜头高度由 d 定（target_y + d·sin 俯角）：取过该像素的视线 r，沿 r 从 at 反推回镜头所在高度即得镜头位置
func _screen_goal(at: Vector3, screen: Vector2, d: float) -> Vector3:
	var cam: Dictionary = layout.camera
	var vrect := get_viewport().get_visible_rect().size
	var p := deg_to_rad(float(cam.pitch))
	var f := (vrect.y * 0.5) / tan(deg_to_rad(float(cam.fov)) * 0.5)
	var xc := (screen.x - vrect.x * 0.5) / f
	var yc := -(screen.y - vrect.y * 0.5) / f
	var r := Vector3(0, -sin(p), -cos(p)) + Vector3(xc, 0, 0) + Vector3(0, cos(p), -sin(p)) * yc
	var cy := float(cam.target_y) + d * sin(p)
	var t := (at.y - cy) / r.y
	var c := at - r * t
	return Vector3(c.x, c.z - d * cos(p), d)


## 竖直射线取 (x, z) 处地面高度（高台、台阶上为 1.2 米），用于把主角直接放到交互点上
func _ground_y(x: float, z: float) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, 8.0, z), Vector3(x, -2.0, z))
	q.exclude = [player.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return float(hit.position.y) if not hit.is_empty() else 0.0


func _glide(to: Vector3) -> void:
	_glide_from = _cam
	_glide_to = to
	_glide_t = 0.0


func _update_camera(dt: float) -> void:
	if _glide_t < 1.0:
		_glide_t = minf(1.0, _glide_t + dt / float(layout.interact.glide))
		var goal := _focus_goal() if focused != "" else _follow_goal()  # 都按主角当前实际位置算（放上去后可能被碰撞推开一点）
		_cam = _glide_from.lerp(goal, smoothstep(0.0, 1.0, _glide_t))
	elif focused != "":
		_cam = _focus_goal()
	elif follow_camera:
		_cam = _follow_goal()
	else:
		return
	_apply_camera()


func _point(id: String) -> Dictionary:
	for pt: Dictionary in layout.points:
		if pt.id == id:
			return pt
	return {}


func _update_near() -> void:
	near_point = {}
	if focused != "":
		return
	var best := float(layout.interact.radius)
	var here := Vector2(player.position.x, player.position.z)
	for pt: Dictionary in layout.points:
		var d := here.distance_to(pt.pos)
		if d <= best:
			best = d
			near_point = pt


## 触发交互点：有监听者（Main）时交给它决定（打开页签或进入回廊），单独运行时直接推近
func activate(id: String) -> void:
	var pt := _point(id)
	if pt.is_empty():
		return
	if point_activated.get_connections().is_empty():
		focus_point(id)
	else:
		point_activated.emit(id, int(pt.tab))


## 推近到交互点：主角站到点上背对镜头（面向建筑），镜头过渡到推近机位
func focus_point(id: String) -> void:
	var pt := _point(id)
	if pt.is_empty():
		return
	focused = id
	var pos: Vector2 = pt.pos
	place_player(pos.x, pos.y, _ground_y(pos.x, pos.y) + 0.05)
	_set_facing("back")
	_glide(_focus_goal())


func focus_tab(tab: int) -> void:
	for pt: Dictionary in layout.points:
		if int(pt.tab) == tab:
			focus_point(str(pt.id))
			return


## 主城自己的全屏界面（小镇地图）是否开着；开着时 Main 不处理行走和返回标题
func overlay_open() -> bool:
	return false


func close_overlay() -> void:
	pass


func close_focus() -> void:
	if focused == "":
		return
	focused = ""
	_set_facing("front")
	_glide(_follow_goal())


## Q / E：按 interact.order 移到上一个 / 下一个交互点（以离主角最近的点为当前点），镜头平滑跟过去
func travel(step: int) -> String:
	var order: Array = layout.interact.order
	var here := Vector2(player.position.x, player.position.z)
	var cur := 0
	var best := INF
	for i in order.size():
		var d := here.distance_to(_point(str(order[i])).pos)
		if d < best:
			best = d
			cur = i
	# 不在任何点上时，按方向取最近的那个，而不是跳过它
	var at_point := best <= float(layout.interact.radius)
	var nxt := posmod(cur + step, order.size()) if at_point else cur
	var pt := _point(str(order[nxt]))
	var pos: Vector2 = pt.pos
	place_player(pos.x, pos.y, _ground_y(pos.x, pos.y) + 0.05)
	_set_facing("front")
	_glide(_follow_goal())
	return str(pt.id)


func camera_x_limit() -> float:
	return _cam_limit


func place_player(x: float, z: float, y := 0.05) -> void:
	player.position = Vector3(x, y, z)
	player.velocity = Vector3.ZERO


## 从副本结算返回主城时，直接放回出发前的位置、朝向和镜头，不做平滑过渡
func restore_pose(pos: Vector3, dir_name: String) -> void:
	focused = ""
	place_player(pos.x, pos.z, pos.y)
	var cols: Dictionary = layout.player_sprite.get("columns", {})
	_set_facing(dir_name if cols.has(dir_name) else "front")
	_update_near()
	_cam = _follow_goal()
	_glide_t = 1.0
	_apply_camera()
	_update_prompt()


## 短暂屏蔽返回主城当帧残留的确认/交互按键，避免站在回廊之门时立刻再次开局
func set_return_guard(seconds := 0.25) -> void:
	_return_guard = maxf(_return_guard, seconds)


func _ensure_actions() -> void:
	# Main.gd 在运行时注册按键；单独打开本场景时补上移动键
	var keys := {&"move_left": [KEY_A, KEY_LEFT], &"move_right": [KEY_D, KEY_RIGHT], &"move_up": [KEY_W, KEY_UP], &"move_down": [KEY_S, KEY_DOWN], &"hub_run": [KEY_SHIFT],
		&"hub_interact": [KEY_J, KEY_SPACE, KEY_ENTER], &"hub_prev": [KEY_Q], &"hub_next": [KEY_E]}
	for action: StringName in keys:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		for key: Key in keys[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = key
			InputMap.action_add_event(action, ev)


func _build_environment() -> void:
	var L: Dictionary = layout.lighting
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(lit.background)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(lit.ambient[0])
	env.ambient_light_energy = float(lit.ambient[1])
	env.tonemap_mode = {"linear": Environment.TONE_MAPPER_LINEAR, "filmic": Environment.TONE_MAPPER_FILMIC,
		"aces": Environment.TONE_MAPPER_ACES, "agx": Environment.TONE_MAPPER_AGX}[str(lit.tonemap)]
	env.tonemap_exposure = float(lit.exposure)
	env.glow_enabled = true
	env.glow_intensity = float(lit.glow[0])
	env.glow_bloom = float(lit.glow[1])
	env.glow_hdr_threshold = float(lit.glow[2])
	var glow_modes := {"softlight": Environment.GLOW_BLEND_MODE_SOFTLIGHT, "screen": Environment.GLOW_BLEND_MODE_SCREEN, "additive": Environment.GLOW_BLEND_MODE_ADDITIVE}
	env.glow_blend_mode = glow_modes.get(String(lit.get("glow_blend", "softlight")), Environment.GLOW_BLEND_MODE_SOFTLIGHT)
	env.adjustment_enabled = true
	env.adjustment_brightness = float(lit.grade[0])
	env.adjustment_contrast = float(lit.grade[1])
	env.adjustment_saturation = float(lit.grade[2])
	if fplus:
		# 接触阴影：物体与地面、墙角相接处压暗，体块不再像飘在地上
		env.ssao_enabled = true
		env.ssao_radius = float(L.ssao.radius)
		env.ssao_intensity = float(L.ssao.intensity)
		env.ssao_power = float(L.ssao.power)
		# 屏幕空间间接光：暖灯、炉火的颜色反弹到附近墙面
		env.ssil_enabled = true
		env.ssil_radius = float(L.ssil.radius)
		env.ssil_intensity = float(L.ssil.intensity)
		# 体积雾：主光穿过建筑和树的缝隙形成光束；镜头在 38 米外，雾的深度要覆盖到门后崖壁
		# 全局雾浓度为 0，只在城市范围的雾体积里有雾：镜头到场景之间 30 多米的空气不能有雾，否则整屏发灰
		var fog: Dictionary = lit.fog
		env.volumetric_fog_enabled = true
		env.volumetric_fog_density = 0.0
		env.volumetric_fog_anisotropy = float(fog.anisotropy)
		env.volumetric_fog_length = float(layout.camera.distance) + 40.0
		env.volumetric_fog_detail_spread = 1.0
		env.volumetric_fog_sky_affect = 0.0
	else:
		# 回退（Web 的 Compatibility）没有体积雾：用普通高度雾近似贴地薄雾，背景换成接近体积雾染色后的暖色，
		# 光束面片加亮补光柱（lit.compat）
		var cp: Dictionary = lit.get("compat", {})
		if not cp.is_empty():
			env.background_color = Color(cp.background)
			env.fog_enabled = true
			env.fog_light_color = Color(cp.fog_color)
			env.fog_light_energy = float(cp.fog_energy)
			env.fog_sun_scatter = float(cp.get("sun_scatter", 0.0))
			env.fog_density = float(cp.fog_density)
			env.fog_height = float(cp.fog_height)
			env.fog_height_density = float(cp.fog_height_density)
			env.fog_sky_affect = 0.0
			if cp.has("grade"):  # 回退下没有 SSAO 压暗、雾也更均匀，画面偏白，单独调色
				env.adjustment_brightness = float(cp.grade[0])
				env.adjustment_contrast = float(cp.grade[1])
				env.adjustment_saturation = float(cp.grade[2])
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	if fplus:
		_build_fog_volume()
	# 主光：pitch 为俯角，yaw 为 0 时光往画面里打、正值向右偏
	var key: Dictionary = lit.key
	key_light = DirectionalLight3D.new()
	key_light.name = "KeyLight"
	key_light.light_color = Color(key.color)
	key_light.light_energy = float(key.energy)
	key_light.rotation_degrees = Vector3(-float(key.pitch), -float(key.yaw), 0.0)
	key_light.light_angular_distance = float(key.angular)
	key_light.light_volumetric_fog_energy = float(key.volumetric)
	key_light.shadow_enabled = true
	key_light.shadow_blur = float(key.get("shadow_blur", 1.0))
	if fplus:
		# 软阴影：面积光源（angular）+ 最高档 PCSS 过滤，半影随距离变宽，像真实太阳
		RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_ULTRA)
		RenderingServer.positional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_HIGH)
	key_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	key_light.directional_shadow_max_distance = float(layout.camera.distance) + 35.0
	add_child(key_light)


## 城市范围的雾体积：越高越淡（height_falloff），贴地一层薄雾，主光从建筑缝隙穿过时在雾里留下光束
func _build_fog_volume() -> void:
	var fog: Dictionary = lit.fog
	var box: Array = layout.lighting.fog_box
	var lo := Vector3(box[0], box[1], box[2])
	var hi := Vector3(box[3], box[4], box[5])
	var fm := FogMaterial.new()
	fm.density = float(fog.density)
	fm.albedo = Color(fog.albedo)
	fm.emission = Color(fog.emission) * float(fog.emission_energy)
	fm.height_falloff = float(fog.get("height_falloff", 0.15))
	fm.edge_fade = 0.3
	var fv := FogVolume.new()
	fv.name = "CityFog"
	fv.shape = RenderingServer.FOG_VOLUME_SHAPE_BOX
	fv.size = hi - lo
	fv.position = (lo + hi) * 0.5
	fv.material = fm
	add_child(fv)


## glb 不带图片：按材质名 mat_<贴图名> 换成像素贴图材质（最近邻 + mipmap，地面斜看时不闪）
func _apply_textures(root: Node) -> void:
	var cache := {}
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children())
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(i)
			var key := src.resource_name.trim_prefix("mat_") if src else ""
			if key.is_empty():
				continue
			if not cache.has(key):
				cache[key] = _pixel_material(key)
			mi.set_surface_override_material(i, cache[key])
	textured_materials = cache.size()


func _pixel_material(key: String) -> StandardMaterial3D:
	var base := key.trim_suffix("_emit")
	var tex: Texture2D = load(Data.hub_texture_path(key))
	var m := StandardMaterial3D.new()
	m.resource_name = key
	m.albedo_texture = tex
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	if fplus and bool(layout.render_pc.aniso):
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC  # PC：远处斜看的贴图不出摩尔纹
	var surf: Array = layout.lighting.surface.get(base, layout.lighting.surface.get("_default", [0.0, 1.0]))
	m.roughness = float(surf[1])
	m.metallic_specular = 0.3
	if (fplus or mobile_r) and float(surf[0]) > 0.0 and not key.ends_with("_emit"):
		m.normal_enabled = true
		m.normal_texture = _normal_from_albedo(tex)
		m.normal_scale = float(surf[0])
		normal_maps += 1
	if key.ends_with("_emit"):
		# emit_off 里的件（如白天的窗、灯笼）熄灭：改为受光材质（被阳光照亮、被屋檐和树影遮住），
		# 贴图按 emit_off_tint 压暗成没点灯的玻璃 / 灯罩。炉火等其余自发光件照旧不受光
		var off := (lit.get("emit_off", []) as Array).has(base)
		if not off:
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		if off:
			m.albedo_color = Color(str(lit.get("emit_off_tint", "#808080")))
		m.emission_enabled = not off
		m.emission_texture = tex
		m.emission = Color.WHITE
		m.emission_energy_multiplier = 0.0 if off else float(layout.emit_energy.get(base, 1.5)) * float(lit.emit_scale)
		if layout.emit_follow.has(base):
			_emit_follow.append({"mat": m, "base": m.emission_energy_multiplier, "light": layout.emit_follow[base]})
	if base in layout.alpha_cut:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.alpha_scissor_threshold = 0.5
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


## 像素法线：把贴图亮度当高度，按纹素做差分（四周回绕，贴图平铺时接缝连续）。
## 暗的砖缝、石缝凹下去，亮的石面凸起，路灯和主光会在每块石头上打出明暗面。
func _normal_from_albedo(tex: Texture2D) -> Texture2D:
	var img := tex.get_image()
	if img.is_compressed():
		img.decompress()
	img.clear_mipmaps()
	img.convert(Image.FORMAT_RGBA8)
	var w := img.get_width()
	var h := img.get_height()
	var lum := PackedFloat32Array()
	lum.resize(w * h)
	for y in h:
		for x in w:
			lum[y * w + x] = img.get_pixel(x, y).get_luminance()
	var out := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			var dx := lum[y * w + (x + 1) % w] - lum[y * w + (x - 1 + w) % w]
			var dy := lum[((y + 1) % h) * w + x] - lum[((y - 1 + h) % h) * w + x]
			var n := Vector3(-dx * 3.0, dy * 3.0, 1.0).normalized()
			out.set_pixel(x, y, Color(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, n.z * 0.5 + 0.5))
	out.generate_mipmaps()
	return ImageTexture.create_from_image(out)


## 移轴景深 + 暗角：最上层的全屏 ColorRect 读屏幕纹理。Forward+ 用相机景深代替移轴模糊，这里只留暗角
func _build_post() -> void:
	var layer := CanvasLayer.new()
	layer.layer = -1  # 在默认画布层之下：屏幕纹理只含 3D 画面，叠在上面的界面面板不会被移轴模糊
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = TILT_SHIFT
	for key: String in layout.post:
		mat.set_shader_parameter(key, layout.post[key])
	if fplus:
		mat.set_shader_parameter("max_radius_px", 0.0)
	rect.material = mat
	layer.add_child(rect)
	add_child(layer)
	post_rect = rect


func _build_lights() -> void:
	for l: Dictionary in layout.lights:
		var is_lamp := str(l.id).begins_with("lamp_")
		var scale := float(lit.lamp_scale) if is_lamp else float(lit.emit_scale)
		if scale <= 0.0:
			continue  # 白天路灯不亮
		var dark := false
		for b in lit.get("emit_off", []):
			dark = dark or str(l.id).contains(str(b))
		if dark:
			continue  # 光源 id 含熄灭件的名字（library_window_a → window，board_lantern → lantern）：窗、灯笼熄灭时它们的补光也关掉
		var o := OmniLight3D.new()
		o.name = "Light_" + str(l.id)
		o.position = l.pos
		o.light_color = l.color
		o.light_energy = float(l.energy) * scale
		o.omni_range = float(l.range) * (float(lit.get("lamp_range_scale", 1.0)) if is_lamp else 1.0)  # 夜里放大路灯光圈
		o.omni_attenuation = 1.6  # 衰减偏陡：路灯下成光池，灯与灯之间留暗部
		o.light_volumetric_fog_energy = float(lit.lamp_fog)
		# 路灯投影：主角和柱子在灯下投出放射状的影子（Forward+ 才开）
		o.shadow_enabled = fplus and is_lamp and bool(lit.get("lamp_shadows", false))
		o.shadow_blur = 1.5
		add_child(o)
		var fk: Vector2 = l.get("flicker", Vector2.ZERO)
		if fk.x > 0.0:
			_flicker.append({"node": o, "id": str(l.id), "base": o.light_energy, "amp": fk.x, "speed": fk.y, "seed": _flicker.size() * 37.0})
		if is_lamp:
			_add_halo(l.pos, l.color)


## 灯笼光晕：朝向镜头的加色面片，补辉光阈值以下的柔光（参考图路灯那圈暖晕）
func _add_halo(pos: Vector3, color: Color) -> void:
	var key := color.to_html()
	if not _halo_mats.has(key):
		var grad := Gradient.new()
		grad.set_color(0, Color(1, 1, 1, 0.55))
		grad.set_color(1, Color(1, 1, 1, 0.0))
		grad.add_point(0.35, Color(1, 1, 1, 0.18))
		var tex := GradientTexture2D.new()
		tex.gradient = grad
		tex.fill = GradientTexture2D.FILL_RADIAL
		tex.fill_from = Vector2(0.5, 0.5)
		tex.fill_to = Vector2(0.5, 0.0)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		m.albedo_texture = tex
		m.albedo_color = color
		_halo_mats[key] = m
	var q := QuadMesh.new()
	q.size = Vector2(1.6, 1.6)
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = _halo_mats[key]
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = pos + Vector3(0, -0.15, 0)
	add_child(mi)


func _build_collision() -> void:
	var body := StaticBody3D.new()
	body.name = "Collision"
	add_child(body)
	for b: Dictionary in layout.boxes:
		var kind: String = b.kind
		var size: Vector3 = b.size
		var pos: Vector2 = b.pos
		var y0: float = b.y0
		if kind in COLLIDE_KINDS:
			_add_box(body, Vector3(pos.x, y0 + size.y * 0.5, pos.y), size)
		elif kind == "tree":
			var t := 0.6 if b.model == "broadleaf" else size.x * 0.5  # 阔叶树只挡树干，树冠下可以走
			_add_box(body, Vector3(pos.x, 1.0, pos.y), Vector3(t, 2.0, t))
		elif kind == "lamp":
			_add_box(body, Vector3(pos.x, y0 + size.y * 0.5, pos.y), size)
		elif kind == "stairs":
			_add_ramp(body, pos, size, y0)
		elif kind == "canal":
			_add_box(body, Vector3(pos.x, 0.5, pos.y), Vector3(size.x, 1.0, size.z))  # 池塘不能走进去
	# 地面与四周空气墙
	_add_box(body, Vector3(0, -0.5, -3), Vector3(60, 1, 30))
	var wb: Rect2 = layout.walk_bounds
	var c := wb.get_center()
	_add_box(body, Vector3(wb.position.x - 0.5, 2, c.y), Vector3(1, 4, wb.size.y + 2))
	_add_box(body, Vector3(wb.end.x + 0.5, 2, c.y), Vector3(1, 4, wb.size.y + 2))
	_add_box(body, Vector3(c.x, 2, wb.position.y - 0.5), Vector3(wb.size.x + 2, 4, 1))
	_add_box(body, Vector3(c.x, 2, wb.end.y + 0.5), Vector3(wb.size.x + 2, 4, 1))


func _add_box(body: StaticBody3D, center: Vector3, size: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position = center
	body.add_child(cs)


## 台阶碰撞用斜坡：前沿贴地，后沿与高台齐平（沿 -z 升高），角色不需要跨台阶逻辑
func _add_ramp(body: StaticBody3D, pos: Vector2, size: Vector3, y0: float) -> void:
	var hx := size.x * 0.5
	var zf := pos.y + size.z * 0.5
	var zb := pos.y - size.z * 0.5
	var top := y0 + size.y
	var pts := PackedVector3Array()
	for sx in [-hx, hx]:
		pts.append(Vector3(pos.x + sx, y0, zf))
		pts.append(Vector3(pos.x + sx, y0, zb))
		pts.append(Vector3(pos.x + sx, top, zb))
	var shape := ConvexPolygonShape3D.new()
	shape.points = pts
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)


func _build_player() -> void:
	player = CharacterBody3D.new()
	player.name = "Player"
	player.floor_snap_length = 0.4
	var shape := CapsuleShape3D.new()
	shape.radius = PLAYER_RADIUS
	shape.height = PLAYER_HEIGHT
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position.y = PLAYER_HEIGHT * 0.5
	player.add_child(cs)
	_build_player_sprite()
	add_child(player)
	var spawn: Vector2 = layout.spawn
	place_player(spawn.x, spawn.y)


## 2D 像素主角：Sprite3D 全向公告板（始终正对镜头平面，纹素在屏幕上不被压扁），脚底为原点。
## 受场景点光照亮（shaded），alpha 裁切写深度，可被柱子、栏杆正确遮挡；不投实时阴影，改用脚下圆形暗斑。
## 开启 player_sprite.rim 时换用 hub_sprite_rim 材质（公告板 + 剪影轮廓光），侧光、背光时朝灯一侧的边会亮起。
func _build_player_sprite() -> void:
	var spec: Dictionary = layout.player_sprite
	var frame: Vector2i = spec.frame
	sprite = Sprite3D.new()
	sprite.name = "Sprite"
	sprite.texture = load(spec.texture)
	_base_tex = sprite.texture
	if spec.has("fidgets"):
		_fidget_tex = load(spec.fidgets.texture)
		_rng.randomize()
		_reset_idle_wait()
	sprite.pixel_size = spec.pixel_size
	sprite.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y  # 只绕 Y 轴朝向镜头、身体保持竖直，防止紧贴物件时头/脸后仰穿入身后墙柱或灯杆
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	sprite.shaded = true
	sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sprite.centered = false
	sprite.offset = Vector2(-frame.x * 0.5, 0.0)  # 水平居中、最底行贴地
	sprite.region_enabled = true
	var rim_strength := float(lit.get("rim_strength", spec.rim_strength))  # 时段可覆盖
	if rim_strength > 0.0:
		_rim_mat = ShaderMaterial.new()
		_rim_mat.shader = SPRITE_RIM
		_rim_mat.set_shader_parameter("sheet", sprite.texture)
		_rim_mat.set_shader_parameter("rim_width", int(spec.rim_width))
		_rim_mat.set_shader_parameter("rim_strength", rim_strength)
		_rim_mat.set_shader_parameter("rim_side", float(spec.rim_side))
		_rim_mat.set_shader_parameter("rim_tint", float(spec.rim_tint))
		if not str(spec.normal_texture).is_empty():
			_base_normal = load(spec.normal_texture)
		if spec.has("fidgets") and not str(spec.fidgets.normal_texture).is_empty():
			_fidget_normal = load(spec.fidgets.normal_texture)
		_sync_sheet(_base_tex, _base_normal)
		sprite.material_override = _rim_mat
	player.add_child(sprite)
	_set_facing("front")
	var blob := MeshInstance3D.new()
	blob.name = "BlobShadow"
	var quad := QuadMesh.new()
	quad.size = Vector2(0.9, 0.9)
	blob.mesh = quad
	blob.rotation_degrees.x = -90.0
	blob.position.y = 0.02
	var grad := Gradient.new()
	grad.set_color(0, Color(0, 0, 0, 0.55))
	grad.set_color(1, Color(0, 0, 0, 0.0))
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = gt
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	blob.material_override = mat
	player.add_child(blob)
	_build_player_shadow()


## 投影：当前帧剪影沿主光方向投到场景表面上（见 hub_shadow.gdshader）。剪影按「人物正对太阳」处理（HD-2D 常用做法）：
## 宽度轴垂直于光线水平方向，身高轴沿光线水平方向，长度 = 身高 × 光线水平分量 / 竖直分量（上限 max_len 倍）。
## 若按正对镜头的面片严格投影，侧光下影子会压成一条线。夜里主光是月光，影子淡一些
func _build_player_shadow() -> void:
	var spec: Dictionary = layout.player_sprite
	if float(spec.shadow_alpha) <= 0.0 or key_light == null:
		return
	var mi := MeshInstance3D.new()
	mi.name = "SpriteShadow"
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shadow_mat = ShaderMaterial.new()
	_shadow_mat.shader = SHADOW
	_shadow_mat.set_shader_parameter("sheet", sprite.texture)
	_shadow_mat.set_shader_parameter("alpha", _player_shadow_alpha(float(lit.key.energy)))
	mi.material_override = _shadow_mat
	mi.mesh = _player_shadow_mesh()
	player.add_child(mi)
	_apply_frame()  # _set_facing("front") 在 _shadow_mat 创建前调用过，需补一次同步当前帧 region


func _player_shadow_alpha(energy: float) -> float:
	return float(layout.player_sprite.shadow_alpha) * clampf(energy / 2.0, 0.5, 1.0)


## 主光转向后重新摆主角投影；主光接近熄灭时影子淡掉
func aim_player_shadow(energy: float) -> void:
	if _shadow_mat == null:
		return
	(player.get_node("SpriteShadow") as MeshInstance3D).mesh = _player_shadow_mesh()
	_shadow_mat.set_shader_parameter("alpha", _player_shadow_alpha(energy) * smoothstep(0.0, 0.5, energy))


func _player_shadow_mesh() -> ArrayMesh:
	var spec: Dictionary = layout.player_sprite
	var frame: Vector2i = spec.frame
	var w := frame.x * float(spec.pixel_size)
	var h := frame.y * float(spec.pixel_size)
	var light_dir := -Basis.from_euler(key_light.rotation).z  # 光线前进方向，y < 0
	var flat := Vector2(light_dir.x, light_dir.z)
	var along := flat.normalized() if flat.length() > 0.01 else Vector2(0, 1)
	var length := minf(flat.length() / maxf(-light_dir.y, 0.05), float(spec.shadow_max_len)) * h
	var stretch := maxf(length / h, 0.05)
	_shadow_mat.set_shader_parameter("along", along)
	_shadow_mat.set_shader_parameter("size", Vector2(w, h))
	_shadow_mat.set_shader_parameter("stretch", stretch)
	var box := BoxMesh.new()                      # 只用来圈出要处理的像素，高度留出往下的台阶和桥坡
	box.size = Vector3(w + 0.1, h + 0.9, length + 0.2)
	var xf := Transform3D(Basis(Vector3.UP, atan2(along.x, along.y)), Vector3(along.x * length * 0.5, (h - 0.9) * 0.5, along.y * length * 0.5))
	var st := SurfaceTool.new()
	st.append_from(box, 0, xf)
	return st.commit()


func _set_facing(dir_name: String) -> void:
	if dir_name != facing and _fidget_name != "":
		_cancel_fidget()
	facing = dir_name
	_apply_frame()


func _reset_idle_wait() -> void:
	var spec: Dictionary = layout.player_sprite
	if not spec.has("fidgets"):
		_idle_wait = INF
		return
	var r: Vector2 = spec.fidgets.delay_range
	_idle_wait = _rng.randf_range(r.x, r.y)


func _cancel_fidget() -> void:
	_fidget_name = ""
	anim_frame = 0
	_anim_t = 0.0
	if sprite != null and _base_tex != null:
		sprite.texture = _base_tex
		_sync_sheet(_base_tex, _base_normal)
	_reset_idle_wait()


func _start_random_fidget() -> void:
	var spec: Dictionary = layout.player_sprite
	if _fidget_tex == null or not spec.has("fidgets"):
		return
	var f_dirs := int(spec.fidgets.get("dir_count", 4))
	if int(spec.columns.get(facing, 0)) >= f_dirs:
		_reset_idle_wait()
		return
	var names: Array = spec.fidgets.anims.keys()
	if names.is_empty():
		return
	var pool: Array = []
	for n in names:
		if str(n) != _fidget_last or names.size() == 1:
			pool.append(str(n))
	_fidget_name = pool[_rng.randi_range(0, pool.size() - 1)]
	_fidget_last = _fidget_name
	anim = "idle"
	anim_frame = 0
	_anim_t = 0.0
	sprite.texture = _fidget_tex
	_sync_sheet(_fidget_tex, _fidget_normal)
	_apply_frame()


## 换表（常规 ↔ 长待机）时同步投影和轮廓光材质的采样贴图；没有对应法线表时该表退回平面受光
func _sync_sheet(tex: Texture2D, normal: Texture2D) -> void:
	if _shadow_mat != null:
		_shadow_mat.set_shader_parameter("sheet", tex)
	if _rim_mat != null:
		_rim_mat.set_shader_parameter("sheet", tex)
		_rim_mat.set_shader_parameter("normal_sheet", normal)
		_rim_mat.set_shader_parameter("normal_amount", float(layout.player_sprite.normal_amount) if normal != null else 0.0)


## 切换/推进动画：换动作时从第 0 帧开始；待机超过 delay_range 秒后随机播放一套长待机小动作（移动立即打断）
func _play(name: String, dt: float) -> void:
	var spec: Dictionary = layout.player_sprite
	if name != "idle":
		if _fidget_name != "":
			_cancel_fidget()
		_reset_idle_wait()
	elif _fidget_name != "":
		var fa: Dictionary = spec.fidgets.anims[_fidget_name]
		_anim_t += dt * float(fa.fps)
		if _anim_t >= 1.0:
			anim_frame += int(_anim_t)
			_anim_t = fmod(_anim_t, 1.0)
			if anim_frame >= int(fa.frames):
				_cancel_fidget()
		_apply_frame()
		return
	elif _fidget_tex != null:
		_idle_wait -= dt
		if _idle_wait <= 0.0:
			_start_random_fidget()
			return
	var anims: Dictionary = spec.anims
	if name != anim:
		var keep_phase := (anim == "walk" and name == "run") or (anim == "run" and name == "walk")
		if keep_phase:
			var old_frames := maxf(1.0, float(anims[anim].frames))
			var phase := (float(anim_frame) + _anim_t) / old_frames
			var new_frames := maxf(1.0, float(anims[name].frames))
			var pos := phase * new_frames
			anim_frame = int(pos) % int(anims[name].frames)
			_anim_t = fmod(pos, 1.0)
		else:
			anim_frame = 0
			_anim_t = 0.0
		anim = name
	else:
		_anim_t += dt * float(anims[name].fps)
		if _anim_t >= 1.0:
			anim_frame = (anim_frame + int(_anim_t)) % int(anims[name].frames)
			_anim_t = fmod(_anim_t, 1.0)
	_apply_frame()


## 精灵表：常规表行 = 动作、列 = 朝向×stride+帧；长待机表行 = 动作row_base+朝向序号、列 = 帧
func _apply_frame() -> void:
	var spec: Dictionary = layout.player_sprite
	var col := 0
	var row := 0
	var frame: Vector2i = spec.frame
	if _fidget_name != "":
		var fg: Dictionary = spec.fidgets
		frame = fg.frame
		var fa: Dictionary = fg.anims[_fidget_name]
		row = int(fa.row_base) + int(spec.columns.get(facing, 0))
		col = mini(anim_frame, int(fa.frames) - 1)
	else:
		var a: Dictionary = spec.anims[anim]
		col = int(spec.columns[facing]) * int(spec.stride) + anim_frame % int(a.frames)
		row = int(a.row)
	sprite.region_rect = Rect2(col * frame.x, row * frame.y, frame.x, frame.y)
	var ts := Vector2(sprite.texture.get_size())
	var region := Vector4(col * frame.x / ts.x, row * frame.y / ts.y, frame.x / ts.x, frame.y / ts.y)
	if _shadow_mat != null:
		_shadow_mat.set_shader_parameter("region", region)
	if _rim_mat != null:
		_rim_mat.set_shader_parameter("region", region)


## 方向映射：配置含斜向键时使用 8 方向（45° 一档），否则回退 4 方向
func _update_facing(dir: Vector2) -> void:
	if dir.length_squared() < 0.01:
		return
	var cols: Dictionary = layout.player_sprite.columns
	var want := ""
	if cols.has("front_left") and cols.has("front_right") and cols.has("back_left") and cols.has("back_right"):
		const DIRS_8 := ["right", "front_right", "front", "front_left", "left", "back_left", "back", "back_right"]
		var idx := posmod(roundi(dir.angle() / (PI * 0.25)), 8)
		want = DIRS_8[idx]
	else:
		want = ("right" if dir.x > 0.0 else "left") if absf(dir.x) > absf(dir.y) else ("front" if dir.y > 0.0 else "back")
	if want != facing:
		_set_facing(want)


## 手机上屏幕小，用更窄的视场把主角放大（电脑带触摸屏不算；--touch 供自检）
static func is_phone() -> bool:
	return OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios") \
		or "--touch" in OS.get_cmdline_args() or "--touch" in OS.get_cmdline_user_args()


func _build_camera() -> void:
	var cam: Dictionary = layout.camera
	if is_phone():
		var tc: Dictionary = cam.touch
		cam.fov = tc.fov
		layout.interact.focus_distance = tc.focus_distance
		cam.bounds_z = Vector2(cam.bounds_z[0] + tc.bounds_z_add[0], cam.bounds_z[1] + tc.bounds_z_add[1])
	camera = Camera3D.new()
	camera.fov = cam.fov  # Camera3D 默认 KEEP_HEIGHT，fov 即竖直视场角，与设计稿一致
	camera.near = 0.5
	camera.far = 200.0
	camera.rotation_degrees.x = -float(cam.pitch)
	if fplus:
		# 按深度的景深：以镜头对焦距离为准，远处的门、崖壁和近处石栏变糊，高光散成六边形光斑
		var dof: Dictionary = layout.lighting.dof
		var focus := float(cam.distance)
		var attr := CameraAttributesPractical.new()
		attr.dof_blur_far_enabled = true
		attr.dof_blur_far_distance = focus + float(dof.far_offset)
		attr.dof_blur_far_transition = float(dof.far_transition)
		attr.dof_blur_near_enabled = true
		attr.dof_blur_near_distance = focus - float(dof.near_offset)
		attr.dof_blur_near_transition = float(dof.near_transition)
		attr.dof_blur_amount = float(dof.amount)
		camera.attributes = attr
		_dof = attr
	add_child(camera)
	camera.make_current()
	update_camera_aspect()
	var vp := get_viewport()
	if not vp.size_changed.is_connected(update_camera_aspect):
		vp.size_changed.connect(update_camera_aspect)
	set_camera_x(player.position.x)


func update_camera_aspect() -> void:
	var cam: Dictionary = layout.camera
	var vrect := get_viewport().get_visible_rect().size
	var aspect := vrect.x / maxf(vrect.y, 1.0)
	var half_w := float(cam.distance) * tan(deg_to_rad(float(cam.fov)) * 0.5) * aspect
	_cam_limit = maxf(0.0, float(cam.bounds_x) - half_w)


## 交互提示：屏幕空间小牌子，跟随最近交互点头顶。放在移轴后处理层（-1）之上，不被模糊
func _build_prompt() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 1
	_prompt_box = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.043, 0.06, 0.86)
	sb.border_color = Color("#e4be73")
	sb.set_border_width_all(1)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 3
	sb.content_margin_bottom = 3
	_prompt_box.add_theme_stylebox_override("panel", sb)
	_prompt = Label.new()
	if ui_font != null:
		_prompt.add_theme_font_override("font", ui_font)
	_prompt.add_theme_font_size_override("font_size", 13)
	_prompt.add_theme_color_override("font_color", Color("#efeae0"))
	_prompt_box.add_child(_prompt)
	_prompt_box.visible = false
	_prompt_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_prompt_box)
	add_child(layer)


func _update_prompt() -> void:
	if _prompt_box == null:
		return
	_prompt_box.visible = not near_point.is_empty() and input_enabled
	if not _prompt_box.visible:
		return
	var pos: Vector2 = near_point.pos
	var name := "进入回廊" if int(near_point.tab) < 0 else str(near_point.name)
	var txt := name if prompt_key == "" else prompt_key + "  " + name
	if _prompt.text != txt:
		_prompt.text = txt
		_prompt_box.reset_size()
	var head := camera.unproject_position(Vector3(player.position.x, 2.3, player.position.z))
	_prompt_box.position = (head - Vector2(_prompt_box.size.x * 0.5, _prompt_box.size.y)).round()


## 漂浮粒子：光尘、萤火、炉火与烟囱火星、门洞光点、祭坛火苗。粒子是 2 纹素的方块，与像素贴图同尺度
func _build_particles() -> void:
	for pt: Dictionary in layout.lighting.particles:
		var only: Array = pt.get("presets", [])
		if not only.is_empty() and not preset in only:
			continue
		var box: Array = pt.box
		var lo := Vector3(box[0], box[1], box[2])
		var hi := Vector3(box[3], box[4], box[5])
		var life := float(pt.life)
		var rise := float(pt.rise)
		var pm := ParticleProcessMaterial.new()
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		pm.emission_box_extents = (hi - lo) * 0.5
		pm.direction = Vector3.UP
		pm.spread = 180.0
		pm.initial_velocity_min = 0.0
		pm.initial_velocity_max = float(pt.speed)
		pm.gravity = Vector3(0.0, rise, 0.0)
		pm.damping_min = rise * 0.4
		pm.damping_max = rise * 0.6
		var turb := float(pt.get("turbulence", 0.0))
		if turb > 0.0:
			pm.turbulence_enabled = true
			pm.turbulence_noise_strength = turb
			pm.turbulence_noise_scale = 3.0
			pm.turbulence_influence_min = 0.04 * turb
			pm.turbulence_influence_max = 0.12 * turb
		# 透明度：淡入、闪两下、淡出（萤火那种明灭）
		var grad := Gradient.new()
		grad.set_color(0, Color(1, 1, 1, 0))
		grad.set_color(1, Color(1, 1, 1, 0))
		grad.add_point(0.15, Color(1, 1, 1, 1))
		grad.add_point(0.45, Color(1, 1, 1, 0.35))
		grad.add_point(0.6, Color(1, 1, 1, 1))
		grad.add_point(0.85, Color(1, 1, 1, 0.8))
		var ramp := GradientTexture1D.new()
		ramp.gradient = grad
		pm.color_ramp = ramp
		var size := float(pt.size)
		var quad := QuadMesh.new()
		quad.size = Vector2(size, size)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.vertex_color_use_as_albedo = true
		var c := Color(pt.color)
		var e := float(pt.energy)
		m.albedo_color = Color(c.r * e, c.g * e, c.b * e, 1.0)
		quad.material = m
		var gp := GPUParticles3D.new()
		gp.name = "Particles_" + str(pt.id)
		gp.position = (lo + hi) * 0.5
		gp.amount = int(pt.amount)
		gp.lifetime = life
		gp.preprocess = life
		gp.randomness = 0.5
		gp.process_material = pm
		gp.draw_pass_1 = quad
		gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var reach := Vector3(3.0, 3.0 + absf(rise) * life * life, 3.0)
		gp.visibility_aabb = AABB(-(hi - lo) * 0.5 - reach, hi - lo + reach * 2.0)
		add_child(gp)
		particle_systems += 1


## 局部光束（体积光柱 + 光束面片 + 地面光斑），全部由主光方向算出，与建筑、路灯、主角的阴影方向一致。
## 每组 shade 是地面上一片「树冠阴影」：椭圆，边缘按噪声缺口，像画面外的树冠或屋檐投下来的；holes 是其中的光斑落点。
## 遮光板在 beams.height 高处，只投影、不显示：地面点沿主光反方向走到该高度就是板上的位置。
## 主光只从洞里穿过体积雾形成光柱（Forward+）；同一条光线上再叠一道柔边加色面片，补足光柱的清晰度（两种渲染器都有）。
var beam_holes := 0
var shafts_built := 0
func _build_beams() -> void:
	var beams: Dictionary = layout.lighting.get("beams", {})
	if beams.is_empty() or not bool(lit.get("volumetric_beams", false)):
		return
	var dir := -key_light.global_transform.basis.z  # 光线行进方向
	if dir.y > -0.05:
		return
	var height := float(beams.height)
	var up := -dir * (height / -dir.y)  # 地面点 → 遮光板上对应点的位移
	var shift := Vector2(up.x, up.z)
	var cell := 0.5
	var noise := FastNoiseLite.new()
	noise.seed = 11
	noise.frequency = 0.35
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var landings: Array[Vector3] = []
	# 时段可只取部分组（beam_groups），可不放遮光板只留柔光束面片（beam_occluder false，不挡建筑自身的光影）
	var use_occluder := bool(lit.get("beam_occluder", true))
	var pick: Array = lit.get("beam_groups", [])
	for gi in beams.groups.size():
		if not pick.is_empty() and not pick.has(gi) and not pick.has(float(gi)):
			continue
		var group: Dictionary = beams.groups[gi]
		var shade: Array = group.shade
		var lo := Vector2(shade[0], shade[1])
		var hi := Vector2(shade[2], shade[3])
		var center := (lo + hi) * 0.5
		var half := (hi - lo) * 0.5
		var holes: Array[Vector2] = []
		for h: Array in group.holes:
			holes.append(Vector2(h[0], h[1]))
			landings.append(Vector3(h[0], 0.0, h[1]))
		beam_holes += holes.size()
		if not use_occluder:
			continue
		var hole_r := float(beams.width) * 0.5
		var nx := int(ceil((hi.x - lo.x) / cell))
		var nz := int(ceil((hi.y - lo.y) / cell))
		# 在地面坐标里判断每格是否遮光，再整体平移到遮光板上
		for iz in nz:
			var run_start := -1
			for ix in nx + 1:
				var open := ix == nx
				if not open:
					var g := lo + Vector2(ix + 0.5, iz + 0.5) * cell
					var q := (g - center) / half
					if String(group.get("shape", "canopy")) == "canopy":
						open = q.length() > 0.85 + 0.25 * noise.get_noise_2d(g.x, g.y)
					if not open:
						for h in holes:
							var dd := (g - h) / Vector2(hole_r, hole_r * 0.7)
							if dd.length() < 1.0 + 0.3 * noise.get_noise_2d(g.x * 3.0, g.y * 3.0):
								open = true
								break
				if not open and run_start < 0:
					run_start = ix
				elif open and run_start >= 0:
					var a := lo + Vector2(run_start, iz) * cell + shift
					var b := lo + Vector2(ix, iz + 1) * cell + shift
					_quad(st, a, b, height)
					run_start = -1
	if use_occluder:
		var occ := MeshInstance3D.new()
		occ.name = "BeamOccluder"
		occ.mesh = st.commit()
		occ.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		add_child(occ)
	_build_shaft_quads(landings, dir, float(beams.get("shaft_height", height)))


func _quad(st: SurfaceTool, a: Vector2, b: Vector2, y: float) -> void:
	for v in [Vector3(a.x, y, a.y), Vector3(b.x, y, a.y), Vector3(b.x, y, b.y), Vector3(a.x, y, a.y), Vector3(b.x, y, b.y), Vector3(a.x, y, b.y)]:
		st.add_vertex(v)


## 光束面片：沿真实光线从遮光板拉到地面光斑，绕光线轴转到尽量正对镜头（轴向公告板）。
func _build_shaft_quads(landings: Array[Vector3], dir: Vector3, height: float) -> void:
	var alpha := float(lit.get("shaft_alpha", 0.0))
	if not fplus:
		alpha = float((lit.get("compat", {}) as Dictionary).get("shaft_alpha", alpha))
	if alpha <= 0.0 or landings.is_empty():
		return
	var w := 32
	var h := 128
	var img := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var streak := PackedFloat32Array()
	streak.resize(w)
	var streak_k := float(lit.get("shaft_streak", 1.0))  # 1 = 原来的条纹，0 = 完全平滑的柔光
	for x in w:
		streak[x] = 1.0 - streak_k * 0.45 * (1.0 - rng.randf())
	for x in w:
		var sx := float(x) / float(w - 1) * 2.0 - 1.0
		var side := pow(clampf(1.0 - sx * sx, 0.0, 1.0), lerpf(3.0, 1.5, streak_k))  # 平滑时边缘衰减更柔
		for y in h:
			var t := float(y) / float(h - 1)  # 0 = 遮光板处，1 = 地面
			var along := smoothstep(0.0, 0.3, t) * (1.0 - smoothstep(0.8, 1.0, t))
			img.set_pixel(x, y, Color(1, 1, 1, side * along * streak[x]))
	var c := Color(lit.key.color)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.albedo_color = Color(c.r, c.g, c.b, alpha)
	m.proximity_fade_enabled = true
	m.proximity_fade_distance = 1.5
	m.disable_receive_shadows = true
	var half_w := float(layout.lighting.beams.width) * 0.5
	var view := -camera.global_transform.basis.z
	var side := dir.cross(view).normalized()
	var length := height / -dir.y
	var vary := RandomNumberGenerator.new()
	vary.seed = 23
	for p in landings:
		var top := p - dir * length
		var k := vary.randf_range(0.7, 1.6)  # 粗细不一，避免一排等宽的「硬条」
		half_w = float(layout.lighting.beams.width) * 0.5 * k * float(lit.get("shaft_width_scale", 1.0))
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var verts := [top - side * half_w, top + side * half_w, p + side * half_w, p - side * half_w]
		var uvs := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
		for i in [0, 1, 2, 0, 2, 3]:
			st.set_uv(uvs[i])
			st.add_vertex(verts[i])
		var mi := MeshInstance3D.new()
		mi.name = "Shaft"
		mi.mesh = st.commit()
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		shafts_built += 1


## P4 水渠水面：每条 canal 体块内侧铺一张平面，着色器参数来自 hub_city.json 的 water。
var water_surfaces := 0
func _build_water() -> void:
	var wd: Dictionary = layout.get("water", {})
	for b: Dictionary in layout.boxes:
		if b.kind != "canal":
			continue
		var mat := ShaderMaterial.new()
		mat.shader = WATER
		for key in ["deep", "shallow", "glint"]:
			if wd.has(key):
				mat.set_shader_parameter(key, Color.from_string(str(wd[key]), Color.BLACK))
		mat.set_shader_parameter("glint_rate", float(wd.get("glint_rate", 0.06)))
		mat.set_shader_parameter("ripple", float(wd.get("ripple", 0.6)))
		var plane := PlaneMesh.new()
		plane.size = Vector2(b.size.x - 0.6, b.size.z - 0.6)  # 四面压顶石各 0.3 米
		var mi := MeshInstance3D.new()
		mi.name = "Water_%s" % b.id
		mi.mesh = plane
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3(b.pos.x, b.water_y, b.pos.y)
		add_child(mi)
		water_surfaces += 1


## P4 草花散布：每组按 mix 权重从图集挑格子，立面片两张交叉（主面朝镜头），flat 组平放（睡莲）。
## 全部合进一个网格，一次绘制；随机数按组 seed 固定，截图可复现。
var flora_count := 0
func _build_scatter() -> void:
	var sc: Dictionary = layout.get("scatter", {})
	if sc.is_empty():
		return
	var tex: Texture2D = load(Data.hub_texture_path(str(sc.atlas)))
	var cell := float(sc.get("cell", 16))
	var cells := int(tex.get_width() / cell)
	var du := 1.0 / cells
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for s: Dictionary in sc.sets:
		var rng := RandomNumberGenerator.new()
		rng.seed = int(s.get("seed", 1))
		var r: Array = s.rect
		var picks: Array[int] = []
		for k in s.mix:
			for i in int(s.mix[k]):
				picks.append(int(k))
		for i in int(s.count):
			var p := Vector3(rng.randf_range(r[0], r[2]), float(s.y), rng.randf_range(r[1], r[3]))
			var idx := picks[rng.randi() % picks.size()]
			var h := rng.randf_range(s.size[0], s.size[1])
			var u0 := idx * du
			var flip := rng.randf() < 0.5
			if bool(s.get("flat", false)):
				var a := rng.randf() * TAU
				var ax := Vector3(cos(a), 0, sin(a)) * h * 0.5
				var az := Vector3(-sin(a), 0, cos(a)) * h * 0.5
				_flora_quad(st, p - ax - az, p + ax - az, p + ax + az, p - ax + az, u0, du, flip, 0.0)
			else:
				var yaw := rng.randf_range(-0.35, 0.35)
				for side in [Vector3(cos(yaw), 0, sin(yaw)), Vector3(-sin(yaw), 0, cos(yaw))]:
					var half: Vector3 = side * h * 0.5
					var up := Vector3(0, h, 0)
					_flora_quad(st, p - half + up, p + half + up, p + half, p - half, u0, du, flip, 1.0)
			flora_count += 1
	var mat := ShaderMaterial.new()
	mat.shader = FLORA
	mat.set_shader_parameter("atlas", tex)
	mat.set_shader_parameter("sway", float(sc.get("sway", 0.06)))
	var mi := MeshInstance3D.new()
	mi.name = "Flora"
	mi.mesh = st.commit()
	mi.material_override = mat
	add_child(mi)


## 四个角按 左上、右上、右下、左下；sway 为顶部两点的摆动权重。
func _flora_quad(st: SurfaceTool, tl: Vector3, tr: Vector3, br: Vector3, bl: Vector3, u0: float, du: float, flip: bool, sway: float) -> void:
	var ua := u0 + (du if flip else 0.0)
	var ub := u0 + (0.0 if flip else du)
	var pts := [[tl, Vector2(ua, 0), sway], [tr, Vector2(ub, 0), sway], [br, Vector2(ub, 1), 0.0], [bl, Vector2(ua, 1), 0.0]]
	for i in [0, 1, 2, 0, 2, 3]:
		st.set_color(Color(pts[i][2], 0, 0))
		st.set_uv(pts[i][1])
		st.set_normal(Vector3.UP)
		st.add_vertex(pts[i][0])


## P5 火光明灭：灯按噪声在 1±幅度 之间起伏（lights[].flicker），自发光材质和像素火焰跟随所绑灯的同一系数，
## 火苗、炉口、地上的光池一起跳动。白天不建的灯系数恒为 1。
var _flicker: Array[Dictionary] = []
var _emit_follow: Array[Dictionary] = []
var _light_factor := {}
var _fires: Array[Dictionary] = []
var _fx_time := 0.0
var _fx_noise := FastNoiseLite.new()
const FIRE_FRAMES := 8
const FIRE_TEXELS_H := 24.0


func _build_fires() -> void:
	_fx_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	_fx_noise.frequency = 1.0
	_fx_noise.seed = 7
	for f: Dictionary in layout.fires:
		var spr := Sprite3D.new()
		spr.name = "Fire_" + str(f.id)
		spr.texture = load(Data.hub_texture_path(str(f.tex)))
		spr.hframes = FIRE_FRAMES
		spr.frame = _fires.size() * 3 % FIRE_FRAMES
		spr.pixel_size = float(f.height) / FIRE_TEXELS_H
		spr.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		spr.shaded = false
		spr.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
		spr.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		spr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		spr.position = f.pos + Vector3(0, float(f.height) * 0.5, 0)
		add_child(spr)
		_fires.append({"node": spr, "fps": float(f.fps), "phase": _fires.size() * 0.37, "light": str(f.light)})


func _process(dt: float) -> void:
	_fx_time += dt
	if not _render_saved.is_empty():
		_update_render_scale()  # Main 会在进出局外时切换缩放模式，不一定触发 size_changed
	for fl: Dictionary in _flicker:
		var n := clampf(_fx_noise.get_noise_1d(_fx_time * float(fl.speed) + float(fl.seed)) * 1.8, -1.0, 1.0)
		var k := 1.0 + float(fl.amp) * n
		(fl.node as OmniLight3D).light_energy = float(fl.base) * k
		_light_factor[fl.id] = k
	for e: Dictionary in _emit_follow:
		(e.mat as StandardMaterial3D).emission_energy_multiplier = float(e.base) * float(_light_factor.get(e.light, 1.0))
	for f: Dictionary in _fires:
		var spr: Sprite3D = f.node
		spr.frame = int(_fx_time * float(f.fps) + float(f.phase) * FIRE_FRAMES) % FIRE_FRAMES
		var k := 1.6 * float(_light_factor.get(f.light, 1.0))  # HDR 亮度，过辉光阈值
		spr.modulate = Color(k, k, k)
