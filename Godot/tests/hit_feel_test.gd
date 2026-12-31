extends SceneTree
## 打击反馈：轻重分档、暴击与击杀、连着扫到一群怪、闪白、碎屑和叠加声。
## Godot --headless --path Godot --script res://tests/hit_feel_test.gd

const Main = preload("res://Main.tscn")
const Run = preload("res://run.gd")
const Data = preload("res://data_registry.gd")
const SpiderArtScript = preload("res://spiders2d/spider_art.gd")

var failures := 0
var _most_bass := 0.0


func _initialize() -> void:
	call_deferred("_go")


func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error("FAIL " + message)


func _go() -> void:
	preload("res://tests/test_saves.gd").isolate("hit_feel_test")
	var game := Main.instantiate()
	root.add_child(game)
	await process_frame
	game.set_physics_process(false)
	var fb = game.combat_feedback
	var run: Run = game.run
	run.meta.persist = false
	run.start(11)
	run.enemies.clear()
	run.player.crit = 0.0

	# 轻重：招式越重，停得越久、震得越猛、碎屑越多
	var strike := func(weight: float, crit := false, killed := false) -> Array:
		fb.clear()
		var target := RefCounted.new()
		fb.on_material_hit(target, Vector2(480, 300), Vector2.RIGHT, "flesh", true, weight, crit, killed)
		return [fb._stop_remaining, fb._shake_scale, fb.debris.specks.size()]
	var last: Array = strike.call(0.5)
	for weight: float in [1.0, 1.2, 1.6]:
		var now: Array = strike.call(weight)
		for i in 3:
			_check(now[i] > last[i], "Weight %.1f must feel heavier than the tier below (%s vs %s)" % [weight, now, last])
		last = now
	var flesh_stop := float(Data.material("flesh").get("stop_duration", fb.stop_duration))
	_check(is_equal_approx(strike.call(1.0)[0], flesh_stop), "A plain slash must keep the flesh hit stop")
	_check(strike.call(1.0, false, true)[0] > strike.call(1.0)[0], "A kill must hold longer")
	_check(strike.call(1.8, true, true)[0] <= fb.stop_limit, "Hit stop must stay under the limit")
	for move: Dictionary in Data.moves() + Data.demon_moves():
		_check(move.weight > 0.0, "Move %s needs a weight" % move.id)
	_check(Data.impact_tier(Data.moves()[2].weight).id == "heavy" and Data.impact_tier(Data.moves()[0].weight).id == "light", "Third slash must be heavy, first light")

	# 招式的轻重真的传到了反馈里
	for index: int in [0, 2]:
		fb.clear()
		run.enemies.clear()
		var foe := run.spawn_enemy(Run.EnemyType.CASTER, run.player.pos + Vector2(36, 0))
		foe.max_hp = 9999.0
		foe.hp = 9999.0
		foe.speed = 0.0
		run.start_swing(index)
		run.swing.angle = 0.0
		for i in 90:
			run.update_swing(Run.DT)
			if fb._impacts.has(foe):
				break
		_check(fb._impacts.has(foe) and is_equal_approx(fb._impacts[foe].hold, flesh_stop * Data.impact_tier(Data.moves()[index].weight).stop),
			"Move %d must land with its own weight" % index)

	# 材质性格：同重量下血肉最顿、震得最猛、颤动幅度最大且频率最低；硬物更短更脆
	var flesh_target := RefCounted.new()
	fb.clear()
	fb.on_material_hit(flesh_target, Vector2.ZERO, Vector2.RIGHT, "flesh", true, 1.0)
	var flesh_hold: float = fb._stop_remaining
	var flesh_shake: float = fb._shake_scale
	var flesh_shake_time: float = fb._shake_total
	var flesh_amp: float = fb.jolt_of(flesh_target).length()
	var flesh_hz: float = fb._impacts[flesh_target].jolt_hz
	var metal_target := RefCounted.new()
	fb.clear()
	fb.on_material_hit(metal_target, Vector2.ZERO, Vector2.RIGHT, "metal", true, 1.0)
	_check(flesh_hold > fb._stop_remaining * 1.4, "Flesh must hold noticeably longer than metal")
	_check(flesh_shake > fb._shake_scale, "Flesh must shake harder than metal")
	_check(flesh_shake_time > fb._shake_total, "Flesh shake must last longer than metal")
	_check(flesh_amp > fb.jolt_of(metal_target).length(), "Flesh must jolt farther than metal")
	_check(flesh_hz < fb._impacts[metal_target].jolt_hz, "Flesh jolt must be slower than metal")
	_check(Data.material("flesh").stop_duration > Data.material("chitin").stop_duration
		and Data.material("chitin").stop_duration > Data.material("metal").stop_duration
		and Data.material("metal").stop_duration > Data.material("shield").stop_duration,
		"Stop duration must fall from flesh to chitin to metal to shield")
	fb.clear()
	fb.on_material_hit(RefCounted.new(), Vector2.ZERO, Vector2.RIGHT, "metal", true, 1.6)
	var heavy_metal: float = fb._stop_remaining
	fb.clear()
	fb.on_material_hit(RefCounted.new(), Vector2.ZERO, Vector2.RIGHT, "flesh", true, 1.0)
	_check(heavy_metal <= fb._stop_remaining + 0.0001, "A heavy hit on metal must not hold longer than a light cut on flesh")

	# 横扫一群：同一刀接连扫到的，后面几只只停一小下
	fb.clear()
	fb.on_material_hit(RefCounted.new(), Vector2.ZERO, Vector2.RIGHT, "flesh")
	var full: float = fb._stop_remaining
	fb.advance(full + 0.02)
	fb.on_material_hit(RefCounted.new(), Vector2.ZERO, Vector2.RIGHT, "flesh")
	_check(fb._stop_remaining < full * 0.5, "A follow-up in the same sweep must not stack another full stop")
	fb.advance(1.0)
	fb.advance(0.2)
	fb.on_material_hit(RefCounted.new(), Vector2.ZERO, Vector2.RIGHT, "flesh")
	_check(is_equal_approx(fb._stop_remaining, full), "The next swing must hold in full again")

	# 闪白：命中当下全白，顿帧里照样退掉；颤动只在定住时
	fb.clear()
	var foe := RefCounted.new()
	fb.on_material_hit(foe, Vector2.ZERO, Vector2.RIGHT, "flesh", true, 1.6)
	_check(is_equal_approx(fb.flash_of(foe), 1.0) and fb.jolt_of(foe).length() > 1.0, "Hit must flash fully white and jolt")
	_check(is_zero_approx(fb.flash_of(RefCounted.new())), "Only the target may flash")
	fb.advance(0.125)
	_check(fb.frozen() and is_zero_approx(fb.flash_of(foe)), "Flash must fade even while time is frozen")
	fb.advance(0.2)
	_check(fb.jolt_of(foe) == Vector2.ZERO, "Jolt must end with the hold")
	for amount: float in [0.0, 0.4, 1.0]:                # 和 shaders/hit_flash.gdshaderinc 的拆法一致
		var tint: Color = SpiderArtScript.pack_flash(Color(1.9, 1.0, 1.0, 1.0), amount)
		var level := floorf(tint.r / 8.0)
		_check(absf(level / 15.0 - amount) < 0.04 and absf(tint.r - level * 8.0 - 1.9) < 0.001, "Flash packing must survive a bright tint")

	# 碎屑：每种材质都有，会落地、会消失，数量封顶
	for mat: Dictionary in Data.materials():
		fb.clear()
		fb.on_material_hit(RefCounted.new(), Vector2(480, 300), Vector2.RIGHT, mat.id)
		_check(not mat.debris.is_empty() and fb.debris.specks.size() > 0, "Material %s must throw debris" % mat.id)
	fb.clear()
	for i in 30:
		fb.on_material_hit(RefCounted.new(), Vector2(480, 300), Vector2.RIGHT, "flesh", true, 1.8, true, true)
	_check(fb.debris.specks.size() <= HitDebris.MAX_SPECKS, "Debris must stay under its cap")
	for i in 60:
		fb.debris.advance(Run.DT)
	_check(fb.debris.stains.size() > 0 and fb.debris.stains.size() <= HitDebris.MAX_STAINS, "Blood must leave a few stains")
	for i in 200:
		fb.debris.advance(Run.DT)
	_check(fb.debris.specks.is_empty() and fb.debris.stains.is_empty(), "Debris and stains must clear up")

	# 声音：材质声之外叠一层重量声，暴击、击杀再各叠一层；变体够多
	fb.clear()
	fb.on_material_hit(RefCounted.new(), Vector2.ZERO, Vector2.RIGHT, "flesh", true, 1.6, true, true)
	for id: String in ["heavy", "crit", "kill"]:
		_check(fb._layer_players.has(id) and fb._layer_players[id].playing, "Layer %s must play" % id)
	_check(fb._sound_players["flesh"].playing and not fb._layer_players["light"].playing, "Only the matching weight layer may play")
	for mat: Dictionary in Data.materials():
		_check(Data.material_sounds(mat).size() >= 6, "Material %s needs six takes" % mat.id)
	for mat: Dictionary in Data.materials():                 # 刀切声、撕裂声只给切得动的；切不动的只响材质本身
		for weight: float in [1.0, 1.2, 1.6]:
			fb.clear()
			fb.on_material_hit(RefCounted.new(), Vector2.ZERO, Vector2.RIGHT, mat.id, true, weight, false, true)
			for id: String in [Data.impact_tier(weight).id, "kill"]:
				_check(fb._layer_players[id].playing == mat.cuttable, "Material %s must %s layer %s" % [mat.id, "play" if mat.cuttable else "skip", id])
		_check(not (mat.cuttable and mat.armored), "Armored %s cannot be cuttable" % mat.id)
	var slowest: float = Data.impact_tier(1.6).pitch * Data.impact_extra("kill").pitch
	for mat: Dictionary in Data.materials():                 # 打击声里不许有鼓一样的低音：按重招击杀放得最慢的时候量
		for path in Data.material_sounds(mat):
			_no_drum(path, mat.pitch_min * slowest)
	for entry: Dictionary in Data.impact_tiers() + [Data.impact_extra("crit"), Data.impact_extra("kill")]:
		for path in Data.material_sounds(entry):
			_no_drum(path, 0.93)
	for id: String in ["rage_start", "heavy_slam", "hero_hurt"]:
		for path in Data.hero_sound_paths(Data.hero_sound(id)):
			_no_drum(path, Data.hero_sound(id).pitch_min)
	fb.clear()
	_check(not fb._layer_players["heavy"].playing, "Clearing must silence the layers")

	# 开销：碎屑满员时一步要多久
	for i in 12:
		fb.on_material_hit(RefCounted.new(), Vector2(480, 300), Vector2.RIGHT, "flesh", false, 1.8)
	var count: int = fb.debris.specks.size()
	var began := Time.get_ticks_usec()
	for i in 10:
		fb.debris.advance(0.001)
	print("most bass in a hit sound: %.2f" % _most_bass)
	print("debris step: %d specks, %.3f ms" % [count, (Time.get_ticks_usec() - began) / 10000.0])
	print("PASS" if failures == 0 else "FAILED %d" % failures)
	quit(1 if failures > 0 else 0)


## 160 赫兹以下占多少能量：两级低通之后的能量比。合成的底鼓在 0.47 以上，真实录音都在 0.2 以下
func _no_drum(path: String, rate: float) -> void:
	var playback := (load(path) as AudioStream).instantiate_playback()
	playback.start()
	var k := 1.0 - exp(-TAU * 160.0 / AudioServer.get_mix_rate())
	var a := 0.0
	var b := 0.0
	var bass := 0.0
	var all := 0.0
	for frame: Vector2 in playback.mix_audio(rate, int(AudioServer.get_mix_rate() * 0.5)):
		a += (frame.x - a) * k
		b += (a - b) * k
		bass += b * b
		all += frame.x * frame.x
	_check(bass < all * 0.3, "%s is %d%% bass, it will sound like a drum" % [path, 100.0 * bass / maxf(all, 1e-9)])
	_most_bass = maxf(_most_bass, bass / maxf(all, 1e-9))
