extends SceneTree
## 蜘蛛 2D 骨骼预览：先在台面上并排看四个斜向的全部动作，再放进真实蛛巢里演一遍。不改战斗。
## Godot --path Godot --resolution 1600x1000 --script res://tests/spider2d_preview.gd -- [--only=studio|cavern] [--shots=<目录>] [--quit]
## 键盘：1～5 换蜘蛛，左右方向键 换动作，空格 切换台面和蛛巢，Esc 退出

const Main = preload("res://Main.tscn")
const Data = preload("res://data_registry.gd")
const CAVERN_TIME := 17.0
const DIRS: Array[Vector2] = [Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1), Vector2(1, -1)]   # 右下、左下、左上、右上
const FLAT := Vector2(1.0, 0.4067)                     # 地面方向投到画面：前后压扁
const SHOT_SPAN := 62.0                                # 台面上弹体飞多远（最终像素）
const COLUMNS: Array[int] = [1, 0, 2, 3]               # 台面从左到右放哪个朝向
const STATUS_TIME := 1.8                               # 灼烧、中毒在主角身上留多久

const ATTACKS := [["pounce_windup", "pounce", "pounce_recover"], ["spit_windup", "spit"], ["bite_windup", "bite"], ["slam_windup", "slam"], ["breath_windup", "breath"]]


## 一种蜘蛛的两页，每页上下两行，各是 [标题, 一串动作 [动作, 秒数]]；秒数 0 表示播一遍
static func pages_of(kind: String) -> Array:
	var can := SpiderRig.actions(kind)
	var attack := [["idle", 0.3]]
	for group: Array in ATTACKS:
		if group[0] in can:
			for action: String in group:
				attack.append([action, 1.3 if action == "breath" else 0.0])
			attack.append(["idle", 0.6])
	var fall := [["idle", 0.4]]
	for action: String in ["block", "hurt"]:
		if action in can:
			fall.append_array([[action, 0.0], ["idle", 0.4]])
	fall.append_array([["death", 0.0], ["hold", 0.9]])
	return [["行走", [["walk", 1.0]], "跑步" if "run" in can else "待机", [["run" if "run" in can else "idle", 0.0]]],
		["攻击", attack, "受击和死亡", fall]]


## 一串动作的时间轴
class Timeline:
	static func length_of(kind: String, step: Array) -> float:
		return float(step[1]) if float(step[1]) > 0.0 else SpiderRig.seconds_of(kind, step[0])

	static func total(kind: String, steps: Array) -> float:
		var out := 0.0
		for step: Array in steps:
			out += length_of(kind, step)
		return out

	## 一串动作循环播到第 time 秒时：在哪一步、这一步过了多久
	static func locate(kind: String, steps: Array, time: float) -> Array:
		time = fposmod(time, total(kind, steps))
		for i in steps.size():
			var span := length_of(kind, steps[i])
			if time < span:
				return [i, time]
			time -= span
		return [0, 0.0]

	## 第 index 步是从第几秒开始的
	static func start_of(kind: String, steps: Array, index: int) -> float:
		return total(kind, steps.slice(0, index))


## 一种蜘蛛的图集和特效
class Art:
	var kind: String
	var atlas: ImageTexture
	var muzzle := {}                                   # [动作, 视角] → 出手时嘴的位置
	var extras := {}                                   # [动作, 视角] → 每帧的附加特效

	func stamp(on: CanvasItem, base: Transform2D, dir: int, action: String, time: float, tint := Color.WHITE) -> void:
		var rig := Data.spider_kind(kind)
		var cell := Vector2(rig.cell[0], rig.cell[1])
		var frame := 0
		if action == "hold":
			action = "death"
			frame = int(SpiderRig.spec_of(kind, action).frames) - 1
		else:
			frame = SpiderBaker.frame_at(kind, action, time)
		var flip := dir == 1 or dir == 2
		on.draw_set_transform_matrix(base * Transform2D(0.0, Vector2(-1.0 if flip else 1.0, 1.0), 0.0, Vector2.ZERO))
		on.draw_texture_rect_region(atlas, Rect2(-Vector2(rig.anchor[0], rig.anchor[1]), cell),
			Rect2(Vector2(frame, SpiderBaker.row_of(kind, action, "front" if dir < 2 else "back")) * cell, cell), tint)

	func prepare() -> void:
		for action: String in SpiderRig.actions(kind):
			for view: String in SpiderBaker.VIEWS:
				muzzle[[action, view]] = SpiderRig.muzzle_of(kind, action, view)
				extras[[action, view]] = SpiderRig.extras_of(kind, action, view)

	static func side_of(dir: int) -> Vector2:
		return Vector2(-1.0 if dir == 1 or dir == 2 else 1.0, 1.0)

	func mouth(action: String, dir: int) -> Vector2:
		return muzzle[[action, "front" if dir < 2 else "back"]] * side_of(dir)

	## 身上一直带着的特效（背火）
	func stamp_extras(over: CombatFx, base: Transform2D, dir: int, action: String, into: float, clock_: float, alpha := 1.0) -> void:
		var frame := 0
		if action == "hold":
			action = "death"
			frame = int(SpiderRig.spec_of(kind, action).frames) - 1
		else:
			frame = SpiderBaker.frame_at(kind, action, into)
		for item: Array in extras[[action, "front" if dir < 2 else "back"]][frame]:
			over.put(item[0], base * Transform2D(0.0, item[1] * side_of(dir)), side_of(dir), clock_, item[2] * alpha)

	## 一串动作循环到第 time 秒，正在放的招式特效。base_of(第几步) 给那一步蜘蛛脚下的坐标系，dir_of(第几步) 给朝向，
	## goal_of(第几步) 给目标脚下的坐标系；afflict(状态特效) 告诉外面目标中了什么；sound 给了就出声
	func cast(under: CombatFx, over: CombatFx, hit_under: CombatFx, hit_over: CombatFx, steps: Array, time: float, base_of: Callable, dir_of: Callable, goal_of: Callable, afflict: Callable, sound: CombatSound = null) -> void:
		var spec := Data.spider_kind(kind)
		var round_ := Timeline.total(kind, steps)
		for i in steps.size():
			var action: String = steps[i][0]
			if action == "hold":
				continue
			var began := time - Timeline.start_of(kind, steps, i) - float(SpiderRig.spec_of(kind, action).get("release", 0.0)) * SpiderRig.seconds_of(kind, action)
			if began < 0.0:
				continue
			var age := fposmod(began, round_)
			var dir: int = dir_of.call(i)
			var base: Transform2D = base_of.call(i)
			var ahead := DIRS[dir] * FLAT * 0.7071
			if action == "hurt" and sound != null and age < 0.3:   # 挨打响怪物表里的材质
				sound.follow("hurt", [over, i, "hurt"], age, base.origin, true, [{"material": Data.enemy(Data.enemy_index("spider_" + kind)).hit_material}])
			for cue: Dictionary in spec.fx:
				if cue.on != action:
					continue
				var span := Timeline.length_of(kind, steps[i]) if cue.get("hold", false) else CombatFx.seconds_of(cue.fx)
				if cue.has("status") and age < span + STATUS_TIME:
					afflict.call(cue.status)
				if cue.get("hold", false) and age >= span and age < span + CombatFx.ending_of(cue.fx):
					(under if dir >= 2 else over).put(cue.fx, base * Transform2D(0.0, mouth(action, dir).round()), ahead, age, 1.0, -1.0, age - span)
				if age >= span:
					continue
				var at: Vector2 = mouth(action, dir) if cue.get("mouth", false) else ahead * float(cue.at[0]) - Vector2(0, cue.at[1])
				var layer := under if cue.get("under", false) or (cue.get("mouth", false) and dir >= 2) else over
				layer.put(cue.fx, base * Transform2D(0.0, at.round()), ahead, age)
				if sound != null:
					sound.follow(cue.fx, [over, i, cue.fx], age, base * at)
			if action == "spit" and spec.shot != "":
				var shot: Dictionary = spec.shots[spec.shot]
				var goal: Transform2D = goal_of.call(i)
				var from := base * mouth(action, dir)
				var to := goal * Vector2(0, -11)
				var flight := from.distance_to(to) / base.get_scale().x * 2.0 / float(shot.speed)
				if age < flight:
					over.put(shot.fx, Transform2D(0.0, base.get_scale(), 0.0, from.lerp(to, age / flight)), to - from, age)
					if sound != null:
						sound.follow(shot.fx, [over, i, shot.fx], age, from.lerp(to, age / flight))
					continue
				(hit_under if shot.get("under", false) else hit_over).put(shot.hit, goal, Vector2.RIGHT, age - flight)
				if sound != null and age - flight < CombatFx.seconds_of(shot.hit):
					sound.follow(shot.hit, [over, i, shot.hit], age - flight, goal.origin)
				if shot.has("status") and age < flight + STATUS_TIME:
					afflict.call(shot.status)


## 四向台面。走跑时地上的刻度按不打滑的速度后退
class Studio extends Node2D:
	var art := {}
	var skins: Array
	var skin := 0
	var page := 0
	var time := 0.0
	var live := {}

	var book := {}
	var under := CombatFx.new()
	var over := CombatFx.new()
	var sound := CombatSound.new()
	var stage := Node2D.new()                          # 蜘蛛画在这一层，夹在两层特效中间

	func _ready() -> void:
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		stage.draw.connect(_draw_spiders)
		for layer: Node2D in [under, stage, over, sound]:
			add_child(layer)

	func pages() -> Array:
		return book[skins[skin]]

	## 右侧放大的骨架
	func rebuild() -> void:
		for id: String in live:
			live[id].queue_free()
		live.clear()
		for view: String in ["front", "back"]:
			var node := SpiderRig.create(skins[skin], view)
			node.scale = Vector2.ONE * 3.0 * float(node.rig.scale)
			node.position = Vector2(792, 225 if view == "front" else 485)
			add_child(node)
			live[view] = node

	func _process(_d: float) -> void:
		for id: String in live:
			var kind: String = skins[skin]
			var steps: Array = pages()[page][1 if id == "front" else 3]
			var now := Timeline.locate(kind, steps, time)
			var action: String = steps[now[0]][0]
			if action == "hold":
				live[id].pose("death", 1.0)
			else:
				var t: float = now[1] / SpiderRig.seconds_of(kind, action)
				live[id].pose(action, fposmod(t, 1.0) if SpiderRig.loops(kind, action) else minf(t, 1.0))
		for r in 2:
			var steps: Array = pages()[page][1 + r * 2]
			var now := Timeline.locate(skins[skin], steps, time)
			for column in 4:
				var dir := COLUMNS[column]
				var base := _base(column, r)
				var goal := base * Transform2D(0.0, DIRS[dir] * FLAT * 0.7071 * SHOT_SPAN)
				var kit: Art = art[skins[skin]]
				kit.cast(under, over, under, over, steps, time, func(_i: int) -> Transform2D: return base, func(_i: int) -> int: return dir,
					func(_i: int) -> Transform2D: return goal, func(_id: String) -> void: pass, sound if column == 1 else null)   # 四个朝向同时出招，只响一份
				kit.stamp_extras(over, base, dir, steps[now[0]][0], now[1], time)
		queue_redraw()
		stage.queue_redraw()

	func _base(column: int, r: int) -> Transform2D:
		return Transform2D(0.0, Vector2(2.0, 2.0), 0.0, Vector2([105, 245, 455, 595][column], 215 + r * 260))

	func _draw() -> void:
		var font := ThemeDB.fallback_font
		draw_rect(Rect2(-200, 0, 1800, 1000), Color("#33383f"))
		draw_string(font, Vector2(20, 34), Data.spider_kind(skins[skin]).name, HORIZONTAL_ALIGNMENT_LEFT, -1, 20)
		var names := ["右下", "左下", "左上", "右上"]
		var k := 2.0
		var kind: String = skins[skin]
		for r in 2:
			var steps: Array = pages()[page][1 + r * 2]
			var action: String = steps[Timeline.locate(kind, steps, time)[0]][0]
			for column in 4:
				var dir := COLUMNS[column]
				var at := _base(column, r).origin
				if action in ["walk", "run"]:
					var heading := DIRS[dir] * FLAT * 0.7071
					var gone := fposmod(time * SpiderRig.speed_of(kind, action), 14.0)
					for i in range(-2, 3):
						var tick := at + heading * (i * 14.0 - gone) * k
						var across := Vector2(heading.x, -heading.y) * 16.0 * k
						draw_line(tick - across, tick + across, Color(1, 1, 1, 0.09), 2.0)
				draw_string(font, at + Vector2(-34, 82), "%s %s" % [pages()[page][r * 2], names[dir]], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(1, 1, 1, 0.8))

	func _draw_spiders() -> void:
		var kind: String = skins[skin]
		for id: String in live:                            # 右侧放大的一只，骨骼线盖在它上面
			var steps: Array = pages()[page][1 if id == "front" else 3]
			var now := Timeline.locate(kind, steps, time)
			art[kind].stamp(stage, Transform2D(0.0, Vector2.ONE * 3.0, 0.0, live[id].position), 0 if id == "front" else 3, steps[now[0]][0], now[1])
		for r in 2:
			var steps: Array = pages()[page][1 + r * 2]
			var now := Timeline.locate(kind, steps, time)
			for column in 4:
				var base := _base(column, r)
				stage.draw_set_transform_matrix(base * Transform2D(0.0, Vector2(1.0, 0.42), 0.0, Vector2(0, 1)))
				stage.draw_circle(Vector2.ZERO, 16.0 * float(Data.spider_kind(kind).scale), Color(0, 0, 0, 0.22))
				art[kind].stamp(stage, base, COLUMNS[column], steps[now[0]][0], now[1])


## 骨骼线，盖在分层骨架上面
class Bones extends Node2D:
	var studio: Studio

	func _process(_d: float) -> void:
		queue_redraw()

	func _draw() -> void:
		for id: String in studio.live:
			var rig: SpiderRig = studio.live[id]
			for name_: String in rig.bones:
				if not name_.begins_with("femur"):
					continue
				var tail := name_.trim_prefix("femur")
				var pts := PackedVector2Array()
				for part: String in ["femur", "tibia", "claw"]:
					pts.append(rig.bones[part + tail].global_position)
				var claw: Bone2D = rig.bones["claw" + tail]
				pts.append(claw.global_transform * Vector2(claw.get_length(), 0))
				draw_polyline(pts, Color("#7fe8ff"), 1.0)
				for p in pts:
					draw_circle(p, 1.6, Color("#ffd86b"))


## 主角身上的特效：谁打中了就报进来，同一种只播一份
class Victim extends Node2D:
	var field: Node2D
	var under := CombatFx.new()
	var over := CombatFx.new()
	var sound := CombatSound.new()                     # 全场共用一份，才管得住同时响几个
	var time := 0.0
	var ailing := {}
	var since := {}                                    # 状态 → 从什么时候中的

	func _process(delta: float) -> void:
		time += delta
		for id: String in ailing:
			over.put(id, Actor.base_at(field, field.run.player.pos), Vector2.RIGHT, time)
			if not since.has(id):
				since[id] = time
			sound.follow(id, id, time - since[id], Actor.base_at(field, field.run.player.pos).origin)
		for id: String in since.keys():
			if not ailing.has(id):
				since.erase(id)
		ailing.clear()


## 蛛巢里的一只，按剧本循环：[动作, 秒数, 朝向, 这一步走多远（单位）]
class Actor extends Node2D:
	var field: Node2D
	var victim: Victim
	var art: Art
	var home: Vector2
	var steps: Array
	var time := 0.0
	var under := CombatFx.new()
	var over := CombatFx.new()

	func _ready() -> void:
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		under.show_behind_parent = true
		add_child(under)
		add_child(over)

	func _foot(index: int, done: float) -> Vector2:
		var foot := home
		for i in index:
			foot += DIRS[steps[i][2]] * 0.7071 * float(steps[i][3])
		return foot + DIRS[steps[index][2]] * 0.7071 * float(steps[index][3]) * done

	func _alpha(now: Array) -> float:
		if steps[now[0]][0] == "hold":
			return clampf((Timeline.length_of(art.kind, steps[now[0]]) - now[1]) * 3.0, 0.0, 1.0)
		if now[0] == 0 and steps[-1][0] == "hold":       # 死过的重新出场，淡入
			return clampf(now[1] * 4.0, 0.0, 1.0)
		return 1.0

	func _process(_d: float) -> void:
		queue_redraw()
		var now := Timeline.locate(art.kind, steps, time)
		var hero: Vector2 = field.run.player.pos
		# 正在喷的跟着蜘蛛走，放出去的留在原地
		var base_of := func(i: int) -> Transform2D: return base_at(field, _foot(i, now[1] / Timeline.length_of(art.kind, steps[i]) if i == now[0] else 1.0))
		art.cast(under, over, victim.under, victim.over, steps, time, base_of, func(i: int) -> int: return steps[i][2],
			func(_i: int) -> Transform2D: return base_at(field, hero), func(id: String) -> void: victim.ailing[id] = true, victim.sound)
		art.stamp_extras(over, base_of.call(now[0]), steps[now[0]][2], steps[now[0]][0], now[1], time, _alpha(now))

	func _draw() -> void:
		var now := Timeline.locate(art.kind, steps, time)
		var step: Array = steps[now[0]]
		var foot := _foot(now[0], now[1] / Timeline.length_of(art.kind, step))
		show_behind_parent = foot.y < field.run.player.pos.y
		var base := base_at(field, foot)
		var alpha := _alpha(now)
		draw_set_transform_matrix(base * Transform2D(0.0, Vector2(1.0, 0.42), 0.0, Vector2(0, 1)))
		draw_circle(Vector2.ZERO, 17.0 * float(Data.spider_kind(art.kind).scale), Color(0.02, 0.02, 0.05, 0.42 * alpha))
		var gain := float(Data.cavern_look().enemy_boost)
		if step[0] == "hurt":
			gain *= 1.5
		art.stamp(self, base, step[2], step[0], now[1], Color(gain, gain, gain, alpha))

	## 以最终像素为单位、站在 foot 上的坐标系
	static func base_at(field_: Node2D, foot: Vector2) -> Transform2D:
		var zoom: float = field_._near(foot) * 2.0
		return Transform2D(0.0, Vector2(zoom, zoom), 0.0, field_.to_screen(foot) - field_.position)


var studio: Studio
var bones: Bones
var actors: Array[Actor] = []
var game: Node
var skins: Array
var book := {}
var clock := 0.0
var only := ""
var shots := ""
var auto_quit := false
var in_cavern := false
var ready_ := false
var shot_at := 0
var held := false
var studio_done := false


func _initialize() -> void:
	call_deferred("_go")


func _go() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			only = arg.trim_prefix("--only=")
		elif arg.begins_with("--shots="):
			shots = arg.trim_prefix("--shots=")
		elif arg == "--quit":
			auto_quit = true
	preload("res://tests/test_saves.gd").isolate("spider2d_preview")
	var rig := Data.spider_rig()
	var art := {}
	skins = rig.kinds.keys()
	for skin: String in skins:
		var kit := Art.new()
		kit.kind = skin
		kit.atlas = ImageTexture.create_from_image(SpiderBaker.bake(skin))
		art[skin] = kit
		book[skin] = pages_of(skin)
		kit.prepare()
	if only != "studio":
		await _build_cavern(art)
	var layer := CanvasLayer.new()
	layer.layer = 120
	root.add_child(layer)
	studio = Studio.new()
	studio.art = art
	studio.book = book
	studio.skins = skins
	studio.position.x = 72.0                  # 录像只录画面中间 960 宽，靠左会被裁
	layer.add_child(studio)
	studio.rebuild()
	bones = Bones.new()
	bones.studio = studio
	layer.add_child(bones)
	bones.z_index = 100
	_show(only == "cavern")
	ready_ = true


func _build_cavern(art: Dictionary) -> void:
	game = Main.instantiate()
	root.add_child(game)
	for i in 3:
		await process_frame
	game.set_physics_process(false)
	var run = game.run
	run.meta.persist = false
	run.start(7)
	run.ui_confirm_latch = false
	run.dungeon.rooms[3].spawned = true
	run.dungeon.rooms[3].pickups.clear()
	run._enter_room(3, run.dungeon.center(3) + Vector2(0, 40))
	run.enemies.clear()
	run.mode = run.Mode.PLAY
	game.battlefield.update_walk_animation(-1)
	game.battlefield.refresh(0.016)
	# 每种演自己的打法，朝向 0 右下 1 左下 2 左上 3 右上；走远了再走回来，循环才接得上
	var acts := {
		"basic": func(dir: int) -> Array: return [["run", 0.84, dir, 130], ["idle", 0.3, dir, 0], ["pounce_windup", 0.0, dir, 0], ["pounce", 0.0, dir, 110], ["pounce_recover", 0.0, dir, 0],
			["idle", 0.4, dir, 0], ["hurt", 0.0, dir, -10], ["idle", 0.3, dir, 0], ["death", 0.0, dir, -12], ["hold", 1.0, dir, 0]],
		"silk": func(dir: int) -> Array: return [["idle", 0.8, dir, 0], ["spit_windup", 0.0, dir, 0], ["spit", 0.0, dir, 0], ["idle", 0.5, dir, 0], ["walk", 1.8, 3, 60], ["walk", 1.8, 1, 60]],
		"rock": func(dir: int) -> Array: return [["walk", 2.0, dir, 64], ["idle", 0.4, dir, 0], ["slam_windup", 0.0, dir, 0], ["slam", 0.0, dir, 12], ["idle", 0.3, dir, 0],
			["block", 0.0, dir, 0], ["block", 0.0, dir, 0], ["idle", 0.8, dir, 0], ["death", 0.0, dir, 0], ["hold", 1.0, dir, 0]],
		"fire": func(dir: int) -> Array: return [["run", 0.84, dir, 120], ["breath_windup", 0.0, dir, 0], ["breath", 1.92, dir, 0], ["idle", 0.6, dir, 0], ["hurt", 0.0, dir, -10],
			["idle", 0.5, dir, 0], ["death", 0.0, dir, -12], ["hold", 1.0, dir, 0]],
		"venom": func(dir: int) -> Array: return [["idle", 0.5, dir, 0], ["spit_windup", 0.0, dir, 0], ["spit", 0.0, dir, 0], ["idle", 0.8, dir, 0], ["run", 0.84, dir, 130],
			["bite_windup", 0.0, dir, 0], ["bite", 0.0, dir, 14], ["idle", 0.4, dir, 0], ["hurt", 0.0, dir, -10], ["death", 0.0, dir, 0], ["hold", 1.0, dir, 0]]}
	var victim := Victim.new()
	victim.field = game.battlefield
	victim.under.show_behind_parent = true
	game.battlefield.add_child(victim.under)
	# [种类, 相对主角的位置, 朝向, 起始秒]
	for spec: Array in [["basic", Vector2(-230, -170), 0, 0.0], ["basic", Vector2(-300, -90), 0, 0.7], ["basic", Vector2(-200, 210), 3, 1.6], ["silk", Vector2(250, -170), 1, 0.0],
			["rock", Vector2(-170, 60), 3, 0.0], ["fire", Vector2(190, 170), 2, 0.5], ["venom", Vector2(330, 60), 2, 1.2]]:
		var actor := Actor.new()
		actor.field = game.battlefield
		actor.victim = victim
		actor.art = art[spec[0]]
		actor.home = run.player.pos + spec[1]
		actor.steps = acts[spec[0]].call(spec[2])
		actor.time = spec[3]
		actor.material = game.battlefield._entity_mat
		game.battlefield.add_child(actor)
		actors.append(actor)
	game.battlefield.add_child(victim)                     # 排在最后：蜘蛛先报谁中了招，它再画
	game.battlefield.add_child(victim.over)
	game.battlefield.add_child(victim.sound)


func _show(cavern: bool) -> void:
	in_cavern = cavern and not actors.is_empty()
	studio.visible = not in_cavern
	bones.visible = not in_cavern
	clock = 0.0


func page_time(kind: String, page: int) -> float:
	if page == 0:
		return 2.2
	return maxf(Timeline.total(kind, book[kind][1][1]), Timeline.total(kind, book[kind][1][3]))


func _pick(skin: int, page: int) -> void:
	if page != studio.page or skin != studio.skin:
		studio.page = page
		studio.time = 0.0
	if skin != studio.skin:
		studio.skin = skin
		studio.rebuild()


func _process(delta: float) -> bool:
	if not ready_:
		return false
	clock += delta
	studio.time += delta
	for actor in actors:
		actor.time += delta
	if auto_quit:
		if not in_cavern:
			# 逐种放两页，每页放到较长的一行播完
			var into := clock
			for i in skins.size():
				for page in 2:
					var span := page_time(skins[i], page)
					if into >= 0.0 and into < span:
						_pick(i, page)
					into -= span
			studio_done = into >= 0.0
		if shots != "" and clock > 0.5 + shot_at * 0.9:
			root.get_texture().get_image().save_png("%s/%s_%d.png" % [shots, "cavern" if in_cavern else "studio", shot_at])
			shot_at += 1
		if (clock > CAVERN_TIME) if in_cavern else studio_done:
			if in_cavern or only == "studio":
				var heard: Dictionary = (actors[0].victim.sound if in_cavern else studio.sound).played
				for path: String in heard:
					print("响过 ", heard[path], " 次 ", path)
				return true
			shot_at = 0
			_show(true)
		return false
	for i in skins.size():
		if Input.is_key_pressed(KEY_1 + i):
			_pick(i, studio.page)
	var turn := int(Input.is_key_pressed(KEY_RIGHT)) - int(Input.is_key_pressed(KEY_LEFT))
	var space := Input.is_key_pressed(KEY_SPACE)
	if (turn != 0 or space) and not held:
		if space:
			_show(not in_cavern)
		else:
			_pick(studio.skin, posmod(studio.page + turn, 2))
	held = turn != 0 or space
	return Input.is_key_pressed(KEY_ESCAPE)
