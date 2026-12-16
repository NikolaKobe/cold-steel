extends RefCounted
# 局外成长：血脉余烬与十条传承节点（节点与结算参数见 res://data/meta.json），存档在 user://coldsteel_meta.json

const Data = preload("res://data_registry.gd")
const SAVE_PATH := "user://coldsteel_meta.json"

var ember := 0
var persist := true
var levels := {}
var stats := {"runs": 0, "wins": 0, "best_floor": 0, "kills": 0, "last_win_day": ""}

func _init() -> void:
	load_meta()

func load_meta() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if file == null:
		return
	var parsed = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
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

func save_meta() -> void:
	if not persist:
		return
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		return
	file.store_string(JSON.stringify({"ember": ember, "levels": levels, "stats": stats}, "  "))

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