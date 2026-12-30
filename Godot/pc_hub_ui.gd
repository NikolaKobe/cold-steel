extends Node2D
## PC 主界面（参考战神装备/角色面板布局，适配《冷刃回廊》像素风与真实数据表）

signal start_run_requested
signal start_region_requested(theme_idx: int)
signal close_requested
signal return_city_requested
signal end_run_requested
signal tab_selected(idx: int)   ## 页签切换（城中模式下 Main 据此把镜头移到对应交互点）

const Run = preload("res://run.gd")
const Data = preload("res://data_registry.gd")
const Dungeon = preload("res://dungeon.gd")
const SoulCards = preload("res://soul_cards.gd")
const CardArt = preload("res://card_art.gd")

const ATLAS: Texture2D = preload("res://tilemap/RPG_Fantasy_Starter_Pack.png")
const TEX_BG: Texture2D = preload("res://assets/hub_bg_pc.png")
const TEX_HERO_IDLE: Texture2D = preload("res://assets/hub_idle/hub_idle_sheet.png")
const HERO_IDLE_META := "res://assets/hub_idle/hub_idle.json"  ## 帧数/帧率/帧尺寸/脚底位置（art/frost/pack.py 生成）
const TEX_AVATAR: Texture2D = preload("res://assets/hub_hero_avatar.png")

const SIZE := Vector2(960.0, 600.0)

# 调色板：深曜石炭黑 + 做旧羊皮银 + 暖铜金 + 冷刃青 + 魔渊绯红
const C_INK := Color("#07080d")
const C_PANEL := Color(0.055, 0.058, 0.078, 0.90)
const C_CARD := Color(0.088, 0.074, 0.068, 0.90)
const C_CARD_INNER := Color("#5b4d3f")
const C_EDGE := Color("#3d4252")
const C_EDGE_BRIGHT := Color("#8d96ab")
const C_TEXT := Color("#efeae0")
const C_MUTED := Color("#9c95a6")
const C_DIM := Color("#636070")
const C_GOLD := Color("#e4be73")
const C_CYAN := Color("#8ee3ea")
const C_DRAGON := Color("#edc167")
const C_DEMON := Color("#d9595b")
const C_HP := Color("#62b878")
const C_SHEEN_HI := Color("#e7e2d5")
const C_SHEEN_MID := Color("#9a978f")
const C_SHEEN_DARK := Color("#16141a")

const TABS := ["兵刃", "传承", "招式", "地图", "目标", "典籍", "卡牌"]
const CARD_TAB := 6
const TAB_BAR_Y := 554.0
const HERO_SCALE := 1.0       ## 角色像素放大倍数（整数，保证像素块大小一致）
const HERO_FEET_Y := 538.0    ## 角色脚底在主界面上的 y（与旧立绘脚底一致）
const HERO_CX := 700.0        ## 角色中线 x：原生像素版发髻较高，左移避开右上角“凡刃·未觉醒”牌子
const TAB_BAR_H := 46.0
const TAB_Q_RECT := Rect2(16, 562, 34, 28)
const TAB_E_RECT := Rect2(910, 562, 34, 28)

const TOP_LEFT_RECT := Rect2(16, 10, 250, 78)
const TOP_RIGHT_RECT := Rect2(572, 12, 372, 32)
const CREST_HEADER_RECT := Rect2(56, 94, 210, 98)
const LIST_AREA_RECT := Rect2(56, 198, 210, 336)
const DETAIL_CARD_RECT := Rect2(276, 46, 276, 488)
const STAGE_RECT := Rect2(558, 46, 392, 476)
const CTA_BUTTON_RECT := Rect2(292, 486, 244, 34)
const ACTION_PRIMARY_RECT := Rect2(566, 524, 134, 24)
const ACTION_SECONDARY_RECT := Rect2(708, 524, 118, 24)
const ACTION_TERTIARY_RECT := Rect2(834, 524, 110, 24)
const ACTION_RUN_PRIMARY_RECT := Rect2(566, 524, 96, 24)
const ACTION_RUN_CITY_RECT := Rect2(668, 524, 88, 24)
const ACTION_RUN_END_RECT := Rect2(762, 524, 88, 24)
const ACTION_RUN_BACK_RECT := Rect2(856, 524, 88, 24)

const LIST_ROW_H := 38.0
const LIST_ROW_GAP := 3.0
const VISIBLE_ROWS := 8
const SUB_BTN_SIZE := 30.0
const SUB_BTN_GAP := 8.0

const BLOODLINE_NAMES := ["凡刃 · 未觉醒", "龙族血脉", "魔族后裔"]
const MOVE_LORE := [
	"右手正握霜月，自体侧斜撩而上，起手藏锋、落点极快。",
	"回身横抹身前，刃锋扫过一大片扇面，衔接月斩的收势。",
	"沉身举刀过顶再重重下劈，刀落时破空剑气顺势斩出。",
]
const MOVE_DESC := [
	"标准三连第一段（14 帧 / 0.47s）：f07 斜撩命中，扇面偏向身前左侧，带小幅踏前。",
	"标准三连第二段（17 帧 / 0.57s）：f07–f08 贴身横抹，扇面偏向身前右侧，压制正面。",
	"标准三连第三段（61 帧 / 2.03s）：f19 大劈命中并放出剑气，收招保留完整低伏定格再起身。",
]
const DEMON_MOVE_LORE := [
	"举刀过顶蓄势后重斩而下，刃势沉猛，落点带起一圈尘。",
	"腰身回转带动太刀横扫身前，宽大扇面荡开贴身敌群。",
	"沉身后发直线突刺，刀锋贯穿前方，前踏距离为四连最远。",
	"借突刺收势屈身跃起，接上挑与坠月下砸；刀身落地前收住，不插地。",
]
const DEMON_MOVE_DESC := [
	"魔族重击四连第一段（23 帧 / 0.73s）：Heavy_A 重斩，f13–f16 落刀命中，小幅前踏。",
	"魔族重击四连第二段（16 帧 / 0.50s）：Heavy_B 横扫，f05–f09 刃锋扫过前方大扇面。",
	"魔族重击四连第三段（22 帧 / 0.70s）：Heavy_C 突刺，f11–f16 直线刺出，长距前踏。",
	"魔族重击四连第四段（57 帧 / 1.87s）：Heavy_D 跃起下砸，含 0.23s 衔接过渡，f29–f33 落地重砸并收招。",
]

var run: Variant = null
var font: Font = null
var accent_font: Font = null
var in_run := false
var touch_mode := false  ## 手机：提示文字去掉按键名
var city_mode := false   ## P6：叠在 3D 主城上，不画静态背景和右侧立绘舞台（舞台区露出推近的城景）

var tab_index := 0
var sub_index := 0
var list_index := 0
var scroll_offset := 0
var preview_branch := 0 # 0=凡刃, 1=龙族, 2=魔族 (仅局外预览使用)

var notice_text := ""
var notice_color := C_GOLD
var notice_timer := 0.0
var anim_time := 0.0
var hero_frames := 1                  ## 角色待机序列帧（Blender 骨骼动画逐帧像素化），在 _draw_hero_stage 里 1× 绘制
var hero_fps := 12.0
var hero_frame_size := Vector2.ONE
var hero_feet_y := 0.0
var _hero_regions: Array[Rect2] = []
var _last_mouse := Vector2(-1.0, -1.0)
var _particles: Array[Dictionary] = []


func setup(p_run: Variant, p_font: Font, p_accent_font: Font) -> void:
	run = p_run
	font = p_font
	accent_font = p_accent_font
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_init_particles()
	var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(HERO_IDLE_META))
	hero_frames = int(meta.frames)
	hero_fps = float(meta.fps)
	hero_frame_size = Vector2(float(meta.frame_size[0]), float(meta.frame_size[1]))
	hero_feet_y = float(meta.feet[1])
	var columns := int(meta.get("columns", hero_frames))
	_hero_regions.clear()
	for i in hero_frames:
		var cell := Vector2(i % columns, floorf(float(i) / columns))
		_hero_regions.append(Rect2(cell * hero_frame_size, hero_frame_size))


func open(p_in_run: bool, initial_tab := -1) -> void:
	in_run = p_in_run
	notice_text = ""
	notice_timer = 0.0
	if initial_tab >= 0 and initial_tab < TABS.size():
		tab_index = initial_tab
	if in_run and run != null:
		preview_branch = clampi(int(run.player.branch), 0, 2)
		if tab_index == 3:
			sub_index = 0
	else:
		if tab_index == 3 and sub_index == 0:
			sub_index = 1
	if tab_index == CARD_TAB:                 # 局内少一页，沿用上次的序号会停在别的页
		sub_index = 0
	_clamp_sub_and_list()
	queue_redraw()


func _init_particles() -> void:
	_particles.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261218
	for i in 26:
		_particles.append({
			"x": rng.randf_range(565.0, 945.0),
			"y": rng.randf_range(60.0, 520.0),
			"vy": rng.randf_range(12.0, 32.0),
			"vx": rng.randf_range(-6.0, 6.0),
			"size": 2.0 if i % 3 != 0 else 3.0,
			"phase": rng.randf_range(0.0, TAU),
		})


func _process(dt: float) -> void:
	if not visible:
		return
	anim_time += dt
	if notice_timer > 0.0:
		notice_timer = maxf(0.0, notice_timer - dt)
		if notice_timer <= 0.0:
			notice_text = ""
	for p: Dictionary in _particles:
		p.y -= float(p.vy) * dt
		p.x += sin(anim_time * 1.4 + float(p.phase)) * 6.0 * dt + float(p.vx) * dt * 0.25
		if float(p.y) < 52.0:
			p.y = 524.0
			p.x = 570.0 + fmod(float(p.x) - 570.0 + 370.0, 370.0)
	queue_redraw()


## 局外这一页是选副本，局内是当前地牢的地图
func _tab_name(i: int) -> String:
	return "副本" if i == 3 and not in_run else TABS[i]


func handle_wheel(dir: int) -> void:
	if not visible:
		return
	var items := _current_items()
	if items.is_empty():
		return
	list_index = clampi(list_index + dir, 0, items.size() - 1)
	_sync_scroll(items.size())
	queue_redraw()


func handle_input(mouse_pos: Vector2, confirm: bool, pause: bool) -> void:
	if not visible or run == null:
		return
	var clicked := confirm and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	var key_confirm := (confirm and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)) \
		or Input.is_action_just_pressed(&"ui_accept")

	# 退出 / 返回
	if pause or Input.is_action_just_pressed(&"hub") or (not in_run and Input.is_action_just_pressed(&"meta")):
		close_requested.emit()
		return
	# 快捷键：F 进入回廊（局外），T 返回主城 / R 结束游戏（局内，都会弹中途放弃奖励确认）
	if not in_run and _just_key(KEY_F):
		_start_run()
		return
	if in_run and Input.is_action_just_pressed(&"meta"):
		return_city_requested.emit()
		return
	if in_run and Input.is_action_just_pressed(&"restart"):
		end_run_requested.emit()
		return

	# Q / E 切换底部主导航页签
	if _just_key(KEY_Q):
		_select_tab(posmod(tab_index - 1, TABS.size()))
		return
	if _just_key(KEY_E):
		_select_tab(posmod(tab_index + 1, TABS.size()))
		return

	# A / D 或 左右 切换左侧子分类 / 血脉预览
	if Input.is_action_just_pressed(&"move_left"):
		_cycle_sub(-1)
		return
	if Input.is_action_just_pressed(&"move_right"):
		_cycle_sub(1)
		return

	# 1~4 直切子分类
	for k in 4:
		if _just_key(KEY_1 + k):
			if k < _sub_count():
				sub_index = k
				list_index = 0
				scroll_offset = 0
				queue_redraw()
			return

	# Z / C 切换人物血脉预览形态（局外）
	if not in_run:
		if _just_key(KEY_Z):
			preview_branch = posmod(preview_branch - 1, 3)
			queue_redraw()
			return
		if _just_key(KEY_C):
			preview_branch = posmod(preview_branch + 1, 3)
			queue_redraw()
			return

	# W / S 列表上下选择
	var items := _current_items()
	if not items.is_empty():
		if Input.is_action_just_pressed(&"move_up"):
			list_index = posmod(list_index - 1, items.size())
			_sync_scroll(items.size())
			queue_redraw()
			return
		if Input.is_action_just_pressed(&"move_down"):
			list_index = posmod(list_index + 1, items.size())
			_sync_scroll(items.size())
			queue_redraw()
			return

	# 鼠标悬停同步列表与页签高亮
	if mouse_pos != _last_mouse:
		_last_mouse = mouse_pos
		var hover_idx := _list_hit_index(mouse_pos, items.size())
		if hover_idx >= 0 and hover_idx != list_index:
			list_index = hover_idx
			queue_redraw()

	if key_confirm:
		_activate_current_item()
		return

	if not clicked:
		return
	_handle_click(mouse_pos, items)


## 触屏点击（项目关闭了触摸模拟鼠标，手机上由 Main 把轻触位置转过来）
func handle_tap(pos: Vector2) -> void:
	if not visible or run == null:
		return
	_handle_click(pos, _current_items())


func _handle_click(mouse_pos: Vector2, items: Array) -> void:
	# 底部页签点击
	if TAB_Q_RECT.has_point(mouse_pos):
		_select_tab(posmod(tab_index - 1, TABS.size()))
		return
	if TAB_E_RECT.has_point(mouse_pos):
		_select_tab(posmod(tab_index + 1, TABS.size()))
		return
	for i in TABS.size():
		if _tab_rect(i).has_point(mouse_pos):
			_select_tab(i)
			return

	# 左侧竖向子分类图标栏点击
	for i in _sub_count():
		if _sub_btn_rect(i).has_point(mouse_pos):
			sub_index = i
			list_index = 0
			scroll_offset = 0
			queue_redraw()
			return

	# 人物铭牌左右切换箭头（局外血脉预览）
	if not in_run:
		var left_arrow := Rect2(CREST_HEADER_RECT.position + Vector2(6, 6), Vector2(36, 24))
		var right_arrow := Rect2(Vector2(CREST_HEADER_RECT.end.x - 42, CREST_HEADER_RECT.position.y + 6), Vector2(36, 24))
		if left_arrow.has_point(mouse_pos):
			preview_branch = posmod(preview_branch - 1, 3)
			queue_redraw()
			return
		if right_arrow.has_point(mouse_pos):
			preview_branch = posmod(preview_branch + 1, 3)
			queue_redraw()
			return

	# 左侧列表点击
	var hit_row := _list_hit_index(mouse_pos, items.size())
	if hit_row >= 0:
		if hit_row == list_index:
			_activate_current_item()
		else:
			list_index = hit_row
			queue_redraw()
		return

	# 中央详情卡底部主操作按钮
	if CTA_BUTTON_RECT.has_point(mouse_pos) and _has_cta_action():
		_activate_current_item()
		return

	# 右下角操作栏点击
	if in_run:
		if ACTION_RUN_PRIMARY_RECT.has_point(mouse_pos):
			_activate_current_item()
			return
		if ACTION_RUN_CITY_RECT.has_point(mouse_pos):
			return_city_requested.emit()
			return
		if ACTION_RUN_END_RECT.has_point(mouse_pos):
			end_run_requested.emit()
			return
		if ACTION_RUN_BACK_RECT.has_point(mouse_pos):
			close_requested.emit()
			return
	else:
		if ACTION_PRIMARY_RECT.has_point(mouse_pos):
			_activate_current_item()
			return
		if ACTION_SECONDARY_RECT.has_point(mouse_pos):
			_start_run()
			return
		if ACTION_TERTIARY_RECT.has_point(mouse_pos):
			close_requested.emit()
			return


var _prev_keys := {}
func _just_key(keycode: Key) -> bool:
	var down := Input.is_key_pressed(keycode)
	var was := bool(_prev_keys.get(keycode, false))
	_prev_keys[keycode] = down
	return down and not was


func _select_tab(idx: int) -> void:
	tab_index = idx
	tab_selected.emit(idx)
	sub_index = 1 if (tab_index == 3 and not in_run) else 0
	list_index = 0
	scroll_offset = 0
	queue_redraw()


func _cycle_sub(delta: int) -> void:
	var count := _sub_count()
	if count <= 1:
		return
	sub_index = posmod(sub_index + delta, count)
	list_index = 0
	scroll_offset = 0
	queue_redraw()


func _clamp_sub_and_list() -> void:
	sub_index = clampi(sub_index, 0, maxi(0, _sub_count() - 1))
	var items := _current_items()
	if items.is_empty():
		list_index = 0
		scroll_offset = 0
	else:
		list_index = clampi(list_index, 0, items.size() - 1)
		_sync_scroll(items.size())


func _sync_scroll(total: int) -> void:
	if total <= VISIBLE_ROWS:
		scroll_offset = 0
		return
	if list_index < scroll_offset:
		scroll_offset = list_index
	elif list_index >= scroll_offset + VISIBLE_ROWS:
		scroll_offset = list_index - VISIBLE_ROWS + 1
	scroll_offset = clampi(scroll_offset, 0, maxi(0, total - VISIBLE_ROWS))


func _list_hit_index(pos: Vector2, total: int) -> int:
	if total <= 0:
		return -1
	var shown := mini(VISIBLE_ROWS, total - scroll_offset)
	for i in shown:
		if _list_row_rect(i).has_point(pos):
			return scroll_offset + i
	return -1


func _sub_count() -> int:
	match tab_index:
		0: return 3 # 太刀 / 血脉 / 行囊
		1: return 4 # 全部 / 龙族 / 魔族 / 通用
		2: return 2 # 四式 / 身法
		3: return 2 if in_run else 1 # 当前层 / 七界
		4: return 2 # 觉醒试炼 / 战绩
		5: return 3 # 异兽 / 奇珍 / 奇遇
		CARD_TAB: return 2 if in_run else 3 # 带着的大卡 / 养大卡（局外） / 小卡
	return 1


func _sub_labels() -> PackedStringArray:
	match tab_index:
		0: return PackedStringArray(["兵", "脉", "囊"])
		1: return PackedStringArray(["全", "龙", "魔", "通"])
		2: return PackedStringArray(["式", "法"])
		3: return PackedStringArray(["图", "界"]) if in_run else PackedStringArray(["界"])
		4: return PackedStringArray(["试", "录"])
		5: return PackedStringArray(["兽", "器", "遇"])
		CARD_TAB: return PackedStringArray(["带", "小"]) if in_run else PackedStringArray(["带", "养", "小"])
	return PackedStringArray(["全"])


func _has_live_player() -> bool:
	return in_run

func _display_branch() -> int:
	if _has_live_player() and run != null:
		return clampi(int(run.player.branch), 0, 2)
	return preview_branch


func _branch_accent(br: int) -> Color:
	match br:
		1: return C_DRAGON
		2: return C_DEMON
	return C_CYAN


## F：停在副本页就进选中的那个，在别的页进默认副本
func _start_run() -> void:
	var items := _current_items()
	if list_index >= 0 and list_index < items.size() and str(items[list_index].get("kind", "")) == "theme":
		start_region_requested.emit(int(items[list_index].theme_idx))
	else:
		start_run_requested.emit()


func _activate_current_item() -> void:
	var items := _current_items()
	if list_index < 0 or list_index >= items.size():
		return
	var entry: Dictionary = items[list_index]
	var kind := str(entry.get("kind", ""))
	if kind == "meta":
		if in_run:
			_flash_notice("战局中不可铭刻，请返回标题后调整传承", C_DEMON)
			return
		var def: Dictionary = entry.data
		if run.meta.buy(def.id):
			_flash_notice("「%s」已铭刻至 Lv.%d" % [def.name, run.meta.level_of(def.id)], C_GOLD)
		elif not run.meta.req_ok(def):
			_flash_notice("需先解锁前置节点「%s」" % Data.meta_node(def.req).name, C_DEMON)
		elif run.meta.level_of(def.id) >= def.costs.size():
			_flash_notice("「%s」已达最高重" % def.name, C_CYAN)
		else:
			_flash_notice("余烬不足，还差 %d" % maxi(0, run.meta.next_cost(def.id) - run.meta.ember), C_DEMON)
	elif kind == "bloodline_preview":
		var br := int(entry.get("branch", 0))
		if not in_run:
			preview_branch = br
			_flash_notice("已切换展示形态：%s" % BLOODLINE_NAMES[br], _branch_accent(br))
	elif kind == "start_prompt":
		if not in_run:
			start_run_requested.emit()
	elif kind == "theme":
		if in_run:
			_flash_notice("战局中不可切换副本，请先返回小镇", C_DEMON)
		else:
			start_region_requested.emit(int(entry.get("theme_idx", 0)))
	elif kind == "card_deck":
		var big: Dictionary = entry.big
		if run.meta.toggle_deck(big.uid):
			_flash_notice("「%s」%s" % [entry.title, "下一局带上" if big.uid in run.meta.deck else "已收起"], C_GOLD)
		elif run.meta.deck.size() >= Data.card_rules().big_slots:
			_flash_notice("最多带 %d 张大卡牌" % Data.card_rules().big_slots, C_DEMON)
		else:
			_flash_notice("同名大卡牌最多带 %d 张，先收起原来那张" % Data.card_rules().same_big, C_DEMON)
	elif kind == "card_level":
		var cost: int = run.meta.card_cost(entry.big.uid)
		if run.meta.upgrade_card(entry.big.uid):
			_flash_notice("「%s」升到 Lv.%d" % [entry.title, entry.big.level], C_GOLD)
		elif cost < 0:
			_flash_notice("「%s」已满级" % entry.title, C_CYAN)
		else:
			_flash_notice("余烬不足，还差 %d" % (cost - run.meta.ember), C_DEMON)


func _has_cta_action() -> bool:
	var items := _current_items()
	if list_index < 0 or list_index >= items.size():
		return false
	var kind := str(items[list_index].get("kind", ""))
	return kind == "meta" or (not in_run and kind in ["bloodline_preview", "start_prompt", "theme", "card_deck", "card_level"])


func _flash_notice(msg: String, col: Color) -> void:
	notice_text = msg
	notice_color = col
	notice_timer = 2.4
	queue_redraw()


# ==============================================================================
# 数据汇编：统一把各个页签的数据整理成结构化条目，驱动左侧列表与中央详情卡
# ==============================================================================
func _current_items() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if run == null:
		return out
	match tab_index:
		0: # 兵刃
			match sub_index:
				0:
					out.append({
						"kind": "weapon",
						"title": "霜月太刀",
						"badge": "本命",
						"accent": _branch_accent(_display_branch()),
						"tier": "太刀",
						"stats": [["基础伤害", "16 ~ 32"], ["斩击频率", "0.50s 起"], ["暴击倍率", "×1.85"]],
						"perk_title": "霜月流 · 四段连斩",
						"desc": "随等级提升依次解锁月斩、突刺、环斩与破空剑气；十级血脉觉醒后刀身与剑气随龙金或魔红重铸。",
						"footer": ["蓄力: 9 级解锁", "闪避: Shift / L"],
						"quote": "「刀锋不问来处，只记斩过之骨。」",
						"icon_cell": Vector2i(1, 2),
					})
					out.append({
						"kind": "weapon",
						"title": "剑意淬火",
						"badge": "10级蜕变",
						"accent": C_GOLD,
						"tier": "淬炼",
						"stats": [["龙脉路径", "金焰剑气"], ["魔裔路径", "血怒连斩"], ["传承加成", "局外生效"]],
						"perk_title": "脉纹染色 · 刀光共鸣",
						"desc": "局内龙息或魔息率先达到 60 点，十级时将自动觉醒对应血脉；若两者均未满 60，则亲手抉择。",
						"footer": ["判定阈值: 60", "上限: 100"],
						"quote": "「气行刀先，一念分龙魔。」",
						"icon_cell": Vector2i(2, 2),
					})
					out.append({
						"kind": "start_prompt",
						"title": "携刃入廊",
						"badge": "出阵" if not in_run else "战中",
						"accent": C_CYAN,
						"tier": "试炼",
						"stats": [["默认副本", Data.theme_name(Dungeon.INTRO_THEME)], ["副本层数", "%d 层" % Data.theme_floors(Dungeon.INTRO_THEME)], ["初始生命", "%d 点" % int(_effective_max_hp())]],
						"perk_title": "即刻踏入冷刃回廊",
						"desc": "携带已铭刻的血脉传承进入默认副本。想去别的副本，到「副本」页挑选。每个副本打完首领就返回小镇。",
						"footer": ["键鼠: WASD + 左键", "F 键直接出发"],
						"quote": "「七门已开，唯刃先行。」",
						"icon_cell": Vector2i(3, 1),
					})
				1:
					out.append({
						"kind": "bloodline_preview",
						"branch": 0,
						"title": "凡刃 · 霜月守心",
						"badge": "初始" if _display_branch() != 0 else "当前",
						"accent": C_CYAN,
						"tier": "初阶",
						"stats": [["形态", "平衡太刀"], ["蓄力", "强化单道剑气"], ["闪避", "70px 疾冲"]],
						"perk_title": "无垢剑心 · 蓄势待发",
						"desc": "未觉醒任何血脉时的初始剑士姿态，保留完整的月斩、突刺、环斩、剑气四段连招体系。",
						"footer": ["9级: 剑气蓄力", "10级: 血脉觉醒"],
						"quote": "「心如止水，刃如寒霜。」",
						"icon_cell": Vector2i(1, 2),
					})
					out.append({
						"kind": "bloodline_preview",
						"branch": 1,
						"title": "龙族血脉 · 金焰",
						"badge": "龙脉" if _display_branch() != 1 else "当前",
						"accent": C_DRAGON,
						"tier": "龙族",
						"stats": [["核心", "贯穿剑气"], ["蓄力", "穿墙加宽"], ["15级", "双流剑气"]],
						"perk_title": "真龙之息 · 御风双流",
						"desc": "蓄力速度随等级递增，剑气可穿透一切阻挡物；配合传承节点「御风」「双流」可实现闪避甩气与双道剑气齐发。",
						"footer": ["需龙息 ≥ 60 自动觉醒", "对应传承: D1~D4"],
						"quote": "「金芒破壁，一啸山摧。」",
						"icon_cell": Vector2i(0, 4),
					})
					out.append({
						"kind": "bloodline_preview",
						"branch": 2,
						"title": "魔族后裔 · 血怒",
						"badge": "魔裔" if _display_branch() != 2 else "当前",
						"accent": C_DEMON,
						"tier": "魔族",
						"stats": [["核心", "血怒嗜杀"], ["蓄力键", "开启血怒 20s"], ["15级", "长影瞬斩"]],
						"perk_title": "渊魔血怒 · 影袭刷新",
						"desc": "开启血怒后攻速 +50% 且命中回血；第四段普攻进化为大范围血环斩。配合传承节点「影袭」「长影」可凭击杀无限刷新闪避。",
						"footer": ["需魔息 ≥ 60 自动觉醒", "对应传承: M1~M4"],
						"quote": "「以伤换命，血染长廊。」",
						"icon_cell": Vector2i(1, 4),
					})
				2:
					if _has_live_player():
						var counts := {}
						for item_idx: int in run.player.inventory:
							counts[item_idx] = int(counts.get(item_idx, 0)) + 1
						if counts.is_empty():
							out.append({
								"kind": "info",
								"title": "行囊空空",
								"badge": "0 件",
								"accent": C_MUTED,
								"tier": "行囊",
								"stats": [["持有道具", "0"], ["获取途径", "宝箱 / 商店"], ["当前金币", str(run.player.coins)]],
								"perk_title": "尚待收集奇珍",
								"desc": "在宝箱房二选一或商店房花费金币购买道具，即可叠加各种永久局内强化。",
								"footer": ["共 9 种奇珍道具", "部分可无限叠加"],
								"quote": "「轻装入阵，于险中求宝。」",
								"icon_cell": Vector2i(0, 0),
							})
						else:
							var keys: Array = counts.keys()
							keys.sort()
							for item_idx: int in keys:
								out.append(_item_entry(item_idx, int(counts[item_idx])))
					else:
						for i in Data.items().size():
							if bool(Data.item(i).get("consumable", false)):
								continue
							out.append(_item_entry(i, 0))
		1: # 传承
			for def: Dictionary in Data.meta_nodes():
				var br := int(def.branch)
				if sub_index == 1 and br != 1:
					continue
				if sub_index == 2 and br != 2:
					continue
				if sub_index == 3 and br != 0:
					continue
				var lv: int = run.meta.level_of(def.id)
				var max_lv: int = def.costs.size()
				var accent := C_DRAGON if br == 1 else (C_DEMON if br == 2 else C_CYAN)
				var badge := "已满" if lv >= max_lv else ("需前置" if not run.meta.req_ok(def) else "%d 烬" % int(def.costs[lv]))
				var req_name := "无" if str(def.req).is_empty() else str(Data.meta_node(str(def.req)).name)
				var costs_str := PackedStringArray()
				for c in def.costs:
					costs_str.append(str(c))
				out.append({
					"kind": "meta",
					"data": def,
					"title": def.name,
					"badge": badge,
					"accent": C_GOLD if run.meta.can_buy(def.id) else accent,
					"tier": def.id,
					"stats": [
						["当前等级", "Lv.%d / %d" % [lv, max_lv]],
						["前置传承", req_name],
						["所需余烬", "已满" if lv >= max_lv else "%d 余烬" % int(def.costs[lv])],
					],
					"perk_title": "%s · %s" % ["龙族" if br == 1 else ("魔族" if br == 2 else "通用"), def.name],
					"desc": str(def.desc) + "。局外铭刻只在对应血脉觉醒后生效（通用节点全程生效）。",
					"footer": ["各阶消耗: " + " / ".join(costs_str), "当前余烬: %d" % run.meta.ember],
					"quote": "「余烬不灭，古脉常存。」",
					"icon_cell": Vector2i(0, 4) if br == 1 else (Vector2i(1, 4) if br == 2 else Vector2i(2, 3)),
				})
		2: # 招式
			if sub_index == 0:
				var br := _display_branch()
				var moves := Data.demon_moves() if br == 2 else Data.moves()
				var lore := DEMON_MOVE_LORE if br == 2 else MOVE_LORE
				var desc := DEMON_MOVE_DESC if br == 2 else MOVE_DESC
				var icons := [Vector2i(1, 2), Vector2i(0, 2), Vector2i(2, 2), Vector2i(3, 2)]
				for i in moves.size():
					var m: Dictionary = moves[i]
					var mname: String = m.name
					if br != 2 and i == Data.move_index("wave") and br == 1:
						mname = "龙吟剑气"
					var cur_lv: int = run.player.level if _has_live_player() else 1
					var unlocked := cur_lv >= int(m.level)
					out.append({
						"kind": "move",
						"title": mname,
						"badge": "Lv.%d" % int(m.level) if unlocked else "锁 Lv.%d" % int(m.level),
						"accent": _branch_accent(br) if unlocked else C_MUTED,
						"tier": "第%d式" % (i + 1),
						"stats": [
							["基础伤害", "%.0f" % float(m.damage)],
							["出招冷却", "%.2fs" % float(m.cooldown)],
							["判定范围", "%.0f° / %.0fpx" % [float(m.arc), float(m.reach)]],
						],
						"perk_title": "第 %d 式 · %s" % [i + 1, mname],
						"desc": desc[i],
						"footer": ["解锁等级: Lv.%d" % int(m.level), "突进力: %.0f" % float(m.lunge)],
						"quote": lore[i],
						"icon_cell": icons[clampi(i, 0, icons.size() - 1)],
					})
			else:
				out.append({
					"kind": "move",
					"title": "疾风闪避 / 影袭",
					"badge": "Shift / L",
					"accent": C_CYAN,
					"tier": "身法",
					"stats": [["无敌时间", "0.26s"], ["基础冷却", "2.00s"], ["长按效果", "×1.45 疾跑"]],
					"perk_title": "闪避与血脉蜕变",
					"desc": "向移动方向瞬间冲刺约 70px；龙族解锁「御风」后收尾甩出剑气；魔族解锁「影袭」后化影瞬移 96px 并斩伤路径敌人。",
					"footer": ["无伤闪过攻击: 龙息 +1", "影袭斩杀: 魔息 +3"],
					"quote": "「步法如烟，失之毫厘。」",
					"icon_cell": Vector2i(4, 4),
				})
				out.append({
					"kind": "move",
					"title": "九级蓄力 / 血怒",
					"badge": "K / 右键",
					"accent": C_GOLD,
					"tier": "奥义",
					"stats": [["解锁等级", "Lv.9"], ["蓄满时长", "1.00s"], ["强化倍率", "宽×1.65 伤×1.45"]],
					"perk_title": "剑气蓄势与魔族血怒",
					"desc": "凡刃与龙族按住蓄力可放出穿透阻挡的加宽剑气（15级双发）；魔族改为开启持续 20 秒的血怒状态，攻速 +50% 且命中回血。",
					"footer": ["血怒冷却: 30s", "蓄力期间可自由移动转向"],
					"quote": "「蓄势如满月，一发破重围。」",
					"icon_cell": Vector2i(2, 3),
				})
		3: # 地图
			if in_run and sub_index == 0:
				var d: Dungeon = run.dungeon
				var room_kinds := ["起点", "战斗房", "宝箱房", "商店房", "守卫房", "休整房", "奇遇房"]
				var visited_cnt := 0
				for rm in d.rooms:
					if rm.visited:
						visited_cnt += 1
				out.append({
					"kind": "dungeon_live",
					"title": "第 %d 层 · %s" % [d.depth + 1, Data.theme_name(d.theme)],
					"badge": "%d 间" % visited_cnt,
					"accent": C_CYAN,
					"tier": "当前",
					"stats": [
						["当前位置", room_kinds[clampi(int(d.rooms[d.index].kind), 0, 6)]],
						["探索进度", "已探索 %d 间" % visited_cnt],
						["归途之门" if d.has_boss() else "下层之门", "已开启" if run._floor_has_gate() else ("在最远的房间" if d.gate >= 0 else ("已开锁" if d.door_open else "封锁中"))],
					],
					"perk_title": "本层地牢结构与进度",
					"desc": "地图只显示去过的房间，短线是还没走过的门。下层之门在最远的房间，清完那间就开启；宝箱、商店、休整、奇遇都在岔路上。" if d.gate >= 0 \
						else "前几层清完所有战斗房就开启下层之门；最后一层打完首领，过门返回小镇。地图只显示去过的房间，短线是还没走过的门。",
					"footer": ["总计 %d 层" % d.floor_count(), "首领: %s" % _theme_boss_label(d.theme)],
					"quote": "「每一步踏出，退路便隐于迷雾。」",
					"icon_cell": Vector2i(1, 3),
				})
			else:
				var themes := Data.themes()
				for order_idx in Dungeon.CANONICAL_THEMES.size():
					var i: int = Dungeon.CANONICAL_THEMES[order_idx]
					var t: Dictionary = themes[i]
					var boss := str(t.get("boss_name", ""))
					if boss.is_empty():
						boss = str(t.name).substr(0, 2) + "守卫"
					var span_note := "共 %d 层" % Data.theme_floors(i)
					out.append({
						"kind": "theme",
						"theme_idx": i,
						"title": str(t.name),
						"badge": "副本 %d" % (order_idx + 1),
						"accent": C_GOLD if i == Dungeon.INTRO_THEME else C_CYAN,
						"tier": "副本%d" % (order_idx + 1),
						"stats": [
							["副本首领", boss],
							["墙体材质", str(t.get("wall_material", "stone")).to_upper()],
							["关卡结构", span_note],
						],
						"perk_title": "%s · 独立副本" % str(t.name),
						"desc": "每个副本各打各的：从第 1 层打到最后一层，击败首领后结算余烬并返回小镇，不会接着进入别的副本。",
						"footer": ["层怪血量 +38%/层", "层怪移速 +4.5%/层"],
						"quote": "「七重回廊，各葬一段旧劫。」",
						"icon_cell": Vector2i(1, 3),
					})
		4: # 目标
			if sub_index == 0:
				var dragon_v := float(run.player.breath_dragon) if _has_live_player() else 0.0
				var demon_v := float(run.player.breath_demon) if _has_live_player() else 0.0
				out.append({
					"kind": "goal",
					"title": "龙息觉醒 · 60 阈值",
					"badge": "%.0f/60" % dragon_v if _has_live_player() else "判定",
					"accent": C_DRAGON,
					"tier": "龙脉",
					"stats": [["当前龙息", "%.0f / 100" % dragon_v], ["觉醒阈值", "60"], ["主渠道", "奇遇抉择 / 闪避"]],
					"perk_title": "十级自动觉醒条件",
					"desc": "十级时若龙息 ≥ 60 且高于魔息，将自动觉醒龙族血脉；否则在龙魔未满 60 时保留手动二选一卡片。",
					"footer": ["满蓄剑气命中3敌: +2", "无敌闪避: +1"],
					"quote": "「克己蓄势，方见真龙。」",
					"icon_cell": Vector2i(0, 4),
				})
				out.append({
					"kind": "goal",
					"title": "魔息觉醒 · 60 阈值",
					"badge": "%.0f/60" % demon_v if _has_live_player() else "判定",
					"accent": C_DEMON,
					"tier": "魔脉",
					"stats": [["当前魔息", "%.0f / 100" % demon_v], ["觉醒阈值", "60"], ["主渠道", "献祭 / 影袭杀"]],
					"perk_title": "十级自动觉醒条件",
					"desc": "十级时若魔息 ≥ 60 且高于龙息，将自动堕入魔族血脉。事件中多选贪婪与破毁选项可快速积累魔息。",
					"footer": ["血怒连杀: +2", "影袭斩杀: +3 · 破卵: +1"],
					"quote": "「嗜血狂攻，不死不休。」",
					"icon_cell": Vector2i(1, 4),
				})
				out.append({
					"kind": "goal",
					"title": "通关副本",
					"badge": "%d 个" % Dungeon.CANONICAL_THEMES.size(),
					"accent": C_GOLD,
					"tier": "终局",
					"stats": [["通关余烬", "+%d" % int(Data.meta_settle().win_ember)], ["每日首胜", "+%d" % int(Data.meta_settle().daily_win_ember)], ["阵亡保留", "50%"]],
					"perk_title": "余烬结算规则",
					"desc": "每下一层获得 +5 余烬，击败首领 +20，打通一个副本 +60；即使中途刀折也会保留 50% 所得余烬。",
					"footer": ["「余烬掌控」可再 +15%", "总计 10 个传承节点"],
					"quote": "「每一次折戟，都为下一刃蓄火。」",
					"icon_cell": Vector2i(1, 7),
				})
			else:
				var st: Dictionary = run.meta.stats
				out.append({
					"kind": "goal",
					"title": "回廊行者战绩",
					"badge": "%d 胜" % int(st.get("wins", 0)),
					"accent": C_GOLD,
					"tier": "统计",
					"stats": [
						["累计出阵", "%d 场" % int(st.get("runs", 0))],
						["通关副本", "%d 次" % int(st.get("wins", 0))],
						["最深抵达", "第 %d 层" % int(st.get("best_floor", 0))],
					],
					"perk_title": "生死薄 · 累计战功",
					"desc": "累计斩杀敌寇 %d 名，当前持有未铭刻余烬 %d 枚。今日首胜余烬奖励%s。" % [
						int(st.get("kills", 0)),
						run.meta.ember,
						"尚未领取" if str(st.get("last_win_day", "")) != Time.get_date_string_from_system() else "已领取",
					],
					"footer": ["存档: %s" % run.meta.current_path(), "PC / Android 通用"],
					"quote": "「石壁无言，唯刻胜者之名。」",
					"icon_cell": Vector2i(0, 7),
				})
		5: # 典籍
			match sub_index:
				0:
					for e: Dictionary in Data.enemies():
						if e.draft:                  # 还没进游戏的不列
							continue
						out.append({
							"kind": "enemy",
							"title": str(e.name),
							"badge": "重甲" if bool(e.armored) else "轻甲",
							"accent": e.color_val,
							"tier": str(e.ai).to_upper(),
							"stats": [
								["基础生命", "%.0f" % float(e.hp)],
								["移动速度", "%.0f" % float(e.speed)],
								["接触伤害", "%.2f" % float(e.damage)],
							],
							"perk_title": "受击材质: %s · 经验 +%d" % [str(e.hit_material), int(e.xp)],
							"desc": "每深入一层，敌人生命提升 +38%%、移动速度提升 +4.5%%、伤害提升 +12%%（最高 1.5 倍）。击退系数 %.2f。" % float(e.push_factor),
							"footer": ["行为模组: %s" % str(e.ai), "体型半径: %.0fpx" % float(e.radius)],
							"quote": "「幽暗所育之物，皆畏寒钢。」",
							"icon_cell": Vector2i(4, 3),
						})
				1:
					for i in Data.items().size():
						if bool(Data.item(i).get("consumable", false)):
							continue
						out.append(_item_entry(i, 0))
				2:
					for ev: Dictionary in Data.events():
						var opts: Array = ev.get("opts", [])
						var opt_a := str(opts[0].text) + "（" + str(opts[0].fx) + "）" if opts.size() > 0 else "-"
						var opt_b := str(opts[1].text) + "（" + str(opts[1].fx) + "）" if opts.size() > 1 else "-"
						out.append({
							"kind": "event_codex",
							"title": str(ev.title),
							"badge": "奇遇",
							"accent": C_CYAN,
							"tier": "抉择",
							"stats": [
								["选项 A · 龙", str(opts[0].fx) if opts.size() > 0 else "-"],
								["选项 B · 魔", str(opts[1].fx) if opts.size() > 1 else "-"],
								["触发位置", "奇遇房"],
							],
							"perk_title": "遇事抉择 · 塑形血脉",
							"desc": "%s\nA：%s\nB：%s" % [str(ev.desc), opt_a, opt_b],
							"footer": ["十级觉醒前出现", "每层至多 1 间"],
							"quote": "「一念仁慈或贪婪，皆入血脉之中。」",
							"icon_cell": Vector2i(2, 3),
						})
		CARD_TAB:
			out = _card_items()
	return out


func _card_items() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var page: String = _sub_labels()[sub_index]
	if page == "小":
		if in_run:
			for i in run.cards.socket_count():
				if run.cards.socket(i) != "":
					var host: Dictionary = run.cards.deck[i / int(Data.card_rules().small_slots)]
					out.append(_small_card_entry(Data.small_card(run.cards.socket(i)), Data.big_card(host.card).name))
		else:
			for small in Data.small_cards():
				out.append(_small_card_entry(small, ""))
	else:
		for big: Dictionary in (run.cards.deck if in_run else run.meta.cards):
			out.append(_big_card_entry(big, page == "养"))
	if out.is_empty():
		out.append({
			"kind": "info",
			"title": "没有插小卡牌" if page == "小" else "还没有大卡牌",
			"accent": C_MUTED,
			"tier": "空",
			"stats": [["大卡牌", "首领掉落"], ["小卡牌", "战斗房 / 商店"], ["最多", "%d 大 %d 小" % [Data.card_rules().big_slots, Data.card_rules().big_slots * Data.card_rules().small_slots]]],
			"perk_title": "灵魂卡牌",
			"desc": "击败葬刀蛛、负岳蛛会掉落大卡牌，本局结束时收进收藏。\n小卡牌插在大卡牌上，只强化那一张的主动技能，本局结束就清空。",
			"card": true,
		})
	return out


func _big_card_entry(big: Dictionary, growing: bool) -> Dictionary:
	var def := Data.big_card(big.card)
	var skill := SoulCards.skill_of(big)
	var lines := PackedStringArray([def.skill.effect])
	if growing:
		var next := big.duplicate(true)
		next.level = mini(int(big.level) + 1, SoulCards.max_level())
		lines.append("升级只加技能伤害，每级 +%d%%。" % roundi(Data.card_rules().level_damage * 100.0))
		if int(next.level) > int(big.level):
			lines.append("下一级：伤害 %d → %d" % [roundi(skill.damage), roundi(SoulCards.skill_of(next).damage)])
	else:
		for id: String in big.affixes:
			lines.append("%s：%s" % [Data.affix(id).name, Data.affix(id).effect])
		for id: String in big.get("small", []):
			if id != "":
				lines.append("小卡 %s：%s" % [Data.small_card(id).name, Data.small_card(id).effect])
	var worn: bool = in_run or big.uid in run.meta.deck
	var marks := PackedStringArray()          # 同名的靠词条首字区分
	for id: String in big.affixes:
		marks.append(Data.affix(id).name.left(1))
	return {
		"kind": "info" if in_run else ("card_level" if growing else "card_deck"),
		"title": def.name,
		"badge": "带着" if worn else "·".join(marks),
		"accent": def.color_val.lightened(0.35),
		"tier": "Lv.%d" % big.level,
		"stats": [["技能伤害", str(roundi(skill.damage))], ["冷却", "%.1f 秒" % skill.cooldown], ["范围", str(roundi(skill.radius))]],
		"perk_title": "主动技能 · %s" % def.skill.name,
		"desc": "\n".join(lines),
		"footer": [def.murals[big.mural].title],
		"card": true,
		"big": big,
	}


func _small_card_entry(small: Dictionary, host: String) -> Dictionary:
	return {
		"kind": "info",
		"title": small.name,
		"badge": host if host != "" else "%d 金" % small.price,
		"accent": small.color_val.lightened(0.2),
		"tier": "小卡",
		"stats": [["来源", "战斗房 / 商店"], ["商店售价", "%d 金币" % small.price], ["持续", "只在本局"]],
		"perk_title": small.effect,
		"desc": "插在「%s」上，只强化它的主动技能。" % host if host != "" else "插到哪张大卡牌上，就只强化那一张的主动技能。\n每张大卡牌有 %d 个插槽。" % Data.card_rules().small_slots,
		"card": true,
		"small": small.id,
	}


func _item_entry(item_idx: int, owned_count: int) -> Dictionary:
	var item: Dictionary = Data.item(item_idx)
	var badge := "x%d" % owned_count if owned_count > 0 else "%d 金" % int(item.price)
	var req_str := "需解锁剑气" if str(item.get("requires_move", "")) == "wave" else "商店随机刷新"
	return {
		"kind": "item",
		"title": str(item.name),
		"badge": badge,
		"accent": Data.item_color(item_idx),
		"tier": "奇珍",
		"stats": [
			["效果", str(item.effect)],
			["商店售价", "%d 金币" % int(item.price)],
			["出现条件", req_str],
		],
		"perk_title": "%s · 秘宝词条" % str(item.name),
		"desc": "可在地牢宝箱房二选一获得，或在商店房消耗金币购买；同类奇珍效果可叠加。",
		"footer": ["编号: %s" % str(item.id), "持有: %d 件" % owned_count if _has_live_player() else "局内掉落"],
		"quote": "「微末古物，亦能改写战局。」",
		"icon_cell": Data.item_art_cell(item_idx) if Data.has_item_art(item_idx) else Vector2i(5, 3),
	}


func _effective_max_hp() -> float:
	if _has_live_player() and run != null:
		return run.player.max_hp
	return 3.0 + float(run.meta.level_of("G2")) if run != null else 3.0


func _theme_boss_label(idx: int) -> String:
	var bn := Data.theme_boss_name(idx)
	if not bn.is_empty():
		return bn
	return Data.theme_name(idx).substr(0, 2) + "守卫"


# ==============================================================================
# 绘制管线：严格对齐战神式布局（左上属性、右上资源、左栏列表、中卡片、右立绘、底导航）
# ==============================================================================
func _draw() -> void:
	if run == null or font == null:
		return
	if city_mode:
		_draw_city_veil()
	else:
		_draw_backdrop()
		if tab_index != CARD_TAB:
			_draw_hero_stage()
	if tab_index == CARD_TAB:
		_draw_card_stage()
	_draw_top_left_stats()
	_draw_top_right_resources()
	_draw_left_column()
	_draw_center_detail_card()
	_draw_bottom_right_hints()
	_draw_bottom_tab_bar()
	if not notice_text.is_empty():
		_draw_notice_banner()


func _draw_backdrop() -> void:
	draw_rect(Rect2(Vector2.ZERO, SIZE), C_INK)
	draw_texture_rect(TEX_BG, Rect2(Vector2.ZERO, SIZE), false, Color(0.92, 0.94, 0.98, 0.95))
	# 左侧平滑压暗渐变，保证多面板叠层的高对比度与可读性
	_draw_horiz_gradient(0.0, 744.0, Color(0.03, 0.035, 0.055, 0.62), Color(0.03, 0.035, 0.055, 0.0))


## 城中模式：只压暗左侧面板区，右侧舞台区留给 3D 城景
func _draw_city_veil() -> void:
	var c0 := Color(0.03, 0.035, 0.055, 0.55)
	var c1 := Color(0.03, 0.035, 0.055, 0.38)
	var c2 := Color(0.03, 0.035, 0.055, 0.0)
	_draw_horiz_gradient(0.0, 560.0, c0, c1)
	_draw_horiz_gradient(560.0, 620.0, c1, c2)


func _draw_horiz_gradient(x0: float, x1: float, left_col: Color, right_col: Color) -> void:
	draw_polygon(
		PackedVector2Array([Vector2(x0, 0.0), Vector2(x1, 0.0), Vector2(x1, SIZE.y), Vector2(x0, SIZE.y)]),
		PackedColorArray([left_col, right_col, right_col, left_col])
	)


## 卡牌页：右侧舞台放选中那张的立绘
func _draw_card_stage() -> void:
	var items := _current_items()
	var entry: Dictionary = items[list_index] if list_index < items.size() else {}
	var frame := Rect2(644, 88, 220, 330)
	if entry.has("small"):
		frame = Rect2(664, 118, 180, 252)
	if not (entry.has("small") or entry.has("big")):
		return
	draw_rect(frame.grow(8.0), Color(0.04, 0.045, 0.07, 0.86))
	draw_rect(frame.grow(8.0), entry.accent, false, 1.0)
	if entry.has("big"):
		CardArt.big(self, frame, entry.big)
	else:
		CardArt.small(self, frame, entry.small)


func _draw_hero_stage() -> void:
	var br := _display_branch()
	var aura := _branch_accent(br)
	# 背景柔和径向光晕（多层极淡叠加，消除硬圈阶梯）
	var cx := 764.0
	var cy := 286.0
	for r in 18:
		var t := float(r) / 18.0
		var rad := lerpf(240.0, 56.0, t)
		var ga := (0.011 + 0.008 * t) * (1.25 if br != 0 else 0.72)
		draw_circle(Vector2(cx, cy), rad, Color(aura.r, aura.g, aura.b, ga))

	# 漂浮余烬微粒（角色后方）
	for p: Dictionary in _particles:
		var pa := 0.35 + 0.35 * sin(anim_time * 2.5 + float(p.phase))
		var pcol := aura if int(p.size) == 3 else C_GOLD
		draw_rect(Rect2(Vector2(float(p.x), float(p.y)), Vector2(float(p.size), float(p.size))),
			Color(pcol.r, pcol.g, pcol.b, pa * 0.65))

	# 角色待机序列帧：Blender 骨骼动画逐帧像素化，1× 整数倍放大，脚底对齐 HERO_FEET_Y
	var frame := int(anim_time * hero_fps) % hero_frames
	var size := hero_frame_size * HERO_SCALE
	var hero_rect := Rect2(Vector2(HERO_CX - size.x * 0.5, HERO_FEET_Y - hero_feet_y * HERO_SCALE).round(), size)
	var tint := Color(1.0, 1.0, 1.0, 1.0)
	if br == 1:
		tint = Color(1.04, 0.99, 0.90, 1.0)
	elif br == 2:
		tint = Color(1.05, 0.92, 0.93, 1.0)
	draw_texture_rect_region(TEX_HERO_IDLE, hero_rect, _hero_regions[frame], tint)

	# 底部柔化遮罩，衔接底部导航栏无硬截断
	for i in 10:
		var t := float(i + 1) / 10.0
		var y0 := 464.0 + float(i) * 9.0
		draw_rect(Rect2(556.0, y0, 404.0, 10.0), Color(0.035, 0.038, 0.055, t * t * 0.92))

	# 右上角姿态标识条
	var badge_rect := Rect2(746, 52, 198, 24)
	_pixel_panel(badge_rect, Color(0.04, 0.045, 0.07, 0.78), Color(aura.r, aura.g, aura.b, 0.55))
	_draw_diamond(Vector2(760, 64), 3.2, aura)
	_text_center(BLOODLINE_NAMES[br], Vector2(852, 69), 12, aura)


func _draw_top_left_stats() -> void:
	_pixel_panel(TOP_LEFT_RECT, C_PANEL, C_EDGE)
	var p = run.player
	var lv: int = p.level if _has_live_player() else 1
	var max_hp := _effective_max_hp()
	var hp: float = float(p.hp) if _has_live_player() else max_hp

	# 等级盾徽
	var shield := Rect2(22, 15, 38, 42)
	var sc := shield.get_center()
	draw_colored_polygon(PackedVector2Array([
		Vector2(shield.position.x, shield.position.y + 4),
		Vector2(sc.x, shield.position.y),
		Vector2(shield.end.x, shield.position.y + 4),
		Vector2(shield.end.x - 2, shield.end.y - 12),
		Vector2(sc.x, shield.end.y),
		Vector2(shield.position.x + 2, shield.end.y - 12),
	]), Color("#1b1922"))
	draw_polyline(PackedVector2Array([
		Vector2(shield.position.x, shield.position.y + 4),
		Vector2(sc.x, shield.position.y),
		Vector2(shield.end.x, shield.position.y + 4),
		Vector2(shield.end.x - 2, shield.end.y - 12),
		Vector2(sc.x, shield.end.y),
		Vector2(shield.position.x + 2, shield.end.y - 12),
		Vector2(shield.position.x, shield.position.y + 4),
	]), C_GOLD, 1.5)
	_text_center(str(lv), sc + Vector2(0, 8), 21, C_TEXT)

	# 生命槽
	_text_left("HP", Vector2(23, 70), 10, C_HP)
	_text_left("%d/%d" % [int(round(hp)), int(round(max_hp))], Vector2(40, 70), 11, C_TEXT)
	var hp_bar := Rect2(22, 75, 40, 5)
	draw_rect(hp_bar, Color("#1f222e"))
	var hp_ratio := clampf(hp / maxf(1.0, max_hp), 0.0, 1.0)
	draw_rect(Rect2(hp_bar.position, Vector2(hp_bar.size.x * hp_ratio, hp_bar.size.y)), C_HP)

	# 六项核心属性（两列三行，带微缩像素图标与进度条）
	var live := _has_live_player()
	var dmg := int(round((p.damage if live else 1.0) * 100.0))
	var aspd := int(round((p.attack_speed if live else 1.0) * 100.0))
	var crit := int(round((p.crit if live else 0.1) * 100.0))
	var spd := int(round((p.speed if live else 1.0) * 100.0))
	var rch := int(round((p.reach if live else 1.0) * 100.0))
	var life := int(round((p.lifesteal if live else 0.0) * 100.0))

	var stats := [
		["攻击", "%d%%" % dmg, clampf(dmg / 200.0, 0.1, 1.0), 0],
		["攻速", "%d%%" % aspd, clampf(aspd / 200.0, 0.1, 1.0), 1],
		["暴击", "%d%%" % crit, clampf(crit / 60.0, 0.05, 1.0), 2],
		["移速", "%d%%" % spd, clampf(spd / 180.0, 0.1, 1.0), 3],
		["距离", "%d%%" % rch, clampf(rch / 180.0, 0.1, 1.0), 4],
		["吸血", "%d%%" % life, clampf(life / 40.0, 0.0, 1.0), 5],
	]
	for idx in stats.size():
		var col := idx % 2
		var row := idx / 2
		var bx := 68.0 + float(col) * 98.0
		var by := 16.0 + float(row) * 24.0
		var st: Array = stats[idx]
		_draw_stat_mini_icon(int(st[3]), Vector2(bx + 5.0, by + 6.0))
		_text_left(str(st[0]), Vector2(bx + 14.0, by + 10.0), 11, C_MUTED)
		var vw := _measure(str(st[1]), 12)
		_text_left(str(st[1]), Vector2(bx + 90.0 - vw, by + 10.0), 12, C_TEXT)
		var bar := Rect2(bx + 2.0, by + 15.0, 88.0, 3.0)
		draw_rect(bar, Color("#242836"))
		var fill_w := bar.size.x * float(st[2])
		if fill_w > 0.0:
			draw_rect(Rect2(bar.position, Vector2(fill_w, bar.size.y)), C_SHEEN_HI)


func _draw_top_right_resources() -> void:
	_pixel_panel(TOP_RIGHT_RECT, C_PANEL, C_EDGE)
	var x := TOP_RIGHT_RECT.position.x + 14.0
	var cy := TOP_RIGHT_RECT.get_center().y
	# 余烬
	var compact_top := not in_run and _has_live_player()
	_draw_diamond(Vector2(x, cy), 4.5, C_GOLD)
	_text_left("余烬", Vector2(x + 10.0, cy + 5.0), 12, C_MUTED)
	_text_left(str(run.meta.ember), Vector2(x + 42.0, cy + 5.0), 14, C_GOLD)
	x += 88.0 if compact_top else 108.0

	if in_run:
		_draw_atlas(Vector2i(2, 7), Vector2(x, cy), 18.0)
		_text_left("金币", Vector2(x + 12.0, cy + 5.0), 12, C_MUTED)
		_text_left(str(run.player.coins), Vector2(x + 44.0, cy + 5.0), 14, C_TEXT)
		x += 106.0
		_text_left("第 %d 层 · %s" % [run.dungeon.depth + 1, Data.theme_name(run.dungeon.theme)],
			Vector2(x, cy + 5.0), 12, C_CYAN)
	else:
		if compact_top:
			_draw_atlas(Vector2i(2, 7), Vector2(x, cy), 18.0)
			_text_left("金币", Vector2(x + 12.0, cy + 5.0), 12, C_MUTED)
			_text_left(str(run.player.coins), Vector2(x + 42.0, cy + 5.0), 14, C_TEXT)
			x += 88.0
		_draw_atlas(Vector2i(1, 7), Vector2(x, cy), 18.0)
		_text_left("通关", Vector2(x + 12.0, cy + 5.0), 12, C_MUTED)
		_text_left(str(int(run.meta.stats.get("wins", 0))), Vector2(x + 42.0, cy + 5.0), 14, C_TEXT)
		x += 86.0 if compact_top else 102.0
		_draw_atlas(Vector2i(1, 2), Vector2(x, cy), 18.0)
		_text_left("斩杀", Vector2(x + 12.0, cy + 5.0), 12, C_MUTED)
		_text_left(str(int(run.meta.stats.get("kills", 0))), Vector2(x + 42.0, cy + 5.0), 14, C_TEXT)


func _draw_left_column() -> void:
	# 1. 极左侧竖向子分类图标栏
	var labels: PackedStringArray = _sub_labels()
	_text_center("1-%d" % labels.size(), Vector2(31.0, 144.0), 10, C_DIM)
	for i in labels.size():
		var r := _sub_btn_rect(i)
		var active := i == sub_index
		var hovered := r.has_point(get_local_mouse_position())
		if active:
			_pixel_panel(r, Color("#dcd7ca"), C_SHEEN_HI)
			_text_center(labels[i], r.get_center() + Vector2(0, 5), 14, C_SHEEN_DARK)
			draw_rect(Rect2(r.end.x + 2, r.position.y + 4, 2, r.size.y - 8), C_GOLD)
		else:
			_pixel_panel(r, Color(0.08, 0.085, 0.11, 0.88), C_EDGE_BRIGHT if hovered else C_EDGE)
			_text_center(labels[i], r.get_center() + Vector2(0, 5), 13, C_TEXT if hovered else C_MUTED)

	# 2. 剑士徽记铭牌区（[Z] 霜月剑士 [C] + 像素头像框）
	var br := _display_branch()
	var accent := _branch_accent(br)
	_pixel_panel(CREST_HEADER_RECT, C_PANEL, C_EDGE)
	var hx := CREST_HEADER_RECT.get_center().x
	var hy := CREST_HEADER_RECT.position.y + 20.0
	if not in_run:
		_draw_keycap("Z", Rect2(CREST_HEADER_RECT.position.x + 10, hy - 13, 20, 18))
		_draw_keycap("C", Rect2(CREST_HEADER_RECT.end.x - 30, hy - 13, 20, 18))
	_text_center("霜月剑士", Vector2(hx, hy), 15, C_TEXT)

	# 徽记翼纹装饰 + 头像菱框
	var av_center := Vector2(hx, CREST_HEADER_RECT.position.y + 62.0)
	draw_line(Vector2(CREST_HEADER_RECT.position.x + 20, av_center.y),
		av_center - Vector2(28, 0), Color(accent.r, accent.g, accent.b, 0.45), 1.0)
	draw_line(av_center + Vector2(28, 0),
		Vector2(CREST_HEADER_RECT.end.x - 20, av_center.y), Color(accent.r, accent.g, accent.b, 0.45), 1.0)
	var av_rect := Rect2(av_center - Vector2(22, 22), Vector2(44, 44))
	draw_rect(av_rect.grow(2), C_INK)
	draw_texture_rect(TEX_AVATAR, av_rect, false)
	draw_rect(av_rect.grow(1), accent, false, 1.5)
	_draw_diamond(Vector2(av_center.x - 27, av_center.y), 2.8, accent)
	_draw_diamond(Vector2(av_center.x + 27, av_center.y), 2.8, accent)

	# 3. 垂直条目列表
	var items := _current_items()
	var shown := mini(VISIBLE_ROWS, maxi(0, items.size() - scroll_offset))
	for i in shown:
		var item_idx := scroll_offset + i
		var entry: Dictionary = items[item_idx]
		var r := _list_row_rect(i)
		var selected := item_idx == list_index
		var hovered := r.has_point(get_local_mouse_position())
		var e_acc: Color = entry.get("accent", C_CYAN)
		if selected:
			_draw_sheen_bar(r, e_acc)
			_text_left(str(entry.title), r.position + Vector2(14, 24), 14, C_SHEEN_DARK)
			var bdg := str(entry.get("badge", ""))
			if not bdg.is_empty():
				var bw := _measure(bdg, 11)
				_text_left(bdg, Vector2(r.end.x - bw - 10, r.position.y + 23), 11, C_SHEEN_DARK)
		else:
			draw_rect(r, Color(0.06, 0.065, 0.09, 0.80 if hovered else 0.62))
			draw_line(Vector2(r.position.x, r.end.y), r.end, Color(0.24, 0.26, 0.34, 0.65), 1.0)
			draw_rect(Rect2(r.position.x, r.position.y + 7, 2.5, r.size.y - 14),
				Color(e_acc.r, e_acc.g, e_acc.b, 0.8 if hovered else 0.45))
			_text_left(str(entry.title), r.position + Vector2(14, 24), 14, C_TEXT if hovered else C_MUTED)
			var bdg := str(entry.get("badge", ""))
			if not bdg.is_empty():
				var bw := _measure(bdg, 11)
				_text_left(bdg, Vector2(r.end.x - bw - 10, r.position.y + 23), 11,
					Color(e_acc.r, e_acc.g, e_acc.b, 0.90))

	# 滚动提示
	if items.size() > VISIBLE_ROWS:
		var scr_txt := "%d / %d" % [list_index + 1, items.size()]
		_text_center(scr_txt, Vector2(LIST_AREA_RECT.get_center().x, LIST_AREA_RECT.end.y + 12), 10, C_DIM)


func _draw_center_detail_card() -> void:
	_pixel_panel(DETAIL_CARD_RECT, C_CARD, C_CARD_INNER)
	var items := _current_items()
	if items.is_empty() or list_index >= items.size():
		return
	var entry: Dictionary = items[list_index]
	var accent: Color = entry.get("accent", C_GOLD)
	var cx := DETAIL_CARD_RECT.get_center().x
	var x0 := DETAIL_CARD_RECT.position.x + 16.0
	var card_w := DETAIL_CARD_RECT.size.x - 32.0

	# 顶部华饰标题
	_text_center(str(entry.title), Vector2(cx, DETAIL_CARD_RECT.position.y + 30.0), 19, C_TEXT)
	_draw_ornate_divider(Vector2(cx, DETAIL_CARD_RECT.position.y + 44.0), card_w * 0.48, accent)

	# 特殊：若是「地图 -> 当前地牢」，中央展示战术地图格网与图例
	if str(entry.get("kind", "")) == "dungeon_live" and in_run:
		_draw_tactical_map(Rect2(x0, DETAIL_CARD_RECT.position.y + 56.0, card_w, 152.0))
		_draw_map_legend(Vector2(x0, DETAIL_CARD_RECT.position.y + 220.0))
		_draw_ornate_divider(Vector2(cx, DETAIL_CARD_RECT.position.y + 244.0), card_w * 0.46, C_CARD_INNER)
		var stats: Array = entry.get("stats", [])
		for i in mini(3, stats.size()):
			var sy := DETAIL_CARD_RECT.position.y + 266.0 + float(i) * 21.0
			_text_left(str(stats[i][0]), Vector2(x0, sy), 13, C_MUTED)
			var val := str(stats[i][1])
			_text_left(val, Vector2(DETAIL_CARD_RECT.end.x - 16.0 - _measure(val, 13), sy), 13, C_TEXT)
		_draw_wrapped_text(str(entry.desc), Vector2(x0, DETAIL_CARD_RECT.position.y + 334.0), card_w, 13, C_MUTED, 19.0)
		_draw_wrapped_text(str(entry.get("quote", "")), Vector2(x0, DETAIL_CARD_RECT.position.y + 444.0), card_w, 12, C_DIM, 17.0)
		return

	# 特殊：若是「地图 -> 副本预览」，中央展示该副本固定地形轮廓与直达入口按钮
	if str(entry.get("kind", "")) == "theme":
		var tidx := int(entry.get("theme_idx", 0))
		_draw_region_preview(Rect2(x0, DETAIL_CARD_RECT.position.y + 56.0, card_w, 128.0), tidx, accent)
		_draw_ornate_divider(Vector2(cx, DETAIL_CARD_RECT.position.y + 196.0), card_w * 0.46, C_CARD_INNER)
		var t_stats: Array = entry.get("stats", [])
		for i in mini(3, t_stats.size()):
			var sy := DETAIL_CARD_RECT.position.y + 218.0 + float(i) * 20.0
			_text_left(str(t_stats[i][0]), Vector2(x0, sy), 12, C_MUTED)
			var val := str(t_stats[i][1])
			_text_left(val, Vector2(DETAIL_CARD_RECT.end.x - 16.0 - _measure(val, 12), sy), 12, C_TEXT)
		_text_center(str(entry.get("perk_title", "")), Vector2(cx, DETAIL_CARD_RECT.position.y + 292.0), 14, C_GOLD)
		_draw_wrapped_text(str(entry.desc), Vector2(x0, DETAIL_CARD_RECT.position.y + 316.0), card_w, 13, C_TEXT, 19.0)
		_draw_wrapped_text(str(entry.get("quote", "")), Vector2(x0, DETAIL_CARD_RECT.position.y + 428.0 if not in_run else DETAIL_CARD_RECT.position.y + 452.0), card_w, 12, C_MUTED, 17.0)
		if not in_run:
			var hover := CTA_BUTTON_RECT.has_point(get_local_mouse_position())
			var btn_fill := Color(0.08, 0.13, 0.16, 0.96)
			_pixel_panel(CTA_BUTTON_RECT, btn_fill.lightened(0.08) if hover else btn_fill, accent)
			_text_center("进入「%s」 [J / 点击]" % str(entry.title), CTA_BUTTON_RECT.get_center() + Vector2(0, 5), 13, C_TEXT)
		return

	# 等级/编号盾牌 + 右侧三行属性增量
	var crest_rect := Rect2(x0, DETAIL_CARD_RECT.position.y + 56.0, 44.0, 48.0)
	_pixel_panel(crest_rect, Color(0.06, 0.06, 0.08, 0.95), accent)
	_text_center(str(entry.get("tier", "")), crest_rect.get_center() + Vector2(0, 5), 12, accent)

	var stats: Array = entry.get("stats", [])
	for i in mini(3, stats.size()):
		var sy := DETAIL_CARD_RECT.position.y + 68.0 + float(i) * 18.0
		_text_left(str(stats[i][0]), Vector2(x0 + 54.0, sy), 12, C_MUTED)
		var val := str(stats[i][1])
		_text_left(val, Vector2(DETAIL_CARD_RECT.end.x - 16.0 - _measure(val, 12), sy), 12, C_TEXT)

	_draw_ornate_divider(Vector2(cx, DETAIL_CARD_RECT.position.y + 118.0), card_w * 0.46, C_CARD_INNER)

	# 效果标题 + 正文自动折行
	_text_center(str(entry.get("perk_title", "")), Vector2(cx, DETAIL_CARD_RECT.position.y + 142.0), 15, C_GOLD)
	var next_y := _draw_wrapped_text(str(entry.get("desc", "")),
		Vector2(x0, DETAIL_CARD_RECT.position.y + 168.0), card_w, 13, C_TEXT, 20.0)

	# 图标徽章展示（若正文较长则顺延，避免与长文案重叠）
	var icon_y := maxf(next_y + 12.0, DETAIL_CARD_RECT.position.y + 286.0)
	if not entry.has("card") and icon_y + 68.0 <= DETAIL_CARD_RECT.position.y + 438.0:
		var cell: Vector2i = entry.get("icon_cell", Vector2i(1, 2))
		for j in 2:
			var ibox := Rect2(cx - 34.0 + float(j) * 38.0, icon_y, 30.0, 30.0)
			_pixel_panel(ibox, Color(0.05, 0.055, 0.075, 0.95), accent if j == 0 else C_EDGE)
			if j == 0:
				_draw_atlas(cell, ibox.get_center(), 22.0)
			else:
				_draw_diamond(ibox.get_center(), 6.0, accent)

	# 量化数值双栏
	var footer: Array = entry.get("footer", [])
	var fy := minf(icon_y + 52.0, DETAIL_CARD_RECT.position.y + 382.0)
	if footer.size() >= 1:
		_text_center(str(footer[0]), Vector2(cx, fy), 12, accent)
	if footer.size() >= 2:
		_text_center(str(footer[1]), Vector2(cx, fy + 18.0), 12, C_MUTED)

	# 典故引文
	var qy := DETAIL_CARD_RECT.position.y + 426.0 if _has_cta_action() else DETAIL_CARD_RECT.position.y + 452.0
	_draw_wrapped_text(str(entry.get("quote", "")), Vector2(x0, qy), card_w, 12, C_MUTED, 17.0)

	# 交互操作按钮
	if _has_cta_action():
		var kind := str(entry.get("kind", ""))
		var btn_label := ""
		var btn_edge := C_GOLD
		var btn_fill := Color(0.16, 0.13, 0.08, 0.95)
		if kind == "meta":
			var def: Dictionary = entry.data
			if in_run:
				btn_label = "回廊外可铭刻此传承"
				btn_edge = C_DIM
				btn_fill = Color(0.08, 0.08, 0.10, 0.85)
			elif run.meta.can_buy(def.id):
				btn_label = "铭刻传承 · %d 余烬 [J]" % int(def.costs[run.meta.level_of(def.id)])
			elif run.meta.level_of(def.id) >= def.costs.size():
				btn_label = "已达最高重"
				btn_edge = accent
				btn_fill = Color(0.08, 0.10, 0.12, 0.90)
			elif not run.meta.req_ok(def):
				btn_label = "需先解锁前置：%s" % Data.meta_node(def.req).name
				btn_edge = C_DIM
				btn_fill = Color(0.08, 0.08, 0.10, 0.85)
			else:
				btn_label = "余烬不足（需 %d）" % int(def.costs[run.meta.level_of(def.id)])
				btn_edge = C_DEMON
				btn_fill = Color(0.12, 0.07, 0.08, 0.90)
		elif kind == "bloodline_preview":
			btn_label = "切换展示此血脉姿态 [J]"
			btn_edge = accent
			btn_fill = Color(0.08, 0.10, 0.13, 0.92)
		elif kind == "start_prompt":
			btn_label = "携刃踏入回廊 [J / F]"
			btn_edge = C_CYAN
			btn_fill = Color(0.07, 0.12, 0.15, 0.95)
		elif kind == "card_deck":
			btn_label = "收起 [J]" if entry.big.uid in run.meta.deck else "下一局带上 [J]"
		elif kind == "card_level":
			var cost: int = run.meta.card_cost(entry.big.uid)
			btn_label = "已满级" if cost < 0 else ("升级 · %d 余烬 [J]" % cost if run.meta.ember >= cost else "余烬不足（需 %d）" % cost)
			if cost < 0 or run.meta.ember < cost:
				btn_edge = C_DIM
				btn_fill = Color(0.08, 0.08, 0.10, 0.85)
		var hover := CTA_BUTTON_RECT.has_point(get_local_mouse_position())
		_pixel_panel(CTA_BUTTON_RECT, btn_fill.lightened(0.08) if hover else btn_fill, btn_edge)
		_text_center(btn_label, CTA_BUTTON_RECT.get_center() + Vector2(0, 5), 13, C_TEXT)


func _draw_tactical_map(rect: Rect2) -> void:
	_pixel_panel(rect, Color(0.04, 0.045, 0.065, 0.92), C_EDGE)
	var d: Dungeon = run.dungeon
	if d.rooms.is_empty():
		return
	var seen := d.seen_map()                     # 只画去过的房间
	var area: Rect2 = seen.area
	var span := area.size.max(Vector2.ONE)
	var avail := rect.size - Vector2(72.0, 60.0)
	var step_u := minf(minf(avail.x / span.x, avail.y / span.y), 44.0)
	var origin := rect.get_center() - area.get_center() * step_u
	var half := Vector2(9, 7) * clampf(step_u / 36.0, 0.6, 1.0)     # 房间多就画小点，露出哪几间相连
	var room_colors := [Color("#82b4e4"), Color("#9b88bb"), C_GOLD,
		Color("#9fd2a9"), Color("#e4828b"), C_CYAN, Color("#d9a6f0")]
	for link: Array in seen.links:
		draw_line(origin + Vector2(d.rooms[link[0]].cell) * step_u, origin + Vector2(d.rooms[link[1]].cell) * step_u, Color("#746b88"), 2.0)
	for way: Array in seen.exits:                # 没走过的门只露个头
		var from := origin + Vector2(d.rooms[way[0]].cell) * step_u
		draw_line(from, from + Vector2(way[1]) * step_u * 0.45, Color("#746b88"), 2.0)
	for i: int in seen.rooms:
		var box := Rect2(origin + Vector2(d.rooms[i].cell) * step_u - half, half * 2.0)
		draw_rect(box, room_colors[4 if i == d.gate else clampi(int(d.rooms[i].kind), 0, room_colors.size() - 1)])
		draw_rect(box, C_INK, false, 1.0)
		if i == d.index:
			draw_rect(box.grow(3.0), C_TEXT, false, 1.5)


func _draw_region_preview(rect: Rect2, theme_idx: int, accent: Color) -> void:
	const FLOOR_PREVIEW := [Color("#201a2d"), Color("#172421"), Color("#27231e"),
		Color("#281c1a"), Color("#18232f"), Color("#211b30"), Color("#151d2b")]
	const WALL_PREVIEW := [Color("#3a1d22"), Color("#25372e"), Color("#3a332a"), Color("#2b2622"),
		Color("#2f2740"), Color("#1f2740"), Color("#1b222b")]
	var floor_c: Color = FLOOR_PREVIEW[clampi(theme_idx, 0, FLOOR_PREVIEW.size() - 1)]
	var wall_c: Color = WALL_PREVIEW[clampi(theme_idx, 0, WALL_PREVIEW.size() - 1)]
	_pixel_panel(rect, floor_c, accent)
	var inner := rect.grow(-8.0)
	draw_rect(inner, wall_c, false, 4.0)
	# 四个方向的门位示意
	var mc := inner.get_center()
	draw_rect(Rect2(mc.x - 10, inner.position.y - 2, 20, 4), accent)
	draw_rect(Rect2(mc.x - 10, inner.end.y - 2, 20, 4), accent)
	draw_rect(Rect2(inner.position.x - 2, mc.y - 8, 4, 16), accent)
	draw_rect(Rect2(inner.end.x - 2, mc.y - 8, 4, 16), accent)
	var cell_sz := Vector2(inner.size.x / 21.0, inner.size.y / 12.0)
	var blockers := Data.theme_blockers(theme_idx)
	if blockers.is_empty() and theme_idx == 0:
		# 血石地窟固定四区石柱示意
		for pt: Vector2i in [Vector2i(4, 3), Vector2i(15, 3), Vector2i(4, 8), Vector2i(15, 8)]:
			var r := Rect2(inner.position + Vector2(pt) * cell_sz, Vector2(1, 2) * cell_sz)
			draw_rect(r, wall_c.lightened(0.25))
			draw_rect(r, accent, false, 1.0)
	else:
		for b: Rect2i in blockers:
			var r := Rect2(inner.position + Vector2(b.position) * cell_sz, Vector2(b.size) * cell_sz)
			draw_rect(r, wall_c.lightened(0.25))
			draw_rect(r, accent, false, 1.0)
	_text_center("副本房间地形概览", Vector2(rect.get_center().x, rect.end.y - 10.0), 10, Color(C_TEXT.r, C_TEXT.g, C_TEXT.b, 0.72))


func _draw_map_legend(pos: Vector2) -> void:
	var items := [
		["起点", Color("#82b4e4")],
		["战斗", Color("#9b88bb")],
		["宝箱", C_GOLD],
		["商店", Color("#9fd2a9")],
		["下层" if run.dungeon.gate >= 0 else "守卫", Color("#e4828b")],
		["休整", C_CYAN],
		["奇遇", Color("#d9a6f0")],
	]
	var x := pos.x
	for it: Array in items:
		draw_rect(Rect2(x, pos.y - 7.0, 7.0, 7.0), it[1])
		_text_left(str(it[0]), Vector2(x + 9.0, pos.y), 10, C_MUTED)
		x += 35.0


func _draw_bottom_right_hints() -> void:
	var mpos := get_local_mouse_position()
	var btns: Array
	if in_run:
		btns = [
			[ACTION_RUN_PRIMARY_RECT, "J / 点击 确认", C_CYAN],
			[ACTION_RUN_CITY_RECT, "T 返回小镇", C_GOLD],
			[ACTION_RUN_END_RECT, "R 结束游戏", C_DEMON],
			[ACTION_RUN_BACK_RECT, "ESC 返回战斗", C_MUTED],
		]
	else:
		btns = [
			[ACTION_PRIMARY_RECT, "J / 点击 确认", C_CYAN],
			[ACTION_SECONDARY_RECT, "F 进入回廊", C_GOLD],
			[ACTION_TERTIARY_RECT, ("返回小镇" if touch_mode else "ESC 返回小镇") if city_mode else "ESC 返回标题", C_MUTED],
		]
	for b: Array in btns:
		var r: Rect2 = b[0]
		var hov := r.has_point(mpos)
		_pixel_panel(r, Color(0.06, 0.065, 0.09, 0.90 if hov else 0.72),
			b[2] if hov else Color(0.28, 0.30, 0.38, 0.8))
		_text_center(str(b[1]), r.get_center() + Vector2(0, 4.5), 11, b[2] if hov else C_TEXT)


func _draw_bottom_tab_bar() -> void:
	var bar := Rect2(0.0, TAB_BAR_Y, SIZE.x, TAB_BAR_H)
	draw_rect(bar, Color(0.04, 0.043, 0.06, 0.96))
	draw_line(Vector2(0, TAB_BAR_Y), Vector2(SIZE.x, TAB_BAR_Y), Color("#4c4338"), 1.0)
	_draw_keycap("Q", TAB_Q_RECT)
	_draw_keycap("E", TAB_E_RECT)

	var mpos := get_local_mouse_position()
	for i in TABS.size():
		var r := _tab_rect(i)
		var active := i == tab_index
		var hovered := r.has_point(mpos)
		if active:
			_draw_sheen_bar(r, C_GOLD, true)
			draw_line(Vector2(r.position.x + 8, r.position.y + 1), Vector2(r.end.x - 8, r.position.y + 1), C_SHEEN_HI, 2.0)
			draw_line(Vector2(r.position.x + 8, r.end.y - 1), Vector2(r.end.x - 8, r.end.y - 1), C_SHEEN_HI, 2.0)
			_text_center(_tab_name(i), r.get_center() + Vector2(0, 6), 17, C_SHEEN_DARK)
		else:
			if hovered:
				draw_rect(r, Color(0.14, 0.145, 0.19, 0.55))
			_text_center(_tab_name(i), r.get_center() + Vector2(0, 6), 16, C_TEXT if hovered else C_MUTED)
			if i < TABS.size() - 1:
				draw_line(Vector2(r.end.x, r.position.y + 11), Vector2(r.end.x, r.end.y - 11),
					Color(0.32, 0.34, 0.42, 0.55), 1.0)


func _draw_notice_banner() -> void:
	var w := _measure(notice_text, 14) + 38.0
	var r := Rect2(480.0 - w * 0.5, 10.0, w, 30.0)
	_pixel_panel(r, Color(0.05, 0.055, 0.08, 0.94), notice_color)
	_text_center(notice_text, r.get_center() + Vector2(0, 5), 14, notice_color)


# ==============================================================================
# 通用几何与像素 UI 组件绘制辅助
# ==============================================================================
func _tab_rect(idx: int) -> Rect2:
	var start_x := 64.0
	var tab_w := 828.0 / TABS.size()
	return Rect2(start_x + float(idx) * tab_w, TAB_BAR_Y + 4.0, tab_w, TAB_BAR_H - 8.0)


func _sub_btn_rect(idx: int) -> Rect2:
	var y0 := 152.0 + float(idx) * (SUB_BTN_SIZE + SUB_BTN_GAP)
	return Rect2(16.0, y0, SUB_BTN_SIZE, SUB_BTN_SIZE)


func _list_row_rect(vis_idx: int) -> Rect2:
	var y := LIST_AREA_RECT.position.y + float(vis_idx) * (LIST_ROW_H + LIST_ROW_GAP)
	return Rect2(LIST_AREA_RECT.position.x, y, LIST_AREA_RECT.size.x, LIST_ROW_H)


func _pixel_panel(rect: Rect2, fill: Color, border: Color) -> void:
	draw_rect(rect, fill)
	draw_rect(rect.grow(1.0), C_INK, false, 1.0)
	draw_rect(rect, border, false, 1.0)
	# 四角 2x2 像素铆钉点缀
	for corner: Vector2 in [
		rect.position,
		Vector2(rect.end.x - 2.0, rect.position.y),
		Vector2(rect.position.x, rect.end.y - 2.0),
		rect.end - Vector2(2.0, 2.0),
	]:
		draw_rect(Rect2(corner, Vector2(2.0, 2.0)), border.lightened(0.25))


func _draw_sheen_bar(rect: Rect2, accent: Color, symmetric := false) -> void:
	var p := rect.position
	var s := rect.size
	if symmetric:
		var mid_x := p.x + s.x * 0.5
		var c_edge := Color(C_SHEEN_MID.r, C_SHEEN_MID.g, C_SHEEN_MID.b, 0.42)
		var c_mid := Color(C_SHEEN_HI.r, C_SHEEN_HI.g, C_SHEEN_HI.b, 0.96)
		draw_polygon(
			PackedVector2Array([p, Vector2(mid_x, p.y), Vector2(mid_x, p.y + s.y), Vector2(p.x, p.y + s.y)]),
			PackedColorArray([c_edge, c_mid, c_mid, c_edge])
		)
		draw_polygon(
			PackedVector2Array([Vector2(mid_x, p.y), Vector2(p.x + s.x, p.y), p + s, Vector2(mid_x, p.y + s.y)]),
			PackedColorArray([c_mid, c_edge, c_edge, c_mid])
		)
	else:
		var c_left := Color(C_SHEEN_HI.r, C_SHEEN_HI.g, C_SHEEN_HI.b, 0.95)
		var c_right := Color(C_SHEEN_MID.r, C_SHEEN_MID.g, C_SHEEN_MID.b, 0.30)
		draw_polygon(
			PackedVector2Array([p, Vector2(p.x + s.x, p.y), p + s, Vector2(p.x, p.y + s.y)]),
			PackedColorArray([c_left, c_right, c_right, c_left])
		)
		draw_rect(Rect2(p.x, p.y, 3.0, s.y), accent)
		draw_line(p, Vector2(p.x + s.x, p.y), C_SHEEN_HI, 1.0)


func _draw_ornate_divider(center: Vector2, half_w: float, col: Color) -> void:
	draw_line(center - Vector2(half_w, 0), center - Vector2(8, 0), Color(col.r, col.g, col.b, 0.55), 1.0)
	draw_line(center + Vector2(8, 0), center + Vector2(half_w, 0), Color(col.r, col.g, col.b, 0.55), 1.0)
	_draw_diamond(center, 3.5, col)


func _draw_diamond(center: Vector2, radius: float, col: Color) -> void:
	draw_colored_polygon(PackedVector2Array([
		center + Vector2(0, -radius),
		center + Vector2(radius, 0),
		center + Vector2(0, radius),
		center + Vector2(-radius, 0),
	]), col)


func _draw_keycap(key: String, rect: Rect2) -> void:
	_pixel_panel(rect, Color("#171923"), C_EDGE_BRIGHT)
	_text_center(key, rect.get_center() + Vector2(0, 4.5), 12, C_TEXT)


func _draw_stat_mini_icon(idx: int, c: Vector2) -> void:
	match idx:
		0: # 攻击：斜刃
			draw_line(c + Vector2(-3, 3), c + Vector2(3, -3), C_DEMON, 1.8)
		1: # 攻速：风羽/双箭
			draw_line(c + Vector2(-3, 0), c + Vector2(3, 0), C_CYAN, 1.5)
			draw_line(c + Vector2(0, -3), c + Vector2(3, 0), C_CYAN, 1.5)
		2: # 暴击：菱星
			_draw_diamond(c, 3.2, C_GOLD)
		3: # 移速：折线疾风
			draw_polyline(PackedVector2Array([c + Vector2(-3, 2), c + Vector2(0, -2), c + Vector2(3, 2)]), C_CYAN, 1.4)
		4: # 距离：双矢
			draw_line(c + Vector2(-4, 0), c + Vector2(4, 0), C_TEXT, 1.4)
		5: # 吸血：血滴菱
			_draw_diamond(c, 3.0, Color("#e26b7a"))


func _draw_atlas(cell: Vector2i, center: Vector2, size: float) -> void:
	draw_texture_rect_region(ATLAS,
		Rect2(center - Vector2.ONE * size * 0.5, Vector2.ONE * size),
		Rect2(Vector2(cell) * 64.0, Vector2.ONE * 64.0))


func _measure(text: String, size: int) -> float:
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x


func _text_left(text: String, pos: Vector2, size: int, col: Color) -> void:
	draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


func _text_center(text: String, pos: Vector2, size: int, col: Color) -> void:
	var w := _measure(text, size)
	draw_string(font, pos - Vector2(w * 0.5, 0.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


func _draw_wrapped_text(text: String, pos: Vector2, max_w: float, size: int, col: Color, line_h: float) -> float:
	var y := pos.y
	const NO_START := ["。", "，", "、", "：", "；", "！", "？", "」", "）"]
	for para: String in text.split("\n"):
		var line := ""
		for i in para.length():
			var ch := para.substr(i, 1)
			var next_line := line + ch
			if not line.is_empty() and not (ch in NO_START) and _measure(next_line, size) > max_w:
				_text_left(line, Vector2(pos.x, y), size, col)
				y += line_h
				line = ch
			else:
				line = next_line
		if not line.is_empty():
			_text_left(line, Vector2(pos.x, y), size, col)
			y += line_h
	return y
