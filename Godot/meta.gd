extends RefCounted
# 局外成长存档 + 防崩溃单局恢复快照：支持 3 个独立存档槽位（user://coldsteel_slot_1..3.json，兼容读取旧版 user://coldsteel_meta.json）
# 局外数据（ember/levels/stats）永久保留；旧版 "player" 字段不再继承进新局。
# crash_run 仅在对局进行中存在：正常死亡/通关/暂停结束游戏/PC 主动关窗均会清空，仅异常崩溃时保留用于下次启动恢复。

const Data = preload("res://data_registry.gd")
const SoulCards = preload("res://soul_cards.gd")
const MAX_SLOTS := 3
const LEGACY_SAVE_NAME := "coldsteel_meta.json"

static var save_dir := "user://"  ## 存档目录；自动测试会先换成专用目录（tests/test_saves.gd）

var slot := 0
var ember := 0
var persist := true
var levels := {}
var stats := {"runs": 0, "wins": 0, "best_floor": 0, "kills": 0, "last_win_day": ""}
var cards: Array[Dictionary] = []    ## 收藏的大卡（soul_cards.gd）；小卡只在局内，不进存档槽
var deck: Array[int] = []            ## 出战的大卡 uid
var crash_run := {}
var updated_at := ""

# 单写盘后台队列（static，不持有 Meta 实例引用，避免切换场景或释放对象时出现悬空引用/竞态）
static var _io_mutex := Mutex.new()
static var _io_pending := {} # path -> Dictionary(payload)
static var _io_running := false
static var _io_task_id := -1

static func _write_payload_atomic(target: String, payload: Dictionary) -> void:
	var json := JSON.stringify(payload)
	var tmp := target + ".tmp"
	# 原子写盘：先写临时文件再替换，避免恰好在写盘瞬间崩溃导致存档损坏
	var file := FileAccess.open(tmp, FileAccess.WRITE)
	if file != null:
		file.store_string(json)
		file.flush()
		file.close()
		var abs_tmp := ProjectSettings.globalize_path(tmp)
		var abs_target := ProjectSettings.globalize_path(target)
		var err := DirAccess.rename_absolute(abs_tmp, abs_target)
		if err == OK:
			return
		# Windows 下若目标文件存在且 rename 失败，回退直接覆盖写入
		if FileAccess.file_exists(tmp):
			DirAccess.remove_absolute(abs_tmp)
	file = FileAccess.open(target, FileAccess.WRITE)
	if file != null:
		file.store_string(json)
		file.flush()

static func _drain_write_queue() -> void:
	while true:
		var next_path := ""
		var next_payload := {}
		_io_mutex.lock()
		if _io_pending.is_empty():
			_io_running = false
			_io_mutex.unlock()
			return
		for k in _io_pending:
			next_path = str(k)
			next_payload = _io_pending[k]
			_io_pending.erase(k)
			break
		_io_mutex.unlock()
		_write_payload_atomic(next_path, next_payload)

static func flush_writes() -> void:
	while true:
		_io_mutex.lock()
		var running := _io_running
		var task_id := _io_task_id
		var has_pending := not _io_pending.is_empty()
		_io_mutex.unlock()
		if running and task_id >= 0:
			WorkerThreadPool.wait_for_task_completion(task_id)
			_io_mutex.lock()
			if _io_task_id == task_id:
				_io_task_id = -1
			_io_mutex.unlock()
			continue
		if has_pending:
			_drain_write_queue()
			continue
		break

static func _enqueue_write(target: String, payload: Dictionary) -> void:
	var task_to_wait := -1
	_io_mutex.lock()
	_io_pending[target] = payload
	var should_start := not _io_running
	if should_start:
		task_to_wait = _io_task_id
		_io_running = true
	_io_mutex.unlock()
	if should_start:
		if task_to_wait >= 0:
			WorkerThreadPool.wait_for_task_completion(task_to_wait)
		var new_id := WorkerThreadPool.add_task(Callable(_drain_write_queue))
		_io_mutex.lock()
		_io_task_id = new_id
		_io_mutex.unlock()

static func _cancel_pending_for(target: String) -> void:
	_io_mutex.lock()
	_io_pending.erase(target)
	_io_mutex.unlock()

func _init(p_slot := 0) -> void:
	slot = clampi(p_slot, 0, MAX_SLOTS - 1)
	load_meta()

static func slot_path(slot_idx: int) -> String:
	return save_dir.path_join("coldsteel_slot_%d.json" % (clampi(slot_idx, 0, MAX_SLOTS - 1) + 1))

static func legacy_path() -> String:
	return save_dir.path_join(LEGACY_SAVE_NAME)

static func _read_slot_file(slot_idx: int) -> Dictionary:
	flush_writes()
	var path := slot_path(slot_idx)
	if not FileAccess.file_exists(path):
		if slot_idx == 0 and FileAccess.file_exists(legacy_path()):
			path = legacy_path()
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
			"has_crash_run": false,
			"crash_floor": 0,
			"crash_level": 1,
			"crash_cleared": 0,
			"crash_total_rooms": 0,
			"updated_at": "",
		}
	var st = data.get("stats", {})
	var st_dict: Dictionary = st if typeof(st) == TYPE_DICTIONARY else {}
	var raw_crash = data.get("crash_run", {})
	var crash_dict: Dictionary = raw_crash if typeof(raw_crash) == TYPE_DICTIONARY else {}
	var crash_valid := _is_valid_crash_dict(crash_dict)
	var crash_floor := 0
	var crash_level := 1
	var crash_cleared := 0
	var crash_total := 0
	if crash_valid:
		var d_raw = crash_dict.get("dungeon", {})
		if typeof(d_raw) == TYPE_DICTIONARY:
			crash_floor = int(d_raw.get("depth", 0)) + 1
			var rooms_raw = d_raw.get("rooms", [])
			if typeof(rooms_raw) == TYPE_ARRAY:
				crash_total = rooms_raw.size()
				for r in rooms_raw:
					if typeof(r) == TYPE_DICTIONARY and bool(r.get("cleared", false)):
						crash_cleared += 1
		var p_raw = crash_dict.get("player", {})
		if typeof(p_raw) == TYPE_DICTIONARY:
			crash_level = maxi(1, int(p_raw.get("level", 1)))
	var has_meta := maxi(0, int(data.get("ember", 0))) > 0 or int(st_dict.get("runs", 0)) > 0
	if not has_meta:
		var saved_levels = data.get("levels", {})
		if typeof(saved_levels) == TYPE_DICTIONARY:
			for k in saved_levels:
				if int(saved_levels[k]) > 0:
					has_meta = true
					break
	return {
		"slot": idx,
		"exists": has_meta or crash_valid or data.has("updated_at"),
		"ember": maxi(0, int(data.get("ember", 0))),
		"wins": int(st_dict.get("wins", 0)),
		"best_floor": int(st_dict.get("best_floor", 0)),
		"kills": int(st_dict.get("kills", 0)),
		"runs": int(st_dict.get("runs", 0)),
		"has_crash_run": crash_valid,
		"crash_floor": crash_floor,
		"crash_level": crash_level,
		"crash_cleared": crash_cleared,
		"crash_total_rooms": crash_total,
		"updated_at": str(data.get("updated_at", "")),
	}

static func _is_valid_crash_dict(crash_dict: Dictionary) -> bool:
	if crash_dict.is_empty():
		return false
	var p_raw = crash_dict.get("player", {})
	if typeof(p_raw) != TYPE_DICTIONARY:
		return false
	if float(p_raw.get("hp", 0.0)) <= 0.0:
		return false
	var d_raw = crash_dict.get("dungeon", {})
	if typeof(d_raw) != TYPE_DICTIONARY:
		return false
	var rooms_raw = d_raw.get("rooms", [])
	return typeof(rooms_raw) == TYPE_ARRAY and not rooms_raw.is_empty()

static func any_save_exists() -> bool:
	for i in MAX_SLOTS:
		if bool(read_slot_summary(i).get("exists", false)):
			return true
	return false

static func delete_slot(slot_idx: int) -> void:
	flush_writes()
	var idx := clampi(slot_idx, 0, MAX_SLOTS - 1)
	var path := slot_path(idx)
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	if idx == 0 and FileAccess.file_exists(legacy_path()):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(legacy_path()))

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
	cards.clear()
	deck.clear()
	crash_run = {}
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
	cards = SoulCards.clean_bigs(parsed.get("cards", []))
	deck.clear()
	var saved_deck = parsed.get("deck", [])
	if typeof(saved_deck) == TYPE_ARRAY:
		for uid in saved_deck:
			_add_to_deck(int(uid))
	# 忽略旧存档中的 "player" 字段；仅加载合法的崩溃恢复快照
	var saved_crash = parsed.get("crash_run", {})
	if typeof(saved_crash) == TYPE_DICTIONARY and _is_valid_crash_dict(saved_crash):
		crash_run = saved_crash.duplicate(true)
	else:
		crash_run = {}
	updated_at = str(parsed.get("updated_at", ""))

func save_meta(async := false) -> void:
	if not persist:
		return
	updated_at = Time.get_datetime_string_from_system(false, true)
	var target := current_path()
	var payload := {
		"ember": ember,
		"levels": levels.duplicate(),
		"stats": stats.duplicate(),
		"cards": cards.duplicate(true),
		"deck": deck.duplicate(),
		"updated_at": updated_at,
	}
	if not crash_run.is_empty():
		payload["crash_run"] = crash_run
	if async and not OS.has_feature("web"):
		_enqueue_write(target, payload)
		return
	# 同步写入（结算、清空快照、购买节点、主动退出）：先清掉同路径待写快照并等待后台完成，避免旧快照覆盖新状态
	_cancel_pending_for(target)
	flush_writes()
	_write_payload_atomic(target, payload)

func has_crash_run() -> bool:
	return _is_valid_crash_dict(crash_run)

func has_save() -> bool:
	if has_crash_run() or ember > 0 or int(stats.get("runs", 0)) > 0:
		return true
	for key in levels:
		if int(levels[key]) > 0:
			return true
	return false

func save_crash_run(data: Dictionary, async := true) -> void:
	# 调用方（to_crash_save_dict）每次都返回全新字典，直接接管避免冗余深拷贝
	crash_run = data
	save_meta(async)

func clear_crash_run() -> void:
	var target := current_path()
	if crash_run.is_empty():
		_cancel_pending_for(target)
		return
	# 替换新空字典而非原地 clear()，确保后台线程序列化旧快照期间不被并发修改
	crash_run = {}
	save_meta(false)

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
	if bool(Data.meta_node(id).get("disabled", false)):
		return false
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

func card_of(uid: int) -> Dictionary:
	for big in cards:
		if big.uid == uid:
			return big
	return {}

func deck_cards() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for uid in deck:
		out.append(card_of(uid))
	return out

func _add_to_deck(uid: int) -> bool:
	var big := card_of(uid)
	if big.is_empty() or uid in deck or not SoulCards.has_room(deck_cards(), big.card):
		return false
	deck.append(uid)
	return true

## 出战 / 收起；位子满了或同名卡已经带着就返回 false
func toggle_deck(uid: int) -> bool:
	if uid in deck:
		deck.erase(uid)
	elif not _add_to_deck(uid):
		return false
	save_meta()
	return true

## 升下一级要多少余烬，满级是 -1
func card_cost(uid: int) -> int:
	var costs: Array = Data.card_rules().level_costs
	var level: int = card_of(uid).level
	return costs[level - 1] if level <= costs.size() else -1

func upgrade_card(uid: int) -> bool:
	var cost := card_cost(uid)
	if cost < 0 or ember < cost:
		return false
	ember -= cost
	card_of(uid).level += 1
	save_meta()
	return true

## 把本局得到的大卡收进收藏，有空位的顺手带上。紧接着的 settle() 负责写盘
func keep_cards(gained: Array[Dictionary]) -> void:
	for big in gained:
		cards.append(big.duplicate(true))
		_add_to_deck(big.uid)

# 通关当天首胜多给一份余烬；返回这次该加的数额
func take_daily_win_bonus() -> int:
	var today := Time.get_date_string_from_system()
	if str(stats.get("last_win_day", "")) == today:
		return 0
	stats["last_win_day"] = today
	return int(Data.meta_settle().daily_win_ember)

# 结算：通关全额保留，刀折只留 death_keep 比例；余烬掌控节点再加成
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