extends SceneTree

const Run = preload("res://run.gd")
const STEP := 1.0 / 120.0
const AIM := 0.0

var game: Node
var failed := false


func _initialize() -> void:
	call_deferred("_test")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failed = true
		push_error(message)


func _tick(move := Vector2.ZERO, aim := AIM, attack := false) -> void:
	var run: Run = game.run
	var revision := run.room_revision
	var dt: float = game.combat_feedback.advance(STEP)
	run.tick(dt, move, run.player.pos + Vector2.from_angle(aim) * 240.0,
		attack, false, false, false, false, 0, false, false, false)
	if dt > 0.0:
		game.battlefield.update_walk_animation(revision)
	game.battlefield.refresh(STEP)


func _fresh(classic := false) -> void:
	game.run.start(4567)
	game.run.enemies.clear()
	game.run.waves.clear()
	game.run.player.level = 12
	game.run.player.crit = 0.0
	game.run.player.branch = Run.BRANCH_DEMON
	game.combat_feedback.clear()
	game.battlefield.armed_motion_enabled = not classic
	game.battlefield.update_walk_animation(-1)
	game.battlefield.refresh(STEP)


func _test() -> void:
	preload("res://tests/test_saves.gd").isolate("demon_heavy_shop_test")
	if DisplayServer.get_name() == "headless":
		push_error("Use the desktop renderer for demon heavy combo checks")
		quit(1)
		return
	game = preload("res://Main.tscn").instantiate()
	root.add_child(game)
	game.set_physics_process(false)
	game.set_process(false)
	game.boot_guard = 0.0

	# 魔族普攻应按 Heavy_A → Heavy_B → Heavy_C → Heavy_D 四连循环；全程不放剑气。
	_fresh(false)
	var run: Run = game.run
	var motion: Node = game.battlefield.armed_motion
	var expected_clips := [&"Heavy_A", &"Heavy_B", &"Heavy_C", &"Heavy_D"]
	var started: Array[int] = []
	var clips_seen: Array[StringName] = []
	var last_move := -1
	var wave_seen := false
	_tick(Vector2.ZERO, AIM, true)
	for frame in 560:
		if run.swing.active and run.swing.move != last_move:
			last_move = run.swing.move
			started.append(last_move)
		if run.swing.active:
			var clip: StringName = motion._clip
			if clip not in clips_seen:
				clips_seen.append(clip)
				var mi := run.swing.move
				_check(mi >= 0 and mi < 4 and clip == expected_clips[mi],
					"Demon combo clip mismatch at move %d: %s" % [mi, clip])
			var clip_len: float = motion._animation.get_animation(clip).length
			var expected_len: float = float(run.move_data(run.swing.move).duration)
			_check(absf(clip_len - expected_len) < 0.01,
				"Demon clip duration mismatch for %s: clip %.4f vs data %.4f" % [clip, clip_len, expected_len])
		if not run.waves.is_empty():
			wave_seen = true
		_tick(Vector2.ZERO, AIM, true)
		if started.size() >= 5 and not run.swing.active:
			break
	_check(started.slice(0, 4) == [0, 1, 2, 3], "Demon attack chain did not start moves 0..3 in order: %s" % str(started))
	_check(started.size() >= 5 and started[4] == 0, "Demon combo must wrap back to Heavy_A after Heavy_D: %s" % str(started))
	_check(clips_seen.size() == 4, "Expected to see all four heavy clips, got %s" % str(clips_seen))
	_check(not wave_seen, "Demon heavy combo must never emit a wave projectile")

	# 手机端购买流程：轻触商品不成交；靠近时攻击键变为购买按钮，按下购买成功且不出刀。
	var touch := preload("res://touch_controls.gd").new()
	root.add_child(touch)
	game.touch = touch
	_fresh(false)
	run.mode = Run.Mode.PLAY
	run.player.coins = 12
	run.dungeon.rooms[run.dungeon.index].pickups.clear()
	var shop_pos := run.player.pos + Vector2(20.0, 0.0)
	run.dungeon.rooms[run.dungeon.index].pickups.append({"item": 0, "pos": shop_pos, "price": 5})
	game._sync_touch_buy_button()
	_check(touch.buy_mode and touch.buy_price == 5 and touch.buy_affordable,
		"Near shop item must morph the attack button into an affordable buy button")
	# 轻触商品位置（旧交互）：不购买
	touch.tap_pos = shop_pos
	game._physics_process(1.0 / 60.0)
	_check(run.player.coins == 12 and run.player.inventory.is_empty()
		and not run.dungeon.rooms[run.dungeon.index].pickups.is_empty(),
		"Tapping a shop item on mobile must not purchase it anymore")
	# 按下已变形的攻击键：购买成交，不出刀
	game._sync_touch_buy_button()
	touch.attack_pressed = true
	touch.attack_held = true
	game._physics_process(1.0 / 60.0)
	_check(run.player.coins == 7 and run.player.inventory.has(0)
		and run.dungeon.rooms[run.dungeon.index].pickups.is_empty(),
		"Pressing the morphed buy button near a shop item must purchase it")
	_check(not run.swing.active, "Pressing the buy button must not also trigger an attack")
	# 购买后手指仍按住不放：等待松手后才能重新出刀，避免买完立刻挥砍
	touch.attack_pressed = false
	touch.attack_held = true
	game._physics_process(1.0 / 60.0)
	_check(not run.swing.active, "Holding the buy button after purchase must not immediately start an attack")
	touch.attack_held = false
	game._physics_process(1.0 / 60.0)
	touch.attack_pressed = true
	touch.attack_held = true
	game._physics_process(1.0 / 60.0)
	_check(run.swing.active and run.swing.move == 0, "After releasing and pressing again, the attack button must attack normally")
	touch.attack_pressed = false
	touch.attack_held = false
	run.swing.active = false
	game._physics_process(1.0 / 60.0)
	# 金币不足：按钮变形并显示不可买，按下不成交
	run.dungeon.rooms[run.dungeon.index].pickups.clear()
	run.dungeon.rooms[run.dungeon.index].pickups.append({"item": 1, "pos": run.player.pos + Vector2(12.0, 0.0), "price": 99})
	run.player.coins = 2
	game._sync_touch_buy_button()
	_check(touch.buy_mode and not touch.buy_affordable, "Unaffordable shop item must show buy button as unaffordable")
	touch.attack_pressed = true
	touch.attack_held = true
	game._physics_process(1.0 / 60.0)
	_check(run.player.coins == 2 and run.player.inventory.size() == 1
		and not run.dungeon.rooms[run.dungeon.index].pickups.is_empty(),
		"Pressing buy with insufficient coins must not purchase")
	_check(not run.swing.active, "Unaffordable buy press must not fall through to an attack")
	# 远离商品：按钮不变形
	run.dungeon.rooms[run.dungeon.index].pickups.clear()
	run.dungeon.rooms[run.dungeon.index].pickups.append({"item": 0, "pos": run.player.pos + Vector2(120.0, 0.0), "price": 5})
	game._sync_touch_buy_button()
	_check(not touch.buy_mode, "Far shop item must not morph the attack button")

	if failed:
		quit(1)
	else:
		print("PASS demon Heavy_A-D combo (clips, durations, cycle, no wave) and mobile buy button (no tap-buy, near+buy press, insufficient coins, far)")
		quit(0)
