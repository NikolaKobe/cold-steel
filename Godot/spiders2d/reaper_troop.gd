class_name ReaperTroop
extends Node2D
## 大型 Boss（葬刀蛛、负岳蛛）的画面。葬刀蛛播逐帧像素图（reaper_sprites.gd，enemies.json 里写了 sprites 的都走这条）；负岳蛛用骨架：八个朝向各一副 Spine 骨架，画进离屏画布，再由 battlefield 按前后顺序贴出来。只读 run 的状态，不改玩法。
## 和蜘蛛小怪同一套真像素：画布 1 点就是成品 1 点（游戏里 2 个单位），部件已锁色板、描好墨边，取最近点、不混色，贴的时候对齐屏幕像素。
## 骨架要靠官方 spine-godot 扩展（Godot/bin/，不进仓库，装法见 docs/spine-runtime.md）。没装时 ready_for() 返回 false，battlefield 画回普通多边形。

const VIEWS := ["E", "SE", "S", "SW", "W", "NW", "N", "NE"]      # charge_angle 从 0 起每 45° 一个
const DOT := 2.0                                       # 一个像素多少游戏单位，和主角、小怪一致；Boss 自己画多细看 reaper.dot
const RATE := 24.0                                     # 每秒摆几次姿势。逐帧微调会让像素边闪，像素动画本来就是一格一格的
const RATE_WALK := 16.0
const RATE_IDLE := 10.0
const TILT := 0.4067                                   # 地面前后压扁多少，和骨架的镜头俯角（24 度）一致
const LIMBS := 8                                       # shade.json 每帧的点：六条步足、两条镰臂各 4 个关节，肚子、头，再是每把兵器 2 个
const MIX := 0.10                                      # 换动作时的过渡
const SETTLE := 0.22                                   # 收招回到待机、走路，过渡放长一点
const TURN := 0.06                                     # 转身一格（45°）停多久；出招时快一些，赶在出手前转到位
const TURN_FAST := 0.04
const SPRING := 190.0                                  # 身子的惯性：弹簧的劲和阻尼，与骨架里腹部那根一致
const DAMP := 13.0
const LEAN := 0.07                                     # 最多歪多少（弧度）
const SQUASH := 0.08                                   # 最多压扁多少
## 肚子上五个质点的骨头 → [角频率, 吃进多少冲击]。招式里的变形已经烘焙在动画里，这里只算挨打和走停
const BELLY := {"belly_tail": [14.0, 1.0], "belly_top": [21.0, 0.8], "belly_low": [17.0, 0.7], "belly_L": [19.0, 0.8], "belly_R": [19.0, 0.8]}
const BELLY_DAMP := 0.16                               # 阻尼比，越小晃得越久
const BELLY_MOST := 40.0                               # 最多偏多少（图像像素，12 个是骨架 1 单位）
const BELLY_HIT := 620.0                               # 挨一刀推多快
const MANUAL := 2                                      # SpineConstant.UpdateMode_Manual
const FADE := 0.7                                      # 尸体最后这么久淡出
const STEP_FX := "heavy_landing"                       # 单只步足落地轻震
const LAND_SPREAD := 13.0                              # 跳跃、砸地时每只脚 / 刀尖往两边各多炸一团，隔多少格、晚多久。不放大，像素才和别处一样细
const LAND_LATE := 0.05
const SHADE_ROOM := 150                                # 逐帧图的影子画布四周多留多少格：跳到最高时影子甩得很远
const SLAM_FX := "ground_slam"                         # 跃斩落地与重砸震地
const STEP_AIR_Z := 0.45                               # 脚尖离地超过该高度（骨架单位）视为抬起

static var _bones := {}                                # 骨架目录 → 朝向 → SpineSkeletonDataResource，全场共用
static var _loaders := {}                              # 骨架目录 → 正在读它的线程
var field: Node2D
var sound := CombatSound.new()
var _shows := {}                                       # 敌人 → Show
var colossus := ColossusLook.new()
var _bursts: Array[Dictionary] = []                    # 留在原地的震地特效：{fx, at, offset, age, grow, over}
var _room := -1
var _clock := -1.0
var _serial := 0


class Show:
	var enemy
	var canvas := SubViewport.new()                    # 骨架画进来，每个点非实心即空
	var ground := SubViewport.new()                    # 影子另画一张：要垫在所有角色脚下
	var shade := Shade.new()
	var anchor := Vector2.ZERO                         # 脚下中心在画布的哪个点
	var beat := -1                                     # 上次摆姿势是第几拍，和那时起过了多久、走了多远
	var held := 0.0
	var drift := Vector2.ZERO
	var posed_at := 0.0
	var sprites := {}
	var view := ""
	var act := ""
	var time := 0.0
	var pos := Vector2.ZERO
	var pace := 0.0
	var age := 0.0                                     # 上一帧播到第几秒，用来看哪些事件刚过
	var facing := -1                                   # 画面上朝第几个方向，一格一格追 charge_angle
	var turn := 0.0                                    # 还要多久才能转下一格
	var from_act := ""                                 # 正从哪个动作过渡过来；中途换朝向时照着接上
	var from_time := 0.0
	var mix := 0.0
	var mix_age := 0.0
	var speed := 0.0                                   # 上一帧左右走多快
	var hurt := 0.0
	var lean := Vector2.ZERO                           # x 左右歪多少，y 压扁多少
	var lean_speed := Vector2.ZERO
	var belly := {}                                    # 质点骨头 → [偏移, 速度]，y 朝上
	var cast_at := Vector2.ZERO                        # 脚下中心在影子画布的哪个点
	var dot := 1.0                                     # 画布 1 点贴到游戏里是几个单位
	var skin: ReaperSprites                            # 逐帧图；为空就是用骨架
	var frame := -1
	var leg_air := [false, false, false, false, false, false]   # 六条步足上一拍是否悬空，落地瞬间在脚尖处播轻震


## 照主光投在地上的影子：把三维关节沿光的方向落到地面再连起来，和小怪的影子同一个算法、同样深浅
class Shade extends Node2D:
	var points := PackedVector2Array()                 # 画布坐标
	var rounds: Array[PackedVector2Array] = []
	var dot := 1.0                                     # 骨架 1 单位合几个像素

	func _draw() -> void:
		for shape in rounds:
			draw_colored_polygon(shape, Color.BLACK)
		for i in LIMBS:
			for k in 2:
				draw_line(points[i * 4 + k], points[i * 4 + k + 1], Color.BLACK, dot * (1.9 if i < 6 else 2.8))
			var root := points[i * 4 + 2]              # 末节是爪尖或镰刀，越来越细
			var tip := points[i * 4 + 3]
			var side := (tip - root).normalized().orthogonal() * dot * (0.8 if i < 6 else 1.5)
			if root.distance_to(tip) > 2.0:
				draw_colored_polygon([root - side, root + side, root.lerp(tip, 0.45) + side, tip, root.lerp(tip, 0.45) - side], Color.BLACK)
		for i in range(LIMBS * 4 + 2, points.size(), 2):
			draw_line(points[i], points[i + 1], Color.BLACK, dot * 1.2)


func _ready() -> void:
	add_child(sound)
	colossus.troop = self


func _exit_tree() -> void:
	for dir: String in _loaders:
		_loaders[dir].wait_to_finish()
	_loaders.clear()


static func sprited(spec: Dictionary) -> bool:
	return spec.sprites != ""


static func supported() -> bool:
	return ClassDB.class_exists("SpineSprite") and DisplayServer.get_name() != "headless"


## 八副骨架约 0.7 秒才解析完，放到线程里，进房间不卡。有逐帧图的只备图；spine 为真时一定读骨架（大卡虚影还在用）
static func preload_bones(id := "spider_reaper", spine := false) -> void:
	var spec: Dictionary = DataRegistry.enemy_by_id(id).reaper
	if sprited(spec) and not spine:
		if DisplayServer.get_name() != "headless":
			ReaperSprites.book_of(spec.sprites)
			DataRegistry.boss_shade(spec.poses)
		return
	var dir: String = spec.bones
	if not supported() or _bones.has(dir) or _loaders.has(dir):
		return
	DataRegistry.boss_shade(dir)
	_loaders[dir] = Thread.new()
	_loaders[dir].start(func() -> Dictionary:
		var out := {}
		var atlas: Resource = load(spec.atlas)
		for view: String in VIEWS:
			var data: Object = ClassDB.instantiate("SpineSkeletonDataResource")
			data.set("skeleton_file_res", load(dir + view + ".spine-json"))
			data.set("atlas_res", atlas)
			data.set("default_mix", MIX)
			if not data.call("is_skeleton_data_loaded"):
				push_error("Spine skeleton %s failed to load" % view)
				return {}
			out[view] = data
		return out)


## 读好了的八副骨架，还没读完是空的
static func bones_of(dir: String) -> Dictionary:
	return _bones.get(dir, {})


func showing() -> bool:
	return not _shows.is_empty()


func ready_for(enemy) -> bool:
	return _shows.has(enemy)


static func facing_of(enemy) -> int:
	return posmod(roundi(enemy.charge_angle / (PI / 4.0)), 8)


## 转身：从近的那边一格一格转过去，不直接跳到新朝向
func _turn(enemy, show: Show, dt: float) -> void:
	var goal := facing_of(enemy)
	show.turn = maxf(show.turn - dt, 0.0)
	if show.facing < 0 or enemy.act == "grab_hit":
		show.facing = goal
	elif show.facing != goal and show.turn <= 0.0:
		show.facing = posmod(show.facing + (1 if posmod(goal - show.facing, 8) <= 4 else -1), 8)
		show.turn = TURN if enemy.act == "" else TURN_FAST


## 骨架摆好姿势、算出世界坐标之前插一手，把实时的晃动加到肚子上
func _jiggle(sprite: Object, show: Show) -> void:
	var skeleton: Object = sprite.call("get_skeleton")
	if show.enemy.ai == "colossus":
		colossus.paint(skeleton, show.enemy)
	for bone: String in show.belly:
		var off: Vector2 = show.belly[bone][0]
		off /= 1.0 + off.length() / BELLY_MOST
		var pose: Object = skeleton.call("find_bone", bone).call("get_pose")
		pose.call("set_x", pose.call("get_x") + off.x)
		pose.call("set_y", pose.call("get_y") + off.y)
	if show.enemy.ai == "colossus":
		colossus.stiffen(skeleton, show.enemy)


## 起步、急停、挨打、落地时身子晃一下。以脚下为原点歪和压，脚不离地；只动画面，不动判定
func _sway(enemy, show: Show, moved: Vector2, dt: float, landed: bool) -> void:
	if dt <= 0.0:
		return
	var fine := ceili(dt * 240.0)                      # 一拍可能隔 0.1 秒，弹簧要切细了算
	var speed := moved.x / dt
	show.lean_speed.x -= clampf(speed - show.speed, -120.0, 120.0) * 0.012
	var push := Vector2.ZERO
	if show.act != "" and ReaperAi.time_of(show.act, "leap", ReaperAi.spec_of(enemy)) < 0.0:       # 跃斩的惯性已经算在动画里
		push.x = -clampf(speed - show.speed, -120.0, 120.0) * 1.6
	show.speed = speed
	if enemy.hurt > show.hurt + 0.05:
		var way: Vector2 = field.run.player.pos.direction_to(enemy.pos)
		push += Vector2(way.x, 0.45 - way.y * 0.5) * BELLY_HIT
		show.lean_speed += Vector2(signf(enemy.pos.x - field.run.player.pos.x) * 0.9, -0.7)
	show.hurt = enemy.hurt
	if landed:
		show.lean_speed.y -= 1.4
	for bone: String in BELLY:
		var state: Array = show.belly.get_or_add(bone, [Vector2.ZERO, Vector2.ZERO])
		var w: float = BELLY[bone][0]
		state[1] += push * BELLY[bone][1]
		for i in fine:
			state[1] += (state[0] * -w * w - state[1] * 2.0 * BELLY_DAMP * w) * dt / fine
			state[0] += state[1] * dt / fine
	for i in fine:
		show.lean_speed += (show.lean * -SPRING - show.lean_speed * DAMP) * dt / fine
		show.lean += show.lean_speed * dt / fine
	show.lean = show.lean.clamp(Vector2(-LEAN, -SQUASH), Vector2(LEAN, SQUASH))


func _process(_d: float) -> void:
	var run = field.run
	if not field.visible or run.dungeon.rooms.is_empty():
		return
	if _room != run.room_revision:                     # 这一层有它守关就先把骨架读好，走到门口不用等
		_room = run.room_revision
		_bursts.clear()
		for room in run.dungeon.rooms:
			if room.guard != "" and DataRegistry.enemy_by_id(room.guard).has("reaper"):
				preload_bones(room.guard)
	var dt := clampf(run.time - _clock, 0.0, 0.1) if _clock >= 0.0 else 0.0   # 顿帧和暂停时画面跟着停
	_clock = run.time
	for dir: String in _loaders.keys():
		if not _loaders[dir].is_alive():
			_bones[dir] = _loaders[dir].wait_to_finish()
			_loaders.erase(dir)
	var seen := {}
	for enemy in run.enemies:
		if ReaperAi.rigged(enemy):
			seen[enemy] = true
			preload_bones(enemy.id)
			var spec := ReaperAi.spec_of(enemy)
			if (DisplayServer.get_name() != "headless" and not ReaperSprites.book_of(spec.sprites).is_empty()) if sprited(spec) else not _bones.get(spec.bones, {}).is_empty():
				if not _shows.has(enemy):
					_shows[enemy] = _open(ReaperAi.spec_of(enemy), enemy)
				_follow(enemy, _shows[enemy], dt)
	for enemy in _shows.keys():
		if not seen.has(enemy):
			_shows[enemy].canvas.queue_free()
			_shows[enemy].ground.queue_free()
			_shows.erase(enemy)
	colossus.tick(dt)
	_tick_bursts(dt)


func _open(spec: Dictionary, enemy) -> Show:
	var show := Show.new()
	show.enemy = enemy
	show.dot = spec.dot
	var dot: float = spec.scale / spec.dot
	var span: Rect2 = spec.span
	if sprited(spec):
		var meta: Dictionary = ReaperSprites.book_of(spec.sprites).meta
		show.dot = meta.dot
		dot = spec.scale / show.dot
		span = Rect2(-meta.anchor[0] / dot, -meta.anchor[1] / dot, meta.size[0] / dot, meta.size[1] / dot)
	for view: SubViewport in [show.canvas, show.ground]:
		view.size = Vector2i((span.size * dot).ceil())
		view.transparent_bg = true
		view.disable_3d = true
		view.render_target_update_mode = SubViewport.UPDATE_ONCE
		add_child(view)
	show.anchor = (-span.position * dot).round()
	show.cast_at = show.anchor
	show.shade.dot = dot
	show.ground.add_child(show.shade)
	show.pos = enemy.pos
	if sprited(spec):
		show.ground.size += Vector2i.ONE * SHADE_ROOM * 2
		show.cast_at += Vector2.ONE * SHADE_ROOM
		show.skin = ReaperSprites.new()
		show.skin.setup(spec.sprites, func(act: String, time: float, facing: int) -> Array: return _joints(spec, act, time, facing))
		show.skin.position = show.anchor
		show.canvas.add_child(show.skin)
		return show
	var hard := ShaderMaterial.new()
	hard.shader = preload("res://spiders2d/colossus_pixel.gdshader") if enemy.ai == "colossus" else preload("res://spiders2d/reaper_pixel.gdshader")
	for view: String in VIEWS:
		var sprite: Node2D = ClassDB.instantiate("SpineSprite")
		sprite.set("skeleton_data_res", _bones[spec.bones][view])
		sprite.set("update_mode", MANUAL)
		sprite.set("normal_material", hard)
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		sprite.scale = Vector2.ONE * dot / float(DataRegistry.spider_boss().ppu)
		sprite.position = show.anchor
		sprite.visible = false
		sprite.connect("before_world_transforms_change", _jiggle.bind(show))
		show.canvas.add_child(sprite)
		show.sprites[view] = sprite
	return show


## 这一刻的三维关节；换动作的过渡里和上一个动作的姿势掺着算
func _joints(spec: Dictionary, act: String, time: float, facing := 0) -> Array:
	var shades := DataRegistry.boss_shade(spec.poses)
	if sprited(spec):                                  # 和画面取同一帧。走路的步幅按朝向补过透视，每个朝向一套
		var now := ReaperSprites.frame_at(spec.sprites, act, time)
		return shades.moves["walk_%d" % facing if now.act == "walk" else now.act][now.frame]
	var frames: Array = shades.moves[act]
	var at := roundi(time * float(shades.fps))
	return frames[posmod(at, frames.size()) if ReaperAi.move_of(act, spec).loop else clampi(at, 0, frames.size() - 1)]


func _cast(show: Show, act: String, time: float) -> void:
	var spec := ReaperAi.spec_of(show.enemy)
	var now := _joints(spec, act, time, show.facing)
	var before := _joints(spec, show.from_act, show.from_time, show.facing) if show.from_act != "" and show.mix_age < show.mix else now
	var part := clampf(show.mix_age / maxf(show.mix, 0.001), 0.0, 1.0)
	var light := SpiderBaker.light()
	var turn := show.facing * PI / 4.0
	var on := func(at: Vector3) -> Vector2:
		return (Vector2(at.x, at.y).rotated(turn) + light * at.z) * Vector2(1.0, TILT) * show.shade.dot + show.cast_at
	var points := PackedVector2Array()
	var middles: Array[Vector3] = []
	for i in range(0, now.size(), 3):
		var at := Vector3(before[i], before[i + 1], before[i + 2]).lerp(Vector3(now[i], now[i + 1], now[i + 2]), part) * 0.1
		at.z = maxf(at.z, 0.0)
		points.append(on.call(at))
		if i / 3 in [LIMBS * 4, LIMBS * 4 + 1]:
			middles.append(at)
	show.shade.points = points
	show.shade.rounds.clear()
	if show.skin != null:
		_flesh_out(show, points, now, on)
		show.shade.queue_redraw()
		return
	for i in 2:                                        # 肚子和头
		var ring := PackedVector2Array()
		for k in 20:
			var off := Vector2.from_angle(TAU * k / 20.0) * ([Vector2(12.0, 9.4), Vector2(7.0, 5.6)][i] as Vector2)
			ring.append(on.call(middles[i] + Vector3(off.x, off.y, 0.0)))
		show.shade.rounds.append(ring)
	show.shade.queue_redraw()


## 逐帧图那只的影子：肚子、胸、头各有厚度，整团投到地上再连起来，离地时中间也不断开。尺寸按模型量的（骨架单位）
func _flesh_out(show: Show, points: PackedVector2Array, row: Array, on: Callable) -> void:
	var belly := ReaperSprites.joint(row, LIMBS * 4) + Vector3(-3.0, 0.0, 2.4)
	var head := ReaperSprites.joint(row, LIMBS * 4 + 1)
	var blob := func(at: Vector3, size: Vector3) -> PackedVector2Array:
		var out := PackedVector2Array()
		for i in 16:
			for tilt: float in [-0.8, 0.0, 0.8]:
				var side := Vector2.from_angle(TAU * i / 16.0) * cos(tilt)
				var spot := at + Vector3(side.x, side.y, sin(tilt)) * size
				out.append(on.call(Vector3(spot.x, spot.y, maxf(spot.z, 0.0))))
		return out
	show.shade.rounds.append(Geometry2D.convex_hull(blob.call(belly, Vector3(16.5, 13.3, 12.0))))
	var chest: PackedVector2Array = blob.call(head, Vector3.ONE * 5.0)      # 头、八条肢体的根、腰包成一块
	chest.append_array(blob.call(belly.lerp(head, 0.35), Vector3.ONE * 7.0))
	for limb in LIMBS:
		chest.append_array(blob.call(ReaperSprites.joint(row, limb * 4), Vector3.ONE * 2.0))
	show.shade.rounds.append(Geometry2D.convex_hull(chest))
	for i in range(LIMBS * 4 + 2, points.size(), 2):   # 背上的刀从肚子里长出来
		var middle: Vector2 = on.call(belly)
		var far := i if points[i].distance_to(middle) > points[i + 1].distance_to(middle) else i + 1
		points[i] = points[far]
		points[i + 1] = middle
	show.shade.points = points


## 现在该播哪个动作；出招和死亡按规则的秒数播，走路按实际走速播，脚才不打滑
func _follow(enemy, show: Show, dt: float) -> void:
	var spec := ReaperAi.spec_of(enemy)
	var moves := DataRegistry.boss_moves(spec.moves)
	var moved: Vector2 = enemy.pos - show.pos
	if dt > 0.0:
		show.pace = lerpf(show.pace, ReaperAi.to_ground(moved, spec).length() / dt, 1.0 - exp(-12.0 * dt))
		show.pos = enemy.pos
	var act: String = enemy.act
	var time: float = enemy.act_age
	var stride := {}                                   # 走路一圈几秒、每秒走多远（像素）
	if show.skin != null:
		stride = show.skin.book.meta.walk
	if enemy.hp <= 0.0:
		act = ReaperAi.act_for(enemy, "death")
		time = minf(DataRegistry.enemy(enemy.type).death_time - enemy.death, moves[act].seconds - 0.001)
	elif act == "":
		act = ReaperAi.act_for(enemy, "walk" if show.pace > (8.0 if show.act.ends_with("walk") else 20.0) else "idle")
		time = show.time if show.act == act else 0.0
		time += dt * (clampf(show.pace / (stride.speed if not stride.is_empty() else moves[act].pace * spec.scale), 0.4, 2.0) if moves[act].has("pace") else 1.0)
	_turn(enemy, show, dt)
	if show.act != act:
		_serial += 1
	if enemy.hp > 0.0 and act.ends_with("walk"):
		if show.act != act:
			show.leg_air.fill(false)
	else:
		show.leg_air.fill(false)
	if act == enemy.act or enemy.hp <= 0.0:
		_sing(enemy, show, spec, act, show.age if show.act == act else -1.0, time)
	show.mix_age += dt
	show.held += dt
	show.drift += moved
	var rate := RATE
	if enemy.act == "" and enemy.hp > 0.0 and enemy.hurt <= 0.0 and show.lean.length() < 0.01:
		rate = RATE_WALK if act.ends_with("walk") else RATE_IDLE
	if show.skin != null:                              # 逐帧图每帧都是画好的，按原速播
		_play(enemy, show, spec, act, time)
		return
	var beat := floori(_clock * rate)
	if show.act == act and show.view == VIEWS[show.facing] and beat == show.beat:
		show.time = time
		show.age = time
		return
	show.beat = beat
	var view: String = VIEWS[show.facing]
	var sprite: Node2D = show.sprites[view]
	var state: Object = sprite.call("get_animation_state")
	var fresh := show.view != view
	var step := maxf(show.held, 0.0001)
	if show.act != act:
		show.posed_at = -1.0
	if show.act != act:
		show.from_act = show.act
		show.from_time = show.time
		show.mix_age = 0.0
		show.mix = SETTLE if enemy.act == "" and enemy.hp > 0.0 else MIX
		if act == "grab_hit":                          # 被钉的主角这一帧才出现，过渡会让他从脚下滑过来
			show.mix = 0.0
		show.age = -1.0
	if fresh:                                          # 换朝向是换一副骨架：先摆回过渡前的姿势，再接着过渡
		if show.sprites.has(show.view):
			show.sprites[show.view].visible = false
		sprite.visible = true
		state.call("clear_tracks")
		sprite.call("get_skeleton").call("set_to_setup_pose")
		if show.from_act != "" and show.mix_age < show.mix:
			state.call("set_animation", show.from_act, bool(moves[show.from_act].loop), 0).call("set_track_time", show.from_time)
			sprite.call("update_skeleton", 0.0)
	if fresh or show.act != act:
		var entry: Object = state.call("set_animation", act, bool(moves[act].loop), 0)
		entry.call("set_mix_duration", show.mix)
		entry.call("set_mix_time", maxf(show.mix_age - step, 0.0))
	var track: Object = state.call("get_track", 0)
	track.call("set_track_time", maxf(time - step, 0.0))
	sprite.call("update_skeleton", step)
	var land := ReaperAi.time_of(act, "land", spec)
	_sway(enemy, show, show.drift, show.held, land > show.posed_at and land <= time and land >= 0.0)
	var size: float = spec.scale / spec.dot / float(DataRegistry.spider_boss().ppu)
	var lean := show.lean * (1.0 - 0.8 * ColossusLook.hardness(enemy)) if enemy.ai == "colossus" else show.lean      # 石头不会被压扁
	sprite.skew = lean.x
	sprite.scale = Vector2(1.0 - lean.y * 0.5, 1.0 + lean.y) * size
	_cast(show, act, time)
	if enemy.hp > 0.0 and act.ends_with("walk"):
		_check_footfalls(enemy, spec, show, act, fposmod(time, float(moves[act].seconds)))
	show.canvas.render_target_update_mode = SubViewport.UPDATE_ONCE
	show.ground.render_target_update_mode = SubViewport.UPDATE_ONCE
	show.held = 0.0
	show.drift = Vector2.ZERO
	show.posed_at = time
	show.view = view
	show.act = act
	show.time = time
	show.age = time


## 逐帧图：换到这一刻的那一帧，顺带看这几帧里哪只脚落了地
func _play(enemy, show: Show, spec: Dictionary, act: String, time: float) -> void:
	var at := ReaperSprites.frame_at(spec.sprites, act, time)
	var land := ReaperAi.time_of(act, "land", spec)
	_sway(enemy, show, show.drift, show.held, land > show.posed_at and land <= time and land >= 0.0 and show.act == act)
	show.held = 0.0
	show.drift = Vector2.ZERO
	var raged: bool = enemy.raged and (act != "phase2_enter" or time >= ReaperAi.time_of(act, "phase2", spec))
	var fresh: bool = show.act != act or show.frame != at.frame or show.view != VIEWS[show.facing]
	if enemy.hp > 0.0 or act.ends_with("death"):
		_tread(enemy, show, spec, act, at)
	show.mix = 0.0                                     # 影子跟着画面切，不过渡
	show.skin.show_frame(act, at, show.facing, raged, field.run.player.held)
	show.skin.skew = show.lean.x                       # 只左右歪；压扁会把像素挤掉一行
	if fresh:
		_cast(show, act, time)
		show.ground.render_target_update_mode = SubViewport.UPDATE_ONCE
	show.canvas.render_target_update_mode = SubViewport.UPDATE_ONCE
	show.posed_at = time
	show.view = VIEWS[show.facing]
	show.act = act
	show.frame = at.frame
	show.time = time
	show.age = time


## 逐帧图的落脚尘土：哪一帧哪只脚从空中踩实，导出时按脚底离地高度算好了（frames.json 的 steps）；位置取那一帧的脚尖
func _tread(enemy, show: Show, spec: Dictionary, act: String, at: Dictionary) -> void:
	var steps: Array = show.skin.book.meta.steps.get(at.act, [])
	if at.act == "walk":
		steps = steps[show.facing]
	var before: int = show.frame if show.act == act else (at.frame if at.loop else -1)
	var landing := ReaperAi.time_of(act, "land", spec)
	for step: Array in steps:
		var hit: int = int(step[0])
		if (posmod(hit - before - 1, at.count) < posmod(at.frame - before, at.count)) if at.loop else (hit > before and hit <= at.frame):
			var key := "walk_%d" % show.facing if at.act == "walk" else str(at.act)
			var spot := _foot(DataRegistry.boss_shade(spec.poses).moves[key][hit], int(step[1]) * 4 + ReaperSprites.LEG_TIP, show)
			var dive: bool = landing >= 0.0 and absf(float(hit) / show.skin.book.meta.fps * time_scale(at, act) - landing) < 0.05      # 六只脚一起从空中砸下来
			if dive:
				_thud(enemy.leap_to, spot)
			else:
				burst(STEP_FX, enemy.pos, 1.0, spot)


## 一阶段的 1 秒在这个动作里合几秒
static func time_scale(at: Dictionary, act: String) -> float:
	var moves := DataRegistry.boss_moves()
	return 1.0 if at.act == "walk" else float(moves[act].seconds) / float(moves[at.act].seconds)


## 某个关节正下方的地面，离脚下中心多少个像素格
func _foot(row: Array, index: int, show: Show) -> Vector2:
	return ReaperSprites.flat(ReaperSprites.joint(row, index) * Vector3(1.0, 1.0, 0.0), show.facing, show.shade.dot).round()


## 起跳蹬地、刀尖扎地时的尘土
func _kick_up(enemy, show: Show, spec: Dictionary, act: String, e: Dictionary) -> void:
	var row := _joints(spec, act, float(e.t), show.facing)
	if e.name == "leap":
		for leg in 6:
			burst(STEP_FX, enemy.leap_from, 1.0, _foot(row, leg * 4 + ReaperSprites.LEG_TIP, show))
	elif e.name == "stuck_on" or (e.name == "slam" and act == "phase2_enter"):
		for side: String in (["R"] if e.name == "stuck_on" else ["R", "L"]):
			_thud(enemy.pos, _foot(row, ReaperSprites.ARM[side] * 4 + 3, show))


## 重重砸在地上的一点：中间一团，紧接着两边各一团
func _thud(at: Vector2, spot: Vector2) -> void:
	for side: float in [0.0, -1.0, 1.0]:
		burst(STEP_FX, at, 1.0, spot + Vector2(LAND_SPREAD * side, -2.0 * absf(side)))
		_bursts[-1].age = -LAND_LATE * absf(side)


## 招式事件对应的声音与震地特效，声音配在 enemies.json 的 reaper.sounds
func _sing(enemy, show: Show, spec: Dictionary, act: String, before: float, now: float) -> void:
	for e: Dictionary in ReaperAi.move_of(act, spec).events:
		if e.t > before and e.t <= now:
			if spec.sounds.has(e.name):
				sound.follow("reaper_" + e.name, [enemy, _serial, e.t], 0.0, enemy.pos, true, spec.sounds[e.name])
			if enemy.ai == "colossus":
				colossus.cue(enemy, e.name)
			elif e.name == "land" or e.name == "slam":
				burst(SLAM_FX, enemy.leap_to if e.name == "land" else enemy.pos)      # 和伤害圈同一个圆心
			if show.skin != null:
				_kick_up(enemy, show, spec, act, e)


## 按 shade.json 六条步行腿的真实脚尖 z 高度，在悬空落回地面的那一拍精确触发单脚轻震
func _check_footfalls(enemy, spec: Dictionary, show: Show, act: String, time: float) -> void:
	var joints := _joints(spec, act, time)
	var turn := show.facing * PI / 4.0
	var dot: float = spec.scale / DOT
	for leg in 6:
		var j := (leg * 4 + 3) * 3
		var tip := Vector3(joints[j], joints[j + 1], joints[j + 2]) * 0.1
		var airborne := tip.z > STEP_AIR_Z
		if show.leg_air[leg] and not airborne:
			var off := (Vector2(tip.x, tip.y).rotated(turn) * Vector2(1.0, TILT) * dot).round()
			burst(STEP_FX, enemy.pos, 1.0, off)
		show.leg_air[leg] = airborne


## 在地上放一个特效，放完自己没。grow 放大几倍，offset 是画面上的像素，over 盖在角色上面
func burst(fx: String, at: Vector2, grow := 1.0, offset := Vector2.ZERO, over := false) -> void:
	_bursts.append({"fx": fx, "at": at, "offset": offset, "age": 0.0, "grow": grow, "over": over})


func _tick_bursts(dt: float) -> void:
	if _bursts.is_empty():
		return
	var troop = field.spiders if field != null else null
	for i in range(_bursts.size() - 1, -1, -1):
		var row := _bursts[i]
		row.age += dt
		if row.age >= CombatFx.seconds_of(row.fx):
			_bursts.remove_at(i)
			continue
		if troop != null:
			(troop.over if row.over else troop.under).put(row.fx, troop.grid_at(row.at) * Transform2D(0.0, Vector2.ONE * row.grow, 0.0, row.offset), Vector2.RIGHT, row.age, 1.0, troop.blur_at(row.at))


## 由 battlefield._draw 叫。对齐像素、提亮都和小怪一样；只是不跟着远近虚化：它是这一场的主角，要一直看得清
## 画面上身子连镰臂有多宽（地图像素）：高物遮挡 / X 光剪影的判定半宽（和受击半径同一量级）
func half_width(enemy) -> float:
	# 用判定半径（葬刀蛛 spec.hurt_radius=66）估视觉半宽：身子 / 镰臂比碰撞圈略宽一点
	return float(ReaperAi.spec_of(enemy).get("hurt_radius", 60.0)) * 1.25


func draw_enemy(on: CanvasItem, enemy) -> void:
	if not _shows.has(enemy):
		return
	var gain := float(field.cavern.look.enemy_boost) if field.cavern != null else 1.0
	gain *= 1.0 + 0.5 * clampf(enemy.hurt / 0.22, 0.0, 1.0)
	var a: float = _alpha(enemy)
	# 站在身前高物后面：打包成「只挖空不虚化」（COVER_ONLY 避免着色器走 soften 裁掉贴图边缘 6px）
	if field.cavern != null and field.cavern.covers(enemy.pos, half_width(enemy)):
		a = SpiderArt.pack_alpha(a, SpiderArt.COVER_ONLY)
	var tint := SpiderArt.pack_flash(Color(gain, gain, gain, a), field.combat_feedback.flash_of(enemy) * field.BIG_FLASH)
	if enemy.ai != "colossus":
		_stamp(on, enemy, _shows[enemy].canvas, tint, field.combat_feedback.jolt_of(enemy))
		return
	colossus.draw_held(on, enemy, true)
	if not ColossusAi.buried(enemy):
		var view: SubViewport = _shows[enemy].canvas
		var cut := ColossusLook.cut_of(enemy, view.size, _shows[enemy].anchor)
		if cut.is_empty():
			_stamp(on, enemy, view, tint, field.combat_feedback.jolt_of(enemy))
		else:                                          # 只贴洞口以上的部分
			var uvs := PackedVector2Array()
			for point in cut:
				uvs.append((point + _shows[enemy].anchor) / Vector2(view.size))
			on.draw_set_transform_matrix(field.spiders.grid_at(enemy.pos, ReaperAi.spec_of(enemy).dot))
			on.draw_colored_polygon(cut, tint, uvs, view.get_texture())
	colossus.draw_held(on, enemy, false)


## 被身前高物挡住的剪影：X 光层用（白色贴图，着色器按高物层 alpha 只留被挡像素）
func draw_xray(on: CanvasItem, enemy) -> void:
	if not _shows.has(enemy):
		return
	var tint := Color(1.0, 1.0, 1.0, _alpha(enemy))
	if enemy.ai == "colossus":
		if ColossusAi.buried(enemy):
			return
		var view: SubViewport = _shows[enemy].canvas
		var cut := ColossusLook.cut_of(enemy, view.size, _shows[enemy].anchor)
		if not cut.is_empty():
			var uvs := PackedVector2Array()
			for point in cut:
				uvs.append((point + _shows[enemy].anchor) / Vector2(view.size))
			on.draw_set_transform_matrix(field.spiders.grid_at(enemy.pos, ReaperAi.spec_of(enemy).dot))
			on.draw_colored_polygon(cut, tint, uvs, view.get_texture())
			return
	_stamp(on, enemy, _shows[enemy].canvas, tint)


## 在天上飞的石头，盖在所有角色上面
func draw_rocks(on: CanvasItem) -> void:
	colossus.draw_rocks(on)


## 影子，在任何角色之前画
func draw_shades(on: CanvasItem) -> void:
	for enemy in _shows:
		if enemy.ai == "colossus" and (ColossusAi.buried(enemy) or enemy.act in ColossusAi.PEEK):   # 在土里
			continue
		var alpha := SpiderTroop.SHADE * _alpha(enemy)
		_stamp(on, enemy, _shows[enemy].ground, Color(0.0, 0.0, 0.0, SpiderArt.pack_alpha(alpha, 0.6) if field.cavern != null and field.cavern.fplus else alpha))


func _alpha(enemy) -> float:
	return clampf(enemy.death / FADE, 0.0, 1.0) if enemy.hp <= 0.0 else 1.0


func _stamp(on: CanvasItem, enemy, view: SubViewport, tint: Color, jolt := Vector2.ZERO) -> void:
	# 打包透明度：软半径 < 7.99 是景深虚化（取样要外扩 SOFT_PAD）；>= 7.99 只是高物遮挡挖空，不外扩
	var pad := Vector2.ZERO
	if tint.a > 1.5:
		var code_r: float = (floor(tint.a * 0.5) - 1.0) / 8.0
		if code_r < 7.99:
			pad = Vector2.ONE * SpiderArt.SOFT_PAD
	var size := Vector2(view.size) + pad * 2.0
	var middle: Vector2 = _shows[enemy].cast_at if view == _shows[enemy].ground else _shows[enemy].anchor
	on.draw_set_transform_matrix(field.spiders.grid_at(enemy.pos + jolt, _shows[enemy].dot))
	on.draw_texture_rect_region(view.get_texture(), Rect2(-middle - pad, size), Rect2(-pad, size), tint)


## 地上的预警：形状就是判定范围，越填越满；判定打开的瞬间变红
func draw_marks(on: Node2D) -> void:
	colossus.draw_rock_marks(on)
	for enemy in field.run.enemies:
		if enemy.ai == "colossus" and enemy.hp > 0.0 and enemy.act != "":
			colossus.draw_marks(on, enemy)
		if enemy.ai != "reaper" or enemy.hp <= 0.0 or enemy.act == "":
			continue
		var spec := ReaperAi.spec_of(enemy)
		var mark := {}
		var hot := 0.0
		for e: Dictionary in ReaperAi.move_of(enemy.act).events:
			if e.t > enemy.act_age:
				if e.name == "hit_on" and not mark.is_empty():
					hot = e.t
				if e.name in ["hit_on", "hit_off"]:
					break
			elif e.name in ["telegraph", "hit_on"]:
				mark = e
			elif e.name == "hit_off":
				mark = {}
		if mark.is_empty():
			continue
		var landing: float = ReaperAi.time_of(enemy.act, "land")
		var at: Vector2 = enemy.leap_to if landing >= 0.0 and enemy.act_age < landing else enemy.pos
		on.plant(at)
		# 跃斩落地前额外画出震荡波预警圈（与 enemies.json slam_wave.radius 一致）
		var wave: Dictionary = spec.get("slam_wave", {})
		if landing >= 0.0 and enemy.act_age < landing and not wave.is_empty():
			var ring := PackedVector2Array()
			var r := float(wave.radius)
			var k := clampf(enemy.act_age / maxf(landing, 0.01), 0.05, 1.0)
			for i in 41:
				ring.append(at + ReaperAi.to_map(Vector2.from_angle(TAU * i / 40.0) * r, spec))
			var fill := PackedVector2Array()
			for i in 40:
				fill.append(at + ReaperAi.to_map(Vector2.from_angle(TAU * i / 40.0) * r * k, spec))
			on.draw_colored_polygon(fill, Color(spec.warn, 0.08))
			on.draw_polyline(ring, Color(spec.warn, 0.42), 1.5)
		var full := _outline(mark, enemy.charge_angle, spec, at, 1.0)
		var k := clampf((enemy.act_age - mark.t) / maxf(hot - mark.t, 0.01), 0.05, 1.0)
		paint_mark(on, full, _outline(mark, enemy.charge_angle, spec, at, k), spec, mark.name == "hit_on")


## 所有 Boss 的预警都这么画：full 是判定范围，filled 从中间往外铺满它；hit 是判定打开的那一刻，整块变红
static func paint_mark(on: Node2D, full: PackedVector2Array, filled: PackedVector2Array, spec: Dictionary, hit: bool) -> void:
	if hit:
		on.draw_colored_polygon(full, Color(spec.hot, 0.30))
	else:
		on.draw_colored_polygon(full, Color(spec.warn, 0.10))
		if not filled.is_empty():
			on.draw_colored_polygon(filled, Color(spec.warn, 0.16))
	var edge := full.duplicate()
	edge.append(full[0])
	on.draw_polyline(edge, Color(spec.hot if hit else spec.warn, 0.6), 1.5)


func _outline(shape: Dictionary, angle: float, spec: Dictionary, at: Vector2, k: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var reach: float = shape.reach * k
	if shape.shape == "line":
		var half: float = shape.width * 0.5
		out = [Vector2(0, -half), Vector2(reach, -half), Vector2(reach, half), Vector2(0, half)]
	else:
		var n := int(ceilf(shape.degrees / 7.5))
		if shape.degrees < 359.0:
			out.append(Vector2.ZERO)
		for i in n + 1:
			out.append(Vector2.from_angle(deg_to_rad(shape.facing + shape.degrees * (float(i) / n - 0.5))) * reach)
	for i in out.size():
		out[i] = at + ReaperAi.to_map(out[i].rotated(angle) * spec.scale, spec)
	return out
