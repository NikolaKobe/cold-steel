extends SceneTree

const Run = preload("res://run.gd")
const KatanaRig = preload("res://katana_rig.gd")
const ArmedMotion = preload("res://armed_motion.gd")
const STEP := 1.0 / 120.0
const AIM := 0.28

var game: Node
var failed := false
var previews: Array[Image] = []
var preview_path := ""
var blade_samples := 0
var peak_grip_error := 0.0
var peak_tip_error := 0.0
var smallest_edge_alignment := 1.0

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

func _check_blade(move: int, progress: float) -> void:
	var motion: ArmedMotion = game.battlefield.armed_motion
	var swing: Run.Swing = game.run.swing
	var expected_grip: Vector2 = game.battlefield._attack_grip_at(progress)
	var heading := KatanaRig.attack_angle(move, swing.angle, swing.direction, progress)
	var radius := KatanaRig.BLADE_LENGTH if move == 1 else KatanaRig.smear_radius(move)
	var expected_tip := expected_grip + Vector2.from_angle(heading) * radius
	motion._skeleton.force_update_all_bone_transforms()
	var scale := ArmedMotion.SIZE.x / motion._model_view.size.x
	var grip := motion._camera.unproject_position(motion._weapon.global_position) * scale - ArmedMotion.ANCHOR
	var tip := motion._camera.unproject_position(motion._weapon.to_global(ArmedMotion.BLADE_TIP)) * scale - ArmedMotion.ANCHOR
	# Compare the actual mesh edge to the travel of the original 2D sweep.
	var before := Vector2.from_angle(KatanaRig.attack_angle(move, swing.angle, swing.direction, progress - 0.001))
	var after := Vector2.from_angle(KatanaRig.attack_angle(move, swing.angle, swing.direction, progress + 0.001))
	var travel := after - before
	if progress <= KatanaRig.STROKES[move].y and travel.length_squared() > 0.0000000001:
		var edge := motion._camera.unproject_position(motion._weapon.to_global(Vector3(0.0, -0.013, -0.57))) * scale - ArmedMotion.ANCHOR
		var spine := motion._camera.unproject_position(motion._weapon.to_global(Vector3(0.0, 0.053, -0.57))) * scale - ArmedMotion.ANCHOR
		var perpendicular := (edge - spine).slide((tip - grip).normalized()).normalized()
		smallest_edge_alignment = minf(smallest_edge_alignment, perpendicular.dot(travel.normalized()))
	peak_grip_error = maxf(peak_grip_error, grip.distance_to(expected_grip))
	peak_tip_error = maxf(peak_tip_error, tip.distance_to(expected_tip))
	blade_samples += 1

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
	enemy.pos = run.player.pos + Vector2.from_angle(aim) * 38.0
	enemy.damage = 0.0
	run.enemies.append(enemy)
	run.player.next_move = move
	run.player.last_attack = run.time
	var sprint := move == 0
	var travel := Vector2.from_angle(AIM) if sprint else Vector2.ZERO
	_tick(travel, aim, false, sprint, true)
	_check(run.swing.active and run.swing.move == move, "Normal input did not start move %d" % move)
	var motion: Node = game.battlefield.armed_motion
	var clips := ["Slash", "Thrust", "Spin", "Wave"]
	var contact_tick := -1
	var release_tick := -1
	var frozen_ticks := 0
	var frames := 0
	var preview_phase := 0
	var thresholds := [0.08, 0.14, 0.22, 0.30, 0.40, 0.52, 0.64, 0.80]
	var contact: float = Run.Data.move(move).contact_start
	while run.swing.active and frames < 130:
		var progress := run.swing_progress()
		if not classic:
			_check(String(motion._clip).begins_with(clips[move]), "Unexpected clip at move %d" % move)
			if progress >= KatanaRig.STRIKE_FRAME_START and progress <= KatanaRig.STRIKE_FRAME_END:
				_check_blade(move, progress)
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
			_check(progress > Run.WAVE_RELEASE_PROGRESS and not run.waves.is_empty(), "Wave timing diverged")
			_check(absf(angle_difference(run.waves[0].velocity.angle(), run.swing.angle)) < .001, "Wave aim diverged")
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
	_check(contact_tick >= 0 and frozen_ticks > 0 and not run.swing.active, "Missing hit, hit stop or recovery for move %d" % move)
	_check((release_tick >= 0) == (move == 3), "Unexpected projectile for move %d" % move)
	if not classic:
		_check(motion.ready_to_draw and not String(motion._clip).begins_with(clips[move]), "Attack pose persisted after recovery")
		_check(preview_phase == thresholds.size(), "Missing preview poses")
	else:
		_check(not motion.ready_to_draw, "Classic display activated the 3D pose")
	return [contact_tick, release_tick, frozen_ticks, frames]

func _charge() -> void:
	_reset(false)
	var run: Run = game.run
	var motion: Node = game.battlefield.armed_motion
	var aim := Vector2.from_angle(AIM)
	for i in 12:
		_tick(Vector2.ZERO, AIM, true)
	_check(motion._clip == &"Charge_Stand", "Standing charge missing")
	await _render_pose("Standing charge", true)
	_tick()
	_check(not run.player.charging and not run.swing.active and not String(motion._clip).begins_with("Charge"),
		"Early release did not cancel charge")
	for pair in [[aim, &"Charge_Forward"], [aim.rotated(PI / 2.0), &"Charge_Right"],
			[aim.rotated(-PI / 2.0), &"Charge_Left"], [-aim, &"Charge_Back"]]:
		for i in 12:
			_tick(pair[0], AIM, true)
		_check(motion._clip == pair[1] and run.player.charging and run.movement_delta.dot(pair[0]) > 0.0,
			"Moving charge did not follow real travel for " + String(pair[1]))
		await _render_pose(String(pair[1]), true)
	_check(absf(angle_difference(motion._heading, run.player.aim)) < .001
		and run.movement_delta.dot(aim) < 0.0, "Backstep faced away from its aim")
	var phase: float = motion._phase
	_tick(Vector2.ZERO, AIM, true)
	_check(is_equal_approx(phase, motion._phase), "Charge steps continued after stopping")
	for i in ceili(Run.CHARGE_TIME / STEP) + 1:
		if run.player.charge_time >= Run.CHARGE_TIME:
			break
		_tick(Vector2.ZERO, AIM, true)
	_tick()
	_check(run.swing.active and run.swing.charged and String(motion._clip).begins_with("Charged"),
		"Full release did not play charged wave")
	for i in 25:
		_tick()
	_check(run.swing.fired and run.waves.size() == 1
		and is_equal_approx(run.waves[0].width, run.player.wave_width * Run.CHARGE_WIDTH), "Charged projectile missing or wrong width")
	_check_blade(3, run.swing_progress())
	await _render_pose("Charged release", true)
	_reset(false)
	for i in ceili(Run.CHARGE_OVERHOLD / STEP) + 2:
		_tick(Vector2.ZERO, AIM, true)
		if run.swing.active:
			break
	_check(run.swing.active and run.swing.charged and String(motion._clip).begins_with("Charged"),
		"Holding to the limit did not auto-release the charged wave")

func _check_all_facings() -> void:
	_reset(false)
	var run: Run = game.run
	for variant in 5:
		var move := mini(variant, 3)
		run.start_swing(move)
		run.swing.charged = variant == 4
		for side in [-1, 1]:
			run.swing.direction = side
			for index in 24:
				run.swing.angle = TAU * index / 24.0
				for frame in 101:
					var progress := frame / 100.0
					run.swing.elapsed = progress * Run.Data.move(move).duration
					game.battlefield.refresh(STEP)
					if progress >= KatanaRig.STRIKE_FRAME_START and progress <= KatanaRig.STRIKE_FRAME_END:
						_check_blade(move, progress)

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
	_check(absf(angle_difference(motion._heading, heading)) < .001, "Dodge lost its starting direction")
	for i in 10:
		_tick()
	await _render_pose("Dodge recovery", true)
	for i in 6:
		_tick()
	_check(run.player.dash_time <= 0.0 and absf(angle_difference(motion._heading, heading)) < .001,
		"Stationary recovery lost the dodge heading")
	_tick(Vector2.ZERO, heading, false, false, true)
	_check(run.swing.active and String(motion._clip).begins_with("Slash"), "Dash into attack did not switch poses")
	for i in 12:
		_tick()
	_check(motion._blade_locked, "Hurt test never entered the locked blade pose")
	run.player.invulnerable = 0.0
	run.hurt_player(0.25)
	_tick()
	_check(motion._clip == ArmedMotion.HURT and not motion._blade_locked and not motion._weapon.top_level,
		"Attack blade remained detached after hit reaction")

	_reset(false)
	_tick(Vector2.RIGHT, AIM, true)
	_check(motion._clip == &"Charge_Forward", "Hurt test never entered charge")
	run.player.invulnerable = 0.0
	run.hurt_player(0.25)
	_tick(Vector2.ZERO, AIM, true)
	_check(motion._clip == ArmedMotion.HURT and run.player.charging, "Hit did not interrupt the charge pose")
	await _render_pose("Hurt recoil", true)
	for i in 100:
		_tick()
	_check(motion._clip == ArmedMotion.IDLE, "Hurt pose persisted after recovery")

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
	for move in 4:
		var armed := await _attack(move, false)
		var classic := await _attack(move, true)
		_check(armed == classic, "3D and classic timing differs for move %d" % move)
	await _charge()
	_check_all_facings()
	await _reactions()
	_check(blade_samples > 40 and peak_grip_error < 0.35 and peak_tip_error < 0.35,
		"Blade desync: %d samples, grip %.3f px, tip %.3f px" % [blade_samples, peak_grip_error, peak_tip_error])
	_check(smallest_edge_alignment > .99, "Cutting edge faces away from the 2D sweep: %.3f" % smallest_edge_alignment)
	if not preview_path.is_empty() and not failed:
		var sheet := Image.create_empty(1216, 112 * ceili(previews.size() / 8.0), false, Image.FORMAT_RGBA8)
		for index in previews.size():
			var image := previews[index]
			image.convert(Image.FORMAT_RGBA8)
			sheet.blit_rect(image, Rect2i(Vector2i.ZERO, image.get_size()),
				Vector2i(index % 8 * 152, floori(index / 8.0) * 112))
		_check(sheet.save_png(preview_path) == OK, "Could not save combat contact sheet")
	if not failed:
		print("PASS %d blade samples: max grip %.4f px / tip %.4f px" % [blade_samples, peak_grip_error, peak_tip_error])
		print("PASS cutting edge alignment: %.4f" % smallest_edge_alignment)
		print("PASS 4 attacks: classic/3D timing, reverse sprint slash, hit stop, and wave; 5 charge poses, cancel, and charged release")
		print("PASS dodge into attack, charge interrupted by hurt, four death facings, restart, demon blink, and classic fallback")
	quit(1 if failed else 0)
