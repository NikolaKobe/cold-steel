extends RefCounted

enum Kind { START, FIGHT, TREASURE, SHOP, BOSS, REST }
enum Tile { FLOOR, WALL, DOOR }

const SIZE := Vector2i(21, 12)
const TILE_SIZE := 38
const ORIGIN := Vector2(81, 72)
const CENTER := Vector2(480, 300)
const START := Vector2(480, 354.72)
const DIRECTIONS := [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]
const THEMES := ["血石地窟", "蛛巢深渊", "枯骨祭坛", "熔铁铸庭", "丝网回廊", "无冠王庭", "残刃之底"]
const BLOODSTONE_SINGLE_COUNT := 6

class Obstacle:
	var area: Rect2i
	var variant: int

	func _init(footprint: Rect2i, art_variant: int) -> void:
		area = footprint
		variant = art_variant

class Room:
	var cell: Vector2i
	var kind: int
	var links: Array[int] = []
	var visited := false
	var cleared := false
	var spawned := false
	var pickups: Array[Dictionary] = []
	var obstacles: Array[Obstacle] = []

	func _init(location: Vector2i, room_kind: int) -> void:
		cell = location
		kind = room_kind

var rooms: Array[Room] = []
var tiles := PackedByteArray()
var index := 0
var depth := 0
var door_open := false

func generate(floor_index: int, rng: RandomNumberGenerator) -> void:
	depth = floor_index
	rooms.clear()
	var cell := Vector2i(2, 1)
	var occupied := {cell: 0}
	rooms.append(Room.new(cell, Kind.START))
	while rooms.size() < mini(9, 5 + depth):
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
	rooms[boss_index].kind = Kind.BOSS

	var pool: Array[int] = []
	for i in range(1, rooms.size()):
		if i != boss_index:
			pool.append(i)
	rooms[pool.pop_at(rng.randi_range(0, pool.size() - 1))].kind = Kind.TREASURE
	if depth >= 1:
		var shop := pool[rng.randi_range(0, pool.size() - 1)]
		rooms[shop].kind = Kind.SHOP
	if pool.size() >= 2:
		var rest := pool[rng.randi_range(0, pool.size() - 1)]
		if rooms[rest].kind == Kind.FIGHT:
			rooms[rest].kind = Kind.REST
	rooms[0].cleared = depth > 0
	if depth == 0:
		var layout_rng := RandomNumberGenerator.new()
		for room in rooms:
			layout_rng.seed = hash([rng.seed, room.cell])
			_place_bloodstone_obstacles(room, layout_rng)
	enter(0)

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

	match depth:
		0:
			for obstacle: Obstacle in rooms[index].obstacles:
				_fill(obstacle.area, Tile.WALL)
		1:
			_fill(Rect2i(5, 3, 2, 6), Tile.WALL)
			_fill(Rect2i(14, 3, 2, 6), Tile.WALL)
		2:
			_fill(Rect2i(9, 2, 2, 2), Tile.WALL)
			_fill(Rect2i(3, 5, 4, 2), Tile.WALL)
			_fill(Rect2i(15, 5, 3, 2), Tile.WALL)
		3:
			for x in [4, 15]:
				for y in [3, 7]:
					_fill(Rect2i(x, y, 2, 2), Tile.WALL)
		4:
			for i in 6:
				_set_tile(Vector2i(4 + i * 3, 3), Tile.WALL)
				_set_tile(Vector2i(4 + i * 3, 8), Tile.WALL)
		5:
			for x in [6, 13]:
				for y in [3, 8]:
					_fill(Rect2i(x, y, 2, 2), Tile.WALL)
		_:
			for y in range(1, 4):
				for x in range(1, 5 - y):
					for mirrored_x in [x, SIZE.x - 1 - x]:
						for mirrored_y in [y, SIZE.y - 1 - y]:
							_set_tile(Vector2i(mirrored_x, mirrored_y), Tile.WALL)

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
