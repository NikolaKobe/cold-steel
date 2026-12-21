extends Node

const Run = preload("res://run.gd")
const KatanaRig = preload("res://katana_rig.gd")
const MODEL = preload("res://assets/swordsman-armed-idle.glb")
const PIXEL_SHADER = preload("res://armed_idle.gdshader")
const SIZE := Vector2(160, 160)
const ANCHOR := Vector2(80, 99)
const IDLE := &"Armed_Idle"
const WALK := &"Armed_Walk"
const RUN := &"Armed_Run"
const TURN_LEFT := &"Turn_Left"
const TURN_RIGHT := &"Turn_Right"
const DODGE := &"Dodge"
const HURT := &"Hurt"
const DEFEAT := &"Defeat"
const DEFEAT_DURATION := 0.68
# Armature-space height of the studio floor used to bake the defeat clip.
const FLOOR_HEIGHT := -0.476
const TURN_SPEED_SCALE := 1.3
# Quaternius UAL2 Sword_Regular 标准三连（右手持刀，已烘焙进主角同一骨架）：
# 月斩→Regular_A（斜撩，14 帧）、横抹→Regular_B（横抹，17 帧）、剑气→Regular_C（大劈+低伏收势，61 帧）
const ATTACKS: Array[StringName] = [&"Regular_A", &"Regular_B", &"Regular_C"]
# 魔族专用重击四连（同骨架烘焙）：重斩→横扫→突刺→坠月（跃起下砸）
const HEAVY_ATTACKS: Array[StringName] = [&"Heavy_A", &"Heavy_B", &"Heavy_C", &"Heavy_D"]
const CHARGED_ATTACKS: Array[StringName] = [&"Charged_Left", &"Charged_Right"]
const CHARGE_STAND := &"Charge_Stand"
const CHARGE_STEPS: Array[StringName] = [&"Charge_Forward", &"Charge_Right", &"Charge_Back", &"Charge_Left"]
const CHARGE_STRIDE := 20.0
# Grip origin and tip of Moonlit in the imported mesh coordinates.
const BLADE_TIP := Vector3(0.0, 0.085, -0.757)
# The bright cutting edge is on the lower side of the Moonlit cross section.
const BLADE_EDGE := Vector3.DOWN
const SAMPLE_RATE := 15.0
const SAMPLE_COUNT := 36

var ready_to_draw := false
var pixel_view: SubViewport
var _model_view: SubViewport
var _camera: Camera3D
var _sun: DirectionalLight3D
var _animation: AnimationPlayer
var _skeleton: Skeleton3D
var _weapon: MeshInstance3D
var _weapon_rest: Transform3D
var _blade_axes_inverse: Basis
var _upper_arm: int
var _forearm: int
var _hand: int
var _pelvis: int
var _head: int
var _upper_length: float
var _forearm_length: float
var _blade_locked := false
var _blend_from: Array[Transform3D] = []
var _blend_age := 0.0
var _material: ShaderMaterial
var _active := false
var _heading := 0.0
var _sample := -1
var _skin := Color.WHITE
var _idle_time := 0.0
var _phase := 0.0
var _clip: StringName
var _clip_length := 0.0
var _turn_time := 0.0
var _turn_length := 0.0
var _turn_from := 0.0
var _turn_to := 0.0
var _swing_from := 0.0

func _ready() -> void:
	pixel_view = _make_view(Vector2i(80, 80))
	# Keep the 3D world and the 2D sampling pass in separate viewports.
	_model_view = _make_view(Vector2i(320, 320))
	_model_view.own_world_3d = true
	var model: Node = MODEL.instantiate()
	_model_view.add_child(model)
	_skeleton = model.find_children("*", "Skeleton3D", true, false)[0]
	_weapon = _skeleton.get_node("hand_R/Moonlit")
	_weapon_rest = _weapon.transform
	var blade_axis := BLADE_TIP.normalized()
	var edge_axis := BLADE_EDGE.slide(blade_axis).normalized()
	_blade_axes_inverse = Basis(blade_axis, edge_axis, blade_axis.cross(edge_axis)).transposed()
	_upper_arm = _skeleton.find_bone("upper_arm.R")
	_forearm = _skeleton.find_bone("forearm.R")
	_hand = _skeleton.find_bone("hand.R")
	_pelvis = _skeleton.find_bone("pelvis")
	_head = _skeleton.find_bone("head")
	_upper_length = _skeleton.get_bone_rest(_forearm).origin.length()
	_forearm_length = _skeleton.get_bone_rest(_hand).origin.length()
	_animation = model.find_children("*", "AnimationPlayer", true, false)[0]
	_animation.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL

	_camera = Camera3D.new()
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.size = 2.733333
	var environment := Environment.new()
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color.WHITE
	environment.ambient_light_energy = 0.68
	_camera.environment = environment
	_model_view.add_child(_camera)

	_sun = DirectionalLight3D.new()
	_sun.light_energy = 0.90
	_model_view.add_child(_sun)

	var rectangle := ColorRect.new()
	rectangle.size = Vector2(pixel_view.size)
	_material = ShaderMaterial.new()
	_material.shader = PIXEL_SHADER
	_material.set_shader_parameter("model_tex", _model_view.get_texture())
	rectangle.material = _material
	pixel_view.add_child(rectangle)

func _make_view(size: Vector2i) -> SubViewport:
	var view := SubViewport.new()
	view.size = size
	view.transparent_bg = true
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(view)
	return view

func update_pose(active: bool, heading: float, distance: float, moving: bool, sprinting: bool,
		dt: float, skin: Color, run: Run = null, travel_heading := 0.0, attack_grip := Vector2.ZERO) -> void:
	if not active:
		if _active:
			_model_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
			pixel_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
			_animation.stop()
		ready_to_draw = false
		_active = false
		return

	if not _active:
		_active = true
		_heading = heading
		_turn_length = 0.0
		_idle_time = 0.0
		_phase = 0.0
		_clip = &""
		_blend_from.clear()
		_model_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		pixel_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		_set_camera()

	var delta := angle_difference(_heading, heading)
	var clip := IDLE
	var playback := 0.0
	var defeated := run != null and run.player.hp <= 0.0
	var attacking := run != null and run.swing.active and not defeated
	# 攻击动作期间受击不播 Hurt（主角改由 battlefield 闪烁提示），攻击姿态优先于受击姿态
	var hurt := run != null and run.player.hurt > 0.0 and not defeated and not attacking
	var dodging := run != null and run.player.dash_time > 0.0 and not attacking and not defeated
	var charging := run != null and run.player.charging and not defeated and not hurt and not dodging
	var reacting := defeated or dodging or hurt
	if reacting:
		_turn_length = 0.0
		_idle_time = 0.0
		if defeated:
			clip = DEFEAT
			playback = clampf(run.player.death_time / DEFEAT_DURATION, 0.0, 1.0)
		elif dodging:
			clip = DODGE
			_heading = run.player.dash_dir.angle()
			playback = 1.0 - run.player.dash_time / Run.DASH_DURATION
		else:
			clip = HURT
			playback = 1.0 - run.player.hurt
	elif attacking:
		var swing := run.swing
		var move := swing.move
		var side := 0 if swing.direction < 0 else 1
		var wave_move: int = Run.Data.move_index("wave")
		if move == wave_move and swing.charged:
			clip = CHARGED_ATTACKS[side]
		elif run.player.branch == Run.BRANCH_DEMON:
			clip = HEAVY_ATTACKS[clampi(move, 0, HEAVY_ATTACKS.size() - 1)]
		else:
			clip = ATTACKS[move]
		if clip != _clip:
			_swing_from = _heading
		playback = run.swing_progress()
		# 三连动画自带完整挥刀轨迹（刀身不再做 IK 对齐）；出招瞬间转向瞄准方向，收势再转回移动朝向
		_heading = lerp_angle(_swing_from, swing.angle, smoothstep(0.0, 0.16, playback))
		_heading = lerp_angle(_heading, heading, smoothstep(0.86, 1.0, playback))
		_turn_length = 0.0
		_idle_time = 0.0
	elif charging:
		_turn_length = 0.0
		_idle_time = 0.0
		_heading = rotate_toward(_heading, run.player.aim, dt * 14.0 * TURN_SPEED_SCALE)
		clip = CHARGE_STAND
		playback = clampf(run.player.charge_time / Run.CHARGE_TIME, 0.0, 1.0)
		if moving:
			var step_index := posmod(roundi(angle_difference(run.player.aim, travel_heading) / (PI / 2.0)), 4)
			clip = CHARGE_STEPS[step_index]
			_phase = fposmod(_phase + distance / CHARGE_STRIDE, 1.0)
			playback = _phase
	elif moving:
		_turn_length = 0.0
		_idle_time = 0.0
		clip = RUN if sprinting else WALK
		# Use actual travel so a blocked step never advances the gait.
		var stride := 62.0 if sprinting else 55.0
		_phase = fposmod(_phase + distance / stride, 1.0)
		playback = _phase
		_heading = rotate_toward(_heading, heading, dt * (11.0 if sprinting else 14.0) * TURN_SPEED_SCALE)
	elif absf(delta) > deg_to_rad(32.0) and _turn_length <= 0.0:
		_turn_from = _heading
		_turn_to = _heading + delta
		_turn_time = 0.0
		_turn_length = clampf(absf(delta) / 8.0, 0.23, 0.48) / TURN_SPEED_SCALE

	if not moving and not attacking and not charging and not reacting:
		if _turn_length > 0.0:
			_turn_time = minf(_turn_time + dt, _turn_length)
			var progress := _turn_time / _turn_length
			_heading = lerpf(_turn_from, _turn_to, smoothstep(0.0, 1.0, progress))
			if progress < 1.0:
				clip = TURN_RIGHT if _turn_to > _turn_from else TURN_LEFT
				playback = progress
			else:
				_turn_length = 0.0
		else:
			_heading = rotate_toward(_heading, heading, dt * 8.0 * TURN_SPEED_SCALE)
		if clip == IDLE:
			_idle_time += dt

	_set_camera()
	if skin != _skin:
		_skin = skin
		_material.set_shader_parameter("blade_skin", skin)

	var clip_changed := clip != _clip
	if clip_changed:
		if _clip != &"" and not hurt and not defeated:
			_blend_from.clear()
			for index in _skeleton.get_bone_count():
				_blend_from.append(_skeleton.get_bone_pose(index))
			_blend_age = 0.0
		else:
			_blend_from.clear()
		_clip = clip
		_clip_length = _animation.get_animation(clip).length
		_animation.play(clip)
		_sample = -1
	var playback_time := playback * _clip_length
	if clip == IDLE:
		playback_time = fposmod(_idle_time, _clip_length)
		var sample := posmod(floori(playback_time * SAMPLE_RATE), SAMPLE_COUNT)
		if sample != _sample or not _blend_from.is_empty():
			_sample = sample
			_animation.seek(sample / SAMPLE_RATE, true)
	elif attacking and run != null and not (run.swing.move == Run.Data.move_index("wave") and run.swing.charged):
		# 三段/四连动画按 30fps 逐帧踩点：进度 × 当前招式时长，最后一帧停在收势姿态
		playback_time = minf(playback * float(run.move_data(run.swing.move).duration), _clip_length)
		_animation.seek(playback_time, true)
	else:
		_animation.seek(playback_time, true)
	if not _blend_from.is_empty():
		_blend_age = run.swing.elapsed if attacking else _blend_age + dt
		var weight := smoothstep(0.0, 0.035 if attacking or dodging else 0.09, _blend_age)
		if weight >= 1.0:
			_blend_from.clear()
		else:
			for index in _skeleton.get_bone_count():
				var target := _skeleton.get_bone_pose(index)
				_skeleton.set_bone_pose(index, _blend_from[index].interpolate_with(target, weight))
	ready_to_draw = true

func defeat_shadow_transform() -> Transform2D:
	var hips := _skeleton.to_global(_skeleton.get_bone_global_pose(_pelvis).origin)
	var head := _skeleton.to_global(_skeleton.get_bone_global_pose(_head).origin)
	var center := hips.lerp(head, 0.16)
	center.y = FLOOR_HEIGHT
	var along := head - hips
	along.y = 0.0
	along = along.normalized()
	var across := along.cross(Vector3.UP)
	var origin := _camera.unproject_position(center)
	var scale := SIZE.x / _model_view.size.x
	var length := (_camera.unproject_position(center + along * 0.42) - origin) * scale
	var width := (_camera.unproject_position(center + across * 0.23) - origin) * scale
	return Transform2D(length, width, origin * scale - ANCHOR)

func _set_camera() -> void:
	var angle := _heading - PI / 2.0
	var direction := Vector3(sin(angle), 0.0, cos(angle))
	_camera.look_at_from_position(direction * 4.24 + Vector3.UP * 0.90, Vector3(0, -0.032, 0.08))
	_sun.rotation_degrees = Vector3(-47, rad_to_deg(angle) - 35.0, 0)
