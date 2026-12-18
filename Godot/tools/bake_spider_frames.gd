## 蜘蛛三渲二离线烘焙工具（v2：八向行走）。
##
## 用法（需要真实渲染设备，无桌面环境用 Xvfb）：
##   DISPLAY=:99 godot --path Godot --script res://tools/bake_spider_frames.gd -- \
##       --model=res://assets/spiders/stalker.glb --anim=Walk --frames=8 --fps=12 \
##       --dirs=8 --profile=small --out=res://assets/spiders/baked/stalker_walk
##
## 产出：
##   <out>_d<0..7>_<000..007>.png   单帧（网格 64 或 128，透明底）；dirs=1 时为 <out>_000.png
##   <out>_atlas.png               帧图集：宽 frames*cell，高 dirs*cell，行 = 朝向
##   <out>_meta.json               运行时需要的尺寸/锚点/帧率/朝向说明
##
## 朝向索引 d = 0..7 顺时针：右、右下、下、左下、左、左上、上、右上（d*45°）
## 模型头朝 -X，按 φ = 180° - d*45° 绕 Y 轴旋转模型烘焙各向。
## 规格来源：docs/蜘蛛三渲二资产规格-v2.md

extends SceneTree
## 蜘蛛三渲二离线烘焙工具（第 1 步：只出图，不改游戏绘制）。
##
## 用法（需要真实渲染设备，无桌面环境用 Xvfb）：
##   DISPLAY=:99 godot --path Godot --script res://tools/bake_spider_frames.gd -- \
##       --model=res://assets/spiders/stalker.glb --anim=Walk --frames=8 --fps=12 \
##       --profile=small --out=res://assets/spiders/baked/stalker_walk
##
## 产出：
##   <out>_000.png ... <out>_007.png   单帧（网格 64 或 128，透明底）
##   <out>_atlas.png                   横向帧条（frames * cell 宽，cell 高）
##   <out>_meta.json                   运行时需要的尺寸/锚点/帧率/朝向说明
##
## 规格来源：docs/蜘蛛三渲二资产规格-v1.md

const PIXEL_SHADER := preload("res://tools/spider_pixel.gdshader")

# 与规格文档一致的两档配置。display 为游戏内显示边长（输出像素 × 2，与主角 80→160 同密度）
const PROFILES := {
	"small": {"grid": 64, "render": 256, "ortho": 2.2, "display": 128},
	"boss": {"grid": 256, "render": 1024, "ortho": 4.5, "display": 512},
}
const ELEVATION_DEG := 45.0      # 斜 45° 俯视
const CAMERA_DISTANCE := 6.0
const TARGET_HEIGHT := 0.0       # 模型原点定在蜘蛛身体中心，脚底在原点下方
const ANCHOR_Y_RATIO := 0.62     # 输出格内“身体中心”的纵向位置（脚在下方）
const LIGHT_EULER := Vector3(-52.0, -138.0, 0.0)  # 左上偏前的固定主光，与朝向无关
const AMBIENT_ENERGY := 0.68

var _model_view: SubViewport
var _pixel_view: SubViewport
var _camera: Camera3D
var _material: ShaderMaterial


func _init() -> void:
	var args := _parse_args()
	if args.is_empty() or not args.has("model") or not args.has("out"):
		print("用法: godot --path Godot --script res://tools/bake_spider_frames.gd -- --model=<glb|tscn> --out=<前缀> [--profile=small|boss] [--anim=Walk] [--frames=8] [--fps=12] [--loop=true]")
		quit(1)
		return
	var profile: Dictionary = PROFILES.get(args.get("profile", "small"), PROFILES["small"])
	var anim_name := String(args.get("anim", "Walk"))
	var frames := int(args.get("frames", "8"))
	var fps := float(args.get("fps", "12"))
	var loop := String(args.get("loop", "true")) != "false"
	var dirs := int(args.get("dirs", "8"))
	var bake_shadow := String(args.get("bake_shadow", "0")) in ["1", "true"]
	var out_prefix := String(args["out"])
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_prefix.get_base_dir()))
	await _bake(String(args["model"]), out_prefix, profile, anim_name, frames, fps, loop, dirs, bake_shadow)
	quit(0)



func _composite_shadow(img: Image, grid: int) -> void:
	var cx := float(grid) * 0.5
	var cy := float(grid) * 0.775
	var rx := float(grid) * 0.315
	var ry := float(grid) * 0.110
	var col := Color(0.03, 0.07, 0.06)
	var max_a := 0.50
	var x0 := maxi(0, int(cx - rx) - 1)
	var x1 := mini(grid - 1, int(cx + rx) + 1)
	var y0 := maxi(0, int(cy - ry) - 1)
	var y1 := mini(grid - 1, int(cy + ry) + 1)
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var dx := (float(x) + 0.5 - cx) / rx
			var dy := (float(y) + 0.5 - cy) / ry
			var d2 := dx * dx + dy * dy
			if d2 >= 1.0:
				continue
			var edge := 1.0 - sqrt(d2)
			var sa := max_a * clampf(edge / 0.55, 0.0, 1.0)
			if sa <= 0.01:
				continue
			var c := img.get_pixel(x, y)
			var a := c.a
			var out_a := a + sa * (1.0 - a)
			if out_a <= 0.001:
				continue
			img.set_pixel(x, y, Color(
				(c.r * a + col.r * sa * (1.0 - a)) / out_a,
				(c.g * a + col.g * sa * (1.0 - a)) / out_a,
				(c.b * a + col.b * sa * (1.0 - a)) / out_a,
				out_a))


func _parse_args() -> Dictionary:
	var result := {}
	for raw in OS.get_cmdline_user_args():
		var text := String(raw)
		if not text.begins_with("--"):
			continue
		var body := text.substr(2)
		var eq := body.find("=")
		if eq < 0:
			result[body] = "true"
		else:
			result[body.substr(0, eq)] = body.substr(eq + 1)
	return result


func _make_3d_view(size: int) -> SubViewport:
	var view := SubViewport.new()
	view.size = Vector2i(size, size)
	view.transparent_bg = true
	view.own_world_3d = true
	view.msaa_3d = Viewport.MSAA_4X
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	view.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	root.add_child(view)
	return view


func _make_pixel_view(model_view: SubViewport, profile: Dictionary) -> SubViewport:
	var view := SubViewport.new()
	view.size = Vector2i(int(profile["grid"]), int(profile["grid"]))
	view.transparent_bg = true
	view.disable_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	view.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	root.add_child(view)
	var rect := ColorRect.new()
	rect.size = Vector2(view.size)
	_material = ShaderMaterial.new()
	_material.shader = PIXEL_SHADER
	_material.set_shader_parameter("model_tex", model_view.get_texture())
	_material.set_shader_parameter("ratio", float(int(profile["render"]) / int(profile["grid"])))
	rect.material = _material
	view.add_child(rect)
	return view


func _bake(model_path: String, out_prefix: String, profile: Dictionary, anim_name: String,
		frames: int, fps: float, loop: bool, dirs: int, bake_shadow := false) -> void:
	var packed: PackedScene = load(model_path)
	if packed == null:
		push_error("找不到模型: %s" % model_path)
		return
	_model_view = _make_3d_view(int(profile["render"]))
	var model: Node3D = packed.instantiate()
	_model_view.add_child(model)
	_setup_environment()
	_setup_camera(float(profile["ortho"]))

	var anim_player := _find_first(model, "AnimationPlayer") as AnimationPlayer
	if anim_player == null:
		push_error("模型里没有 AnimationPlayer: %s" % model_path)
		return
	anim_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	if not anim_player.has_animation(anim_name):
		var names: Array = []
		for a in anim_player.get_animation_list():
			names.append(String(a))
		push_error("动画 %s 不存在，可用: %s" % [anim_name, ", ".join(names)])
		return
	var anim := anim_player.get_animation(anim_name)
	anim.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE

	_pixel_view = _make_pixel_view(_model_view, profile)
	await process_frame
	await RenderingServer.frame_post_draw

	var grid := int(profile["grid"])
	dirs = maxi(1, mini(8, dirs))
	var atlas := Image.create(grid * frames, grid * dirs, false, Image.FORMAT_RGBA8)
	atlas.fill(Color(0, 0, 0, 0))
	for d in dirs:
		# 模型初始头朝 -X（游戏角 180°）；第 d 向目标游戏角 d*45°（顺时针：右=0 下=90）
		# 绕 Y 旋转 φ 后朝向角 = 180° - φ，因此 φ = 180° - d*45°
		model.rotation.y = PI - float(d) * TAU / 8.0 * (1.0 if dirs == 8 else 0.0)
		if dirs != 8:
			model.rotation.y = 0.0
		_model_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		await process_frame
		await RenderingServer.frame_post_draw
		for i in frames:
			# 循环动画采样 [0, length) 均匀分布，不重复首尾帧
			var t := (float(i) / float(frames)) * anim.length if loop else float(i) / maxf(1.0, float(frames - 1)) * anim.length
			anim_player.play(anim_name)
			anim_player.seek(t, true)
			anim_player.advance(0.0)
			_model_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
			_pixel_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
			await process_frame
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			var image := _pixel_view.get_texture().get_image()
			image.convert(Image.FORMAT_RGBA8)
			image.resize(grid, grid, Image.INTERPOLATE_NEAREST)
			if bake_shadow:
				_composite_shadow(image, grid)
			if dirs == 1:
				image.save_png("%s_%03d.png" % [out_prefix, i])
			else:
				image.save_png("%s_d%d_%03d.png" % [out_prefix, d, i])
			atlas.blit_rect(image, Rect2i(0, 0, grid, grid), Vector2i(i * grid, d * grid))
	var atlas_path := out_prefix + "_atlas.png"
	atlas.save_png(atlas_path)

	var skeleton := _find_first(model, "Skeleton3D") as Skeleton3D
	var meta := {
		"name": out_prefix.get_file(),
		"source": model_path,
		"animation": anim_name,
		"frames": frames,
		"fps": fps,
		"loop": loop,
		"cell": grid,
		"display": int(profile["display"]),
		"scale": int(profile["display"]) / grid,
		"anchor": [grid * 0.5, grid * ANCHOR_Y_RATIO],
		"dirs": dirs,
		"dir_order": ["E", "SE", "S", "SW", "W", "NW", "N", "NE"].slice(0, dirs),
		"direction_deg": 45,
		"row_is_direction": true,
		"mirror_for_right": false,
		"ortho_size": float(profile["ortho"]),
		"elevation_deg": ELEVATION_DEG,
		"atlas": atlas_path.get_file(),
		"bones": skeleton.get_bone_count() if skeleton != null else 0,
	}
	var file := FileAccess.open(out_prefix + "_meta.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(meta, "  ") + "\n")
	file.close()
	print("BAKE OK: %s (%d 向 × %d 帧, %dx%d, 显示 %dpx, 动画 %s)" % [out_prefix, dirs, frames, grid, grid, int(profile["display"]), anim_name])


func _setup_environment() -> void:
	var world := _model_view.find_world_3d()
	if world != null:
		world.environment = Environment.new()
		var env := world.environment
		env.background_mode = Environment.BG_CLEAR_COLOR
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color.WHITE
		env.ambient_light_energy = AMBIENT_ENERGY
		env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var sun := DirectionalLight3D.new()
	sun.light_energy = 0.90
	sun.rotation_degrees = LIGHT_EULER
	_model_view.add_child(sun)


func _setup_camera(ortho: float) -> void:
	_camera = Camera3D.new()
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.size = ortho
	_model_view.add_child(_camera)
	var elevation := deg_to_rad(ELEVATION_DEG)
	var target := Vector3(0.0, TARGET_HEIGHT, 0.0)
	# 相机架在目标正前上方俯视 45°：屏幕右 = 世界 +X，因此模型头朝 -X 即烘焙出“向左走”
	var offset := Vector3(0.0, sin(elevation), cos(elevation)) * CAMERA_DISTANCE
	_camera.look_at_from_position(target + offset, target, Vector3.UP)
	_camera.current = true


func _find_first(node: Node, type_name: String) -> Node:
	var found := node.find_children("*", type_name, true, false)
	return found[0] if not found.is_empty() else null