extends RefCounted
# 局外成长与角色存档：支持 3 个独立存档槽位（冷刃槽位文件 user://coldsteel_slot_1..3.json，自动兼容旧版 user://coldsteel_meta.json）

const Data = preload("res://data_registry.gd")
const MAX_SLOTS := 3
const LEGACY_SAVE_PATH := "user://coldsteel_meta.json"
const SAVE_PATH := "user://coldsteel_slot_1.json"

var slot := 0
var ember := 0
var persist := true
var levels := {}
var stats := {"runs": 0, "wins": 0, "best_floor": 0, "kills": 0, "last_win_day": ""}
var player_data := {}
var updated_at := ""

func _init(p_slot := 0) -> void:
	slot = clampi(p_slot, 0, MAX_SLOTS - 1)
	load_meta()

static func slot_path(slot_idx: int) -> String:
	return "user://coldsteel_slot_%d.json" % (clampi(slot_idx, 0, MAX_SLOTS - 1) + 1)

static func _read_slot_file(slot_idx: int) -> Dictionary:
	var path := slot_path(slot_idx)
	if not FileAccess.file_exists(path):
		if slot_idx == 0 and FileAccess.file_exists(LEGACY_SAVE_PATH):
			path = LEGACY_SAVE_PATH
		else:
			return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var parsed = JSON.parse_string(file.get_as_text())
	return parsed if typeof(parsed) == TYPE_DICTIONARY else {}

static func read_slot_summary(slot_idx: int) -> Dictionary:
	var idx := clampi(slot_idx, 0, MAX_SLOTS - 1)
	var data := _read_slot_file(idx)
	if data.is_empty():
		return {
			"slot": idx,
			"exists": false,
			"ember": 0,
			"wins": 0,
			"best_floor": 0,
			"kills": 0,
			"runs": 0,
			"level": 1,
			"bag_count": 0,
			"branch": 0,
			"updated_at": "",
		}
	var st = data.get("stats", {})
	var st_dict: Dictionary = st if typeof(st) == TYPE_DICTIONARY else {}
	var pl = data.get("player", {})
	var pl_dict: Dictionary = pl if typeof(pl) == TYPE_DICTIONARY else {}
	var raw_bag = pl_dict.get("inventory", [])
	var bag_count: int = raw_bag.size() if typeof(raw_bag) == TYPE_ARRAY else 0
	return {
		"slot": idx,
		"exists": true,
		"ember": maxi(0, int(data.get("ember", 0))),
		"wins": int(st_dict.get("wins", 0)),
		"best_floor": int(st_dict.get("best_floor", 0)),
		"kills": int(st_dict.get("kills", 0)),
		"runs": int(st_dict.get("runs", 0)),
		"level": maxi(1, int(pl_dict.get("level", 1))),
		"bag_count": bag_count,
		"branch": clampi(int(pl_dict.get("branch", 0)), 0, 2),
		"updated_at": str(data.get("updated_at", "")),
	}

static func any_save_exists() -> bool:
	for i in MAX_SLOTS:
		if bool(read_slot_summary(i).get("exists", false)):
			return true
	return false

static func delete_slot(slot_idx: int) -> void:
	var idx := clampi(slot_idx, 0, MAX_SLOTS - 1)
	var path := slot_path(idx)
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	if idx == 0 and FileAccess.file_exists(LEGACY_SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(LEGACY_SAVE_PATH))

func current_path() -> String:
	return slot_path(slot)

func set_slot(new_slot: int) -> void:
	slot = clampi(new_slot, 0, MAX_SLOTS - 1)
	_clear_memory()
	load_meta()

func _clear_memory() -> void:
	ember = 0
	levels.clear()
	stats = {"runs": 0, "wins": 0, "best_floor": 0, "kills": 0, "last_win_day": ""}
	player_data.clear()
	updated_at = ""

func reset_all() -> void:
	_clear_memory()

func load_meta() -> void:
	var parsed := _read_slot_file(slot)
	if parsed.is_empty():
		return
	ember = maxi(0, int(parsed.get("ember", 0)))
	levels.clear()
	var saved_levels = parsed.get("levels", {})
	if typeof(saved_levels) == TYPE_DICTIONARY:
		for def: Dictionary in Data.meta_nodes():
			levels[def.id] = clampi(int(saved_levels.get(def.id, 0)), 0, def.costs.size())
	var saved_stats = parsed.get("stats", {})
	if typeof(saved_stats) == TYPE_DICTIONARY:
		for key in stats:
			if saved_stats.has(key):
				stats[key] = saved_stats[key]
	var saved_player = parsed.get("player", {})
	player_data = saved_player.duplicate(true) if typeof(saved_player) == TYPE_DICTIONARY else {}
	updated_at = str(parsed.get("updated_at", ""))

func save_meta() -> void:
	if not persist:
		return
	updated_at = Time.get_datetime_string_from_system(false, true)
	var file := FileAccess.open(current_path(), FileAccess.WRITE)
	if file == null:
		return
	file.store_string(JSON.stringify({
		"ember": ember,
		"levels": levels,
		"stats": stats,
		"player": player_data,
		"updated_at": updated_at,
	}, "  "))

func has_player_save() -> bool:
	return not player_data.is_empty()

func has_save() -> bool:
	if has_player_save() or ember > 0 or int(stats.get("runs", 0)) > 0:
		return true
	for key in levels:
		if int(levels[key]) > 0:
			return true
	return false

func save_player_data(data: Dictionary) -> void:
	player_data = data.duplicate(true)
	save_meta()

func clear_player_data() -> void:
	player_data.clear()
	save_meta()

func level_of(id: String) -> int:
	return int(levels.get(id, 0))

func req_ok(def: Dictionary) -> bool:
	var req: String = def.req
	return req.is_empty() or level_of(req) > 0

func next_cost(id: String) -> int:
	var def: Dictionary = Data.meta_node(id)
	var lv := level_of(id)
	return int(def.costs[lv]) if lv < def.costs.size() else -1

func can_buy(id: String) -> bool:
	var cost := next_cost(id)
	if cost < 0:
		return false
	return req_ok(Data.meta_node(id)) and ember >= cost

func buy(id: String) -> bool:
	if not can_buy(id):
		return false
	ember -= next_cost(id)
	levels[id] = level_of(id) + 1
	save_meta()
	return true

# 通关当天首胜多给一份余烬；返回这次该加的数额
func take_daily_win_bonus() -> int:
	var today := Time.get_date_string_from_system()
	if str(stats.get("last_win_day", "")) == today:
		return 0
	stats["last_win_day"] = today
	return int(Data.meta_settle().daily_win_ember)

# 结算：登顶全额保留，刀折只留 death_keep 比例；余烬掌控节点再加成
func settle(earned: int, won: bool, floor_reached: int, run_kills: int) -> int:
	var settle_cfg := Data.meta_settle()
	var mult := 1.0 + float(settle_cfg.ember_control_bonus) if level_of(settle_cfg.ember_control_node) > 0 else 1.0
	var keep_ratio := 1.0 if won else float(settle_cfg.death_keep)
	var kept := int(round(earned * mult * keep_ratio))
	ember += maxi(0, kept)
	stats["runs"] = int(stats.get("runs", 0)) + 1
	if won:
		stats["wins"] = int(stats.get("wins", 0)) + 1
	stats["best_floor"] = maxi(int(stats.get("best_floor", 0)), floor_reached)
	stats["kills"] = int(stats.get("kills", 0)) + run_kills
	save_meta()
	return kept