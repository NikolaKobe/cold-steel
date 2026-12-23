extends Node
## 遮挡淡出：从镜头向主角身上几个点引线，被哪栋房子、哪棵树挡住，就把它整体平滑淡成半透明，离开后恢复。
## 影子始终保留；半透明时只画最外层表面，看不到屋内结构。

const ALPHA := 0.12                              ## 淡出后的不透明度
const FADE_OUT := 0.22                           ## 淡出用时（秒）
const FADE_IN := 0.40
const HOLD := 0.15                               ## 不再遮挡后等这么久才恢复，避免在边缘闪烁
## 主角身上的检测点（相对脚底，x 为屏幕左右）；左右两点稍宽，走到遮挡物后面之前就开始淡出
const PROBES := [Vector3(0, 0.35, 0), Vector3(0, 0.95, 0), Vector3(0, 1.55, 0), Vector3(-0.55, 0.95, 0), Vector3(0.55, 0.95, 0)]

var items: Array[Dictionary] = []
var _tri := {}                                   ## 网格 → 射线检测用的三角网
static var _shaders := {}                        ## 着色器变体跨场景保留：打完一局回城不用重新编译
var _ghosts := {}                                ## 原材质 → 半透明材质链


func add_mesh(mi: MeshInstance3D) -> void:
	if not _tri.has(mi.mesh):
		_tri[mi.mesh] = mi.mesh.generate_triangle_mesh()
	items.append({"mesh": mi, "box": mi.transform * mi.mesh.get_aabb(), "inv": mi.transform.affine_inverse(), "a": 1.0, "hold": 0.0, "on": false})


## 挂在建筑上的花草，跟着建筑一起淡
func attach_cards(mi: MeshInstance3D, cards: Array) -> void:
	for it in items:
		if it.get("mesh") == mi:
			it.cards = cards


## cards: [[MultiMeshInstance3D, 序号, 面片宽高], ...]
func add_cards(cards: Array) -> void:
	var box := AABB()
	for i in cards.size():
		var o: Vector3 = cards[i][0].multimesh.get_instance_transform(cards[i][1]).origin
		var s: Vector2 = cards[i][2]
		var b := AABB(o - Vector3(s.x * 0.5, 0, 0.01), Vector3(s.x, s.y, 0.02))
		cards[i].append(b)
		box = b if i == 0 else box.merge(b)
	items.append({"cards": cards, "box": box, "a": 1.0, "hold": 0.0, "on": false})


## 进镇时把所有淡出材质缩成一个小点在镜头前画几帧，让着色器和渲染管线提前编译，免得第一次遮挡时卡顿
func warm(cam: Camera3D) -> void:
	var root := Node3D.new()
	root.position = Vector3(0, 0, -2)
	root.scale = Vector3.ONE * 0.0001
	cam.add_child(root)
	var done := {}
	for it in items:
		if it.has("mesh") and not done.has(it.mesh.mesh):
			var src: MeshInstance3D = it.mesh
			done[src.mesh] = true
			var mi := MeshInstance3D.new()
			mi.mesh = src.mesh
			for i in src.mesh.get_surface_count():
				mi.set_surface_override_material(i, _ghost(src.get_surface_override_material(i)))
			_warm_add(root, mi)
		for c: Array in it.get("cards", []):
			if done.has(c[0]):
				continue
			done[c[0]] = true
			var mm := _card_multimesh(c[0], [c[1]])
			mm.set_instance_transform(0, Transform3D.IDENTITY)
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			mmi.material_override = _ghost(c[0].material_override)
			_warm_add(root, mmi)
	for i in 3:
		await RenderingServer.frame_post_draw
	root.queue_free()


func _warm_add(root: Node3D, n: GeometryInstance3D) -> void:
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(n)
	n.set_instance_shader_parameter("ghost", ALPHA)


func update(dt: float, cam: Camera3D, hero: Vector3) -> void:
	var from := cam.global_position
	var sweep := AABB(from, Vector3.ZERO)          # 先用视线的包围盒粗筛，绝大多数物体到此为止
	for p: Vector3 in PROBES:
		sweep = sweep.expand(hero + p)
	for it in items:
		if sweep.intersects(it.box) and _blocks(it, from, hero):
			it.hold = HOLD
		elif not it.on:
			continue
		else:
			it.hold = maxf(0.0, it.hold - dt)
		var goal := ALPHA if it.hold > 0.0 else 1.0
		if it.a == goal and not it.on:
			continue
		it.a = move_toward(it.a, goal, dt * (1.0 - ALPHA) / (FADE_OUT if goal < it.a else FADE_IN))
		if it.a < 1.0 and not it.on:
			_start(it)
		elif it.a >= 1.0 and it.on:
			_stop(it)
		if it.on:
			for n: GeometryInstance3D in it.nodes:
				n.set_instance_shader_parameter("ghost", it.a)


func _blocks(it: Dictionary, from: Vector3, hero: Vector3) -> bool:
	for p: Vector3 in PROBES:
		var to := hero + p
		if not (it.box as AABB).intersects_segment(from, to):
			continue
		if it.has("mesh"):
			var inv: Transform3D = it.inv
			if not (_tri[it.mesh.mesh] as TriangleMesh).intersect_segment(inv * from, inv * to).is_empty():
				return true
		else:
			for c: Array in it.cards:
				var b: AABB = c[3]
				if b.position.z > to.z + 0.3:         # 面片四角是透明的，收窄一圈再判断
					var h := from.lerp(to, (from.z - b.position.z) / (from.z - to.z))
					if absf(h.x - b.get_center().x) < b.size.x * 0.4 and absf(h.y - b.get_center().y) < b.size.y * 0.42:
						return true
	return false


## 两点之间有没有房子等实体挡着（只看网格，不看树）
func blocked(from: Vector3, to: Vector3) -> bool:
	return items.any(func(it: Dictionary) -> bool:
		return it.has("mesh") and (it.box as AABB).intersects_segment(from, to) and not (_tri[it.mesh.mesh] as TriangleMesh).intersect_segment(it.inv * from, it.inv * to).is_empty())


func _start(it: Dictionary) -> void:
	it.on = true
	it.nodes = []
	if it.has("mesh"):
		var mi: MeshInstance3D = it.mesh
		var own := mi.has_node("Shadow")          # 自带影子简模的，影子本来就是分开的
		var sh := MeshInstance3D.new()            # 半透明物体不投影，其余的留一份只投影的
		sh.mesh = null if own else mi.mesh
		sh.transform = mi.transform
		sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		it.mats = []
		for i in mi.mesh.get_surface_count():
			var m: ShaderMaterial = mi.get_surface_override_material(i)
			it.mats.append(m)
			if not own:
				sh.set_surface_override_material(i, m)
			mi.set_surface_override_material(i, _ghost(m))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.get_parent().add_child(sh)
		it.shadow = sh
		it.nodes = [mi]
	if not it.has("cards"):
		return
	var by := {}
	for c: Array in it.cards:
		if not by.has(c[0]):
			by[c[0]] = []
		by[c[0]].append(c[1])
	for src: MultiMeshInstance3D in by:
		var mm := _card_multimesh(src, by[src])
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = _ghost(src.material_override)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		src.get_parent().add_child(mi)
		it.nodes.append(mi)
	_hide_cards(it, true)


func _card_multimesh(src: MultiMeshInstance3D, ids: Array) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.use_colors = true
	mm.mesh = src.multimesh.mesh
	mm.instance_count = ids.size()
	for i in ids.size():
		mm.set_instance_transform(i, src.multimesh.get_instance_transform(ids[i]))
		mm.set_instance_custom_data(i, src.multimesh.get_instance_custom_data(ids[i]))
		mm.set_instance_color(i, src.multimesh.get_instance_color(ids[i]))
	return mm


func _stop(it: Dictionary) -> void:
	it.on = false
	if it.has("mesh"):
		var mi: MeshInstance3D = it.mesh
		for i in it.mats.size():
			mi.set_surface_override_material(i, it.mats[i])
		if not mi.has_node("Shadow"):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		it.shadow.queue_free()
	if it.has("cards"):
		_hide_cards(it, false)
		for n: Node in it.nodes:
			if n is MultiMeshInstance3D:
				n.queue_free()
	it.nodes = []


## 实例色 alpha 取负：原面片只剩影子
func _hide_cards(it: Dictionary, hide: bool) -> void:
	for c: Array in it.cards:
		var mm: MultiMesh = c[0].multimesh
		var col := mm.get_instance_color(c[1])
		col.a = -absf(col.a) if hide else absf(col.a)
		mm.set_instance_color(c[1], col)


## 改材质参数；已经生成的半透明副本一起改
func set_param(m: ShaderMaterial, param: StringName, value: Variant) -> void:
	m.set_shader_parameter(param, value)
	var g: ShaderMaterial = _ghosts.get(m)
	while g != null:
		g.set_shader_parameter(param, value)
		g = g.next_pass


func _ghost(m: ShaderMaterial) -> ShaderMaterial:
	if _ghosts.has(m):
		return _ghosts[m]
	var chain: ShaderMaterial = null
	for pass_def: Array in [["GHOST_FOCUS", 2], ["GHOST_COLOR", -2], ["GHOST_DEPTH", -3]]:
		var g := ShaderMaterial.new()
		g.shader = _variant(m.shader, pass_def[0])
		for u: Dictionary in m.shader.get_shader_uniform_list():
			var v: Variant = m.get_shader_parameter(u.name)
			if v != null:
				g.set_shader_parameter(u.name, v)
		g.render_priority = pass_def[1]
		g.next_pass = chain
		chain = g
	_ghosts[m] = chain
	return chain


func _variant(s: Shader, def: String) -> Shader:
	var key := [s, def]
	if not _shaders.has(key):
		var v := Shader.new()
		v.code = s.code.replace("shader_type spatial;", "shader_type spatial;\n#define %s" % def)
		_shaders[key] = v
	return _shaders[key]
