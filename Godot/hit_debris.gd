class_name HitDebris
extends RefCounted
## 命中时飞出来的碎屑：血滴、火星、碎块、灵光、丝缕。哪种材质飞哪些写在 materials.json 的 debris。
## 每粒都有地面位置和离地高度：血滴落地留一小片血迹，碎块弹一下再躺平。

const MAX_SPECKS := 220                                # 同屏上限，满了先丢最早的，手机上不至于一次暴涨
const MAX_STAINS := 48
const STAIN_TIME := 2.4
const START_HEIGHT := 14.0                             # 命中点离地多高
const AHEAD := 12.0                                    # 从命中点再往里一点飞出来，不被主角挡住
const HEAD_START := 0.05                               # 一出来就已经飞了这么久：顿帧定住时是溅开的，不是一小团
const DEPTH := 0.62                                    # 地面前后方向在画面上压扁多少
## 重力、空气阻力、落地弹起几成、水平速度、起跳速度、寿命（都是 [最小, 最大]）
const KINDS := {
	"drop": {"gravity": 640.0, "drag": 0.8, "bounce": 0.0, "speed": [50.0, 240.0], "rise": [60.0, 220.0], "life": [0.6, 1.0]},
	"spark": {"gravity": 420.0, "drag": 2.6, "bounce": 0.45, "speed": [150.0, 420.0], "rise": [10.0, 210.0], "life": [0.16, 0.42]},
	"chip": {"gravity": 780.0, "drag": 1.2, "bounce": 0.38, "speed": [45.0, 200.0], "rise": [90.0, 250.0], "life": [0.6, 1.1]},
	"wisp": {"gravity": -70.0, "drag": 3.6, "bounce": 0.0, "speed": [40.0, 190.0], "rise": [15.0, 80.0], "life": [0.35, 0.75]},
	"shred": {"gravity": 170.0, "drag": 4.2, "bounce": 0.0, "speed": [60.0, 210.0], "rise": [50.0, 150.0], "life": [0.5, 0.9]},
}


class Speck:
	var foot: Vector2                                  # 这一批从哪儿飞出来，透视按它算
	var at: Vector2
	var height := 0.0
	var run: Vector2
	var rise := 0.0
	var age := 0.0
	var life := 1.0
	var size := 2.0
	var kind: String
	var spec: Dictionary
	var colors: PackedColorArray


var specks: Array[Speck] = []
var stains: Array[Dictionary] = []


func burst(position: Vector2, direction: Vector2, debris: Array[Dictionary], amount: float) -> void:
	var foot := position + direction * AHEAD + Vector2(0.0, START_HEIGHT)
	var first := specks.size()
	for row: Dictionary in debris:
		var spec: Dictionary = KINDS[row.kind]
		for i in maxi(1, roundi(row.count * amount)):
			var speck := Speck.new()
			var back := randf() < 0.22                     # 少数往回溅，不然像喷壶
			var angle := randf() * TAU if back else direction.angle() + randfn(0.0, 0.5)
			var push := randf_range(spec.speed[0], spec.speed[1]) * (0.5 if back else 1.0) * lerpf(1.0, sqrt(amount), 0.6)
			speck.foot = foot
			speck.at = foot + Vector2(randf_range(-5.0, 5.0), randf_range(-3.0, 3.0))
			speck.height = START_HEIGHT + randf_range(-6.0, 10.0)
			speck.run = Vector2.from_angle(angle) * push * Vector2(1.0, DEPTH)
			speck.rise = randf_range(spec.rise[0], spec.rise[1])
			speck.life = randf_range(spec.life[0], spec.life[1])
			speck.size = 4.0 if randf() < 0.45 else 2.0     # 和像素画的点一样大：2 或 4
			speck.kind = row.kind
			speck.spec = spec
			speck.colors = row.colors
			specks.append(speck)
	for i in range(first, specks.size()):
		var speck := specks[i]
		speck.age = HEAD_START * 0.5
		speck.at += speck.run * HEAD_START
		speck.height = maxf(1.0, speck.height + speck.rise * HEAD_START)
		speck.rise -= speck.spec.gravity * HEAD_START
	if specks.size() > MAX_SPECKS:
		specks = specks.slice(specks.size() - MAX_SPECKS)


func advance(dt: float) -> void:
	if dt <= 0.0:
		return
	for i in range(stains.size() - 1, -1, -1):
		stains[i].age += dt
		if stains[i].age >= STAIN_TIME:
			stains.remove_at(i)
	var kept := 0
	for speck in specks:                                   # 原地压缩，不逐个 remove_at
		speck.age += dt
		if speck.age >= speck.life:
			continue
		speck.run *= maxf(0.0, 1.0 - speck.spec.drag * dt)
		speck.rise -= speck.spec.gravity * dt
		speck.at += speck.run * dt
		speck.height += speck.rise * dt
		if speck.height <= 0.0 and speck.rise < 0.0:
			if speck.kind == "drop":
				_stain(speck)
				continue
			speck.height = 0.0
			speck.rise = -speck.rise * speck.spec.bounce if speck.rise < -40.0 else 0.0
			speck.run *= 0.45
		specks[kept] = speck
		kept += 1
	specks.resize(kept)


func _stain(speck: Speck) -> void:
	if stains.size() >= MAX_STAINS:
		stains.remove_at(0)
	stains.append({"at": speck.at.round(), "size": Vector2(speck.size * (2.0 if randf() < 0.5 else 1.5), speck.size).round(), "color": speck.colors[-1], "age": 0.0})


## 地上的血迹，在任何角色之前画
func draw_ground(canvas: Node2D) -> void:
	for stain: Dictionary in stains:
		if canvas.has_method("plant"):
			canvas.plant(stain.at)
		var fade := 1.0 - smoothstep(STAIN_TIME * 0.55, STAIN_TIME, stain.age)
		canvas.draw_rect(Rect2(stain.at - stain.size * 0.5, stain.size), Color(stain.color, 0.8 * fade))


func draw(canvas: Node2D) -> void:
	var foot := Vector2.INF
	for speck in specks:
		if speck.foot != foot:
			foot = speck.foot
			if canvas.has_method("plant"):
				canvas.plant(foot)
		var done := speck.age / speck.life
		var tint := speck.colors[mini(int(done * speck.colors.size()), speck.colors.size() - 1)]   # 越飞越暗
		tint.a = 1.0 - smoothstep(0.7, 1.0, done)
		var here := speck.at - Vector2(0.0, speck.height)
		var pace := speck.run - Vector2(0.0, speck.rise)
		if speck.kind == "spark":
			canvas.draw_line(here - pace * 0.03, here, tint, 2.0)
			continue
		var side := speck.size
		if speck.kind == "wisp":
			side *= 1.0 - 0.5 * done
		elif speck.kind == "shred":
			canvas.draw_line(here - pace.limit_length(150.0) * 0.05, here, tint, 2.0)
			continue
		if speck.kind == "drop" and pace.length_squared() > 8000.0:                 # 飞得快的血拖一小截
			canvas.draw_rect(Rect2((here - pace * 0.018).round() - Vector2.ONE, Vector2.ONE * 2.0), Color(speck.colors[-1], tint.a))
		canvas.draw_rect(Rect2(here.round() - Vector2.ONE * side * 0.5, Vector2.ONE * side), tint)


func clear() -> void:
	specks.clear()
	stains.clear()
