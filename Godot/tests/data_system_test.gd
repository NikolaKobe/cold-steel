extends SceneTree

const Main = preload("res://Main.tscn")
const Run = preload("res://run.gd")
const Dungeon = preload("res://dungeon.gd")
const Data = preload("res://data_registry.gd")
const Meta = preload("res://meta.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("_test")


func _check(condition: bool, description: String) -> void:
	if not condition:
		failures += 1
		push_error(description)


## 持械小怪：靠近 → 前摇锁向 → 扇形命中一次 → 收势；躲到扇形外不掉血，贴身不吃接触伤害
func _test_soldier() -> void:
	for dodge: bool in [false, true]:
		var run := Run.new()
		run.meta.persist = false
		run.start(13)
		run.enemies.clear()
		run.player.pos = Dungeon.CENTER
		run.player.hp = 3.0
		run.player.max_hp = 3.0
		run.player.invulnerable = 0.0
		var enemy := run.spawn_enemy(Run.EnemyType.SKELETON, Dungeon.CENTER + Vector2(110, 0))
		enemy.phase_time = 0.0
		enemy.contact = 0.0
		var phases: Array[int] = []
		var hits := 0
		var hp: float = run.player.hp
		for i in 600:
			run.player.invulnerable = 0.0
			run.update_enemies(1.0 / 120.0)
			if phases.is_empty() or phases[-1] != enemy.phase:
				phases.append(enemy.phase)
			if dodge and enemy.phase == 1:
				run.player.pos = enemy.pos - Vector2.from_angle(enemy.charge_angle) * 24.0
			if run.player.hp < hp:
				hits += 1
				_check(enemy.phase == 2, "Soldier dealt damage outside the strike phase")
				hp = run.player.hp
			if phases.size() == 5:
				break
		_check(phases == [0, 1, 2, 3, 0], "Soldier phase order is %s" % str(phases))
		_check(hits == (0 if dodge else 1), "Soldier hits with dodge=%s: %d" % [dodge, hits])

func _test() -> void:
	preload("res://tests/test_saves.gd").isolate("data_system")
	Data.reload()
	var errors := Data.validate()
	_check(errors.is_empty(), "DataRegistry validation failed: %s" % ", ".join(errors))

	_check(Data.items().size() == 10, "Expected 10 items in items.json (9 奇珍 + 血瓶)")
	_check(Data.item_index(Run.BLOOD_VIAL) >= 0 and bool(Data.item(Data.item_index(Run.BLOOD_VIAL)).get("consumable", false)), "血瓶应为商店专属消耗品")
	_check(Data.treasures().size() == 2 and Data.treasure_index("invisibility_smoke") == 0,
		"treasures.json should expose 隐身烟雾 as the first treasure")
	_check(Data.treasure_index("juxtaposition") == 1 and not bool(Data.treasure_by_id("juxtaposition").passive)
		and is_equal_approx(float(Data.treasure_by_id("juxtaposition").delay), 0.5)
		and is_equal_approx(float(Data.treasure_by_id("juxtaposition").active_duration), 10.0)
		and is_equal_approx(float(Data.treasure_by_id("juxtaposition").cooldown), 30.0),
		"treasures.json should expose 并列 as an active 10s treasure with 0.5s replay delay")
	_check(str(Data.treasure_by_id("invisibility_smoke").name) == "隐身烟雾"
		and is_equal_approx(float(Data.treasure_by_id("invisibility_smoke").opacity), 0.2)
		and is_equal_approx(float(Data.treasure_by_id("invisibility_smoke").stealth_duration), 5.0)
		and is_equal_approx(float(Data.treasure_by_id("invisibility_smoke").cooldown), 10.0),
		"Treasure 隐身烟雾 config values mismatch")
	_check(Data.enemies().size() == 16, "Expected 16 enemies in enemies.json")
	_check(Data.moves().size() == 3, "Expected 3 moves in moves.json")
	_check(Data.theme_count() == 7, "Expected 7 dungeon themes in dungeon.json")
	_check(Data.materials().size() == 13, "Expected 13 materials in materials.json")
	_check(Data.big_cards().size() == 2 and Data.affixes().size() >= Data.card_rules().affix_count and Data.small_cards().size() == 6,
		"Expected 2 big cards, 6 small cards and enough affixes in cards.json")
	_check(Data.big_card_of("spider_reaper").id == "reaper" and Data.big_card_of("spider_basic").is_empty(), "Big cards are looked up by boss")
	for card: Dictionary in Data.big_cards():
		_check(card.skill.phantom.to > card.skill.phantom.from and card.skill.phantom.hit_at >= 0.0, "%s's skill phantom should play its boss's own move" % card.id)
	_check(Data.boss_variants().size() == 3, "Expected 3 boss variants in enemies.json")
	_check(Data.spawn_pool().size() == 11, "Expected 11 entries in spawn_pool")
	_check(Data.spawn_pool().has(Run.EnemyType.SKELETON), "Skeleton must be included in spawn_pool")
	_check(Data.egg_weights().size() == 5, "Expected 5 entries in egg_weights")
	var hub_city := Data.hub_city()
	_check(hub_city.points.size() == 7, "Expected 7 hub city points (6 tabs + gate)")
	_check(hub_city.box_ids.has("terrace") and hub_city.box_ids.has("stairs"), "hub_city must keep terrace and stairs")
	_check(float(hub_city.post.get("max_radius_px", 0.0)) > 0.0 and hub_city.emit_energy.has("lantern"), "hub_city post / emit_energy params should load")
	_check(str(hub_city.boxes[int(hub_city.box_ids.terrace)].top) == "cobble", "hub_city terrace top texture should be cobble")
	_check(not hub_city.boxes[int(hub_city.box_ids.forge)].kit.is_empty(), "hub_city forge should be built from the P3 kit")
	_check(Data.town_sky().looks.size() == 5 and Data.town_sky().preset_hours.has("dawn"), "town_sky looks / preset_hours should load")
	var ps: Dictionary = hub_city.player_sprite
	_check(ps.anims.has("idle") and ps.anims.has("walk") and ps.anims.has("run"), "hub_city player_sprite needs idle/walk/run anims")
	_check(float(ps.run_speed) > float(ps.walk_speed) and float(ps.walk_speed) > 0.0, "hub_city run_speed should exceed walk_speed")
	_check(Data.theme_wall_material(0) == "stone" and Data.theme_wall_material(2) == "bone", "Theme wall_material mismatch")
	_check(Data.theme_egg_material(1) == "chitin", "Theme egg_material mismatch")

	# Verify ID lookups match expected indices and art/color properties
	_check(Data.item_index("frost_talisman") == 7, "frost_talisman index mismatch")
	_check(Data.has_item_art(Data.item_index("frost_jade")), "frost_jade should have art_cell")
	_check(Data.item_art_cell(Data.item_index("frost_jade")) == Vector2i(0, 4), "frost_jade art_cell mismatch")
	_check(Data.enemy_index("boss") == Run.EnemyType.BOSS, "boss index mismatch")
	_check(Data.enemy_index("skeleton") == Run.EnemyType.SKELETON, "skeleton index mismatch")
	_test_soldier()
	_check(Data.move_index("wave") == 2, "wave move index mismatch")
	_check(Data.theme_boss_name(0) == "屠夫" and Data.theme_boss_name(1) == "蜘蛛母后", "boss_name mismatch")

	var run := Run.new()
	run.start(42)

	# 所有普攻招式（包括剑气）从开局即解锁
	var wave_item_idx := Data.item_index("frost_talisman")
	run.player.level = 1
	for m in Data.moves():
		_check(int(m.level) == 1, "Move %s must be unlocked from Lv.1" % m.id)
	_check(not (wave_item_idx in run._item_pool()), "frost_talisman must not appear before dragon branch")

	# Verify all 8 data-driven item modifiers
	var p := run.player
	var base_lifesteal := p.lifesteal
	run.apply_item(Data.item_index("lifesteal_ring"))
	_check(is_equal_approx(p.lifesteal, base_lifesteal + 0.05), "lifesteal_ring failed")

	var base_reach := p.reach
	run.apply_item(Data.item_index("long_bracer"))
	_check(is_equal_approx(p.reach, base_reach + 0.16), "long_bracer failed")

	var base_damage := p.damage
	run.apply_item(Data.item_index("frost_jade"))
	_check(is_equal_approx(p.damage, base_damage + 0.15), "frost_jade failed")

	p.hp = 1.0
	var base_max_hp := p.max_hp
	run.apply_item(Data.item_index("iron_heart"))
	_check(is_equal_approx(p.max_hp, base_max_hp + 1.0) and is_equal_approx(p.hp, p.max_hp), "iron_heart failed")

	var base_crit := p.crit
	run.apply_item(Data.item_index("wrath_eye"))
	_check(is_equal_approx(p.crit, base_crit + 0.08), "wrath_eye failed")

	var base_atk_spd := p.attack_speed
	run.apply_item(Data.item_index("swift_heart"))
	_check(is_equal_approx(p.attack_speed, base_atk_spd + 0.12), "swift_heart failed")

	var base_spd := p.speed
	run.apply_item(Data.item_index("snow_boots"))
	_check(is_equal_approx(p.speed, base_spd + 0.12), "snow_boots failed")

	run.player.branch = Run.BRANCH_DRAGON
	_check(wave_item_idx in run._item_pool(), "frost_talisman must appear after dragon branch")
	var base_wave_w := p.wave_width
	run.apply_item(wave_item_idx)
	_check(is_equal_approx(p.wave_width, base_wave_w + 0.18), "frost_talisman failed")
	run.player.branch = 0

	# 魔族道具池：不出霜纹符，改出血怒符；血怒符让血怒时长 +12%
	var rage_item_idx := Data.item_index("blood_rage_charm")
	_check(not (rage_item_idx in run._item_pool()), "blood_rage_charm must not appear before demon branch")
	run.player.branch = Run.BRANCH_DEMON
	_check(not (wave_item_idx in run._item_pool()), "demon item pool must exclude frost_talisman")
	_check(rage_item_idx in run._item_pool(), "demon item pool must include blood_rage_charm")
	run.apply_item(rage_item_idx)
	run._start_demon_rage()
	_check(is_equal_approx(run.player.buff_max, 20.0 * 1.12), "blood_rage_charm must extend rage duration by 12%")
	run.player.buff_time = 0.0
	run.player.branch = 0

	# 攻速必须同时缩冷却和整段出招时间轴：迅捷之心 +12%、血怒 +50% 都能真实加快出刀
	var aspd_run := Run.new()
	aspd_run.meta.persist = false
	aspd_run.meta.levels = {}
	aspd_run.start(13)
	aspd_run.enemies.clear()
	aspd_run.player.attack_speed = 1.0
	aspd_run.player.buff_time = 0.0
	_check(is_equal_approx(aspd_run.attack_speed_factor(), 1.0), "Base attack speed factor must be 1.0")
	aspd_run.player.attack_speed = 1.12
	aspd_run.apply_item(Data.item_index("swift_heart"))
	_check(is_equal_approx(aspd_run.player.attack_speed, 1.24), "Second swift_heart must stack attack speed")
	aspd_run.player.attack_speed = 1.12
	aspd_run.player.buff_time = 10.0
	_check(is_equal_approx(aspd_run.attack_speed_factor(), 1.68), "Rage x1.5 must multiply with item attack speed")
	aspd_run.start_swing(0)
	_check(is_equal_approx(aspd_run.swing.speed, 1.68), "Swing must lock the current attack speed factor")
	_check(is_equal_approx(aspd_run.player.cooldown, Data.move(0).cooldown / 1.68), "Attack speed must shorten swing cooldown")
	aspd_run.update_swing(0.1)
	_check(is_equal_approx(aspd_run.swing.elapsed, 0.168), "Attack speed must also speed up the swing timeline")
	aspd_run.player.buff_time = 0.0
	aspd_run.start_swing(0)
	_check(is_equal_approx(aspd_run.swing.speed, 1.12), "Item attack speed must apply without rage")
	aspd_run.update_swing(0.1)
	_check(is_equal_approx(aspd_run.swing.elapsed, 0.112), "Item attack speed must speed up the swing timeline too")

	# 龙族所有普攻都会放出剑气，第四下剑气保持原尺寸 ×1.0
	var dg := Run.new()
	dg.meta.persist = false
	dg.meta.levels = {}
	dg.start(11)
	dg.enemies.clear()
	dg.player.branch = Run.BRANCH_DRAGON
	dg.player.wave_width = 1.0
	dg.waves.clear()
	dg.start_swing(0)
	dg.swing.elapsed = Data.move(0).duration * 0.4
	dg.update_swing(0.0)
	_check(dg.waves.size() == 1 and is_equal_approx(dg.waves[0].width, 0.55), "Dragon moon slash must emit a small wave")
	dg.waves.clear()
	dg.start_swing(1)
	dg.swing.elapsed = Data.move(1).duration * 0.4
	dg.update_swing(0.0)
	_check(dg.waves.size() == 1 and is_equal_approx(dg.waves[0].width, 0.75), "Dragon sweep must emit a medium wave")
	dg.waves.clear()
	dg.start_swing(2)
	dg.swing.elapsed = Data.move(2).duration * (float(Data.move(2).wave_release) + 0.02)
	dg.update_swing(0.0)
	_check(dg.waves.size() == 1 and is_equal_approx(dg.waves[0].width, 1.0), "Dragon wave must keep base 1.0 width")
	var normal_run := Run.new()
	normal_run.meta.persist = false
	normal_run.meta.levels = {}
	normal_run.start(12)
	normal_run.enemies.clear()
	normal_run.waves.clear()
	normal_run.start_swing(0)
	normal_run.swing.elapsed = Data.move(0).duration * 0.4
	normal_run.update_swing(0.0)
	_check(normal_run.waves.is_empty(), "Non-dragon moon slash must not emit a wave")

	# 一发剑气穿透多个敌人时：每个敌人都会受伤，但只触发一次卡肉（避免连续顿帧卡顿）
	dg.swing.active = false
	dg.waves.clear()
	dg.enemies.clear()
	dg.player.pos = Vector2(300, 340)
	var wave_targets: Array = []
	for wx in [365.0, 420.0, 475.0]:
		var wt := dg.spawn_enemy(Run.EnemyType.CORPSE, Vector2(wx, 340))
		wt.speed = 0.0
		wt.contact = 999.0
		wt.hp = 999.0
		wt.max_hp = 999.0
		wave_targets.append(wt)
	var stop_flags: Array = []
	dg.material_hit.connect(func(_target, _pos, _dir, _mat, apply_stop): stop_flags.append(apply_stop))
	var pierce_wave := dg._make_shot(Vector2(330, 340), 0.0, 520.0, 10.0, Color.WHITE, 2.0)
	pierce_wave.pierce = true
	pierce_wave.width = 1.0
	dg.waves.append(pierce_wave)
	for i in 40:
		dg.tick(1.0 / 60.0, Vector2.ZERO, Vector2(700, 340), false, false, false, false, false, 0)
	_check(stop_flags.size() >= 3 and stop_flags.count(true) == 1, "A piercing wave must trigger hit-stop only once across multiple enemies")
	var all_wave_hit := true
	for wt in wave_targets:
		if wt.hp >= 999.0:
			all_wave_hit = false
	_check(all_wave_hit, "A piercing wave must still damage every enemy it crosses")

	# 普攻击杀敌人：魔息 +1；非普攻来源（如影袭）不触发
	run.player.branch = 0
	run.player.breath_demon = 0.0
	var basic_target := run.spawn_enemy(Run.EnemyType.CORPSE, Vector2(400, 300))
	basic_target.hp = 1.0
	run.damage_enemy(basic_target, 5.0, Vector2.ZERO, false, true)
	_check(is_equal_approx(run.player.breath_demon, 1.0), "Basic attack kill must grant +1 demon breath")
	var skill_target := run.spawn_enemy(Run.EnemyType.CORPSE, Vector2(430, 300))
	skill_target.hp = 1.0
	run.damage_enemy(skill_target, 5.0, Vector2.ZERO, false, false)
	_check(is_equal_approx(run.player.breath_demon, 1.0), "Non-basic kill must not grant demon breath")

	# 魔族重击四连独立数据表：4 段循环、第三段不再放剑气、第四段为长收招跃起下砸
	_check(Data.demon_moves().size() == 4, "Expected 4 demon moves in demon_moves.json")
	_check(Data.demon_move_index("demon_heavy_slam") == 3, "demon_heavy_slam index mismatch")
	for dm in Data.demon_moves():
		_check(int(dm.level) == 1, "Demon move %s must be unlocked from Lv.1" % dm.id)
	_check(absf(float(Data.demon_move(0).duration) - 22.0 / 30.0) < 0.001, "Demon Heavy_A duration must match 23 frames @30fps")
	_check(absf(float(Data.demon_move(3).duration) - 56.0 / 30.0) < 0.001, "Demon Heavy_D duration must match 57 frames @30fps")
	var demon_run := Run.new()
	demon_run.meta.persist = false
	demon_run.meta.levels = {}
	demon_run.start(13)
	demon_run.enemies.clear()
	demon_run.player.level = 12
	demon_run.player.branch = Run.BRANCH_DEMON
	for i in 4:
		demon_run.waves.clear()
		demon_run.start_swing(i)
		_check(demon_run.swing.move == i and demon_run.player.next_move == (i + 1) % 4,
			"Demon combo must cycle 0..3 at move %d" % i)
		var dmove: Dictionary = Data.demon_move(i)
		demon_run.swing.elapsed = dmove.duration * (float(dmove.contact_start) + 0.02)
		demon_run.update_swing(0.0)
		_check(demon_run.waves.is_empty(), "Demon heavy combo must not emit a wave at move %d" % i)
	var normal_run2 := Run.new()
	normal_run2.meta.persist = false
	normal_run2.meta.levels = {}
	normal_run2.start(14)
	normal_run2.player.branch = 0
	normal_run2.start_swing(2)
	_check(normal_run2.player.next_move == 0 and normal_run2.combo_move_count() == 3,
		"Non-demon combo must stay on the base 3-move cycle")

	# 手机购买：轻触商品不再成交；必须靠近并触发购买输入；金币不足不扣款
	var shop_run := Run.new()
	shop_run.meta.persist = false
	shop_run.meta.levels = {}
	shop_run.start(15)
	shop_run.enemies.clear()
	shop_run.dungeon.rooms[shop_run.dungeon.index].pickups.clear()
	shop_run.mode = Run.Mode.PLAY
	shop_run.player.coins = 12
	var shop_pos := shop_run.player.pos + Vector2(20.0, 0.0)
	shop_run._add_pickup(0, shop_pos, 5)
	_check(not shop_run.nearby_shop_pickup().is_empty(), "Nearby shop pickup must be detected for the buy button")
	shop_run.buy_target = shop_pos
	shop_run._update_pickups(false)
	_check(shop_run.player.coins == 12 and shop_run.player.inventory.is_empty()
		and not shop_run.dungeon.rooms[shop_run.dungeon.index].pickups.is_empty(),
		"Tap target must not buy a shop item on mobile anymore")
	shop_run._update_pickups(true)
	_check(shop_run.player.coins == 7 and shop_run.player.inventory.has(0)
		and shop_run.dungeon.rooms[shop_run.dungeon.index].pickups.is_empty(),
		"Pressing buy near a shop item must purchase it")
	shop_run._add_pickup(1, shop_run.player.pos + Vector2(120.0, 0.0), 5)
	_check(shop_run.nearby_shop_pickup().is_empty(), "Far shop pickup must not show the buy button")
	shop_run._update_pickups(true)
	_check(shop_run.player.coins == 7 and shop_run.player.inventory.size() == 1,
		"Pressing buy far away must not purchase")
	shop_run.dungeon.rooms[shop_run.dungeon.index].pickups.clear()
	shop_run._add_pickup(1, shop_run.player.pos + Vector2(10.0, 0.0), 99)
	shop_run._update_pickups(true)
	_check(shop_run.player.coins == 7 and shop_run.player.inventory.size() == 1
		and not shop_run.dungeon.rooms[shop_run.dungeon.index].pickups.is_empty(),
		"Insufficient coins must not buy the item")

	# 血脉觉醒后的层不再生成奇遇房
	run.dungeon.generate(0, run.rng, false)
	var no_event := true
	for room in run.dungeon.rooms:
		if room.kind == Dungeon.Kind.EVENT:
			no_event = false
	_check(no_event, "no EVENT room should be generated after bloodline awakening")

	# Verify enemy spawning, depth scaling, XP gain, and splitter spawn from JSON
	run.enemies.clear()
	run.dungeon.depth = 2
	var wisp := run.spawn_enemy(Run.EnemyType.WISP, Vector2(500, 300))
	_check(wisp.id == "wisp" and is_equal_approx(wisp.max_hp, 9.0 * (1.0 + 0.38 * 2)), "wisp depth scaling mismatch")
	var before_xp := run.player.xp
	run.damage_enemy(wisp, 999.0, Vector2.RIGHT * 50.0, false)
	_check(wisp.hp <= 0.0 and run.player.xp > before_xp, "Enemy kill XP failed")

	run.enemies.clear()
	var splitter := run.spawn_enemy(Run.EnemyType.SPLITTER, Vector2(600, 300))
	run.damage_enemy(splitter, 999.0, Vector2.ZERO, false)
	for i in 2:
		run.update_enemies(Run.DT)
	_check(run.enemies.size() == 3 and run.enemies[1].id == "mini", "Splitter JSON spawn failed")

	# Verify Cobweb spans 4 floors (free, free, free, fixed lair) & Bloodstone 3-floor block
	_check(Data.theme_floors(0) == 3 and Data.theme_floors(1) == 4 and Data.theme_floors(2) == 1, "Theme floors mismatch")
	for depth in 4:
		run.dungeon.generate(depth, run.rng)
		var bosses := run.dungeon.rooms.filter(func(r: Dungeon.Room) -> bool: return r.kind == Dungeon.Kind.BOSS)
		_check(run.dungeon.theme == 1 and run.dungeon.has_boss() == (depth == 3) and bosses.size() == (1 if depth == 3 else 0), "Cobweb floor %d has the wrong rooms" % (depth + 1))
	_check(run.dungeon.rooms.size() == 1 and run.dungeon.rooms[0].lair, "Cobweb floor 4 must be the lair alone")
	run.dungeon.generate(0, run.rng)
	# 蛛巢前三层越往下房间越多、越绕：每层 300 个种子
	var shape_of := []
	for depth in 3:
		var least := 99
		var most := 0
		var ends := 0.0
		var longest := 0.0
		var loops := 0.0
		var share := 9.0                         # 最远的房间要走过几成房间
		var doors := [0, 0, 0, 0, 0]
		for seed_value in 300:
			var maze := Dungeon.new()
			var dice := RandomNumberGenerator.new()
			dice.seed = seed_value
			maze.forced_start_theme = 1
			maze._roll_themes(dice)
			maze.theme = 1
			maze.depth = depth
			var rule := Data.theme_floor_rule(1, depth)
			maze._grow_rooms(rule, dice)
			maze._deal_specials(rule.specials, dice, true)
			var count := maze.rooms.filter(func(r: Dungeon.Room) -> bool: return r.kind in [Dungeon.Kind.START, Dungeon.Kind.FIGHT]).size()     # 奖励房不占名额
			least = mini(least, count)
			most = maxi(most, count)
			var steps := Array(maze._steps_from(0))
			_check(not steps.has(-1), "Every room must be reachable (floor %d seed %d)" % [depth + 1, seed_value])
			var cells := {}
			var links := 0
			for room in maze.rooms:
				cells[room.cell] = true
				links += room.links.size()
				ends += 1.0 if room.links.size() == 1 else 0.0
				for other in room.links:
					_check((maze.rooms[other].cell - room.cell).length_squared() == 1 and maze.rooms[other].links.has(maze.rooms.find(room)), "Links must join neighbours both ways")
			_check(cells.size() == maze.rooms.size(), "Two rooms share a cell")
			for kind in [Dungeon.Kind.TREASURE, Dungeon.Kind.SHOP, Dungeon.Kind.REST, Dungeon.Kind.EVENT]:
				var key: String = {Dungeon.Kind.TREASURE: "treasure", Dungeon.Kind.SHOP: "shop", Dungeon.Kind.REST: "rest", Dungeon.Kind.EVENT: "event"}[kind]
				var due := int(rule.specials.get(key, 0))
				_check(maze.rooms.filter(func(r: Dungeon.Room) -> bool: return r.kind == kind).size() == due, "Wrong number of %s rooms on floor %d" % [key, depth + 1])
			var route := maze._route()
			_check(maze.rooms[maze.gate].kind == Dungeon.Kind.FIGHT and steps.max() == steps[maze.gate] and steps.count(steps.max()) == 1, "The gate must be in the one farthest room (floor %d seed %d)" % [depth + 1, seed_value])
			_check(route.size() == steps[maze.gate] + 1 and route.slice(1).all(func(i: int) -> bool: return maze.rooms[i].kind == Dungeon.Kind.FIGHT), "No reward room may sit on the way to the gate (floor %d seed %d)" % [depth + 1, seed_value])
			longest += steps.max()
			share = minf(share, float(steps[maze.gate]) / count)
			for room in maze.rooms:
				doors[room.links.size()] += 1
			loops += links / 2 - maze.rooms.size() + 1
		_check([least, most] == [[6, 8], [10, 15], [18, 24]][depth], "Floor %d has %d to %d rooms" % [depth + 1, least, most])
		shape_of.append([ends / 300.0, longest / 300.0, loops / 300.0])
		_check(share >= 0.65, "Floor %d: the way to the gate is too short, %.2f of the fight rooms" % [depth + 1, share])
		_check(doors[4] == 0, "No room may have four doors")
		var all: float = doors.reduce(func(sum: int, v: int) -> int: return sum + v, 0)
		_check(doors[3] / all < 0.3, "Too many rooms with three doors on floor %d" % (depth + 1))
		print("floor %d: %d-%d fight rooms, dead ends %.1f, gate %.1f rooms away (at least %d%% of the fight rooms), loops %.1f, rooms with 1/2/3 doors %d%%/%d%%/%d%%" % [depth + 1, least, most, ends / 300.0, longest / 300.0, int(share * 100), loops / 300.0, roundi(doors[1] / all * 100), roundi(doors[2] / all * 100), roundi(doors[3] / all * 100)])
	# 战争迷雾：地图只给出去过的房间，没去过的一点不漏
	var fog := Dungeon.new()
	var fog_dice := RandomNumberGenerator.new()
	fog_dice.seed = 7
	fog.forced_start_theme = 1
	fog.generate(0, fog_dice)
	fog.generate(2, fog_dice)
	var walked := [0]
	for i in 12:
		var map := fog.seen_map()
		_check(map.rooms.size() == walked.size() and map.rooms.all(func(r: int) -> bool: return walked.has(r)), "The map must show visited rooms only")
		_check(map.links.all(func(l: Array) -> bool: return walked.has(l[0]) and walked.has(l[1])), "Links to unseen rooms must stay hidden")
		_check(map.exits.size() == walked.reduce(func(sum: int, r: int) -> int: return sum + fog.rooms[r].links.filter(func(l: int) -> bool: return not walked.has(l)).size(), 0), "Every unexplored door must show as a stub")
		var xs := walked.map(func(r: int) -> int: return fog.rooms[r].cell.x)
		var ys := walked.map(func(r: int) -> int: return fog.rooms[r].cell.y)
		_check(map.area.size == Vector2(xs.max() - xs.min(), ys.max() - ys.min()), "The map must not give away the size of the floor")
		for r: int in walked:
			_check(map.area.grow(0.1).has_point(fog.rooms[r].cell), "The map must frame every visited room")
		var next: int = map.exits.map(func(way: Array) -> int: return fog.neighbor_in(way[1], way[0]))[0]
		fog.enter(next)
		walked.append(next)
	var awake := Dungeon.new()                   # 已觉醒血脉：没有奇遇房，也不多出战斗房
	for seed_value in 40:
		var dice := RandomNumberGenerator.new()
		dice.seed = seed_value
		awake.forced_start_theme = 1
		awake.generate(0, dice)
		awake.generate(2, dice, false)
		var fights := awake.rooms.filter(func(r: Dungeon.Room) -> bool: return r.kind in [Dungeon.Kind.START, Dungeon.Kind.FIGHT]).size()
		_check(fights >= 18 and fights <= 24 and awake.rooms.size() == fights + 5, "Awakened floors must keep the fight room count")
	for i in 3:
		_check(shape_of[0][i] < shape_of[1][i] and shape_of[1][i] < shape_of[2][i], "Deeper floors must be more tangled: %s" % [shape_of])

	# 副本各打各的：选了哪个就只有它自己的层；所有怪在某个副本里都还刷得出来
	var seen := {}
	for theme in Data.themes().size():
		run.start(42, theme)
		var floors := Data.theme_floors(theme)
		_check(run.dungeon.floor_count() == floors, "Dungeon %d must only have its own floors" % theme)
		for depth in floors:
			run._start_floor(depth)
			var bosses := run.dungeon.rooms.filter(func(r: Dungeon.Room) -> bool: return r.kind == Dungeon.Kind.BOSS)
			_check(run.dungeon.theme == theme and bosses.size() == (1 if depth == floors - 1 else 0), "Dungeon %d floor %d has the wrong rooms" % [theme, depth + 1])
			_check(theme == 1 or run.dungeon.rooms.any(func(r: Dungeon.Room) -> bool: return r.kind == Dungeon.Kind.SHOP), "Dungeon %d floor %d has no shop" % [theme, depth + 1])
			for enemy in run._pick_spawns(200.0):
				seen[enemy] = true
	for enemy: int in Data.spawn_pool():
		_check(seen.has(enemy), "%s never spawns in any dungeon" % Data.enemy(enemy).id)
	run.start(42, 0)
	run._start_floor(2)
	for i in run.dungeon.rooms.size():
		if run.dungeon.rooms[i].kind == Dungeon.Kind.BOSS:
			run._enter_room(i, Dungeon.START)
			_check(run.enemies.size() == 1 and run.enemies[0].display_name == "屠夫", "Theme 0 boss_name mismatch")
			break
	run.start(42)

	# Verify events.json & meta.json tables
	_check(Data.events().size() == 10, "Expected 10 events in events.json")
	_check(Data.meta_nodes().size() == 10, "Expected 10 meta nodes in meta.json")
	for ev in Data.events():
		_check(ev.opts.size() == 2, "Event %s must have 2 options" % ev.id)

	# Event room: every floor has one, choosing an option changes breath and reopens the room
	run.dungeon.generate(0, run.rng)
	var event_idx := -1
	for i in run.dungeon.rooms.size():
		if run.dungeon.rooms[i].kind == Dungeon.Kind.EVENT:
			event_idx = i
			break
	_check(event_idx >= 0, "Floor 1 must contain an EVENT room")
	if event_idx >= 0:
		run._enter_room(event_idx, run.dungeon.center(event_idx))
		_check(run.mode == Run.Mode.EVENT and run.event_index >= 0, "Entering event room must open EVENT mode")
		var before_breath := run.player.breath_dragon + run.player.breath_demon
		run.tick(Run.DT, Vector2.ZERO, Vector2.ZERO, false, true, false, false, false, -1)
		_check(run.mode == Run.Mode.PLAY and run.event_index == -1, "Choosing an event option must return to PLAY")
		_check(run.player.breath_dragon + run.player.breath_demon > before_breath, "Event option must change breath")

	# 血脉气息达到阈值就觉醒，与等级无关；十级本身不再触发分支
	var run_below := Run.new()
	run_below.meta.persist = false
	run_below.start(9)
	run_below.player.level = 9
	run_below.player.xp = run_below.player.xp_need - 1.0
	run_below._gain_xp(5.0)
	_check(run_below.player.level == 10 and run_below.player.branch == 0
		and run_below.mode == Run.Mode.PLAY,
		"Reaching Lv.10 without enough breath must not unlock a bloodline")
	var run_meta := Run.new()
	run_meta.meta.persist = false
	run_meta.meta.levels = {}
	run_meta.meta.ember = 1000
	run_meta.start(7)
	run_meta.add_breath(59.0, 0.0)
	_check(run_meta.player.branch == 0, "Breath below threshold must not awaken a bloodline")
	run_meta.add_breath(2.0, 0.0)
	_check(run_meta.player.branch == Run.BRANCH_DRAGON and run_meta.mode == Run.Mode.PLAY
		and run_meta.banner.begins_with("血脉觉醒"),
		"Dragon breath reaching threshold must awaken the dragon bloodline with a banner")
	var run_demon := Run.new()
	run_demon.meta.persist = false
	run_demon.start(8)
	run_demon.add_breath(0.0, 60.0)
	_check(run_demon.player.branch == Run.BRANCH_DEMON and run_demon.banner.begins_with("血脉觉醒"),
		"Demon breath reaching threshold must awaken the demon bloodline with a banner")
	run_meta.player.dash_dir = Vector2.RIGHT
	run_meta.swing.active = false
	run_meta._on_dash_end()
	_check(not run_meta.swing.active, "Dragon dash-end wave must stay locked without meta node D3")
	_check(run_meta.meta.buy("D1") and run_meta.meta.level_of("D1") == 1, "Meta D1 buy failed")
	_check(not run_meta.meta.can_buy("M2"), "M2 must require M1")
	_check(run_meta.meta.buy("D3"), "Meta D3 buy failed")
	run_meta.swing.active = false
	run_meta._on_dash_end()
	_check(run_meta.swing.active, "D3 must unlock dragon dash-end wave")
	run_meta.swing.active = false
	run_meta.player.dash_cancel = true
	run_meta._on_dash_end()
	_check(not run_meta.swing.active and not run_meta.player.dash_cancel,
		"D3 auto wave must stay suppressed after a dodge that canceled an attack")
	run_meta.player.level = 20
	run_meta._apply_branch_growth()
	_check(is_equal_approx(run_meta.player.charge_speed, 1.3),
		"D1 Lv.1 must add +1%% charge speed per level after Lv.10, got %f" % run_meta.player.charge_speed)
	run_meta.meta.ember = 0
	_check(run_meta.meta.settle(100, false, 3, 2) == 50, "Death settle must keep 50% ember")

	# Verify Main scene instantiates and draws HUD/rewards/play cleanly with migrated DataRegistry
	var scene := Main.instantiate()
	root.add_child(scene)
	await process_frame
	var dash_keys: Array[int] = []
	for event in InputMap.action_get_events(&"dash"):
		if event is InputEventKey:
			dash_keys.append((event as InputEventKey).physical_keycode)
	_check(KEY_SHIFT in dash_keys and KEY_L in dash_keys, "Dodge action must be bound to both Shift and L")
	scene.run.start(123)
	for i in 5:
		await physics_frame

	# Verify collision material hit feedback across flesh, metal, chitin (egg), and spirit
	var main_run: Run = scene.run
	var fb = scene.combat_feedback
	fb.clear()
	var flesh_target := main_run.spawn_enemy(Run.EnemyType.CASTER, Dungeon.CENTER + Vector2(60, 0))
	main_run.damage_enemy(flesh_target, 5.0, Vector2.RIGHT * 80.0, false)
	var flesh_impact = fb._impacts.get(flesh_target)
	_check(flesh_impact != null and flesh_impact.material_id == "flesh" and flesh_impact.blood and not flesh_impact.spark and not flesh_impact.armored,
		"Flesh enemy should emit blood-only flesh material impact")
	_check(fb._flesh_player.playing, "Flesh material hit should play flesh sound")

	fb.clear()
	var metal_target := main_run.spawn_enemy(Run.EnemyType.GUARDIAN, Dungeon.CENTER + Vector2(90, 0))
	main_run.damage_enemy(metal_target, 5.0, Vector2.RIGHT * 80.0, false)
	var metal_impact = fb._impacts.get(metal_target)
	_check(metal_impact != null and metal_impact.material_id == "metal" and not metal_impact.blood and metal_impact.spark and metal_impact.armored,
		"Metal enemy should emit spark-only metal material impact")
	_check(fb._metal_player.playing, "Metal material hit should play metal sound")

	fb.clear()
	var egg := Dungeon.Egg.new()
	egg.pos = Dungeon.CENTER + Vector2(40, 40)
	main_run._damage_egg(egg, Vector2.RIGHT)
	var egg_impact = fb._impacts.get(egg)
	_check(egg_impact != null and egg_impact.material_id == "chitin" and egg_impact.blood and egg_impact.spark and not fb.holds_impact_target(egg),
		"Egg hit should emit chitin impact with blood and sparks without freezing combat")
	_check(fb._sound_players["chitin"].playing and not fb._flesh_player.playing, "Chitin hit should play its own sound")
	for mat: Dictionary in Data.materials():
		_check(fb._sound_players.has(mat.sound_key) and fb._sound_players[mat.sound_key].stream != null, "Material %s has no hit sound of its own" % mat.id)

	# 岩甲蛛：正面是石头、砍不动，背面是肉；吸血只对血肉之躯有效
	for kind: String in Data.spider_rig().kinds:
		_check(Data.enemy(Data.enemy_index("spider_" + kind)).id == "spider_" + kind, "Spider %s is missing from enemies.json" % kind)
	main_run.player.lifesteal = 0.1
	main_run.player.max_hp = 100.0
	var strike := func(id: String, push: Vector2, phase := 0) -> Array:
		fb.clear()
		var foe := main_run.spawn_enemy(Data.enemy_index(id) as Run.EnemyType, Dungeon.CENTER + Vector2(90, 0))
		foe.facing = Vector2.LEFT
		foe.phase = phase
		main_run.player.hp = 5.0
		var full := foe.hp
		main_run.damage_enemy(foe, 5.0, push, false)
		return [fb._impacts[foe].material_id, full - foe.hp, main_run.player.hp - 5.0]
	_check(strike.call("spider_rock", Vector2.RIGHT * 80.0) == ["stone", 0.0, 0.0], "Rock spider front must be immune stone")
	_check(fb._sound_players["stone"].playing, "Rock spider front should sound like stone")
	var back: Array = strike.call("spider_rock", Vector2.LEFT * 80.0)
	_check(back[0] == "flesh" and is_equal_approx(back[1], 5.0) and is_equal_approx(back[2], 0.5), "Rock spider back must be flesh and feed lifesteal")
	_check(strike.call("skeleton", Vector2.RIGHT * 80.0) == ["shield", 0.0, 0.0], "Skeleton shield must block the front")
	for phase in [1, 2, 3]:
		_check(strike.call("skeleton", Vector2.RIGHT * 80.0, phase)[1] > 0.0, "Skeleton must be open while attacking")
	for id: String in ["wisp", "guardian", "spider_basic"]:
		var dry: Array = strike.call(id, Vector2.RIGHT * 80.0)
		_check(dry[0] == {"wisp": "spirit", "guardian": "metal", "spider_basic": "chitin"}[id], "%s front material mismatch" % id)
		_check(dry[1] > 0.0 and is_zero_approx(dry[2]), "Lifesteal must not work on %s" % id)
	_check(strike.call("skeleton", Vector2.LEFT * 80.0)[0] == "bone", "Skeleton back must be bone")
	_check(strike.call("caster", Vector2.RIGHT * 80.0)[2] > 0.0 and is_zero_approx(strike.call("corpse", Vector2.RIGHT * 80.0)[2]), "Lifesteal must work on flesh")
	main_run.player.lifesteal = 0.0
	main_run.player.buff_time = 10.0
	for id: String in ["caster", "corpse", "spider_basic", "wisp", "guardian"]:
		var gain: float = strike.call(id, Vector2.RIGHT * 80.0)[2]
		_check(is_equal_approx(gain, 0.09 if id in ["caster", "spider_basic"] else 0.0), "Rage heal on %s is %f" % [id, gain])
	_check(is_zero_approx(strike.call("skeleton", Vector2.RIGHT * 80.0)[2]), "Rage must not heal from a blocked hit")
	main_run.player.buff_time = 0.0

	# 盾连续挡 3 下就破防，过一阵恢复；中间停手就重新算
	main_run.enemies.clear()
	var guard := main_run.spawn_enemy(Run.EnemyType.SKELETON, main_run.player.pos + Vector2(400, 0))
	var front: Dictionary = Data.enemy(guard.type).front
	var hit := func() -> float:
		var before := guard.hp
		guard.phase = 0
		guard.facing = Vector2.LEFT
		main_run.damage_enemy(guard, 2.0, Vector2.RIGHT, false)
		return before - guard.hp
	var wait := func(seconds: float) -> void:
		for i in ceili(seconds / Run.DT):
			main_run.update_enemies(Run.DT)
	_check([hit.call(), hit.call(), hit.call(), hit.call()] == [0.0, 0.0, 0.0, 2.0], "Shield must break after three blocks")
	_check(Run.Enemy.from_save_dict(guard.to_save_dict()).guard_broken, "Broken guard must survive saving")
	wait.call(float(front.broken_time) + 0.05)
	_check([hit.call(), hit.call()] == [0.0, 0.0], "Shield must recover after a while")
	wait.call(float(front.block_reset) + 0.05)
	_check([hit.call(), hit.call(), hit.call(), hit.call()] == [0.0, 0.0, 0.0, 2.0], "Block count must reset when left alone")

	# 葬刀蛛腿部与镰刀臂为金属材质，命中播放金属受击音且倍率生效
	fb.clear()
	var reaper := main_run.spawn_enemy(Run.EnemyType.SPIDER_REAPER, Dungeon.CENTER + Vector2(120, 0))
	reaper.charge_angle = 0.0
	var r_spec := ReaperAi.spec_of(reaper)
	var leg_world: Vector2 = reaper.pos + ReaperAi.to_map(Vector2(-5.0, 27.5) * float(r_spec.scale), r_spec)
	var leg_hz := ReaperAi.hit_in_arc(reaper, leg_world + Vector2(0, 35), -PI * 0.5, 60.0, deg_to_rad(50.0))
	var r_hp_before := reaper.hp
	main_run.damage_enemy(reaper, 20.0, Vector2.UP * 80.0, false, false, true, leg_hz)
	var reaper_impact = fb._impacts.get(reaper)
	_check(leg_hz.get("id", "") == "leg" and is_equal_approx(r_hp_before - reaper.hp, 3.0), "Reaper leg hit must deal 15% damage")
	_check(reaper_impact != null and reaper_impact.material_id == "metal" and reaper_impact.armored and reaper_impact.spark and not reaper_impact.blood,
		"Reaper leg hit must emit spark-only metal material impact")
	_check(fb._metal_player.playing, "Reaper leg hit must play metal hit sound")
	_check(not bool(Data.material("flesh").spark) and not bool(Data.material("dead_flesh").spark),
		"All flesh materials must disable sparks")
	var abd_world: Vector2 = reaper.pos + ReaperAi.to_map(Vector2(-10.1, 0.8) * float(r_spec.scale), r_spec)
	var abd_hz := ReaperAi.hit_in_arc(reaper, abd_world + Vector2(-45, 0), 0.0, 60.0, deg_to_rad(50.0))
	main_run.damage_enemy(reaper, 10.0, Vector2.RIGHT * 80.0, false, false, true, abd_hz)
	var abd_impact = fb._impacts.get(reaper)
	_check(abd_hz.get("id", "") == "abdomen" and abd_impact != null and abd_impact.material_id == "flesh" and abd_impact.blood and not abd_impact.spark,
		"Reaper abdomen hit must emit blood-only flesh impact")
	var head_world: Vector2 = reaper.pos + ReaperAi.to_map(Vector2(5.0, 0.0) * float(r_spec.scale), r_spec)
	var head_hz := ReaperAi.hit_in_arc(reaper, head_world + Vector2(20, 0), PI, 35.0, deg_to_rad(45.0))
	main_run.damage_enemy(reaper, 10.0, Vector2.LEFT * 80.0, false, false, true, head_hz)
	var head_impact = fb._impacts.get(reaper)
	_check(head_hz.get("id", "") == "head" and head_impact != null and head_impact.material_id == "chitin" and head_impact.blood and head_impact.spark,
		"Reaper head hit must emit chitin impact with blood and sparks")

	# 主角动作音效表与触发校验
	var hero_audio = scene.hero_audio
	_check(hero_audio != null, "Main scene should mount HeroAudio")
	for spec: Dictionary in Data.hero_sounds():
		var sid := str(spec.id)
		_check(hero_audio._players.has(sid) and hero_audio._players[sid].stream != null,
			"Hero sound '%s' failed to load audio stream" % sid)
	for mv: Dictionary in Data.moves():
		_check(not Data.hero_move_sound(str(mv.id)).is_empty(),
			"Base move '%s' is missing hero sound mapping" % str(mv.id))
	for mv: Dictionary in Data.demon_moves():
		_check(not Data.hero_move_sound(str(mv.id)).is_empty(),
			"Demon move '%s' is missing hero sound mapping" % str(mv.id))
	hero_audio.played_count.clear()
	hero_audio.advance(1.0)
	main_run.player.branch = 0
	main_run.start_swing(0)
	_check(int(hero_audio.played_count.get("swing_slash", 0)) == 0, "Hero slash should wait for swing cue")
	main_run.update_swing(0.18)
	_check(int(hero_audio.played_count.get("swing_slash", 0)) == 1, "Hero slash should play swing_slash at cue time")
	main_run._start_dash(Vector2.RIGHT)
	_check(int(hero_audio.played_count.get("dash", 0)) == 1, "Hero dash should play dash")
	main_run.player.invulnerable = 0.0
	main_run.player.stealth_time = 0.0
	main_run.player.hp = 5.0
	main_run.hurt_player(1.0)
	_check(int(hero_audio.played_count.get("hero_hurt", 0)) == 1, "Hero hurt should play hero_hurt")
	main_run._start_demon_rage()
	_check(int(hero_audio.played_count.get("rage_start", 0)) == 1, "Demon rage should play rage_start")
	main_run._trigger_smoke_impact()
	_check(int(hero_audio.played_count.get("smoke_cast", 0)) == 1, "Smoke cast should play smoke_cast")
	main_run.player.treasures = {"juxtaposition": true}
	main_run.player.jux_time = 0.0
	main_run.player.treasure_cds.clear()
	main_run._try_use_juxtaposition()
	_check(int(hero_audio.played_count.get("jux_start", 0)) == 1, "Juxtaposition should play jux_start")
	main_run.player.buff_time = 0.0
	hero_audio.update_footstep(0.10, 140.0, 18.0, false)
	_check(int(hero_audio.played_count.get("step_stone", 0)) == 1, "Walking should play step_stone")
	hero_audio.clear()

	# 现有怪物与 Boss 音效表校验
	var enemy_audio = scene.enemy_audio
	_check(enemy_audio != null, "Main scene should mount EnemyAudio")
	for spec: Dictionary in Data.enemy_sounds():
		var sid := str(spec.id)
		_check(enemy_audio._players.has(sid) and enemy_audio._players[sid].stream != null,
			"Enemy sound '%s' failed to load audio stream" % sid)
	enemy_audio.played_count.clear()
	enemy_audio.advance(2.0)
	var bslam := main_run.spawn_enemy(Run.EnemyType.BOSS, main_run.player.pos + Vector2(300, 0))
	main_run._boss_slam(bslam, false)
	_check(int(enemy_audio.played_count.get("boss_slam", 0)) == 1, "Boss slam should play boss_slam")
	enemy_audio.clear()

	fb.clear()
	var spirit_target := RefCounted.new()
	fb.on_material_hit(spirit_target, Dungeon.CENTER, Vector2.UP, "spirit")
	var spirit_impact = fb._impacts.get(spirit_target)
	_check(spirit_impact != null and spirit_impact.material_id == "spirit" and not spirit_impact.blood,
		"Spirit material impact mismatch")

	# 两个 dash 键的按下沿：按住 Shift 奔跑时按 L 仍能触发闪避（反向同理）
	fb.clear()
	main_run.enemies.clear()
	main_run.mode = Run.Mode.PLAY
	main_run.player.hp = main_run.player.max_hp
	main_run.player.invulnerable = 0.0
	main_run.player.dash_time = 0.0
	main_run.player.dash_cooldown = 0.0
	scene.boot_guard = 0.0

	var shift_down := InputEventKey.new()
	shift_down.physical_keycode = KEY_SHIFT
	shift_down.keycode = KEY_SHIFT
	shift_down.pressed = true
	Input.parse_input_event(shift_down)
	Input.flush_buffered_events()
	await physics_frame
	await physics_frame
	_check(main_run.player.dash_time > 0.0, "Shift press must trigger dodge")
	for i in 12:
		await physics_frame
	main_run.player.dash_cooldown = 0.0
	main_run.player.dash_time = 0.0

	var l_down := InputEventKey.new()
	l_down.physical_keycode = KEY_L
	l_down.keycode = KEY_L
	l_down.pressed = true
	Input.parse_input_event(l_down)
	Input.flush_buffered_events()
	await physics_frame
	await physics_frame
	_check(main_run.player.dash_time > 0.0, "L must trigger dodge while Shift is held")

	var l_up := InputEventKey.new()
	l_up.physical_keycode = KEY_L
	l_up.keycode = KEY_L
	l_up.pressed = false
	Input.parse_input_event(l_up)
	var shift_up := InputEventKey.new()
	shift_up.physical_keycode = KEY_SHIFT
	shift_up.keycode = KEY_SHIFT
	shift_up.pressed = false
	Input.parse_input_event(shift_up)
	Input.flush_buffered_events()
	await physics_frame
	await physics_frame
	for i in 12:
		await physics_frame
	main_run.player.dash_cooldown = 0.0
	main_run.player.dash_time = 0.0
	var l_down2 := InputEventKey.new()
	l_down2.physical_keycode = KEY_L
	l_down2.keycode = KEY_L
	l_down2.pressed = true
	Input.parse_input_event(l_down2)
	Input.flush_buffered_events()
	await physics_frame
	await physics_frame
	_check(main_run.player.dash_time > 0.0, "L press must trigger dodge")
	var shift_down2 := InputEventKey.new()
	shift_down2.physical_keycode = KEY_SHIFT
	shift_down2.keycode = KEY_SHIFT
	shift_down2.pressed = true
	Input.parse_input_event(shift_down2)
	Input.flush_buffered_events()
	await physics_frame
	await physics_frame
	_check(main_run.player.dash_time > 0.0, "Shift must trigger dodge while L is held")
	var l_up2 := InputEventKey.new()
	l_up2.physical_keycode = KEY_L
	l_up2.keycode = KEY_L
	l_up2.pressed = false
	Input.parse_input_event(l_up2)
	var shift_up2 := InputEventKey.new()
	shift_up2.physical_keycode = KEY_SHIFT
	shift_up2.keycode = KEY_SHIFT
	shift_up2.pressed = false
	Input.parse_input_event(shift_up2)
	Input.flush_buffered_events()
	await physics_frame
	await physics_frame

	scene.run.offers.assign([0, 2])
	scene.run.mode = Run.Mode.REWARD
	await process_frame
	await process_frame
	fb.clear()
	await process_frame
	scene.free()

	# 死亡/通关/暂停结束游戏/PC 主动关窗，必须清空崩溃恢复快照并结算局外余烬；下次开局永远从 Lv.1 + 局外属性开始
	var death_run := Run.new()
	death_run.meta.persist = false
	death_run.meta.reset_all()
	death_run.meta.ember = 10
	death_run.meta.levels["G2"] = 1
	death_run.start(77)
	death_run.enemies.clear()
	death_run.player.level = 9
	death_run.player.branch = Run.BRANCH_DRAGON
	death_run.player.inventory.append(0)
	death_run.ember_gained = 10
	death_run.player.hp = 0.0
	death_run.player.death_time = 1.2
	death_run.tick(0.016, Vector2.ZERO, death_run.player.pos + Vector2.RIGHT, false, false, false, false, false, 0)
	_check(death_run.mode == Run.Mode.OVER, "Death should enter OVER mode")
	_check(not death_run.meta.has_crash_run(), "Death must clear the crash recovery snapshot")
	_check(death_run.meta.ember == 15, "Death should settle 50%% of earned ember into meta")
	death_run.start(78)
	_check(death_run.player.level == 1 and death_run.player.branch == 0
		and death_run.player.inventory.is_empty() and is_equal_approx(death_run.player.max_hp, 4.0),
		"Re-entering dungeon after death must start a fresh Lv.1 character with meta bonuses only")

	var abandon_run := Run.new()
	abandon_run.meta.persist = false
	abandon_run.meta.reset_all()
	abandon_run.start(79)
	abandon_run.enemies.clear()
	abandon_run.player.level = 8
	abandon_run.player.branch = Run.BRANCH_DEMON
	abandon_run.player.inventory.append(1)
	abandon_run.ember_gained = 8
	abandon_run.mode = Run.Mode.PAUSE
	abandon_run.end_run()
	_check(abandon_run.mode == Run.Mode.TITLE and not abandon_run.meta.has_crash_run(),
		"Abandoning a run from pause must clear the crash recovery snapshot")
	_check(abandon_run.meta.ember == 4, "Abandoning a run should settle 50%% ember into meta")
	abandon_run.start(80)
	_check(abandon_run.player.level == 1 and abandon_run.player.branch == 0 and abandon_run.player.inventory.is_empty(),
		"Re-entering dungeon after abandoning must start a fresh character")

	var win_run := Run.new()
	win_run.meta.persist = false
	win_run.meta.reset_all()
	win_run.start(81)
	win_run.enemies.clear()
	win_run.player.level = 12
	win_run.player.branch = Run.BRANCH_DRAGON
	win_run.player.inventory.append(2)
	win_run.dungeon.depth = win_run.dungeon.floor_count() - 1
	win_run.next_floor()
	_check(win_run.mode == Run.Mode.WIN and not win_run.meta.has_crash_run(),
		"Winning a run must clear the crash recovery snapshot")
	win_run.start(82)
	_check(win_run.player.level == 1 and win_run.player.branch == 0 and win_run.player.inventory.is_empty(),
		"Re-entering dungeon after winning must start a fresh character")

	# PC 主动关窗（NOTIFICATION_WM_CLOSE_REQUEST）：视为退出游戏，清空崩溃恢复快照并结算余烬
	var close_scene := Main.instantiate()
	root.add_child(close_scene)
	await process_frame
	close_scene.run.meta.persist = false
	close_scene.run.meta.reset_all()
	close_scene.run.start(83)
	close_scene.run.player.level = 6
	close_scene.run.ember_gained = 6
	close_scene._notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	_check(not close_scene.run.meta.has_crash_run() and close_scene.run.mode == Run.Mode.TITLE
		and close_scene.run.meta.ember == 3,
		"PC window close during active run must quit, clear crash snapshot, and settle ember")
	close_scene.free()

	# 旧存档中即使残留 "player" 字段或 hp<=0 的 crash_run，也不得复活或跨局继承
	var legacy_run := Run.new()
	legacy_run.meta.persist = false
	legacy_run.meta.reset_all()
	legacy_run.meta.crash_run = {"dungeon": {"rooms": [{}]}, "player": {"hp": 0.0, "level": 14, "branch": 1, "inventory": [0, 1, 2]}}
	_check(not legacy_run.restore_from_crash_save() and not legacy_run.meta.has_crash_run()
		and legacy_run.player.level == 1 and legacy_run.player.branch == 0,
		"Dead crash recovery snapshot must not be revived on load")

	# 完整崩溃恢复 JSON 往返测试：玩家/楼层/房间清理进度/卵/拾取物/敌人/弹幕/剑气/RNG 状态完全一致
	var crash_src := Run.new()
	crash_src.meta.persist = false
	crash_src.meta.reset_all()
	crash_src.start(12345, 1) # 蛛巢深渊，含卵
	crash_src.player.level = 7
	crash_src.player.xp = 9.5
	crash_src.player.coins = 42
	crash_src.player.hp = 2.0
	crash_src.player.max_hp = 5.0
	crash_src.player.damage = 1.65
	crash_src.player.pos = Vector2(312.5, 244.25)
	crash_src.player.aim = 0.75
	crash_src.player.branch = Run.BRANCH_DRAGON
	crash_src.player.inventory.assign([0, 2])
	crash_src.kills = 11
	crash_src.combo = 4
	crash_src.combo_time = 2.2
	crash_src.time = 63.5
	crash_src.ember_gained = 14
	var cur_room: Dungeon.Room = crash_src.dungeon.rooms[crash_src.dungeon.index]
	cur_room.visited = true
	cur_room.cleared = false
	cur_room.spawned = true
	cur_room.pickups.append({"item": 1, "pos": Vector2(400.0, 260.0), "price": 15})
	if crash_src.dungeon.rooms.size() > 1:
		crash_src.dungeon.rooms[1].visited = true
		crash_src.dungeon.rooms[1].cleared = true
	var test_egg := Dungeon.Egg.new()
	test_egg.pos = Vector2(220.0, 210.0)
	test_egg.area = Rect2i(3, 3, 2, 2)
	test_egg.hp = 0
	test_egg.broken = true
	cur_room.eggs.append(test_egg)
	crash_src.dungeon.open_area(test_egg.area)
	crash_src.enemies.clear()
	var e0 := crash_src.spawn_enemy(Run.EnemyType.CASTER, Vector2(510.0, 290.0))
	e0.hp = e0.max_hp * 0.4
	e0.telegraph = 0.25
	var b0 := crash_src.spawn_bullet(Vector2(450.0, 270.0), 0.3, 160.0, 0.5, Color.CORAL)
	b0.life = 2.1
	var w0 := Run.Shot.new()
	w0.pos = Vector2(360.0, 250.0)
	w0.velocity = Vector2(300.0, 0.0)
	w0.life = 0.8
	w0.max_life = 1.2
	w0.damage = 2.5
	w0.charged = true
	w0.hits.append(e0)
	w0.egg_hits.append(test_egg)
	crash_src.waves.append(w0)
	crash_src.swing.active = true
	crash_src.swing.move = 1
	crash_src.swing.elapsed = 0.22
	crash_src.swing.hits.append(e0)
	crash_src.swing.egg_hits.append(test_egg)
	crash_src.save_crash_snapshot()
	var expected_rng_state := crash_src.rng.state
	var expected_tiles := crash_src.dungeon.tiles.duplicate()

	var encoded := JSON.stringify(crash_src.meta.crash_run)
	var decoded = JSON.parse_string(encoded)
	_check(typeof(decoded) == TYPE_DICTIONARY, "Crash snapshot must survive JSON round-trip")

	var crash_dst := Run.new()
	crash_dst.meta.persist = false
	crash_dst.meta.reset_all()
	crash_dst.meta.crash_run = decoded
	_check(crash_dst.has_recoverable_crash_run(), "Valid crash snapshot must be detected as recoverable")
	_check(crash_dst.restore_from_crash_save(), "Crash snapshot restore should succeed")
	_check(crash_dst.rng.state == expected_rng_state, "RNG state must restore exactly")
	_check(crash_dst.dungeon.depth == crash_src.dungeon.depth
		and crash_dst.dungeon.index == crash_src.dungeon.index
		and crash_dst.dungeon.theme == crash_src.dungeon.theme
		and crash_dst.dungeon.tiles == expected_tiles
		and crash_dst.dungeon.rooms.size() == crash_src.dungeon.rooms.size(),
		"Dungeon layout, depth, room index and tiles must restore exactly")
	_check(crash_dst.player.level == 7 and is_equal_approx(crash_dst.player.hp, 2.0)
		and crash_dst.player.coins == 42 and crash_dst.player.branch == Run.BRANCH_DRAGON
		and crash_dst.player.pos.distance_to(Vector2(312.5, 244.25)) < 0.01
		and crash_dst.player.inventory == crash_src.player.inventory,
		"Player position, stats, branch and inventory must restore exactly")
	_check(crash_dst.kills == 11 and crash_dst.combo == 4 and crash_dst.ember_gained == 14
		and is_equal_approx(crash_dst.time, 63.5),
		"Run counters and gained ember must restore exactly")
	var dst_room: Dungeon.Room = crash_dst.dungeon.rooms[crash_dst.dungeon.index]
	_check(not dst_room.cleared and dst_room.spawned and dst_room.pickups.size() == cur_room.pickups.size()
		and dst_room.eggs.size() == cur_room.eggs.size() and dst_room.eggs.back().broken,
		"Room clear flags, pickups and broken egg state must restore exactly")
	if crash_dst.dungeon.rooms.size() > 1:
		_check(crash_dst.dungeon.rooms[1].visited and crash_dst.dungeon.rooms[1].cleared,
			"Other room visited/cleared flags must restore exactly")
	_check(crash_dst.enemies.size() == 1 and is_equal_approx(crash_dst.enemies[0].hp, e0.hp)
		and is_equal_approx(crash_dst.enemies[0].telegraph, 0.25)
		and crash_dst.bullets.size() == 1 and is_equal_approx(crash_dst.bullets[0].life, 2.1),
		"Enemies and bullets in current room must restore exactly")
	_check(crash_dst.waves.size() == 1 and crash_dst.waves[0].hits.size() == 1
		and crash_dst.waves[0].hits[0] == crash_dst.enemies[0]
		and crash_dst.waves[0].egg_hits.size() == 1
		and crash_dst.waves[0].egg_hits[0] == dst_room.eggs.back(),
		"Wave hit references to enemies and eggs must restore accurately")
	_check(crash_dst.swing.active and crash_dst.swing.move == 1
		and crash_dst.swing.hits.size() == 1 and crash_dst.swing.hits[0] == crash_dst.enemies[0],
		"Active swing state and hit references must restore accurately")

	# 放弃中断对局：清空快照并按 50% 结算快照内已得余烬
	crash_dst.abandon_crash_run()
	_check(not crash_dst.meta.has_crash_run() and crash_dst.meta.ember == 7 and crash_dst.player.level == 1,
		"Abandoning a crash snapshot must clear it, settle 50%% ember, and reset player to Lv.1")

	# 磁盘端到端测试：写入槽位 3 后检查 read_slot_summary 与旧 "player" 忽略逻辑，测完清理临时槽位
	var tmp_meta := Meta.new(2)
	var slot3_path := tmp_meta.current_path()
	var backup_existed := FileAccess.file_exists(slot3_path)
	var backup_text := FileAccess.get_file_as_string(slot3_path) if backup_existed else ""
	var disk_run := Run.new()
	disk_run.meta.set_slot(2)
	disk_run.meta.persist = true
	disk_run.meta.reset_all()
	disk_run.meta.ember = 20
	disk_run.start(999, 0)
	disk_run.player.level = 5
	disk_run.save_crash_snapshot()
	var summary := Meta.read_slot_summary(2)
	_check(bool(summary.get("exists", false)) and bool(summary.get("has_crash_run", false))
		and int(summary.get("crash_level", 0)) == 5 and int(summary.get("ember", 0)) == 20,
		"Slot summary should report valid crash recovery metadata")
	disk_run.quit_active_run()
	var summary_after := Meta.read_slot_summary(2)
	_check(bool(summary_after.get("exists", false)) and not bool(summary_after.get("has_crash_run", false)),
		"Slot summary must clear crash flag after quitting active run")
	if backup_existed:
		var bf := FileAccess.open(slot3_path, FileAccess.WRITE)
		if bf != null:
			bf.store_string(backup_text)
			bf.close()
	else:
		Meta.delete_slot(2)

	if failures == 0:
		print("PASS data_system_test: DataRegistry, items, enemies, moves, dungeon themes, Main scene, crash recovery")
	quit(0 if failures == 0 else 1)
