extends Node2D

const Dungeon = preload("res://dungeon.gd")
const Data = preload("res://data_registry.gd")
const Run = preload("res://run.gd")
const ArmedMotion = preload("res://armed_motion.gd")
const SideRun = preload("res://side_run.gd")
const KatanaRig = preload("res://katana_rig.gd")
const BladeSlashFx = preload("res://blade_slash_fx.gd")
const CombatFeedback = preload("res://combat_feedback.gd")
const SoulCards = preload("res://soul_cards.gd")
const CardArt = preload("res://card_art.gd")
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
# 烟雾动画（24° HD-2D 俯视透视重制）：4×2 精灵图，每格 96×96，8 帧灰色硬边像素烟团，30fps 下各帧持续 tick = [2,4,4,4,4,4,4,4]（共 1.0 秒）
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
const QI_COLS := 4
const QI_ROWS := 2
# 每帧占用的 30fps tick 数，合计 34 tick ≈ 1.133 s，对齐原剑气 1.15 s
const QI_FRAME_TICKS := [2.0, 3.0, 4.0, 5.0, 5.0, 5.0, 5.0, 5.0]
const QI3_CELL := 320.0
const QI3_FULL_CELL := 640.0
const QI3_ARC_RADIUS_640 := 193.0   # 2D 八向图集已按旧 3D 烘焙版落位/体量重烘（rebake_align3d.py）：沿用旧 3D 的 193，恢复同一世界尺度
const QI3_DIR_NAMES := ["E", "SE", "S", "SW", "W", "NW", "N", "NE"]
const QI3_SHEET_SIZE := Vector2(1280.0, 640.0)          # 320 版 4×2 图集
const QI3_CELL_UV := Vector2(0.25, 0.5)                 # 一格占图集的 UV 尺寸
const QI_PIXEL := 2.0                                   # 像素化：1 个像素点 = 2 画布像素（与主角 80→160 一致）
const QI_SLOT_COUNT := 8                                # 每层最多同时画 8 发剑气（含消散/残辉占用的槽）
const QI_DISSIPATE_TIME := 0.28                         # 撞硬材质后的消散动画时长（与 run.gd 一致）
const QI_AFTERGLOW_TIME := 0.50                         # 消散结束后的残辉时长（与 run.gd 一致）
const QI_AFTERGLOW_FRAME := 5                           # 残辉用的图集帧（最完整的月牙）
const QI_AFTERGLOW_ALPHA := 0.34                        # 残辉起始亮度（加色，峰值约 0.3）
const QI_COVER_CUT := 0.94                              # 被高物挡住时挖掉的比例（与实体着色器一致）
# 阴影动画（八向统一）：F1 短小 → F3 渐长 → F4–F5 最长最清晰 → F6 淡散 → F7 碎片 → F8 消失
const QI_SHADOW_ALPHA := [0.30, 0.42, 0.54, 0.64, 0.60, 0.40, 0.22, 0.06]
const QI_SHADOW_SCALE := [0.68, 0.80, 0.92, 1.05, 1.05, 0.95, 0.82, 0.62]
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
var _blade_slash_fx: BladeSlashFx
var _phantom_slash_fx: BladeSlashFx
var stealth_rim: StealthRim = StealthRim.new()
var stealth_body_opacity := 0.0      ## >0 时覆盖隐身本体不透明度下限（A+C 方案用 0.38；0=沿用宝物数据 0.2）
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
var reapers := ReaperTroop.new()
var phantoms := BossPhantom.new()
## 大房间的 HD-2D 场景；单屏房间、无渲染环境下为 null
var cavern: Cavern
var cavern_hold := 0                  ## 主城刚退出时，等它把视口设置还回来再建洞窟
var _qi3_cache := {}
var _qi_sh: Node2D
var _qi_back_slots: Array = []       ## 后层发光槽：飞得比主角远时用（被主角/敌人/摆件盖住）
var _qi_front_slots: Array = []      ## 前层发光槽：画在角色之上、高物遮挡层（_over）之下
var _qi_cover_tex: Texture2D
var _qi_fx: Node2D                     ## 撞墙消散时飞散的碎光（加色）


## 隐身烟雾的黑色描边层：用边缘 shader 只画人物轮廓外的一圈黑框，人物本体仍是 20% 透明
class StealthRim extends Node2D:
	var tex: Texture2D
	var src := Rect2()
	var dest := Rect2()
	func _draw() -> void:
		if tex != null:
			draw_texture_rect_region(tex, dest, src)


class QiDraw extends Node2D:
	var bf: Node
	var shadow_only := false
	func _draw() -> void:
		if bf != null and shadow_only:
			bf._draw_wave_shadows(self)


## 剑气发光槽：一槽一份独立 ShaderMaterial（逐帧写 rect/cell/fade 等 uniform），一槽只画一发剑气
class QiSlot extends Node2D:
	var bf: Node
	var mat: ShaderMaterial
	var state := {}
	func _draw() -> void:
		if bf != null and not state.is_empty():
			bf._draw_wave_sprite(self, mat, state)


## 撞墙消散的碎光层：加色小块从月牙轮廓上炸开、拖尾下坠
class QiFxDraw extends Node2D:
	var bf: Node
	func _draw() -> void:
		if bf != null:
			bf._draw_qi_fx(self)


var view_focus := Vector2.ZERO        ## 镜头对准的地图位置
var _view_revision := -1
var _over := Node2D.new()             ## 高物层：半透明地盖在被挡住的角色上
var _over_alpha := 0.0
var _xray := Node2D.new()             ## 高物遮挡 X 光层：被身前高物挡住的那部分敌人画成白色半透明（盖在 _over 之上）
var _xray_mat := ShaderMaterial.new()
var _front := ColorRect.new()         ## 洞顶垂挂的前景：盖在角色上、后期之下
var _post := ColorRect.new()          ## 移轴、暗角、色散、颗粒：盖在场景和角色上、界面之下
var _entity_mat := ShaderMaterial.new()
var _flat_mat := ShaderMaterial.new()  ## 单屏房间用：没有灯光，只管挨打闪白
var _base := Transform2D.IDENTITY     ## 当前正在画的东西的透视，见 plant()
const SCREEN_CENTER := Vector2(480, 300)
const OVER_ALPHA := 0.55
const XRAY_ALPHA := 0.55              ## 被高物挡住的敌人画成白色半透明的浓度
const BIG_FLASH := 0.6                ## Boss 占大半个画面，全白太刺眼
const SHADE_FOOT := 5.0               ## 主角脚底在判定圆心下面几像素
var _light := SpiderBaker.light()

func _ready() -> void:
	texture_filter = TEXTURE_FILTER_NEAREST
	background.texture_filter = TEXTURE_FILTER_LINEAR
	background.z_index = -1
	add_child(background)
	background.draw.connect(_draw_room)
	add_child(katana)
	_blade_slash_fx = BladeSlashFx.new()
	add_child(_blade_slash_fx)
	_phantom_slash_fx = BladeSlashFx.new()
	add_child(_phantom_slash_fx)
	var stealth_mat := ShaderMaterial.new()
	stealth_mat.shader = preload("res://shaders/stealth_rim.gdshader")
	stealth_rim.material = stealth_mat
	stealth_rim.texture_filter = TEXTURE_FILTER_NEAREST
	stealth_rim.visible = false
	add_child(stealth_rim)
	# Rasterize the rig at the source pixel scale, then upscale like the frame atlas.
	side_run_view.size = Vector2i(72, 44)
	side_run_view.transparent_bg = true
	side_run_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(side_run_view)
	side_run.position = Vector2(36, 34)
	side_run_view.add_child(side_run)
	run.notice.connect(_add_message)
	_entity_mat.shader = preload("res://cavern/entities.gdshader")
	_flat_mat.shader = preload("res://shaders/entity_flat.gdshader")
	material = _flat_mat
	spiders.field = self
	add_child(spiders)
	reapers.field = self
	add_child(reapers)
	phantoms.field = self
	add_child(phantoms)
	# —— 剑气三层：贴地阴影（垫在所有角色之下）/ 后层发光（被主角、敌人、摆件盖住）/ 前层发光（角色之上、高物遮挡层之下） ——
	_qi_sh = QiDraw.new()
	_qi_sh.bf = self
	_qi_sh.shadow_only = true
	_qi_sh.show_behind_parent = true                     # 贴地投影画在战场本体（角色/摆件）之前
	var qi_sh_mat := ShaderMaterial.new()
	qi_sh_mat.shader = preload("res://shaders/qi_shadow.gdshader")
	_qi_sh.material = qi_sh_mat
	add_child(_qi_sh)
	for i in QI_SLOT_COUNT:
		_qi_back_slots.append(_new_qi_slot(true))
	for i in QI_SLOT_COUNT:
		_qi_front_slots.append(_new_qi_slot(false))
	_qi_fx = QiFxDraw.new()
	_qi_fx.bf = self
	var qi_fx_mat := CanvasItemMaterial.new()
	qi_fx_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_qi_fx.material = qi_fx_mat
	add_child(_qi_fx)                                    # 碎光在发光槽之后、高物遮挡层之前
	_over.visible = false
	_over.draw.connect(_draw_over)
	add_child(_over)                                     # 高物遮挡层：在前后层发光之后 —— 摆件能盖住剑气
	_xray.visible = false
	_xray.draw.connect(_draw_xray)
	_xray_mat.shader = preload("res://cavern/xray.gdshader")
	_xray_mat.set_shader_parameter("xray_alpha", XRAY_ALPHA)
	_xray.material = _xray_mat
	add_child(_xray)                                     # X 光层：被高物挡住的敌人只留白色半透明剪影，在遮挡层之上、洞顶前景之下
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
		for mat: ShaderMaterial in [_entity_mat, spiders.over.material, _xray_mat]:
			mat.set_shader_parameter("cover_tex", cavern.over_view.get_texture())
		_qi_cover_tex = cavern.over_view.get_texture()
		for mat: ShaderMaterial in _qi_materials(true):
			mat.set_shader_parameter("cover_tex", _qi_cover_tex)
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
	material = _flat_mat
	_base = Transform2D.IDENTITY
	katana.base = _base
	katana.use_parent_material = false
	background.visible = true
	_over.visible = false
	_xray.visible = false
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

## 扇形补偿（v4）：HD-2D 径向透视下「世界直线」在屏幕上会沿透视方向扇形偏斜
## （玩家离消失点越远越明显：正下会向右斜、正上会向左斜）。这里把屏幕上的瞄准方向 aim
## （8 向罗盘方向，屏幕坐标）换算成世界发射方向：取屏幕直线 S0 + aim*t，经 to_map 逆变换
## 求世界方向。玩家在屏幕中心（消失点）时补偿角为 0；非 HD-2D（cavern == null）原样返回。
const FAN_PROBE := 120.0
func fan_world_dir(origin: Vector2, aim: float) -> Vector2:
	var aim_v := Vector2.from_angle(aim)
	if cavern == null:
		return aim_v
	var s0 := to_screen(origin)
	var w1 := to_map(s0 + aim_v * FAN_PROBE)
	var d := w1 - origin
	return d.normalized() if d.length_squared() > 1e-8 else aim_v

## fan_world_dir 的逆：世界点 target 相对 origin 在屏幕上的方向（屏幕系罗盘角）。追击锁定时把世界方向换回瞄准系。
func screen_angle_to(origin: Vector2, target: Vector2) -> float:
	if cavern == null:
		var dv := target - origin
		return dv.angle() if dv.length_squared() > 1e-8 else 0.0
	var d := to_screen(target) - to_screen(origin)
	return d.angle() if d.length_squared() > 1e-8 else 0.0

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
		masked.append([enemy.pos, _enemy_cover_half(enemy)])
		if enemy.ai != "spider":
			others.append(enemy.pos)
	# 剑气也算遮挡物：飞过高物身后时把该高物打开，高物层（over_view）才能盖住剑气
	var waves: Array[Vector2] = []
	for wave: Run.Shot in run.waves:
		if wave.life > 0.0 and wave.dissipate <= 0.0:
			waves.append(wave.pos)
	var active := cavern.update_occluders(run.player.pos, others, masked, waves)
	_over_alpha = move_toward(_over_alpha, OVER_ALPHA if active else 0.0, get_process_delta_time() * 5.0)
	_over.visible = _over_alpha > 0.0
	# 有敌人被高物挡住时，把被挡住的那部分画成白色半透明剪影（每帧重画，姿势跟着敌人走）
	var xray := false
	for enemy: Run.Enemy in run.enemies:
		if (enemy.hp > 0.0 or enemy.death > 0.0) and cavern.covers(enemy.pos, _enemy_cover_half(enemy)):
			xray = true
			break
	# 龙族穿透剑气飞到高物后面时，同样把被挡住的部分画成白色半透明剪影（X 光层）
	if not xray:
		for wave: Run.Shot in run.waves:
			if _qi_xray_covered(wave):
				xray = true
				break
	_xray.visible = xray
	if xray:
		_xray.queue_redraw()
	var view := cavern.over_view
	if not _over.visible and not cavern.any_occluder():
		view.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	var size := _over_view_size()
	if view.size != size:
		view.size = size
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_over.queue_redraw()

## 按可见逻辑画布的宽高比计算高物层像素尺寸，避免窗口与逻辑画布比例不同（如 16:10 跑在 16:9 窗口）时拉伸错位
func _over_view_size() -> Vector2i:
	var rect_size := get_viewport_rect().size
	var win_size := Vector2(get_viewport().size)
	if rect_size.x < 1.0 or rect_size.y < 1.0 or win_size.x < 1.0 or win_size.y < 1.0:
		return get_viewport().size
	var fit := minf(win_size.x / rect_size.x, win_size.y / rect_size.y)
	return Vector2i(maxi(1, roundi(rect_size.x * fit)), maxi(1, roundi(rect_size.y * fit)))

func _draw_over() -> void:
	if cavern == null:
		return
	var rect := get_viewport_rect()
	_over.draw_texture_rect(cavern.over_view.get_texture(),
		Rect2(-_over.get_global_transform().origin, rect.size), false, Color(1, 1, 1, _over_alpha))

## 敌人「会被身前高物挡住」的判定半宽（地图像素）：决定要不要把挡路的高物算进遮挡层、以及挖掉多少
func _enemy_cover_half(enemy: Run.Enemy) -> float:
	if enemy.ai == "spider":
		return spiders.half_width(enemy)
	if ReaperAi.rigged(enemy):
		return reapers.half_width(enemy)
	if enemy.ai == "soldier":
		return maxf(enemy.radius * 1.6, 24.0)
	if run.dungeon.theme == 1 and enemy.type == Run.EnemyType.BOSS:
		return enemy.radius * 2.0
	return maxf(enemy.radius * 1.4, 10.0)


## X 光层绘制：只画当前正被高物挡住的敌人（着色器再按高物层 alpha 只留被挡像素 → 白色半透明）
func _draw_xray() -> void:
	if cavern == null:
		return
	var on: CanvasItem = _xray
	for enemy: Run.Enemy in run.enemies:
		if enemy.hp <= 0.0 and enemy.death <= 0.0:
			continue                                        # 存活或正在淡出的尸体
		if not cavern.covers(enemy.pos, _enemy_cover_half(enemy)):
			continue
		_draw_enemy_xray(on, enemy)
	on.draw_set_transform_matrix(Transform2D.IDENTITY)
	_draw_qi_xray(on)


## 龙族穿透剑气是否被高物挡住（与发光槽的 cover_cut 判定完全一致）
func _qi_xray_covered(wave: Run.Shot) -> bool:
	if cavern == null or not wave.pierce:
		return false
	var m := _wave_metrics(wave)
	if m.is_empty():
		return false
	return cavern.covers(wave.pos, float(m.radius) * 1.2)


## 穿透剑气的 X 光剪影：与发光槽同一格贴图、同一矩形，交给 _xray 的 xray.gdshader 只保留被高物盖住的像素并输出白色半透明
func _draw_qi_xray(on: CanvasItem) -> void:
	for wave: Run.Shot in run.waves:
		if not wave.pierce:
			continue
		var st := _qi_wave_state(wave)
		if st.is_empty() or float(st.cut) <= 0.0:
			continue
		var sheet := _qi3_sheet(run.player.branch, int(st.di))
		if sheet == null:
			continue
		var ss: float = st.px_size
		var region := Rect2(st.cell_origin * QI3_SHEET_SIZE, Vector2(QI3_CELL, QI3_CELL))
		on.draw_texture_rect_region(sheet, Rect2(st.origin, Vector2(ss, ss)), region, Color(1.0, 1.0, 1.0, float(st.fade)))


func _draw_enemy_xray(on: CanvasItem, enemy: Run.Enemy) -> void:
	# 和正常绘制一样先套 HD-2D 透视（plant 的同一矩阵：按 near 缩放 + to_screen 摆位）。
	# 每次绘制都显式重设：draw_set_transform_matrix 在同一次 draw pass 里会残留到下一只怪，
	# 而蜘蛛/葬刀蛛的 draw_xray 内部会再覆盖成各自的 grid_at，所以这里先兜底设好，骷髅 / 母蛛 / 白圆才不会被画错位置。
	var k: float = _near(enemy.pos)
	on.draw_set_transform_matrix(Transform2D(0.0, Vector2(k, k), 0.0, to_screen(enemy.pos) - position - enemy.pos * k))
	var fade := 1.0 if enemy.hp > 0.0 else clampf(enemy.death / 0.3, 0.0, 1.0)
	if enemy.ai == "soldier" and skeleton_squad != null:
		var foot := enemy.pos + Vector2(0.0, enemy.radius * 0.6)
		if skeleton_squad.draw_xray(on, enemy, foot, Color(1.0, 1.0, 1.0, fade)):
			return
	if enemy.ai == "spider":
		spiders.draw_xray(on, enemy)
		return
	if ReaperAi.rigged(enemy) and reapers.ready_for(enemy):
		reapers.draw_xray(on, enemy)
		return
	if run.dungeon.theme == 1 and enemy.type == Run.EnemyType.BOSS:
		_draw_broodmother_xray(on, enemy)
		return
	on.draw_circle(enemy.pos, maxf(enemy.radius, 8.0), Color(1.0, 1.0, 1.0, fade))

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
		player_motion_heading = run._world_dir_screen_angle(run.player.dash_dir)
	elif run.mode == Run.Mode.PLAY and not run.cards.cast.is_empty():     # 大卡起手：转过去对着要打的方向
		player_motion_heading = run.cards.cast.angle
		player_facing_row = _facing_row(player_motion_heading)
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
		_update_qi_layers()
		if _blade_slash_fx != null:
			_blade_slash_fx.cancel_all()
		if _phantom_slash_fx != null:
			_phantom_slash_fx.cancel_all()
		return
	_sync_cavern(dt)
	_update_qi_layers()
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
	_sync_blade_slash_fx(dt)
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
	skeleton_squad.refresh(run, dt if run.mode == Run.Mode.PLAY and not combat_feedback.frozen() else 0.0)   # 顿帧时骨架也定住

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
	combat_feedback.draw_ground(self)
	spiders.draw_marks(self)
	reapers.draw_marks(self)
	spiders.draw_shades(self)
	reapers.draw_shades(self)
	_draw_card_skills()
	plant(run.player.pos)
	_draw_player_shade()
	var ahead: Array[Run.Enemy] = []                    # 站在主角前面的蜘蛛，画在主角之后
	var spread: Array[Run.Enemy] = run.enemies.duplicate()
	spread.sort_custom(func(a: Run.Enemy, b: Run.Enemy) -> bool: return a.pos.y < b.pos.y)
	for enemy in spread:
		if enemy.ai in ["spider", "reaper", "colossus"] and enemy.pos.y > run.player.pos.y:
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
	phantoms.draw(self, false)
	plant(run.player.afterimage_pos if run.player.blink > 0.0 and run.player.hp > 0.0 else run.player.pos)
	_draw_player()
	for enemy in ahead:
		plant(enemy.pos)
		_draw_enemy(enemy)
	phantoms.draw(self, true)
	reapers.draw_rocks(self)
	plant(run.smoke_fx_pos)
	_draw_smoke_fx()
	plant(run.player.pos)
	_draw_branch_fx()
	_draw_counter_fx()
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


func _qi3_sheet(branch: int, di: int) -> Texture2D:
	var variant := "base"
	if branch == Run.BRANCH_DRAGON:
		variant = "gold"
	elif branch != 0:
		variant = "red"
	# 图集以原始 PNG 字节存成 .bin（不经导入管线，像素与烘焙产物逐字节一致）；随 export_presets 的 include_filter 打进 PCK
	var path := "res://assets/fx/qi3d/%s_%s.bin" % [variant, QI3_DIR_NAMES[di]]
	if not _qi3_cache.has(path):
		var img := Image.new()
		var bytes := FileAccess.get_file_as_bytes(path)
		if bytes.is_empty() or img.load_png_from_buffer(bytes) != OK:
			push_error("剑气图集读取失败：" + path)
		else:
			img.convert(Image.FORMAT_RGBA8)
			_qi3_cache[path] = ImageTexture.create_from_image(img)
	if not _qi3_cache.has(path):
		return null
	return _qi3_cache[path] as Texture2D


func _draw_wave(_wave: Run.Shot) -> void:
	pass  # 八向图集剑气：改由 _qi_back_slots / _qi_front_slots 两层发光槽按深度前后绘制，见 _update_qi_layers


## 剑气用到的全部 ShaderMaterial（cover_tex 要和实体着色器一起指到高物层）
func _qi_materials(with_shadow := true) -> Array:
	var out: Array = []
	if with_shadow and _qi_sh != null and _qi_sh.material is ShaderMaterial:
		out.append(_qi_sh.material)
	for slot in _qi_back_slots + _qi_front_slots:
		out.append((slot as QiSlot).mat)
	return out


## 新建一个发光槽。behind = true 的槽画在战场本体之前（被主角/敌人/摆件盖住）
func _new_qi_slot(behind: bool) -> QiSlot:
	var slot := QiSlot.new()
	slot.bf = self
	slot.mat = ShaderMaterial.new()
	slot.mat.shader = preload("res://shaders/qi_glow.gdshader")
	slot.mat.set_shader_parameter("pixel", QI_PIXEL)
	slot.material = slot.mat
	slot.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR      # 4×4 采样点靠线性过滤取平均
	slot.visible = false
	if behind:
		slot.show_behind_parent = true                         # 后层：垫在角色/摆件之下
	add_child(slot)
	if not behind and _over != null and _over.get_parent() == self:
		move_child(slot, _over.get_index())                     # 前层排在 _over 之前：高物遮挡层能盖住它
	return slot


## 每帧把当前剑气按深度分到后层 / 前层槽位
## 后层：剑气贴地点比主角靠北（飞远了）——主角挡住剑气末端；前层：飞向镜头——剑气压在角色之上
func _update_qi_layers() -> void:
	var back: Array = []
	var front: Array = []
	for wave: Run.Shot in run.waves:
		var st := _qi_wave_state(wave)
		if st.is_empty():
			continue
		if bool(st.behind):
			back.append(st)
		else:
			front.append(st)
	_assign_qi_slots(_qi_back_slots, back)
	_assign_qi_slots(_qi_front_slots, front)
	if _qi_sh != null:
		_qi_sh.queue_redraw()
	if _qi_fx != null:
		_qi_fx.queue_redraw()


func _assign_qi_slots(slots: Array, states: Array) -> void:
	for i in slots.size():
		var slot: QiSlot = slots[i]
		var st: Dictionary = states[i] if i < states.size() else {}
		slot.state = st
		var vis := not st.is_empty()
		if slot.visible != vis:
			slot.visible = vis
		if vis:
			slot.queue_redraw()


## 剑气这一帧的全部绘制参数（发光槽 & 阴影层共用）：帧、方向、像素化栅格、深度前后、高物遮挡
func _qi_wave_state(wave: Run.Shot) -> Dictionary:
	var m := _wave_metrics(wave)
	if m.is_empty():
		return {}
	var age: float = m.age
	var fade := clampf(wave.life / 0.32, 0.0, 1.0) * float(m.fade_in) * WAVE_OPACITY
	var radius: float = m.radius
	var center: Vector2 = m.center
	var scale := 1.0
	var shadow := true
	# 按 30fps tick 进度取 8 帧之一
	var ticks: float = age * wave.max_life * 30.0
	var frame := 0
	for i in QI_FRAME_TICKS.size():
		if ticks >= float(QI_FRAME_TICKS[i]):
			ticks -= float(QI_FRAME_TICKS[i])
			frame = i + 1
	frame = clampi(frame, 0, 7)
	if wave.afterglow > 0.0:
		# 残辉：消散结束后留在撞击处的月牙余辉，短暂亮起再缓慢暗下去，略向外扩
		var ap := clampf(1.0 - wave.afterglow / QI_AFTERGLOW_TIME, 0.0, 1.0)
		fade = QI_AFTERGLOW_ALPHA * smoothstep(0.0, 0.12, ap) * pow(1.0 - ap, 1.5)
		frame = QI_AFTERGLOW_FRAME
		scale = 1.16 + 0.16 * ap
		shadow = false
	elif wave.dissipate > 0.0:
		# 消散动画：停在撞击处，贴图快速推进到碎散帧（6→7）+ 整体外扩 + 渐隐（另叠 _qi_fx 碎光）
		var dp := clampf(1.0 - wave.dissipate / QI_DISSIPATE_TIME, 0.0, 1.0)
		fade = pow(1.0 - dp, 1.35) * WAVE_OPACITY
		frame = clampi(int(round(lerpf(float(frame), 7.0, clampf(dp * 1.45, 0.0, 1.0)))), 0, 7)
		scale = 1.0 + 0.22 * ease(dp, 0.4)
		shadow = dp < 0.5
	if fade <= 0.01:
		return {}
	# 八分象限选图（0°=E，顺时针每 45° 一向），不旋转贴图。档位由出波时按屏幕罗盘锁定（wave.qi_di），
	# 不再拿世界速度角去凑——玩家离屏幕中心较远时扇角补偿会把世界角推出本象限（如屏幕正下被算成 115°→选 SW）。
	var di: int = run._wave_di(wave)
	var sangle: float = float(di) * PI * 0.25
	# HD-2D 下乘 near(wave.pos)，位置走 to_screen（图层的局部坐标与 battlefield 相同）
	var k := _near(wave.pos) if cavern != null else 1.0
	var sc := (to_screen(center) - position) if cavern != null else center
	var size := QI3_FULL_CELL * radius * k / QI3_ARC_RADIUS_640 * scale
	# —— 像素化：目标方块在画布像素里对齐到 2px 栅格 ——
	# 像素栅格直接取战场局部坐标（= 画面内容像素）；不经过 SCREEN_UV / 屏幕分辨率，
	# PC 窗口拉伸（CANVAS_ITEMS）下渲染目标比画面大，靠屏幕像素算栅格会整块错位
	var corner: Vector2 = sc - Vector2(size, size) * 0.5
	var px_size: float = maxf(QI_PIXEL, roundf(size / QI_PIXEL) * QI_PIXEL)
	var px_origin: Vector2 = (corner / QI_PIXEL).round() * QI_PIXEL
	# —— 深度：用剑气本体位置（判定中心）的地图 y 与主角脚底比 ——
	#    朝上 / 斜上（N / NW / NE）：剑气飞到主角身后，主角遮住剑气末端；
	#    朝下 / 横向（S / SE / SW / E / W）：剑气压在主角之前
	var behind: bool = float(wave.pos.y) < float(run.player.pos.y) - 4.0
	# —— 高物遮挡：剑气的贴地点站在摆件身后时，按高物层把被挡的像素挖掉 ——
	var cut := 0.0
	if cavern != null and cavern.covers(wave.pos, radius * 1.2):
		cut = QI_COVER_CUT
	return {
		"fade": fade, "angle": sangle, "frame": frame, "di": di, "k": k, "sc": sc, "size": size, "radius": radius,
		"behind": behind, "cut": cut, "shadow": shadow,
		"origin": px_origin, "px_origin": px_origin, "px_size": px_size,
		"cell_origin": Vector2(float(frame % QI_COLS), float(frame / QI_COLS)) * QI3_CELL_UV,
	}


## 消散碎光：撞硬材质后从月牙轮廓上向外飞散的加色像素块（按 wave 位置/序号确定性生成，不占用 run 的随机数）
func _wave_frame(wave: Run.Shot) -> int:
	return Run.qi_frame_at(clampf(wave.max_life - wave.life, 0.0, wave.max_life))


func _draw_qi_fx(c: CanvasItem) -> void:
	for wave: Run.Shot in run.waves:
		if wave.dissipate <= 0.0:
			continue
		var m := _wave_metrics(wave)
		if m.is_empty():
			continue
		var dp := clampf(1.0 - wave.dissipate / QI_DISSIPATE_TIME, 0.0, 1.0)
		var center: Vector2 = m.center
		var di: int = run._wave_di(wave)
		var sangle: float = float(di) * PI * 0.25
		var radius: float = m.radius
		var dir := Vector2.from_angle(sangle)
		var tint: Color = (wave.color as Color).lerp(Color.WHITE, 0.55)
		var k := _near(wave.pos) if cavern != null else 1.0
		var s0: Vector2 = (to_screen(center) - position) if cavern != null else center
		var spread := 1.0 + 0.22 * ease(dp, 0.4)
		# 逐向轮廓（贴图格/屏幕坐标，R 单位）：碎光从月牙实际可见轮廓上飞出
		var local := Run.qi_outline(di, _wave_frame(wave))
		var n := local.size()
		if n <= 0:
			continue
		for i in 16:
			# 确定性随机：围绕轮廓取起点，沿径向外飞并带一点前冲/下坠
			var rnd_a := fposmod(sin(float(i) * 12.9898 + wave.pos.x * 0.0137 + wave.pos.y * 0.0071) * 43758.5453, 1.0)
			var rnd_b := fposmod(sin(float(i) * 78.233 + wave.pos.x * 0.0077 + wave.pos.y * 0.0191) * 15731.743, 1.0)
			var rnd_c := fposmod(sin(float(i) * 39.346 + wave.pos.x * 0.0311 + wave.pos.y * 0.0117) * 24634.6345, 1.0)
			var base: Vector2 = local[(i * 5) % n]
			var out_dir := base.normalized()
			var life_p := clampf((dp - rnd_a * 0.25) / 0.75, 0.0, 1.0)
			if life_p <= 0.0 or life_p >= 1.0:
				continue
			var off: Vector2 = base * (radius * spread) + out_dir * ((8.0 + 26.0 * rnd_b) * ease(life_p, 0.55)) + dir * (10.0 * life_p) + Vector2(0.0, 6.0 * life_p * life_p)
			var pos: Vector2 = s0 + off * k
			pos = (pos / QI_PIXEL).round() * QI_PIXEL
			var block: float = maxf(QI_PIXEL, roundf((5.0 - 2.0 * life_p) * k / QI_PIXEL) * QI_PIXEL)
			var a := pow(1.0 - life_p, 1.3) * (0.55 + 0.45 * rnd_c)
			c.draw_rect(Rect2(pos - Vector2(block, block) * 0.5, Vector2(block, block)), Color(tint, a))


## 发光槽绘制：图集一格（320）+ 着色器做像素块采样 / 高物遮挡 / 渐隐
func _draw_wave_sprite(c: CanvasItem, mat: ShaderMaterial, st: Dictionary) -> void:
	var sheet := _qi3_sheet(run.player.branch, int(st.di))
	if sheet == null:
		return
	mat.set_shader_parameter("rect_origin", st.px_origin)
	mat.set_shader_parameter("rect_size", float(st.px_size))
	mat.set_shader_parameter("cell_origin", st.cell_origin)
	mat.set_shader_parameter("cell_size", QI3_CELL_UV)
	mat.set_shader_parameter("fade", float(st.fade))
	mat.set_shader_parameter("cover_cut", float(st.cut))
	# 高物遮挡层（over_view）是按整个画面内容画的：画布像素 → 高物层 UV
	var cover_scale := _qi_cover_uv_scale()
	mat.set_shader_parameter("cover_uv_scale", cover_scale)
	mat.set_shader_parameter("cover_origin_uv", get_global_transform_with_canvas().origin * cover_scale)
	var ss: float = st.px_size
	var region := Rect2(st.cell_origin * QI3_SHEET_SIZE, Vector2(QI3_CELL, QI3_CELL))
	c.draw_texture_rect_region(sheet, Rect2(st.origin, Vector2(ss, ss)), region, Color.WHITE)


## 阴影动画层：随帧变化的贴地柔和投影（F1 短小 → F4–F5 最长最清晰 → F6 淡散 → F8 消失）；被高物挡住的部分由着色器挖掉
## 画面内容像素 → 高物遮挡层 UV 的比例（over_view 贴图铺满整个画面内容区域）
func _qi_cover_uv_scale() -> Vector2:
	var rect := get_viewport_rect().size
	if rect.x < 1.0 or rect.y < 1.0:
		return Vector2.ONE
	return Vector2(1.0 / rect.x, 1.0 / rect.y)


func _draw_wave_shadows(c: CanvasItem) -> void:
	for wave: Run.Shot in run.waves:
		var st := _qi_wave_state(wave)
		if st.is_empty() or not bool(st.get("shadow", true)):
			continue
		var frame: int = st.frame
		var fade: float = st.fade
		var size: float = st.size
		var sc: Vector2 = st.sc
		var sh_a := float(QI_SHADOW_ALPHA[frame])
		if sh_a <= 0.005:
			continue
		var grow := float(QI_SHADOW_SCALE[frame])
		var dirv := Vector2.from_angle(float(st.angle))
		# 阴影落点：月牙正下方偏尾焰一侧；24° 俯角 → 椭圆 (rx : ry ≈ 3.4 : 1)
		var sh_c := sc + dirv * (size * 0.04) + Vector2(0.0, size * 0.27)
		var rx := size * 0.40 * grow
		var ry := size * 0.115 * grow
		var cover_scale := _qi_cover_uv_scale()
		var cover_off: Vector2 = c.get_global_transform_with_canvas().origin
		for ring in 9:
			var tt := 1.0 - float(ring) / 9.0
			var rr := 0.34 + 0.66 * tt
			var a := sh_a * (0.08 + 0.20 * tt) * fade
			var pts := PackedVector2Array()
			var cols := PackedColorArray()
			var uvs := PackedVector2Array()
			for i in 32:
				var ang := TAU * float(i) / 32.0
				var pt := sh_c + Vector2(cos(ang) * rx * rr, sin(ang) * ry * rr)
				pts.append(pt)
				cols.append(Color(0.015, 0.022, 0.036, a))
				uvs.append((pt + cover_off) * cover_scale)
			c.draw_polygon(pts, cols, uvs)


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

## 反击动作的图集帧：蓄力/判定体/收招用「起势→居合架势」30 帧（判定体与收招停在最后一帧），突进斩用 40 帧旋斩
func _counter_sheet_frame() -> Dictionary:
	var p := run.player
	var row := _facing_row(p.counter_angle)
	var tex: Texture2D = CHARGE_BREATH_SHEET
	var frame := 0
	var cell := CHARGE_BREATH_CELL
	var columns := CHARGE_BREATH_COLUMNS
	var rows_per_dir := CHARGE_BREATH_ROWS_PER_DIR
	if p.counter_state == Run.COUNTER_DASH:
		tex = CHARGE_SLASH_SHEET
		frame = clampi(int(p.counter_time * CHARGE_SLASH_FPS), 0, CHARGE_SLASH_FRAMES - 1)
		cell = CHARGE_SLASH_CELL
		columns = CHARGE_SLASH_COLUMNS
		rows_per_dir = CHARGE_SLASH_ROWS_PER_DIR
	elif p.counter_state == Run.COUNTER_CHARGE:
		frame = clampi(int(p.counter_time * CHARGE_SLASH_FPS), 0, CHARGE_BREATH_CHARGE_FRAMES - 1)
	else:
		frame = CHARGE_BREATH_FRAMES - 1
	var column := frame % columns
	var sprite_row := row * rows_per_dir + floori(frame / float(columns))
	return {
		"tex": tex,
		"src": Rect2(column * cell, sprite_row * cell, cell, cell),
		"frame": frame,
		"row": row,
	}


func _counter_ghost() -> float:
	return run.smoke_opacity() if run.player.stealth_time > 0.0 else 1.0


func _draw_counter_pose(pos: Vector2) -> void:
	var p := run.player
	var cf := _counter_sheet_frame()
	var tex: Texture2D = cf["tex"]
	var src: Rect2 = cf["src"]
	var frame: int = cf["frame"]
	var row: int = cf["row"]
	if p.counter_state == Run.COUNTER_DASH:
		var ghost := _counter_ghost()
		# 残影：沿突进路径铺 4 个更早的旋斩帧，越靠后越淡
		var trail: Array[Vector2] = p.counter_trail
		var count := mini(trail.size() - 1, 4)
		for i in range(1, count + 1):
			var pt: Vector2 = trail[trail.size() - 1 - i]
			var old_frame := clampi(frame - i * 2, 0, CHARGE_SLASH_FRAMES - 1)
			var old_src := Rect2((old_frame % CHARGE_SLASH_COLUMNS) * CHARGE_SLASH_CELL,
				(row * CHARGE_SLASH_ROWS_PER_DIR + floori(old_frame / float(CHARGE_SLASH_COLUMNS))) * CHARGE_SLASH_CELL,
				CHARGE_SLASH_CELL, CHARGE_SLASH_CELL)
			draw_texture_rect_region(CHARGE_SLASH_SHEET,
				Rect2(pt.round() - ArmedMotion.ANCHOR, ArmedMotion.SIZE), old_src,
				Color(0.72, 0.93, 1.0, 0.30 * ghost / float(i)))
		# 速度线：顺着突进方向往后拉出的流线，前 0.55 秒最亮
		var fade := clampf(1.0 - p.counter_time / 0.55, 0.0, 1.0) * ghost
		if fade > 0.01:
			var dir := p.counter_dir
			var side := dir.orthogonal()
			for i in 4:
				var off := (float(i) - 1.5) * 9.0
				var length := 44.0 + 12.0 * float(i % 2)
				var start := pos + side * off - dir * (10.0 + float(i % 2) * 14.0)
				draw_line(start, start - dir * length, Color(0.72, 0.94, 1.0, 0.30 * fade), 2.4, true)
			draw_circle(pos - dir * 8.0, 22.0, Color(0.55, 0.86, 1.0, 0.10 * fade), true, -1.0, true)
	draw_texture_rect_region(tex, Rect2(pos.round() - ArmedMotion.ANCHOR, ArmedMotion.SIZE), src, _player_tint())


## 反击特效：判定体光弧、弹反瞬间的星芒/扩散环、突进斩旋斩弧光；都画在角色与敌人之上
func _draw_counter_fx() -> void:
	var p := run.player
	if p.hp <= 0.0:
		return
	var pos := p.pos
	var ghost := _counter_ghost()
	if p.counter_state == Run.COUNTER_GUARD:
		var dir_angle := p.counter_dir.angle()
		var start := run._counter_num("guard_start", 16.0)
		var length := run._counter_num("guard_length", 38.0)
		var radius := start + length * 0.5
		var tleft := clampf(1.0 - p.counter_time / Run.COUNTER_GUARD_TIME, 0.0, 1.0)
		var pulse := 0.68 + 0.32 * sin(run.time * 46.0)
		for i in 3:
			draw_arc(pos, radius + float(i) * 4.0, dir_angle - 0.92 + float(i) * 0.08, dir_angle + 0.92 - float(i) * 0.08, 20,
				Color(0.60, 0.92, 1.0, (0.12 + 0.14 * tleft) * pulse * ghost * (1.0 - 0.22 * float(i))),
				6.0 - 1.4 * float(i), true)
		draw_arc(pos, radius - 5.0, dir_angle - 0.62, dir_angle + 0.62, 16,
			Color(0.95, 0.99, 1.0, (0.36 + 0.42 * pulse) * (0.35 + 0.65 * tleft) * ghost), 2.4, true)
		# 判定体两端的卡口刻度，明确这段弧就是前向拦截范围
		var tangent := p.counter_dir.orthogonal()
		for sgn: float in [-1.0, 1.0]:
			var edge_dir := Vector2.from_angle(dir_angle + sgn * 0.92)
			var edge := pos + edge_dir * radius
			draw_line(edge - tangent * 4.0, edge + tangent * 4.0, Color(0.88, 0.98, 1.0, 0.70 * ghost), 2.0, true)
	if run.counter_parry_time >= 0.0:
		var a := clampf(run.counter_parry_time / 0.24, 0.0, 1.0)
		var c := run.counter_parry_pos
		var fade := 1.0 - a
		var ring := 10.0 + 34.0 * a
		draw_circle(c, ring * 0.65, Color(0.80, 0.96, 1.0, 0.10 * fade * ghost), true, -1.0, true)
		draw_arc(c, ring, 0.0, TAU, 32, Color(0.82, 0.97, 1.0, 0.85 * fade * ghost), 2.0 + 1.6 * fade, true)
		draw_arc(c, ring * 1.25, 0.0, TAU, 28, Color(1.0, 0.86, 0.45, 0.55 * fade * ghost), 1.8, true)
		var ang := run.counter_parry_dir.angle()
		for k in 2:
			var a0 := ang + (0.0 if k == 0 else PI * 0.5)
			var stretch := 1.0 if k == 0 else 0.58
			var reach := (13.0 + 26.0 * a) * stretch
			draw_line(c - Vector2.from_angle(a0) * reach, c + Vector2.from_angle(a0) * reach,
				Color(1.0, 1.0, 1.0, 0.82 * fade * ghost), 2.6, true)
		draw_circle(c, 5.5 * fade + 2.0, Color(1.0, 1.0, 1.0, 0.95 * fade * ghost), true, -1.0, true)
	if p.counter_state == Run.COUNTER_DASH and p.counter_time <= 0.62:
		var u := clampf(p.counter_time / 0.62, 0.0, 1.0)
		var fade := (1.0 - smoothstep(0.55, 1.0, u)) * ghost
		if fade > 0.01:
			var spin := p.counter_dir.angle() + u * 15.5
			var base_r := 32.0 + 6.0 * sin(minf(1.0, u * 2.5) * PI)
			for i in 4:
				var a := spin - 0.55 * float(i)
				var span := 0.95 - 0.12 * float(i)
				var col := Color(0.86, 0.98, 1.0, (0.55 - 0.11 * float(i)) * fade) if i < 2 \
					else Color(0.62, 0.88, 1.0, (0.34 - 0.07 * float(i)) * fade)
				draw_arc(pos, base_r + 3.5 * float(i), a - span, a, 20, col, 5.0 - 1.0 * float(i), true)
			draw_arc(pos, base_r - 7.0, spin - 0.45, spin + 0.25, 16, Color(1.0, 1.0, 1.0, 0.72 * fade), 2.0, true)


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
	# 幻影的青色刀光改由 _phantom_slash_fx（与主角同一套双插槽扇形拖尾）绘制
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


# ===== 剑柄/剑尖双插槽刀光（真实挥砍轨迹采样 + expo 扇形涂抹 + 月牙网格 shader） =====
func _player_draw_base(foot: Vector2) -> Transform2D:
	if cavern == null:
		return Transform2D.IDENTITY
	var k := _near(foot)
	return Transform2D(0.0, Vector2(k, k), 0.0, to_screen(foot) - position - foot * k)

func _blade_slash_palette() -> Array[Color]:
	var move: int = run.swing.move
	var tint_override: Color = run.blade_tint()
	var bright := Color(1.0, 0.995, 0.97)
	var middle := Color(0.80, 0.94, 0.97)
	var dim := Color(0.52, 0.70, 0.86)
	if move == 2 and tint_override.a <= 0.0:
		bright = Color(0.96, 1.0, 0.96)
		middle = Color(0.70, 0.90, 0.80)
		dim = Color(0.44, 0.70, 0.62)
	if tint_override.a > 0.0:
		bright = Color(tint_override.r, tint_override.g, tint_override.b).lightened(0.35)
		middle = Color(tint_override.r, tint_override.g, tint_override.b)
		dim = Color(tint_override.r, tint_override.g, tint_override.b).darkened(0.28)
	return [bright, middle, dim]

## 刀光按地图 24° 俯角透视直接投影：世界/地图像素 → 画面局部坐标（与 to_screen 同一套洞穴透视）
func _project_slash_point(world: Vector2) -> Vector2:
	return to_screen(world) - position

## 刀光：绑死剑柄 / 剑尖（实际刀尖，不外扩）双骨骼插槽，按原速动画逐帧细分采样真实插槽、
## 沿真实挥砍斜面挤出扇形拖尾；普通三连、魔族重击四连、「并列」幻影统一走这一套（BladeSlashFx）。
## 收招 / 中断后定格并 0.14s 蚀刻淡出。2D 经典回退（--classic-idle）仍保留旧程序化挥砍。
var _slash_sample_serial := -1
var _slash_sample_time := 0.0
var _phantom_slash_serial := -1
var _phantom_slash_time := 0.0

func _blade_slash_ratio(move: int, branch: int) -> float:
	if branch == Run.BRANCH_DEMON:
		if move >= 0 and move < BladeSlashFx.HEAVY_ACTIVE_RATIO.size():
			return float(BladeSlashFx.HEAVY_ACTIVE_RATIO[move])
		return -1.0
	if move >= 0 and move < BladeSlashFx.ACTIVE_RATIO.size():
		return float(BladeSlashFx.ACTIVE_RATIO[move])
	return -1.0

func _phantom_slash_palette() -> Array:
	# 前三项为配色，第四项为整体不透明度（幻影减半）
	return [Color(0.70, 0.93, 1.0), Color(0.38, 0.84, 1.0), Color(0.24, 0.56, 0.74), 0.55]

func _sync_blade_slash_fx(dt: float) -> void:
	if _blade_slash_fx == null:
		return
	var player := run.player
	var sw := run.swing
	var screen_pos: Vector2 = to_screen(player.pos) - position
	var hero_ok: bool = run.mode == Run.Mode.PLAY and player.hp > 0.0 and player.blink <= 0.0 \
		and not (player.held and reapers.showing())
	var hero_active := false
	var hero_move: int = int(sw.move)
	var new_samples: Array = []
	if hero_ok and sw.active and not sw.charged:
		var ratio: float = _blade_slash_ratio(hero_move, int(player.branch))
		if ratio > 0.0:
			var window_secs: float = ratio * float(run.move_data(hero_move).duration)
			hero_active = float(sw.elapsed) < window_secs
	if hero_ok and hero_active:
		if armed_motion != null and armed_motion.ready_to_draw:
			var cur_t: float = armed_motion.blade_pose_time
			if run._hero_swing_serial != _slash_sample_serial:
				_slash_sample_serial = run._hero_swing_serial
				_slash_sample_time = cur_t
				new_samples = armed_motion.sample_blade_arc(0.0, cur_t)
			elif cur_t > _slash_sample_time + 0.0005:
				new_samples = armed_motion.sample_blade_arc(_slash_sample_time, cur_t)
				_slash_sample_time = cur_t
		_blade_slash_fx.update(dt, true, run._hero_swing_serial, hero_move, screen_pos, new_samples, _blade_slash_palette())
	else:
		_slash_sample_serial = -1
		_blade_slash_fx.update(dt, false, 0, -1, screen_pos, [], [])

	# 「并列」幻影：青蓝色，动作与主角 0.5 秒前同步
	if _phantom_slash_fx == null:
		return
	var psw = run.phantom_swing
	var p_ok: bool = run.mode == Run.Mode.PLAY and player.hp > 0.0 and run.phantom_active and not run.phantom_hidden \
		and phantom_motion != null and phantom_motion.ready_to_draw
	var phantom_active := false
	var phantom_move: int = int(psw.move)
	var phantom_pos: Vector2 = to_screen(run.phantom_pos) - position
	var p_samples: Array = []
	if p_ok and psw.active and not psw.charged and run.phantom_progress >= 0.0:
		var pra: float = _blade_slash_ratio(phantom_move, int(player.branch))
		if pra > 0.0 and float(run.phantom_progress) < pra:
			phantom_active = true
	if p_ok and phantom_active:
		var p_t: float = phantom_motion.blade_pose_time
		if run._phantom_swing_serial != _phantom_slash_serial:
			_phantom_slash_serial = run._phantom_swing_serial
			_phantom_slash_time = p_t
			p_samples = phantom_motion.sample_blade_arc(0.0, p_t)
		elif p_t > _phantom_slash_time + 0.0005:
			p_samples = phantom_motion.sample_blade_arc(_phantom_slash_time, p_t)
			_phantom_slash_time = p_t
		_phantom_slash_fx.update(dt, true, run._phantom_swing_serial, phantom_move, phantom_pos, p_samples, _phantom_slash_palette())
	else:
		_phantom_slash_serial = -1
		_phantom_slash_fx.update(dt, false, 0, -1, phantom_pos, [], [])

func _draw_player() -> void:
	var player := run.player
	stealth_rim.visible = false
	if player.held and reapers.showing():       # 钉在镰爪上：由那副骨架画，见 ReaperTroop
		return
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
	if invisible:
		_sync_stealth_rim(pos)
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
	if player.counter_state != Run.COUNTER_NONE:
		_draw_counter_pose(pos)
		return
	if armed_motion != null and armed_motion.ready_to_draw:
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
	# 隐身烟雾生效期间，主角本体（含奔跑 / 蓄力 / 居合斩等所有像素序列）不透明度降到 20%（可选下限覆盖）
	var ghost: float = 1.0
	if player.stealth_time > 0.0:
		ghost = maxf(run.smoke_opacity(), stealth_body_opacity)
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
	if run.player.counter_state != Run.COUNTER_NONE:
		return _facing_row(run.player.counter_angle)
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
	if cavern == null or (player.held and reapers.showing()) or player.hp <= 0.0 or player.blink > 0.0:
		return
	if player.counter_state == Run.COUNTER_NONE and (armed_motion == null or not armed_motion.ready_to_draw):
		return
	var tex: Texture2D = null
	var part := Rect2()
	if player.counter_state != Run.COUNTER_NONE:
		var cf := _counter_sheet_frame()
		tex = cf["tex"]
		part = cf["src"]
	elif armed_motion == null or not armed_motion.ready_to_draw:
		return
	else:
		tex = armed_motion.pixel_view.get_texture()
		part = Rect2(Vector2.ZERO, tex.get_size())
	if player.counter_state != Run.COUNTER_NONE:
		pass
	elif _show_charge_breath():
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
		var facing := _facing_row(run._screen_angle(player.afterimage_pos, player.afterimage_pos + player.blink_dir))
		var tint := Color(1.0, 0.42, 0.46, (0.55 + 0.45 * flash) * fade)
		_draw_swordsman(player.afterimage_pos, facing, 0, tint)

## 隐身时给人物套一圈黑色轮廓：按当前渲染姿态（ArmedMotion / 蓄力序列 / 蓄力斩 / 2D 剑士）取同一贴图与同一锚点，
## 交给 StealthRim 的边缘 shader 只画轮廓外的黑框，不遮挡 20% 透明的本体。
func _sync_stealth_rim(pos: Vector2) -> void:
	var tex: Texture2D = null
	var src := Rect2()
	var dest := Rect2()
	var xf := _base
	if run.player.counter_state != Run.COUNTER_NONE:
		var cf := _counter_sheet_frame()
		tex = cf["tex"]
		src = cf["src"]
		dest = Rect2(pos.round() - ArmedMotion.ANCHOR, ArmedMotion.SIZE)
	elif armed_motion != null and armed_motion.ready_to_draw:
		if _show_charge_breath():
			var frame := _charge_breath_frame()
			var row := _facing_row(run.player.aim) * CHARGE_BREATH_ROWS_PER_DIR + floori(frame / float(CHARGE_BREATH_COLUMNS))
			tex = CHARGE_BREATH_SHEET
			src = Rect2(Vector2(frame % CHARGE_BREATH_COLUMNS, row) * CHARGE_BREATH_CELL, Vector2.ONE * CHARGE_BREATH_CELL)
			dest = Rect2(pos.round() - ArmedMotion.ANCHOR, ArmedMotion.SIZE)
		elif _show_charge_slash():
			var frame := _charge_slash_frame()
			var row := charge_slash_row * CHARGE_SLASH_ROWS_PER_DIR + floori(frame / float(CHARGE_SLASH_COLUMNS))
			tex = CHARGE_SLASH_SHEET
			src = Rect2(Vector2(frame % CHARGE_SLASH_COLUMNS, row) * CHARGE_SLASH_CELL, Vector2.ONE * CHARGE_SLASH_CELL)
			dest = Rect2(pos.round() - ArmedMotion.ANCHOR, ArmedMotion.SIZE)
		else:
			tex = armed_motion.pixel_view.get_texture()
			src = Rect2(Vector2.ZERO, Vector2(tex.get_size()))
			dest = Rect2(pos.round() - ArmedMotion.ANCHOR, ArmedMotion.SIZE)
	elif side_run_active:
		var mirror := -1.0 if _player_direction() == 4 else 1.0
		var center := pos.round()
		tex = side_run_view.get_texture()
		src = Rect2(Vector2.ZERO, Vector2(side_run_view.size))
		dest = Rect2(-side_run.position * 2.0, Vector2(side_run_view.size) * 2.0)
		xf = _base * Transform2D(0.0, Vector2(mirror, 1.0), 0.0, center)
	else:
		var direction := _player_direction()
		var frame := _swordsman_frame()
		if _show_attack_pose() and frame == 6:
			tex = KatanaRig.STRIKE
			src = Rect2(0, direction * SWORDSMAN_CELL, SWORDSMAN_CELL, SWORDSMAN_CELL)
		else:
			var is_walk := frame >= 1 and frame <= 4
			tex = SWORDSMAN_WALK if is_walk else SWORDSMAN
			var col := _walk_frame() if is_walk else frame
			src = Rect2(Vector2(col, direction) * Vector2.ONE * SWORDSMAN_CELL, Vector2.ONE * SWORDSMAN_CELL)
		dest = Rect2(pos.round() - SWORDSMAN_ANCHOR, Vector2.ONE * SWORDSMAN_CELL)
	if tex == null:
		stealth_rim.visible = false
		return
	stealth_rim.transform = xf
	stealth_rim.tex = tex
	stealth_rim.src = src
	stealth_rim.dest = dest
	stealth_rim.visible = true
	stealth_rim.queue_redraw()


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
	var pick := _spider_sheet_pick(enemy, sheet, hit_sheet, death_sheet, windup_sheet, attack_sheet, frames, fps, dir)
	var tex: Texture2D = pick.tex
	var frame: int = pick.frame
	var tint := Color.WHITE.lerp(Data.enemy_color(enemy.type), tint_mix)
	# 地砖偏暗：整体提亮，让蜘蛛从背景里衬出来
	if cavern != null and enemy.type != Run.EnemyType.BOSS:
		boost *= float(cavern.look.enemy_boost)
	tint = Color(tint.r * boost.r, tint.g * boost.g, tint.b * boost.b, fade)
	# 受击帧提亮一点，配合肉质受击反馈
	if hit_flash > 0.0:
		tint = tint.lerp(Color(1.45, 1.32, 1.18, fade), 0.35 * hit_flash)
	tint = SpiderArt.pack_flash(tint, combat_feedback.flash_of(enemy) * (BIG_FLASH if enemy.type == Run.EnemyType.BOSS else 1.0))
	# 站在高物身后时按高物层挖空（被挡的那部分交给 X 光层画白色半透明剪影）；死亡淡出的尸体同样挖空；COVER_ONLY 跳过 soften 避免裁掉贴图边缘 6px
	if cavern != null and cavern.covers(enemy.pos, _enemy_cover_half(enemy)):
		tint.a = SpiderArt.pack_alpha(tint.a, SpiderArt.COVER_ONLY)
	# 烘焙帧在格子里只占约 72%，显示框放大到 body_factor × side 才和旧贴图观感相当
	var body := side * body_factor
	var scale := body / float(cell)
	var source := Rect2(Vector2(frame * cell, dir * cell), Vector2(cell, cell))
	var dest := Rect2(pos + combat_feedback.jolt_of(enemy) - anchor * scale, Vector2(body, body))
	# 烘焙时已带 1px 墨线描边，这里不再额外叠偏移半透明层（BOSS 放大后会被看成残影）
	draw_texture_rect_region(tex, dest, source, tint)

## 蜘蛛八向图集这一帧用哪张表、第几帧、哪一行朝向（普通绘制与 X 光剪影共用）
func _spider_sheet_pick(enemy: Run.Enemy, sheet: Texture2D, hit_sheet: Texture2D, death_sheet: Texture2D,
		windup_sheet: Texture2D, attack_sheet: Texture2D, frames: int, fps: float, dir: int) -> Dictionary:
	var tex: Texture2D = sheet
	var frame := 0
	var dead: bool = enemy.hp <= 0.0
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
	return {"tex": tex, "frame": frame, "dir": dir}


## BOSS 母蛛被高物挡住的部分：白色半透明剪影（X 光层），帧与普通绘制同一套选择
func _draw_broodmother_xray(on: CanvasItem, enemy: Run.Enemy) -> void:
	var fade := 1.0 if enemy.hp > 0.0 else clampf(enemy.death / 0.12, 0.0, 1.0)
	var side := 2.9 * enemy.radius * (1.0 - 0.10 * (1.0 - fade))
	var body := side * 3.0
	var scale := body / float(BROOD_CELL)
	var heading := enemy.facing if enemy.facing.length() > 0.1 else Vector2(0.0, 1.0)
	var dir := posmod(roundi(heading.angle() / (TAU / 8.0)), 8)
	var pick := _spider_sheet_pick(enemy, BROOD_SHEET, BROOD_HIT_SHEET, BROOD_DEATH_SHEET, BROOD_WINDUP_SHEET,
		BROOD_ATTACK_SHEET, BROOD_FRAMES, BROOD_FPS, dir)
	var source := Rect2(Vector2(float(pick.frame) * BROOD_CELL, float(pick.dir) * BROOD_CELL), Vector2(BROOD_CELL, BROOD_CELL))
	var dest := Rect2(enemy.pos - BROOD_ANCHOR * scale, Vector2(body, body))
	on.draw_texture_rect_region(pick.tex, dest, source, Color(1.0, 1.0, 1.0, fade))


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
	# 站在高物身后时把透明度打包成「按高物层挖空」的编码（着色器里只留没被挡的像素）；COVER_ONLY 跳过 soften 避免裁掉边缘 6px
	var soldier_tint := SpiderArt.pack_flash(Color(1.0 + flash, 1.0 + flash, 1.0 + flash, fade), combat_feedback.flash_of(enemy))
	if cavern != null and cavern.covers(enemy.pos, _enemy_cover_half(enemy)):
		soldier_tint.a = SpiderArt.pack_alpha(fade, SpiderArt.COVER_ONLY)
	if skeleton_squad == null or not skeleton_squad.draw_enemy(self, enemy, foot + combat_feedback.jolt_of(enemy), soldier_tint):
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
	if ReaperAi.rigged(enemy) and reapers.ready_for(enemy):
		reapers.draw_enemy(self, enemy)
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
	pos += combat_feedback.jolt_of(enemy)
	var flash := combat_feedback.flash_of(enemy)
	color = color.lerp(Color.WHITE, flash)
	var points := PackedVector2Array()
	var sides: int = Data.enemy_sides(enemy.type)
	for i in sides:
		var angle := -PI * 0.5 + TAU * i / sides
		points.append(pos + Vector2.from_angle(angle) * r)
	draw_colored_polygon(points, color.darkened(0.52 * (1.0 - flash)))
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

## 大卡主动技能的占位特效：起手时地上显出范围，放出后一圈冲击波
## 大卡技能打到哪。有虚影时只是地上淡淡一层，没有虚影（没装 Spine）时全靠它看
func _draw_card_skills() -> void:
	var cast: Dictionary = run.cards.cast
	if not cast.is_empty():
		var full := 1.0 - clampf(cast.left / maxf(cast.skill.windup, 0.01), 0.0, 1.0)
		plant(run.player.pos)
		if cast.skill.kind == "charge":
			_draw_charge_lane(run.player.pos, cast.angle, cast.skill, 0.10 + 0.20 * full)
		else:
			_draw_skill_area(run.player.pos, cast.angle, cast.skill, cast.skill.radius, _skill_alpha(cast.skill, 0.08 + 0.20 * full))
	for burst: Dictionary in run.cards.bursts:
		var t := clampf(burst.age / SoulCards.BURST_TIME, 0.0, 1.0)
		plant(burst.pos)
		_draw_skill_area(burst.pos, burst.angle, burst.skill, burst.skill.radius * lerpf(0.45, 1.0, ease(t, 0.35)), _skill_alpha(burst.skill, 0.55 * (1.0 - t)))

func _skill_alpha(skill: Dictionary, alpha: float) -> float:
	return alpha * (0.45 if phantoms.ready_for(skill.card) else 1.0)

## 冲锋的路线；撞墙会提前停，所以只画方向和宽度，不保证冲到头
func _draw_charge_lane(at: Vector2, angle: float, skill: Dictionary, alpha: float) -> void:
	var way := Vector2.from_angle(run._fan_angle(at, angle))
	var side: Vector2 = way.orthogonal() * skill.half_width
	var end: Vector2 = at + way * skill.distance
	var color: Color = skill.color.lightened(0.25)
	draw_colored_polygon([at - side, end - side, end + side, at + side], Color(color, alpha * 0.6))
	draw_polyline([at - side, end - side, end + side, at + side], Color(color.lightened(0.3), minf(1.0, alpha * 1.8)), 2.0)

func _draw_skill_area(at: Vector2, angle: float, skill: Dictionary, radius: float, alpha: float) -> void:
	var half := deg_to_rad(skill.degrees) * 0.5
	var edge := PackedVector2Array()
	for i in 33:
		edge.append(at + Vector2.from_angle(angle - half + half * 2.0 * i / 32.0) * radius)
	var color: Color = skill.color.lightened(0.25)
	if skill.degrees >= 360.0:
		draw_circle(at, radius, Color(color, alpha * 0.6))
	else:
		draw_colored_polygon(edge + PackedVector2Array([at]), Color(color, alpha * 0.6))
	draw_polyline(edge, Color(color.lightened(0.3), minf(1.0, alpha * 1.8)), 3.0)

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
		elif item == Run.Pickup.BIG_CARD:
			var slab := Rect2(pos + Vector2(-19, -34 + bob), Vector2(38, 54))
			draw_rect(slab.grow(4), Color(0.95, 0.80, 0.45, 0.22 + 0.10 * sin(run.time * 3.0)))
			CardArt.big(self, slab, pickup.big)
		elif item == Run.Pickup.SMALL_CARD:
			CardArt.small(self, Rect2(pos + Vector2(-13, -20 + bob), Vector2(26, 36)), pickup.small)
		else:
			_draw_item_icon(item, pos + Vector2(0, bob), 42.0)
			if item >= 0 and run.player.coins >= pickup.price and not (str(Data.item(item).id) == Run.BLOOD_VIAL and run.player.hp >= run.player.max_hp):
				draw_arc(pos + Vector2(0, bob), 25.0, 0.0, TAU, 32, Color("#edc581"), 2, true)
	if pos.distance_to(run.player.pos) > 92:
		return
	var label: String
	match item:
		Run.Pickup.GATE: label = "返回小镇" if run.dungeon.has_boss() else "下一层"
		Run.Pickup.CHEST: label = "宝箱"
		Run.Pickup.REST: label = "休整"
		Run.Pickup.TREASURE:
			var t_data := Data.treasure(int(pickup.get("treasure", 0)))
			if run.has_treasure(str(t_data.id)):
				label = "宝物 · %s  ·  已拥有" % t_data.name
			else:
				label = "宝物 · %s  ·  %d 金" % [t_data.name, pickup.price]
		Run.Pickup.BIG_CARD: label = "大卡牌 · %s" % Data.big_card(pickup.big.card).name
		Run.Pickup.SMALL_CARD:
			label = "小卡牌 · %s" % Data.small_card(pickup.small).name
			if pickup.price > 0:
				label += "  ·  %d 金" % pickup.price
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


## 隐身烟雾特效：按 24° 俯视透视重制的 8 帧灰色像素烟团动画（贴地椭圆扩散，硬边无淡出）。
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


## 血瓶图标：红玻璃小瓶 + 软木塞，不使用道具图集
func _draw_blood_vial_icon(pos: Vector2, size: float) -> void:
	var s := size
	draw_circle(pos + Vector2(0, s * 0.10), s * 0.30, Color("#160f17"))
	draw_circle(pos + Vector2(0, s * 0.10), s * 0.25, Color("#c8323f"))
	draw_circle(pos + Vector2(0, s * 0.12), s * 0.17, Color("#e6545c"))
	draw_circle(pos + Vector2(-s * 0.07, s * 0.03), s * 0.055, Color("#ffb3b8"))
	draw_rect(Rect2(pos.x - s * 0.075, pos.y - s * 0.30, s * 0.15, s * 0.16), Color("#e7dcc6"))
	draw_rect(Rect2(pos.x - s * 0.11, pos.y - s * 0.36, s * 0.22, s * 0.08), Color("#8a5a3a"))


func _draw_item_icon(item: int, pos: Vector2, size: float) -> void:
	if item >= 0 and item < Data.items().size() and str(Data.item(item).id) == Run.BLOOD_VIAL:
		_draw_blood_vial_icon(pos, size)
		return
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
