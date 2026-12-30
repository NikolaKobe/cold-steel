extends Node

const Run = preload("res://run.gd")
const KatanaRig = preload("res://katana_rig.gd")
const MODEL = preload("res://assets/swordsman-armed-idle.glb")
const LABEL_SHADER = preload("res://hero_label.gdshader")
const PAINT_SHADER = preload("res://hero_paint.gdshader")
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
# 两只眼睛在头骨坐标里的位置
const EYES: Array[Vector3] = [Vector3(-0.050, 0.030, 0.073), Vector3(0.052, 0.030, 0.073)]
const TURN_SPEED_SCALE := 1.3
# Quaternius UAL2 Sword_Regular 标准三连（右手持刀，已烘焙进主角同一骨架）：
# 月斩→Regular_A（斜撩，14 帧）、横抹→Regular_B（横抹，17 帧）、剑气→Regular_C（大劈+低伏收势，31 帧：收招压缩到 f22~f30）
const ATTACKS: Array[StringName] = [&"Regular_A", &"Regular_B", &"Regular_C"]
# 魔族专用重击四连（同骨架烘焙）：重斩→横扫→突刺→坠月（跃起下砸）
const HEAVY_ATTACKS: Array[StringName] = [&"Heavy_A", &"Heavy_B", &"Heavy_C", &"Heavy_D"]
const CHARGED_ATTACKS: Array[StringName] = [&"Charged_Left", &"Charged_Right"]
const CHARGE_STAND := &"Charge_Stand"
const CHARGE_STEPS: Array[StringName] = [&"Charge_Forward", &"Charge_Right", &"Charge_Back", &"Charge_Left"]
const CHARGE_STRIDE := 20.0
# 正交相机高度：最终 160×160 画面正好覆盖 CAMERA_SIZE 个世界单位
const CAMERA_SIZE := 2.733333
# 普攻刀光双骨骼插槽（武器节点 hand_R/Moonlit 本地坐标）：
# 剑柄=武器本地原点；剑尖=实际刀尖 (0, 0.08536, -0.757)，不外扩
const BLADE_HILT_LOCAL := Vector3(0.0, 0.0, 0.0)
const BLADE_TIP_LOCAL := Vector3(0.0, 0.08536, -0.757)
# 画面按格走，像手画的像素动画；逻辑（步幅、朝向、出招进度、脚步声）仍是连续的
const IDLE_RATE := 5.0
const GAIT_POSES := 8
const ACTION_RATE := 30.0
const VIEW_ANGLES := 16
# 隐身烟雾宝物动作（Smoke_Slam，30fps，已过审版本）：
# 过顶下砸烟雾弹；游戏内只播到 f13（0.4333 秒）下砸瞬间就结束动作（无收招硬直），
# 因此 3D 只负责 f0–f12 手持罐体；落地罐与烟雾由 battlefield 的 2D 像素特效在世界坐标里绘制。
const SMOKE_CLIP := &"smoke/Smoke_Slam"
const SMOKE_FPS := 30.0
const SMOKE_RELEASE_FRAME := 13
const SMOKE_LAST_FRAME := 40
const SMOKE_GRENADE = preload("res://assets/smoke_grenade.glb")
# 握持挂点（相对 hand.R，与过审渲染预览同一组参数）
const SMOKE_POS := Vector3(0.0, 0.036, -0.008)
const SMOKE_ROT_DEG := Vector3(-90.0, 10.0, 0.0)

var ready_to_draw := false
var pixel_view: SubViewport
var _label_view: SubViewport
var _last_view: SubViewport
var _model_view: SubViewport
var _camera: Camera3D
var _sun: DirectionalLight3D
var _animation: AnimationPlayer
var _skeleton: Skeleton3D
var _weapon: MeshInstance3D
var _weapon_rest: Transform3D
var _pose_time := 0.0
var blade_pose_time := 0.0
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
var _pose_key := Vector3i.ZERO
var _view_heading := 0.0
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
var _model: Node
var _smoke_ok := false
var _smoke_attach: BoneAttachment3D
var _grenade_held: Node3D

func _ready() -> void:
	# 四个视口一个套一个，里面的先画：3D 模型 → 认材质（参考上一帧）→ 上色，当帧就能看到
	pixel_view = _make_view(Vector2i(80, 80), self)
	_label_view = _make_view(Vector2i(80, 80), pixel_view)
	_last_view = _make_view(Vector2i(80, 80), _label_view)
	_model_view = _make_view(Vector2i(320, 320), _label_view)
	_model_view.own_world_3d = true
	var model: Node = MODEL.instantiate()
	_model = model
	_model_view.add_child(model)
	_skeleton = model.find_children("*", "Skeleton3D", true, false)[0]
	_weapon = _skeleton.get_node("hand_R/Moonlit")
	_weapon_rest = _weapon.transform
	_upper_arm = _skeleton.find_bone("upper_arm.R")
	_forearm = _skeleton.find_bone("forearm.R")
	_hand = _skeleton.find_bone("hand.R")
	_pelvis = _skeleton.find_bone("pelvis")
	_head = _skeleton.find_bone("head")
	_upper_length = _skeleton.get_bone_rest(_forearm).origin.length()
	_forearm_length = _skeleton.get_bone_rest(_hand).origin.length()
	_animation = model.find_children("*", "AnimationPlayer", true, false)[0]
	_animation.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_setup_smoke()

	_camera = Camera3D.new()
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.size = CAMERA_SIZE
	var environment := Environment.new()
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color.WHITE
	environment.ambient_light_energy = 0.68
	_camera.environment = environment
	_model_view.add_child(_camera)

	_sun = DirectionalLight3D.new()
	_sun.light_energy = 0.90
	_model_view.add_child(_sun)

	_material = _add_pass(pixel_view, PAINT_SHADER, {"label": _label_view})
	_add_pass(_label_view, LABEL_SHADER, {"model_tex": _model_view, "last": _last_view})
	var copy := TextureRect.new()
	copy.texture = _label_view.get_texture()
	_last_view.add_child(copy)

func _add_pass(view: SubViewport, shader: Shader, inputs: Dictionary) -> ShaderMaterial:
	var rectangle := ColorRect.new()
	rectangle.size = Vector2(view.size)
	var material := ShaderMaterial.new()
	material.shader = shader
	for key: String in inputs:
		material.set_shader_parameter(key, inputs[key].get_texture())
	rectangle.material = material
	view.add_child(rectangle)
	return material

func _setup_smoke() -> void:
	var anim: Animation = load("res://assets/anim/Smoke_Slam.tres")
	if anim == null:
		push_warning("ArmedMotion: missing res://assets/anim/Smoke_Slam.tres")
		return
	var lib := AnimationLibrary.new()
	lib.add_animation(&"Smoke_Slam", anim)
	_animation.add_animation_library(&"smoke", lib)
	_smoke_ok = _animation.get_animation(SMOKE_CLIP) != null
	if not _smoke_ok:
		push_warning("ArmedMotion: Smoke_Slam library failed to register")
		return
	# 手持烟雾弹：挂在 hand.R 上，正常状态隐藏，只在 Smoke_Slam 的 f0–f12 显示
	_smoke_attach = BoneAttachment3D.new()
	_smoke_attach.name = "SmokeAttach"
	_smoke_attach.bone_name = "hand.R"
	_skeleton.add_child(_smoke_attach)
	_grenade_held = SMOKE_GRENADE.instantiate()
	_grenade_held.name = "SmokeGrenade"
	_smoke_attach.add_child(_grenade_held)
	_grenade_held.position = SMOKE_POS
	_grenade_held.rotation_degrees = SMOKE_ROT_DEG
	_grenade_held.visible = false


func _update_smoke_props(is_smoke: bool, playback_time: float) -> void:
	if not _smoke_ok or _smoke_attach == null:
		return
	if not is_smoke:
		if not _weapon.visible or _smoke_attach.visible or _grenade_held.visible:
			_weapon.visible = true
			_smoke_attach.visible = false
			_grenade_held.visible = false
		return
	_weapon.visible = false
	_smoke_attach.visible = true
	var frame := clampi(floori(playback_time * SMOKE_FPS + 0.0001), 0, SMOKE_LAST_FRAME)
	_grenade_held.visible = frame < SMOKE_RELEASE_FRAME


func _make_view(size: Vector2i, parent: Node) -> SubViewport:
	var view := SubViewport.new()
	view.size = size
	view.transparent_bg = true
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	parent.add_child(view)
	return view

func _set_views(mode: SubViewport.UpdateMode) -> void:
	for view: SubViewport in [pixel_view, _label_view, _last_view, _model_view]:
		view.render_target_update_mode = mode

func update_pose(active: bool, heading: float, distance: float, moving: bool, sprinting: bool,
		dt: float, skin: Color, run = null, travel_heading := 0.0, attack_grip := Vector2.ZERO) -> void:
	if not active:
		if _active:
			_set_views(SubViewport.UPDATE_DISABLED)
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
		_set_views(SubViewport.UPDATE_ALWAYS)
		_view_heading = heading
		_set_camera()

	var delta := angle_difference(_heading, heading)
	var clip := IDLE
	var playback := 0.0
	var defeated: bool = run != null and run.player.hp <= 0.0
	var knocked: bool = run != null and run.player.knockdown > 0.0 and not defeated
	# 隐身烟雾：下砸动作优先于受击/闪避/普攻/蓄力，整段动作期间保持主角当前朝向（罐子朝瞄准方向砸出）
	var smoking: bool = run != null and run.player.smoke_time >= 0.0 and not defeated and not knocked and _smoke_ok
	var attacking: bool = run != null and run.swing.active and not defeated and not knocked and not smoking
	# 攻击动作期间受击不播 Hurt（主角改由 battlefield 闪烁提示），攻击姿态优先于受击姿态
	var hurt: bool = run != null and run.player.hurt > 0.0 and not defeated and not knocked and not attacking and not smoking
	var dodging: bool = run != null and run.player.dash_time > 0.0 and not attacking and not defeated and not knocked and not smoking
	var charging: bool = run != null and run.player.charging and not defeated and not knocked and not hurt and not dodging and not smoking
	var reacting: bool = defeated or knocked or dodging or hurt
	if smoking:
		_turn_length = 0.0
		_idle_time = 0.0
		clip = SMOKE_CLIP
		playback = clampf(run.player.smoke_time / run.smoke_duration(), 0.0, 1.0)
		_heading = run.player.smoke_angle
	elif reacting:
		_turn_length = 0.0
		_idle_time = 0.0
		if defeated:
			clip = DEFEAT
			playback = clampf(run.player.death_time / DEFEAT_DURATION, 0.0, 1.0)
		elif knocked:
			# 复用 Defeat 剪辑：快速后仰倒地 → 短暂躺平 → 倒播起身
			clip = DEFEAT
			_heading = (-run.player.knock_dir).angle()
			var u := clampf(1.0 - run.player.knockdown / maxf(run.player.knockdown_max, 0.01), 0.0, 1.0)
			if u < 0.45:
				playback = ease(u / 0.45, 0.55)
			elif u < 0.72:
				playback = 1.0
			else:
				playback = 1.0 - (u - 0.72) / 0.28
		elif dodging:
			clip = DODGE
			_heading = run._world_dir_screen_angle(run.player.dash_dir)
			playback = 1.0 - run.player.dash_time / Run.DASH_DURATION
		else:
			clip = HURT
			playback = 1.0 - run.player.hurt
	elif attacking:
		var swing = run.swing
		var move: int = int(swing.move)
		var side: int = 0 if int(swing.direction) < 0 else 1
		var wave_move: int = Run.Data.move_index("wave")
		if move == wave_move and bool(swing.charged):
			clip = CHARGED_ATTACKS[side]
		elif int(run.player.branch) == Run.BRANCH_DEMON:
			clip = HEAVY_ATTACKS[clampi(move, 0, HEAVY_ATTACKS.size() - 1)]
		else:
			clip = ATTACKS[move]
		if clip != _clip:
			_swing_from = _heading
		playback = float(run.swing_progress())
		# 三连动画自带完整挥刀轨迹（刀身不再做 IK 对齐）；出招瞬间转向瞄准方向，收势再转回移动朝向
		_heading = lerp_angle(_swing_from, float(swing.angle), smoothstep(0.0, 0.16, playback))
		_heading = lerp_angle(_heading, heading, smoothstep(0.86, 1.0, playback))
		_turn_length = 0.0
		_idle_time = 0.0
	elif charging:
		_turn_length = 0.0
		_idle_time = 0.0
		_heading = rotate_toward(_heading, float(run.player.aim), dt * 14.0 * TURN_SPEED_SCALE)
		clip = CHARGE_STAND
		playback = clampf(float(run.player.charge_time) / Run.CHARGE_TIME, 0.0, 1.0)
		if moving:
			var step_index: int = posmod(roundi(angle_difference(float(run.player.aim), travel_heading) / (PI / 2.0)), 4)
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

	if not moving and not attacking and not charging and not reacting and not smoking:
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

	if skin != _skin:
		_skin = skin
		_material.set_shader_parameter("blade_skin", skin)

	var clip_changed := clip != _clip
	if clip_changed:
		if _clip != &"" and not hurt and not defeated and not knocked:
			_blend_from.clear()
			for index in _skeleton.get_bone_count():
				_blend_from.append(_skeleton.get_bone_pose(index))
			_blend_age = 0.0
		else:
			_blend_from.clear()
		_clip = clip
		_clip_length = _animation.get_animation(clip).length
		_animation.play(clip)
	var playback_time := playback * _clip_length
	var stepping: bool = clip in [WALK, RUN] or clip in CHARGE_STEPS
	var frame := 0
	if clip == IDLE:
		frame = floori(fposmod(_idle_time, _clip_length) * IDLE_RATE)
		playback_time = frame / IDLE_RATE
	elif stepping:
		frame = floori(playback * GAIT_POSES)
		playback_time = float(frame) / GAIT_POSES * _clip_length
	else:
		if attacking and not (run.swing.move == Run.Data.move_index("wave") and run.swing.charged):
			# 三段/四连动画按 30fps 逐帧踩点：进度 × 当前招式时长，最后一帧停在收势姿态
			playback_time = minf(playback * float(run.move_data(run.swing.move).duration), _clip_length)
		frame = floori(playback_time * ACTION_RATE + 0.001)
		playback_time = minf(frame / ACTION_RATE, _clip_length)
		# 第三下大劈：收招从原 f22~f41 压缩到 f22~f30（f22 之后 19 帧回收势插值进 9 帧）
		if clip == &"Regular_C" and attacking and not (run.swing.move == Run.Data.move_index("wave") and run.swing.charged):
			frame = mini(frame, 30)
			var src_frame := float(frame)
			if frame > 22:
				src_frame = 22.0 + float(frame - 22) * (19.0 / 8.0)
			playback_time = clampf(src_frame / ACTION_RATE, 0.0, _clip_length)
	_update_smoke_props(clip == SMOKE_CLIP, playback_time)
	if not _blend_from.is_empty():
		_blend_age = run.swing.elapsed if attacking else _blend_age + dt
	var free_look: bool = attacking or reacting or smoking                                # 出招、受击朝向要准，跟着姿势一起换；走路转身只转到固定的几个角度
	if not free_look:
		var step := TAU / VIEW_ANGLES
		if absf(angle_difference(_view_heading, _heading)) > step * 0.6 or not is_equal_approx(_view_heading, snappedf(_view_heading, step)):
			_view_heading = snappedf(_heading, step)
	var key := Vector3i(frame, floori(_blend_age * ACTION_RATE) if not _blend_from.is_empty() else -1, roundi(_view_heading * 1000.0) if not free_look else 0)
	if clip_changed or key != _pose_key:
		_pose_key = key
		if free_look:
			_view_heading = _heading
		_set_camera()
		_animation.seek(playback_time, true)
		_pose_time = playback_time
		blade_pose_time = playback_time
		if not _blend_from.is_empty():
			var weight := smoothstep(0.0, 0.035 if attacking or dodging else 0.09, _blend_age)
			if weight >= 1.0:
				_blend_from.clear()
			else:
				for index in _skeleton.get_bone_count():
					var target := _skeleton.get_bone_pose(index)
					_skeleton.set_bone_pose(index, _blend_from[index].interpolate_with(target, weight))
		_place_eyes()
	ready_to_draw = true

func _place_eyes() -> void:
	var head := _skeleton.global_transform * _skeleton.get_bone_global_pose(_head)
	var toward := _camera.global_transform.basis.z
	var spots := PackedVector2Array()
	for eye: Vector3 in EYES:
		var seen: bool = (head.basis * Vector3(eye.x * 0.5, 0.0, eye.z)).normalized().dot(toward) > 0.25
		spots.append((_camera.unproject_position(head * eye) / 4.0).floor() if seen else -Vector2.ONE)
	_material.set_shader_parameter("eyes", spots)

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
	var angle := _view_heading - PI / 2.0
	var direction := Vector3(sin(angle), 0.0, cos(angle))
	_camera.look_at_from_position(direction * 4.24 + Vector3.UP * 0.90, Vector3(0, -0.032, 0.08))
	_sun.rotation_degrees = Vector3(-47, rad_to_deg(angle) - 35.0, 0)

# ===== 普攻刀光：剑柄 / 剑尖双骨骼插槽（实际刀尖，不外扩） =====
## 当前帧武器双插槽在“主角精灵本地坐标”下的偏移（游戏像素，原点=主角脚点 pos）：
## 3D 正交相机投影(320) → 像素视图 80(÷4) → 游戏里 2 倍放大绘制，并减去 ANCHOR。
func blade_socket_offsets() -> Array:
	if _skeleton == null or _weapon == null or _camera == null:
		return [Vector2.ZERO, Vector2.ZERO]
	var xf: Transform3D = _skeleton.global_transform * _skeleton.get_bone_global_pose(_hand) * _weapon.transform
	var hilt_screen: Vector2 = _camera.unproject_position(xf * BLADE_HILT_LOCAL)
	var tip_screen: Vector2 = _camera.unproject_position(xf * BLADE_TIP_LOCAL)
	var k: float = SIZE.x / float(_model_view.size.x)
	return [hilt_screen * k - ANCHOR, tip_screen * k - ANCHOR]

## 沿真实挥砍动画在 [t0, t1]（当前剪辑的动画时间，秒）之间逐点采真实双插槽：
## 每帧在上一帧姿态与当前帧姿态之间按 1/4 动画帧细分采样（最多 32 个），返回 Vector4(hilt.xy, tip.xy)。
## 采样完恢复当前渲染姿态，不影响本帧画面。
func sample_blade_arc(t0: float, t1: float) -> Array:
	if _animation == null or _skeleton == null or _weapon == null or _camera == null or _clip == &"":
		return []
	var length: float = _animation.get_animation(_clip).length
	var a: float = clampf(t0, 0.0, length)
	var b: float = clampf(t1, 0.0, length)
	if b <= a + 0.00005:
		var offs0: Array = blade_socket_offsets()
		return [Vector4(offs0[0].x, offs0[0].y, offs0[1].x, offs0[1].y)]
	var steps: int = clampi(int(ceil((b - a) * ACTION_RATE * 4.0)), 1, 32)
	var out: Array = []
	for i in range(steps + 1):
		var t: float = lerpf(a, b, float(i) / float(steps))
		_animation.seek(t, true)
		var offs: Array = blade_socket_offsets()
		out.append(Vector4(offs[0].x, offs[0].y, offs[1].x, offs[1].y))
	_animation.seek(_pose_time, true)
	return out
