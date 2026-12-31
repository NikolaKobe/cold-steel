extends SceneTree
## 灵魂卡牌的规则测试。Godot --headless --path Godot --script res://tests/soul_cards_test.gd

const Run = preload("res://run.gd")
const Meta = preload("res://meta.gd")
const Data = preload("res://data_registry.gd")
const Dungeon = preload("res://dungeon.gd")
const SoulCards = preload("res://soul_cards.gd")
const TestSaves = preload("res://tests/test_saves.gd")
const DT := 1.0 / 60.0

var checks := 0
var failed := 0


func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		push_error(what)
		print("失败 ", what)


func _big(uid: int, card := "reaper", affixes: Array[String] = ["sharp", "light", "vital"]) -> Dictionary:
	return {"uid": uid, "card": card, "affixes": affixes, "mural": 0, "level": 1}


## 带着 deck 里这些大卡开一局，停在清空的战斗房里
func _run(bigs: Array[Dictionary], persist := false) -> Run:
	var run := Run.new()
	run.meta.persist = persist
	run.meta.keep_cards(bigs)
	run.start(5, 1)
	_fight_room(run)
	return run


func _fight_room(run: Run) -> void:
	for i in run.dungeon.rooms.size():
		if run.dungeon.rooms[i].kind == Dungeon.Kind.FIGHT and run.dungeon.rooms[i].guard == "":
			run._enter_room(i, run.dungeon.center(i))
			break
	run.enemies.clear()
	run.dungeon.rooms[run.dungeon.index].cleared = true
	run.mode = Run.Mode.PLAY


func _tick(run: Run, times := 1, skill := -1) -> void:
	for i in times:
		run.tick(DT, Vector2.ZERO, run.player.pos + Vector2.RIGHT * 100.0, false, false, false, false, false, 0,
			false, false, false, false, false, skill if i == 0 else -1)


func _enemy(run: Run, id: String, offset: Vector2):
	var enemy = run.spawn_enemy(Data.enemy_index(id) as Run.EnemyType, run.player.pos + offset)
	enemy.max_hp = 5000.0
	enemy.hp = 5000.0
	return enemy


func _init() -> void:
	TestSaves.isolate("soul_cards")
	_rolls()
	_slots()
	_skill_numbers()
	_skill_hits()
	_charge()
	_boss_drop()
	_real_kill()
	_small_drop_and_shop()
	_endings()
	_collection()
	_crash_resume()
	print("%s soul_cards_test: %d checks, %d failed" % ["PASS" if failed == 0 else "FAIL", checks, failed])
	Meta.flush_writes()
	quit(0 if failed == 0 else 1)


func _rolls() -> void:
	var cards := SoulCards.new()
	var seen := {}
	for i in 200:
		var big := cards.roll_big("reaper")
		_check(big.affixes.size() == 3, "大卡有 3 个词条")
		for id: String in big.affixes:
			seen[id] = true
			_check(big.affixes.count(id) == 1, "词条不重复")
	_check(seen.size() == Data.affixes().size(), "每个词条都抽得到")


func _slots() -> void:
	var run := _run([])
	_check(run.cards.deck.is_empty(), "没有大卡就空着手进")
	var damage: float = run._damage_multiplier()
	var speed := run.player.speed
	_check(run.cards.take_big(run, _big(0)), "有空位当场装上")
	_check(run.player.speed > speed, "词条当场生效")
	_check(run._damage_multiplier() > damage, "伤害词条当场生效")
	speed = run.player.speed
	_check(not run.cards.take_big(run, _big(0)), "同名大卡不能带两张")
	_check(is_equal_approx(run.player.speed, speed), "没装上的词条不生效")
	_check(run.cards.gained.size() == 2 and run.cards.gained[0].uid != run.cards.gained[1].uid, "两张都算得到了，编号不同")
	_check(run.cards.take_big(run, _big(0, "colossus")), "另一个 Boss 的能带")
	_check(run.cards.socket_count() == 4, "两张大卡四个插槽")
	run.cards.deck.append(run.cards.deck[0].duplicate(true))
	_check(run.cards.socket_count() == 6 and not SoulCards.has_room(run.cards.deck, "colossus"), "最多 3 大 6 小")


func _skill_numbers() -> void:
	var run := _run([_big(1), _big(2, "colossus")])
	var base: Dictionary = Data.big_card("reaper").skill
	var other := SoulCards.skill_of(run.cards.deck[1])
	_check(run.cards.insert(0, "ember") == "" and run.cards.insert(1, "web") == "", "空槽插进去没有换下来的")
	var skill := SoulCards.skill_of(run.cards.deck[0])
	_check(is_equal_approx(skill.damage, base.damage * 1.25), "熔火蛛加伤害")
	_check(is_equal_approx(skill.radius, base.radius * 1.2), "织网蛛加范围")
	_check(SoulCards.skill_of(run.cards.deck[1]) == other, "小卡只强化插着的那张")
	_check(run.cards.insert(1, "hunt") == "web", "替换时还回原来那张")
	_check(is_equal_approx(SoulCards.skill_of(run.cards.deck[0]).radius, base.radius), "换下来就不生效")
	_check(run.cards.free_socket() == 2, "下一个空槽在第二张大卡上")
	var grown := _big(9)
	grown.level = 3
	_check(is_equal_approx(SoulCards.skill_of(grown).damage, base.damage * 1.3), "三级伤害 +30%")
	var quick: Dictionary = run.cards.deck[0].duplicate(true)
	quick.small = ["hunt", "hunt", "hunt", "hunt", "hunt"]
	_check(is_equal_approx(SoulCards.skill_of(quick).cooldown, base.cooldown * Data.card_rules().min_cooldown), "冷却有下限")
	var crit_big: Dictionary = run.cards.deck[1].duplicate(true)
	crit_big.small = ["crit", ""]
	_check(is_equal_approx(float(SoulCards.skill_of(crit_big).crit), 0.08), "暴击小卡只给插着的那张大卡加技能暴击率")
	_check(is_equal_approx(float(SoulCards.skill_of(run.cards.deck[0]).get("crit", 0.0)), 0.0), "暴击小卡不影响其他大卡")
	_check(SoulCards.skill_text(SoulCards.skill_of(crit_big)).contains("暴击 +8%"), "技能文本显示小卡暴击率")


func _skill_hits() -> void:
	var run := _run([_big(1), _big(2, "colossus")])
	run.player.max_hp = 100.0
	run.player.hp = 100.0
	run.player.crit = 0.0
	var front = _enemy(run, "spider_basic", Vector2(60, 0))
	var back = _enemy(run, "spider_basic", Vector2(-60, 0))
	_tick(run, 1, 0)
	_check(run.cards.deck[0].cd > 0.0 and not run.cards.cast.is_empty(), "按下就起手、进冷却")
	_check(front.hp == 5000.0, "起手时还没打到")
	_tick(run, _frames("reaper"))
	_check(front.hp < 5000.0 and back.hp == 5000.0, "横剪只打身前")
	var hurt: float = front.hp
	_tick(run, 1, 0)
	_tick(run, _frames("reaper"))
	_check(front.hp == hurt, "冷却中放不出来")
	_tick(run, 1, 1)
	_check(run.cards.deck[1].cd > 0.0 and run.cards.cast.skill.kind == "charge", "两张卡冷却各算各的")
	# 小卡的特殊效果
	run = _run([_big(1)])
	run.player.max_hp = 100.0
	run.player.hp = 100.0
	run.player.crit = 0.0
	run.player.invulnerable = 0.0
	run.cards.insert(0, "shell")
	run.cards.insert(1, "echo")
	front = _enemy(run, "spider_basic", Vector2(60, 0))
	_tick(run, 1, 0)
	_check(run.player.invulnerable > 0.9, "岩甲蛛给无敌")
	_tick(run, _frames("reaper"))
	var once: float = 5000.0 - front.hp
	front.pos = run.player.pos + Vector2(60, 0)
	_tick(run, 30)
	_check(once > 0.0 and is_equal_approx(5000.0 - front.hp, once * 1.35), "骷髅剑盾兵再放一次 35%")
	run = _run([_big(1)])
	run.player.max_hp = 100.0
	run.player.hp = 100.0
	run.player.crit = 0.0
	run.cards.insert(0, "venom")
	front = _enemy(run, "spider_basic", Vector2(60, 0))
	_tick(run, 1, 0)
	_tick(run, _frames("reaper"))
	once = 5000.0 - front.hp
	_tick(run, 200)
	_check(once > 0.0 and absf(5000.0 - front.hp - once * 1.4) < 0.5, "毒囊蛛三秒内再造成 40%")
	_check(run.cards.venoms.is_empty(), "毒跳完就清掉")
	run = _run([_big(1)])
	run.player.crit = 0.0
	var crit_skill: Dictionary = Data.big_card("reaper").skill.duplicate(true)
	crit_skill["crit"] = 1.0
	crit_skill["damage"] = 10.0
	crit_skill["venom"] = 0.0
	var crit_target = _enemy(run, "spider_basic", Vector2(60, 0))
	run.cards._hurt(run, crit_target, crit_skill, 1.0, Vector2.ZERO, {})
	_check(is_equal_approx(5000.0 - crit_target.hp, 10.0 * run._damage_multiplier() * run.player.crit_damage), "技能暴击率按暴击伤害结算")


## 起手要几帧，多给一帧
func _frames(card: String) -> int:
	return ceili(Data.big_card(card).skill.windup / DT) + 1


## 冲锋：往右冲，沿途撞一下、终点砸一下；撞墙停、不穿墙，途中无敌，完了能照常走
func _charge() -> void:
	var skill: Dictionary = Data.big_card("colossus").skill
	var run := _run([_big(1, "colossus"), _big(2)])
	run.player.max_hp = 100.0
	run.player.hp = 100.0
	run.player.crit = 0.0
	# 找一个往右冲得到头的起点
	var bounds: Rect2 = run.dungeon.bounds()
	var from := Vector2.INF
	for y in range(int(bounds.position.y), int(bounds.end.y), 16):
		for x in range(int(bounds.position.x), int(bounds.end.x), 16):
			var at := Vector2(x, y)
			if from == Vector2.INF and not run.dungeon.blocks_circle(at, 14.0) and run.dungeon.move_circle(at, 14.0, Vector2(skill.distance + 20.0, 0.0)).distance_to(at) > skill.distance + 15.0 \
					and not range(0, int(skill.distance) + 20, 20).any(func(k: int) -> bool: return run._egg_blocks(at + Vector2(k, 0))):
				from = at
	_check(from != Vector2.INF, "房间里有够长的直路")
	if from == Vector2.INF:
		return
	run.player.pos = from
	run.player.invulnerable = 0.0
	var early = _enemy(run, "spider_basic", Vector2(60, 20))
	var last = _enemy(run, "spider_basic", Vector2(skill.distance + 135.0, 0))
	var behind = _enemy(run, "spider_basic", Vector2(-skill.radius - 60.0, 0))
	_tick(run, 1, 0)
	_check(run.player.pos == from and early.hp == 5000.0, "起手时站着")
	var guard := 0
	while run.cards.rush.is_empty() and guard < 60:
		_tick(run)
		guard += 1
	_tick(run, 2)
	_check(run.player.invulnerable > 0.0 and run.player.input_lock > 0.0, "冲的时候无敌、不接受操作")
	_check(not run.cards.use(run, 1, run.player.pos + Vector2.RIGHT), "冲的时候放不了另一张")
	while not run.cards.rush.is_empty() and guard < 120:
		_tick(run)
		guard += 1
	_check(absf(run.player.pos.x - from.x - skill.distance) < 1.0 and absf(run.player.pos.y - from.y) < 1.0, "冲满 %d，实际 %s" % [skill.distance, run.player.pos - from])
	var hit: float = skill.damage * run._damage_multiplier()
	_check(is_equal_approx(5000.0 - early.hp, hit * skill.path_share), "路上的只挨撞那一下 %s" % (5000.0 - early.hp))
	_check(is_equal_approx(5000.0 - last.hp, hit), "终点外圈的只挨砸地 %s" % (5000.0 - last.hp))
	_check(behind.hp == 5000.0, "身后的没事")
	_tick(run, 10)
	_check(run.player.input_lock <= 0.0, "砸完就能动")
	# 回响只再砸一次地，不再冲
	run.enemies.clear()
	run.cards.insert(0, "echo")
	run.cards.deck[0].cd = 0.0
	run.player.pos = from
	_tick(run, 1, 0)
	_tick(run, 45)
	last = _enemy(run, "spider_basic", Vector2(60, 0))
	var stop := run.player.pos
	_tick(run, 30)
	_check(run.player.pos == stop and is_equal_approx(5000.0 - last.hp, hit * 0.35), "回响只在原地再砸一次 %s" % (5000.0 - last.hp))
	# 对着墙冲：停在墙边，人不进墙，当场砸地
	run.enemies.clear()
	run.cards.deck[0].cd = 0.0
	run.player.pos = from
	for i in 400:
		run.player.pos = run._move_player(Vector2(4.0, 0.0))
	var wall := run.player.pos
	var strikes: int = run.cards.strikes
	_tick(run, 1, 0)
	_tick(run, _frames("colossus") + 2)
	_check(run.cards.strikes == strikes + 1 and run.cards.rush.is_empty() and run.player.pos.distance_to(wall) < 8.0, "撞墙当场砸地")
	_check(not run.dungeon.blocks_circle(run.player.pos, 13.0), "没冲进墙里")
	# 冲到一半换房间
	run.cards.clear_field()
	run.cards.deck[0].cd = 0.0
	run.player.pos = from
	run.player.input_lock = 0.0
	_tick(run, 1, 0)
	while run.cards.rush.is_empty() and run.cards.cast.get("left", 0.0) > 0.0:
		_tick(run)
	_check(not run.cards.rush.is_empty(), "又冲起来了")
	run._enter_room(run.dungeon.index, from)
	_check(run.cards.rush.is_empty() and run.cards.cast.is_empty(), "换房间就停下")
	run.enemies.clear()
	_tick(run, 10)
	_check(run.player.input_lock <= 0.0, "换房间后能照常走")


## 守关 Boss 死后掉它的大卡；捡起来弹窗，确认后回到战场
func _boss_drop() -> void:
	for boss: String in ["spider_reaper", "spider_colossus"]:
		var run := _run([])
		var room: Dungeon.Room = run.dungeon.rooms[run.dungeon.index]
		room.guard = boss
		run._drop_room_card(room)
		var drops := room.pickups.filter(func(p: Dictionary) -> bool: return int(p.item) == Run.Pickup.BIG_CARD)
		_check(drops.size() == 1 and Data.big_card(drops[0].big.card).boss == boss, "%s 掉自己的大卡" % boss)
		_check(not run.dungeon.blocks_circle(drops[0].pos, 14.0), "掉在站得到的地方")
		run.player.pos = drops[0].pos
		_check(run.nearby_shop_pickup() == drops[0], "走近能捡")
		run._update_pickups(true)
		_check(run.mode == Run.Mode.CARD and run.card_view.worn and run.cards.deck.size() == 1, "捡起来就装上并展示")
		run.tick(DT, Vector2.ZERO, Vector2.ZERO, false, true, false, false, false, 0)
		_check(run.mode == Run.Mode.PLAY and run.card_view.is_empty(), "确认后回到战场")
	# 忘了捡就过门
	var run := _run([])
	var room: Dungeon.Room = run.dungeon.rooms[run.dungeon.index]
	room.guard = "spider_reaper"
	run._drop_room_card(room)
	run.next_floor()
	_check(run.cards.gained.size() == 1 and run.cards.deck.size() == 1, "忘捡的大卡过门时收走")


## 从头走一遍：进守关房、打死葬刀蛛，门和大卡一起出来，捡卡时碰不到门
func _real_kill() -> void:
	var run := Run.new()
	run.meta.persist = false
	run.start(5, 1)
	for i in run.dungeon.rooms.size():
		if run.dungeon.rooms[i].guard == "spider_reaper":
			run._enter_room(i, run.dungeon.center(i))
	var room: Dungeon.Room = run.dungeon.rooms[run.dungeon.index]
	_check(room.guard == "spider_reaper" and run.enemies.size() == 1, "守关房里是葬刀蛛")
	run.player.max_hp = 100.0
	run.player.hp = 100.0
	run.damage_enemy(run.enemies[0], 99999.0, Vector2.RIGHT, false)
	for i in 60 * 10:
		if room.cleared:
			break
		_tick(run)
	var big := {}
	var gate := {}
	for pickup: Dictionary in room.pickups:
		if int(pickup.item) == Run.Pickup.BIG_CARD:
			big = pickup
		elif int(pickup.item) == Run.Pickup.GATE:
			gate = pickup
	_check(not big.is_empty() and not gate.is_empty(), "打死守关 Boss：大卡和门都出来了")
	if not big.is_empty() and not gate.is_empty():
		_check(big.big.card == "reaper" and big.pos.distance_to(gate.pos) > 60.0, "大卡离门够远")


func _small_drop_and_shop() -> void:
	var run := _run([])
	var room: Dungeon.Room = run.dungeon.rooms[run.dungeon.index]
	room.pickups.clear()
	for i in 60:
		run._drop_room_card(room)
	_check(room.pickups.is_empty(), "没带大卡不掉小卡")
	run = _run([_big(1)])
	room = run.dungeon.rooms[run.dungeon.index]
	var dropped := 0
	for i in 400:
		room.pickups.clear()
		run._drop_room_card(room)
		dropped += room.pickups.size()
	_check(absf(dropped / 400.0 - Data.card_rules().room_small_chance) < 0.08, "战斗房按概率掉小卡 %d/400" % dropped)
	# 商店里的要钱：钱不够买不了，取消不花钱，确认才花
	room.pickups.clear()
	run._add_card_pickup({"item": Run.Pickup.SMALL_CARD, "small": "ember", "price": 16}, run.player.pos)
	run.player.pos = room.pickups[0].pos
	run.player.coins = 5
	run._update_pickups(true)
	_check(run.mode == Run.Mode.PLAY, "金币不足不弹窗")
	run.player.coins = 50
	run._update_pickups(true)
	_check(run.mode == Run.Mode.CARD and run.card_pick == 0, "够钱就选插槽，默认停在空槽")
	run.tick(DT, Vector2.ZERO, Vector2.ZERO, false, false, false, true, false, 0)
	_check(run.mode == Run.Mode.PLAY and run.player.coins == 50 and room.pickups.size() == 1, "取消不花钱，卡还在")
	run._update_pickups(true)
	run.tick(DT, Vector2.ZERO, Vector2.ZERO, false, false, false, false, false, 1)
	_check(run.card_pick == 1, "右移一格")
	run.tick(DT, Vector2.ZERO, Vector2.ZERO, false, true, false, false, false, 0)
	_check(run.player.coins == 34 and run.cards.socket(1) == "ember" and room.pickups.is_empty(), "插进第二格，扣 16 金币")
	run._add_card_pickup({"item": Run.Pickup.SMALL_CARD, "small": "web", "price": 0}, run.player.pos)
	run.player.pos = room.pickups[0].pos
	run._update_pickups(true)
	run.card_pick = 1
	run.tick(DT, Vector2.ZERO, Vector2.ZERO, false, true, false, false, false, 0)
	_check(run.cards.socket(1) == "web" and room.pickups.size() == 1 and room.pickups[0].small == "ember" and room.pickups[0].price == 0, "换下来的留在原地，再捡不要钱")
	# 商店上架
	var shops := 0
	for with_big: bool in [false, true]:
		run = _run([_big(1)])
		if not with_big:
			run.cards.deck.clear()
		for i in run.dungeon.rooms.size():
			if run.dungeon.rooms[i].kind == Dungeon.Kind.SHOP:
				shops += 1
				run._enter_room(i, run.dungeon.center(i))
				var sold: Array = run.dungeon.rooms[i].pickups.filter(func(p: Dictionary) -> bool: return int(p.item) == Run.Pickup.SMALL_CARD)
				_check(sold.size() == (Data.card_rules().shop_small if with_big else 0), "商店上架 %d 张小卡（带大卡 %s）" % [sold.size(), with_big])
				_check(sold.all(func(p: Dictionary) -> bool: return p.price > 0), "商店的小卡要钱")
	_check(shops == 2, "两局都进过商店")


## 每种结束方式：大卡留不留，小卡一定不留
func _endings() -> void:
	for how: String in ["死亡", "通关", "关窗", "放弃"]:
		TestSaves.isolate("soul_cards")
		var run := _run([_big(1)], true)
		run.cards.insert(0, "ember")
		run.cards.take_big(run, _big(0, "colossus"))
		match how:
			"死亡":
				run.player.hp = 0.0
				_tick(run, 80)
				_check(run.mode == Run.Mode.OVER, "死了进结算")
			"通关":
				run.dungeon.depth = Data.theme_floors(run.dungeon.theme) - 1
				run.next_floor()
				_check(run.mode == Run.Mode.WIN, "通关进结算")
			"关窗": run.quit_active_run()
			"放弃": run.quit_active_run(false)
		Meta.flush_writes()
		var saved := Meta.new()
		saved.load_meta()
		var kept := 1 if how == "放弃" else 2
		_check(saved.cards.size() == kept, "%s：收藏里有 %d 张" % [how, saved.cards.size()])
		_check(saved.deck.size() == kept, "%s：新得的有空位就进出战名单" % how)
		_check(saved.cards.all(func(b: Dictionary) -> bool: return not b.has("small")), "%s：存档里没有小卡" % how)
		run = Run.new()
		run.start(6, 1)
		_check(run.cards.deck.size() == kept and range(run.cards.socket_count()).all(func(i: int) -> bool: return run.cards.socket(i) == ""), "%s：下一局大卡还在、插槽全空" % how)


func _collection() -> void:
	TestSaves.isolate("soul_cards")
	var meta := Meta.new()
	meta.keep_cards([_big(1), _big(2), _big(3, "colossus")])
	_check(meta.deck == [1, 3], "同名的只自动带第一张")
	_check(not meta.toggle_deck(2), "同名的第二张带不上")
	_check(meta.toggle_deck(1) and meta.toggle_deck(2) and meta.deck == [3, 2], "收起来就能换另一张")
	_check(not meta.upgrade_card(2), "没余烬升不了")
	meta.ember = 1000
	for cost: int in Data.card_rules().level_costs:
		_check(meta.card_cost(2) == cost and meta.upgrade_card(2), "花 %d 余烬升级" % cost)
	_check(meta.card_of(2).level == SoulCards.max_level() and meta.card_cost(2) == -1 and not meta.upgrade_card(2), "满级不能再升")
	_check(meta.ember == 1000 - 240, "余烬扣对了")
	Meta.flush_writes()
	var saved := Meta.new()
	saved.load_meta()
	_check(saved.cards == meta.cards and saved.deck == meta.deck, "收藏和出战名单存得住")
	_check(SoulCards.clean_bigs([{"card": "已删除"}, 7, {"uid": 4.0, "card": "reaper", "affixes": ["sharp", "没有"], "mural": 99, "level": 99}]) ==
		[{"uid": 4, "card": "reaper", "affixes": ["sharp"] as Array[String], "mural": 2, "level": SoulCards.max_level()}], "坏数据读得回来")


func _crash_resume() -> void:
	TestSaves.isolate("soul_cards")
	var run := _run([_big(1)], true)
	run.cards.insert(1, "echo")
	run.cards.take_big(run, _big(0, "colossus"))
	run.cards.deck[0].cd = 4.0
	var room: Dungeon.Room = run.dungeon.rooms[run.dungeon.index]
	run._add_card_pickup({"item": Run.Pickup.SMALL_CARD, "small": "web", "price": 0}, run.player.pos)
	run._add_card_pickup({"item": Run.Pickup.BIG_CARD, "big": run.cards.roll_big("reaper"), "price": 0}, run.player.pos)
	var ground := room.pickups.duplicate(true)
	var speed := run.player.speed
	run.save_crash_snapshot(-1, true)
	Meta.flush_writes()
	var back := Run.new()
	back.meta.load_meta()
	_check(back.restore_from_crash_save(), "断点续得上")
	_check(back.cards.deck == run.cards.deck and back.cards.gained == run.cards.gained, "大卡、小卡、冷却都在")
	_check(is_equal_approx(back.player.speed, speed), "词条没有重复加")
	_check(back.dungeon.rooms[back.dungeon.index].pickups == ground, "地上的卡还在")
	_check(back.cards.rng.randi() == run.cards.rng.randi(), "抽卡接着原来的随机数")
	# 放弃续玩按阵亡结算，本局得到的大卡照样收进收藏
	var quit_run := Run.new()
	quit_run.meta.load_meta()
	quit_run.abandon_crash_run()
	_check(quit_run.meta.cards.size() == 2, "放弃断点也收得到大卡")
