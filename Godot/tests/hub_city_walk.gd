extends SceneTree
## 主城灰盒行走自检：用真实碰撞体探测可走网格（射线取地面高度 + 胶囊体净空），A* 求路，
## 再让 CharacterBody3D 依次实际走到 hub_city.json 的全部交互点。高台只能经台阶上下。
## 用法：Godot_v4.8-stable_win64_console.exe --headless --path Godot --script res://tests/hub_city_walk.gd

const HubCity = preload("res://hub_city.tscn")
const CELL := 0.5
const MAX_STEP := 0.4        ## 相邻格允许的高度差：台阶斜坡每格约 0.25 米，高台边缘 1.2 米
const ARRIVE := 0.6
const TIMEOUT_FRAMES := 60 * 25

var hub: Node3D
var space: PhysicsDirectSpaceState3D
var origin := Vector2.ZERO
var cols := 0
var rows := 0
var height := PackedFloat32Array()
var walkable := PackedByteArray()


func _initialize() -> void:
	call_deferred("_run")


func _cell_center(i: int, j: int) -> Vector2:
	return origin + Vector2((i + 0.5) * CELL, (j + 0.5) * CELL)


func _cell_of(p: Vector2) -> Vector2i:
	return Vector2i(clampi(int((p.x - origin.x) / CELL), 0, cols - 1), clampi(int((p.y - origin.y) / CELL), 0, rows - 1))


func _probe_grid() -> void:
	var wb: Rect2 = hub.layout.walk_bounds
	origin = wb.position
	cols = int(ceil(wb.size.x / CELL))
	rows = int(ceil(wb.size.y / CELL))
	height.resize(cols * rows)
	walkable.resize(cols * rows)
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.7
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = capsule
	q.exclude = [hub.player.get_rid()]
	for j in rows:
		for i in cols:
			var c := _cell_center(i, j)
			var ray := PhysicsRayQueryParameters3D.create(Vector3(c.x, 30, c.y), Vector3(c.x, -1, c.y))
			ray.exclude = [hub.player.get_rid()]
			var hit := space.intersect_ray(ray)
			var idx := j * cols + i
			if hit.is_empty():
				walkable[idx] = 0
				continue
			var h: float = hit.position.y
			height[idx] = h
			# 胶囊底部离地 0.12 米检查净空：坡面上也不会误判碰到地面
			q.transform = Transform3D(Basis(), Vector3(c.x, h + 0.85 + 0.12, c.y))
			walkable[idx] = 1 if space.intersect_shape(q, 1).is_empty() else 0


func _astar(from: Vector2i, to: Vector2i) -> Array[Vector2]:
	var astar := AStar2D.new()
	for j in rows:
		for i in cols:
			if walkable[j * cols + i]:
				astar.add_point(j * cols + i, Vector2(i, j))
	for j in rows:
		for i in cols:
			var a := j * cols + i
			if not walkable[a]:
				continue
			for d in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(-1, 1)]:
				var ni: int = i + d.x
				var nj: int = j + d.y
				if ni < 0 or nj < 0 or ni >= cols or nj >= rows:
					continue
				var b := nj * cols + ni
				if not walkable[b] or absf(height[a] - height[b]) > MAX_STEP:
					continue
				# 斜向移动要求两侧正交格也可走，避免擦角
				if d.x != 0 and d.y != 0 and not (walkable[j * cols + ni] and walkable[nj * cols + i]):
					continue
				astar.connect_points(a, b)
	var path: Array[Vector2] = []
	var a_id := from.y * cols + from.x
	var b_id := to.y * cols + to.x
	if not astar.has_point(a_id) or not astar.has_point(b_id):
		return path
	for p in astar.get_point_path(a_id, b_id):
		path.append(_cell_center(int(p.x), int(p.y)))
	return path


func _walk(path: Array[Vector2], target: Vector2) -> bool:
	path.append(target)
	var k := 0
	for f in TIMEOUT_FRAMES:
		var pp: Vector3 = hub.player.position
		var here := Vector2(pp.x, pp.z)
		while k < path.size() - 1 and here.distance_to(path[k]) < 0.35:
			k += 1
		if here.distance_to(target) <= ARRIVE:
			hub.drive = Vector2.ZERO
			return true
		hub.drive = (path[k] - here).normalized()
		await physics_frame
	hub.drive = Vector2.ZERO
	return false


func _run() -> void:
	Engine.max_fps = 0
	hub = HubCity.instantiate()
	root.add_child(hub)
	for i in 3:
		await physics_frame
	space = hub.get_world_3d().direct_space_state
	_probe_grid()
	var ok := true
	var total := 0
	for p: Dictionary in hub.layout.points:
		var pp: Vector3 = hub.player.position
		var start := _cell_of(Vector2(pp.x, pp.z))
		var goal_pos: Vector2 = p.pos
		var goal := _cell_of(goal_pos)
		var path := _astar(start, goal)
		var reached := false
		if not path.is_empty():
			reached = await _walk(path, goal_pos)
		var end: Vector3 = hub.player.position
		total += path.size()
		print("%-6s tab=%2d path_cells=%3d reached=%s at=(%.2f, %.2f, %.2f)" % [p.id, p.tab, path.size(), reached, end.x, end.y, end.z])
		ok = ok and reached
	var n := 0
	for w in walkable:
		n += w
	print("grid=%dx%d walkable=%d path_total=%d" % [cols, rows, n, total])
	print(("PASS" if ok else "FAIL") + " hub_city_walk")
	quit(0 if ok else 1)
