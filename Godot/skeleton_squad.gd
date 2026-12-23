class_name SkeletonSquad
extends Node2D
## 骷髅兵的实时像素化：所有骷髅共用一个 3D 视口和一个像素视口，每只占一个 64×64 格。
## 新武器 = GLB 里多一个绑在 handslot 上的网格，按 enemies.json 的 weapons 显示。

const Data = preload("res://data_registry.gd")
const Run = preload("res://run.gd")
const MODEL := preload("res://assets/skeleton/skeleton_soldier.glb")
const PIXEL_SHADER := preload("res://skeleton_pixel.gdshader")
const FLAT_SHADER := preload("res://skeleton_flat.gdshader")
const INK_SHADER := preload("res://skeleton_ink.gdshader")
const CELL := 64
const RATIO := 4
const COLUMNS := 4
## 一格对应的世界尺寸（模型单位）；骷髅高约 1.9，落在约 30 个像素块里，和主角同密度
const CELL_UNITS := 4.0
## 骷髅比主角高半头，肋骨、牙齿、盾沿才能各占到完整像素
const MODEL_SCALE := 1.12
## 脚底在格子里的位置（像素块）
const FOOT := Vector2(32, 47)
## 一个像素块在战场上占 2 个单位，与主角相同
const PIXEL_SCALE := 2.0
const WEAPON_NODES := ["sword", "shield"]
const BLEND := 0.12
## 动作每秒换几格（2D 序列帧的节奏，也减少像素闪动）；0 = 每帧连续播放
const POSE_FPS := 12.0
## 劈砍动作里「举到最高」和「砍到底」的时间点（秒）
const CHOP_RAISED := 0.52
const CHOP_LANDED := 0.72

class Slot:
	var root: Node3D
	var player: AnimationPlayer
	var enemy: Run.Enemy
	var clip := &""
	var yaw := 0.0
	var frames := 0
	var clock := 0.0
	var beat := &""

var pose_fps := POSE_FPS
var _slots: Array[Slot] = []
var _by_enemy: Dictionary = {}
var _model_view: SubViewport
var _pixel_view: SubViewport
var _camera: Camera3D
var _rect: ColorRect
var _rows := 0
var _materials: Dictionary = {}
var _ink: ShaderMaterial
var _warming := false

func _ready() -> void:
	_model_view = _make_view()
	_model_view.own_world_3d = true
	_pixel_view = _make_view()
	_camera = Camera3D.new()
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.look_at_from_position(Vector3(0.0, 0.90, 4.24) * 4.0, Vector3.ZERO)
	_camera.far = 60.0
	_model_view.add_child(_camera)
	_rect = ColorRect.new()
	var material := ShaderMaterial.new()
	material.shader = PIXEL_SHADER
	material.set_shader_parameter("model_tex", _model_view.get_texture())
	_rect.material = material
	_pixel_view.add_child(_rect)

func _make_view() -> SubViewport:
	var view := SubViewport.new()
	view.transparent_bg = true
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(view)
	return view

func refresh(run: Run, dt: float) -> void:
	for slot in _slots:
		if slot.enemy != null and not run.enemies.has(slot.enemy):
			_by_enemy.erase(slot.enemy.get_instance_id())
			slot.enemy = null
			slot.root.visible = false
	for enemy in run.enemies:
		if enemy.ai != "soldier":
			continue
		var slot: Slot = _by_enemy.get(enemy.get_instance_id())
		if slot == null:
			slot = _claim(enemy)
		_pose(slot, dt)
	var mode := SubViewport.UPDATE_DISABLED if _by_enemy.is_empty() and not _warming else SubViewport.UPDATE_ALWAYS
	_model_view.render_target_update_mode = mode
	_pixel_view.render_target_update_mode = mode

func _claim(enemy: Run.Enemy) -> Slot:
	var slot: Slot = null
	for free in _slots:
		if free.enemy == null:
			slot = free
			break
	if slot == null:
		slot = _add_slot()
	slot.enemy = enemy
	slot.clip = &""
	slot.beat = &""
	slot.clock = 0.0
	slot.frames = 0
	slot.yaw = _yaw(enemy)
	slot.root.visible = true
	var weapons: Array = Data.enemy(enemy.type).weapons
	for id: String in WEAPON_NODES:
		for node in slot.root.find_children(id, "MeshInstance3D", true, false):
			node.visible = id in weapons
	_by_enemy[enemy.get_instance_id()] = slot
	return slot

func _add_slot() -> Slot:
	var slot := Slot.new()
	slot.root = MODEL.instantiate()
	slot.root.scale = Vector3.ONE * MODEL_SCALE
	_paint(slot.root)
	_model_view.add_child(slot.root)
	slot.player = slot.root.find_children("*", "AnimationPlayer", true, false)[0]
	slot.player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	for clip: StringName in [&"idle", &"walk"]:
		slot.player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	_slots.append(slot)
	_layout()
	return slot

## 出发时调用：建好一个空格子并画几帧，免得第一只骷髅出场时才加载模型、编译着色器
func warm() -> void:
	var slot := _add_slot()
	_warming = true
	_model_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_pixel_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	for i in 3:
		await RenderingServer.frame_post_draw
	_warming = false
	if slot.enemy == null:
		slot.root.visible = false

## 导入的材质换成块面着色；同一材质所有骷髅共用一份，武器另加墨线外壳
func _paint(root: Node3D) -> void:
	if _ink == null:
		_ink = ShaderMaterial.new()
		_ink.shader = INK_SHADER
	for node: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var weapon := WEAPON_NODES.any(func(id: String) -> bool: return String(node.name).begins_with(id))
		for i in node.mesh.get_surface_count():
			var source := node.mesh.surface_get_material(i) as BaseMaterial3D
			if not _materials.has(source):
				var flat := ShaderMaterial.new()
				flat.shader = FLAT_SHADER
				var glow := source.emission_enabled and source.emission.r > 0.5 and source.emission_energy_multiplier > 0.0
				flat.set_shader_parameter("glow", glow)
				if source.albedo_texture != null:
					flat.set_shader_parameter("paint_tex", source.albedo_texture)
				else:
					flat.set_shader_parameter("base", Vector3(1.0, 0.24, 0.12) if glow else Vector3(0.14, 0.09, 0.14))
				if weapon:
					flat.next_pass = _ink
				_materials[source] = flat
			node.set_surface_override_material(i, _materials[source])

## 格子排在相机平面上：正交相机下每格的视角完全相同
func _layout() -> void:
	var rows := ceili(float(_slots.size()) / COLUMNS)
	if rows != _rows:
		_rows = rows
		var cells := Vector2i(COLUMNS, rows) * CELL
		_model_view.size = cells * RATIO
		_pixel_view.size = cells
		_rect.size = Vector2(cells)
		_camera.size = rows * CELL_UNITS
	var unit := CELL_UNITS / CELL
	for i in _slots.size():
		var foot := Vector2(_cell(i) * CELL) + FOOT - Vector2(COLUMNS, _rows) * CELL * 0.5
		_slots[i].root.position = (_camera.basis.x * foot.x - _camera.basis.y * foot.y) * unit

func _cell(index: int) -> Vector2i:
	return Vector2i(index % COLUMNS, index / COLUMNS)

func _yaw(enemy: Run.Enemy) -> float:
	return atan2(enemy.facing.x, enemy.facing.y)

## 当前该演哪一段；变了就要立刻换格
func _beat(enemy: Run.Enemy) -> StringName:
	if enemy.hp <= 0.0:
		return &"death"
	if enemy.phase != 0:
		return [&"windup", &"strike", &"recover"][enemy.phase - 1]
	if enemy.hurt > 0.0:
		return &"hit"
	return &"walk" if enemy.stride > 0.35 else &"idle"

func _pose(slot: Slot, dt: float) -> void:
	var enemy := slot.enemy
	slot.frames += 1
	# 定格：没到下一格就保持姿势；换动作或换攻击阶段立刻换格，反馈不延迟
	if pose_fps > 0.0:
		var beat := _beat(enemy)
		slot.clock += dt
		if beat == slot.beat and slot.clock < 1.0 / pose_fps - 0.001:
			return
		slot.beat = beat
		dt = slot.clock
		slot.clock = 0.0
	slot.yaw = lerp_angle(slot.yaw, _yaw(enemy), 1.0 - exp(-14.0 * dt))
	slot.root.rotation.y = slot.yaw
	if enemy.hp <= 0.0:
		_play(slot, &"death", dt * 1.35)
	elif enemy.phase != 0:
		var melee: Dictionary = Data.enemy(enemy.type).melee
		var length := slot.player.get_animation(&"chop").length
		var at := 0.0
		match enemy.phase:
			1: at = lerpf(0.0, CHOP_RAISED, 1.0 - enemy.phase_time / melee.windup)
			2:
				# 出手很短，直接显示这一格结束时的姿势，剑落下和伤害判定才同步
				var ahead := 1.0 / pose_fps if pose_fps > 0.0 else 0.0
				at = lerpf(CHOP_RAISED, CHOP_LANDED, minf(1.0, 1.0 - (enemy.phase_time - ahead) / melee.strike))
			_: at = lerpf(CHOP_LANDED, length, 1.0 - enemy.phase_time / melee.recover)
		var now := slot.player.current_animation_position if slot.clip == &"chop" else 0.0
		if slot.clip == &"chop" and at < now - 0.2:
			slot.clip = &""
			now = 0.0
		_play(slot, &"chop", maxf(0.0, at - now))
	elif enemy.hurt > 0.0:
		_play(slot, &"hit", dt * 1.6)
	elif enemy.stride > 0.35:
		_play(slot, &"walk", dt * 1.5)
	else:
		_play(slot, &"idle", dt)

func _play(slot: Slot, clip: StringName, step: float) -> void:
	if slot.clip != clip:
		slot.player.play(clip, 0.0 if slot.clip == &"" or pose_fps > 0.0 else BLEND)
		slot.clip = clip
	# 单次动作停在最后一帧之前，避免播完后 current_animation 被清空
	if slot.player.get_animation(clip).loop_mode == Animation.LOOP_NONE:
		step = minf(step, maxf(0.0, slot.player.current_animation_length - 0.01 - slot.player.current_animation_position))
	slot.player.advance(step)

## 在 canvas 上画出这只骷髅；视口还没渲染好时返回 false，由调用方画备用图形
func draw_enemy(canvas: CanvasItem, enemy: Run.Enemy, foot: Vector2, tint: Color) -> bool:
	var slot: Slot = _by_enemy.get(enemy.get_instance_id())
	if slot == null or slot.frames < 3:
		return false
	var source := Rect2(Vector2(_cell(_slots.find(slot)) * CELL), Vector2.ONE * CELL)
	canvas.draw_texture_rect_region(_pixel_view.get_texture(),
		Rect2((foot - FOOT * PIXEL_SCALE).round(), source.size * PIXEL_SCALE), source, tint)
	return true
