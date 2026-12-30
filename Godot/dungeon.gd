extends RefCounted

const Data = preload("res://data_registry.gd")
const CavernLayout = preload("res://cavern_layout.gd")
const SoulCards = preload("res://soul_cards.gd")

enum Kind { START, FIGHT, TREASURE, SHOP, BOSS, REST, EVENT }
enum Tile { FLOOR, WALL, DOOR }

const SIZE := Vector2i(21, 12)          ## 单屏房间的格数；大房间看 Room.size
const TILE_SIZE := 38
const ORIGIN := Vector2(81, 72)
const CENTER := Vector2(480, 300)
const START := Vector2(480, 354.72)
const DIRECTIONS := [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]
const INTRO_THEME := 1
const BLOODSTONE_SINGLE_COUNT := 6

class Obstacle:
	var area: Rect2i
	var variant: int

	func _init(footprint: Rect2i, art_variant: int) -> void:
		area = footprint
		variant = art_variant

	func to_save_dict() -> Dictionary:
		return {
			"area": [area.position.x, area.position.y, area.size.x, area.size.y],
			"variant": variant,
		}

	static func from_save_dict(data: Dictionary) -> Obstacle:
		var a = data.get("area", [0, 0, 0, 0])
		var rect := Rect2i(int(a[0]), int(a[1]), int(a[2]), int(a[3])) if typeof(a) == TYPE_ARRAY and a.size() == 4 else Rect2i()
		return Obstacle.new(rect, int(data.get("variant", 0)))

class Egg:
	var pos := Vector2.ZERO
	var area := Rect2i()
	var side := 76.0
	var radius := 22.0
	var spin := 0.0
	var hp := 4
	var broken := false
	var flash := 0.0
	var break_time := 0.0

	func to_save_dict() -> Dictionary:
		return {
			"pos": [pos.x, pos.y],
			"area": [area.position.x, area.position.y, area.size.x, area.size.y],
			"side": side,
			"radius": radius,
			"spin": spin,
			"hp": hp,
			"broken": broken,
			"flash": flash,
			"break_time": break_time,
		}

	static func from_save_dict(data: Dictionary) -> Egg:
		var egg := Egg.new()
		var p = data.get("pos", [0.0, 0.0])
		if typeof(p) == TYPE_ARRAY and p.size() == 2:
			egg.pos = Vector2(float(p[0]), float(p[1]))
		var a = data.get("area", [0, 0, 0, 0])
		if typeof(a) == TYPE_ARRAY and a.size() == 4:
			egg.area = Rect2i(int(a[0]), int(a[1]), int(a[2]), int(a[3]))
		egg.side = float(data.get("side", 76.0))
		egg.radius = float(data.get("radius", 22.0))
		egg.spin = float(data.get("spin", 0.0))
		egg.hp = int(data.get("hp", 4))
		egg.broken = bool(data.get("broken", false))
		egg.flash = float(data.get("flash", 0.0))
		egg.break_time = float(data.get("break_time", 0.0))
		return egg

## 能碰能砍的摆件。参数在 data/dungeon.json 的 cavern.fixtures；id 由格局决定，存档只记碎掉的 id
class Fixture:
	var id := 0
	var kind := ""
	var pos := Vector2.ZERO
	var radius := 14.0
	var hp := 1                          ## 0 = 砍不坏，只有反应
	var area := Rect2i()                 ## 挡路的摆件占的格子，碎了就能走
	var broken := false
	var spec: Dictionary

class Room:
	var cell: Vector2i
	var size := SIZE
	var kind: int
	var links: Array[int] = []
	var visited := false
	var cleared := false
	var spawned := false
	var pickups: Array[Dictionary] = []
	var obstacles: Array[Obstacle] = []
	var decor: Array[Vector2i] = []
	var eggs: Array[Egg] = []
	var eggs_rolled := false
	var variant := 0
	var broken_fixtures: Array[int] = []
	var guard := ""                      ## 守关的怪（enemies.json 的 id）：下层之门那间只刷它一只，按 Boss 房的格局长
	var lair := false                    ## 主题末层那间固定的首领房：不随种子变，见 dungeon.json 的 cavern.lair

	func _init(location: Vector2i, room_kind: int) -> void:
		cell = location
		kind = room_kind

	func to_save_dict() -> Dictionary:
		var links_out: Array[int] = []
		for link in links:
			links_out.append(link)
		var pickups_out: Array[Dictionary] = []
		for pickup in pickups:
			var pos: Vector2 = pickup.pos
			var saved := {
				"item": int(pickup.item),
				"pos": [pos.x, pos.y],
				"price": int(pickup.get("price", 0)),
			}
			if pickup.has("treasure"):
				saved["treasure"] = int(pickup.treasure)
			for key: String in ["big", "small"]:      # 掉在地上的灵魂卡牌
				if pickup.has(key):
					saved[key] = pickup[key]
			pickups_out.append(saved)
		var obstacles_out: Array[Dictionary] = []
		for obs in obstacles:
			obstacles_out.append(obs.to_save_dict())
		var decor_out: Array = []
		for d in decor:
			decor_out.append([d.x, d.y])
		var eggs_out: Array[Dictionary] = []
		for egg in eggs:
			eggs_out.append(egg.to_save_dict())
		return {
			"cell": [cell.x, cell.y],
			"size": [size.x, size.y],
			"kind": kind,
			"links": links_out,
			"visited": visited,
			"cleared": cleared,
			"spawned": spawned,
			"pickups": pickups_out,
			"obstacles": obstacles_out,
			"decor": decor_out,
			"eggs": eggs_out,
			"eggs_rolled": eggs_rolled,
			"variant": variant,
			"broken_fixtures": broken_fixtures.duplicate(),
			"lair": lair,
			"guard": guard,
		}

	static func from_save_dict(data: Dictionary) -> Room:
		var c = data.get("cell", [0, 0])
		var cell_v := Vector2i(int(c[0]), int(c[1])) if typeof(c) == TYPE_ARRAY and c.size() == 2 else Vector2i.ZERO
		var room := Room.new(cell_v, int(data.get("kind", Kind.FIGHT)))
		var s = data.get("size", [SIZE.x, SIZE.y])     # 旧存档没有尺寸：按单屏房间处理
		if typeof(s) == TYPE_ARRAY and s.size() == 2:
			room.size = Vector2i(maxi(SIZE.x, int(s[0])), maxi(SIZE.y, int(s[1])))
		var links_raw = data.get("links", [])
		if typeof(links_raw) == TYPE_ARRAY:
			for link in links_raw:
				room.links.append(int(link))
		room.visited = bool(data.get("visited", false))
		room.cleared = bool(data.get("cleared", false))
		room.spawned = bool(data.get("spawned", false))
		room.eggs_rolled = bool(data.get("eggs_rolled", false))
		room.variant = int(data.get("variant", 0))
		room.lair = bool(data.get("lair", false))
		room.guard = str(data.get("guard", ""))      # 旧存档没有：那一层照旧刷小怪
		var broken_raw = data.get("broken_fixtures", [])
		if typeof(broken_raw) == TYPE_ARRAY:
			for raw_id in broken_raw:
				room.broken_fixtures.append(int(raw_id))
		var pickups_raw = data.get("pickups", [])
		if typeof(pickups_raw) == TYPE_ARRAY:
			for raw_p in pickups_raw:
				if typeof(raw_p) == TYPE_DICTIONARY:
					var pv = raw_p.get("pos", [CENTER.x, CENTER.y])
					var pos_v := Vector2(float(pv[0]), float(pv[1])) if typeof(pv) == TYPE_ARRAY and pv.size() == 2 else CENTER
					var restored_pickup := {
						"item": int(raw_p.get("item", 0)),
						"pos": pos_v,
						"price": int(raw_p.get("price", 0)),
					}
					if raw_p.has("treasure"):
						restored_pickup["treasure"] = int(raw_p.get("treasure", 0))
					if raw_p.has("big"):
						restored_pickup["big"] = SoulCards.clean_big(raw_p.big)
						if restored_pickup.big.is_empty():      # 这张卡已经从数据表里删了
							continue
					if raw_p.has("small"):
						restored_pickup["small"] = str(raw_p.small)
						if Data.small_card(restored_pickup.small).is_empty():
							continue
					room.pickups.append(restored_pickup)
		var obs_raw = data.get("obstacles", [])
		if typeof(obs_raw) == TYPE_ARRAY:
			for raw_o in obs_raw:
				if typeof(raw_o) == TYPE_DICTIONARY:
					room.obstacles.append(Obstacle.from_save_dict(raw_o))
		var decor_raw = data.get("decor", [])
		if typeof(decor_raw) == TYPE_ARRAY:
			for raw_d in decor_raw:
				if typeof(raw_d) == TYPE_ARRAY and raw_d.size() == 2:
					room.decor.append(Vector2i(int(raw_d[0]), int(raw_d[1])))
		var eggs_raw = data.get("eggs", [])
		if typeof(eggs_raw) == TYPE_ARRAY:
			for raw_e in eggs_raw:
				if typeof(raw_e) == TYPE_DICTIONARY:
					room.eggs.append(Egg.from_save_dict(raw_e))
		return room

var rooms: Array[Room] = []
var tiles := PackedByteArray()
var index := 0
var depth := 0
var theme := 0
var door_open := false
# 区域固定推进顺序（不再随机洗牌），每个区域几层见 dungeon.json 的 floors：蛛巢深渊 → 血石地窟 → 枯骨祭坛 → 熔铁铸庭 → 丝网回廊 → 无冠王庭 → 残刃之底
const MAX_LINKS := 3                      ## 按规则长出来的房间最多几扇门，免得四通八达
const CANONICAL_THEMES: Array[int] = [1, 0, 2, 3, 4, 5, 6]
var theme_order: Array[int] = []         ## 这个副本每层是哪个主题；存进存档，层数改了也不影响打到一半的旧档
var forced_start_theme := -1
var gate := -1                           ## 下层之门在哪间房：离起点最远的那间；-1 是没有固定的门，清完全层才开
var map_seed := 0
var size := SIZE                         ## 当前房间的格数
var layout: CavernLayout.Layout = null   ## 当前房间的洞窟格局；单屏房间为 null
var fixtures: Array[Fixture] = []        ## 当前房间能碰能砍的摆件
var relaid := false                      ## 刚读的存档是旧格局，人和怪可能要挪位
var _layouts := {}
var _doors := {}                         ## [房间, 方向] → 门的两格
var _plans := {}                         ## 房间 → 外形
var _flow := PackedInt32Array()          ## 每格到玩家的步数，怪物绕路用
var _flow_goal := Vector2i(-1, -1)
var _tiles_stamp := 0
var _flow_stamp := -1

func to_save_dict() -> Dictionary:
	var rooms_out: Array[Dictionary] = []
	for room in rooms:
		rooms_out.append(room.to_save_dict())
	var order_out: Array[int] = []
	for t in theme_order:
		order_out.append(t)
	return {
		"index": index,
		"depth": depth,
		"theme": theme,
		"door_open": door_open,
		"theme_order": order_out,
		"forced_start_theme": forced_start_theme,
		"gate": gate,
		"map_seed": str(map_seed),
		"cavern_version": CavernLayout.VERSION,
		"tiles": Marshalls.raw_to_base64(tiles),
		"rooms": rooms_out,
	}

func from_save_dict(data: Dictionary) -> bool:
	var rooms_raw = data.get("rooms", [])
	if typeof(rooms_raw) != TYPE_ARRAY or rooms_raw.is_empty():
		return false
	rooms.clear()
	for raw_r in rooms_raw:
		if typeof(raw_r) == TYPE_DICTIONARY:
			rooms.append(Room.from_save_dict(raw_r))
	if rooms.is_empty():
		return false
	index = clampi(int(data.get("index", 0)), 0, rooms.size() - 1)
	_layouts.clear()
	_doors.clear()
	_plans.clear()
	size = rooms[index].size
	depth = maxi(0, int(data.get("depth", 0)))
	theme = int(data.get("theme", 0))
	door_open = bool(data.get("door_open", rooms[index].cleared))
	forced_start_theme = int(data.get("forced_start_theme", -1))
	gate = clampi(int(data.get("gate", -1)), -1, rooms.size() - 1)     # 旧存档没有这一项，仍按清完全层开门
	map_seed = int(str(data.get("map_seed", "0")))
	theme_order.clear()
	var order_raw = data.get("theme_order", [])
	if typeof(order_raw) == TYPE_ARRAY and not order_raw.is_empty():
		for t in order_raw:
			theme_order.append(int(t))
	else:
		theme_order.assign([1, 0, 0, 0, 2, 3, 4, 5, 6])
	var last := depth                            # 旧存档里存着一整条路线：只留到眼下这个副本的最后一层
	while last + 1 < theme_order.size() and theme_order[last + 1] == theme_at(depth):
		last += 1
	theme_order.resize(mini(theme_order.size(), last + 1))
	var raw_tiles := str(data.get("tiles", ""))
	if not raw_tiles.is_empty():
		tiles = Marshalls.base64_to_raw(raw_tiles)
	layout = _layout_for(index)
	_tiles_stamp += 1
	relaid = layout != null and int(data.get("cavern_version", 1)) != CavernLayout.VERSION   # 存档之后生成规则改过：地形按新格局重算
	if relaid or tiles.size() != size.x * size.y:
		# 兼容异常缺失瓦片：按当前房间重算碰撞（保持已存障碍/卵状态）
		enter(index)
	return true

func floor_count() -> int:
	if theme_order.is_empty():
		_roll_themes(null)
	return theme_order.size()

## 这间房有多靠近 Boss 房：最远的刷怪房是 0，紧挨着的是 1；按要走几间房算。没有 Boss 的层，改看离起点多远
func boss_nearness(room_index: int) -> float:
	var boss := -1
	for i in rooms.size():
		if rooms[i].kind == Kind.BOSS:
			boss = i
	var steps := _steps_from(maxi(boss, 0))
	var far := 1
	for i in rooms.size():
		if rooms[i].kind in [Kind.START, Kind.FIGHT]:
			far = maxi(far, steps[i])
	if boss < 0:
		return float(steps[room_index]) / far
	return clampf(float(far - steps[room_index]) / maxi(far - 1, 1), 0.0, 1.0)

## 从某间房走到每间房各要几步
func _steps_from(from: int) -> PackedInt32Array:
	var steps := PackedInt32Array()
	steps.resize(rooms.size())
	steps.fill(-1)
	steps[from] = 0
	var queue: Array[int] = [from]
	while not queue.is_empty():
		var at: int = queue.pop_front()
		for next in rooms[at].links:
			if steps[next] < 0:
				steps[next] = steps[at] + 1
				queue.append(next)
	return steps

## 一个主题连着几层时，只有最后一层有 Boss，前面几层清完战斗房就开门
func has_boss() -> bool:
	return depth + 1 >= floor_count()

## 内容档位：决定出哪些怪、哪种 Boss、有没有商店。副本各打各的，层号都从头数，靠主题的 tier 区分深浅
func rank() -> int:
	return Data.theme_tier(theme) + depth

func generate(floor_index: int, rng: RandomNumberGenerator, allow_event := true) -> void:
	depth = floor_index
	if depth == 0:
		_roll_themes(rng)
	map_seed = rng.seed
	theme = theme_at(depth)
	gate = -1
	rooms.clear()
	_layouts.clear()
	_doors.clear()
	_plans.clear()
	if has_boss() and Data.theme_cavern(theme).has("lair"):
		var den := Room.new(Vector2i(2, 1), Kind.BOSS)
		den.lair = true
		rooms.append(den)
		_size_rooms()
		enter(0)
		return
	var rule := Data.theme_floor_rule(theme, depth)
	if rule.is_empty():
		_walk_rooms(rng, allow_event)
	else:
		_grow_rooms(rule, rng, allow_event)
		_deal_specials(rule.specials, rng, allow_event)
		rooms[gate].guard = rule.guard
	rooms[0].cleared = depth > 0
	# 每层 10 套房间变体，洗牌后依次分配，同一层内尽量不重复
	var deck: Array[int] = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9]
	for i in range(deck.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp: int = deck[i]
		deck[i] = deck[j]
		deck[j] = tmp
	for i in rooms.size():
		rooms[i].variant = deck[i % deck.size()]
	if theme == 0:
		var layout_rng := RandomNumberGenerator.new()
		for room in rooms:
			layout_rng.seed = hash([rng.seed, depth, room.cell])
			_place_bloodstone_obstacles(room, layout_rng)
	_size_rooms()
	enter(0)

## 按这一层的规则长出房间图：先铺一条不回头的主路，走到头要经过 rooms 的 reach 成，尽头就是下层之门；
## 再挂上岔路和死胡同，最后打通几处不抄近道的环路。奖励房不占 rooms 的名额，另外加在岔路上
func _grow_rooms(rule: Dictionary, rng: RandomNumberGenerator, allow_event := true) -> void:
	var wanted := rng.randi_range(rule.rooms.x, rule.rooms.y)
	var far := mini(ceili(rule.reach * wanted), wanted - 1)
	for use: String in rule.specials:
		if use != "event" or allow_event:
			wanted += int(rule.specials[use])
	var tries := 0
	while not _try_rooms(rule, wanted, far, rng):
		tries += 1
		if tries % 200 == 0:                     # 网格太挤，主路实在铺不下就短一间
			far = maxi(1, far - 1)
	gate = far
	var pairs: Array[Vector2i] = []
	for a in rooms.size():
		for b in range(a + 1, rooms.size()):
			if (rooms[a].cell - rooms[b].cell).length_squared() == 1 and not rooms[a].links.has(b):
				pairs.append(Vector2i(a, b))
	var loops := rng.randi_range(rule.loops.x, rule.loops.y)
	while loops > 0 and not pairs.is_empty():
		var pair: Vector2i = pairs.pop_at(rng.randi_range(0, pairs.size() - 1))
		if maxi(rooms[pair.x].links.size(), rooms[pair.y].links.size()) >= MAX_LINKS:
			continue
		_link(pair.x, pair.y)
		if _steps_from(0)[gate] == far and _route().size() == far + 1:
			loops -= 1
		else:                                    # 抄了近道，或把岔路变成了必经之路，撤回
			rooms[pair.x].links.pop_back()
			rooms[pair.y].links.pop_back()

## 铺一次：主路走进死角或岔路没处长就算失败，由 _grow_rooms 重来
func _try_rooms(rule: Dictionary, wanted: int, far: int, rng: RandomNumberGenerator) -> bool:
	rooms.clear()
	rooms.append(Room.new(Vector2i(rng.randi_range(0, rule.grid.x - 1), rng.randi_range(0, rule.grid.y - 1)), Kind.START))
	var occupied := {rooms[0].cell: true}
	var deep: Array[int] = [0]                   # 每间房离起点几步
	var from := 0
	var stuck := 0
	while rooms.size() < wanted:
		var trunk := rooms.size() <= far
		if not trunk and (rooms.size() == far + 1 or rng.randf() < rule.branch):     # 换一间房另开一条岔路
			from = rng.randi_range(0, rooms.size() - 1)
		var open: Array[Vector2i] = []
		var least := 9
		for direction: Vector2i in DIRECTIONS:
			var next := rooms[from].cell + direction
			if occupied.has(next) or not Rect2i(Vector2i.ZERO, rule.grid).has_point(next):
				continue
			var crowd := DIRECTIONS.filter(func(d: Vector2i) -> bool: return occupied.has(next + d)).size()
			if crowd < least:                    # 尽量往空处长，路才拉得开
				least = crowd
				open.clear()
			if crowd == least:
				open.append(next)
		if open.is_empty() or rooms[from].links.size() >= MAX_LINKS or not trunk and deep[from] + 1 >= far:     # 岔路不能比门还远
			stuck += 1
			if trunk or stuck > 60:
				return false
			from = rng.randi_range(0, rooms.size() - 1)
			continue
		var cell := open[rng.randi_range(0, open.size() - 1)]
		occupied[cell] = true
		deep.append(deep[from] + 1)
		rooms.append(Room.new(cell, Kind.FIGHT))
		_link(from, rooms.size() - 1)
		from = rooms.size() - 1
	return true

func _link(a: int, b: int) -> void:
	rooms[a].links.append(b)
	rooms[b].links.append(a)

## 玩家现在这间房直接连着的下一间「Boss 房」（正式 BOSS 房 / 守关房 / 下层之门）且还没去过时返回它的编号，否则 -1。
## 小地图据此在玩家站到 Boss 房前一间时，把下一间 Boss 房提前标红
func next_boss_room() -> int:
	if index < 0 or index >= rooms.size():
		return -1
	for link: int in rooms[index].links:
		if rooms[link].visited:
			continue
		if rooms[link].kind == Kind.BOSS or link == gate or not rooms[link].guard.is_empty():
			return link
	return -1

## 地图上能画出来的部分（战争迷雾）：rooms 去过的房间，links 两头都去过的通道，exits 去过的房间里通往没去过处的门 [房间, 方向]，
## area 去过的房间占哪几格。没去过的房间在哪、是什么、一共多大，都不能从这里看出来
func seen_map() -> Dictionary:
	var seen := range(rooms.size()).filter(func(i: int) -> bool: return rooms[i].visited)
	var out := {"rooms": seen, "links": [], "exits": [], "area": Rect2()}
	for i: int in seen:
		out.area = Rect2(rooms[i].cell, Vector2.ZERO) if i == seen[0] else out.area.expand(rooms[i].cell)
		for link in rooms[i].links:
			if not rooms[link].visited:
				out.exits.append([i, rooms[link].cell - rooms[i].cell])
			elif link > i:
				out.links.append([i, link])
	return out

## 从起点到下层之门最短的路上有哪些房间
func _route() -> Array:
	var there := _steps_from(0)
	var back := _steps_from(gate)
	return range(rooms.size()).filter(func(i: int) -> bool: return there[i] + back[i] == there[gate])

## 把岔路上的几间战斗房换成宝箱、商店、奇遇、休整，不占去下层之门的必经之路；宝箱优先放在死胡同里
func _deal_specials(specials: Dictionary, rng: RandomNumberGenerator, allow_event: bool) -> void:
	var route := _route()
	var pool := range(1, rooms.size()).filter(func(i: int) -> bool: return not route.has(i))
	for use: Array in [["treasure", Kind.TREASURE], ["shop", Kind.SHOP], ["event", Kind.EVENT], ["rest", Kind.REST]]:
		if use[1] == Kind.EVENT and not allow_event:     # 已觉醒血脉就不再出奇遇
			continue
		for _i in mini(int(specials.get(use[0], 0)), pool.size()):
			var ends := pool.filter(func(i: int) -> bool: return rooms[i].links.size() == 1) if use[1] == Kind.TREASURE else []
			var from: Array = pool if ends.is_empty() else ends
			var pick: int = from[rng.randi_range(0, from.size() - 1)]
			pool.erase(pick)
			rooms[pick].kind = use[1]

## 没写规则的主题：在 5×3 格里随机走，挨着的房间全部打通
func _walk_rooms(rng: RandomNumberGenerator, allow_event: bool) -> void:
	var cell := Vector2i(2, 1)
	var occupied := {cell: 0}
	rooms.append(Room.new(cell, Kind.START))
	# 每层在基础房数上再随机多开 1~2 间，让每局走法不一样
	var capacity := mini(11, 5 + depth + rng.randi_range(1, 2))
	var attempts := 0
	while rooms.size() < capacity and attempts < 9000:
		attempts += 1
		var next: Vector2i = cell + DIRECTIONS[rng.randi_range(0, 3)]
		if not Rect2i(0, 0, 5, 3).has_point(next):
			continue
		cell = next
		if not occupied.has(cell):
			occupied[cell] = rooms.size()
			rooms.append(Room.new(cell, Kind.FIGHT))
	for room in rooms:
		for direction: Vector2i in DIRECTIONS:
			var next := room.cell + direction
			if occupied.has(next):
				room.links.append(occupied[next])

	var queue: Array[int] = [0]
	var seen := {0: true}
	var cursor := 0
	while cursor < queue.size():
		for neighbor in rooms[queue[cursor]].links:
			if not seen.has(neighbor):
				seen[neighbor] = true
				queue.append(neighbor)
		cursor += 1
	var boss_index: int = queue.back()
	if has_boss():
		rooms[boss_index].kind = Kind.BOSS

	var pool: Array[int] = []
	for i in range(1, rooms.size()):
		if not has_boss() or i != boss_index:
			pool.append(i)
	rooms[pool.pop_at(rng.randi_range(0, pool.size() - 1))].kind = Kind.TREASURE
	if rank() >= 1:
		var shop := pool[rng.randi_range(0, pool.size() - 1)]
		rooms[shop].kind = Kind.SHOP
	if pool.size() >= 2:
		var rest := pool[rng.randi_range(0, pool.size() - 1)]
		if rooms[rest].kind == Kind.FIGHT:
			rooms[rest].kind = Kind.REST
	# 每层再留一间奇遇房，给血脉气息的抉择用；已觉醒血脉的层不再生成
	if allow_event:
		var event_pool: Array[int] = []
		for index in pool:
			if rooms[index].kind == Kind.FIGHT:
				event_pool.append(index)
		if not event_pool.is_empty():
			rooms[event_pool[rng.randi_range(0, event_pool.size() - 1)]].kind = Kind.EVENT

## 房间各部分的随机种子；固定房的写在数据里，每一局都长一个样
func _room_seed(room: Room, salt: int) -> int:
	if room.lair:
		return hash([int(Data.theme_cavern(theme).lair.seed), salt])
	return hash([map_seed, depth, room.cell, salt])

## 大房间的尺寸只由种子、层数和房间坐标决定，不动用战斗随机数
func _size_rooms() -> void:
	var cavern := Data.theme_cavern(theme)
	if cavern.is_empty():
		return
	for i in rooms.size():
		var room := rooms[i]
		var rng := RandomNumberGenerator.new()
		rng.seed = _room_seed(room, 311)
		room.size = CavernLayout.roll_size(rng, cavern.rooms[_room_role(room)], cavern.shapes[_plan_for(i).shape].grow)

## 要给大块头腾地方的房间：Boss 房，和有守关怪的门房间
func _is_den(room: Room) -> bool:
	return room.kind == Kind.BOSS or not room.guard.is_empty()

## 外形像发牌一样分给各房间，一层里用完一轮才会重复；Boss 房先挑，只要够它施展的
func _plan_for(room_index: int) -> CavernLayout.Plan:
	if rooms[room_index].lair:
		if _plans.is_empty():
			_plans[room_index] = CavernLayout.make_plan("round", _room_seed(rooms[room_index], 619))
		return _plans[room_index]
	if _plans.is_empty():
		var shapes: Dictionary = Data.theme_cavern(theme).shapes
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([map_seed, depth, 613])
		var deck: Array[String] = []
		var order := range(rooms.size())
		order.sort_custom(func(a: int, b: int) -> bool: return _is_den(rooms[a]) and not _is_den(rooms[b]) or _is_den(rooms[a]) == _is_den(rooms[b]) and a < b)
		for i: int in order:
			if deck.is_empty():
				deck.assign(CavernLayout.SHAPES)
				for k in range(deck.size() - 1, 0, -1):
					var j := rng.randi_range(0, k)
					var swap := deck[k]
					deck[k] = deck[j]
					deck[j] = swap
			var pick := 0
			while _is_den(rooms[i]) and pick < deck.size() - 1 and not (shapes[deck[pick]].get("boss", false) and (rooms[i].guard.is_empty() or shapes[deck[pick]].get("guard", true))):
				pick += 1
			_plans[i] = CavernLayout.make_plan(deck.pop_at(pick), hash([map_seed, depth, rooms[i].cell, 619]))
	return _plans[room_index]

func _room_role(room: Room) -> String:
	if room.lair:
		return "lair"
	if _is_den(room):
		return "boss"
	match room.kind:
		Kind.TREASURE, Kind.SHOP, Kind.REST: return "small"
	return "fight"                       # 奇遇房可能变回战斗房，格局按战斗房算

func _layout_for(room_index: int) -> CavernLayout.Layout:
	var room := rooms[room_index]
	var cavern := Data.theme_cavern(theme)
	if cavern.is_empty() or room.size == SIZE:
		return null
	if not _layouts.has(room_index):
		var doors := {}
		for direction: Vector2i in DIRECTIONS:
			if neighbor_in(direction, room_index) >= 0:
				doors[direction] = _door_cells(direction, room_index)
		var spec: Dictionary = cavern.rooms[_room_role(room)].duplicate()
		var use: String = {Kind.BOSS: "boss", Kind.TREASURE: "treasure", Kind.SHOP: "shop", Kind.REST: "rest", Kind.EVENT: "event"}.get(room.kind, "")
		spec.center = cavern.center.get("boss" if _is_den(room) else use, [])
		var plan := _plan_for(room_index)
		spec.merge(cavern.shapes[plan.shape], true)
		if room.lair:
			spec.merge(cavern.lair, true)
		_layouts[room_index] = CavernLayout.build(plan, room.size, doors, spec, cavern.props, _room_seed(room, 733))
	return _layouts[room_index]

## 房间中心（像素）；不给序号时为当前房间
func center(room_index := -1) -> Vector2:
	var cavern := _layout_for(index if room_index < 0 else room_index) if not rooms.is_empty() else null
	if cavern != null:
		return ORIGIN + cavern.heart * TILE_SIZE
	return ORIGIN + Vector2(size if room_index < 0 else rooms[room_index].size) * TILE_SIZE * 0.5

## 固定房里的定点（start 进房的位置、exit 出口），数据里写的是离房间中心几格
func lair_point(key: String) -> Vector2:
	var at: Array = Data.theme_cavern(theme).lair[key]
	return center() + Vector2(float(at[0]), float(at[1])) * TILE_SIZE

func start_position() -> Vector2:
	if rooms[index].lair:
		return lair_point("start")
	return center() + START - CENTER

func bounds() -> Rect2:
	return Rect2(ORIGIN, Vector2(size) * TILE_SIZE)

func _roll_themes(_rng: RandomNumberGenerator) -> void:
	# 一局只打选中的这一个副本，打完最后一层就结算回小镇；没指定就是蛛巢
	theme_order.clear()
	var picked := forced_start_theme if forced_start_theme in CANONICAL_THEMES else INTRO_THEME
	for _i in Data.theme_floors(picked):
		theme_order.append(picked)

func theme_at(floor_index: int) -> int:
	if theme_order.is_empty():
		return 0
	return theme_order[clampi(floor_index, 0, theme_order.size() - 1)]

func _place_bloodstone_obstacles(room: Room, rng: RandomNumberGenerator) -> void:
	var singles := range(BLOODSTONE_SINGLE_COUNT)
	var large_variants := range(4)
	# Reserve the center and the corridors leading from every doorway.
	for band: int in [2, 8]:
		for flank: int in [2, 14]:
			var large := Vector2i(rng.randi_range(flank, flank + 4), band)
			var footprint := Rect2i(large, Vector2i(1, 2))
			var large_variant: int = large_variants.pop_at(rng.randi_range(0, large_variants.size() - 1))
			room.obstacles.append(Obstacle.new(footprint, large_variant))
			var positions: Array[Vector2i] = []
			for x in range(flank, flank + 5):
				for y in range(band, band + 2):
					var cell := Vector2i(x, y)
					if not footprint.grow(1).has_point(cell):
						positions.append(cell)
			var small := positions[rng.randi_range(0, positions.size() - 1)]
			var variant: int = singles.pop_at(rng.randi_range(0, singles.size() - 1))
			room.obstacles.append(Obstacle.new(Rect2i(small, Vector2i.ONE), variant))

func enter(room_index: int) -> void:
	index = room_index
	size = rooms[index].size
	layout = _layout_for(index)
	_tiles_stamp += 1
	rooms[index].visited = true
	door_open = rooms[index].cleared
	tiles.resize(size.x * size.y)
	tiles.fill(Tile.FLOOR)
	for y in size.y:
		for x in size.x:
			if x in [0, size.x - 1] or y in [0, size.y - 1] or (layout != null and layout.floor_mask[y * size.x + x] == 0):
				_set_tile(Vector2i(x, y), Tile.WALL)

	for direction in DIRECTIONS:
		if neighbor_in(direction) >= 0:
			for cell in _door_cells(direction):
				_set_tile(cell, Tile.DOOR)

	var room := rooms[index]
	fixtures.clear()
	if layout != null:
		room.obstacles.clear()
		for ob in layout.obstacles:
			room.obstacles.append(Obstacle.new(ob.area, 0))
			_fill(ob.area, Tile.WALL)
		_build_fixtures(room)
	elif theme == 1:
		# 蛛巢的卵由 _ensure_eggs 决定摆几个、摆哪里
		room.obstacles.clear()
	elif theme == 0:
		for obstacle: Obstacle in room.obstacles:
			_fill(obstacle.area, Tile.WALL)
	elif theme < Data.theme_count():
		room.obstacles.clear()
		var table := Data.theme_blockers(theme)
		for i in table.size():
			var area: Rect2i = table[i]
			room.obstacles.append(Obstacle.new(area, i))
			if not _broken_egg_at(room, area):
				_fill(area, Tile.WALL)
	else:
		for y in range(1, 4):
			for x in range(1, 5 - y):
				for mirrored_x in [x, SIZE.x - 1 - x]:
					for mirrored_y in [y, SIZE.y - 1 - y]:
						_set_tile(Vector2i(mirrored_x, mirrored_y), Tile.WALL)
	_ensure_eggs(room)
	if layout == null:
		_ensure_decor(room)

func _broken_egg_at(room: Room, area: Rect2i) -> bool:
	for egg: Egg in room.eggs:
		if egg.area == area and egg.broken:
			return true
	return false

func _build_fixtures(room: Room) -> void:
	var table: Dictionary = Data.theme_cavern(theme).fixtures
	for i in layout.obstacles.size():
		var ob := layout.obstacles[i]
		if table.has(ob.kind):
			_add_fixture(room, table[ob.kind], i, ob.kind, (Vector2(ob.area.position) + Vector2(ob.area.size) * 0.5), ob.area)
	for i in layout.decor.size():
		var item := layout.decor[i]
		if table.has(item.kind):
			_add_fixture(room, table[item.kind], 1000 + i, item.kind, item.pos, Rect2i())

func _add_fixture(room: Room, spec: Dictionary, id: int, kind: String, at: Vector2, area: Rect2i) -> void:
	var f := Fixture.new()
	f.id = id
	f.kind = kind
	f.pos = ORIGIN + at * TILE_SIZE
	f.radius = float(spec.radius)
	f.hp = int(spec.hp)
	f.area = area
	f.spec = spec
	f.broken = id in room.broken_fixtures
	if f.broken and area.size.x > 0:
		_fill(area, Tile.FLOOR)
	fixtures.append(f)

func open_area(area: Rect2i) -> void:
	_fill(area, Tile.FLOOR)
	_tiles_stamp += 1

func _ensure_eggs(room: Room) -> void:
	if theme != 1:
		return
	if not room.eggs_rolled:
		room.eggs_rolled = true
		var dice := RandomNumberGenerator.new()
		dice.seed = _room_seed(room, 517)
		var total := int(Data.theme_cavern(theme).lair.eggs) if room.lair else _egg_count(dice)
		# 大卵从固定位里挑（旧房间占 2×2 格，大房间靠岩壁占 2×1 格）；剩下的当小卵撒开
		var spots: Array[Rect2i] = []
		if layout != null:
			spots.assign(layout.egg_spots)
			var extra: Array = Data.theme_cavern(theme).egg_extra
			total += 0 if room.lair else dice.randi_range(int(extra[0]), int(extra[1]))
		else:
			spots.assign(Data.theme_blockers(1))
		for i in range(spots.size() - 1, 0, -1):
			var j := dice.randi_range(0, i)
			var swap: Rect2i = spots[i]
			spots[i] = spots[j]
			spots[j] = swap
		var big_count := mini(ceili(float(total) * 0.5), spots.size())
		var blocked: Array[Rect2] = []
		for i in big_count:
			var area: Rect2i = spots[i]
			var rect := Rect2(ORIGIN + Vector2(area.position) * TILE_SIZE, Vector2(area.size) * TILE_SIZE)
			blocked.append(rect.grow(14.0))
			var big := Egg.new()
			big.pos = rect.get_center()
			big.side = 118.0
			big.radius = 38.0
			big.area = area
			room.eggs.append(big)
		var wanted: int = total - big_count
		var guard := 0
		var smalls := 0
		if layout != null:                         # 大房间的小卵只长在岩壁根，离巢近的位置先用
			for nook in layout.egg_nooks:
				var at := ORIGIN + nook * TILE_SIZE
				if smalls >= wanted or _near_door(at) or at.distance_to(center()) < 84.0 or at.distance_to(start_position()) < 84.0:
					continue
				var small := Egg.new()
				small.pos = at
				small.side = dice.randf_range(58.0, 104.0)
				small.radius = small.side * 0.30
				room.eggs.append(small)
				smalls += 1
			wanted = smalls
		while smalls < wanted and guard < 400:
			guard += 1
			var side := dice.randf_range(58.0, 104.0)
			var radius := side * 0.30
			var pos := Vector2(
				dice.randf_range(ORIGIN.x + 48.0, ORIGIN.x + size.x * TILE_SIZE - 48.0),
				dice.randf_range(ORIGIN.y + 48.0, ORIGIN.y + size.y * TILE_SIZE - 48.0))
			if pos.distance_to(center()) < 84.0 or pos.distance_to(start_position()) < 84.0:
				continue
			if tile_at(cell_at(pos)) != Tile.FLOOR:
				continue
			var free := true
			for area: Rect2 in blocked:
				if area.has_point(pos):
					free = false
					break
			if free:
				for other: Egg in room.eggs:
					if pos.distance_to(other.pos) < (side + other.side) * 0.55:
						free = false
						break
			if not free:
				continue
			var egg := Egg.new()
			egg.pos = pos
			egg.side = side
			egg.radius = radius
			egg.spin = dice.randf_range(-0.10, 0.10)
			room.eggs.append(egg)
			smalls += 1
	# 每次进房都按当前状态恢复碰撞，碎掉的卵不再挡路
	for egg: Egg in room.eggs:
		if egg.area.size.x > 0 and not egg.broken:
			_fill(egg.area, Tile.WALL)

func _near_door(pos: Vector2) -> bool:
	for direction: Vector2i in DIRECTIONS:
		if neighbor_in(direction) >= 0 and pos.distance_to(door_bounds(direction).get_center()) < 150.0:
			return true
	return false

func _egg_count(rng: RandomNumberGenerator) -> int:
	# 0 个最常见，往后逐个变稀
	var weights := Data.egg_weights()
	var total := 0
	for weight: int in weights:
		total += weight
	var roll := rng.randi_range(1, total)
	var acc := 0
	for i in weights.size():
		acc += weights[i]
		if roll <= acc:
			return i
	return 0

func _ensure_decor(room: Room) -> void:
	if theme == 0 or room.decor.size() > 0:
		return
	var dice := RandomNumberGenerator.new()
	dice.seed = hash([depth, room.cell, 913])
	var wanted := dice.randi_range(5, 8)
	var guard := 0
	while room.decor.size() < wanted and guard < 600:
		guard += 1
		var cell := Vector2i(dice.randi_range(1, SIZE.x - 2), dice.randi_range(1, SIZE.y - 2))
		if tile_at(cell) != Tile.FLOOR or room.decor.has(cell):
			continue
		# 留出门廊、出生点与房间中心的空地
		if cell.y in [6, 7] and (cell.x <= 2 or cell.x >= SIZE.x - 3):
			continue
		if cell.x in [10, 11] and (cell.y <= 2 or cell.y >= SIZE.y - 3):
			continue
		if absi(cell.x - 10) <= 2 and absi(cell.y - 6) <= 1:
			continue
		room.decor.append(cell)

func neighbor_in(direction: Vector2i, room_index := -1) -> int:
	var room := rooms[index if room_index < 0 else room_index]
	for neighbor in room.links:
		if rooms[neighbor].cell == room.cell + direction:
			return neighbor
	return -1

func door_destination(position: Vector2) -> int:
	if not door_open:
		return -1
	var cell := cell_at(position)
	if tile_at(cell) != Tile.DOOR:
		return -1
	for direction in DIRECTIONS:
		if cell in _door_cells(direction):
			return neighbor_in(direction)
	return -1

func _door_cells(direction: Vector2i, room_index := -1) -> Array[Vector2i]:
	var which := index if room_index < 0 else room_index
	var room: Room = rooms[which] if not rooms.is_empty() else null
	var span := room.size if room != null else SIZE
	var middle := Vector2i((span.x - 1) / 2, span.y / 2)
	if span != SIZE:
		# 大房间的门不总在正中：沿墙错开一段，同样由种子决定
		var key := [which, direction]
		if not _doors.has(key):
			var rng := RandomNumberGenerator.new()
			rng.seed = hash([map_seed, depth, room.cell, direction, 97])
			_doors[key] = CavernLayout.door_shift(_plan_for(which), span, middle, direction, float(Data.theme_cavern(theme).get("door_shift", 0.0)), rng)
		middle += Vector2i(absi(direction.y), absi(direction.x)) * int(_doors[key])
	if direction.x != 0:
		var x := 0 if direction.x < 0 else span.x - 1
		return [Vector2i(x, middle.y), Vector2i(x, middle.y + 1)]
	var y := 0 if direction.y < 0 else span.y - 1
	return [Vector2i(middle.x, y), Vector2i(middle.x + 1, y)]

func door_bounds(direction: Vector2i, room_index := -1) -> Rect2:
	var cells := _door_cells(direction, room_index)
	var extent := (cells[1] - cells[0] + Vector2i.ONE) * TILE_SIZE
	return Rect2(ORIGIN + Vector2(cells[0] * TILE_SIZE), Vector2(extent))

func arrival_position(entry_side: Vector2i, exit_position: Vector2, radius: float) -> Vector2:
	var inward := Vector2(-entry_side)
	var across := inward.orthogonal()
	# 两间房的大小和门的位置可以不同：在这边的门里偏多少，进那边的门就偏多少
	var left := door_bounds(-entry_side).get_center()
	var doorway := door_bounds(entry_side, neighbor_in(-entry_side)).get_center()
	var lane := clampf((exit_position - left).dot(across),
		-TILE_SIZE + radius + 1.0, TILE_SIZE - radius - 1.0)
	return doorway + inward * (TILE_SIZE + 2.0) + across * lane

func _fill(rect: Rect2i, tile: int) -> void:
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			_set_tile(Vector2i(x, y), tile)

func _set_tile(cell: Vector2i, tile: int) -> void:
	tiles[cell.y * size.x + cell.x] = tile

func tile_at(cell: Vector2i) -> int:
	if not Rect2i(Vector2i.ZERO, size).has_point(cell):
		return Tile.WALL
	return tiles[cell.y * size.x + cell.x]

func cell_at(position: Vector2) -> Vector2i:
	return Vector2i(((position - ORIGIN) / TILE_SIZE).floor())

func solid(cell: Vector2i) -> bool:
	var tile := tile_at(cell)
	return tile == Tile.WALL or (tile == Tile.DOOR and not door_open)

func blocks_circle(position: Vector2, radius: float) -> bool:
	var extent := Vector2.ONE * radius
	var first := cell_at(position - extent)
	var last := cell_at(position + extent)
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var cell := Vector2i(x, y)
			if solid(cell):
				var corner := ORIGIN + Vector2(cell * TILE_SIZE)
				var nearest := position.clamp(corner, corner + Vector2.ONE * TILE_SIZE)
				if position.distance_squared_to(nearest) < radius * radius:
					return true
	return false

## 两点之间能不能直着走过去
func sight(from: Vector2, to: Vector2, radius: float) -> bool:
	var steps := maxi(1, ceili(from.distance_to(to) / 16.0))
	for i in range(1, steps):
		if blocks_circle(from.lerp(to, float(i) / steps), radius):
			return false
	return true

## 绕过岩壁走向 goal 的方向：沿步数递减的相邻格走，八向，不切墙角
func path_direction(from: Vector2, goal: Vector2) -> Vector2:
	var goal_cell := cell_at(goal)
	if goal_cell != _flow_goal or _flow_stamp != _tiles_stamp:
		_flood(goal_cell)
	var at := cell_at(from)
	var best := _steps_at(at)
	var target := goal_cell
	var found := false
	for y in range(-1, 2):
		for x in range(-1, 2):
			var step := Vector2i(x, y)
			var there := _steps_at(at + step)
			if there >= best or (x != 0 and y != 0 and (_steps_at(at + Vector2i(x, 0)) >= FAR or _steps_at(at + Vector2i(0, y)) >= FAR)):
				continue
			best = there
			target = at + step
			found = true
	if not found:
		return from.direction_to(goal)
	return from.direction_to(ORIGIN + (Vector2(target) + Vector2(0.5, 0.5)) * TILE_SIZE)

const FAR := 1 << 20

func _steps_at(cell: Vector2i) -> int:
	if cell.x < 0 or cell.y < 0 or cell.x >= size.x or cell.y >= size.y:
		return FAR
	return _flow[cell.y * size.x + cell.x]

func _flood(goal: Vector2i) -> void:
	_flow_goal = goal
	_flow_stamp = _tiles_stamp
	_flow.resize(size.x * size.y)
	_flow.fill(FAR)
	if not Rect2i(Vector2i.ZERO, size).has_point(goal):
		return
	var queue := PackedInt32Array([goal.y * size.x + goal.x])
	_flow[queue[0]] = 0
	var cursor := 0
	while cursor < queue.size():
		var k := queue[cursor]
		cursor += 1
		for direction: Vector2i in DIRECTIONS:
			var x := k % size.x + direction.x
			var y := k / size.x + direction.y
			if x < 0 or y < 0 or x >= size.x or y >= size.y:
				continue
			var n := y * size.x + x
			if tiles[n] == Tile.FLOOR and _flow[n] == FAR:
				_flow[n] = _flow[k] + 1
				queue.append(n)

func move_circle(position: Vector2, radius: float, motion: Vector2) -> Vector2:
	var steps := clampi(ceili((absf(motion.x) + absf(motion.y)) / 4.0), 1, 24)
	var step := motion / steps
	for i in steps:
		if not blocks_circle(position + Vector2(step.x, 0), radius):
			position.x += step.x
		if not blocks_circle(position + Vector2(0, step.y), radius):
			position.y += step.y
	return position
