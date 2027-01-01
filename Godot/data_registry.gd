class_name DataRegistry
extends RefCounted
## Loads, validates, and caches static game tables from res://data/*.json.

const DATA_DIR := "res://data"

const REAPER_BONES := "res://spiders2d/reaper/"
## 负岳蛛数值的默认值（enemies.json 的 colossus），字段说明见 data/README.md
const COLOSSUS_DEFAULTS := {
	"rage_rate": 1.5, "windup_rate": 1.15, "stun_damage": 1.25, "turn": 0.34, "turn_rage": 0.06,
	"charge": {"speed": 2400.0, "speed_rage": 2880.0, "least": 140.0, "most": 560.0, "half_width": 70.0, "damage": 0.6, "radius": 150.0},
	"blast": {"radius": 250.0, "damage": 1.2},
	"throw": {"flight": 0.8, "radius": 110.0, "follow": 0.7},
	"rocks": {"count": 18.0, "count_rage": 24.0, "first": 1.3, "spread": 2.2, "warn": 1.0, "radius": 55.0, "damage": 0.5, "near": 150.0, "near_share": 0.7},
	"burrow": {"bites": 3.0, "radius": 75.0, "damage": 0.5, "speed": 480.0, "stand": 62.0, "leap_from": 240.0, "leap_chance_near": 0.35, "leap_chance_far": 0.65, "leap_most": 480.0, "leap_radius": 150.0, "leap_damage": 1.0},
}
static var _loaded := false
static var _errors := PackedStringArray()

static var _items: Array[Dictionary] = []
static var _items_by_id: Dictionary = {}

static var _treasures: Array[Dictionary] = []
static var _treasures_by_id: Dictionary = {}

static var _moves: Array[Dictionary] = []
static var _moves_by_id: Dictionary = {}

static var _demon_moves: Array[Dictionary] = []
static var _demon_moves_by_id: Dictionary = {}
static var _counter_cfg: Dictionary = {}

static var _enemies: Array[Dictionary] = []
static var _enemies_by_id: Dictionary = {}
static var _enemy_scaling: Dictionary = {}
static var _spawn_pool: Array[int] = []
static var _boss_variants: Array[Dictionary] = []
static var _spider_boss := {}
static var _reaper_shade := {}
static var _boss_tables := {}
static var _boss_shades := {}

static var _themes: Array[Dictionary] = []
static var _themes_by_id: Dictionary = {}
static var _egg_weights: Array[int] = []
static var _cavern_look := {}

static var _materials: Array[Dictionary] = []
static var _materials_by_id: Dictionary = {}
static var _impact_tiers: Array[Dictionary] = []      # 一刀的轻重分档，从轻到重
static var _impact_extras: Dictionary = {}            # crit / kill 再往上加的
const DEBRIS_KINDS := ["drop", "spark", "chip", "wisp", "shred"]
static var _default_material := "flesh"

static var _events: Array[Dictionary] = []
static var _meta_nodes: Array[Dictionary] = []
static var _meta_nodes_by_id: Dictionary = {}
static var _meta_settle: Dictionary = {}

static var _card_rules: Dictionary = {}
static var _affixes: Array[Dictionary] = []
static var _big_cards: Array[Dictionary] = []
static var _small_cards: Array[Dictionary] = []

static var _hub_city: Dictionary = {}
static var _town_sky: Dictionary = {}
static var _spider_rig: Dictionary = {}
static var _combat_fx: Dictionary = {}
static var _combat_sounds: Dictionary = {}
static var _hero_sounds_cfg: Dictionary = {}
static var _enemy_sounds_cfg: Dictionary = {}
static var _enemy_sounds: Array[Dictionary] = []
static var _enemy_sounds_by_id: Dictionary = {}
static var _enemy_death_sounds: Dictionary = {}
static var _hero_sounds: Array[Dictionary] = []
static var _hero_sounds_by_id: Dictionary = {}
static var _hero_move_sounds: Dictionary = {}
static var _spider_kinds: Dictionary = {}
static var _ailments: Dictionary = {}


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


static func treasures() -> Array[Dictionary]:
	_ensure_loaded()
	return _treasures


static func treasure(index: int) -> Dictionary:
	_ensure_loaded()
	return _treasures[index]


static func treasure_by_id(id: String) -> Dictionary:
	_ensure_loaded()
	return _treasures[_treasures_by_id[id]]


static func treasure_index(id: String) -> int:
	_ensure_loaded()
	return int(_treasures_by_id.get(id, -1))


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


static func counter_config() -> Dictionary:
	_ensure_loaded()
	return _counter_cfg


## 魔族重击四连独立于基础三连：索引 0..3 对应 Heavy_A/B/C/D（突刺仍是第三段但不再放剑气）。
static func demon_moves() -> Array[Dictionary]:
	_ensure_loaded()
	return _demon_moves


static func demon_move(index: int) -> Dictionary:
	_ensure_loaded()
	return _demon_moves[index]


static func demon_move_index(id: String) -> int:
	_ensure_loaded()
	return int(_demon_moves_by_id.get(id, -1))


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


## 主角身上的持续状态：减速、定身、灼烧、中毒
static func ailment(id: String) -> Dictionary:
	_ensure_loaded()
	return _ailments[id]


static func has_ailment(id: String) -> bool:
	_ensure_loaded()
	return _ailments.has(id)


## 这个主题自己的刷怪表 [{enemy, weight, max, cost}]；空的用公共的 spawn_pool
static func theme_spawns(index: int, depth := 0) -> Array:
	return theme_floor_rule(index, depth).get("spawns", [])


## 每间房的刷怪名额 (最少, 最多)；没写的主题是零
static func theme_spawn_budget(index: int, depth := 0) -> Vector2:
	return theme_floor_rule(index, depth).get("spawn_budget", Vector2.ZERO)


## 主题某一层的规则：几间房、怎么连、名额和刷怪表；没写的主题是空的，层数超出的用最后一条
static func theme_floor_rule(index: int, depth: int) -> Dictionary:
	_ensure_loaded()
	var rules: Array = _themes[index]["floor_rules"] if index >= 0 and index < _themes.size() else []
	return rules[clampi(depth, 0, rules.size() - 1)] if not rules.is_empty() else {}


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


## 这个副本的内容档位：越大，第 1 层就能出越靠后的怪，见 Dungeon.rank()
static func theme_tier(index: int) -> int:
	_ensure_loaded()
	return _themes[index]["tier"]


## 这个主题连着几层
static func theme_floors(index: int) -> int:
	_ensure_loaded()
	return _themes[index]["floors"]


static func theme_boss_name(index: int) -> String:
	_ensure_loaded()
	return _themes[index]["boss_name"]


static func theme_blockers(index: int) -> Array[Rect2i]:
	_ensure_loaded()
	if index < 0 or index >= _themes.size():
		return []
	return _themes[index]["blockers_rect"]


## HD-2D 大房间的参数；没有的主题返回空字典，仍用 21×12 的单屏房间
static func theme_cavern(index: int) -> Dictionary:
	_ensure_loaded()
	if index < 0 or index >= _themes.size():
		return {}
	return _themes[index]["cavern"]


## 蛛巢场景的素材、灯光和镜头（cavern.json），原样返回，只做校验
static func cavern_look() -> Dictionary:
	_ensure_loaded()
	return _cavern_look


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


## 这种材质的受击声文件；有几个变体时 sound_path 里的 %d 依次换成 1、2……
static func material_sounds(mat: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	var path := str(mat.get("sound_path", ""))
	if path.is_empty():
		return out
	if not "%d" in path:
		out.append(path)
		return out
	for take in range(1, int(mat.get("sound_takes", 1)) + 1):
		out.append(path % take)
	return out


## 这么重的一下落在哪一档
static func impact_tier(weight: float) -> Dictionary:
	_ensure_loaded()
	var best := _impact_tiers[0]
	for tier in _impact_tiers:
		if weight >= tier.from:
			best = tier
	return best


static func impact_tiers() -> Array[Dictionary]:
	_ensure_loaded()
	return _impact_tiers


## crit 或 kill 额外加的顿帧、震屏、碎屑和声音
static func impact_extra(id: String) -> Dictionary:
	_ensure_loaded()
	return _impact_extras[id]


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


## 主城灰盒布局（hub_city.json）。pos 转为 Vector2(x, z)，size 转为 Vector3(宽, 高, 深)，颜色转为 Color。
static func card_rules() -> Dictionary:
	_ensure_loaded()
	return _card_rules


static func affixes() -> Array[Dictionary]:
	_ensure_loaded()
	return _affixes


static func big_cards() -> Array[Dictionary]:
	_ensure_loaded()
	return _big_cards


static func small_cards() -> Array[Dictionary]:
	_ensure_loaded()
	return _small_cards


## 下面四个找不到都返回空字典：存档里可能留着已经删掉的卡和词条
static func affix(id: String) -> Dictionary:
	return _row_where(affixes(), "id", id)


static func big_card(id: String) -> Dictionary:
	return _row_where(big_cards(), "id", id)


static func big_card_of(boss: String) -> Dictionary:
	return _row_where(big_cards(), "boss", boss)


static func small_card(id: String) -> Dictionary:
	return _row_where(small_cards(), "id", id)


static func _row_where(rows: Array[Dictionary], key: String, value: String) -> Dictionary:
	for row in rows:
		if row[key] == value:
			return row
	return {}


static func hub_city() -> Dictionary:
	_ensure_loaded()
	return _hub_city


## 小镇一天的光照（town_sky.json），原样返回，只做校验
static func town_sky() -> Dictionary:
	_ensure_loaded()
	return _town_sky


## 一个战斗特效的序列帧数据（combat_fx.json），图集是 combat_fx/<id>.png
static func combat_fx(id: String) -> Dictionary:
	_ensure_loaded()
	return _combat_fx[id]


## 一个战斗特效配的几层声音（combat_sounds.json），没配的是空的
static func combat_sounds(id: String) -> Array:
	_ensure_loaded()
	return _combat_sounds.get(id, [])


static func hero_sounds_config() -> Dictionary:
	_ensure_loaded()
	return _hero_sounds_cfg


static func enemy_sounds_config() -> Dictionary:
	_ensure_loaded()
	return _enemy_sounds_cfg


static func enemy_sounds() -> Array[Dictionary]:
	_ensure_loaded()
	return _enemy_sounds


static func enemy_sound(id: String) -> Dictionary:
	_ensure_loaded()
	return _enemy_sounds_by_id.get(id, {})


static func enemy_death_sound(material_id: String) -> String:
	_ensure_loaded()
	return str(_enemy_death_sounds.get(material_id, _enemy_sounds_cfg.get("default_death", "enemy_death_flesh")))


static func hero_sounds() -> Array[Dictionary]:
	_ensure_loaded()
	return _hero_sounds


static func hero_sound(id: String) -> Dictionary:
	_ensure_loaded()
	return _hero_sounds_by_id.get(id, {})


static func hero_move_cue(move_id: String) -> Dictionary:
	_ensure_loaded()
	var raw: Variant = _hero_move_sounds.get(move_id, {})
	if raw is Dictionary:
		return {"sound": str(raw.get("sound", "")), "at": float(raw.get("at", 0.0))}
	return {"sound": str(raw), "at": 0.0}


static func hero_move_sound(move_id: String) -> String:
	return str(hero_move_cue(move_id).sound)


static func hero_sound_paths(spec: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	var path := str(spec.get("path", ""))
	if path.is_empty():
		return out
	var takes := maxi(1, int(spec.get("takes", 1)))
	if not path.contains("%d"):
		out.append(path)
		return out
	for take in range(1, takes + 1):
		out.append(path % take)
	return out


static func combat_fx_ids() -> Array:
	_ensure_loaded()
	return _combat_fx.keys()


## 蜘蛛小怪的 2D 公共骨架、远程弹和种类表（spider_rig.json），原样返回，只做校验
static func spider_rig() -> Dictionary:
	_ensure_loaded()
	return _spider_rig


## 某一种蜘蛛合并了自己差异之后的完整骨架，另带 name、scale、actions、shot、fx
static func spider_kind(id: String) -> Dictionary:
	_ensure_loaded()
	return _spider_kinds[id]


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	_errors = PackedStringArray()
	_load_materials()
	_load_moves()
	_load_demon_moves()
	_load_items()
	_load_treasures()
	_load_enemies()
	_load_dungeon()
	_load_events()
	_load_meta()
	_load_hub_city()
	_load_town_sky()
	_load_combat_fx()
	_load_combat_sounds()
	_load_hero_sounds()
	_load_cards()
	_load_enemy_sounds()
	_load_spider_rig()
	_check_spiders()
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
		var entry := _make_move_entry(raw, _moves.size(), id)
		_moves_by_id[id] = _moves.size()
		_moves.append(entry)
	_counter_cfg = {}
	var raw_counter: Variant = root.get("counter", {})
	if typeof(raw_counter) == TYPE_DICTIONARY and not (raw_counter as Dictionary).is_empty():
		for key: String in ["name", "damage", "weight", "push", "fps", "charge_frames", "guard_frames",
				"dash_frames", "timeout_frames", "guard_start", "guard_length", "guard_radius",
				"dash_distance", "dash_move_time", "dash_hit_from", "dash_hit_to", "dash_hit_radius",
				"parry_material", "parry_weight", "parry_shake", "parry_shake_time"]:
			if not (raw_counter as Dictionary).has(key):
				_errors.append("moves.json counter config is missing '%s'" % key)
		if raw_counter.has("parry_material") and not _materials_by_id.has(str(raw_counter.parry_material)):
			_errors.append("moves.json counter parry_material '%s' is unknown" % str(raw_counter.parry_material))
		for key: String in ["damage", "weight", "push", "fps", "charge_frames", "guard_frames",
				"dash_frames", "timeout_frames", "guard_start", "guard_length", "guard_radius",
				"dash_distance", "dash_move_time", "dash_hit_radius", "parry_weight", "parry_shake", "parry_shake_time"]:
			if raw_counter.has(key) and float(raw_counter[key]) <= 0.0:
				_errors.append("moves.json counter '%s' must be positive" % key)
		if raw_counter.has("dash_hit_from") and raw_counter.has("dash_hit_to") \
				and float(raw_counter.dash_hit_to) <= float(raw_counter.dash_hit_from):
			_errors.append("moves.json counter dash_hit_to must exceed dash_hit_from")
		_counter_cfg = (raw_counter as Dictionary).duplicate(true)
	else:
		_errors.append("moves.json needs a counter config object")


static func _load_demon_moves() -> void:
	_demon_moves.clear()
	_demon_moves_by_id.clear()
	var raw_list: Array = _read_json("demon_moves.json").get("moves", [])
	if raw_list.size() != 4:
		_errors.append("demon_moves.json must define exactly 4 moves (got %d)" % raw_list.size())
	for i in raw_list.size():
		var raw: Dictionary = raw_list[i]
		var id := str(raw.get("id", ""))
		if id.is_empty() or _demon_moves_by_id.has(id) or _moves_by_id.has(id):
			_errors.append("Invalid or duplicate demon move id at index %d" % i)
			continue
		var entry := _make_move_entry(raw, _demon_moves.size(), id)
		_demon_moves_by_id[id] = _demon_moves.size()
		_demon_moves.append(entry)


static func _make_move_entry(raw: Dictionary, index: int, id: String) -> Dictionary:
	return {
		"index": index,
		"id": id,
		"name": str(raw.get("name", id)),
		"damage": float(raw.get("damage", 0.0)),
		"cooldown": float(raw.get("cooldown", 0.5)),
		"arc": float(raw.get("arc", 90.0)),
		"arc_offset": float(raw.get("arc_offset", 0.0)),
		"reach": float(raw.get("reach", 40.0)),
		"push": float(raw.get("push", 0.0)),
		"weight": float(raw.get("weight", 1.0)),
		"duration": float(raw.get("duration", 0.3)),
		"contact_start": float(raw.get("contact_start", 0.1)),
		"contact_end": float(raw.get("contact_end", 0.9)),
		"lunge": float(raw.get("lunge", 0.0)),
		"wave_release": float(raw.get("wave_release", 0.30)),
		"level": int(raw.get("level", 1)),
	}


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
		var entry := {
			"index": _items.size(),
			"id": id,
			"name": str(raw.get("name", id)),
			"effect": str(raw.get("effect", "")),
			"price": int(raw.get("price", 0)),
			"color_val": Color.from_string(str(raw.get("color", "#ffffff")), Color.WHITE),
			"requires_move": requires_move,
			"requires_move_index": requires_move_index,
			"consumable": bool(raw.get("consumable", false)),
			"modifiers": _make_modifiers(raw.get("modifiers", [])),
		}
		if raw.has("art_cell"):
			var cell: Array = raw["art_cell"]
			if cell.size() == 2:
				entry["art_cell_vec"] = Vector2i(int(cell[0]), int(cell[1]))
			else:
				_errors.append("Item '%s' has malformed art_cell" % id)
		_items_by_id[id] = _items.size()
		_items.append(entry)


static func _make_modifiers(raw_list: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for mod: Dictionary in raw_list:
		out.append({
			"stat": str(mod.get("stat", "")),
			"op": str(mod.get("op", "add")),
			"value": float(mod.get("value", 0.0)),
			"cap": float(mod.get("cap", 334.0)),      # 100 血制：生命上限硬上限 334（旧制 10 格）
		})
	return out


static func _load_treasures() -> void:
	# 宝物：可主动使用的稀有道具（局内货币购买，收进宝物栏，由按钮/按键触发）
	_treasures.clear()
	_treasures_by_id.clear()
	var root := _read_json("treasures.json")
	var raw_list: Array = root.get("treasures", [])
	if raw_list.is_empty():
		_errors.append("treasures.json must define at least one treasure")
	for i in raw_list.size():
		var raw: Dictionary = raw_list[i]
		var id := str(raw.get("id", ""))
		if id.is_empty() or _treasures_by_id.has(id):
			_errors.append("Invalid or duplicate treasure id at index %d" % i)
			continue
		var entry := {
			"index": _treasures.size(),
			"id": id,
			"name": str(raw.get("name", id)),
			"effect": str(raw.get("effect", "")),
			"price": maxi(0, int(raw.get("price", 0))),
			"color_val": Color.from_string(str(raw.get("color", "#ffffff")), Color.WHITE),
			"action": str(raw.get("action", "")),
			"duration": maxf(0.05, float(raw.get("duration", 1.0))),
			"impact_time": clampf(float(raw.get("impact_time", 0.0)), 0.0, float(raw.get("duration", 1.0))),
			"release_frame": maxi(0, int(raw.get("release_frame", 0))),
			"opacity": clampf(float(raw.get("opacity", 0.2)), 0.0, 1.0),
			"stealth_duration": maxf(0.0, float(raw.get("stealth_duration", 0.0))),
			"cooldown": maxf(0.0, float(raw.get("cooldown", 0.0))),
			"passive": bool(raw.get("passive", false)),
			"delay": maxf(0.0, float(raw.get("delay", 0.5))),
			"active_duration": maxf(0.0, float(raw.get("active_duration", 0.0))),
		}
		if bool(entry.passive):
			if float(entry.delay) <= 0.0:
				_errors.append("Passive treasure '%s' has non-positive delay" % id)
		elif entry.action.is_empty():
			if float(entry.active_duration) <= 0.0:
				_errors.append("Active treasure '%s' is missing action or active_duration" % id)
		else:
			if entry.duration <= 0.0 or entry.stealth_duration <= 0.0:
				_errors.append("Treasure '%s' has non-positive duration" % id)
		_treasures_by_id[id] = _treasures.size()
		_treasures.append(entry)


## 蜘蛛的打法，补上没写的项。含义见 data/README.md
static func _make_spider(raw: Dictionary) -> Dictionary:
	var out := {"skin": "", "near": 0.0, "far": 0.0, "strafe": 0.0, "retreat": 0.0, "turn": 540.0, "rush": 1.0, "burst": {}}
	out.merge(raw, true)
	out.attacks = []
	for source: Dictionary in raw.get("attacks", []):
		var attack := {"act": "", "range": [0.0, 0.0], "cooldown": 1.0, "recover": 0.0, "damage": 1.0, "aim_degrees": 180.0, "when": "", "unless": "", "ailment": "",
			"dash": 0.0, "reach": 0.0, "arc_degrees": 360.0, "turn": 0.0, "shot": "", "flight": 0.0, "lob": false, "pool": {}, "hold": 0.0, "tick": 0.0,
			"ahead": 0.0, "radius": 0.0}
		attack.merge(source, true)
		if not attack.pool.is_empty():
			var pool := {"fx": "", "radius": 0.0, "seconds": 0.0, "hold": 0.0, "most": 999}
			pool.merge(attack.pool, true)
			attack.pool = pool
		out.attacks.append(attack)
	return out


## 打法里提到的皮肤、动作、弹体、特效、状态都要存在（骨架数据最后才读，所以单独查）
static func _check_spiders() -> void:
	for id: String in _ailments:
		var spec: Dictionary = _ailments[id]
		if spec.fx != "":
			_check_fx("Ailment '%s'" % id, spec, ["fx"], [])
		if spec.seconds <= 0.0 or (spec.damage > 0.0 and spec.interval <= 0.0):
			_errors.append("Ailment '%s' needs seconds, and an interval if it hurts" % id)
		if spec.again != "" and not _ailments.has(spec.again):
			_errors.append("Ailment '%s' turns into unknown '%s'" % [id, spec.again])
	for enemy in _enemies:
		if not enemy.has("spider"):
			continue
		var at := "Enemy '%s'" % enemy.id
		var spider: Dictionary = enemy.spider
		if not _spider_kinds.has(spider.skin):
			_errors.append("%s has unknown spider skin '%s'" % [at, spider.skin])
			continue
		var kind: Dictionary = _spider_kinds[spider.skin]
		if spider.attacks.is_empty():
			_errors.append("%s has no attacks" % at)
		var used: Array = [spider.burst.get("ailment", "")]
		if not spider.burst.is_empty():
			_check_fx(at + " burst", spider.burst, ["fx"], [])
		for attack: Dictionary in spider.attacks:
			used.append_array([attack.ailment, attack.when, attack.unless])
			if not attack.pool.is_empty():
				_check_fx(at + " pool", attack.pool, ["fx"], [])
				if attack.pool.radius <= 0.0 or attack.pool.seconds <= 0.0:
					_errors.append("%s pool needs a radius and seconds" % at)
			for action: String in [attack.act + "_windup", attack.act]:
				if not action in kind.actions:
					_errors.append("%s cannot '%s'" % [at, action])
			if attack.act == "spit" and not _spider_rig.get("shots", {}).has(attack.shot):
				_errors.append("%s spits unknown shot '%s'" % [at, attack.shot])
			if attack.range.size() != 2 or attack.range[1] <= attack.range[0]:
				_errors.append("%s attack '%s' needs a range [near, far]" % [at, attack.act])
			if attack.hold > 0.0 and attack.tick <= 0.0:
				_errors.append("%s attack '%s' needs a tick" % [at, attack.act])
		for id: String in used:
			if id != "" and not _ailments.has(id):
				_errors.append("%s references unknown ailment '%s'" % [at, id])


## 葬刀蛛的打法；招式时间表另在 spider_boss.json
static func spider_boss() -> Dictionary:
	if _spider_boss.is_empty():
		_spider_boss = _read_json("spider_boss.json")
	return _spider_boss


## 葬刀蛛每帧的三维关节点（与影子共用，主线程懒加载缓存，无需 Spine 运行库）
static func reaper_shade() -> Dictionary:
	if _reaper_shade.is_empty():
		var text := FileAccess.get_file_as_string("res://spiders2d/reaper/shade.json")
		var parsed: Variant = JSON.parse_string(text)
		_reaper_shade = parsed if parsed is Dictionary else {}
	return _reaper_shade


## 骨架 Boss 的招式时间表（data 下的文件名）→ 动作名 → {seconds, loop, events, pace}
static func boss_moves(file := "spider_boss.json") -> Dictionary:
	if file == "spider_boss.json":
		return spider_boss().get("moves", {})
	if not _boss_tables.has(file):
		_boss_tables[file] = _read_json(file).get("moves", {})
	return _boss_tables[file]


## 骨架 Boss 每帧的三维关节点；dir 是骨架目录
static func boss_shade(dir := REAPER_BONES) -> Dictionary:
	if dir == REAPER_BONES:
		return reaper_shade()
	if not _boss_shades.has(dir):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(dir + "shade.json"))
		_boss_shades[dir] = parsed if parsed is Dictionary else {}
	return _boss_shades[dir]


## 负岳蛛独有的数值，缺的用默认
static func _make_colossus(id: String, raw: Dictionary) -> Dictionary:
	var out := {}
	for group: String in COLOSSUS_DEFAULTS:
		var base: Variant = COLOSSUS_DEFAULTS[group]
		if base is Dictionary:
			var merged: Dictionary = base.duplicate()
			merged.merge(raw.get(group, {}), true)
			for key: String in merged:
				if float(merged[key]) < 0.0:
					_errors.append("Enemy '%s' colossus %s.%s must not be negative" % [id, group, key])
			out[group] = merged
		else:
			out[group] = float(raw.get(group, base))
			if out[group] <= 0.0:
				_errors.append("Enemy '%s' colossus %s must be positive" % [id, group])
	for key: String in raw:
		if not COLOSSUS_DEFAULTS.has(key):
			_errors.append("Enemy '%s' colossus has unknown field '%s'" % [id, key])
	if out.charge.speed <= 0.0 or out.charge.speed_rage <= 0.0 or out.throw.flight <= 0.0 or out.rocks.warn <= 0.0:
		_errors.append("Enemy '%s' colossus speed, flight and warn must be positive" % id)
	return out


static func _make_reaper(id: String, raw: Dictionary) -> Dictionary:
	var out := {"moves": "spider_boss.json", "sprites": "", "bones": REAPER_BONES, "atlas": REAPER_BONES + "spider_boss.atlas", "span": [-104.0, -92.0, 208.0, 138.0], "scale": 3.4, "dot": 2.0, "hurt_radius": 44.0, "depth": 0.46, "near": 100.0, "rage_at": 0.5, "rage_pace": 1.0, "rage_cooldown": 1.0, "ailment": "", "heavy_stab": 1.0,
		"sidestep": 100.0, "leap_short": 60.0, "leap_most": 400.0, "warn": "#ffffff", "hot": "#ff0000", "sounds": {}}
	out.merge(raw, true)
	out.warn = Color(str(out.warn))
	out.hot = Color(str(out.hot))
	out.span = Rect2(out.span[0], out.span[1], out.span[2], out.span[3])
	out["poses"] = out.sprites if out.sprites != "" else out.bones      # 影子和受击判定读哪套关节：跟着画面走
	if out.sprites != "" and not (FileAccess.file_exists(out.sprites + "frames.bin") and FileAccess.file_exists(out.sprites + "shade.json")):
		_errors.append("Enemy '%s' reaper sprites missing in '%s'" % [id, out.sprites])
	out.attacks = []
	out.hitzones = []
	var wave: Dictionary = raw.get("slam_wave", {})
	if not wave.is_empty():
		var slam := {
			"radius": float(wave.get("radius", 0.0)),
			"damage": float(wave.get("damage", 0.0)),
			"knock_speed": float(wave.get("knock_speed", 0.0)),
			"knock_drag": float(wave.get("knock_drag", 6.5)),
			"lock": float(wave.get("lock", 0.0)),
			"knockdown": float(wave.get("knockdown", 0.0)),
			"shake_scale": float(wave.get("shake_scale", 0.0)),
			"shake_duration": float(wave.get("shake_duration", 0.0)),
		}
		if slam.radius <= 0.0 or slam.damage < 0.0 or slam.knock_speed < 0.0 or slam.knock_drag <= 0.0 or slam.lock < 0.0 or slam.knockdown < 0.0 or slam.shake_scale < 0.0 or slam.shake_duration < 0.0:
			_errors.append("Enemy '%s' reaper slam_wave has invalid parameters" % id)
		out["slam_wave"] = slam
	else:
		out["slam_wave"] = {}
	if boss_moves(out.moves).is_empty():
		_errors.append("Enemy '%s' reaper has no moves in '%s'" % [id, out.moves])
	if out.scale <= 0.0 or out.depth <= 0.0 or out.dot <= 0.0:
		_errors.append("Enemy '%s' reaper needs a positive scale, dot and depth" % id)
	if out.ailment != "" and not _ailments.has(out.ailment):
		_errors.append("Enemy '%s' references unknown ailment '%s'" % [id, out.ailment])
	for source: Dictionary in raw.get("hitzones", []):
		var zone := {
			"id": str(source.get("id", "")),
			"name": str(source.get("name", source.get("id", ""))),
			"shape": str(source.get("shape", "")),
			"material": str(source.get("material", "")),
			"multiplier": float(source.get("multiplier", 1.0)),
			"radius": float(source.get("radius", 0.0)),
		}
		if zone.id.is_empty():
			_errors.append("Enemy '%s' reaper hitzone missing id" % id)
		if not _materials_by_id.has(zone.material):
			_errors.append("Enemy '%s' reaper hitzone '%s' references unknown material '%s'" % [id, zone.id, zone.material])
		if zone.multiplier < 0.0:
			_errors.append("Enemy '%s' reaper hitzone '%s' multiplier must be non-negative" % [id, zone.id])
		if zone.radius <= 0.0:
			_errors.append("Enemy '%s' reaper hitzone '%s' radius must be positive" % [id, zone.id])
		if zone.shape == "point":
			zone["point"] = int(source.get("point", -1))
			if zone["point"] < 0:
				_errors.append("Enemy '%s' reaper hitzone '%s' needs a non-negative point index" % [id, zone.id])
		elif zone.shape == "capsules":
			var groups: Array[int] = []
			for g in source.get("groups", []):
				groups.append(int(g))
			if groups.is_empty() or groups.any(func(g: int) -> bool: return g < 0):
				_errors.append("Enemy '%s' reaper hitzone '%s' needs valid limb groups" % [id, zone.id])
			zone["groups"] = groups
		else:
			_errors.append("Enemy '%s' reaper hitzone '%s' has unknown shape '%s'" % [id, zone.id, zone.shape])
		if source.has("stone"):                        # 这个部位外面的石甲：打空 hp 才露出血肉
			var stone := {"hp": float(source.stone.get("hp", 0.0)), "material": str(source.stone.get("material", "stone")), "multiplier": float(source.stone.get("multiplier", 1.0))}
			if stone.hp <= 0.0 or stone.multiplier <= 0.0 or not _materials_by_id.has(stone.material):
				_errors.append("Enemy '%s' reaper hitzone '%s' has an invalid stone block" % [id, zone.id])
			zone["stone"] = stone
		out.hitzones.append(zone)
	for source: Dictionary in raw.get("attacks", []):
		var attack := {"act": "", "range": [0.0, 0.0], "weight": 1.0, "cooldown": 1.0, "rest": 0.0, "damage": 1.0, "rage": false}
		attack.merge(source, true)
		var needs: Array = {"thrust_sweep": ["thrust_sweep_L", "thrust_sweep_R"], "grab_thrust": ["grab_thrust", "grab_hit", "grab_miss"],
			"charge": ["charge_windup", "charge_run", "charge_slam"], "burrow": ["burrow_in", "burrow_bite", "burrow_bite_end", "burrow_out", "burrow_leap"]}.get(attack.act, [attack.act])
		for act: String in needs:
			if not boss_moves(out.moves).has(act):
				_errors.append("Enemy '%s' has unknown reaper move '%s'" % [id, act])
		if attack.range.size() != 2 or attack.range[1] <= attack.range[0]:
			_errors.append("Enemy '%s' attack '%s' needs a range [near, far]" % [id, attack.act])
		out.attacks.append(attack)
	if out.attacks.is_empty():
		_errors.append("Enemy '%s' uses ai 'reaper' but has no reaper attacks" % id)
	return out


static func _load_enemies() -> void:
	_spider_boss = {}
	_boss_tables = {}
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
		"damage_cap": float(scaling.get("damage_cap", 25.0)),     # 怪物总伤害 -50%：敌方基础伤害 7~17，上限 25
	}
	_ailments.clear()
	for raw: Dictionary in root.get("ailments", []):
		_ailments[str(raw.get("id", ""))] = {"id": str(raw.get("id", "")), "name": str(raw.get("name", "")), "color": Color(str(raw.get("color", "#ffffff"))),
			"seconds": float(raw.get("seconds", 0.0)), "interval": float(raw.get("interval", 0.0)), "damage": float(raw.get("damage", 0.0)),
			"move": float(raw.get("move", 1.0)), "again": str(raw.get("again", "")), "resist": float(raw.get("resist", 0.0)),
			"fx": str(raw.get("fx", "")), "fade": float(raw.get("fade", 1.0)), "dash_frees": bool(raw.get("dash_frees", false)), "hit_frees": bool(raw.get("hit_frees", false))}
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
			"damage": float(raw.get("damage", 8.0)),      # 怪物总伤害 -50%：缺省相当于旧制半格（0.5）
			"xp": int(raw.get("xp", 1)),
			"color_val": Color.from_string(str(raw.get("color", "#ffffff")), Color.WHITE),
			"armored": bool(raw.get("armored", false)),
			"hit_material": str(raw.get("hit_material", _default_material)),
			"push_factor": float(raw.get("push_factor", 1.0)),
			"sides": int(raw.get("sides", 5)),
			"ai": str(raw.get("ai", "chaser")),
			"draft": bool(raw.get("draft", false)),
			"death_time": float(raw.get("death_time", 0.45)),
			"weapons": raw.get("weapons", []),
			"elite": bool(raw.get("elite", false)),                   # 屏幕下方显示大血条
			"spawn_cost": float(raw.get("spawn_cost", 1.0)),          # 占房间几个刷怪名额
		}
		if entry["spawn_cost"] <= 0.0:
			_errors.append("Enemy '%s' spawn_cost must be positive" % id)
		if entry["ai"] == "spider":
			if raw.has("spider"):
				entry["spider"] = _make_spider(raw["spider"])
			else:
				_errors.append("Enemy '%s' uses ai 'spider' but has no spider block" % id)
		if entry["ai"] == "reaper":
			entry["reaper"] = _make_reaper(id, raw.get("reaper", {}))
		if entry["ai"] == "colossus":                  # 负岳蛛：骨架、部位、招式表和葬刀蛛同一套字段，另加自己的一块
			entry["reaper"] = _make_reaper(id, raw.get("reaper", {}))
			entry["reaper"]["colossus"] = _make_colossus(id, raw.get("colossus", {}))
			for zone: Dictionary in entry["reaper"].hitzones:
				if not zone.has("stone"):
					_errors.append("Enemy '%s' hitzone '%s' needs a stone block" % [id, zone.id])
		if not _materials_by_id.has(entry["hit_material"]):
			_errors.append("Enemy '%s' references unknown hit_material '%s'" % [id, entry["hit_material"]])
		if raw.has("front"):
			var front: Dictionary = raw["front"]
			entry["front"] = {
				"material": str(front.get("material", entry["hit_material"])),
				"arc": deg_to_rad(float(front.get("arc_degrees", 180.0))),
				"immune": bool(front.get("immune", false)),
				"open_on_attack": bool(front.get("open_on_attack", false)),
				"notice": str(front.get("notice", "无效")),
				"blocks": int(front.get("blocks", 0)),                    # 连续挡几下就破防，0 不会破
				"block_reset": float(front.get("block_reset", 2.0)),      # 隔多久没挨打重新算
				"broken_time": float(front.get("broken_time", 2.5)),      # 破防多久
			}
			if not _materials_by_id.has(entry["front"]["material"]):
				_errors.append("Enemy '%s' front references unknown material '%s'" % [id, entry["front"]["material"]])
			if entry["front"]["arc"] <= 0.0 or entry["front"]["arc"] > TAU:
				_errors.append("Enemy '%s' front.arc_degrees must be within 0..360" % id)
		if raw.has("melee"):
			var melee: Dictionary = raw["melee"]
			entry["melee"] = {
				"reach": float(melee.get("reach", 0.0)),
				"arc": deg_to_rad(float(melee.get("arc_degrees", 90.0))),
				"windup": float(melee.get("windup", 0.0)),
				"strike": float(melee.get("strike", 0.0)),
				"recover": float(melee.get("recover", 0.0)),
				"cooldown": float(melee.get("cooldown", 0.0)),
			}
			for key: String in ["reach", "windup", "strike", "recover"]:
				if entry["melee"][key] <= 0.0:
					_errors.append("Enemy '%s' melee.%s must be positive" % [id, key])
		elif entry["ai"] == "soldier":
			_errors.append("Enemy '%s' uses ai 'soldier' but has no melee block" % id)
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
		elif _enemies[_enemies_by_id[pool_id]]["draft"]:
			_errors.append("spawn_pool must not contain draft enemy '%s'" % pool_id)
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


static func _check_cavern(id: String, raw: Dictionary) -> Dictionary:
	if raw.is_empty():
		return {}
	var look := _read_json("cavern.json")
	_cavern_look = look
	var lair: Dictionary = raw.get("lair", {})
	for role: String in ["fight", "small", "boss"] + (["lair"] if not lair.is_empty() else []):
		var spec: Dictionary = raw.get("rooms", {}).get(role, {})
		for key: String in ["width", "height", "floor", "clear", "mounds", "pools", "nests"]:
			if (spec.get(key, []) as Array).size() != 2:
				_errors.append("Cavern '%s' room '%s' needs a [min, max] %s" % [id, role, key])
	for shape: String in preload("res://cavern_layout.gd").SHAPES:
		if (raw.get("shapes", {}).get(shape, {}).get("grow", []) as Array).size() != 2:
			_errors.append("Cavern '%s' shape '%s' needs grow [width, height]" % [id, shape])
	var kinds: Array = ["brazier", "web_corner", "web_floor", "banner", "seal", "eggs", "eggs_wall", "mush_wall", "web_sheet", "cocoon_hang"]
	var props: Dictionary = raw.get("props", {})
	for group: String in ["solid", "nest", "damp", "edge", "wall", "garden", "ground"]:
		var table: Dictionary = props.get(group, {})
		if table.is_empty():
			_errors.append("Cavern '%s' has no '%s' props" % [id, group])
		kinds.append_array(table.keys())
	for table: Dictionary in props.get("foot", {}).values():
		kinds.append_array(table.keys())
	for kind: String in props.get("solid", {}):
		var solid: Dictionary = props.solid[kind]
		if solid.has("foot") and not props.get("foot", {}).has(solid.foot):
			_errors.append("Cavern '%s' solid '%s' uses unknown foot group '%s'" % [id, kind, solid.foot])
		if solid.has("by") and not solid.by in ["nest", "rock"]:
			_errors.append("Cavern '%s' solid '%s' must grow by nest or rock" % [id, kind])
	for kind: String in raw.get("fixtures", {}):
		var fixture = raw.fixtures[kind]
		if not fixture is Dictionary:
			continue
		kinds.append(kind)
		if fixture.has("material") and not _materials_by_id.has(str(fixture.material)):
			_errors.append("Cavern fixture '%s' uses unknown material '%s'" % [kind, fixture.material])
	for list: Array in raw.get("center", {}).values():
		for item: Array in list:
			kinds.append(str(item[0]))
	for item: Array in lair.get("set", []):
		if item.size() < 5:
			_errors.append("Cavern '%s' lair set needs [kind, x, y, width, height]: %s" % [id, item])
		elif item.size() > 5 and not props.get("foot", {}).has(item[5]):
			_errors.append("Cavern '%s' lair '%s' uses unknown foot group '%s'" % [id, item[0], item[5]])
		kinds.append(str(item[0]))
	for item: Array in lair.get("center", []):
		kinds.append(str(item[0]))
	if not lair.is_empty():
		for key: String in ["start", "exit"]:
			if (lair.get(key, []) as Array).size() != 2:
				_errors.append("Cavern '%s' lair needs %s [x, y]" % [id, key])
		if not raw.shapes.has("round") or not lair.has("seed") or not lair.has("eggs"):
			_errors.append("Cavern '%s' lair needs a round shape, a seed and eggs" % id)
	for kind: String in kinds:
		var prop: Dictionary = look.get("props", {}).get(kind, {})
		if prop.is_empty():
			_errors.append("Cavern prop '%s' is missing from cavern.json" % kind)
		elif prop.has("stand_in"):
			if (prop.get("half", []) as Array).size() != 3:
				_errors.append("Cavern prop '%s' stand-in needs half [x, height, z]" % kind)
		elif int(prop.has("model")) + int(prop.has("tex")) + int(prop.has("grow")) != 1:
			_errors.append("Cavern prop '%s' needs either a model, a tex or a grow" % kind)
		elif prop.has("grow") and (prop.get("patch", []) as Array).size() != 5:
			_errors.append("Cavern prop '%s' needs patch [count, half width, height, lowest, highest]" % kind)
		else:
			for tex: String in prop.get("tex", []) + ([prop.grow] if prop.has("grow") else []):
				if not ResourceLoader.exists("res://cavern/flora/%s.png" % tex):
					_errors.append("Cavern prop '%s' texture '%s' not found" % [kind, tex])
	return raw


static func _check_spawn_budget(id: String, raw: Array) -> Vector2:
	if raw.is_empty():
		return Vector2.ZERO
	if raw.size() != 2 or float(raw[0]) <= 0.0 or float(raw[1]) < float(raw[0]):
		_errors.append("Theme '%s' spawn_budget must be [least, most]" % id)
		return Vector2.ZERO
	return Vector2(raw[0], raw[1])


static func _check_floor_rules(id: String, raw: Array) -> Array:
	var out := []
	for rule: Dictionary in raw:
		var rooms: Array = rule.get("rooms", [])
		var grid: Array = rule.get("grid", [])
		var loops: Array = rule.get("loops", [0, 0])
		var specials: Dictionary = rule.get("specials", {})
		var kept := 0                                # 各种特殊房，不占 rooms 的名额
		for key: String in specials:
			kept += int(specials[key])
			if not key in ["treasure", "shop", "rest", "event"]:
				_errors.append("Theme '%s' floor_rules has unknown special room '%s'" % [id, key])
		if rooms.size() != 2 or grid.size() != 2 or loops.size() != 2 or int(rooms[0]) < 3 or int(rooms[1]) < int(rooms[0]) \
				or int(grid[0]) * int(grid[1]) <= int(rooms[1]) + kept or int(loops[1]) < int(loops[0]):
			_errors.append("Theme '%s' floor_rules need rooms [least, most] of at least 3, a grid larger than that plus the specials, and loops [least, most]: %s" % [id, rule])
			continue
		out.append({
			"rooms": Vector2i(int(rooms[0]), int(rooms[1])),
			"grid": Vector2i(int(grid[0]), int(grid[1])),
			"loops": Vector2i(int(loops[0]), int(loops[1])),
			"reach": clampf(float(rule.get("reach", 0.5)), 0.0, 0.8),
			"branch": clampf(float(rule.get("branch", 0.3)), 0.0, 1.0),
			"specials": specials,
			"spawn_budget": _check_spawn_budget(id, rule.get("spawn_budget", [])),
			"spawns": _check_spawns(id, rule.get("spawns", [])),
			"guard": _check_guard(id, str(rule.get("guard", ""))),
			"guard_center": bool(rule.get("guard_center", false)),
		})
	return out


static func _check_guard(id: String, enemy: String) -> String:
	if enemy.is_empty() or (_enemies_by_id.has(enemy) and not _enemies[_enemies_by_id[enemy]]["draft"]):
		return enemy
	_errors.append("Theme '%s' floor_rules guard needs a known enemy: '%s'" % [id, enemy])
	return ""


static func _check_spawns(id: String, raw: Array) -> Array:
	var out := []
	for row: Dictionary in raw:
		var index := int(_enemies_by_id.get(str(row.get("enemy", "")), -1))
		if index < 0 or _enemies[index]["draft"] or float(row.get("weight", 0.0)) <= 0.0:
			_errors.append("Theme '%s' spawns need a known enemy and a positive weight: %s" % [id, row])
			continue
		out.append({"enemy": index, "weight": float(row.weight), "max": int(row.get("max", 999)), "cost": _enemies[index]["spawn_cost"]})
	return out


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
			"floors": maxi(1, int(raw.get("floors", 1))),
			"tier": maxi(0, int(raw.get("tier", 0))),
			"wall_material": wall_material,
			"egg_material": egg_material,
			"blockers_rect": blockers,
			"floor_rules": _check_floor_rules(id, raw.get("floor_rules", [])),
			"cavern": _check_cavern(id, raw.get("cavern", {})),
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
			"jolt_amp": float(raw.get("jolt_amp", 1.0)),
			"jolt_hz": float(raw.get("jolt_hz", 15.0)),
			"shake_time": float(raw.get("shake_time", 1.0)),
			"spark": bool(raw.get("spark", true)),
			"spark_scale": float(raw.get("spark_scale", 0.90)),
			"spark_color": Color.from_string(str(raw.get("spark_color", "#f5a52a")), Color("#f5a52a")),
			"spark_core_color": Color.from_string(str(raw.get("spark_core_color", "#fff4bd")), Color("#fff4bd")),
			"living": bool(raw.get("living", false)),
			"lifesteal": bool(raw.get("lifesteal", false)),
			"blood": bool(raw.get("blood", true)),
			"blood_color": Color.from_string(str(raw.get("blood_color", "#e3314c")), Color("#e3314c")),
			"blood_dark_color": Color.from_string(str(raw.get("blood_dark_color", "#8c1631")), Color("#8c1631")),
			"blood_drop_color": Color.from_string(str(raw.get("blood_drop_color", "#c62643")), Color("#c62643")),
			"sound_key": str(raw.get("sound_key", id)),
			"fallback_sound_key": str(raw.get("fallback_sound_key", _default_material)),
			"sound_path": str(raw.get("sound_path", "")),
			"sound_takes": int(raw.get("sound_takes", 1)),
			"cuttable": bool(raw.get("cuttable", false)),
			"pitch_min": float(raw.get("pitch_min", 1.0)),
			"pitch_max": float(raw.get("pitch_max", 1.0)),
			"flash": clampf(float(raw.get("flash", 1.0)), 0.0, 1.0),
			"debris": _check_debris(id, raw.get("debris", [])),
		}
		_materials_by_id[id] = _materials.size()
		_materials.append(entry)
		for path in material_sounds(entry):
			if not ResourceLoader.exists(path):
				_errors.append("Material '%s' is missing sound %s" % [id, path])
	if not _materials_by_id.has(_default_material):
		_errors.append("Default material '%s' is missing from materials.json" % _default_material)
	_load_impact(root.get("impact", {}))


## 命中时飞出来的碎屑：几种、每种几粒、什么颜色
static func _check_debris(id: String, raw_list: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for raw: Dictionary in raw_list:
		var colors := PackedColorArray()
		for hex: String in raw.get("colors", []):
			colors.append(Color.from_string(hex, Color.MAGENTA))
		if not str(raw.get("kind", "")) in DEBRIS_KINDS or colors.is_empty() or int(raw.get("count", 0)) <= 0:
			_errors.append("Material '%s' has invalid debris %s" % [id, raw])
			continue
		out.append({"kind": str(raw.kind), "count": int(raw.count), "colors": colors})
	return out


static func _load_impact(root: Dictionary) -> void:
	_impact_tiers.clear()
	_impact_extras.clear()
	for raw: Dictionary in root.get("tiers", []):
		var tier := _make_impact(str(raw.get("id", "")), raw)
		tier["from"] = float(raw.get("from", 0.0))
		if tier.from < 0.0 or (_impact_tiers.is_empty() and tier.from > 0.0) or (not _impact_tiers.is_empty() and tier.from <= _impact_tiers[-1].from):
			_errors.append("Impact tier '%s' must start at 0 and rise" % tier.id)
		_impact_tiers.append(tier)
	if _impact_tiers.is_empty():
		_errors.append("materials.json is missing impact tiers")
		var plain := _make_impact("light", {})
		plain["from"] = 0.0
		_impact_tiers.append(plain)
	for id: String in ["crit", "kill"]:
		if not root.has(id):
			_errors.append("materials.json impact is missing '%s'" % id)
		_impact_extras[id] = _make_impact(id, root.get(id, {}))


static func _make_impact(id: String, raw: Dictionary) -> Dictionary:
	var entry := {
		"id": id,
		"sound_path": str(raw.get("sound", "")),
		"sound_takes": int(raw.get("takes", 1)),
		"cut_only": bool(raw.get("cut_only", false)),
	}
	for key: String in ["stop", "shake", "debris", "mark", "flash", "pitch"]:
		entry[key] = float(raw.get(key, 1.0))
		if entry[key] <= 0.0:
			_errors.append("Impact '%s' needs a positive %s" % [id, key])
	for key: String in ["stop_add", "volume_db", "layer_db"]:
		entry[key] = float(raw.get(key, 0.0))
	for path in material_sounds(entry):
		if not ResourceLoader.exists(path):
			_errors.append("Impact '%s' is missing sound %s" % [id, path])
	return entry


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
		for entry in opts:
			if absf(entry.hp) <= 0.0 and int(entry.coins) <= 0 and absf(entry.attack) <= 0.0 \
					and absf(entry.xp) <= 0.0 and not bool(entry.item):
				_errors.append("Event '%s' has an option with no effect" % id)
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
			"disabled": bool(raw.get("disabled", false)),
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


const AFFIX_STATS := ["damage", "crit", "attack_speed", "speed", "reach", "lifesteal", "rage_duration", "max_hp"]   ## run.gd 的 _apply_modifier 认得的
const SMALL_CARD_STATS := ["damage", "cooldown", "area", "venom", "guard", "echo", "crit"]   ## soul_cards.gd 的 skill_of 认得的

static func _load_cards() -> void:
	_affixes.clear()
	_big_cards.clear()
	_small_cards.clear()
	var root := _read_json("cards.json")
	var rules: Dictionary = root.get("rules", {})
	var costs: Array[int] = []
	for cost in rules.get("level_costs", []):
		costs.append(int(cost))
	_card_rules = {
		"big_slots": int(rules.get("big_slots", 3)),
		"small_slots": int(rules.get("small_slots", 2)),
		"same_big": int(rules.get("same_big", 1)),
		"affix_count": int(rules.get("affix_count", 3)),
		"room_small_chance": float(rules.get("room_small_chance", 0.0)),
		"shop_small": int(rules.get("shop_small", 0)),
		"min_cooldown": float(rules.get("min_cooldown", 0.4)),
		"level_costs": costs,
		"level_damage": float(rules.get("level_damage", 0.0)),
	}
	for raw: Dictionary in root.get("affixes", []):
		var entry := {"id": str(raw.get("id", "")), "name": str(raw.get("name", "")), "effect": str(raw.get("effect", "")),
			"modifiers": _make_modifiers(raw.get("modifiers", []))}
		_check_card(entry, _affixes, AFFIX_STATS)
		_affixes.append(entry)
	if _affixes.size() < int(_card_rules.affix_count):
		_errors.append("cards.json needs at least %d affixes" % _card_rules.affix_count)
	for raw: Dictionary in root.get("big", []):
		var id := str(raw.get("id", ""))
		var boss := str(raw.get("boss", ""))
		if not _enemies_by_id.has(boss):
			_errors.append("Big card '%s' references unknown boss '%s'" % [id, boss])
			continue
		var sk: Dictionary = raw.get("skill", {})
		var skill := {"card": id, "name": str(sk.get("name", "")), "effect": str(sk.get("effect", "")), "sound": str(sk.get("sound", "")), "kind": str(sk.get("kind", "fan"))}
		for key: String in ["damage", "cooldown", "windup", "radius", "degrees", "push", "shake", "distance", "speed", "half_width", "path_share"]:
			skill[key] = float(sk.get(key, 0.0))
		if skill.name == "" or skill.damage <= 0.0 or skill.cooldown <= 0.0 or skill.windup <= 0.0 or skill.radius <= 0.0 or skill.degrees <= 0.0:
			_errors.append("Big card '%s' skill needs name, damage, cooldown, windup, radius and degrees" % id)
		if not skill.kind in ["fan", "charge"]:
			_errors.append("Big card '%s' has unknown skill kind '%s'" % [id, skill.kind])
		if skill.kind == "charge" and (skill.distance <= 0.0 or skill.speed <= 0.0 or skill.half_width <= 0.0):
			_errors.append("Big card '%s' charge needs distance, speed and half_width" % id)
		skill.phantom = _card_phantom(id, skill.kind, sk.get("phantom", {}), _enemies[_enemies_by_id[boss]])
		if not _hero_sounds_by_id.has(skill.sound):
			_errors.append("Big card '%s' skill references unknown sound '%s'" % [id, skill.sound])
		var murals: Array[Dictionary] = []
		for mural: Dictionary in raw.get("murals", []):
			murals.append({"title": str(mural.get("title", "")), "art": _card_art(id, mural)})
		if murals.is_empty():
			_errors.append("Big card '%s' has no murals" % id)
		if not _row_where(_big_cards, "boss", boss).is_empty():
			_errors.append("Boss '%s' has more than one big card" % boss)
		var entry := {"id": id, "boss": boss, "name": str(_enemies[_enemies_by_id[boss]].name), "glyph": str(raw.get("glyph", "")),
			"color_val": Color.from_string(str(raw.get("color", "")), Color.GRAY), "skill": skill, "murals": murals}
		_check_card(entry, _big_cards, [])
		_big_cards.append(entry)
	for raw: Dictionary in root.get("small", []):
		var id := str(raw.get("id", ""))
		var enemy := str(raw.get("enemy", ""))
		if not _enemies_by_id.has(enemy):
			_errors.append("Small card '%s' references unknown enemy '%s'" % [id, enemy])
			continue
		var def: Dictionary = _enemies[_enemies_by_id[enemy]]
		var entry := {"id": id, "enemy": enemy, "name": str(raw.get("name", def.name)), "glyph": str(raw.get("glyph", "")), "color_val": def.color_val,
			"effect": str(raw.get("effect", "")), "price": int(raw.get("price", 0)), "art": _card_art(id, raw),
			"modifiers": _make_modifiers(raw.get("modifiers", []))}
		_check_card(entry, _small_cards, SMALL_CARD_STATS)
		_small_cards.append(entry)


static func _check_card(entry: Dictionary, rows: Array[Dictionary], stats: Array) -> void:
	if entry.id == "" or not _row_where(rows, "id", entry.id).is_empty():
		_errors.append("Invalid or duplicate card id '%s'" % entry.id)
	for mod: Dictionary in entry.get("modifiers", []):
		if not mod.stat in stats:
			_errors.append("Card '%s' has unknown stat '%s'" % [entry.id, mod.stat])


## 放技能时叠在主角身上的 Boss 虚影，不写就没有。动作名是那只 Boss 自己的时间表里的，这里顺便把要用的秒数查好
static func _card_phantom(id: String, kind: String, raw: Dictionary, boss: Dictionary) -> Dictionary:
	if raw.is_empty():
		return {}
	if not boss.has("reaper"):
		_errors.append("Big card '%s' has a phantom but its boss has no skeleton" % id)
		return {}
	var moves := boss_moves(boss.reaper.moves)
	var out := {"scale": float(raw.get("scale", 0.0)), "ahead": float(raw.get("ahead", 0.0)), "light": float(raw.get("light", 1.0)), "from": float(raw.get("from", 0.0)), "hit": str(raw.get("hit", "")), "fx": {}}
	for key: String in ["windup", "run", "strike"] if kind == "charge" else ["windup", "strike"]:
		out[key] = str(raw.get(key, ""))
		if not moves.has(out[key]):
			_errors.append("Big card '%s' phantom references unknown move '%s'" % [id, out[key]])
			return {}
	out.hit_at = -1.0
	for e: Dictionary in moves[out.strike].events:
		if e.name == out.hit:
			out.hit_at = float(e.t)
	out.to = out.hit_at if out.windup == out.strike else float(moves[out.windup].seconds)      # 起手播到这一秒，正好打中
	if out.scale <= 0.0 or out.hit_at < 0.0 or out.from >= out.to:
		_errors.append("Big card '%s' phantom needs scale, a hit event of '%s' and from before it" % [id, out.strike])
	for key: String in raw.get("fx", {}):
		out.fx[key] = str(raw.fx[key])
		if not _combat_fx.has(out.fx[key]):
			_errors.append("Big card '%s' phantom references unknown effect '%s'" % [id, out.fx[key]])
	return out


## 立绘路径，空串用占位画
static func _card_art(id: String, raw: Dictionary) -> String:
	var path := str(raw.get("art", ""))
	if path != "" and not ResourceLoader.exists(path):
		_errors.append("Card '%s' is missing art %s" % [id, path])
	return path


const HUB_BOX_KINDS := ["solid", "flat", "tree", "lamp", "fore", "deco", "stairs", "bed", "canal", "bush", "hedge", "prop"]
## P4：prop 的造型名（art/hub-city/props.py 的 PROPS）；tree 可选 model=broadleaf
const HUB_PROP_MODELS := ["anvil", "furnace", "dummy", "rack", "board", "barrel", "crate", "sacks", "bench"]
const HUB_TAB_COUNT := 7  ## 与 pc_hub_ui.gd 的 TABS 数量一致；tab = -1 表示出发
const HUB_PANEL_TABS := [6]  ## 主城里没有对应地点、只从界面打开的页签：卡牌


static func _hub_vec(raw: Variant, n: int, label: String) -> Array:
	if not (raw is Array) or (raw as Array).size() != n:
		_errors.append("hub_city %s must be an array of %d numbers" % [label, n])
		return []
	var out := []
	for v in raw:
		out.append(float(v))
	return out


const HUB_TEX_DIR := "res://assets/hub_city/tex"


## 贴图名（可带 _emit 后缀）对应的 PNG 路径；名字为空返回空串
const HUB_TONEMAPS := ["linear", "filmic", "aces", "agx"]


## P2.5 光影：时段预设、体积雾、景深、表面法线与粒子。原样返回（深拷贝），只做校验。
static func _hub_lighting(raw: Dictionary) -> Dictionary:
	var presets: Dictionary = raw.get("presets", {})
	if presets.is_empty() or not presets.has(str(raw.get("preset", ""))):
		_errors.append("hub_city lighting needs presets and a preset that exists")
	for name: String in presets:
		var p: Dictionary = presets[name]
		var key: Dictionary = p.get("key", {})
		var pitch := float(key.get("pitch", 0.0))
		if pitch <= 0.0 or pitch >= 90.0 or float(key.get("energy", -1.0)) < 0.0:
			_errors.append("hub_city lighting preset %s key pitch/energy out of range" % name)
		if p.has("lamp_range_scale") and (float(p.lamp_range_scale) < 0.5 or float(p.lamp_range_scale) > 3.0):
			_errors.append("hub_city lighting preset %s lamp_range_scale must be 0.5..3" % name)
		if not p.get("emit_off", []) is Array:
			_errors.append("hub_city lighting preset %s emit_off must be a list of emissive texture names" % name)
		if p.has("emit_off_tint") and not Color.html_is_valid(str(p.emit_off_tint)):
			_errors.append("hub_city lighting preset %s emit_off_tint must be a color" % name)
		if float(p.get("shaft_width_scale", 1.0)) <= 0.0 or float(p.get("shaft_streak", 1.0)) < 0.0 or float(p.get("shaft_streak", 1.0)) > 1.0:
			_errors.append("hub_city lighting preset %s needs shaft_width_scale > 0 and shaft_streak 0..1" % name)
		for gi in p.get("beam_groups", []):
			if int(gi) < 0 or int(gi) >= (raw.get("beams", {}).get("groups", []) as Array).size():
				_errors.append("hub_city lighting preset %s beam_groups index %s out of range" % [name, gi])
		if p.has("rim_strength") and float(p.rim_strength) < 0.0:
			_errors.append("hub_city lighting preset %s rim_strength must be >= 0" % name)
		if not str(p.get("tonemap", "agx")) in HUB_TONEMAPS:
			_errors.append("hub_city lighting preset %s unknown tonemap %s" % [name, p.get("tonemap")])
		var fog: Dictionary = p.get("fog", {})
		var amb: Variant = p.get("ambient", [])
		var amb_color: Variant = (amb as Array).front() if amb is Array and not (amb as Array).is_empty() else null
		for c in [p.get("background"), key.get("color"), fog.get("albedo"), fog.get("emission"), amb_color]:
			if not Color.html_is_valid(str(c)):
				_errors.append("hub_city lighting preset %s has invalid color %s" % [name, c])
		for arr_key in ["ambient", "glow", "grade"]:
			var need := 2 if arr_key == "ambient" else 3
			if not p.get(arr_key) is Array or (p.get(arr_key) as Array).size() != need:
				_errors.append("hub_city lighting preset %s %s needs %d values" % [name, arr_key, need])
	var beams: Dictionary = raw.get("beams", {})
	if not beams.is_empty():
		if float(beams.get("height", 0.0)) <= 0.0 or float(beams.get("width", 0.0)) <= 0.0:
			_errors.append("hub_city lighting.beams needs height and width > 0")
		for group: Dictionary in beams.get("groups", []):
			var shade: Array = group.get("shade", [])
			if shade.size() != 4 or float(shade[2]) <= float(shade[0]) or float(shade[3]) <= float(shade[1]):
				_errors.append("hub_city beams group %s needs shade [x0,z0,x1,z1]" % group.get("id"))
				continue
			for hole in group.get("holes", []):
				var hz: Array = hole if hole is Array else []
				if hz.size() != 2 or not Rect2(shade[0], shade[1], float(shade[2]) - float(shade[0]), float(shade[3]) - float(shade[1])).has_point(Vector2(hz[0], hz[1])):
					_errors.append("hub_city beams group %s hole %s must be [x,z] inside shade" % [group.get("id"), hole])
	var fog_box: Array = raw.get("fog_box", [])
	if fog_box.size() != 6 or float(fog_box[3]) <= float(fog_box[0]) or float(fog_box[4]) <= float(fog_box[1]) or float(fog_box[5]) <= float(fog_box[2]):
		_errors.append("hub_city lighting.fog_box needs [x0,y0,z0,x1,y1,z1] with min below max")
	var surface: Dictionary = raw.get("surface", {})
	for mat: String in surface:
		if mat != "_default":
			_hub_check_mat(mat, "lighting.surface")
		if not surface[mat] is Array or (surface[mat] as Array).size() != 2:
			_errors.append("hub_city lighting.surface %s needs [normal, roughness]" % mat)
	for pt: Dictionary in raw.get("particles", []):
		var box: Array = pt.get("box", [])
		if box.size() != 6 or int(pt.get("amount", 0)) <= 0 or float(pt.get("life", 0.0)) <= 0.0:
			_errors.append("hub_city particle %s needs box[6], amount and life" % pt.get("id"))
		elif float(box[3]) <= float(box[0]) or float(box[4]) <= float(box[1]) or float(box[5]) <= float(box[2]):
			_errors.append("hub_city particle %s box min must be below max" % pt.get("id"))
		if not Color.html_is_valid(str(pt.get("color", ""))):
			_errors.append("hub_city particle %s invalid color" % pt.get("id"))
		for pr in pt.get("presets", []):
			if not presets.has(str(pr)):
				_errors.append("hub_city particle %s unknown preset %s" % [pt.get("id"), pr])
	return raw.duplicate(true)


## P4 草花散布：图集要在，格子序号不能超出图集宽度，rect/size/count 合法。原样返回（深拷贝）。
static func _hub_scatter(raw: Dictionary) -> Dictionary:
	if raw.is_empty():
		return {}
	var atlas := str(raw.get("atlas", ""))
	_hub_check_mat(atlas, "scatter.atlas")
	var cell := int(raw.get("cell", 16))
	var cells := 0
	if ResourceLoader.exists(hub_texture_path(atlas)):
		cells = (load(hub_texture_path(atlas)) as Texture2D).get_width() / maxi(cell, 1)
	var ids := {}
	for s: Dictionary in raw.get("sets", []):
		var sid := str(s.get("id", ""))
		if sid.is_empty() or ids.has(sid):
			_errors.append("hub_city scatter invalid or duplicate id '%s'" % sid)
		ids[sid] = true
		var r: Array = s.get("rect", [])
		var sz: Array = s.get("size", [])
		if r.size() != 4 or float(r[2]) <= float(r[0]) or float(r[3]) <= float(r[1]):
			_errors.append("hub_city scatter %s needs rect [x0,z0,x1,z1]" % sid)
		if sz.size() != 2 or float(sz[0]) <= 0.0 or float(sz[1]) < float(sz[0]):
			_errors.append("hub_city scatter %s needs size [min,max]" % sid)
		if int(s.get("count", 0)) <= 0:
			_errors.append("hub_city scatter %s needs count > 0" % sid)
		var mix: Dictionary = s.get("mix", {})
		if mix.is_empty():
			_errors.append("hub_city scatter %s has empty mix" % sid)
		for k in mix:
			if not str(k).is_valid_int() or int(k) < 0 or int(k) >= cells:
				_errors.append("hub_city scatter %s sprite %s outside atlas (%d cells)" % [sid, k, cells])
	return raw.duplicate(true)


## P3 模块套件：台基 + 层高要等于体块高，开间字符只能是 W/D/P，套件用到的贴图都要在。
static func _hub_check_kit(id: String, kit: Dictionary, size: Array) -> void:
	var total := float(kit.get("plinth", 0.6))
	var stories: Array = kit.get("stories", [])
	if stories.is_empty():
		_errors.append("hub_city box %s kit has no stories" % id)
	for sh in stories:
		total += float(sh)
	if absf(total - float(size[2])) > 0.001:
		_errors.append("hub_city box %s kit plinth+stories %.2f != height %.2f" % [id, total, float(size[2])])
	for key in ["front", "side"]:
		for row in kit.get(key, []):
			for c in str(row).replace(" ", ""):
				if not c in ["W", "D", "P"]:
					_errors.append("hub_city box %s kit %s has unknown bay '%s'" % [id, key, c])
	var roof: Dictionary = kit.get("roof", {})
	if not str(roof.get("type", "gable")) in ["gable", "pyramid"]:
		_errors.append("hub_city box %s kit roof type '%s'" % [id, roof.get("type")])
	var mats := ["trim", "window_emit", "doorwood", "roof", "ashlar", "flag", "iron", "lantern_emit", str(kit.get("wall", "plaster"))]
	var sign: Dictionary = kit.get("sign", {})
	if not sign.is_empty():
		mats.append(str(sign.get("tex", "")))
	for m in mats:
		_hub_check_mat(m, "box %s kit" % id)


static func hub_texture_path(mat: String) -> String:
	if mat.is_empty():
		return ""
	return "%s/%s.png" % [HUB_TEX_DIR, mat.trim_suffix("_emit")]


static func _hub_check_mat(mat: String, where: String) -> void:
	if not mat.is_empty() and not ResourceLoader.exists(hub_texture_path(mat)):
		_errors.append("hub_city %s texture missing: %s" % [where, hub_texture_path(mat)])


## 伪法线表可省略；给了就必须存在且与颜色表同尺寸（逐格同布局）
static func _hub_check_normal_sheet(color_path: String, normal_path: String, where: String) -> void:
	if normal_path.is_empty():
		return
	if not ResourceLoader.exists(normal_path):
		_errors.append("hub_city %s missing: %s" % [where, normal_path])
		return
	var c := load(color_path) as Texture2D if ResourceLoader.exists(color_path) else null
	var n := load(normal_path) as Texture2D
	if c != null and n != null and c.get_size() != n.get_size():
		_errors.append("hub_city %s size %s differs from color sheet %s" % [where, n.get_size(), c.get_size()])


## 每行以钟点开头、严格递增；first / last 为首尾钟点（-1 不限），width 为列数
static func _check_hours(label: String, rows: Variant, first: float, last: float, width: int) -> bool:
	if not rows is Array or (rows as Array).size() < 2:
		_errors.append("town_sky %s needs at least 2 rows" % label)
		return false
	var prev := -1.0
	for r: Variant in rows:
		if not r is Array or (r as Array).size() != width or not r[0] is float or r[0] <= prev:
			_errors.append("town_sky %s rows need %d columns and increasing hours: %s" % [label, width, r])
			return false
		prev = r[0]
	if (first >= 0.0 and rows[0][0] != first) or (last >= 0.0 and rows[-1][0] != last):
		_errors.append("town_sky %s must run from %s to %s" % [label, first, last])
		return false
	return true


static func _load_town_sky() -> void:
	_town_sky = _read_json("town_sky.json")
	if _town_sky.is_empty():
		return
	if _check_hours("sun", _town_sky.get("sun"), -1.0, -1.0, 6):
		var sun: Array = _town_sky.sun
		_check_hours("moon", _town_sky.get("moon"), sun[-1][0], sun[0][0] + 24.0, 6)   # 日落接月升，月落接次日日出
	for body: String in ["sun", "moon"]:
		var rows: Array = _town_sky.get(body, [])
		for r: Array in rows:
			if r.size() == 6 and (r[2] <= 0.0 or r[2] >= 90.0 or r[4] < 0.0 or not Color.html_is_valid(str(r[3]))):
				_errors.append("town_sky %s row %s has bad pitch, color or energy" % [body, r])
		if not rows.is_empty() and rows[0].size() == 6 and rows[-1].size() == 6 and (rows[0][4] != 0.0 or rows[-1][4] != 0.0):
			_errors.append("town_sky %s must start and end at energy 0" % body)
	for curve: String in ["lamps", "windows", "timeline"]:
		if _check_hours(curve, _town_sky.get(curve), 0.0, 24.0, 2) and _town_sky[curve][0][1] != _town_sky[curve][-1][1]:
			_errors.append("town_sky %s must end the day as it starts" % curve)
	var looks: Dictionary = _town_sky.get("looks", {})
	for row: Array in _town_sky.get("timeline", []):
		if not looks.has(str(row[-1])):
			_errors.append("town_sky timeline uses unknown look %s" % row[-1])
	for name: String in looks:
		var l: Dictionary = looks[name]
		if not (_hub_city.get("lighting", {}) as Dictionary).get("presets", {}).has(str(l.get("base", ""))):
			_errors.append("town_sky look %s has unknown base %s" % [name, l.get("base")])
		for k: String in ["vignette", "hero", "water", "glass"]:
			if not l.has(k):
				_errors.append("town_sky look %s needs %s" % [name, k])
	for name: String in _town_sky.get("preset_hours", {}):
		var h := float(_town_sky.preset_hours[name])
		if h < 0.0 or h >= 24.0:
			_errors.append("town_sky preset_hours %s must be 0..<24" % name)


static func _load_hub_city() -> void:
	_hub_city = {}
	var root := _read_json("hub_city.json")
	if root.is_empty():
		return
	var cam: Dictionary = root.get("camera", {})
	var camera := {}
	for key in ["fov", "pitch", "distance", "target_y", "target_z", "bounds_x"]:
		camera[key] = float(cam.get(key, 0.0))
	if camera.fov <= 0.0 or camera.fov >= 90.0 or camera.distance <= 0.0 or camera.pitch <= 0.0 or camera.pitch >= 90.0:
		_errors.append("hub_city camera fov/pitch/distance out of range")
	var cbz := _hub_vec(cam.get("bounds_z"), 2, "camera.bounds_z")
	camera["bounds_z"] = Vector2(cbz[0], cbz[1]) if cbz.size() == 2 else Vector2(camera.target_z, camera.target_z)
	if camera.bounds_z.x > camera.bounds_z.y:
		_errors.append("hub_city camera.bounds_z min > max")
	var tc: Dictionary = cam.get("touch", {})      # 手机 / 触屏版的镜头改动
	var tbz := _hub_vec(tc.get("bounds_z_add"), 2, "camera.touch.bounds_z_add")
	camera["touch"] = {"fov": float(tc.get("fov", camera.fov)), "focus_distance": float(tc.get("focus_distance", camera.distance)),
		"bounds_z_add": Vector2(tbz[0], tbz[1]) if tbz.size() == 2 else Vector2.ZERO}
	if camera.touch.fov <= 0.0 or camera.touch.fov >= 90.0 or camera.touch.focus_distance <= 0.0:
		_errors.append("hub_city camera.touch fov/focus_distance out of range")
	var spawn := _hub_vec(root.get("spawn"), 2, "spawn")
	var wb: Dictionary = root.get("walk_bounds", {})
	var bx := _hub_vec(wb.get("x"), 2, "walk_bounds.x")
	var bz := _hub_vec(wb.get("z"), 2, "walk_bounds.z")
	var ground: Array[Dictionary] = []
	for g: Dictionary in root.get("ground", []):
		var r := _hub_vec(g.get("rect"), 4, "ground.rect")
		if r.size() == 4:
			_hub_check_mat(str(g.get("mat", "")), "ground %s" % g.get("id", ""))
			ground.append({"id": str(g.get("id", "")), "rect": Rect2(r[0], r[1], r[2] - r[0], r[3] - r[1]),
				"color": Color.from_string(str(g.get("color", "#444444")), Color.GRAY), "mat": str(g.get("mat", ""))})
	var boxes: Array[Dictionary] = []
	var box_ids := {}
	for raw: Dictionary in root.get("boxes", []):
		var id := str(raw.get("id", ""))
		if id.is_empty() or box_ids.has(id):
			_errors.append("hub_city invalid or duplicate box id '%s'" % id)
			continue
		var kind := str(raw.get("kind", ""))
		if not kind in HUB_BOX_KINDS:
			_errors.append("hub_city box '%s' has unknown kind '%s'" % [id, kind])
		var pos := _hub_vec(raw.get("pos"), 2, "box %s pos" % id)
		var size := _hub_vec(raw.get("size"), 3, "box %s size" % id)
		if pos.is_empty() or size.is_empty():
			continue
		if size[0] <= 0.0 or size[1] <= 0.0 or size[2] <= 0.0:
			_errors.append("hub_city box '%s' has non-positive size" % id)
		if str(raw.get("mat", "")).is_empty():
			_errors.append("hub_city box '%s' has no mat" % id)
		_hub_check_mat(str(raw.get("mat", "")), "box %s" % id)
		_hub_check_mat(str(raw.get("top", "")), "box %s top" % id)
		var kit: Dictionary = raw.get("kit", {})
		if not kit.is_empty():
			_hub_check_kit(id, kit, size)
		var model := str(raw.get("model", ""))
		if kind == "prop" and not model in HUB_PROP_MODELS:
			_errors.append("hub_city box '%s' prop has unknown model '%s'" % [id, model])
		elif kind == "tree" and not model in ["", "broadleaf"]:
			_errors.append("hub_city box '%s' tree has unknown model '%s'" % [id, model])
		box_ids[id] = boxes.size()
		boxes.append({"id": id, "name": str(raw.get("name", "")), "kind": kind,
			"pos": Vector2(pos[0], pos[1]), "size": Vector3(size[0], size[2], size[1]),
			"y0": float(raw.get("y0", 0.0)), "steps": int(raw.get("steps", 0)),
			"color": Color.from_string(str(raw.get("color", "#808080")), Color.GRAY),
			"mat": str(raw.get("mat", "")), "top": str(raw.get("top", "")), "kit": kit,
			"model": model, "water_y": float(raw.get("water_y", 0.0))})
	var lights: Array[Dictionary] = []
	for raw: Dictionary in root.get("lights", []):
		var p := _hub_vec(raw.get("pos"), 3, "light pos")
		if p.size() == 3:
			var fk: Array = raw.get("flicker", [0.0, 0.0])
			if fk.size() != 2 or float(fk[0]) < 0.0 or float(fk[0]) >= 1.0 or float(fk[1]) < 0.0:
				_errors.append("hub_city light %s flicker needs [amp 0..1, speed >= 0]" % raw.get("id", ""))
				fk = [0.0, 0.0]
			lights.append({"id": str(raw.get("id", "")), "pos": Vector3(p[0], p[1], p[2]), "flicker": Vector2(fk[0], fk[1]),
				"color": Color.from_string(str(raw.get("color", "#ffffff")), Color.WHITE),
				"range": float(raw.get("range", 5.0)), "energy": float(raw.get("energy", 1.0))})
	var points: Array[Dictionary] = []
	var tabs_seen := {}
	for raw: Dictionary in root.get("points", []):
		var tab := int(raw.get("tab", -2))
		if tab < -1 or tab >= HUB_TAB_COUNT:
			_errors.append("hub_city point '%s' has invalid tab %d" % [raw.get("id", ""), tab])
		elif tabs_seen.has(tab):
			_errors.append("hub_city tab %d is mapped to more than one point" % tab)
		tabs_seen[tab] = true
		var p := _hub_vec(raw.get("pos"), 2, "point pos")
		if p.size() == 2:
			points.append({"id": str(raw.get("id", "")), "tab": tab, "name": str(raw.get("name", "")), "pos": Vector2(p[0], p[1])})
	for t in range(-1, HUB_TAB_COUNT):
		if not tabs_seen.has(t) and not t in HUB_PANEL_TABS:
			_errors.append("hub_city has no point for tab %d" % t)
	var ir: Dictionary = root.get("interact", {})
	var fs := _hub_vec(ir.get("focus_screen"), 2, "interact.focus_screen")
	var interact := {"radius": float(ir.get("radius", 0.0)), "focus_distance": float(ir.get("focus_distance", 0.0)),
		"glide": float(ir.get("glide", 0.0)), "focus_screen": Vector2(fs[0], fs[1]) if fs.size() == 2 else Vector2(480, 300), "order": []}
	if interact.radius <= 0.0 or interact.focus_distance <= 0.0 or interact.glide <= 0.0:
		_errors.append("hub_city interact radius/focus_distance/glide must be > 0")
	var point_ids := {}
	for pt: Dictionary in points:
		point_ids[pt.id] = true
	for oid: Variant in ir.get("order", []):
		if not point_ids.has(str(oid)):
			_errors.append("hub_city interact.order references unknown point '%s'" % oid)
		else:
			interact.order.append(str(oid))
	if interact.order.size() != points.size():
		_errors.append("hub_city interact.order must list every point once")
	var ps: Dictionary = root.get("player_sprite", {})
	var frame := _hub_vec(ps.get("frame"), 2, "player_sprite.frame")
	var columns := {}
	var raw_cols: Dictionary = ps.get("columns", {})
	for dir in ["front", "back", "left", "right"]:
		if not raw_cols.has(dir):
			_errors.append("hub_city player_sprite has no column for '%s'" % dir)
	for dir: String in raw_cols:
		columns[dir] = int(raw_cols[dir])
	var tex_path := str(ps.get("texture", ""))
	if not ResourceLoader.exists(tex_path):
		_errors.append("hub_city player_sprite texture missing: %s" % tex_path)
	var stride := int(ps.get("stride", 1))
	var anims := {}
	var raw_anims: Dictionary = ps.get("anims", {})
	for act in ["idle", "walk", "run"]:
		var a: Dictionary = raw_anims.get(act, {})
		var n := int(a.get("frames", 0))
		if n < 1 or n > stride:
			_errors.append("hub_city player_sprite anim '%s' needs 1..stride(%d) frames, got %d" % [act, stride, n])
		if float(a.get("fps", 0.0)) <= 0.0:
			_errors.append("hub_city player_sprite anim '%s' needs fps > 0" % act)
		anims[act] = {"row": int(a.get("row", 0)), "frames": maxi(n, 1), "fps": float(a.get("fps", 1.0))}
	var player_sprite := {"texture": tex_path, "columns": columns, "pixel_size": float(ps.get("pixel_size", 0.05)),
		"frame": Vector2i(int(frame[0]), int(frame[1])) if frame.size() == 2 else Vector2i(32, 40),
		"stride": stride, "anims": anims,
		"walk_speed": float(ps.get("walk_speed", 3.2)), "run_speed": float(ps.get("run_speed", 6.0)),
		"shadow_alpha": float(ps.get("shadow", {}).get("alpha", 0.0)), "shadow_max_len": float(ps.get("shadow", {}).get("max_len", 1.5)),
		"rim_width": int(ps.get("rim", {}).get("width", 1)), "rim_strength": float(ps.get("rim", {}).get("strength", 0.0)),
		"rim_side": float(ps.get("rim", {}).get("side", 0.35)),
		"rim_tint": float(ps.get("rim", {}).get("tint", 0.5)),
		"normal_texture": str(ps.get("normal_texture", "")), "normal_amount": float(ps.get("rim", {}).get("normal_amount", 0.0))}
	if player_sprite.normal_amount < 0.0 or player_sprite.normal_amount > 1.0:
		_errors.append("hub_city player_sprite.rim.normal_amount needs 0..1")
	_hub_check_normal_sheet(tex_path, player_sprite.normal_texture, "player_sprite.normal_texture")
	if player_sprite.rim_width < 1 or player_sprite.rim_width > 4 or player_sprite.rim_strength < 0.0 or player_sprite.rim_side < 0.0 or player_sprite.rim_side > 1.0 or player_sprite.rim_tint < 0.0 or player_sprite.rim_tint > 1.0:
		_errors.append("hub_city player_sprite.rim needs width 1..4, strength >= 0, side 0..1, tint 0..1")
	if ps.has("fidgets"):
		var raw_f: Dictionary = ps.fidgets
		var f_tex_path := str(raw_f.get("texture", ""))
		if not ResourceLoader.exists(f_tex_path):
			_errors.append("hub_city player_sprite.fidgets texture missing: %s" % f_tex_path)
		var f_frame := _hub_vec(raw_f.get("frame"), 2, "player_sprite.fidgets.frame")
		var f_stride := int(raw_f.get("stride", 1))
		var f_delay := _hub_vec(raw_f.get("delay_range"), 2, "player_sprite.fidgets.delay_range")
		if f_delay.size() == 2 and (f_delay[0] <= 0.0 or f_delay[1] < f_delay[0]):
			_errors.append("hub_city player_sprite.fidgets.delay_range invalid: %s" % [f_delay])
		var f_anims := {}
		var raw_fa: Dictionary = raw_f.get("anims", {})
		for fn: String in raw_fa:
			var fa: Dictionary = raw_fa[fn]
			var fn_n := int(fa.get("frames", 0))
			if fn_n < 1 or fn_n > f_stride:
				_errors.append("hub_city fidget '%s' needs 1..stride(%d) frames, got %d" % [fn, f_stride, fn_n])
			if float(fa.get("fps", 0.0)) <= 0.0:
				_errors.append("hub_city fidget '%s' needs fps > 0" % fn)
			f_anims[fn] = {"row_base": int(fa.get("row_base", 0)), "frames": maxi(fn_n, 1), "fps": float(fa.get("fps", 8.0))}
		var f_tex := load(f_tex_path) as Texture2D if ResourceLoader.exists(f_tex_path) else null
		var f_dirs := int(raw_f.get("dir_count", 4))
		if f_tex != null and f_frame.size() == 2:
			var f_need := Vector2i(f_stride * int(f_frame[0]), 0)
			for fn: String in f_anims:
				f_need.y = maxi(f_need.y, (int(f_anims[fn].row_base) + f_dirs) * int(f_frame[1]))
			if f_tex.get_width() < f_need.x or f_tex.get_height() < f_need.y:
				_errors.append("hub_city fidget sheet %dx%d smaller than layout needs %dx%d" % [f_tex.get_width(), f_tex.get_height(), f_need.x, f_need.y])
		var f_normal := str(raw_f.get("normal_texture", ""))
		_hub_check_normal_sheet(f_tex_path, f_normal, "player_sprite.fidgets.normal_texture")
		player_sprite["fidgets"] = {"texture": f_tex_path, "normal_texture": f_normal, "stride": f_stride, "dir_count": f_dirs,
			"frame": Vector2i(int(f_frame[0]), int(f_frame[1])) if f_frame.size() == 2 else player_sprite.frame,
			"delay_range": Vector2(f_delay[0], f_delay[1]) if f_delay.size() == 2 else Vector2(4.5, 8.5),
			"anims": f_anims}
	if player_sprite.shadow_alpha < 0.0 or player_sprite.shadow_alpha > 1.0 or player_sprite.shadow_max_len <= 0.0:
		_errors.append("hub_city player_sprite.shadow needs alpha 0..1 and max_len > 0")
	var tex := load(tex_path) as Texture2D if ResourceLoader.exists(tex_path) else null
	if tex != null and frame.size() == 2:
		var need := Vector2i(columns.size() * stride * int(frame[0]), 0)
		for act: String in anims:
			need.y = maxi(need.y, (int(anims[act].row) + 1) * int(frame[1]))
		if tex.get_width() < need.x or tex.get_height() < need.y:
			_errors.append("hub_city player_sprite sheet %dx%d smaller than layout needs %dx%d" % [tex.get_width(), tex.get_height(), need.x, need.y])
	var post := {}
	var raw_post: Dictionary = root.get("post", {})
	for key in ["focus_center", "focus_half", "ramp", "max_radius_px", "top_scale", "bottom_scale", "vignette", "chroma_px", "grain"]:
		post[key] = float(raw_post.get(key, 0.0))
	post["vignette_start"] = float(raw_post.get("vignette_start", 0.23))
	if post.vignette < 0.0 or post.vignette > 1.0 or post.vignette_start < 0.0 or post.vignette_start >= 1.0:
		_errors.append("hub_city post vignette must be 0..1 and vignette_start 0..<1")
	if post.chroma_px < 0.0 or post.chroma_px > 4.0 or post.grain < 0.0 or post.grain > 0.2:
		_errors.append("hub_city post chroma_px must be 0..4 and grain 0..0.2")
	var raw_render: Dictionary = (root.get("render", {}) as Dictionary).get("pc", {})
	var render_pc := {"min_width": int(raw_render.get("min_width", 0)), "msaa": int(raw_render.get("msaa", 0)),
		"taa": bool(raw_render.get("taa", false)), "aniso": bool(raw_render.get("aniso", false))}
	if not render_pc.msaa in [0, 2, 4, 8]:
		_errors.append("hub_city render.pc.msaa must be 0, 2, 4 or 8")
	if render_pc.min_width < 0 or render_pc.min_width > 3840:
		_errors.append("hub_city render.pc.min_width must be 0..3840")
	var raw_mats: Dictionary = root.get("materials", {})
	var emit := {}
	var raw_emit: Dictionary = raw_mats.get("emit_energy", {})
	for name in raw_emit:
		_hub_check_mat(str(name), "materials.emit_energy")
		emit[str(name)] = float(raw_emit[name])
	var alpha_cut: Array[String] = []
	for name in raw_mats.get("alpha_cut", []):
		_hub_check_mat(str(name), "materials.alpha_cut")
		alpha_cut.append(str(name))
	var light_ids := {}
	for l: Dictionary in lights:
		light_ids[l.id] = true
	var fires: Array[Dictionary] = []
	for raw: Dictionary in (root.get("fires", {}) as Dictionary).get("list", []):
		var fp := _hub_vec(raw.get("pos"), 3, "fire %s pos" % raw.get("id", ""))
		var pal := "fire_" + str(raw.get("palette", ""))
		_hub_check_mat(pal, "fire %s" % raw.get("id", ""))
		var lid := str(raw.get("light", ""))
		if not lid.is_empty() and not light_ids.has(lid):
			_errors.append("hub_city fire %s references unknown light '%s'" % [raw.get("id", ""), lid])
		if float(raw.get("height", 0.0)) <= 0.0 or float(raw.get("fps", 0.0)) <= 0.0:
			_errors.append("hub_city fire %s needs height and fps > 0" % raw.get("id", ""))
		if fp.size() == 3:
			fires.append({"id": str(raw.get("id", "")), "tex": pal, "pos": Vector3(fp[0], fp[1], fp[2]),
				"height": float(raw.get("height", 1.0)), "fps": float(raw.get("fps", 10.0)), "light": lid})
	var emit_follow := {}
	var raw_follow: Dictionary = raw_mats.get("emit_follow", {})
	for name: String in raw_follow:
		if name == "_doc":
			continue
		if not emit.has(name):
			_errors.append("hub_city materials.emit_follow %s is not in emit_energy" % name)
		if not light_ids.has(str(raw_follow[name])):
			_errors.append("hub_city materials.emit_follow %s references unknown light '%s'" % [name, raw_follow[name]])
		emit_follow[name] = str(raw_follow[name])
	var lighting := _hub_lighting(root.get("lighting", {}))
	var scatter := _hub_scatter(root.get("scatter", {}))
	var water: Dictionary = root.get("water", {})
	for key in ["deep", "shallow", "glint"]:
		if not water.is_empty() and not Color.html_is_valid(str(water.get(key, ""))):
			_errors.append("hub_city water.%s invalid color" % key)
	_hub_city = {"camera": camera, "post": post, "render_pc": render_pc, "lighting": lighting, "scatter": scatter, "fires": fires, "emit_follow": emit_follow, "water": water.duplicate(true), "emit_energy": emit, "alpha_cut": alpha_cut, "player_sprite": player_sprite, "boxes": boxes, "box_ids": box_ids, "ground": ground, "lights": lights, "points": points, "interact": interact,
		"spawn": Vector2(spawn[0], spawn[1]) if spawn.size() == 2 else Vector2.ZERO,
		"walk_bounds": Rect2(bx[0], bz[0], bx[1] - bx[0], bz[1] - bz[0]) if bx.size() == 2 and bz.size() == 2 else Rect2()}


static func _load_combat_fx() -> void:
	_combat_fx = _read_json("combat_fx.json")
	_combat_fx.erase("_doc")
	for id: String in _combat_fx:
		var spec: Dictionary = _combat_fx[id]
		if not ResourceLoader.exists("res://combat_fx/%s.png" % id):
			_errors.append("Combat fx '%s' has no texture" % id)
		if spec.get("angles", []).is_empty() or spec.get("turns", []).size() != spec.get("angles", []).size():
			_errors.append("Combat fx '%s' needs one turn for each angle" % id)
		for turn: Dictionary in spec.get("turns", []):
			if turn.get("cell", []).size() != 2 or turn.get("origin", []).size() != 2 or float(turn.get("columns", 0)) <= 0.0:
				_errors.append("Combat fx '%s' needs a cell, an origin and columns in every turn" % id)
		for key: String in ["frames", "fps"]:
			if float(spec.get(key, 0.0)) <= 0.0:
				_errors.append("Combat fx '%s' needs a positive %s" % [id, key])


static func _load_combat_sounds() -> void:
	_combat_sounds = _read_json("combat_sounds.json")
	_combat_sounds.erase("_doc")
	for id: String in _combat_sounds:
		if not _combat_fx.has(id):
			_errors.append("Combat sound '%s' matches no combat fx" % id)
		for layer: Dictionary in _combat_sounds[id]:
			if layer.has("material"):
				if not _materials_by_id.has(layer.material) or str(material(layer.material).get("sound_path", "")).is_empty():
					_errors.append("Combat sound '%s' uses material '%s', which has no sound" % [id, layer.material])
				continue
			var takes := int(layer.get("takes", 0))
			for take in range(mini(takes, 1), takes + 1):
				var file := "%s%s" % [layer.get("file", ""), "_%d" % take if take > 0 else ""]
				if not ResourceLoader.exists("res://combat_fx/sounds/%s.ogg" % file):
					_errors.append("Combat sound '%s' has no file '%s'" % [id, file])


static func _load_hero_sounds() -> void:
	_hero_sounds_cfg = _read_json("hero_sounds.json")
	_hero_sounds.clear()
	_hero_sounds_by_id.clear()
	_hero_move_sounds = _hero_sounds_cfg.get("move_sounds", {})
	for raw: Dictionary in _hero_sounds_cfg.get("sounds", []):
		var id := str(raw.get("id", ""))
		if id.is_empty():
			_errors.append("hero_sounds.json contains an entry without id")
			continue
		if _hero_sounds_by_id.has(id):
			_errors.append("Duplicate hero sound id '%s'" % id)
			continue
		var entry := {
			"id": id,
			"path": str(raw.get("path", "")),
			"takes": int(raw.get("takes", 1)),
			"volume_db": float(raw.get("volume_db", -8.0)),
			"pitch_min": float(raw.get("pitch_min", 0.96)),
			"pitch_max": float(raw.get("pitch_max", 1.04)),
			"cooldown": float(raw.get("cooldown", 0.06)),
		}
		for path: String in hero_sound_paths(entry):
			if not ResourceLoader.exists(path):
				_errors.append("Hero sound '%s' is missing file %s" % [id, path])
		_hero_sounds.append(entry)
		_hero_sounds_by_id[id] = entry
	for move_id: String in _hero_move_sounds:
		var raw: Variant = _hero_move_sounds[move_id]
		var sid := str(raw.get("sound", "")) if raw is Dictionary else str(raw)
		if not _hero_sounds_by_id.has(sid):
			_errors.append("hero_sounds.json move_sounds '%s' references missing sound '%s'" % [move_id, sid])
	var foot: Dictionary = _hero_sounds_cfg.get("footstep", {})
	var foot_id := str(foot.get("sound_id", ""))
	if not foot_id.is_empty() and not _hero_sounds_by_id.has(foot_id):
		_errors.append("hero_sounds.json footstep references missing sound '%s'" % foot_id)


static func _load_enemy_sounds() -> void:
	_enemy_sounds_cfg = _read_json("enemy_sounds.json")
	_enemy_sounds.clear()
	_enemy_sounds_by_id.clear()
	_enemy_death_sounds = _enemy_sounds_cfg.get("death_by_material", {})
	for raw: Dictionary in _enemy_sounds_cfg.get("sounds", []):
		var id := str(raw.get("id", ""))
		if id.is_empty():
			_errors.append("enemy_sounds.json contains an entry without id")
			continue
		if _enemy_sounds_by_id.has(id):
			_errors.append("Duplicate enemy sound id '%s'" % id)
			continue
		var entry := {
			"id": id,
			"path": str(raw.get("path", "")),
			"takes": int(raw.get("takes", 1)),
			"volume_db": float(raw.get("volume_db", -8.0)),
			"pitch_min": float(raw.get("pitch_min", 0.94)),
			"pitch_max": float(raw.get("pitch_max", 1.06)),
			"cooldown": float(raw.get("cooldown", 0.08)),
		}
		for path: String in hero_sound_paths(entry):
			if not ResourceLoader.exists(path):
				_errors.append("Enemy sound '%s' is missing file %s" % [id, path])
		_enemy_sounds.append(entry)
		_enemy_sounds_by_id[id] = entry
	for mat_id: String in _enemy_death_sounds:
		var sid := str(_enemy_death_sounds[mat_id])
		if not _enemy_sounds_by_id.has(sid):
			_errors.append("enemy_sounds.json death_by_material '%s' references missing sound '%s'" % [mat_id, sid])
	var def_death := str(_enemy_sounds_cfg.get("default_death", ""))
	if not def_death.is_empty() and not _enemy_sounds_by_id.has(def_death):
		_errors.append("enemy_sounds.json default_death references missing sound '%s'" % def_death)


## holder 的 slots 里写到的特效都要存在；必填的缺了也报
static func _check_fx(at: String, holder: Dictionary, needed: Array, optional: Array) -> void:
	for slot: String in needed + optional:
		if (slot in needed or holder.has(slot)) and not _combat_fx.has(holder.get(slot, "")):
			_errors.append("%s has an unknown %s effect '%s'" % [at, slot, holder.get(slot, "")])


static func _load_spider_rig() -> void:
	_spider_rig = _read_json("spider_rig.json")
	_spider_kinds.clear()
	var shots: Dictionary = _spider_rig.get("shots", {})
	for shot: String in shots:
		_check_fx("Spider shot '%s'" % shot, shots[shot], ["fx", "hit"], ["status"])
		if float(shots[shot].get("speed", 0.0)) <= 0.0:
			_errors.append("Spider shot '%s' needs a positive speed" % shot)
	if _spider_rig.get("kinds", {}).is_empty():
		_errors.append("spider_rig.json defines no kinds")
	for kind: String in _spider_rig.get("kinds", {}):
		var raw: Dictionary = _spider_rig.kinds[kind]
		var spec := _overlay(_spider_rig, raw.get("rig", {}))
		for key: String in ["name", "scale", "actions"]:
			if not raw.has(key):
				_errors.append("Spider kind '%s' has no %s" % [kind, key])
			spec[key] = raw.get(key, {"name": kind, "scale": 1.0, "actions": []}[key])
		spec["shot"] = raw.get("shot", "")
		spec["fx"] = raw.get("fx", [])
		_spider_kinds[kind] = spec
		_check_spider_kind(kind, spec)


## top 逐键盖在 base 上：字典往里合并，其余整个替换；不改动 base
static func _overlay(base: Dictionary, top: Dictionary) -> Dictionary:
	var out := base.duplicate()
	for key: String in top:
		out[key] = _overlay(base[key], top[key]) if top[key] is Dictionary and base.get(key) is Dictionary else top[key]
	return out


static func _check_spider_kind(kind: String, spec: Dictionary) -> void:
	var at := "Spider kind '%s'" % kind
	if not ResourceLoader.exists("res://spiders2d/skins/%s.png" % kind):
		_errors.append("%s has no texture" % at)
	if spec.shot != "" and not spec.shots.has(spec.shot):
		_errors.append("%s has an unknown shot" % at)
	if float(spec.scale) <= 0.0:
		_errors.append("%s needs a positive scale" % at)
	var parts: Array[String] = ["abdomen_front", "abdomen_back", "head_front", "head_back", "femur", "tibia", "claw"]
	if spec.get("fangs", false):
		parts.append("fang")
	var legs: Array = spec.get("legs", [])
	if legs.size() != 4:
		_errors.append("%s must have exactly 4 leg pairs" % at)
	for leg: Dictionary in legs:
		if leg.has("tip"):
			parts.append(str(leg.tip))
	for extra: Dictionary in spec.get("extras", []):
		_check_fx(at + " extra", extra, ["fx"], [])
		if not extra.get("on", "") in ["head", "abdomen"] or extra.get("front", []).size() != 2 or extra.get("back", []).size() != 2:
			_errors.append("%s has an extra without a body part or 2-number placement" % at)
	for cue: Dictionary in spec.fx:
		_check_fx(at, cue, ["fx"], ["status"])
		if not cue.get("on", "") in spec.actions:
			_errors.append("%s plays an effect on '%s' which it cannot do" % [at, cue.get("on", "")])
		if not cue.get("mouth", false) and cue.get("at", []).size() != 2:
			_errors.append("%s effect '%s' needs a 2-number placement" % [at, cue.get("fx", "")])
	for part in parts:
		if spec.get("parts", {}).get(part, {}).get("cell", []).size() != 4:
			_errors.append("%s part '%s' needs a cell of 4 numbers" % [at, part])
	for action: String in ["idle", "walk", "hurt", "death"]:
		if not action in spec.actions:
			_errors.append("%s cannot %s" % [at, action])
	for action: String in spec.actions:
		if spec.get("gaits", {}).has(action):
			for key: String in ["period", "frames", "stride", "duty"]:
				if float(spec.gaits[action].get(key, 0.0)) <= 0.0:
					_errors.append("%s gait '%s' needs a positive %s" % [at, action, key])
			continue
		var clip: Dictionary = spec.get("clips", {}).get(action, {})
		var keys: Array = clip.get("keys", [])
		if float(clip.get("seconds", 0.0)) <= 0.0 or int(clip.get("frames", 0)) <= 0 or keys.size() < 2:
			_errors.append("%s clip '%s' needs seconds, frames and at least 2 keys" % [at, action])
			continue
		if float(keys[0].get("t", -1.0)) != 0.0 or float(keys[-1].get("t", -1.0)) != 1.0:
			_errors.append("%s clip '%s' keys must run from 0 to 1" % [at, action])
		for key: Dictionary in keys:
			for channel: String in key:
				if not channel in ["t", "ease", "move", "pitch", "roll", "hop", "abdomen", "fang", "legs", "right", "curl"]:
					_errors.append("%s clip '%s' has unknown channel '%s'" % [at, action, channel])
