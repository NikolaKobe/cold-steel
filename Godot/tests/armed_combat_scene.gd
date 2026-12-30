extends SceneTree

const Run = preload("res://run.gd")
const KatanaRig = preload("res://katana_rig.gd")
const ArmedMotion = preload("res://armed_motion.gd")
const STEP := 1.0 / 120.0
const AIM := 0.28
const DODGE_DRIFT := 0.01                # 闪避时主角在移动，透视下的屏幕朝向会偏零点几度

var game: Node
var failed := false
var previews: Array[Image] = []
var preview_path := ""

func _initialize() -> void:
	call_deferred("_test")

func _check(condition: bool, message: String) -> void:
	if not condition:
		failed = true
		push_error(message)

func _reset(classic: bool) -> void:
	game.run.start(4567)
	game.run.enemies.clear()
	game.run.player.level = 12
	game.run.player.crit = 0.0
	game.combat_feedback.clear()
	game.battlefield.armed_motion_enabled = not classic
	game.battlefield.update_walk_animation(-1)
	game.battlefield.refresh(STEP)
	game.battlefield.place(Vector2.ZERO)     # 主循环停着，镜头要自己摆；不然主角在画面外，透视换算会失真

func _tick(move := Vector2.ZERO, aim := AIM, held := false, sprint := false, attack := false,
		dash := false, restart := false, confirm := false) -> void:
	var run: Run = game.run
	var revision := run.room_revision
	var dt: float = game.combat_feedback.advance(STEP)
	run.tick(dt, move, run.player.pos + Vector2.from_angle(aim) * 240.0,
		attack, confirm, false, false, restart, 0, dash, sprint, held)
	if dt > 0.0:
		game.battlefield.update_walk_animation(revision)
	game.battlefield.refresh(STEP)
	game.battlefield.place(Vector2.ZERO)

func _render_pose(label: String, preview := false, classic := false) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	if not classic:
		var motion: Node = game.battlefield.armed_motion
		var pixels: Image = motion.pixel_view.get_texture().get_image()
		var bounds := pixels.get_used_rect()
		_check(motion.ready_to_draw and bounds.has_area(), label + " did not render")
		_check(Rect2i(Vector2i.ONE, pixels.get_size() - Vector2i(2, 2)).encloses(bounds), label + " clipped the model")
	if preview and not preview_path.is_empty():
		var center := Vector2i(game.run.player.pos.round())
		previews.append(root.get_texture().get_image().get_region(Rect2i(center - Vector2i(76, 78), Vector2i(152, 112))))

func _check_defeat_grounding(motion: ArmedMotion) -> void:
	var hips := motion._skeleton.to_global(motion._skeleton.get_bone_global_pose(motion._pelvis).origin)
	_check(hips.y - ArmedMotion.FLOOR_HEIGHT < 0.25, "Defeat hips stayed too far above the floor")
	var to_shadow := motion.defeat_shadow_transform().affine_inverse()
	var pixels := motion.pixel_view.get_texture().get_image()
	var bounds := pixels.get_used_rect()
	var scale := ArmedMotion.SIZE / Vector2(pixels.get_size())
	for y in range(bounds.position.y, bounds.end.y):
		for x in range(bounds.position.x, bounds.end.x):
			var point := (Vector2(x, y) + Vector2(0.5, 0.5)) * scale - ArmedMotion.ANCHOR
			if (to_shadow * point).length_squared() <= 0.86 ** 2 and pixels.get_pixel(x, y).a > 0.5:
				return
	_check(false, "The grounded shadow is detached from the rendered body")

func _attack(move: int, classic: bool) -> Array[int]:
	_reset(classic)
	var run: Run = game.run
	var reverse := AIM + PI
	if move == 0:
		for i in 18:
			_tick(Vector2.from_angle(AIM), reverse, false, true)
		if not classic:
			_check(game.battlefield.armed_motion._clip == &"Armed_Run", "Reverse attack did not start in sprint")
	var aim := reverse if move == 0 else AIM
	var enemy := Run.Enemy.new()
	enemy.type = Run.EnemyType.CORPSE
	enemy.hp = 250.0
	enemy.max_hp = enemy.hp
	enemy.pos = run.player.pos + Vector2.from_angle(run._fan_angle(run.player.pos, aim)) * 38.0      # 瞄准角是屏幕方向
	enemy.damage = 0.0
	enemy.contact = 999.0
	enemy.speed = 0.0
	run.enemies.append(enemy)
	run.player.next_move = move
	run.player.last_attack = run.time
	var sprint := move == 0
	var travel := Vector2.from_angle(AIM) if sprint else Vector2.ZERO
	_tick(travel, aim, false, sprint, true)
	_check(run.swing.active and run.swing.move == move, "Normal input did not start move %d" % move)
	var motion: Node = game.battlefield.armed_motion
	var clips := ["Regular_A", "Regular_B", "Regular_C"]
	var contact_tick := -1
	var release_tick := -1
	var frozen_ticks := 0
	var frames := 0
	var preview_phase := 0
	var thresholds := [0.08, 0.14, 0.22, 0.30, 0.40, 0.52, 0.64, 0.80]
	var contact: float = Run.Data.move(move).contact_start
	while run.swing.active and frames < 420:
		var progress := run.swing_progress()
		if not classic:
			_check(String(motion._clip) == clips[move], "Unexpected clip at move %d: %s" % [move, motion._clip])
			if move == 0 and progress >= contact:
				_check(absf(angle_difference(motion._heading, run.swing.angle)) < .001, "Reverse slash turned after contact")
		if preview_phase < thresholds.size() and progress >= thresholds[preview_phase]:
			if not classic or not preview_path.is_empty():
				await _render_pose(clips[move], true, classic)
			preview_phase += 1
		if enemy in run.swing.hits and contact_tick == -1:
			contact_tick = frames
			_check(progress >= contact and (progress - contact) <= STEP / Run.Data.move(move).duration + .0001,
				"Damage timing diverged from moves.json for move %d" % move)
		if run.swing.fired and release_tick == -1:
			release_tick = frames
			var release_at: float = float(Run.Data.move(move).wave_release)
			_check(progress > release_at and not run.waves.is_empty(), "Wave timing diverged")
			# 剑气吸附到最近的八方向，再换算成地面方向
			var octant := roundf(run.swing.angle / (PI / 4.0)) * PI / 4.0
			_check(absf(angle_difference(run.waves[0].velocity.angle(), run._fan_angle(run.player.pos, octant))) < .001, "Wave aim diverged")
		var elapsed := run.swing.elapsed
		var heading: float = motion._heading if not classic else 0.0
		var playhead: float = motion._animation.current_animation_position if not classic else 0.0
		_tick(travel if frames < 3 else Vector2.ZERO, aim + 1.1, false, sprint and frames < 3)
		if is_equal_approx(run.swing.elapsed, elapsed):
			frozen_ticks += 1
			if not classic:
				_check(is_equal_approx(playhead, motion._animation.current_animation_position)
					and is_equal_approx(heading, motion._heading), "Pose advanced during hit stop")
		frames += 1
	_check(contact_tick >= 0 and frozen_ticks > 0 and not run.swing.active, "Missing hit, hit stop or recovery for move %d (contact=%d frozen=%d active=%s frames=%d hits=%d)" % [move, contact_tick, frozen_ticks, str(run.swing.active), frames, run.swing.hits.size()])
	_check((release_tick >= 0) == (move == 2), "Unexpected projectile for move %d" % move)
	if not classic:
		_check(motion.ready_to_draw and String(motion._clip) != clips[move], "Attack pose persisted after recovery")
		_check(preview_phase == thresholds.size(), "Missing preview poses")
	else:
		_check(not motion.ready_to_draw, "Classic display activated the 3D pose")
	return [contact_tick, release_tick, frozen_ticks, frames]

func _charge() -> void:
	_reset(false)
	var run: Run = game.run
	var motion: Node = game.battlefield.armed_motion
	var aim := Vector2.from_angle(AIM)
	var origin: Vector2 = run.player.pos
	for i in 12:
		_tick(Vector2.ZERO, AIM, true)
	_check(motion._clip == &"Charge_Stand", "Standing charge missing")
	# 站着蓄力画 80×80 的突进斩蓄力像素动画（30 帧＝UAL2 Sword_Dash_RM f0~f6 站立→下蹲压低拉长），3D Charge_Stand 只作为姿态基准保留
	_check(game.battlefield._show_charge_breath() and game.battlefield._charge_breath_frame() >= 2,
		"Standing charge did not draw the charge-breath pixel animation")
	# 动画按蓄力进度播：0~29 帧（30 帧）摊进 1.0 秒蓄满（30fps）
	_check(game.battlefield._charge_breath_frame()
		== int(run.player.charge_time / Run.CHARGE_TIME * float(game.battlefield.CHARGE_BREATH_CHARGE_FRAMES)),
		"Charge-breath frame skipped ahead of the 1.0 s charge time")
	# 12 tick = 0.1 秒，还没到 0.274 秒的起踏点，判定不该动
	_check(run.player.pos.distance_to(origin) < 0.001 and run.charge_lunge_offset() == Vector2.ZERO,
		"Charge moved the hitbox before the step started")
	await _render_pose("Standing charge", true)
	_tick()
	_check(not run.player.charging and not run.swing.active and not String(motion._clip).begins_with("Charge"),
		"Early release did not cancel charge")
	# 蓄力时按移动键也不能移动：四个方向都按住照样不挪位，一直摆拔刀像素动画（不再有边走边蓄）
	var hold_from: Vector2 = run.player.pos
	for dir in [aim, aim.rotated(PI / 2.0), aim.rotated(-PI / 2.0), -aim]:
		for i in 12:
			_tick(dir, AIM, true)
		_check(run.player.charging and run.movement_delta.length() < 0.001
			and run.movement_input == Vector2.ZERO,
			"Charge let movement input drag the player around")
		_check(motion._clip == &"Charge_Stand" and game.battlefield._show_charge_breath()
			and (run.player.pos - run.charge_lunge_offset()).distance_to(hold_from) < 0.2,
			"Charging with movement input left the standing charge pose")
		await _render_pose("Charge (move blocked)", true)
	var stand_from: Vector2 = hold_from
	for i in ceili(Run.CHARGE_TIME / STEP) + 1:
		if run.player.charge_time >= Run.CHARGE_TIME:
			break
		_tick(Vector2.ZERO, AIM, true)
	_check(run.player.charging and game.battlefield._show_charge_breath()
		and game.battlefield._charge_breath_frame() == game.battlefield.CHARGE_BREATH_FRAMES - 1,
		"Full charge did not land on the last stance frame")
	# 满蓄后继续按住：停在最后一帧的居合架势（30 帧序列播完不再循环），等松手或 1.8s 超时
	for i in ceili(0.3 / STEP):
		_tick(Vector2.ZERO, AIM, true)
	_check(game.battlefield._charge_breath_frame() == game.battlefield.CHARGE_BREATH_FRAMES - 1,
		"Charged hold did not stay on the last stance frame")
	# 原地化：新蓄力动画（下蹲压低成低弓步）根骨锁死，判定圆心全程留在起手格位，没有前踏位移
	var lunge: Vector2 = Run.CHARGE_LUNGE_OFFSETS[game.battlefield._facing_row(run.player.aim)]
	_check(lunge == Vector2.ZERO and run.player.pos.distance_to(stand_from) < 0.001
		and run.charge_lunge_offset() == Vector2.ZERO,
		"Standing charge moved the hitbox (new charge animation must stay in place)")
	_check((run.player.pos - run.charge_lunge_offset()).distance_to(stand_from) < 0.001,
		"Charge-breath sprite anchor drifted away from the origin")
	_tick()
	_check(run.swing.active and run.swing.charged and String(motion._clip).begins_with("Charged"),
		"Full release did not play charged wave")
	# 释放动画＝突进斩·旋斩 40 帧 @30fps：松手第一 tick 从第 0 帧起播，朝向行锁定为松手时的朝向行
	_check(game.battlefield._show_charge_slash() and game.battlefield._charge_slash_frame() == 0
		and game.battlefield.charge_slash_row == game.battlefield._facing_row(run.swing.angle),
		"Charged slash pixel animation did not start at frame 0")
	# 松手后判定仍在原地，不回弹也不前滑
	_check(run.player.pos.distance_to(stand_from) < 0.001 and run.charge_lunge_offset() == Vector2.ZERO,
		"Release moved the hitbox away from the origin")
	# 剑气出手对齐释放动画 f7（t=0.233s）：前 26 tick（0.2167s）尚未发波，再过 3 tick（0.2417s）已发波
	for i in 25:
		_tick()
	_check(not run.swing.fired and run.waves.size() == 0,
		"Charged wave fired before animation frame 7 (0.233 s)")
	for i in 3:
		_tick()
	_check(run.swing.fired and run.waves.size() == 1
		and is_equal_approx(run.waves[0].width, run.player.wave_width * Run.CHARGE_WIDTH), "Charged projectile missing or wrong width")
	# 释放剑气是原地旋斩：松手后不顺着面向往前踏步，判定始终留在原地
	_check(run.player.pos.distance_to(stand_from) < 0.001,
		"Charged release slid forward instead of staying in place")
	await _render_pose("Charged release", true)
	# 剑气判定（swing 0.52s）结束后释放动画继续播完 40 帧（1.333s）：跑到 0.58 秒左右仍在播且帧号按 30fps 前进
	for i in ceili(0.34 / STEP):
		_tick()
	_check(not run.swing.active and game.battlefield._show_charge_slash(),
		"Charged slash animation stopped when the hitbox swing ended")
	var mid_frame: int = game.battlefield._charge_slash_frame()
	_check(mid_frame == clampi(int(game.battlefield.charge_slash_elapsed * game.battlefield.CHARGE_SLASH_FPS), 0, game.battlefield.CHARGE_SLASH_FRAMES - 1)
		and mid_frame > 15, "Charged slash animation did not keep advancing past the swing")
	for i in ceili(0.95 / STEP):
		_tick()
	_check(not game.battlefield._show_charge_slash(),
		"Charged slash animation did not end after its 40 frames")
	_reset(false)
	for i in ceili(Run.CHARGE_OVERHOLD / STEP) + 2:
		_tick(Vector2.ZERO, AIM, true)
		if run.swing.active:
			break
	_check(run.swing.active and run.swing.charged and String(motion._clip).begins_with("Charged"),
		"Holding to the limit did not auto-release the charged wave")
	# 超时自动放出的剑气同样播突进斩·旋斩释放动画；判定结束后一旦开始移动就打断收尾动画
	for i in ceili(0.62 / STEP):
		_tick()
	_check(not run.swing.active and game.battlefield._show_charge_slash(),
		"Overhold auto-release did not keep playing the slash animation after the swing")
	_tick(Vector2.RIGHT, AIM, false)
	_check(not game.battlefield._show_charge_slash(), "Moving did not interrupt the lingering slash animation")

func _input_rules() -> void:
	# 规则 1：蓄力起手那一下定住方向，蓄力期间转瞄准不再改朝向；松手剑气沿锁定方向放
	_reset(false)
	var run: Run = game.run
	_tick(Vector2.ZERO, AIM, true)
	_check(run.player.charging and absf(angle_difference(run.player.aim, AIM)) < 0.001,
		"Charge did not lock the aim on the first held tick")
	for i in ceili(Run.CHARGE_TIME / STEP) + 2:
		_tick(Vector2.ZERO, AIM + PI * 0.5, true)
	_check(absf(angle_difference(run.player.aim, AIM)) < 0.001,
		"Charge let the aim rotate while held")
	_check(game.battlefield._facing_row(run.player.aim) == game.battlefield._facing_row(AIM)
		and game.battlefield._player_direction() == game.battlefield._facing_row(AIM),
		"Charge facing followed the moving aim instead of the locked direction")
	_check(run.charge_lunge_offset() == Vector2.ZERO and run.player.pos.distance_to(run.player.pos) < 0.001,
		"Charge lunge offset must stay zero while the aim rotates")
	for i in 10:
		_tick(Vector2.ZERO, AIM + PI, true)
	_tick(Vector2.ZERO, AIM + PI, false)
	_check(run.swing.active and run.swing.charged
		and absf(angle_difference(run.swing.angle, AIM)) < 0.001,
		"Charged release did not keep the locked aim")
	# 规则 2：按下攻击出招期间按住移动键也不挪位，招式收完再恢复移动
	_reset(false)
	run = game.run
	_tick(Vector2.RIGHT, AIM, false, false, true)
	_check(run.swing.active and run.movement_delta.length() < 0.001,
		"Attack press frame must ignore movement input")
	for i in 8:
		_tick(Vector2.RIGHT, AIM, false, false, false)
		_check(run.movement_delta.length() < 0.001 and run.movement_input == Vector2.ZERO,
			"Movement input moved the player during the swing")
	var resumed := false
	for i in 60:
		_tick(Vector2.RIGHT, AIM, false, false, false)
		if not run.swing.active and run.movement_delta.length() > 0.5:
			resumed = true
			break
	_check(resumed, "Movement did not resume after the attack finished")

	# 规则 3：普攻三连任意时刻（含第三刀收招）都能被闪避取消，取消后冲刺结束即可正常移动
	for move in 3:
		_reset(false)
		run = game.run
		run.player.next_move = move
		run.player.last_attack = run.time
		_tick(Vector2.ZERO, AIM, false, false, true)
		_check(run.swing.active and run.swing.move == move and game.battlefield.armed_motion._clip == ArmedMotion.ATTACKS[move],
			"Dodge-cancel setup did not start move %d" % move)
		for i in [2, 20, 100][move]:
			_tick()
		_check(run.swing.active, "Dodge-cancel test left move %d too early" % move)
		_tick(Vector2.from_angle(AIM + PI * 0.5), AIM, false, false, false, true)
		_check(not run.swing.active and run.player.dash_time > 0.0 and run.player.dash_cancel
			and game.battlefield.armed_motion._clip == ArmedMotion.DODGE,
			"Dodge did not cancel move %d into dodge pose" % move)
		_check(not game.battlefield._show_charge_slash(), "Move %d dodge cancel left charge slash visual" % move)
		for i in ceili(Run.DASH_DURATION / STEP) + 2:
			_tick()
		_check(run.player.dash_time <= 0.0 and not run.swing.active and run.movement_delta.length() < 0.001,
			"Move %d resumed attack lock after dodge cancel" % move)
		_tick(Vector2.from_angle(AIM + PI * 0.5), AIM)
		_check(run.movement_input.length() > 0.5 and run.movement_delta.length() > 0.01 and not run.swing.active,
			"Move %d could not move after dodge cancel" % move)

	# 规则 4：蓄力过程（未满 / 满蓄停留）与满蓄释放都能被闪避取消，取消后不残留蓄力或剑气，冲刺结束正常移动
	for hold_ticks in [30, ceili(Run.CHARGE_TIME / STEP) + 20]:
		_reset(false)
		run = game.run
		for i in hold_ticks:
			_tick(Vector2.ZERO, AIM, true)
		_check(run.player.charging and game.battlefield._show_charge_breath(), "Dodge-cancel charge setup failed")
		_tick(Vector2.from_angle(AIM + PI), AIM, true, false, false, true)
		_check(not run.player.charging and run.player.charge_time == 0.0 and not run.swing.active
			and run.player.dash_time > 0.0 and run.player.dash_cancel,
			"Dodge did not cancel charging")
		_check(game.battlefield.armed_motion._clip == ArmedMotion.DODGE and not game.battlefield._show_charge_breath(),
			"Charging pose persisted after dodge cancel")
		for i in ceili(Run.DASH_DURATION / STEP) + 2:
			_tick()
		_check(not run.player.charging and not run.swing.active and run.waves.is_empty()
			and not game.battlefield._show_charge_breath(), "Charging state survived dodge cancel")
		_tick(Vector2.from_angle(AIM + PI), AIM)
		_check(run.movement_input.length() > 0.5 and run.movement_delta.length() > 0.01 and not run.swing.active,
			"Could not move after dodge-canceled charge")

	_reset(false)
	run = game.run
	for i in ceili(Run.CHARGE_TIME / STEP) + 10:
		_tick(Vector2.ZERO, AIM, true)
	_tick()
	_check(run.swing.active and run.swing.charged, "Charged dodge-cancel setup did not release")
	for i in 8:
		_tick()
	_check(run.swing.active and run.waves.is_empty(), "Charged release fired too early in dodge-cancel test")
	_tick(Vector2.from_angle(AIM + PI), AIM, false, false, false, true)
	_check(not run.swing.active and run.player.dash_time > 0.0 and run.waves.is_empty()
		and not game.battlefield._show_charge_slash(),
		"Dodge did not cancel charged release or left its pixel slash")
	for i in ceili(Run.DASH_DURATION / STEP) + 2:
		_tick()
	_tick(Vector2.from_angle(AIM + PI), AIM)
	_check(run.movement_input.length() > 0.5 and run.movement_delta.length() > 0.01 and not run.swing.active,
		"Could not move after dodge-canceled charged release")

	# 规则 5：龙族御风：普通闪避仍会收尾甩剑气；用来取消出招/蓄力的闪避不触发，保证取消后能正常移动
	_reset(false)
	run = game.run
	run.player.branch = Run.BRANCH_DRAGON
	run.meta.levels = {"D3": 1}
	_tick(Vector2.ZERO, AIM, false, false, true)
	_tick(Vector2.from_angle(AIM + PI), AIM, false, false, false, true)
	for i in ceili(Run.DASH_DURATION / STEP) + 2:
		_tick()
	_check(not run.swing.active and run.waves.is_empty() and not run.player.dash_cancel,
		"Dragon D3 auto wave must not fire after a dodge that canceled an attack")
	_tick(Vector2.from_angle(AIM + PI), AIM)
	_check(run.movement_input.length() > 0.5 and run.movement_delta.length() > 0.01,
		"Dragon could not move after dodge-canceled attack with D3")
	_reset(false)
	run = game.run
	run.player.branch = Run.BRANCH_DRAGON
	run.meta.levels = {"D3": 1}
	_tick(Vector2.ZERO, AIM, false, false, false, true)
	for i in ceili(Run.DASH_DURATION / STEP) + 2:
		_tick()
	_check(run.swing.active and run.swing.charged, "Neutral dragon dodge must still trigger D3 wave")

func _check_clip_timing(motion: ArmedMotion) -> void:
	var clip_frames := [14, 17, 42]     # 源 GLB 剪辑帧数（Regular_C 源剪辑 42 帧不变）
	var move_frames := [14, 17, 31]     # 招式时长帧数：第三下大劈收招 f22~f41 压缩到 f22~f30，共 31 帧
	for move in 3:
		var clip: StringName = ArmedMotion.ATTACKS[move]
		_check(motion._animation.has_animation(clip), "Missing combo clip %s" % clip)
		var length: float = motion._animation.get_animation(clip).length
		_check(absf(length - float(clip_frames[move] - 1) / 30.0) < 0.002,
			"Clip %s length diverged from 30fps frames" % clip)
		var data: Dictionary = Run.Data.move(move)
		_check(absf(float(data.duration) - float(move_frames[move]) / 30.0) < 0.001,
			"Move %d duration must match its 30fps frame count (%d frames)" % [move, move_frames[move]])
		_check(float(data.contact_start) > 0.0 and float(data.contact_end) > float(data.contact_start),
			"Move %d contact window invalid" % move)

func _check_all_facings() -> void:
	_reset(false)
	var run: Run = game.run
	var motion: ArmedMotion = game.battlefield.armed_motion
	for move in 3:
		run.start_swing(move)
		for side in [-1, 1]:
			run.swing.direction = side
			for index in 8:
				run.swing.angle = TAU * index / 8.0
				for frame in 21:
					var progress := frame / 20.0
					run.swing.elapsed = progress * Run.Data.move(move).duration
					game.battlefield.refresh(STEP)
					_check(motion._clip == ArmedMotion.ATTACKS[move],
						"Move %d did not keep combo clip across facings" % move)

func _reactions() -> void:
	_reset(false)
	var run: Run = game.run
	var motion: ArmedMotion = game.battlefield.armed_motion
	var heading := AIM + PI
	_tick(Vector2.ZERO, heading)
	_tick(Vector2.ZERO, heading, false, true, false, true)
	_check(motion._clip == ArmedMotion.DODGE and run.movement_delta.dot(Vector2.from_angle(heading)) > 0.0,
		"Dodge should use aim when started without movement")
	for i in 6:
		_tick()
	await _render_pose("Dodge launch", true)
	_check(absf(angle_difference(motion._heading, heading)) < DODGE_DRIFT, "Dodge lost its starting direction")
	for i in 10:
		_tick()
	await _render_pose("Dodge recovery", true)
	for i in 6:
		_tick()
	_check(run.player.dash_time <= 0.0 and absf(angle_difference(motion._heading, heading)) < DODGE_DRIFT,
		"Stationary recovery lost the dodge heading")
	_tick(Vector2.ZERO, heading, false, false, true)
	_check(run.swing.active and motion._clip == ArmedMotion.ATTACKS[0], "Dash into attack did not switch poses")
	for i in 12:
		_tick()
	_check(motion._clip == ArmedMotion.ATTACKS[0] and not motion._weapon.top_level,
		"Hurt test never entered the combo attack pose")
	run.player.invulnerable = 0.0
	run.hurt_player(0.25)
	_tick()
	_check(motion._clip == ArmedMotion.ATTACKS[0] and run.player.hurt <= 0.0 and run.player.hit_flash > 0.0,
		"Attack hit must keep the attack pose and trigger hit flash instead of Hurt")
	var flash_tint: Color = game.battlefield._player_tint()
	_check(flash_tint != Color.WHITE and is_equal_approx(flash_tint.r, flash_tint.g)
		and is_equal_approx(flash_tint.g, flash_tint.b), "Attack hit flash must be a white tint")
	for i in 6:
		_tick()
	_check(motion._clip == ArmedMotion.ATTACKS[0] and run.player.hit_flash > 0.0,
		"Attack hit flash ended the attack pose too early")

	_reset(false)
	run.player.invulnerable = 0.0
	run.hurt_player(0.25)
	_tick()
	_check(motion._clip == ArmedMotion.HURT and run.player.hit_flash <= 0.0,
		"Non-attack hit must still play the Hurt animation")
	var hurt_tint: Color = game.battlefield._player_tint()
	_check(hurt_tint != Color.WHITE and is_equal_approx(hurt_tint.r, hurt_tint.g)
		and is_equal_approx(hurt_tint.g, hurt_tint.b), "Normal Hurt animation must use the same white flash tint")
	await _render_pose("Hurt idle", true)
	for i in 50:
		_tick()

	_reset(false)
	_tick(Vector2.RIGHT, AIM, true)
	_check(motion._clip == &"Charge_Stand", "Hurt test never entered charge")
	run.player.invulnerable = 0.0
	var hp_before: float = run.player.hp
	run.hurt_player(0.25)
	_tick(Vector2.ZERO, AIM, true)
	# 蓄力中受击：不播受击动画（保持蓄力架势继续蓄），但受击保护（0.85 秒无敌）照给
	_check(run.player.charging and motion._clip == &"Charge_Stand" and run.player.hurt <= 0.0
		and game.battlefield._show_charge_breath() and run.player.hp < hp_before,
		"Charge hit reaction still interrupted the charge pose")
	_check(run.player.invulnerable > 0.0, "Charge hit lost the post-hit protection")
	run.hurt_player(0.25)
	_check(absf(run.player.hp - (hp_before - 0.25)) < 0.0001, "Post-hit protection did not block the follow-up hit")
	await _render_pose("Charge after hit", true)
	for i in 100:
		_tick()
	_check(motion._clip == ArmedMotion.IDLE, "Charge pose persisted after release")

	for facing in [AIM, AIM + PI / 2.0, AIM + PI, AIM - PI / 2.0]:
		_reset(false)
		for i in 32:
			_tick(Vector2.from_angle(facing))
		var death_heading := motion._heading
		run.player.invulnerable = 0.0
		run.hurt_player(run.player.hp)
		for i in 150:
			_tick(Vector2.from_angle(facing + PI))
			if i == 35:
				await _render_pose("Falling", true)
		_check(run.mode == Run.Mode.OVER and motion._clip == ArmedMotion.DEFEAT
			and is_equal_approx(motion._animation.current_animation_position, motion._clip_length)
			and is_equal_approx(motion._heading, death_heading), "Death did not hold its final pose and heading")
		await _render_pose("Death results", true)
		_check_defeat_grounding(motion)
	_tick(Vector2.ZERO, AIM, false, false, false, false, true)
	_check(run.mode == Run.Mode.TITLE and not motion.ready_to_draw,
		"Returning to the title retained the death pose")
	_tick(Vector2.ZERO, AIM, false, false, false, false, false, true)
	_check(run.mode == Run.Mode.PLAY and motion._clip == ArmedMotion.IDLE and run.player.hp > 0.0,
		"Starting a new run retained the death pose")

	_reset(false)
	run.player.branch = Run.BRANCH_DEMON
	_tick(Vector2.RIGHT, AIM, false, false, false, true)
	for i in 22:
		_tick()
	_check(run.player.blink > 0.0 and not motion.ready_to_draw, "Demon blink must hide the 3D body")
	await RenderingServer.frame_post_draw
	var afterimage := motion.pixel_view.get_texture().get_image()
	_check(afterimage.get_used_rect().has_area(), "Demon blink lost the 3D afterimage")
	for i in 65:
		_tick()
	_check(run.player.blink <= 0.0 and motion.ready_to_draw, "Demon blink did not restore the 3D body")
	game.battlefield.armed_motion_enabled = false
	run.player.invulnerable = 0.0
	run.hurt_player(run.player.hp)
	_tick()
	_check(run.player.hp <= 0.0 and not motion.ready_to_draw, "Classic display activated a 3D death pose")

func _test() -> void:
	preload("res://tests/test_saves.gd").isolate("armed_combat_scene")
	if DisplayServer.get_name() == "headless":
		push_error("Use the desktop renderer for armed combat checks")
		quit(1)
		return
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		preview_path = args[0]
	game = preload("res://Main.tscn").instantiate()
	root.add_child(game)
	game.set_physics_process(false)
	game.set_process(false)
	for move in 3:
		var armed := await _attack(move, false)
		var classic := await _attack(move, true)
		_check(armed == classic, "3D and classic timing differs for move %d" % move)
	await _charge()
	_input_rules()
	_check_all_facings()
	await _reactions()
	_check_clip_timing(game.battlefield.armed_motion)
	if not preview_path.is_empty() and not failed:
		var sheet := Image.create_empty(1216, 112 * ceili(previews.size() / 8.0), false, Image.FORMAT_RGBA8)
		for index in previews.size():
			var image := previews[index]
			image.convert(Image.FORMAT_RGBA8)
			sheet.blit_rect(image, Rect2i(Vector2i.ZERO, image.get_size()),
				Vector2i(index % 8 * 152, floori(index / 8.0) * 112))
		_check(sheet.save_png(preview_path) == OK, "Could not save combat contact sheet")
	if not failed:
		print("PASS 3-hit UAL2 Regular combo: clip/frame timing, classic/3D hit windows, reverse sprint slash, hit stop, and wave")
		print("PASS 5 charge poses, cancel, and charged release; dodge-cancels combo/charge/charged release then moves freely; dodge into attack, charge interrupted by hurt, four death facings, restart, demon blink, classic fallback")
	quit(1 if failed else 0)
