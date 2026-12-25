extends RefCounted

const Data = preload("res://data_registry.gd")

enum Kind { START, FIGHT, TREASURE, SHOP, BOSS, REST, EVENT }
enum Tile { FLOOR, WALL, DOOR }

const SIZE := Vector2i(21, 12)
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

class Room:
	var cell: Vector2i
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
		}

	static func from_save_dict(data: Dictionary) -> Room:
		var c = data.get("cell", [0, 0])
		var cell_v := Vector2i(int(c[0]), int(c[1])) if typeof(c) == TYPE_ARRAY and c.size() == 2 else Vector2i.ZERO
		var room := Room.new(cell_v, int(data.get("kind", Kind.FIGHT)))
		var links_raw = data.get("links", [])
		if typeof(links_raw) == TYPE_ARRAY:
			for link in links_raw:
				room.links.append(int(link))
		room.visited = bool(data.get("visited", false))
		room.cleared = bool(data.get("cleared", false))
		room.spawned = bool(data.get("spawned", false))
		room.eggs_rolled = bool(data.get("eggs_rolled", false))
		room.variant = int(data.get("variant", 0))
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
	if tiles.size() != SIZE.x * SIZE.y:
		# 兼容异常缺失瓦片：按当前房间重算碰撞（保持已存障碍/卵状态）
		enter(index)
	return true

func floor_count() -> int:
	return maxi(theme_order.size(), BLOODSTONE_FLOORS - 1 + Data.theme_count())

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
	enter(0)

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
	rooms[index].visited = true
	door_open = rooms[index].cleared
	tiles.resize(SIZE.x * SIZE.y)
	tiles.fill(Tile.FLOOR)
	for y in SIZE.y:
		for x in SIZE.x:
			if x in [0, SIZE.x - 1] or y in [0, SIZE.y - 1]:
				_set_tile(Vector2i(x, y), Tile.WALL)

	for direction in DIRECTIONS:
		if neighbor_in(direction) >= 0:
			for cell in _door_cells(direction):
				_set_tile(cell, Tile.DOOR)

	var room := rooms[index]
	if theme == 1:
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
	_ensure_decor(room)

func _broken_egg_at(room: Room, area: Rect2i) -> bool:
	for egg: Egg in room.eggs:
		if egg.area == area and egg.broken:
			return true
	return false

func open_area(area: Rect2i) -> void:
	_fill(area, Tile.FLOOR)

func _ensure_eggs(room: Room) -> void:
	if theme != 1:
		return
	if not room.eggs_rolled:
		room.eggs_rolled = true
		var layout := RandomNumberGenerator.new()
		layout.seed = hash([map_seed, depth, room.cell, 517])
		var total := _egg_count(layout)
		# 大卵从四个固定位里挑，占 2×2 格；剩下的当小卵撒在空地上
		var spots: Array[Rect2i] = []
		for area: Rect2i in Data.theme_blockers(1):
			spots.append(area)
		for i in range(spots.size() - 1, 0, -1):
			var j := layout.randi_range(0, i)
			var swap: Rect2i = spots[i]
			spots[i] = spots[j]
			spots[j] = swap
		var big_count: int = ceili(float(total) * 0.5)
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
			var side := layout.randf_range(58.0, 104.0)
			var radius := side * 0.30
			var pos := Vector2(
				layout.randf_range(ORIGIN.x + 48.0, ORIGIN.x + SIZE.x * TILE_SIZE - 48.0),
				layout.randf_range(ORIGIN.y + 48.0, ORIGIN.y + SIZE.y * TILE_SIZE - 48.0))
			if pos.distance_to(CENTER) < 84.0 or pos.distance_to(START) < 84.0:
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
			egg.spin = layout.randf_range(-0.10, 0.10)
			room.eggs.append(egg)
			smalls += 1
	# 每次进房都按当前状态恢复碰撞，碎掉的卵不再挡路
	for egg: Egg in room.eggs:
		if egg.area.size.x > 0 and not egg.broken:
			_fill(egg.area, Tile.WALL)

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
	var layout := RandomNumberGenerator.new()
	layout.seed = hash([depth, room.cell, 913])
	var wanted := layout.randi_range(5, 8)
	var guard := 0
	while room.decor.size() < wanted and guard < 600:
		guard += 1
		var cell := Vector2i(layout.randi_range(1, SIZE.x - 2), layout.randi_range(1, SIZE.y - 2))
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

func neighbor_in(direction: Vector2i) -> int:
	var room := rooms[index]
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

func _door_cells(direction: Vector2i) -> Array[Vector2i]:
	if direction.x != 0:
		var x := 0 if direction.x < 0 else SIZE.x - 1
		return [Vector2i(x, 6), Vector2i(x, 7)]
	var y := 0 if direction.y < 0 else SIZE.y - 1
	return [Vector2i(10, y), Vector2i(11, y)]

func door_bounds(direction: Vector2i) -> Rect2:
	var cells := _door_cells(direction)
	var size := (cells[1] - cells[0] + Vector2i.ONE) * TILE_SIZE
	return Rect2(ORIGIN + Vector2(cells[0] * TILE_SIZE), Vector2(size))

func arrival_position(entry_side: Vector2i, exit_position: Vector2, radius: float) -> Vector2:
	var inward := Vector2(-entry_side)
	var across := inward.orthogonal()
	var doorway := door_bounds(entry_side)
	var center := doorway.get_center()
	var lane := clampf((exit_position - center).dot(across),
		-TILE_SIZE + radius + 1.0, TILE_SIZE - radius - 1.0)
	return center + inward * (TILE_SIZE + 2.0) + across * lane

func _fill(rect: Rect2i, tile: int) -> void:
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			_set_tile(Vector2i(x, y), tile)

func _set_tile(cell: Vector2i, tile: int) -> void:
	tiles[cell.y * SIZE.x + cell.x] = tile

func tile_at(cell: Vector2i) -> int:
	if not Rect2i(Vector2i.ZERO, SIZE).has_point(cell):
		return Tile.WALL
	return tiles[cell.y * SIZE.x + cell.x]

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

func move_circle(position: Vector2, radius: float, motion: Vector2) -> Vector2:
	var steps := clampi(ceili((absf(motion.x) + absf(motion.y)) / 4.0), 1, 24)
	var step := motion / steps
	for i in steps:
		if not blocks_circle(position + Vector2(step.x, 0), radius):
			position.x += step.x
		if not blocks_circle(position + Vector2(0, step.y), radius):
			position.y += step.y
	return position
