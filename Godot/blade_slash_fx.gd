extends Node2D
## 普攻刀光：剑柄 / 剑尖双骨骼插槽 → 每帧沿真实挥砍斜面挤出扇形拖尾
## - 不改动作速度：按原 30fps 挥砍动画逐帧推进，剑柄→剑尖线段随真实挥砍逐帧扫出扇形；
## - 网格重建时对整条历史轨迹做 Chaikin 角切平滑 ×2（外缘/内缘圆润，端点不动）；
## - 本节点每帧接收 ArmedMotion.sample_blade_arc() 在 [上一帧动画时间 → 当前帧动画时间] 内细分采样的
##   真实双插槽（Vector4：hilt.xy, tip.xy），把每个姿态的“剑柄→剑尖”线段按顺序挤出成扇形网格
##   （内缘=剑柄轨迹，外缘=剑尖轨迹）；采样点直接落在屏幕世界坐标里，不随角色移动。
## - 收招/中断后网格定格在场上，0.14s 内从起手端向刃端蚀刻淡出。

const SHADER = preload("res://shaders/blade_slash.gdshader")
const FADE_TIME := 0.14
const MAX_FADING := 4
const MAX_SAMPLES := 192
## 活跃挥砍窗口占招式时长的比例：普通三连 月斩 10/14、横抹 10/17、剑气 22/31；魔族重击四连取各自 contact_end
const ACTIVE_RATIO: Array[float] = [10.0 / 14.0, 10.0 / 17.0, 22.0 / 31.0]
const HEAVY_ACTIVE_RATIO: Array[float] = [0.7727, 0.6667, 0.8095, 0.6071]

var _active: Dictionary = {}
var _fading: Array[Dictionary] = []

func _ready() -> void:
	texture_filter = TEXTURE_FILTER_LINEAR

## 每帧调用。active=是否仍在挥砍活跃窗口内；serial=出招序号；move=招式索引；
## screen_pos=主角屏幕位置（battlefield 局部坐标）；new_samples=本帧新采到的插槽偏移（相对主角屏幕位置）；
## colors=[白热色, 月身色, 内缘暗色]
func update(dt: float, active: bool, serial: int, move: int, screen_pos: Vector2,
		new_samples: Array, colors: Array) -> void:
	_advance_fading(dt)
	if active and move >= 0:
		if _active.is_empty() or int(_active["serial"]) != serial:
			_retire_active()
			_active = _make_layer(move, colors)
			_active["serial"] = serial
		_append_samples(_active, screen_pos, new_samples)
		_rebuild_mesh(_active)
	else:
		_retire_active()

func cancel_all() -> void:
	if not _active.is_empty():
		(_active["layer"] as MeshInstance2D).queue_free()
		_active = {}
	for rec in _fading:
		(rec["layer"] as MeshInstance2D).queue_free()
	_fading.clear()

func _make_layer(move: int, colors: Array) -> Dictionary:
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter("col_dim", colors[2])
	mat.set_shader_parameter("col_mid", colors[1])
	mat.set_shader_parameter("col_hot", colors[0])
	mat.set_shader_parameter("u_start", 0.0)
	mat.set_shader_parameter("u_end", 0.02)
	mat.set_shader_parameter("fade", 0.0)
	mat.set_shader_parameter("max_alpha", float(colors[3]) if colors.size() > 3 else 1.0)
	var mesh := ArrayMesh.new()
	var layer := MeshInstance2D.new()
	layer.texture_filter = TEXTURE_FILTER_LINEAR
	layer.material = mat
	layer.mesh = mesh
	layer.visible = false
	add_child(layer)
	return {"layer": layer, "mesh": mesh, "mat": mat, "serial": -1, "move": move, "fade_t": 0.0, "pts": []}

func _append_samples(rec: Dictionary, screen_pos: Vector2, samples: Array) -> void:
	var pts: Array = rec["pts"]
	for s in samples:
		var v: Vector4 = s
		var h := Vector2(v.x, v.y) + screen_pos
		var t := Vector2(v.z, v.w) + screen_pos
		if not pts.is_empty():
			var last: Vector4 = pts[pts.size() - 1]
			if Vector2(last.z, last.w).distance_to(t) < 0.05 and Vector2(last.x, last.y).distance_to(h) < 0.05:
				continue
		pts.append(Vector4(h.x, h.y, t.x, t.y))
	if pts.size() > MAX_SAMPLES:
		rec["pts"] = pts.slice(pts.size() - MAX_SAMPLES)

func _rebuild_mesh(rec: Dictionary) -> void:
	var layer: MeshInstance2D = rec["layer"]
	if not is_instance_valid(layer):
		return
	var mesh: ArrayMesh = rec["mesh"]
	var mats: ShaderMaterial = rec["mat"]
	var pts: Array = rec["pts"]
	var n: int = pts.size()
	mesh.clear_surfaces()
	if n < 2:
		layer.mesh = null
		layer.mesh = mesh
		layer.visible = false
		return
	# Chaikin 角切平滑 ×2：把逐帧采样的折线圆润成平滑曲线（内缘=剑柄、外缘=剑尖各自平滑，端点保留）
	var sp: Array = []
	var st := PackedFloat32Array()
	sp.resize(n)
	st.resize(n)
	for i in n:
		sp[i] = pts[i]
		st[i] = float(i)
	for _it in 2:
		var np: Array = [sp[0]]
		var nt := PackedFloat32Array([st[0]])
		for i in range(sp.size() - 1):
			var a: Vector4 = sp[i]
			var b: Vector4 = sp[i + 1]
			var ta: float = st[i]
			var tb: float = st[i + 1]
			np.append(a.lerp(b, 0.25))
			nt.append(lerpf(ta, tb, 0.25))
			np.append(a.lerp(b, 0.75))
			nt.append(lerpf(ta, tb, 0.75))
		np.append(sp[sp.size() - 1])
		nt.append(st[st.size() - 1])
		sp = np
		st = nt
	var m: int = sp.size()
	var inv := 1.0 / float(MAX_SAMPLES - 1)
	var verts := PackedVector2Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	verts.resize(m * 2)
	uvs.resize(m * 2)
	indices.resize((m - 1) * 6)
	for j in m:
		var p: Vector4 = sp[j]
		verts[j * 2] = Vector2(p.x, p.y)          # 内缘：剑柄
		verts[j * 2 + 1] = Vector2(p.z, p.w)      # 外缘：剑尖
		uvs[j * 2] = Vector2(st[j] * inv, 0.0)
		uvs[j * 2 + 1] = Vector2(st[j] * inv, 1.0)
	for j in range(m - 1):
		var a := j * 2
		var b := a + 1
		var c := a + 2
		var d := a + 3
		var ii := j * 6
		indices[ii] = a
		indices[ii + 1] = b
		indices[ii + 2] = c
		indices[ii + 3] = b
		indices[ii + 4] = d
		indices[ii + 5] = c
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	layer.mesh = null
	layer.mesh = mesh
	layer.visible = true
	# UV.x 以原始采样序号计，u_end 只随最新采样点增长 → 噪声纹理不随拖尾变长滑动
	mats.set_shader_parameter("u_start", 0.0)
	mats.set_shader_parameter("u_end", float(n - 1) * inv)
	layer.material = mats

func _retire_active() -> void:
	if _active.is_empty():
		return
	_active["fade_t"] = 0.0
	_fading.append(_active)
	_active = {}
	while _fading.size() > MAX_FADING:
		var old: Dictionary = _fading.pop_front()
		(old["layer"] as MeshInstance2D).queue_free()

func _advance_fading(dt: float) -> void:
	if _fading.is_empty():
		return
	for i in range(_fading.size() - 1, -1, -1):
		var rec: Dictionary = _fading[i]
		var layer: MeshInstance2D = rec["layer"]
		if not is_instance_valid(layer):
			_fading.remove_at(i)
			continue
		var ft: float = float(rec["fade_t"]) + dt
		rec["fade_t"] = ft
		var f: float = clampf(ft / FADE_TIME, 0.0, 1.0)
		(rec["mat"] as ShaderMaterial).set_shader_parameter("fade", f)
		if f >= 1.0:
			layer.queue_free()
			_fading.remove_at(i)
