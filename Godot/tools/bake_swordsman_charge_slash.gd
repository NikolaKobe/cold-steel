extends SceneTree
## 蓄力剑气「拔刀斩」释放动画像素图集烘焙（v3：动作源＝Blender 导出的 3D clip）。
##
## 用法（需要真实渲染设备，无桌面环境用 Xvfb）。一朝向一进程：同进程连续烘 8 个朝向会串状态（第 4 个朝向后错位）。
##   for k in 0..7; do
##     xvfb-run -a godot --path Godot --rendering-driver opengl3 --audio-driver Dummy --resolution 640x480 \
##       --script res://tools/bake_swordsman_charge_slash.gd -- --mode=row --dir=$((k*45)) --out=/tmp/slash_row_$k.png
##   done
##   python3 tools/stitch_charge_slash.py /tmp/slash_row_{0..7}.png assets/swordsman-charge-slash.png
## 调试单帧：--mode=preview --dir=0（逐帧写 /tmp/probe/slash_d0_f00..19.png）
##
## 输入：res://tools/blender/swordsman-slash-3d.glb —— 由 tools/blender/build_slash_clip.py（Blender 4.5 headless）在
##   swordsman-armed-idle.glb 骨架上烘焙的纯 FK 动作 clip「Slash_Released」（20 帧 @30fps，逆袈裟·贴地扫上撩斩：
##   起手＝蓄力尾段刀藏身后 → 沉身下压 → 贴地扫到体侧前下方 → f6 上撩斩＝剑气出手帧 → 前上方定势 → 收势回 Armed_Idle 首帧）。
##   本脚本只负责「把 clip 逐帧用游戏同款像素管线（armed_idle.gdshader，正交机位 size 2.733，320 模型像素 → 80 像素格）
##   渲染成 8 朝向像素图集」，不再自己解 IK。
## 输出：res://assets/swordsman-charge-slash.png，1920×2560：8 朝向 × 20 帧、每帧 80×80，24 列排帧、每朝向 4 行
##   （帧号 = 列 + 行内偏移 × 24；朝向 k 对应瞄准角 k×45°，行块 k*4）。
const MODEL_PATH := "res://tools/blender/swordsman-slash-3d.glb"
const PIXEL_SHADER = preload("res://armed_idle.gdshader")
const CLIP := "Slash_Released"
const FPS := 30.0
const FRAMES := 20
const CELL := 80
const COLS := 24
var model_view: SubViewport
var pixel_view: SubViewport
var cam: Camera3D
var sun: DirectionalLight3D
var anim: AnimationPlayer
var skel: Skeleton3D

func _initialize() -> void:
	call_deferred("_run")

func _setup() -> void:
	pixel_view = SubViewport.new(); pixel_view.size = Vector2i(CELL, CELL); pixel_view.transparent_bg = true
	root.add_child(pixel_view); pixel_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	model_view = SubViewport.new(); model_view.size = Vector2i(320, 320); model_view.transparent_bg = true; model_view.own_world_3d = true
	root.add_child(model_view); model_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	# 直接运行时解析 glb（GLTFDocument），不依赖编辑器导入：tools/ 下的 glb 不进导出包也不生成 .import
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_file(ProjectSettings.globalize_path(MODEL_PATH), state)
	if err != OK: push_error("glb load failed: %d" % err)
	var model: Node = doc.generate_scene(state)
	model_view.add_child(model)
	skel = model.find_children("*", "Skeleton3D", true, false)[0]
	anim = model.find_children("*", "AnimationPlayer", true, false)[0]
	anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var a := anim.get_animation(CLIP)
	print("clip=", CLIP, " length=", a.length, " tracks=", a.get_track_count(), " bones=", skel.get_bone_count())
	cam = Camera3D.new(); cam.projection = Camera3D.PROJECTION_ORTHOGONAL; cam.size = 2.733333
	var env := Environment.new(); env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.ambient_light_color = Color.WHITE; env.ambient_light_energy = 0.68
	cam.environment = env
	model_view.add_child(cam)
	sun = DirectionalLight3D.new(); sun.light_energy = 0.90; model_view.add_child(sun)
	var rect := ColorRect.new(); rect.size = Vector2(pixel_view.size)
	var mat := ShaderMaterial.new(); mat.shader = PIXEL_SHADER
	mat.set_shader_parameter("model_tex", model_view.get_texture())
	rect.material = mat
	pixel_view.add_child(rect)

func _set_dir(dir_deg: float) -> void:
	var angle := deg_to_rad(dir_deg) - PI / 2.0
	var dv := Vector3(sin(angle), 0.0, cos(angle))
	cam.look_at_from_position(dv * 4.24 + Vector3.UP * 0.90, Vector3(0, -0.032, 0.08))
	sun.rotation_degrees = Vector3(-47, rad_to_deg(angle) - 35.0, 0)

func _render_px() -> Image:
	for _w in 3:
		await RenderingServer.frame_post_draw
	var img := pixel_view.get_texture().get_image()
	img.convert(Image.FORMAT_RGBA8)
	return img

func _run() -> void:
	_setup()
	var args := OS.get_cmdline_user_args()
	var mode := "preview"
	var out_path := "res://assets/swordsman-charge-slash.png"
	var only_dir := -1
	for a in args:
		if a.begins_with("--mode="): mode = a.substr(7)
		if a.begins_with("--out="): out_path = a.substr(6)
		if a.begins_with("--dir="): only_dir = int(a.substr(6))
	var dirs := [0, 45, 90, 135, 180, 225, 270, 315]
	if only_dir >= 0: dirs = [only_dir]
	var sheet := Image.create_empty(COLS * CELL, dirs.size() * 4 * CELL, false, Image.FORMAT_RGBA8)
	sheet.fill(Color(0, 0, 0, 0))
	for di in dirs.size():
		_set_dir(float(dirs[di]))
		anim.play(CLIP); anim.seek(0.0, true)
		for _w in 4:
			await RenderingServer.frame_post_draw
		for f in FRAMES:
			anim.play(CLIP)
			anim.seek(float(f) / FPS, true)
			var img: Image = await _render_px()
			if mode == "preview":
				DirAccess.make_dir_recursive_absolute("/tmp/probe")
				img.save_png("/tmp/probe/slash_d%d_f%02d.png" % [dirs[di], f])
			var col := f % COLS; var row := f / COLS
			sheet.blit_rect(img, Rect2i(0, 0, CELL, CELL), Vector2i(col * CELL, (di * 4 + row) * CELL))
	if mode == "bake" or mode == "row":
		var abs_path := ProjectSettings.globalize_path(out_path) if out_path.begins_with("res://") else out_path
		sheet.save_png(abs_path)
		print("saved ", abs_path, " ", sheet.get_size())
	quit(0)
