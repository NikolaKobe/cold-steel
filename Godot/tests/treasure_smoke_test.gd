extends SceneTree
## 隐身烟雾宝物回归测试：数据表、商店必刷宝物、永久持有（不消耗次数）/ 10 秒冷却、存档、
## Smoke_Slam 只播到下砸 f13（0.4333 秒）且下砸后无收招硬直、下砸瞬间 20% 透明 + 无敌 5 秒、地上烟雾动画 1 秒收掉。

const Main = preload("res://Main.tscn")
const Run = preload("res://run.gd")
const Dungeon = preload("res://dungeon.gd")
const Data = preload("res://data_registry.gd")
const Battlefield = preload("res://battlefield.gd")
const TID := "invisibility_smoke"

var failures := 0


func _initialize() -> void:
	call_deferred("_test")


func _check(condition: bool, description: String) -> void:
	if not condition:
		failures += 1
		push_error(description)


func _step(run: Run, dt: float, buy := false, attack := false, treasure := false,
		movement := Vector2.ZERO, aim := Vector2(480, 300), dash := false, sp := false) -> void:
	run.tick(dt, movement, aim, attack, false, buy, false, false, 0, dash, false, false, treasure, sp)


func _find_room(run: Run, kind: int) -> int:
	for i in run.dungeon.rooms.size():
		if run.dungeon.rooms[i].kind == kind:
			return i
	return -1


func _fresh_run(seed_value: int) -> Run:
	var run := Run.new()
	run.meta.persist = false
	run.start(seed_value)
	run.enemies.clear()
	run.bullets.clear()
	run.player.pos = run.dungeon.center()
	run.player.hp = run.player.max_hp
	run.player.invulnerable = 0.0
	run.player.dash_cooldown = 0.0
	run.player.coins = 0
	run.player.treasures.clear()
	run.player.treasure_cds.clear()
	return run


## 按下宝物键并推进到下砸帧（f13）；返回从按下到触发所用的 tick 数（应为 26）。
func _press_and_advance_to_impact(run: Run, movement := Vector2.ZERO) -> int:
	_step(run, Run.DT, false, false, true, movement)
	var guard := 1
	while run.player.stealth_time <= 0.0 and guard < 100:
		_step(run, Run.DT, false, false, false, movement)
		guard += 1
	return guard


func _test_data() -> void:
	Data.reload()
	_check(Data.validate().is_empty(), "Data.validate must be clean with treasures.json")
	_check(Data.treasures().size() == 2, "treasures.json should define 2 treasures")
	_check(Data.treasure_index("juxtaposition") == 1, "juxtaposition treasure index mismatch")
	var jt := Data.treasure_by_id("juxtaposition")
	_check(not bool(jt.passive) and is_equal_approx(float(jt.delay), 0.5) and str(jt.name) == "并列"
		and is_equal_approx(float(jt.active_duration), 10.0) and is_equal_approx(float(jt.cooldown), 30.0),
		"juxtaposition should be an active 10s treasure with 0.5s replay delay and 30s cooldown")
	_check(Data.treasure_index(TID) == 0, "invisibility_smoke treasure index mismatch")
	var t := Data.treasure_by_id(TID)
	_check(str(t.name) == "隐身烟雾", "Treasure display name mismatch")
	_check(is_equal_approx(float(t.impact_time), 13.0 / 30.0), "impact_time should be f13 = 0.4333s")
	_check(is_equal_approx(float(t.duration), 40.0 / 30.0), "Smoke_Slam duration should be 40 frames @30fps")
	_check(is_equal_approx(float(t.opacity), 0.2), "Invisibility opacity should be 20%")
	_check(is_equal_approx(float(t.stealth_duration), 5.0), "Invisibility + invulnerability should last 5s")
	_check(is_equal_approx(float(t.cooldown), 10.0), "Treasure cooldown should be 10s")
	_check(int(t.release_frame) == 13, "release_frame should be 13")
	var anim: Animation = load("res://assets/anim/Smoke_Slam.tres")
	_check(anim != null, "Smoke_Slam.tres must load")
	if anim != null:
		_check(absf(anim.length - 40.0 / 30.0) < 0.01, "Smoke_Slam animation length mismatch: %s" % anim.length)
		_check(anim.get_track_count() == 40, "Smoke_Slam should have 40 bone tracks, got %d" % anim.get_track_count())
	_check(ResourceLoader.exists("res://assets/smoke_grenade.glb"), "smoke_grenade.glb must be in project")


func _test_shop() -> void:
	# 多随机种子、多层检查：每间商店必定是 3 件道具 + 2 件不重复宝物；宝物只买一次（永久拥有，不叠次数）
	var shops_checked := 0
	for seed_value in [11, 77, 2026, 1337, 9001]:
		var run := Run.new()
		run.meta.persist = false
		run.start(seed_value)
		for depth in 3:
			if depth > 0:
				run._start_floor(depth)
			for i in run.dungeon.rooms.size():
				if run.dungeon.rooms[i].kind != Dungeon.Kind.SHOP:
					continue
				run.enemies.clear()
				run.dungeon.index = i
				run.dungeon.rooms[i].spawned = false
				run.dungeon.rooms[i].pickups.clear()
				run._enter_room(i, run.dungeon.center(i))
				var pickups: Array = run.dungeon.rooms[i].pickups
				var item_count := 0
				var treasure_count := 0
				var treasure_pickup: Dictionary = {}
				var treasure_ids: Dictionary = {}
				for pickup: Dictionary in pickups:
					if int(pickup.item) == Run.Pickup.TREASURE:
						treasure_count += 1
						treasure_ids[int(pickup.treasure)] = true
						if int(pickup.treasure) == Data.treasure_index(TID):
							treasure_pickup = pickup
					elif int(pickup.item) >= 0:
						item_count += 1
				_check(pickups.size() == 5, "Shop must stock 5 pickups (3 items + 2 treasures), got %d" % pickups.size())
				_check(item_count == 3 and treasure_count == 2 and treasure_ids.size() == 2,
					"Shop must have exactly 3 items and 2 distinct treasures, got %d / %d / %d" % [item_count, treasure_count, treasure_ids.size()])
				if treasure_pickup.is_empty():
					continue
				_check(not treasure_pickup.is_empty() and int(treasure_pickup.treasure) == Data.treasure_index(TID),
					"Shop should stock the smoke treasure pickup")
				_check(int(treasure_pickup.price) == int(Data.treasure(0).price), "Treasure price mismatch")
				# 钱不够：不扣钱、不消耗商品、不入库
				run.player.treasures.clear()
				run.player.coins = int(treasure_pickup.price) - 1
				run.player.pos = treasure_pickup.pos
				_step(run, Run.DT, true)
				_check(run.dungeon.rooms[i].pickups.size() == 5 and not run.has_treasure(TID),
					"Treasure must not be bought without enough coins")
				# 金币足够：靠近后按购买键 → 扣钱、永久入库（只记拥有，不记次数）、商品消失
				run.player.coins = int(treasure_pickup.price) + 10
				_step(run, Run.DT, true)
				_check(run.has_treasure(TID), "Treasure purchase should permanently grant the treasure")
				_check(run.player.treasures.get(TID) == true, "Owned treasure should store boolean true, not a charge count")
				_check(run.player.coins == 10, "Treasure purchase should charge exact price, coins=%d" % run.player.coins)
				_check(run.dungeon.rooms[i].pickups.size() == 4, "Bought treasure should be removed from shop")
				# 重进商店不会重新刷出已买走的宝物
				run._enter_room(0, Dungeon.START)
				run._enter_room(i, run.dungeon.center(i))
				_check(run.dungeon.rooms[i].pickups.size() == 4, "Re-entering shop must keep remaining stock")
				# 另一间商店仍会刷出 1 件宝物；已拥有时不可重复购买、不扣金币
				var other_run := Run.new()
				other_run.meta.persist = false
				other_run.start(seed_value + 101)
				var shop2 := _find_room(other_run, Dungeon.Kind.SHOP)
				if shop2 >= 0:
					other_run.enemies.clear()
					other_run.dungeon.rooms[shop2].spawned = false
					other_run.dungeon.rooms[shop2].pickups.clear()
					other_run._enter_room(shop2, other_run.dungeon.center(shop2))
					var tp2: Dictionary = {}
					for pickup: Dictionary in other_run.dungeon.rooms[shop2].pickups:
						if int(pickup.item) == Run.Pickup.TREASURE and int(pickup.treasure) == Data.treasure_index(TID):
							tp2 = pickup
					_check(not tp2.is_empty(), "Another shop must still stock the smoke treasure pickup")
					if not tp2.is_empty():
						other_run.apply_treasure(0)
						other_run.player.coins = 100
						other_run.player.pos = tp2.pos
						_check(other_run.nearby_shop_pickup().is_empty(),
							"Owned treasure should not be offered as a purchasable nearby pickup")
						_step(other_run, Run.DT, true)
						_check(other_run.player.coins == 100, "Buying an owned treasure must not charge coins")
						_check(other_run.dungeon.rooms[shop2].pickups.size() == 5,
							"Owned treasure pickup should stay unbought in the shop")
						_check(other_run.has_treasure(TID), "Treasure stays owned after a rejected duplicate purchase")
				shops_checked += 1
				break
	_check(shops_checked >= 3, "Expected to check shops across seeds/floors, got %d" % shops_checked)
	# nearby_shop_pickup 能识别未拥有的宝物；拥有后返回空
	var run := _fresh_run(4242)
	var shop_idx := _find_room(run, Dungeon.Kind.SHOP)
	if shop_idx >= 0:
		run.enemies.clear()
		run.dungeon.rooms[shop_idx].spawned = false
		run.dungeon.rooms[shop_idx].pickups.clear()
		run._enter_room(shop_idx, run.dungeon.center(shop_idx))
		var tp: Dictionary = {}
		for pickup: Dictionary in run.dungeon.rooms[shop_idx].pickups:
			if int(pickup.item) == Run.Pickup.TREASURE and int(pickup.treasure) == Data.treasure_index(TID):
				tp = pickup
		if not tp.is_empty():
			run.player.pos = tp.pos
			var near := run.nearby_shop_pickup()
			_check(not near.is_empty() and int(near.item) == Run.Pickup.TREASURE,
				"nearby_shop_pickup should return treasure pickup when standing on it")
			run.apply_treasure(0)
			_check(run.nearby_shop_pickup().is_empty(),
				"nearby_shop_pickup should ignore the treasure after it is permanently owned")
	# 存档：宝物类型与场景里的宝物商品都能往返恢复
	var room := Dungeon.Room.new(Vector2i(1, 1), Dungeon.Kind.SHOP)
	room.pickups.append({"item": Run.Pickup.TREASURE, "treasure": 0, "pos": Vector2(10, 20), "price": 24})
	var restored := Dungeon.Room.from_save_dict(room.to_save_dict())
	_check(restored.pickups.size() == 1 and int(restored.pickups[0].get("treasure", -1)) == 0
		and int(restored.pickups[0].item) == Run.Pickup.TREASURE, "Treasure pickup should survive room save/load")


func _test_use_and_timeline() -> void:
	var run := _fresh_run(888)
	run.apply_treasure(0)
	_check(run.has_treasure(TID), "apply_treasure should grant permanent ownership")
	var start_pos := run.player.pos
	var start_hp: float = run.player.hp

	# 起手：不消耗持有（永久宝物），立刻进入 10 秒冷却；此时还没隐身/无敌
	_step(run, Run.DT, false, false, true, Vector2.ZERO, Vector2(900, 300))
	_check(run.has_treasure(TID), "Using treasure must NOT consume ownership")
	_check(run.player.treasures.get(TID) == true, "Owned flag should remain after use")
	_check(run.player.smoke_time >= 0.0, "Using treasure should start Smoke_Slam action")
	_check(absf(run.treasure_cooldown(TID) - 10.0) < 0.001,
		"Cooldown should start at 10.0s on use, got %.4f" % run.treasure_cooldown(TID))
	_check(absf(run.player.smoke_angle - (Vector2(900, 300) - start_pos).angle()) < 0.001,
		"Smoke action should face the aim direction")
	_check(run.player.stealth_time == 0.0, "Invisibility must not trigger before the slam frame")
	_check(run.smoke_fx_time < 0.0, "Smoke FX must not start before the slam frame")

	# 下砸前动作锁定：不能移动 / 闪避 / 普攻 / 化魔（SP 已满也不行，且不吞掉积满的 SP）
	run.player.sp_kills = Run.SP_KILLS_REQUIRED
	var before_pos := run.player.pos
	_step(run, Run.DT, false, true, false, Vector2(1, 0), Vector2(900, 300), true, true)
	_check(run.player.pos.distance_to(before_pos) < 0.001, "Player must stay rooted before the slam frame")
	_check(not run.swing.active and not run.player.sp_active and run.player.dash_time <= 0.0,
		"Smoke_Slam wind-up must lock out attack / SP / dash")
	_check(run.sp_ready(), "SP pressed during the wind-up must not be spent")
	run.player.sp_kills = 0

	_check(is_equal_approx(run.smoke_opacity(), 0.2), "Configured invisibility opacity should be 0.2")

	# 推进到 f13 下砸瞬间：已在前面起手 1 tick + 锁定测试 1 tick
	var ticks := 2
	var moved_on_impact_tick := false
	while run.player.stealth_time <= 0.0 and ticks < 100:
		var p_before := run.player.pos
		_step(run, Run.DT, false, false, false, Vector2(1, 0))
		ticks += 1
		if run.player.stealth_time > 0.0:
			moved_on_impact_tick = run.player.pos.x > p_before.x + 0.5
	_check(ticks == 26, "Impact should trigger on tick 26 (f13=0.4333s @60Hz), got %d" % ticks)
	_check(run.player.stealth_time > 0.0, "Slam frame must trigger invisibility + invulnerability")
	_check(is_equal_approx(run.player.stealth_time, 5.0),
		"Stealth timer should start at 5.0s, got %.4f" % run.player.stealth_time)
	_check(run.player.smoke_time < 0.0, "Smoke_Slam must end immediately at slam (no follow-through lock)")
	_check(moved_on_impact_tick, "Player should already be free to move on the very impact tick (no recovery lag)")
	_check(run.smoke_fx_time >= 0.0, "Smoke FX should start at the slam frame")
	_check(run.smoke_fx_pos.distance_to(start_pos) > 10.0, "Smoke FX should be placed in front of the player")

	# 下砸瞬间：受击无效
	var hp_at_slam: float = run.player.hp
	run.player.invulnerable = 0.0
	run.hurt_player(1.0)
	_check(is_equal_approx(run.player.hp, hp_at_slam), "Slam must grant immediate invulnerability")

	# 下砸前受击（独立一局，避开受击慢速对精确帧时的干扰）：照常扣血，但动作不中断（霸体闪白）
	var run_dmg := _fresh_run(889)
	run_dmg.apply_treasure(0)
	_step(run_dmg, Run.DT, false, false, true)
	_step(run_dmg, Run.DT, false, false, false)
	run_dmg.player.invulnerable = 0.0
	run_dmg.hurt_player(1.0)
	_check(is_equal_approx(run_dmg.player.hp, run_dmg.player.max_hp - 1.0), "Damage before slam should still apply")
	_check(run_dmg.player.hurt == 0.0 and run_dmg.player.hit_flash > 0.0 and run_dmg.player.smoke_time >= 0.0,
		"Hit before slam should only flash white and keep the Smoke_Slam action running")
	_check(not run_dmg.swing.active, "Hit before slam must not unlock other actions")

	# 隐身 / 无敌持续 5.0 秒：全程受击无效
	var stealth_elapsed := 0.0
	var invuln_ok := true
	while run.player.stealth_time > 0.0 and stealth_elapsed < 7.0:
		run.player.invulnerable = 0.0
		run.hurt_player(1.0)
		if not is_equal_approx(run.player.hp, hp_at_slam):
			invuln_ok = false
		_step(run, Run.DT)
		stealth_elapsed += Run.DT
	_check(invuln_ok, "Player must remain invulnerable for the whole 5s stealth window")
	_check(absf(stealth_elapsed - 5.0) <= 2.0 * Run.DT + 0.001,
		"Stealth + invulnerability should last 5.0s, got %.4fs" % stealth_elapsed)
	_check(run.has_treasure(TID), "Treasure must still be owned after use and invisibility end")
	# 地上的烟雾动画只持续 1 秒：5 秒隐身结束时烟雾早已收掉
	_check(run.smoke_fx_time < 0.0, "Ground smoke FX should already be gone when 5s stealth ends")
	# 隐身结束后恢复可受击
	run.player.invulnerable = 0.0
	var hp_after: float = run.player.hp
	run.hurt_player(1.0)
	_check(is_equal_approx(run.player.hp, hp_after - 1.0), "Player should be damageable again after stealth ends")
	# 独立验证烟雾动画精确 1.0 秒结束（隐身仍剩约 4 秒）
	var run_fx := _fresh_run(890)
	run_fx.apply_treasure(0)
	_press_and_advance_to_impact(run_fx)
	_check(absf(run_fx.smoke_fx_time) < 0.001, "Smoke FX should start at t=0 on the impact tick")
	for i in 59:
		_step(run_fx, Run.DT)
	_check(run_fx.smoke_fx_time >= 0.0, "Ground smoke FX should still be visible just before 1.0s (got %.4f)" % run_fx.smoke_fx_time)
	_check(run_fx.player.stealth_time > 3.9, "Stealth should still have ~4s left when smoke is at 1s")
	for i in 3:
		_step(run_fx, Run.DT)
	_check(run_fx.smoke_fx_time < 0.0, "Ground smoke FX must be cleared at 1.0s (got %.4f)" % run_fx.smoke_fx_time)
	_check(run_fx.player.stealth_time > 3.9, "Stealth must continue after the 1s smoke FX ends")
	for i in 30:
		_step(run, Run.DT)
	# 此时总耗时约 5.93 秒（从按下起），冷却还未好：按宝物键被拒绝、不重置冷却
	var cd_before := run.treasure_cooldown(TID)
	_check(cd_before > 3.5 and cd_before < 4.5, "Cooldown should still be running, got %.3f" % cd_before)
	var notice_texts: Array[String] = []
	run.notice.connect(func(_pos: Vector2, text: String, _color: Color) -> void: notice_texts.append(text))
	_step(run, Run.DT, false, false, true)
	_check(run.player.smoke_time < 0.0, "Treasure on cooldown must not start Smoke_Slam")
	_check(notice_texts.any(func(t: String) -> bool: return t.contains("冷却中")),
		"Treasure on cooldown should report cooldown notice")
	_check(run.treasure_cooldown(TID) < cd_before, "Rejected use must not reset the cooldown")
	_check(run.has_treasure(TID), "Rejected use must not touch ownership")

	# 独立验证精确 10 秒冷却：按下后归零，归零后无需重新购买即可再次使用
	var run_cd := _fresh_run(999)
	run_cd.apply_treasure(0)
	_step(run_cd, Run.DT, false, false, true)
	_check(absf(run_cd.treasure_cooldown(TID) - 10.0) < 0.001, "Cooldown should begin at 10.0s")
	var extra := 0
	while run_cd.treasure_cooldown(TID) > 0.0 and extra < 700:
		_step(run_cd, Run.DT)
		extra += 1
	_check(extra >= 599 and extra <= 601, "10s cooldown should take ~600 extra ticks @60Hz, got %d" % extra)
	_check(run_cd.treasure_cooldown(TID) == 0.0, "Cooldown should reach zero after 10s")
	_check(run_cd.player.smoke_time < 0.0 and run_cd.player.stealth_time <= 0.0, "First action & stealth should be over by 10s")
	_step(run_cd, Run.DT, false, false, true)
	_check(run_cd.player.smoke_time >= 0.0, "Treasure should be usable again after cooldown with no re-purchase")
	_check(run_cd.has_treasure(TID), "Ownership stays after re-use")
	_check(absf(run_cd.treasure_cooldown(TID) - 10.0) < 0.001, "Second use should restart the 10s cooldown")

	# 下砸后立刻可出刀 / 闪避 / 化魔（各用独立一局，在 f13 触发后的下一 tick 直接输入）
	var run_atk := _fresh_run(1001)
	run_atk.apply_treasure(0)
	_press_and_advance_to_impact(run_atk)
	_step(run_atk, Run.DT, false, true, false)
	_check(run_atk.swing.active, "Player should be able to attack immediately after the slam (no recovery)")
	_check(run_atk.player.stealth_time > 0.0, "Attack after slam should be allowed during stealth")
	var run_dash := _fresh_run(1002)
	run_dash.apply_treasure(0)
	_press_and_advance_to_impact(run_dash)
	var pos_before_dash := run_dash.player.pos
	_step(run_dash, Run.DT, false, false, false, Vector2.ZERO, Vector2(480, 300), true)
	_check(run_dash.player.dash_time > 0.0, "Player should be able to dash immediately after the slam (no recovery)")
	_step(run_dash, Run.DT, false, false, false)
	_check(run_dash.player.pos.distance_to(pos_before_dash) > 0.5, "Dash after slam should actually move the player")
	var run_sp := _fresh_run(1003)
	run_sp.apply_treasure(0)
	run_sp.player.sp_kills = Run.SP_KILLS_REQUIRED
	_press_and_advance_to_impact(run_sp)
	_step(run_sp, Run.DT, false, false, false, Vector2.ZERO, Vector2(480, 300), false, true)
	_check(run_sp.player.sp_active and run_sp.player.branch == Run.BRANCH_DEMON,
		"Player should be able to use SP immediately after the slam (no recovery)")
	_check(run_sp.player.stealth_time > 0.0, "SP after slam must not cancel stealth")

	# 未拥有时按宝物键：不起手、提示尚未拥有
	var run_empty := _fresh_run(777)
	notice_texts.clear()
	run_empty.notice.connect(func(_pos: Vector2, text: String, _color: Color) -> void: notice_texts.append(text))
	_step(run_empty, Run.DT, false, false, true)
	_check(run_empty.player.smoke_time < 0.0, "Treasure button without ownership must not start Smoke_Slam")
	_check(notice_texts.any(func(t: String) -> bool: return t.contains("尚未拥有")),
		"Treasure button without ownership should report not owned")


func _test_crash_save() -> void:
	var run := _fresh_run(321)
	run.player.treasures[TID] = true
	run.player.treasure_cds[TID] = 6.5
	run.player.stealth_time = 1.25
	var saved := run.to_crash_save_dict(Run.Mode.PLAY)
	_check(typeof(saved.player.treasures) == TYPE_DICTIONARY and saved.player.treasures.get(TID) == true,
		"Crash save should include permanent treasure ownership")
	_check(is_equal_approx(float(saved.player.treasure_cds.get(TID, 0.0)), 6.5), "Crash save should include treasure cooldown")
	_check(is_equal_approx(float(saved.player.stealth_time), 1.25), "Crash save should include stealth timer")
	var restored := Run.Player.new()
	restored.from_save_dict(saved.player, Data.items().size())
	_check(restored.treasures.get(TID) == true, "Restored player should keep permanent ownership")
	_check(is_equal_approx(float(restored.treasure_cds.get(TID, 0.0)), 6.5), "Restored player should keep treasure cooldown")
	_check(is_equal_approx(restored.stealth_time, 1.25), "Restored player should keep stealth timer")
	# 旧存档存的是数量（int）：>0 归一化为永久拥有；0 视为未拥有
	var legacy: Dictionary = saved.player.duplicate(true)
	legacy["treasures"] = {TID: 3}
	legacy.erase("treasure_cds")
	legacy.erase("stealth_time")
	var legacy_player := Run.Player.new()
	legacy_player.from_save_dict(legacy, Data.items().size())
	_check(legacy_player.treasures.get(TID) == true and legacy_player.treasure_cds.is_empty()
		and legacy_player.stealth_time == 0.0,
		"Legacy count-based treasure save should migrate to permanent ownership without cooldown")
	var legacy_zero: Dictionary = legacy.duplicate(true)
	legacy_zero["treasures"] = {TID: 0}
	var zero_player := Run.Player.new()
	zero_player.from_save_dict(legacy_zero, Data.items().size())
	_check(not zero_player.treasures.has(TID), "Legacy count 0 should not grant ownership")


func _test_touch_controls() -> void:
	var Touch = preload("res://touch_controls.gd")
	var tc = Touch.new()
	root.add_child(tc)
	await process_frame
	# 宝物键与现有按键的命中区互不重叠
	_check(Touch.TREASURE_CENTER.distance_to(Touch.CHARGE_CENTER) > (Touch.TREASURE_RADIUS + Touch.CHARGE_RADIUS) * 1.32,
		"Treasure touch button must not overlap CHARGE")
	_check(Touch.TREASURE_CENTER.distance_to(Touch.DASH_CENTER) > (Touch.TREASURE_RADIUS + Touch.DASH_RADIUS) * 1.28,
		"Treasure touch button must not overlap DASH")
	_check(Touch.TREASURE_CENTER.distance_to(Touch.ATK_CENTER) > Touch.TREASURE_RADIUS * 1.32 + Touch.ATK_RADIUS * 1.30,
		"Treasure touch button must not overlap ATTACK")
	# 点「宝」只触发宝物，不出刀/不闪避
	tc.clear_frame()
	tc.ui_mode = false
	tc._handle_touch(0, Touch.TREASURE_CENTER, true)
	_check(tc.treasure_pressed, "Touching the treasure button should set treasure_pressed")
	_check(not tc.attack_pressed and not tc.attack_held and not tc.dash_pressed and not tc.charge_pressed,
		"Treasure button touch must not trigger attack/dash/charge")
	tc._handle_touch(0, Touch.TREASURE_CENTER, false)
	tc.clear_frame()
	_check(not tc.treasure_pressed, "clear_frame should clear treasure_pressed")
	# 冷却字段默认值与绘制路径（无头下直接调用 _draw 会报错，这里只校验字段语义）
	tc.treasure_owned = true
	tc.treasure_cd = 4.2
	tc.treasure_cd_ratio = 0.58
	tc.treasure_active = true
	tc.treasure_time = 2.5
	tc.treasure_ratio = 0.5
	_check(tc.treasure_owned and tc.treasure_cd > 0.0 and tc.treasure_cd_ratio > 0.5 and tc.treasure_time == 2.5,
		"Touch treasure fields should carry owned / cooldown / stealth state")
	tc.queue_free()
	await process_frame


func _test_main_scene() -> void:
	var game: Node = Main.instantiate()
	root.add_child(game)
	await process_frame
	await process_frame
	game.boot_guard = 0.0
	game.set_physics_process(false)
	game.run.start(2468)
	game.run.enemies.clear()
	game.run.bullets.clear()
	game.run.player.pos = Dungeon.CENTER
	game.run.player.invulnerable = 0.0
	game.run.player.hp = game.run.player.max_hp
	game.run.apply_treasure(0)
	await process_frame
	_check(absf(game.battlefield._player_tint().a - 1.0) < 0.001, "Player should be fully opaque before using the treasure")
	# 推进 0.2s（下砸前）仍完全不透明
	for i in 12:
		game.run.tick(Run.DT, Vector2.ZERO, Vector2(580, 340), false, false, false, false, false, 0)
	_check(absf(game.battlefield._player_tint().a - 1.0) < 0.001, "Player must stay opaque before the slam frame")
	# 通过 Main 的输入动作触发：N 键所绑定的 treasure action 必须存在
	_check(InputMap.has_action(&"treasure"), "Main must register the treasure input action (N key)")
	_check(game.touch == null, "Headless default should use PC input path")
	if InputMap.has_action(&"treasure"):
		var bound_n := false
		for ev in InputMap.action_get_events(&"treasure"):
			if ev is InputEventKey and (ev as InputEventKey).physical_keycode == KEY_N:
				bound_n = true
		_check(bound_n, "treasure action should be bound to physical key N")
	# 真按 N：走 Main._physics_process → run.tick，不消耗持有、起手 Smoke_Slam 并进入 10 秒冷却
	var press := InputEventKey.new()
	press.physical_keycode = KEY_N
	press.keycode = KEY_N
	press.pressed = true
	Input.parse_input_event(press)
	Input.flush_buffered_events()
	game._physics_process(Run.DT)
	var release := InputEventKey.new()
	release.physical_keycode = KEY_N
	release.keycode = KEY_N
	release.pressed = false
	Input.parse_input_event(release)
	Input.flush_buffered_events()
	_check(game.run.player.smoke_time >= 0.0, "Pressing N should start Smoke_Slam")
	_check(game.run.has_treasure(TID), "Pressing N must NOT consume treasure ownership")
	_check(absf(game.run.treasure_cooldown(TID) - 10.0) < 0.001, "Pressing N should start the 10s cooldown")
	_check(not game.run.swing.active, "Pressing N must not also trigger a sword attack")
	# 推进到 f13 后，HUD 与战场都能读取隐身状态（20% 透明）
	var aim: Vector2 = Vector2(580.0, 340.0)
	var guard := 0
	while game.run.player.stealth_time <= 0.0 and guard < 100:
		game.run.tick(Run.DT, Vector2.ZERO, aim, false, false, false, false, false, 0)
		guard += 1
	_check(game.run.player.stealth_time > 0.0, "Main run should reach stealth state at f13")
	_check(game.run.player.smoke_time < 0.0, "Main run should exit Smoke_Slam at the slam frame (no recovery)")
	_check(absf(game.battlefield._player_tint().a - 0.2) < 0.001, "Battlefield tint should be 20%% during stealth")
	# 隐身时人物应有黑色轮廓层（StealthRim），且使用当前渲染帧贴图
	game.battlefield._sync_stealth_rim(game.run.player.pos)
	_check(game.battlefield.stealth_rim.visible and game.battlefield.stealth_rim.tex != null
		and game.battlefield.stealth_rim.src.has_area() and game.battlefield.stealth_rim.material != null,
		"Stealth must show a black outline rim around the player's current pose")
	# 推进到 5 秒隐身窗口结束（约 300 tick）后恢复 100% 不透明
	var stealth_ticks := 0
	while game.run.player.stealth_time > 0.0 and stealth_ticks < 400:
		game.run.tick(Run.DT, Vector2.ZERO, aim, false, false, false, false, false, 0)
		stealth_ticks += 1
	_check(stealth_ticks >= 299 and stealth_ticks <= 301, "Stealth should last ~300 ticks (5s), got %d" % stealth_ticks)
	_check(game.run.player.stealth_time <= 0.0, "Stealth should end after ~5 seconds")
	_check(absf(game.battlefield._player_tint().a - 1.0) < 0.001, "Battlefield tint should return to 100%% after stealth ends")
	_check(game.run.has_treasure(TID), "Treasure ownership should persist after the whole cycle")
	_check(game.run.treasure_cooldown(TID) > 0.0, "Cooldown should still be running after the 5s stealth ends")
	game.queue_free()
	await process_frame


func _test_smoke_fx_sheet() -> void:
	var bf := Battlefield.new()
	_check(Battlefield.SMOKE_FX_TICKS == [2, 4, 4, 4, 4, 4, 4, 4], "Seedream smoke frame ticks must be [2,4,4,4,4,4,4,4]")
	var samples := [0.0, 0.07, 0.21, 0.34, 0.47, 0.61, 0.74, 0.87]
	for i in samples.size():
		_check(bf._smoke_fx_frame(float(samples[i])) == i, "Smoke sprite frame at t=%.2f should be %d" % [samples[i], i])
	var sheet: Texture2D = load("res://assets/fx/smoke_seedream_sheet.png")
	_check(sheet != null and sheet.get_width() == 384 and sheet.get_height() == 192, "Seedream smoke sheet must be 4x2 96px (384x192)")
	bf.free()


func _test() -> void:
	preload("res://tests/test_saves.gd").isolate("treasure_smoke")
	_test_data()
	_test_smoke_fx_sheet()
	_test_shop()
	_test_use_and_timeline()
	_test_crash_save()
	await _test_main_scene()
	await _test_touch_controls()
	if failures == 0:
		print("PASS treasure_smoke_test: permanent treasure + 10s cooldown, guaranteed shop stock, Smoke_Slam ends at f13 with no recovery, 20% opacity + 5s invulnerability, opaque gray 1s Seedream 8-frame ground smoke FX")
	else:
		print("FAIL treasure_smoke_test: %d failures" % failures)
	quit(1 if failures > 0 else 0)
