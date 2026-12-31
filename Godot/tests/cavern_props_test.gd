extends SceneTree
## 洞窟摆件的互动：能砍碎、碎了让路、割草不出声、过门和存档后仍是碎的、蛛网减速。
## Godot --headless --path Godot --script res://tests/cavern_props_test.gd

const Run = preload("res://run.gd")
const Dungeon = preload("res://dungeon.gd")
const Data = preload("res://data_registry.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("_test")


func _check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		push_error(what)


func _test() -> void:
	preload("res://tests/test_saves.gd").isolate("cavern_props")
	for kind: String in Data.theme_cavern(1).fixtures:
		var spec = Data.theme_cavern(1).fixtures[kind]
		if spec is Dictionary:
			_check(Data.cavern_look().props.has(kind), "Fixture '%s' needs a look" % kind)
			_check(not spec.has("material") or Data.has_material(spec.material), "Fixture '%s' uses unknown material" % kind)
	var seen := {}
	for seed_value in range(1, 25):
		var run := Run.new()
		run.meta.persist = false
		run.start(seed_value)
		var d := run.dungeon
		for i in d.rooms.size():
			run._enter_room(i, d.center(i))
			run.enemies.clear()
			for f: Dungeon.Fixture in d.fixtures.duplicate():
				if not seen.has(f.kind):
					seen[f.kind] = true
					_hit(run, i, f)
			_check(d.fixtures.size() > 20, "seed %d room %d has only %d things to hit" % [seed_value, i, d.fixtures.size()])
	for kind: String in Data.theme_cavern(1).fixtures:
		_check(kind.begins_with("_") or seen.has(kind), "Fixture '%s' never appeared" % kind)
	_test_swing()
	print("%s cavern_props_test: %d kinds" % ["PASS" if failures == 0 else "FAIL", seen.size()])
	quit(1 if failures > 0 else 0)


func _hit(run: Run, room: int, f: Dungeon.Fixture) -> void:
	var d := run.dungeon
	var heard := []
	var seen := []
	var on_sound := func(_t, _p, _a, material: String, _s, _weight: float, _crit: bool, _killed: bool) -> void: heard.append(material)
	var on_hit := func(t, _a) -> void: seen.append(t)
	run.material_hit.connect(on_sound)
	run.fixture_hit.connect(on_hit)
	if f.spec.has("slow"):
		run.player.pos = f.pos
		_check(run._web_drag() < 1.0, "Web must slow the player")
	var hits := maxi(1, f.hp)
	var tough := f.hp == 0
	for n in hits:
		run._damage_fixture(f, Vector2.RIGHT)
	_check(seen.size() == hits, f.kind + " must react to every hit")
	_check(heard.size() == (hits if f.spec.has("material") else 0), f.kind + " sound count is wrong")
	_check(f.broken != tough, f.kind + " broken state is wrong")
	if f.spec.has("slow"):
		run.player.pos = f.pos
		_check(run._web_drag() == 1.0 or d.fixtures.any(func(o) -> bool: return o != f and o.spec.has("slow") and not o.broken), "Cut web must not slow")
	if f.broken and f.area.size.x > 0:
		_check(d.tile_at(f.area.position) == Dungeon.Tile.FLOOR, f.kind + " must stop blocking once broken")
	run.material_hit.disconnect(on_sound)
	run.fixture_hit.disconnect(on_hit)
	# 过门再回来、存档再读，都还是碎的
	d.enter((room + 1) % d.rooms.size())
	d.enter(room)
	_check(_find(d, f.id).broken == not tough, f.kind + " must stay broken after leaving the room")
	var copy := Dungeon.new()
	_check(copy.from_save_dict(JSON.parse_string(JSON.stringify(d.to_save_dict()))), "Save must load")
	copy.enter(room)
	_check(_find(copy, f.id).broken == not tough, f.kind + " must stay broken in a save")


func _find(d: Dungeon, id: int) -> Dungeon.Fixture:
	for f in d.fixtures:
		if f.id == id:
			return f
	return null


## 真正挥一刀：面前的东西会碎，背后的不会
func _test_swing() -> void:
	var run := Run.new()
	run.meta.persist = false
	run.start(7)
	run.enemies.clear()
	var d := run.dungeon
	var front := Dungeon.Fixture.new()
	front.pos = run.player.pos + Vector2(34, 0)
	front.spec = {"material": "clay"}
	var back := Dungeon.Fixture.new()
	back.pos = run.player.pos - Vector2(60, 0)
	back.spec = {}
	d.fixtures.assign([front, back])
	run.player.aim = 0.0
	run.start_swing(0)
	for i in 60:
		run.update_swing(1.0 / 60.0)
	_check(front.broken, "A swing must break what is in front")
	_check(not back.broken, "A swing must not break what is behind")
