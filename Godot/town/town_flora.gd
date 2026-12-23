extends "res://hub_city.gd"
## 小镇的 2D 层：花草树木、喷泉水、序列帧面片。光照、雾、镜头、主角沿用 hub_city.gd；小镇本体见 town.gd，植物样板场景见 tests/flora2d。
## 贴图由 art/hub-city/flora2d 的 gen.py → pixelize.py、water_frames.py 生成。

const DIR := "res://town/flora/"
const TEXEL := 32.0                              ## 纹素/米，与主角一致
const CARD: Shader = preload("res://town/flora/flora_card.gdshader")
const FX: Shader = preload("res://town/flora/water_fx.gdshader")
var FOUNTAIN := Vector3(0, 0, 2.0)
const SHEET := {"frames": 8.0, "sway_px": 0.0, "sat": 0.78, "gain": 0.6}   ## 横排 8 帧的小簇（花箱、常春藤、石缝藤草）
## 每种面片的摆动参数
const STONE := {"sway_px": 0.0, "sat": 0.7, "gain": 0.72, "up_light": 0.12, "back": Color.BLACK}
const GOODS := {"sway_px": 0.0, "sat": 0.8, "gain": 0.68, "up_light": 0.3}
const CLOTH := {"sway_px": 0.0, "frames": 8.0, "fps": 7.0, "sat": 0.85, "gain": 0.72, "up_light": 0.3}
const KINDS := {
	"trunk": {"sway_px": 0.0, "sat": 0.6, "gain": 0.5}, "trunk_b": {"sway_px": 0.0, "sat": 0.6, "gain": 0.6}, "trunk_c": {"sway_px": 0.0, "sat": 0.6, "gain": 0.55},
	"clump_c": {"sway_px": 1.6, "whole": 1.0, "rustle": 1.0, "speed": 0.8}, "cypress": {"sway_px": 2.0, "rustle": 1.0, "speed": 0.7}, "shrub": {"sway_px": 1.0, "rustle": 1.0},
	"clump_a": {"sway_px": 1.6, "whole": 1.0, "rustle": 1.0, "speed": 0.8},
	"clump_b": {"sway_px": 1.6, "whole": 1.0, "rustle": 1.0, "speed": 0.8},
	"willow_a": {"sway_px": 6.0, "hang": 1.0, "speed": 0.7}, "willow_b": {"sway_px": 5.0, "hang": 1.0, "speed": 0.75},
	"brazier": {"sway_px": 0.0, "sat": 0.9, "gain": 0.8, "up_light": 0.2}, "rock_a": STONE, "rock_b": STONE, "rock_c": STONE, "lily_a": {"sway_px": 0.0}, "lily_b": {"sway_px": 0.0},
	"reeds": {"sway_px": 3.2, "speed": 0.8}, "cabbage": {"sway_px": 0.0, "rustle": 1.0}, "sunflower": {"sway_px": 2.0, "speed": 0.8}, "tallgrass": {"sway_px": 3.0, "speed": 1.1}, "poppy": {"sway_px": 2.4, "speed": 1.2},
	"box_ra": SHEET, "box_rb": SHEET, "box_pa": SHEET, "box_pb": SHEET, "box_wa": SHEET, "box_wb": SHEET,
	"ivy_a": SHEET, "ivy_b": SHEET, "creep_a": SHEET, "creep_b": SHEET, "veg": SHEET,
	"statue_knight": STONE, "statue_scholar": STONE, "statue_maiden": STONE, "statue_lion": STONE, "urn": GOODS, "baskets": GOODS, "sacks": {"sway_px": 0.0, "sat": 0.8, "gain": 0.68}, "buckets": GOODS,
	"pen_r": CLOTH, "pen_y": CLOTH, "pen_b": CLOTH, "pen_g": CLOTH, "pen_w": CLOTH, "polflag_r": CLOTH, "polflag_b": CLOTH, "polflag_g": CLOTH,
	"banner_flame": CLOTH, "banner_book": CLOTH, "banner_sword": CLOTH, "smoke": {"sway_px": 0.0, "frames": 8.0, "fps": 5.0, "sat": 0.9, "gain": 0.75},
	"pigeon": {"sway_px": 0.0, "frames": 8.0, "fps": 3.0, "sat": 0.9, "gain": 0.75}, "pigeon_fly": {"sway_px": 0.0, "frames": 8.0, "fps": 14.0, "sat": 0.9, "gain": 0.75},
	"duck": {"sway_px": 0.0, "frames": 8.0, "fps": 4.0, "sat": 0.85, "gain": 0.7}, "chicken": {"sway_px": 0.0, "frames": 8.0, "fps": 3.0, "sat": 0.85, "gain": 0.65},
	"cat_sit": {"sway_px": 0.0, "frames": 8.0, "fps": 4.0, "sat": 0.85, "gain": 0.72}, "cat_sleep": {"sway_px": 0.0, "frames": 8.0, "fps": 2.5, "sat": 0.85, "gain": 0.72}, "cat_stand": {"sway_px": 0.0, "frames": 8.0, "fps": 4.0, "sat": 0.85, "gain": 0.72},
	"butterfly_y": {"sway_px": 0.0, "frames": 8.0, "fps": 9.0, "sat": 0.9, "gain": 0.9}, "butterfly_b": {"sway_px": 0.0, "frames": 8.0, "fps": 9.0, "sat": 0.9, "gain": 0.9},
	"tuft_a": {"sway_px": 1.6, "gain": 0.95}, "tuft_b": {"sway_px": 1.2, "gain": 0.9}, "tuft_c": {"sway_px": 2.0, "gain": 1.0},
	"lavender": {"sway_px": 2.6, "sat": 0.8}, "hydrangea": {"sway_px": 1.2, "rustle": 1.0}, "daisy": {"sway_px": 2.4, "speed": 1.2}}
const FLAT := {"dark": "#15110f", "glass": "#33424d", "iron": "#2c2b2e", "lead": "#5f666d", "pot": "#a65c3e", "lamp": "#ffd58a",
	"leaf": "#3c5e2f", "leaf2": "#587d38", "leaf3": "#86a14c", "petal_r": "#c23a38", "petal_p": "#dd8399", "petal_y": "#e3b341"}
const NORMALS := {"stone": "stone_plain_n", "beam": "wood_plain_n", "planks": "wood_plain_n", "bark": "wood_plain_n", "mortar": "plaster_n",
	"plaster": "plaster_n", "slate": "roof_n", "shutter": "wood_plain_n", "cobble": "cobble_n"}

static var want_preset := ""
var flora: Node3D                                ## 2D 层：植物 + 水
var cards := {}                                  ## 种类 → [[位置, 相位, 明暗, 翻转, 摆动], ...]
var card_count := 0
var card_mats: Array[ShaderMaterial] = []
## 树冠面片 → 半宽、半高约占树冠半径的比例
const CROWN := {"clump_a": Vector2(0.5, 0.5), "clump_b": Vector2(0.65, 0.42), "clump_c": Vector2(0.45, 0.38), "willow_a": Vector2(0.6, 0.75), "willow_b": Vector2(0.45, 0.6)}
var _crown := Vector2.ZERO                       ## 登记树冠面片时，它的中心在树冠里的位置（左右、上下 -1..1）
var _tint := Color.WHITE                         ## 登记面片时的叶色
var _root := Vector3.INF                         ## 正在登记的这棵树的树根；INF = 不是拼出来的树
var _focus_shader: Shader
var _hud: Label
var _r := RandomNumberGenerator.new()


func _lamp(id: String, pos: Vector3) -> Dictionary:
	return {"id": id, "pos": pos, "color": Color("#ffcf7a"), "range": 6.5, "energy": 2.0, "flicker": Vector2(0.05, 3.0)}


# ---------------------------------------------------------------- 材质

func _set_material(key: String) -> StandardMaterial3D:
	var base := key.get_slice("@", 0)
	var tag := key.get_slice("@", 1) if key.contains("@") else ""
	var m := StandardMaterial3D.new()
	m.roughness = 0.9
	m.metallic_specular = 0.3
	m.cull_mode = BaseMaterial3D.CULL_DISABLED  # 小样模型部分面朝向反了；正式入库前要统一朝外再恢复剔除
	if FLAT.has(base):
		m.albedo_color = Color(FLAT[base])
		var lit_lamp: bool = float(lit.lamp_scale) > 0.0
		if (base == "lamp" and lit_lamp) or (base == "glass" and lit_lamp):
			m.emission_enabled = true
			m.emission = Color("#ffc874") if base == "lamp" else Color("#c98a45")
			m.emission_energy_multiplier = 2.2 if base == "lamp" else 0.7
		return m
	var file := base + ("_" + tag if tag != "" else "")
	if base == "bark":
		file = "beam"
	m.albedo_texture = load(DIR + "tex/%s.png" % file)
	m.normal_enabled = true
	m.normal_texture = load(DIR + "tex/%s.png" % NORMALS[base])
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


# ---------------------------------------------------------------- 植物

## 登记一张面片；pos 为面片底边中点
func _card(kind: String, pos: Vector3, shade := 1.0, phase := -1.0, sway := 1.0, flip := -1) -> void:
	if not cards.has(kind):
		cards[kind] = []
	var z := float(_r.randi() % 2) if flip < 0 else float(flip)
	if CROWN.has(kind):                          # 树冠面片：这一格改存它在树冠里的位置，打包成一个数
		z = floorf((clampf(_crown.x, -1.0, 1.0) * 0.5 + 0.5) * 63.0) + (clampf(_crown.y, -1.0, 1.0) * 0.5 + 0.5) * 0.98
	elif not kind.begins_with("tuft"):
		z = 0.0                                  # 贴图都是左上受光，翻转后受光面会反过来
	var tint := _tint
	if _root.is_finite():                        # 树根比这张面片远多少米（沿镜头方向），给景深用
		var pitch := deg_to_rad(float(layout.camera.pitch))
		tint.a = 4.0 + (pos.y - _root.y) * sin(pitch) + (pos.z - _root.z) * cos(pitch)
	cards[kind].append([pos, _r.randf() if phase < 0.0 else phase, shade, z, sway, tint])


## 阔叶树：随机挑树干、树形，再用叶团一层层拼出树冠；同一个 seed 永远长成同一棵。
## 不缩放面片（会破坏 32 纹素/米），大小靠叶团数量和排布变化。
func broadleaf(at: Vector3, tree_seed := -1) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = tree_seed if tree_seed >= 0 else _r.randi()
	var ph := r.randf()
	_tint = _leaf_tint(r)
	_root = at
	var kind: String = ["trunk", "trunk_b", "trunk_c"][r.randi() % 3]
	# 树形：[下层半宽, 层数, 层高, 树冠底]
	var forms: Array = {"trunk": [[1.5, 2, 1.0, 2.5], [1.8, 2, 0.8, 2.6], [1.15, 3, 0.95, 2.4]],
		"trunk_b": [[0.75, 3, 1.0, 2.0], [1.0, 2, 1.0, 2.2]], "trunk_c": [[1.9, 2, 0.85, 1.7], [1.6, 2, 1.0, 1.6]]}[kind]
	var form: Array = forms[r.randi() % forms.size()]
	var lean := r.randf_range(-0.25, 0.25)       # 树冠整体偏向一边
	_card(kind, at, 1.0, 0.0, 0.0, r.randi() % 2)
	# 一圈圈往上搭：底层最宽、最靠外（靠前），越往上越窄、越靠里，所以总是下层叶团压住上层的底边
	var mid: float = form[3] + form[1] * form[2] * 0.5 + 0.9
	for lv in int(form[1]) + 1:
		var t := float(lv) / float(form[1])
		var w: float = form[0] * pow(1.0 - t, 0.75)
		var sizes: Array = ["clump_c"] if lv == int(form[1]) else ["clump_a", "clump_a", "clump_c"]
		var n := maxi(1, roundi(w * 2.0 / 1.2) + (1 if w > 0.3 else 0))
		for row in 2:                            # 0 = 后半圈（暗，只补轮廓和厚度），1 = 前半圈
			var m := n if row == 1 else maxi(1, n - 1)
			for i in m:
				var a := (lerpf(-1.25, 1.25, float(i) / (m - 1)) if m > 1 else 0.0) + r.randf_range(-0.12, 0.12)
				var x := w * sin(a) * (1.05 if row == 1 else 0.9) + r.randf_range(-0.08, 0.08)
				var z := (1.0 - t) * 0.75 + w * 0.35 * cos(a) if row == 1 else -0.55 + (1.0 - t) * 0.15
				var y: float = form[3] + lv * form[2] + (0.0 if row == 1 else 0.3) + r.randf_range(-0.1, 0.1) - absf(x) * 0.1
				_crown = Vector2(x / (form[0] + 0.7), (y + 0.9 - mid) / (form[1] * form[2] * 0.5 + 0.9))
				var c: String = "clump_b" if lv == 0 and row == 0 and w > 1.0 else sizes[r.randi() % sizes.size()]   # 扁长叶团只垫在底层后面
				_card(c, at + Vector3(x + lean * (1.0 + t), y, z + r.randf_range(-0.04, 0.04)),
					(1.04 if row == 1 else 0.74) * r.randf_range(0.96, 1.04), fposmod(ph + x * 0.06 + z * 0.08, 1.0), 1.0)
	_tint = Color.WHITE
	_root = Vector3.INF


## 垂柳：没有圆形叶冠，整棵树由一簇簇先拱起再垂下的枝条组成；中间高、两侧低，前排中间短一些露出树干
func willow(at: Vector3, tree_seed := -1) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = tree_seed if tree_seed >= 0 else _r.randi()
	var ph := r.randf()
	_tint = _leaf_tint(r)
	_root = at
	var wide := r.randf_range(1.45, 2.1)
	var tall := r.randf_range(5.2, 6.1)
	_card("trunk", at, 0.95, 0.0, 0.0, r.randi() % 2)
	for layer: Array in [[-0.9, 0.68, 3, 0.75], [-0.3, 0.84, 3, 1.0], [0.3, 0.95, 3, 0.7], [0.75, 1.03, 3, 1.05]]:
		for i in int(layer[2]):
			var u: float = (i - (layer[2] - 1) * 0.5) / maxf(1.0, (layer[2] - 1) * 0.5) + r.randf_range(-0.14, 0.14)
			var front: bool = layer[0] > 0.0
			var c := "willow_b" if front and (absf(u) < 0.5 or r.randf() < 0.5) else "willow_a"
			var y: float = tall - u * u * 1.25 * layer[3] - (0.7 if layer[0] > 0.5 else 0.0) + r.randf_range(-0.2, 0.2)
			_crown = Vector2(u * 0.75, (y - tall) * 0.35 + (-0.05 if c == "willow_a" else 0.15))
			_card(c, at + Vector3(u * wide * layer[3], y - (128.0 if c == "willow_a" else 96.0) / TEXEL, layer[0]), layer[1],
				fposmod(ph + u * 0.12 + layer[0] * 0.08, 1.0), 1.0, r.randi() % 2)
	_tint = Color.WHITE
	_root = Vector3.INF


func _leaf_tint(r: RandomNumberGenerator) -> Color:
	var warm := r.randf_range(-1.0, 1.0)         # 偏黄绿 / 偏冷绿
	return Color(1.0 + warm * 0.16, 1.0 + warm * 0.03, 1.0 - warm * 0.10) * r.randf_range(0.9, 1.06)


## 在矩形里散布花草
func patch(kind: String, x0: float, x1: float, z0: float, z1: float, n: int) -> void:
	for i in n:
		var p := Vector3(lerpf(x0, x1, (i + _r.randf_range(0.2, 0.8)) / n), 0.0, _r.randf_range(z0, z1))
		_card(kind, p, _r.randf_range(0.9, 1.08), fposmod(p.x * 0.09, 1.0))   # 相位随位置推进：风从左吹到右


func _commit_cards() -> void:
	for kind: String in cards:
		var tex: Texture2D = load(DIR + "tex/%s.png" % kind)
		var size := Vector2(tex.get_size()) / TEXEL
		size.x /= float(KINDS[kind].get("frames", 1.0))
		var q := QuadMesh.new()
		q.size = size
		q.center_offset = Vector3(0, size.y * 0.5, 0)
		var mat := ShaderMaterial.new()
		mat.shader = CARD
		mat.set_shader_parameter("tex", tex)
		mat.set_shader_parameter("nrm", load(DIR + "tex/%s_n.png" % kind))
		for k: String in KINDS[kind]:
			mat.set_shader_parameter(k, KINDS[kind][k])
		card_mats.append(mat)
		if kind.begins_with("trunk") or kind.begins_with("clump") or kind.begins_with("willow") or kind in ["cypress", "sunflower"]:
			mat.set_shader_parameter("fade_r", 2.0)
		if CROWN.has(kind):
			mat.set_shader_parameter("crown", CROWN[kind])
			if key_light != null:
				var sun := key_light.basis.z         # 指向主光
				mat.set_shader_parameter("sun_off", sun * 3.2)
				mat.set_shader_parameter("crown_back", 5.0 if sun.z < 0.0 else 0.45)   # 光从树后面来（黄昏）：叶子透亮
		if kind.begins_with("trunk"):
			mat.set_shader_parameter("up_light", 0.1)
			mat.set_shader_parameter("back", Color.BLACK)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.use_colors = true
		mm.mesh = q
		mm.instance_count = cards[kind].size()
		for i in mm.instance_count:
			var c: Array = cards[kind][i]
			mm.set_instance_transform(i, Transform3D(Basis(), c[0]))
			mm.set_instance_color(i, c[5])
			mm.set_instance_custom_data(i, Color(c[1], c[2], c[3], c[4]))
		var mi := MultiMeshInstance3D.new()
		mi.name = kind
		mi.multimesh = mm
		mi.material_override = mat
		if fplus and (CROWN.has(kind) or kind.begins_with("trunk") or kind == "cypress"):
			mat.next_pass = _focus_pass(mat)
		if kind.begins_with("tuft"):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		flora.add_child(mi)
		card_count += mm.instance_count
	cards = {}


## 树的附加阶段：整棵树按树根的距离虚焦（见 flora_card.gdshader 的 TREE_FOCUS）。只有 Forward+ 按深度虚焦，其余渲染器不需要
func _focus_pass(mat: ShaderMaterial) -> ShaderMaterial:
	if _focus_shader == null:
		_focus_shader = Shader.new()
		_focus_shader.code = CARD.code.replace("shader_type spatial;", "shader_type spatial;\n#define TREE_FOCUS")
	var m := ShaderMaterial.new()
	m.shader = _focus_shader
	for u: Dictionary in CARD.get_shader_uniform_list():
		var v: Variant = mat.get_shader_parameter(u.name)
		if v != null:
			m.set_shader_parameter(u.name, v)
	m.set_shader_parameter("fade_r", 0.0)
	m.render_priority = 127                      # 排在所有半透明物体之后，免得它们拿改过的深度去比前后
	return m


# ---------------------------------------------------------------- 喷泉水

func _build_fountain_water() -> void:
	for d: Array in [[1.97, 0.74], [0.96, 2.135]]:
		var disc := CylinderMesh.new()
		disc.top_radius = d[0]
		disc.bottom_radius = d[0]
		disc.height = 0.01
		disc.radial_segments = 32
		var wm := ShaderMaterial.new()
		wm.shader = WATER
		for k: String in ["glint", "glint_rate", "ripple"]:
			wm.set_shader_parameter(k, Color(layout.water[k]) if k == "glint" else layout.water[k])
		wm.set_shader_parameter("deep", Color("#17464c"))
		wm.set_shader_parameter("shallow", Color("#2f7a7c"))
		wm.set_shader_parameter("texels_per_m", TEXEL)
		var mi := MeshInstance3D.new()
		mi.mesh = disc
		mi.material_override = wm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = FOUNTAIN + Vector3(0, d[1], 0)
		flora.add_child(mi)
	var streams := _st()
	var splash := _st()
	var ripple := _st()
	for k in 8:
		var a := TAU * k / 8.0
		_ribbon(streams, a, 0.40, 0.62, 2.82, 2.14, k * 0.375)
		a = TAU * (k + 0.5) / 8.0
		_ribbon(streams, a, 1.06, 1.48, 2.19, 0.76, k * 0.625)
		var hit := FOUNTAIN + Vector3(cos(a) * 1.48, 0.76, sin(a) * 1.48)
		var w := 32.0 / TEXEL
		var h := 24.0 / TEXEL
		_quad3(splash, hit + Vector3(-w / 2, h - 0.06, 0.06), Vector3(w, 0, 0), Vector3(0, -h, 0), k * 0.375)
		w = 40.0 / TEXEL
		_quad3(ripple, hit + Vector3(-w / 2, 0.012 + k * 0.001, -w / 2), Vector3(w, 0, 0), Vector3(0, 0, w), k * 0.375)
	_fx("fx_stream", streams, 12.0)
	_fx("fx_splash", splash, 12.0)
	_fx("fx_ripple", ripple, 8.0)


func _st() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


func _vert(st: SurfaceTool, p: Vector3, uv: Vector2, phase: float) -> void:
	st.set_color(Color(fposmod(phase, 1.0), 0, 0))
	st.set_uv(uv)
	st.set_normal(Vector3.UP)
	st.add_vertex(p)


func _quad3(st: SurfaceTool, tl: Vector3, dx: Vector3, dy: Vector3, phase: float) -> void:
	for uv: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
		_vert(st, tl + dx * uv.x + dy * uv.y, uv, phase)


## 水柱：沿抛物线的窄带，宽度方向垂直于固定镜头视线，所以从哪股看都是正面
func _ribbon(st: SurfaceTool, a: float, r0: float, r1: float, y0: float, y1: float, phase: float) -> void:
	var p := deg_to_rad(float(layout.camera.pitch))
	var view := Vector3(0, -sin(p), -cos(p))
	var pts: Array[Vector3] = []
	const N := 10
	for i in N + 1:
		var t := float(i) / N
		var r := r0 + (r1 - r0) * sqrt(t) if i > 0 else r0 - 0.04
		pts.append(FOUNTAIN + Vector3(cos(a) * r, y0 - (y0 - y1) * t * t, sin(a) * r))
	var side: Array[Vector3] = []
	var v: Array[float] = [0.0]
	for i in N + 1:
		var tan3 := pts[mini(i + 1, N)] - pts[maxi(i - 1, 0)]
		var s := tan3.cross(view).normalized()
		if i > 0 and s.dot(side[i - 1]) < 0.0:
			s = -s
		side.append(s * 4.0 / TEXEL)
		if i > 0:
			v.append(v[i - 1] + pts[i].distance_to(pts[i - 1]) * TEXEL / 48.0)
	var k := minf(1.0, 1.0 / v[N])                # 短水柱只用图案上段，长的压到一整张
	for i in N:
		var q := [[pts[i] - side[i], Vector2(0, v[i] * k)], [pts[i] + side[i], Vector2(1, v[i] * k)],
			[pts[i + 1] + side[i + 1], Vector2(1, v[i + 1] * k)], [pts[i + 1] - side[i + 1], Vector2(0, v[i + 1] * k)]]
		for j: int in [0, 1, 2, 0, 2, 3]:
			_vert(st, q[j][0], q[j][1], phase)


func _fx(sheet: String, st: SurfaceTool, fps: float) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = FX
	mat.set_shader_parameter("sheet", load(DIR + "tex/%s.png" % sheet))
	mat.set_shader_parameter("fps", fps)
	var mi := MeshInstance3D.new()
	mi.name = sheet
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flora.add_child(mi)


# ---------------------------------------------------------------- 界面

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	_hud = Label.new()
	_hud.position = Vector2(12, 8)
	_hud.add_theme_font_size_override("font_size", 14)
	_hud.add_theme_color_override("font_outline_color", Color.BLACK)
	_hud.add_theme_constant_override("outline_size", 5)
	layer.add_child(_hud)
	add_child(layer)


func _process(dt: float) -> void:
	super(dt)
	for m in card_mats:
		m.set_shader_parameter("hero", player.position + Vector3(0, 0.9, 0))
	if _hud != null:
		_hud.text = "WASD 走动 · Shift 跑 · 1 白天 2 黄昏 3 夜晚 · H 显示/隐藏 2D 层\n%d FPS · 面片 %d 张" % [Engine.get_frames_per_second(), card_count]


func _unhandled_key_input(e: InputEvent) -> void:
	var k := e as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	var p: String = {KEY_1: "day", KEY_2: "dusk", KEY_3: "night"}.get(k.physical_keycode, "")
	if p != "":
		want_preset = p
		get_tree().reload_current_scene()
	elif k.physical_keycode == KEY_H:
		flora.visible = not flora.visible
