extends RefCounted

signal notice(position: Vector2, message: String, color: Color)
signal enemy_hit(enemy: Enemy, position: Vector2, direction: Vector2, armored: bool)
signal material_hit(target: RefCounted, position: Vector2, direction: Vector2, material_id: String, apply_hit_stop: bool)
signal branch_awakened(branch: int)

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
# 蓄力「拔刀·刀藏身后」像素动画里的前踏：在素材第 9.6 帧起右脚往前踏、第 28.2 帧落到定格站姿。
# 现在动画把 0~44 帧压进 1.0 秒蓄满（等效 45fps），所以按 30/45 折算到蓄力时间轴上：0.213 秒起踏、0.627 秒踏完。
# 每帧的 80×80 格子本身没动，是动画里的身子（骨盆）往前送了；这里按 8 个朝向实测出骨盆在屏幕上挪了多少
# （世界像素，下标 = 朝向行号 = round(aim / 45°) mod 8，跟 _facing_row 一致），蓄力时把判定圆心按同一条曲线推过去，
# 画的时候 battlefield 再把这笔位移扣回来——画面和之前一模一样，判定跟着踏出去的身子走。
const CHARGE_LUNGE_START := 0.213
const CHARGE_LUNGE_DURATION := 0.413
const CHARGE_LUNGE_OFFSETS := [
	Vector2(9.24, 0.70), Vector2(14.62, 2.82), Vector2(11.26, 5.20), Vector2(1.08, 6.32),
	Vector2(-9.66, 5.52), Vector2(-14.66, 3.38), Vector2(-11.26, 1.16), Vector2(-1.48, 0.04),
]
# 任一侧血脉气息达到该值就立即觉醒对应血脉
const BREATH_THRESHOLD := 60.0
const WAVE_RELEASE_PROGRESS := 0.30
# 剑气刀弧分段数，必须与 battlefield.gd 的 WAVE_ARC_STEPS 一致（绘制与判定共用几何）
const WAVE_ARC_STEPS := 12
## 手机端靠近商品后攻击键变为「购买」按钮；判定半径与地面商品图标大小匹配
const SHOP_BUY_RADIUS := 46.0
# 满蓄放出的居合斩沿用 v1.67 的独立判定时长（不跟随普攻第三式 2.03 秒的完整收招节奏）
const CHARGED_SWING_DURATION := 0.52
# 攻击动作期间受击：不切受击动画，改用主角白色闪烁提示（时长与普通受击动画相当）
const HIT_FLASH_DURATION := 0.36

enum Mode { TITLE, PLAY, PAUSE, REWARD, BRANCH, OVER, WIN, EVENT, META }
enum EnemyType { WISP, CHARGER, CASTER, BOSS, CORPSE, SPLITTER, GUARDIAN, MINI, SKELETON }
enum Pickup { GATE = -3, CHEST = -2, REST = -1 }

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
	var facing := Vector2(0.0, 1.0)
	var gait := 0.0
	var stride := 0.0
	var walk_time := 0.0
	var hurt := 0.0
	var attack_time := 0.0
	var pounce_time := 2.6
	var slam_time := 0.0
	var pounce_stuck := false
	var spin := 0.0
	var last_flip := 1.0
	var avoid_time := 0.0
	var avoid_dir := Vector2.ZERO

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
			"attack_time": attack_time,
			"pounce_time": pounce_time,
			"slam_time": slam_time,
			"pounce_stuck": pounce_stuck,
			"spin": spin,
			"last_flip": last_flip,
			"avoid_time": avoid_time,
			"avoid_dir": [avoid_dir.x, avoid_dir.y],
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
		enemy.attack_time = float(data.get("attack_time", 0.0))
		enemy.pounce_time = float(data.get("pounce_time", 2.6))
		enemy.slam_time = float(data.get("slam_time", 0.0))
		enemy.pounce_stuck = bool(data.get("pounce_stuck", false))
		enemy.spin = float(data.get("spin", 0.0))
		enemy.last_flip = float(data.get("last_flip", 1.0))
		enemy.avoid_time = float(data.get("avoid_time", 0.0))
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

class Swing:
	var active := false
	var move := 0
	var angle := 0.0
	var elapsed := 0.0
	# 本次出招的攻速倍率（attack_speed × 血怒等临时加速），出手瞬间锁定，刀速/判定/后摇一起随它加快
	var speed := 1.0
	var direction := -1
	var fired := false
	var charged := false
	var boost := false
	var hits: Array[Enemy] = []
	var egg_hits: Array = []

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

var dungeon := Dungeon.new()
var player := Player.new()
var swing := Swing.new()
var enemies: Array[Enemy] = []
var bullets: Array[Shot] = []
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
	var egg_list: Array[Dungeon.Egg] = dungeon.rooms[dungeon.index].eggs
	bullets.clear()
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
	_enter_room(0, Dungeon.START)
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
		dash_pressed := false, dash_held := false, charge_held := false) -> void:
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
	# 魔族闪避：从按下到动作结束前 0.1 秒，锁住移动、攻击、闪避与蓄力
	if player.input_lock > 0.0:
		player.input_lock = maxf(0.0, player.input_lock - dt)
		movement = Vector2.ZERO
		attack = false
		dash_pressed = false
		dash_held = false
		charge_held = false
	combo_time = maxf(0.0, combo_time - dt)
	if combo_time == 0.0:
		combo = 0
	if hurt_slowdown > 0.0:
		hurt_slowdown -= dt
		dt *= 0.28
	banner_time = maxf(0.0, banner_time - dt)
	if player.hp <= 0.0:
		player.death_time += dt
		if player.death_time > 1.1:
			# 死亡结束本局：只结算局外余烬与战绩，清掉崩溃恢复快照，下次进副本从 Lv.1 重新开始
			meta.clear_crash_run()
			ember_kept = meta.settle(ember_gained, false, dungeon.depth + 1, kills)
			mode = Mode.OVER
			return
	else:
		player.invulnerable = maxf(0.0, player.invulnerable - dt)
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
			and player.cooldown <= 0.0 and player.dash_time <= 0.0 and demon_ready
		if charge_held and can_charge:
			if not player.charging:
				player.charge_lunge = Vector2.ZERO
				# 起手这一帧按当前瞄准定住方向，之后蓄力期间不再改朝向
				player.aim = (aim_point - player.pos).angle()
			player.charging = true
			player.charge_time = minf(player.charge_time + dt * player.charge_speed, CHARGE_OVERHOLD)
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
		if dash_pressed and player.dash_cooldown <= 0.0:
			_start_dash(movement)
		player.sprinting = dash_held and player.dash_time <= 0.0 and not player.charging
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
		elif swing.active or player.charging or (attack and player.cooldown <= 0.0):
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
			player.pos = _move_player(movement.normalized() * 148.0 * player.speed * stride * dt)
		movement_delta = player.pos - before_movement
		# 蓄力时锁定方向：起手按住蓄力键那一刻的朝向就是这一刀的方向，蓄力期间转鼠标/划屏都不再改朝向
		if not player.charging:
			player.aim = (aim_point - player.pos).angle()
		_update_charge_lunge()
		if attack and not swing.active and player.cooldown <= 0.0 and player.dash_time <= 0.0:
			if time - player.last_attack > 1.15 or move_data(player.next_move).level > player.level:
				player.next_move = 0
			start_swing(player.next_move)
	update_swing(dt)
	update_enemies(dt)
	_update_bullets(dt)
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
	waves.clear()
	swing.active = false
	swing.hits.clear()
	hurt_slowdown = 0.0
	player.pos = spawn
	# 换房间把蓄力与前踏位移一起清掉，别把上个房间踏出去的距离带进新房间
	player.charging = false
	player.charge_time = 0.0
	player.charge_lunge = Vector2.ZERO
	player.hit_flash = 0.0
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
			var count := 3 + dungeon.depth + rng.randi_range(0, 1)
			var spawn_pool := Data.spawn_pool()
			for i in count:
				var pool_size: int = mini(spawn_pool.size(), [4, 5, 8, 9, 11][mini(dungeon.depth, 4)])
				var type: EnemyType = spawn_pool[rng.randi_range(0, pool_size - 1)] as EnemyType
				spawn_enemy(type, _spawn_position(player.pos, 170.0))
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
			_add_pickup(Pickup.CHEST, Dungeon.CENTER)
			_set_banner("宝箱", 1.6)
		Dungeon.Kind.SHOP:
			var pool := _item_pool()
			for i in 3:
				var item: int = pool[rng.randi_range(0, pool.size() - 1)]
				_add_pickup(item, Dungeon.CENTER + Vector2((i - 1) * 90, -20), Data.item(item).price)
			_set_banner("行商", 1.6)
		Dungeon.Kind.REST:
			_add_pickup(Pickup.REST, Dungeon.CENTER)
			_set_banner("刀冢 · 休整", 1.6)
		Dungeon.Kind.EVENT:
			_start_event()
	# 进门就给一小段无敌，避免刚落地就被贴脸
	player.invulnerable = maxf(player.invulnerable, 0.85)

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
	if player.pos.distance_to(Dungeon.CENTER) >= 56.0 \
			and not dungeon.blocks_circle(Dungeon.CENTER, 24.0) \
			and not _egg_blocks(Dungeon.CENTER, 24.0):
		return Dungeon.CENTER
	var best := Vector2.ZERO
	var best_distance := -1.0
	for candidate: Vector2 in [
		Vector2(480, 150), Vector2(480, 300), Vector2(480, 400),
		Vector2(210, 170), Vector2(750, 170), Vector2(210, 400), Vector2(750, 400),
	]:
		if dungeon.blocks_circle(candidate, 24.0) or _egg_blocks(candidate, 24.0):
			continue
		var distance := candidate.distance_to(player.pos)
		if distance > best_distance:
			best_distance = distance
			best = candidate
	return best if best_distance >= 0.0 else _boss_position(player.pos)

func _boss_variant() -> int:
	var variants := Data.boss_variants()
	if dungeon.theme == 0:
		return 0
	if dungeon.theme == 1 and variants.size() > 1:
		return 1
	return dungeon.depth % variants.size()

func _boss_position(from: Vector2) -> Vector2:
	# 永远挑离玩家入口最远的空地，别让 BOSS 蹲在门口
	var best := Vector2(480, 170)
	var best_distance := -1.0
	for candidate: Vector2 in [
		Vector2(480, 150), Vector2(480, 300), Vector2(480, 400),
		Vector2(210, 170), Vector2(750, 170), Vector2(210, 400), Vector2(750, 400),
	]:
		if dungeon.blocks_circle(candidate, 34.0):
			continue
		var distance := candidate.distance_to(from)
		if distance > best_distance:
			best_distance = distance
			best = candidate
	return best

func _spawn_position(avoid: Vector2, distance: float) -> Vector2:
	for i in 120:
		var candidate := Dungeon.CENTER + Vector2(rng.randf_range(-300, 300), rng.randf_range(-130, 130))
		if _clear_spawn(candidate, avoid, distance):
			return candidate
	for y in range(2, Dungeon.SIZE.y - 2):
		for x in range(2, Dungeon.SIZE.x - 2):
			var candidate := Dungeon.ORIGIN + Vector2(x + 0.5, y + 0.5) * Dungeon.TILE_SIZE
			if _clear_spawn(candidate, avoid, distance):
				return candidate
	return Dungeon.CENTER

func _clear_spawn(candidate: Vector2, avoid: Vector2, distance: float) -> bool:
	if candidate.distance_to(avoid) < distance or dungeon.blocks_circle(candidate, 21.0):
		return false
	return not enemies.any(func(enemy: Enemy) -> bool:
		return enemy.hp > 0.0 and enemy.pos.distance_to(candidate) < enemy.radius + 21.0)

func _add_pickup(item: int, position: Vector2, price := 0) -> void:
	dungeon.rooms[dungeon.index].pickups.append({"item": item, "pos": position, "price": price})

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
		if int(pickup.item) < 0:
			continue
		var distance: float = player.pos.distance_to(pickup.pos)
		if distance < best_distance:
			best_distance = distance
			best = pickup
	return best


func start_swing(move: int) -> void:
	var demon_finisher: bool = player.branch == BRANCH_DEMON \
		and move == Data.demon_move_index("demon_heavy_slam")
	swing.active = true
	# 魔族四连的第四下「坠月」是跃起下砸；范围/伤害直接配置在 demon_moves.json 中，不再叠旧版 1.42 倍大劈加成
	swing.boost = false
	swing.move = move
	swing.angle = player.aim
	# 记录当前面向（与画面朝向一致），键盘出刀时“朝面前方向”据此判定
	player.move_dir = Vector2.from_angle(player.aim)
	swing.elapsed = 0.0
	swing.direction *= -1
	swing.fired = false
	swing.charged = false
	swing.hits.clear()
	swing.egg_hits.clear()
	swing.speed = attack_speed_factor()
	player.cooldown = move_data(move).cooldown / swing.speed * (0.72 if demon_finisher else 1.0)
	player.next_move = (move + 1) % combo_move_count()
	player.last_attack = time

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
	if progress < 0.55:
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

func _blink_strike() -> void:
	var far_blink: bool = player.level >= 15 and meta.level_of("M4") > 0
	var reach: float = 96.0 * (1.5 if far_blink else 1.0)
	var from := player.pos
	player.pos = _move_player(player.blink_dir * reach)
	player.move_dir = player.blink_dir
	var to := player.pos
	player.blink_trail.assign([from, to])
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
		swing.boost = false
		swing.hits.clear()
		swing.egg_hits.clear()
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
	shot.pos += shot.velocity * dt
	return shot.life > 0.0 and (shot.pierce or not dungeon.solid(dungeon.cell_at(shot.pos)))

func _update_bullets(dt: float) -> void:
	for i in range(bullets.size() - 1, -1, -1):
		var bullet := bullets[i]
		if not _step_shot(bullet, dt):
			bullets.remove_at(i)
		elif bullet.pos.distance_to(player.pos) < PLAYER_RADIUS + 6.0:
			hurt_player(bullet.damage)
			bullets.remove_at(i)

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


func hurt_player(damage: float) -> void:
	if player.invulnerable > 0.0 or player.hp <= 0.0:
		return
	player.dodge_check = 0.0
	player.hp = maxf(0.0, player.hp - damage)
	player.invulnerable = 0.85
	# 普通受击播受击动画；攻击动作期间不播受击动画，保持当前出招动作并用主角闪烁提示受击
	# 蓄力中同样不播受击动画：保持蓄力架势继续蓄，但受击保护（0.85 秒无敌）照给
	if swing.active:
		player.hit_flash = 1.0
	elif not player.charging:
		player.hurt = 1.0
	hurt_slowdown = maxf(hurt_slowdown, 0.06)
	notice.emit(player.pos, "-%s" % str(snappedf(damage, 0.01)), Color.LIGHT_CORAL)

func damage_enemy(enemy: Enemy, damage: float, push: Vector2, crit: bool, basic_hit := false,
		apply_hit_stop := true) -> void:
	if player.buff_time > 0.0:
		player.hp = minf(player.max_hp, player.hp + 0.09)
	if enemy.hp <= 0.0 or damage <= 0.0:
		return
	enemy.hp -= damage
	enemy.hurt = 0.22
	if player.hp > 0.0:
		player.hp = minf(player.max_hp, player.hp + damage * player.lifesteal)
	var def := Data.enemy(enemy.type)
	var mat_id := enemy.hit_material if not enemy.hit_material.is_empty() else str(def.hit_material)
	var mat := Data.material(mat_id)
	var armored: bool = bool(mat.armored)
	var push_factor: float = def.push_factor
	push_factor *= knockback_scale
	enemy.knockback = (enemy.knockback + push * push_factor).limit_length(MAX_KNOCKBACK_SPEED * push_factor)
	var direction := push.normalized()
	var impact_position := enemy.pos - direction * enemy.radius * 0.65 + Vector2.UP * enemy.radius * 0.35
	enemy_hit.emit(enemy, impact_position, direction, armored)
	material_hit.emit(enemy, impact_position, direction, mat_id, apply_hit_stop)
	notice.emit(enemy.pos, str(roundi(damage)), Color.KHAKI if crit else Color.WHITE)
	if enemy.hp > 0.0:
		return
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

func update_enemies(dt: float) -> void:
	var pending: Array[Vector3] = []
	for enemy in enemies:
		enemy.hurt = maxf(0.0, enemy.hurt - dt)
		enemy.attack_time = maxf(0.0, enemy.attack_time - dt)
		enemy.slam_time = maxf(0.0, enemy.slam_time - dt)
		if enemy.hp <= 0.0:
			var def := Data.enemy(enemy.type)
			if def.has("split_spawn_index") and not enemy.split:
				enemy.split = true
				_queue_summons(pending, int(def.split_spawn_index) as EnemyType, enemy.pos, float(def.split_spread))
			enemy.death -= dt
			continue
		enemy.contact -= dt
		var delta := player.pos - enemy.pos
		var angle := delta.angle()
		var distance := delta.length()
		var velocity := Vector2.ZERO
		var boss := enemy.type == EnemyType.BOSS
		var boss_variants := Data.boss_variants()
		var variant := _boss_variant()
		var rage := enemy.hp < enemy.max_hp * 0.5
		if boss:
			enemy.summon -= dt
			if enemy.summon <= 0.0:
				var bvar: Dictionary = boss_variants[variant]
				enemy.summon = float(bvar.summon_rage_cd if rage else bvar.summon_cd)
				_queue_summons(pending, int(bvar.summon_index) as EnemyType, enemy.pos, float(bvar.summon_spread))
				notice.emit(enemy.pos, str(bvar.summon_notice), Color.KHAKI)
		var spider_boss := boss and variant == 1
		var soldier := enemy.ai == "soldier"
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
		if not boss and not (soldier and enemy.phase != 0):
			motion += _separation_push(enemy) * enemy.speed * 1.5
		# 八向移动：蜘蛛与其余敌人一样按 45° 步进取整方向（斜向速度不变）
		var raw_motion := motion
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
		var pouncing := boss and enemy.phase == 2
		if pouncing:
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
		if not ((boss or soldier) and enemy.phase != 0):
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
		if not soldier and enemy.contact <= 0.0 and enemy.pos.distance_to(player.pos) < enemy.radius + PLAYER_RADIUS + 1.0:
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
	if dungeon.theme == 1:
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
	notice.emit(enemy.pos, "砸击", Color("#f2b06a"))

func _charge(enemy: Enemy, angle: float, boss: bool, rage: bool, dt: float, slam := false) -> Vector2:
	enemy.phase_time -= dt
	match enemy.phase:
		0:
			if enemy.phase_time <= 0.0:
				enemy.phase = 1
				enemy.phase_time = 0.65 if boss else 0.60
				enemy.charge_angle = angle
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
				var candidate := Dungeon.CENTER + Vector2(rng.randf_range(-300, 300), rng.randf_range(-130, 130))
				if candidate.distance_to(player.pos) >= 170.0 and not dungeon.blocks_circle(candidate, enemy.radius):
					enemy.pos = candidate
					break
	enemy.shoot -= dt
	if enemy.shoot <= 0.0:
		enemy.attack_time = 0.5
		var spider := variant == 1
		enemy.shoot = (1.7 if rage else 2.5) if spider else (1.8 if rage else 2.7)
		var count := (14 if rage else 10) if spider else 12
		var offset := rng.randf_range(0.0, TAU)
		for i in count:
			spawn_bullet(enemy.pos, offset + TAU * i / count, 145.0 if spider else 150.0,
				0.5, Color.MEDIUM_ORCHID if spider else Color.PALE_TURQUOISE)
	return velocity
