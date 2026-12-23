extends SceneTree
## 小镇昼夜检查：一天逐分钟连续（不跳变、日月交接时主光熄灭），灯按时亮灭，时间跟随设备。最后截几张不同钟点的图。
## Godot --path Godot --resolution 1920x1080 --script res://tests/town_sky_test.gd -- <输出目录> [--shots=5.5,12] [--at=x,z]
var t: Node3D
var ok := true


func _initialize() -> void:
	_run.call_deferred()


func _check(good: bool, what: String) -> void:
	if not good:
		ok = false
		print("BAD ", what)


## 会影响画面的量，逐分钟比较；方向乘亮度后再比，主光熄灭时换位不算跳变
func _state() -> Array[float]:
	var l: DirectionalLight3D = t.key_light
	var e: Environment = t.sky._env
	var dir := l.basis.z * l.light_energy
	var crown: Vector3 = t.crown_mats[0].get_shader_parameter("sun_off")
	return [dir.x, dir.y, dir.z, l.light_color.g * l.light_energy, e.background_color.r, e.background_color.b,
		e.ambient_light_color.r * e.ambient_light_energy, e.tonemap_exposure, t._flicker[0].base / 4.0, t.hero_light.light_energy,
		crown.x / 3.2, crown.z / 3.2, t.crown_mats[0].get_shader_parameter("crown_back") / 5.0, t._mats["glass"].get_shader_parameter("emit").x,
		(t.river_mat.get_shader_parameter("deep") as Color).b]


func _run() -> void:
	var out := OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(out)
	var shots: Array = [5.0, 5.6, 6.3, 7.5, 10.0, 12.0, 14.5, 16.8, 17.8, 18.5, 19.0, 19.6, 21.5, 2.0]
	var at := [0.0, 5.0]
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			shots = Array(a.trim_prefix("--shots=").split(",")).map(func(s: String) -> float: return float(s))
		elif a.begins_with("--at="):
			at = Array(a.trim_prefix("--at=").split(",")).map(func(s: String) -> float: return float(s))
	t = (load("res://town/town.tscn") as PackedScene).instantiate()
	root.add_child(t)
	var now: float = t.sky.device_hour()
	_check(absf(t.sky.hour - now) < 0.02 or absf(t.sky.hour - now) > 23.9, "follows device: %f vs %f" % [t.sky.hour, now])

	t.sky.apply(0.0)
	var prev := _state()
	var worst := 0.0
	var worst_at := ""
	for m in range(1, 1441):
		t.sky.apply(m / 60.0)
		var cur := _state()
		for i in cur.size():
			var d := absf(cur[i] - prev[i])
			if d > worst:
				worst = d
				worst_at = "%02d:%02d #%d" % [m / 60, m % 60, i]
		prev = cur
	print("SKY worst change per minute=%.3f at %s" % [worst, worst_at])
	_check(worst < 0.09, "jump at " + worst_at)
	for h: float in [5.0, 19.0]:
		t.sky.apply(h)
		_check(t.key_light.light_energy < 0.001, "key light should be dark at %s" % h)
	for c: Array in [[12.0, false], [21.0, true], [3.0, true]]:
		t.sky.apply(c[0])
		_check(t._flicker[0].node.visible == c[1] and t.fire_cards.all(func(f: Node3D) -> bool: return f.visible == c[1]), "lamps and fires at %s" % c[0])
	t.sky.fixed = 12.0
	var us := Time.get_ticks_usec()
	for i in 200:
		t.sky.refresh()
	print("SKY refresh cpu_us=%d" % ((Time.get_ticks_usec() - us) / 200))

	t._hud.visible = false
	t.place_player(at[0], at[1])
	t.set_camera_x(at[0])
	for i in 60:
		await process_frame
	for h: float in shots:
		t.sky.fixed = h
		t.sky.refresh()
		for i in 25:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/sky_%05.2f.png" % [out, h])
	print("%s town_sky" % ("PASS" if ok else "FAIL"))
	quit(0 if ok else 1)
