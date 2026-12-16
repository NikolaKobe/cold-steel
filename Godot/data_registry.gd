class_name DataRegistry
extends RefCounted
## Loads, validates, and caches static game tables from res://data/*.json.

const DATA_DIR := "res://data"

static var _loaded := false
static var _errors := PackedStringArray()

static var _items: Array[Dictionary] = []
static var _items_by_id: Dictionary = {}

static var _moves: Array[Dictionary] = []
static var _moves_by_id: Dictionary = {}

static var _enemies: Array[Dictionary] = []
static var _enemies_by_id: Dictionary = {}
static var _enemy_scaling: Dictionary = {}
static var _spawn_pool: Array[int] = []
static var _boss_variants: Array[Dictionary] = []

static var _themes: Array[Dictionary] = []
static var _themes_by_id: Dictionary = {}
static var _egg_weights: Array[int] = []

static var _materials: Array[Dictionary] = []
static var _materials_by_id: Dictionary = {}
static var _default_material := "flesh"

static var _events: Array[Dictionary] = []
static var _meta_nodes: Array[Dictionary] = []
static var _meta_nodes_by_id: Dictionary = {}
static var _meta_settle: Dictionary = {}


static func reload() -> void:
	_loaded = false
	_ensure_loaded()


static func validate() -> PackedStringArray:
	_ensure_loaded()
	return _errors.duplicate()


static func items() -> Array[Dictionary]:
	_ensure_loaded()
	return _items


static func item(index: int) -> Dictionary:
	_ensure_loaded()
	return _items[index]


static func item_by_id(id: String) -> Dictionary:
	_ensure_loaded()
	return _items[_items_by_id[id]]


static func item_index(id: String) -> int:
	_ensure_loaded()
	return int(_items_by_id.get(id, -1))


static func item_color(index: int) -> Color:
	_ensure_loaded()
	return _items[index]["color_val"]


static func has_item_art(index: int) -> bool:
	_ensure_loaded()
	return _items[index].has("art_cell_vec")


static func item_art_cell(index: int) -> Vector2i:
	_ensure_loaded()
	return _items[index]["art_cell_vec"]


static func moves() -> Array[Dictionary]:
	_ensure_loaded()
	return _moves


static func move(index: int) -> Dictionary:
	_ensure_loaded()
	return _moves[index]


static func move_by_id(id: String) -> Dictionary:
	_ensure_loaded()
	return _moves[_moves_by_id[id]]


static func move_index(id: String) -> int:
	_ensure_loaded()
	return int(_moves_by_id.get(id, -1))


static func enemies() -> Array[Dictionary]:
	_ensure_loaded()
	return _enemies


static func enemy(index: int) -> Dictionary:
	_ensure_loaded()
	return _enemies[index]


static func enemy_by_id(id: String) -> Dictionary:
	_ensure_loaded()
	return _enemies[_enemies_by_id[id]]


static func enemy_index(id: String) -> int:
	_ensure_loaded()
	return int(_enemies_by_id.get(id, -1))


static func enemy_color(index: int) -> Color:
	_ensure_loaded()
	return _enemies[index]["color_val"]


static func enemy_sides(index: int) -> int:
	_ensure_loaded()
	return _enemies[index]["sides"]


static func enemy_scaling() -> Dictionary:
	_ensure_loaded()
	return _enemy_scaling


static func spawn_pool() -> Array[int]:
	_ensure_loaded()
	return _spawn_pool


static func boss_variants() -> Array[Dictionary]:
	_ensure_loaded()
	return _boss_variants


static func themes() -> Array[Dictionary]:
	_ensure_loaded()
	return _themes


static func theme_count() -> int:
	_ensure_loaded()
	return _themes.size()


static func theme_name(index: int) -> String:
	_ensure_loaded()
	return _themes[index]["name"]


static func theme_boss_name(index: int) -> String:
	_ensure_loaded()
	return _themes[index]["boss_name"]


static func theme_blockers(index: int) -> Array[Rect2i]:
	_ensure_loaded()
	if index < 0 or index >= _themes.size():
		return []
	return _themes[index]["blockers_rect"]


static func egg_weights() -> Array[int]:
	_ensure_loaded()
	return _egg_weights


static func materials() -> Array[Dictionary]:
	_ensure_loaded()
	return _materials


static func has_material(id: String) -> bool:
	_ensure_loaded()
	return _materials_by_id.has(id)


static func material(id: String) -> Dictionary:
	_ensure_loaded()
	if _materials_by_id.has(id):
		return _materials[_materials_by_id[id]]
	if _materials_by_id.has(_default_material):
		return _materials[_materials_by_id[_default_material]]
	return _materials[0] if not _materials.is_empty() else {}


static func default_material_id() -> String:
	_ensure_loaded()
	return _default_material


static func theme_wall_material(index: int) -> String:
	_ensure_loaded()
	if index < 0 or index >= _themes.size():
		return "stone"
	return _themes[index]["wall_material"]


static func theme_egg_material(index: int) -> String:
	_ensure_loaded()
	if index < 0 or index >= _themes.size():
		return "chitin"
	return _themes[index]["egg_material"]


static func events() -> Array[Dictionary]:
	_ensure_loaded()
	return _events


static func event(index: int) -> Dictionary:
	_ensure_loaded()
	return _events[index]


static func event_count() -> int:
	_ensure_loaded()
	return _events.size()


static func meta_nodes() -> Array[Dictionary]:
	_ensure_loaded()
	return _meta_nodes


static func meta_node(id: String) -> Dictionary:
	_ensure_loaded()
	return _meta_nodes[_meta_nodes_by_id[id]]


static func meta_settle() -> Dictionary:
	_ensure_loaded()
	return _meta_settle


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	_errors = PackedStringArray()
	_load_materials()
	_load_moves()
	_load_items()
	_load_enemies()
	_load_dungeon()
	_load_events()
	_load_meta()
	for err in _errors:
		push_error("DataRegistry: " + err)


static func _read_json(filename: String) -> Dictionary:
	var path := "%s/%s" % [DATA_DIR, filename]
	if not FileAccess.file_exists(path):
		_errors.append("Missing data file: %s" % path)
		return {}
	var text := FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		_errors.append("Invalid JSON root in: %s" % path)
		return {}
	return parsed as Dictionary


static func _load_moves() -> void:
	_moves.clear()
	_moves_by_id.clear()
	var root := _read_json("moves.json")
	var raw_list: Array = root.get("moves", [])
	for i in raw_list.size():
		var raw: Dictionary = raw_list[i]
		var id := str(raw.get("id", ""))
		if id.is_empty() or _moves_by_id.has(id):
			_errors.append("Invalid or duplicate move id at index %d" % i)
			continue
		var entry := {
			"index": _moves.size(),
			"id": id,
			"name": str(raw.get("name", id)),
			"damage": float(raw.get("damage", 0.0)),
			"cooldown": float(raw.get("cooldown", 0.5)),
			"arc": float(raw.get("arc", 90.0)),
			"reach": float(raw.get("reach", 40.0)),
			"push": float(raw.get("push", 0.0)),
			"duration": float(raw.get("duration", 0.3)),
			"contact_start": float(raw.get("contact_start", 0.1)),
			"lunge": float(raw.get("lunge", 0.0)),
			"level": int(raw.get("level", 1)),
		}
		_moves_by_id[id] = _moves.size()
		_moves.append(entry)


static func _load_items() -> void:
	_items.clear()
	_items_by_id.clear()
	var root := _read_json("items.json")
	var raw_list: Array = root.get("items", [])
	for i in raw_list.size():
		var raw: Dictionary = raw_list[i]
		var id := str(raw.get("id", ""))
		if id.is_empty() or _items_by_id.has(id):
			_errors.append("Invalid or duplicate item id at index %d" % i)
			continue
		var requires_move := str(raw.get("requires_move", ""))
		var requires_move_index := -1
		if not requires_move.is_empty():
			if not _moves_by_id.has(requires_move):
				_errors.append("Item '%s' references unknown move '%s'" % [id, requires_move])
			else:
				requires_move_index = int(_moves_by_id[requires_move])
		var modifiers: Array[Dictionary] = []
		for mod_raw in raw.get("modifiers", []):
			var mod: Dictionary = mod_raw
			modifiers.append({
				"stat": str(mod.get("stat", "")),
				"op": str(mod.get("op", "add")),
				"value": float(mod.get("value", 0.0)),
				"cap": float(mod.get("cap", 0.0)),
			})
		var entry := {
			"index": _items.size(),
			"id": id,
			"name": str(raw.get("name", id)),
			"effect": str(raw.get("effect", "")),
			"price": int(raw.get("price", 0)),
			"color_val": Color.from_string(str(raw.get("color", "#ffffff")), Color.WHITE),
			"requires_move": requires_move,
			"requires_move_index": requires_move_index,
			"modifiers": modifiers,
		}
		if raw.has("art_cell"):
			var cell: Array = raw["art_cell"]
			if cell.size() == 2:
				entry["art_cell_vec"] = Vector2i(int(cell[0]), int(cell[1]))
			else:
				_errors.append("Item '%s' has malformed art_cell" % id)
		_items_by_id[id] = _items.size()
		_items.append(entry)


static func _load_enemies() -> void:
	_enemies.clear()
	_enemies_by_id.clear()
	_spawn_pool.clear()
	_boss_variants.clear()
	var root := _read_json("enemies.json")
	var scaling: Dictionary = root.get("depth_scaling", {})
	_enemy_scaling = {
		"hp_per_depth": float(scaling.get("hp_per_depth", 0.38)),
		"speed_per_depth": float(scaling.get("speed_per_depth", 0.045)),
		"damage_per_depth": float(scaling.get("damage_per_depth", 0.12)),
		"damage_cap": float(scaling.get("damage_cap", 1.5)),
	}
	var raw_list: Array = root.get("enemies", [])
	for i in raw_list.size():
		var raw: Dictionary = raw_list[i]
		var id := str(raw.get("id", ""))
		if id.is_empty() or _enemies_by_id.has(id):
			_errors.append("Invalid or duplicate enemy id at index %d" % i)
			continue
		var entry := {
			"index": _enemies.size(),
			"id": id,
			"name": str(raw.get("name", id)),
			"radius": float(raw.get("radius", 12.0)),
			"hp": float(raw.get("hp", 10.0)),
			"speed": float(raw.get("speed", 50.0)),
			"damage": float(raw.get("damage", 0.5)),
			"xp": int(raw.get("xp", 1)),
			"color_val": Color.from_string(str(raw.get("color", "#ffffff")), Color.WHITE),
			"armored": bool(raw.get("armored", false)),
			"hit_material": str(raw.get("hit_material", _default_material)),
			"push_factor": float(raw.get("push_factor", 1.0)),
			"sides": int(raw.get("sides", 5)),
			"ai": str(raw.get("ai", "chaser")),
		}
		if not _materials_by_id.has(entry["hit_material"]):
			_errors.append("Enemy '%s' references unknown hit_material '%s'" % [id, entry["hit_material"]])
		if raw.has("split_spawn"):
			entry["split_spawn"] = raw["split_spawn"]
		_enemies_by_id[id] = _enemies.size()
		_enemies.append(entry)

	for enemy in _enemies:
		if enemy.has("split_spawn"):
			var split: Dictionary = enemy["split_spawn"]
			var spawn_id := str(split.get("enemy_id", ""))
			if not _enemies_by_id.has(spawn_id):
				_errors.append("Enemy '%s' split_spawn references unknown enemy '%s'" % [enemy["id"], spawn_id])
			else:
				enemy["split_spawn_index"] = int(_enemies_by_id[spawn_id])
				enemy["split_spread"] = float(split.get("spread", 18.0))

	for pool_id_raw in root.get("spawn_pool", []):
		var pool_id := str(pool_id_raw)
		if not _enemies_by_id.has(pool_id):
			_errors.append("spawn_pool references unknown enemy '%s'" % pool_id)
		else:
			_spawn_pool.append(int(_enemies_by_id[pool_id]))

	for v_raw in root.get("boss_variants", []):
		var v: Dictionary = v_raw
		var summon_id := str(v.get("summon_enemy_id", ""))
		var summon_idx := -1
		if not _enemies_by_id.has(summon_id):
			_errors.append("boss_variant references unknown summon_enemy_id '%s'" % summon_id)
		else:
			summon_idx = int(_enemies_by_id[summon_id])
		_boss_variants.append({
			"hp_base": float(v.get("hp_base", 230.0)),
			"hp_per_depth": float(v.get("hp_per_depth", 150.0)),
			"speed": float(v.get("speed", 60.0)),
			"summon_enemy_id": summon_id,
			"summon_index": summon_idx,
			"summon_spread": float(v.get("summon_spread", 60.0)),
			"summon_cd": float(v.get("summon_cd", 5.2)),
			"summon_rage_cd": float(v.get("summon_rage_cd", 3.4)),
			"summon_notice": str(v.get("summon_notice", "召唤")),
		})


static func _load_dungeon() -> void:
	_themes.clear()
	_themes_by_id.clear()
	_egg_weights.clear()
	var root := _read_json("dungeon.json")
	for w in root.get("egg_weights", []):
		_egg_weights.append(int(w))
	var raw_themes: Array = root.get("themes", [])
	for i in raw_themes.size():
		var raw: Dictionary = raw_themes[i]
		var id := str(raw.get("id", ""))
		if id.is_empty() or _themes_by_id.has(id):
			_errors.append("Invalid or duplicate theme id at index %d" % i)
			continue
		var blockers: Array[Rect2i] = []
		for rect_raw in raw.get("blockers", []):
			var r: Array = rect_raw
			if r.size() == 4:
				blockers.append(Rect2i(int(r[0]), int(r[1]), int(r[2]), int(r[3])))
			else:
				_errors.append("Theme '%s' has malformed blocker rect" % id)
		var wall_material := str(raw.get("wall_material", "stone"))
		var egg_material := str(raw.get("egg_material", "chitin"))
		if not _materials_by_id.has(wall_material):
			_errors.append("Theme '%s' references unknown wall_material '%s'" % [id, wall_material])
		if not _materials_by_id.has(egg_material):
			_errors.append("Theme '%s' references unknown egg_material '%s'" % [id, egg_material])
		_themes_by_id[id] = _themes.size()
		_themes.append({
			"index": _themes.size(),
			"id": id,
			"name": str(raw.get("name", id)),
			"boss_name": str(raw.get("boss_name", "")),
			"wall_material": wall_material,
			"egg_material": egg_material,
			"blockers_rect": blockers,
		})


static func _load_materials() -> void:
	_materials.clear()
	_materials_by_id.clear()
	var root := _read_json("materials.json")
	_default_material = str(root.get("default_material", "flesh"))
	var raw_list: Array = root.get("materials", [])
	for i in raw_list.size():
		var raw: Dictionary = raw_list[i]
		var id := str(raw.get("id", ""))
		if id.is_empty() or _materials_by_id.has(id):
			_errors.append("Invalid or duplicate material id at index %d" % i)
			continue
		var entry := {
			"index": _materials.size(),
			"id": id,
			"name": str(raw.get("name", id)),
			"armored": bool(raw.get("armored", false)),
			"stop_duration": float(raw.get("stop_duration", -1.0)),
			"shake_scale": float(raw.get("shake_scale", 1.0)),
			"spark_scale": float(raw.get("spark_scale", 0.90)),
			"spark_color": Color.from_string(str(raw.get("spark_color", "#f5a52a")), Color("#f5a52a")),
			"spark_core_color": Color.from_string(str(raw.get("spark_core_color", "#fff4bd")), Color("#fff4bd")),
			"blood": bool(raw.get("blood", true)),
			"blood_color": Color.from_string(str(raw.get("blood_color", "#e3314c")), Color("#e3314c")),
			"blood_dark_color": Color.from_string(str(raw.get("blood_dark_color", "#8c1631")), Color("#8c1631")),
			"blood_drop_color": Color.from_string(str(raw.get("blood_drop_color", "#c62643")), Color("#c62643")),
			"sound_key": str(raw.get("sound_key", id)),
			"fallback_sound_key": str(raw.get("fallback_sound_key", _default_material)),
			"sound_path": str(raw.get("sound_path", "")),
			"pitch_min": float(raw.get("pitch_min", 1.0)),
			"pitch_max": float(raw.get("pitch_max", 1.0)),
		}
		_materials_by_id[id] = _materials.size()
		_materials.append(entry)
	if not _materials_by_id.has(_default_material):
		_errors.append("Default material '%s' is missing from materials.json" % _default_material)


static func _load_events() -> void:
	_events.clear()
	var root := _read_json("events.json")
	var raw_list: Array = root.get("events", [])
	for i in raw_list.size():
		var raw: Dictionary = raw_list[i]
		var id := str(raw.get("id", ""))
		var title := str(raw.get("title", ""))
		var desc := str(raw.get("desc", ""))
		if id.is_empty() or title.is_empty():
			_errors.append("Event at index %d missing id or title" % i)
			continue
		var opts: Array[Dictionary] = []
		for opt_raw in raw.get("options", []):
			var opt: Dictionary = opt_raw
			var entry := {
				"text": str(opt.get("text", "")),
				"fx": str(opt.get("fx", "")),
				"dragon": float(opt.get("dragon", 0.0)),
				"demon": float(opt.get("demon", 0.0)),
				"hp": float(opt.get("hp", 0.0)),
				"coins": int(opt.get("coins", 0)),
				"attack": float(opt.get("attack", 0.0)),
				"xp": float(opt.get("xp", 0.0)),
				"item": bool(opt.get("item", false)),
			}
			if entry.text.is_empty() or entry.fx.is_empty():
				_errors.append("Event '%s' has an option missing text or fx" % id)
			opts.append(entry)
		if opts.size() != 2:
			_errors.append("Event '%s' must define exactly 2 options" % id)
		var breath_total := 0.0
		for entry in opts:
			breath_total += absf(entry.dragon) + absf(entry.demon)
		if breath_total <= 0.0:
			_errors.append("Event '%s' options do not affect any breath" % id)
		_events.append({"index": _events.size(), "id": id, "title": title, "desc": desc, "opts": opts})


static func _load_meta() -> void:
	_meta_nodes.clear()
	_meta_nodes_by_id.clear()
	var root := _read_json("meta.json")
	var settle: Dictionary = root.get("settle", {})
	var control_node := str(settle.get("ember_control_node", "G1"))
	_meta_settle = {
		"floor_ember": int(settle.get("floor_ember", 5)),
		"boss_ember": int(settle.get("boss_ember", 20)),
		"win_ember": int(settle.get("win_ember", 60)),
		"daily_win_ember": int(settle.get("daily_win_ember", 30)),
		"death_keep": float(settle.get("death_keep", 0.5)),
		"ember_control_node": control_node,
		"ember_control_bonus": float(settle.get("ember_control_bonus", 0.15)),
	}
	var raw_list: Array = root.get("nodes", [])
	for i in raw_list.size():
		var raw: Dictionary = raw_list[i]
		var id := str(raw.get("id", ""))
		if id.is_empty() or _meta_nodes_by_id.has(id):
			_errors.append("Invalid or duplicate meta node id at index %d" % i)
			continue
		var costs: Array[int] = []
		for cost_raw in raw.get("costs", []):
			var cost := int(cost_raw)
			if cost <= 0:
				_errors.append("Meta node '%s' has non-positive cost" % id)
			costs.append(cost)
		if costs.is_empty():
			_errors.append("Meta node '%s' has no costs" % id)
		var branch := int(raw.get("branch", 0))
		if branch < 0 or branch > 2:
			_errors.append("Meta node '%s' has invalid branch %d" % [id, branch])
		_meta_nodes_by_id[id] = _meta_nodes.size()
		_meta_nodes.append({
			"index": _meta_nodes.size(),
			"id": id,
			"branch": branch,
			"name": str(raw.get("name", id)),
			"desc": str(raw.get("desc", "")),
			"costs": costs,
			"req": str(raw.get("req", "")),
		})
	for node in _meta_nodes:
		var req := str(node.req)
		if not req.is_empty():
			if not _meta_nodes_by_id.has(req):
				_errors.append("Meta node '%s' references unknown req '%s'" % [node.id, req])
			elif req == node.id:
				_errors.append("Meta node '%s' requires itself" % node.id)
	if not _meta_nodes_by_id.has(control_node):
		_errors.append("meta settle references unknown ember_control_node '%s'" % control_node)
