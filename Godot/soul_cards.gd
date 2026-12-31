extends RefCounted
## 灵魂卡牌的局内部分：带进来的大卡、插在上面的小卡、主动技能。收藏和出战名单在 meta.gd，数值在 data/cards.json。
## 一张大卡存成 {uid, card, affixes, mural, level}；带进局里的再多两项：small 每个插槽里的小卡 id（空串是空槽），cd 技能还剩几秒冷却。

const Data = preload("res://data_registry.gd")

const ECHO_DELAY := 0.4                    ## 「再放一次」隔多久
const HIT_WEIGHT := 1.7                    ## 大卡技能这一下有多重（materials.json 的 impact），打几折伤害就轻几成
const VENOM_WEIGHT := 0.4                  ## 中毒跳血只是轻轻一下
const VENOM_TICKS := 3                     ## 中毒每秒跳一次，跳几次
const BURST_TIME := 0.45                   ## 技能放出后，虚影和范围圈多久散掉
const RUSH_STUCK := 0.35                   ## 冲锋这一帧实际走的不到该走的这么多，就是撞上了，当场砸地

var deck: Array[Dictionary] = []
var gained: Array[Dictionary] = []         ## 本局新得的大卡，结算时才进收藏
var rng := RandomNumberGenerator.new()     ## 抽卡、技能暴击单独用一个随机源，同种子的房间和战斗不受影响
var cast := {}                             ## 正在起手的技能：{skill, angle, left}；空的是没在放
var rush := {}                             ## 正在冲锋：{skill, angle 屏幕角, way 世界方向, left 还剩多远, age, hit 撞过的敌人, cut 撞断的草木}
var echoes: Array[Dictionary] = []         ## 等着再放一次的：{skill, angle, left}
var venoms: Array[Dictionary] = []         ## 中毒的敌人：{enemy, damage, ticks, left}
var bursts: Array[Dictionary] = []         ## 刚打出去的：{id, pos, angle 屏幕角, skill, age, share}，只给画面看
var strikes := 0                           ## 一共打出去几下，给 bursts 编号


## 存档里读回来的大卡：数字还原成整数，删掉的词条丢开；卡本身不在了返回空字典
static func clean_big(raw: Variant) -> Dictionary:
	if typeof(raw) != TYPE_DICTIONARY or Data.big_card(str(raw.get("card", ""))).is_empty():
		return {}
	var affixes: Array[String] = []
	for id in raw.get("affixes", []):
		if not Data.affix(str(id)).is_empty():
			affixes.append(str(id))
	return {
		"uid": int(raw.get("uid", 0)),
		"card": str(raw.card),
		"affixes": affixes,
		"mural": clampi(int(raw.get("mural", 0)), 0, Data.big_card(str(raw.card)).murals.size() - 1),
		"level": clampi(int(raw.get("level", 1)), 1, max_level()),
	}


static func clean_bigs(raw: Variant) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if typeof(raw) == TYPE_ARRAY:
		for row in raw:
			var big := clean_big(row)
			if not big.is_empty():
				out.append(big)
	return out


static func max_level() -> int:
	return Data.card_rules().level_costs.size() + 1


## 这几张大卡里还能不能再带一张 card
static func has_room(bigs: Array[Dictionary], card: String) -> bool:
	var rules := Data.card_rules()
	return bigs.size() < rules.big_slots and bigs.filter(func(b: Dictionary) -> bool: return b.card == card).size() < rules.same_big


## 技能算上等级和小卡之后的数值
static func skill_of(big: Dictionary) -> Dictionary:
	var rules := Data.card_rules()
	var skill: Dictionary = Data.big_card(big.card).skill.duplicate()
	var sum := {"damage": 0.0, "cooldown": 0.0, "area": 0.0, "venom": 0.0, "guard": 0.0, "echo": 0.0, "crit": 0.0}
	for id: String in big.get("small", []):
		for mod: Dictionary in Data.small_card(id).get("modifiers", []):
			sum[mod.stat] += mod.value
	skill.damage *= (1.0 + rules.level_damage * (int(big.level) - 1)) * (1.0 + sum.damage)
	skill.cooldown *= maxf(rules.min_cooldown, 1.0 + sum.cooldown)
	skill.radius *= 1.0 + sum.area
	skill.half_width *= 1.0 + sum.area
	skill.venom = sum.venom
	skill.guard = sum.guard
	skill.echo = sum.echo
	skill.crit = sum.crit
	return skill


static func skill_text(skill: Dictionary) -> String:
	var parts := PackedStringArray(["伤害 %d" % roundi(skill.damage), "冷却 %.1f 秒" % skill.cooldown, "范围 %d" % roundi(skill.radius)])
	if skill.kind == "charge":
		parts.append("冲出 %d" % roundi(skill.distance))
	if skill.venom > 0.0:
		parts.append("中毒 %d%%" % roundi(skill.venom * 100.0))
	if skill.guard > 0.0:
		parts.append("无敌 %.1f 秒" % skill.guard)
	if skill.echo > 0.0:
		parts.append("回响 %d%%" % roundi(skill.echo * 100.0))
	if float(skill.get("crit", 0.0)) > 0.0:
		parts.append("暴击 +%d%%" % roundi(float(skill.crit) * 100.0))
	return " · ".join(parts)


# ---------- 开局、掉落、插卡 ----------

func begin(run, seed_value: int) -> void:
	deck.clear()
	gained.clear()
	clear_field()
	rng.seed = hash([seed_value, "soul_cards"])
	for big: Dictionary in run.meta.deck_cards():
		_equip(run, big)


## 换房间：没放完的技能和身上的毒都不带过去
func clear_field() -> void:
	cast = {}
	rush = {}
	echoes.clear()
	venoms.clear()
	bursts.clear()


func _equip(run, big: Dictionary) -> void:
	var worn := big.duplicate(true)
	worn.small = []
	for i in Data.card_rules().small_slots:
		worn.small.append("")
	worn.cd = 0.0
	deck.append(worn)
	for id: String in big.affixes:
		for mod: Dictionary in Data.affix(id).modifiers:
			run._apply_modifier(mod)


## 收下一张大卡；还有空位就当场装上，返回装上没有
func take_big(run, big: Dictionary) -> bool:
	big = big.duplicate(true)
	big.uid = 1
	for other: Dictionary in run.meta.cards + gained:
		big.uid = maxi(big.uid, int(other.uid) + 1)
	gained.append(big)
	if not has_room(deck, big.card):
		return false
	_equip(run, big)
	return true


## 掉一张大卡：词条从池子里不重复地抽，壁画随机一幅
func roll_big(card: String) -> Dictionary:
	var pool: Array = Data.affixes().map(func(a: Dictionary) -> String: return a.id)
	var affixes: Array[String] = []
	while affixes.size() < Data.card_rules().affix_count:
		affixes.append(pool.pop_at(rng.randi_range(0, pool.size() - 1)))
	return {"uid": 0, "card": card, "affixes": affixes, "mural": rng.randi_range(0, Data.big_card(card).murals.size() - 1), "level": 1}


func roll_small() -> String:
	return Data.small_cards()[rng.randi_range(0, Data.small_cards().size() - 1)].id


## 插槽从左到右编号：第几张大卡 × 每张几个槽 + 第几个槽
func socket_count() -> int:
	return deck.size() * int(Data.card_rules().small_slots)


func socket(index: int) -> String:
	var per: int = Data.card_rules().small_slots
	return deck[index / per].small[index % per]


## 第一个空槽，都满了就是 0
func free_socket() -> int:
	for i in socket_count():
		if socket(i) == "":
			return i
	return 0


## 插进去，返回被换下来的小卡（空串是原来没有）
func insert(index: int, id: String) -> String:
	var per: int = Data.card_rules().small_slots
	var old := socket(index)
	deck[index / per].small[index % per] = id
	return old


# ---------- 主动技能 ----------

func use(run, slot: int, aim_point: Vector2) -> bool:
	var p = run.player
	if slot < 0 or slot >= deck.size() or not cast.is_empty() or not rush.is_empty():
		return false
	if p.hp <= 0.0 or p.held or p.input_lock > 0.0 or p.smoke_time >= 0.0 or p.dash_time > 0.0 or p.blink > 0.0:
		return false
	var big := deck[slot]
	if big.cd > 0.0:
		run.notice.emit(p.pos, "技能冷却中 %.1f 秒" % big.cd, Color("#d9a6f0"))
		return false
	var skill := skill_of(big)
	skill.color = Data.big_card(big.card).color_val
	big.cd = skill.cooldown
	run._cancel_attack_for_dodge()
	p.aim = (aim_point - p.pos).angle()
	p.move_dir = Vector2.from_angle(p.aim)
	p.input_lock = skill.windup
	p.invulnerable = maxf(p.invulnerable, skill.guard)
	cast = {"skill": skill, "angle": p.aim, "left": skill.windup}
	return true


func tick(run, dt: float) -> void:
	for big in deck:
		big.cd = maxf(0.0, big.cd - dt)
	if not cast.is_empty():
		cast.left -= dt
		if cast.left <= 0.0:
			var done := cast
			cast = {}
			if done.skill.kind == "charge":
				rush = {"skill": done.skill, "angle": done.angle, "way": Vector2.from_angle(run._fan_angle(run.player.pos, done.angle)),
					"left": done.skill.distance, "age": 0.0, "hit": [], "cut": []}
			else:
				_finish(run, done)
	for i in range(echoes.size() - 1, -1, -1):
		echoes[i].left -= dt
		if echoes[i].left <= 0.0:
			var echo: Dictionary = echoes.pop_at(i)
			_strike(run, echo.skill, echo.angle, echo.skill.echo)
	for i in range(venoms.size() - 1, -1, -1):
		var venom := venoms[i]
		venom.left -= dt
		if venom.left <= 0.0:
			venom.left += 1.0
			venom.ticks -= 1
			run.damage_enemy(venom.enemy, venom.damage, Vector2.ZERO, false, false, false, {}, VENOM_WEIGHT)
		if venom.ticks <= 0 or venom.enemy.hp <= 0.0:
			venoms.remove_at(i)
	for i in range(bursts.size() - 1, -1, -1):
		bursts[i].age += dt
		if bursts[i].age >= BURST_TIME:
			bursts.remove_at(i)


## 冲锋走一帧，由 run.gd 在主角位移那一步叫，这样跑步动画和镜头都当成正常移动。撞墙、撞卵、被抓住都当场砸地
func advance(run, dt: float) -> void:
	var p = run.player
	var skill: Dictionary = rush.skill
	var from: Vector2 = p.pos
	var step := minf(skill.speed * dt, rush.left)
	rush.age += dt
	rush.left -= step
	p.input_lock = maxf(p.input_lock, 0.05)
	p.invulnerable = maxf(p.invulnerable, 0.1)
	if not p.held:
		p.pos = run._move_player(rush.way * step)
	for enemy in run.enemies:                  # 沿途扫过去，一人只撞一下，往路两边推开
		if enemy.hp <= 0.0 or enemy in rush.hit:
			continue
		var zone := {}
		if ReaperAi.has_hitzones(enemy):
			zone = ReaperAi.hit_on_segment(enemy, from, p.pos, skill.half_width)
			if zone.is_empty():
				continue
		elif run._segment_distance(enemy.pos, from, p.pos) > run._hurt_radius(enemy) + skill.half_width:
			continue
		rush.hit.append(enemy)
		var side: Vector2 = rush.way.orthogonal()
		if side.dot(enemy.pos - from) < 0.0:
			side = -side
		_hurt(run, enemy, skill, skill.path_share, side * skill.push, zone)
	run._strike_fixtures(func(at: Vector2, radius: float) -> bool: return run._segment_distance(at, from, p.pos) <= radius + skill.half_width, rush.cut, from)
	if p.held or rush.left <= 0.0 or (p.pos - from).dot(rush.way) < step * RUSH_STUCK:
		var done := rush
		rush = {}
		_finish(run, done)


## 起手（冲锋）做完，打出去；插了骷髅的过一会儿再来一下。冲锋再来的只有砸地，人不会再冲一次
func _finish(run, done: Dictionary) -> void:
	_strike(run, done.skill, done.angle, 1.0)
	if done.skill.echo > 0.0:
		echoes.append({"skill": done.skill, "angle": done.angle, "left": ECHO_DELAY})


func _hurt(run, enemy, skill: Dictionary, share: float, push: Vector2, zone: Dictionary) -> void:
	var crit_chance: float = clampf(run.player.crit + float(skill.get("crit", 0.0)), 0.0, 1.0)
	var crit: bool = rng.randf() < crit_chance
	var damage: float = skill.damage * share * run._damage_multiplier() * (run.player.crit_damage if crit else 1.0)
	run.damage_enemy(enemy, damage, push, crit, false, true, zone, HIT_WEIGHT * share)
	if skill.venom > 0.0 and enemy.hp > 0.0 and not zone.get("stone", false):       # 毒渗不进石甲
		venoms.append({"enemy": enemy, "damage": damage * skill.venom / VENOM_TICKS, "ticks": VENOM_TICKS, "left": 1.0})


## 判定打开的那一下。share 是伤害打几折（再放一次的那下）
func _strike(run, skill: Dictionary, aim: float, share: float) -> void:
	var from: Vector2 = run.player.pos
	var facing: float = run._fan_angle(from, aim)
	var half := deg_to_rad(skill.degrees) * 0.5
	var covers := func(at: Vector2, radius: float) -> bool:
		return from.distance_to(at) <= skill.radius + radius and absf(angle_difference(facing, (at - from).angle())) <= half + 0.12
	for enemy in run.enemies:
		if enemy.hp <= 0.0:
			continue
		var zone := {}
		if ReaperAi.has_hitzones(enemy):       # 两只蜘蛛 Boss 分部位挨打，石甲挡不挡由部位定
			zone = ReaperAi.hit_in_arc(enemy, from, facing, skill.radius, half)
			if zone.is_empty():
				continue
		elif not covers.call(enemy.pos, run._hurt_radius(enemy)):
			continue
		_hurt(run, enemy, skill, share, from.direction_to(enemy.pos) * skill.push, zone)
	for egg in run.dungeon.rooms[run.dungeon.index].eggs:
		if not egg.broken and covers.call(egg.pos, egg.radius):
			run._damage_egg(egg, from.direction_to(egg.pos))
	run._strike_fixtures(covers, [], from)
	strikes += 1
	bursts.append({"id": strikes, "pos": from, "angle": aim, "skill": skill, "age": 0.0, "share": share})
	run.hero_action.emit(skill.sound, false)
	run.camera_shake.emit(Vector2.from_angle(facing), skill.shake, 0.2)


# ---------- 断点续玩 ----------

func to_save_dict() -> Dictionary:
	return {"deck": deck.duplicate(true), "gained": gained.duplicate(true), "rng_seed": str(rng.seed), "rng_state": str(rng.state)}


## 词条的加成已经算在主角属性里存过了，这里不再加一遍
func from_save_dict(data: Dictionary) -> void:
	clear_field()
	gained = clean_bigs(data.get("gained", []))
	deck.clear()
	for raw in data.get("deck", []):
		var big := clean_big(raw)
		if big.is_empty():
			continue
		big.cd = maxf(0.0, float(raw.get("cd", 0.0)))
		big.small = []
		var small: Array = raw.get("small", [])
		for i in Data.card_rules().small_slots:
			var id := str(small[i]) if i < small.size() else ""
			big.small.append(id if not Data.small_card(id).is_empty() else "")
		deck.append(big)
	rng.seed = int(str(data.get("rng_seed", "0")))
	rng.state = int(str(data.get("rng_state", "0")))
