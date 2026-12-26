extends RefCounted

const Data = preload("res://data_registry.gd")
const CavernLayout = preload("res://cavern_layout.gd")

enum Kind { START, FIGHT, TREASURE, SHOP, BOSS, REST, EVENT }
enum Tile { FLOOR, WALL, DOOR }

const SIZE := Vector2i(21, 12)          ## 单屏房间的格数；大房间看 Room.size
const TILE_SIZE := 38
const ORIGIN := Vector2(81, 72)
const CENTER := Vector2(480, 300)
const START := Vector2(480, 354.72)
const DIRECTIONS := [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]
const INTRO_THEME := 1
const BLOODSTONE_THEME := 0
const BLOODSTONE_FLOORS := 3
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
# 区域固定推进顺序（不再随机洗牌）：蛛巢深渊 → 血石地窟(3层) → 枯骨祭坛 → 熔铁铸庭 → 丝网回廊 → 无冠王庭 → 残刃之底
const CANONICAL_THEMES: Array[int] = [1, 0, 2, 3, 4, 5, 6]
var theme_order: Array[int] = [1, 0, 0, 0, 2, 3, 4, 5, 6]
var forced_start_theme := -1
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
	map_seed = int(str(data.get("map_seed", "0")))
	theme_order.clear()
	var order_raw = data.get("theme_order", [])
	if typeof(order_raw) == TYPE_ARRAY and not order_raw.is_empty():
		for t in order_raw:
			theme_order.append(int(t))
	else:
		theme_order.assign([1, 0, 0, 0, 2, 3, 4, 5, 6])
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
	return maxi(theme_order.size(), BLOODSTONE_FLOORS - 1 + Data.theme_count())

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

func has_boss() -> bool:
	if theme_at(depth) == BLOODSTONE_THEME and depth + 1 < floor_count() and theme_at(depth + 1) == BLOODSTONE_THEME:
		return false
	return true

func generate(floor_index: int, rng: RandomNumberGenerator, allow_event := true) -> void:
	depth = floor_index
	if depth == 0:
		_roll_themes(rng)
	map_seed = rng.seed
	theme = theme_at(depth)
	rooms.clear()
	_layouts.clear()
	_doors.clear()
	_plans.clear()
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
	if depth >= 1:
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

## 大房间的尺寸只由种子、层数和房间坐标决定，不动用战斗随机数
func _size_rooms() -> void:
	var cavern := Data.theme_cavern(theme)
	if cavern.is_empty():
		return
	for i in rooms.size():
		var room := rooms[i]
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([map_seed, depth, room.cell, 311])
		room.size = CavernLayout.roll_size(rng, cavern.rooms[_room_role(room)], cavern.shapes[_plan_for(i).shape].grow)

## 外形像发牌一样分给各房间，一层里用完一轮才会重复；Boss 房先挑，只要够它施展的
func _plan_for(room_index: int) -> CavernLayout.Plan:
	if _plans.is_empty():
		var shapes: Dictionary = Data.theme_cavern(theme).shapes
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([map_seed, depth, 613])
		var deck: Array[String] = []
		var order := range(rooms.size())
		order.sort_custom(func(a: int, b: int) -> bool: return rooms[a].kind == Kind.BOSS and rooms[b].kind != Kind.BOSS or (rooms[a].kind == Kind.BOSS) == (rooms[b].kind == Kind.BOSS) and a < b)
		for i: int in order:
			if deck.is_empty():
				deck.assign(CavernLayout.SHAPES)
				for k in range(deck.size() - 1, 0, -1):
					var j := rng.randi_range(0, k)
					var swap := deck[k]
					deck[k] = deck[j]
					deck[j] = swap
			var pick := 0
			while rooms[i].kind == Kind.BOSS and pick < deck.size() - 1 and not shapes[deck[pick]].get("boss", false):
				pick += 1
			_plans[i] = CavernLayout.make_plan(deck.pop_at(pick), hash([map_seed, depth, rooms[i].cell, 619]))
	return _plans[room_index]

func _room_role(room: Room) -> String:
	match room.kind:
		Kind.BOSS: return "boss"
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
		spec.center = cavern.center.get(use, [])
		var plan := _plan_for(room_index)
		spec.merge(cavern.shapes[plan.shape], true)
		_layouts[room_index] = CavernLayout.build(plan, room.size, doors, spec, cavern.props, hash([map_seed, depth, room.cell, 733]))
	return _layouts[room_index]

## 房间中心（像素）；不给序号时为当前房间
func center(room_index := -1) -> Vector2:
	var cavern := _layout_for(index if room_index < 0 else room_index) if not rooms.is_empty() else null
	if cavern != null:
		return ORIGIN + cavern.heart * TILE_SIZE
	return ORIGIN + Vector2(size if room_index < 0 else rooms[room_index].size) * TILE_SIZE * 0.5

func start_position() -> Vector2:
	return center() + START - CENTER

func bounds() -> Rect2:
	return Rect2(ORIGIN, Vector2(size) * TILE_SIZE)

func _roll_themes(_rng: RandomNumberGenerator) -> void:
	# 区域地图采用固定顺序，不再随机洗牌；若玩家从主界面指定了起始区域，则从该区域起按固定顺序推进
	theme_order.clear()
	var start_pos := 0
	if forced_start_theme >= 0:
		var found := CANONICAL_THEMES.find(forced_start_theme)
		if found >= 0:
			start_pos = found
	for step in CANONICAL_THEMES.size():
		var t_idx: int = CANONICAL_THEMES[(start_pos + step) % CANONICAL_THEMES.size()]
		var repeat := BLOODSTONE_FLOORS if t_idx == BLOODSTONE_THEME else 1
		for _i in repeat:
			theme_order.append(t_idx)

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
		dice.seed = hash([map_seed, depth, room.cell, 517])
		var total := _egg_count(dice)
		# 大卵从四个固定位里挑，占 2×2 格；剩下的当小卵撒在空地上
		var spots: Array[Rect2i] = []
		if layout != null:
			spots.assign(layout.egg_spots)
			var extra: Array = Data.theme_cavern(theme).egg_extra
			total += dice.randi_range(int(extra[0]), int(extra[1]))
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
			if layout != null and (blocks_circle(pos, radius + 8.0) or _near_door(pos)):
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
