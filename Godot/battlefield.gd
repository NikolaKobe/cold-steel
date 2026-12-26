extends Node2D

const Dungeon = preload("res://dungeon.gd")
const Data = preload("res://data_registry.gd")
const Run = preload("res://run.gd")
const ArmedMotion = preload("res://armed_motion.gd")
const SideRun = preload("res://side_run.gd")
const KatanaRig = preload("res://katana_rig.gd")
const CombatFeedback = preload("res://combat_feedback.gd")
const Cavern = preload("res://cavern/cavern.gd")
const ATLAS = preload("res://tilemap/RPG_Fantasy_Starter_Pack.png")
const BLOODSTONE_ROOM = preload("res://assets/bloodstone-room.png")
const BLOODSTONE_PROPS = preload("res://assets/bloodstone-obstacles.png")
const BLOODSTONE_SMALL_PROPS = preload("res://assets/bloodstone-small-obstacles.png")
const PRISON_GATES = preload("res://assets/prison-gates.png")
# 每层一张完整房间底图（含主题装饰），配一套同主题的阻挡物
const ROOM_SETS := [
	[],  # 血石地窟是整图底板，不在随机池里
	[
		preload("res://assets/room-cobweb-0.png"), preload("res://assets/room-cobweb-1.png"), preload("res://assets/room-cobweb-2.png"), preload("res://assets/room-cobweb-3.png"), preload("res://assets/room-cobweb-4.png"), preload("res://assets/room-cobweb-5.png"), preload("res://assets/room-cobweb-6.png"), preload("res://assets/room-cobweb-7.png"), preload("res://assets/room-cobweb-8.png"), preload("res://assets/room-cobweb-9.png")
	],  # room-cobweb
	[
		preload("res://assets/room-ossuary-0.png"), preload("res://assets/room-ossuary-1.png"), preload("res://assets/room-ossuary-2.png"), preload("res://assets/room-ossuary-3.png"), preload("res://assets/room-ossuary-4.png"), preload("res://assets/room-ossuary-5.png"), preload("res://assets/room-ossuary-6.png"), preload("res://assets/room-ossuary-7.png"), preload("res://assets/room-ossuary-8.png"), preload("res://assets/room-ossuary-9.png")
	],  # room-ossuary
	[
		preload("res://assets/room-forge-0.png"), preload("res://assets/room-forge-1.png"), preload("res://assets/room-forge-2.png"), preload("res://assets/room-forge-3.png"), preload("res://assets/room-forge-4.png"), preload("res://assets/room-forge-5.png"), preload("res://assets/room-forge-6.png"), preload("res://assets/room-forge-7.png"), preload("res://assets/room-forge-8.png"), preload("res://assets/room-forge-9.png")
	],  # room-forge
	[
		preload("res://assets/room-silk-0.png"), preload("res://assets/room-silk-1.png"), preload("res://assets/room-silk-2.png"), preload("res://assets/room-silk-3.png"), preload("res://assets/room-silk-4.png"), preload("res://assets/room-silk-5.png"), preload("res://assets/room-silk-6.png"), preload("res://assets/room-silk-7.png"), preload("res://assets/room-silk-8.png"), preload("res://assets/room-silk-9.png")
	],  # room-silk
	[
		preload("res://assets/room-throne-0.png"), preload("res://assets/room-throne-1.png"), preload("res://assets/room-throne-2.png"), preload("res://assets/room-throne-3.png"), preload("res://assets/room-throne-4.png"), preload("res://assets/room-throne-5.png"), preload("res://assets/room-throne-6.png"), preload("res://assets/room-throne-7.png"), preload("res://assets/room-throne-8.png"), preload("res://assets/room-throne-9.png")
	],  # room-throne
	[
		preload("res://assets/room-blade-0.png"), preload("res://assets/room-blade-1.png"), preload("res://assets/room-blade-2.png"), preload("res://assets/room-blade-3.png"), preload("res://assets/room-blade-4.png"), preload("res://assets/room-blade-5.png"), preload("res://assets/room-blade-6.png"), preload("res://assets/room-blade-7.png"), preload("res://assets/room-blade-8.png"), preload("res://assets/room-blade-9.png")
	],  # room-blade
]
const ROOM_PROP := [
	null,
	preload("res://assets/prop-cobweb.png"),
	preload("res://assets/prop-ossuary.png"),
	preload("res://assets/prop-forge.png"),
	preload("res://assets/prop-silk.png"),
	preload("res://assets/prop-throne.png"),
	preload("res://assets/prop-blade.png"),
]
# 各层石墙的砖色
const WALL_TINT := [
	Color("#3a1d22"), Color("#25372e"), Color("#3a332a"), Color("#2b2622"),
	Color("#2f2740"), Color("#1f2740"), Color("#1b222b"),
]
const SWORDSMAN = preload("res://assets/swordsman-qwen-chibi.png")
const SWORDSMAN_WALK = preload("res://assets/swordsman-qwen-chibi-walk.png")
const SWORDSMAN_CELL := 72
const SWORDSMAN_ANCHOR := Vector2(36, 55)
const WALK_FRAME_COUNT := 20
const WALK_DISTANCE_PER_FRAME := 2.0
const WALK_FRAMES_PER_POSE := 5
# 蓄力动画（UAL2 Sword_Dash_RM 蓄力段）：8 个朝向 × 30 帧，每帧 80×80，和 ArmedMotion 的像素视图同一套渲染管线、同一锚点。
# 动作源＝UAL2 Sword_Dash_RM 的 f0~f6（站立→下蹲压低成低弓步，刀抬至肩后上方）连续插值拉长到 30 帧（1.0 秒 @30fps，等价 CHARGE_TIME）。
# 图集按 10 列排帧：第 k 个朝向占 3 行，帧号 = 列 + 行内偏移 × 10。
const CHARGE_BREATH_SHEET = preload("res://assets/swordsman-charge-breath.png")
const CHARGE_BREATH_CELL := 80
const CHARGE_BREATH_COLUMNS := 10
const CHARGE_BREATH_ROWS_PER_DIR := 3
const CHARGE_BREATH_FRAMES := 30
# 蓄满前 30 帧线性走完 1.0 秒（30fps）；蓄满后保持最后一帧的居合架势，直到松手或 1.8s 超时自动放出。
const CHARGE_BREATH_CHARGE_FRAMES := 30
# 释放剑气「突进斩·旋斩」像素动画：8 个朝向 × 40 帧、每帧 80×80（与蓄力图集同一管线/锚点/排帧规则）。
# 动作源＝UAL2 Sword_Dash_RM 的 f7~f46 重定时：原地 360° 水平旋斩 f0~f12（源 5 帧拉伸至 12 帧，0.4s）→ 随挥定姿 f12~f24
# → 起身收招 f24~f39，30fps 播完 1.333 秒；源片 +3.69m 前冲位移已完全去掉，根骨原地不动。
# 剑气波/近身判定在 f7（t≈0.233s）出手；判定结束后动画继续播完，玩家移动 / 闪避 / 再出招 / 受击时中断。
const CHARGE_SLASH_SHEET = preload("res://assets/swordsman-charge-slash.png")
const CHARGE_SLASH_CELL := 80
const CHARGE_SLASH_COLUMNS := 10
const CHARGE_SLASH_ROWS_PER_DIR := 4
const CHARGE_SLASH_FRAMES := 40
const CHARGE_SLASH_FPS := 30.0
# 蓄力气焰已停用（用户要求取消蓄力时的气焰）；素材 res://assets/charge-aura-6f.png 暂留图集里，需要时再启用。
# Sword-hand offsets from the character pivot for idle, four run poses and windup.
const SWORDSMAN_GRIPS := [
	[Vector2(4, -7), Vector2(-2, -7), Vector2(-2, -7), Vector2(4, -9), Vector2(6, -11), Vector2(2, -7)],
	[Vector2(-6, -9), Vector2(-6, -7), Vector2(-6, -9), Vector2(-6, -7), Vector2(-6, -7), Vector2(-8, -7)],
	[Vector2(-14, -9), Vector2(-14, -15), Vector2(-12, -11), Vector2(-14, -9), Vector2(-12, -15), Vector2(-16, -8)],
	[Vector2(4, -9), Vector2(4, -7), Vector2(4, -9), Vector2(4, -7), Vector2(4, -7), Vector2(8, -7)],
	[Vector2(-6, -7), Vector2(0, -7), Vector2(0, -7), Vector2(-6, -9), Vector2(-8, -11), Vector2(-2, -7)],
	[Vector2(-9.5, -7.5), Vector2(-14, -9), Vector2(-18, -15), Vector2(-18, -15), Vector2(-16, -15), Vector2(-9.5, -5.5)],
	# In the first upward run pose, the sleeve hides the hand at its outer edge.
	[Vector2(12, -14), Vector2(12.5, -18.5), Vector2(10.5, -10), Vector2(10.5, -16), Vector2(12.5, -13.5), Vector2(10, -12)],
	[Vector2(9.5, -7.5), Vector2(12, -9), Vector2(16, -15), Vector2(16, -15), Vector2(14, -15), Vector2(9.5, -5.5)],
]
const ATTACK_SHOULDERS := [
	Vector2(5, -18), Vector2(-5, -18), Vector2(-8, -17), Vector2(3, -18),
	Vector2(-5, -18), Vector2(-7, -20), Vector2(8, -22), Vector2(7, -20),
]
const PICKUP_ART := {
	Run.Pickup.CHEST: Vector2i(1, 7), Run.Pickup.REST: Vector2i(5, 3)
}
# 宝物图标用的 3 张灰色像素烟团（48×48，最近邻放大）
const SMOKE_PUFFS: Array[Texture2D] = [
	preload("res://assets/fx/smoke_puff_0.png"),
	preload("res://assets/fx/smoke_puff_1.png"),
	preload("res://assets/fx/smoke_puff_2.png"),
]
# Seedream 灰色像素烟雾动画：4×2 精灵图，每格 96×96，8 帧硬边不透明中性灰，30fps 下各帧持续 tick = [2,4,4,4,4,4,4,4]（共 1.0 秒）
const SMOKE_FX_SHEET := preload("res://assets/fx/smoke_seedream_sheet.png")
const SMOKE_FX_CELL := 96
const SMOKE_FX_COLS := 4
const SMOKE_FX_TICKS: Array[int] = [2, 4, 4, 4, 4, 4, 4, 4]
const SMOKE_FX_DRAW_SIZE := 180.0  # 最大烟团约 157×148 世界像素，与旧程序化烟团覆盖范围一致
const SMOKE_FX_FPS := 30.0
# 小怪蜘蛛八向贴图：8 行（方向 d0..d7 顺时针：右/右下/下/左下/左/左上/上/右上）× 8 帧
# BOSS 卵囊母蛛八向贴图：8 行（方向 d0..d7）× 10 帧 @10fps，输出格 128
const BROOD_SHEET := preload("res://assets/spiders/baked/broodmother_walk_atlas.png")
const BROOD_CELL := 256
const BROOD_FRAMES := 10
const BROOD_FPS := 10.0
const BROOD_ANCHOR := Vector2(128.0, 158.72)
const BROOD_SHADOW_TEX := preload("res://assets/spiders/boss_shadow_soft.png")
# 受击（2 帧 @15fps）与死亡（6 帧 @12fps）八向图集，与 Walk 同行 = 朝向、列 = 帧
const BROOD_HIT_SHEET := preload("res://assets/spiders/baked/broodmother_hit_atlas.png")
const BROOD_DEATH_SHEET := preload("res://assets/spiders/baked/broodmother_death_atlas.png")
const BROOD_WINDUP_SHEET := preload("res://assets/spiders/baked/broodmother_windup_atlas.png")
const BROOD_ATTACK_SHEET := preload("res://assets/spiders/baked/broodmother_attack_atlas.png")
const SPIDER_HIT_FRAMES := 2
const SPIDER_DEATH_FRAMES := 6
const SPIDER_WINDUP_FRAMES := 4
const SPIDER_ATTACK_FRAMES := 6
const SPIDER_HIT_TIME := 2.0 / 15.0
const SPIDER_DEATH_TIME := 6.0 / 12.0
const SPIDER_WINDUP_TIME := 4.0 / 12.0
const SPIDER_ATTACK_TIME := 6.0 / 12.0
# 剑气整体不透明度（恢复 100%）
const WAVE_OPACITY := 1.0
# 剑气刀弧的分段数：绘制与判定共用同一组折线顶点，保证“看到哪里打到哪里”
const WAVE_ARC_STEPS := 12
# 剑气离刃后的渐入时长（秒）
const WAVE_FADE_IN := 0.14
const FLOOR_COLORS := [Color("#201a2d"), Color("#172421"), Color("#27231e"),
	Color("#281c1a"), Color("#18232f"), Color("#211b30"), Color("#151d2b")]
# 每层的铺地节奏（砖宽、砖高），与底图叠在一起形成各自的材质感
const FLOOR_GRID := [
	Vector2(38, 38), Vector2(38, 38), Vector2(76, 76), Vector2(76, 38),
	Vector2(19, 19), Vector2(38, 76), Vector2(38, 38),
]
# 每层的环境色叠加，拉开层与层之间的冷暖差
const ROOM_TINT := [
	Color(0.48, 0.12, 0.14, 0.10),
	Color(0.10, 0.36, 0.26, 0.18),
	Color(0.38, 0.30, 0.16, 0.11),
	Color(0.46, 0.22, 0.08, 0.15),
	Color(0.30, 0.14, 0.42, 0.17),
	Color(0.10, 0.18, 0.48, 0.17),
	Color(0.18, 0.22, 0.26, 0.11),
]

var run: Run
var combat_feedback: CombatFeedback
var font: Font
var background := Node2D.new()
var revision := -1
var open_doors := false
const MAX_MESSAGES := 20
var messages: Array[Dictionary] = []
var katana := KatanaRig.new()
var walk_distance := 0.0
var walking := false
var charge_slash_playing := false
var charge_slash_elapsed := 0.0
var charge_slash_row := 0
var charge_slash_swing_elapsed := -1.0
var player_facing_row := 2
var player_motion_heading := PI / 2.0
var last_facing_swing_direction := 0
var player_travel_heading := PI / 2.0
var player_travel := 0.0
var motion_revision := -1
var side_run_distance := 0.0
var side_run := SideRun.new()
var side_run_view := SubViewport.new()
var side_run_active := false
var armed_motion_enabled := true
var armed_motion: ArmedMotion
# “并列”宝物幻影：第二个 ArmedMotion 回放主角 0.5 秒前的渲染状态（激活期间才显示）
var phantom_motion: ArmedMotion
var phantom_replay_run := Run.ReplayRun.new()
var phantom_visual_history: Array[Dictionary] = []
# 幻影蓄力时与主角共用最新的 30 帧蓄力序列（而不是 ArmedMotion 的旧蓄力姿态）
var phantom_charge_breath := false
var phantom_charge_frame := 0
var phantom_charge_dir := 0
# 幻影整体不透明度系数（在当前显示透明度基础上再降到 50%）
const PHANTOM_OPACITY_SCALE := 0.5
var skeleton_squad: SkeletonSquad
var spiders := SpiderTroop.new()
## 大房间的 HD-2D 场景；单屏房间、无渲染环境下为 null
var cavern: Cavern
var cavern_hold := 0                  ## 主城刚退出时，等它把视口设置还回来再建洞窟
var view_focus := Vector2.ZERO        ## 镜头对准的地图位置
var _view_revision := -1
var _over := Node2D.new()             ## 高物层：半透明地盖在被挡住的角色上
var _over_alpha := 0.0
var _front := ColorRect.new()         ## 洞顶垂挂的前景：盖在角色上、后期之下
var _post := ColorRect.new()          ## 移轴、暗角、色散、颗粒：盖在场景和角色上、界面之下
var _entity_mat := ShaderMaterial.new()
var _base := Transform2D.IDENTITY     ## 当前正在画的东西的透视，见 plant()
const SCREEN_CENTER := Vector2(480, 300)
const OVER_ALPHA := 0.55
const SHADE_FOOT := 5.0               ## 主角脚底在判定圆心下面几像素
var _light := SpiderBaker.light()

func _ready() -> void:
	texture_filter = TEXTURE_FILTER_NEAREST
	background.texture_filter = TEXTURE_FILTER_LINEAR
	background.z_index = -1
	add_child(background)
	background.draw.connect(_draw_room)
	add_child(katana)
	# Rasterize the rig at the source pixel scale, then upscale like the frame atlas.
	side_run_view.size = Vector2i(72, 44)
	side_run_view.transparent_bg = true
	side_run_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(side_run_view)
	side_run.position = Vector2(36, 34)
	side_run_view.add_child(side_run)
	run.notice.connect(_add_message)
	_entity_mat.shader = preload("res://cavern/entities.gdshader")
	spiders.field = self
	add_child(spiders)
	_over.visible = false
	_over.draw.connect(_draw_over)
	add_child(_over)
	_front.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_front.visible = false
	var front_mat := ShaderMaterial.new()
	front_mat.shader = preload("res://cavern/front.gdshader")
	_front.material = front_mat
	add_child(_front)
	_post.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_post.visible = false
	var post_mat := ShaderMaterial.new()
	post_mat.shader = preload("res://shaders/hub_tilt_shift.gdshader")
	_post.material = post_mat
	add_child(_post)

# ---------------------------------------------------------------- HD-2D 大房间

## 场景该在就建、不该在就拆；换房间时重建并把镜头直接对到玩家身上
func _sync_cavern(dt: float) -> void:
	var wanted: bool = visible and run.dungeon.layout != null and run.mode != Run.Mode.TITLE \
		and DisplayServer.get_name() != "headless" and Engine.get_process_frames() > cavern_hold
	if not wanted:
		drop_cavern()
		return
	if cavern == null:
		cavern = Cavern.new()
		add_child(cavern)
		_view_revision = -1
		run.fixture_hit.connect(cavern.hit_fixture)
		(_front.material as ShaderMaterial).set_shader_parameter("front", cavern.front_view.get_texture())
		for mat: ShaderMaterial in [_entity_mat, spiders.over.material]:
			mat.set_shader_parameter("cover_tex", cavern.over_view.get_texture())
		_front.visible = true
		material = _entity_mat
		katana.use_parent_material = true
		background.visible = false
		var post: Dictionary = cavern.look.post
		for key: String in post:
			if not key.begins_with("_") and key != "canvas_radius_px":
				(_post.material as ShaderMaterial).set_shader_parameter(key, post[key])
		if cavern.fplus:                     # 场景已有相机景深，这里只补画布上的角色
			(_post.material as ShaderMaterial).set_shader_parameter("max_radius_px", post.canvas_radius_px)
		_post.visible = true
	var goal := cavern.camera_goal(run.player.pos, run.dungeon.bounds(), get_viewport_rect().size)
	if _view_revision != run.room_revision:
		_view_revision = run.room_revision
		cavern.build(run.dungeon)
		view_focus = goal
	view_focus = view_focus.lerp(goal, 1.0 - exp(-float(cavern.look.camera.follow) * dt))
	cavern.update(dt, run.dungeon.door_open, run.player.pos)
	var bodies := []
	if run.player.hp > 0.0 and run.player.stealth_time <= 0.0:
		bodies.append([run.player.pos, 9.0, 0.0])          # 高 0：影子由画布上的真投影画，这里只拨草、踩水
	for enemy in run.enemies:
		if enemy.hp > 0.0:
			bodies.append([enemy.pos + Vector2(0, enemy.radius * 0.3), enemy.radius, 0.0 if enemy.ai == "spider" else 1.5 if enemy.ai == "soldier" else enemy.radius / Dungeon.TILE_SIZE * 1.5])
	cavern.update_shades(bodies)

func drop_cavern() -> void:
	if cavern == null:
		return
	remove_child(cavern)                 # 立刻离开场景树：环境、镜头和视口设置当场还回去
	cavern.queue_free()
	cavern = null
	material = null
	_base = Transform2D.IDENTITY
	katana.base = _base
	katana.use_parent_material = false
	background.visible = true
	_over.visible = false
	_post.visible = false
	_front.visible = false
	_over_alpha = 0.0
	position = Vector2.ZERO

## 由 Main 每帧调用：shake 为打击震动。之后 3D 镜头按画布的实际位置对齐
func place(shake: Vector2) -> void:
	position = shake
	if cavern == null:
		return
	position += (SCREEN_CENTER - view_focus)
	cavern.aim_camera(SCREEN_CENTER - position)
	var origin: Vector2 = get_parent().get_global_transform().origin if get_parent() is CanvasItem else Vector2.ZERO
	_entity_mat.set_shader_parameter("depth", cavern.stretch * 0.8)
	_entity_mat.set_shader_parameter("ambient", _rgb(Color(cavern.look.entity_ambient)))
	var spots := PackedVector4Array()
	var colors := PackedVector4Array()
	for light in cavern.entity_lights(view_focus):
		var at: Vector2 = to_screen(light.at) + origin
		spots.append(Vector4(at.x, at.y, light.radius * _near(light.at), light.energy))
		var c: Color = light.color
		colors.append(Vector4(c.r, c.g, c.b, 1.0))
	_entity_mat.set_shader_parameter("light_count", spots.size())
	spots.resize(Cavern.MAX_ENTITY_LIGHTS)
	colors.resize(Cavern.MAX_ENTITY_LIGHTS)
	_entity_mat.set_shader_parameter("lights", spots)
	_entity_mat.set_shader_parameter("light_colors", colors)
	_refresh_over()
	_post.size = get_viewport_rect().size
	_post.position = -(origin + position)
	_front.size = _post.size
	_front.position = _post.position
	# 清晰带跟着主角走：镜头停在房间边上时，主角也不会虚
	(_post.material as ShaderMaterial).set_shader_parameter("focus_center", clampf((to_screen(run.player.pos).y + origin.y - 20.0) / _post.size.y, 0.0, 1.0))

static func _rgb(c: Color) -> Vector3:
	return Vector3(c.r, c.g, c.b)

## 屏幕上的一点（Main 的局部坐标）→ 地图像素；与 to_screen 互逆
func to_map(at: Vector2) -> Vector2:
	if cavern == null:
		return at
	var q := at - SCREEN_CENTER
	var far := cavern.distance_px()
	var y := q.y * far / maxf(1.0, far + q.y * cavern.slope())
	return Vector2(q.x * (far - y * cavern.slope()) / far, y) + SCREEN_CENTER - position

## 地图像素 → 屏幕（Main 的局部坐标）
func to_screen(at: Vector2) -> Vector2:
	if cavern == null:
		return at
	return SCREEN_CENTER + (at + position - SCREEN_CENTER) * _near(at)

## 这个位置的东西在画面上放大几倍：离镜头越近越大
func _near(at: Vector2) -> float:
	var far := cavern.distance_px()
	return far / maxf(1.0, far - (at.y + position.y - SCREEN_CENTER.y) * cavern.slope())

## 接下来画的东西站在 foot（地图像素）：整体移到透视后的位置、按远近缩放，自身不变形
func plant(foot: Vector2) -> void:
	if cavern == null:
		return
	var k := _near(foot)
	_base = Transform2D(0.0, Vector2(k, k), 0.0, to_screen(foot) - position - foot * k)
	katana.base = _base
	draw_set_transform_matrix(_base)

## 角色内部的局部变换，叠在 plant 之上
func _local(at := Vector2.ZERO, angle := 0.0, grow := Vector2.ONE) -> void:
	draw_set_transform_matrix(_base * Transform2D(angle, grow, 0.0, at))

func _refresh_over() -> void:
	var others: Array[Vector2] = []
	var masked := []
	for enemy in run.enemies:
		if enemy.ai == "spider":
			masked.append([enemy.pos, spiders.half_width(enemy)])
		else:
			others.append(enemy.pos)
	var active := cavern.update_occluders(run.player.pos, others, masked)
	_over_alpha = move_toward(_over_alpha, OVER_ALPHA if active else 0.0, get_process_delta_time() * 5.0)
	_over.visible = _over_alpha > 0.0
	var view := cavern.over_view
	if not _over.visible and not cavern.any_occluder():
		view.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	var size: Vector2i = get_viewport().size
	if view.size != size:
		view.size = size
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_over.queue_redraw()

func _draw_over() -> void:
	if cavern == null:
		return
	var rect := get_viewport_rect()
	_over.draw_texture_rect(cavern.over_view.get_texture(),
		Rect2(-_over.get_global_transform().origin, rect.size), false, Color(1, 1, 1, _over_alpha))

func update_walk_animation(previous_room_revision: int) -> void:
	if previous_room_revision != run.room_revision:
		player_travel = 0.0
		walk_distance = 0.0
		side_run_distance = 0.0
		walking = false
		player_facing_row = 2
		player_motion_heading = PI / 2.0
		player_travel_heading = player_motion_heading
		last_facing_swing_direction = 0
		phantom_visual_history.clear()
		return
	var displacement := run.movement_delta
	var distance := displacement.length()
	walking = run.mode == Run.Mode.PLAY and distance > 0.01
	var previous_facing := player_facing_row
	if run.swing.active and run.swing.direction != last_facing_swing_direction:
		last_facing_swing_direction = run.swing.direction
		player_motion_heading = run.swing.angle
		player_facing_row = _facing_row(player_motion_heading)
	elif armed_motion_enabled and run.mode == Run.Mode.PLAY and run.player.hp > 0.0 \
		and run.player.dash_time > 0.0 and not run.swing.active:
		player_motion_heading = run.player.dash_dir.angle()
	elif run.mode == Run.Mode.PLAY and not _show_attack_pose() and not run.movement_input.is_zero_approx():
		player_motion_heading = run.movement_input.angle()
		player_facing_row = _facing_row(player_motion_heading)
	if walking:
		player_travel += distance
		player_travel_heading = displacement.angle()
		walk_distance = fposmod(walk_distance + distance, WALK_FRAME_COUNT * WALK_DISTANCE_PER_FRAME)
		if player_facing_row in [0, 4]:
			if previous_facing != player_facing_row:
				side_run_distance = 0.0
			side_run_distance = fposmod(side_run_distance + absf(displacement.x), SideRun.CYCLE_DISTANCE)

func refresh(dt: float) -> void:
	if run.dungeon.rooms.is_empty():
		drop_cavern()
		return
	_sync_cavern(dt)
	if revision != run.room_revision:
		revision = run.room_revision
		messages.clear()
		background.queue_redraw()
	if open_doors != run.dungeon.door_open:
		open_doors = run.dungeon.door_open
		background.queue_redraw()
	for egg: Dungeon.Egg in run.dungeon.rooms[run.dungeon.index].eggs:
		egg.flash = maxf(0.0, egg.flash - dt)
		egg.break_time = maxf(0.0, egg.break_time - dt)
	if run.mode in [Run.Mode.PLAY, Run.Mode.OVER, Run.Mode.WIN]:
		for i in range(messages.size() - 1, -1, -1):
			messages[i].age += dt
			if messages[i].age >= 0.8:
				messages.remove_at(i)
	_update_charge_slash(dt)
	_refresh_armed_motion(dt)
	_refresh_skeletons(dt)
	_refresh_side_run()
	queue_redraw()

func _refresh_armed_motion(dt: float) -> void:
	var player := run.player
	var defeated := player.hp <= 0.0
	var active := armed_motion_enabled and (run.mode == Run.Mode.PLAY or (defeated and run.mode == Run.Mode.OVER)) \
		and (defeated or player.blink <= 0.0)
	if armed_motion == null and active and DisplayServer.get_name() != "headless":
		armed_motion = ArmedMotion.new()
		add_child(armed_motion)
	if armed_motion != null:
		if motion_revision != run.room_revision:
			motion_revision = run.room_revision
			armed_motion.update_pose(false, player_motion_heading, 0.0, false, false, 0.0, Color.WHITE)
		var attack_grip := _attack_grip_at(run.swing_progress()) \
			if active and not defeated and run.swing.active else Vector2.ZERO
		armed_motion.update_pose(active, player_motion_heading, player_travel, walking, player.sprinting,
			dt, run.blade_skin(), run, player_travel_heading, attack_grip)
	_record_phantom_visual_snapshot()
	_refresh_phantom_motion(dt)
	player_travel = 0.0


func _record_phantom_visual_snapshot() -> void:
	if run.mode != Run.Mode.PLAY:
		return
	var p := run.player
	phantom_visual_history.append({
		"t": run.phantom_clock,
		"heading": player_motion_heading,
		"travel": player_travel,
		"walking": walking,
		"sprinting": p.sprinting,
		"skin": run.blade_skin(),
		"travel_heading": player_travel_heading,
		"hp": p.hp,
		"smoke_time": p.smoke_time,
		"smoke_angle": p.smoke_angle,
		"hurt": p.hurt,
		"dash_time": p.dash_time,
		"dash_dir": p.dash_dir,
		"charging": p.charging,
		"charge_time": p.charge_time,
		"blink": p.blink,
		"death_time": p.death_time,
		"branch": p.branch,
		"aim": p.aim,
		"swing_active": run.swing.active,
		"swing_move": run.swing.move,
		"swing_angle": run.swing.angle,
		"swing_direction": run.swing.direction,
		"swing_elapsed": run.swing.elapsed,
		"swing_speed": run.swing.speed,
		"swing_charged": run.swing.charged,
		"swing_progress": run.swing_progress() if run.swing.active else 0.0,
	})
	var cutoff := run.phantom_clock - 1.4
	while phantom_visual_history.size() > 1 and float(phantom_visual_history[0].t) < cutoff:
		phantom_visual_history.pop_front()


func _refresh_phantom_motion(dt: float) -> void:
	var active: bool = armed_motion_enabled and run.mode == Run.Mode.PLAY and run.player.hp > 0.0 \
		and run.phantom_active and not run.phantom_hidden \
		and ((armed_motion != null and armed_motion.ready_to_draw) or phantom_motion != null or DisplayServer.get_name() == "headless")
	if phantom_motion == null and active and DisplayServer.get_name() != "headless":
		phantom_motion = ArmedMotion.new()
		add_child(phantom_motion)
	if not active:
		phantom_charge_breath = false
		if phantom_motion != null:
			phantom_motion.update_pose(false, 0.0, 0.0, false, false, 0.0, Color.WHITE)
		return
	var target_t := run.phantom_clock - run.phantom_delay()
	if run.phantom_start_clock >= 0.0:
		# 刚激活的前 0.5 秒还没有“0.5 秒前”的轨迹：幻影先在生成点保持激活时的姿态，之后开始复读
		target_t = maxf(target_t, run.phantom_start_clock)
	var snap: Dictionary = {}
	for i in range(phantom_visual_history.size() - 1, -1, -1):
		var s: Dictionary = phantom_visual_history[i]
		if float(s.t) <= target_t + 0.0005:
			if target_t - float(s.t) <= 0.14:
				snap = s
			break
	if snap.is_empty() and not phantom_visual_history.is_empty():
		# 刚进房/刚获得宝物的头 0.5 秒：先用最早的快照播待机，等历史攒够再切到精确延迟
		snap = phantom_visual_history[0]
	if snap.is_empty():
		phantom_charge_breath = false
		if phantom_motion != null:
			phantom_motion.update_pose(false, 0.0, 0.0, false, false, 0.0, Color.WHITE)
		return
	var rp: Run.ReplayPlayer = phantom_replay_run.player
	rp.hp = float(snap.hp)
	rp.smoke_time = float(snap.smoke_time)
	rp.smoke_angle = float(snap.smoke_angle)
	rp.hurt = float(snap.hurt)
	rp.dash_time = float(snap.dash_time)
	rp.dash_dir = snap.dash_dir
	rp.charging = bool(snap.charging)
	rp.charge_time = float(snap.charge_time)
	rp.death_time = float(snap.death_time)
	rp.branch = int(snap.branch)
	rp.aim = float(snap.aim)
	rp.sprinting = bool(snap.sprinting)
	var rs: Run.ReplaySwing = phantom_replay_run.swing
	rs.active = bool(snap.swing_active)
	rs.move = int(snap.swing_move)
	rs.angle = float(snap.swing_angle)
	rs.direction = int(snap.swing_direction)
	rs.elapsed = float(snap.swing_elapsed)
	rs.speed = float(snap.swing_speed)
	rs.charged = bool(snap.swing_charged)
	phantom_replay_run.progress = float(snap.swing_progress)
	phantom_replay_run.move_dict = run.move_data(int(snap.swing_move))
	phantom_replay_run.skin = snap.skin
	# 幻影蓄力：与主角 _show_charge_breath() 相同条件，改用最新蓄力图集（站定蓄力时 30 帧线性播完 1 秒，蓄满停在最后一帧）
	phantom_charge_breath = rp.charging and not bool(snap.walking) and rp.hp > 0.0 and rp.hurt <= 0.0 \
		and rp.dash_time <= 0.0 and float(snap.get("blink", 0.0)) <= 0.0 and rp.smoke_time < 0.0
	if phantom_charge_breath:
		var ce := rp.charge_time
		if ce < Run.CHARGE_TIME:
			phantom_charge_frame = clampi(int(ce / Run.CHARGE_TIME * float(CHARGE_BREATH_CHARGE_FRAMES)), 0, CHARGE_BREATH_CHARGE_FRAMES - 1)
		else:
			phantom_charge_frame = CHARGE_BREATH_FRAMES - 1
		phantom_charge_dir = _facing_row(rp.aim)
	if phantom_motion == null:
		return
	phantom_motion.update_pose(true, float(snap.heading), float(snap.travel), bool(snap.walking), bool(snap.sprinting),
		dt, snap.skin, phantom_replay_run, float(snap.travel_heading), Vector2.ZERO)

func _refresh_skeletons(dt: float) -> void:
	if skeleton_squad == null:
		if DisplayServer.get_name() == "headless":
			return
		# 一出发就按刷怪池准备好，不等第一只骷髅出场
		var expected := run.mode == Run.Mode.PLAY \
			and Data.spawn_pool().any(func(type: int) -> bool: return Data.enemy(type).ai == "soldier")
		if not expected and not run.enemies.any(func(enemy: Run.Enemy) -> bool: return enemy.ai == "soldier"):
			return
		skeleton_squad = SkeletonSquad.new()
		add_child(skeleton_squad)
		skeleton_squad.warm()
	skeleton_squad.refresh(run, dt if run.mode == Run.Mode.PLAY else 0.0)

func _refresh_side_run() -> void:
	var active := (armed_motion == null or not armed_motion.ready_to_draw) and walking and run.mode == Run.Mode.PLAY and run.player.hp > 0.0 \
		and run.player.blink <= 0.0 and not _show_attack_pose() and player_facing_row in [0, 4]
	if active != side_run_active:
		side_run_active = active
		if active:
			side_run.visible = true
			side_run_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		else:
			# 关掉前先空渲一帧，否则 SubViewport 会把最后一帧奔跑画面留在屏幕上，看着像残影
			side_run.visible = false
			side_run_view.render_target_update_mode = SubViewport.UPDATE_ONCE
	if active:
		var frame := 1 + floori(side_run_distance / (SideRun.FRAME_DISTANCE * WALK_FRAMES_PER_POSE))
		var grip: Vector2 = SWORDSMAN_GRIPS[player_facing_row][frame]
		if player_facing_row == 4:
			grip.x = -grip.x
		side_run.pose(side_run_distance, grip)

func _draw_room() -> void:
	if run.dungeon.rooms.is_empty():
		return
	var depth: int = run.dungeon.depth
	var theme: int = run.dungeon.theme_at(depth)
	var base: Color = FLOOR_COLORS[theme]
	var tile_size := Vector2.ONE * Dungeon.TILE_SIZE
	var bounds := Rect2(Dungeon.ORIGIN, Vector2(Dungeon.SIZE) * tile_size)
	var room: Dungeon.Room = run.dungeon.rooms[run.dungeon.index]
	var room_art: Texture2D = null
	var room_prop: Texture2D = null
	if theme > 0 and theme < ROOM_SETS.size():
		var art_set: Array = ROOM_SETS[theme]
		if not art_set.is_empty():
			room_art = art_set[clampi(room.variant, 0, art_set.size() - 1)]
		room_prop = ROOM_PROP[theme]
	background.draw_rect(bounds.grow(3), base.lightened(0.20), false, 3)
	if theme == 0:
		background.draw_texture_rect(BLOODSTONE_ROOM, bounds, false)
		_draw_room_kind(room, 0, bounds)
		background.draw_rect(bounds, ROOM_TINT[theme])
		_draw_room_kind(room, theme, bounds)
		for obstacle: Dungeon.Obstacle in room.obstacles:
			var area := obstacle.area
			var prop_size := Vector2(area.size) * tile_size
			var destination := Rect2(Dungeon.ORIGIN + Vector2(area.position) * tile_size, prop_size)
			var atlas := BLOODSTONE_PROPS if area.size.y == 2 else BLOODSTONE_SMALL_PROPS
			var source := Rect2(Vector2(obstacle.variant * prop_size.x * 2, 0), prop_size * 2)
			background.draw_texture_rect_region(atlas, destination, source)
	elif room_art != null:
		# 手绘整图房间：墙体、地面与角落陈设都画在这一张里
		background.draw_texture_rect(room_art, bounds, false)
		# 铺出自己的砖型与材质细节，避免每层只是换了个配色
		background.draw_rect(bounds, ROOM_TINT[theme])
		_draw_room_kind(room, theme, bounds)
		# 地面细节：同主题的小件散落在地砖上
		for cell: Vector2i in room.decor:
			var center := Dungeon.ORIGIN + (Vector2(cell) + Vector2(0.5, 0.5)) * tile_size
			var side := 46.0 + float((cell.x * 3 + cell.y * 5) % 3) * 8.0
			_draw_ground_shadow(center, side * 0.34, side * 0.11, 0.20)
			_draw_theme_prop(room_prop, center, side, 0.0, (cell.x + cell.y) % 2 == 0, 0.52, 0.60)
		# 蛛巢的阻挡物本身就是大蜘蛛卵，交给 _draw_eggs 统一绘制
		if theme != 1:
			for obstacle: Dungeon.Obstacle in room.obstacles:
				var area := obstacle.area
				var center := Dungeon.ORIGIN + (Vector2(area.position) + Vector2(area.size) * 0.5) * tile_size
				var side := float(maxi(area.size.x, area.size.y)) * tile_size.x + 42.0
				var spin := float((area.position.x * 3 + area.position.y) % 2) * PI
				_draw_ground_shadow(center, side * 0.62, side * 0.20, 0.34)
				_draw_theme_prop(room_prop, center, side, spin, (area.position.x * 5 + area.position.y) % 2 == 1, 1.0, 1.0)
		# 四角再压一层极轻的暗场，让视线收到中间
		var shade := Color(0, 0, 0, 0.12)
		background.draw_rect(Rect2(bounds.position, Vector2(bounds.size.x, 26)), shade)
		background.draw_rect(Rect2(Vector2(bounds.position.x, bounds.end.y - 26), Vector2(bounds.size.x, 26)), shade)
	else:
		for y in Dungeon.SIZE.y:
			for x in Dungeon.SIZE.x:
				var cell := Vector2i(x, y)
				var tile := run.dungeon.tile_at(cell)
				var origin := Dungeon.ORIGIN + Vector2(cell) * tile_size
				var rect := Rect2(origin, tile_size)
				var variation := float((x * 13 + y * 17) % 7) * 0.008
				background.draw_rect(rect, base.lightened(variation))
				match tile:
					Dungeon.Tile.WALL:
						background.draw_rect(rect.grow(-1), base.lightened(0.09))
						background.draw_rect(Rect2(origin + Vector2(1, 1), Vector2(36, 5)), base.lightened(0.18))
						background.draw_line(origin + Vector2(2, 33), origin + Vector2(36, 33), base.darkened(0.25), 3)
					_:
						background.draw_rect(rect, base.darkened(0.15), false, 1)
	for side: Vector2i in Dungeon.DIRECTIONS:
		if run.dungeon.neighbor_in(side) < 0:
			continue
		var doorway := run.dungeon.door_bounds(side)
		var state := int(run.dungeon.door_open)
		var source_origin := Vector2(Dungeon.DIRECTIONS.find(side), state) * Dungeon.TILE_SIZE * 4
		background.draw_texture_rect_region(PRISON_GATES, doorway, Rect2(source_origin, doorway.size * 2))

func _draw_room_kind(room: Dungeon.Room, theme: int, bounds: Rect2) -> void:
	var center := bounds.position + bounds.size * 0.5
	match room.kind:
		Dungeon.Kind.BOSS:
			for ring in 3:
				var radius := 104.0 - float(ring) * 15.0
				background.draw_arc(center, radius, 0.0, TAU, 72, Color(0.90, 0.72, 0.34, 0.16), 2.0, true)
			for i in 8:
				var angle := TAU * float(i) / 8.0
				var tip := center + Vector2(cos(angle), sin(angle)) * 118.0
				var side := Vector2(-sin(angle), cos(angle)) * 9.0
				background.draw_line(center + Vector2(cos(angle), sin(angle)) * 96.0, tip, Color(0.90, 0.72, 0.34, 0.20), 2.0)
				background.draw_line(tip, tip + side, Color(0.90, 0.72, 0.34, 0.16), 2.0)
		Dungeon.Kind.TREASURE:
			background.draw_circle(center, 78.0, Color(0.98, 0.86, 0.46, 0.08), true, -1.0, true)
			background.draw_arc(center, 78.0, 0.0, TAU, 48, Color(0.98, 0.86, 0.46, 0.18), 2.0, true)
		Dungeon.Kind.SHOP:
			for row in 3:
				var y := center.y - 52.0 + float(row) * 52.0
				background.draw_line(Vector2(bounds.position.x + 96.0, y), Vector2(bounds.end.x - 96.0, y), Color(0.52, 0.40, 0.26, 0.28), 3.0)
		Dungeon.Kind.REST:
			background.draw_circle(center, 62.0, Color(1.0, 0.62, 0.24, 0.09), true, -1.0, true)
			background.draw_arc(center, 62.0, 0.0, TAU, 48, Color(1.0, 0.70, 0.32, 0.20), 2.0, true)

func _draw_ground_shadow(center: Vector2, half_width: float, half_height: float, alpha: float) -> void:
	var points := PackedVector2Array()
	for i in 24:
		var angle := TAU * float(i) / 24.0
		points.append(center + Vector2(cos(angle) * half_width, sin(angle) * half_height + half_height * 1.05))
	background.draw_colored_polygon(points, Color(0, 0, 0, alpha))

func _draw_theme_prop(tex: Texture2D, center: Vector2, side: float, rotation: float, flip: bool, alpha: float, squash := 1.0) -> void:
	if tex == null:
		return
	var factor := side / float(tex.get_width())
	background.draw_set_transform(center, rotation, Vector2(-factor if flip else factor, factor * squash))
	background.draw_texture(tex, -tex.get_size() * 0.5, Color(1, 1, 1, alpha))
	background.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _draw() -> void:
	if run.dungeon.rooms.is_empty():
		return
	_draw_eggs()
	for pickup: Dictionary in run.dungeon.rooms[run.dungeon.index].pickups:
		plant(pickup.pos)
		_draw_pickup(pickup)
	spiders.draw_marks(self)
	spiders.draw_shades(self)
	plant(run.player.pos)
	_draw_player_shade()
	var ahead: Array[Run.Enemy] = []                    # 站在主角前面的蜘蛛，画在主角之后
	var spread: Array[Run.Enemy] = run.enemies.duplicate()
	spread.sort_custom(func(a: Run.Enemy, b: Run.Enemy) -> bool: return a.pos.y < b.pos.y)
	for enemy in spread:
		if enemy.ai == "spider" and enemy.pos.y > run.player.pos.y:
			ahead.append(enemy)
			continue
		plant(enemy.pos)
		_draw_enemy(enemy)
	for bullet in run.bullets:
		if bullet.life > 0.0 and bullet.shooter == "":
			plant(bullet.pos)
			draw_circle(bullet.pos, 8, Color(bullet.color, 0.20), true, -1, true)
			draw_circle(bullet.pos, 5, bullet.color, true, -1, true)
	for wave in run.waves:
		plant(wave.pos)
		_draw_wave(wave)
	plant(run.phantom_pos)
	_draw_phantom()
	plant(run.player.afterimage_pos if run.player.blink > 0.0 and run.player.hp > 0.0 else run.player.pos)
	_draw_player()
	for enemy in ahead:
		plant(enemy.pos)
		_draw_enemy(enemy)
	plant(run.smoke_fx_pos)
	_draw_smoke_fx()
	plant(run.player.pos)
	_draw_branch_fx()
	if run.player.charging:
		_draw_charge_bar()
	combat_feedback.draw_impacts(self)
	for message in messages:
		var color := Color(message.color, 1.0 - message.age / 0.8)
		plant(message.pos)
		var position: Vector2 = message.pos - Vector2(0, 22 + message.age * 30)
		_caption(message.text, position, color, 16)

func _wave_metrics(wave: Run.Shot, pos_override: Variant = null) -> Dictionary:
	# 剑气绘制与命中判定共用的几何参数：改这里两边一起变，避免视觉和判定脱节
	var speed := wave.velocity.length()
	if speed < 1.0:
		return {}
	var dir := wave.velocity / speed
	var age := 1.0 - clampf(wave.life / maxf(wave.max_life, 0.001), 0.0, 1.0)
	var grow := lerpf(0.72, 1.0, ease(clampf(age * 2.6, 0.0, 1.0), 0.4))
	var radius := 44.0 * grow * wave.width
	var span := 1.12 + 0.10 * grow
	var girth := clampf(0.80 + 0.20 * wave.width, 0.8, 1.5)
	var thickness := 19.0 * girth
	var pos: Vector2 = wave.pos
	if pos_override != null:
		pos = pos_override
	var center := pos - dir * radius * 0.84
	return {
		"speed": speed,
		"dir": dir,
		"angle": dir.angle(),
		"age": age,
		"fade_in": smoothstep(0.0, WAVE_FADE_IN, age),
		"radius": radius,
		"span": span,
		"girth": girth,
		"thickness": thickness,
		"center": center,
	}


func _draw_wave(wave: Run.Shot) -> void:
	var m := _wave_metrics(wave)
	if m.is_empty():
		return
	var age: float = m.age
	var fade := clampf(wave.life / 0.32, 0.0, 1.0) * float(m.fade_in) * WAVE_OPACITY
	if fade <= 0.01:
		return
	var blood: bool = run.player.branch != 0
	var tint: Color = wave.color if blood else wave.color.lerp(Color("#2aa8ff"), 0.78)
	var dir: Vector2 = m.dir
	var side := dir.orthogonal()
	var angle: float = m.angle
	var radius: float = m.radius
	var span: float = m.span
	var thickness: float = m.thickness
	var center: Vector2 = m.center
	# 外层柔光：加色感靠低透明度亮色叠出来，不画硬描边
	_blade_petal(center, radius + 5.0, angle, span * 1.04, tint, fade * 0.15, thickness * 1.85, 0.30)
	_blade_petal(center, radius + 2.0, angle, span * 1.01, tint, fade * 0.22, thickness * 1.35, 0.42)
	# 主弧后方的两道断续残弧：不参与判定，只做甩尾和层次
	_blade_petal(center - dir * 13.0 + side * 2.0, radius * 0.86, angle + 0.035,
		span * 0.68, tint, fade * 0.25, thickness * 0.48, 0.50)
	_blade_petal(center - dir * 24.0 - side * 3.0, radius * 0.67, angle - 0.04,
		span * 0.52, tint, fade * 0.17, thickness * 0.34, 0.55)
	# 主体：电光蓝刀弧，内缘深、外缘亮
	_blade_petal(center, radius, angle, span, tint, fade * 0.92, thickness, 0.16)
	# 高亮刀芯：贴着外缘的一道窄白亮弧，对应判定区域的最前缘
	_blade_petal(center, radius - 0.5, angle, span * 0.90, tint.lerp(Color.WHITE, 0.48),
		fade * 0.86, thickness * 0.38, 0.72)
	# 脱离刀弧的碎光：每颗有独立生命周期，边外飘边淡出
	for i in 5:
		var cyc := fposmod(age * 1.55 + float(i) * 0.19, 1.0)
		var t := -span * 0.88 + 1.76 * span * float(i) / 4.0
		var out := radius + 2.0 + cyc * 24.0
		var dot := center + Vector2.from_angle(angle + t) * out - dir * (cyc * 6.0)
		var a := sin(PI * cyc) * fade * 0.62
		if a > 0.03:
			draw_circle(dot, 1.2 + 0.8 * sin(PI * cyc), Color(1.0, 1.0, 1.0, a), true, -1.0, true)
	# 出鞘瞬间的柔边爆点
	if age < 0.12:
		var burst := center + dir * radius
		var strength := 1.0 - age / 0.12
		draw_circle(burst, 7.0 * strength + 3.0, Color(tint, 0.28 * strength * WAVE_OPACITY), true, -1.0, true)
		draw_circle(burst, 3.0 * strength + 1.0, Color(1.0, 1.0, 1.0, 0.72 * strength * WAVE_OPACITY), true, -1.0, true)


func _blade_petal(center: Vector2, radius: float, angle: float, span: float,
		tint: Color, strength: float, thickness: float, ridge_light := 0.45) -> void:
	# 沿弧拆成三层三角带：内缘透明 → 亮脊 → 外缘透明，两侧边缘羽化收尖
	var inner := PackedVector2Array()
	var ridge := PackedVector2Array()
	var outer := PackedVector2Array()
	var shade := PackedFloat32Array()
	for i in WAVE_ARC_STEPS + 1:
		var k := float(i) / float(WAVE_ARC_STEPS)
		var t := -span + 2.0 * span * k
		var taper := sin(PI * k)
		var axis := Vector2.from_angle(angle + t)
		var half := thickness * taper * 0.5
		inner.append(center + axis * (radius - half * 2.0))
		ridge.append(center + axis * (radius - half))
		outer.append(center + axis * radius)
		shade.append(0.28 + 0.72 * sin(PI * k))
	var core := tint.lightened(ridge_light)
	var clear_in := Color(tint, 0.0)
	var clear_out := Color(tint, 0.0)
	for i in WAVE_ARC_STEPS:
		var a0 := strength * shade[i]
		var a1 := strength * shade[i + 1]
		var r0 := Color(core, a0)
		var r1 := Color(core, a1)
		# 内侧斜面：透明内缘 → 亮脊
		_draw_grad_tri(inner[i], ridge[i], ridge[i + 1], clear_in, r0, r1)
		_draw_grad_tri(inner[i], ridge[i + 1], inner[i + 1], clear_in, r1, clear_in)
		# 外侧斜面：亮脊 → 透明外缘
		_draw_grad_tri(ridge[i], outer[i], outer[i + 1], r0, clear_out, clear_out)
		_draw_grad_tri(ridge[i], outer[i + 1], ridge[i + 1], r0, clear_out, r1)


func _draw_grad_tri(a: Vector2, b: Vector2, c: Vector2, ca: Color, cb: Color, cc: Color) -> void:
	draw_primitive(PackedVector2Array([a, b, c]),
		PackedColorArray([ca, cb, cc]),
		PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]))


func _draw_charge_bar() -> void:
	# 蓄力条：画在人物脚下（影子和血怒条的位置），按住蓄力就出现，按 charge_time / CHARGE_TIME 填充，
	# 蓄满变白并加一圈呼吸白框提示可以松手；魔族蓄满转血怒后条子换成红色血怒条，位置不变。
	var player := run.player
	if player.hp <= 0.0:
		return
	var pos := player.pos.round()
	var ratio := clampf(player.charge_time / Run.CHARGE_TIME, 0.0, 1.0)
	var bar := Rect2(pos + Vector2(-18.0, 15.0), Vector2(36.0, 5.0))
	draw_rect(bar.grow(2.0), Color(0.03, 0.04, 0.07, 0.84))
	draw_rect(bar, Color(0.14, 0.20, 0.26, 0.92))
	var filled := bar
	filled.size.x = bar.size.x * ratio
	if filled.size.x > 0.0:
		var tint := Color("#7fe7ff")
		draw_rect(filled, tint.lerp(Color.WHITE, ratio * 0.75))
	if ratio >= 0.999:
		var pulse := 0.5 + 0.5 * sin(run.time * 14.0)
		draw_rect(bar.grow(3.0), Color(1.0, 1.0, 1.0, 0.45 + 0.40 * pulse), false, 1.5)

func _show_charge_breath() -> bool:
	# 蓄力时站定，画 30 帧「起势→居合架势」像素动画（蓄力时不能移动，原来边走边蓄的步法已用不到）
	var player := run.player
	return player.charging and not walking and player.hp > 0.0 and player.hurt <= 0.0 \
		and player.blink <= 0.0 and player.dash_time <= 0.0

func _charge_breath_frame() -> int:
	# 蓄满前：0 → 29 帧（共 30 帧）线性走完整个蓄力时长（0~1.0 秒，30fps）
	# 蓄满后：停在最后一帧的居合架势，一直按住就保持到 1.8s 超时
	var e := run.player.charge_time
	if e < Run.CHARGE_TIME:
		return clampi(int(e / Run.CHARGE_TIME * float(CHARGE_BREATH_CHARGE_FRAMES)), 0, CHARGE_BREATH_CHARGE_FRAMES - 1)
	return CHARGE_BREATH_FRAMES - 1

func _draw_charge_breath(pos: Vector2) -> void:
	var frame := _charge_breath_frame()
	var direction := _facing_row(run.player.aim)
	var column := frame % CHARGE_BREATH_COLUMNS
	var row := direction * CHARGE_BREATH_ROWS_PER_DIR + floori(frame / float(CHARGE_BREATH_COLUMNS))
	draw_texture_rect_region(CHARGE_BREATH_SHEET,
		Rect2(pos.round() - ArmedMotion.ANCHOR, ArmedMotion.SIZE),
		Rect2(column * CHARGE_BREATH_CELL, row * CHARGE_BREATH_CELL, CHARGE_BREATH_CELL, CHARGE_BREATH_CELL),
		_player_tint())

func _update_charge_slash(dt: float) -> void:
	# 蓄力剑气「突进斩·旋斩」释放动画计时：满蓄剑气起手时开始，30fps 播 40 帧（1.333 秒）。
	# 剑气判定（swing，0.52 秒）结束后动画继续播完；期间玩家移动 / 冲刺 / 再出招 / 蓄力 / 受击 / 死亡都会中断收尾。
	var player := run.player
	var swing := run.swing
	var now_swing := swing.active and swing.move == Data.move_index("wave") and swing.charged and player.hp > 0.0
	if now_swing:
		if not charge_slash_playing or swing.elapsed < charge_slash_swing_elapsed:
			charge_slash_playing = true
			charge_slash_elapsed = 0.0
			charge_slash_row = _facing_row(swing.angle)
		charge_slash_swing_elapsed = swing.elapsed
		charge_slash_elapsed += dt
		return
	if not charge_slash_playing:
		return
	var interrupted := player.hp <= 0.0 or player.hurt > 0.0 or player.dash_time > 0.0 \
		or swing.active or player.charging or walking or player.blink > 0.0 or player.smoke_time >= 0.0
	if interrupted or charge_slash_elapsed >= float(CHARGE_SLASH_FRAMES) / CHARGE_SLASH_FPS:
		charge_slash_playing = false
		charge_slash_swing_elapsed = -1.0
		return
	charge_slash_elapsed += dt

func _show_charge_slash() -> bool:
	# 满蓄剑气松手后的全套「突进斩·旋斩」释放动画（只替换蓄力剑气的挥砍，其它招式仍用 ArmedMotion 的三维像素视图）
	return charge_slash_playing

func _charge_slash_frame() -> int:
	return clampi(int(charge_slash_elapsed * CHARGE_SLASH_FPS), 0, CHARGE_SLASH_FRAMES - 1)

func _draw_charge_slash(pos: Vector2) -> void:
	var frame := _charge_slash_frame()
	var direction := charge_slash_row
	var column := frame % CHARGE_SLASH_COLUMNS
	var row := direction * CHARGE_SLASH_ROWS_PER_DIR + floori(frame / float(CHARGE_SLASH_COLUMNS))
	draw_texture_rect_region(CHARGE_SLASH_SHEET,
		Rect2(pos.round() - ArmedMotion.ANCHOR, ArmedMotion.SIZE),
		Rect2(column * CHARGE_SLASH_CELL, row * CHARGE_SLASH_CELL, CHARGE_SLASH_CELL, CHARGE_SLASH_CELL),
		_player_tint())

func _draw_branch_fx() -> void:
	var player := run.player
	if player.hp <= 0.0 or player.branch == 0:
		return
	var pos := player.pos
	# 隐身期间血脉光效随本体一起压到 20%，避免把透明的主角“照亮”
	var ghost := run.smoke_opacity() if player.stealth_time > 0.0 else 1.0
	var aura: Color = Color("#f2d489") if player.branch == Run.BRANCH_DRAGON else Color("#e8645c")
	var breath := 0.55 + 0.45 * sin(run.time * 3.4)
	draw_circle(pos + Vector2(0, -4), 15.0 + 9.0 * player.blade_glow,
		Color(aura.r, aura.g, aura.b, (0.05 + 0.13 * player.blade_glow) * breath * ghost), true, -1.0, true)
	if player.eye_glow > 0.02:
		var look := Vector2.from_angle(player.aim)
		var across := look.orthogonal()
		var eye_center := pos + look * 4.0 + Vector2(0, -8)
		var eye_alpha := (0.35 + 0.6 * player.eye_glow) * ghost
		for sgn: float in [-1.0, 1.0]:
			var eye: Vector2 = eye_center + across * 3.0 * sgn
			draw_circle(eye, 6.0, Color(1.0, 0.20, 0.16, 0.22 * eye_alpha), true, -1.0, true)
			draw_circle(eye, 2.2, Color(1.0, 0.42, 0.32, eye_alpha), true, -1.0, true)
	# 血怒剩余时间：脚下一条细条
	if player.buff_time > 0.0:
		var bar_w := 34.0
		var frac := clampf(player.buff_time / maxf(1.0, player.buff_max), 0.0, 1.0)
		var bar := Rect2(pos + Vector2(-bar_w * 0.5, 15), Vector2(bar_w, 4))
		draw_rect(bar, Color(0.06, 0.05, 0.07, 0.72))
		draw_rect(Rect2(bar.position, Vector2(bar_w * frac, 4)), Color(0.95, 0.36, 0.30, 0.92))
		draw_rect(bar, Color(0.95, 0.42, 0.36, 0.35), false, 1.0)
	# 闪避斩砍到人：拖一道带月牙的刀痕，落点爆一下
	if player.slash_time > 0.0:
		var t: float = clampf(player.slash_time / 0.34, 0.0, 1.0)
		var dir: Vector2 = (player.slash_to - player.slash_from).normalized()
		var perp := dir.orthogonal()
		# 从消失点一直拉到落点，起点不再缩进
		var head := player.slash_from
		var tail := player.slash_to + dir * 8.0
		var grow := 1.0 - t
		# 纺锤形刀痕：两头收尖、中段最宽，比平行线像挥出来的
		var waist := head.lerp(tail, 0.5)
		var bulge := 9.0 + minf(0.10 * head.distance_to(tail), 14.0) * (0.55 + 0.45 * t)
		var husk := PackedVector2Array([
			head + perp * 1.0, waist + perp * bulge, tail + perp * 0.4,
			waist - perp * bulge, head - perp * 1.0])
		draw_colored_polygon(husk, Color(0.86, 0.20, 0.18, 0.40 * t))
		var core := PackedVector2Array([
			head + perp * 0.5, waist + perp * bulge * 0.40, tail,
			waist - perp * bulge * 0.40, head - perp * 0.5])
		draw_colored_polygon(core, Color(1.0, 0.38, 0.30, 0.58 * t))
		draw_line(head, tail, Color(1.0, 0.52, 0.40, 0.92 * t), 2.6, true)
		# 起始点也点一下，明确这道痕是从哪儿拉过来的
		draw_arc(head, 6.0 + 10.0 * grow, 0.0, TAU, 16, Color(1.0, 0.34, 0.26, 0.48 * t), 2.4, true)
		# 落点：十字爆闪 + 向外扩散的环
		draw_line(player.slash_to - perp * (26.0 + 34.0 * grow),
			player.slash_to + perp * (26.0 + 34.0 * grow),
			Color(1.0, 0.46, 0.36, 0.72 * t), 3.4 * t + 1.0, true)
		draw_arc(player.slash_to, 9.0 + 34.0 * grow, 0.0, TAU, 26,
			Color(1.0, 0.42, 0.32, 0.58 * t), 3.6, true)
		draw_arc(player.slash_to, 4.0 + 16.0 * grow, 0.0, TAU, 20,
			Color(1.0, 0.66, 0.52, 0.78 * t), 2.0, true)
	# 刀光跟着血脉变色：龙族偏金，魔族偏猩红，等级越高越浓
	# The 3D sword uses the tinted primary trail for both bloodlines.
	if run.swing.active and (armed_motion == null or not armed_motion.ready_to_draw):
		var p: float = run.swing_progress()
		if p > 0.10 and p < 0.55:
			var tint: Color = Color("#f2d489") if player.branch == Run.BRANCH_DRAGON else Color("#ee5b4e")
			var strength := (1.0 - smoothstep(0.30, 0.55, p)) * (0.34 + 0.46 * player.blade_glow)
			var aim: float = run.swing.angle
			var swept := lerpf(-0.85, 0.85, clampf((p - 0.10) / 0.40, 0.0, 1.0))
			draw_arc(pos + Vector2(0, -2), 40.0, aim + swept - 0.62, aim + swept + 0.30, 16,
				Color(tint.r, tint.g, tint.b, strength * 0.80), 6.5, true)
			draw_arc(pos + Vector2(0, -2), 33.0, aim + swept - 0.50, aim + swept + 0.22, 14,
				Color(tint.r, tint.g, tint.b, strength * 0.55).lightened(0.22), 2.6, true)

func _draw_phantom() -> void:
	# “并列”宝物的幻影：青蓝色半透明复读体（本体是高亮青蓝刀光 + 0.5 秒前动作/位置的 第 2 个 ArmedMotion）
	# 不透明度：所有幻影元素的 alpha 在当前基础上再乘 PHANTOM_OPACITY_SCALE（降低 50%）
	if not run.phantom_active or run.phantom_hidden or run.player.hp <= 0.0 or run.mode != Run.Mode.PLAY:
		return
	var pos := run.phantom_pos
	var op := PHANTOM_OPACITY_SCALE
	var breathe := 0.88 + 0.12 * sin(run.time * 6.5)
	var pulse: float = clampf(run.phantom_pulse, 0.0, 1.0)
	draw_ellipse_shadow(pos + Vector2(0, 3), 13.0, 0.30 * op)
	# 脚下青蓝光环 + 身体外发光
	draw_circle(pos + Vector2(0, -9), 27.0 + 5.0 * pulse, Color(0.32, 0.76, 1.0, (0.075 * breathe + 0.06 * pulse) * op), true, -1.0, true)
	draw_arc(pos + Vector2(0, 2), 16.5, 0.0, TAU, 28, Color(0.46, 0.86, 1.0, (0.26 + 0.22 * pulse) * op), 1.8, true)
	draw_arc(pos + Vector2(0, 2), 21.0 + 2.0 * pulse, 0.0, TAU, 28, Color(0.62, 0.94, 1.0, 0.13 * breathe * op), 1.2, true)
	# 幻影完成自己的「影袭」后留下的青色斩痕（从消失点拉到落点）
	if run.phantom_slash_time > 0.0:
		var st: float = clampf(run.phantom_slash_time / 0.34, 0.0, 1.0)
		var sdir: Vector2 = (run.phantom_slash_to - run.phantom_slash_from).normalized()
		var sperp := sdir.orthogonal()
		var shead := run.phantom_slash_from
		var stail := run.phantom_slash_to + sdir * 8.0
		var swaist := shead.lerp(stail, 0.5)
		var sbulge := 9.0 + minf(0.10 * shead.distance_to(stail), 14.0) * (0.55 + 0.45 * st)
		draw_colored_polygon(PackedVector2Array([
			shead + sperp * 1.0, swaist + sperp * sbulge, stail + sperp * 0.4,
			swaist - sperp * sbulge, shead - sperp * 1.0]), Color(0.25, 0.75, 1.0, 0.42 * st * op))
		draw_colored_polygon(PackedVector2Array([
			shead + sperp * 0.5, swaist + sperp * sbulge * 0.40, stail,
			swaist - sperp * sbulge * 0.40, shead - sperp * 0.5]), Color(0.62, 0.94, 1.0, 0.62 * st * op))
	# 幻影自己的青色刀光（动作与主角 0.5 秒前完全同步）
	var gp: float = run.phantom_progress
	if run.phantom_swing.active and gp > 0.10 and gp < 0.62 and phantom_motion != null and phantom_motion.ready_to_draw:
		katana.draw_smear(self, run.phantom_swing.move, run.phantom_swing.angle,
			0.0 if run.phantom_swing.direction < 0 else 1.0, gp,
			Color(0.38, 0.84, 1.0, 0.95 * op), func(_t: float) -> Vector2: return pos.round())
	var boost := 0.18 * pulse
	if phantom_charge_breath:
		# 最新蓄力序列：与主角同一张 swordsman-charge-breath.png、同一锚点/朝向/帧号
		var frame := phantom_charge_frame
		var column := frame % CHARGE_BREATH_COLUMNS
		var row := phantom_charge_dir * CHARGE_BREATH_ROWS_PER_DIR + floori(frame / float(CHARGE_BREATH_COLUMNS))
		var src := Rect2(column * CHARGE_BREATH_CELL, row * CHARGE_BREATH_CELL, CHARGE_BREATH_CELL, CHARGE_BREATH_CELL)
		var dest := Rect2(pos.round() - ArmedMotion.ANCHOR, ArmedMotion.SIZE)
		for off: Vector2 in [Vector2(-2, 0), Vector2(2, 0), Vector2(0, -2), Vector2(0, 2)]:
			draw_texture_rect_region(CHARGE_BREATH_SHEET, Rect2(dest.position + off, dest.size), src,
				Color(0.30, 0.74, 1.0, (0.20 + boost * 0.5) * op))
		draw_texture_rect_region(CHARGE_BREATH_SHEET, dest, src, Color(0.62 + boost, 0.93 + boost, 1.0, 0.72 * op))
	elif phantom_motion != null and phantom_motion.ready_to_draw:
		var tex: Texture2D = phantom_motion.pixel_view.get_texture()
		var dest := Rect2(pos.round() - ArmedMotion.ANCHOR, ArmedMotion.SIZE)
		# 外圈青色辉光（轻微错位叠色，像素硬边）
		for off: Vector2 in [Vector2(-2, 0), Vector2(2, 0), Vector2(0, -2), Vector2(0, 2)]:
			draw_texture_rect(tex, Rect2(dest.position + off, dest.size), false,
				Color(0.30, 0.74, 1.0, (0.20 + boost * 0.5) * op))
		draw_texture_rect(tex, dest, false, Color(0.62 + boost, 0.93 + boost, 1.0, 0.72 * op))
	else:
		_draw_swordsman(pos, _facing_row(run.phantom_facing.angle()), 0, Color(0.52, 0.88, 1.0, 0.60 * op))

func _draw_player() -> void:
	var player := run.player
	# 判定圆心 pos 已经跟着前踏前移（run.charge_lunge_offset）；影子、拖尾、速度线都按 pos 画，跟着人一起走。
	# 蓄力 / 释放的像素序列（80×80 格子）直接按判定圆心 pos 画，锚点与 ArmedMotion 的 80×80 像素视图相同。
	var pos := player.pos
	# 魔族闪避斩：人消失期间影子、拖尾与速度线全部断开，只留原地闪烁的残影
	if player.blink > 0.0 and player.hp > 0.0:
		_draw_blink_afterimage()
		return
	if player.hp <= 0.0 and armed_motion != null and armed_motion.ready_to_draw:
		var landed := smoothstep(0.18, 0.49, player.death_time)
		if landed < 1.0:
			draw_ellipse_shadow(pos + Vector2(0, 3), 14, 0.7 * (1.0 - landed))
		if landed > 0.0:
			var shadow := armed_motion.defeat_shadow_transform()
			shadow.origin += pos.round()
			draw_set_transform_matrix(_base * shadow)
			draw_circle(Vector2.ZERO, 1.12, Color(0.03, 0.02, 0.05, 0.24 * landed))
			draw_circle(Vector2.ZERO, 0.86, Color(0.03, 0.02, 0.05, 0.49 * landed))
			_local(Vector2.ZERO)
		var defeat_tint := Color.WHITE.lerp(Color("#957b8c"), smoothstep(0.0, 0.38, player.death_time))
		draw_texture_rect(armed_motion.pixel_view.get_texture(),
			Rect2(pos.round() - ArmedMotion.ANCHOR, ArmedMotion.SIZE), false, defeat_tint)
		return
	var invisible: bool = player.stealth_time > 0.0
	if cavern == null:                          # 蛛巢里是真投影，见 _draw_player_shade
		draw_ellipse_shadow(pos + Vector2(0, 3), 14, 0.7 * (run.smoke_opacity() if invisible else 1.0))
	var trail: Array[Vector2] = run.player.dash_trail
	if not invisible:
		for i in trail.size():
			var shade := float(i + 1) / float(trail.size() + 1)
			draw_circle(trail[i], 10.0 + 4.0 * shade, Color(0.60, 0.88, 1.0, 0.05 + 0.15 * shade))
	if run.player.sprinting and not invisible:
		# 奔跑速度线：三条顺着跑动方向的流线，行尾带一点扬尘
		var heading: Vector2 = run.player.move_dir
		var side := heading.orthogonal()
		for i in 3:
			var lane := (float(i) - 1.0) * 13.0
			var flow := fmod(run.time * 150.0 + float(i) * 23.0, 42.0)
			var wobble := sin(run.time * 9.0 + float(i) * 2.1) * 3.5
			var tail := pos - heading * (8.0 + flow) + side * (lane + wobble)
			var span_len := 16.0 + 7.0 * float(i)
			var fade_in := clampf(flow / 12.0, 0.0, 1.0)
			draw_line(tail, tail - heading * span_len,
				Color(0.80, 0.92, 1.0, (0.44 - 0.10 * float(i)) * fade_in), 2.2, true)
		draw_line(pos - heading * 20.0, pos - heading * 46.0, Color(0.85, 0.95, 1.0, 0.13), 1.4, true)
		draw_circle(pos - heading * 14.0 + side * 5.0, 2.6, Color(0.72, 0.78, 0.88, 0.22), true, -1.0, true)
		draw_circle(pos - heading * 19.0 - side * 6.0, 1.9, Color(0.72, 0.78, 0.88, 0.15), true, -1.0, true)
	var direction := _player_direction()
	if player.hp <= 0.0:
		_local(pos + Vector2(-11, 0), PI * 0.5)
		_draw_swordsman(Vector2.ZERO, direction, 0, Color("#957b8c"))
		_local(Vector2.ZERO)
		return
	if player.invulnerable > 0.0 and not invisible and int(player.invulnerable * 20) % 2 == 0:
		draw_arc(pos, 17, 0, TAU, 24, Color("#da7377"), 2, true)
	if armed_motion != null and armed_motion.ready_to_draw:
		if _show_attack_pose() and not _show_charge_slash():
			# 普攻三连的刀光窗口按 UAL2 动作重新对齐；满蓄剑气改用居合斩像素序列自带刀光
			var progress := run.swing_progress()
			katana.draw_smear(self, run.swing.move, run.swing.angle, 1.0,
				progress, run.blade_tint(), _attack_grip_at.bind(pos.round()))
		if _show_charge_breath():
			# 新蓄力序列（下蹲压低成低弓步）根骨原地不动，直接画在判定圆心 pos
			_draw_charge_breath(pos)
			return
		if _show_charge_slash():
			# 释放动画帧里的身子/刀就是按判定圆心 pos 画的（关键帧自带前倾小步），格子锚点与 80×80 像素视图相同
			_draw_charge_slash(pos)
			return
		draw_texture_rect(armed_motion.pixel_view.get_texture(),
			Rect2(pos.round() - ArmedMotion.ANCHOR, ArmedMotion.SIZE), false, _player_tint())
		return
	if side_run_active:
		var mirror := -1.0 if direction == 4 else 1.0
		var center := pos.round()
		var grip := center + side_run.grip_offset() * Vector2(mirror, 1.0)
		katana.pose(grip, KatanaRig.held_angle(direction))
		var projection := KatanaRig.held_projection(direction)
		katana.draw_blade(self, projection, KatanaRig.BladePart.HANDLE, run.blade_skin())
		_local(center, 0.0, Vector2(mirror, 1.0))
		draw_texture_rect(side_run_view.get_texture(),
			Rect2(-side_run.position * 2.0, Vector2(side_run_view.size) * 2.0), false, _player_tint())
		_local(Vector2.ZERO)
		katana.draw_blade(self, projection, KatanaRig.BladePart.GUARD_AND_EDGE, run.blade_skin())
		return
	var frame := _swordsman_frame()
	var tint := _player_tint()
	if not _show_attack_pose():
		var grip: Vector2 = SWORDSMAN_GRIPS[direction][frame]
		# 边走边蓄时脚下轻磕一像素，别让举刀姿势看起来在滑行
		var bob := 0.0
		if run.player.charging and walking:
			bob = -1.0 if fmod(walk_distance, 14.0) < 7.0 else 0.0
		katana.pose(pos.round() + grip + Vector2(0.0, bob), KatanaRig.held_angle(direction))
		_draw_armed_pose(pos + Vector2(0.0, bob), direction, frame, tint, KatanaRig.held_projection(direction))
		return
	_draw_attack(pos.round(), direction, frame, tint)

func _draw_spin_air(pos: Vector2, progress: float) -> void:
	var side := float(run.swing.direction)
	# 旋转气流线：绕身一圈的短弧，读感就是人甩着身体转了大半圈
	var spin := KatanaRig.attack_angle(2, run.swing.angle, side, progress)
	var swirl: Color = run.wave_color()
	for i in 3:
		var trail_angle := spin - 0.62 - 0.36 * float(i)
		var radius := 25.0 + 3.4 * float(i)
		draw_arc(pos, radius, trail_angle - 0.62, trail_angle, 14,
			Color(swirl.r, swirl.g, swirl.b, 0.20 - 0.045 * float(i)), 2.0, true)

func _draw_spin_trail(pos: Vector2, frame: int, tint: Color) -> void:
	var progress := run.swing_progress()
	var side := float(run.swing.direction)
	_draw_spin_air(pos, progress)
	for i in range(1, 4):
		var back := progress - 0.055 * float(i)
		if back <= KatanaRig.STRIKE_FRAME_START:
			break
		var angle := KatanaRig.attack_angle(2, run.swing.angle, side, back)
		var ghost := pos + Vector2.from_angle(angle + PI * 0.5) * 6.0 * float(i)
		_draw_swordsman(ghost, _facing_row(angle), frame,
			Color(tint.r, tint.g, tint.b, 0.30 / float(i)))

func _draw_armed_pose(pos: Vector2, direction: int, frame: int, tint: Color, projection: Vector2) -> void:
	if not KatanaRig.blade_in_front(direction):
		katana.draw_blade(self, projection, KatanaRig.BladePart.WHOLE, run.blade_skin())
		_draw_swordsman(pos, direction, frame, tint)
		return
	# The hand covers the handle while the guard and edge pass in front of the body.
	katana.draw_blade(self, projection, KatanaRig.BladePart.HANDLE, run.blade_skin())
	_draw_swordsman(pos, direction, frame, tint)
	katana.draw_blade(self, projection, KatanaRig.BladePart.GUARD_AND_EDGE, run.blade_skin())

func _attack_grip_at(progress: float, origin := Vector2.ZERO) -> Vector2:
	var swing := run.swing
	var side := 1.0
	var angle: float = swing.angle
	var row := fposmod(angle / (TAU / 8.0), 8.0)
	var lower := floori(row)
	var upper := (lower + 1) % 8
	var fraction := row - lower
	var shoulder: Vector2 = ATTACK_SHOULDERS[lower]
	var windup: Vector2 = SWORDSMAN_GRIPS[lower][5]
	var recovery: Vector2 = SWORDSMAN_GRIPS[lower][0]
	# Interpolate the classic offsets so a spin crosses sprite rows continuously.
	return origin + KatanaRig.attack_grip(shoulder.lerp(ATTACK_SHOULDERS[upper], fraction),
		windup.lerp(SWORDSMAN_GRIPS[upper][5], fraction), recovery.lerp(SWORDSMAN_GRIPS[upper][0], fraction),
		swing.move, swing.angle, side, progress)

func _draw_attack_smear(pos: Vector2, direction: int) -> Vector2:
	var side := float(run.swing.direction)
	var move := run.swing.move
	var aim := run.swing.angle
	var progress := run.swing_progress()
	var shoulder: Vector2 = pos + ATTACK_SHOULDERS[direction]
	var windup: Vector2 = pos + SWORDSMAN_GRIPS[direction][5]
	# The atlas uses the idle artwork for its recovery frame.
	var recovery: Vector2 = pos + SWORDSMAN_GRIPS[direction][0]
	var windup_weight := smoothstep(0.0, KatanaRig.STRIKE_FRAME_START, progress)
	var return_weight := smoothstep(KatanaRig.STRIKE_FRAME_END, KatanaRig.RETURN_TO_HELD, progress)
	var stroke_time := clampf(progress, KatanaRig.STRIKE_FRAME_START, KatanaRig.STRIKE_FRAME_END)
	var stroke_angle := KatanaRig.attack_angle(move, aim, side, stroke_time)
	var raised_angle := lerp_angle(KatanaRig.held_angle(direction), stroke_angle, windup_weight)
	var angle := lerp_angle(raised_angle, KatanaRig.held_angle(player_facing_row), return_weight)
	var projection := KatanaRig.held_projection(direction).lerp(Vector2(1.0, side), windup_weight)
	projection = projection.lerp(KatanaRig.held_projection(player_facing_row), return_weight)
	projection.y = maxf(absf(projection.y), 0.34) * (-1.0 if projection.y < 0.0 else 1.0)
	katana.pose_attack(shoulder, windup, recovery, move, aim, side, progress, angle)
	katana.draw_smear(self, move, aim, side, progress, run.blade_tint())
	return projection

func _draw_attack(pos: Vector2, direction: int, frame: int, tint: Color) -> void:
	var projection := _draw_attack_smear(pos, direction)
	if frame != 6:
		_draw_armed_pose(pos, direction, frame, tint, projection)
		return
	var weapon_behind := not KatanaRig.blade_in_front(direction)
	if weapon_behind:
		katana.draw_blade(self, projection, KatanaRig.BladePart.WHOLE, run.blade_skin())
		katana.draw_arm(self, tint)
		katana.draw_fist(self, direction, tint)
	draw_texture_rect_region(KatanaRig.STRIKE,
		Rect2(pos - SWORDSMAN_ANCHOR, Vector2.ONE * SWORDSMAN_CELL),
		Rect2(0, direction * SWORDSMAN_CELL, SWORDSMAN_CELL, SWORDSMAN_CELL), tint)
	if not weapon_behind:
		katana.draw_arm(self, tint)
		katana.draw_blade(self, projection, KatanaRig.BladePart.WHOLE, run.blade_skin())
		katana.draw_fist(self, direction, tint)

func _player_tint() -> Color:
	var player := run.player
	# 隐身烟雾生效期间，主角本体（含奔跑 / 蓄力 / 居合斩等所有像素序列）不透明度降到 20%
	var ghost := run.smoke_opacity() if player.stealth_time > 0.0 else 1.0
	# 攻击动作期间受击用 hit_flash；普通受击动画（Hurt）复用同一套淡白高频闪烁，不再红染
	var flash := player.hit_flash
	if flash <= 0.0 and player.hurt > 0.0:
		flash = player.hurt
	if flash > 0.0:
		var pulse := absf(sin(flash * 20.0))
		var flashing: Color = Color(1.0, 1.0, 1.0, 0.55).lerp(Color(2.4, 2.4, 2.4, 1.0), pulse)
		return Color(flashing.r, flashing.g, flashing.b, flashing.a * ghost)
	return Color(1.0, 1.0, 1.0, ghost)

func _facing_row(angle: float) -> int:
	return posmod(roundi(angle / (TAU / 8.0)), 8)

func _player_direction() -> int:
	# 蓄力时举刀不动，但身子跟着瞄准走，方便边走边调剑气方向
	if run.player.charging:
		return _facing_row(run.player.aim)
	if not _show_attack_pose():
		return player_facing_row
	return _facing_row(run.swing.angle)

func _show_attack_pose() -> bool:
	return run.swing.active and run.swing_progress() < KatanaRig.RETURN_TO_HELD

func _swordsman_frame() -> int:
	if run.player.charging:
		# 站着蓄力才摆举刀姿势；边走边蓄照常走，不然看着像原地滑行
		if walking:
			return 1 + floori(walk_distance / (WALK_FRAMES_PER_POSE * WALK_DISTANCE_PER_FRAME))
		return 5
	if _show_attack_pose():
		var progress := run.swing_progress()
		if progress < KatanaRig.STRIKE_FRAME_START:
			return 5
		return 6 if progress < KatanaRig.STRIKE_FRAME_END else 7
	return 1 + floori(walk_distance / (WALK_FRAMES_PER_POSE * WALK_DISTANCE_PER_FRAME)) if walking else 0

func _walk_frame() -> int:
	return floori(walk_distance / WALK_DISTANCE_PER_FRAME)

## 蛛巢里主角的影子：把当前这一帧的身形从脚底顺着主光放倒在地上，方向和场景里其他影子一致
func _draw_player_shade() -> void:
	var player := run.player
	if cavern == null or player.hp <= 0.0 or player.blink > 0.0 or armed_motion == null or not armed_motion.ready_to_draw:
		return
	var tex: Texture2D = armed_motion.pixel_view.get_texture()
	var part := Rect2(Vector2.ZERO, tex.get_size())
	if _show_charge_breath():
		var frame := _charge_breath_frame()
		tex = CHARGE_BREATH_SHEET
		part = Rect2(Vector2(frame % CHARGE_BREATH_COLUMNS, _facing_row(player.aim) * CHARGE_BREATH_ROWS_PER_DIR + floori(frame / float(CHARGE_BREATH_COLUMNS))) * CHARGE_BREATH_CELL, Vector2.ONE * CHARGE_BREATH_CELL)
	elif _show_charge_slash():
		var frame := _charge_slash_frame()
		tex = CHARGE_SLASH_SHEET
		part = Rect2(Vector2(frame % CHARGE_SLASH_COLUMNS, charge_slash_row * CHARGE_SLASH_ROWS_PER_DIR + floori(frame / float(CHARGE_SLASH_COLUMNS))) * CHARGE_SLASH_CELL, Vector2.ONE * CHARGE_SLASH_CELL)
	var pitch := deg_to_rad(float(cavern.look.camera.pitch))
	var fall := _light * Vector2(1.0, sin(pitch)) / cos(pitch)   # 画面上每高 1 像素，影子挪多少
	var foot := player.pos.round() + Vector2(0, SHADE_FOOT)
	draw_set_transform_matrix(_base * Transform2D(Vector2.RIGHT, -fall, foot))
	draw_texture_rect_region(tex, Rect2(-ArmedMotion.ANCHOR - Vector2(0, SHADE_FOOT), ArmedMotion.SIZE), part,
		Color(0.0, 0.0, 0.0, SpiderTroop.SHADE * (run.smoke_opacity() if player.stealth_time > 0.0 else 1.0)))
	draw_set_transform_matrix(_base)

func _draw_blink_afterimage() -> void:
	var player := run.player
	if player.afterimage_time <= 0.0:
		return
	# 0.2 秒内一闪一闪，越到后面越淡；用主角当前渲染帧叠亮红描边，暗底上也能一眼看清
	var flash := absf(sin(player.afterimage_time * 26.0))
	var fade := clampf(player.afterimage_time / 0.2, 0.0, 1.0)
	var pulse := 0.45 + 0.55 * flash
	var center := player.afterimage_pos + Vector2(0, -16)
	draw_circle(center, 42.0 + 8.0 * flash, Color(0.95, 0.16, 0.20, 0.18 * pulse * fade), true, -1.0, true)
	draw_circle(center, 28.0 + 5.0 * flash, Color(1.0, 0.30, 0.28, 0.24 * pulse * fade), true, -1.0, true)
	_local(player.afterimage_pos + Vector2(0, 10), 0.0, Vector2(1.0, 0.40))
	draw_circle(Vector2.ZERO, 24.0, Color(0.02, 0.01, 0.03, 0.34 * pulse * fade))
	_local(Vector2.ZERO)
	var tex: Texture2D = null
	if armed_motion != null and armed_motion.pixel_view != null:
		tex = armed_motion.pixel_view.get_texture()
	if tex != null:
		var dest := Rect2(player.afterimage_pos.round() - ArmedMotion.ANCHOR, ArmedMotion.SIZE)
		# 一圈亮红描边：把主角当前帧错位叠几次
		var rim := Color(1.0, 0.24, 0.22, (0.62 + 0.38 * flash) * fade)
		for offset: Vector2 in [Vector2(-3, 0), Vector2(3, 0), Vector2(0, -3), Vector2(0, 3),
				Vector2(-2, -2), Vector2(2, -2), Vector2(-2, 2), Vector2(2, 2)]:
			draw_texture_rect(tex, Rect2(dest.position + offset, dest.size), false, rim)
		# 主体近白偏粉，闪烁时更亮
		draw_texture_rect(tex, dest, false, Color(1.0, 0.78, 0.76, (0.78 + 0.22 * flash) * fade))
	else:
		var facing := _facing_row(player.blink_dir.angle())
		var tint := Color(1.0, 0.42, 0.46, (0.55 + 0.45 * flash) * fade)
		_draw_swordsman(player.afterimage_pos, facing, 0, tint)

func _draw_swordsman(pos: Vector2, direction: int, frame: int, tint: Color) -> void:
	var cell_size := Vector2.ONE * SWORDSMAN_CELL
	var destination := Rect2(pos.round() - SWORDSMAN_ANCHOR, cell_size)
	# The walking sheet moves the planted sandal back one source pixel per two world pixels.
	var is_walk_pose := frame >= 1 and frame <= 4
	var texture := SWORDSMAN_WALK if is_walk_pose else SWORDSMAN
	var column := _walk_frame() if is_walk_pose else frame
	var source := Rect2(Vector2(column, direction) * cell_size, cell_size)
	draw_texture_rect_region(texture, destination, source, tint)

func _draw_broodmother(enemy: Run.Enemy) -> void:
	_draw_spider_sheet(enemy, BROOD_SHEET, BROOD_HIT_SHEET, BROOD_DEATH_SHEET,
		BROOD_WINDUP_SHEET, BROOD_ATTACK_SHEET,
		BROOD_CELL, BROOD_FRAMES, BROOD_FPS, BROOD_ANCHOR,
		3.0, 2.9, 130.0, 0.06, Color(1.04, 1.03, 1.02))

# 蜘蛛八向图集绘制：行 = 朝向 d0..d7 顺时针（0=右, 2=下, 4=左, 6=上），列 = 动画帧
# 状态优先级：死亡 Death > 受击 Hit > 前摇 Windup > 扑击 Attack > 走路 Walk
func _draw_spider_sheet(enemy: Run.Enemy, sheet: Texture2D, hit_sheet: Texture2D,
		death_sheet: Texture2D, windup_sheet: Texture2D, attack_sheet: Texture2D,
		cell: int, frames: int, fps: float,
		anchor: Vector2, body_factor: float, side_factor: float, charge_len: float,
		tint_mix: float, boost: Color) -> void:
	var pos := enemy.pos
	var r := enemy.radius
	var dead: bool = enemy.hp <= 0.0
	var fade := 1.0
	var hit_flash := 0.0
	if dead:
		if combat_feedback.holds_impact_target(enemy):
			fade = 1.0
		else:
			# 死亡动画播完才淡出，不提前缩小消失
			fade = clampf(enemy.death / 0.12, 0.0, 1.0)
		if fade <= 0.02:
			return
	elif enemy.hurt > 0.0:
		hit_flash = clampf(enemy.hurt / SPIDER_HIT_TIME, 0.0, 1.0)
	var side := side_factor * r
	side *= 1.0 - 0.10 * (1.0 - fade)
	# 朝向取八向中最近的一行（受击/死亡沿用当前朝向）
	var heading := enemy.facing if enemy.facing.length() > 0.1 else Vector2(0.0, 1.0)
	var dir := posmod(roundi(heading.angle() / (TAU / 8.0)), 8)
	if enemy.type == Run.EnemyType.BOSS:
		# BOSS 软阴影：方形柔边贴图按 0° 绘制，边缘与地砖缝平行、贴合俯视地面
		var sw := side * 2.85
		var sh := side * 1.62
		var shadow_pos := pos
		var shadow_alpha := fade
		if dead:
			# 死亡蜷缩倒地：阴影随身体塌陷缩小并淡出，不留在原地
			var dp := clampf(1.0 - enemy.death / SPIDER_DEATH_TIME, 0.0, 1.0)
			sw *= 1.0 - 0.20 * dp
			sh *= 1.0 - 0.20 * dp
			shadow_alpha *= 1.0 - 0.85 * dp
		elif enemy.hurt > 0.0 and enemy.type != Run.EnemyType.BOSS:
			# 小怪受击身体被顶退：阴影跟着往后退并略收（BOSS 已取消受击动画，阴影不再后缩）
			shadow_pos -= heading.normalized() * 11.0 * hit_flash
			sw *= 1.0 - 0.05 * hit_flash
			sh *= 1.0 - 0.05 * hit_flash
		elif enemy.phase == 2:
			# 扑击跃起：离地越高阴影越大越淡，落地砸击前收回
			var ap := clampf(1.0 - enemy.phase_time / 0.50, 0.0, 1.0)
			var air := sin(ap * PI)
			sw *= 1.0 + 0.40 * air
			sh *= 1.0 + 0.32 * air
			shadow_alpha *= 1.0 - 0.25 * air
		# 阴影中心固定在脚底正下方；旋转固定为 0，不随朝向或跳跃漂移
		var srect := Rect2(shadow_pos + Vector2(-sw * 0.5, r * 0.22 - sh * 0.5), Vector2(sw, sh))
		draw_texture_rect(BROOD_SHADOW_TEX, srect, false, Color(1.0, 1.0, 1.0, shadow_alpha))
	else:
		_draw_local_shadow(pos + Vector2(0.0, r * 0.5), side * 0.42, side * 0.15, 0.42 * fade)
	# BOSS 落地砸击：两圈扩散冲击环 + 四散尘线
	if enemy.slam_time > 0.0:
		var sp := 1.0 - clampf(enemy.slam_time / 0.30, 0.0, 1.0)
		var ease_sp := 1.0 - (1.0 - sp) * (1.0 - sp)
		var ring := r * 1.5 + ease_sp * r * 3.0
		draw_arc(pos + Vector2(0.0, r * 0.35), ring, 0.0, TAU, 30,
			Color(0.96, 0.74, 0.42, (1.0 - sp) * 0.9), maxf(2.0, r * 0.14), true)
		draw_arc(pos + Vector2(0.0, r * 0.35), ring * 0.66, 0.0, TAU, 24,
			Color(1.0, 0.9, 0.72, (1.0 - sp) * 0.55), maxf(1.5, r * 0.08), true)
		for k in 8:
			var ang := TAU * float(k) / 8.0 + 0.35
			var inner := r * (1.0 + ease_sp * 1.2)
			var outer := inner + r * (0.55 + ease_sp * 0.9)
			draw_line(pos + Vector2.from_angle(ang) * inner, pos + Vector2.from_angle(ang) * outer,
				Color(0.88, 0.76, 0.55, (1.0 - sp) * 0.7), maxf(1.5, r * 0.06), true)
	if not dead:
		if enemy.phase == 1:
			draw_line(pos, pos + Vector2.from_angle(enemy.charge_angle) * charge_len,
				Color("#d96970"), 2.0, true)
		elif enemy.telegraph > 0.0:
			draw_arc(pos, r + 7.0, 0.0, TAU, 22, Color("#fac086"), 2.0, true)
	var tex := sheet
	var frame := 0
	if dead:
		tex = death_sheet
		var elapsed := clampf(1.0 - enemy.death / SPIDER_DEATH_TIME, 0.0, 1.0)
		frame = clampi(int(elapsed * SPIDER_DEATH_FRAMES), 0, SPIDER_DEATH_FRAMES - 1)
	elif enemy.hurt > 0.0 and enemy.type != Run.EnemyType.BOSS:
		# BOSS 取消受击动画：继续播放当前行动动画，仅保留受击提亮反馈
		tex = hit_sheet
		var elapsed := clampf(1.0 - enemy.hurt / SPIDER_HIT_TIME, 0.0, 1.0)
		frame = clampi(int(elapsed * SPIDER_HIT_FRAMES), 0, SPIDER_HIT_FRAMES - 1)
	elif enemy.phase == 1:
		# 冲刺怪 / 近战 BOSS 的蓄力前摇：压低仰头抬前腿，播完停在最后蓄力帧
		tex = windup_sheet
		var windup_total := 0.65 if enemy.type == Run.EnemyType.BOSS else 0.60
		var elapsed := clampf(1.0 - enemy.phase_time / windup_total, 0.0, 1.0)
		frame = clampi(int(elapsed * SPIDER_WINDUP_FRAMES), 0, SPIDER_WINDUP_FRAMES - 1)
	elif enemy.phase == 2:
		# 冲刺扑击（6 帧：起跳→俯冲→下砸→收势）
		tex = attack_sheet
		var attack_total := 0.50 if enemy.type == Run.EnemyType.BOSS else 0.42
		var elapsed := clampf(1.0 - enemy.phase_time / attack_total, 0.0, 1.0)
		frame = clampi(int(elapsed * SPIDER_ATTACK_FRAMES), 0, SPIDER_ATTACK_FRAMES - 1)
	elif enemy.phase == 3:
		# 扑击后的收势硬直：停在 Attack 后两帧（回弹→归位）
		tex = attack_sheet
		var rec_total := 0.75 if enemy.type == Run.EnemyType.BOSS else 0.55
		var elapsed := clampf(1.0 - enemy.phase_time / rec_total, 0.0, 1.0)
		frame = clampi(4 + int(elapsed * 2.0), 4, SPIDER_ATTACK_FRAMES - 1)
	elif enemy.telegraph > 0.0:
		# 蛛巢里其他带前摇的怪（如施法者）：前摇帧
		tex = windup_sheet
		var elapsed := clampf(1.0 - enemy.telegraph / 0.45, 0.0, 1.0)
		frame = clampi(int(elapsed * SPIDER_WINDUP_FRAMES), 0, SPIDER_WINDUP_FRAMES - 1)
	elif enemy.attack_time > 0.0:
		# 远程 BOSS 射弹 / 施法者出手后的撕咬挥击帧
		tex = attack_sheet
		var elapsed := clampf(1.0 - enemy.attack_time / SPIDER_ATTACK_TIME, 0.0, 1.0)
		frame = clampi(int(elapsed * SPIDER_ATTACK_FRAMES), 0, SPIDER_ATTACK_FRAMES - 1)
	elif enemy.stride > 0.12:
		frame = int(enemy.walk_time * fps) % frames
	var tint := Color.WHITE.lerp(Data.enemy_color(enemy.type), tint_mix)
	# 地砖偏暗：整体提亮，让蜘蛛从背景里衬出来
	if cavern != null and enemy.type != Run.EnemyType.BOSS:
		boost *= float(cavern.look.enemy_boost)
	tint = Color(tint.r * boost.r, tint.g * boost.g, tint.b * boost.b, fade)
	# 受击帧提亮一点，配合肉质受击反馈
	if hit_flash > 0.0:
		tint = tint.lerp(Color(1.45, 1.32, 1.18, fade), 0.35 * hit_flash)
	# 烘焙帧在格子里只占约 72%，显示框放大到 body_factor × side 才和旧贴图观感相当
	var body := side * body_factor
	var scale := body / float(cell)
	var source := Rect2(Vector2(frame * cell, dir * cell), Vector2(cell, cell))
	var dest := Rect2(pos - anchor * scale, Vector2(body, body))
	# 烘焙时已带 1px 墨线描边，这里不再额外叠偏移半透明层（BOSS 放大后会被看成残影）
	draw_texture_rect_region(tex, dest, source, tint)

func _draw_soldier(enemy: Run.Enemy) -> bool:
	var pos := enemy.pos
	var r := enemy.radius
	var foot := pos + Vector2(0, r * 0.6)
	var alive := enemy.hp > 0.0
	if alive and enemy.phase in [1, 2]:
		# 前摇：扇形渐亮并从脚下推到最远处；出手瞬间整片闪一下
		var melee: Dictionary = Data.enemy(enemy.type).melee
		var progress: float = 1.0 if enemy.phase == 2 else 1.0 - enemy.phase_time / melee.windup
		var fan := PackedVector2Array([pos])
		for i in 13:
			fan.append(pos + Vector2.from_angle(enemy.charge_angle + melee.arc * (i / 12.0 - 0.5)) * melee.reach * progress)
		draw_colored_polygon(fan, Color(0.85, 0.41, 0.44, 0.34 if enemy.phase == 2 else 0.08 + 0.14 * progress))
		draw_arc(pos, melee.reach, enemy.charge_angle - melee.arc * 0.5, enemy.charge_angle + melee.arc * 0.5,
			16, Color(0.85, 0.41, 0.44, 0.55), 1.5, true)
	var fade := 1.0 if alive else clampf(enemy.death / 0.3, 0.0, 1.0)
	draw_ellipse_shadow(pos, r, 0.55 * fade)
	var flash := clampf(enemy.hurt / 0.22, 0.0, 1.0) * 0.7
	if skeleton_squad == null or not skeleton_squad.draw_enemy(self, enemy, foot,
		Color(1.0 + flash, 1.0 + flash, 1.0 + flash, fade)):
		return false
	if alive and enemy.hp < enemy.max_hp:
		var bar := Rect2(pos + Vector2(-r, -74), Vector2(r * 2, 3))
		draw_rect(bar, Color("#100e17"))
		bar.size.x *= enemy.hp / enemy.max_hp
		draw_rect(bar, Data.enemy_color(enemy.type))
	return true

func _draw_enemy(enemy: Run.Enemy) -> void:
	if enemy.ai == "soldier" and _draw_soldier(enemy):
		return
	if enemy.ai == "spider":
		spiders.draw_enemy(self, enemy)
		return
	if run.dungeon.theme == 1 and enemy.type == Run.EnemyType.BOSS:
		_draw_broodmother(enemy)
		return
	var r := enemy.radius
	var pos := enemy.pos
	var color: Color = Data.enemy_color(enemy.type)
	if enemy.hp <= 0.0 and not combat_feedback.holds_impact_target(enemy):
		draw_arc(pos, r * (1.5 - enemy.death), 0, TAU, 14, Color(color, enemy.death), 3, true)
		return
	if enemy.hp > 0.0 and enemy.phase == 1:
		draw_line(pos, pos + Vector2.from_angle(enemy.charge_angle) * (130 if r > 20 else 78),
			Color("#d96970"), 2, true)
	elif enemy.hp > 0.0 and enemy.telegraph > 0.0:
		draw_arc(pos, r + 7, 0, TAU, 22, Color("#fac086"), 2, true)
	draw_ellipse_shadow(pos, r)
	var points := PackedVector2Array()
	var sides: int = Data.enemy_sides(enemy.type)
	for i in sides:
		var angle := -PI * 0.5 + TAU * i / sides
		points.append(pos + Vector2.from_angle(angle) * r)
	draw_colored_polygon(points, color.darkened(0.52))
	points.append(points[0])
	draw_polyline(points, color, 2, true)
	var toward := pos.direction_to(run.player.pos)
	draw_line(pos + toward * r * 0.44 - toward.orthogonal() * r * 0.28,
		pos + toward * r * 0.44 + toward.orthogonal() * r * 0.28, Color("#f9e2c5"), 2, true)
	if enemy.hp > 0.0 and enemy.hp < enemy.max_hp and enemy.type != Run.EnemyType.BOSS:
		var bar := Rect2(pos + Vector2(-r, -r - 8), Vector2(r * 2, 3))
		draw_rect(bar, Color("#100e17"))
		bar.size.x *= enemy.hp / enemy.max_hp
		draw_rect(bar, color)

func draw_ellipse_shadow(pos: Vector2, radius: float, opacity := 0.7) -> void:
	_local(pos + Vector2(0, radius * 0.45), 0.0, Vector2(1.0, 0.46))
	draw_circle(Vector2.ZERO, radius, Color(0.03, 0.02, 0.05, opacity))
	_local(Vector2.ZERO)

func _draw_eggs() -> void:
	var tex: Texture2D = ROOM_PROP[1]
	if tex == null:
		return
	for egg: Dungeon.Egg in run.dungeon.rooms[run.dungeon.index].eggs:
		plant(egg.pos)
		if egg.broken:
			if egg.break_time > 0.0:
				# 打碎：扩散的体液环 + 溅出的卵壳
				var t := 1.0 - egg.break_time / 0.5
				var fade := 1.0 - t
				draw_circle(egg.pos, egg.side * (0.30 + 0.40 * t),
					Color(0.52, 0.70, 0.50, 0.24 * fade), true, -1.0, true)
				draw_arc(egg.pos, egg.side * (0.34 + 0.42 * t), 0.0, TAU, 24,
					Color(0.72, 0.84, 0.66, 0.35 * fade), 2.0, true)
				for i in 7:
					var angle := TAU * float(i) / 7.0 + t * 1.6
					var splash := egg.pos + Vector2.from_angle(angle) * egg.side * (0.26 + 0.52 * t)
					draw_circle(splash, 2.6 * fade + 0.6,
						Color(0.93, 0.94, 0.86, 0.60 * fade), true, -1.0, true)
			continue
		var big: bool = egg.area.size.x > 0
		var near: bool = egg.pos.distance_to(run.player.pos) < 150.0
		if cavern == null:
			_draw_local_shadow(egg.pos, egg.side * 0.34, egg.side * 0.12, 0.26)
		if not big:
			# 小卵给一圈极淡的活性光，大卵只当环境物，靠裂纹和白闪表态
			var pulse := 0.5 + 0.5 * sin(run.time * 3.0 + egg.pos.x * 0.05)
			draw_arc(egg.pos, egg.side * 0.40, 0.0, TAU, 26,
				Color(0.70, 0.92, 0.62, 0.07 + 0.07 * pulse), 1.3, true)
		if cavern == null:                     # 斜视场景里卵是 3D 场景的面片，见 cavern.gd
			var factor := egg.side / float(tex.get_width())
			_local(egg.pos, egg.spin, Vector2(factor, factor))
			draw_texture(tex, -tex.get_size() * 0.5, Color.WHITE)
			_local(Vector2.ZERO, 0.0, Vector2.ONE)
		# 每挨一刀补一道裂纹
		var cracks: int = 4 - egg.hp
		for i in cracks:
			var angle := egg.spin + TAU * float(i) / 4.0 + 0.6
			var start := egg.pos + Vector2.from_angle(angle) * egg.side * 0.10
			var mid := egg.pos + Vector2.from_angle(angle + 0.5) * egg.side * 0.22
			var tail := egg.pos + Vector2.from_angle(angle - 0.2) * egg.side * 0.34
			draw_line(start, mid, Color(0.12, 0.14, 0.13, 0.55), 1.4, true)
			draw_line(mid, tail, Color(0.12, 0.14, 0.13, 0.45), 1.2, true)
		if egg.flash > 0.0:
			draw_circle(egg.pos, egg.side * 0.33,
				Color(1.0, 1.0, 1.0, 0.30 * egg.flash / 0.16), true, -1.0, true)
		# 剩余耐久：靠近了才亮四颗小点，免得住满一层全是标记
		if near or egg.hp < 4:
			var dot_y := egg.pos.y - egg.side * 0.36
			for i in 4:
				var dot := Vector2(egg.pos.x + (float(i) - 1.5) * 7.0, dot_y)
				if i < egg.hp:
					draw_circle(dot, 2.1, Color(0.96, 0.99, 0.90, 0.85), true, -1.0, true)
				else:
					draw_circle(dot, 1.7, Color(0.20, 0.26, 0.22, 0.45), true, -1.0, true)

func _draw_local_shadow(center: Vector2, half_width: float, half_height: float, alpha: float) -> void:
	var points := PackedVector2Array()
	for i in 24:
		var angle := TAU * float(i) / 24.0
		points.append(center + Vector2(cos(angle) * half_width, sin(angle) * half_height + half_height * 1.05))
	draw_colored_polygon(points, Color(0, 0, 0, alpha))

func _draw_pickup(pickup: Dictionary) -> void:
	var pos: Vector2 = pickup.pos
	var item: int = pickup.item
	var bob := sin(run.time * 4.0) * 3.0
	if item == Run.Pickup.GATE:
		draw_circle(pos, 23 + bob, Color("#232939"))
		draw_arc(pos, 23 + bob, 0, TAU, 30, Color("#8ae4e7"), 3, true)
	else:
		draw_ellipse_shadow(pos, 20)
		if item == Run.Pickup.TREASURE:
			var t_idx := int(pickup.get("treasure", 0))
			var owned: bool = run.has_treasure(str(Data.treasure(t_idx).id))
			_draw_treasure_icon(pos + Vector2(0, bob), 44.0, t_idx, owned)
			if not owned and run.player.coins >= pickup.price:
				draw_arc(pos + Vector2(0, bob), 27.0, 0.0, TAU, 32, Color("#8fe4d6"), 2, true)
		else:
			_draw_item_icon(item, pos + Vector2(0, bob), 42.0)
			if item >= 0 and run.player.coins >= pickup.price:
				draw_arc(pos + Vector2(0, bob), 25.0, 0.0, TAU, 32, Color("#edc581"), 2, true)
	if pos.distance_to(run.player.pos) > 92:
		return
	var label: String
	match item:
		Run.Pickup.GATE: label = "下一层"
		Run.Pickup.CHEST: label = "宝箱"
		Run.Pickup.REST: label = "休整"
		Run.Pickup.TREASURE:
			var t_data := Data.treasure(int(pickup.get("treasure", 0)))
			if run.has_treasure(str(t_data.id)):
				label = "宝物 · %s  ·  已拥有" % t_data.name
			else:
				label = "宝物 · %s  ·  %d 金" % [t_data.name, pickup.price]
		_: label = "%s  ·  %d 金" % [Data.item(item).name, pickup.price]
	_caption(label, pos + Vector2(0, 37), Color("#f2dfbf"), 15)

func _draw_juxtaposition_icon(pos: Vector2, size: float, accent: Color, owned: bool) -> void:
	# 「并列」图标：左右并肩两道持刀人影——左边是青色半透明幻影，右边是实体主角，两人同步举刀
	var dim := 0.52 if owned else 1.0
	var s := size
	# 深色圆底 + 青色描边
	draw_circle(pos, s * 0.46, Color("#0d1a2b"))
	draw_arc(pos, s * 0.46, 0.0, TAU, 26, Color(accent.r, accent.g, accent.b, 0.85 * dim), 2.0, true)
	# 左侧：幻影（半透明青色，站在身后半步）
	var gx := pos.x - s * 0.17
	var gy := pos.y
	var gcol := Color(0.55, 0.88, 1.0, 0.58 * dim)
	draw_rect(Rect2(gx - s * 0.075, gy - s * 0.32, s * 0.15, s * 0.15), gcol)
	draw_rect(Rect2(gx - s * 0.095, gy - s * 0.15, s * 0.19, s * 0.24), gcol)
	draw_line(Vector2(gx + s * 0.09, gy - s * 0.03), Vector2(gx + s * 0.27, gy - s * 0.27),
		Color(0.72, 0.95, 1.0, 0.72 * dim), 2.6, true)
	draw_line(Vector2(gx - s * 0.055, gy + s * 0.09), Vector2(gx - s * 0.055, gy + s * 0.29), gcol, 3.4, true)
	draw_line(Vector2(gx + s * 0.055, gy + s * 0.09), Vector2(gx + s * 0.055, gy + s * 0.29), gcol, 3.4, true)
	# 右侧：主角实体（亮青白）
	var mx := pos.x + s * 0.14
	var my := pos.y
	var mcol := Color("#dff6ff") if not owned else Color("#8ba6b5")
	var bcol := Color("#8fe0ff") if not owned else Color("#5f8799")
	draw_rect(Rect2(mx - s * 0.085, my - s * 0.34, s * 0.17, s * 0.17), mcol)
	draw_rect(Rect2(mx - s * 0.105, my - s * 0.15, s * 0.21, s * 0.25), bcol)
	draw_line(Vector2(mx - s * 0.12, my + s * 0.11), Vector2(mx - s * 0.12, my + s * 0.31), mcol, 3.8, true)
	draw_line(Vector2(mx + s * 0.12, my + s * 0.11), Vector2(mx + s * 0.12, my + s * 0.31), mcol, 3.8, true)
	draw_line(Vector2(mx - s * 0.06, my + s * 0.12), Vector2(mx - s * 0.06, my + s * 0.31), bcol, 3.2, true)
	draw_line(Vector2(mx + s * 0.06, my + s * 0.12), Vector2(mx + s * 0.06, my + s * 0.31), bcol, 3.2, true)
	draw_line(Vector2(mx - s * 0.10, my - s * 0.03), Vector2(mx - s * 0.29, my - s * 0.29),
		Color("#e9fbff") if not owned else mcol, 3.2, true)
	# 两人之间的并列连线
	draw_line(Vector2(gx + s * 0.13, gy + s * 0.05), Vector2(mx - s * 0.13, my + s * 0.05),
		Color(accent.r, accent.g, accent.b, 0.55 * dim), 1.4, true)


func _draw_treasure_icon(pos: Vector2, size: float, treasure_idx: int, owned: bool = false) -> void:
	# 隐身烟雾宝物图标：两团像素烟雾衬托一只橄榄绿烟雾罐（与 3D 手雷同配色）；已拥有时整体压暗
	var accent: Color = Data.treasure(treasure_idx).color_val if treasure_idx >= 0 else Color("#9fe8dc")
	if owned:
		accent = accent.darkened(0.45)
	if treasure_idx >= 0 and str(Data.treasure(treasure_idx).id) == Run.TREASURE_JUXTAPOSITION:
		_draw_juxtaposition_icon(pos, size, accent, owned)
		return
	var puff_size := size * 0.66
	var puff_tint := Color(0.55, 0.58, 0.62, 1.0) if owned else Color(1, 1, 1, 1.0)
	draw_texture_rect(SMOKE_PUFFS[1], Rect2(pos + Vector2(-size * 0.42, -size * 0.38), Vector2(puff_size, puff_size)), false, puff_tint)
	draw_texture_rect(SMOKE_PUFFS[2], Rect2(pos + Vector2(-size * 0.02, -size * 0.46), Vector2(puff_size, puff_size)), false, puff_tint.darkened(0.06))
	var body_w := size * 0.34
	var body_h := size * 0.54
	var body := Rect2(pos - Vector2(body_w * 0.5, body_h * 0.5 + size * 0.02), Vector2(body_w, body_h))
	draw_rect(body.grow(2.0), Color("#11101a"))
	draw_rect(body, Color("#7b895d"))
	draw_rect(Rect2(body.position + Vector2(body_w * 0.30, 0.0), Vector2(body_w * 0.40, body_h)), Color("#d58a3a"))
	var cap := Rect2(body.position + Vector2(body_w * 0.10, -body_h * 0.14), Vector2(body_w * 0.80, body_h * 0.16))
	draw_rect(cap, Color("#3d4247"))
	draw_rect(Rect2(body.position + Vector2(body_w * 0.10, body_h * 0.99), Vector2(body_w * 0.80, body_h * 0.13)), Color("#3d4247"))
	draw_line(body.position + Vector2(body_w * 0.16, 3.0), body.position + Vector2(body_w * 0.16, body_h - 3.0), Color(1, 1, 1, 0.26), 1.5)
	draw_arc(pos + Vector2(0.0, -size * 0.05), size * 0.46, 0.0, TAU, 24, accent, 1.6, true)


## 隐身烟雾特效：Seedream 8 帧灰色像素烟团动画（不透明硬边、无淡出）。
## 地上的烟雾动画持续 1.0 秒（隐身/无敌仍 5 秒）；帧时序 30fps 下 [2,4,4,4,4,4,4,4] tick。
func _smoke_fx_frame(t: float) -> int:
	var acc := 0.0
	for i in SMOKE_FX_TICKS.size():
		acc += float(SMOKE_FX_TICKS[i]) / SMOKE_FX_FPS
		if t < acc:
			return i
	return SMOKE_FX_TICKS.size() - 1


func _draw_smoke_fx() -> void:
	var t: float = run.smoke_fx_time
	if t < 0.0:
		return
	var frame := _smoke_fx_frame(t)
	var col := frame % SMOKE_FX_COLS
	var row := frame / SMOKE_FX_COLS
	var center: Vector2 = run.smoke_fx_pos
	var size := Vector2.ONE * SMOKE_FX_DRAW_SIZE
	draw_texture_rect_region(SMOKE_FX_SHEET,
		Rect2(center.round() - size * 0.5, size),
		Rect2(col * SMOKE_FX_CELL, row * SMOKE_FX_CELL, SMOKE_FX_CELL, SMOKE_FX_CELL))


func _draw_item_icon(item: int, pos: Vector2, size: float) -> void:
	if item < 0 and PICKUP_ART.has(item):
		var source := Rect2(Vector2(PICKUP_ART[item]) * 64.0, Vector2.ONE * 64.0)
		draw_texture_rect_region(ATLAS, Rect2(pos - Vector2.ONE * size * 0.5, Vector2.ONE * size), source)
	elif item >= 0 and Data.has_item_art(item):
		var source := Rect2(Vector2(Data.item_art_cell(item)) * 64.0, Vector2.ONE * 64.0)
		draw_texture_rect_region(ATLAS, Rect2(pos - Vector2.ONE * size * 0.5, Vector2.ONE * size), source)
	else:
		var color := Data.item_color(item)
		draw_circle(pos, size * 0.31, Color("#282333"), true, -1, true)
		draw_arc(pos, size * 0.31, 0, TAU, 24, color, 2, true)
		_caption(Data.item(item).name.substr(0, 1), pos + Vector2(0, size * 0.14), color, roundi(size * 0.38))

func _caption(label: String, pos: Vector2, color: Color, size: int) -> void:
	var origin := pos - Vector2(font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x * 0.5, 0)
	draw_string_outline(font, origin, label, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 5, Color("#11101a"))
	draw_string(font, origin, label, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)

func _add_message(position: Vector2, message: String, color: Color) -> void:
	while messages.size() >= MAX_MESSAGES:
		messages.pop_front()
	messages.append({"pos": position, "text": message, "color": color, "age": 0.0})
