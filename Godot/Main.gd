extends Node2D

const Run = preload("res://run.gd")
const Dungeon = preload("res://dungeon.gd")
const Data = preload("res://data_registry.gd")
const Meta = preload("res://meta.gd")
const Battlefield = preload("res://battlefield.gd")
const CombatFeedback = preload("res://combat_feedback.gd")
const HeroAudio = preload("res://hero_audio.gd")
const EnemyAudio = preload("res://enemy_audio.gd")
const TouchControls = preload("res://touch_controls.gd")
const PcHubUi = preload("res://pc_hub_ui.gd")
const SoulCards = preload("res://soul_cards.gd")
const CardArt = preload("res://card_art.gd")
const SIZE := Vector2(960, 600)
const INK := Color("#11101b")
const TEXT := Color("#ede7f1")
const MUTED := Color("#b4a9c1")
const EDGE := Color("#42374e")
const CYAN := Color("#9ee7ed")
const GOLD := Color("#edc581")
# PC 端 HUD 按钮默认位置（绑定 N / F，也可鼠标点按并可在暂停菜单里拖动）；手机端用触屏按钮
const PC_BUTTON_SIZE := Vector2(216, 36)
const PC_TREASURE_HOME := Vector2(82, 118)
const PC_COUNTER_HOME := Vector2(82, 160)
const PC_SKILL_SIZE := Vector2(116, 40)
const PC_SKILL_HOMES := [Vector2(298, 552), Vector2(422, 552), Vector2(546, 552)]
const ROOM_COLORS := [Color("#82b4e4"), Color("#9b88bb"), GOLD,
	Color("#9fd2a9"), Color("#e4828b"), CYAN, Color("#d9a6f0")]
const CARD_RECTS := [Rect2(173, 221, 286, 204), Rect2(501, 221, 286, 204)]
const EVENT_RECTS := [Rect2(150, 324, 310, 104), Rect2(500, 324, 310, 104)]
const SKILL_ACTIONS: Array[StringName] = [&"card_1", &"card_2", &"card_3"]
const CARD_OK := Rect2(322, 508, 150, 40)
const CARD_CANCEL := Rect2(488, 508, 150, 40)
const START_BUTTON := Rect2(370, 442, 220, 43)
const META_BUTTON := Rect2(340, 494, 280, 38)
const MOBILE_LOGO_RECT := Rect2(80, 18, 240, 169)
const MOBILE_DIVIDER_Y := 202.0
const MOBILE_MAIN_RECTS := [
	Rect2(34, 214, 332, 64),
	Rect2(34, 280, 332, 58),
	Rect2(34, 340, 332, 60),
	Rect2(34, 404, 332, 60),
]
const MOBILE_OPT_HEADER_Y := 92.0
const MOBILE_OPT_DIVIDER_Y := 116.0
const MOBILE_OPT_RECTS := [
	Rect2(34, 148, 352, 66),
	Rect2(34, 224, 352, 66),
	Rect2(34, 300, 352, 66),
	Rect2(34, 392, 352, 66),
]
const PC_TITLE_BG_SRC := Rect2(128, 0, 2304, 1440)
const PC_TITLE_BG_FULL := Rect2(0, 0, 2560, 1440)
const SETTINGS_PATH := "user://settings.cfg"
const PC_ASPECT_MODES := ["auto", "16:9", "16:10"]
const PC_LOGO_RECT := Rect2(46, 66, 304, 214)
const PC_DIVIDER_Y := 302.0
const PC_MENU_LABELS := ["NEW GAME", "CONTINUE", "OPTION", "EXIT"]
const PC_MENU_RECTS := [
	Rect2(98, 318, 200, 34),
	Rect2(98, 358, 200, 34),
	Rect2(98, 398, 200, 34),
	Rect2(98, 438, 200, 34),
]
const PC_OPTION_HEADER_Y := 186.0
const PC_OPTION_DIVIDER_Y := 208.0
const PC_OPTION_RECTS := [
	Rect2(44, 232, 308, 38),
	Rect2(44, 274, 308, 38),
	Rect2(44, 316, 308, 38),
	Rect2(44, 358, 308, 38),
	Rect2(44, 400, 308, 38),
	Rect2(44, 442, 308, 38),
	Rect2(98, 490, 200, 36),
]
const PC_SLOT_RECTS := [
	Rect2(44, 232, 308, 62),
	Rect2(44, 302, 308, 62),
	Rect2(44, 372, 308, 62),
	Rect2(98, 454, 200, 36),
]
const PAUSE_PANEL := Rect2(282, 132, 396, 360)
const PAUSE_CITY_BUTTON := Rect2(360, 260, 240, 42)
const PAUSE_END_BUTTON := Rect2(360, 312, 240, 42)
const PAUSE_LAYOUT_BUTTON := Rect2(360, 364, 240, 42)
const PAUSE_CONFIRM_OK := Rect2(320, 366, 150, 42)
const PAUSE_CONFIRM_CANCEL := Rect2(490, 366, 150, 42)
## 暂停里的「按键布局」编辑页：顶部为说明与重置/完成按钮，按钮可拖动
const LAYOUT_RESET_BUTTON := Rect2(610, 18, 150, 36)
const LAYOUT_DONE_BUTTON := Rect2(772, 18, 160, 36)
const MOBILE_LAYOUT_DEFS := [
	["pad", "摇杆", 76.0], ["atk", "斩", 64.0], ["dash", "闪", 44.0],
	["charge", "SP", 38.0], ["treasure", "宝", 34.0], ["counter", "反", 40.0], ["pause", "暂停", 24.0],
]
const META_BACK := Rect2(360, 548, 240, 36)
const META_CARDS := [
	Rect2(52, 118, 404, 56), Rect2(52, 186, 404, 56), Rect2(52, 254, 404, 56), Rect2(52, 322, 404, 56),
	Rect2(504, 118, 404, 56), Rect2(504, 186, 404, 56), Rect2(504, 254, 404, 56), Rect2(504, 322, 404, 56),
	Rect2(52, 404, 404, 56), Rect2(504, 404, 404, 56),
]

var run := Run.new()
var battlefield := Battlefield.new()
var _room_fade := ColorRect.new()
var _fade_revision := -1
var hud := Node2D.new()
var pc_title_art := Node2D.new()
var pc_hub := PcHubUi.new()
## 主城场景：蔓芭小镇。旧主城仍在，换回 "res://hub_city.tscn" 即可
const CITY_SCENE := "res://town/town.tscn"
const Transition = preload("res://transition.gd")
const CrtFilter = preload("res://crt_filter.gd")
var city: Node3D = null   ## P6：局外 HD-2D 主城，进入局外时实例化，开局时释放
var hub_in_run := false
var _hub_return_valid := false
var _hub_return_pos := Vector3.ZERO
var _hub_return_facing := "front"
var pause_confirm_action := "" # ""=常规暂停, "city"=确认返回小镇, "title"=确认结束游戏
var settings_path := SETTINGS_PATH   ## 设置文件路径（测试可改到隔离目录）
var touch: Control = null
## 按键布局：PC 的 HUD 按钮位置与手机触屏按钮中心（存 settings.cfg 的 layout_pc / layout_mobile）
var pc_treasure_pos := PC_TREASURE_HOME
var pc_counter_pos := PC_COUNTER_HOME
var pc_skill_positions: Array[Vector2] = [Vector2(298, 552), Vector2(422, 552), Vector2(546, 552)]
var layout_editing := false
var layout_drag_id := ""
var layout_drag_offset := Vector2.ZERO
var _layout_mouse_was_down := false
var _touch_buy_hold := false   ## 手机买完东西后仍按住攻击键时，等松手再允许出刀
var _mouse_aims := true        ## 最近一次出刀用的是鼠标：技能跟着鼠标放；用键盘出刀的人朝面前放
## 血脉觉醒横幅（龙族 / 魔族）：band 只含不透明横幅主体（按时间轴用 shader 裁成动态矩形），
## fx 只含叠加光效/火星/斜斩/闪白（加色混合），背景由游戏实时画面 + 本层暗角叠出，
## 不再把游戏截图烘焙进视频。
const BRANCH_BANNER_VIDEOS := {
	1: {
		"band": "res://assets/banner/awaken_dragon_band.ogv",
		"fx": "res://assets/banner/awaken_dragon_fx.ogv",
	},
	2: {
		"band": "res://assets/banner/awaken_demon_band.ogv",
		"fx": "res://assets/banner/awaken_demon_fx.ogv",
	},
}
## 与 tmp_demon_portrait/make_banner_layers.py 的时间轴一一对应（画面基准 1280x800）
const BRANCH_BANNER_TIMELINES := {
	1: {
		"t_slit": 0.12, "t_w": 0.36, "t_open": 0.56, "t_hold": 0.82,
		"t_face": 1.30, "t_out0": 3.24, "t_out1": 3.78,
		"eh": 230.0, "fh": 420.0, "center": 400.0,
		"tint": Color(0.16, 0.09, 0.02),
	},
	2: {
		"t_slit": 0.12, "t_w": 0.36, "t_open": 0.56, "t_hold": 0.82,
		"t_face": 1.30, "t_out0": 3.24, "t_out1": 3.78,
		"eh": 150.0, "fh": 360.0, "center": 400.0,
		"tint": Color(0.18, 0.03, 0.05),
	},
}
const BRANCH_BANNER_TIMEOUT := 4.25
const BRANCH_BANNER_DESIGN_H := 800.0
const BRANCH_BANNER_MASK_SHADER := """shader_type canvas_item;
uniform float active = 0.0;
uniform vec4 band_rect = vec4(0.5, 0.5, 0.5, 0.5);
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float e = 0.0016;
	float mx = smoothstep(band_rect.x, band_rect.x + e, UV.x) * (1.0 - smoothstep(band_rect.z - e, band_rect.z, UV.x));
	float my = smoothstep(band_rect.y, band_rect.y + e, UV.y) * (1.0 - smoothstep(band_rect.w - e, band_rect.w, UV.y));
	c.a *= mx * my * active;
	COLOR = c;
}
"""
const BRANCH_BANNER_DIM_SHADER := """shader_type canvas_item;
uniform float strength = 0.0;
uniform vec4 tint : source_color = vec4(0.16, 0.04, 0.05, 1.0);
void fragment() {
	vec2 p = (UV - vec2(0.5)) * vec2(1.28, 0.92);
	float d = length(p);
	float k = mix(0.36, 1.0, smoothstep(0.24, 0.72, d));
	COLOR = vec4(tint.rgb, clamp(k * strength, 0.0, 1.0));
}
"""
var _branch_banner_layer: CanvasLayer = null
var _branch_banner_dim: ColorRect = null
var _branch_banner_dim_mat: ShaderMaterial = null
var _branch_banners := {}
var _branch_banner_active := false
var _branch_banner_branch := 0
var _branch_banner_time := 0.0
var meta_msg := ""
var boot_guard := 0.3
## 安卓系统返回键（project.godot 关了 quit_on_go_back）：标题页退出游戏，其余当作暂停 / 返回
var _back_requested := false
var transition: CanvasLayer          ## 切场景的黑场过渡；测试脚本直接挂 Main 时为空，切换照旧同步完成
var loading := false                 ## 过渡进行中：Main 停止处理输入和刷新画面
var meta_msg_time := 0.0
var pc_menu_index := 0
var pc_option_open := false
var pc_option_index := 0
var pc_slot_mode := "" # ""=关闭, "new"=新游戏选档, "continue"=继续游戏选档
var pc_slot_index := 0
var pc_slot_summaries: Array[Dictionary] = []
var pc_slot_confirm_overwrite := -1
var pc_slot_confirm_delete := -1
var crash_prompt_open := false
var crash_prompt_index := 0 # 0=继续中断对局, 1=放弃并进入主城
var crash_prompt_info := {}
const CRASH_BTN_CONTINUE := Rect2(316, 338, 152, 42)
const CRASH_BTN_ABANDON := Rect2(492, 338, 152, 42)
var _delete_key_held := false
# Shift / L 都是 dash 键：按住其中一个时再按另一个，dash 动作已处于按下状态，just_pressed 不会触发；记录两个实体键的上一帧状态来取按下沿
var _dash_shift_down := false
var _mouse_counter_down := false   ## PC 鼠标按住 HUD「反击」按钮：只算一次按下沿，松手清掉
var _dash_l_down := false
var pc_sub_t := 0.0
var pc_volume_pct := 100
var pc_aspect_mode := "auto"
var pc_crt := false                  ## 设置里的「复古屏幕」，只在 PC 提供
var crt_filter := CrtFilter.new()
var _active_aspect_mode := "16:10"
var pc_language := "en"
var pc_title_notice := ""
var pc_title_notice_time := 0.0
var mob_flash_kind := 0 # 0=主菜单, 1=设置页
var mob_flash_idx := -1
var mob_flash_t := 0.0
var _last_pc_hover_pos := Vector2(-1.0, -1.0)
var _pc_canvas_scale_active := false
var font: Font = preload("res://assets/fonts/coldsteel_font.ttf")
var pc_menu_font: Font = preload("res://assets/fonts/Almendra-Bold.ttf")
var pc_title_logo: Texture2D = preload("res://assets/title_logo_pc.png")
var title_pose := ShaderMaterial.new()
var title_anim_time := 0.0
@onready var combat_feedback: CombatFeedback = $CombatFeedback
var hero_audio: HeroAudio = null
var enemy_audio: EnemyAudio = null

func enable_transitions() -> void:
	transition = Transition.new()
	add_child(transition)


func _ready() -> void:
	if get_tree().current_scene == self and DisplayServer.get_name() != "headless":
		enable_transitions()
	pc_language = _detect_default_language()
	_load_display_settings()
	TranslationServer.set_locale("zh_CN" if pc_language == "zh" else "en")
	_apply_aspect_mode(true)
	_register_keys(&"move_left", [KEY_A, KEY_LEFT])
	_register_keys(&"move_right", [KEY_D, KEY_RIGHT])
	_register_keys(&"move_up", [KEY_W, KEY_UP])
	_register_keys(&"move_down", [KEY_S, KEY_DOWN])
	_register_keys(&"confirm", [KEY_J, KEY_SPACE])
	_register_keys(&"buy", [KEY_J])
	_register_keys(&"pause", [KEY_P, KEY_ESCAPE])
	_register_keys(&"restart", [KEY_R])
	_register_keys(&"meta", [KEY_T])
	_register_keys(&"hub", [KEY_TAB])
	_register_keys(&"toggle_armed_motion", [KEY_F6])
	_register_keys(&"dash", [KEY_SHIFT, KEY_L])
	_register_keys(&"charge", [KEY_K])
	_register_keys(&"treasure", [KEY_N])
	_register_keys(&"counter", [KEY_F])
	for i in SKILL_ACTIONS.size():
		_register_keys(SKILL_ACTIONS[i], [KEY_1 + i])
	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_LEFT
	InputMap.action_add_event(&"confirm", mouse)
	battlefield.font = font
	battlefield.run = run
	run.battlefield = battlefield
	battlefield.armed_motion_enabled = "--classic-idle" not in OS.get_cmdline_user_args()
	battlefield.combat_feedback = combat_feedback
	run.knockback_scale = combat_feedback.knockback_scale
	run.material_hit.connect(combat_feedback.on_material_hit)
	run.camera_shake.connect(combat_feedback.trigger_shake)
	run.ground_rumble.connect(combat_feedback.rumble)
	run.branch_awakened.connect(_on_run_branch_awakened)
	hero_audio = HeroAudio.new()
	hero_audio.name = "HeroAudio"
	add_child(hero_audio)
	run.hero_action.connect(hero_audio.on_hero_action)
	enemy_audio = EnemyAudio.new()
	enemy_audio.name = "EnemyAudio"
	add_child(enemy_audio)
	run.enemy_action.connect(enemy_audio.on_enemy_action)
	add_child(battlefield)
	_room_fade.color = Color(0.01, 0.015, 0.025, 0.0)
	_room_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_room_fade.visible = false
	add_child(_room_fade)
	pc_title_art.show_behind_parent = true
	pc_title_art.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_setup_title_art_layers()
	pc_title_art.draw.connect(_draw_pc_title_art)
	hud.add_child(pc_title_art)
	pc_hub.setup(run, font, pc_menu_font)
	pc_hub.visible = false
	pc_hub.start_run_requested.connect(_on_hub_start_run)
	pc_hub.start_region_requested.connect(_on_hub_start_region)
	pc_hub.close_requested.connect(_on_hub_close)
	pc_hub.return_city_requested.connect(_on_hub_return_city)
	pc_hub.end_run_requested.connect(_on_hub_end_run)
	pc_hub.tab_selected.connect(_on_hub_tab_selected)
	hud.add_child(pc_hub)
	hud.draw.connect(_draw_hud)
	add_child(hud)
	if OS.has_feature("mobile") or DisplayServer.is_touchscreen_available() \
			or "--touch" in OS.get_cmdline_args() or "--touch" in OS.get_cmdline_user_args():
		var layer := CanvasLayer.new()
		layer.layer = 32
		add_child(layer)
		touch = TouchControls.new()
		layer.add_child(touch)
	_load_layout_settings()
	_setup_branch_banners()
	add_child(crt_filter)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if run != null and run.mode == Run.Mode.TITLE and not pc_option_open and pc_slot_mode == "":
			get_tree().quit()
		else:
			_back_requested = true
	elif what == NOTIFICATION_WM_CLOSE_REQUEST:
		# PC 主动关窗视为退出游戏：清掉崩溃恢复快照并按阵亡规则结算本局余烬，不允许下次续玩
		if run != null and (run.mode in [Run.Mode.PLAY, Run.Mode.PAUSE, Run.Mode.BRANCH, Run.Mode.REWARD, Run.Mode.EVENT, Run.Mode.CARD]
				or (run.mode == Run.Mode.META and hub_in_run)):
			run.quit_active_run()
	elif what == NOTIFICATION_APPLICATION_PAUSED:
		# 移动端切后台可能被系统直接回收进程，同步落盘一次崩溃恢复快照防止进度丢失
		if run != null and (run.mode in [Run.Mode.PLAY, Run.Mode.PAUSE, Run.Mode.BRANCH, Run.Mode.REWARD, Run.Mode.EVENT, Run.Mode.CARD]
				or (run.mode == Run.Mode.META and hub_in_run)):
			var pause_override := Run.Mode.PAUSE if run.mode in [Run.Mode.META, Run.Mode.CARD] else -1     # 看卡时东西还在地上，续玩回到战场再捡
			run.save_crash_snapshot(pause_override, true)


func _input(event: InputEvent) -> void:
	if not pc_hub.visible:
		return
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			pc_hub.handle_wheel(-1)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			pc_hub.handle_wheel(1)

func _register_keys(action: StringName, keys: Array) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action)
	for key: Key in keys:
		var event := InputEventKey.new()
		event.physical_keycode = key
		InputMap.action_add_event(action, event)

func _physics_process(dt: float) -> void:
	if loading:
		_back_requested = false
		return
	if _branch_banner_active:
		_step_branch_banner(dt)
		return
	if Input.is_action_just_pressed(&"toggle_armed_motion"):
		battlefield.armed_motion_enabled = not battlefield.armed_motion_enabled
	var movement := Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")
	var choice := int(Input.is_action_just_pressed(&"move_right")) - int(Input.is_action_just_pressed(&"move_left"))
	var confirm := Input.is_action_just_pressed(&"confirm")
	var attack := Input.is_action_pressed(&"confirm")
	var buy := Input.is_action_just_pressed(&"buy")
	var pause := Input.is_action_just_pressed(&"pause") or _back_requested
	_back_requested = false
	var restart := Input.is_action_just_pressed(&"restart")
	var meta_pressed := Input.is_action_just_pressed(&"meta")
	var dash_pressed := Input.is_action_just_pressed(&"dash")
	var dash_held := Input.is_action_pressed(&"dash")
	var treasure_pressed := Input.is_action_just_pressed(&"treasure")
	var counter_pressed := Input.is_action_just_pressed(&"counter")
	var counter_held := Input.is_action_pressed(&"counter")
	var skill_pressed := -1
	for i in SKILL_ACTIONS.size():
		if Input.is_action_just_pressed(SKILL_ACTIONS[i]):
			skill_pressed = i
	# 按住 Shift 奔跑时再按 L（或按住 L 时再按 Shift）：单独跟踪两个实体键的按下沿，任一键新按下都触发闪避
	var dash_shift_down := Input.is_physical_key_pressed(KEY_SHIFT)
	var dash_l_down := Input.is_physical_key_pressed(KEY_L)
	if (dash_shift_down and not _dash_shift_down) or (dash_l_down and not _dash_l_down):
		dash_pressed = true
	_dash_shift_down = dash_shift_down
	_dash_l_down = dash_l_down
	# SP 键（K / 鼠标右键 / 手机 SP 按钮）：满 20 杀后按下化魔；长按不再蓄力
	var sp_pressed := Input.is_action_just_pressed(&"charge") \
		or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
	var mouse_pos := get_local_mouse_position()
	# 瞄准角统一成「屏幕系罗盘角」（与朝向贴图/剑气八向一致）：鼠标取「主角屏幕位置 → 光标」的方向。
	# 以前这里用 to_map(mouse) 得到世界方向（HD-2D 下与屏幕方向差最多二十多度），后面再按屏幕角做剑气扇角补偿
	# 就叠加成两倍偏差——屏幕正下打出去会斜一截。现在传进来的 aim_point 全是「主角位置 + 屏幕方向×240」。
	var mouse_screen := battlefield.to_screen(run.player.pos)
	var aim_angle := (mouse_pos - mouse_screen).angle()
	var aim_point := run.player.pos + Vector2.from_angle(aim_angle) * 240.0
	# 键盘攻击 / 蓄力（J、空格、K）不再跟鼠标瞄准，而是朝主角面前的方向出刀；
	# 鼠标左键 / 右键攻击仍保持鼠标瞄准。触屏路径在下面会覆盖 aim_point。
	if _keyboard_attack_pressed():
		_mouse_aims = false
	elif Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		_mouse_aims = true
	if run.mode == Run.Mode.PLAY and (_keyboard_attack_pressed() or (skill_pressed >= 0 and not _mouse_aims)):
		aim_point = run.player.pos + _keyboard_facing_dir(movement) * 240.0
	var tap := Vector2(-1.0, -1.0)
	var city_free: bool = run.mode == Run.Mode.META and city != null and city.focused == "" and not city.overlay_open()
	if touch != null:
		touch.ui_mode = run.mode != Run.Mode.PLAY and not city_free
		touch.city_mode = city_free
		_sync_touch_buy_button()
		if touch.move_vec != Vector2.ZERO:
			movement = touch.move_vec
		if not touch.attack_held:
			_touch_buy_hold = false
		if touch.attack_pressed:
			# 靠近商品时攻击键已变形为「购买」按钮：按下只购买，不出刀、不触发其他确认
			if touch.buy_mode:
				buy = true
				_touch_buy_hold = true
			elif not _touch_buy_hold:
				confirm = true
		if touch.attack_held and not touch.buy_mode and not _touch_buy_hold:
			attack = true
		if touch.pause_pressed:
			pause = true
		if touch.dash_pressed:
			dash_pressed = true
		if touch.dash_held:
			dash_held = true
		if touch.treasure_pressed:
			treasure_pressed = true
		if touch.counter_pressed:
			counter_pressed = true
		if touch.counter_held:
			counter_held = true
		touch.counter_state = int(run.player.counter_state)
		match run.player.counter_state:
			Run.COUNTER_CHARGE:
				touch.counter_ratio = clampf(run.player.counter_time / Run.COUNTER_CHARGE_TIME, 0.0, 1.0)
			Run.COUNTER_GUARD:
				touch.counter_ratio = clampf(1.0 - run.player.counter_time / Run.COUNTER_GUARD_TIME, 0.0, 1.0)
			Run.COUNTER_DASH:
				touch.counter_ratio = clampf(run.player.counter_time / Run.COUNTER_DASH_TIME, 0.0, 1.0)
			Run.COUNTER_RECOVERY:
				touch.counter_ratio = clampf(run.player.counter_time / Run.COUNTER_RECOVERY_TIME, 0.0, 1.0)
			_:
				touch.counter_ratio = 0.0
		var owns_smoke: bool = run.has_treasure(Run.TREASURE_SMOKE)
		var owns_jux: bool = run.has_treasure(Run.TREASURE_JUXTAPOSITION)
		var jux_active: bool = run.player.jux_time > 0.0
		var smoke_active: bool = run.player.stealth_time > 0.0
		touch.treasure_owned = owns_smoke or owns_jux
		touch.treasure_active = jux_active or smoke_active
		if jux_active and (not smoke_active or run.player.jux_time >= run.player.stealth_time):
			touch.treasure_time = run.player.jux_time
			touch.treasure_ratio = clampf(run.player.jux_time / maxf(0.01, run.juxtaposition_duration()), 0.0, 1.0)
		elif smoke_active:
			touch.treasure_time = run.player.stealth_time
			touch.treasure_ratio = clampf(run.player.stealth_time / maxf(0.01, run.stealth_duration()), 0.0, 1.0)
		else:
			touch.treasure_time = 0.0
			touch.treasure_ratio = 0.0
		var cd_id: String = Run.TREASURE_SMOKE
		if owns_jux and owns_smoke:
			cd_id = Run.TREASURE_JUXTAPOSITION if run.treasure_cooldown(Run.TREASURE_JUXTAPOSITION) >= run.treasure_cooldown(Run.TREASURE_SMOKE) else Run.TREASURE_SMOKE
		elif owns_jux:
			cd_id = Run.TREASURE_JUXTAPOSITION
		touch.treasure_cd = run.treasure_cooldown(cd_id)
		touch.treasure_cd_ratio = clampf(1.0 - touch.treasure_cd / maxf(0.01, run.treasure_cooldown_total(cd_id)), 0.0, 1.0)
		touch.dash_ratio = clampf(1.0 - run.player.dash_cooldown / maxf(0.01, run.dash_cooldown_total()), 0.0, 1.0)
		touch.charge_unlocked = true
		touch.demon_mode = run.player.sp_active
		touch.charge_ratio = run.sp_ratio()
		touch.charge_ready = run.sp_ready() or run.player.sp_active
		touch.charge_held = false
		if touch.charge_pressed:
			sp_pressed = true
		aim_point = run.player.pos + Vector2.from_angle(run.facing_angle()) * 240.0
		if touch.tap_pos.x >= 0.0:         # 触点是整块画布的坐标，16:9 时界面居中、左边让出一条，换算到界面坐标再判点中了什么
			tap = Vector2(maxf(0.0, touch.tap_pos.x - position.x), touch.tap_pos.y - position.y)
		if tap.x >= 0.0:
			if run.mode == Run.Mode.PAUSE:
				if not PAUSE_PANEL.has_point(tap) and pause_confirm_action == "":
					pause = true
			elif run.mode == Run.Mode.OVER or run.mode == Run.Mode.WIN:
				restart = true
			elif run.mode == Run.Mode.PLAY:
				skill_pressed = _skill_slot_at(tap)
				if skill_pressed < 0:
					run.buy_target = battlefield.to_map(tap)
	if run.mode == Run.Mode.BRANCH:
		var hit2 := Vector2(-1.0, -1.0)
		if tap.x >= 0.0:
			hit2 = tap
		elif confirm and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			hit2 = mouse_pos
		if hit2.x >= 0.0:
			confirm = false
			for card_index in CARD_RECTS.size():
				if CARD_RECTS[card_index].has_point(hit2):
					choice = -1 if card_index == 0 else 1
					confirm = true
					break
	if run.mode == Run.Mode.REWARD:
		var hit := Vector2(-1.0, -1.0)
		if tap.x >= 0.0:
			hit = tap
		elif confirm and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			hit = mouse_pos
		if hit.x >= 0.0:
			confirm = false
			for card_index in CARD_RECTS.size():
				if CARD_RECTS[card_index].has_point(hit):
					choice = -1 if card_index == 0 else 1
					confirm = true
					break
	if run.mode == Run.Mode.EVENT:
		var hit_event := Vector2(-1.0, -1.0)
		if tap.x >= 0.0:
			hit_event = tap
		elif confirm and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			hit_event = mouse_pos
		if hit_event.x >= 0.0:
			confirm = false
			for card_index in EVENT_RECTS.size():
				if EVENT_RECTS[card_index].has_point(hit_event):
					choice = -1 if card_index == 0 else 1
					confirm = true
					break
	if run.mode == Run.Mode.CARD:
		var hit_card := Vector2(-1.0, -1.0)
		if tap.x >= 0.0:
			hit_card = tap
		elif confirm and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			hit_card = mouse_pos
		if hit_card.x >= 0.0:
			confirm = _card_ok_rect().has_point(hit_card)
			if run.card_view.has("small"):
				if CARD_CANCEL.has_point(hit_card):
					pause = true
				for i in run.cards.socket_count():
					if _socket_rect(i).has_point(hit_card):         # 第一下选中，看清变化；再点一下才插
						confirm = run.card_pick == i
						run.card_pick = i
	# 启动最初几帧屏蔽输入，避免点窗口 / 模拟事件直接把开局点掉
	if boot_guard > 0.0:
		boot_guard -= dt
		movement = Vector2.ZERO
		choice = 0
		confirm = false
		attack = false
		buy = false
		pause = false
		restart = false
		meta_pressed = false
		dash_pressed = false
		dash_held = false
		sp_pressed = false
		treasure_pressed = false
		skill_pressed = -1
		counter_pressed = false
		counter_held = false
		tap = Vector2(-1.0, -1.0)
	# PC：鼠标点 HUD 上的宝物按钮等同按 N（不让这次左键同时触发出刀）
	if touch == null and run.mode == Run.Mode.PLAY and confirm and treasure_pressed == false \
			and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and _pc_treasure_rect().has_point(mouse_pos):
		treasure_pressed = true
		confirm = false
		attack = false
	# PC：鼠标按住 HUD 上的「反击」按钮等同按住 F（按下沿只算一次，松手触发判定体；不让左键同时出刀）
	if touch == null and run.mode == Run.Mode.PLAY and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and _pc_counter_rect().has_point(mouse_pos):
		counter_held = true
		if not _mouse_counter_down:
			counter_pressed = true
			_mouse_counter_down = true
		confirm = false
		attack = false
		buy = false
	elif touch == null and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_mouse_counter_down = false
	# 鼠标点技能槽等同按数字键，朝面前放（鼠标此刻指着屏幕底部）；按住期间不出刀
	if touch == null and run.mode == Run.Mode.PLAY and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and _skill_slot_at(mouse_pos) >= 0:
		if confirm:
			skill_pressed = _skill_slot_at(mouse_pos)
			aim_point = run.player.pos + Vector2.from_angle(run.facing_angle()) * 240.0
		confirm = false
		attack = false
	var entered_meta := false
	if run.mode == Run.Mode.TITLE:
		if _is_pc_title():
			var pc_res := _handle_pc_title_input(mouse_pos, confirm, pause, meta_pressed)
			confirm = bool(pc_res.get("start", false))
			entered_meta = bool(pc_res.get("entered_meta", false))
			if bool(pc_res.get("resumed_crash", false)):
				_exit_city()
				pc_hub.visible = false
				hub_in_run = false
				combat_feedback.clear()
			elif entered_meta:
				hub_in_run = false
				_enter_city(int(pc_res.get("tab", 0)))
			pause = false
		else:
			var hit_title := Vector2(-1.0, -1.0)
			if tap.x >= 0.0:
				hit_title = tap
			elif confirm and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
				hit_title = mouse_pos
			var mob_res := _handle_mobile_title_input(hit_title, confirm, pause, meta_pressed)
			entered_meta = bool(mob_res.get("entered_meta", false))
			if bool(mob_res.get("resumed_crash", false)):
				_exit_city()
				pc_hub.visible = false
				hub_in_run = false
				combat_feedback.clear()
			# 手机「开始」也进 3D 主城（与 PC 一致），从回廊之门开局
			elif bool(mob_res.get("start", false)) or entered_meta:
				run.mode = Run.Mode.META
				hub_in_run = false
				var mob_tab := int(mob_res.get("tab", 1 if entered_meta and not bool(mob_res.get("start", false)) else 0))
				_enter_city(mob_tab)
				entered_meta = true
			confirm = false
			pause = false
	if run.mode == Run.Mode.PLAY and touch == null and boot_guard <= 0.0 \
			and Input.is_action_just_pressed(&"hub"):
		run.save_crash_snapshot()
		hub_in_run = true
		run.mode = Run.Mode.META
		pc_hub.open(true)
		entered_meta = true
	if run.mode == Run.Mode.META and not entered_meta:
		if city != null and city.focused == "" and city.overlay_open():
			city.drive = Vector2.ZERO
			city.drive_run = false
			if pause:
				city.close_overlay()
		elif city != null and city.focused == "":
			# 城中自由行走：键盘移动 / 交互 / Q E 由主城自己处理；手机由触屏控件驱动。Esc / T / 返回键回标题
			if touch != null:
				city.drive = touch.move_vec
				city.drive_run = touch.is_running()
				var near: Dictionary = city.get(&"near_point")
				touch.city_label = "" if near.is_empty() else ("进入回廊" if int(near.tab) < 0 else str(near.name))
				if touch.interact_pressed and not near.is_empty():
					city.drive = Vector2.ZERO
					city.activate(str(near.id))
				elif touch.travel_step != 0:
					city.travel(touch.travel_step)
			if city != null and city.focused == "" and (pause or meta_pressed):
				_exit_city()
				run.mode = Run.Mode.TITLE
		elif touch == null or city != null:
			if city != null:
				city.drive = Vector2.ZERO
			pc_hub.visible = true
			pc_hub.handle_input(mouse_pos, confirm, pause)
			if touch != null and tap.x >= 0.0 and pc_hub.visible:
				pc_hub.handle_tap(tap)
		elif meta_pressed or pause:
			run.mode = Run.Mode.TITLE
			meta_msg = ""
			meta_msg_time = 0.0
		else:
			var hit_meta := Vector2(-1.0, -1.0)
			if tap.x >= 0.0:
				hit_meta = tap
			elif confirm and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
				hit_meta = mouse_pos
			if hit_meta.x >= 0.0:
				_meta_click(hit_meta)
		pause = false
		confirm = false
	# 暂停里的按键布局编辑：只处理拖拽/重置/完成，不把输入传给战斗或暂停菜单
	var layout_frame := layout_editing
	if layout_frame:
		if run.mode != Run.Mode.PAUSE:
			_close_layout_editor(false)
			layout_frame = false
		else:
			var pointer := _layout_pointer_sample(mouse_pos)
			var exit_key := pause or restart or meta_pressed
			_layout_editor_pointer(pointer, exit_key)
			if touch != null:
				touch.layout_just_pressed = false
				touch.layout_just_released = false
			pause = false
			restart = false
			meta_pressed = false
			confirm = false
			attack = false
			buy = false
			movement = Vector2.ZERO
			choice = 0
			dash_pressed = false
			dash_held = false
			treasure_pressed = false
			sp_pressed = false
			skill_pressed = -1
			counter_pressed = false
			counter_held = false
	if run.mode != Run.Mode.PAUSE:
		pause_confirm_action = ""
	elif not layout_frame:
		var hit_pause := Vector2(-1.0, -1.0)
		if tap.x >= 0.0:
			hit_pause = tap
		elif confirm and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			hit_pause = mouse_pos
		if pause_confirm_action != "":
			var ok_hit := (hit_pause.x >= 0.0 and PAUSE_CONFIRM_OK.has_point(hit_pause)) \
				or (confirm and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT))
			var cancel_hit := pause \
				or (hit_pause.x >= 0.0 and (PAUSE_CONFIRM_CANCEL.has_point(hit_pause) or not PAUSE_PANEL.has_point(hit_pause)))
			if ok_hit:
				var target := pause_confirm_action
				pause_confirm_action = ""
				_forfeit_active_run(target == "city")
				if target == "city":
					entered_meta = true
			elif cancel_hit:
				pause_confirm_action = ""
			pause = false
			confirm = false
			restart = false
			meta_pressed = false
		else:
			if meta_pressed or (hit_pause.x >= 0.0 and PAUSE_CITY_BUTTON.has_point(hit_pause)):
				pause_confirm_action = "city"
				pause = false
				confirm = false
			elif restart or (hit_pause.x >= 0.0 and PAUSE_END_BUTTON.has_point(hit_pause)):
				pause_confirm_action = "title"
				pause = false
				confirm = false
			elif hit_pause.x >= 0.0 and PAUSE_LAYOUT_BUTTON.has_point(hit_pause):
				_open_layout_editor()
				pause = false
				confirm = false
			if pause:
				pause_confirm_action = ""
	if (run.mode == Run.Mode.OVER or run.mode == Run.Mode.WIN) and (restart or confirm):
		_return_to_city()
		entered_meta = true
		restart = false
		confirm = false
		pause = false
	var previous_room_revision := run.room_revision
	var simulation_dt := combat_feedback.advance(dt)
	hero_audio.advance(dt)
	enemy_audio.advance(dt)
	run.tick(simulation_dt, movement, aim_point, attack, confirm, buy, pause, restart, choice,
		dash_pressed, dash_held, false, treasure_pressed, sp_pressed, skill_pressed, counter_pressed, counter_held)
	_update_hero_footsteps(simulation_dt)
	_sync_pc_title_scale_mode()
	if touch != null:
		_sync_touch_buy_button()
		touch.clear_frame()
	var room_changed := previous_room_revision != run.room_revision
	if room_changed:
		combat_feedback.clear()
	if simulation_dt > 0.0 or room_changed or run.mode != Run.Mode.PLAY:
		battlefield.update_walk_animation(previous_room_revision)


func _update_hero_footsteps(simulation_dt: float) -> void:
	if hero_audio == null:
		return
	var foot := hero_audio.footstep_cfg()
	if run.mode == Run.Mode.PLAY:
		var moving_free := run.player.hp > 0.0 and run.player.dash_time <= 0.0 and not run.swing.active \
			and not run.player.charging and run.player.smoke_time < 0.0
		var speed := run.movement_delta.length() / maxf(simulation_dt, 0.001) if moving_free and simulation_dt > 0.0 else 0.0
		var is_moving := speed >= float(foot.get("min_speed_px", 18.0))
		if battlefield.armed_motion_enabled and battlefield.armed_motion != null:
			hero_audio.update_footstep_phase(is_moving, battlefield.armed_motion._phase)
			hero_audio.update_city_footstep(false, -1)
		else:
			hero_audio.update_footstep_phase(false, 0.0)
			hero_audio.update_footstep(simulation_dt, speed, float(foot.get("min_speed_px", 18.0)), run.player.sprinting)
	elif run.mode == Run.Mode.META and city != null and city.focused == "" and not pc_hub.visible:
		hero_audio.update_footstep_phase(false, 0.0)
		var city_moving: bool = city.anim == "walk" or city.anim == "run"
		hero_audio.update_city_footstep(city_moving, int(city.anim_frame))
	else:
		hero_audio.update_footstep_phase(false, 0.0)
		hero_audio.update_city_footstep(false, -1)
		hero_audio.update_footstep(0.0, 0.0, 999.0, false)


func _on_run_branch_awakened(branch: int) -> void:
	_start_branch_banner(branch)

func _setup_branch_banners() -> void:
	# 单独一层盖过 HUD 与触屏按键；视频期间 Main 暂停游戏逻辑并屏蔽输入。
	# 子节点顺序：暗角/暗化层 -> 横幅主体层 -> 加色光效层，背后始终是游戏实时画面。
	_branch_banner_layer = CanvasLayer.new()
	_branch_banner_layer.layer = 40
	add_child(_branch_banner_layer)
	_branch_banner_dim = ColorRect.new()
	_branch_banner_dim.position = Vector2.ZERO
	_branch_banner_dim.size = SIZE
	_branch_banner_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_branch_banner_dim.visible = false
	var dim_shader := Shader.new()
	dim_shader.code = BRANCH_BANNER_DIM_SHADER
	_branch_banner_dim_mat = ShaderMaterial.new()
	_branch_banner_dim_mat.shader = dim_shader
	_branch_banner_dim.material = _branch_banner_dim_mat
	_branch_banner_layer.add_child(_branch_banner_dim)
	for branch in BRANCH_BANNER_VIDEOS:
		var entry: Dictionary = BRANCH_BANNER_VIDEOS[branch]
		var band_path: String = entry["band"]
		var fx_path: String = entry["fx"]
		if not ResourceLoader.exists(band_path) or not ResourceLoader.exists(fx_path):
			push_warning("血脉觉醒动画缺失：" + band_path + " / " + fx_path)
			continue
		var band_stream := load(band_path)
		var fx_stream := load(fx_path)
		if band_stream == null or fx_stream == null:
			continue
		var band_player := VideoStreamPlayer.new()
		band_player.stream = band_stream
		band_player.expand = true
		band_player.position = Vector2.ZERO
		band_player.size = SIZE
		band_player.visible = false
		band_player.loop = false
		band_player.mouse_filter = Control.MOUSE_FILTER_IGNORE
		band_player.finished.connect(_on_branch_banner_finished.bind(int(branch)))
		var mask_shader := Shader.new()
		mask_shader.code = BRANCH_BANNER_MASK_SHADER
		var mask_mat := ShaderMaterial.new()
		mask_mat.shader = mask_shader
		mask_mat.set_shader_parameter("active", 0.0)
		mask_mat.set_shader_parameter("band_rect", Vector4(0.5, 0.5, 0.5, 0.5))
		band_player.material = mask_mat
		_branch_banner_layer.add_child(band_player)
		var fx_player := VideoStreamPlayer.new()
		fx_player.stream = fx_stream
		fx_player.expand = true
		fx_player.position = Vector2.ZERO
		fx_player.size = SIZE
		fx_player.visible = false
		fx_player.loop = false
		fx_player.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var fx_shader := Shader.new()
		fx_shader.code = "shader_type canvas_item;\nrender_mode blend_add;\nvoid fragment() { COLOR = texture(TEXTURE, UV); }\n"
		var fx_mat := ShaderMaterial.new()
		fx_mat.shader = fx_shader
		fx_player.material = fx_mat
		_branch_banner_layer.add_child(fx_player)
		_branch_banners[int(branch)] = {
			"band": band_player,
			"fx": fx_player,
			"mask": mask_mat,
		}

func _start_branch_banner(branch: int) -> void:
	var state: Dictionary = _branch_banners.get(branch)
	if state == null:
		return
	_branch_banner_active = true
	_branch_banner_branch = branch
	_branch_banner_time = 0.0
	run.banner = ""
	run.banner_time = 0.0
	if touch != null:
		touch.reset_all()
		touch.visible = false
	_touch_buy_hold = true
	for b in _branch_banners:
		var st: Dictionary = _branch_banners[b]
		var on: bool = int(b) == branch
		var bp: VideoStreamPlayer = st["band"]
		var fp: VideoStreamPlayer = st["fx"]
		bp.stop()
		fp.stop()
		bp.visible = on
		fp.visible = on
	var band_player: VideoStreamPlayer = state["band"]
	var fx_player: VideoStreamPlayer = state["fx"]
	_branch_banner_dim.visible = true
	_update_branch_banner_layers()
	band_player.play()
	fx_player.play()
	_update_branch_banner_layers()

func _banner_ease_out_cubic(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return 1.0 - pow(1.0 - x, 3.0)

func _banner_ease_in_cubic(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return x * x * x

func _banner_ease_in_out_cubic(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return 4.0 * x * x * x if x < 0.5 else 1.0 - pow(-2.0 * x + 2.0, 3.0) * 0.5

func _banner_smoothstep(a: float, b: float, x: float) -> float:
	if b == a:
		return 1.0 if x >= b else 0.0
	x = clampf((x - a) / (b - a), 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)

func _update_branch_banner_layers() -> void:
	if not _branch_banner_active:
		return
	var state: Dictionary = _branch_banners.get(_branch_banner_branch)
	var cfg: Dictionary = BRANCH_BANNER_TIMELINES.get(_branch_banner_branch)
	if state == null or cfg == null:
		return
	var band_player: VideoStreamPlayer = state["band"]
	var mask_mat: ShaderMaterial = state["mask"]
	var t: float = maxf(0.0, band_player.get_stream_position())
	var t_slit: float = cfg["t_slit"]
	var t_w: float = cfg["t_w"]
	var t_open: float = cfg["t_open"]
	var t_hold: float = cfg["t_hold"]
	var t_face: float = cfg["t_face"]
	var t_out0: float = cfg["t_out0"]
	var t_out1: float = cfg["t_out1"]
	var pre: float = _banner_smoothstep(0.0, t_slit, t) if t < t_slit else 0.0
	var wrel: float = _banner_ease_out_cubic((t - t_slit) / (t_w - t_slit))
	var open_k: float = _banner_ease_out_cubic((t - t_slit) / (t_open - t_slit))
	var h: float = 0.0
	if t >= t_slit:
		if t < t_hold:
			h = float(cfg["eh"]) * open_k
		elif t < t_face:
			var zoom_k: float = _banner_ease_in_out_cubic((t - t_hold) / (t_face - t_hold))
			h = float(cfg["eh"]) + (float(cfg["fh"]) - float(cfg["eh"])) * zoom_k
		else:
			h = float(cfg["fh"])
		var close_k: float = _banner_ease_in_cubic((t - t_out0) / (t_out1 - t_out0))
		h *= (1.0 - close_k)
	var close_final: float = _banner_ease_in_cubic((t - t_out0) / (t_out1 - t_out0))
	var presence: float = 0.0
	if t >= t_slit:
		presence = clampf(open_k * (1.0 - close_final), 0.0, 1.0)
	var visible_band: bool = t >= t_slit and h >= 1.5
	if visible_band:
		var center_y: float = float(cfg["center"])
		var top: float = (center_y - h * 0.5) / BRANCH_BANNER_DESIGN_H
		var bottom: float = (center_y + h * 0.5) / BRANCH_BANNER_DESIGN_H
		var half_w: float = 0.5 * wrel
		mask_mat.set_shader_parameter("band_rect", Vector4(0.5 - half_w, top, 0.5 + half_w, bottom))
		mask_mat.set_shader_parameter("active", 1.0)
	else:
		mask_mat.set_shader_parameter("active", 0.0)
	var strength: float = clampf(presence * 0.78 + (pre if t < t_slit else 0.0) * 0.10, 0.0, 1.0)
	_branch_banner_dim_mat.set_shader_parameter("tint", cfg["tint"])
	_branch_banner_dim_mat.set_shader_parameter("strength", strength)

func _step_branch_banner(dt: float) -> void:
	_branch_banner_time += dt
	_back_requested = false
	if touch != null:
		touch.clear_frame()
	if _branch_banner_time >= BRANCH_BANNER_TIMEOUT:
		_end_branch_banner()

func _on_branch_banner_finished(branch: int) -> void:
	if _branch_banner_active and branch == _branch_banner_branch:
		_end_branch_banner()

func _end_branch_banner() -> void:
	if not _branch_banner_active:
		return
	var state: Dictionary = _branch_banners.get(_branch_banner_branch)
	_branch_banner_active = false
	_branch_banner_branch = 0
	_branch_banner_time = 0.0
	if state != null:
		for key in ["band", "fx"]:
			var player: VideoStreamPlayer = state[key]
			if player != null:
				player.stop()
				player.visible = false
		var mask_mat: ShaderMaterial = state["mask"]
		mask_mat.set_shader_parameter("active", 0.0)
	if _branch_banner_dim != null:
		_branch_banner_dim_mat.set_shader_parameter("strength", 0.0)
		_branch_banner_dim.visible = false
	# 结束时如果手还按着攻击键，不让它立刻出刀
	run.ui_confirm_latch = true
	_touch_buy_hold = true
	if touch != null:
		touch.reset_all()
		touch.visible = true

func _sync_touch_buy_button() -> void:
	if touch == null:
		return
	var shop: Dictionary = run.nearby_shop_pickup()
	touch.buy_mode = not shop.is_empty()
	if touch.buy_mode:
		touch.buy_price = int(shop.get("price", 0))
		touch.buy_affordable = run.player.coins >= touch.buy_price
	else:
		touch.buy_price = 0
		touch.buy_affordable = true


func _keyboard_attack_pressed() -> bool:
	# 用实体按键状态区分输入源：Input.action_press 之类测试/脚本合成的动作不会命中这里
	return Input.is_physical_key_pressed(KEY_J) or Input.is_physical_key_pressed(KEY_SPACE)

func _keyboard_facing_dir(movement: Vector2) -> Vector2:
	# 面前的方向：正在按移动键时取输入方向（可边走边转刀），否则沿用角色最后一次面向；
	# 吸到 8 向档位，和画面上的朝向贴图一致
	if movement.length() > 0.2:
		return Vector2.from_angle(Run.qi_octant_angle(movement.angle()))
	return Vector2.from_angle(run.facing_angle())

func _process(dt: float) -> void:
	crt_filter.sync(pc_crt and touch == null, city != null or battlefield.cavern != null)   # 过渡中也要跟着场景换暗角
	if loading:
		return
	if _branch_banner_active:
		_update_branch_banner_layers()
		hud.queue_redraw()
		return
	if meta_msg_time > 0.0:
		meta_msg_time -= dt
		if meta_msg_time <= 0.0:
			meta_msg = ""
	if pc_title_notice_time > 0.0:
		pc_title_notice_time -= dt
		if pc_title_notice_time <= 0.0:
			pc_title_notice = ""
	if mob_flash_t > 0.0:
		mob_flash_t = maxf(0.0, mob_flash_t - dt / 0.28)
	var sub_target := 1.0 if ((pc_option_open or pc_slot_mode != "") and run.mode == Run.Mode.TITLE) else 0.0
	pc_sub_t = move_toward(pc_sub_t, sub_target, dt / 0.30)
	_sync_pc_title_scale_mode()
	pc_title_art.visible = run.mode == Run.Mode.TITLE
	pc_hub.visible = run.mode == Run.Mode.META and (touch == null or city != null) and (city == null or city.focused != "")
	if pc_title_art.visible:
		title_anim_time += dt
		_update_title_pose(title_anim_time)
		pc_title_art.queue_redraw()
	battlefield.refresh(dt)
	battlefield.place(combat_feedback.shake_offset())
	_step_room_fade(dt)
	hud.queue_redraw()

## 大房间过门：画面从黑里亮起来，盖住场景重建的那一帧
func _step_room_fade(dt: float) -> void:
	if _fade_revision != run.room_revision:
		_fade_revision = run.room_revision
		if battlefield.cavern != null:
			_room_fade.color.a = 1.0
	_room_fade.color.a = move_toward(_room_fade.color.a, 0.0, minf(dt, 1.0 / 30.0) / 0.35)
	_room_fade.visible = _room_fade.color.a > 0.0 and battlefield.cavern != null
	if _room_fade.visible:
		_room_fade.position = -position
		_room_fade.size = get_viewport_rect().size

## 大房间里敌人可能在画面外：剩下不多时在屏幕边缘标出方向
func _draw_enemy_arrows() -> void:
	if battlefield.cavern == null or run.mode != Run.Mode.PLAY:
		return
	var alive: Array = run.enemies.filter(func(e: Run.Enemy) -> bool: return e.hp > 0.0)
	if alive.is_empty() or alive.size() > 3:
		return
	var frame := Rect2(26, 104, 908, 396)
	for enemy: Run.Enemy in alive:
		var at := battlefield.to_screen(enemy.pos)
		if frame.grow(18).has_point(at):
			continue
		var tip := at.clamp(frame.position, frame.end)
		var dir := (at - tip).normalized()
		var side := dir.orthogonal() * 7.0
		var pulse := 0.65 + 0.25 * sin(run.time * 5.0)
		hud.draw_colored_polygon(PackedVector2Array([tip + dir * 12.0, tip + side, tip - side]), Color(0.93, 0.46, 0.42, pulse))

func _draw_hud() -> void:
	if run.mode == Run.Mode.META:
		if touch != null and city == null:
			_draw_meta()
		return
	if run.mode == Run.Mode.TITLE:
		_draw_title()
		return
	var p := run.player
	_panel(Rect2(60, 18, 300, 44))
	_panel(Rect2(620, 18, 260, 44))
	_label("生命", Vector2(70, 46), 15, MUTED)
	_draw_player_hp_bar(Rect2(102, 23, 222, 37), p.hp, p.max_hp)
	_draw_atlas_icon(Vector2i(2, 7), Vector2(644, 40), 24.0)
	_label(str(p.coins), Vector2(662, 46), 18, GOLD)
	_label("Lv.%d" % p.level, Vector2(728, 45), 15, TEXT)
	var xp := Rect2(778, 35, 88, 8)
	hud.draw_rect(xp, EDGE)
	xp.size.x *= p.xp / p.xp_need
	if xp.size.x > 0:
		hud.draw_rect(xp, CYAN)
	_center("第 %d 层 · %s" % [run.dungeon.depth + 1,
		Data.theme_name(run.dungeon.theme_at(run.dungeon.depth))],
		Vector2(480, 48), 23, TEXT)
	_draw_sp_bar(Rect2(102, 66, 222, 22), run.sp_ratio(), p.sp_active, run.sp_ready(), p.sp_time)
	_draw_items()
	_draw_treasure_button()
	_draw_counter_button()
	_draw_skill_slots()
	_draw_minimap()
	_draw_enemy_arrows()
	_draw_shop_hint()
	for enemy in run.enemies:
		if (enemy.type == Run.EnemyType.BOSS or Data.enemy(enemy.type).elite) and enemy.hp > 0.0:
			var boss_bar := Rect2(279, 508, 402, 10)
			hud.draw_rect(boss_bar.grow(2), INK)
			hud.draw_rect(boss_bar, EDGE)
			boss_bar.size.x *= enemy.hp / enemy.max_hp
			hud.draw_rect(boss_bar, Color("#d97683"))
			if not enemy.display_name.is_empty():
				var wide := font.get_string_size(enemy.display_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 16.0
				hud.draw_rect(Rect2(480.0 - wide * 0.5, 488, wide, 18), Color(INK, 0.6))     # 门口的蛛网、火光很亮，垫一层才看得清
				_center(enemy.display_name, Vector2(480, 502), 16, TEXT)
			if not enemy.armor.is_empty() and not enemy.raged:       # 负岳蛛：每个部位的石甲各一格，碎了的空着、描红
				var zones: Array = ReaperAi.spec_of(enemy).hitzones
				var wide := (402.0 - 4.0 * (zones.size() - 1)) / zones.size()
				for i in zones.size():
					var cell := Rect2(279 + i * (wide + 4.0), 522, wide, 5)
					hud.draw_rect(cell.grow(1), INK if not ColossusAi.exposed(enemy, zones[i].id) else Color("#d9584a"))
					hud.draw_rect(cell, EDGE)
					cell.size.x *= enemy.armor[zones[i].id] / ColossusAi.armor_full(enemy, zones[i])
					hud.draw_rect(cell, Color("#a8a59a"))
					_center(zones[i].name, Vector2(cell.position.x + wide * 0.5, 539), 11, TEXT)
			break
	if run.banner_time > 0.0:
		_panel(Rect2(366, 88, 228, 35))
		_center(run.banner, Vector2(480, 111), 17, CYAN)
	match run.mode:
		Run.Mode.PAUSE:
			_draw_pause()
		Run.Mode.REWARD:
			_draw_rewards()
		Run.Mode.BRANCH:
			_draw_branch()
		Run.Mode.EVENT:
			_draw_event()
		Run.Mode.CARD:
			_draw_card_view()
		Run.Mode.OVER, Run.Mode.WIN:
			_draw_results()

func _draw_items() -> void:
	var inventory: Array[int] = run.player.inventory
	if inventory.is_empty():
		return
	var counts := {}
	for item in inventory:
		counts[item] = int(counts.get(item, 0)) + 1
	var kinds: Array = counts.keys()
	kinds.sort()
	for index in kinds.size():
		var item: int = kinds[index]
		var cell := Rect2(82 + index * 28, 84, 26, 26)
		hud.draw_rect(cell, Color(0.07, 0.06, 0.10, 0.78))
		hud.draw_rect(cell, EDGE, false, 1)
		var center := cell.get_center()
		if Data.has_item_art(item):
			_draw_atlas_icon(Data.item_art_cell(item), center, 21.0)
		else:
			_center(Data.item(item).name.substr(0, 1), center + Vector2(0, 5), 13, CYAN)
		var count: int = counts[item]
		if count > 1:
			var badge := "x%d" % count
			var bw := font.get_string_size(badge, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
			var bx := cell.end.x - bw - 1.0
			hud.draw_rect(Rect2(bx - 2.0, cell.end.y - 12.0, bw + 4.0, 12.0), Color(0.07, 0.06, 0.10, 0.95))
			_label(badge, Vector2(bx, cell.end.y - 2.0), 11, GOLD)

## PC 端宝物按钮：已拥有的主动宝物（不消耗次数，10 秒冷却，按 N 或鼠标点按钮激活）。
## 同时拥有「并列」与「隐身烟雾」时按 N 会把就绪的宝物一起激活；按钮优先显示剩余时间最长的那项状态。
func _draw_treasure_button() -> void:
	if touch != null:
		return
	var rect := _pc_treasure_rect()
	var owns_smoke := run.has_treasure(Run.TREASURE_SMOKE)
	var owns_jux := run.has_treasure(Run.TREASURE_JUXTAPOSITION)
	var owned := owns_smoke or owns_jux
	var display_id: String = Run.TREASURE_JUXTAPOSITION if (owns_jux and not owns_smoke) else Run.TREASURE_SMOKE
	var data := Data.treasure_by_id(display_id)
	var accent: Color = data.color_val
	var jux_active: bool = run.player.jux_time > 0.0
	var smoke_active: bool = run.player.stealth_time > 0.0
	var active := jux_active or smoke_active
	var acting: bool = run.player.smoke_time >= 0.0
	var jux_cd := run.treasure_cooldown(Run.TREASURE_JUXTAPOSITION) if owns_jux else 0.0
	var smoke_cd := run.treasure_cooldown(Run.TREASURE_SMOKE) if owns_smoke else 0.0
	var jux_ready := owns_jux and jux_cd <= 0.0 and not jux_active
	var smoke_ready := owns_smoke and smoke_cd <= 0.0 and not smoke_active and not acting
	var any_ready := jux_ready or smoke_ready
	var cd := maxf(jux_cd, smoke_cd)
	var cd_total := maxf(0.01, run.treasure_cooldown_total(Run.TREASURE_SMOKE))
	if owns_jux and jux_cd >= smoke_cd:
		cd_total = maxf(0.01, run.treasure_cooldown_total(Run.TREASURE_JUXTAPOSITION))
	var cooling := owned and cd > 0.0
	var ready := any_ready and not active and not acting
	var outline: Color = Color(accent.r, accent.g, accent.b, 0.92 if (ready or active or acting) else (0.52 if owned else 0.35))
	_panel(rect, outline)
	var icon_center := rect.position + Vector2(19.0, 18.0)
	hud.draw_circle(icon_center, 12.0, Color(0.10, 0.18, 0.17, 0.92))
	var icon_alpha := 0.95 if (any_ready or active or acting) else (0.55 if owned else 0.42)
	hud.draw_arc(icon_center, 12.0, 0.0, TAU, 24, Color(accent.r, accent.g, accent.b, icon_alpha), 1.6, true)
	var icon_text := "宝"
	if owns_smoke and owns_jux:
		icon_text = "双"
	elif owns_jux:
		icon_text = "并"
	elif owns_smoke:
		icon_text = "烟"
	_center(icon_text, icon_center + Vector2(0.0, 5.0), 13, Color(0.90, 1.0, 0.97, 0.96) if owned else MUTED)
	var title := "宝物 · 空"
	if owns_smoke and owns_jux:
		title = "并列+烟雾"
	elif owned:
		title = str(data.name)
	_label(title, rect.position + Vector2(37.0, 24.0), 14 if not (owns_smoke and owns_jux) else 12, TEXT if owned else MUTED)
	# 右上角键帽 [N]
	var key_rect := Rect2(rect.end.x - 38.0, rect.position.y + 7.0, 30.0, 22.0)
	hud.draw_rect(key_rect, Color(0.08, 0.07, 0.11, 0.95))
	hud.draw_rect(key_rect, Color(accent.r, accent.g, accent.b, 0.9 if (ready or active or acting) else 0.35), false, 1.0)
	_center("N", key_rect.get_center() + Vector2(0.0, 5.0), 14, Color(0.92, 1.0, 0.97, 0.96) if (ready or active or acting) else MUTED)
	# 右侧状态文字 + 底边进度条
	var status_text := ""
	var status_col: Color = accent
	var frac := -1.0
	if active:
		if jux_active and smoke_active:
			status_text = "并%.1f 隐%.1f" % [run.player.jux_time, run.player.stealth_time]
		elif jux_active:
			status_text = "并列 %.1fs" % run.player.jux_time
		else:
			status_text = "隐身 %.1fs" % run.player.stealth_time
		if jux_active:
			frac = clampf(run.player.jux_time / maxf(0.01, run.juxtaposition_duration()), 0.0, 1.0)
		else:
			frac = clampf(run.player.stealth_time / maxf(0.01, run.stealth_duration()), 0.0, 1.0)
	elif acting:
		status_text = "下砸中"
		frac = clampf(run.player.smoke_time / maxf(0.01, run.smoke_impact_time()), 0.0, 1.0)
	elif cooling:
		status_text = "冷却 %.1fs" % cd
		status_col = Color(accent.r, accent.g, accent.b, 0.88)
		frac = clampf(1.0 - cd / cd_total, 0.0, 1.0)
	elif any_ready:
		status_text = "就绪"
		status_col = Color(accent.r, accent.g, accent.b, 0.92)
		frac = 1.0
	if frac >= 0.0:
		var bar_col := accent if (active or acting) else Color(accent.r, accent.g, accent.b, 0.78)
		hud.draw_rect(Rect2(rect.position + Vector2(4.0, rect.size.y - 3.0), Vector2((rect.size.x - 8.0) * frac, 2.5)), bar_col)
	if status_text != "":
		_center(status_text, Vector2(rect.end.x - 88.0, rect.position.y + 19.0), 12 if status_text.length() <= 10 else 11, status_col)


## PC 端反击按钮：按住 F / 鼠标按住按钮蓄力，松手后进入 20 帧前向判定体；弹反成功立刻突进斩
func _draw_counter_button() -> void:
	if touch != null:
		return
	var rect := _pc_counter_rect()
	var p := run.player
	var state := int(p.counter_state)
	var busy := state != Run.COUNTER_NONE
	var accent := Color(0.58, 0.88, 1.0)
	_panel(rect, Color(accent.r, accent.g, accent.b, 0.94 if busy else 0.56))
	var icon_center := rect.position + Vector2(19.0, 18.0)
	hud.draw_circle(icon_center, 12.0, Color(0.10, 0.17, 0.22, 0.94))
	var icon_alpha := 0.98 if busy else 0.72
	hud.draw_arc(icon_center, 12.0, 0.0, TAU, 24, Color(accent.r, accent.g, accent.b, icon_alpha), 1.6, true)
	_center("反", icon_center + Vector2(0.0, 5.0), 13, Color(0.92, 0.99, 1.0, 0.98) if busy else Color(0.78, 0.92, 0.98, 0.9))
	_label("反击 · 突进斩", rect.position + Vector2(37.0, 24.0), 13, TEXT)
	var key_rect := Rect2(rect.end.x - 38.0, rect.position.y + 7.0, 30.0, 22.0)
	hud.draw_rect(key_rect, Color(0.08, 0.07, 0.11, 0.95))
	hud.draw_rect(key_rect, Color(accent.r, accent.g, accent.b, 0.92 if busy else 0.42), false, 1.0)
	_center("F", key_rect.get_center() + Vector2(0.0, 5.0), 14, Color(0.92, 1.0, 1.0, 0.96) if busy else Color(0.74, 0.88, 0.96, 0.9))
	var status_text := "就绪"
	var frac := 1.0
	match state:
		Run.COUNTER_CHARGE:
			status_text = "蓄力 %.1fs" % maxf(0.0, Run.COUNTER_CHARGE_TIME - p.counter_time)
			frac = clampf(p.counter_time / Run.COUNTER_CHARGE_TIME, 0.0, 1.0)
		Run.COUNTER_GUARD:
			status_text = "判定 %.2fs" % maxf(0.0, Run.COUNTER_GUARD_TIME - p.counter_time)
			frac = clampf(1.0 - p.counter_time / Run.COUNTER_GUARD_TIME, 0.0, 1.0)
		Run.COUNTER_DASH:
			status_text = "突进斩"
			frac = clampf(p.counter_time / Run.COUNTER_DASH_TIME, 0.0, 1.0)
		Run.COUNTER_RECOVERY:
			status_text = "收招硬直"
			frac = clampf(1.0 - p.counter_time / Run.COUNTER_RECOVERY_TIME, 0.0, 1.0)
	var bar_col := Color(accent.r, accent.g, accent.b, 0.95 if busy else 0.62)
	hud.draw_rect(Rect2(rect.position + Vector2(4.0, rect.size.y - 3.0), Vector2((rect.size.x - 8.0) * frac, 2.5)), bar_col)
	_center(status_text, Vector2(rect.end.x - 88.0, rect.position.y + 19.0), 12, accent if busy else Color(0.72, 0.86, 0.94, 0.9))


## 技能槽：电脑在屏幕底部正中（可在暂停里拖动），手机让开左边摇杆区和右边闪避键
func _skill_rect(slot: int) -> Rect2:
	if touch != null:
		return Rect2(438 + slot * 72, 552, 68, 40)
	return Rect2(pc_skill_positions[clampi(slot, 0, pc_skill_positions.size() - 1)], PC_SKILL_SIZE)


func _pc_treasure_rect() -> Rect2:
	return Rect2(pc_treasure_pos, PC_BUTTON_SIZE)


func _pc_counter_rect() -> Rect2:
	return Rect2(pc_counter_pos, PC_BUTTON_SIZE)

func _skill_slot_at(at: Vector2) -> int:
	for i in run.cards.deck.size():
		if _skill_rect(i).has_point(at):
			return i
	return -1

func _draw_skill_slots() -> void:
	var deck: Array[Dictionary] = run.cards.deck
	if deck.is_empty():
		return
	for i in Data.card_rules().big_slots:
		var rect := _skill_rect(i)
		if i >= deck.size():
			hud.draw_rect(rect, Color(INK, 0.55))
			hud.draw_rect(rect, Color(EDGE, 0.6), false, 1)
			_center("空", rect.get_center() + Vector2(0, 5), 13, Color(MUTED, 0.45))
			continue
		var big := deck[i]
		var def := Data.big_card(big.card)
		var skill := SoulCards.skill_of(big)
		var ready: bool = big.cd <= 0.0
		var accent: Color = def.color_val.lightened(0.35)
		_panel(rect, accent if ready else EDGE)
		var x := rect.position.x + 6.0
		if touch == null:
			CardArt.big(hud, Rect2(rect.position + Vector2(4, 4), Vector2(23, 32)), big)
			x += 26.0
			var key := Rect2(rect.end.x - 20.0, rect.position.y + 4.0, 16, 16)
			hud.draw_rect(key, Color(0.08, 0.07, 0.11, 0.95))
			hud.draw_rect(key, accent if ready else EDGE, false, 1)
			_center(str(i + 1), key.get_center() + Vector2(0, 4.5), 12, TEXT if ready else MUTED)
		_label(def.skill.name, Vector2(x, rect.position.y + 17), 14, TEXT if ready else MUTED)
		for k in big.small.size():
			var cell := Rect2(x + k * 17.0, rect.position.y + 23.0, 14, 14)
			if big.small[k] == "":
				hud.draw_rect(cell, EDGE, false, 1)
			else:
				CardArt.small(hud, cell, big.small[k])
		if not ready:
			hud.draw_rect(Rect2(rect.position, Vector2(rect.size.x * clampf(big.cd / skill.cooldown, 0.0, 1.0), rect.size.y)), Color(0.03, 0.02, 0.05, 0.55))
			_label("%.1f" % big.cd, Vector2(rect.end.x - 28.0, rect.end.y - 6.0), 13, CYAN)

func _card_ok_rect() -> Rect2:
	return CARD_OK if run.card_view.has("small") else Rect2(405, 508, 150, 40)

func _socket_column(slot: int) -> Rect2:
	return Rect2(480.0 + (slot - run.cards.deck.size() * 0.5) * 226.0 + 5.0, 292, 216, 142)

func _socket_rect(index: int) -> Rect2:
	var per: int = Data.card_rules().small_slots
	var column := _socket_column(index / per)
	var wide := (column.size.x - 12.0) / per
	return Rect2(column.position.x + 6.0 + (index % per) * wide + 2.0, column.position.y + 58.0, wide - 4.0, 76)

func _draw_card_view() -> void:
	_overlay()
	if run.card_view.has("small"):
		_draw_socket_view()
	else:
		_draw_big_card_view()

func _draw_card_button(rect: Rect2, text: String, color: Color) -> void:
	_panel(rect, color)
	_center(text, rect.get_center() + Vector2(0, 7), 18, color)

func _draw_big_card_view() -> void:
	var big: Dictionary = run.card_view.big
	var def := Data.big_card(big.card)
	_panel(Rect2(170, 84, 620, 482), GOLD)
	_center("得到大卡牌", Vector2(480, 118), 22, GOLD)
	CardArt.big(hud, Rect2(200, 140, 200, 300), big)
	_center(def.murals[big.mural].title, Vector2(300, 464), 15, MUTED)
	_label(def.name, Vector2(430, 172), 28, TEXT)
	_label("主动技能 · %s" % def.skill.name, Vector2(430, 212), 19, GOLD)
	_label(def.skill.effect, Vector2(430, 238), 15, TEXT)
	_label(SoulCards.skill_text(SoulCards.skill_of(big)), Vector2(430, 262), 14, MUTED)
	_label("被动词条（带着就生效）", Vector2(430, 306), 16, CYAN)
	for i in big.affixes.size():
		var affix := Data.affix(big.affixes[i])
		_label(affix.name, Vector2(430, 334 + i * 26), 16, TEXT)
		_label(affix.effect, Vector2(490, 334 + i * 26), 15, MUTED)
	if run.card_view.worn:
		var slot := run.cards.deck.size()
		_label("已装上，%s释放" % ("点下方技能槽" if touch != null else "按 %d " % slot), Vector2(430, 440), 15, CYAN)
	else:
		_label("位子已满或带着同名卡，先收着，回小镇再换", Vector2(430, 440), 15, MUTED)
	_center("本局结束时收进收藏，中途放弃则失去", Vector2(480, 492), 14, MUTED)
	_draw_card_button(_card_ok_rect(), "收下" if touch != null else "收下 (J)", GOLD)

func _draw_socket_view() -> void:
	var small := Data.small_card(run.card_view.small)
	var price: int = run.card_view.pickup.price
	_panel(Rect2(110, 60, 740, 506), EDGE)
	_center("插入小卡牌", Vector2(480, 96), 24, TEXT)
	CardArt.small(hud, Rect2(262, 114, 104, 146), run.card_view.small)
	_label(small.name, Vector2(392, 146), 24, TEXT)
	_label(small.effect, Vector2(392, 178), 17, CYAN)
	_label("只强化插进去的那张大卡，本局有效", Vector2(392, 206), 14, MUTED)
	_label("%d 金币（现有 %d）" % [price, run.player.coins] if price > 0 else "房间掉落，不花金币", Vector2(392, 232), 15, GOLD)
	_center("点插槽选中，再点一次插入" if touch != null else "A / D 选插槽  ·  J 插入  ·  Esc 不要", Vector2(480, 282), 14, MUTED)
	for slot in run.cards.deck.size():
		var big: Dictionary = run.cards.deck[slot]
		var def := Data.big_card(big.card)
		var column := _socket_column(slot)
		_panel(column)
		CardArt.big(hud, Rect2(column.position + Vector2(8, 8), Vector2(32, 44)), big)
		_label(def.name, column.position + Vector2(50, 26), 17, TEXT)
		_label(def.skill.name, column.position + Vector2(50, 46), 14, MUTED)
	for i in run.cards.socket_count():
		var rect := _socket_rect(i)
		var id: String = run.cards.socket(i)
		_panel(rect, CYAN if i == run.card_pick else EDGE)
		if id == "":
			_center("空", rect.get_center() + Vector2(0, 5), 15, MUTED)
		else:
			CardArt.small(hud, Rect2(rect.get_center().x - 16.0, rect.position.y + 6.0, 32, 44), id)
			_center(Data.small_card(id).name, Vector2(rect.get_center().x, rect.end.y - 8.0), 13, TEXT)
	# 选中的插槽换上这张之后，技能变成什么样
	var per: int = Data.card_rules().small_slots
	var after: Dictionary = run.cards.deck[run.card_pick / per].duplicate(true)
	var before := SoulCards.skill_text(SoulCards.skill_of(after))
	after.small[run.card_pick % per] = run.card_view.small
	_center("现在　%s" % before, Vector2(480, 460), 14, MUTED)
	_center("插入　%s" % SoulCards.skill_text(SoulCards.skill_of(after)), Vector2(480, 484), 14, CYAN)
	var verb := "插入" if run.cards.socket(run.card_pick) == "" else "替换"
	_draw_card_button(CARD_OK, verb if touch != null else verb + " (J)", CYAN)
	_draw_card_button(CARD_CANCEL, "不要" if touch != null else "不要 (Esc)", MUTED)

## 主角生命条（Seedream 素材）：雕花空血条框 + 血条填充贴图按 hp / max_hp 裁切，右侧显示「当前/上限」
const HP_BAR_FRAME := preload("res://assets/ui/hp_bar_frame.png")
const HP_BAR_FILL := preload("res://assets/ui/hp_bar_fill.png")
const HP_BAR_SLOT := Rect2(0.0802, 0.2992, 0.8393, 0.4705)     # 框图里空槽的内边界（归一化）
func _draw_player_hp_bar(rect: Rect2, hp: float, max_hp: float) -> void:
	var cap := maxf(max_hp, 1.0)
	var ratio := clampf(hp / cap, 0.0, 1.0)
	var slot := Rect2(rect.position + Vector2(rect.size.x * HP_BAR_SLOT.position.x, rect.size.y * HP_BAR_SLOT.position.y),
		Vector2(rect.size.x * HP_BAR_SLOT.size.x, rect.size.y * HP_BAR_SLOT.size.y))
	hud.draw_texture_rect(HP_BAR_FRAME, rect, false)
	if ratio > 0.0:
		var fw := float(HP_BAR_FILL.get_width()) * ratio
		var fh := float(HP_BAR_FILL.get_height())
		hud.draw_texture_rect_region(HP_BAR_FILL,
			Rect2(slot.position, Vector2(slot.size.x * ratio, slot.size.y)),
			Rect2(0.0, 0.0, fw, fh))
	# 数字压在血条槽内右侧，加一层深色描边阴影保证满血/空血都看得清
	var shown_hp := int(ceil(clampf(hp, 0.0, cap) - 0.001))
	var shown_max := int(round(cap))
	var txt := "%d/%d" % [shown_hp, shown_max]
	var tw := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	var tp := Vector2(slot.end.x - tw - 10.0, slot.position.y + slot.size.y * 0.5 + 5.0)
	_label(txt, tp + Vector2(1.0, 1.0), 14, Color("#1a0f16"))
	_label(txt, tp, 14, Color("#fff1ec"))


## SP 槽（Seedream 素材）：血条下方，雕花暗铁空框 + 魔气血焰填充；满 20 杀发亮提示，化魔期间按剩余时间显示
const SP_BAR_FRAME := preload("res://assets/ui/sp_bar_frame.png")
const SP_BAR_FILL := preload("res://assets/ui/sp_bar_fill.png")
const SP_SLOT := Rect2(0.075, 0.34, 0.85, 0.30)     # 框图里空槽内边界（归一化）
func _draw_sp_bar(rect: Rect2, ratio: float, active: bool, ready: bool, left_secs := 0.0) -> void:
	var slot := Rect2(rect.position + Vector2(rect.size.x * SP_SLOT.position.x, rect.size.y * SP_SLOT.position.y),
		Vector2(rect.size.x * SP_SLOT.size.x, rect.size.y * SP_SLOT.size.y))
	hud.draw_rect(Rect2(slot.position - Vector2(1, 1), slot.size + Vector2(2, 2)), Color("#150f1c"))
	if ratio > 0.0:
		var fw := float(SP_BAR_FILL.get_width()) * ratio
		var fh := float(SP_BAR_FILL.get_height())
		hud.draw_texture_rect_region(SP_BAR_FILL,
			Rect2(slot.position, Vector2(slot.size.x * ratio, slot.size.y)),
			Rect2(0.0, 0.0, fw, fh))
	hud.draw_texture_rect(SP_BAR_FRAME, rect, false)
	var txt := ""
	if active:
		txt = "化魔 %.1fs" % left_secs
	elif ready:
		txt = "SP 已满 · 按 K 化魔"
	else:
		txt = "SP %d/%d" % [int(round(ratio * Run.SP_KILLS_REQUIRED)), Run.SP_KILLS_REQUIRED]
	var fs := 11
	var tw := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var tp := Vector2(slot.position.x + (slot.size.x - tw) * 0.5, slot.position.y + slot.size.y * 0.5 + 4.0)
	_label(txt, tp + Vector2(1.0, 1.0), fs, Color("#1a0f16"))
	_label(txt, tp, fs, Color("#ffe9df") if not ready and not active else Color("#fff6c8"))

func _draw_minimap() -> void:
	# 只画去过的房间；右上角对齐，去过的地方多了格子缩小、框往左下长
	var rooms: Array = run.dungeon.rooms
	var seen: Dictionary = run.dungeon.seen_map()
	var used: Rect2 = seen.area
	# 站在 Boss 房前一间：把还没去过的下一间 Boss 房也画进小地图，标成红色
	var next_boss: int = run.dungeon.next_boss_room()
	if next_boss >= 0:
		used = used.expand(rooms[next_boss].cell)
	var small := used.size.x <= 4.0 and used.size.y <= 2.0
	var STEP := Vector2(20, 16) if small else Vector2(15, 12)
	var half := Vector2(5, 4) if small else Vector2(4, 3)
	var frame := (used.size * STEP + Vector2(20, 20)).max(Vector2(106, 52))
	var panel := Rect2((850.0 if touch == null else 824.0) - frame.x, 86.0, frame.x, frame.y)     # 手机上让开暂停键
	var anchor := panel.get_center() - used.get_center() * STEP
	_panel(panel)
	for link: Array in seen.links:
		hud.draw_line(anchor + Vector2(rooms[link[0]].cell) * STEP, anchor + Vector2(rooms[link[1]].cell) * STEP, Color("#665a78"), 2)
	var boss_dir := Vector2i.ZERO
	if next_boss >= 0:
		boss_dir = rooms[next_boss].cell - rooms[run.dungeon.index].cell
	for way: Array in seen.exits:                # 没走过的门只露个头
		if next_boss >= 0 and int(way[0]) == run.dungeon.index and Vector2(way[1]) == Vector2(boss_dir):
			continue                              # 这扇门后就是下一间 Boss 房：整格标出来，不画门头
		var from := anchor + Vector2(rooms[way[0]].cell) * STEP
		hud.draw_line(from, from + Vector2(way[1]) * STEP * 0.45, Color("#665a78"), 2)
	if next_boss >= 0:
		hud.draw_line(anchor + Vector2(rooms[run.dungeon.index].cell) * STEP,
			anchor + Vector2(rooms[next_boss].cell) * STEP, Color("#665a78"), 2)
	for i: int in seen.rooms:
		var center := anchor + Vector2(rooms[i].cell) * STEP
		var rect := Rect2(center - half, half * 2.0)
		hud.draw_rect(rect, ROOM_COLORS[4 if i == run.dungeon.gate else rooms[i].kind])
		if i == run.dungeon.index:
			hud.draw_rect(rect.grow(2), TEXT, false, 1)
	if next_boss >= 0:                            # 下一间 Boss 房：小地图上标红
		var boss_center := anchor + Vector2(rooms[next_boss].cell) * STEP
		hud.draw_rect(Rect2(boss_center - half, half * 2.0), Color("#e2353f"))

func _draw_moves() -> void:
	var demon: bool = run.player.branch == Run.BRANCH_DEMON
	var moves := Data.demon_moves() if demon else Data.moves()
	for i in moves.size():
		var move: Dictionary = moves[i]
		var rect := Rect2(219 + i * 133, 550, 124, 33)
		var unlocked: bool = run.player.level >= move.level
		var active := unlocked and run.swing.active and run.swing.move == i
		# 魔族四连用 demon_moves.json 的招式名；凡刃为基础两连
		var name: String = move.name
		_panel(rect, CYAN if active else EDGE)
		_label(name, rect.position + Vector2(11, 22), 16, TEXT if unlocked else MUTED.darkened(0.32))
		_label("Lv.%d" % move.level, rect.position + Vector2(79, 22), 12, CYAN if active else MUTED)

func _draw_shop_hint() -> void:
	if run.mode != Run.Mode.PLAY or run.dungeon.rooms.is_empty():
		return
	var best: Dictionary = {}
	var best_distance := 140.0
	for pickup in run.dungeon.rooms[run.dungeon.index].pickups:
		var item: int = pickup.item
		if item in [Run.Pickup.GATE, Run.Pickup.CHEST, Run.Pickup.REST]:
			continue
		if item == Run.Pickup.TREASURE \
				and run.has_treasure(str(Data.treasure(int(pickup.get("treasure", 0))).id)):
			# 已永久拥有的宝物不再显示购买提示（商品本体仍显示「已拥有」）
			continue
		var distance := run.player.pos.distance_to(pickup.pos)
		if distance < best_distance:
			best_distance = distance
			best = pickup
	if best.is_empty():
		return
	var data: Dictionary
	var prefix := ""
	match int(best.item):
		Run.Pickup.TREASURE:
			data = Data.treasure(int(best.get("treasure", 0)))
			prefix = "宝物 · "
		Run.Pickup.BIG_CARD:
			data = Data.big_card(best.big.card)
			data = {"name": data.name, "effect": data.skill.name}
			prefix = "大卡牌 · "
		Run.Pickup.SMALL_CARD:
			data = Data.small_card(best.small)
			prefix = "小卡牌 · "
		_:
			data = Data.item(best.item)
	var affordable: bool = run.player.coins >= best.price
	var card := int(best.item) in [Run.Pickup.BIG_CARD, Run.Pickup.SMALL_CARD]
	var verb := "购买" if best.price > 0 else "拾取"
	var text := "%s%s　%s" % [prefix, data.name, data.effect]
	if best.price > 0:
		text += "　%d 金币" % best.price
	if touch != null:
		if best_distance < Run.SHOP_BUY_RADIUS:
			text += "　按右下「%s」键" % verb if affordable else "　金币不足"
		else:
			text += "　靠近后%s" % verb
	elif affordable:
		text += "　靠近按 J %s" % verb if card else "　轻触购买"
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 38.0
	_panel(Rect2(480.0 - width * 0.5, 464, width, 34), GOLD if affordable else EDGE)
	_center(text, Vector2(480, 487), 16, GOLD if affordable else Color("#d97683"))

func _draw_title() -> void:
	if _is_pc_title():
		_draw_pc_title()
		return
	_draw_mobile_title()

func _is_pc_title() -> bool:
	return not OS.has_feature("android") and not OS.has_feature("ios") \
		and not OS.has_feature("mobile") and touch == null

func _sync_pc_title_scale_mode() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var win := get_tree().root
	if win == null:
		return
	# HD-2D 房间和小镇一样按窗口分辨率渲染，手机仍用低分辨率视口。
	# 开着复古屏幕时普通房间也按窗口分辨率：扫描线要对齐窗口像素，跟着 600 行画面一起放大会忽粗忽细
	var want_canvas: bool = run.mode == Run.Mode.TITLE \
		or (touch == null and (run.mode == Run.Mode.META or battlefield.cavern != null or pc_crt))
	if want_canvas == _pc_canvas_scale_active:
		return
	_pc_canvas_scale_active = want_canvas
	win.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS if want_canvas \
		else Window.CONTENT_SCALE_MODE_VIEWPORT

func _open_slot_picker(mode: String) -> void:
	pc_option_open = false
	pc_slot_mode = mode
	pc_slot_confirm_overwrite = -1
	pc_slot_confirm_delete = -1
	_refresh_slot_summaries()
	pc_slot_index = 0
	if mode == "new":
		for i in Meta.MAX_SLOTS:
			if not bool(pc_slot_summaries[i].get("exists", false)):
				pc_slot_index = i
				break
	else:
		for i in Meta.MAX_SLOTS:
			if bool(pc_slot_summaries[i].get("exists", false)):
				pc_slot_index = i
				break

func _close_slot_picker() -> void:
	pc_slot_mode = ""
	pc_slot_confirm_overwrite = -1
	pc_slot_confirm_delete = -1
	crash_prompt_open = false
	crash_prompt_index = 0
	crash_prompt_info = {}

func _refresh_slot_summaries() -> void:
	pc_slot_summaries.clear()
	for i in Meta.MAX_SLOTS:
		pc_slot_summaries.append(Meta.read_slot_summary(i))

func _resolve_crash_prompt(resume_run: bool) -> Dictionary:
	crash_prompt_open = false
	crash_prompt_index = 0
	crash_prompt_info = {}
	if resume_run:
		if run.restore_from_crash_save():
			_close_slot_picker()
			return {"start": false, "entered_meta": false, "resumed_crash": true}
		pc_title_notice = "恢复快照已失效" if pc_language == "zh" else "RECOVERY DATA INVALID"
		pc_title_notice_time = 1.8
		_refresh_slot_summaries()
		return {"start": false, "entered_meta": false}
	run.abandon_crash_run()
	_close_slot_picker()
	run.mode = Run.Mode.META
	return {"start": false, "entered_meta": true, "tab": 0}

func _activate_slot_choice(idx: int) -> Dictionary:
	var is_zh := pc_language == "zh"
	if idx == Meta.MAX_SLOTS:
		_close_slot_picker()
		return {"start": false, "entered_meta": false}
	if idx < 0 or idx >= Meta.MAX_SLOTS:
		return {"start": false, "entered_meta": false}
	_refresh_slot_summaries()
	var info: Dictionary = pc_slot_summaries[idx]
	var exists := bool(info.get("exists", false))
	pc_slot_confirm_delete = -1
	if pc_slot_mode == "new":
		if exists and pc_slot_confirm_overwrite != idx:
			pc_slot_confirm_overwrite = idx
			return {"start": false, "entered_meta": false}
		run.start_new_game_in_slot(idx)
		_clear_hub_return_state()
		_close_slot_picker()
		run.mode = Run.Mode.META
		return {"start": false, "entered_meta": true, "tab": 0}
	if pc_slot_mode == "continue":
		if not exists:
			pc_title_notice = "此槽位为空" if is_zh else "EMPTY SLOT"
			pc_title_notice_time = 1.6
			return {"start": false, "entered_meta": false}
		if run.meta.slot != idx:
			_clear_hub_return_state()
		run.load_slot(idx)
		if run.has_recoverable_crash_run():
			crash_prompt_open = true
			crash_prompt_index = 0
			crash_prompt_info = info.duplicate(true)
			return {"start": false, "entered_meta": false}
		_close_slot_picker()
		run.mode = Run.Mode.META
		return {"start": false, "entered_meta": true, "tab": 0}
	return {"start": false, "entered_meta": false}

func _delete_selected_slot(idx: int) -> void:
	if idx < 0 or idx >= Meta.MAX_SLOTS:
		return
	_refresh_slot_summaries()
	if not bool(pc_slot_summaries[idx].get("exists", false)):
		return
	pc_slot_confirm_overwrite = -1
	if pc_slot_confirm_delete != idx:
		pc_slot_confirm_delete = idx
		return
	Meta.delete_slot(idx)
	pc_slot_confirm_delete = -1
	_refresh_slot_summaries()
	if run.meta.slot == idx:
		_clear_hub_return_state()
		run.meta.reset_all()
		run.player = run._new_fresh_player()

func _handle_mobile_title_input(hit_pos: Vector2, confirm: bool, pause: bool, meta_pressed: bool) -> Dictionary:
	if boot_guard > 0.0:
		return {"start": false, "entered_meta": false}
	if crash_prompt_open:
		if pause:
			crash_prompt_open = false
			return {"start": false, "entered_meta": false}
		if hit_pos.x >= 0.0:
			if CRASH_BTN_CONTINUE.has_point(hit_pos):
				return _resolve_crash_prompt(true)
			if CRASH_BTN_ABANDON.has_point(hit_pos):
				return _resolve_crash_prompt(false)
		return {"start": false, "entered_meta": false}
	if pc_slot_mode != "":
		if pause:
			_close_slot_picker()
			return {"start": false, "entered_meta": false}
		if hit_pos.x >= 0.0:
			for i in MOBILE_OPT_RECTS.size():
				if MOBILE_OPT_RECTS[i].has_point(hit_pos):
					mob_flash_kind = 1
					mob_flash_idx = i
					mob_flash_t = 1.0
					return _activate_slot_choice(i)
		return {"start": false, "entered_meta": false}
	if pc_option_open:
		if pause:
			pc_option_open = false
			return {"start": false, "entered_meta": false}
		if hit_pos.x >= 0.0:
			for i in MOBILE_OPT_RECTS.size():
				if MOBILE_OPT_RECTS[i].has_point(hit_pos):
					mob_flash_kind = 1
					mob_flash_idx = i
					mob_flash_t = 1.0
					_apply_mobile_option(i)
					break
		return {"start": false, "entered_meta": false}
	if meta_pressed:
		run.mode = Run.Mode.META
		return {"start": false, "entered_meta": true}
	if hit_pos.x >= 0.0:
		for i in MOBILE_MAIN_RECTS.size():
			if not MOBILE_MAIN_RECTS[i].has_point(hit_pos):
				continue
			mob_flash_kind = 0
			mob_flash_idx = i
			mob_flash_t = 1.0
			match i:
				0:
					_open_slot_picker("new")
				1:
					if Meta.any_save_exists():
						_open_slot_picker("continue")
					else:
						pc_title_notice = "暂无可继续的存档" if pc_language == "zh" else "NO SAVE DATA"
						pc_title_notice_time = 2.0
				2:
					pc_option_open = true
				3:
					get_tree().quit()
			break
		return {"start": false, "entered_meta": false}
	if confirm and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_open_slot_picker("new")
		return {"start": false, "entered_meta": false}
	return {"start": false, "entered_meta": false}

func _apply_mobile_option(idx: int) -> void:
	# 手机端选项顺序：0=主音量, 1=角色画面, 2=语言, 3=返回
	match idx:
		0:
			_apply_pc_option(2, -1, true)
		1:
			_apply_pc_option(3, 1, true)
		2:
			_apply_pc_option(4, 1, true)
		3:
			pc_option_open = false

func _handle_pc_title_input(mouse_pos: Vector2, confirm: bool, pause: bool, meta_pressed: bool) -> Dictionary:
	if boot_guard > 0.0:
		return {"start": false, "entered_meta": false}
	var up := Input.is_action_just_pressed(&"move_up")
	var down := Input.is_action_just_pressed(&"move_down")
	var left := Input.is_action_just_pressed(&"move_left")
	var right := Input.is_action_just_pressed(&"move_right")
	var enter := Input.is_action_just_pressed(&"ui_accept")
	var clicked := confirm and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	var key_confirm := (confirm and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)) or enter

	if crash_prompt_open:
		if pause:
			crash_prompt_open = false
			return {"start": false, "entered_meta": false}
		if left:
			crash_prompt_index = 0
		elif right:
			crash_prompt_index = 1
		if mouse_pos != _last_pc_hover_pos:
			_last_pc_hover_pos = mouse_pos
			if CRASH_BTN_CONTINUE.has_point(mouse_pos):
				crash_prompt_index = 0
			elif CRASH_BTN_ABANDON.has_point(mouse_pos):
				crash_prompt_index = 1
		if clicked:
			if CRASH_BTN_CONTINUE.has_point(mouse_pos):
				return _resolve_crash_prompt(true)
			if CRASH_BTN_ABANDON.has_point(mouse_pos):
				return _resolve_crash_prompt(false)
		elif key_confirm:
			return _resolve_crash_prompt(crash_prompt_index == 0)
		return {"start": false, "entered_meta": false}

	if pc_slot_mode != "":
		if pause:
			_close_slot_picker()
			return {"start": false, "entered_meta": false}
		if up:
			pc_slot_index = posmod(pc_slot_index - 1, PC_SLOT_RECTS.size())
			pc_slot_confirm_overwrite = -1
			pc_slot_confirm_delete = -1
		elif down:
			pc_slot_index = posmod(pc_slot_index + 1, PC_SLOT_RECTS.size())
			pc_slot_confirm_overwrite = -1
			pc_slot_confirm_delete = -1
		if mouse_pos != _last_pc_hover_pos:
			_last_pc_hover_pos = mouse_pos
			for i in PC_SLOT_RECTS.size():
				if PC_SLOT_RECTS[i].has_point(mouse_pos):
					if pc_slot_index != i:
						pc_slot_confirm_overwrite = -1
						pc_slot_confirm_delete = -1
					pc_slot_index = i
					break
		if Input.is_key_pressed(KEY_DELETE) and not _delete_key_held:
			_delete_key_held = true
			_delete_selected_slot(pc_slot_index)
			return {"start": false, "entered_meta": false}
		elif not Input.is_key_pressed(KEY_DELETE):
			_delete_key_held = false
		var activate_slot := false
		if clicked:
			for i in PC_SLOT_RECTS.size():
				if PC_SLOT_RECTS[i].has_point(mouse_pos):
					pc_slot_index = i
					activate_slot = true
					break
		elif key_confirm:
			activate_slot = true
		if activate_slot:
			return _activate_slot_choice(pc_slot_index)
		return {"start": false, "entered_meta": false}

	if pc_option_open:
		if pause:
			pc_option_open = false
			return {"start": false, "entered_meta": false}
		if up:
			pc_option_index = posmod(pc_option_index - 1, PC_OPTION_RECTS.size())
		elif down:
			pc_option_index = posmod(pc_option_index + 1, PC_OPTION_RECTS.size())
		if mouse_pos != _last_pc_hover_pos:
			_last_pc_hover_pos = mouse_pos
			for i in PC_OPTION_RECTS.size():
				if PC_OPTION_RECTS[i].has_point(mouse_pos):
					pc_option_index = i
					break
		var activate_opt := false
		if clicked:
			for i in PC_OPTION_RECTS.size():
				if PC_OPTION_RECTS[i].has_point(mouse_pos):
					pc_option_index = i
					activate_opt = true
					break
		elif key_confirm:
			activate_opt = true
		if activate_opt or left or right:
			_apply_pc_option(pc_option_index, -1 if left else 1, activate_opt)
		return {"start": false, "entered_meta": false}

	if meta_pressed:
		run.mode = Run.Mode.META
		return {"start": false, "entered_meta": true, "tab": 1}

	if up:
		pc_menu_index = posmod(pc_menu_index - 1, PC_MENU_LABELS.size())
	elif down:
		pc_menu_index = posmod(pc_menu_index + 1, PC_MENU_LABELS.size())

	if mouse_pos != _last_pc_hover_pos:
		_last_pc_hover_pos = mouse_pos
		for i in PC_MENU_RECTS.size():
			if PC_MENU_RECTS[i].has_point(mouse_pos):
				pc_menu_index = i
				break

	var chosen := -1
	if clicked:
		for i in PC_MENU_RECTS.size():
			if PC_MENU_RECTS[i].has_point(mouse_pos):
				pc_menu_index = i
				chosen = i
				break
	elif key_confirm:
		chosen = pc_menu_index

	match chosen:
		0:
			_open_slot_picker("new")
		1:
			if Meta.any_save_exists():
				_open_slot_picker("continue")
			else:
				pc_title_notice = "暂无可继续的存档" if pc_language == "zh" else "NO SAVE DATA"
				pc_title_notice_time = 2.0
		2:
			pc_option_open = true
			pc_option_index = 0
		3:
			get_tree().quit()
	return {"start": false, "entered_meta": false}

func _detect_default_language() -> String:
	return "zh" if OS.get_locale().to_lower().begins_with("zh") else "en"

func _load_display_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(settings_path) != OK:
		return
	var saved_aspect := str(cfg.get_value("display", "aspect", "auto"))
	if saved_aspect in PC_ASPECT_MODES:
		pc_aspect_mode = saved_aspect
	pc_crt = bool(cfg.get_value("display", "crt", false))

func _save_display_settings() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var cfg := ConfigFile.new()
	cfg.load(settings_path)
	cfg.set_value("display", "aspect", pc_aspect_mode)
	cfg.set_value("display", "crt", pc_crt)
	cfg.save(settings_path)

## ===== 按键布局（暂停菜单 → 按键布局）=====
## PC 存 HUD 按钮（宝物/反击/三个技能槽）的左上角；手机存触屏按钮中心；都写在 settings.cfg。
func _load_layout_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(settings_path) != OK:
		cfg = ConfigFile.new()
	var pv: Variant = cfg.get_value("layout_pc", "treasure", PC_TREASURE_HOME)
	if pv is Vector2:
		pc_treasure_pos = _clamp_pc_pos(pv, PC_BUTTON_SIZE)
	pv = cfg.get_value("layout_pc", "counter", PC_COUNTER_HOME)
	if pv is Vector2:
		pc_counter_pos = _clamp_pc_pos(pv, PC_BUTTON_SIZE)
	for i in 3:
		pv = cfg.get_value("layout_pc", "skill_%d" % i, PC_SKILL_HOMES[i])
		if pv is Vector2:
			pc_skill_positions[i] = _clamp_pc_pos(pv, PC_SKILL_SIZE)
	if touch != null:
		var data := {}
		for def: Array in MOBILE_LAYOUT_DEFS:
			var key: String = def[0]
			var mv: Variant = cfg.get_value("layout_mobile", key, _mobile_layout_home(key))
			if mv is Vector2:
				data[key] = _clamp_mobile_pos(key, mv)
		touch.apply_layout(data)


func _save_layout_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.load(settings_path)
	if touch != null:
		var lp: Dictionary = touch.layout_positions()
		for def: Array in MOBILE_LAYOUT_DEFS:
			var key: String = def[0]
			cfg.set_value("layout_mobile", key, lp.get(key, _mobile_layout_home(key)))
	else:
		cfg.set_value("layout_pc", "treasure", pc_treasure_pos)
		cfg.set_value("layout_pc", "counter", pc_counter_pos)
		for i in 3:
			cfg.set_value("layout_pc", "skill_%d" % i, pc_skill_positions[i])
	cfg.save(settings_path)


func _mobile_layout_home(key: String) -> Vector2:
	match key:
		"pad":
			return TouchControls.PAD_CENTER
		"atk":
			return TouchControls.ATK_CENTER
		"dash":
			return TouchControls.DASH_CENTER
		"charge":
			return TouchControls.CHARGE_CENTER
		"treasure":
			return TouchControls.TREASURE_CENTER
		"counter":
			return TouchControls.COUNTER_CENTER
		"pause":
			return TouchControls.PAUSE_CENTER
	return Vector2.ZERO


func _mobile_layout_radius(key: String) -> float:
	for def: Array in MOBILE_LAYOUT_DEFS:
		if def[0] == key:
			return float(def[2])
	return 30.0


func _mobile_layout_label(key: String) -> String:
	for def: Array in MOBILE_LAYOUT_DEFS:
		if def[0] == key:
			return str(def[1])
	return key


func _clamp_pc_pos(pos: Vector2, size: Vector2) -> Vector2:
	return Vector2(clampf(pos.x, 4.0, SIZE.x - size.x - 4.0), clampf(pos.y, 74.0, SIZE.y - size.y - 4.0))


func _clamp_mobile_pos(key: String, pos: Vector2) -> Vector2:
	var r := _mobile_layout_radius(key)
	var mx := maxf(8.0, r * 0.45)
	var my_min := 64.0 + r          # 顶部工具条下沿 62，按钮整颗留在下面
	var my_max := SIZE.y - r * 0.45
	return Vector2(clampf(pos.x, mx, SIZE.x - mx), clampf(pos.y, my_min, maxf(my_min, my_max)))


func _open_layout_editor() -> void:
	layout_editing = true
	layout_drag_id = ""
	pause_confirm_action = ""
	_layout_mouse_was_down = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	if touch != null:
		touch.reset_all()
		touch.layout_edit_mode = true
		touch.reset_layout_pointer()


func _close_layout_editor(save := true) -> void:
	layout_editing = false
	layout_drag_id = ""
	if save:
		_save_layout_settings()
	if touch != null:
		touch.layout_edit_mode = false
		touch.reset_layout_pointer()


func _layout_pointer_sample(mouse_pos: Vector2) -> Dictionary:
	if touch != null:
		var raw: Vector2 = touch.layout_pos
		return {
			"pos": Vector2(raw.x - position.x, raw.y - position.y),
			"held": bool(touch.layout_held),
			"pressed": bool(touch.layout_just_pressed),
		}
	var held := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	var pressed := held and not _layout_mouse_was_down
	_layout_mouse_was_down = held
	return {"pos": mouse_pos, "held": held, "pressed": pressed}


func _layout_editor_pointer(pointer: Dictionary, exit_key: bool) -> void:
	if exit_key:
		_close_layout_editor(true)
		return
	var pos: Vector2 = pointer["pos"]
	var held: bool = pointer["held"]
	var pressed: bool = pointer["pressed"]
	if pressed:
		if LAYOUT_RESET_BUTTON.has_point(pos):
			_reset_active_layout()
			return
		if LAYOUT_DONE_BUTTON.has_point(pos):
			_close_layout_editor(true)
			return
		var hit := _layout_hit_test(pos)
		if hit != "":
			layout_drag_id = hit
			layout_drag_offset = _layout_item_pos(hit) - pos
	if layout_drag_id != "" and held:
		_layout_set_item_pos(layout_drag_id, pos + layout_drag_offset)
	if not held and layout_drag_id != "":
		layout_drag_id = ""
		_save_layout_settings()


func _layout_hit_test(pos: Vector2) -> String:
	if touch != null:
		var lp: Dictionary = touch.layout_positions()
		# 后画的（列表后面的）优先命中
		for i in range(MOBILE_LAYOUT_DEFS.size() - 1, -1, -1):
			var def: Array = MOBILE_LAYOUT_DEFS[i]
			var key: String = def[0]
			var r := float(def[2])
			if pos.distance_to(lp.get(key, _mobile_layout_home(key))) <= r * 1.35 + 4.0:
				return key
		return ""
	for id: String in ["skill_2", "skill_1", "skill_0", "counter", "treasure"]:
		if _pc_layout_item_rect(id).grow(6.0).has_point(pos):
			return id
	return ""


func _pc_layout_home_rect(id: String) -> Rect2:
	match id:
		"treasure":
			return Rect2(PC_TREASURE_HOME, PC_BUTTON_SIZE)
		"counter":
			return Rect2(PC_COUNTER_HOME, PC_BUTTON_SIZE)
	var idx := clampi(int(id.trim_prefix("skill_")), 0, 2)
	return Rect2(PC_SKILL_HOMES[idx], PC_SKILL_SIZE)


func _pc_layout_item_rect(id: String) -> Rect2:
	match id:
		"treasure":
			return _pc_treasure_rect()
		"counter":
			return _pc_counter_rect()
	var idx := clampi(int(id.trim_prefix("skill_")), 0, 2)
	return Rect2(pc_skill_positions[idx], PC_SKILL_SIZE)


func _layout_item_pos(id: String) -> Vector2:
	if touch != null:
		var lp: Dictionary = touch.layout_positions()
		return lp.get(id, _mobile_layout_home(id))
	return _pc_layout_item_rect(id).position


func _layout_set_item_pos(id: String, target: Vector2) -> void:
	if touch != null:
		var lp: Dictionary = touch.layout_positions()
		lp[id] = _clamp_mobile_pos(id, target)
		touch.apply_layout(lp)
		return
	match id:
		"treasure":
			pc_treasure_pos = _clamp_pc_pos(target, PC_BUTTON_SIZE)
		"counter":
			pc_counter_pos = _clamp_pc_pos(target, PC_BUTTON_SIZE)
		_:
			var idx := clampi(int(id.trim_prefix("skill_")), 0, 2)
			pc_skill_positions[idx] = _clamp_pc_pos(target, PC_SKILL_SIZE)


func _reset_active_layout() -> void:
	layout_drag_id = ""
	if touch != null:
		touch.apply_layout({})
	else:
		pc_treasure_pos = PC_TREASURE_HOME
		pc_counter_pos = PC_COUNTER_HOME
		for i in 3:
			pc_skill_positions[i] = PC_SKILL_HOMES[i]
	_save_layout_settings()


func _draw_layout_editor() -> void:
	var mobile := touch != null
	hud.draw_rect(Rect2(Vector2.ZERO, SIZE), Color(0.03, 0.02, 0.05, 0.86))
	_panel(Rect2(14, 10, 932, 52), CYAN)
	_label("按键布局 · %s" % ("手机端" if mobile else "电脑端"), Vector2(30, 43), 22, TEXT)
	_label("拖动调整 · 细圈为默认 · 松手保存 · Esc/返回退出", Vector2(245, 42), 14, MUTED)
	_panel(LAYOUT_RESET_BUTTON, EDGE)
	_center("重置默认", LAYOUT_RESET_BUTTON.get_center() + Vector2(0.0, 5.0), 16, TEXT)
	_panel(LAYOUT_DONE_BUTTON, CYAN)
	_center("完成", LAYOUT_DONE_BUTTON.get_center() + Vector2(0.0, 5.0), 17, CYAN)
	if mobile:
		for def: Array in MOBILE_LAYOUT_DEFS:
			var key: String = def[0]
			var home := _mobile_layout_home(key)
			var r := float(def[2])
			hud.draw_arc(home, r, 0.0, TAU, 40, Color(MUTED.r, MUTED.g, MUTED.b, 0.32), 1.5, true)
		var order: Array[String] = []
		for def: Array in MOBILE_LAYOUT_DEFS:
			order.append(str(def[0]))
		if layout_drag_id != "" and order.has(layout_drag_id):
			order.erase(layout_drag_id)
			order.append(layout_drag_id)
		for key in order:
			_draw_mobile_layout_item(key)
	else:
		for id: String in ["treasure", "counter", "skill_0", "skill_1", "skill_2"]:
			hud.draw_rect(_pc_layout_home_rect(id), Color(MUTED.r, MUTED.g, MUTED.b, 0.32), false, 1.5)
		var order: Array[String] = ["treasure", "counter", "skill_0", "skill_1", "skill_2"]
		if layout_drag_id != "" and order.has(layout_drag_id):
			order.erase(layout_drag_id)
			order.append(layout_drag_id)
		for id in order:
			_draw_pc_layout_item(id)



func _draw_pc_layout_item(id: String) -> void:
	var rect := _pc_layout_item_rect(id)
	var dragging := layout_drag_id == id
	var accent: Color = GOLD if id == "treasure" else (CYAN if id == "counter" else Color("#c7a6f0"))
	_panel(rect, Color(1.0, 1.0, 1.0, 0.95) if dragging else accent)
	if dragging:
		hud.draw_rect(rect.grow(3), Color(accent.r, accent.g, accent.b, 0.35), false, 2.0)
	var text := "宝物（N）"
	if id == "counter":
		text = "反击 · 突进斩（F）"
	elif id.begins_with("skill_"):
		text = "技能 %s" % str(int(id.trim_prefix("skill_")) + 1)
	_center(text, Vector2(rect.get_center().x, rect.position.y + 24.0), 15, TEXT)


func _draw_mobile_layout_item(key: String) -> void:
	var center := _layout_item_pos(key)
	var r := _mobile_layout_radius(key)
	var dragging := layout_drag_id == key
	var accent: Color = GOLD if key == "atk" else (
		Color("#e4828b") if key == "charge" else (
		Color("#9fd2a9") if key == "treasure" else (
		Color("#9ec8f0") if key == "counter" else (
		Color("#9ee7ed") if key == "dash" else Color("#c9b6e6")))))
	hud.draw_circle(center, r, Color(0.10, 0.09, 0.14, 0.88))
	hud.draw_circle(center, r, Color(accent.r, accent.g, accent.b, 0.22))
	hud.draw_arc(center, r, 0.0, TAU, 44, Color(1.0, 1.0, 1.0, 0.95) if dragging else Color(accent.r, accent.g, accent.b, 0.92), 2.6, true)
	if dragging:
		hud.draw_arc(center, r + 4.0, 0.0, TAU, 44, Color(accent.r, accent.g, accent.b, 0.45), 1.5, true)
	var label := _mobile_layout_label(key)
	var fsize := 26
	if key == "atk":
		fsize = 32
	elif key == "dash":
		fsize = 24
	elif key == "pad":
		fsize = 20
	elif key == "pause":
		fsize = 14
	_center(label, Vector2(center.x, center.y + float(fsize) * 0.36), fsize, TEXT)


func _resolve_aspect_mode() -> String:
	if pc_aspect_mode == "16:9" or pc_aspect_mode == "16:10":
		return pc_aspect_mode
	if DisplayServer.get_name() == "headless":
		return "16:10"
	var ref_size := DisplayServer.window_get_size() if OS.has_feature("mobile") else DisplayServer.screen_get_size()
	if ref_size.y > 0 and float(ref_size.x) / float(ref_size.y) >= 1.7:
		return "16:9"
	return "16:10"

func _aspect_viewport_size(mode: String) -> Vector2i:
	return Vector2i(1067, 600) if mode == "16:9" else Vector2i(960, 600)

func _apply_aspect_mode(resize_window: bool) -> void:
	_active_aspect_mode = _resolve_aspect_mode()
	var vp_size := _aspect_viewport_size(_active_aspect_mode)
	var win := get_tree().root if get_tree() != null else null
	if win != null:
		win.content_scale_size = vp_size
	position = Vector2((float(vp_size.x) - SIZE.x) * 0.5, 0.0)
	if resize_window and DisplayServer.get_name() != "headless" and not OS.has_feature("mobile"):
		if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_WINDOWED:
			var scr := DisplayServer.screen_get_size()
			var cur := DisplayServer.window_get_size()
			var ratio := float(vp_size.x) / float(vp_size.y)
			var h := clampi(cur.y, 540, int(scr.y * 0.85))
			var w := mini(int(round(float(h) * ratio)), int(scr.x * 0.92))
			if w != cur.x or h != cur.y:
				var pos := DisplayServer.window_get_position()
				DisplayServer.window_set_size(Vector2i(w, h))
				DisplayServer.window_set_position(Vector2i(
					clampi(pos.x + (cur.x - w) / 2, 0, maxi(0, scr.x - w)),
					clampi(pos.y + (cur.y - h) / 2, 0, maxi(0, scr.y - h))
				))
	if city != null and city.has_method("update_camera_aspect"):
		city.update_camera_aspect()

func _aspect_label(mode: String, is_zh: bool) -> String:
	if mode == "auto":
		return ("自动 (%s)" % _active_aspect_mode) if is_zh else ("AUTO (%s)" % _active_aspect_mode)
	return mode

func _apply_pc_option(idx: int, step_dir: int, clicked_or_confirm: bool) -> void:
	match idx:
		0:
			if DisplayServer.get_name() != "headless":
				var is_fs := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
				DisplayServer.window_set_mode(
					DisplayServer.WINDOW_MODE_WINDOWED if is_fs else DisplayServer.WINDOW_MODE_FULLSCREEN)
				_apply_aspect_mode(false)
		1:
			var cur_i := maxi(0, PC_ASPECT_MODES.find(pc_aspect_mode))
			var next_i := posmod(cur_i + (1 if clicked_or_confirm else step_dir), PC_ASPECT_MODES.size())
			pc_aspect_mode = PC_ASPECT_MODES[next_i]
			_save_display_settings()
			_apply_aspect_mode(true)
		2:
			var delta := 25 * step_dir if not clicked_or_confirm else -25
			if clicked_or_confirm and pc_volume_pct == 0:
				pc_volume_pct = 100
			else:
				pc_volume_pct = clampi(pc_volume_pct + delta, 0, 100)
			AudioServer.set_bus_mute(0, pc_volume_pct == 0)
			AudioServer.set_bus_volume_db(0, linear_to_db(maxf(0.001, pc_volume_pct / 100.0)))
		3:
			battlefield.armed_motion_enabled = not battlefield.armed_motion_enabled
		4:
			pc_language = "en" if pc_language == "zh" else "zh"
			TranslationServer.set_locale("zh_CN" if pc_language == "zh" else "en")
		5:
			pc_crt = not pc_crt
			_save_display_settings()
		6:
			if clicked_or_confirm:
				pc_option_open = false

# Sample the painted branch and contact shadows below the moving part of the rig.
# Each column gives source x, top and bottom. Feather only the outer ring.
func _title_branch_contacts() -> Polygon2D:
	var patch := Polygon2D.new()
	patch.name = "BranchContacts"
	patch.show_behind_parent = true
	patch.texture = preload("res://assets/title_bg_pc.png")
	patch.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	patch.scale = Vector2.ONE * (SIZE.x / PC_TITLE_BG_SRC.size.x)
	patch.position = -PC_TITLE_BG_SRC.position * patch.scale
	var columns := [
		Vector3(1120, 1120, 1230), Vector3(1220, 1120, 1240),
		Vector3(1350, 1120, 1320), Vector3(1500, 1120, 1340),
		Vector3(1630, 1125, 1280), Vector3(1770, 1120, 1260),
		Vector3(1930, 1120, 1260), Vector3(2050, 1120, 1230),
	]
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	var faces: Array[PackedInt32Array] = []
	for i in columns.size():
		var col: Vector3 = columns[i]
		for y in [col.y, col.y + 24, col.z - 44, col.z]:
			var border: bool = i == 0 or i == columns.size() - 1 or y == col.y or y == col.z
			points.append(Vector2(col.x, y))
			colors.append(Color(1, 1, 1, 0 if border else 1))
		for j in range(3):
			if i > 0:
				var k := i * 4 + j
				faces.append(PackedInt32Array([k - 4, k, k + 1, k - 3]))
	patch.polygon = points
	patch.uv = points
	patch.vertex_colors = colors
	patch.polygons = faces
	return patch

func _setup_title_art_layers() -> void:
	var bg_scale := SIZE.y / PC_TITLE_BG_FULL.size.y
	var empty_bg := Sprite2D.new()
	empty_bg.name = "EmptyBg"
	empty_bg.centered = false
	empty_bg.region_enabled = true
	empty_bg.region_rect = PC_TITLE_BG_FULL
	empty_bg.scale = Vector2.ONE * bg_scale
	empty_bg.position = Vector2(-PC_TITLE_BG_SRC.position.x * bg_scale, 0.0)
	empty_bg.show_behind_parent = true
	empty_bg.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	empty_bg.texture = preload("res://assets/title_bg_empty_pc.png")
	pc_title_art.add_child(empty_bg)
	pc_title_art.add_child(_title_branch_contacts())

	var art := Sprite2D.new()
	art.name = "TitlePortrait"
	art.centered = false
	art.region_enabled = true
	art.region_rect = PC_TITLE_BG_FULL
	art.scale = Vector2.ONE * bg_scale
	art.position = Vector2(-PC_TITLE_BG_SRC.position.x * bg_scale, 0.0)
	art.show_behind_parent = true
	art.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	art.texture = preload("res://assets/title_char_orig_pc.png")
	title_pose.shader = preload("res://title_pose.gdshader")
	art.material = title_pose
	pc_title_art.add_child(art)
	_update_title_pose(0.0)

# Source pixels. Each child inherits the exact endpoint of its parent bone.
func _update_title_pose(seconds: float) -> void:
	var phase := seconds * TAU / 3.8
	var cycle := phase + 0.17 * (1.0 - cos(phase))
	var lift := (1.0 - cos(cycle)) * 0.5
	var lag := sin(cycle) * lift
	var shoulder := Vector2(1.6 * lift, -8.5 * lift)
	var upper := 0.011 * lift + 0.003 * lag
	var fore := -0.012 * lift + 0.004 * lag
	var grip := 0.009 * lift + 0.004 * lag
	var arm := Vector2(-65, 155)
	var reach := Vector2(-248, -103)
	var elbow := shoulder + (arm.rotated(upper) - arm)
	var wrist := elbow + (reach.rotated(fore) - reach)
	title_pose.set_shader_parameter("chest", shoulder)
	title_pose.set_shader_parameter("head", Vector2(-1.3 * lift, -9.0 * lift + 1.3 * lag))
	title_pose.set_shader_parameter("upper_angle", upper)
	title_pose.set_shader_parameter("fore_pose", Vector3(elbow.x, elbow.y, fore))
	title_pose.set_shader_parameter("grip_pose", Vector3(wrist.x, wrist.y, grip))
	title_pose.set_shader_parameter("wind_time", fmod(seconds, 19.0))

func _draw_pc_title_art() -> void:
	if not _is_pc_title():
		# 手机端左侧做平滑渐变暗化托底，避免硬边割裂且确保大按钮可读性
		pc_title_art.draw_rect(Rect2(0.0, 0.0, 320.0, SIZE.y), Color(0.02, 0.03, 0.06, 0.44))
		const FADE_STEPS := 24
		const FADE_SPAN := 160.0
		var slice_w := FADE_SPAN / float(FADE_STEPS)
		for i in FADE_STEPS:
			var t := float(i + 1) / float(FADE_STEPS)
			var a := 0.44 * (1.0 - t) * (1.0 - t)
			pc_title_art.draw_rect(Rect2(320.0 + i * slice_w, 0.0, slice_w + 0.5, SIZE.y),
				Color(0.02, 0.03, 0.06, a))
	var ease_t := _pc_ease(pc_sub_t)
	var logo_alpha := clampf(1.0 - ease_t / 0.45, 0.0, 1.0)
	if logo_alpha > 0.005:
		var base_rect := PC_LOGO_RECT if _is_pc_title() else MOBILE_LOGO_RECT
		var logo_rect := Rect2(base_rect.position + Vector2(-42.0 * minf(ease_t / 0.45, 1.0), 0.0), base_rect.size)
		pc_title_art.draw_texture_rect(pc_title_logo, logo_rect, false, Color(1.0, 1.0, 1.0, logo_alpha))

func _draw_mobile_title() -> void:
	var ease_t := _pc_ease(pc_sub_t)
	var out_p := clampf(ease_t / 0.45, 0.0, 1.0)
	var in_p := clampf((ease_t - 0.45) / 0.55, 0.0, 1.0)
	var main_alpha := 1.0 - out_p
	var sub_alpha := in_p
	if main_alpha > 0.005:
		_draw_mobile_main_menu(-44.0 * out_p, main_alpha)
	if sub_alpha > 0.005:
		if pc_slot_mode != "":
			_draw_mobile_slots(44.0 * (1.0 - in_p), sub_alpha)
		else:
			_draw_mobile_options(44.0 * (1.0 - in_p), sub_alpha)
	if crash_prompt_open:
		_draw_crash_prompt()

func _mob_item_press_amount(kind: int, idx: int, rect: Rect2) -> float:
	var flash := mob_flash_t if (mob_flash_kind == kind and mob_flash_idx == idx) else 0.0
	var held := 0.0
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and rect.has_point(get_local_mouse_position()):
		held = 0.85
	return maxf(flash, held)

func _draw_mob_glow_and_underline(center: Vector2, half_w: float, glow_col: Color,
		press_amt: float, primary_rest: bool, alpha: float) -> void:
	var glow_strength := press_amt if press_amt > 0.0 else (0.28 if primary_rest else 0.0)
	if glow_strength > 0.005:
		# 多层柔和水平光晕，无任何矩形硬框
		for layer in 4:
			var lf := float(layer + 1) / 4.0
			var gw := half_w * (0.95 + lf * 0.65)
			var gh := 6.0 + lf * 10.0
			var ga := glow_strength * (1.0 - lf * 0.72) * 0.22 * alpha
			hud.draw_rect(Rect2(center.x - gw, center.y - gh, gw * 2.0, gh * 2.0),
				Color(glow_col.r, glow_col.g, glow_col.b, ga))

	if press_amt > 0.01 or primary_rest:
		var line_p := press_amt if press_amt > 0.01 else 0.68
		var uw := half_w * (0.72 + 0.38 * line_p)
		var uy := center.y + 17.0
		var ua := (0.35 + 0.60 * press_amt) * alpha if press_amt > 0.01 else 0.42 * alpha
		hud.draw_line(Vector2(center.x - uw, uy), Vector2(center.x + uw, uy),
			Color(glow_col.r, glow_col.g, glow_col.b, ua), 1.6 if press_amt > 0.01 else 1.1)
		if press_amt > 0.01:
			# 中心高光短段
			hud.draw_line(Vector2(center.x - uw * 0.45, uy), Vector2(center.x + uw * 0.45, uy),
				Color(1.0, 1.0, 1.0, 0.78 * press_amt * alpha), 2.2)

func _draw_mob_icon(icon_id: int, c: Vector2, col: Color, alpha: float) -> void:
	var ic := Color(col.r, col.g, col.b, col.a * alpha)
	var dark := Color(0.024, 0.035, 0.063, 0.9 * alpha)
	match icon_id:
		0:
			# 小武士刀/锋刃图标
			hud.draw_line(c + Vector2(-7, 6), c + Vector2(6, -7), dark, 4.0)
			hud.draw_line(c + Vector2(-7, 6), c + Vector2(6, -7), ic, 2.0)
			hud.draw_line(c + Vector2(-5, 0), c + Vector2(-1, 4), ic, 2.0)
		1:
			# 书签/续行菱形图标
			hud.draw_colored_polygon(PackedVector2Array([
				c + Vector2(-4, -7), c + Vector2(4, -7), c + Vector2(4, 7),
				c + Vector2(0, 3), c + Vector2(-4, 7)
			]), ic)
		2:
			# 余烬/血脉双层菱形图标
			hud.draw_colored_polygon(PackedVector2Array([
				c + Vector2(0, -8), c + Vector2(6, 0), c + Vector2(0, 8), c + Vector2(-6, 0)
			]), dark)
			hud.draw_colored_polygon(PackedVector2Array([
				c + Vector2(0, -6), c + Vector2(4.5, 0), c + Vector2(0, 6), c + Vector2(-4.5, 0)
			]), ic)
		3:
			# 设置齿轮十字星图标
			hud.draw_circle(c, 5.5, dark)
			hud.draw_arc(c, 4.5, 0.0, TAU, 12, ic, 1.8)
			hud.draw_line(c + Vector2(0, -7.5), c + Vector2(0, 7.5), ic, 1.6)
			hud.draw_line(c + Vector2(-7.5, 0), c + Vector2(7.5, 0), ic, 1.6)
		4:
			# 退出箭头图标
			hud.draw_line(c + Vector2(-6, 0), c + Vector2(5, 0), ic, 2.0)
			hud.draw_line(c + Vector2(1, -4), c + Vector2(6, 0), ic, 2.0)
			hud.draw_line(c + Vector2(1, 4), c + Vector2(6, 0), ic, 2.0)
		5:
			# 音量喇叭波形图标
			hud.draw_colored_polygon(PackedVector2Array([
				c + Vector2(-7, -3), c + Vector2(-3, -3), c + Vector2(2, -7),
				c + Vector2(2, 7), c + Vector2(-3, 3), c + Vector2(-7, 3)
			]), ic)
			hud.draw_arc(c + Vector2(2, 0), 5.0, -0.8, 0.8, 8, ic, 1.6)
		6:
			# 角色/剑士剪影菱形图标
			hud.draw_circle(c + Vector2(0, -4), 3.2, ic)
			hud.draw_colored_polygon(PackedVector2Array([
				c + Vector2(-5.5, 6), c + Vector2(0, -1), c + Vector2(5.5, 6)
			]), ic)
		7:
			# 语言地球经纬圆环图标
			hud.draw_arc(c, 6.2, 0.0, TAU, 16, ic, 1.6)
			hud.draw_line(c + Vector2(-6.2, 0), c + Vector2(6.2, 0), ic, 1.3)
			hud.draw_line(c + Vector2(0, -6.2), c + Vector2(0, 6.2), ic, 1.3)

func _draw_mobile_main_menu(shift_x: float, alpha: float) -> void:
	var is_zh := pc_language == "zh"
	var use_font: Font = font if is_zh else pc_menu_font
	var track := 1.4 if is_zh else 2.2
	var cx := MOBILE_LOGO_RECT.get_center().x + shift_x

	hud.draw_line(Vector2(cx - 104, MOBILE_DIVIDER_Y), Vector2(cx + 104, MOBILE_DIVIDER_Y),
		Color(0.49, 0.59, 0.71, 0.50 * alpha), 1.0)
	var dia := Vector2(cx, MOBILE_DIVIDER_Y)
	hud.draw_colored_polygon(PackedVector2Array([
		dia + Vector2(0, -3.5), dia + Vector2(3.5, 0), dia + Vector2(0, 3.5), dia + Vector2(-3.5, 0)
	]), Color(0.82, 0.91, 1.0, alpha))

	var has_save := Meta.any_save_exists()
	var cont_col := Color("#f2f8ff") if has_save else Color("#738296")
	var cont_glow := Color("#9ee7ed") if has_save else Color("#8ea2ba")
	var specs := [
		["开始游戏" if is_zh else "NEW GAME", 24, Color("#f2f8ff"), Color("#e8c882"), 0, true],
		["继续游戏" if is_zh else "CONTINUE", 21, cont_col, cont_glow, 1, false],
		["系统设置" if is_zh else "OPTION", 21, Color("#bdd0e4"), Color("#9ee7ed"), 3, false],
		["退出游戏" if is_zh else "EXIT", 20, Color("#a996a2"), Color("#d06880"), 4, false],
	]

	for i in specs.size():
		var rect := Rect2(MOBILE_MAIN_RECTS[i].position + Vector2(shift_x, 0.0), MOBILE_MAIN_RECTS[i].size)
		var label: String = specs[i][0]
		var fsize: int = specs[i][1]
		var base_col: Color = specs[i][2]
		var glow_col: Color = specs[i][3]
		var icon_id: int = specs[i][4]
		var is_primary: bool = specs[i][5]

		var press_amt := _mob_item_press_amount(0, i, MOBILE_MAIN_RECTS[i])
		var tw := _measure_font_width(label, fsize, use_font, track)
		var icon_gap := 24.0
		var content_w := tw + icon_gap
		var center := rect.get_center()

		_draw_mob_glow_and_underline(center, content_w * 0.5 + 16.0, glow_col, press_amt, is_primary, alpha)

		var pop := 1.0 + 0.075 * sin(press_amt * PI * 0.5)
		hud.draw_set_transform(center, 0.0, Vector2(pop, pop))
		var text_col := base_col.lerp(Color("#ffffff"), press_amt * 0.75)
		text_col.a *= alpha
		var start_x := -content_w * 0.5
		_draw_mob_icon(icon_id, Vector2(start_x + 7.0, 0.0), glow_col if (is_primary or press_amt > 0.1) else base_col, alpha)
		_draw_outlined_text(label, Vector2(start_x + icon_gap, fsize * 0.34), fsize, text_col, alpha, use_font, track)
		if is_primary or press_amt > 0.05:
			var dia_a := alpha * (1.0 if is_primary else press_amt)
			_draw_pc_diamond(Vector2(start_x - 13.0, 0.0), dia_a)
			_draw_pc_diamond(Vector2(content_w * 0.5 + 14.0, 0.0), dia_a)
		hud.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	if not pc_title_notice.is_empty():
		var nw := _measure_font_width(pc_title_notice, 16, font, 1.0)
		_draw_outlined_text(pc_title_notice, Vector2(cx - nw * 0.5, 554),
			16, Color(GOLD.r, GOLD.g, GOLD.b, alpha), alpha, font, 1.0)
	else:
		var hint := "摇杆移动  ·  「斩」出刀  ·  「闪」闪避" if is_zh else "STICK MOVE  ·  SLASH  ·  DASH"
		var hf: Font = font if is_zh else pc_menu_font
		var ht := 0.8 if is_zh else 1.8
		var hw := _measure_font_width(hint, 13, hf, ht)
		_draw_outlined_text(hint, Vector2(cx - hw * 0.5, 554), 13,
			Color(0.56, 0.66, 0.76, 0.82 * alpha), alpha, hf, ht)

func _draw_mobile_options(shift_x: float, alpha: float) -> void:
	var is_zh := pc_language == "zh"
	var use_font: Font = font if is_zh else pc_menu_font
	var track := 1.2 if is_zh else 2.2
	var cx := MOBILE_OPT_RECTS[0].get_center().x + shift_x
	var header := "系统设置" if is_zh else "OPTION"
	var hw := _measure_font_width(header, 30, use_font, track)
	_draw_outlined_text(header, Vector2(cx - hw * 0.5, MOBILE_OPT_HEADER_Y), 30,
		Color(0.93, 0.97, 1.0, alpha), alpha, use_font, track)

	hud.draw_line(Vector2(cx - 130, MOBILE_OPT_DIVIDER_Y), Vector2(cx + 130, MOBILE_OPT_DIVIDER_Y),
		Color(0.49, 0.59, 0.71, 0.55 * alpha), 1.2)
	var dia := Vector2(cx, MOBILE_OPT_DIVIDER_Y)
	hud.draw_colored_polygon(PackedVector2Array([
		dia + Vector2(0, -3.5), dia + Vector2(3.5, 0), dia + Vector2(0, 3.5), dia + Vector2(-3.5, 0)
	]), Color(0.82, 0.91, 1.0, alpha))

	var vol_str := ("静音" if is_zh else "MUTE") if pc_volume_pct == 0 else "%d%%" % pc_volume_pct
	var rows := [
		["主音量" if is_zh else "VOLUME", vol_str, 5],
		["角色画面" if is_zh else "CHARACTER", ("3D 动作" if battlefield.armed_motion_enabled else "经典 2D") if is_zh else ("3D ARMED" if battlefield.armed_motion_enabled else "CLASSIC 2D"), 6],
		["语言" if is_zh else "LANGUAGE", "简体中文" if is_zh else "ENGLISH", 7],
	]
	for i in rows.size():
		var rect := Rect2(MOBILE_OPT_RECTS[i].position + Vector2(shift_x, 0.0), MOBILE_OPT_RECTS[i].size)
		var press_amt := _mob_item_press_amount(1, i, MOBILE_OPT_RECTS[i])
		var center := rect.get_center()
		_draw_mob_glow_and_underline(center, rect.size.x * 0.44, CYAN, press_amt, false, alpha)

		var pop := 1.0 + 0.055 * sin(press_amt * PI * 0.5)
		hud.draw_set_transform(center, 0.0, Vector2(pop, pop))
		var half_w := rect.size.x * 0.5
		var kcol := Color(0.88, 0.94, 1.0, alpha).lerp(Color("#ffffff"), press_amt * 0.6)
		var vcol := Color(CYAN.r, CYAN.g, CYAN.b, alpha).lerp(Color("#ffffff"), press_amt * 0.5)
		_draw_mob_icon(int(rows[i][2]), Vector2(-half_w + 18.0, 0.0), vcol, alpha)
		_draw_outlined_text(rows[i][0], Vector2(-half_w + 38.0, 7.5), 22, kcol, alpha, use_font, track)
		var val: String = rows[i][1]
		var vw := _measure_font_width(val, 22, use_font, track)
		_draw_outlined_text(val, Vector2(half_w - vw - 14.0, 7.5), 22, vcol, alpha, use_font, track)
		if press_amt > 0.05:
			_draw_pc_diamond(Vector2(-half_w - 2.0, 0.0), alpha * press_amt)
		hud.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	var r_back := Rect2(MOBILE_OPT_RECTS[3].position + Vector2(shift_x, 0.0), MOBILE_OPT_RECTS[3].size)
	var back_press := _mob_item_press_amount(1, 3, MOBILE_OPT_RECTS[3])
	var back_lbl := "返回主界面" if is_zh else "BACK"
	var bw := _measure_font_width(back_lbl, 23, use_font, track)
	var bc := r_back.get_center()
	_draw_mob_glow_and_underline(bc, bw * 0.5 + 20.0, Color("#a8ccf0"), back_press, true, alpha)
	var bpop := 1.0 + 0.07 * sin(back_press * PI * 0.5)
	hud.draw_set_transform(bc, 0.0, Vector2(bpop, bpop))
	_draw_outlined_text(back_lbl, Vector2(-bw * 0.5, 8.0), 23,
		Color(0.94, 0.98, 1.0, alpha), alpha, use_font, track)
	_draw_pc_diamond(Vector2(-bw * 0.5 - 16.0, 0.0), alpha)
	_draw_pc_diamond(Vector2(bw * 0.5 + 16.0, 0.0), alpha)
	hud.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	var tip := "轻触选项即可切换" if is_zh else "TAP AN ITEM TO TOGGLE"
	var tw := _measure_font_width(tip, 14, use_font, track)
	_draw_outlined_text(tip, Vector2(cx - tw * 0.5, 496), 14,
		Color(0.60, 0.70, 0.80, 0.84 * alpha), alpha, use_font, track)

func _pc_ease(t: float) -> float:
	var c := clampf(t, 0.0, 1.0)
	return c * c * (3.0 - 2.0 * c)

func _draw_pc_title() -> void:
	var ease_t := _pc_ease(pc_sub_t)
	var out_p := clampf(ease_t / 0.45, 0.0, 1.0)
	var in_p := clampf((ease_t - 0.45) / 0.55, 0.0, 1.0)
	var main_alpha := 1.0 - out_p
	var sub_alpha := in_p
	if main_alpha > 0.005:
		_draw_pc_main_menu(-40.0 * out_p, main_alpha)
	if sub_alpha > 0.005:
		if pc_slot_mode != "":
			_draw_pc_slots(40.0 * (1.0 - in_p), sub_alpha)
		else:
			_draw_pc_options(40.0 * (1.0 - in_p), sub_alpha)
	if crash_prompt_open:
		_draw_crash_prompt()

func _draw_pc_main_menu(shift_x: float, alpha: float) -> void:
	var cx := PC_LOGO_RECT.get_center().x + shift_x
	hud.draw_line(Vector2(cx - 86, PC_DIVIDER_Y), Vector2(cx + 86, PC_DIVIDER_Y),
		Color(0.49, 0.59, 0.71, 0.55 * alpha), 1.0)
	var dia := Vector2(cx, PC_DIVIDER_Y)
	hud.draw_colored_polygon(PackedVector2Array([
		dia + Vector2(0, -3), dia + Vector2(3, 0), dia + Vector2(0, 3), dia + Vector2(-3, 0)
	]), Color(0.82, 0.91, 1.0, alpha))

	for i in PC_MENU_LABELS.size():
		var label: String = PC_MENU_LABELS[i]
		var rect: Rect2 = PC_MENU_RECTS[i]
		var selected := (i == pc_menu_index) and not pc_option_open and pc_slot_mode == ""
		var disabled := (i == 1) and not Meta.any_save_exists()
		var fill := Color("#eef8ff") if selected else (Color("#5e6b7c") if disabled else Color("#8fa2b8"))
		fill.a *= alpha
		var text_w := _measure_pc_menu_width(label, 19)
		var tx := cx - text_w * 0.5
		var ty := rect.position.y + 23.0
		_draw_pc_menu_text(label, Vector2(tx, ty), 19, fill, alpha)
		if selected:
			_draw_pc_diamond(Vector2(tx - 15.0, ty - 6.0), alpha)
			_draw_pc_diamond(Vector2(tx + text_w + 15.0, ty - 6.0), alpha)

	if not pc_title_notice.is_empty():
		_center(pc_title_notice, Vector2(cx, 496), 14, Color(GOLD.r, GOLD.g, GOLD.b, alpha))

func _draw_pc_slots(shift_x: float, alpha: float) -> void:
	if pc_slot_summaries.size() != Meta.MAX_SLOTS:
		_refresh_slot_summaries()
	var cx := PC_LOGO_RECT.get_center().x + shift_x
	var is_zh := pc_language == "zh"
	var opt_font: Font = font if is_zh else pc_menu_font
	var opt_track := 1.0 if is_zh else 2.2
	var is_new := pc_slot_mode == "new"
	var header := ("选择新存档" if is_new else "选择存档") if is_zh else ("NEW GAME · SLOTS" if is_new else "CONTINUE · SLOTS")
	var header_size := 26 if is_zh else 24
	var hw := _measure_font_width(header, header_size, opt_font, opt_track)
	_draw_outlined_text(header, Vector2(cx - hw * 0.5, PC_OPTION_HEADER_Y), header_size,
		Color(0.93, 0.97, 1.0, alpha), alpha, opt_font, opt_track)
	hud.draw_line(Vector2(cx - 108, PC_OPTION_DIVIDER_Y), Vector2(cx + 108, PC_OPTION_DIVIDER_Y),
		Color(0.49, 0.59, 0.71, 0.55 * alpha), 1.0)
	var dia := Vector2(cx, PC_OPTION_DIVIDER_Y)
	hud.draw_colored_polygon(PackedVector2Array([
		dia + Vector2(0, -3), dia + Vector2(3, 0), dia + Vector2(0, 3), dia + Vector2(-3, 0)
	]), Color(0.82, 0.91, 1.0, alpha))

	for i in Meta.MAX_SLOTS:
		var rect: Rect2 = PC_SLOT_RECTS[i]
		var r := Rect2(rect.position + Vector2(shift_x, 0.0), rect.size)
		var sel := i == pc_slot_index
		var info: Dictionary = pc_slot_summaries[i]
		var exists := bool(info.get("exists", false))
		var warn_ov := pc_slot_confirm_overwrite == i
		var warn_del := pc_slot_confirm_delete == i
		var bg_col := Color(0.10, 0.13, 0.20, 0.78 * alpha) if sel else Color(0.05, 0.07, 0.11, 0.62 * alpha)
		var edge_col := (Color("#e86f72") if (warn_ov or warn_del) else (Color("#9ee7ed") if sel else Color("#3a4558")))
		edge_col.a = (0.95 if sel or warn_ov or warn_del else 0.70) * alpha
		hud.draw_rect(r, bg_col, true)
		hud.draw_rect(r, edge_col, false, 1.5 if sel or warn_ov or warn_del else 1.0)

		var title := ("存档 %d" % (i + 1)) if is_zh else ("SLOT %d" % (i + 1))
		var badge := ""
		var detail := ""
		var detail_col := Color(0.68, 0.75, 0.84, alpha)
		if exists:
			var emb := int(info.get("ember", 0))
			var wins := int(info.get("wins", 0))
			var best_f := int(info.get("best_floor", 0))
			var total_k := int(info.get("kills", 0))
			var has_crash := bool(info.get("has_crash_run", false))
			if has_crash:
				var c_floor := int(info.get("crash_floor", 1))
				var c_lv := int(info.get("crash_level", 1))
				var c_clr := int(info.get("crash_cleared", 0))
				var c_tot := int(info.get("crash_total_rooms", 0))
				badge = ("中断 · 第%d层" % c_floor) if is_zh else ("CRASH · FL %d" % c_floor)
				if warn_del:
					detail = "再次按 DEL 删除此存档" if is_zh else "PRESS DEL AGAIN TO DELETE"
					detail_col = Color(0.95, 0.48, 0.48, alpha)
				elif warn_ov:
					detail = "再次点击/确认以覆盖清空" if is_zh else "CLICK AGAIN TO OVERWRITE"
					detail_col = Color(0.96, 0.78, 0.42, alpha)
				else:
					detail = ("Lv.%d · 房间 %d/%d · %d 烬" % [c_lv, c_clr, c_tot, emb]) if is_zh \
						else ("Lv.%d · RM %d/%d · %d EMB" % [c_lv, c_clr, c_tot, emb])
					detail_col = Color(0.96, 0.80, 0.46, alpha)
			else:
				badge = ("%d 烬" % emb) if is_zh else ("%d EMB" % emb)
				if warn_del:
					detail = "再次按 DEL 删除此存档" if is_zh else "PRESS DEL AGAIN TO DELETE"
					detail_col = Color(0.95, 0.48, 0.48, alpha)
				elif warn_ov:
					detail = "再次点击/确认以覆盖清空" if is_zh else "CLICK AGAIN TO OVERWRITE"
					detail_col = Color(0.96, 0.78, 0.42, alpha)
				else:
					detail = ("最深 %d 层 · 通关 %d · 斩杀 %d" % [best_f, wins, total_k]) if is_zh \
						else ("FL %d · WINS %d · KILLS %d" % [best_f, wins, total_k])
		else:
			badge = "空槽位" if is_zh else "EMPTY"
			detail = ("点击开始全新存档" if is_new else "无存档数据") if is_zh \
				else ("CLICK TO START FRESH" if is_new else "NO DATA")
			detail_col = Color(0.50, 0.58, 0.68, alpha)
		var lx := r.position.x + 14.0
		var rx := r.end.x - 12.0
		var kcol := Color(0.93, 0.97, 1.0, alpha) if sel else Color(0.72, 0.80, 0.88, alpha)
		var bcol := Color(0.92, 0.78, 0.46, alpha) if exists else Color(0.50, 0.58, 0.68, alpha)
		if sel:
			_draw_pc_diamond(Vector2(lx - 13.0, r.position.y + 20.0), alpha)
		_draw_outlined_text(title, Vector2(lx, r.position.y + 26.0), 16, kcol, alpha, opt_font, opt_track)
		var bw := _measure_font_width(badge, 14, opt_font, opt_track)
		_draw_outlined_text(badge, Vector2(rx - bw, r.position.y + 26.0), 14, bcol, alpha, opt_font, opt_track)
		_draw_outlined_text(detail, Vector2(lx, r.position.y + 49.0), 12, detail_col, alpha, opt_font, 0.6)

	var back_rect: Rect2 = PC_SLOT_RECTS[Meta.MAX_SLOTS]
	var back_sel := pc_slot_index == Meta.MAX_SLOTS
	var back_lbl := "返回" if is_zh else "BACK"
	var back_w := _measure_font_width(back_lbl, 19, opt_font, opt_track)
	var bx := cx - back_w * 0.5
	var by := back_rect.position.y + 25.0
	_draw_outlined_text(back_lbl, Vector2(bx, by), 19,
		Color(0.93, 0.97, 1.0, alpha) if back_sel else Color(0.56, 0.64, 0.72, alpha), alpha, opt_font, opt_track)
	if back_sel:
		_draw_pc_diamond(Vector2(bx - 15.0, by - 6.0), alpha)
		_draw_pc_diamond(Vector2(bx + back_w + 15.0, by - 6.0), alpha)

	var hint := "ENTER 确认  ·  DEL 删除  ·  ESC 返回" if is_zh else "ENTER CONFIRM  ·  DEL DELETE  ·  ESC BACK"
	var hint_size := 12 if is_zh else 11
	var hint_w := _measure_font_width(hint, hint_size, opt_font, opt_track)
	var hint_y: float = PC_SLOT_RECTS[Meta.MAX_SLOTS].position.y + 64.0
	_draw_outlined_text(hint, Vector2(cx - hint_w * 0.5, hint_y), hint_size,
		Color(0.46, 0.55, 0.66, 0.85 * alpha), alpha, opt_font, opt_track)

func _draw_mobile_slots(shift_x: float, alpha: float) -> void:
	if pc_slot_summaries.size() != Meta.MAX_SLOTS:
		_refresh_slot_summaries()
	var is_zh := pc_language == "zh"
	var use_font: Font = font if is_zh else pc_menu_font
	var track := 1.0 if is_zh else 2.2
	var cx := MOBILE_LOGO_RECT.get_center().x + shift_x
	var is_new := pc_slot_mode == "new"
	var header := ("选择新存档" if is_new else "选择存档") if is_zh else ("NEW GAME" if is_new else "CONTINUE")
	var hw := _measure_font_width(header, 28, use_font, track)
	_draw_outlined_text(header, Vector2(cx - hw * 0.5, MOBILE_OPT_HEADER_Y), 28,
		Color(0.94, 0.98, 1.0, alpha), alpha, use_font, track)
	hud.draw_line(Vector2(cx - 108, MOBILE_OPT_DIVIDER_Y), Vector2(cx + 108, MOBILE_OPT_DIVIDER_Y),
		Color(0.49, 0.59, 0.71, 0.55 * alpha), 1.0)
	for i in Meta.MAX_SLOTS:
		var rect := Rect2(MOBILE_OPT_RECTS[i].position + Vector2(shift_x, 0.0), MOBILE_OPT_RECTS[i].size)
		var info: Dictionary = pc_slot_summaries[i]
		var exists := bool(info.get("exists", false))
		var warn_ov := pc_slot_confirm_overwrite == i
		hud.draw_rect(rect, Color(0.08, 0.11, 0.17, 0.72 * alpha), true)
		var ecol := Color("#e86f72") if warn_ov else (Color("#9ee7ed") if exists else Color("#3a4558"))
		ecol.a = 0.85 * alpha
		hud.draw_rect(rect, ecol, false, 1.5)
		var title := ("存档 %d" % (i + 1)) if is_zh else ("SLOT %d" % (i + 1))
		var right_txt := ""
		var has_crash := exists and bool(info.get("has_crash_run", false))
		if warn_ov:
			right_txt = "再点覆盖" if is_zh else "TAP AGAIN"
		elif has_crash:
			right_txt = ("中断 · 第%d层" % int(info.get("crash_floor", 1))) if is_zh else ("CRASH FL %d" % int(info.get("crash_floor", 1)))
		elif exists:
			right_txt = ("%d 烬" % int(info.get("ember", 0))) if is_zh else ("%d EMB" % int(info.get("ember", 0)))
		else:
			right_txt = "空槽位" if is_zh else "EMPTY"
		_draw_outlined_text(title, Vector2(rect.position.x + 16.0, rect.position.y + 30.0), 21,
			Color(0.93, 0.97, 1.0, alpha), alpha, use_font, track)
		var rw := _measure_font_width(right_txt, 17, use_font, track)
		_draw_outlined_text(right_txt, Vector2(rect.end.x - rw - 16.0, rect.position.y + 30.0), 17,
			Color(0.92, 0.78, 0.46, alpha) if exists else Color(0.55, 0.63, 0.72, alpha), alpha, use_font, track)
		var sub := ""
		if has_crash:
			sub = ("Lv.%d · 房间 %d/%d · %d 烬" % [int(info.get("crash_level", 1)), int(info.get("crash_cleared", 0)), int(info.get("crash_total_rooms", 0)), int(info.get("ember", 0))]) if is_zh \
				else ("Lv.%d · RM %d/%d · %d EMB" % [int(info.get("crash_level", 1)), int(info.get("crash_cleared", 0)), int(info.get("crash_total_rooms", 0)), int(info.get("ember", 0))])
		elif exists:
			sub = ("最深 %d 层 · 通关 %d · 斩杀 %d" % [int(info.get("best_floor", 0)), int(info.get("wins", 0)), int(info.get("kills", 0))]) if is_zh \
				else ("FL %d · WINS %d · KILLS %d" % [int(info.get("best_floor", 0)), int(info.get("wins", 0)), int(info.get("kills", 0))])
		else:
			sub = ("轻触创建全新存档" if is_new else "无存档数据") if is_zh else ("TAP TO CREATE" if is_new else "NO DATA")
		_draw_outlined_text(sub, Vector2(rect.position.x + 16.0, rect.position.y + 54.0), 13,
			Color(0.68, 0.76, 0.85, alpha), alpha, use_font, 0.6)
	var r_back := Rect2(MOBILE_OPT_RECTS[3].position + Vector2(shift_x, 0.0), MOBILE_OPT_RECTS[3].size)
	var back_lbl := "返回主界面" if is_zh else "BACK"
	var bw := _measure_font_width(back_lbl, 23, use_font, track)
	_draw_outlined_text(back_lbl, Vector2(r_back.get_center().x - bw * 0.5, r_back.get_center().y + 8.0), 23,
		Color(0.94, 0.98, 1.0, alpha), alpha, use_font, track)

func _draw_crash_prompt() -> void:
	var is_zh := pc_language == "zh"
	_overlay()
	_panel(Rect2(276, 196, 408, 212), GOLD)
	_center("检测到中断对局" if is_zh else "INTERRUPTED RUN FOUND", Vector2(480, 240), 26, GOLD)
	var c_floor := int(crash_prompt_info.get("crash_floor", 1))
	var c_lv := int(crash_prompt_info.get("crash_level", 1))
	var c_clr := int(crash_prompt_info.get("crash_cleared", 0))
	var c_tot := int(crash_prompt_info.get("crash_total_rooms", 0))
	var line1 := ("上次对局异常中断 · 第 %d 层 · Lv.%d" % [c_floor, c_lv]) if is_zh \
		else ("Last run crashed · Floor %d · Lv.%d" % [c_floor, c_lv])
	var line2 := ("已清理房间 %d / %d，是否继续恢复进度？" % [c_clr, c_tot]) if is_zh \
		else ("Rooms cleared %d / %d. Resume where you left off?" % [c_clr, c_tot])
	_center(line1, Vector2(480, 278), 16, TEXT)
	_center(line2, Vector2(480, 306), 14, MUTED)
	var sel_c := crash_prompt_index == 0
	var sel_a := crash_prompt_index == 1
	hud.draw_rect(CRASH_BTN_CONTINUE, Color(0.10, 0.17, 0.22, 0.95) if sel_c else Color(0.06, 0.08, 0.12, 0.92), true)
	hud.draw_rect(CRASH_BTN_CONTINUE, CYAN if sel_c else EDGE, false, 2.0 if sel_c else 1.0)
	_center("继续对局" if is_zh else "RESUME RUN", Vector2(CRASH_BTN_CONTINUE.get_center().x, CRASH_BTN_CONTINUE.position.y + 27), 16, CYAN if sel_c else TEXT)
	hud.draw_rect(CRASH_BTN_ABANDON, Color(0.20, 0.11, 0.12, 0.95) if sel_a else Color(0.06, 0.08, 0.12, 0.92), true)
	hud.draw_rect(CRASH_BTN_ABANDON, Color("#e4828b") if sel_a else EDGE, false, 2.0 if sel_a else 1.0)
	_center("放弃并进小镇" if is_zh else "ABANDON", Vector2(CRASH_BTN_ABANDON.get_center().x, CRASH_BTN_ABANDON.position.y + 27), 16, Color("#f0a0a6") if sel_a else TEXT)

func _draw_pc_options(shift_x: float, alpha: float) -> void:
	var cx := PC_LOGO_RECT.get_center().x + shift_x
	var is_zh := pc_language == "zh"
	var opt_font: Font = font if is_zh else pc_menu_font
	var opt_track := 1.0 if is_zh else 2.4
	var header := "设置" if is_zh else "OPTION"
	var header_size := 28 if is_zh else 32
	var hw := _measure_font_width(header, header_size, opt_font, opt_track)
	_draw_outlined_text(header, Vector2(cx - hw * 0.5, PC_OPTION_HEADER_Y), header_size,
		Color(0.93, 0.97, 1.0, alpha), alpha, opt_font, opt_track)

	hud.draw_line(Vector2(cx - 108, PC_OPTION_DIVIDER_Y), Vector2(cx + 108, PC_OPTION_DIVIDER_Y),
		Color(0.49, 0.59, 0.71, 0.55 * alpha), 1.0)
	var dia := Vector2(cx, PC_OPTION_DIVIDER_Y)
	hud.draw_colored_polygon(PackedVector2Array([
		dia + Vector2(0, -3), dia + Vector2(3, 0), dia + Vector2(0, 3), dia + Vector2(-3, 0)
	]), Color(0.82, 0.91, 1.0, alpha))

	var is_fs := DisplayServer.get_name() != "headless" \
		and DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	var vol_str := ("静音" if is_zh else "MUTE") if pc_volume_pct == 0 else "%d%%" % pc_volume_pct
	var rows := [
		["显示模式" if is_zh else "DISPLAY", ("全屏" if is_fs else "窗口") if is_zh else ("FULLSCREEN" if is_fs else "WINDOWED")],
		["画面比例" if is_zh else "ASPECT", _aspect_label(pc_aspect_mode, is_zh)],
		["主音量" if is_zh else "VOLUME", vol_str],
		["角色画面" if is_zh else "CHARACTER", ("3D 动作" if battlefield.armed_motion_enabled else "经典 2D") if is_zh else ("3D ARMED" if battlefield.armed_motion_enabled else "CLASSIC 2D")],
		["语言" if is_zh else "LANGUAGE", "简体中文" if is_zh else "ENGLISH"],
		["复古屏幕" if is_zh else "CRT SCREEN", ("开" if pc_crt else "关") if is_zh else ("ON" if pc_crt else "OFF")],
		["返回" if is_zh else "BACK", ""],
	]
	var key_size := 17
	var val_size := 16
	var back_size := 19
	for i in rows.size():
		var rect: Rect2 = PC_OPTION_RECTS[i]
		var sel := i == pc_option_index
		var ty := rect.position.y + 25.0
		if i == rows.size() - 1:
			var back_lbl: String = rows[i][0]
			var back_w := _measure_font_width(back_lbl, back_size, opt_font, opt_track)
			var bx := cx - back_w * 0.5
			var bcol := Color(0.93, 0.97, 1.0, alpha) if sel else Color(0.56, 0.64, 0.72, alpha)
			_draw_outlined_text(back_lbl, Vector2(bx, ty), back_size, bcol, alpha, opt_font, opt_track)
			if sel:
				_draw_pc_diamond(Vector2(bx - 15.0, ty - 6.0), alpha)
				_draw_pc_diamond(Vector2(bx + back_w + 15.0, ty - 6.0), alpha)
		else:
			var lx := rect.position.x + 14.0 + shift_x
			var rx := rect.end.x - 10.0 + shift_x
			var kcol := Color(0.93, 0.97, 1.0, alpha) if sel else Color(0.56, 0.64, 0.72, alpha)
			var vcol := Color(0.82, 0.92, 1.0, alpha) if sel else Color(0.45, 0.55, 0.66, alpha)
			if sel:
				_draw_pc_diamond(Vector2(lx - 13.0, ty - 6.0), alpha)
			_draw_outlined_text(rows[i][0], Vector2(lx, ty), key_size, kcol, alpha, opt_font, opt_track)
			var val: String = rows[i][1]
			var vw := _measure_font_width(val, val_size, opt_font, opt_track)
			_draw_outlined_text(val, Vector2(rx - vw, ty), val_size, vcol, alpha, opt_font, opt_track)

	var hint := "A / D 调整   ·   ESC 返回" if is_zh else "A / D  ADJUST   ·   ESC  BACK"
	var hint_size := 12 if is_zh else 11
	var hint_w := _measure_font_width(hint, hint_size, opt_font, opt_track)
	var hint_y: float = PC_OPTION_RECTS[PC_OPTION_RECTS.size() - 1].position.y + 64.0
	_draw_outlined_text(hint, Vector2(cx - hint_w * 0.5, hint_y), hint_size,
		Color(0.46, 0.55, 0.66, 0.85 * alpha), alpha, opt_font, opt_track)

func _draw_pc_diamond(c: Vector2, alpha: float) -> void:
	hud.draw_colored_polygon(PackedVector2Array([
		c + Vector2(0, -4.5), c + Vector2(4.5, 0), c + Vector2(0, 4.5), c + Vector2(-4.5, 0)
	]), Color(0.024, 0.035, 0.063, alpha))
	hud.draw_colored_polygon(PackedVector2Array([
		c + Vector2(0, -3.2), c + Vector2(3.2, 0), c + Vector2(0, 3.2), c + Vector2(-3.2, 0)
	]), Color(0.816, 0.220, 0.361, alpha))

func _measure_pc_menu_width(text: String, size: int) -> float:
	return _measure_font_width(text, size, pc_menu_font, 2.4)

func _draw_pc_menu_text(text: String, pos: Vector2, size: int, color: Color, alpha := 1.0) -> void:
	_draw_outlined_text(text, pos, size, color, alpha, pc_menu_font, 2.4)

func _measure_font_width(text: String, size: int, f: Font, tracking: float) -> float:
	var total := 0.0
	for i in text.length():
		total += f.get_string_size(text.substr(i, 1), HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		if i < text.length() - 1:
			total += tracking
	return total

func _draw_outlined_text(text: String, pos: Vector2, size: int, color: Color, alpha: float,
		f: Font, tracking: float) -> void:
	var x := pos.x
	var outline := Color(0.024, 0.035, 0.063, 0.95 * alpha)
	for i in text.length():
		var ch := text.substr(i, 1)
		for offset in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1), Vector2(0, 1.5)]:
			hud.draw_string(f, Vector2(x, pos.y) + offset, ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size, outline)
		hud.draw_string(f, Vector2(x, pos.y), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)
		x += f.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x + tracking

func _draw_event() -> void:
	if run.event_index < 0:
		return
	var ev: Dictionary = Data.event(run.event_index)
	_overlay()
	_panel(Rect2(120, 118, 720, 348))
	_center("奇遇", Vector2(480, 154), 17, CYAN)
	_center(ev.title, Vector2(480, 204), 32, TEXT)
	_center(ev.desc, Vector2(480, 250), 18, MUTED)
	for i in 2:
		var opt: Dictionary = ev.opts[i]
		var rect: Rect2 = EVENT_RECTS[i]
		var selected := i == run.event_pick
		_panel(rect, CYAN if selected else EDGE)
		_center(("A · " if i == 0 else "B · ") + str(opt.text),
			Vector2(rect.get_center().x, rect.position.y + 46), 22, TEXT)
		_center(str(opt.fx), Vector2(rect.get_center().x, rect.position.y + 78), 16, GOLD if selected else MUTED)
	if touch != null:
		_center("轻触一项作出抉择", Vector2(480, 448), 15, MUTED)
	else:
		_center("A / D 选择  ·  J 确认  ·  或直接点击", Vector2(480, 448), 15, MUTED)

func _draw_meta() -> void:
	hud.draw_rect(Rect2(Vector2.ZERO, SIZE), Color("#12101a"))
	_center("血脉传承", Vector2(480, 48), 34, TEXT)
	_center("余烬 %d" % run.meta.ember, Vector2(480, 80), 20, GOLD)
	_center("通关 %d 次  ·  最深第 %d 层  ·  累计斩杀 %d" % [
		int(run.meta.stats.get("wins", 0)), int(run.meta.stats.get("best_floor", 0)),
		int(run.meta.stats.get("kills", 0))], Vector2(480, 102), 14, MUTED)
	var nodes := Data.meta_nodes()
	for i in nodes.size():
		var def: Dictionary = nodes[i]
		var rect: Rect2 = META_CARDS[i]
		var lv: int = run.meta.level_of(def.id)
		var max_lv: int = def.costs.size()
		var owned := lv > 0
		var affordable: bool = run.meta.can_buy(def.id)
		var accent: Color = Color("#e8c06a") if int(def.branch) == 1 \
			else (Color("#d1605c") if int(def.branch) == 2 else CYAN)
		var edge: Color = GOLD if affordable else (accent if owned else EDGE)
		_panel(rect, edge)
		_label(str(def.name), rect.position + Vector2(14, 24), 18,
			TEXT if owned or affordable else MUTED)
		_label("Lv.%d/%d" % [lv, max_lv], rect.position + Vector2(112, 23), 13,
			accent if owned or affordable else MUTED.darkened(0.35))
		_label(str(def.desc), rect.position + Vector2(14, 45), 13,
			MUTED if owned else (TEXT.darkened(0.12) if affordable else MUTED.darkened(0.35)))
		var status := ""
		var status_color := MUTED
		if bool(def.get("disabled", false)):
			status = "暂时下放"
			status_color = Color("#776c88")
		elif lv >= max_lv:
			status = "已满"
			status_color = accent
		elif not run.meta.req_ok(def):
			status = "需 " + str(def.req)
			status_color = Color("#776c88")
		else:
			status = "余烬 %d" % int(def.costs[lv])
			status_color = GOLD if affordable else Color("#a8646c")
		var text_w := font.get_string_size(status, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
		_label(status, rect.position + Vector2(rect.size.x - text_w - 14, 31), 15, status_color)
	if not meta_msg.is_empty():
		_center(meta_msg, Vector2(480, 486), 16, Color("#e4828b") if meta_msg.contains("不足") else GOLD)
	else:
		_center("点击节点消耗余烬解锁  ·  局外只解锁机制，选了对应血脉才生效", Vector2(480, 486), 14, MUTED)
	_panel(META_BACK, CYAN)
	_center("返回 (T / Esc)" if touch == null else "轻触返回", Vector2(480, META_BACK.position.y + 24), 17, CYAN)

func _meta_click(pos: Vector2) -> void:
	if META_BACK.has_point(pos):
		run.mode = Run.Mode.TITLE
		meta_msg = ""
		meta_msg_time = 0.0
		return
	var nodes := Data.meta_nodes()
	for i in nodes.size():
		if not META_CARDS[i].has_point(pos):
			continue
		var def: Dictionary = nodes[i]
		if bool(def.get("disabled", false)):
			meta_msg = "%s 暂时下放，无法解锁" % def.name
			meta_msg_time = 2.2
		elif run.meta.buy(def.id):
			meta_msg = "%s 已解锁至 Lv.%d" % [def.name, run.meta.level_of(def.id)]
			meta_msg_time = 2.4
		elif not run.meta.req_ok(def):
			meta_msg = "需要先解锁前置节点 %s" % def.req
			meta_msg_time = 2.2
		elif run.meta.level_of(def.id) >= def.costs.size():
			meta_msg = "%s 已满级" % def.name
			meta_msg_time = 2.0
		else:
			meta_msg = "余烬不足，还差 %d" % maxi(0, run.meta.next_cost(def.id) - run.meta.ember)
			meta_msg_time = 2.0
		return

func _draw_rewards() -> void:
	_overlay()
	_center("二选一", Vector2(480, 155), 32, TEXT)
	if touch != null:
		_center("点击卡片即可领取", Vector2(480, 187), 16, MUTED)
	else:
		_center("A / D 选择  ·  J 确认  ·  也可直接点击卡片", Vector2(480, 187), 16, MUTED)
	for i in run.offers.size():
		var item: int = run.offers[i]
		var rect: Rect2 = CARD_RECTS[i]
		var center := rect.get_center()
		var selected := i == run.selected
		_panel(rect, CYAN if selected else EDGE)
		if Data.has_item_art(item):
			_draw_atlas_icon(Data.item_art_cell(item), Vector2(center.x, 283), 65)
		else:
			hud.draw_circle(Vector2(center.x, 283), 26, EDGE)
			_center(Data.item(item).name.substr(0, 1), Vector2(center.x, 291), 25, CYAN)
		_center(Data.item(item).name, Vector2(center.x, 354), 26, TEXT)
		_center(Data.item(item).effect, Vector2(center.x, 389), 17, CYAN if selected else MUTED)

const BRANCH_CARDS := [
	{"name": "龙族血脉", "line1": "暂时下放中", "line2": "龙息与剑气体系已下架",
		"line3": "待后续版本回归", "color": Color("#e8c06a")},
	{"name": "魔族后裔", "line1": "SP 化魔 · 血怒 30 秒", "line2": "攻速 +50% · 击中回血",
		"line3": "十五级起闪避更远", "color": Color("#d1605c")}]

func _draw_branch() -> void:
	_overlay()
	_center("血脉觉醒", Vector2(480, 132), 32, TEXT)
	_center("选择一条走到二十级的路，选完不可更改", Vector2(480, 168), 17, MUTED)
	for i in 2:
		var card: Dictionary = BRANCH_CARDS[i]
		var rect: Rect2 = CARD_RECTS[i]
		var center := rect.get_center()
		var selected := i == run.branch_pick
		var accent: Color = card.color
		_panel(rect, accent if selected else EDGE)
		hud.draw_circle(Vector2(center.x, 272), 30, Color(accent.r, accent.g, accent.b, 0.22))
		hud.draw_arc(Vector2(center.x, 272), 30, 0.0, TAU, 32, accent, 2.0, true)
		_center(card.name.substr(0, 1), Vector2(center.x, 283), 30, accent)
		_center(card.name, Vector2(center.x, 330), 28, accent if selected else TEXT)
		_center(card.line1, Vector2(center.x, 362), 16, MUTED)
		_center(card.line2, Vector2(center.x, 385), 16, MUTED)
		_center(card.line3, Vector2(center.x, 407), 15, Color(accent.r, accent.g, accent.b, 0.75))

func _draw_results() -> void:
	_overlay()
	_panel(Rect2(312, 161, 336, 283))
	_center("通关" if run.mode == Run.Mode.WIN else "刀折", Vector2(480, 230), 42, GOLD)
	_center("%s 第 %d 层  ·  斩杀 %d  ·  Lv.%d" % [Data.theme_name(run.dungeon.theme), run.dungeon.depth + 1, run.kills, run.player.level],
		Vector2(480, 293), 18, TEXT)
	var seconds := int(run.time)
	_center("用时 %02d:%02d" % [floori(seconds / 60.0), seconds % 60], Vector2(480, 334), 18, MUTED)
	if run.ember_kept > 0:
		_center("余烬 +%d  ·  现有 %d" % [run.ember_kept, run.meta.ember], Vector2(480, 362), 16, GOLD)
	if run.cards_kept > 0:
		_center("带回大卡牌 %d 张" % run.cards_kept, Vector2(480, 386), 16, GOLD)
	if touch != null:
		_center("轻触返回小镇", Vector2(480, 420), 21, CYAN)
	else:
		_center("按 R / J 返回小镇", Vector2(480, 420), 21, CYAN)

func _draw_pause() -> void:
	_overlay()
	if layout_editing:
		_draw_layout_editor()
		return
	_panel(PAUSE_PANEL)
	if pause_confirm_action != "":
		var to_city := pause_confirm_action == "city"
		var accent := GOLD if to_city else Color("#f0a0a6")
		_center("确认返回蔓芭小镇" if to_city else "确认结束游戏", Vector2(480, 198), 30, accent)
		_center("中途结束无法保留本局获取的奖励", Vector2(480, 250), 17, Color("#f0a0a6"))
		var has_progress: bool = run.ember_gained > 0 or run.player.level > 1 or not run.player.inventory.is_empty()
		var sub := "当前余烬 %d · Lv.%d · 道具 %d 件 将全部放弃" % [run.ember_gained, run.player.level, run.player.inventory.size()] \
			if has_progress else "离开后本次冒险进度将直接放弃"
		_center(sub, Vector2(480, 298), 14, MUTED)
		_panel(PAUSE_CONFIRM_OK, accent)
		var ok_label := ("确认返回" if to_city else "确认结束") if touch != null \
			else ("确认返回 (J)" if to_city else "确认结束 (J)")
		_center(ok_label, Vector2(PAUSE_CONFIRM_OK.get_center().x, PAUSE_CONFIRM_OK.position.y + 27), 18, accent)
		_panel(PAUSE_CONFIRM_CANCEL, EDGE)
		_center("取消" if touch != null else "取消 (Esc)",
			Vector2(PAUSE_CONFIRM_CANCEL.get_center().x, PAUSE_CONFIRM_CANCEL.position.y + 27), 18, TEXT)
		return
	_center("暂停", Vector2(480, 194), 36, TEXT)
	_center("轻触面板外继续" if touch != null else "按 P / Esc 继续  ·  Tab 角色主界面", Vector2(480, 230), 15, CYAN)
	_panel(PAUSE_CITY_BUTTON, GOLD)
	_center("返回小镇" if touch != null else "返回小镇（按 T）",
		Vector2(480, PAUSE_CITY_BUTTON.position.y + 27), 19, GOLD)
	_panel(PAUSE_END_BUTTON, Color("#e4828b"))
	_center("结束游戏" if touch != null else "结束游戏（按 R）",
		Vector2(480, PAUSE_END_BUTTON.position.y + 27), 19, Color("#f0a0a6"))
	_panel(PAUSE_LAYOUT_BUTTON, CYAN)
	_center("按键布局", Vector2(480, PAUSE_LAYOUT_BUTTON.position.y + 27), 19, CYAN)
	_center("提示：中途结束无法保留本局获取的奖励", Vector2(480, 436), 14, Color("#f0a0a6"))
	_center("可拖动%s按钮，调整到顺手的位置" % ("手机端" if touch != null else "电脑端"), Vector2(480, 460), 13, MUTED)

func _overlay() -> void:
	hud.draw_rect(Rect2(Vector2.ZERO, SIZE), Color(0.03, 0.02, 0.05, 0.82))

func _panel(rect: Rect2, outline := EDGE) -> void:
	hud.draw_rect(rect, INK)
	hud.draw_rect(rect, outline, false, 1)

func _draw_atlas_icon(cell: Vector2i, center: Vector2, size: float) -> void:
	hud.draw_texture_rect_region(Battlefield.ATLAS,
		Rect2(center - Vector2.ONE * size * 0.5, Vector2.ONE * size),
		Rect2(Vector2(cell) * 64, Vector2.ONE * 64))

func _label(label: String, position: Vector2, size: int, color: Color) -> void:
	hud.draw_string(font, position, label, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)

## after：小镇可用之后要做的事（有过渡时小镇是分几帧搭出来的）
func _enter_city(tab: int, after := Callable()) -> void:
	if city == null and transition != null:
		_load_city(tab, after)
		return
	if city == null:
		_add_city(false)
	_show_city(tab)
	if after.is_valid():
		after.call()


func _load_city(tab: int, after: Callable) -> void:
	loading = true
	ResourceLoader.load_threaded_request(CITY_SCENE)      # 淡入的同时在后台读资源
	await transition.cover()
	transition.spin(true)
	while ResourceLoader.load_threaded_get_status(CITY_SCENE) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		await get_tree().process_frame
	var scene: PackedScene = ResourceLoader.load_threaded_get(CITY_SCENE)
	battlefield.visible = false
	battlefield.drop_cavern()
	pc_title_art.visible = false
	_add_city(true, scene)
	if not city.is_built:
		await city.built
	_show_city(tab)
	if after.is_valid():
		after.call()
	hud.queue_redraw()
	for i in 4:                                           # 首次画到画面上的长帧留在黑场里
		await get_tree().process_frame
	await transition.reveal()
	loading = false


func _add_city(staged: bool, scene: PackedScene = null) -> void:
	battlefield.drop_cavern()
	city = (scene if scene != null else load(CITY_SCENE) as PackedScene).instantiate()
	city.set(&"ui_font", font)
	city.set(&"staged", staged)
	city.point_activated.connect(_on_city_point)
	city.panel_requested.connect(_on_city_panel)
	add_child(city)


func _show_city(tab: int) -> void:
	battlefield.visible = false
	pc_hub.city_mode = true
	pc_hub.touch_mode = touch != null
	if touch != null:
		city.prompt_key = ""
	pc_hub.visible = false
	hub_in_run = false
	if tab > 0:
		city.focus_tab(tab)
		pc_hub.open(false, tab)


func _exit_city() -> void:
	if city != null:
		city.queue_free()
		city = null
		battlefield.cavern_hold = Engine.get_process_frames() + 1
	pc_hub.city_mode = false
	battlefield.visible = true


func _save_hub_return_state() -> void:
	if city == null:
		return
	_hub_return_pos = city.player.position
	_hub_return_facing = str(city.facing)
	_hub_return_valid = true


func _clear_hub_return_state() -> void:
	_hub_return_valid = false
	_hub_return_pos = Vector3.ZERO
	_hub_return_facing = "front"


func _return_to_city() -> void:
	pc_hub.visible = false
	hub_in_run = false
	run.ui_confirm_latch = false
	combat_feedback.clear()
	run.mode = Run.Mode.META
	_enter_city(0, func() -> void:
		if _hub_return_valid:
			city.restore_pose(_hub_return_pos, _hub_return_facing)
		city.set_return_guard(0.25))


## 主城交互点：回廊之门直接开局，其余推近并打开对应页签
func _on_city_point(id: String, tab: int) -> void:
	if tab < 0:
		_depart(func() -> void:
			_save_hub_return_state()
			_exit_city()
			hub_in_run = false
			run.start(randi()))
		return
	city.focus_point(id)
	pc_hub.open(false, tab)
	pc_hub.visible = true


## 主城里没有对应建筑的功能（传承、招式、副本、卡牌），主角留在原地打开
func _on_city_panel(tab: int) -> void:
	city.focus_tab(maxi(tab, 0))
	pc_hub.open(false, tab)
	pc_hub.visible = true


func _on_hub_tab_selected(idx: int) -> void:
	if city != null and city.focused != "":
		city.focus_tab(idx)


## 从小镇出发：有过渡时先淡到黑场，再执行切换，然后淡回
func _depart(go: Callable) -> void:
	if transition == null:
		go.call()
		return
	loading = true
	if city != null:
		city.input_enabled = false
	await transition.cover()
	go.call()
	loading = false
	await transition.reveal()


func _on_hub_start_run() -> void:
	_depart(func() -> void:
		_save_hub_return_state()
		_exit_city()
		hub_in_run = false
		pc_hub.visible = false
		run.start(randi())
		run.ui_confirm_latch = true)

func _on_hub_start_region(theme_idx: int) -> void:
	_depart(func() -> void:
		_save_hub_return_state()
		_exit_city()
		hub_in_run = false
		pc_hub.visible = false
		run.start(randi(), theme_idx)
		run.ui_confirm_latch = true)

func _on_hub_close() -> void:
	pc_hub.visible = false
	if city != null and not hub_in_run:
		city.close_focus()
		return
	run.mode = Run.Mode.PLAY if hub_in_run else Run.Mode.TITLE
	hub_in_run = false

func _forfeit_active_run(to_city: bool) -> void:
	pc_hub.visible = false
	hub_in_run = false
	run.ui_confirm_latch = false
	combat_feedback.clear()
	run.quit_active_run(false)
	if to_city:
		_return_to_city()


func _on_hub_return_city() -> void:
	pc_hub.visible = false
	hub_in_run = false
	run.mode = Run.Mode.PAUSE
	pause_confirm_action = "city"


func _on_hub_end_run() -> void:
	pc_hub.visible = false
	hub_in_run = false
	run.mode = Run.Mode.PAUSE
	pause_confirm_action = "title"

func _center(label: String, position: Vector2, size: int, color: Color) -> void:
	_label(label, position - Vector2(font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x * 0.5, 0),
		size, color)
