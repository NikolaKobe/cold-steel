extends RefCounted

signal notice(position: Vector2, message: String, color: Color)
signal enemy_hit(enemy: Enemy, position: Vector2, direction: Vector2, armored: bool)
signal fixture_hit(fixture: RefCounted, direction: Vector2)     ## 场景摆件挨了一下；fixture.broken 说明碎没碎
## weight 这一下有多重（1 是普通一刀，分档见 materials.json 的 impact）
signal material_hit(target: RefCounted, position: Vector2, direction: Vector2, material_id: String, apply_hit_stop: bool, weight: float, crit: bool, killed: bool)
signal branch_awakened(branch: int)
signal hero_action(action_id: String, phantom: bool)
signal enemy_action(action_id: String, position: Vector2)
signal camera_shake(direction: Vector2, scale: float, duration: float)
signal ground_rumble(strength: float, duration: float)   ## 地面持续抖动：strength 像素，过了 duration 停

const Dungeon = preload("res://dungeon.gd")
const Data = preload("res://data_registry.gd")
const Meta = preload("res://meta.gd")
const SoulCards = preload("res://soul_cards.gd")
const PLAYER_RADIUS := 13.0
const DT := 1.0 / 60.0
const MAX_KNOCKBACK_SPEED := 125.0
const KNOCKBACK_DECAY := 14.0
const DASH_SPEED := 440.0
const DASH_DURATION := 0.16
const DASH_COOLDOWN := 2.0
const MAX_COOLDOWN_REDUCTION := 0.6
const DASH_INVULNERABLE := 0.26
const SPRINT_MULTIPLIER := 1.45
# 九级解锁的蓄力：站定一秒后放出加宽剑气
const CHARGE_TIME := 1.0
const MAX_LEVEL := 20
const BRANCH_DRAGON := 1
const BRANCH_DEMON := 2
const CHARGE_WIDTH := 1.65
const CHARGE_DAMAGE := 1.45
const CHARGE_OVERHOLD := 1.8
# 蓄力「下蹲压低」动画（UAL2 Sword_Dash_RM 蓄力段）为原地动作：源片 +3.69m 前冲已去除、根骨锁死，蓄力全程不推判定圆心。
# CHARGE_LUNGE_START / DURATION 仅为兼容旧存档字段保留，偏移表全为 0，charge_lunge_offset() 恒返回 0。
const CHARGE_LUNGE_START := 0.213
const CHARGE_LUNGE_DURATION := 0.413
# 新蓄力动画（UAL2 突进斩下蹲压低）根骨锁死原地，不再前踏：蓄力时判定圆心原地不动（源 +3.69m 滑行已去除）。
const CHARGE_LUNGE_OFFSETS := [
	Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO,
	Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO,
]
# 任一侧血脉气息达到该值就立即觉醒对应血脉
const BREATH_THRESHOLD := 60.0
# SP 槽：击杀 20 只怪积满；按 SP 键化魔并自动进入 30 秒血怒，变身结束后清空重新累计
const SP_KILLS_REQUIRED := 20
const SP_DURATION := 30.0
# 满蓄剑气在释放动画 f7（t=0.233s，刀尖速度峰值帧）出手：0.2333 / CHARGED_SWING_DURATION(0.52) ≈ 0.4487
const WAVE_RELEASE_PROGRESS := 0.4487
# 剑气八向图集逐帧播放：每帧占用的 30fps tick 数，合计 34 tick ≈ 1.133 s（与 battlefield.gd 的 QI_FRAME_TICKS 一致，绘制/判定同一帧）
const QI_FRAME_TICKS := [2.0, 3.0, 4.0, 5.0, 5.0, 5.0, 5.0, 5.0]
# 剑气碰撞轮廓（v2.00 八向分表）：每个方向、每一帧都从对应图集 base_<DIR>.bin 实测月牙可见主体
# （tools/qi_outline_table.py 生成），原点 = 贴图格中心（= 判定弧心 = battlefield._qi_wave_state 摆格子的位置），
# 坐标就是贴图格/屏幕坐标（0°=右，顺时针，y 向下），单位 = 当前判定半径 R。
# 之前只有 E 向一份、按 45° 档位旋转给其余 7 向用：S/N 在 24° 俯角下被压扁拉宽、SE/SW 是斜的，几何完全对不上，
# 会出现"看见月牙前缘打到了却没判定 / 没看见就消散"。现在 wall / 硬摆件 / 敌人 / 虫卵共用这一份逐向实测轮廓，
# 再由 run._wave_polygon 通过 to_screen/to_map 把屏幕上的贴图轮廓映射回地面世界坐标：看到哪里打到哪里。
const QI_OUTLINE_DIRS := [
	[  # E
		[0.73, 0.66, 0.46, 0.41, 0.30, 0.28, 0.26, 0.25, 0.23, 0.07, 0.07, 0.06, 0.05, 0.05, 0.05, 0.05, 0.04, 0.15, 0.15, 0.18, 0.16, 0.12, 0.10, 0.12, 0.11, 0.15, 0.15, 0.31, 0.32, 0.32, 0.34, 0.37, 0.45, 0.49, 0.48, 0.70],
		[0.93, 0.85, 0.72, 0.60, 0.50, 0.44, 0.40, 0.36, 0.35, 0.34, 0.04, 0.04, 0.04, 0.06, 0.07, 0.12, 0.13, 0.12, 0.42, 0.45, 0.25, 0.12, 0.12, 0.10, 0.15, 0.15, 0.13, 0.43, 0.44, 0.45, 0.49, 0.54, 0.61, 0.71, 0.82, 0.91],
		[1.14, 1.04, 0.91, 0.78, 0.70, 0.58, 0.53, 0.49, 0.47, 0.46, 0.05, 0.06, 0.06, 0.07, 0.09, 0.14, 0.21, 0.19, 0.59, 0.62, 0.34, 0.19, 0.14, 0.21, 0.19, 0.17, 0.52, 0.52, 0.53, 0.55, 0.59, 0.64, 0.80, 0.88, 1.00, 1.09],
		[1.28, 1.14, 1.00, 0.87, 0.79, 0.65, 0.59, 0.56, 0.54, 0.54, 0.57, 0.59, 0.07, 0.09, 0.10, 0.19, 0.24, 0.35, 0.69, 0.64, 0.35, 0.22, 0.31, 0.31, 0.21, 0.64, 0.62, 0.59, 0.60, 0.62, 0.66, 0.72, 0.86, 0.95, 1.08, 1.20],
		[1.18, 1.07, 0.95, 0.83, 0.75, 0.62, 0.55, 0.52, 0.50, 0.50, 0.51, 0.52, 0.06, 0.07, 0.09, 0.14, 0.24, 0.23, 0.64, 0.66, 0.36, 0.22, 0.26, 0.26, 0.20, 0.17, 0.55, 0.54, 0.55, 0.57, 0.61, 0.67, 0.82, 0.90, 1.03, 1.13],
		[1.21, 1.09, 0.84, 0.47, 0.39, 0.34, 0.30, 0.31, 0.32, 0.26, 0.07, 0.07, 0.07, 0.09, 0.12, 0.16, 0.19, 0.35, 0.57, 0.31, 0.16, 0.17, 0.22, 0.19, 0.16, 0.13, 0.51, 0.50, 0.51, 0.53, 0.57, 0.63, 0.70, 0.83, 0.96, 1.09],
		[1.09, 1.06, 0.52, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.31, 0.32, 0.34, 0.37, 0.42, 0.48, 0.57, 0.79, 1.06],
		[0.79, 0.62, 0.49, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.54, 0.63, 0.73],
	],
	[  # SE
		[0.71, 0.71, 0.68, 0.61, 0.50, 0.33, 0.26, 0.26, 0.22, 0.22, 0.28, 0.28, 0.26, 0.29, 0.33, 0.40, 0.44, 0.26, 0.23, 0.21, 0.29, 0.28, 0.24, 0.19, 0.14, 0.15, 0.15, 0.14, 0.14, 0.20, 0.17, 0.18, 0.47, 0.49, 0.52, 0.52],
		[0.89, 0.90, 0.87, 0.78, 0.65, 0.56, 0.49, 0.43, 0.41, 0.38, 0.39, 0.42, 0.42, 0.45, 0.51, 0.59, 0.69, 0.09, 0.17, 0.33, 0.42, 0.54, 0.53, 0.32, 0.19, 0.15, 0.14, 0.19, 0.17, 0.15, 0.14, 0.14, 0.14, 0.70, 0.77, 0.85],
		[1.12, 1.12, 1.07, 1.00, 0.81, 0.70, 0.62, 0.56, 0.53, 0.52, 0.50, 0.57, 0.57, 0.60, 0.68, 0.80, 0.93, 0.17, 0.23, 0.43, 0.55, 0.72, 0.45, 0.41, 0.20, 0.18, 0.32, 0.22, 0.20, 0.17, 0.16, 0.16, 0.77, 0.85, 0.94, 1.03],
		[1.22, 1.22, 1.16, 1.10, 0.88, 0.76, 0.68, 0.63, 0.59, 0.57, 0.55, 0.62, 0.67, 0.67, 0.77, 0.91, 1.12, 1.18, 0.24, 0.47, 0.57, 0.80, 0.74, 0.43, 0.25, 0.20, 0.33, 0.32, 0.23, 0.21, 0.19, 0.84, 0.88, 0.95, 1.04, 1.22],
		[1.15, 1.15, 1.09, 1.03, 0.83, 0.70, 0.63, 0.58, 0.55, 0.53, 0.53, 0.58, 0.62, 0.63, 0.71, 0.84, 1.02, 1.04, 0.26, 0.49, 0.59, 0.80, 0.50, 0.44, 0.24, 0.28, 0.34, 0.24, 0.21, 0.18, 0.17, 0.45, 0.81, 0.88, 0.97, 1.07],
		[1.06, 1.12, 1.05, 1.04, 0.85, 0.73, 0.55, 0.50, 0.35, 0.29, 0.28, 0.29, 0.30, 0.34, 0.37, 0.44, 0.52, 0.54, 0.28, 0.39, 0.62, 0.63, 0.30, 0.23, 0.29, 0.31, 0.23, 0.11, 0.11, 0.10, 0.10, 0.40, 0.76, 0.83, 0.91, 1.00],
		[0.82, 1.00, 1.00, 0.92, 0.79, 0.59, 0.30, 0.27, 0.25, 0.23, 0.23, 0.21, 0.21, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.47, 0.52, 0.59, 0.65],
		[0.60, 0.61, 0.63, 0.54, 0.41, 0.34, 0.28, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04],
	],
	[  # S
		[0.61, 0.54, 0.51, 0.37, 0.32, 0.29, 0.36, 0.35, 0.34, 0.35, 0.34, 0.35, 0.37, 0.31, 0.32, 0.40, 0.53, 0.55, 0.62, 0.25, 0.21, 0.08, 0.10, 0.12, 0.14, 0.13, 0.15, 0.15, 0.14, 0.12, 0.09, 0.10, 0.15, 0.14, 0.22, 0.21],
		[0.86, 0.83, 0.75, 0.66, 0.60, 0.53, 0.49, 0.46, 0.44, 0.45, 0.45, 0.46, 0.49, 0.53, 0.59, 0.65, 0.79, 0.82, 0.86, 0.19, 0.18, 0.21, 0.14, 0.16, 0.22, 0.21, 0.24, 0.28, 0.17, 0.12, 0.13, 0.13, 0.12, 0.14, 0.21, 0.18],
		[1.07, 1.01, 0.93, 0.81, 0.74, 0.66, 0.60, 0.57, 0.55, 0.56, 0.55, 0.57, 0.60, 0.66, 0.74, 0.86, 1.04, 1.06, 1.13, 0.23, 0.23, 0.28, 0.19, 0.19, 0.28, 0.27, 0.31, 0.37, 0.23, 0.19, 0.17, 0.18, 0.15, 0.17, 0.27, 1.07],
		[1.24, 1.14, 1.11, 0.91, 0.81, 0.72, 0.64, 0.61, 0.59, 0.61, 0.60, 0.61, 0.64, 0.70, 0.80, 0.94, 1.12, 1.19, 1.31, 1.33, 0.25, 0.30, 0.24, 0.21, 0.29, 0.29, 0.34, 0.41, 0.28, 0.25, 0.19, 0.20, 0.18, 0.19, 0.33, 1.26],
		[1.13, 1.06, 0.97, 0.86, 0.76, 0.67, 0.62, 0.58, 0.56, 0.57, 0.56, 0.58, 0.61, 0.67, 0.75, 0.88, 1.06, 1.10, 1.20, 1.20, 0.21, 0.29, 0.28, 0.19, 0.22, 0.29, 0.34, 0.40, 0.27, 0.24, 0.20, 0.21, 0.18, 0.31, 0.32, 1.14],
		[1.04, 0.97, 0.87, 0.78, 0.69, 0.65, 0.59, 0.55, 0.55, 0.56, 0.60, 0.59, 0.63, 0.69, 0.70, 0.70, 0.58, 0.65, 0.67, 0.29, 0.26, 0.25, 0.28, 0.32, 0.30, 0.38, 0.25, 0.15, 0.15, 0.12, 0.13, 0.15, 0.15, 0.10, 0.08, 1.04],
		[0.56, 0.54, 0.51, 0.46, 0.49, 0.52, 0.52, 0.51, 0.50, 0.50, 0.51, 0.55, 0.59, 0.61, 0.61, 0.46, 0.51, 0.50, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.57],
		[0.04, 0.04, 0.04, 0.39, 0.36, 0.33, 0.30, 0.29, 0.29, 0.32, 0.30, 0.30, 0.30, 0.32, 0.36, 0.37, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04],
	],
	[  # SW
		[0.21, 0.22, 0.48, 0.40, 0.33, 0.29, 0.26, 0.24, 0.27, 0.27, 0.22, 0.24, 0.27, 0.29, 0.52, 0.61, 0.70, 0.73, 0.73, 0.55, 0.53, 0.51, 0.19, 0.20, 0.19, 0.16, 0.15, 0.11, 0.12, 0.25, 0.25, 0.21, 0.26, 0.24, 0.21, 0.20],
		[0.18, 0.09, 0.68, 0.61, 0.52, 0.47, 0.43, 0.41, 0.40, 0.41, 0.42, 0.45, 0.51, 0.57, 0.66, 0.80, 0.89, 0.92, 0.91, 0.90, 0.77, 0.70, 0.64, 0.17, 0.15, 0.14, 0.16, 0.18, 0.21, 0.16, 0.20, 0.32, 0.43, 0.53, 0.21, 0.27],
		[0.28, 0.15, 0.91, 0.76, 0.65, 0.59, 0.53, 0.55, 0.55, 0.49, 0.55, 0.58, 0.63, 0.71, 0.83, 1.00, 1.08, 1.12, 1.13, 1.14, 0.98, 0.89, 0.82, 0.18, 0.18, 0.17, 0.17, 0.19, 0.23, 0.28, 0.25, 0.34, 0.50, 0.72, 0.35, 0.38],
		[0.41, 1.15, 1.08, 0.88, 0.75, 0.66, 0.60, 0.62, 0.60, 0.55, 0.60, 0.64, 0.69, 0.78, 0.90, 1.12, 1.17, 1.23, 1.24, 1.25, 1.09, 1.00, 0.93, 0.18, 0.17, 0.17, 0.17, 0.20, 0.25, 0.29, 0.26, 0.32, 0.53, 0.80, 0.82, 0.43],
		[0.31, 0.99, 0.97, 0.80, 0.68, 0.62, 0.56, 0.59, 0.57, 0.52, 0.57, 0.60, 0.66, 0.73, 0.85, 1.05, 1.11, 1.17, 1.17, 1.18, 1.03, 0.93, 0.86, 0.18, 0.18, 0.18, 0.17, 0.19, 0.22, 0.30, 0.29, 0.34, 0.52, 0.78, 0.41, 0.45],
		[0.05, 0.90, 0.87, 0.71, 0.61, 0.54, 0.49, 0.47, 0.46, 0.46, 0.48, 0.52, 0.58, 0.67, 0.79, 0.99, 1.15, 1.18, 1.03, 0.69, 0.63, 0.57, 0.52, 0.22, 0.23, 0.21, 0.21, 0.24, 0.26, 0.27, 0.34, 0.45, 0.55, 0.30, 0.31, 0.05],
		[0.04, 0.44, 0.40, 0.34, 0.30, 0.26, 0.25, 0.24, 0.23, 0.24, 0.26, 0.28, 0.31, 0.48, 0.70, 0.90, 1.09, 1.13, 0.70, 0.66, 0.58, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04],
		[0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.25, 0.29, 0.34, 0.41, 0.53, 0.65, 0.62, 0.61, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04],
	],
	[  # W
		[0.06, 0.06, 0.04, 0.04, 0.04, 0.05, 0.07, 0.07, 0.06, 0.06, 0.23, 0.25, 0.26, 0.28, 0.31, 0.41, 0.47, 0.47, 0.73, 0.70, 0.52, 0.51, 0.45, 0.37, 0.34, 0.33, 0.18, 0.15, 0.12, 0.08, 0.08, 0.09, 0.16, 0.16, 0.15, 0.17],
		[0.41, 0.04, 0.04, 0.05, 0.06, 0.07, 0.06, 0.06, 0.05, 0.34, 0.35, 0.37, 0.40, 0.45, 0.52, 0.61, 0.74, 0.87, 0.95, 0.92, 0.83, 0.71, 0.65, 0.53, 0.48, 0.45, 0.43, 0.42, 0.12, 0.13, 0.15, 0.14, 0.14, 0.17, 0.24, 0.39],
		[0.58, 0.29, 0.08, 0.08, 0.14, 0.12, 0.08, 0.08, 0.44, 0.44, 0.45, 0.47, 0.51, 0.56, 0.65, 0.78, 0.93, 1.06, 1.15, 1.11, 1.00, 0.88, 0.79, 0.67, 0.60, 0.57, 0.55, 0.53, 0.13, 0.15, 0.16, 0.21, 0.22, 0.19, 0.33, 0.47],
		[0.66, 0.30, 0.12, 0.11, 0.24, 0.19, 0.13, 0.55, 0.54, 0.52, 0.52, 0.55, 0.58, 0.64, 0.72, 0.87, 1.02, 1.17, 1.29, 1.21, 1.08, 0.95, 0.85, 0.73, 0.67, 0.63, 0.61, 0.61, 0.63, 0.64, 0.16, 0.21, 0.24, 0.22, 0.33, 0.53],
		[0.61, 0.31, 0.11, 0.23, 0.22, 0.13, 0.10, 0.09, 0.46, 0.46, 0.47, 0.49, 0.53, 0.59, 0.66, 0.83, 0.97, 1.10, 1.20, 1.17, 1.04, 0.92, 0.83, 0.70, 0.64, 0.59, 0.57, 0.56, 0.56, 0.15, 0.16, 0.21, 0.24, 0.22, 0.36, 0.51],
		[0.54, 0.13, 0.15, 0.12, 0.09, 0.08, 0.07, 0.04, 0.42, 0.42, 0.43, 0.45, 0.48, 0.53, 0.61, 0.72, 0.88, 1.05, 1.24, 1.19, 0.96, 0.60, 0.50, 0.44, 0.40, 0.40, 0.34, 0.15, 0.15, 0.16, 0.18, 0.19, 0.22, 0.29, 0.35, 0.53],
		[0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.20, 0.20, 0.21, 0.25, 0.28, 0.34, 0.41, 0.55, 0.96, 1.10, 1.10, 0.91, 0.56, 0.45, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04],
		[0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.52, 0.64, 0.80, 0.77, 0.64, 0.54, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04],
	],
	[  # NW
		[0.23, 0.20, 0.21, 0.07, 0.05, 0.04, 0.05, 0.06, 0.05, 0.04, 0.04, 0.04, 0.05, 0.12, 0.12, 0.39, 0.43, 0.47, 0.60, 0.67, 0.68, 0.64, 0.56, 0.50, 0.44, 0.40, 0.36, 0.34, 0.33, 0.30, 0.31, 0.35, 0.39, 0.44, 0.20, 0.15],
		[0.27, 0.32, 0.42, 0.41, 0.19, 0.06, 0.04, 0.04, 0.04, 0.04, 0.09, 0.09, 0.08, 0.09, 0.09, 0.56, 0.64, 0.73, 0.83, 0.87, 0.87, 0.83, 0.73, 0.63, 0.55, 0.50, 0.46, 0.44, 0.46, 0.45, 0.46, 0.50, 0.56, 0.63, 0.57, 0.26],
		[0.37, 0.43, 0.60, 0.57, 0.28, 0.10, 0.08, 0.08, 0.19, 0.19, 0.16, 0.12, 0.11, 0.10, 0.10, 0.69, 0.79, 0.91, 1.06, 1.08, 1.07, 1.01, 0.88, 0.76, 0.68, 0.62, 0.58, 0.56, 0.58, 0.59, 0.59, 0.64, 0.71, 0.82, 0.85, 0.30],
		[0.39, 0.43, 0.66, 0.61, 0.26, 0.16, 0.10, 0.09, 0.09, 0.17, 0.20, 0.19, 0.16, 0.14, 0.74, 0.81, 0.92, 1.03, 1.16, 1.19, 1.17, 1.14, 0.97, 0.84, 0.73, 0.67, 0.63, 0.61, 0.62, 0.66, 0.66, 0.71, 0.79, 0.93, 1.05, 0.31],
		[0.39, 0.45, 0.64, 0.59, 0.29, 0.12, 0.10, 0.10, 0.20, 0.20, 0.17, 0.13, 0.12, 0.12, 0.12, 0.73, 0.84, 0.95, 1.10, 1.13, 1.12, 1.05, 0.91, 0.79, 0.71, 0.64, 0.61, 0.58, 0.60, 0.62, 0.62, 0.67, 0.75, 0.86, 0.92, 0.30],
		[0.37, 0.49, 0.60, 0.29, 0.15, 0.22, 0.20, 0.13, 0.11, 0.09, 0.10, 0.04, 0.04, 0.26, 0.29, 0.67, 0.75, 0.85, 0.97, 1.02, 1.06, 1.02, 0.94, 0.79, 0.62, 0.56, 0.49, 0.36, 0.35, 0.36, 0.38, 0.41, 0.45, 0.51, 0.51, 0.32],
		[0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.36, 0.42, 0.85, 0.98, 1.05, 0.95, 0.93, 0.85, 0.76, 0.58, 0.38, 0.34, 0.32, 0.31, 0.32, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04],
		[0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.60, 0.60, 0.64, 0.53, 0.45, 0.39, 0.35, 0.32, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04],
	],
	[  # N
		[0.51, 0.10, 0.08, 0.05, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.51, 0.51, 0.46, 0.46, 0.45, 0.42, 0.39, 0.37, 0.36, 0.36, 0.35, 0.37, 0.39, 0.42, 0.44, 0.46, 0.45, 0.50],
		[0.70, 0.07, 0.08, 0.08, 0.10, 0.09, 0.09, 0.11, 0.11, 0.14, 0.14, 0.16, 0.06, 0.05, 0.05, 0.05, 0.04, 0.04, 0.72, 0.72, 0.69, 0.64, 0.60, 0.54, 0.51, 0.48, 0.47, 0.47, 0.46, 0.48, 0.50, 0.53, 0.57, 0.65, 0.68, 0.70],
		[0.91, 0.21, 0.09, 0.10, 0.12, 0.14, 0.14, 0.15, 0.18, 0.23, 0.19, 0.23, 0.11, 0.10, 0.09, 0.07, 0.11, 0.11, 0.88, 0.88, 0.86, 0.83, 0.73, 0.66, 0.60, 0.57, 0.56, 0.56, 0.56, 0.57, 0.60, 0.66, 0.72, 0.80, 0.88, 0.91],
		[1.06, 0.21, 0.08, 0.08, 0.10, 0.13, 0.14, 0.16, 0.20, 0.25, 0.23, 0.25, 0.25, 0.13, 0.13, 0.11, 0.12, 0.34, 1.04, 1.01, 0.96, 0.90, 0.79, 0.72, 0.66, 0.63, 0.61, 0.62, 0.61, 0.62, 0.65, 0.70, 0.78, 0.88, 0.99, 1.03],
		[0.96, 0.21, 0.15, 0.09, 0.10, 0.14, 0.14, 0.15, 0.19, 0.24, 0.22, 0.25, 0.12, 0.12, 0.12, 0.14, 0.13, 0.32, 0.93, 0.93, 0.92, 0.86, 0.76, 0.69, 0.63, 0.60, 0.58, 0.59, 0.58, 0.59, 0.63, 0.67, 0.75, 0.85, 0.93, 0.96],
		[0.54, 0.20, 0.17, 0.18, 0.18, 0.17, 0.19, 0.21, 0.09, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.22, 0.21, 0.85, 0.84, 0.80, 0.74, 0.68, 0.63, 0.60, 0.56, 0.56, 0.58, 0.60, 0.59, 0.62, 0.65, 0.63, 0.51, 0.54, 0.56],
		[0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.48, 0.49, 0.49, 0.47, 0.45, 0.50, 0.53, 0.52, 0.52, 0.52, 0.54, 0.56, 0.58, 0.55, 0.44, 0.44, 0.04, 0.04],
		[0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.41, 0.41, 0.38, 0.36, 0.34, 0.34, 0.36, 0.35, 0.34, 0.35, 0.37, 0.38, 0.04, 0.04, 0.04],
	],
	[  # NE
		[0.60, 0.46, 0.42, 0.39, 0.10, 0.07, 0.06, 0.06, 0.05, 0.04, 0.04, 0.04, 0.04, 0.16, 0.15, 0.13, 0.21, 0.19, 0.19, 0.19, 0.24, 0.47, 0.41, 0.35, 0.32, 0.30, 0.33, 0.33, 0.36, 0.40, 0.44, 0.50, 0.56, 0.65, 0.67, 0.66],
		[0.81, 0.71, 0.62, 0.54, 0.06, 0.06, 0.06, 0.06, 0.06, 0.07, 0.10, 0.11, 0.10, 0.10, 0.12, 0.34, 0.50, 0.32, 0.20, 0.26, 0.23, 0.65, 0.57, 0.51, 0.48, 0.45, 0.44, 0.45, 0.47, 0.50, 0.55, 0.63, 0.72, 0.83, 0.85, 0.86],
		[1.04, 0.93, 0.82, 0.72, 0.09, 0.07, 0.07, 0.08, 0.08, 0.08, 0.11, 0.15, 0.18, 0.17, 0.18, 0.51, 0.67, 0.58, 0.47, 0.46, 0.85, 0.79, 0.70, 0.63, 0.58, 0.58, 0.59, 0.56, 0.59, 0.63, 0.68, 0.76, 0.88, 1.01, 1.05, 1.06],
		[1.15, 1.12, 0.94, 0.84, 0.76, 0.09, 0.07, 0.08, 0.09, 0.10, 0.13, 0.17, 0.20, 0.20, 0.30, 0.56, 0.70, 0.45, 0.49, 0.48, 1.04, 0.90, 0.79, 0.71, 0.64, 0.64, 0.63, 0.61, 0.64, 0.68, 0.74, 0.84, 0.97, 1.12, 1.15, 1.16],
		[1.08, 0.97, 0.87, 0.77, 0.09, 0.07, 0.07, 0.08, 0.07, 0.08, 0.11, 0.15, 0.20, 0.19, 0.19, 0.54, 0.70, 0.45, 0.50, 0.47, 0.89, 0.83, 0.73, 0.66, 0.60, 0.61, 0.61, 0.58, 0.61, 0.65, 0.71, 0.79, 0.91, 1.05, 1.09, 1.10],
		[0.63, 0.55, 0.48, 0.41, 0.12, 0.12, 0.10, 0.09, 0.10, 0.11, 0.13, 0.15, 0.16, 0.22, 0.34, 0.54, 0.36, 0.26, 0.41, 0.30, 0.85, 0.77, 0.66, 0.60, 0.55, 0.52, 0.51, 0.52, 0.59, 0.58, 0.64, 0.75, 0.86, 1.08, 1.08, 1.08],
		[0.56, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.48, 0.45, 0.40, 0.37, 0.34, 0.33, 0.33, 0.33, 0.35, 0.39, 0.51, 0.67, 0.83, 0.95, 1.04, 0.91],
		[0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.04, 0.31, 0.33, 0.35, 0.39, 0.45, 0.53, 0.64, 0.60, 0.59],
	],
]
const QI_ENV_SCALE := 0.72               # 剑气对「地图环境」（实心墙 / 关着的门 / 石头等硬摆件）的判定缩放：轮廓朝前缘内侧收拢到 72%，
                                         # 两翼/后缘明显收窄、前缘只微退；对敌人 / 虫卵 / 敌方弹体仍用完整轮廓，判定不变
const QI_DISSIPATE_TIME := 0.28          # 撞硬材质后的消散动画时长（停在原地：贴图推进到碎散帧 + 外扩淡出，与 battlefield.gd 一致）
const QI_AFTERGLOW_TIME := 0.50          # 消散动画结束后的残辉（月牙余辉在撞击处缓褪，与 battlefield.gd 一致）
const HARD_FIXTURE_MATERIALS := ["metal", "stone", "bone", "wood", "crystal", "light_metal", "shield"]
## 手机端靠近商品后攻击键变为「购买」按钮；判定半径与地面商品图标大小匹配
const SHOP_BUY_RADIUS := 46.0
# 满蓄放出的居合斩沿用 v1.67 的独立判定时长（不跟随普攻第三式 2.03 秒的完整收招节奏）
const CHARGED_SWING_DURATION := 0.52
# 攻击动作期间受击：不切受击动画，改用主角白色闪烁提示（时长与普通受击动画相当）
const HIT_FLASH_DURATION := 0.36
const BLINK_WEIGHT := 1.35        # 影袭这一刀有多重，见 materials.json 的 impact
const PHANTOM_WEIGHT := 0.7       # 幻影补的刀只有两成伤害，手感也轻一档
## 反击：按住蓄力最多 1 秒 → 松手后 20 帧前向判定体 → 命中敌方攻击判定触发 40 帧带位移突进斩（全程无敌）
## 数值（伤害/重量/位移/判定体尺寸/打击反馈）在 data/moves.json 的 counter 段，这里只保留状态与帧数口径
const COUNTER_NONE := 0
const COUNTER_CHARGE := 1
const COUNTER_GUARD := 2
const COUNTER_DASH := 3
const COUNTER_RECOVERY := 4
const COUNTER_FPS := 30.0
const COUNTER_CHARGE_TIME := 30.0 / COUNTER_FPS
const COUNTER_GUARD_TIME := 20.0 / COUNTER_FPS
const COUNTER_DASH_TIME := 40.0 / COUNTER_FPS
const COUNTER_RECOVERY_TIME := 15.0 / COUNTER_FPS
const COUNTER_HURT_LOCK := 0.36    # 蓄力被打断后的受击动画约 1/3 秒，这期间不可操作
const COUNTER_HIT_LEAD := 0.06     # 判定体提前量：守卫接触检查在敌人更新之前，需覆盖命中帧前几帧，避免永远慢一帧
const COUNTER_HIT_GRACE := 0.12    # 单次挥击命中帧后的容差，之后动作收势不再算可弹反

enum Mode { TITLE, PLAY, PAUSE, REWARD, BRANCH, OVER, WIN, EVENT, META, CARD }
enum EnemyType { WISP, CHARGER, CASTER, BOSS, CORPSE, SPLITTER, GUARDIAN, MINI, SKELETON, SPIDER_BASIC, SPIDER_SILK, SPIDER_ROCK, SPIDER_FIRE, SPIDER_VENOM, SPIDER_REAPER, SPIDER_COLOSSUS }
enum Pickup { SMALL_CARD = -6, BIG_CARD = -5, TREASURE = -4, GATE = -3, CHEST = -2, REST = -1 }
## 血瓶：商店专属消耗品（data/items.json 里 consumable=true），买下立刻回复 34 点生命，不占道具栏、不进宝箱/奇遇奖励池
const BLOOD_VIAL := "blood_vial"
const PLAYER_HP_BASE := 100.0       # 初始生命 100 点（旧 3 格血换算）
const PLAYER_HP_SCALE := PLAYER_HP_BASE / 3.0   # 旧 3 格血制 → 100 血制的换算倍率（33.333），存档迁移与按伤害比例的回血共用
const HEART_POINTS := 34.0          # 旧 1 格血折合 34 点（3 格 ≈ 100）
const PLAYER_HP_HARD_CAP := 334.0   # 旧 10 格上限折合 334 点
const BLOOD_VIAL_HEAL := 34.0
# 隐身烟雾宝物 id（data/treasures.json）
const TREASURE_SMOKE := "invisibility_smoke"
# 并列宝物（主动）：按 N 激活 10 秒；在主角所在位置生成幻影，按主角 0.5 秒前的移动与攻击行动，造成 20% 伤害
const TREASURE_JUXTAPOSITION := "juxtaposition"
const PHANTOM_DAMAGE_SCALE := 0.2
const JUX_DEFAULT_DURATION := 10.0
# 魔族血怒期间第四下普攻「坠月」的追击：面前 ±55° 锥形、220 像素内最近的敌人，以 620 px/s 追击贴近
const DEMON_PURSUIT_RANGE := 220.0
const DEMON_PURSUIT_HALF_ARC_DEG := 55.0
const DEMON_PURSUIT_SPEED := 620.0
const DEMON_PURSUIT_STOP_PAD := 18.0
# 怪物攻击令牌：限制同时出手的近战/远程怪物数量；每个新房间首次踏入时累计，满 5 间随机加一枚
const ATTACK_TOKEN_MELEE := "melee"
const ATTACK_TOKEN_RANGED := "ranged"
const ATTACK_TOKEN_START_MELEE := 2
const ATTACK_TOKEN_START_RANGED := 1
const ATTACK_TOKEN_ROOM_STEP := 5
const ATTACK_TOKEN_REST_TIME := 1.5   ## 攻击结束后令牌休眠秒数：期间仍算占用（不再立刻发放），且刚出手的怪也不能马上再拿
const ATTACK_TOKEN_YIELD_TIME := 0.06 ## 休眠刚结束的一小会儿先让位给别的等待者，避免排序靠前的怪每次都抢先拿回令牌

class Player:
	var pos := Dungeon.START
	var aim := -PI / 2.0
	var hp := 100.0
	var max_hp := 100.0
	var invulnerable := 0.0
	var hurt := 0.0
	# 攻击动作期间受击的闪烁计时（1 → 0）
	var hit_flash := 0.0
	var death_time := 0.0
	var level := 1
	var xp := 0.0
	var xp_need := 12.0
	var coins := 0
	var next_move := 0
	var last_attack := -99.0
	var cooldown := 0.0
	var lifesteal := 0.0
	var reach := 1.0
	var damage := 1.0
	var speed := 1.0
	var crit := 0.1
	# 暴击伤害倍率：基础 200%，「裂魂护腕」等道具可直接累加
	var crit_damage := 2.0
	# 主动技能冷却缩减（闪避 / 宝物；化魔 SP 持续不吃）：0.15 = 冷却 -15%
	var cooldown_reduction := 0.0
	var attack_speed := 1.0
	var wave_width := 1.0
	var charging := false
	var charge_time := 0.0
	# 这次蓄力前踏已经推进了多少判定位移（世界像素）；每次起手清零，蓄力期间单调追到 CHARGE_LUNGE_OFFSETS[朝向]
	var charge_lunge := Vector2.ZERO
	# 反击状态机：0 无 / 1 按住蓄力 / 2 松手后的前向判定体 / 3 突进斩 / 4 按满 1 秒未松的收招硬直
	var counter_state := 0
	var counter_time := 0.0
	var counter_angle := -PI / 2.0   # 屏幕系 8 向朝向，与贴图行一一对应
	var counter_dir := Vector2.DOWN  # 世界方向：前向判定体与突进位移共用
	var counter_travel := 0.0        # 本次突进已按曲线推进的意图距离（撞墙也继续计时，不会二次猛冲）
	var counter_trail: Array[Vector2] = []
	var inventory: Array[int] = []
	# 宝物栏：已拥有的永久宝物 id -> true（不再消耗次数，主动使用后进入冷却）
	var treasures: Dictionary = {}
	# 各宝物剩余冷却（秒）：id -> 剩余秒数，归零后移除
	var treasure_cds: Dictionary = {}
	# 隐身烟雾动作本身的时间轴（从起手开始计，秒；< 0 表示没在放；到下砸瞬间即结束，没有收招硬直）
	var smoke_time := -1.0
	var smoke_angle := 0.0
	# 隐身 + 无敌剩余时间（秒）：下砸瞬间置为 5 秒，同时驱动本体 20% 透明度
	var stealth_time := 0.0
	# 「并列」幻影激活剩余时间（秒）：按 N 激活时置为 10 秒，归零后幻影消失
	var jux_time := 0.0
	var dash_time := 0.0
	var dash_cooldown := 0.0
	var dash_dir := Vector2.DOWN
	var sprinting := false
	var move_dir := Vector2.DOWN
	var dash_trail: Array[Vector2] = []
	var branch := 0
	var branch_level := 10
	var charge_speed := 1.0
	var buff_time := 0.0
	var buff_cd := 0.0
	var charge_was_held := false
	var sp_kills := 0
	var sp_active := false
	var sp_time := 0.0
	var blink := 0.0
	var blink_dir := Vector2.DOWN
	var blink_trail: Array[Vector2] = []
	var afterimage_time := 0.0
	var afterimage_pos := Vector2.ZERO
	var input_lock := 0.0
	var knock := Vector2.ZERO        ## 受击击飞速度（世界像素/秒），按 knock_drag 指数衰减
	var knock_drag := 6.5
	var knock_dir := Vector2.RIGHT   ## 击飞方向，供后仰倒地动画朝向来源
	var knockdown := 0.0             ## 被震飞后的倒地→起身剩余时间（秒）
	var knockdown_max := 0.72
	var held := false                ## 被葬刀蛛钉在爪上：不能动，画面由它的骨架画
	var blade_glow := 0.0
	var eye_glow := 0.0
	var slash_time := 0.0
	var slash_from := Vector2.ZERO
	var slash_to := Vector2.ZERO
	var dash_origin := Vector2.ZERO
	# 这次闪避是否用来取消了出招/蓄力（取消时不再触发龙族御风剑气，闪避结束即可正常移动）
	var dash_cancel := false
	var rage_duration_bonus := 0.0
	var breath_dragon := 0.0
	var breath_demon := 0.0
	var dodge_check := 0.0
	var rage_kills := 0
	var ailments: Dictionary = {}    ## 身上的状态：id -> {left 还剩几秒, tick 几秒后掉血}
	var resists: Dictionary = {}     ## 暂时免疫的状态：id -> 还剩几秒
	var buff_max := 20.0

	func to_save_dict() -> Dictionary:
		var bag: Array[int] = []
		for item_idx in inventory:
			bag.append(item_idx)
		var d_trail: Array = []
		for pt in dash_trail:
			d_trail.append([pt.x, pt.y])
		var b_trail: Array = []
		for pt in blink_trail:
			b_trail.append([pt.x, pt.y])
		return {
			"pos": [pos.x, pos.y],
			"aim": aim,
			"hp": hp,
			"max_hp": max_hp,
			"invulnerable": invulnerable,
			"hurt": hurt,
			"hit_flash": hit_flash,
			"level": level,
			"xp": xp,
			"xp_need": xp_need,
			"coins": coins,
			"next_move": next_move,
			"last_attack": last_attack,
			"cooldown": cooldown,
			"lifesteal": lifesteal,
			"reach": reach,
			"damage": damage,
			"speed": speed,
			"crit": crit,
			"crit_damage": crit_damage,
			"cooldown_reduction": cooldown_reduction,
			"attack_speed": attack_speed,
			"wave_width": wave_width,
			"charging": charging,
			"charge_time": charge_time,
			"charge_lunge": [charge_lunge.x, charge_lunge.y],
			"inventory": bag,
			"treasures": treasures.duplicate(),
			"treasure_cds": treasure_cds.duplicate(),
			"smoke_time": smoke_time,
			"smoke_angle": smoke_angle,
			"stealth_time": stealth_time,
			"jux_time": jux_time,
			"dash_time": dash_time,
			"dash_cooldown": dash_cooldown,
			"dash_dir": [dash_dir.x, dash_dir.y],
			"sprinting": sprinting,
			"move_dir": [move_dir.x, move_dir.y],
			"dash_trail": d_trail,
			"branch": branch,
			"branch_level": branch_level,
			"charge_speed": charge_speed,
			"buff_time": buff_time,
			"buff_cd": buff_cd,
			"charge_was_held": charge_was_held,
			"blink": blink,
			"blink_dir": [blink_dir.x, blink_dir.y],
			"blink_trail": b_trail,
			"afterimage_time": afterimage_time,
			"afterimage_pos": [afterimage_pos.x, afterimage_pos.y],
			"input_lock": input_lock,
			"blade_glow": blade_glow,
			"eye_glow": eye_glow,
			"slash_time": slash_time,
			"slash_from": [slash_from.x, slash_from.y],
			"slash_to": [slash_to.x, slash_to.y],
			"dash_origin": [dash_origin.x, dash_origin.y],
			"dash_cancel": dash_cancel,
			"rage_duration_bonus": rage_duration_bonus,
			"breath_dragon": breath_dragon,
			"breath_demon": breath_demon,
			"dodge_check": dodge_check,
			"rage_kills": rage_kills,
			"ailments": ailments.duplicate(true),
			"resists": resists.duplicate(),
			"buff_max": buff_max,
			"sp_kills": sp_kills,
			"sp_active": sp_active,
			"sp_time": sp_time,
		}

	func from_save_dict(data: Dictionary, item_count: int) -> void:
		if data.is_empty():
			return
		var p = data.get("pos", [Dungeon.START.x, Dungeon.START.y])
		if typeof(p) == TYPE_ARRAY and p.size() == 2:
			pos = Vector2(float(p[0]), float(p[1]))
		aim = float(data.get("aim", aim))
		max_hp = maxf(1.0, float(data.get("max_hp", max_hp)))
		hp = clampf(float(data.get("hp", max_hp)), 0.0, max_hp)
		invulnerable = maxf(0.0, float(data.get("invulnerable", invulnerable)))
		hurt = maxf(0.0, float(data.get("hurt", hurt)))
		hit_flash = maxf(0.0, float(data.get("hit_flash", hit_flash)))
		death_time = 0.0
		level = clampi(int(data.get("level", level)), 1, MAX_LEVEL)
		xp = maxf(0.0, float(data.get("xp", xp)))
		xp_need = maxf(1.0, float(data.get("xp_need", xp_need)))
		coins = maxi(0, int(data.get("coins", coins)))
		next_move = clampi(int(data.get("next_move", next_move)), 0, 3)
		last_attack = float(data.get("last_attack", last_attack))
		cooldown = maxf(0.0, float(data.get("cooldown", cooldown)))
		lifesteal = maxf(0.0, float(data.get("lifesteal", lifesteal)))
		reach = maxf(0.1, float(data.get("reach", reach)))
		damage = maxf(0.1, float(data.get("damage", damage)))
		speed = maxf(0.1, float(data.get("speed", speed)))
		crit = clampf(float(data.get("crit", crit)), 0.0, 1.0)
		crit_damage = maxf(1.0, float(data.get("crit_damage", crit_damage)))
		cooldown_reduction = clampf(float(data.get("cooldown_reduction", cooldown_reduction)), 0.0, MAX_COOLDOWN_REDUCTION)
		attack_speed = maxf(0.1, float(data.get("attack_speed", attack_speed)))
		wave_width = maxf(0.1, float(data.get("wave_width", wave_width)))
		charging = bool(data.get("charging", false))
		charge_time = maxf(0.0, float(data.get("charge_time", 0.0)))
		var cl = data.get("charge_lunge", [0.0, 0.0])
		if typeof(cl) == TYPE_ARRAY and cl.size() == 2:
			charge_lunge = Vector2(float(cl[0]), float(cl[1]))
		inventory.clear()
		var raw_bag = data.get("inventory", [])
		if typeof(raw_bag) == TYPE_ARRAY:
			for raw_item in raw_bag:
				var idx := int(raw_item)
				if idx >= 0 and idx < item_count:
					inventory.append(idx)
		treasures.clear()
		var raw_treasures = data.get("treasures", {})
		if typeof(raw_treasures) == TYPE_DICTIONARY:
			for key in raw_treasures.keys():
				var tid := str(key)
				var raw_val = raw_treasures[key]
				# 兼容旧存档：之前存的是持有数量（>0 即有），现在统一归一化为永久拥有（true）
				var owned: bool = (typeof(raw_val) == TYPE_BOOL and bool(raw_val)) \
					or (typeof(raw_val) != TYPE_BOOL and int(raw_val) > 0)
				if owned and Data.treasure_index(tid) >= 0:
					# 宝物栏只能同时拥有一件：旧存档多件时保留最后获得的一件（顶掉前面）
					treasures.clear()
					treasures[tid] = true
		treasure_cds.clear()
		var raw_cds = data.get("treasure_cds", {})
		if typeof(raw_cds) == TYPE_DICTIONARY:
			for key in raw_cds.keys():
				var cid := str(key)
				var cd_left := maxf(0.0, float(raw_cds[key]))
				if cd_left > 0.0 and treasures.has(cid):
					treasure_cds[cid] = cd_left
		smoke_time = float(data.get("smoke_time", -1.0))
		smoke_angle = float(data.get("smoke_angle", 0.0))
		stealth_time = maxf(0.0, float(data.get("stealth_time", 0.0)))
		jux_time = maxf(0.0, float(data.get("jux_time", 0.0)))
		dash_time = maxf(0.0, float(data.get("dash_time", 0.0)))
		dash_cooldown = maxf(0.0, float(data.get("dash_cooldown", 0.0)))
		var dd = data.get("dash_dir", [0.0, 1.0])
		if typeof(dd) == TYPE_ARRAY and dd.size() == 2:
			dash_dir = Vector2(float(dd[0]), float(dd[1]))
		sprinting = bool(data.get("sprinting", false))
		var md = data.get("move_dir", [0.0, 1.0])
		if typeof(md) == TYPE_ARRAY and md.size() == 2:
			move_dir = Vector2(float(md[0]), float(md[1]))
		dash_trail.clear()
		var dt_raw = data.get("dash_trail", [])
		if typeof(dt_raw) == TYPE_ARRAY:
			for pt in dt_raw:
				if typeof(pt) == TYPE_ARRAY and pt.size() == 2:
					dash_trail.append(Vector2(float(pt[0]), float(pt[1])))
		branch = clampi(int(data.get("branch", branch)), 0, 2)
		branch_level = clampi(int(data.get("branch_level", branch_level)), 1, MAX_LEVEL)
		charge_speed = maxf(0.1, float(data.get("charge_speed", charge_speed)))
		buff_time = maxf(0.0, float(data.get("buff_time", 0.0)))
		buff_cd = maxf(0.0, float(data.get("buff_cd", 0.0)))
		charge_was_held = bool(data.get("charge_was_held", false))
		blink = maxf(0.0, float(data.get("blink", 0.0)))
		var bd = data.get("blink_dir", [0.0, 1.0])
		if typeof(bd) == TYPE_ARRAY and bd.size() == 2:
			blink_dir = Vector2(float(bd[0]), float(bd[1]))
		blink_trail.clear()
		var bt_raw = data.get("blink_trail", [])
		if typeof(bt_raw) == TYPE_ARRAY:
			for pt in bt_raw:
				if typeof(pt) == TYPE_ARRAY and pt.size() == 2:
					blink_trail.append(Vector2(float(pt[0]), float(pt[1])))
		afterimage_time = maxf(0.0, float(data.get("afterimage_time", 0.0)))
		var ap = data.get("afterimage_pos", [0.0, 0.0])
		if typeof(ap) == TYPE_ARRAY and ap.size() == 2:
			afterimage_pos = Vector2(float(ap[0]), float(ap[1]))
		input_lock = maxf(0.0, float(data.get("input_lock", 0.0)))
		blade_glow = float(data.get("blade_glow", 0.0))
		eye_glow = float(data.get("eye_glow", 0.0))
		slash_time = maxf(0.0, float(data.get("slash_time", 0.0)))
		var sf = data.get("slash_from", [0.0, 0.0])
		if typeof(sf) == TYPE_ARRAY and sf.size() == 2:
			slash_from = Vector2(float(sf[0]), float(sf[1]))
		var st = data.get("slash_to", [0.0, 0.0])
		if typeof(st) == TYPE_ARRAY and st.size() == 2:
			slash_to = Vector2(float(st[0]), float(st[1]))
		var dorig = data.get("dash_origin", [0.0, 0.0])
		if typeof(dorig) == TYPE_ARRAY and dorig.size() == 2:
			dash_origin = Vector2(float(dorig[0]), float(dorig[1]))
		dash_cancel = bool(data.get("dash_cancel", false))
		rage_duration_bonus = maxf(0.0, float(data.get("rage_duration_bonus", rage_duration_bonus)))
		breath_dragon = clampf(float(data.get("breath_dragon", breath_dragon)), 0.0, 100.0)
		breath_demon = clampf(float(data.get("breath_demon", breath_demon)), 0.0, 100.0)
		dodge_check = maxf(0.0, float(data.get("dodge_check", 0.0)))
		rage_kills = maxi(0, int(data.get("rage_kills", 0)))
		buff_max = maxf(1.0, float(data.get("buff_max", buff_max)))
		sp_kills = clampi(int(data.get("sp_kills", sp_kills)), 0, SP_KILLS_REQUIRED)
		sp_active = bool(data.get("sp_active", false))
		sp_time = maxf(0.0, float(data.get("sp_time", 0.0)))
		if sp_active:
			branch = BRANCH_DEMON
		else:
			branch = 0
		for id: String in data.get("ailments", {}):
			if Data.has_ailment(id):
				ailments[id] = data.ailments[id].duplicate()
		for id: String in data.get("resists", {}):
			resists[id] = float(data.resists[id])

	func reset_transient_state() -> void:
		pos = Dungeon.START
		aim = -PI / 2.0
		invulnerable = 0.0
		hurt = 0.0
		death_time = 0.0
		last_attack = -99.0
		cooldown = 0.0
		charging = false
		charge_time = 0.0
		charge_lunge = Vector2.ZERO
		counter_state = 0
		counter_time = 0.0
		counter_angle = -PI / 2.0
		counter_dir = Vector2.DOWN
		counter_travel = 0.0
		counter_trail.clear()
		dash_time = 0.0
		dash_cooldown = 0.0
		dash_dir = Vector2.DOWN
		sprinting = false
		move_dir = Vector2.DOWN
		dash_trail.clear()
		buff_time = 0.0
		buff_cd = 0.0
		charge_was_held = false
		blink = 0.0
		blink_dir = Vector2.DOWN
		blink_trail.clear()
		afterimage_time = 0.0
		afterimage_pos = Vector2.ZERO
		input_lock = 0.0
		smoke_time = -1.0
		stealth_time = 0.0
		jux_time = 0.0
		treasure_cds.clear()
		blade_glow = 0.0
		eye_glow = 0.0
		slash_time = 0.0
		slash_from = Vector2.ZERO
		slash_to = Vector2.ZERO
		dash_origin = Vector2.ZERO
		dodge_check = 0.0
		rage_kills = 0

class Enemy:
	var type: EnemyType
	var id := ""
	var ai := ""
	var hit_material := "flesh"
	var display_name := ""
	var pos := Vector2.ZERO
	var impulse := Vector2.ZERO
	var knockback := Vector2.ZERO
	var radius := 12.0
	var hp := 0.0
	var max_hp := 0.0
	var speed := 0.0
	var damage := 1.0
	var contact := 0.0
	var death := 0.45
	var phase := 0
	var phase_time := 1.0
	var charge_angle := 0.0
	var age := 0.0
	var offset := 0.0
	var telegraph := 0.0
	var summon := 5.5
	var shoot := 2.2
	var teleport := 4.0
	var split := false
	var raged := false
	var facing := Vector2(0.0, 1.0)
	var gait := 0.0
	var stride := 0.0
	var walk_time := 0.0
	var hurt := 0.0
	var blocks := 0                  ## 正面已经连续挡了几下
	var block_time := 0.0            ## 多久没再挨打就重新算；破防后是还剩多久恢复
	var guard_broken := false
	var block_flash := 0.0           ## 刚挡住一下，画面播格挡
	var attack_time := 0.0
	var attack_token_kind := ""      ## 正在占用的攻击令牌类型（melee/ranged）；空表示未持有
	var token_hold := 0.0            ## 瞬发型攻击（接触/施法/齐射）占用令牌的剩余秒数
	var token_yield := 0.0           ## 休眠刚结束的短暂让位（先让别人拿，没人要自己再拿）
	var pounce_time := 2.6
	var slam_time := 0.0
	var pounce_stuck := false
	var spin := 0.0
	var last_flip := 1.0
	var avoid_time := 0.0
	var avoid_dir := Vector2.ZERO
	var asleep := false              ## 大房间里还没察觉玩家：原地不动
	var nav_time := 0.0              ## 隔一小段时间才重新找一次路
	var act := ""                    ## 蜘蛛正在放的动作，空的是在走位（spider_ai.gd）
	var act_age := 0.0
	var attack := 0                  ## 第几招
	var fired := false               ## 这一招已经生效过
	var heading := 0.0               ## 身子实际朝哪（弧度）；facing 是画出来的斜向
	var leap_from := Vector2.ZERO    ## 跃斩从哪跳、落到哪（reaper_ai.gd）
	var leap_to := Vector2.ZERO
	var armor := {}                  ## 部位 → 石甲还剩多少，0 是碎了露着血肉（colossus_ai.gd）
	var mark := Vector2.ZERO         ## 这一招瞄准的地方
	var chain := 0                   ## 连咬还剩几口
	var doomed := false              ## 在土里挨了致命一击，出来就死
	var rests := {}                  ## 招式 → 还要歇多久才能再用
	var turn_wait := 0.0             ## 还要多久才能再转 45°
	var nav_dir := Vector2.ZERO      ## 直线被岩壁挡住时的绕行方向；零 = 直走

	func to_save_dict() -> Dictionary:
		return {
			"type": int(type),
			"id": id,
			"ai": ai,
			"hit_material": hit_material,
			"display_name": display_name,
			"pos": [pos.x, pos.y],
			"impulse": [impulse.x, impulse.y],
			"knockback": [knockback.x, knockback.y],
			"radius": radius,
			"hp": hp,
			"max_hp": max_hp,
			"speed": speed,
			"damage": damage,
			"contact": contact,
			"death": death,
			"phase": phase,
			"phase_time": phase_time,
			"charge_angle": charge_angle,
			"age": age,
			"offset": offset,
			"telegraph": telegraph,
			"summon": summon,
			"shoot": shoot,
			"teleport": teleport,
			"split": split,
			"raged": raged,
			"facing": [facing.x, facing.y],
			"gait": gait,
			"stride": stride,
			"walk_time": walk_time,
			"hurt": hurt,
			"blocks": blocks,
			"block_time": block_time,
			"guard_broken": guard_broken,
			"attack_time": attack_time,
			"attack_token_kind": attack_token_kind,
			"token_hold": token_hold,
			"pounce_time": pounce_time,
			"slam_time": slam_time,
			"pounce_stuck": pounce_stuck,
			"spin": spin,
			"last_flip": last_flip,
			"avoid_time": avoid_time,
			"avoid_dir": [avoid_dir.x, avoid_dir.y],
			"asleep": asleep,
			"act": act,
			"act_age": act_age,
			"attack": attack,
			"fired": fired,
			"heading": heading,
			"armor": armor,
		}

	static func from_save_dict(data: Dictionary) -> Enemy:
		var enemy := Enemy.new()
		enemy.type = int(data.get("type", 0)) as EnemyType
		enemy.id = str(data.get("id", ""))
		enemy.ai = str(data.get("ai", ""))
		enemy.hit_material = str(data.get("hit_material", "flesh"))
		enemy.display_name = str(data.get("display_name", ""))
		var p = data.get("pos", [0.0, 0.0])
		if typeof(p) == TYPE_ARRAY and p.size() == 2:
			enemy.pos = Vector2(float(p[0]), float(p[1]))
		var imp = data.get("impulse", [0.0, 0.0])
		if typeof(imp) == TYPE_ARRAY and imp.size() == 2:
			enemy.impulse = Vector2(float(imp[0]), float(imp[1]))
		var kb = data.get("knockback", [0.0, 0.0])
		if typeof(kb) == TYPE_ARRAY and kb.size() == 2:
			enemy.knockback = Vector2(float(kb[0]), float(kb[1]))
		enemy.radius = float(data.get("radius", 12.0))
		enemy.hp = float(data.get("hp", 0.0))
		enemy.max_hp = float(data.get("max_hp", 0.0))
		enemy.speed = float(data.get("speed", 0.0))
		enemy.damage = float(data.get("damage", 1.0))
		enemy.contact = float(data.get("contact", 0.0))
		enemy.death = float(data.get("death", 0.45))
		enemy.phase = int(data.get("phase", 0))
		enemy.phase_time = float(data.get("phase_time", 1.0))
		enemy.charge_angle = float(data.get("charge_angle", 0.0))
		enemy.age = float(data.get("age", 0.0))
		enemy.offset = float(data.get("offset", 0.0))
		enemy.telegraph = float(data.get("telegraph", 0.0))
		enemy.summon = float(data.get("summon", 5.5))
		enemy.shoot = float(data.get("shoot", 2.2))
		enemy.teleport = float(data.get("teleport", 4.0))
		enemy.split = bool(data.get("split", false))
		enemy.raged = bool(data.get("raged", false))
		var f = data.get("facing", [0.0, 1.0])
		if typeof(f) == TYPE_ARRAY and f.size() == 2:
			enemy.facing = Vector2(float(f[0]), float(f[1]))
		enemy.gait = float(data.get("gait", 0.0))
		enemy.stride = float(data.get("stride", 0.0))
		enemy.walk_time = float(data.get("walk_time", 0.0))
		enemy.hurt = float(data.get("hurt", 0.0))
		enemy.blocks = int(data.get("blocks", 0))
		enemy.block_time = float(data.get("block_time", 0.0))
		enemy.guard_broken = bool(data.get("guard_broken", false))
		enemy.attack_time = float(data.get("attack_time", 0.0))
		enemy.attack_token_kind = str(data.get("attack_token_kind", ""))
		enemy.token_hold = maxf(0.0, float(data.get("token_hold", 0.0)))
		enemy.pounce_time = float(data.get("pounce_time", 2.6))
		enemy.slam_time = float(data.get("slam_time", 0.0))
		enemy.pounce_stuck = bool(data.get("pounce_stuck", false))
		enemy.spin = float(data.get("spin", 0.0))
		enemy.last_flip = float(data.get("last_flip", 1.0))
		enemy.avoid_time = float(data.get("avoid_time", 0.0))
		enemy.asleep = bool(data.get("asleep", false))
		enemy.act = str(data.get("act", ""))
		enemy.act_age = float(data.get("act_age", 0.0))
		enemy.attack = int(data.get("attack", 0))
		enemy.fired = bool(data.get("fired", false))
		enemy.heading = float(data.get("heading", 0.0))
		var spider: Dictionary = Data.enemy(enemy.type).get("spider", {}) if enemy.type < Data.enemies().size() else {}
		if enemy.ai == "spider" and (spider.is_empty() or enemy.attack < 0 or enemy.attack >= spider.attacks.size() or (enemy.act != "" and not enemy.act in SpiderRig.actions(spider.skin))):
			enemy.phase = 0                  # 旧存档的招式对不上了：从走位重新开始
			enemy.act = ""
			enemy.attack = 0
		if ReaperAi.rigged(enemy):           # 招式中途的落点、钉住的主角都没存：从走位重新开始
			enemy.phase = 0
			enemy.act = ""
		if enemy.ai == "colossus":
			ColossusAi.restore(enemy, data.get("armor", {}))
		var av = data.get("avoid_dir", [0.0, 0.0])
		if typeof(av) == TYPE_ARRAY and av.size() == 2:
			enemy.avoid_dir = Vector2(float(av[0]), float(av[1]))
		return enemy

class Shot:
	var pierce := false
	var charged := false
	var breath_done := false
	var hit_stopped := false
	var pos := Vector2.ZERO
	var velocity := Vector2.ZERO
	var life := 4.5
	var max_life := 4.5
	var damage := 0.0
	var color := Color.WHITE
	var width := 1.0
	var hits: Array[Enemy] = []
	var egg_hits: Array = []
	var fixture_hits: Array = []
	var shooter := ""                ## 哪种蜘蛛吐的（怪物 id），空的是普通弹
	var attack := 0                  ## 它的第几招
	var age := 0.0
	var dissipate := 0.0             ## 撞上硬材质后的剩余消散动画时间（>0：停在原地碎散淡出，不再飞行/结算）
	var afterglow := 0.0             ## 消散结束后的残辉剩余时间（>0：只剩撞击处的月牙余辉，不再飞行/结算）
	var qi_di := -1                  ## 剑气八向贴图档位 0..7（E/SE/S/...顺时针，屏幕罗盘）；-1 = 旧存档按速度角推算

	func to_save_dict(enemy_list: Array[Enemy], egg_list: Array[Dungeon.Egg]) -> Dictionary:
		var hit_idx: Array[int] = []
		for e in hits:
			var idx := enemy_list.find(e)
			if idx >= 0:
				hit_idx.append(idx)
		var egg_idx: Array[int] = []
		for eg in egg_hits:
			var idx := egg_list.find(eg)
			if idx >= 0:
				egg_idx.append(idx)
		return {
			"pierce": pierce,
			"charged": charged,
			"breath_done": breath_done,
			"hit_stopped": hit_stopped,
			"pos": [pos.x, pos.y],
			"dissipate": dissipate,
			"afterglow": afterglow,
			"qi_di": qi_di,
			"velocity": [velocity.x, velocity.y],
			"life": life,
			"max_life": max_life,
			"damage": damage,
			"color": [color.r, color.g, color.b, color.a],
			"width": width,
			"shooter": shooter,
			"attack": attack,
			"hits": hit_idx,
			"egg_hits": egg_idx,
		}

	static func from_save_dict(data: Dictionary, enemy_list: Array[Enemy], egg_list: Array[Dungeon.Egg]) -> Shot:
		var shot := Shot.new()
		shot.pierce = bool(data.get("pierce", false))
		shot.charged = bool(data.get("charged", false))
		shot.breath_done = bool(data.get("breath_done", false))
		shot.hit_stopped = bool(data.get("hit_stopped", false))
		shot.dissipate = float(data.get("dissipate", 0.0))
		shot.afterglow = float(data.get("afterglow", 0.0))
		shot.qi_di = int(data.get("qi_di", -1))
		var p = data.get("pos", [0.0, 0.0])
		if typeof(p) == TYPE_ARRAY and p.size() == 2:
			shot.pos = Vector2(float(p[0]), float(p[1]))
		var v = data.get("velocity", [0.0, 0.0])
		if typeof(v) == TYPE_ARRAY and v.size() == 2:
			shot.velocity = Vector2(float(v[0]), float(v[1]))
		shot.life = float(data.get("life", 4.5))
		shot.max_life = float(data.get("max_life", 4.5))
		shot.damage = float(data.get("damage", 0.0))
		var c = data.get("color", [1.0, 1.0, 1.0, 1.0])
		if typeof(c) == TYPE_ARRAY and c.size() == 4:
			shot.color = Color(float(c[0]), float(c[1]), float(c[2]), float(c[3]))
		shot.width = float(data.get("width", 1.0))
		shot.attack = int(data.get("attack", 0))
		var owner := Data.enemy_index(str(data.get("shooter", "")))
		if owner >= 0 and shot.attack >= 0 and shot.attack < Data.enemy(owner).get("spider", {"attacks": []}).attacks.size():
			shot.shooter = str(data.shooter)
		var raw_hits = data.get("hits", [])
		if typeof(raw_hits) == TYPE_ARRAY:
			for raw_idx in raw_hits:
				var idx := int(raw_idx)
				if idx >= 0 and idx < enemy_list.size():
					shot.hits.append(enemy_list[idx])
		var raw_eggs = data.get("egg_hits", [])
		if typeof(raw_eggs) == TYPE_ARRAY:
			for raw_idx in raw_eggs:
				var idx := int(raw_idx)
				if idx >= 0 and idx < egg_list.size():
					shot.egg_hits.append(egg_list[idx])
		return shot

## 留在地上的一片：毒液滩、毒雾。radius 之内沾上状态，过了 active 秒就只剩画面
class Hazard:
	var fx := ""
	var pos := Vector2.ZERO
	var age := 0.0
	var active := 0.0
	var hold := 0.0      ## 特效播到第几秒停住，等 active 到了再播完；0 是一路播
	var radius := 0.0
	var ailment := ""

	## 特效该播到第几秒
	func fx_age() -> float:
		return age if hold <= 0.0 or age < hold else maxf(hold, age - active + hold)

## 从天花板掉下来或扔过来的石头：地上先画圈，warn 秒后落地，砸中圈里的主角（colossus_ai.gd）
class Rockfall:
	var owner: Enemy                 ## 谁弄下来的；它死了，还没落地的就不伤人了
	var at := Vector2.ZERO           ## 落点
	var thrown := false              ## 扔过来的（从 from 飞过来），否则是从头顶掉下来
	var from := Vector2.ZERO
	var lift := 0.0                  ## 出手时离地多高（像素）
	var wait := 0.0                  ## 还要多久才开始预警
	var near := 0.0                  ## 大于 0：开始预警时落点改到主角周围这么远以内
	var age := 0.0                   ## 预警开始后过了多久
	var warn := 1.0
	var radius := 0.0
	var damage := 0.0
	var depth := 1.0                 ## 地面前后方向压扁多少
	var landed := false

	func progress() -> float:
		return clampf(age / maxf(warn, 0.01), 0.0, 1.0)

class Swing:
	var active := false
	var move := 0
	var angle := 0.0
	var elapsed := 0.0
	# 本次出招的攻速倍率（attack_speed × 血怒等临时加速），出手瞬间锁定，刀速/判定/后摇一起随它加快
	var speed := 1.0
	var direction := -1
	var fired := false
	var sound_played := false
	var charged := false
	var boost := false
	var hits: Array[Enemy] = []
	var egg_hits: Array = []
	var fixture_hits: Array = []

	func to_save_dict(enemy_list: Array[Enemy], egg_list: Array[Dungeon.Egg]) -> Dictionary:
		var hit_idx: Array[int] = []
		for e in hits:
			var idx := enemy_list.find(e)
			if idx >= 0:
				hit_idx.append(idx)
		var egg_idx: Array[int] = []
		for eg in egg_hits:
			var idx := egg_list.find(eg)
			if idx >= 0:
				egg_idx.append(idx)
		return {
			"active": active,
			"move": move,
			"angle": angle,
			"elapsed": elapsed,
			"speed": speed,
			"direction": direction,
			"fired": fired,
			"charged": charged,
			"boost": boost,
			"hits": hit_idx,
			"egg_hits": egg_idx,
		}

	func from_save_dict(data: Dictionary, enemy_list: Array[Enemy], egg_list: Array[Dungeon.Egg]) -> void:
		active = bool(data.get("active", false))
		move = int(data.get("move", 0))
		angle = float(data.get("angle", 0.0))
		elapsed = float(data.get("elapsed", 0.0))
		speed = maxf(0.1, float(data.get("speed", 1.0)))
		direction = int(data.get("direction", -1))
		fired = bool(data.get("fired", false))
		charged = bool(data.get("charged", false))
		boost = bool(data.get("boost", false))
		hits.clear()
		egg_hits.clear()
		fixture_hits.clear()
		var raw_hits = data.get("hits", [])
		if typeof(raw_hits) == TYPE_ARRAY:
			for raw_idx in raw_hits:
				var idx := int(raw_idx)
				if idx >= 0 and idx < enemy_list.size():
					hits.append(enemy_list[idx])
		var raw_eggs = data.get("egg_hits", [])
		if typeof(raw_eggs) == TYPE_ARRAY:
			for raw_idx in raw_eggs:
				var idx := int(raw_idx)
				if idx >= 0 and idx < egg_list.size():
					egg_hits.append(egg_list[idx])

# 给“并列”幻影的回放状态：字段/方法对齐 ArmedMotion.update_pose 对 run 的最小读取面
class ReplayPlayer:
	var hp := 1.0
	var smoke_time := -1.0
	var smoke_angle := 0.0
	var hurt := 0.0
	var dash_time := 0.0
	var dash_dir := Vector2.DOWN
	var charging := false
	var charge_time := 0.0
	var death_time := 0.0
	var branch := 0
	var aim := 0.0
	var sprinting := false
	var knockdown := 0.0
	var knockdown_max := 0.72

class ReplaySwing:
	var active := false
	var move := 0
	var angle := 0.0
	var direction := -1
	var elapsed := 0.0
	var speed := 1.0
	var charged := false

class ReplayRun:
	var player := ReplayPlayer.new()
	var swing := ReplaySwing.new()
	var progress := 0.0
	var move_dict: Dictionary = {}
	var skin := Color.WHITE

	func swing_progress() -> float:
		return progress

	func move_data(_move: int) -> Dictionary:
		return move_dict

	func blade_skin() -> Color:
		return skin

var dungeon := Dungeon.new()
var player := Player.new()
var swing := Swing.new()
# “并列”宝物：幻影状态（激活后在主角位置生成；移动/朝向/攻击都按主角 0.5 秒前的快照复读，伤害 20%）
var phantom_clock := 0.0
var phantom_active := false
var phantom_pos := Vector2.ZERO
var phantom_facing := Vector2.DOWN
var phantom_start_clock := -1.0
# 幻影复读「影袭」（魔族闪避后的化影瞬移斩）：消失阶段隐藏；完成自身影袭时按 20% 伤害结算并现身
var phantom_hidden := false
var phantom_blink_serial := -1
var phantom_slash_time := 0.0
var phantom_slash_from := Vector2.ZERO
var phantom_slash_to := Vector2.ZERO
var _hero_blink_serial := 0
# 魔族血怒「坠月」追击目标（仅本次出招有效，不写入存档）
var pursuit_target: Enemy = null
var phantom_swing := Swing.new()
var phantom_progress := -1.0
var phantom_pulse := 0.0
var phantom_attack_serial := 0
var phantom_debug_log := false
var _phantom_history: Array[Dictionary] = []
var _hero_swing_serial := 0
var _phantom_swing_serial := -1
var _phantom_last_progress := -1.0
var _phantom_dealing_damage := false
var last_damage_source := "hero"
var enemies: Array[Enemy] = []
var bullets: Array[Shot] = []
var hazards: Array[Hazard] = []
var rocks: Array[Rockfall] = []
var _player_was := Vector2.ZERO
var _player_drift := Vector2.ZERO
var waves: Array[Shot] = []
var battlefield = null                     ## 由 Main 注入：扇形补偿用（HD-2D 透视）；为空时不做补偿
var rng := RandomNumberGenerator.new()
var buy_target := Vector2(-1.0, -1.0)
var mode := Mode.TITLE
var offers: Array[int] = []
var selected := 0
var branch_pick := 0
var kills := 0
var time := 0.0
var hurt_slowdown := 0.0
# 隐身烟雾特效计时（秒，从下砸瞬间开始；独立于角色动作，烟雾在动作结束后继续弥漫并淡出）
var smoke_fx_time := -1.0
var smoke_fx_pos := Vector2.ZERO
var smoke_fx_dir := Vector2.RIGHT
# 反击（data/moves.json counter 段）：弹反闪光的存活计时/位置，与本次突进已命中的敌人（每敌只吃一次）
var _counter_cfg_cache: Dictionary = {}
var _counter_hits: Array = []
var _counter_parry_token := RefCounted.new()
var counter_parry_time := -1.0
var counter_parry_pos := Vector2.ZERO
var counter_parry_dir := Vector2.RIGHT
var counter_dash_hits := 0
var _counter_prev_pos := Vector2.ZERO
var knockback_scale := 1.0
var banner := ""
var banner_time := 0.0
var room_revision := 0
var attack_tokens_melee := ATTACK_TOKEN_START_MELEE
var attack_tokens_ranged := ATTACK_TOKEN_START_RANGED
## 攻击结束后正在休眠的令牌：{kind, t, owner}；休眠期间仍算占用（不再立刻发放），t 归零才回令牌池
var attack_token_rests: Array = []
var rooms_passed := 0
var movement_delta := Vector2.ZERO
var meta := Meta.new()
var cards := SoulCards.new()
var card_view := {}                        ## Mode.CARD 正在看的：{big, worn} 刚得的大卡，或 {small, pickup} 等着插的小卡
var card_pick := 0                         ## 选中第几个插槽
var cards_kept := 0                        ## 上一局带回来几张大卡，结算画面用
var event_index := -1
var event_pick := 0
var ember_gained := 0
var ember_kept := 0
var movement_input := Vector2.ZERO
# 用「确认/攻击」键从主界面开局时，这一下按住不算出招（否则一进关就自动挥一刀还锁住移动）
var ui_confirm_latch := false
# 战斗中低频节流自动保存崩溃恢复快照（秒）；异步写盘避免单帧尖刺
const CRASH_AUTOSAVE_INTERVAL := 2.5
var _crash_save_timer := 0.0

func _new_fresh_player() -> Player:
	var fresh := Player.new()
	# 局外「坚盾」：每条命开局多 17 点生命；其他局内属性一律从 Lv.1 初始值开始
	fresh.max_hp = PLAYER_HP_BASE + HEART_POINTS * meta.level_of("G2")
	fresh.hp = fresh.max_hp
	return fresh

func _is_crash_saveable_mode(m: int) -> bool:
	return m in [Mode.PLAY, Mode.PAUSE, Mode.BRANCH, Mode.REWARD, Mode.EVENT]

func to_crash_save_dict(mode_override := -1) -> Dictionary:
	var save_mode: int = mode if mode_override < 0 else mode_override
	var egg_list: Array[Dungeon.Egg] = dungeon.rooms[dungeon.index].eggs if not dungeon.rooms.is_empty() else []
	var enemies_out: Array[Dictionary] = []
	for enemy in enemies:
		enemies_out.append(enemy.to_save_dict())
	var bullets_out: Array[Dictionary] = []
	for bullet in bullets:
		bullets_out.append(bullet.to_save_dict(enemies, egg_list))
	var waves_out: Array[Dictionary] = []
	for wave in waves:
		waves_out.append(wave.to_save_dict(enemies, egg_list))
	var offers_out: Array[int] = []
	for item_idx in offers:
		offers_out.append(item_idx)
	return {
		"version": 3,
		"mode": save_mode,
		"rng_seed": str(rng.seed),
		"rng_state": str(rng.state),
		"dungeon": dungeon.to_save_dict(),
		"player": player.to_save_dict(),
		"enemies": enemies_out,
		"bullets": bullets_out,
		"waves": waves_out,
		"swing": swing.to_save_dict(enemies, egg_list),
		"offers": offers_out,
		"selected": selected,
		"branch_pick": branch_pick,
		"kills": kills,
		"time": time,
		"hurt_slowdown": hurt_slowdown,
		"knockback_scale": knockback_scale,
		"banner": banner,
		"banner_time": banner_time,
		"room_revision": room_revision,
		"attack_tokens_melee": attack_tokens_melee,
		"attack_tokens_ranged": attack_tokens_ranged,
		"rooms_passed": rooms_passed,
		"event_index": event_index,
		"event_pick": event_pick,
		"ember_gained": ember_gained,
		"ember_kept": ember_kept,
		"cards": cards.to_save_dict(),
	}

func save_crash_snapshot(mode_override := -1, sync := false) -> void:
	var target_mode: int = mode if mode_override < 0 else mode_override
	if not _is_crash_saveable_mode(target_mode) or player.hp <= 0.0 or dungeon.rooms.is_empty():
		return
	_crash_save_timer = 0.0
	meta.save_crash_run(to_crash_save_dict(target_mode), not sync)

func has_recoverable_crash_run() -> bool:
	return meta.has_crash_run()

func restore_from_crash_save() -> bool:
	if not meta.has_crash_run():
		meta.clear_crash_run()
		return false
	var data: Dictionary = meta.crash_run
	var d_raw = data.get("dungeon", {})
	if typeof(d_raw) != TYPE_DICTIONARY or not dungeon.from_save_dict(d_raw):
		meta.clear_crash_run()
		return false
	var p_raw = data.get("player", {})
	if typeof(p_raw) != TYPE_DICTIONARY or float(p_raw.get("hp", 0.0)) <= 0.0:
		meta.clear_crash_run()
		return false
	# 崩溃存档迁移到 100 血制：v1（旧 3 格血制）按 100/3 直接换算；v2（50 血制）统一 ×2
	var save_ver := int(data.get("version", 1))
	if save_ver < 3:
		p_raw = p_raw.duplicate(true)
		data = data.duplicate(true)
		data["player"] = p_raw
		var mult := PLAYER_HP_SCALE if save_ver < 2 else 2.0
		if save_ver < 2 and float(p_raw.get("max_hp", 0.0)) <= 10.5:
			p_raw["max_hp"] = maxf(1.0, roundf(float(p_raw.get("max_hp", 3.0)) * mult))
			p_raw["hp"] = clampf(roundf(float(p_raw.get("hp", 3.0)) * mult), 0.0, float(p_raw["max_hp"]))
		elif save_ver >= 2:
			p_raw["max_hp"] = maxf(1.0, float(p_raw.get("max_hp", 50.0)) * mult)
			p_raw["hp"] = clampf(float(p_raw.get("hp", 50.0)) * mult, 0.0, float(p_raw["max_hp"]))
		var dmg_mult := PLAYER_HP_SCALE if save_ver < 2 else 2.0
		for raw_e in data.get("enemies", []):
			if typeof(raw_e) == TYPE_DICTIONARY and raw_e.has("damage"):
				raw_e["damage"] = roundf(float(raw_e["damage"]) * dmg_mult)
		for raw_b in data.get("bullets", []):
			if typeof(raw_b) == TYPE_DICTIONARY and raw_b.has("damage"):
				raw_b["damage"] = roundf(float(raw_b["damage"]) * dmg_mult)
		# 迁移结果立即回写内存里的崩溃快照并标成 v3：同一份快照再走 restore 时不会二次乘倍率
		data["version"] = 3
		meta.crash_run = data
	player = _new_fresh_player()
	player.from_save_dict(p_raw, Data.items().size())
	if player.hp <= 0.0:
		meta.clear_crash_run()
		player = _new_fresh_player()
		return false
	rng.seed = int(str(data.get("rng_seed", "0")))
	rng.state = int(str(data.get("rng_state", "0")))
	enemies.clear()
	var e_raw = data.get("enemies", [])
	if typeof(e_raw) == TYPE_ARRAY:
		for raw_e in e_raw:
			if typeof(raw_e) == TYPE_DICTIONARY:
				enemies.append(Enemy.from_save_dict(raw_e))
	if dungeon.relaid:                              # 生成规则改过的旧存档：陷在岩壁里的挪到空地
		if dungeon.blocks_circle(player.pos, 4.0):
			player.pos = dungeon.start_position()
		for enemy in enemies:
			if enemy.hp > 0.0 and dungeon.blocks_circle(enemy.pos, 4.0):
				enemy.pos = _spawn_position(player.pos, 200.0)
	var egg_list: Array[Dungeon.Egg] = dungeon.rooms[dungeon.index].eggs
	bullets.clear()
	hazards.clear()
	rocks.clear()
	var b_raw = data.get("bullets", [])
	if typeof(b_raw) == TYPE_ARRAY:
		for raw_b in b_raw:
			if typeof(raw_b) == TYPE_DICTIONARY:
				bullets.append(Shot.from_save_dict(raw_b, enemies, egg_list))
	waves.clear()
	var w_raw = data.get("waves", [])
	if typeof(w_raw) == TYPE_ARRAY:
		for raw_w in w_raw:
			if typeof(raw_w) == TYPE_DICTIONARY:
				pass  # 剑气类技能已取消：旧存档中的飞行剑气不再恢复
	swing = Swing.new()
	var s_raw = data.get("swing", {})
	if typeof(s_raw) == TYPE_DICTIONARY:
		swing.from_save_dict(s_raw, enemies, egg_list)
	offers.clear()
	var offers_raw = data.get("offers", [])
	if typeof(offers_raw) == TYPE_ARRAY:
		for item_idx in offers_raw:
			offers.append(int(item_idx))
	selected = int(data.get("selected", 0))
	branch_pick = int(data.get("branch_pick", 0))
	kills = maxi(0, int(data.get("kills", 0)))
	time = maxf(0.0, float(data.get("time", 0.0)))
	hurt_slowdown = maxf(0.0, float(data.get("hurt_slowdown", 0.0)))
	knockback_scale = maxf(0.0, float(data.get("knockback_scale", knockback_scale)))
	banner = str(data.get("banner", ""))
	banner_time = maxf(0.0, float(data.get("banner_time", 0.0)))
	room_revision = int(data.get("room_revision", room_revision + 1)) + 1
	attack_tokens_melee = maxi(ATTACK_TOKEN_START_MELEE, int(data.get("attack_tokens_melee", ATTACK_TOKEN_START_MELEE)))
	attack_tokens_ranged = maxi(ATTACK_TOKEN_START_RANGED, int(data.get("attack_tokens_ranged", ATTACK_TOKEN_START_RANGED)))
	rooms_passed = maxi(0, int(data.get("rooms_passed", 0)))
	event_index = int(data.get("event_index", -1))
	event_pick = int(data.get("event_pick", 0))
	ember_gained = maxi(0, int(data.get("ember_gained", 0)))
	ember_kept = maxi(0, int(data.get("ember_kept", 0)))
	cards.from_save_dict(data.get("cards", {}))
	card_view = {}
	ui_confirm_latch = false
	movement_delta = Vector2.ZERO
	movement_input = Vector2.ZERO
	buy_target = Vector2(-1.0, -1.0)
	_crash_save_timer = 0.0
	var saved_mode := int(data.get("mode", Mode.PLAY))
	mode = (saved_mode if _is_crash_saveable_mode(saved_mode) else Mode.PLAY) as Mode
	return true

func reset_character_for_new_game() -> void:
	player = _new_fresh_player()
	meta.clear_crash_run()

func start_new_game_in_slot(slot_idx: int) -> void:
	meta.slot = clampi(slot_idx, 0, Meta.MAX_SLOTS - 1)
	meta.reset_all()
	player = _new_fresh_player()
	meta.save_meta()

func load_slot(slot_idx: int) -> bool:
	meta.set_slot(slot_idx)
	player = _new_fresh_player()
	return meta.has_save()

func start(seed_value: int, start_theme := -1) -> void:
	rng.seed = seed_value
	dungeon.forced_start_theme = start_theme
	ui_confirm_latch = false
	# 肉鸽规则：每次新开局一律从 Lv.1 开始，只根据局外节点生成全新初始属性
	player = _new_fresh_player()
	swing = Swing.new()
	offers.clear()
	kills = 0
	time = 0.0
	event_index = -1
	event_pick = 0
	ember_gained = 0
	ember_kept = 0
	cards_kept = 0
	card_view = {}
	cards.begin(self, seed_value)
	_crash_save_timer = 0.0
	_counter_cfg_cache = Data.counter_config()
	_counter_hits.clear()
	counter_parry_time = -1.0
	counter_dash_hits = 0
	mode = Mode.PLAY
	_reset_attack_token_rules()
	_start_floor(0)

func quit_active_run(keep_rewards := true) -> void:
	# 主动退出：清掉崩溃续玩快照；PC 主动关窗等默认按阵亡规则结算余烬，中途主动放弃传 keep_rewards=false 不保留本局奖励
	meta.clear_crash_run()
	ember_kept = _settle(false) if keep_rewards else 0
	player = _new_fresh_player()
	enemies.clear()
	bullets.clear()
	hazards.clear()
	rocks.clear()
	waves.clear()
	swing = Swing.new()
	offers.clear()
	_crash_save_timer = 0.0
	mode = Mode.TITLE

## 结算余烬、战绩，把本局得到的大卡收进收藏；返回留下多少余烬。小卡不进收藏，下一局开局时槽位都是空的
func _settle(won: bool) -> int:
	cards_kept = cards.gained.size()
	meta.keep_cards(cards.gained)
	cards.gained.clear()
	return meta.settle(ember_gained, won, dungeon.depth + 1, kills)

func abandon_crash_run() -> void:
	# 重开游戏后选择放弃崩溃恢复快照：按阵亡规则结算当时已得余烬并清空快照
	if not meta.has_crash_run():
		meta.clear_crash_run()
		player = _new_fresh_player()
		return
	var data: Dictionary = meta.crash_run
	var d_raw = data.get("dungeon", {})
	var depth_reached: int = int(d_raw.get("depth", 0)) + 1 if typeof(d_raw) == TYPE_DICTIONARY else 1
	var saved_ember := maxi(0, int(data.get("ember_gained", 0)))
	var saved_kills := maxi(0, int(data.get("kills", 0)))
	var saved_cards = data.get("cards", {})
	meta.clear_crash_run()
	if typeof(saved_cards) == TYPE_DICTIONARY:
		meta.keep_cards(SoulCards.clean_bigs(saved_cards.get("gained", [])))
	ember_kept = meta.settle(saved_ember, false, depth_reached, saved_kills)
	player = _new_fresh_player()

func end_run(keep_rewards := true) -> void:
	if mode != Mode.PAUSE:
		return
	quit_active_run(keep_rewards)

func _start_floor(depth: int) -> void:
	# 血脉觉醒后不再生成血脉奇遇房
	dungeon.generate(depth, rng, false)
	# generate() 内部会先 enter(0) 把起点房标成 visited，这里单独把这间新起点房计入经过房间数
	_count_passed_room()
	_enter_room(0, dungeon.start_position())
	_set_banner("第 %d 层 · %s" % [depth + 1, Data.theme_boss_name(dungeon.theme) if dungeon.rooms[0].lair else Data.theme_name(dungeon.theme)], 2.6)
	save_crash_snapshot()

func next_floor() -> void:
	for room: Dungeon.Room in dungeon.rooms:          # Boss 掉的大卡忘了捡，过门时自动收走
		for pickup: Dictionary in room.pickups:
			if int(pickup.item) == Pickup.BIG_CARD:
				cards.take_big(self, pickup.big)
				notice.emit(player.pos, "收走大卡牌 · %s" % Data.big_card(pickup.big.card).name, Color.KHAKI)
	var settle_cfg := Data.meta_settle()
	if dungeon.depth + 1 >= dungeon.floor_count():
		ember_gained += int(settle_cfg.win_ember) + meta.take_daily_win_bonus()
		meta.clear_crash_run()
		ember_kept = _settle(true)
		mode = Mode.WIN
		return
	ember_gained += int(settle_cfg.floor_ember)
	player.coins += 6
	player.hp = minf(player.max_hp, player.hp + HEART_POINTS)
	_start_floor(dungeon.depth + 1)

func tick(dt: float, movement: Vector2, aim_point: Vector2, attack: bool,
		confirm: bool, buy: bool, pause: bool, restart: bool, choice: int,
		dash_pressed := false, dash_held := false, charge_held := false,
		treasure_pressed := false, sp_pressed := false, skill_pressed := -1,
		counter_pressed := false, counter_held := false) -> void:
	movement_delta = Vector2.ZERO
	movement_input = Vector2.ZERO
	match mode:
		Mode.TITLE:
			if confirm:
				start(randi())
				ui_confirm_latch = true
			return
		Mode.PAUSE:
			if pause:
				mode = Mode.PLAY
			return
		Mode.BRANCH:
			# 魔息/龙息觉醒与血脉二选一已取消；龙族暂时下放
			mode = Mode.PLAY
			return
		Mode.REWARD:
			if choice != 0:
				selected = 0 if choice < 0 else 1
			if confirm:
				var chosen_item := offers[selected]
				offers.clear()
				mode = Mode.PLAY
				apply_item(chosen_item)
			return
		Mode.EVENT:
			if choice != 0:
				event_pick = 0 if choice < 0 else 1
			if confirm:
				_resolve_event(event_pick)
			return
		Mode.CARD:
			_tick_card_view(choice, confirm, pause)
			return
		Mode.META:
			return
		Mode.OVER, Mode.WIN:
			# 结算后回主界面，不再直接重开第一层
			if restart or confirm:
				mode = Mode.TITLE
			return
	if ui_confirm_latch:
		if attack:
			attack = false
		else:
			ui_confirm_latch = false
	if pause:
		save_crash_snapshot(Mode.PAUSE)
		mode = Mode.PAUSE
		return
	if dt <= 0.0:
		return

	time += dt
	if smoke_fx_time >= 0.0:
		smoke_fx_time += dt
		if smoke_fx_time >= smoke_fx_life():
			smoke_fx_time = -1.0
	# 魔族闪避：从按下到动作结束前 0.1 秒，锁住移动、攻击、闪避与蓄力
	if player.input_lock > 0.0:
		player.input_lock = maxf(0.0, player.input_lock - dt)
		movement = Vector2.ZERO
		attack = false
		dash_pressed = false
		dash_held = false
		charge_held = false
		treasure_pressed = false
		sp_pressed = false
		skill_pressed = -1
		counter_pressed = false
		counter_held = false
	if player.knockdown > 0.0:
		player.knockdown = maxf(0.0, player.knockdown - dt)
		movement = Vector2.ZERO
		attack = false
		dash_pressed = false
		dash_held = false
		charge_held = false
		treasure_pressed = false
		skill_pressed = -1
		counter_pressed = false
		counter_held = false
		if player.counter_state != COUNTER_NONE:
			_abort_counter()
	if hurt_slowdown > 0.0:
		hurt_slowdown -= dt
		dt *= 0.28
	phantom_clock += dt
	banner_time = maxf(0.0, banner_time - dt)
	if player.hp <= 0.0:
		if player.death_time == 0.0:
			hero_action.emit("hero_death", false)
			cards.clear_field()
		player.death_time += dt
		if player.death_time > 1.1:
			# 死亡结束本局：只结算局外余烬与战绩，清掉崩溃恢复快照，下次进副本从 Lv.1 重新开始
			meta.clear_crash_run()
			ember_kept = _settle(false)
			mode = Mode.OVER
			return
	else:
		player.invulnerable = maxf(0.0, player.invulnerable - dt)
		player.stealth_time = maxf(0.0, player.stealth_time - dt)
		if player.jux_time > 0.0:
			player.jux_time = maxf(0.0, player.jux_time - dt)
			if player.jux_time <= 0.0:
				hero_action.emit("jux_end", false)
		# 宝物冷却（10 秒）：从按下使用开始计时，独立于隐身持续时间
		for tid in player.treasure_cds.keys():
			var cd_left := float(player.treasure_cds[tid]) - dt
			if cd_left <= 0.0:
				player.treasure_cds.erase(tid)
			else:
				player.treasure_cds[tid] = cd_left
		# 宝物按钮（PC 的 N / 手机「宝」键）：按下即起手隐身烟雾（不消耗持有，进入冷却）
		if treasure_pressed:
			_try_use_treasure(aim_point)
		if skill_pressed >= 0:
			cards.use(self, skill_pressed, aim_point)
		cards.tick(self, dt)
		# 隐身烟雾动作时间轴：只播到 f13（0.4333 秒）下砸瞬间，立刻触发 5 秒隐身 + 无敌并结束动作；
		# 下砸后不再有收招硬直，同一帧就能移动 / 出刀 / 闪避 / 蓄力。
		if player.smoke_time >= 0.0:
			player.smoke_time += dt
			if player.smoke_time >= smoke_impact_time() - 0.0001:
				_trigger_smoke_impact()
				player.smoke_time = -1.0
		player.dodge_check = maxf(0.0, player.dodge_check - dt)
		player.hurt = maxf(0.0, player.hurt - 3.0 * dt)
		player.hit_flash = maxf(0.0, player.hit_flash - dt / HIT_FLASH_DURATION)
		player.cooldown = maxf(0.0, player.cooldown - dt)
		player.dash_cooldown = maxf(0.0, player.dash_cooldown - dt)
		var was_dashing := player.dash_time > 0.0
		player.dash_time = maxf(0.0, player.dash_time - dt)
		# SP 变身计时：30 秒结束后退回凡刃，清空 SP 并重新开始累计击杀
		if player.sp_active:
			player.sp_time = maxf(0.0, player.sp_time - dt)
			if player.sp_time <= 0.0:
				_end_sp()
		player.charging = false
		player.charge_time = 0.0
		player.charge_was_held = false
		if counter_parry_time >= 0.0:
			counter_parry_time += dt
			if counter_parry_time >= 0.24:
				counter_parry_time = -1.0
		# 反击按钮：按下起手（按住蓄力最多 1 秒）；蓄力/判定体/突进/收招硬直期间不接受其它操作
		if counter_pressed and player.counter_state == COUNTER_NONE and _can_start_counter():
			var counter_aim: float = (aim_point - player.pos).angle() if aim_point.distance_squared_to(player.pos) > 1.0 else player.aim
			_start_counter(counter_aim)
		# 突进位移在 0.42 秒已经走完，后面的 40 帧随挥不再锁操作：一有移动/闪避/攻击等输入就立刻收掉随挥照常行动；
		# 没有输入时继续把随挥动作播完，不会硬生生截断动画。
		if player.counter_state == COUNTER_DASH and player.counter_time >= _counter_num("dash_move_time", 0.42) - 0.0001:
			var wants_action := movement.length() > 0.2 or dash_pressed or attack or counter_pressed \
				or sp_pressed or treasure_pressed or skill_pressed >= 0
			if wants_action:
				_abort_counter()
				player.invulnerable = minf(player.invulnerable, 0.08)
				player.dodge_check = 0.0
		if player.counter_state != COUNTER_NONE:
			attack = false
			dash_pressed = false
			dash_held = false
			sp_pressed = false
			treasure_pressed = false
			charge_held = false
			skill_pressed = -1
		# SP 键：集满 20 杀后按下化魔（血怒随变身自动开启 30 秒）
		if sp_pressed and player.sp_kills >= SP_KILLS_REQUIRED and not player.sp_active \
				and player.smoke_time < 0.0 and player.dash_time <= 0.0:
			_activate_sp()
		if player.charging:
			attack = false
		if dash_pressed and player.dash_cooldown <= 0.0 and player.smoke_time < 0.0:
			_start_dash(movement)
		player.sprinting = dash_held and player.dash_time <= 0.0 and not player.charging and player.smoke_time < 0.0
		var before_movement := player.pos
		_update_counter_state(dt, counter_held)
		if was_dashing and player.dash_time <= 0.0:
			_on_dash_end()
		player.afterimage_time = maxf(0.0, player.afterimage_time - dt)
		if player.blink > 0.0:
			player.blink = maxf(0.0, player.blink - dt)
			if player.blink <= 0.0:
				_blink_strike()
		if player.buff_time > 0.0:
			player.buff_time = maxf(0.0, player.buff_time - dt)
			player.hp = maxf(4.0, player.hp - 1.84 * dt)
		player.buff_cd = maxf(0.0, player.buff_cd - dt)
		player.slash_time = maxf(0.0, player.slash_time - dt)
		if not cards.rush.is_empty():                # 大卡「冲锋」：跑步动画跟着冲的方向
			if player.counter_state != COUNTER_NONE:
				player.dash_trail.clear()
				movement_input = Vector2.ZERO
			else:
				player.dash_trail.clear()
				movement_input = Vector2.from_angle(cards.rush.angle)
				cards.advance(self, dt)
		elif player.counter_state != COUNTER_NONE:
			# 蓄力/判定体/突进/收招硬直期间站定：位移只由反击突进本身驱动
			player.dash_trail.clear()
			movement_input = Vector2.ZERO
		elif player.dash_time > 0.0:
			player.pos = _move_player(player.dash_dir * DASH_SPEED * dt)
			player.dash_trail.append(player.pos)
			if player.dash_trail.size() > 8:
				player.dash_trail.pop_front()
		elif swing.active or player.charging or player.smoke_time >= 0.0 or (attack and player.cooldown <= 0.0):
			# 按下攻击出招后、这一击打完之前 / 按住蓄力期间 不接受移动键：
			# 站着出招、站着蓄力，不会被移动键拖着走或滑步（出招期间的位移只由招式自身驱动，比如突刺；冷却里没出招时还能正常走位）
			player.dash_trail.clear()
			movement_input = Vector2.ZERO
		else:
			player.dash_trail.clear()
			movement_input = movement
			if movement.length() > 0.2:
				player.move_dir = movement.normalized()
			var stride := SPRINT_MULTIPLIER if player.sprinting else 1.0
			player.pos = _move_player(movement.normalized() * 148.0 * player.speed * stride * _web_drag() * _ailment_drag() * dt)
		if player.knock.length_squared() > 1.0 and not player.held:
			player.pos = _move_player(player.knock * dt)
			player.knock = player.knock.lerp(Vector2.ZERO, 1.0 - exp(-player.knock_drag * dt))
		else:
			player.knock = Vector2.ZERO
		movement_delta = player.pos - before_movement
		# 蓄力时锁定方向：起手按住蓄力键那一刻的朝向就是这一刀的方向，蓄力期间转鼠标/划屏都不再改朝向
		# 反击同理：按下反击键那一刻的 8 向朝向锁死，蓄力/判定体/突进都沿这个方向
		if player.counter_state != COUNTER_NONE:
			player.aim = player.counter_angle
		elif not player.charging:
			player.aim = (aim_point - player.pos).angle()
		_update_charge_lunge()
		if attack and not swing.active and player.cooldown <= 0.0 and player.dash_time <= 0.0 and player.smoke_time < 0.0 and player.counter_state == COUNTER_NONE:
			if time - player.last_attack > 1.15 or move_data(player.next_move).level > player.level:
				player.next_move = 0
			start_swing(player.next_move)
	_update_ailments(dt)
	update_swing(dt)
	_update_phantom(dt)
	update_enemies(dt)
	_update_bullets(dt)
	_update_hazards(dt)
	_update_rocks(dt)
	update_waves(dt)
	if player.hp <= 0.0:
		return
	var revision := room_revision
	_update_pickups(buy)
	if mode != Mode.PLAY or revision != room_revision:
		return
	var dest := dungeon.door_destination(player.pos)
	if dest >= 0:
		var entry_side := dungeon.rooms[dungeon.index].cell - dungeon.rooms[dest].cell
		_enter_room(dest, dungeon.arrival_position(entry_side, player.pos, PLAYER_RADIUS))
		save_crash_snapshot()
		return
	var room = dungeon.rooms[dungeon.index]
	if not room.cleared and not enemies.any(func(enemy: Enemy) -> bool: return enemy.hp > 0.0):
		room.cleared = true
		dungeon.door_open = true
		if dungeon.gate >= 0:                    # 门固定在最远的房间，清完那间就开，岔路打不打随玩家
			if dungeon.index == dungeon.gate and not _floor_has_gate():
				_add_pickup(Pickup.GATE, _gate_position())
				_set_banner("下层之门已开启", 2.0)
			else:
				_set_banner("门已开启", 1.3)
		elif not dungeon.has_boss() and room.kind in [Dungeon.Kind.START, Dungeon.Kind.FIGHT]:
			var remaining := _remaining_combat_rooms()
			if remaining == 0 and not _floor_has_gate():
				_add_pickup(Pickup.GATE, _gate_position())
				_set_banner("全层肃清 · 下一层已开启", 2.0)
			elif remaining > 0:
				_set_banner("门已开启 · 剩余 %d 间战斗房" % remaining, 1.6)
			else:
				_set_banner("门已开启", 1.3)
		else:
			_set_banner("门已开启", 1.3)
		if room.kind in [Dungeon.Kind.START, Dungeon.Kind.FIGHT]:
			_drop_room_card(room)
		save_crash_snapshot()
	else:
		_crash_save_timer += dt
		if _crash_save_timer >= CRASH_AUTOSAVE_INTERVAL:
			save_crash_snapshot()

func charge_lunge_offset() -> Vector2:
	# 蓄力前踏到此刻，判定圆心相对原格位推出去的距离（世界像素）；没在蓄力就是零
	if not player.charging:
		return Vector2.ZERO
	var x := clampf((player.charge_time - CHARGE_LUNGE_START) / CHARGE_LUNGE_DURATION, 0.0, 1.0)
	if x <= 0.0:
		return Vector2.ZERO
	var progress := x * x * x * (x * (x * 6.0 - 15.0) + 10.0)
	var octant := posmod(roundi(player.aim / (TAU / 8.0)), 8)
	var offset: Vector2 = CHARGE_LUNGE_OFFSETS[octant]
	return offset * progress

func _update_charge_lunge() -> void:
	# 蓄力时站定（画面播拔刀像素动画）时，判定圆心跟着动画里身子的前踏一起走，撞墙/撞物就被挡住；
	# 受击（蓄力中不再切受击姿态，这里兜底）/ 闪避时画面换成别的姿态，判定原地不动；蓄力一结束清零，人留在已经踏出去的位置。
	if not player.charging:
		player.charge_lunge = Vector2.ZERO
		return
	if player.hurt > 0.0 or player.blink > 0.0 or player.dash_time > 0.0 or movement_delta.length() > 0.01:
		return
	var delta := charge_lunge_offset() - player.charge_lunge
	if delta.length_squared() < 0.000001:
		return
	var before := player.pos
	player.pos = _move_player(delta)
	player.charge_lunge += player.pos - before

func _enter_room(index: int, spawn: Vector2) -> void:
	var first_visit := not dungeon.rooms[index].visited
	dungeon.enter(index)
	if first_visit:
		_count_passed_room()
	enemies.clear()
	bullets.clear()
	hazards.clear()
	rocks.clear()
	waves.clear()
	swing.active = false
	swing.hits.clear()
	hurt_slowdown = 0.0
	player.pos = spawn
	cards.clear_field()
	_reset_phantom_state()
	pursuit_target = null
	# 换房间把蓄力与前踏位移一起清掉，别把上个房间踏出去的距离带进新房间
	player.charging = false
	player.charge_time = 0.0
	player.charge_lunge = Vector2.ZERO
	player.hit_flash = 0.0
	player.smoke_time = -1.0
	smoke_fx_time = -1.0
	room_revision += 1
	var room = dungeon.rooms[index]
	if room.cleared or room.spawned:
		return
	room.spawned = true
	match room.kind:
		Dungeon.Kind.FIGHT when not room.guard.is_empty():
			# 走得慢的守在正中，进门就够得着；其余站到离门最远处（主角已经在正中时也是）
			var post := dungeon.center()
			if not Data.theme_floor_rule(dungeon.theme, dungeon.depth).guard_center or post.distance_to(player.pos) < 300.0:
				post = _boss_position(player.pos)
			var guard := spawn_enemy(Data.enemy_index(room.guard) as EnemyType, post)
			guard.display_name = Data.enemy(guard.type).name
			_set_banner(guard.display_name, 2.2)
		Dungeon.Kind.START, Dungeon.Kind.FIGHT:
			var cavern := _cavern()
			for type in _pick_spawns(_spawn_budget(index)):
				var spawned := spawn_enemy(type, _spawn_position(player.pos, SPAWN_SAFE_DISTANCE, true))
				spawned.asleep = not cavern.is_empty()
		Dungeon.Kind.BOSS when room.lair:
			# 母后只有占位，还没有战斗：进房就算清完，出口开着
			room.cleared = true
			dungeon.door_open = true
			_add_pickup(Pickup.GATE, dungeon.lair_point("exit"))
		Dungeon.Kind.BOSS:
			var position := _boss_position(player.pos)
			var boss := spawn_enemy(EnemyType.BOSS, position)
			boss.display_name = Data.theme_boss_name(dungeon.theme)
			var variants := Data.boss_variants()
			var variant := _boss_variant()
			var bvar: Dictionary = variants[variant]
			boss.max_hp = float(bvar.hp_base) + float(bvar.hp_per_depth) * dungeon.depth
			boss.hp = boss.max_hp
			boss.speed = float(bvar.speed)
			boss.damage = float(Data.enemy(EnemyType.BOSS).damage)   # 通用 BOSS 近战按数据表基准（当前 17 点），不吃层数成长
			boss.contact = 0.0
			boss.phase_time = 1.8
			_set_banner(boss.display_name if not boss.display_name.is_empty() else "守卫房间", 2.2)
		Dungeon.Kind.TREASURE:
			_add_pickup(Pickup.CHEST, dungeon.center())
			_set_banner("宝箱", 1.6)
		Dungeon.Kind.SHOP:
			# 商店刷新池：普通道具 + 血瓶（血瓶可同时刷出多瓶，买下即回血，不进宝箱二选一 / 奇遇奖励池）
			var pool := _item_pool()
			pool.append(Data.item_index(BLOOD_VIAL))
			for i in 3:
				var item: int = pool[rng.randi_range(0, pool.size() - 1)]
				_add_pickup(item, dungeon.center() + Vector2((i - 1) * 90, -20), Data.item(item).price)
			# 每间商店必定额外刷新宝物，且从本期起额外生成一件：宝物池 2 件时 并列 + 隐身烟雾各一件
			var treasures := Data.treasures()
			if not treasures.is_empty():
				var avail: Array[int] = []
				for ti in treasures.size():
					avail.append(ti)
				var spots := [Vector2(-58, 56), Vector2(58, 72)]
				var slots := mini(2, avail.size())
				for si in slots:
					var pick := rng.randi_range(0, avail.size() - 1)
					var treasure_idx: int = avail[pick]
					avail.remove_at(pick)
					_add_treasure_pickup(treasure_idx, dungeon.center() + spots[si], int(treasures[treasure_idx].price))
			if not cards.deck.is_empty():             # 没有大卡时小卡无处可插，不上架
				for i in Data.card_rules().shop_small:
					var small := cards.roll_small()
					_add_card_pickup({"item": Pickup.SMALL_CARD, "small": small, "price": Data.small_card(small).price}, dungeon.center() + Vector2(0, 118))
			_set_banner("行商", 1.6)
		Dungeon.Kind.REST:
			_add_pickup(Pickup.REST, dungeon.center())
			_set_banner("刀冢 · 休整", 1.6)
		Dungeon.Kind.EVENT:
			_start_event()
	# 进门就给一小段无敌，避免刚落地就被贴脸
	player.invulnerable = maxf(player.invulnerable, 0.85)

## 这间房有几个刷怪名额：主题写了 spawn_budget [最少, 最多] 就越靠近 Boss 房（没有 Boss 的层是离起点越远）越多，再上下浮动一点；没写的按层数
func _spawn_budget(index: int) -> float:
	var span := Data.theme_spawn_budget(dungeon.theme, dungeon.depth)
	if span == Vector2.ZERO:
		return 3 + dungeon.depth + rng.randi_range(0, 1)
	var sway := rng.randf_range(-1.0, 1.0)
	return clampf(roundf(lerpf(span.x, span.y, dungeon.boss_nearness(index)) + sway), span.x, span.y)

## 按名额抽这间房的怪：主题有自己的刷怪表就按权重抽，抽到的扣掉它占的名额（spawn_cost），直到剩下的谁也放不进；
## 没有刷怪表的从公共怪物池抽，一只占一个名额
func _pick_spawns(budget: float) -> Array[EnemyType]:
	var out: Array[EnemyType] = []
	var table := Data.theme_spawns(dungeon.theme, dungeon.depth)
	if table.is_empty():
		var pool := Data.spawn_pool()
		var size: int = mini(pool.size(), [4, 5, 8, 9, 11][mini(dungeon.rank(), 4)])
		for i in int(budget):
			out.append(pool[rng.randi_range(0, size - 1)] as EnemyType)
		return out
	var room_for := maxf(1.0, budget / maxf(Data.theme_spawn_budget(dungeon.theme, dungeon.depth).x, 1.0))   # max 是名额最少时的上限，名额多了按比例放宽
	while true:
		var open := table.filter(func(row: Dictionary) -> bool: return row.cost <= budget + 0.001 and out.count(row.enemy) < roundi(row.max * room_for))
		if open.is_empty():
			return out
		var roll: float = rng.randf() * open.reduce(func(sum: float, row: Dictionary) -> float: return sum + row.weight, 0.0)
		var pick: Dictionary = open[-1]
		for row: Dictionary in open:
			roll -= row.weight
			if roll < 0.0:
				pick = row
				break
		out.append(pick.enemy as EnemyType)
		budget -= pick.cost
	return out

func _item_pool() -> Array[int]:
	var pool: Array[int] = []
	var items := Data.items()
	for i in items.size():
		var id: String = items[i].id
		# 剑气强化道具（霜纹符）只在觉醒龙族后出现；血怒符只在觉醒魔族后出现
		if id == "frost_talisman":
			continue
		if id == "blood_rage_charm" and player.branch != BRANCH_DEMON:
			continue
		if bool(items[i].get("consumable", false)):      # 消耗品（血瓶）只进商店刷新池，不进宝箱/奇遇等奖励池
			continue
		var req_move: int = items[i].requires_move_index
		if req_move >= 0 and player.level < Data.move(req_move).level:
			continue
		pool.append(i)
	return pool


func _remaining_combat_rooms() -> int:
	var remaining := 0
	for room: Dungeon.Room in dungeon.rooms:
		if room.kind in [Dungeon.Kind.START, Dungeon.Kind.FIGHT] and not room.cleared:
			remaining += 1
	return remaining

func _floor_has_gate() -> bool:
	for room: Dungeon.Room in dungeon.rooms:
		for pickup: Dictionary in room.pickups:
			if int(pickup.item) == Pickup.GATE:
				return true
	return false

func _gate_position() -> Vector2:
	var middle := dungeon.center()
	if player.pos.distance_to(middle) >= 56.0 \
			and not dungeon.blocks_circle(middle, 24.0) \
			and not _egg_blocks(middle, 24.0):
		return middle
	var best := Vector2.ZERO
	var best_distance := -1.0
	for candidate in _open_spots():
		if dungeon.blocks_circle(candidate, 24.0) or _egg_blocks(candidate, 24.0):
			continue
		var distance := candidate.distance_to(player.pos)
		if distance > best_distance:
			best_distance = distance
			best = candidate
	return best if best_distance >= 0.0 else _boss_position(player.pos)

## 当前房间的 HD-2D 大房间参数；单屏房间为空
func _cavern() -> Dictionary:
	return Data.theme_cavern(dungeon.theme) if dungeon.layout != null else {}

## 放门和 BOSS 的候选点：中线上三个、四角四个，随房间大小伸缩
func _open_spots() -> Array[Vector2]:
	var spots: Array[Vector2] = []
	if dungeon.layout != null:                      # 大房间外形不一：每隔几格挑一处四周开阔的地方
		for y in range(3, dungeon.size.y - 3, 3):
			for x in range(3, dungeon.size.x - 3, 3):
				if dungeon.layout.open_rect(Rect2i(x - 2, y - 2, 5, 5)):
					spots.append(Dungeon.ORIGIN + Vector2(x + 0.5, y + 0.5) * Dungeon.TILE_SIZE)
		return spots
	var stretch := Vector2(dungeon.size) / Vector2(Dungeon.SIZE)
	for offset: Vector2 in [Vector2(0, -150), Vector2(0, 0), Vector2(0, 100),
			Vector2(-270, -130), Vector2(270, -130), Vector2(-270, 100), Vector2(270, 100)]:
		spots.append(dungeon.center() + offset * stretch)
	return spots

func _random_spot() -> Vector2:
	if dungeon.layout != null:
		var area := dungeon.bounds()
		return area.position + Vector2(rng.randf(), rng.randf()) * area.size
	var stretch := Vector2(dungeon.size) / Vector2(Dungeon.SIZE)
	return dungeon.center() + Vector2(rng.randf_range(-300, 300), rng.randf_range(-130, 130)) * stretch

func _boss_variant() -> int:
	var variants := Data.boss_variants()
	if dungeon.theme == 0:
		return 0
	if dungeon.theme == 1 and variants.size() > 1:
		return 1
	return dungeon.rank() % variants.size()

func _boss_position(from: Vector2) -> Vector2:
	# 永远挑离玩家入口最远的空地，别让 BOSS 蹲在门口
	var best := dungeon.center() + Vector2(0, -130)
	var best_distance := -1.0
	for candidate in _open_spots():
		if dungeon.blocks_circle(candidate, 34.0):
			continue
		var distance := candidate.distance_to(from)
		if distance > best_distance:
			best_distance = distance
			best = candidate
	return best

## 进房第一波的刷怪安全距离与扇区分散：每个方向先最多 1 只，再放宽到 2 只
const SPAWN_SAFE_DISTANCE := 230.0
const SPAWN_SECTORS := 8
const SPAWN_SECTOR_CAPS: Array[int] = [1, 2, 99]

## 刷怪落点：spread 为真时按玩家周围 8 个扇区轮流放，避免同一个方向一次挤一堆把玩家围住；
## 距离不够就逐级放宽扇区限制，仍找不到空位才退回逐格扫描与房间中心。
func _spawn_position(avoid: Vector2, distance: float, spread := false) -> Vector2:
	var caps: Array[int] = SPAWN_SECTOR_CAPS if spread else [99]
	for cap: int in caps:
		for i in 120:
			var candidate := _random_spot()
			if _clear_spawn(candidate, avoid, distance) and _spawn_sector_open(candidate, avoid, cap):
				return candidate
	for relax in 2:
		var need := distance if relax == 0 else minf(distance, 170.0)
		for y in range(2, dungeon.size.y - 2):
			for x in range(2, dungeon.size.x - 2):
				var candidate := Dungeon.ORIGIN + Vector2(x + 0.5, y + 0.5) * Dungeon.TILE_SIZE
				if _clear_spawn(candidate, avoid, need):
					return candidate
	return dungeon.center()

func _spawn_sector_open(candidate: Vector2, avoid: Vector2, cap: int) -> bool:
	if cap >= 99:
		return true
	var sector := _spawn_sector_of(candidate - avoid)
	var used := 0
	for enemy in enemies:
		if enemy.hp > 0.0 and _spawn_sector_of(enemy.pos - avoid) == sector:
			used += 1
			if used >= cap:
				return false
	return true

## 把玩家周围 360° 均分成 8 个扇区（0 指向屏幕右方，逆时针或顺时针按角度排）
func _spawn_sector_of(offset: Vector2) -> int:
	return posmod(int(floor((offset.angle() + PI) / TAU * float(SPAWN_SECTORS))), SPAWN_SECTORS)

func _clear_spawn(candidate: Vector2, avoid: Vector2, distance: float) -> bool:
	if candidate.distance_to(avoid) < distance or dungeon.blocks_circle(candidate, 21.0):
		return false
	return not enemies.any(func(enemy: Enemy) -> bool:
		return enemy.hp > 0.0 and enemy.pos.distance_to(candidate) < enemy.radius + 21.0)

func _add_pickup(item: int, position: Vector2, price := 0) -> void:
	dungeon.rooms[dungeon.index].pickups.append({"item": item, "pos": position, "price": price})

func _add_treasure_pickup(treasure_idx: int, position: Vector2, price := 0) -> void:
	dungeon.rooms[dungeon.index].pickups.append({
		"item": Pickup.TREASURE, "treasure": treasure_idx, "pos": position, "price": price,
	})

## 卡牌放在 near 附近的空地上，和门、别的东西隔开，免得捡卡时踩进门里
func _add_card_pickup(pickup: Dictionary, near: Vector2) -> void:
	var pickups := dungeon.rooms[dungeon.index].pickups
	pickup.pos = near
	for step in 60:
		var spot := near + Vector2.from_angle(TAU * step / 12.0) * (floorf(step / 12.0) * 34.0)
		if not dungeon.blocks_circle(spot, 18.0) and not _egg_blocks(spot, 18.0) and dungeon.sight(near, spot, 4.0) \
				and not pickups.any(func(other: Dictionary) -> bool: return spot.distance_to(other.pos) < 84.0):
			pickup.pos = spot
			break
	pickups.append(pickup)

## 房间结算：守关的 Boss 有大卡就掉一张，普通战斗房按概率掉小卡
func _drop_room_card(room: Dungeon.Room) -> void:
	var big := Data.big_card_of(room.guard)
	if not big.is_empty():
		var body := player.pos
		for enemy in enemies:
			if enemy.id == room.guard:
				body = enemy.pos
		_add_card_pickup({"item": Pickup.BIG_CARD, "big": cards.roll_big(big.id), "price": 0}, body)
	elif not cards.deck.is_empty() and cards.rng.randf() < Data.card_rules().room_small_chance:
		_add_card_pickup({"item": Pickup.SMALL_CARD, "small": cards.roll_small(), "price": 0}, player.pos + Vector2(0, -60))

func _take_big_card(big: Dictionary) -> void:
	var worn := cards.take_big(self, big)
	save_crash_snapshot(Mode.PLAY)                # 快照里已经收下了，重开不会再弹一次
	card_view = {"big": cards.gained[-1], "worn": worn}
	mode = Mode.CARD

## 看大卡：确认或返回都是收下；插小卡：左右选插槽，确认插入，返回就留在原地
func _tick_card_view(choice: int, confirm: bool, pause: bool) -> void:
	if card_view.has("small"):
		card_pick = posmod(card_pick + choice, cards.socket_count())
		if confirm:
			var pickup: Dictionary = card_view.pickup
			var pickups := dungeon.rooms[dungeon.index].pickups
			player.coins -= int(pickup.price)
			pickups.erase(pickup)
			var old := cards.insert(card_pick, card_view.small)
			if old != "":                         # 换下来的留在地上，还能插到别的大卡上
				pickups.append({"item": Pickup.SMALL_CARD, "small": old, "price": 0, "pos": pickup.pos})
	if confirm or pause:
		card_view = {}
		mode = Mode.PLAY
		ui_confirm_latch = true
		save_crash_snapshot()

func _update_pickups(buy: bool) -> void:
	var pickups = dungeon.rooms[dungeon.index].pickups
	var tap := buy_target
	buy_target = Vector2(-1.0, -1.0)
	for i in range(pickups.size() - 1, -1, -1):
		var pickup: Dictionary = pickups[i]
		var item: int = pickup.item
		var distance := player.pos.distance_to(pickup.pos)
		var near := distance < 34.0
		# 触屏：点中门/宝箱/休整点仍可交互（放宽到 175px）；商品不再轻触购买
		var tapped := tap.x >= 0.0 and tap.distance_to(pickup.pos) < 52.0 and distance < 175.0
		if not near and not tapped:
			continue
		match item:
			Pickup.GATE:
				next_floor()
				return
			Pickup.CHEST:
				var pool := _item_pool()
				var first: int = pool[rng.randi_range(0, pool.size() - 1)]
				var second: int = pool[rng.randi_range(0, pool.size() - 1)]
				if first == second and pool.size() > 1:
					second = pool[(pool.find(first) + 1) % pool.size()]
				offers.assign([first, second])
				selected = 0
				pickups.remove_at(i)
				mode = Mode.REWARD
				save_crash_snapshot()
				return
			Pickup.REST:
				player.hp = minf(player.max_hp, player.hp + HEART_POINTS)
				notice.emit(player.pos, "回复 %d 点生命" % int(HEART_POINTS), Color.PALE_GREEN)
				pickups.remove_at(i)
				save_crash_snapshot()
			Pickup.BIG_CARD:
				if buy and distance < SHOP_BUY_RADIUS:
					pickups.remove_at(i)
					_take_big_card(pickup.big)
					return
			Pickup.SMALL_CARD:
				if buy and distance < SHOP_BUY_RADIUS:
					if cards.deck.is_empty():
						notice.emit(pickup.pos, "没有大卡牌可插", Color("#b4a9c1"))
					elif player.coins < int(pickup.price):
						notice.emit(pickup.pos, "金币不足", Color("#d97683"))
					else:
						card_view = {"small": pickup.small, "pickup": pickup}
						card_pick = cards.free_socket()
						mode = Mode.CARD
					return
			Pickup.TREASURE:
				if buy and distance < SHOP_BUY_RADIUS:
					var treasure_idx := int(pickup.get("treasure", 0))
					var treasure_data := Data.treasure(treasure_idx)
					if has_treasure(str(treasure_data.id)):
						notice.emit(pickup.pos, "已拥有该宝物", Color("#b4a9c1"))
						return
					if player.coins >= int(pickup.price):
						player.coins -= int(pickup.price)
						apply_treasure(treasure_idx)
						pickups.remove_at(i)
						save_crash_snapshot()
						notice.emit(pickup.pos, "%s 已收入宝物栏" % treasure_data.name, Color("#b7efe4"))
					else:
						notice.emit(pickup.pos, "金币不足", Color("#d97683"))
					return
			_:
				# 商品必须靠近（SHOP_BUY_RADIUS）后按确认/购买键；轻触商品不再触发购买
				if buy and distance < SHOP_BUY_RADIUS:
					if _is_blood_vial(item) and player.hp >= player.max_hp:
						notice.emit(pickup.pos, "生命已满", Color("#b4a9c1"))
						return
					if player.coins >= pickup.price:
						player.coins -= pickup.price
						if _is_blood_vial(item):
							player.hp = minf(player.max_hp, player.hp + BLOOD_VIAL_HEAL)
							pickups.remove_at(i)
							save_crash_snapshot()
							notice.emit(pickup.pos, "回复 %d 点生命" % int(HEART_POINTS), Color.PALE_GREEN)
							return
						apply_item(item)
						pickups.remove_at(i)
						save_crash_snapshot()
						notice.emit(pickup.pos, "%s 已装备" % Data.item(item).name, Color.PALE_GREEN)
					else:
						notice.emit(pickup.pos, "金币不足", Color("#d97683"))
					return

func _is_blood_vial(item: int) -> bool:
	return item >= 0 and item < Data.items().size() and str(Data.item(item).id) == BLOOD_VIAL


func apply_item(item: int) -> void:
	player.inventory.append(item)
	var data := Data.item(item)
	for mod: Dictionary in data.modifiers:
		_apply_modifier(mod)
	save_crash_snapshot()
	notice.emit(player.pos, "获得 " + data.name, Color.PALE_GREEN)

func apply_treasure(treasure_idx: int) -> void:
	# 宝物为永久拥有（同一宝物只入库一次），使用后不再消耗，只走冷却；宝物栏只能同时拥有一件，新宝物会顶掉旧宝物
	var data := Data.treasure(treasure_idx)
	var id: String = data.id
	if has_treasure(id):
		return
	var replaced_name := ""
	if not player.treasures.is_empty():
		for old_id in player.treasures.keys():
			var old_idx := Data.treasure_index(str(old_id))
			if old_idx >= 0:
				replaced_name = str(Data.treasure(old_idx).name)
		_clear_treasure_effects()
	player.treasures.clear()
	player.treasures[id] = true
	save_crash_snapshot()
	if replaced_name != "":
		notice.emit(player.pos, "获得宝物 %s · 顶掉 %s" % [data.name, replaced_name], Color("#b7efe4"))
	else:
		notice.emit(player.pos, "获得宝物 " + data.name, Color("#b7efe4"))


func _clear_treasure_effects() -> void:
	# 顶掉旧宝物时清空它的冷却与正在生效的效果（隐身/烟雾动作/幻影）
	player.treasure_cds.clear()
	player.smoke_time = -1.0
	player.stealth_time = 0.0
	smoke_fx_time = -1.0
	player.jux_time = 0.0
	phantom_hidden = false
	phantom_slash_time = 0.0
	_reset_phantom_state()

func has_treasure(id: String) -> bool:
	return bool(player.treasures.get(id, false))

func treasure_cooldown(id: String) -> float:
	return maxf(0.0, float(player.treasure_cds.get(id, 0.0)))

## 主动技能冷却倍率：冷却缩减只作用于闪避 / 宝物等主动技能，化魔 SP 时长不受影响
func cooldown_multiplier() -> float:
	return clampf(1.0 - player.cooldown_reduction, 1.0 - MAX_COOLDOWN_REDUCTION, 1.0)

func dash_cooldown_total() -> float:
	return DASH_COOLDOWN * cooldown_multiplier()

func treasure_cooldown_total(id: String) -> float:
	return float(Data.treasure_by_id(id).cooldown) * cooldown_multiplier()

func smoke_duration() -> float:
	return float(Data.treasure_by_id(TREASURE_SMOKE).duration)

func smoke_impact_time() -> float:
	return float(Data.treasure_by_id(TREASURE_SMOKE).impact_time)

func smoke_release_frame() -> int:
	return int(Data.treasure_by_id(TREASURE_SMOKE).release_frame)

func smoke_opacity() -> float:
	return float(Data.treasure_by_id(TREASURE_SMOKE).opacity)

func stealth_duration() -> float:
	return float(Data.treasure_by_id(TREASURE_SMOKE).stealth_duration)

func smoke_fx_life() -> float:
	# 地上的烟雾动画只持续 1 秒（隐身/无敌仍为 5 秒，不受影响）
	return 1.0

## 按下宝物按钮（PC 的 N / 手机「宝」键）：对已拥有且就绪的主动宝物逐一激活（永久拥有，不扣次数，各自进入冷却）。
## 「并列」激活后 10 秒内生成幻影；「隐身烟雾」起手 Smoke_Slam，只播到下砸瞬间（f13=0.4333 秒），之后无收招硬直。
func _try_use_treasure(aim_point: Vector2) -> bool:
	if player.hp <= 0.0:
		return false
	var owns_smoke := has_treasure(TREASURE_SMOKE)
	var owns_jux := has_treasure(TREASURE_JUXTAPOSITION)
	if not owns_smoke and not owns_jux:
		notice.emit(player.pos, "尚未拥有宝物", Color("#d97683"))
		return false
	var used := false
	if owns_jux:
		used = _try_use_juxtaposition() or used
	if owns_smoke:
		used = _try_use_smoke(aim_point) or used
	if not used:
		var cd_left := 0.0
		if owns_jux and player.jux_time <= 0.0:
			cd_left = maxf(cd_left, treasure_cooldown(TREASURE_JUXTAPOSITION))
		if owns_smoke and player.smoke_time < 0.0:
			cd_left = maxf(cd_left, treasure_cooldown(TREASURE_SMOKE))
		if cd_left > 0.0:
			notice.emit(player.pos, "宝物冷却中 %.1f 秒" % cd_left, Color("#d9a6f0"))
	return used


func _try_use_juxtaposition() -> bool:
	if not has_treasure(TREASURE_JUXTAPOSITION):
		return false
	if player.jux_time > 0.0:
		return false
	if treasure_cooldown(TREASURE_JUXTAPOSITION) > 0.0:
		return false
	# 冷却从激活开始计时（10 秒）；持续 10 秒，到时自动消散，可再次按 N 激活
	player.treasure_cds[TREASURE_JUXTAPOSITION] = treasure_cooldown_total(TREASURE_JUXTAPOSITION)
	player.jux_time = juxtaposition_duration()
	_reset_phantom_state()
	hero_action.emit("jux_start", false)
	notice.emit(player.pos + Vector2(0, -18), "并列 · %.0f 秒" % player.jux_time, Color("#8fd7ff"))
	return true


func _try_use_smoke(aim_point: Vector2) -> bool:
	if player.smoke_time >= 0.0:
		return false
	if not has_treasure(TREASURE_SMOKE):
		return false
	var cd := treasure_cooldown(TREASURE_SMOKE)
	if cd > 0.0:
		return false
	var angle := player.aim
	if aim_point.distance_squared_to(player.pos) > 0.01:
		angle = (aim_point - player.pos).angle()
	# 冷却从按下使用开始计时（10 秒）；持有永久保留，不扣次数
	player.treasure_cds[TREASURE_SMOKE] = treasure_cooldown_total(TREASURE_SMOKE)
	# 动作会顶掉当前出招 / 蓄力 / 疾跑；只有起手到 f13 下砸这 0.4333 秒站定（可被受击但动作不中断）
	swing.active = false
	swing.hits.clear()
	swing.egg_hits.clear()
	swing.fixture_hits.clear()
	pursuit_target = null
	player.charging = false
	player.charge_time = 0.0
	player.charge_lunge = Vector2.ZERO
	player.dash_time = 0.0
	player.blink = 0.0
	player.hurt = 0.0
	player.hit_flash = 0.0
	player.input_lock = 0.0
	player.smoke_time = 0.0
	player.smoke_angle = angle
	player.move_dir = Vector2.from_angle(angle)
	return true


## f13 下砸瞬间：主角立刻变为 20% 透明度并无敌 5 秒；动作到此结束，无收招硬直。
func _trigger_smoke_impact() -> void:
	player.stealth_time = stealth_duration()
	var fwd := Vector2.from_angle(_fan_angle(player.pos, player.smoke_angle))
	smoke_fx_time = 0.0
	smoke_fx_pos = player.pos + fwd * 27.0 + Vector2(fwd.y, -fwd.x) * 6.0
	smoke_fx_dir = fwd
	hero_action.emit("smoke_cast", false)
	notice.emit(player.pos + Vector2(0, -18), "隐身 · 无敌 %.0f 秒" % stealth_duration(), Color("#b7efe4"))

func _apply_modifier(mod: Dictionary) -> void:
	var stat: String = mod.stat
	var op: String = mod.op
	var value: float = mod.value
	if op == "add_cap_heal" and stat == "max_hp":
		var cap: float = float(mod.get("cap", 0.0))
		if cap <= 0.0:                                 # 数据表没写 cap 时回退到 100 血制的硬上限 334
			cap = PLAYER_HP_HARD_CAP
		player.max_hp = minf(cap, player.max_hp + value)
		player.hp = player.max_hp
		return
	match stat:
		"lifesteal": player.lifesteal += value
		"reach": player.reach += value
		"damage": player.damage += value
		"crit": player.crit += value
		"crit_damage": player.crit_damage += value
		"cooldown_reduction": player.cooldown_reduction = clampf(player.cooldown_reduction + value, 0.0, MAX_COOLDOWN_REDUCTION)
		"attack_speed": player.attack_speed += value
		"speed": player.speed += value
		"wave_width": player.wave_width += value
		"rage_duration": player.rage_duration_bonus += value
		_: push_error("Unknown item modifier stat: %s" % stat)

func move_data(move: int) -> Dictionary:
	# 魔族普攻走独立的重击四连表（0..3 对应 Heavy_A/B/C/D）；其余血脉保持基础三连。
	if player.branch == BRANCH_DEMON:
		var demon_moves := Data.demon_moves()
		return demon_moves[clampi(move, 0, demon_moves.size() - 1)]
	var moves := Data.moves()
	return moves[clampi(move, 0, moves.size() - 1)]


func combo_move_count() -> int:
	return Data.demon_moves().size() if player.branch == BRANCH_DEMON else Data.moves().size()


## 手机端靠近商品时用它驱动攻击键变形；没有靠近可购买商品时返回空字典。
func nearby_shop_pickup() -> Dictionary:
	if mode != Mode.PLAY or dungeon.rooms.is_empty():
		return {}
	var best := {}
	var best_distance := SHOP_BUY_RADIUS
	for pickup: Dictionary in dungeon.rooms[dungeon.index].pickups:
		if int(pickup.item) in [Pickup.GATE, Pickup.CHEST, Pickup.REST]:
			continue
		if int(pickup.item) >= 0 and _is_blood_vial(int(pickup.item)) and player.hp >= player.max_hp:
			continue                                        # 满血时血瓶不弹购买键/提示
		if int(pickup.item) == Pickup.TREASURE \
				and has_treasure(str(Data.treasure(int(pickup.get("treasure", 0))).id)):
			# 已永久拥有的宝物不再作为可购买商品（手机端也不弹「购买」键）
			continue
		var distance: float = player.pos.distance_to(pickup.pos)
		if distance < best_distance:
			best_distance = distance
			best = pickup
	return best


func phantom_delay() -> float:
	# 幻影复读延迟：0.5 秒（30fps 下 15 帧 / 60Hz 物理下 30 tick）
	return maxf(0.05, float(Data.treasure_by_id(TREASURE_JUXTAPOSITION).get("delay", 0.5)))


func juxtaposition_duration() -> float:
	# 「并列」激活后持续时间：10 秒
	return maxf(0.1, float(Data.treasure_by_id(TREASURE_JUXTAPOSITION).get("active_duration", JUX_DEFAULT_DURATION)))


func _reset_phantom_state() -> void:
	phantom_swing.active = false
	phantom_swing.hits.clear()
	phantom_swing.egg_hits.clear()
	phantom_swing.fixture_hits.clear()
	phantom_progress = -1.0
	_phantom_swing_serial = -1
	_phantom_last_progress = -1.0
	phantom_pulse = 0.0
	_phantom_history.clear()
	phantom_start_clock = -1.0
	phantom_hidden = false
	phantom_blink_serial = -1
	phantom_slash_time = 0.0
	phantom_slash_from = Vector2.ZERO
	phantom_slash_to = Vector2.ZERO
	phantom_pos = player.pos
	var look := player.move_dir
	if look.length() < 0.01:
		look = Vector2.from_angle(player.aim)
	phantom_facing = look.normalized()
	phantom_active = false


func _in_phantom_swing(origin: Vector2, position: Vector2, radius: float, reach: float,
		half_arc: float, arc_offset := 0.0) -> bool:
	var offset := position - origin
	# phantom_swing.angle 是屏幕系罗盘角，扇弧判定在世界坐标里做，先换算成世界方向
	var center: float = _fan_angle(origin, phantom_swing.angle + deg_to_rad(arc_offset))
	return offset.length_squared() <= pow(reach + radius, 2) and \
		absf(angle_difference(center, offset.angle())) <= half_arc + 0.12


func _capture_phantom_snapshot() -> Dictionary:
	var look := player.move_dir
	if look.length() < 0.01:
		look = Vector2.from_angle(player.aim)
	look = look.normalized()
	return {
		"t": phantom_clock,
		"pos": player.pos,
		"facing": look,
		"swing_active": swing.active,
		"swing_serial": _hero_swing_serial,
		"move": swing.move,
		"angle": swing.angle,
		"direction": swing.direction,
		"progress": swing_progress() if swing.active else 0.0,
		"charged": swing.charged,
		"boost": swing.boost,
		"reach_stat": player.reach,
		"damage_mult": _damage_multiplier(),
		"crit": player.crit,
		"crit_damage": player.crit_damage,
		"branch": player.branch,
		"level": player.level,
		"wave_width": player.wave_width,
		"dragon_dual": player.branch == BRANCH_DRAGON and player.level >= 15 and meta.level_of("D4") > 0,
		"wave_color": wave_color(),
		"blink": player.blink,
		"blink_serial": _hero_blink_serial,
		"blink_trail": player.blink_trail.duplicate(),
		"dash_origin": player.dash_origin,
		"blink_attack": meta.level_of("M3") > 0,
	}


func _phantom_snapshot_at(t: float) -> Dictionary:
	if _phantom_history.is_empty():
		return {}
	for i in range(_phantom_history.size() - 1, -1, -1):
		var s: Dictionary = _phantom_history[i]
		if float(s.t) <= t + 0.0005:
			if t - float(s.t) <= 0.10:
				return s
			return {}
	return {}


## 扇形补偿（v4）：把屏幕瞄准角 aim 换算为世界发射角（交给 battlefield.fan_world_dir）；
## 没有 HD-2D 洞窟 / 未注入 battlefield 时保持原角度。速度大小、寿命、伤害、宽度、命中判定都不变。
## v2.00 约定：玩家/招式的 angle 一律是「屏幕系罗盘角」（鼠标按屏幕方向、键盘/触屏按输入方向、朝向贴图 8 向），
## 只有真正进世界几何的地方（剑气飞行、近战扇弧、追击）才经这里换算成世界方向。
func _fan_angle(origin: Vector2, aim: float) -> float:
	if battlefield != null:
		return battlefield.fan_world_dir(origin, aim).angle()
	return aim

## 世界点 target 相对 origin 在屏幕上的方向（屏幕系罗盘角），与 _fan_angle 互为逆（追击锁定时用）
func _screen_angle(origin: Vector2, target: Vector2) -> float:
	if battlefield != null:
		return battlefield.screen_angle_to(origin, target)
	var d := target - origin
	return d.angle() if d.length_squared() > 1e-8 else 0.0

## 世界位移向量 dir（如 dash_dir / blink_dir，闪避与影袭按世界坐标位移）在当前主角位置处的屏幕方位角（屏幕系罗盘角）。
## 凡是要把这个世界向量拿去当「朝向 / 瞄准角 / 镜头方位」用的地方都走这里，别直接 dir.angle()。
func _world_dir_screen_angle(dir: Vector2) -> float:
	return _screen_angle(player.pos, player.pos + dir)

## 剑气出波：贴图只有 8 个朝向，月牙必须沿贴图自身轴线飞（否则「月牙朝东、轨迹斜 20°」看起来就是偏移）。
## 先把屏幕瞄准角吸到最近的 45° 档位，再扇角补偿成世界发射方向；返回 {di, angle(屏幕), wdir(世界单位向量)}。
func _qi_launch(origin: Vector2, aim_screen: float) -> Dictionary:
	var di := qi_octant(aim_screen)
	var s := float(di) * PI * 0.25
	return {"di": di, "angle": s, "wdir": Vector2.from_angle(_fan_angle(origin, s))}

## 主角当前面朝的方向（屏幕系 8 向档位角，与画面上的朝向贴图一致）：蓄力看 aim，出招看招式朝向，
## 闪避看冲刺方向，其余看最后一次移动方向。手机端普攻/蓄力就按这个方向出招。
func facing_angle() -> float:
	if player.counter_state != COUNTER_NONE:
		return player.counter_angle
	if player.charging:
		return qi_octant_angle(player.aim)
	if swing.active:
		return qi_octant_angle(swing.angle)
	if player.dash_time > 0.0 and player.dash_dir.length() > 0.1:
		return qi_octant_angle(_world_dir_screen_angle(player.dash_dir))
	if player.move_dir.length() > 0.1:
		return qi_octant_angle(player.move_dir.angle())
	return qi_octant_angle(player.aim)


func _phantom_blink_strike(snap: Dictionary) -> void:
	# 幻影完成自己的「影袭」：沿主角影袭斩击路径结算 20% 伤害（独立触发影袭击杀）；命中才留青色斩痕
	var trail_raw = snap.get("blink_trail", [])
	if typeof(trail_raw) != TYPE_ARRAY or trail_raw.size() < 2:
		return
	var from: Vector2 = trail_raw[0]
	var to: Vector2 = trail_raw[1]
	phantom_pos = to
	if to.distance_squared_to(from) > 0.01:
		phantom_facing = (to - from).normalized()
	if not bool(snap.get("blink_attack", false)):
		return
	hero_action.emit("blink_strike", true)
	var path_from: Vector2 = from
	var raw_origin = snap.get("dash_origin", from)
	if typeof(raw_origin) == TYPE_VECTOR2 and (raw_origin as Vector2).distance_to(to) >= 4.0:
		path_from = raw_origin
	var path_dir: Vector2 = (to - path_from).normalized()
	if path_dir == Vector2.ZERO:
		path_dir = phantom_facing
	var phantom_dmg: float = 30.0 * float(snap.damage_mult) * PHANTOM_DAMAGE_SCALE
	var struck := false
	for enemy in enemies:
		if enemy.hp <= 0.0:
			continue
		var hitzone: Dictionary = {}
		var touched := false
		if ReaperAi.has_hitzones(enemy):
			hitzone = ReaperAi.hit_on_segment(enemy, path_from, to, 18.0)
			touched = not hitzone.is_empty()
		else:
			touched = _segment_distance(enemy.pos, path_from, to) <= _hurt_radius(enemy) + 18.0
		if touched:
			_phantom_dealing_damage = true
			damage_enemy(enemy, phantom_dmg, path_dir * 70.0, false, false, true, hitzone, BLINK_WEIGHT * PHANTOM_WEIGHT)
			_phantom_dealing_damage = false
			struck = true
			phantom_pulse = 1.0
	for egg: Dungeon.Egg in dungeon.rooms[dungeon.index].eggs:
		if egg.broken:
			continue
		if _segment_distance(egg.pos, path_from, to) <= egg.radius + 18.0:
			_damage_egg(egg, path_dir)
			struck = true
	_strike_fixtures(func(at: Vector2, radius: float) -> bool: return _segment_distance(at, path_from, to) <= radius + 18.0, [], path_from)
	if struck:
		phantom_slash_from = path_from
		phantom_slash_to = to
		phantom_slash_time = 0.34


func _apply_phantom_snapshot(snap: Dictionary) -> void:
	# 影袭（魔族闪避后的化影斩）：复读到主角消失阶段时幻影也离场，完成幻影自己的影袭斩击后才现身
	phantom_hidden = float(snap.get("blink", 0.0)) > 0.0
	var bserial: int = int(snap.get("blink_serial", 0))
	if bserial != phantom_blink_serial:
		phantom_blink_serial = bserial
		if not phantom_hidden:
			_phantom_blink_strike(snap)
	if phantom_hidden:
		if phantom_swing.active:
			phantom_swing.active = false
			phantom_swing.hits.clear()
			phantom_swing.egg_hits.clear()
			phantom_swing.fixture_hits.clear()
		phantom_progress = -1.0
		_phantom_last_progress = -1.0
		return
	if not bool(snap.swing_active):
		if phantom_swing.active:
			phantom_swing.active = false
			phantom_swing.hits.clear()
			phantom_swing.egg_hits.clear()
			phantom_swing.fixture_hits.clear()
		phantom_progress = -1.0
		_phantom_last_progress = -1.0
		return
	var prog: float = float(snap.progress)
	var serial: int = int(snap.swing_serial)
	if not phantom_swing.active or serial != _phantom_swing_serial or prog < _phantom_last_progress - 0.08:
		phantom_swing.active = true
		phantom_swing.move = int(snap.move)
		phantom_swing.angle = float(snap.angle)
		phantom_swing.direction = int(snap.direction)
		phantom_swing.charged = bool(snap.charged)
		phantom_swing.boost = bool(snap.boost)
		phantom_swing.hits.clear()
		phantom_swing.egg_hits.clear()
		phantom_swing.fixture_hits.clear()
		phantom_swing.fired = false
		phantom_swing.sound_played = false
		_phantom_swing_serial = serial
		_phantom_last_progress = -1.0
		phantom_attack_serial += 1
		var p_cue := Data.hero_move_cue(str(move_data(phantom_swing.move).id))
		if not str(p_cue.sound).is_empty() and float(p_cue.at) <= 0.0:
			phantom_swing.sound_played = true
			hero_action.emit(str(p_cue.sound), true)
		if phantom_debug_log:
			print("PHANTOM_SWING serial=%d move=%d t=%.3f clock=%.3f delay=%.3f" % [
				serial, phantom_swing.move, time, phantom_clock, phantom_delay()])
	phantom_swing.move = int(snap.move)
	phantom_swing.angle = float(snap.angle)
	phantom_swing.direction = int(snap.direction)
	phantom_swing.charged = bool(snap.charged)
	phantom_swing.boost = bool(snap.boost)
	var move: Dictionary = move_data(phantom_swing.move)
	var origin: Vector2 = snap.pos
	var reach: float = float(move.reach) * float(snap.reach_stat) * (1.42 if phantom_swing.boost else 1.0)
	var half_arc: float = deg_to_rad(float(move.arc)) * 0.5
	var contact_end: float = 0.9 if phantom_swing.charged else float(move.contact_end)
	var arc_offset: float = 0.0 if phantom_swing.charged else float(move.arc_offset)
	if prog >= float(move.contact_start) and prog < contact_end:
		for bullet in bullets:
			if bullet.life > 0.0 and _in_phantom_swing(origin, bullet.pos, 6.0, reach, half_arc, arc_offset):
				bullet.life = 0
		for enemy in enemies:
			if enemy.hp <= 0.0 or enemy in phantom_swing.hits:
				continue
			var hitzone: Dictionary = {}
			if ReaperAi.has_hitzones(enemy):
				hitzone = ReaperAi.hit_in_arc(enemy, origin, _fan_angle(origin, phantom_swing.angle + deg_to_rad(arc_offset)), reach, half_arc, 0.0)
				if hitzone.is_empty():
					continue
			elif not _in_phantom_swing(origin, enemy.pos, _hurt_radius(enemy), reach, half_arc, arc_offset):
				continue
			phantom_swing.hits.append(enemy)
			var crit := rng.randf() < float(snap.crit)
			var damage: float = float(move.damage) * float(snap.damage_mult) * PHANTOM_DAMAGE_SCALE * (float(snap.get("crit_damage", 2.0)) if crit else 1.0)
			_phantom_dealing_damage = true
			damage_enemy(enemy, damage, origin.direction_to(enemy.pos) * float(move.push), crit, true, true, hitzone, float(move.weight) * PHANTOM_WEIGHT)
			_phantom_dealing_damage = false
			phantom_pulse = 1.0
		for egg: Dungeon.Egg in dungeon.rooms[dungeon.index].eggs:
			if egg.broken or egg in phantom_swing.egg_hits:
				continue
			if _in_phantom_swing(origin, egg.pos, egg.radius, reach, half_arc, arc_offset):
				phantom_swing.egg_hits.append(egg)
				_damage_egg(egg, origin.direction_to(egg.pos))
		_strike_fixtures(func(at: Vector2, radius: float) -> bool: return _in_phantom_swing(origin, at, radius, reach, half_arc, arc_offset),
			phantom_swing.fixture_hits, origin)
	var p_cue := Data.hero_move_cue(str(move.id))
	if not phantom_swing.sound_played and not str(p_cue.sound).is_empty() and prog >= float(p_cue.at):
		phantom_swing.sound_played = true
		hero_action.emit(str(p_cue.sound), true)
	phantom_progress = prog
	_phantom_last_progress = prog


func _update_phantom(dt: float) -> void:
	phantom_pulse = maxf(0.0, phantom_pulse - dt)
	phantom_slash_time = maxf(0.0, phantom_slash_time - dt)
	if player.jux_time <= 0.0 or player.hp <= 0.0:
		phantom_active = false
		phantom_hidden = false
		phantom_slash_time = 0.0
		phantom_swing.active = false
		phantom_swing.hits.clear()
		phantom_swing.egg_hits.clear()
		phantom_swing.fixture_hits.clear()
		phantom_progress = -1.0
		_phantom_last_progress = -1.0
		phantom_start_clock = -1.0
		phantom_blink_serial = -1
		if not _phantom_history.is_empty():
			_phantom_history.clear()
		return
	var delay := phantom_delay()
	if not phantom_active:
		# 刚激活 / 刚换房间：在主角当前位置生成，先记录起点快照，之后按 0.5 秒前的轨迹与出招复读
		phantom_active = true
		phantom_swing.active = false
		phantom_swing.hits.clear()
		phantom_swing.egg_hits.clear()
		phantom_swing.fixture_hits.clear()
		phantom_progress = -1.0
		_phantom_last_progress = -1.0
		_phantom_history.clear()
		phantom_pos = player.pos
		var look := player.move_dir
		if look.length() < 0.01:
			look = Vector2.from_angle(player.aim)
		phantom_facing = look.normalized()
		phantom_start_clock = phantom_clock
		var start_snap := _capture_phantom_snapshot()
		phantom_blink_serial = int(start_snap.get("blink_serial", 0))
		phantom_hidden = float(start_snap.get("blink", 0.0)) > 0.0
		_phantom_history.append(start_snap)
		return
	# 幻影的移动与朝向和主角同一套逻辑，只是时间落后 0.5 秒：沿主角记录的真实移动轨迹（含奔跑/闪避/碰撞）前进
	var query_t: float = maxf(phantom_clock - delay, phantom_start_clock)
	var snap := _phantom_snapshot_at(query_t)
	if snap.is_empty():
		phantom_swing.active = false
		phantom_swing.hits.clear()
		phantom_swing.egg_hits.clear()
		phantom_swing.fixture_hits.clear()
		phantom_progress = -1.0
		_phantom_last_progress = -1.0
	else:
		phantom_pos = snap.pos
		phantom_facing = snap.facing
		_apply_phantom_snapshot(snap)
	_phantom_history.append(_capture_phantom_snapshot())
	var cutoff := phantom_clock - delay - 0.6
	while not _phantom_history.is_empty() and float((_phantom_history[0] as Dictionary).t) < cutoff:
		_phantom_history.pop_front()


func start_swing(move: int) -> void:
	pursuit_target = null
	var demon_finisher: bool = player.branch == BRANCH_DEMON \
		and move == Data.demon_move_index("demon_heavy_slam")
	swing.active = true
	# 魔族四连的第四下「坠月」是跃起下砸；范围/伤害直接配置在 demon_moves.json 中，不再叠旧版 1.42 倍大劈加成
	swing.boost = false
	swing.move = move
	swing.angle = player.aim
	# 魔族血怒期间：第四下「坠月」追击面前角度一定范围内的最近敌人（锁定转向并贴近）
	if demon_finisher and player.buff_time > 0.0:
		pursuit_target = _acquire_demon_pursuit_target()
		if pursuit_target != null:
			swing.angle = _screen_angle(player.pos, pursuit_target.pos)
			player.aim = swing.angle
	# 记录当前面向（与画面朝向一致），键盘出刀时“朝面前方向”据此判定
	player.move_dir = Vector2.from_angle(swing.angle)
	swing.elapsed = 0.0
	swing.direction *= -1
	swing.fired = false
	swing.sound_played = false
	swing.charged = false
	swing.hits.clear()
	swing.egg_hits.clear()
	swing.fixture_hits.clear()
	swing.speed = attack_speed_factor()
	player.cooldown = move_data(move).cooldown / swing.speed * (0.72 if demon_finisher else 1.0)
	player.next_move = (move + 1) % combo_move_count()
	player.last_attack = time
	_hero_swing_serial += 1
	var m_cue := Data.hero_move_cue(str(move_data(move).id))
	if not str(m_cue.sound).is_empty() and float(m_cue.at) <= 0.0:
		swing.sound_played = true
		hero_action.emit(str(m_cue.sound), false)
	if phantom_debug_log:
		print("HERO_SWING serial=%d move=%d t=%.3f clock=%.3f" % [_hero_swing_serial, move, time, phantom_clock])

func _acquire_demon_pursuit_target() -> Enemy:
	var best: Enemy = null
	var best_gap := DEMON_PURSUIT_RANGE
	var half_arc := deg_to_rad(DEMON_PURSUIT_HALF_ARC_DEG)
	for enemy in enemies:
		if enemy.hp <= 0.0:
			continue
		var offset: Vector2 = enemy.pos - player.pos
		var dist: float = offset.length()
		if dist <= 0.001 or dist > DEMON_PURSUIT_RANGE:
			continue
		if absf(angle_difference(_fan_angle(player.pos, swing.angle), offset.angle())) > half_arc:
			continue
		var gap: float = dist - _hurt_radius(enemy)
		if gap < best_gap:
			best_gap = gap
			best = enemy
	return best


func _in_swing(position: Vector2, radius: float, reach: float, half_arc: float, arc_offset := 0.0) -> bool:
	var offset := position - player.pos
	# swing.angle 是屏幕系罗盘角；近战扇弧判定在世界坐标里做，经扇角补偿换算成世界方向
	var center: float = _fan_angle(player.pos, swing.angle + deg_to_rad(arc_offset))
	return offset.length_squared() <= pow(reach + radius, 2) and \
		absf(angle_difference(center, offset.angle())) <= half_arc + 0.12

func update_swing(dt: float) -> void:
	if not swing.active:
		return
	var move: Dictionary = move_data(swing.move)
	# 攻速不只缩冷却：整段出招的时间轴（前摇/命中帧/剑气释放/后摇）按攻速倍率同步加快
	swing.elapsed += dt * swing.speed
	var progress := swing_progress()
	var reach: float = move.reach * player.reach * (1.42 if swing.boost else 1.0)
	var half_arc := deg_to_rad(move.arc) * 0.5
	# 满蓄居合斩沿用旧剑气的命中窗口；普攻按各自动画的挥砍帧区间结算
	var swing_cue := Data.hero_move_cue(str(move.id))
	if not swing.sound_played and not str(swing_cue.sound).is_empty() and progress >= float(swing_cue.at):
		swing.sound_played = true
		hero_action.emit(str(swing_cue.sound), false)
	var contact_end: float = 0.9 if swing.charged else float(move.contact_end)
	var arc_offset: float = 0.0 if swing.charged else float(move.arc_offset)
	if progress >= move.contact_start and progress < contact_end:
		for bullet in bullets:
			if bullet.life > 0.0 and _in_swing(bullet.pos, 6.0, reach, half_arc, arc_offset):
				bullet.life = 0
		for enemy in enemies:
			if enemy.hp <= 0.0 or enemy in swing.hits:
				continue
			var hitzone: Dictionary = {}
			if ReaperAi.has_hitzones(enemy):
				hitzone = ReaperAi.hit_in_arc(enemy, player.pos, _fan_angle(player.pos, swing.angle + deg_to_rad(arc_offset)), reach, half_arc, 0.0)
				if hitzone.is_empty():
					continue
			elif not _in_swing(enemy.pos, _hurt_radius(enemy), reach, half_arc, arc_offset):
				continue
			swing.hits.append(enemy)
			var crit := rng.randf() < player.crit
			var damage: float = move.damage * _damage_multiplier() * (player.crit_damage if crit else 1.0)
			damage_enemy(enemy, damage, player.pos.direction_to(enemy.pos) * move.push, crit, true, true, hitzone, move.weight)
		for egg: Dungeon.Egg in dungeon.rooms[dungeon.index].eggs:
			if egg.broken or egg in swing.egg_hits or not _in_swing(egg.pos, egg.radius, reach, half_arc, arc_offset):
				continue
			swing.egg_hits.append(egg)
			_damage_egg(egg, player.pos.direction_to(egg.pos))
		_strike_fixtures(func(at: Vector2, radius: float) -> bool: return _in_swing(at, radius, reach, half_arc, arc_offset), swing.fixture_hits, player.pos)
	if pursuit_target != null and (pursuit_target.hp <= 0.0 or not enemies.has(pursuit_target)):
		pursuit_target = null
	if pursuit_target != null:
		# 血怒「坠月」追击：命中窗之前持续朝目标转向并贴近（同一套碰撞/蛋阻挡逻辑），到目标身前停住落锤
		var to_target: Vector2 = pursuit_target.pos - player.pos
		var target_dist: float = to_target.length()
		var stop_dist: float = PLAYER_RADIUS + _hurt_radius(pursuit_target) + DEMON_PURSUIT_STOP_PAD
		if progress < float(move.contact_start) and target_dist > 0.001:
			if target_dist > stop_dist + 0.5:
				var dir: Vector2 = to_target / target_dist
				var step_p: float = minf(DEMON_PURSUIT_SPEED * dt, target_dist - stop_dist)
				player.pos = _move_player(dir * step_p)
			swing.angle = _screen_angle(player.pos, pursuit_target.pos)
			player.aim = swing.angle
			player.move_dir = Vector2.from_angle(swing.angle)
	elif progress < 0.55:
		var step: float = move.lunge * sin(PI * progress / 0.55) * dt
		player.pos = dungeon.move_circle(player.pos, PLAYER_RADIUS, Vector2.from_angle(_fan_angle(player.pos, swing.angle)) * step)
	if swing.charged:
		swing.charged = false
	if progress >= 1.0:
		swing.active = false
		pursuit_target = null

func _damage_egg(egg: Dungeon.Egg, direction := Vector2.RIGHT) -> void:
	egg.hp -= 1
	egg.flash = 0.16
	var axis := direction if not direction.is_zero_approx() else Vector2.RIGHT
	var impact_pos := egg.pos - axis * egg.radius * 0.65 + Vector2.UP * egg.radius * 0.25
	material_hit.emit(egg, impact_pos, axis, Data.theme_egg_material(dungeon.theme), false, 1.0, false, false)
	if egg.hp <= 0:
		egg.broken = true
		egg.break_time = 0.5
		if egg.area.size.x > 0:
			# 大蜘蛛卵破了要一起清掉碰撞
			dungeon.open_area(egg.area)
			player.coins += 1
		save_crash_snapshot()

## 砍到场景里的摆件：罐子、茧、晶体会碎，火盆窜火，草木被割断。done 记着这一刀已经碰过的
func _strike_fixtures(touches: Callable, done: Array, from: Vector2) -> void:
	for f: Dungeon.Fixture in dungeon.fixtures:
		if f.broken or f in done or not touches.call(f.pos, minf(f.radius, 30.0)):
			continue
		done.append(f)
		_damage_fixture(f, from.direction_to(f.pos))

func _damage_fixture(f: Dungeon.Fixture, direction: Vector2) -> void:
	if f.hp > 0:
		f.hp -= 1
		if f.hp == 0:
			f.broken = true
			var room := dungeon.rooms[dungeon.index]
			room.broken_fixtures.append(f.id)
			if f.area.size.x > 0:
				dungeon.open_area(f.area)
			# 掉不掉钱由地图种子定，不动用战斗随机数
			if posmod(hash([dungeon.map_seed, dungeon.depth, room.cell, f.id]), 100) < int(f.spec.get("coin_chance", 0)):
				player.coins += 1
	if f.spec.has("material"):                    # 草木没有材质：割断只有画面，不出声、不震屏
		material_hit.emit(f, f.pos - direction * f.radius * 0.5 + Vector2.UP * f.radius * 0.4, direction, str(f.spec.material), false, 1.0, false, false)
	fixture_hit.emit(f, direction)

## 踩在没割掉的蛛网上走得慢；冲刺不受影响
func _web_drag() -> float:
	for f: Dungeon.Fixture in dungeon.fixtures:
		if f.spec.has("slow") and not f.broken and ((player.pos - f.pos) / Vector2(f.radius, f.radius * 0.42)).length() < 1.0:
			return float(f.spec.slow)
	return 1.0

func _egg_blocks(position: Vector2, radius := PLAYER_RADIUS) -> bool:
	for egg: Dungeon.Egg in dungeon.rooms[dungeon.index].eggs:
		if egg.broken:
			continue
		if position.distance_to(egg.pos) < radius + egg.radius:
			return true
	return false

func _move_player(motion: Vector2) -> Vector2:
	var target := dungeon.move_circle(player.pos, PLAYER_RADIUS, motion)
	if not _egg_blocks(target):
		return target
	var slide := dungeon.move_circle(player.pos, PLAYER_RADIUS, Vector2(motion.x, 0.0))
	if not _egg_blocks(slide):
		return slide
	slide = dungeon.move_circle(player.pos, PLAYER_RADIUS, Vector2(0.0, motion.y))
	if not _egg_blocks(slide):
		return slide
	return player.pos

func _counter_cfg() -> Dictionary:
	if _counter_cfg_cache.is_empty():
		_counter_cfg_cache = Data.counter_config()
	return _counter_cfg_cache


func _counter_num(key: String, fallback: float) -> float:
	return float(_counter_cfg().get(key, fallback))


func _can_start_counter() -> bool:
	return player.hp > 0.0 and not player.held and player.hurt <= 0.0 and player.knockdown <= 0.0 \
		and player.input_lock <= 0.0 and player.dash_time <= 0.0 \
		and player.smoke_time < 0.0 and player.blink <= 0.0 and player.counter_state == COUNTER_NONE


## 普通攻击挥砍中按下反击：立即中断当前这一刀（未结算的命中/刀光/追击一并取消）
func _cancel_swing_for_counter() -> void:
	if not swing.active:
		return
	swing.active = false
	swing.charged = false
	swing.hits.clear()
	swing.egg_hits.clear()
	swing.fixture_hits.clear()
	pursuit_target = null


## 按下反击：锁定按下那一刻的 8 向朝向；按住蓄力最多 1 秒，期间站定
func _start_counter(aim: float) -> void:
	_cancel_swing_for_counter()
	player.counter_state = COUNTER_CHARGE
	player.counter_time = 0.0
	player.counter_angle = qi_octant_angle(aim)
	player.counter_dir = Vector2.from_angle(_fan_angle(player.pos, player.counter_angle))
	player.counter_travel = 0.0
	player.counter_trail.clear()
	player.aim = player.counter_angle
	player.move_dir = Vector2.from_angle(player.counter_angle)
	player.dodge_check = 0.0
	hero_action.emit("counter_charge", false)


func _enter_counter_guard() -> void:
	player.counter_state = COUNTER_GUARD
	player.counter_time = 0.0
	hero_action.emit("counter_guard", false)


func _enter_counter_recovery() -> void:
	player.counter_state = COUNTER_RECOVERY
	player.counter_time = 0.0
	hero_action.emit("counter_timeout", false)
	notice.emit(player.pos + Vector2(0.0, -18.0), "收招", Color("#c9cdd4"))


func _end_counter() -> void:
	player.counter_state = COUNTER_NONE
	player.counter_time = 0.0
	player.counter_travel = 0.0
	player.counter_trail.clear()


func _abort_counter() -> void:
	_end_counter()
	_counter_hits.clear()
	player.dodge_check = 0.0


## 蓄力期间挨打：按需求打断反击、播正常受击动画，并在受击动画期间锁住操作
func _break_counter_for_hurt() -> void:
	_abort_counter()
	player.input_lock = maxf(player.input_lock, COUNTER_HURT_LOCK)


func _update_counter_state(dt: float, held: bool) -> void:
	if player.counter_state == COUNTER_NONE:
		return
	player.counter_time += dt
	match player.counter_state:
		COUNTER_CHARGE:
			if not held:
				_enter_counter_guard()
			elif player.counter_time >= COUNTER_CHARGE_TIME - 0.0001:
				player.counter_time = COUNTER_CHARGE_TIME
				_enter_counter_recovery()
		COUNTER_GUARD:
			var contact := _counter_guard_contacts()
			if not contact.is_empty():
				_counter_success(contact.get("pos", player.pos + player.counter_dir * _counter_num("guard_start", 16.0)), contact.get("ref", null))
				return
			if player.counter_time >= COUNTER_GUARD_TIME - 0.0001:
				_end_counter()
		COUNTER_DASH:
			_advance_counter_dash(dt)
			player.invulnerable = maxf(player.invulnerable, 0.05)
			if player.counter_time >= COUNTER_DASH_TIME - 0.0001:
				_end_counter()
		COUNTER_RECOVERY:
			if player.counter_time >= COUNTER_RECOVERY_TIME - 0.0001:
				_end_counter()


## 突进位移：0.42 秒内按快起缓停曲线走完 150px，实际位置受墙面/虫卵碰撞约束
func _advance_counter_dash(dt: float) -> void:
	var previous := _counter_prev_pos
	var move_time := maxf(0.05, _counter_num("dash_move_time", 0.42))
	var distance := _counter_num("dash_distance", 150.0)
	var u := clampf(player.counter_time / move_time, 0.0, 1.0)
	var target := distance * (1.0 - pow(1.0 - u, 2.6))
	var step := target - player.counter_travel
	if step > 0.0001:
		player.pos = _move_player(player.counter_dir * step)
		player.counter_travel = target
		# 撞墙后不再累积位移，人物停在墙边，之后也不会二次猛冲
		if target > distance - 0.001 and player.counter_travel > target:
			player.counter_travel = target
	if player.counter_trail.is_empty() or player.counter_trail[-1].distance_squared_to(player.pos) > 9.0:
		player.counter_trail.append(player.pos)
		if player.counter_trail.size() > 10:
			player.counter_trail.pop_front()
	var hit_from := _counter_num("dash_hit_from", 0.03)
	var hit_to := _counter_num("dash_hit_to", 0.55)
	if player.counter_time >= hit_from and player.counter_time <= hit_to:
		_counter_damage_path(previous, player.pos)
	_counter_prev_pos = player.pos


## 突进路径每一段都结算一次：每个敌人只吃一下，重量/暴击/吸血/击退沿用普通伤害管线
func _counter_damage_path(from: Vector2, to: Vector2) -> void:
	var radius := _counter_num("dash_hit_radius", 30.0)
	var direction := player.counter_dir
	if to.distance_squared_to(from) > 0.01:
		direction = (to - from).normalized()
	var weight := _counter_num("weight", 2.2)
	var push := _counter_num("push", 250.0)
	var base_damage := _counter_num("damage", 40.0)
	for enemy in enemies:
		if enemy.hp <= 0.0 or _counter_hits.has(enemy):
			continue
		var hitzone: Dictionary = {}
		var touched := false
		if ReaperAi.has_hitzones(enemy):
			hitzone = ReaperAi.hit_on_segment(enemy, from, to, radius)
			touched = not hitzone.is_empty()
		else:
			touched = _segment_distance(enemy.pos, from, to) <= _hurt_radius(enemy) + radius
		if not touched:
			continue
		_counter_hits.append(enemy)
		var crit := rng.randf() < clampf(player.crit, 0.0, 1.0)
		var amount := base_damage * _damage_multiplier()
		if crit:
			amount *= player.crit_damage
		damage_enemy(enemy, amount, direction * push, crit, false, true, hitzone, weight)
		counter_dash_hits += 1


## 前方判定体当前撞到的敌方攻击判定：飞行弹体、处于出手动作的敌人、贴身就是攻击判定的接触怪
func _counter_guard_contacts() -> Dictionary:
	var start := _counter_num("guard_start", 16.0)
	var length := _counter_num("guard_length", 38.0)
	var radius := _counter_num("guard_radius", 24.0)
	var a := player.pos + player.counter_dir * start
	var b := player.pos + player.counter_dir * (start + length)
	for bullet in bullets:
		if bullet.life <= 0.0 or bullet.dissipate > 0.0:
			continue
		if _segment_distance(bullet.pos, a, b) <= radius + 7.0:
			return {"pos": bullet.pos, "ref": bullet}
	for enemy in enemies:
		if enemy.hp <= 0.0 or enemy.asleep:
			continue
		if not _counter_enemy_attack_active(enemy):
			continue
		var reach := _hurt_radius(enemy)
		var attack_pos := enemy.pos
		var toward := (player.pos + player.counter_dir * (start + length * 0.5)) - enemy.pos
		if toward.length() > 1.0:
			attack_pos = enemy.pos + toward.normalized() * minf(reach, toward.length())
		if _segment_distance(attack_pos, a, b) <= radius + reach:
			return {"pos": attack_pos, "ref": enemy}
	return {}


func _counter_enemy_attack_active(enemy: Enemy) -> bool:
	if enemy.ai == "spider":
		return _counter_spider_hit_active(enemy)
	if enemy.ai == "soldier":
		# 士兵：phase 1 前摇不算，只有 phase 2 出手挥砍且这一刀还没打出去才算攻击判定
		return enemy.phase == 2 and enemy.contact <= 0.0
	if enemy.ai == "caster":
		return false        # 术士本体不近战；它的法术弹体在上面按子弹判定
	if enemy.ai == "reaper":
		# 葬刀蛛：走位、前摇、收势都不算；只有动作表里 hit_on→hit_off 的命中窗口才算
		if enemy.phase != 1 or enemy.fired or str(enemy.act).begins_with("stun"):
			return false
		return _counter_reaper_hit_active(enemy)
	if enemy.ai == "colossus":
		# 负岳蛛：前摇/蓄力/落石/钻地过程都不算；只在冲锋途中和真正砸地/踢咬的命中帧附近算
		if enemy.phase != 1 or ColossusAi.buried(enemy):
			return false
		return _counter_colossus_hit_active(enemy)
	if enemy.ai == "boss":
		# 守卫/女皇：前摇、走位、远程弹幕施法都不算；只有扑击突进（phase 2）与落地砸击余波才算
		return enemy.phase == 2 or (enemy.phase == 3 and enemy.slam_time > 0.0)
	if enemy.ai == "charger":
		# 重甲冲锋：蓄力前摇（phase 1）不算；冲锋途中（phase 2）或平时贴身接触且未进冷却才算
		if enemy.phase == 1:
			return false
		return enemy.phase == 2 or enemy.contact <= 0.0
	# 接触伤害型（鬼火/铁卫/行尸/分裂体/幼体等）：贴身就是攻击判定；刚撞完进入接触冷却时不算
	return enemy.contact <= 0.0


## 葬刀蛛：按 spider_boss.json 的 hit_on / hit_off 事件判断命中窗口，提前量覆盖守卫先于敌人更新的那一帧
func _counter_reaper_hit_active(enemy: Enemy) -> bool:
	var move: Dictionary = ReaperAi.move_of(enemy.act, ReaperAi.spec_of(enemy))
	var events: Array = move.get("events", [])
	var on_time := -1.0
	for e: Dictionary in events:
		var ename := str(e.get("name", ""))
		var t := float(e.get("t", 0.0))
		if ename == "hit_on":
			on_time = t
		elif ename == "hit_off" and on_time >= 0.0:
			if enemy.act_age >= on_time - COUNTER_HIT_LEAD and enemy.act_age <= t + 0.02:
				return true
			on_time = -1.0
	return false


## 负岳蛛：冲锋整个冲撞段都算；其它招只在对应伤害事件（砸地/落地/咬）附近很短的一段时间算
func _counter_colossus_hit_active(enemy: Enemy) -> bool:
	var act: String = enemy.act
	if act == "charge_run":
		return true
	var ev := ""
	match act:
		"charge_slam":
			ev = "slam"
		"quake_leap", "burrow_leap":
			ev = "land"
		"burrow_bite", "burrow_bite_end":
			ev = "bite"
		_:
			return false
	var t := ReaperAi.time_of(act, ev, ReaperAi.spec_of(enemy))
	if t < 0.0:
		return false
	return enemy.act_age >= t - COUNTER_HIT_LEAD and enemy.act_age <= t + COUNTER_HIT_GRACE


## 小蜘蛛：按 enemies.json 的攻击类型限制在真正出手阶段，前摇/收势/吐丝施法都不算
func _counter_spider_hit_active(enemy: Enemy) -> bool:
	if enemy.phase != 2:
		return false
	var spec: Dictionary = Data.enemy(enemy.type).spider
	var attack_idx := int(enemy.attack)
	if attack_idx < 0 or attack_idx >= spec.attacks.size():
		return false
	var attack: Dictionary = spec.attacks[attack_idx]
	if str(attack.get("act", "")) != enemy.act:
		return false
	if not str(attack.get("shot", "")).is_empty():
		return false        # 吐丝/吐毒等远程招式：本体不近战，飞行弹体在上面按子弹判定
	if enemy.fired:
		return false
	var length := SpiderRig.seconds_of(str(spec.skin), enemy.act)
	if float(attack.get("hold", 0.0)) > 0.0:
		# 喷火：进入出手段后 0.15 秒开始持续跳伤害，整段保持可弹反
		return enemy.act_age >= 0.15 - COUNTER_HIT_LEAD
	if float(attack.get("dash", 0.0)) > 0.0:
		# 扑击：冲出去 25% 之后才可能撞到人
		return enemy.act_age >= length * 0.25 - COUNTER_HIT_LEAD
	var release := float(SpiderRig.spec_of(str(spec.skin), enemy.act).get("release", 0.0)) * length
	return enemy.act_age >= release - COUNTER_HIT_LEAD and enemy.act_age <= release + COUNTER_HIT_GRACE


## 结算伤害前先问判定体：只有从正面/侧前方来的攻击会被弹反，背后来刀照常挨打
func _counter_blocks_hit(attacker_pos: Vector2) -> bool:
	if attacker_pos == Vector2.INF:
		return true
	var offset := attacker_pos - player.pos
	if offset.length_squared() < 4.0:
		return true
	return offset.normalized().dot(player.counter_dir) >= -0.05


## 判定体撞到攻击：立刻切突进斩、全程无敌，并打出一记盾牌材质的重手感火花/顿帧/震屏
func _counter_success(hit_pos: Vector2 = Vector2.INF, source: Variant = null) -> void:
	var pos := hit_pos
	if pos == Vector2.INF:
		pos = player.pos + player.counter_dir * _counter_num("guard_start", 16.0)
	if source is Enemy:
		(source as Enemy).fired = true
	player.counter_state = COUNTER_DASH
	player.counter_time = 0.0
	player.counter_travel = 0.0
	player.counter_trail.clear()
	player.counter_trail.append(player.pos)
	_counter_prev_pos = player.pos
	_counter_hits.clear()
	counter_dash_hits = 0
	player.invulnerable = maxf(player.invulnerable, COUNTER_DASH_TIME + 0.08)
	player.hurt = 0.0
	player.hit_flash = 0.0
	player.dodge_check = COUNTER_DASH_TIME
	player.knock = Vector2.ZERO
	counter_parry_time = 0.0
	counter_parry_pos = pos
	counter_parry_dir = player.counter_dir
	hero_action.emit("counter_parry", false)
	hero_action.emit("counter_dash", false)
	notice.emit(player.pos + Vector2(0.0, -18.0), "反击", Color("#b8f4ff"))
	var mat := str(_counter_cfg().get("parry_material", "shield"))
	material_hit.emit(_counter_parry_token, pos, player.counter_dir, mat, true,
		_counter_num("parry_weight", 1.35), true, false)
	camera_shake.emit(player.counter_dir, _counter_num("parry_shake", 3.4), _counter_num("parry_shake_time", 0.16))


func _start_demon_rage() -> void:
	var dur: float = SP_DURATION * (1.0 + player.rage_duration_bonus)
	player.buff_max = dur
	player.buff_time = dur
	player.rage_kills = 0
	hero_action.emit("rage_start", false)
	notice.emit(player.pos, "血怒", Color(1.0, 0.42, 0.36))
	_set_banner("血怒 · 攻速 +50%", 1.8)

func _on_dash_end() -> void:
	var canceled_attack := player.dash_cancel
	player.dash_cancel = false
	if player.branch == BRANCH_DEMON:
		# 魔族：人先在原地消失半秒，再在前方身位现身斩出
		player.blink = 0.5
		player.blink_dir = player.dash_dir
		player.blink_trail.clear()
		player.afterimage_time = 0.2
		player.afterimage_pos = player.pos
		hero_action.emit("blink_start", false)

func _blink_strike() -> void:
	_hero_blink_serial += 1
	var far_blink: bool = player.level >= 15 and meta.level_of("M4") > 0
	var reach: float = 96.0 * (1.5 if far_blink else 1.0)
	var from := player.pos
	# move_dir 是屏幕朝向向量：世界位移 blink_dir 先按起点反投影成屏幕方向，再写入
	var screen_dir := _world_dir_screen_angle(player.blink_dir)
	player.pos = _move_player(player.blink_dir * reach)
	player.move_dir = Vector2.from_angle(screen_dir)
	var to := player.pos
	player.blink_trail.assign([from, to])
	hero_action.emit("blink_strike", false)
	# 「影袭」没解锁时只位移，不伤路径上的敌人
	if meta.level_of("M3") <= 0:
		return
	# 伤害路径从闪避起点一路算到落点，斩痕也拉满整段
	var path_from := player.dash_origin
	if path_from.distance_to(to) < 4.0:
		path_from = from
	var path_dir := (to - path_from).normalized()
	if path_dir == Vector2.ZERO:
		path_dir = player.blink_dir
	var struck := false
	var killed := 0
	for enemy in enemies:
		if enemy.hp <= 0.0:
			continue
		var hitzone: Dictionary = {}
		var touched := false
		if ReaperAi.has_hitzones(enemy):
			hitzone = ReaperAi.hit_on_segment(enemy, path_from, to, 18.0)
			touched = not hitzone.is_empty()
		else:
			touched = _segment_distance(enemy.pos, path_from, to) <= _hurt_radius(enemy) + 18.0
		if touched:
			var was_alive: bool = enemy.hp > 0.0
			damage_enemy(enemy, 30.0 * _damage_multiplier(), path_dir * 70.0, false, false, true, hitzone, BLINK_WEIGHT)
			struck = true
			if was_alive and enemy.hp <= 0.0:
				killed += 1
	for egg: Dungeon.Egg in dungeon.rooms[dungeon.index].eggs:
		if egg.broken:
			continue
		if _segment_distance(egg.pos, path_from, to) <= egg.radius + 18.0:
			_damage_egg(egg, path_dir)
			struck = true
	_strike_fixtures(func(at: Vector2, radius: float) -> bool: return _segment_distance(at, path_from, to) <= radius + 18.0, [], path_from)
	# 砍中了才留一道斩痕，没中就直接现身
	if struck:
		player.slash_from = path_from
		player.slash_to = to
		player.slash_time = 0.34
	if killed > 0:
		pass
		# 影袭击杀后刷新闪避要靠局外「长影」
		if meta.level_of("M4") > 0:
			player.dash_cooldown = 0.0
			notice.emit(to, "闪避重置", Color(1.0, 0.72, 0.6))

func _segment_distance(point: Vector2, a: Vector2, b: Vector2) -> float:
	var span := b - a
	if span.length_squared() < 0.01:
		return point.distance_to(a)
	var t := clampf((point - a).dot(span) / span.length_squared(), 0.0, 1.0)
	return point.distance_to(a + span * t)

func _cancel_attack_for_dodge() -> bool:
	# 闪避取消：出招与蓄力过程都可在任何时刻被闪避打断，打断后立刻恢复正常移动
	var canceled := false
	if player.charging:
		player.charging = false
		player.charge_time = 0.0
		player.charge_lunge = Vector2.ZERO
		canceled = true
	if swing.active:
		swing.active = false
		swing.charged = false
		swing.fired = false
		swing.sound_played = false
		swing.boost = false
		swing.hits.clear()
		swing.egg_hits.clear()
		swing.fixture_hits.clear()
		pursuit_target = null
		canceled = true
	return canceled

func _start_dash(movement: Vector2) -> void:
	if player.hp <= 0.0:
		return
	player.dash_cancel = _cancel_attack_for_dodge()
	var direction := movement
	if direction.length() < 0.25:
		# player.aim 是屏幕系罗盘角，dash_dir 要的是世界位移方向：无方向输入时经扇角补偿换算，别把屏幕角直接当世界角
		direction = Vector2.from_angle(_fan_angle(player.pos, player.aim))
	player.dash_dir = direction.normalized()
	# dash_dir 是世界位移向量；move_dir 是屏幕朝向向量（朝向贴图 / facing_angle / 并列幻影 facing 都读它）
	player.move_dir = Vector2.from_angle(_world_dir_screen_angle(player.dash_dir))
	player.dash_origin = player.pos
	player.dash_time = DASH_DURATION
	player.dash_cooldown = dash_cooldown_total()
	if player.branch == BRANCH_DEMON:
		player.input_lock = DASH_DURATION + 0.5 - 0.1
	player.invulnerable = maxf(player.invulnerable, DASH_INVULNERABLE)
	player.dodge_check = DASH_INVULNERABLE
	player.dash_trail.clear()
	player.dash_trail.append(player.pos)
	hero_action.emit("dash", false)
	for id: String in player.ailments.keys():       # 闪避挣脱蛛丝
		if Data.ailment(id).dash_frees:
			player.ailments.erase(id)

func attack_speed_factor() -> float:
	# 攻速 = 道具/事件/成长累加的 attack_speed × 血怒 1.5；至少 0.1 防止除零或倒放
	var haste: float = 1.5 if player.buff_time > 0.0 else 1.0
	return maxf(0.1, player.attack_speed * haste)

func swing_progress() -> float:
	var duration: float = CHARGED_SWING_DURATION if swing.charged else float(move_data(swing.move).duration)
	return clampf(swing.elapsed / duration, 0.0, 1.0)

func _damage_multiplier() -> float:
	return player.damage

func _make_shot(position: Vector2, angle: float, speed: float, damage: float,
		color: Color, life: float) -> Shot:
	var shot := Shot.new()
	shot.pos = position
	shot.velocity = Vector2.from_angle(angle) * speed
	shot.damage = damage
	shot.color = color
	shot.life = life
	shot.max_life = life
	return shot

func spawn_bullet(position: Vector2, angle: float, speed: float, damage: float, color: Color) -> Shot:
	var bullet := _make_shot(position, angle, speed, damage, color, 4.5)
	bullets.append(bullet)
	return bullet

func _step_shot(shot: Shot, dt: float) -> bool:
	shot.life -= dt
	shot.age += dt
	shot.pos += shot.velocity * dt
	return shot.life > 0.0 and (shot.pierce or not dungeon.solid(dungeon.cell_at(shot.pos)))

func _update_bullets(dt: float) -> void:
	for i in range(bullets.size() - 1, -1, -1):
		var bullet := bullets[i]
		var attack := shot_attack(bullet)
		var flying := _step_shot(bullet, dt)
		var hit: bool = flying and not (attack.get("lob", false) and bullet.damage <= 0.0) and bullet.pos.distance_to(player.pos) < PLAYER_RADIUS + 6.0
		if hit:
			if attack.is_empty():
				hurt_player(bullet.damage, "", bullet.pos)
			elif bullet.damage > 0.0:
				hurt_player(bullet.damage, attack.ailment, bullet.pos)
			elif player.invulnerable <= 0.0:           # 蛛丝不伤人，只缠人
				afflict(attack.ailment)
		if hit or not flying:
			bullets.remove_at(i)
			if not attack.is_empty() and not attack.pool.is_empty():
				_add_hazard(attack.pool.fx, bullet.pos, attack.pool.radius, attack.pool.seconds, attack.ailment, attack.pool.hold)

## 能不能往玩家脚下再铺一滩：同样的不超过 most 处（飞着的也算），玩家已经踩着一处就不叠
func can_lay(pool: Dictionary) -> bool:
	var count := 0
	for hazard in hazards:
		if hazard.fx == pool.fx and hazard.age < hazard.active:
			count += 1
			if SpiderAi.in_zone(player.pos, hazard.pos, hazard.radius):
				return false
	for shot in bullets:
		var attack := shot_attack(shot)
		if not attack.is_empty() and attack.pool.get("fx", "") == pool.fx:
			count += 1
	for enemy in enemies:                           # 正抬头要吐、还没吐出来的也占一处
		if enemy.ai == "spider" and enemy.hp > 0.0 and (enemy.phase == 1 or enemy.phase == 2 and not enemy.fired) \
				and Data.enemy(enemy.type).spider.attacks[enemy.attack].pool.get("fx", "") == pool.fx:
			count += 1
	return count < pool.most

## 蜘蛛吐的弹体对应哪一招；普通弹返回空的
func shot_attack(shot: Shot) -> Dictionary:
	return {} if shot.shooter == "" else Data.enemy_by_id(shot.shooter).spider.attacks[shot.attack]

## 蜘蛛吐一发。lob 的飞到玩家此刻站的地方落地，其余的直飞 flight 秒
func spit(enemy: Enemy, attack_index: int, delta: Vector2) -> void:
	var spider: Dictionary = Data.enemy(enemy.type).spider
	var attack: Dictionary = spider.attacks[attack_index]
	var from := enemy.pos + Vector2.from_angle(enemy.charge_angle) * enemy.radius
	var flight := player.pos - from
	if absf(angle_difference(enemy.charge_angle, delta.angle())) > 1.0:
		flight = Vector2.from_angle(enemy.charge_angle) * delta.length()
	var speed := float(Data.spider_rig().shots[attack.shot].speed)
	var shot := spawn_bullet(from, flight.angle(), speed, enemy.damage * attack.damage, Color.WHITE)
	shot.shooter = enemy.id
	shot.attack = attack_index
	shot.life = maxf(flight.length() / speed, 0.05) if attack.lob else float(attack.flight)
	shot.max_life = shot.life

func _add_hazard(fx: String, at: Vector2, radius: float, seconds: float, ailment: String, hold := 0.0) -> void:
	var hazard := Hazard.new()
	hazard.fx = fx
	hazard.pos = at
	hazard.radius = radius
	hazard.active = seconds
	hazard.hold = hold
	hazard.ailment = ailment
	hazards.append(hazard)

func _update_hazards(dt: float) -> void:
	for i in range(hazards.size() - 1, -1, -1):
		var hazard := hazards[i]
		hazard.age += dt
		if hazard.age < hazard.active and player.dash_time <= 0.0 and SpiderAi.in_zone(player.pos, hazard.pos, hazard.radius):
			afflict(hazard.ailment)
		if hazard.age >= hazard.active and hazard.fx_age() >= CombatFx.seconds_of(hazard.fx):
			hazards.remove_at(i)

func _update_rocks(dt: float) -> void:
	if dt > 0.0:                                       # 主角这会儿往哪走、多快：落石要罩住他正走去的地方
		_player_drift = _player_drift.lerp(((player.pos - _player_was) / dt).limit_length(200.0), 0.25)
	_player_was = player.pos
	for i in range(rocks.size() - 1, -1, -1):
		var rock := rocks[i]
		var dead: bool = rock.owner != null and rock.owner.hp <= 0.0
		if rock.wait > 0.0:
			rock.wait -= dt
			if dead:
				rocks.remove_at(i)
			elif rock.wait <= 0.0 and rock.near > 0.0:
				var center := player.pos + _player_drift * rock.warn * rng.randf()
				if dungeon.blocks_circle(center, PLAYER_RADIUS):
					center = player.pos
				rock.at = ColossusAi.rock_spot(self, center, rock.near, rock.depth)
			continue
		rock.age += dt
		if rock.landed:
			if rock.age > rock.warn + 0.5:
				rocks.remove_at(i)
		elif rock.age >= rock.warn:
			rock.landed = true
			camera_shake.emit(Vector2.DOWN, 3.0 if rock.thrown else 0.8, 0.24 if rock.thrown else 0.10)
			var off := (player.pos - rock.at) / Vector2(1.0, rock.depth)
			if not dead and player.invulnerable <= 0.0 and not player.held and off.length() <= rock.radius + PLAYER_RADIUS:
				hurt_player(rock.damage, "", rock.at)
				if rock.thrown:                        # 大石头炸开，把人往外掀
					knock_player((off.normalized() if not off.is_zero_approx() else Vector2.DOWN) * Vector2(1.0, rock.depth) * 460.0, 7.0, 0.16)

## 给玩家挂上状态；已经减速时再中一发就变成 again（定身）。隐身时不吃，resist 期间不重复定身
func afflict(id: String) -> void:
	if id == "" or player.hp <= 0.0 or player.stealth_time > 0.0:
		return
	var spec := Data.ailment(id)
	if spec.again != "":
		if player.ailments.has(spec.again):
			return
		if player.ailments.has(id) and not player.resists.has(spec.again):
			player.ailments.erase(id)
			spec = Data.ailment(spec.again)
	if player.resists.has(spec.id):
		return
	var old: Dictionary = player.ailments.get(spec.id, {})
	if old.is_empty():
		notice.emit(player.pos, spec.name, spec.color)
	player.ailments[spec.id] = {"left": spec.seconds, "tick": float(old.get("tick", spec.interval))}
	if spec.resist > 0.0:
		player.resists[spec.id] = spec.resist

func _update_ailments(dt: float) -> void:
	for id: String in player.resists.keys():
		player.resists[id] -= dt
		if player.resists[id] <= 0.0:
			player.resists.erase(id)
	for id: String in player.ailments.keys():
		var now: Dictionary = player.ailments[id]
		var spec := Data.ailment(id)
		now.left -= dt
		if spec.damage > 0.0 and player.hp > 0.0:
			now.tick -= dt
			if now.tick <= 0.0:
				now.tick += spec.interval
				if player.stealth_time <= 0.0:
					_drain_player(spec.damage, spec.color)
		if now.left <= 0.0 or player.hp <= 0.0:
			player.ailments.erase(id)

func _ailment_drag() -> float:
	var out := 1.0
	for id: String in player.ailments:
		out = minf(out, Data.ailment(id).move)
	return out

## 持续伤害：不看也不给受击无敌，不打断动作，只闪一下
func _drain_player(damage: float, color: Color) -> void:
	player.hp = maxf(0.0, player.hp - damage)
	player.hit_flash = maxf(player.hit_flash, 0.4)
	notice.emit(player.pos, "-%s" % str(snappedf(damage, 0.01)), color)

## 喷火这类连续灼烧：闪避和受击保护都挡得住，但自己不触发受击保护
func scorch_player(damage: float, ailment: String) -> void:
	if player.invulnerable > 0.0 or player.stealth_time > 0.0 or player.hp <= 0.0:
		return
	player.dodge_check = 0.0
	_drain_player(damage, Color.LIGHT_CORAL)
	afflict(ailment)

func _wave_metrics(wave: Shot, pos_override: Variant = null) -> Dictionary:
	# 与 battlefield._wave_metrics 相同的刀弧参数：中心、半径、张角、厚度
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
	return {
		"angle": dir.angle(),
		"radius": radius,
		"span": span,
		"thickness": thickness,
		"center": pos - dir * radius * 0.84,
	}


## 剑气当前帧：与 battlefield._qi_wave_state 同一套 30fps tick 定帧（绘制/判定同一帧）
static func qi_frame_at(elapsed: float) -> int:
	var ticks := elapsed * 30.0
	var frame := 0
	for i in QI_FRAME_TICKS.size():
		if ticks >= float(QI_FRAME_TICKS[i]):
			ticks -= float(QI_FRAME_TICKS[i])
			frame = i + 1
	return clampi(frame, 0, 7)


static var _qi_outline_cache := {}

## 屏幕系 8 向罗盘档位（0=E，顺时针每 45° 一档，与图集/朝向贴图一致）
static func qi_octant(angle: float) -> int:
	return posmod(roundi(angle / (PI * 0.25)), 8)

static func qi_octant_angle(angle: float) -> float:
	return float(qi_octant(angle)) * PI * 0.25

## 第 di 向（0=E,SE,S,...）第 frame 帧的月牙可见轮廓（单位 R，相对贴图格中心，贴图格/屏幕坐标 x 右 y 下）
## 36 个 10° 档的星形闭合多边形，逐方向逐帧实测（tools/qi_outline_table.py）：各向在 24° 俯角下形状不同
static func qi_outline(di: int, frame: int) -> PackedVector2Array:
	di = posmod(di, 8)
	frame = clampi(frame, 0, 7)
	var key := di * 8 + frame
	if _qi_outline_cache.has(key):
		return _qi_outline_cache[key]
	var radii: Array = QI_OUTLINE_DIRS[di][frame]
	var pts := PackedVector2Array()
	for k in radii.size():
		pts.append(Vector2.from_angle(deg_to_rad(float(k) * 10.0)) * float(radii[k]))
	_qi_outline_cache[key] = pts
	return pts


func _wave_frame(wave: Shot) -> int:
	return qi_frame_at(clampf(wave.max_life - wave.life, 0.0, wave.max_life))


## 剑气贴图档位：出波时按屏幕罗盘 8 向档位锁定（_qi_launch 写入 wave.qi_di），
## 老存档没有该字段时退回按速度角（无透视时等价）四舍五入
func _wave_di(wave: Shot) -> int:
	if wave.qi_di >= 0:
		return wave.qi_di
	return qi_octant(wave.velocity.angle())


## 剑气轮廓 → 世界坐标多边形：贴图是画在屏幕上的（格子中心 = to_screen(center)，大小按 near(wave.pos) 缩放），
## 所以把贴图格坐标里的轮廓逐点 get 到屏幕、再用 to_map 反投影回地面：看到哪里打到哪里。
## 没有 HD-2D 洞窟（非蛛巢 / 无头测试）时屏幕=世界，直接 center + 轮廓*R。
## shrink < 1（只用于地图环境）：轮廓朝「该方向该帧实测前缘点」收拢——两翼与后缘收窄，前缘点保持原位；
## 因为前缘点就是该 (di, frame) 沿飞行轴的最远点，收拢后任何一个点都不会比原轮廓更靠前（S/N 压扁方向也不会反而前伸）。
func _wave_polygon(metrics: Dictionary, frame: int, di: int, wave_pos: Vector2, shrink := 1.0) -> PackedVector2Array:
	var center: Vector2 = metrics.center
	var radius: float = metrics.radius
	var poly := PackedVector2Array()
	var outline := qi_outline(di, frame)
	var pivot := Vector2.ZERO
	if shrink < 1.0:
		var d := Vector2.from_angle(float(di) * PI * 0.25)
		var front := -INF
		for p: Vector2 in outline:
			front = maxf(front, p.dot(d))
		pivot = d * front
	var bf = battlefield
	if bf != null and bf.cavern != null:
		var k: float = bf._near(wave_pos)
		var s0: Vector2 = bf.to_screen(center)
		for p: Vector2 in outline:
			var q: Vector2 = p if shrink >= 1.0 else pivot + (p - pivot) * shrink
			poly.append(bf.to_map(s0 + q * (radius * k)))
	else:
		for p: Vector2 in outline:
			var q: Vector2 = p if shrink >= 1.0 else pivot + (p - pivot) * shrink
			poly.append(center + q * radius)
	return poly


func _point_segment_dist_sq(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var denom := ab.length_squared()
	if denom <= 0.000001:
		return p.distance_squared_to(a)
	var t := clampf((p - a).dot(ab) / denom, 0.0, 1.0)
	return p.distance_squared_to(a + ab * t)


func _arc_polygon_touches_circle(poly: PackedVector2Array, point: Vector2, circle_radius: float) -> bool:
	# 圆与刀弧多边形相交：圆心落在弧面内，或刀弧边缘离圆心不超过目标判定半径
	if Geometry2D.is_point_in_polygon(point, poly):
		return true
	var r2 := circle_radius * circle_radius
	var n := poly.size()
	for i in n:
		if _point_segment_dist_sq(point, poly[i], poly[(i + 1) % n]) <= r2:
			return true
	return false


func _wave_sweep_polygons(wave: Shot, from_pos: Vector2, shrink := 1.0) -> Array[PackedVector2Array]:
	# 剑气一帧要飞 7~10 像素，按轨迹每 4 像素采样一次，避免薄月牙从目标身上“跳过去”
	# shrink < 1 只给地图环境（墙 / 硬摆件）用：判定轮廓绕弧心缩小；打怪 / 虫卵 / 弹体传 1.0 不缩
	var polys: Array[PackedVector2Array] = []
	var frame := _wave_frame(wave)
	var di := _wave_di(wave)
	var travel := from_pos.distance_to(wave.pos)
	var samples := clampi(ceili(travel / 4.0), 1, 8)
	for s in range(0, samples + 1):
		var sample_pos := from_pos.lerp(wave.pos, float(s) / float(samples))
		var metrics := _wave_metrics(wave, sample_pos)
		if not metrics.is_empty():
			polys.append(_wave_polygon(metrics, frame, di, sample_pos, shrink))
	return polys


## 月牙可见轮廓（当前帧，贴图实测）碰到实心墙 / 关着的门：返回接触点，没碰到返回 Vector2.INF。
## 沿这一 tick 的轨迹扫，多边形与墙格矩形做精确相交：看起来撞上墙的那一帧就消散，不会插进岩壁里；
## 也不再用比贴图宽一倍多的估算扇环，贴墙 / 走廊放剑气不会隔着空气“撞地图”。
func _wave_wall_contact(wave: Shot, from_pos: Vector2) -> Vector2:
	var frame := _wave_frame(wave)
	var di := _wave_di(wave)
	var travel := from_pos.distance_to(wave.pos)
	var samples := clampi(ceili(travel / 4.0), 1, 8)
	var tile := float(Dungeon.TILE_SIZE)
	for s in range(samples, -1, -1):
		var at := from_pos.lerp(wave.pos, float(s) / float(samples))
		var m := _wave_metrics(wave, at)
		if m.is_empty():
			continue
		var poly := _wave_polygon(m, frame, di, at, QI_ENV_SCALE)
		var lo := Vector2(INF, INF)
		var hi := Vector2(-INF, -INF)
		for p: Vector2 in poly:
			lo = lo.min(p)
			hi = hi.max(p)
		var c0 := dungeon.cell_at(lo)
		var c1 := dungeon.cell_at(hi)
		var cell_rect := PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
		for cy in range(c0.y, c1.y + 1):
			for cx in range(c0.x, c1.x + 1):
				var cell := Vector2i(cx, cy)
				if not dungeon.solid(cell):
					continue
				var origin := Dungeon.ORIGIN + Vector2(cx, cy) * tile
				cell_rect[0] = origin
				cell_rect[1] = origin + Vector2(tile, 0.0)
				cell_rect[2] = origin + Vector2(tile, tile)
				cell_rect[3] = origin + Vector2(0.0, tile)
				var overlap := Geometry2D.intersect_polygons(poly, cell_rect)
				if overlap.is_empty():
					continue
				var q: PackedVector2Array = overlap[0]
				if q.is_empty():
					return cell_rect[2] * 0.5
				var sum := Vector2.ZERO
				for p: Vector2 in q:
					sum += p
				return sum / float(q.size())
	return Vector2.INF


## 刀弧扫过的硬质摆件（armored 材质：石 / 金属 / 晶体 / 骨 / 木 等）：撞上同样进入消散（龙族穿透剑气除外）
func _wave_hard_fixture(wave: Shot, sweep: Array) -> bool:
	for f: Dungeon.Fixture in dungeon.fixtures:
		if f.broken or f in wave.fixture_hits:
			continue
		if not (str(f.spec.get("material", "")) in HARD_FIXTURE_MATERIALS):
			continue
		for poly in sweep:
			if _arc_polygon_touches_circle(poly, f.pos, minf(f.radius, 30.0)):
				return true
	return false


func update_waves(dt: float) -> void:
	for i in range(waves.size() - 1, -1, -1):
		var wave := waves[i]
		# 残辉：消散动画结束后只剩撞击处的月牙余辉，不再飞行、不再结算任何命中
		if wave.afterglow > 0.0:
			wave.afterglow = maxf(0.0, wave.afterglow - dt)
			if wave.afterglow <= 0.0:
				waves.remove_at(i)
			continue
		# 撞上硬材质后的消散动画：停在原地碎散淡出（贴图推进到碎散帧 + 外扩渐隐），不再飞行、不再结算任何命中
		if wave.dissipate > 0.0:
			wave.dissipate = maxf(0.0, wave.dissipate - dt)
			if wave.dissipate <= 0.0:
				wave.afterglow = QI_AFTERGLOW_TIME
			continue
		var heading := wave.velocity.normalized()
		var prev_pos := wave.pos
		# 剑气出手最快，随后边飞边散，收尾时几乎悬停再消失。
		wave.velocity = wave.velocity.move_toward(heading * 420.0, 480.0 * dt)
		wave.life -= dt
		wave.age += dt
		wave.pos += wave.velocity * dt
		if wave.life <= 0.0:
			waves.remove_at(i)                                  # 飞满时长：末段走原来的 life/0.32 渐隐
			continue
		# 硬材质碰撞：月牙的可见轮廓（贴图实测，随当前帧变化）碰到实心墙 / 关着的门 → 进入消散（龙族穿透剑气除外）
		if not wave.pierce:
			var contact := _wave_wall_contact(wave, prev_pos)
			if contact != Vector2.INF:
				if OS.has_environment("QI_DEBUG_WALL"):
					print("WALLHIT pos=%s contact=%s cell=%s tile=%d ang=%.0f r=%.1f" % [str(wave.pos), str(contact), str(dungeon.cell_at(contact)), dungeon.tile_at(dungeon.cell_at(contact)), rad_to_deg(wave.velocity.angle()), wave.width])
				material_hit.emit(wave, contact, -heading, Data.theme_wall_material(dungeon.theme), false, 1.0, false, false)
				wave.dissipate = QI_DISSIPATE_TIME
				continue
		var sweep := _wave_sweep_polygons(wave, prev_pos)
		if sweep.is_empty():
			continue
		for bullet in bullets:
			if bullet.life <= 0.0:
				continue
			for poly in sweep:
				if _arc_polygon_touches_circle(poly, bullet.pos, 4.0):
					bullet.life = 0.0
					break
		for enemy in enemies:
			if enemy.hp <= 0.0 or enemy in wave.hits:
				continue
			var hitzone: Dictionary = {}
			var touched := false
			if ReaperAi.has_hitzones(enemy):
				hitzone = ReaperAi.hit_in_polygons(enemy, sweep, prev_pos)
				touched = not hitzone.is_empty()
			else:
				var hurt_radius := _hurt_radius(enemy)
				for poly in sweep:
					if _arc_polygon_touches_circle(poly, enemy.pos, hurt_radius):
						touched = true
						break
			if not touched:
				continue
			wave.hits.append(enemy)
			var allow_stop: bool = not wave.hit_stopped
			wave.hit_stopped = true
			damage_enemy(enemy, wave.damage, wave.velocity * 0.35, false, not wave.charged, allow_stop, hitzone)
		for egg: Dungeon.Egg in dungeon.rooms[dungeon.index].eggs:
			if egg.broken or egg in wave.egg_hits:
				continue
			var egg_touched := false
			for poly in sweep:
				if _arc_polygon_touches_circle(poly, egg.pos, maxf(egg.radius, 2.0)):
					egg_touched = true
					break
			if not egg_touched:
				continue
			wave.egg_hits.append(egg)
			_damage_egg(egg, heading)
		# 月牙碰到硬质摆件（石 / 金属 / 晶体 / 骨 / 木）：这一下照样结算到摆件上，然后剑气进入消散
		# 环境判定用缩小后的轮廓（QI_ENV_SCALE），比贴图视觉边缘更晚才撞上；对怪仍用上面的完整 sweep
		var env_sweep := _wave_sweep_polygons(wave, prev_pos, QI_ENV_SCALE)
		var hard_fixture: bool = not wave.pierce and _wave_hard_fixture(wave, env_sweep)
		_strike_fixtures(func(at: Vector2, radius: float) -> bool:
			for poly in env_sweep:
				if _arc_polygon_touches_circle(poly, at, radius):
					return true
			return false, wave.fixture_hits, wave.pos - heading * 60.0)
		if hard_fixture:
			wave.dissipate = QI_DISSIPATE_TIME


func hurt_player(damage: float, ailment := "", attacker_pos := Vector2.INF) -> void:
	if player.hp <= 0.0 or player.counter_state == COUNTER_DASH:
		return
	# 判定体在角色前方：松开后的 20 帧内，正面/侧前方打到身上的攻击先被拦下并触发反击
	if player.counter_state == COUNTER_GUARD and _counter_blocks_hit(attacker_pos):
		_counter_success(player.pos + player.counter_dir * _counter_num("guard_start", 16.0), null)
		return
	if player.invulnerable > 0.0 or player.stealth_time > 0.0:
		return
	# 按住蓄力时挨打：按需求打断反击、播正常受击动画，受击动画期间不可操作；判定体/收招中挨打同理直接取消
	if player.counter_state == COUNTER_CHARGE:
		_break_counter_for_hurt()
	elif player.counter_state != COUNTER_NONE:
		_abort_counter()
	player.dodge_check = 0.0
	player.hp = maxf(0.0, player.hp - damage)
	player.invulnerable = 0.85
	# 普通受击播受击动画；攻击动作期间不播受击动画，保持当前出招动作并用主角闪烁提示受击
	# 蓄力中同样不播受击动画：保持蓄力架势继续蓄，但受击保护（0.85 秒无敌）照给
	# 隐身烟雾动作期间（下砸瞬间之前）同样霸体继续动作，只闪白并照常扣血
	if swing.active or player.smoke_time >= 0.0:
		player.hit_flash = 1.0
	elif not player.charging:
		player.hurt = 1.0
	hurt_slowdown = maxf(hurt_slowdown, 0.06)
	hero_action.emit("hero_hurt", false)
	for id: String in player.ailments.keys():       # 挨了打，缠身的丝就断了：定住一次最多吃一下
		if Data.ailment(id).hit_frees:
			player.ailments.erase(id)
	notice.emit(player.pos, "-%s" % str(snappedf(damage, 0.01)), Color.LIGHT_CORAL)
	afflict(ailment)

## 把主角沿 velocity 震飞一段距离，并可触发后仰倒地；不绕过无敌判断，调用方应先确认命中成立
func knock_player(velocity: Vector2, drag := 6.5, lock := 0.0, knockdown := 0.0) -> void:
	if player.hp <= 0.0 or player.held or player.counter_state == COUNTER_DASH:
		return
	if player.counter_state != COUNTER_NONE:
		_abort_counter()
	player.knock = velocity
	player.knock_drag = maxf(0.1, drag)
	if not velocity.is_zero_approx():
		player.knock_dir = velocity.normalized()
	player.dash_time = 0.0
	player.charging = false
	player.charge_time = 0.0
	swing.active = false
	player.input_lock = maxf(player.input_lock, lock)
	if knockdown > 0.0:
		player.knockdown = maxf(player.knockdown, knockdown)
		player.knockdown_max = maxf(knockdown, 0.01)

## 钉在爪上挨的一下：主角躲不了，所以不看受击保护
func gore_player(damage: float, ailment: String) -> void:
	if player.hp <= 0.0 or player.counter_state == COUNTER_DASH:
		return
	if player.counter_state != COUNTER_NONE:
		_abort_counter()
	player.hp = maxf(0.0, player.hp - damage)
	player.hit_flash = 1.0
	hurt_slowdown = maxf(hurt_slowdown, 0.06)
	hero_action.emit("hero_hurt", false)
	notice.emit(player.pos, "-%s" % str(snappedf(damage, 0.01)), Color.LIGHT_CORAL)
	afflict(ailment)

## 这一下是不是打在正面的硬壳上（enemies.json 的 front）。direction 是攻击前进的方向
func _hits_front(enemy: Enemy, direction: Vector2) -> bool:
	var def := Data.enemy(enemy.type)
	if not def.has("front") or direction.is_zero_approx():
		return false
	if enemy.guard_broken or (def.front.open_on_attack and enemy.phase != 0):   # 破防了，或者出手时盾挪开了
		return false
	return absf(enemy.facing.angle_to(-direction)) <= float(def.front.arc) * 0.5


func damage_enemy(enemy: Enemy, damage: float, push: Vector2, crit: bool, basic_hit := false,
		apply_hit_stop := true, hitzone: Dictionary = {}, weight := 1.0) -> void:
	var def := Data.enemy(enemy.type)
	var direction := push.normalized()
	var impact_position := enemy.pos - direction * enemy.radius * 0.65 + Vector2.UP * enemy.radius * 0.35
	var zone_mult := 1.0
	if not hitzone.is_empty():
		zone_mult = float(hitzone.get("multiplier", 1.0))
		if hitzone.has("impact_pos"):
			impact_position = hitzone.impact_pos
	var from_front := _hits_front(enemy, direction)
	if from_front and def.front.immune and enemy.hp > 0.0 and damage > 0.0:
		_wake(enemy)
		enemy.block_flash = 0.25
		material_hit.emit(enemy, impact_position, direction, def.front.material, apply_hit_stop, weight, false, false)
		if def.front.blocks > 0:
			enemy.blocks += 1
			enemy.block_time = def.front.block_reset
			if enemy.blocks >= def.front.blocks:
				enemy.guard_broken = true
				enemy.block_time = def.front.broken_time
				enemy_action.emit("skeleton_break", enemy.pos)
				notice.emit(enemy.pos, "破防", Color.ORANGE)
				return
		notice.emit(enemy.pos, def.front.notice, Color.LIGHT_GRAY)
		return
	damage *= zone_mult
	if enemy.hp <= 0.0 or damage <= 0.0:
		return
	if hitzone.get("stone", false):                # 打在石甲上：只磨石头，不掉血
		_wake(enemy)
		material_hit.emit(enemy, impact_position, direction, str(hitzone.material), apply_hit_stop, weight, crit, false)
		notice.emit(enemy.pos, str(roundi(damage)), Color(0.62, 0.68, 0.72))
		ColossusAi.chip(self, enemy, str(hitzone.id), damage)
		return
	last_damage_source = "phantom" if _phantom_dealing_damage else "hero"
	if phantom_debug_log:
		print("DAMAGE src=%s enemy=%d dmg=%.1f hp_after=%.1f t=%.3f" % [
			"phantom" if _phantom_dealing_damage else "hero", int(enemy.type), damage, enemy.hp - damage, time])
	enemy.hp -= damage
	if enemy.ai == "colossus" and enemy.hp <= 0.0 and ColossusAi.locked(enemy):   # 身子还在土里：留一口气，爬出来再死
		enemy.hp = 1.0
		enemy.doomed = true
	enemy.hurt = 0.22
	_wake(enemy)
	var mat_id := enemy.hit_material if not enemy.hit_material.is_empty() else str(def.hit_material)
	if from_front:
		mat_id = def.front.material
	elif not hitzone.is_empty():
		mat_id = str(hitzone.get("material", mat_id))
	var mat := Data.material(mat_id)
	if player.buff_time > 0.0 and mat.living:          # 血怒只从活物身上回血
		player.hp = minf(player.max_hp, player.hp + 3.0)
	if player.hp > 0.0 and mat.lifesteal:              # 只有血肉之躯才吸得到血；damage 沿用旧基准数值，回血按 100 血制倍率折算，保持与旧 3 格血制相同的回血占比
		player.hp = minf(player.max_hp, player.hp + damage * player.lifesteal * PLAYER_HP_SCALE)
	var armored: bool = bool(mat.armored)
	var push_factor: float = def.push_factor
	push_factor *= knockback_scale
	enemy.knockback = (enemy.knockback + push * push_factor).limit_length(MAX_KNOCKBACK_SPEED * push_factor)
	enemy_hit.emit(enemy, impact_position, direction, armored)
	material_hit.emit(enemy, impact_position, direction, mat_id, apply_hit_stop, weight, crit, enemy.hp <= 0.0)
	var notice_text := ("%.1f" % damage) if damage < 1.0 else str(roundi(damage))
	var notice_color := Color.KHAKI if crit or zone_mult > 1.0 else (Color(0.75, 0.78, 0.82) if zone_mult < 0.5 else Color.WHITE)
	notice.emit(enemy.pos, notice_text, notice_color)
	if enemy.hp > 0.0:
		return
	var death_mat := enemy.hit_material if not enemy.hit_material.is_empty() else str(def.hit_material)
	if enemy.ai != "spider":
		enemy_action.emit(Data.enemy_death_sound(death_mat), enemy.pos)
	kills += 1
	_sp_register_kill()
	if player.buff_time > 0.0:
		player.rage_kills += 1
	_gain_xp(def.xp)
	if enemy.type == EnemyType.BOSS:
		ember_gained += int(Data.meta_settle().boss_ember)
		player.coins += 12 + dungeon.depth * 2
		_add_pickup(Pickup.GATE, enemy.pos)
		dungeon.door_open = true
		dungeon.rooms[dungeon.index].cleared = true
		_set_banner("守卫已斩 · 归途已开", 2.0)
	else:
		player.coins += rng.randi_range(0, 2)

func _gain_xp(amount: float) -> void:
	player.xp += amount
	var leveled := false
	while player.xp >= player.xp_need and player.level < MAX_LEVEL:
		player.xp -= player.xp_need
		player.level += 1
		leveled = true
		# 九级以后放缓曲线，二十级不至于刷到天荒地老
		player.xp_need = roundf(player.xp_need * (1.11 if player.level >= 10 else 1.18))
		notice.emit(player.pos, "等级 %d" % player.level, Color.KHAKI)
		_apply_branch_growth()
	if player.level >= MAX_LEVEL:
		player.xp = player.xp_need
	if leveled:
		save_crash_snapshot()

# SP 槽：每次击杀 +1（变身期间不累计），杀满 20 只即可积满
func _sp_register_kill() -> void:
	if player.sp_active:
		return
	if player.sp_kills >= SP_KILLS_REQUIRED:
		return
	player.sp_kills = mini(SP_KILLS_REQUIRED, player.sp_kills + 1)
	if player.sp_kills >= SP_KILLS_REQUIRED:
		notice.emit(player.pos + Vector2(0, -24), "SP 已满", Color(1.0, 0.56, 0.46))
		_set_banner("SP 已满 · 按 K / SP 键化魔", 2.0)

func sp_ratio() -> float:
	if player.sp_active:
		return clampf(player.sp_time / maxf(0.01, player.buff_max), 0.0, 1.0)
	return clampf(float(player.sp_kills) / float(SP_KILLS_REQUIRED), 0.0, 1.0)

func sp_ready() -> bool:
	return not player.sp_active and player.sp_kills >= SP_KILLS_REQUIRED

func _activate_sp() -> void:
	if player.sp_active or player.sp_kills < SP_KILLS_REQUIRED:
		return
	player.sp_active = true
	var sp_dur: float = (SP_DURATION + (3.0 if meta.level_of("M2") > 0 else 0.0)) * (1.0 + player.rage_duration_bonus)
	player.buff_max = sp_dur
	player.sp_time = sp_dur
	player.sp_kills = 0
	player.branch = BRANCH_DEMON
	player.branch_level = 10
	player.charging = false
	player.charge_time = 0.0
	_apply_branch_growth()
	player.buff_time = sp_dur
	player.buff_cd = 0.0
	player.rage_kills = 0
	hero_action.emit("rage_start", false)
	notice.emit(player.pos, "魔族降临", Color(1.0, 0.42, 0.36))
	_set_banner("魔族降临 · 血怒 %.0f 秒" % sp_dur, 2.0)
	branch_awakened.emit(BRANCH_DEMON)

func _end_sp() -> void:
	while player.branch_level > 10:
		if player.branch == BRANCH_DEMON:
			player.attack_speed = maxf(0.1, player.attack_speed - 0.015 * meta.level_of("M1"))
		player.branch_level -= 1
	player.sp_active = false
	player.sp_time = 0.0
	player.sp_kills = 0
	player.branch = 0
	player.branch_level = 10
	player.buff_time = 0.0
	player.buff_cd = 0.0
	player.rage_kills = 0
	player.blade_glow = 0.0
	player.eye_glow = 0.0
	_set_banner("魔族之力消退 · SP 重新累计", 1.8)

func _start_event() -> void:
	event_index = rng.randi_range(0, Data.event_count() - 1)
	event_pick = 0
	mode = Mode.EVENT
	_set_banner("奇遇", 1.2)
	save_crash_snapshot()

func _resolve_event(pick: int) -> void:
	if event_index < 0:
		mode = Mode.PLAY
		return
	var ev: Dictionary = Data.event(event_index)
	var opt: Dictionary = ev.opts[clampi(pick, 0, ev.opts.size() - 1)]
	event_index = -1
	mode = Mode.PLAY
	if float(opt.hp) < 0.0:
		player.hp = maxf(HEART_POINTS, player.hp + float(opt.hp))
	elif float(opt.hp) > 0.0:
		player.hp = minf(player.max_hp, player.hp + float(opt.hp))
	if int(opt.coins) > 0:
		player.coins += int(opt.coins)
	if float(opt.attack) > 0.0:
		player.attack_speed += float(opt.attack)
	if bool(opt.item):
		var pool := _item_pool()
		apply_item(pool[rng.randi_range(0, pool.size() - 1)])
	notice.emit(player.pos, str(opt.fx), Color(1.0, 0.86, 0.52))
	if float(opt.xp) > 0.0:
		_gain_xp(float(opt.xp))
	save_crash_snapshot()

func _take_branch(choice: int, auto := false) -> void:
	if choice == BRANCH_DRAGON:
		return   # 龙族暂时下放
	player.branch = choice
	player.branch_level = 10
	player.buff_time = 0.0
	player.buff_cd = 0.0
	# 局外传承只在选了对应血脉后生效：广大开门即给，蓄势随等级成长见 _apply_branch_growth
	if choice == BRANCH_DRAGON:
		player.wave_width += 0.03 * meta.level_of("D2")
	_apply_branch_growth()
	mode = Mode.PLAY
	save_crash_snapshot()
	var name_text := "龙族血脉" if choice == BRANCH_DRAGON else "魔族后裔"
	if auto:
		_set_banner("血脉觉醒 · " + name_text, 2.8)
	else:
		_set_banner("血脉觉醒 · " + name_text, 2.6)
	notice.emit(player.pos, "血脉觉醒", Color(1.0, 0.86, 0.52))
	branch_awakened.emit(choice)

# 十级之后每升一级按血脉长一点：龙族蓄力更快、剑气更宽；魔族更快（攻速成长靠局外「狂血」）
func _apply_branch_growth() -> void:
	if player.branch == 0:
		return
	while player.branch_level < player.level:
		player.branch_level += 1
		if player.branch == BRANCH_DEMON:
			player.attack_speed += 0.015 * meta.level_of("M1")
	_update_branch_visual()

func _update_branch_visual() -> void:
	var t := clampf(float(player.level - 10) / 10.0, 0.0, 1.0)
	player.blade_glow = t if player.branch != 0 else 0.0
	player.eye_glow = t if player.branch == BRANCH_DEMON else 0.0

func blade_skin() -> Color:
	if player.branch == BRANCH_DRAGON:
		return Color(1.0, 0.78, 0.30).lerp(Color(1.0, 0.90, 0.46), player.blade_glow)
	if player.branch == BRANCH_DEMON:
		return Color(1.0, 0.62, 0.56).lerp(Color(1.0, 0.46, 0.38), player.blade_glow)
	return Color(1.0, 1.0, 1.0, 1.0)

func blade_tint() -> Color:
	if player.branch == BRANCH_DRAGON:
		return Color(0.90, 0.78, 0.45).lerp(Color(1.0, 0.93, 0.62), player.blade_glow)
	if player.branch == BRANCH_DEMON:
		return Color(0.86, 0.40, 0.38).lerp(Color(1.0, 0.46, 0.34), player.blade_glow)
	return Color(0.0, 0.0, 0.0, 0.0)

func wave_color() -> Color:
	if player.branch == BRANCH_DRAGON:
		return Color(0.96, 0.84, 0.52).lerp(Color(1.0, 0.95, 0.66), player.blade_glow)
	if player.branch == BRANCH_DEMON:
		return Color(0.86, 0.36, 0.34).lerp(Color(1.0, 0.42, 0.30), player.blade_glow)
	return Color.PALE_TURQUOISE

func _set_banner(message: String, duration: float) -> void:
	banner = message
	banner_time = duration

func attack_token_limit(kind: String) -> int:
	return attack_tokens_melee if kind == ATTACK_TOKEN_MELEE else attack_tokens_ranged

func attack_tokens_in_use(kind: String) -> int:
	var used := 0
	for rest in attack_token_rests:                 # 休眠中的令牌仍算占用：不会立刻重新发给别的怪
		if str(rest.kind) == kind:
			used += 1
	for enemy in enemies:
		if enemy.hp > 0.0 and enemy.attack_token_kind == kind:
			used += 1
	return used

func attack_token_available(kind: String) -> bool:
	return attack_tokens_in_use(kind) < attack_token_limit(kind)

## 出手前向对应类型的令牌池申请；拿到才允许起手，攻击结束后 release_attack_token 归还
func try_acquire_attack_token(enemy: Enemy, kind: String) -> bool:
	if kind != ATTACK_TOKEN_MELEE and kind != ATTACK_TOKEN_RANGED:
		return false
	if enemy.token_yield > 0.0:                # 休眠刚结束的让位期：先让别人拿
		return false
	if enemy.attack_token_kind == kind:
		return true
	if enemy.attack_token_kind != "" or not attack_token_available(kind):
		return false
	enemy.attack_token_kind = kind
	enemy.token_hold = 0.0
	return true

## 立即清掉令牌占用（敌人死亡等不再参与令牌轮转的情况）
func _free_attack_token(enemy: Enemy) -> void:
	enemy.attack_token_kind = ""
	enemy.token_hold = 0.0
	enemy.token_yield = 0.0

## 攻击结束：令牌不立刻归还，而是进入 ATTACK_TOKEN_REST_TIME（1.5s）休眠；
## 休眠期间仍计入占用（不会马上重新发放给别的怪），到期才回到令牌池
func release_attack_token(enemy: Enemy) -> void:
	if enemy.attack_token_kind == "":
		return
	attack_token_rests.append({"kind": enemy.attack_token_kind, "t": ATTACK_TOKEN_REST_TIME, "owner": enemy})
	enemy.attack_token_kind = ""
	enemy.token_hold = 0.0
	enemy.token_yield = 0.0

## 招式分类：蜘蛛按当前招有没有 shot 区分吐丝（远程）和咬/扑/砸/喷火（近战）
func attack_kind_for(enemy: Enemy, attack_index := -1) -> String:
	if enemy.ai == "spider":
		var attacks: Array = Data.enemy(enemy.type).spider.attacks
		var idx := attack_index if attack_index >= 0 else enemy.attack
		if idx >= 0 and idx < attacks.size():
			return ATTACK_TOKEN_RANGED if not str(attacks[idx].get("shot", "")).is_empty() else ATTACK_TOKEN_MELEE
		return ATTACK_TOKEN_MELEE
	if enemy.type == EnemyType.CASTER:
		return ATTACK_TOKEN_RANGED
	if enemy.type == EnemyType.BOSS and _boss_variant() == 2:
		return ATTACK_TOKEN_RANGED
	return ATTACK_TOKEN_MELEE

func _reset_attack_token_rules() -> void:
	attack_tokens_melee = ATTACK_TOKEN_START_MELEE
	attack_tokens_ranged = ATTACK_TOKEN_START_RANGED
	rooms_passed = 0
	attack_token_rests.clear()

## 首次踏入一间房记一次；每满 5 间总令牌 +1，随机分给近战或远程
func _count_passed_room() -> void:
	rooms_passed += 1
	if rooms_passed % ATTACK_TOKEN_ROOM_STEP == 0:
		if rng.randi_range(0, 1) == 0:
			attack_tokens_melee += 1
		else:
			attack_tokens_ranged += 1

func spawn_enemy(type: EnemyType, position: Vector2) -> Enemy:
	var enemy := Enemy.new()
	var def := Data.enemy(type)
	var scaling := Data.enemy_scaling()
	enemy.type = type
	enemy.id = def.id
	enemy.ai = def.ai
	enemy.hit_material = def.hit_material
	enemy.pos = position
	enemy.radius = def.radius
	enemy.max_hp = def.hp * (1.0 + scaling.hp_per_depth * dungeon.depth)
	enemy.hp = enemy.max_hp
	enemy.speed = def.speed * (1.0 + scaling.speed_per_depth * dungeon.depth)
	enemy.death = def.death_time
	enemy.damage = minf(scaling.damage_cap, def.damage * (1.0 + scaling.damage_per_depth * dungeon.depth))
	enemy.contact = rng.randf_range(0.0, 0.4)
	enemy.age = rng.randf_range(0.4, 1.6)
	enemy.phase_time = rng.randf_range(0.6, 1.4)
	enemy.pounce_time = rng.randf_range(2.4, 3.6)
	enemy.offset = rng.randf_range(0.0, TAU)
	if enemy.ai == "spider":
		SpiderAi.ready(self, enemy)
	elif enemy.ai == "reaper":
		ReaperAi.ready(enemy)
	elif enemy.ai == "colossus":
		ColossusAi.ready(enemy)
	enemies.append(enemy)
	return enemy

# 小怪之间保持的体距系数：蛛巢按八向烘焙贴图的实际体宽，其余敌人按碰撞半径
func _enemy_spacing_ratio() -> float:
	return 2.5 if dungeon.theme == 1 else 1.15

# 软避让：离其他小怪太近时产生反向推力（越近推力越大，用于并入移动方向）
func _separation_push(enemy: Enemy) -> Vector2:
	var push := Vector2.ZERO
	var ratio := _enemy_spacing_ratio()
	for other in enemies:
		if other == enemy or other.hp <= 0.0:
			continue
		var diff := enemy.pos - other.pos
		var gap := diff.length()
		var keep := (enemy.radius + other.radius) * ratio
		if gap >= keep:
			continue
		if gap < 0.5:
			# 完全重合时给一个稳定方向，避免除零和来回抖
			diff = Vector2.from_angle(float(enemies.find(enemy) + enemies.find(other)) * 2.399)
			gap = 0.5
		push += diff / gap * (1.0 - gap / keep)
	return push

# 硬分离：软避让来不及分开时，把重叠部分推开一半（贴墙时用 move_circle 防止被推进阻挡物）
func _resolve_enemy_overlap(enemy: Enemy) -> Vector2:
	var ratio := _enemy_spacing_ratio() * 0.9
	var pos := enemy.pos
	for other in enemies:
		if other == enemy or other.hp <= 0.0:
			continue
		var diff := pos - other.pos
		var gap := diff.length()
		var keep := (enemy.radius + other.radius) * ratio
		if gap >= keep:
			continue
		var dir := diff / gap if gap > 0.01 else Vector2.from_angle(float(enemies.find(other)) * 2.399)
		pos = dungeon.move_circle(pos, enemy.radius, dir * (keep - gap) * 0.5)
	return pos

## 惊醒一只，附近的同伴跟着醒
func _wake(enemy: Enemy) -> void:
	if not enemy.asleep:
		return
	enemy.asleep = false
	if enemy.ai != "spider":
		enemy_action.emit("enemy_wake", enemy.pos)
	var reach := float(_cavern().get("wake_group", 0.0))
	for other in enemies:
		if other.asleep and other.pos.distance_to(enemy.pos) < reach:
			_wake(other)

func update_enemies(dt: float) -> void:
	var pending: Array[Vector3] = []
	var wake_distance := float(_cavern().get("wake_distance", INF))
	if player.held and not enemies.any(ReaperAi.holding):
		player.held = false
	# 令牌休眠计时（池级，与具体敌人无关）；到期后原持有者短暂让位，先给别的等待者拿
	for i in range(attack_token_rests.size() - 1, -1, -1):
		var rest: Dictionary = attack_token_rests[i]
		rest.t = float(rest.t) - dt
		if float(rest.t) <= 0.0:
			var owner = rest.get("owner")
			if owner != null and is_instance_valid(owner):
				owner.token_yield = ATTACK_TOKEN_YIELD_TIME
			attack_token_rests.remove_at(i)
	for enemy in enemies:
		enemy.hurt = maxf(0.0, enemy.hurt - dt)
		enemy.block_flash = maxf(0.0, enemy.block_flash - dt)
		if enemy.block_time > 0.0:
			enemy.block_time -= dt
			if enemy.block_time <= 0.0:
				enemy.blocks = 0
				enemy.guard_broken = false
		enemy.attack_time = maxf(0.0, enemy.attack_time - dt)
		enemy.slam_time = maxf(0.0, enemy.slam_time - dt)
		if enemy.token_yield > 0.0:
			enemy.token_yield -= dt
		if enemy.token_hold > 0.0:
			enemy.token_hold -= dt
			if enemy.token_hold <= 0.0:
				release_attack_token(enemy)
		if enemy.hp <= 0.0:
			_free_attack_token(enemy)
			var def := Data.enemy(enemy.type)
			if def.has("split_spawn_index") and not enemy.split:
				enemy.split = true
				enemy_action.emit("enemy_split", enemy.pos)
				_queue_summons(pending, int(def.split_spawn_index) as EnemyType, enemy.pos, float(def.split_spread))
			enemy.death -= dt
			if def.has("spider") and not def.spider.burst.is_empty() and not enemy.split:
				var clip := SpiderRig.spec_of(def.spider.skin, "death")
				if def.death_time - enemy.death >= float(clip.release) * float(clip.seconds):     # 毒囊爆开的那一刻
					enemy.split = true
					var burst: Dictionary = def.spider.burst
					_add_hazard(burst.fx, enemy.pos, burst.radius, burst.seconds, burst.ailment)
			continue
		enemy.contact -= dt
		var delta := player.pos - enemy.pos
		if enemy.asleep:
			if delta.length() < wake_distance and dungeon.sight(enemy.pos, player.pos, 4.0):
				_wake(enemy)
			else:
				enemy.stride = 0.0
				continue
		if dungeon.layout != null:
			# 直线被岩壁挡住就改走绕行方向；朝向、出手判定仍按真实距离算
			enemy.nav_time -= dt
			if enemy.nav_time <= 0.0:
				enemy.nav_time = 0.2
				enemy.nav_dir = Vector2.ZERO if dungeon.sight(enemy.pos, player.pos, enemy.radius) \
					else dungeon.path_direction(enemy.pos, player.pos)
			if enemy.nav_dir != Vector2.ZERO:
				delta = enemy.nav_dir * maxf(delta.length(), 320.0)
		var angle := delta.angle()
		var distance := delta.length()
		var velocity := Vector2.ZERO
		var boss := enemy.type == EnemyType.BOSS
		var boss_variants := Data.boss_variants()
		var variant := _boss_variant()
		var rage := enemy.hp < enemy.max_hp * 0.5
		if boss and rage and not enemy.raged:
			enemy.raged = true
			enemy_action.emit("boss_rage", enemy.pos)
		if boss:
			enemy.summon -= dt
			if enemy.summon <= 0.0:
				var bvar: Dictionary = boss_variants[variant]
				enemy.summon = float(bvar.summon_rage_cd if rage else bvar.summon_cd)
				_queue_summons(pending, int(bvar.summon_index) as EnemyType, enemy.pos, float(bvar.summon_spread))
				enemy_action.emit("boss_summon", enemy.pos)
				notice.emit(enemy.pos, str(bvar.summon_notice), Color.KHAKI)
		var spider_boss := boss and variant == 1
		var soldier := enemy.ai == "soldier"
		var reaper := enemy.ai == "reaper"
		var colossus := enemy.ai == "colossus"
		var spider := enemy.ai == "spider" or reaper or colossus     # 自己管朝向、走位和伤害
		if enemy.type == EnemyType.CHARGER or (boss and variant == 0):
			velocity = _charge(enemy, angle, boss, rage, dt)
		elif spider_boss:
			# 卵囊母蛛：不放弹幕，只靠近并调整八向朝向；仅当主角正好落在它当前八向扇区（±22.5°）内、
			# 距离合适且冷却就绪时才压身蓄力→朝主角方向俯冲→落地砸击→硬直收势
			if enemy.phase != 0:
				velocity = _charge(enemy, angle, boss, rage, dt, true)
			else:
				enemy.pounce_time -= dt
				var face_dir := enemy.facing
				var to_player := _snap_octant(delta)
				var aligned := distance > 0.01 and face_dir.length() > 0.01 \
					and face_dir.normalized().dot(delta / maxf(distance, 0.01)) > 0.924
				if enemy.pounce_time <= 0.0 and distance <= 300.0 and distance >= 34.0 and aligned \
						and try_acquire_attack_token(enemy, ATTACK_TOKEN_MELEE):
					enemy.phase = 1
					enemy.phase_time = 0.70
					enemy.pounce_stuck = false
					enemy.charge_angle = to_player.angle()
					enemy.facing = to_player.normalized()
					enemy.pounce_time = 2.6 if rage else 3.6
				else:
					velocity = Vector2.from_angle(angle) * enemy.speed * (1.15 if rage else 0.95)
		elif boss:
			velocity = _ranged_boss(enemy, angle, distance, variant, rage, dt)
		elif soldier:
			velocity = _soldier(enemy, delta, dt)
		elif reaper:
			velocity = ReaperAi.step(self, enemy, delta, dt)
		elif colossus:
			velocity = ColossusAi.step(self, enemy, delta, dt)
		elif spider:
			velocity = SpiderAi.step(self, enemy, delta, dt)
		elif enemy.type == EnemyType.CASTER:
			velocity = _keep_range(enemy, angle, distance, 155.0, 235.0, 0.5)
			enemy.age -= dt
			if enemy.age <= 0.0 and enemy.telegraph <= 0.0 \
					and try_acquire_attack_token(enemy, ATTACK_TOKEN_RANGED):
				enemy.telegraph = 0.45
				enemy.age = 1.7
			if enemy.telegraph > 0.0:
				enemy.telegraph -= dt
				if enemy.telegraph <= 0.0:
					spawn_bullet(enemy.pos + Vector2.from_angle(angle) * 14.0,
						angle, 175.0, 4.0, Color.LIGHT_STEEL_BLUE)
					enemy_action.emit("caster_cast", enemy.pos)
					enemy.attack_time = 0.35
					enemy.token_hold = 0.35
		elif enemy.type == EnemyType.WISP:
			enemy.age += dt
			velocity = Vector2.from_angle(angle + 0.85 * sin(enemy.age * 9.0 + enemy.offset)) * enemy.speed
		elif enemy.type == EnemyType.GUARDIAN:
			velocity = Vector2.from_angle(angle) * enemy.speed
		else:
			velocity = Vector2.from_angle(angle + 0.25 * sin(time * 6.0 + enemy.offset)) * enemy.speed
		var steering := 1.0 - minf(enemy.knockback.length() / MAX_KNOCKBACK_SPEED, 0.88)
		var motion := velocity * steering + enemy.impulse + enemy.knockback
		# 小怪之间互相让位：追同一个目标时按视觉体宽保持间距，避免模型叠在一起
		if not boss and not ((soldier or spider) and enemy.phase != 0):
			motion += _separation_push(enemy) * enemy.speed * 1.5
		# 八向移动：蜘蛛与其余敌人一样按 45° 步进取整方向（斜向速度不变）
		var raw_motion := motion
		if not spider:
			motion = _snap_octant(motion)
		if boss and enemy.phase == 2:
			# 扑击阶段：只沿蓄力锁定的方向直线俯冲，不受受击击退/避让侧移影响而中途转向
			motion = Vector2.from_angle(enemy.charge_angle) * (velocity.length() + enemy.impulse.length())
		# 被阻挡物卡住就侧身绕开，别原地磨墙
		var step := motion * dt
		if enemy.avoid_time > 0.0:
			enemy.avoid_time -= dt
			step = enemy.avoid_dir * enemy.speed * 1.15 * dt
		var before := enemy.pos
		var after: Vector2
		var pouncing := (boss and enemy.phase == 2) or (spider and enemy.phase != 0)
		if pouncing and boss:
			after = _pounce_move(enemy, step)
		else:
			after = dungeon.move_circle(enemy.pos, enemy.radius, step)
		if enemy.avoid_time <= 0.0 and motion.length() > 6.0 and not pouncing:
			var wanted: float = (motion * dt).length()
			if after.distance_to(before) < wanted * 0.45 and wanted > 0.05:
				var perp := Vector2(-motion.y, motion.x)
				if perp.length() > 0.01:
					perp = perp.normalized()
					# 两边都探一下，挑一侧走得通的方向绕，别在墙角来回蹭
					var side := Vector2.ZERO
					for sgn: float in [1.0, -1.0]:
						var cand: Vector2 = perp * sgn
						if not dungeon.blocks_circle(enemy.pos + cand * 36.0, enemy.radius):
							side = cand
							break
					if side == Vector2.ZERO:
						side = perp if (enemy.pos + perp * 36.0).distance_to(player.pos) \
							< (enemy.pos - perp * 36.0).distance_to(player.pos) else -perp
					enemy.avoid_dir = side
					enemy.avoid_time = 1.0
		enemy.pos = after
		if not boss:
			enemy.pos = _resolve_enemy_overlap(enemy)
		var pace := motion.length()
		enemy.stride = lerpf(enemy.stride, 1.0 if pace > 8.0 else 0.0, 1.0 - exp(-8.0 * dt))
		enemy.gait += dt * (5.0 + 3.0 * enemy.stride)
		# 八向蜘蛛序列帧时间轴（12fps × 8 帧）：只在走动时推进
		enemy.walk_time += dt * enemy.stride
		if not spider and not ((boss or soldier) and enemy.phase != 0):
			# 朝向带迟滞：未取整的移动方向要偏离当前朝向 30° 以上才换八向行，
			# 避免目标正好压在 45° 分界线上时逐帧在相邻两行之间来回跳（鬼畜）
			# BOSS 在蓄力/俯冲/收势期间朝向由 _charge 锁定，不被击退改写
			# 卵囊母蛛非扑击阶段只看它主动靠近的方向：受击击退/冲量不会把朝向翻成背对主角
			var face_src := raw_motion
			if boss and variant == 1:
				face_src = velocity
			elif soldier:
				# 持械小怪始终面向玩家：击退和停步等冷却时都不会背过身去
				face_src = delta
			if face_src.length() > 1.0:
				var desired := face_src / face_src.length()
				if enemy.facing.length() < 0.1 or enemy.facing.normalized().dot(desired) < 0.866:
					enemy.facing = _snap_octant(desired).normalized()
		enemy.impulse *= exp(-6.0 * dt)
		enemy.knockback *= exp(-KNOCKBACK_DECAY * dt)
		if not soldier and not spider and enemy.contact <= 0.0 and enemy.pos.distance_to(player.pos) < enemy.radius + PLAYER_RADIUS + 1.0:
			if try_acquire_attack_token(enemy, ATTACK_TOKEN_MELEE):
				hurt_player(enemy.damage, "", enemy.pos)
				enemy.contact = 0.85
				enemy.token_hold = 0.35
	for spawn in pending:
		spawn_enemy(int(spawn.z) as EnemyType, Vector2(spawn.x, spawn.y))
	for i in range(enemies.size() - 1, -1, -1):
		if enemies[i].hp <= 0.0 and enemies[i].death <= 0.0:
			enemies.remove_at(i)

## 持械小怪：走近停步 → 前摇锁定方向 → 出手（扇形判定，一次挥砍最多命中一次）→ 收势。
## 参数来自 enemies.json 的 melee；不吃通用接触伤害，玩家贴身时只需要躲挥砍。
func _soldier(enemy: Enemy, delta: Vector2, dt: float) -> Vector2:
	var melee: Dictionary = Data.enemy(enemy.type).melee
	enemy.phase_time -= dt
	match enemy.phase:
		0:
			var near: bool = delta.length() <= melee.reach * 0.85
			if near and enemy.phase_time <= 0.0 and player.hp > 0.0 \
					and try_acquire_attack_token(enemy, ATTACK_TOKEN_MELEE):
				enemy.phase = 1
				enemy.phase_time = melee.windup
				enemy.charge_angle = delta.angle()
				enemy.facing = _snap_octant(delta).normalized()
			elif not near:
				return delta.normalized() * enemy.speed
		1:
			if enemy.phase_time <= 0.0:
				enemy.phase = 2
				enemy.phase_time = melee.strike
				enemy.contact = 0.0
				enemy_action.emit("skeleton_swing", enemy.pos)
		2:
			if enemy.contact <= 0.0 and delta.length() <= melee.reach \
				and absf(angle_difference(enemy.charge_angle, delta.angle())) <= melee.arc * 0.5:
				hurt_player(enemy.damage, "", enemy.pos)
				enemy.contact = melee.strike + 1.0
			if enemy.phase_time <= 0.0:
				enemy.phase = 3
				enemy.phase_time = melee.recover
		3:
			if enemy.phase_time <= 0.0:
				enemy.phase = 0
				enemy.phase_time = melee.cooldown
				release_attack_token(enemy)
	return Vector2.ZERO

func _hurt_radius(enemy: Enemy) -> float:
	# 蜘蛛贴图比碰撞圈大得多，判定跟着视觉走，别让刀尖明明砍到腿却打空
	if ReaperAi.rigged(enemy):                 # 体型比能钻过的岩缝大得多，单独配
		return ReaperAi.spec_of(enemy).hurt_radius
	if dungeon.theme == 1 or enemy.ai == "spider":
		return enemy.radius * (1.9 if enemy.type == EnemyType.BOSS else 1.7)
	return enemy.radius


# 非蛛巢的敌人按八向走，避免斜着贴墙滑得难看
func _snap_octant(v: Vector2) -> Vector2:
	if v.length() < 0.01:
		return v
	var step := PI / 4.0
	return Vector2.from_angle(roundf(v.angle() / step) * step) * v.length()

func _queue_summons(pending: Array[Vector3], type: EnemyType, origin: Vector2, spread: float) -> void:
	for i in 2:
		var position := origin
		for attempt in 12:
			var candidate := origin + Vector2(rng.randf_range(-spread, spread), rng.randf_range(-spread, spread))
			if not dungeon.blocks_circle(candidate, Data.enemy(type).radius):
				position = candidate
				break
		pending.append(Vector3(position.x, position.y, type))


# 扑击撞墙/边缘时的位移：不原地急停，而是把剩余冲势转到墙的切向沿边漂移（滑不动才停）
func _pounce_move(enemy: Enemy, step: Vector2) -> Vector2:
	# 扑击撞到地图边缘/阻挡物就立即停住：不再沿切线滑行漂移，剩余俯冲时间原地收势
	var before := enemy.pos
	if enemy.pounce_stuck:
		return before
	var wanted := step.length()
	if wanted < 0.001:
		return before
	var full := dungeon.move_circle(before, enemy.radius, step)
	# 八向俯冲在斜向撞边时 move_circle 会放行另一个轴（45° 时只剩 70.7% 位移），
	# 按 90% 阈值判定被挡，直接停在原地，避免沿底边/侧边慢慢蹭出去
	if full.distance_to(before) < wanted * 0.90:
		enemy.pounce_stuck = true
		enemy.impulse = Vector2.ZERO
		enemy.knockback = Vector2.ZERO
		return before
	return full

func _boss_slam(enemy: Enemy, rage: bool) -> void:
	# 落地砸击：范围伤害 + 冲击环特效（battlefield 按 slam_time 画扩散环）
	enemy.slam_time = 0.30
	var reach := enemy.radius * 3.3
	if player.pos.distance_to(enemy.pos) < reach:
		hurt_player(enemy.damage * (1.35 if rage else 1.15), "", enemy.pos)
	enemy_action.emit("boss_slam", enemy.pos)
	notice.emit(enemy.pos, "砸击", Color("#f2b06a"))

func _charge(enemy: Enemy, angle: float, boss: bool, rage: bool, dt: float, slam := false) -> Vector2:
	enemy.phase_time -= dt
	match enemy.phase:
		0:
			if enemy.phase_time <= 0.0 and try_acquire_attack_token(enemy, ATTACK_TOKEN_MELEE):
				enemy.phase = 1
				enemy.phase_time = 0.65 if boss else 0.60
				enemy.charge_angle = angle
				enemy_action.emit("charger_windup", enemy.pos)
			var factor := (1.45 if rage else 1.0) if boss else 0.6
			return Vector2.from_angle(angle) * enemy.speed * factor
		1:
			# 小怪实时锁定；BOSS 方向在扑击触发瞬间就已对准主角并锁定，蓄力/俯冲/收势期间不再修改
			if not boss:
				enemy.charge_angle = angle
			if enemy.phase_time <= 0.0:
				enemy.phase = 2
				enemy.phase_time = 0.50 if boss else 0.42
				enemy.pounce_stuck = false
				var speed := (430.0 * (1.45 if rage else 1.0)) if boss else 400.0
				enemy.impulse = Vector2.from_angle(enemy.charge_angle) * speed
				enemy_action.emit("charger_dash", enemy.pos)
		2:
			# BOSS 扑击期间持续沿锁定方向俯冲（不是只靠一次衰减冲量原地抖一下）
			if boss:
				if enemy.phase_time <= 0.0:
					enemy.phase = 3
					enemy.phase_time = 0.75 if slam else 0.55
					if slam:
						_boss_slam(enemy, rage)
				else:
					return Vector2.from_angle(enemy.charge_angle) * (360.0 * (1.25 if rage else 1.0))
			elif enemy.phase_time <= 0.0:
				enemy.phase = 3
				enemy.phase_time = 0.90
		3:
			if enemy.phase_time <= 0.0:
				enemy.phase = 0
				enemy.phase_time = (1.1 if rage else 1.7) if boss else 1.4
				release_attack_token(enemy)
	return Vector2.ZERO

func _keep_range(enemy: Enemy, angle: float, distance: float, near: float, far: float,
		strafe: float) -> Vector2:
	if distance < near:
		return Vector2.from_angle(angle + PI) * enemy.speed
	if distance > far:
		return Vector2.from_angle(angle) * enemy.speed
	return Vector2.from_angle(angle + PI / 2.0) * enemy.speed * strafe

func _ranged_boss(enemy: Enemy, angle: float, distance: float, variant: int, rage: bool,
		dt: float) -> Vector2:
	var velocity := _keep_range(enemy, angle, distance, 120.0, 210.0, 0.6)
	if variant == 2:
		velocity = Vector2.from_angle(angle) * enemy.speed * (1.0 if distance > 240.0 else 0.4)
		enemy.teleport -= dt
		if enemy.teleport <= 0.0:
			enemy.teleport = 2.6 if rage else 4.0
			for attempt in 60:
				var candidate := _random_spot()
				if candidate.distance_to(player.pos) >= 170.0 and not dungeon.blocks_circle(candidate, enemy.radius):
					enemy.pos = candidate
					enemy_action.emit("boss_teleport", enemy.pos)
					break
	enemy.shoot -= dt
	if enemy.shoot <= 0.0 and try_acquire_attack_token(enemy, ATTACK_TOKEN_RANGED):
		enemy.attack_time = 0.5
		enemy.token_hold = 0.5
		var spider := variant == 1
		enemy.shoot = (1.7 if rage else 2.5) if spider else (1.8 if rage else 2.7)
		var count := (14 if rage else 10) if spider else 12
		var offset := rng.randf_range(0.0, TAU)
		enemy_action.emit("boss_volley", enemy.pos)
		for i in count:
			spawn_bullet(enemy.pos, offset + TAU * i / count, 145.0 if spider else 150.0,
				4.0, Color.MEDIUM_ORCHID if spider else Color.PALE_TURQUOISE)
	return velocity
