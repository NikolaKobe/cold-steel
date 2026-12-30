extends SceneTree
## v2.01+：蛛巢第一层固定 1 间商店；商店刷新池含血瓶（回 1 血、8 金、满血不卖）；Boss 房前一间能预知下一间 Boss 房
const Run = preload("res://run.gd")
const Dungeon = preload("res://dungeon.gd")
const DataRegistry = preload("res://data_registry.gd")

var _fails := 0

func _check(ok: bool, msg: String) -> void:
	if not ok:
		_fails += 1
		push_error("FAIL: " + msg)

func _initialize() -> void:
	var vial_seen := 0
	var slots := 0
	var nb := 0
	for seed_value in 80:
		var run = Run.new()
		run.meta.persist = false
		run.start(seed_value, 1)
		var d = run.dungeon
		var shop := -1
		var count := 0
		for i in d.rooms.size():
			if d.rooms[i].kind == Dungeon.Kind.SHOP:
				count += 1
				shop = i
		_check(count == 1, "第一层应固定 1 间商店（seed %d 实得 %d）" % [seed_value, count])
		if shop >= 0:
			run.enemies.clear()
			run._enter_room(shop, d.center())
			var items := 0
			var treasures := {}
			for pk in d.rooms[shop].pickups:
				if int(pk.item) == Run.Pickup.TREASURE:
					treasures[int(pk.treasure)] = true
				elif int(pk.item) >= 0:
					items += 1
					slots += 1
					if str(DataRegistry.item(int(pk.item)).id) == Run.BLOOD_VIAL:
						vial_seen += 1
			_check(items == 3 and treasures.size() == 2, "商店应为 3 件商品 + 2 件不同宝物（seed %d：%d/%d）" % [seed_value, items, treasures.size()])
		for i in d.rooms.size():
			if d.rooms[i].links.has(d.gate) and i != d.gate:
				for r in d.rooms:
					r.visited = false
				d.rooms[i].visited = true
				d.index = i
				_check(d.next_boss_room() == d.gate, "站在下层之门前一间时应能预知这间 Boss 房")
				d.rooms[d.gate].visited = true
				_check(d.next_boss_room() == -1, "进过 Boss 房后不再提前标红")
				nb += 1
	_check(vial_seen > 0, "商店刷新池应能刷出血瓶（%d / %d 格）" % [vial_seen, slots])
	# 血瓶购买：80/100 血 + 20 金 → 买下满血 100/100、12 金、商品消耗；满血不提示、不能买
	var run2 = Run.new()
	run2.meta.persist = false
	run2.start(3, 1)
	run2.enemies.clear()
	var room = run2.dungeon.rooms[run2.dungeon.index]
	room.pickups.clear()
	run2.mode = Run.Mode.PLAY
	run2.player.hp = 80.0
	run2.player.coins = 20
	var at: Vector2 = run2.player.pos + Vector2(20, 0)
	run2._add_pickup(DataRegistry.item_index(Run.BLOOD_VIAL), at, 8)
	_check(not run2.nearby_shop_pickup().is_empty(), "受伤时血瓶应可购买")
	run2._update_pickups(true)
	_check(is_equal_approx(run2.player.hp, 100.0) and run2.player.coins == 12 and room.pickups.is_empty(),
		"买血瓶应回 34 血并封顶、扣 8 金并消耗商品（hp %.1f coins %d）" % [run2.player.hp, run2.player.coins])
	run2._add_pickup(DataRegistry.item_index(Run.BLOOD_VIAL), at, 8)
	_check(run2.nearby_shop_pickup().is_empty(), "满血时血瓶不弹购买提示")
	run2._update_pickups(true)
	_check(run2.player.coins == 12 and room.pickups.size() == 1, "满血时不能买血瓶")
	if _fails == 0:
		print("PASS floor1_rules_test: 第一层固定 1 商店、商店刷新池含血瓶（%d/%d 格）、Boss 房前一间小地图预知红标（%d 例）" % [vial_seen, slots, nb])
	else:
		print("FAIL floor1_rules_test: %d failures" % _fails)
	quit()
