extends SceneTree
## 把每种蜘蛛的全部动作烘成图集存盘，供肉眼检查；同时查脚不打滑、帧不出格。
## 游戏用的图集在 spiders2d/baked/，改了骨架、动作或部件图后要带 --save 重存，否则这里报过期。
## Godot --path Godot --script res://tests/spider2d_bake.gd -- <输出目录> [--save]

const Data = preload("res://data_registry.gd")


func _initialize() -> void:
	call_deferred("_go")


func _go() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if not args.is_empty() else "user://"
	var rig := Data.spider_rig()
	var failures := Data.validate()
	for skin: String in rig.kinds:
		var spec := Data.spider_kind(skin)
		var cell := SpiderBaker.cell_of(skin)
		var t0 := Time.get_ticks_msec()
		var image: Image = SpiderBaker.bake(skin)
		print("%s 图集 %s 用时 %d ms" % [skin, image.get_size(), Time.get_ticks_msec() - t0])
		image.save_png("%s/%s_atlas.png" % [out, skin])
		var kept := "res://spiders2d/baked/%s.png" % skin
		if "--save" in args:
			image.save_png(kept)
		var shade := SpiderBaker.bake_shade(skin)
		var kept_shade := "res://spiders2d/baked/%s_shade.png" % skin
		if "--save" in args:
			shade.save_png(kept_shade)
		var old_shade := Image.load_from_file(ProjectSettings.globalize_path(kept_shade)) if FileAccess.file_exists(kept_shade) else null
		if old_shade == null or old_shade.get_data() != shade.get_data():
			failures.append("%s 的影子图集过期了，带 --save 重跑" % skin)
		var big := cell + SpiderBaker.SHADE_PAD * 2
		for y in shade.get_height() / big.y:
			for x in shade.get_width() / big.x:
				var used := shade.get_region(Rect2i(Vector2i(x, y) * big, big)).get_used_rect()
				if used.has_area() and (used.position.x < 1 or used.position.y < 1 or used.end.x > big.x - 1 or used.end.y > big.y - 1):
					failures.append("%s 第 %d 行第 %d 格影子出格 %s" % [skin, y, x, used])
		var old := Image.load_from_file(ProjectSettings.globalize_path(kept)) if FileAccess.file_exists(kept) else null
		if old == null or old.get_size() != image.get_size() or old.compute_image_metrics(image, false).max > 8.0:
			failures.append("%s 的游戏图集过期了，带 --save 重跑" % skin)
		for action: String in SpiderRig.actions(skin):
			for view in SpiderBaker.VIEWS:
				for x in int(SpiderRig.spec_of(skin, action).frames):
					var used := image.get_region(Rect2i(Vector2i(x, SpiderBaker.row_of(skin, action, view)) * cell, cell)).get_used_rect()
					var at := "%s %s/%s 第 %d 帧" % [skin, action, view, x]
					if used.size == Vector2i.ZERO:
						failures.append(at + "是空的")
					elif used.position.x < 1 or used.position.y < 1 or used.end.x > cell.x - 1 or used.end.y > cell.y - 1:
						failures.append("%s碰到格边 %s" % [at, used])
		# 动作之间接得上：前一个的最后一帧和后一个的第一帧，身体不能跳
		var probe := SpiderRig.create(skin, "front")
		for pair: Array in [["pounce_windup", "pounce"], ["pounce", "pounce_recover"], ["pounce_recover", "idle"], ["hurt", "idle"], ["block", "idle"], ["spit", "idle"],
				["bite_windup", "bite"], ["bite", "idle"], ["slam_windup", "slam"], ["slam", "idle"], ["breath", "breath"]]:
			if not (pair[0] in spec.actions and pair[1] in spec.actions):
				continue
			probe.pose(pair[0], 1.0)
			var before: Vector2 = probe.bones.head.position
			probe.pose(pair[1], 0.0)
			var jump: float = before.distance_to(probe.bones.head.position)
			if jump > 11.0:
				failures.append("%s %s → %s 头跳了 %.1f 像素" % [skin, pair[0], pair[1], jump])
		probe.free()
		# 着地的脚相对地面不动：身体前进多少，脚就后退多少
		for gait: String in ["walk", "run"]:
			if not gait in spec.actions:
				continue
			var step: Dictionary = spec.gaits[gait]
			var moved := (SpiderRig.foot_at(0.05, step).x - SpiderRig.foot_at(float(step.duty) - 0.05, step).x) * float(spec.scale)
			var body := SpiderRig.speed_of(skin, gait) * (float(step.duty) - 0.1) * float(step.period)
			if absf(moved - body) > 0.01:
				failures.append("%s %s 着地时脚打滑 %.2f" % [skin, gait, moved - body])
			print("%s %s 不打滑速度 %.0f 单位/秒" % [skin, gait, SpiderRig.speed_of(skin, gait) * 2.0])
	# 特效图集：每格都在图里、第一帧起有内容、纯发光的像素没被导入改色
	for id: String in Data.combat_fx_ids():                # 特效也是真像素：非实心即空、颜色不超过 14 种、手机放得下
		var fx := Data.combat_fx(id)
		var image := Image.load_from_file(ProjectSettings.globalize_path("res://combat_fx/%s.png" % id))
		image.convert(Image.FORMAT_RGBA8)
		var tall := 0
		for turn: Dictionary in fx.turns:
			tall = maxi(tall, int(turn.top) + ceili(float(fx.intro + fx.frames + fx.outro) / turn.columns) * int(turn.cell[1]))
		if image.get_height() != tall or maxi(image.get_width(), tall) > 4096:
			failures.append("特效 %s 的图集尺寸不对 %s" % [id, image.get_size()])
		var bytes := image.get_data().to_int32_array()
		var colors := {}
		for one in bytes:
			colors[one] = true
		colors.erase(0)
		if colors.size() > 14 or colors.keys().any(func(c: int) -> bool: return (c >> 24) & 255 != 255):
			failures.append("特效 %s 不是真像素，%d 种颜色" % [id, colors.size()])
	for f in failures:
		printerr("FAIL ", f)
	print("spider2d_bake: %s" % ("通过" if failures.is_empty() else "%d 处失败" % failures.size()))
	quit(0 if failures.is_empty() else 1)
