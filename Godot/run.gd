extends RefCounted

signal notice(position: Vector2, message: String, color: Color)
signal enemy_hit(enemy: Enemy, position: Vector2, direction: Vector2, armored: bool)
signal fixture_hit(fixture: RefCounted, direction: Vector2)     ## 场景摆件挨了一下；fixture.broken 说明碎没碎
signal material_hit(target: RefCounted, position: Vector2, direction: Vector2, material_id: String, apply_hit_stop: bool)
signal branch_awakened(branch: int)
signal hero_action(action_id: String, phantom: bool)
signal enemy_action(action_id: String, position: Vector2)

const Dungeon = preload("res://dungeon.gd")
const Data = preload("res://data_registry.gd")
const Meta = preload("res://meta.gd")
const PLAYER_RADIUS := 13.0
const DT := 1.0 / 60.0
const MAX_KNOCKBACK_SPEED := 125.0
const KNOCKBACK_DECAY := 14.0
const DASH_SPEED := 440.0
const DASH_DURATION := 0.16
const DASH_COOLDOWN := 2.0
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
# 满蓄剑气在释放动画 f7（t=0.233s，刀尖速度峰值帧）出手：0.2333 / CHARGED_SWING_DURATION(0.52) ≈ 0.4487
const WAVE_RELEASE_PROGRESS := 0.4487
# 剑气刀弧分段数，必须与 battlefield.gd 的 WAVE_ARC_STEPS 一致（绘制与判定共用几何）
const WAVE_ARC_STEPS := 12
## 手机端靠近商品后攻击键变为「购买」按钮；判定半径与地面商品图标大小匹配
const SHOP_BUY_RADIUS := 46.0
# 满蓄放出的居合斩沿用 v1.67 的独立判定时长（不跟随普攻第三式 2.03 秒的完整收招节奏）
const CHARGED_SWING_DURATION := 0.52
# 攻击动作期间受击：不切受击动画，改用主角白色闪烁提示（时长与普通受击动画相当）
const HIT_FLASH_DURATION := 0.36

enum Mode { TITLE, PLAY, PAUSE, REWARD, BRANCH, OVER, WIN, EVENT, META }
enum EnemyType { WISP, CHARGER, CASTER, BOSS, CORPSE, SPLITTER, GUARDIAN, MINI, SKELETON, SPIDER_BASIC, SPIDER_SILK, SPIDER_ROCK, SPIDER_FIRE, SPIDER_VENOM }
enum Pickup { TREASURE = -4, GATE = -3, CHEST = -2, REST = -1 }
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

class Player:
	var pos := Dungeon.START
	var aim := -PI / 2.0
	var hp := 3.0
	var max_hp := 3.0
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
	var attack_speed := 1.0
	var wave_width := 1.0
	var charging := false
	var charge_time := 0.0
	# 这次蓄力前踏已经推进了多少判定位移（世界像素）；每次起手清零，蓄力期间单调追到 CHARGE_LUNGE_OFFSETS[朝向]
	var charge_lunge := Vector2.ZERO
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
	var blink := 0.0
	var blink_dir := Vector2.DOWN
	var blink_trail: Array[Vector2] = []
	var afterimage_time := 0.0
	var afterimage_pos := Vector2.ZERO
	var input_lock := 0.0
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
			"facing": [facing.x, facing.y],
			"gait": gait,
			"stride": stride,
			"walk_time": walk_time,
			"hurt": hurt,
			"blocks": blocks,
			"block_time": block_time,
			"guard_broken": guard_broken,
			"attack_time": attack_time,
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
var waves: Array[Shot] = []
var rng := RandomNumberGenerator.new()
var buy_target := Vector2(-1.0, -1.0)
var mode := Mode.TITLE
var offers: Array[int] = []
var selected := 0
var branch_pick := 0
var kills := 0
var combo := 0
var combo_time := 0.0
var time := 0.0
var hurt_slowdown := 0.0
# 隐身烟雾特效计时（秒，从下砸瞬间开始；独立于角色动作，烟雾在动作结束后继续弥漫并淡出）
var smoke_fx_time := -1.0
var smoke_fx_pos := Vector2.ZERO
var smoke_fx_dir := Vector2.RIGHT
var knockback_scale := 1.0
var banner := ""
var banner_time := 0.0
var room_revision := 0
var movement_delta := Vector2.ZERO
var meta := Meta.new()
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
	# 局外「坚盾」：每条命开局多一格血；其他局内属性一律从 Lv.1 初始值开始
	fresh.max_hp = 3.0 + meta.level_of("G2")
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
		"version": 1,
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
		"combo": combo,
		"combo_time": combo_time,
		"time": time,
		"hurt_slowdown": hurt_slowdown,
		"knockback_scale": knockback_scale,
		"banner": banner,
		"banner_time": banner_time,
		"room_revision": room_revision,
		"event_index": event_index,
		"event_pick": event_pick,
		"ember_gained": ember_gained,
		"ember_kept": ember_kept,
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
				waves.append(Shot.from_save_dict(raw_w, enemies, egg_list))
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
	combo = maxi(0, int(data.get("combo", 0)))
	combo_time = maxf(0.0, float(data.get("combo_time", 0.0)))
	time = maxf(0.0, float(data.get("time", 0.0)))
	hurt_slowdown = maxf(0.0, float(data.get("hurt_slowdown", 0.0)))
	knockback_scale = maxf(0.0, float(data.get("knockback_scale", knockback_scale)))
	banner = str(data.get("banner", ""))
	banner_time = maxf(0.0, float(data.get("banner_time", 0.0)))
	room_revision = int(data.get("room_revision", room_revision + 1)) + 1
	event_index = int(data.get("event_index", -1))
	event_pick = int(data.get("event_pick", 0))
	ember_gained = maxi(0, int(data.get("ember_gained", 0)))
	ember_kept = maxi(0, int(data.get("ember_kept", 0)))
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
	combo = 0
	combo_time = 0.0
	time = 0.0
	event_index = -1
	event_pick = 0
	ember_gained = 0
	ember_kept = 0
	_crash_save_timer = 0.0
	mode = Mode.PLAY
	_start_floor(0)

func quit_active_run(keep_rewards := true) -> void:
	# 主动退出：清掉崩溃续玩快照；PC 主动关窗等默认按阵亡规则结算余烬，中途主动放弃传 keep_rewards=false 不保留本局奖励
	meta.clear_crash_run()
	ember_kept = meta.settle(ember_gained, false, dungeon.depth + 1, kills) if keep_rewards else 0
	player = _new_fresh_player()
	enemies.clear()
	bullets.clear()
	hazards.clear()
	waves.clear()
	swing = Swing.new()
	offers.clear()
	_crash_save_timer = 0.0
	mode = Mode.TITLE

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
	meta.clear_crash_run()
	ember_kept = meta.settle(saved_ember, false, depth_reached, saved_kills)
	player = _new_fresh_player()

func end_run(keep_rewards := true) -> void:
	if mode != Mode.PAUSE:
		return
	quit_active_run(keep_rewards)

func _start_floor(depth: int) -> void:
	# 血脉觉醒后不再生成血脉奇遇房
	dungeon.generate(depth, rng, player.branch == 0)
	_enter_room(0, dungeon.start_position())
	_set_banner("第 %d 层 · %s" % [depth + 1, Data.theme_name(dungeon.theme)], 2.6)
	save_crash_snapshot()

func next_floor() -> void:
	var settle_cfg := Data.meta_settle()
	if dungeon.depth + 1 >= dungeon.floor_count():
		ember_gained += int(settle_cfg.win_ember) + meta.take_daily_win_bonus()
		meta.clear_crash_run()
		ember_kept = meta.settle(ember_gained, true, dungeon.depth + 1, kills)
		mode = Mode.WIN
		return
	ember_gained += int(settle_cfg.floor_ember)
	player.coins += 6
	player.hp = minf(player.max_hp, player.hp + 1.0)
	_start_floor(dungeon.depth + 1)

func tick(dt: float, movement: Vector2, aim_point: Vector2, attack: bool,
		confirm: bool, buy: bool, pause: bool, restart: bool, choice: int,
		dash_pressed := false, dash_held := false, charge_held := false,
		treasure_pressed := false) -> void:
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
			if choice != 0:
				branch_pick = 0 if choice < 0 else 1
			if confirm:
				_take_branch(branch_pick + 1)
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
	combo_time = maxf(0.0, combo_time - dt)
	if combo_time == 0.0:
		combo = 0
	if hurt_slowdown > 0.0:
		hurt_slowdown -= dt
		dt *= 0.28
	phantom_clock += dt
	banner_time = maxf(0.0, banner_time - dt)
	if player.hp <= 0.0:
		if player.death_time == 0.0:
			hero_action.emit("hero_death", false)
		player.death_time += dt
		if player.death_time > 1.1:
			# 死亡结束本局：只结算局外余烬与战绩，清掉崩溃恢复快照，下次进副本从 Lv.1 重新开始
			meta.clear_crash_run()
			ember_kept = meta.settle(ember_gained, false, dungeon.depth + 1, kills)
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
		# 隐身烟雾动作时间轴：只播到 f13（0.4333 秒）下砸瞬间，立刻触发 5 秒隐身 + 无敌并结束动作；
		# 下砸后不再有收招硬直，同一帧就能移动 / 出刀 / 闪避 / 蓄力。
		if player.smoke_time >= 0.0:
			player.smoke_time += dt
			if player.smoke_time >= smoke_impact_time() - 0.0001:
				_trigger_smoke_impact()
				player.smoke_time = -1.0
		# 闪避后 0.26 秒无敌里没挨打，算一次漂亮的闪避，涨一点龙息
		if player.dodge_check > 0.0:
			player.dodge_check -= dt
			if player.dodge_check <= 0.0:
				add_breath(1.0, 0.0)
		player.hurt = maxf(0.0, player.hurt - 3.0 * dt)
		player.hit_flash = maxf(0.0, player.hit_flash - dt / HIT_FLASH_DURATION)
		player.cooldown = maxf(0.0, player.cooldown - dt)
		player.dash_cooldown = maxf(0.0, player.dash_cooldown - dt)
		var was_dashing := player.dash_time > 0.0
		player.dash_time = maxf(0.0, player.dash_time - dt)
		# 蓄力：按住时站定不动（不能移动、方向在起手时锁定）；满 1.0 秒后松手放出加宽剑气，按住太久则自动放出
		var demon_ready: bool = player.branch != BRANCH_DEMON \
			or (player.buff_cd <= 0.0 and player.buff_time <= 0.0)
		var can_charge: bool = player.level >= Data.move(Data.move_index("wave")).level and not swing.active \
			and player.cooldown <= 0.0 and player.dash_time <= 0.0 and demon_ready and player.smoke_time < 0.0
		if charge_held and can_charge:
			if not player.charging:
				player.charge_lunge = Vector2.ZERO
				# 起手这一帧按当前瞄准定住方向，之后蓄力期间不再改朝向
				player.aim = (aim_point - player.pos).angle()
				hero_action.emit("charge_start", false)
			var prev_charge_time := player.charge_time
			player.charging = true
			player.charge_time = minf(player.charge_time + dt * player.charge_speed, CHARGE_OVERHOLD)
			if player.branch != BRANCH_DEMON and prev_charge_time < CHARGE_TIME and player.charge_time >= CHARGE_TIME:
				hero_action.emit("charge_ready", false)
			if player.branch == BRANCH_DEMON and player.charge_time >= CHARGE_TIME:
				# 魔族：蓄满吃血怒，不放剑气
				player.charging = false
				player.charge_time = 0.0
				_start_demon_rage()
			elif player.charge_time >= CHARGE_OVERHOLD:
				player.charging = false
				player.charge_time = 0.0
				start_swing(Data.move_index("wave"))
				swing.charged = true
		else:
			if player.charging and player.charge_time >= CHARGE_TIME and player.branch != BRANCH_DEMON:
				# 蓄满后松手就放；一直按着则在超时后自动放出
				player.charging = false
				player.charge_time = 0.0
				start_swing(Data.move_index("wave"))
				swing.charged = true
			elif player.charging:
				player.charging = false
				player.charge_time = 0.0
		# 血怒的 30 秒 CD 从蓄力键松开那一刻开始算
		if player.branch == BRANCH_DEMON and player.charge_was_held and not charge_held \
				and player.buff_time > 0.0 and player.buff_cd <= 0.0:
			player.buff_cd = 30.0
		player.charge_was_held = charge_held
		if player.charging:
			attack = false
		if dash_pressed and player.dash_cooldown <= 0.0 and player.smoke_time < 0.0:
			_start_dash(movement)
		player.sprinting = dash_held and player.dash_time <= 0.0 and not player.charging and player.smoke_time < 0.0
		var before_movement := player.pos
		if was_dashing and player.dash_time <= 0.0:
			_on_dash_end()
		player.afterimage_time = maxf(0.0, player.afterimage_time - dt)
		if player.blink > 0.0:
			player.blink = maxf(0.0, player.blink - dt)
			if player.blink <= 0.0:
				_blink_strike()
		if player.buff_time > 0.0:
			player.buff_time = maxf(0.0, player.buff_time - dt)
			player.hp = maxf(0.12, player.hp - 0.055 * dt)
		player.buff_cd = maxf(0.0, player.buff_cd - dt)
		player.slash_time = maxf(0.0, player.slash_time - dt)
		if player.dash_time > 0.0:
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
		movement_delta = player.pos - before_movement
		# 蓄力时锁定方向：起手按住蓄力键那一刻的朝向就是这一刀的方向，蓄力期间转鼠标/划屏都不再改朝向
		if not player.charging:
			player.aim = (aim_point - player.pos).angle()
		_update_charge_lunge()
		if attack and not swing.active and player.cooldown <= 0.0 and player.dash_time <= 0.0 and player.smoke_time < 0.0:
			if time - player.last_attack > 1.15 or move_data(player.next_move).level > player.level:
				player.next_move = 0
			start_swing(player.next_move)
	_update_ailments(dt)
	update_swing(dt)
	_update_phantom(dt)
	update_enemies(dt)
	_update_bullets(dt)
	_update_hazards(dt)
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
		if not dungeon.has_boss() and room.kind in [Dungeon.Kind.START, Dungeon.Kind.FIGHT]:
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
	dungeon.enter(index)
	enemies.clear()
	bullets.clear()
	hazards.clear()
	waves.clear()
	swing.active = false
	swing.hits.clear()
	hurt_slowdown = 0.0
	player.pos = spawn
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
	# 血脉觉醒后，本层里还没进过的奇遇房改回普通战斗房
	if room.kind == Dungeon.Kind.EVENT and player.branch != 0:
		room.kind = Dungeon.Kind.FIGHT
	match room.kind:
		Dungeon.Kind.START, Dungeon.Kind.FIGHT:
			var cavern := _cavern()
			for type in _pick_spawns(_spawn_budget(index)):
				var spawned := spawn_enemy(type, _spawn_position(player.pos, 170.0))
				spawned.asleep = not cavern.is_empty()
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
			boss.damage = 1.0
			boss.contact = 0.0
			boss.phase_time = 1.8
			_set_banner(boss.display_name if not boss.display_name.is_empty() else "守卫房间", 2.2)
		Dungeon.Kind.TREASURE:
			_add_pickup(Pickup.CHEST, dungeon.center())
			_set_banner("宝箱", 1.6)
		Dungeon.Kind.SHOP:
			var pool := _item_pool()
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
			_set_banner("行商", 1.6)
		Dungeon.Kind.REST:
			_add_pickup(Pickup.REST, dungeon.center())
			_set_banner("刀冢 · 休整", 1.6)
		Dungeon.Kind.EVENT:
			_start_event()
	# 进门就给一小段无敌，避免刚落地就被贴脸
	player.invulnerable = maxf(player.invulnerable, 0.85)

## 这间房有几个刷怪名额：主题写了 spawn_budget [最少, 最多] 就越靠近 Boss 房越多，再上下浮动一点；没写的按层数
func _spawn_budget(index: int) -> float:
	var span := Data.theme_spawn_budget(dungeon.theme)
	if span == Vector2.ZERO:
		return 3 + dungeon.depth + rng.randi_range(0, 1)
	var sway := rng.randf_range(-1.0, 1.0)
	return clampf(roundf(lerpf(span.x, span.y, dungeon.boss_nearness(index)) + sway), span.x, span.y)

## 按名额抽这间房的怪：主题有自己的刷怪表就按权重抽，抽到的扣掉它占的名额（spawn_cost），直到剩下的谁也放不进；
## 没有刷怪表的从公共怪物池抽，一只占一个名额
func _pick_spawns(budget: float) -> Array[EnemyType]:
	var out: Array[EnemyType] = []
	var table := Data.theme_spawns(dungeon.theme)
	if table.is_empty():
		var pool := Data.spawn_pool()
		var size: int = mini(pool.size(), [4, 5, 8, 9, 11][mini(dungeon.depth, 4)])
		for i in int(budget):
			out.append(pool[rng.randi_range(0, size - 1)] as EnemyType)
		return out
	var room_for := maxf(1.0, budget / maxf(Data.theme_spawn_budget(dungeon.theme).x, 1.0))   # max 是名额最少时的上限，名额多了按比例放宽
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
		if id == "frost_talisman" and player.branch != BRANCH_DRAGON:
			continue
		if id == "blood_rage_charm" and player.branch != BRANCH_DEMON:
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
	return dungeon.depth % variants.size()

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

func _spawn_position(avoid: Vector2, distance: float) -> Vector2:
	for i in 120:
		var candidate := _random_spot()
		if _clear_spawn(candidate, avoid, distance):
			return candidate
	for y in range(2, dungeon.size.y - 2):
		for x in range(2, dungeon.size.x - 2):
			var candidate := Dungeon.ORIGIN + Vector2(x + 0.5, y + 0.5) * Dungeon.TILE_SIZE
			if _clear_spawn(candidate, avoid, distance):
				return candidate
	return dungeon.center()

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
				player.hp = minf(player.max_hp, player.hp + 1.0)
				notice.emit(player.pos, "回复 1 点生命", Color.PALE_GREEN)
				pickups.remove_at(i)
				save_crash_snapshot()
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
					if player.coins >= pickup.price:
						player.coins -= pickup.price
						apply_item(item)
						pickups.remove_at(i)
						save_crash_snapshot()
						notice.emit(pickup.pos, "%s 已装备" % Data.item(item).name, Color.PALE_GREEN)
					else:
						notice.emit(pickup.pos, "金币不足", Color("#d97683"))
					return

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

func treasure_cooldown_total(id: String) -> float:
	return float(Data.treasure_by_id(id).cooldown)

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
	var fwd := Vector2.from_angle(player.smoke_angle)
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
		var cap: float = mod.get("cap", 10.0)
		player.max_hp = minf(cap, player.max_hp + value)
		player.hp = player.max_hp
		return
	match stat:
		"lifesteal": player.lifesteal += value
		"reach": player.reach += value
		"damage": player.damage += value
		"crit": player.crit += value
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
		if int(pickup.item) < 0 and int(pickup.item) != Pickup.TREASURE:
			continue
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
	var center: float = phantom_swing.angle + deg_to_rad(arc_offset)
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


func _spawn_phantom_wave(snap: Dictionary, origin: Vector2) -> void:
	var angle: float = float(snap.angle)
	var charged: bool = bool(snap.charged)
	var color: Color = snap.wave_color
	var branch: int = int(snap.branch)
	var wave_move: int = Data.move_index("wave")
	var is_finisher: bool = phantom_swing.move == wave_move and branch != BRANCH_DEMON and not phantom_swing.boost
	if is_finisher:
		var width: float = float(snap.wave_width) * (CHARGE_WIDTH if charged else 1.0)
		var base_width := width
		if bool(snap.dragon_dual):
			width = base_width * 1.2
		var dmg: float = float(Data.move(wave_move).damage) * float(snap.damage_mult) * (CHARGE_DAMAGE if charged else 1.15) * PHANTOM_DAMAGE_SCALE
		if rng.randf() < float(snap.crit):
			dmg *= 2.0
		var wave := _make_shot(origin + Vector2.from_angle(angle) * 28.0, angle, 580.0, dmg, color, 1.15)
		wave.width = width
		wave.charged = charged
		wave.pierce = branch == BRANCH_DRAGON
		waves.append(wave)
		if bool(snap.dragon_dual):
			var second := _make_shot(origin + Vector2.from_angle(angle) * 72.0, angle, 600.0, dmg * 0.92, color, 1.15)
			second.width = base_width
			second.charged = charged
			second.pierce = true
			waves.append(second)
	else:
		var move: Dictionary = move_data(phantom_swing.move)
		var width_factor := 0.55 if phantom_swing.move == 0 else 0.75
		var damage_factor := 0.50 if phantom_swing.move == 0 else 0.60
		var wave := _make_shot(origin + Vector2.from_angle(angle) * 28.0, angle, 540.0,
			float(move.damage) * float(snap.damage_mult) * damage_factor * PHANTOM_DAMAGE_SCALE, color, 1.15)
		wave.width = float(snap.wave_width) * width_factor
		wave.charged = false
		wave.pierce = true
		waves.append(wave)
	hero_action.emit("wave_cast", true)
	if phantom_debug_log:
		print("PHANTOM_WAVE move=%d charged=%s t=%.3f" % [phantom_swing.move, str(charged), time])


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
		if _segment_distance(enemy.pos, path_from, to) <= _hurt_radius(enemy) + 18.0:
			_phantom_dealing_damage = true
			damage_enemy(enemy, phantom_dmg, path_dir * 70.0, false, false)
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
			if not _in_phantom_swing(origin, enemy.pos, _hurt_radius(enemy), reach, half_arc, arc_offset):
				continue
			phantom_swing.hits.append(enemy)
			var crit := rng.randf() < float(snap.crit)
			var damage: float = float(move.damage) * float(snap.damage_mult) * PHANTOM_DAMAGE_SCALE * (2.0 if crit else 1.0)
			_phantom_dealing_damage = true
			damage_enemy(enemy, damage, origin.direction_to(enemy.pos) * float(move.push), crit, true)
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
	var release_at: float = WAVE_RELEASE_PROGRESS if phantom_swing.charged else float(move.wave_release)
	var wave_finisher: bool = phantom_swing.move == Data.move_index("wave") and int(snap.branch) != BRANCH_DEMON and not phantom_swing.boost
	var dragon: bool = int(snap.branch) == BRANCH_DRAGON
	if not phantom_swing.fired and _phantom_last_progress <= release_at and prog > release_at and (wave_finisher or dragon):
		phantom_swing.fired = true
		_spawn_phantom_wave(snap, origin)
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
			swing.angle = (pursuit_target.pos - player.pos).angle()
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
		if absf(angle_difference(swing.angle, offset.angle())) > half_arc:
			continue
		var gap: float = dist - _hurt_radius(enemy)
		if gap < best_gap:
			best_gap = gap
			best = enemy
	return best


func _in_swing(position: Vector2, radius: float, reach: float, half_arc: float, arc_offset := 0.0) -> bool:
	var offset := position - player.pos
	var center: float = swing.angle + deg_to_rad(arc_offset)
	return offset.length_squared() <= pow(reach + radius, 2) and \
		absf(angle_difference(center, offset.angle())) <= half_arc + 0.12

func update_swing(dt: float) -> void:
	if not swing.active:
		return
	var wave_move: int = Data.move_index("wave")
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
			if enemy.hp <= 0.0 or enemy in swing.hits \
					or not _in_swing(enemy.pos, _hurt_radius(enemy), reach, half_arc, arc_offset):
				continue
			swing.hits.append(enemy)
			var crit := rng.randf() < player.crit
			var damage: float = move.damage * _damage_multiplier() * (2.0 if crit else 1.0)
			damage_enemy(enemy, damage, player.pos.direction_to(enemy.pos) * move.push, crit, true)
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
			swing.angle = (pursuit_target.pos - player.pos).angle()
			player.aim = swing.angle
			player.move_dir = Vector2.from_angle(swing.angle)
	elif progress < 0.55:
		# 满蓄放出的剑气（居合斩）不再顺着面向往前滑步：取消释放剑气时的前踏步，人留在蓄满前踏后的位置原地出手
		var in_place_wave: bool = swing.move == wave_move and swing.charged
		if not in_place_wave:
			var step: float = move.lunge * sin(PI * progress / 0.55) * dt
			player.pos = dungeon.move_circle(player.pos, PLAYER_RADIUS, Vector2.from_angle(swing.angle) * step)
	var dragon: bool = player.branch == BRANCH_DRAGON
	# 魔族普攻不放剑气；龙族保留全普攻剑气，凡刃保留第三下剑气
	var wave_finisher: bool = swing.move == wave_move and player.branch != BRANCH_DEMON and not swing.boost
	# 满蓄居合斩沿用旧进度；普攻大劈缩短后摇后按自身动画帧位（f18 下劈起始）发剑气
	var release_at: float = WAVE_RELEASE_PROGRESS if swing.charged else float(move.wave_release)
	if not swing.fired and progress > release_at and (wave_finisher or dragon):
		swing.fired = true
		hero_action.emit("wave_cast", false)
		var angle := swing.angle
		if wave_finisher:
			# 第三下「剑气·大劈」：保持原尺寸（龙族全普攻带剑气，但最后一下不再额外放大）
			var width: float = player.wave_width * (CHARGE_WIDTH if swing.charged else 1.0)
			var base_width := width
			var dragon_dual: bool = dragon and player.level >= 15 \
				and meta.level_of("D4") > 0
			if dragon_dual:
				# 十五级后（需局外「双流」）是两道：贴近人物那道更宽，后面一道窄一点、拉开距离
				width = base_width * 1.2
			var damage: float = Data.move(wave_move).damage * _damage_multiplier() * (CHARGE_DAMAGE if swing.charged else 1.15)
			if rng.randf() < player.crit:
				damage *= 2.0
			var wave := _make_shot(player.pos + Vector2.from_angle(angle) * 28.0,
				angle, 580.0, damage, wave_color(), 1.15)
			wave.width = width
			wave.charged = swing.charged
			# 龙族的剑气连墙都能穿过去
			wave.pierce = dragon
			waves.append(wave)
			if dragon_dual:
				# 十五级后每一发后面都跟一发更宽的
				var second := _make_shot(player.pos + Vector2.from_angle(angle) * 72.0,
					angle, 600.0, damage * 0.92, wave.color, 1.15)
				second.width = base_width
				second.charged = swing.charged
				second.pierce = true
				waves.append(second)
		else:
			# 龙族所有普攻都带剑气：前两式按各自规格放出小剑气
			var width_factor := 0.55 if swing.move == 0 else 0.75
			var damage_factor := 0.50 if swing.move == 0 else 0.60
			var wave := _make_shot(player.pos + Vector2.from_angle(angle) * 28.0,
				angle, 540.0, move.damage * _damage_multiplier() * damage_factor, wave_color(), 1.15)
			wave.width = player.wave_width * width_factor
			wave.charged = false
			wave.pierce = true
			waves.append(wave)
	if progress >= 1.0:
		swing.active = false
		pursuit_target = null

func _damage_egg(egg: Dungeon.Egg, direction := Vector2.RIGHT) -> void:
	egg.hp -= 1
	egg.flash = 0.16
	var axis := direction if not direction.is_zero_approx() else Vector2.RIGHT
	var impact_pos := egg.pos - axis * egg.radius * 0.65 + Vector2.UP * egg.radius * 0.25
	material_hit.emit(egg, impact_pos, axis, Data.theme_egg_material(dungeon.theme), false)
	if egg.hp <= 0:
		egg.broken = true
		egg.break_time = 0.5
		add_breath(0.0, 1.0)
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
		material_hit.emit(f, f.pos - direction * f.radius * 0.5 + Vector2.UP * f.radius * 0.4, direction, str(f.spec.material), false)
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

func _start_demon_rage() -> void:
	player.buff_max = (20.0 + (3.0 if meta.level_of("M2") > 0 else 0.0)) \
		* (1.0 + player.rage_duration_bonus)
	player.buff_time = player.buff_max
	player.rage_kills = 0
	hero_action.emit("rage_start", false)
	notice.emit(player.pos, "血怒", Color(1.0, 0.42, 0.36))
	_set_banner("血怒 · 攻速 +50%", 1.8)

func _on_dash_end() -> void:
	var canceled_attack := player.dash_cancel
	player.dash_cancel = false
	if player.branch == BRANCH_DRAGON:
		# 龙族：闪避收尾甩剑气要靠局外「御风」解锁；用来取消出招/蓄力的闪避不再自动甩剑气，保证取消后能正常移动
		if meta.level_of("D3") > 0 and not canceled_attack:
			player.aim = player.dash_dir.angle()
			start_swing(Data.move_index("wave"))
			swing.charged = true
	elif player.branch == BRANCH_DEMON:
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
	player.pos = _move_player(player.blink_dir * reach)
	player.move_dir = player.blink_dir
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
		if _segment_distance(enemy.pos, path_from, to) <= _hurt_radius(enemy) + 18.0:
			var was_alive: bool = enemy.hp > 0.0
			damage_enemy(enemy, 30.0 * _damage_multiplier(), path_dir * 70.0, false)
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
		add_breath(0.0, 3.0 * killed)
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
		direction = Vector2.from_angle(player.aim)
	player.dash_dir = direction.normalized()
	player.move_dir = player.dash_dir
	player.dash_origin = player.pos
	player.dash_time = DASH_DURATION
	player.dash_cooldown = DASH_COOLDOWN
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
	return player.damage * (1.0 + 0.04 * clampi(combo - 1, 0, 10))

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
				hurt_player(bullet.damage)
			elif bullet.damage > 0.0:
				hurt_player(bullet.damage, attack.ailment)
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


func _wave_polygon(metrics: Dictionary) -> PackedVector2Array:
	# 新月形刀弧的闭合轮廓：外弧半径 R、内弧 R - 厚度×收尖系数，和主刀弧的可见范围一致
	var outer := PackedVector2Array()
	var inner := PackedVector2Array()
	var angle: float = metrics.angle
	var radius: float = metrics.radius
	var span: float = metrics.span
	var thickness: float = metrics.thickness
	var center: Vector2 = metrics.center
	for i in range(WAVE_ARC_STEPS + 1):
		var k := float(i) / float(WAVE_ARC_STEPS)
		var theta := -span + 2.0 * span * k
		var taper := sin(PI * k)
		var axis := Vector2.from_angle(angle + theta)
		outer.append(center + axis * radius)
		inner.append(center + axis * (radius - thickness * taper))
	var poly := PackedVector2Array()
	poly.append_array(outer)
	for i in range(WAVE_ARC_STEPS - 1, 0, -1):
		poly.append(inner[i])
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


func _wave_sweep_polygons(wave: Shot, from_pos: Vector2) -> Array[PackedVector2Array]:
	# 剑气一帧要飞 7~10 像素，按轨迹每 4 像素采样一次，避免薄刀弧从目标身上“跳过去”
	var polys: Array[PackedVector2Array] = []
	var travel := from_pos.distance_to(wave.pos)
	var samples := clampi(ceili(travel / 4.0), 1, 8)
	for s in range(0, samples + 1):
		var sample_pos := from_pos.lerp(wave.pos, float(s) / float(samples))
		var metrics := _wave_metrics(wave, sample_pos)
		if not metrics.is_empty():
			polys.append(_wave_polygon(metrics))
	return polys


func update_waves(dt: float) -> void:
	for i in range(waves.size() - 1, -1, -1):
		var wave := waves[i]
		var heading := wave.velocity.normalized()
		var prev_pos := wave.pos
		# 剑气出手最快，随后边飞边散，收尾时几乎悬停再消失。
		wave.velocity = wave.velocity.move_toward(heading * 420.0, 480.0 * dt)
		if not _step_shot(wave, dt):
			if wave.life > 0.0 and not wave.pierce and dungeon.solid(dungeon.cell_at(wave.pos)):
				material_hit.emit(wave, wave.pos, -heading, Data.theme_wall_material(dungeon.theme), false)
			waves.remove_at(i)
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
			var hurt_radius := _hurt_radius(enemy)
			var touched := false
			for poly in sweep:
				if _arc_polygon_touches_circle(poly, enemy.pos, hurt_radius):
					touched = true
					break
			if not touched:
				continue
			wave.hits.append(enemy)
			var allow_stop: bool = not wave.hit_stopped
			wave.hit_stopped = true
			damage_enemy(enemy, wave.damage, wave.velocity * 0.35, false, not wave.charged, allow_stop)
			if wave.charged and not wave.breath_done and wave.hits.size() >= 3:
				wave.breath_done = true
				add_breath(2.0, 0.0)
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
		_strike_fixtures(func(at: Vector2, radius: float) -> bool:
			for poly in sweep:
				if _arc_polygon_touches_circle(poly, at, radius):
					return true
			return false, wave.fixture_hits, wave.pos - heading * 60.0)


func hurt_player(damage: float, ailment := "") -> void:
	if player.invulnerable > 0.0 or player.stealth_time > 0.0 or player.hp <= 0.0:
		return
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

## 这一下是不是打在正面的硬壳上（enemies.json 的 front）。direction 是攻击前进的方向
func _hits_front(enemy: Enemy, direction: Vector2) -> bool:
	var def := Data.enemy(enemy.type)
	if not def.has("front") or direction.is_zero_approx():
		return false
	if enemy.guard_broken or (def.front.open_on_attack and enemy.phase != 0):   # 破防了，或者出手时盾挪开了
		return false
	return absf(enemy.facing.angle_to(-direction)) <= float(def.front.arc) * 0.5


func damage_enemy(enemy: Enemy, damage: float, push: Vector2, crit: bool, basic_hit := false,
		apply_hit_stop := true) -> void:
	var def := Data.enemy(enemy.type)
	var direction := push.normalized()
	var impact_position := enemy.pos - direction * enemy.radius * 0.65 + Vector2.UP * enemy.radius * 0.35
	var from_front := _hits_front(enemy, direction)
	if from_front and def.front.immune and enemy.hp > 0.0 and damage > 0.0:
		_wake(enemy)
		enemy.block_flash = 0.25
		material_hit.emit(enemy, impact_position, direction, def.front.material, apply_hit_stop)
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
	if enemy.hp <= 0.0 or damage <= 0.0:
		return
	last_damage_source = "phantom" if _phantom_dealing_damage else "hero"
	if phantom_debug_log:
		print("DAMAGE src=%s enemy=%d dmg=%.1f hp_after=%.1f t=%.3f" % [
			"phantom" if _phantom_dealing_damage else "hero", int(enemy.type), damage, enemy.hp - damage, time])
	enemy.hp -= damage
	enemy.hurt = 0.22
	_wake(enemy)
	var mat_id := enemy.hit_material if not enemy.hit_material.is_empty() else str(def.hit_material)
	if from_front:
		mat_id = def.front.material
	var mat := Data.material(mat_id)
	if player.buff_time > 0.0 and mat.living:          # 血怒只从活物身上回血
		player.hp = minf(player.max_hp, player.hp + 0.09)
	if player.hp > 0.0 and mat.lifesteal:              # 只有血肉之躯才吸得到血
		player.hp = minf(player.max_hp, player.hp + damage * player.lifesteal)
	var armored: bool = bool(mat.armored)
	var push_factor: float = def.push_factor
	push_factor *= knockback_scale
	enemy.knockback = (enemy.knockback + push * push_factor).limit_length(MAX_KNOCKBACK_SPEED * push_factor)
	enemy_hit.emit(enemy, impact_position, direction, armored)
	material_hit.emit(enemy, impact_position, direction, mat_id, apply_hit_stop)
	notice.emit(enemy.pos, str(roundi(damage)), Color.KHAKI if crit else Color.WHITE)
	if enemy.hp > 0.0:
		return
	var death_mat := enemy.hit_material if not enemy.hit_material.is_empty() else str(def.hit_material)
	if enemy.ai != "spider":
		enemy_action.emit(Data.enemy_death_sound(death_mat), enemy.pos)
	if basic_hit:
		# 普攻（含剑气）击杀敌人：魔息 +1
		add_breath(0.0, 1.0)
	kills += 1
	combo = mini(30, combo + 1)
	combo_time = 3.5
	# 血怒期间每杀 5 个涨 2 点魔息
	if player.buff_time > 0.0:
		player.rage_kills += 1
		if player.rage_kills >= 5:
			player.rage_kills -= 5
			add_breath(0.0, 2.0)
	_gain_xp(def.xp)
	if enemy.type == EnemyType.BOSS:
		ember_gained += int(Data.meta_settle().boss_ember)
		player.coins += 12 + dungeon.depth * 2
		_add_pickup(Pickup.GATE, enemy.pos)
		dungeon.door_open = true
		dungeon.rooms[dungeon.index].cleared = true
		_set_banner("守卫已斩", 2.0)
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

# 任意一侧血脉气息达到阈值即觉醒对应血脉（不再看等级）
func _auto_branch() -> int:
	var d := player.breath_dragon
	var m := player.breath_demon
	if d >= BREATH_THRESHOLD and d >= m:
		return BRANCH_DRAGON
	if m >= BREATH_THRESHOLD and m > d:
		return BRANCH_DEMON
	return 0

func add_breath(dragon: float, demon: float) -> void:
	if dragon != 0.0:
		player.breath_dragon = clampf(player.breath_dragon + dragon, 0.0, 100.0)
	if demon != 0.0:
		player.breath_demon = clampf(player.breath_demon + demon, 0.0, 100.0)
	if player.branch == 0:
		var auto := _auto_branch()
		if auto != 0:
			_take_branch(auto, true)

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
	add_breath(float(opt.dragon), float(opt.demon))
	if float(opt.hp) < 0.0:
		player.hp = maxf(1.0, player.hp + float(opt.hp))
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
		if player.branch == BRANCH_DRAGON:
			# 基础每级 +2% 蓄力速度，局外「蓄势」每级再叠 +1%/级（最多 4 级）
			player.charge_speed += 0.02 + 0.01 * meta.level_of("D1")
			player.wave_width += 0.06
		elif player.branch == BRANCH_DEMON:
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
		if enemy.hp <= 0.0:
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
		var spider := enemy.ai == "spider"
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
				if enemy.pounce_time <= 0.0 and distance <= 300.0 and distance >= 34.0 and aligned:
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
		elif spider:
			velocity = SpiderAi.step(self, enemy, delta, dt)
		elif enemy.type == EnemyType.CASTER:
			velocity = _keep_range(enemy, angle, distance, 155.0, 235.0, 0.5)
			enemy.age -= dt
			if enemy.age <= 0.0 and enemy.telegraph <= 0.0:
				enemy.telegraph = 0.45
				enemy.age = 1.7
			if enemy.telegraph > 0.0:
				enemy.telegraph -= dt
				if enemy.telegraph <= 0.0:
					spawn_bullet(enemy.pos + Vector2.from_angle(angle) * 14.0,
						angle, 175.0, 0.5, Color.LIGHT_STEEL_BLUE)
					enemy_action.emit("caster_cast", enemy.pos)
					enemy.attack_time = 0.35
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
			hurt_player(enemy.damage)
			enemy.contact = 0.85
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
			if near and enemy.phase_time <= 0.0 and player.hp > 0.0:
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
				hurt_player(enemy.damage)
				enemy.contact = melee.strike + 1.0
			if enemy.phase_time <= 0.0:
				enemy.phase = 3
				enemy.phase_time = melee.recover
		3:
			if enemy.phase_time <= 0.0:
				enemy.phase = 0
				enemy.phase_time = melee.cooldown
	return Vector2.ZERO

func _hurt_radius(enemy: Enemy) -> float:
	# 蜘蛛贴图比碰撞圈大得多，判定跟着视觉走，别让刀尖明明砍到腿却打空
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
		hurt_player(enemy.damage * (1.35 if rage else 1.15))
	enemy_action.emit("boss_slam", enemy.pos)
	notice.emit(enemy.pos, "砸击", Color("#f2b06a"))

func _charge(enemy: Enemy, angle: float, boss: bool, rage: bool, dt: float, slam := false) -> Vector2:
	enemy.phase_time -= dt
	match enemy.phase:
		0:
			if enemy.phase_time <= 0.0:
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
	if enemy.shoot <= 0.0:
		enemy.attack_time = 0.5
		var spider := variant == 1
		enemy.shoot = (1.7 if rage else 2.5) if spider else (1.8 if rage else 2.7)
		var count := (14 if rage else 10) if spider else 12
		var offset := rng.randf_range(0.0, TAU)
		enemy_action.emit("boss_volley", enemy.pos)
		for i in count:
			spawn_bullet(enemy.pos, offset + TAU * i / count, 145.0 if spider else 150.0,
				0.5, Color.MEDIUM_ORCHID if spider else Color.PALE_TURQUOISE)
	return velocity
