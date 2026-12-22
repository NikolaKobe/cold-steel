extends SceneTree
## 小动物检查：主角走近鸽群 → 全体飞走；离开后落回原位；鸭子始终在河里。
## Godot --path Godot --resolution 1600x1000 --script res://tests/town_life_test.gd -- <输出目录>


func _initialize() -> void:
	var t: Node3D = load("res://town/town.tscn").instantiate()
	root.add_child(t)
	for i in 20:
		await process_frame
	var ok := true
	var shot := false
	var life: Node = t.life
	var mask: Image = (load("res://town/mask.png") as Texture2D).get_image()
	if mask.is_compressed():
		mask.decompress()
	var a: Array = t.town.area
	for n in life.flocks.size():
		var f: Dictionary = life.flocks[n]
		var home: Vector3 = f.birds[0].home
		if f.state != "peck":
			continue
		for k in 30:                                   # 按真实步长推进，不等实时
			life.update(1.0 / 60.0, home)
		var flew: bool = f.state == "fly"
		if not shot:
			shot = true
			t.place_player(home.x, home.z)
			t.set_camera_x(home.x)
			for k in 12:
				await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0] + "/pigeons.png")
			t.place_player(home.x + 30, home.z)
		for k in 60 * 16:
			life.update(1.0 / 60.0, home + Vector3(30, 0, 0))
		var mm: MultiMesh = life._mm["pigeon"]
		var back: bool = f.state == "peck" and f.birds.all(func(b: Dictionary) -> bool: return mm.get_instance_transform(b.i).origin.is_equal_approx(b.home))
		print("FLOCK %d birds=%d flew=%s back=%s" % [n, f.birds.size(), flew, back])
		ok = ok and flew and back
	if not shot:
		ok = false
	var dry := 0
	for k in 120:
		life.update(0.5, Vector3(500, 0, 0))
		var dm: MultiMesh = life._mm["duck"]
		for i in dm.instance_count:
			var o := dm.get_instance_transform(i).origin
			if mask.get_pixel(int((o.x - a[0]) / (a[2] - a[0]) * mask.get_width()), int((o.z - a[1]) / (a[3] - a[1]) * mask.get_height())).b < 0.6:
				dry += 1
	print("DUCK off_water=%d" % dry)
	ok = ok and dry == 0
	print("%s town_life" % ("PASS" if ok else "FAIL"))
	quit(0 if ok else 1)
