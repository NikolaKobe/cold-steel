extends Node
## 会动的小动物：鸽子被走近会飞走、过一会儿落回来；鸡在院子里踱步；鸭子在河里慢慢游；蝴蝶绕着花飞。
## 位置来自 town_life.json；画面是 MultiMesh 面片的 8 帧序列，这里只改每只的位置、朝向和显隐。

const SCARE := 2.3          ## 主角走到这么近，整群鸽子飞走（米）
const AWAY := 9.0           ## 飞走后多久落回来（秒）
const HIDE := Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3.ZERO)

var flocks := []            ## [{state, t, birds: [{home, dir, i}]}]
var hens := []
var ducks := []
var flies := []
var _mm := {}
var _r := RandomNumberGenerator.new()
var _t := 0.0


## 在 _commit_cards 之前登记面片；序号就是登记顺序
func register(d: Dictionary, add: Callable) -> void:
	_r.seed = 5
	var n := 0
	for f: Array in d.flocks:
		var birds := []
		for b: Array in f:
			birds.append({"home": Vector3(b[0], 0.02, b[1]), "dir": Vector3(_r.randf_range(-1, 1), 0, -0.4).normalized(), "i": n, "flip": _r.randf() < 0.5})
			add.call("pigeon", birds[-1].home)
			add.call("pigeon_fly", birds[-1].home)
			n += 1
		flocks.append({"state": "peck", "t": 0.0, "birds": birds})
	for h: Array in d.hens:
		var p := Vector3(h[0], 0.02, h[1])
		hens.append({"home": p, "pos": p, "to": p, "wait": _r.randf_range(0, 4), "flip": _r.randf() < 0.5})
		add.call("chicken", p)
	for k: Array in d.ducks:
		ducks.append({"home": Vector3(k[0], -1.03, k[1]), "ph": ducks.size() / 3 * 1.7 + ducks.size() % 3 * 0.25})
		add.call("duck", ducks[-1].home)
	for b: Array in d.butterflies:
		var kind: String = ["butterfly_y", "butterfly_b"][flies.size() % 2]
		flies.append({"home": Vector3(b[0], 0.75, b[1]), "kind": kind, "i": flies.size() / 2, "ph": _r.randf() * TAU})
		add.call(kind, flies[-1].home)


func start(flora: Node3D) -> void:
	for k: String in ["pigeon", "pigeon_fly", "chicken", "duck", "butterfly_y", "butterfly_b"]:
		if flora.has_node(k):
			var mi := flora.get_node(k) as MultiMeshInstance3D
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF   # 会移动，投影会让所有路灯每帧重画阴影
			_mm[k] = mi.multimesh
	for f: Dictionary in flocks:
		_land(f)


func update(dt: float, hero: Vector3) -> void:
	_t += dt
	for f: Dictionary in flocks:
		f.t += dt
		if f.state == "peck":
			if f.birds.any(func(b: Dictionary) -> bool: return b.home.distance_squared_to(hero) < SCARE * SCARE):
				f.state = "fly"
				f.t = 0.0
				for b: Dictionary in f.birds:       # 背着主角飞
					b.dir = Vector3(signf(b.home.x - hero.x) * _r.randf_range(0.6, 1.2), 0, _r.randf_range(-0.8, 0.1)).normalized()
					b.flip = b.dir.x < 0.0
					_put("pigeon", b.i, HIDE)
		elif f.state == "fly":
			for b: Dictionary in f.birds:
				var t := maxf(0.0, f.t - 0.03 * (b.i % 6))
				_put("pigeon_fly", b.i, Transform3D(Basis(), b.home + b.dir * (5.5 * t) + Vector3(0, 2.6 * t + 0.4 * sin(t * 5.0 + b.i), 0)), b.flip)
			if f.t > 3.2:
				f.state = "away"
				for b: Dictionary in f.birds:
					_put("pigeon_fly", b.i, HIDE)
		elif f.state == "away":
			if f.t > AWAY and not f.birds.any(func(b: Dictionary) -> bool: return b.home.distance_squared_to(hero) < 25.0):
				f.state = "back"
				f.t = 0.0
		else:                                       # 从高处滑回原地
			for b: Dictionary in f.birds:
				var k := clampf(1.0 - f.t / 2.0, 0.0, 1.0)
				_put("pigeon_fly", b.i, Transform3D(Basis(), b.home + Vector3((6.0 if b.flip else -6.0) * k, 5.0 * k * k, -1.5 * k)), b.flip)
			if f.t > 2.0:
				_land(f)
	for i in hens.size():
		var h: Dictionary = hens[i]
		if h.wait > 0.0:
			h.wait -= dt
			if h.wait <= 0.0:
				h.to = h.home + Vector3(_r.randf_range(-0.6, 0.6), 0, _r.randf_range(-0.3, 0.3))
				h.flip = h.to.x < h.pos.x
		else:
			h.pos = h.pos.move_toward(h.to, dt * 0.45)
			if h.pos.is_equal_approx(h.to):
				h.wait = _r.randf_range(2.0, 6.0)
		_put("chicken", i, Transform3D(Basis(), h.pos), h.flip)
	for i in ducks.size():
		var d: Dictionary = ducks[i]
		_put("duck", i, Transform3D(Basis(), d.home + Vector3(sin(_t * 0.22 + d.ph) * 1.2, 0, 0.25 * sin(_t * 0.17 + d.ph))), cos(_t * 0.22 + d.ph) < 0.0)
	for b: Dictionary in flies:
		_put(b.kind, b.i, Transform3D(Basis(), b.home + Vector3(sin(_t * 0.9 + b.ph) * 0.7, 0.25 * sin(_t * 2.3 + b.ph * 2.0), 0.35 * cos(_t * 0.7 + b.ph))))


func _land(f: Dictionary) -> void:
	f.state = "peck"
	f.t = 0.0
	for b: Dictionary in f.birds:
		_put("pigeon_fly", b.i, HIDE)
		_put("pigeon", b.i, Transform3D(Basis(), b.home), b.flip)


func _put(kind: String, i: int, xf: Transform3D, flip := false) -> void:
	var mm: MultiMesh = _mm[kind]
	mm.set_instance_transform(i, xf)
	var c := mm.get_instance_custom_data(i)
	if (c.b > 0.5) != flip:
		c.b = 1.0 if flip else 0.0
		mm.set_instance_custom_data(i, c)
