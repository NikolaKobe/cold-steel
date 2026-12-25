extends RefCounted
## 蛛巢深渊的房间格局：同一个种子、层数、房间坐标永远得到同一间房。
## 只算格子和摆放，不碰节点；碰撞由 dungeon.gd 用，画面由 cavern/cavern.gd 用。
## 参数在 data/dungeon.json 的 cavern 段。

const SHAPES := ["hall", "cavern", "cross", "hourglass", "bend"]
const DIRECTIONS := [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]
const TRIES := 24

class Layout:
	var size := Vector2i.ZERO
	var shape := ""
	var floor_mask := PackedByteArray()          ## 1 = 洞窟地面（含门），0 = 岩石
	var floor_cells := 0
	var obstacles: Array[Dictionary] = []        ## 挡路的摆件：{kind, area}
	var egg_spots: Array[Rect2i] = []            ## 大卵可用的 2×2 位置
	var decor: Array[Dictionary] = []            ## 不挡路的摆件：{kind, pos（格）, flip, scale}
	var slabs: Array[Vector3] = []               ## 残留的神殿石板：格坐标圆心和半径
	var gardens: Array[Vector3] = []             ## 苔藓花圃：格坐标圆心和半径，长满矮草和菌菇
	var pools: Array[Vector3] = []               ## 浅水洼：格坐标圆心和半径

	func open(cell: Vector2i) -> bool:
		return cell.x >= 0 and cell.y >= 0 and cell.x < size.x and cell.y < size.y \
			and floor_mask[cell.y * size.x + cell.x] == 1

	func open_rect(rect: Rect2i) -> bool:
		for y in range(rect.position.y, rect.end.y):
			for x in range(rect.position.x, rect.end.x):
				if not open(Vector2i(x, y)):
					return false
		return true


## doors: 方向 → 该侧门的两格；role: fight / boss / small
static func roll_size(rng: RandomNumberGenerator, spec: Dictionary) -> Vector2i:
	return Vector2i(rng.randi_range(int(spec.width[0]), int(spec.width[1])),
		rng.randi_range(int(spec.height[0]), int(spec.height[1])))


static func build(size: Vector2i, doors: Dictionary, spec: Dictionary, theme_props: Dictionary, seed_value: int) -> Layout:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var best: Layout = null
	var best_miss := INF
	for i in TRIES:
		var layout := _carve(size, doors, maxi(0, rng.randi_range(int(spec.mounds[0]), int(spec.mounds[1])) - i / 6), rng)
		var miss := maxf(float(spec.floor[0]) - layout.floor_cells, layout.floor_cells - float(spec.floor[1]))
		if spec.get("roomy", false):                 # Boss 块头大：岩丘和墙之间不能只剩窄缝
			miss += maxf(0.0, 0.62 - _roomy_share(layout)) * 1000.0
		if miss < best_miss:
			best = layout
			best_miss = miss
		if miss <= 0.0:
			break
	_furnish(best, doors, spec, theme_props, rng)
	return best


## 5×5 都空着的地方连成一片，占地面的几成
static func _roomy_share(layout: Layout) -> float:
	var middle := Vector2i(layout.size / 2)
	var seen := {middle: true}
	var queue: Array[Vector2i] = [middle]
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_back()
		for step: Vector2i in DIRECTIONS:
			var next := cell + step
			if not seen.has(next) and layout.open_rect(Rect2i(next - Vector2i(2, 2), Vector2i(5, 5))):
				seen[next] = true
				queue.append(next)
	return float(seen.size()) / layout.floor_cells


## 房间中部的岩丘：把大空地分成几块，能绕着打；四周留 2 格通路
static func _raise_mounds(mask: PackedByteArray, size: Vector2i, keep: Dictionary, count: int, rng: RandomNumberGenerator) -> void:
	for i in count:
		for attempt in 40:
			var r := Vector2(rng.randf_range(1.4, 2.9), rng.randf_range(1.2, 1.9))
			var at := Vector2(rng.randf_range(5.0, size.x - 5.0), rng.randf_range(5.0, size.y - 5.0))
			var tilt := rng.randf_range(-0.5, 0.5)
			var rock: Array[int] = []
			var fits := true
			for y in range(int(at.y - r.y) - 3, int(at.y + r.y) + 4):
				for x in range(int(at.x - r.x) - 3, int(at.x + r.x) + 4):
					var d := Vector2(x + 0.5, y + 0.5) - at
					d.y -= d.x * tilt * 0.5
					var inside := (d / r).length() < 1.0
					var near := (d / (r + Vector2(2.4, 2.4))).length() < 1.0
					if not near:
						continue
					var cell := Vector2i(x, y)
					if x < 1 or y < 1 or x >= size.x - 1 or y >= size.y - 1 or mask[y * size.x + x] == 0 or (inside and keep.has(cell)):
						fits = false
					elif inside:
						rock.append(y * size.x + x)
			if fits and rock.size() >= 4:
				for k in rock:
					mask[k] = 0
				break


static func _carve(size: Vector2i, doors: Dictionary, mounds: int, rng: RandomNumberGenerator) -> Layout:
	var layout := Layout.new()
	layout.size = size
	layout.shape = SHAPES[rng.randi_range(0, SHAPES.size() - 1)]
	layout.floor_mask.resize(size.x * size.y)
	var noise := FastNoiseLite.new()
	noise.seed = rng.randi()
	noise.frequency = 0.16
	var half := Vector2(size) * 0.5
	var side := 1.0 if rng.randf() < 0.5 else -1.0
	var lift := 1.0 if rng.randf() < 0.5 else -1.0
	var mask := layout.floor_mask
	for y in range(2, size.y - 2):
		for x in range(2, size.x - 2):
			var p := (Vector2(x + 0.5, y + 0.5) - half) / (half - Vector2(1.5, 1.5))
			var a := p.abs()
			var d := 0.0                                # < 1 为地面
			match layout.shape:
				"hall": d = maxf(maxf(a.x, a.y), (a.x + a.y) * 0.62)
				"cavern": d = pow(pow(a.x, 2.8) + pow(a.y, 2.8), 1.0 / 2.8)
				"cross": d = minf(maxf(a.x, a.y * 1.55), maxf(a.x * 1.75, a.y))
				"hourglass": d = maxf(a.x, a.y / (0.62 + 0.38 * smoothstep(0.05, 0.55, a.x)))
				"bend": d = maxf(maxf(a.x, a.y), 0.55 + minf(p.x * side, p.y * lift) * 1.25)
			if d + noise.get_noise_2d(x, y) * 0.30 < 1.0:
				mask[y * size.x + x] = 1
	# 必须留空的地方：房间中心（宝箱、货摊、休整点）和每扇门通往中心的路
	var keep := {}
	var middle := Vector2i(size / 2)
	for y in range(-3, 4):
		for x in range(-4, 5):
			if absf(x) / 4.6 + absf(y) / 3.6 < 1.5:
				keep[middle + Vector2i(x, y)] = true
	for direction: Vector2i in doors:
		_corridor(keep, doors[direction], direction, middle)
	for i in 2:
		for cell: Vector2i in keep:
			mask[cell.y * size.x + cell.x] = 1
		mask = _smooth(mask, size)
	for cell: Vector2i in keep:
		mask[cell.y * size.x + cell.x] = 1
	_raise_mounds(mask, size, keep, mounds, rng)
	layout.floor_mask = _connected(mask, size, middle)
	layout.floor_cells = layout.floor_mask.count(1)
	return layout


## 门内 4 格宽的过道：先直着进来，再折向中心
static func _corridor(keep: Dictionary, cells: Array, direction: Vector2i, middle: Vector2i) -> void:
	var inward := -direction
	var across := Vector2i(absi(inward.y), absi(inward.x))
	for cell: Vector2i in cells:
		keep[cell] = true
	var at: Vector2i = cells[0] + inward
	var goal := middle
	var straight := absi((goal - at).x * inward.x + (goal - at).y * inward.y)
	for i in straight + 1:
		for lane in range(-1, 3):
			keep[at + inward * i + across * lane] = true
	var turn: Vector2i = at + inward * straight
	var gap := (goal - turn).x * across.x + (goal - turn).y * across.y
	for i in absi(gap) + 1:
		for lane in range(-1, 3):
			keep[turn + across * (i * signi(gap)) + inward * -absi(lane)] = true


static func _smooth(mask: PackedByteArray, size: Vector2i) -> PackedByteArray:
	var out := mask.duplicate()
	for y in range(1, size.y - 1):
		for x in range(1, size.x - 1):
			var k := y * size.x + x
			var near := mask[k - 1] + mask[k + 1] + mask[k - size.x] + mask[k + size.x] \
				+ mask[k - size.x - 1] + mask[k - size.x + 1] + mask[k + size.x - 1] + mask[k + size.x + 1]
			if x < 2 or y < 2 or x >= size.x - 2 or y >= size.y - 2:
				continue
			out[k] = 1 if near >= 5 else (0 if near <= 3 else mask[k])
	return out


static func _connected(mask: PackedByteArray, size: Vector2i, from: Vector2i) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(mask.size())
	var queue: Array[int] = [from.y * size.x + from.x]
	out[queue[0]] = 1
	var cursor := 0
	while cursor < queue.size():
		var k := queue[cursor]
		cursor += 1
		var x := k % size.x
		for step: int in [-1, 1, -size.x, size.x]:
			var n := k + step
			if n < 0 or n >= mask.size() or (step == -1 and x == 0) or (step == 1 and x == size.x - 1):
				continue
			if mask[n] == 1 and out[n] == 0:
				out[n] = 1
				queue.append(n)
	return out


# ---------------------------------------------------------------- 摆放

static func _furnish(layout: Layout, doors: Dictionary, spec: Dictionary, props: Dictionary, rng: RandomNumberGenerator) -> void:
	var size := layout.size
	var middle := Vector2i(size / 2)
	var lanes := {}                               # 过道和中心不放挡路的东西
	for direction: Vector2i in doors:
		_corridor(lanes, doors[direction], direction, middle)
	var used := {}
	# 门两侧各一座火盆：照亮出口，远处也能看见门在哪
	for direction: Vector2i in doors:
		var cells: Array = doors[direction]
		var across := Vector2i(absi(direction.y), absi(direction.x))
		for cell: Vector2i in [cells[0] - across - direction, cells[1] + across - direction]:
			if layout.open(cell):
				layout.obstacles.append({"kind": "brazier", "area": Rect2i(cell, Vector2i.ONE)})
				used[cell] = true
	var per := float(layout.floor_cells)
	var clear := Vector2(float(spec.clear[0]), float(spec.clear[1]))
	# 大卵的位置和石柱、石笋、裹尸茧：彼此和墙之间至少留 2 格，最大的怪也过得去
	for i in roundi(per / float(spec.cells_per_egg_spot)):
		var area := _find_spot(layout, Vector2i(2, 2), used, lanes, clear, rng)
		if area.size.x > 0:
			layout.egg_spots.append(area)
	var solids: Dictionary = props.solid
	var seen := {}
	for i in roundi(per / float(spec.cells_per_solid)):
		var kind := _pick(solids, rng, seen)
		var foot: Array = solids[kind].size
		var area := _find_spot(layout, Vector2i(int(foot[0]), int(foot[1])), used, lanes, clear, rng)
		if area.size.x > 0:
			layout.obstacles.append({"kind": kind, "area": area})
	for i in rng.randi_range(int(spec.pools[0]), int(spec.pools[1])):
		var cell := _random_floor(layout, rng)
		var wide := rng.randf_range(1.4, 2.7)
		var dry := (Vector2(cell - middle) / clear).length() > 1.0
		for other: Vector2i in used:                  # 卵、石柱、火盆不泡在水里
			dry = dry and Vector2(other - cell).length() > wide + 0.9
		if dry:
			layout.pools.append(Vector3(cell.x + 0.5, cell.y + 0.5, wide))
	for direction: Vector2i in doors:              # 门里一段石板路，场中再剩几块
		var gate: Array = doors[direction]
		var inside := (Vector2(gate[0]) + Vector2(gate[1])) * 0.5 + Vector2(0.5, 0.5) - Vector2(direction) * 1.0
		layout.slabs.append(Vector3(inside.x, inside.y, 3.2))
	for i in 2:
		var cell := _random_floor(layout, rng)
		layout.slabs.append(Vector3(cell.x, cell.y, rng.randf_range(1.8, 3.0)))
	for i in rng.randi_range(int(spec.gardens[0]), int(spec.gardens[1])):
		var cell := _random_floor(layout, rng)
		var wide := rng.randf_range(1.5, 2.6)
		if (Vector2(cell - middle) / clear).length() > 1.0:
			layout.gardens.append(Vector3(cell.x + 0.5, cell.y + 0.5, wide))
	for pool in layout.pools:                      # 水边总是绿的
		layout.gardens.append(Vector3(pool.x, pool.y, pool.z + 1.3))
	_decorate(layout, spec, props, used, lanes, clear, rng)


static func _find_spot(layout: Layout, foot: Vector2i, used: Dictionary, lanes: Dictionary, clear: Vector2,
		rng: RandomNumberGenerator) -> Rect2i:
	var middle := Vector2(layout.size) * 0.5
	for attempt in 60:
		var at := Vector2i(rng.randi_range(3, layout.size.x - 3 - foot.x), rng.randi_range(3, layout.size.y - 3 - foot.y))
		var area := Rect2i(at, foot)
		if ((Vector2(at) + Vector2(foot) * 0.5 - middle) / clear).length() < 1.0:
			continue
		if not layout.open_rect(area.grow(2)):
			continue
		var free := true
		for y in range(at.y - 2, at.y + foot.y + 2):
			for x in range(at.x - 2, at.x + foot.x + 2):
				var cell := Vector2i(x, y)
				if used.has(cell) or (area.has_point(cell) and lanes.has(cell)):
					free = false
		if not free:
			continue
		for y in range(at.y, at.y + foot.y):
			for x in range(at.x, at.x + foot.x):
				used[Vector2i(x, y)] = true
		return area
	return Rect2i()


static func _decorate(layout: Layout, spec: Dictionary, props: Dictionary, used: Dictionary, lanes: Dictionary,
		clear: Vector2, rng: RandomNumberGenerator) -> void:
	var middle := Vector2(layout.size) * 0.5
	var taken: Array[Vector2] = []
	var seen := {}
	# 蛛丝铺在卵和茧的脚下，尸骨散在旁边：这里是母蛛存粮的地方
	for spot in layout.egg_spots:
		_add(layout, taken, "web_floor", Vector2(spot.position) + Vector2(1.0, 1.1), rng, 0.0)
	for ob in layout.obstacles.duplicate():
		if ob.kind in ["cocoon", "column"]:
			var at := Vector2(ob.area.position) + Vector2(ob.area.size) * 0.5
			_add(layout, taken, "web_floor", at + Vector2(0, 0.3), rng, 0.0)
			if ob.kind == "cocoon":
				_scatter_near(layout, taken, "bones", at, used, rng)
	# 每件大东西脚边散几样小的，成组才像有人来过、有东西住着
	var foot: Dictionary = props.foot
	for ob in layout.obstacles.duplicate():
		if ob.kind == "brazier":
			continue
		var area := Rect2(ob.area)
		for i in rng.randi_range(2, 4):
			var side := Vector2.from_angle(rng.randf_range(-0.3, PI + 0.3))
			var at := area.get_center() + side * (area.size * 0.5 + Vector2(0.45, 0.25))
			if layout.open(Vector2i(at)) and not used.has(Vector2i(at)):
				_add(layout, taken, _pick(foot, rng, seen), at, rng, 0.55)
	# 花圃：密密一片矮草、蕨和菌菇
	var garden: Dictionary = props.garden
	for g in layout.gardens:
		for i in roundi(g.z * g.z * float(spec.garden_density)):
			var at := Vector2(g.x, g.y) + Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * g.z * 0.92
			if layout.open(Vector2i(at)) and not used.has(Vector2i(at)):
				_add(layout, taken, _pick(garden, rng, {}), at, rng, 0.42)
	# 靠墙：蛛网挂在墙角和北墙上，蕨、碎石、树根、蘑菇贴着墙根
	var edge: Dictionary = props.edge
	var hang: Dictionary = props.wall
	for y in range(1, layout.size.y - 1):
		for x in range(1, layout.size.x - 1):
			var cell := Vector2i(x, y)
			if not layout.open(cell) or used.has(cell):
				continue
			var north := not layout.open(cell + Vector2i.UP)
			var west := not layout.open(cell + Vector2i.LEFT)
			var east := not layout.open(cell + Vector2i.RIGHT)
			var south := not layout.open(cell + Vector2i.DOWN)
			if not (north or west or east or south):
				continue
			var at := Vector2(cell) + Vector2(0.5, 0.5)
			var tall := north                       # 挂网要有够高的岩壁；中间的矮岩丘不挂
			for i in range(2, 5):
				tall = tall and not layout.open(cell + Vector2i.UP * i)
			if tall and (west or east) and rng.randf() < float(spec.corner_webs):
				_add(layout, taken, "web_corner", Vector2(cell) + Vector2(0.0 if west else 1.0, 0.0), rng, 1.6, east and not west)
			elif tall and not lanes.has(cell) and rng.randf() < float(spec.wall_webs):
				_add(layout, taken, _pick(hang, rng, seen), Vector2(at.x, cell.y), rng, 2.6)
			if lanes.has(cell):
				continue
			if rng.randf() < float(spec.edge_density):
				var push := Vector2(float(west) - float(east), float(north) - float(south)) * -0.22
				_add(layout, taken, _pick(edge, rng, seen), at + push, rng, 0.9)
	# 空地：每隔一段放一件矮的，不挡路，免得大房间中间发空
	var ground: Dictionary = props.ground
	for i in roundi(layout.floor_cells / float(spec.cells_per_ground)):
		var cell := _random_floor(layout, rng)
		var at := Vector2(cell) + Vector2(rng.randf_range(0.25, 0.75), rng.randf_range(0.25, 0.75))
		if used.has(cell) or ((at - middle) / (clear * 0.75)).length() < 1.0:
			continue
		_add(layout, taken, _pick(ground, rng, seen), at, rng, 1.8)
	for pool in layout.pools:
		for i in 2:
			var at := Vector2(pool.x, pool.y) + Vector2.from_angle(rng.randf_range(PI, TAU)) * (pool.z + 0.3)
			if layout.open(Vector2i(at)) and not used.has(Vector2i(at)):
				_add(layout, taken, "mushroom", at, rng, 1.0)
	# 房间用途
	for item: Array in spec.get("center", []):
		var at := middle + Vector2(float(item[1]), float(item[2]))
		if layout.open(Vector2i(at)):
			layout.decor.append({"kind": str(item[0]), "pos": at, "flip": float(item[1]) > 0.0, "scale": 1.0})


static func _scatter_near(layout: Layout, taken: Array[Vector2], kind: String, at: Vector2, used: Dictionary,
		rng: RandomNumberGenerator) -> void:
	for attempt in 6:
		var p := at + Vector2.from_angle(rng.randf_range(0.0, PI)) * rng.randf_range(1.2, 1.9)
		if layout.open(Vector2i(p)) and not used.has(Vector2i(p)):
			_add(layout, taken, kind, p, rng, 0.8)
			return


static func _add(layout: Layout, taken: Array[Vector2], kind: String, at: Vector2, rng: RandomNumberGenerator,
		gap: float, flip: Variant = null) -> void:
	if gap > 0.0:
		for other in taken:
			if other.distance_to(at) < gap:
				return
		taken.append(at)
	if kind != "mushroom" and kind.begins_with("web") == false or kind == "web_floor":
		for pool in layout.pools:
			if at.distance_to(Vector2(pool.x, pool.y)) < pool.z + 0.5:
				return
	layout.decor.append({"kind": kind, "pos": at, "flip": rng.randf() < 0.5 if flip == null else bool(flip),
		"scale": rng.randf_range(0.85, 1.15)})


static func _random_floor(layout: Layout, rng: RandomNumberGenerator) -> Vector2i:
	for i in 200:
		var cell := Vector2i(rng.randi_range(2, layout.size.x - 3), rng.randi_range(2, layout.size.y - 3))
		if layout.open(cell):
			return cell
	return Vector2i(layout.size / 2)


## 按 weight 抽一种；seen 记着这间房里每种已抽中几次，抽得越多越不容易再中
static func _pick(table: Dictionary, rng: RandomNumberGenerator, seen: Dictionary) -> String:
	var total := 0.0
	for kind: String in table:
		total += float(table[kind].weight) / (1.0 + int(seen.get(kind, 0)))
	var roll := rng.randf() * total
	var picked: String = table.keys().back()
	for kind: String in table:
		roll -= float(table[kind].weight) / (1.0 + int(seen.get(kind, 0)))
		if roll <= 0.0:
			picked = kind
			break
	seen[picked] = int(seen.get(picked, 0)) + 1
	return picked
