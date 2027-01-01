# 开发记录

## 2027-01-02 复古屏幕改用家用电视色彩

- **改动**（`Godot/shaders/crt.gdshader`）：饱和度 +9%（`saturation`）；白色略偏冷（`white_tint`）；只加强本来就偏红的颜色 8%（`red_push`），灰白不会发红。三项分别设为 1、全 1、0 即回到标准色彩。
- **结果**：和标准色彩比，画面彩度主城 +13%、普通战斗房间 +10%、洞穴 +20%、葬刀蛛二阶段 +19%；红色预警圈和绿刀光仍清楚。亮度基本不变，显卡耗时仍多约 0.12 ms（RTX 4080 SUPER，1920×1080）。
- **测试**：`tests/crt_capture.gd` 在 Forward+ 四处、兼容渲染器的战斗房间和洞穴都通过。

## 2027-01-02 复古屏幕调暗，接近显像管的明暗

- **原因**：上一版只加光不减光，平均比关闭时亮 2%～4%，暗部被光晕抬起，观感偏亮。
- **改动**（`Godot/shaders/crt.gdshader`）：加入显像管明暗曲线（`crt_gamma` 2.3，标准值 2.4）；扫描线压暗的亮度只补回八成（`line_refill`）；像素洇光 0.6 → 0.4、玻璃光晕 0.3 → 0.2，大片白色里光晕再减弱。试过曲线 2.4、补回一半，画面暗 12%～21%，太暗。
- **结果**：开启后平均亮度比关闭时低：主城 4.3%、洞穴 6.6%、标题 7.7%、普通战斗房间 9.8%。显卡耗时不变，仍多约 0.12 ms（RTX 4080 SUPER，1920×1080）。
- **测试**：`tests/crt_capture.gd` 改为按比例检查亮度（开 / 关须在 0.85～1.0）；Forward+ 四处、兼容渲染器的战斗房间和洞穴都通过。

## 2027-01-01 设置新增「复古屏幕」：轻度显像管滤镜

- **原因**：想要老式显像管电视的观感，又不影响点击和像素细节。
- **效果**：像素之间互相洇光、亮处周围有玻璃光晕，加上约 300 条扫描线、淡荧光栅格和暗角，没有屏幕弯曲和闪烁。盖住场景、界面和切场景的黑场。标题页「设置」里新增「复古屏幕 开/关」，默认关，存在 `settings.cfg` 的 `display/crt`；只在 PC 提供，手机端不显示也不生效。
- **实现**：新增 `Godot/shaders/crt.gdshader` 和 `Godot/crt_filter.gd`（第 110 层）。扫描线周期取整到像素（1080p 为 4 像素），粗细均匀；压暗的部分按平均值补回。主城和洞穴自带暗角，滤镜在这两处不再叠加。
- **光晕**：分两层，都按光的强度（不是屏幕编码值）相加。电子束洇开：亮像素横向渗到左右各三个更暗的邻居；玻璃散射：取屏幕纹理的三级缩小图，叠在扫描线之后，会填进亮处附近的黑缝。两层都只往暗处加光、不扣亮处：试过取平均，灯火和刀光会变暗，看着是糊不是发光。
- **行为变化**：开着滤镜时，普通战斗房间改为按窗口分辨率渲染（平时是 600 行再放大），否则扫描线跟着放大会忽粗忽细；像素画风不变，文字会更清楚。关着时和以前一样。设置页多一行，「返回」下移 36 单位。
- **性能**：RTX 4080 SUPER、1920×1080 全屏，显卡耗时中位数（关 → 开）：主城 5.09 → 5.21 ms，洞穴 3.41 → 3.53 ms，普通战斗房间 0.02 → 0.14 ms。
- **测试**：新增 `tests/crt_capture.gd`，同一画面关、开各拍一张，并检查设置项的点击、存档、读回和返回；亮度偏差过大（着色器编译失败会整屏变白）判失败；`--bench` 量耗时。Forward+ 和兼容渲染器都通过；Forward+ 下光晕让画面平均亮 2%～4%。`migration_smoke`、`key_layout_test`、`data_system_test`、`town_ui_test` 通过。
- **待验证**：没有在低端显卡和 4K 屏上实测。

## 2027-01-01 葬刀蛛换成逐帧像素图，重算落脚与跃斩落地特效

- **画面**：葬刀蛛改播逐帧像素图（8 朝向 × 11 个动作，共 3816 帧，1 点 = 2 单位），不再需要 Spine 运行库。新增 `Godot/spiders2d/reaper_sprites.gd`、`reaper_sprites.gdshader` 和素材目录 `Godot/spiders2d/reaper_px/`（`frames.bin` 13.7 MB，播到哪帧解哪帧）；`enemies.json` 的 `reaper.sprites` 指定用哪套图。旧骨架 `spiders2d/reaper/` 保留：葬刀蛛大卡的虚影还在用。
- **落脚**：每只脚从离地变为踩实的那一帧由新模型逐帧算出（`frames.json` 的 `steps`），尘土放在那一帧的脚尖下；行走、出招、投技都适用，走路按 8 个朝向各算一套。
- **跃斩**：起跳时六只脚各蹬起一团尘土；落地时六只脚同一帧踩实，各炸三团，震波圈和伤害圈同心（落点 `leap_to`）。二阶段砸地、刺空卡刀时刀尖处也有尘土。
- **刀光与二阶段**：刀光按镰刀实际轨迹画；二阶段镰刀渗毒变绿，背上的刀不变。投技时主角钉在新镰刀尖上。
- **影子**：按新模型的肚子、胸、头尺寸投影并连成整块，跳起时中间不再断开。
- **受击判定**：影子和分部位判定改读新模型的关节（`reaper.poses`），跟着画面走。倍率没改；侧后方约 120° 处原来算腹部，现在算腿。伤害、范围、时间表、冷却都没动。
- **文档**：`docs/spine-runtime.md` 说明葬刀蛛本体不再依赖 Spine。
- **导出**：`export_presets.cfg` 三个预设的 `include_filter` 加入 `spiders2d/reaper_px/*.bin`。
- **测试**：`spider_reaper_test` 新增逐帧解码、落脚与落地时刻对齐检查；`spider_reaper_view_test` 改测逐帧图和特效次数；新增 `spider_reaper_fx_capture.gd` 实机抓帧。`spider_reaper_test`、`spider_reaper_view_test`、`data_system_test`、`spider_colossus_test`、`hp_scale_test`、`counter_test`、`soul_cards_test`、`migration_smoke` 全部通过。

## 2026-12-31 构建 v2.19（versionCode 120）

- **版本**：`Godot/export_presets.cfg` 升至 `version/code=120`、`version/name="2.19"`、Windows `2.19.0.0`。本版包含：修复怪物（重点葬刀蛛）攻击前摇也能被反击弹反。
- **构建产物**：
  - `apk/冷刃回廊.apk`：138,607,844 B，md5 `3af05dd99e7047187e744eea9c132902`，`--export-debug "Android"`，aapt2 确认 versionCode 120 / versionName 2.19，仅 arm64-v8a，已删除 `.idsig`，签名校验通过。
  - `exe/冷刃回廊.exe`：252,069,272 B，md5 `bbc10a4fe2a45daca6ad37fba67fa064`，`--export-release "Windows Desktop"`，版本资源 2.19.0.0，需与同目录 `libspine_godot.windows.template_release.x86_64.dll`（1,728,000 B，md5 `65b966f1ba52782609fadaff546013f4`）一起使用。
- **验证**：`counter_test`、`migration_smoke`、`data_system_test`、`hit_feel_test`、`spider_reaper_test` 通过；构建日志无 SCRIPT ERROR。

## 2026-12-31 修复怪物攻击前摇也能被反击弹反

- **原因**：`_counter_enemy_attack_active()` 之前把敌人的整个出招阶段都当成"攻击判定开着"——葬刀蛛只要进入 `phase == 1` 就算可弹反，而它剪刀前摇 0.75 秒、直刺/横扫前摇 0.4 秒起，判定体一靠近就提前触发反击；负岳蛛看整个 `phase == 1`（含震地起跳/落石/钻地前摇）、小蜘蛛看整个 `phase == 2`（含吐丝施法）、守卫/冲锋兽则干脆默认 true，同样会在前摇被弹反。
- **修法**（`Godot/run.gd`）：
  - 葬刀蛛：严格按 `spider_boss.json` 的 `hit_on → hit_off` 事件窗口判定，前摇、走位、收势与已经打出去（`fired`）的招都不算；窗口前留 `COUNTER_HIT_LEAD = 0.06s` 提前量，覆盖守卫接触检查先于敌人更新的一帧。
  - 负岳蛛：只有冲锋途中（`charge_run`）和砸地/落地/咬的伤害事件附近（`slam` / `land` / `bite` 前 0.06s 到后 0.12s）算；前摇、蓄力、落石、钻地不算，`shed` 仍排除。
  - 小蜘蛛：吐丝/吐毒不按本体攻击算（飞行弹体照旧由子弹判定拦截）；近战单次挥击只在 `release` 命中帧附近算；扑击在冲到 25% 之后才算；喷火在真正开始跳伤害（0.15s）之后才算。
  - 士兵只在 `phase == 2` 且 `contact <= 0`（这一刀还没打出去）时算；守卫/女皇只在扑击 `phase == 2` 或落地砸击余波时算；冲锋兽蓄力 `phase == 1` 不算，冲锋途中或贴身接触未进冷却才算；普通接触怪在接触冷却中不算。
- **测试**：`counter_test.gd` 新增葬刀蛛（前摇 0.2s 不触发/判定体不接触、命中窗口 0.70s 触发并接触、0.90s 收势不触发）、小蜘蛛前摇/扑击、负岳蛛震地前摇/落石/冲锋/落地窗口、士兵/守卫/冲锋兽前摇用例；`counter_test`、`migration_smoke`、`data_system_test`、`hit_feel_test`、`spider_reaper_test` 全部通过，0 个 SCRIPT ERROR。已在 v2.19 构建。

## 2026-12-31 构建 v2.18（versionCode 119）

- **版本**：`Godot/export_presets.cfg` 升至 `version/code=119`、`version/name="2.18"`、Windows `2.18.0.0`。本版包含：普通攻击挥砍中可随时按反击打断。
- **构建产物**：
  - `apk/冷刃回廊.apk`：138,599,652 B，md5 `5e495007a31b19350c1905732e08d87c`，`--export-debug "Android"`，aapt2 确认 versionCode 119 / versionName 2.18，仅 arm64-v8a，已删除 `.idsig`，签名校验通过。
  - `exe/冷刃回廊.exe`：252,067,144 B，md5 `e20f54265dbc464bc86087019a776862`，`--export-release "Windows Desktop"`，版本资源 2.18.0.0，需与同目录 `libspine_godot.windows.template_release.x86_64.dll`（1,728,000 B，md5 `65b966f1ba52782609fadaff546013f4`）一起使用。
- **验证**：`counter_test`、`migration_smoke`、`data_system_test`、`hit_feel_test` 通过；构建日志无 SCRIPT ERROR。

## 2026-12-31 普通攻击挥砍中可随时按反击打断

- **改动**（`Godot/run.gd`）：`_can_start_counter()` 不再要求 `not swing.active`；新增 `_cancel_swing_for_counter()`，在 `_start_counter()` 起手瞬间中断当前普攻挥砍，清空本刀待结算命中列表、取消追击与蓄力标记并停止刀光，随后同一帧直接进入反击蓄力，不用等攻击动作播完。被中断的那一刀不会在之后补结算伤害；蓄力、判定体、突进、收招硬直、闪避、受击、隐身等原有拦截条件不变。
- **测试**：`counter_test.gd` 新增「普攻中途按反击」用例（当帧进入 `COUNTER_CHARGE`、`swing.active` 关闭、待命中列表清空、被取消的一刀不补伤害、反击蓄力继续）；`counter_test`、`migration_smoke`、`data_system_test`、`hit_feel_test` 全部 PASS，0 个 SCRIPT ERROR。已在 v2.18 构建。

## 2026-12-31 构建 v2.17（versionCode 118）

- **版本**：`Godot/export_presets.cfg` 升至 `version/code=118`、`version/name="2.17"`、Windows `2.17.0.0`。本版包含：暂停界面 PC/手机按键布局设置、反击·突进斩滑行结束后不再锁操作。
- **构建产物**：
  - `apk/冷刃回廊.apk`：138,599,652 B，md5 `f13542c4347a558c592127500f59709f`，`--export-debug "Android"`，aapt2 确认 versionCode 118 / versionName 2.17，仅 arm64-v8a，已删除 `.idsig`，v2/v3 签名校验通过。
  - `exe/冷刃回廊.exe`：252,066,504 B，md5 `dc7ab321099c2490ac9e603818af18d8`，`--export-release "Windows Desktop"`，版本资源 2.17.0.0，需与同目录 `libspine_godot.windows.template_release.x86_64.dll`（1,728,000 B，md5 `65b966f1ba52782609fadaff546013f4`）一起使用。
- **验证**：构建前 `counter_test`、`migration_smoke`、`data_system_test`、`hit_feel_test`、`key_layout_test`（PC/手机）全部 PASS；构建日志无 SCRIPT ERROR。

## 2026-12-31 修复反击·突进斩滑行结束后仍锁操作

- **原因**：`COUNTER_DASH` 状态按 40 帧（1.333 秒）整段锁定输入，但位移在 `dash_move_time = 0.42` 秒就已完成；剩余约 0.91 秒（约 27 帧）只是随挥表演，期间 `tick()` 清空移动/闪避/攻击等输入，所以滑行停止后既走不动也闪不了。
- **修法**（`Godot/run.gd`）：突进位移结束（`counter_time >= 0.42s`）后不再死锁——有移动 / 闪避 / 攻击 / 反击 / 技能 / 宝物 / SP 输入时立即 `_abort_counter()` 收掉剩余随挥并照常执行该输入，同时把剩余无敌收束到 0.08 秒；没有输入时仍继续把 40 帧随挥播完，不硬截断动画。起手蓄力、前向判定体、收招硬直期间仍保持完全锁定。
- **测试**：`counter_test.gd` 新增位移结束前仍锁定（60Hz 下锁定到 0.42 秒）、0.42 秒后方向输入可立即移动、闪避输入可立即闪出且无敌随滑行结束；`counter_test`、`migration_smoke`、`data_system_test`、`hit_feel_test`、`key_layout_test`（PC/手机）全部 PASS，0 个 SCRIPT ERROR。尚未构建。

## 2026-12-31 暂停界面新增「按键布局」设置（PC / 手机）

- **入口**：暂停面板（`Main.gd` 的 `_draw_pause()`）新增「按键布局」按钮，面板加高并重排三个按钮；点击进入全屏布局编辑页，顶部有「重置默认」「完成」，`Esc` / 手机返回键只退出编辑不清除暂停。
- **电脑端**：可拖动 HUD 上的「宝物（N）」「反击 · 突进斩（F）」与 3 个技能槽；位置以左上角存 `user://settings.cfg` 的 `[layout_pc]`（`treasure`、`counter`、`skill_0..2`）。PC 输入判定、HUD 绘制与 `_skill_slot_at()` 都改读 `_pc_treasure_rect()` / `_pc_counter_rect()` / `_skill_rect()`，拖动后点击热区同步移动。
- **手机端**：可拖动摇杆、斩、闪、SP、宝、反、暂停 7 个触屏按钮；位置以中心点存 `[layout_mobile]`（`pad`、`atk`、`dash`、`charge`、`treasure`、`counter`、`pause`）。`touch_controls.gd` 把原按键坐标常量改成运行时布局变量（常量保留为默认值），命中检测与绘制都走新坐标；主城交互键跟随攻击键，快速移动左右箭头按原偏移跟随。布局编辑开启 `layout_edit_mode` 时只上报指针拖拽，不会误触反击/攻击等按钮。
- **编辑体验**：细线框/细圈标出默认位置；按住按钮拖动实时跟手，边界夹取在屏幕内（顶部避开工具条）；松手自动保存，重启后 `_load_layout_settings()` 读回；「重置默认」立即恢复当前端默认并保存。编辑期间屏蔽移动/攻击/暂停解除，避免拖按钮时误操作。
- **测试与验证**：
  - 新增 `Godot/tests/key_layout_test.gd`：PC 与手机两条路径分别验证暂停面板包含入口、拖动跟手、热区/旧位置失效、边界夹取、保存后重读、重置默认、完成/退出键关闭；手机额外验证编辑时不触发反击、主城交互与快速移动箭头跟随攻击键。两次运行均 PASS（`--headless` 与 `--touch`）。
  - 新增 `Godot/tests/key_layout_capture.gd` 实机抓帧（PC/手机各 4 张：暂停菜单、默认布局页、拖动后布局页、应用中 HUD/触屏界面），日志 0 个 SCRIPT ERROR，截图确认无文字/按钮重叠。
  - 回归通过：`data_system_test`、`migration_smoke`、`hit_feel_test`、`attack_token_test`、`treasure_smoke_test`、`counter_test`、`jux_phantom_test`、`jux_blink_test`、`qi_collision_test`、`hp_scale_test`、`floor1_rules_test`、`soul_cards_test`、`town_ui_test`。
  - 本次尚未升版本号或重新构建 APK/EXE（已在 v2.17 构建）。

## 2026-12-31 反击·突进斩接入游戏 + 打击感配平 + 构建 v2.16（versionCode 117）

- **反击按钮与状态机**（动作走 `game-action-workflow` 的 `counter-dash` 任务，`Counter_Charge` 30 帧 / `Counter_Guard` 20 帧 / `Counter_Dash` 40 帧，已由用户确认采用）：
  - PC 新增 `F` 键（`&"counter"`）与 HUD「反击 · 突进斩」按钮（`COUNTER_BUTTON=Rect2(82,160,216,36)`，位于宝物按钮下方），鼠标按住 HUD 按钮与按住 `F` 等价且不会同时触发出刀；按钮上实时显示蓄力倒计时 / 判定窗 / 突进斩 / 收招硬直与进度条。
  - 手机端新增「反」圆钮（`COUNTER_CENTER=(732,278)`，`COUNTER_RADIUS=40`），支持按住、松手与状态小字/进度环，位置避开宝物、闪避与蓄力键。
  - `Godot/run.gd`：新增 `COUNTER_NONE/CHARGE/GUARD/DASH/RECOVERY` 五态。按下起手锁定 8 向朝向（`qi_octant_angle` + `_fan_angle`），按住蓄力最多 1 秒（30 帧）；松手进入 20 帧前向判定体（前伸 16–54px，半径 24px），撞到弹体/处于出手判定的敌人/贴身接触型敌人攻击判定即弹反成功并切入 40 帧带位移突进斩（0.42 秒走完 150px，路径判定窗口 0.03–0.55 秒、半径 30px）；突进全程无敌并清空击退，路径上每个敌人只吃一次伤害。判定体到期未命中直接结束；按住满 1 秒未松开则进入 15 帧（0.5 秒）收招硬直，期间不生成判定体。
  - 蓄力期间被正面/任何方向攻击命中：打断反击、正常播受击动画并锁操作 0.36 秒；判定体只拦正面/侧前方来刀（`_counter_blocks_hit()` 点积 ≥ -0.05），背后命中照常受伤并中断；突进状态所有伤害直接免疫。葬刀蛛/负岳蛛只在 `phase == 1` 出招时才算可弹反攻击判定，走位阶段不会被误弹；负岳蛛遁地/僵直/蜕壳炸石时不可弹反。
  - `hurt_player()` 新增来源坐标参数并补齐 `run.gd` 子弹/落石/通用近战/士兵/首领与 `spider_ai.gd`、`reaper_ai.gd`、`colossus_ai.gd` 的调用点；`knock_player()` / `gore_player()` 对突进直接放行，对其他反击态中止反击。
- **反击数值与打击感**（配置在 `Godot/data/moves.json` 顶层 `counter`，经 `DataRegistry.counter_config()` 校验读取）：
  - 伤害 40、重量 2.2（落在 `materials.json` `impact.tiers` 的 heavy 档：顿帧 ×1.55、震屏 ×3.2、碎屑 ×2.0、重量声压低）、击退 250、位移 150px / 0.42s、判定体 16–54px / 半径 24、路径判定半径 30 / 0.03–0.55s。
  - 弹反成功走 `material_hit("shield", weight 1.35, crit=true)`：盾牌材质基础顿帧 0.06s ×1.55 = 约 93ms，20 颗火星 ×2.0 碎屑与盾牌重响，另叠 3.4 强度 / 0.16 秒重震；同时播放 `counter_parry` / `counter_dash` 动作音效与「反击」飘字。
  - `Godot/data/hero_sounds.json` 追加 5 条音效（复用已有 ogg）：`counter_charge`（蓄力起手）、`counter_guard`（判定体展开）、`counter_parry`（弹反）、`counter_dash`（突进旋斩）、`counter_timeout`（收招硬直）；`Godot/data/README.md` 补 `counter` 段字段说明。
- **表现**（`Godot/battlefield.gd`）：蓄力/判定/收招复用 `swordsman-charge-breath.png`（30 帧）、突进复用 `swordsman-charge-slash.png`（40 帧），按 `counter_angle` 取 8 向行；突进铺 4 层衰减残影 + 流线速度线；判定体画前向双层光弧与两端卡口刻度；弹反瞬间画星芒与扩散环；突进斩画随动作展开的旋斩弧光；主角阴影、朝向与隐身轮廓同步反击分支，特效绘制在角色与敌人上层。
- **测试与验证**（Godot 4.8）：
  - 新增 `Godot/tests/counter_test.gd`：配置加载、蓄力锁朝向/站定、松手 20 帧判定体自然结束、正面弹反触发突进（40 伤害且只吃一次、位移 150px、全程无敌）、判定体直接拦截正面伤害、背后命中照常受伤、首领走位不算攻击判定、蓄力被打断入受击锁 0.36s、按满 1 秒不进判定体并走 15 帧收招硬直；PASS。
  - 回归通过：`data_system_test`、`hit_feel_test`、`migration_smoke`（含 27760 次门检查）、`attack_token_test`、`treasure_smoke_test`、`jux_phantom_test`、`jux_blink_test`、`qi_collision_test`、`hp_scale_test`、`floor1_rules_test`、`spider_combat_test`、`spider_reaper_test`（166 项 0 失败）、`spider_colossus_test`（1418 项 0 失败）、`demon_rage_pursuit_test`、`demon_heavy_shop_test`、`cavern_layout_test`、`soul_cards_test`（911 项 0 失败）、`town_ui_test`。
  - 新增 `Godot/tests/counter_capture.gd` 实机抓帧（`--fixed-fps 60`，8 张 960×600 截图）：蓄力 0.68s、判定 0.08s、弹反 0.00s、突进 0.14s/0.34s、结束与收招硬直全部按状态机切换，敌人受到 40 伤害且 `counter_dash_hits == 1`，日志无 SCRIPT ERROR。
- **版本与构建**：`Godot/export_presets.cfg` 升至 `version/code=117`、`version/name="2.16"`、Windows `2.16.0.0`。
  - `apk/冷刃回廊.apk`：138,574,748 B，md5 `bdd2cff9a57b682f1e54fa1300de987a`，`--export-debug "Android"`，aapt2 确认 versionCode 117 / versionName 2.16，仅 arm64-v8a，已删除 `.idsig`。
  - `exe/冷刃回廊.exe`：252,055,144 B，md5 `5584ddd8303364006caf4c19350ed657`，`--export-release "Windows Desktop"`，版本资源 2.16.0.0，需与同目录 `libspine_godot.windows.template_release.x86_64.dll`（1,728,000 B，md5 `65b966f1ba52782609fadaff546013f4`）一起使用。

## 2026-12-31 取消连击机制 + 猎杀幼蛛血量上调 + 暴击/冷却小卡接入 + 构建 v2.15（versionCode 116）

- **取消连击机制**：`Godot/run.gd` 移除 `combo` / `combo_time` 状态、击杀叠层、3.5 秒倒计时与 +4% 伤害加成；`_damage_multiplier()` 改为只返回 `player.damage`，不再有击杀后的连击增伤。存档快照不再写入这两个字段，旧存档中的残留字段读取时忽略。`tests/data_system_test.gd` 的存档往返断言同步去掉连击计数。
- **猎杀幼蛛血量上调**：`Godot/data/enemies.json` 的 `spider_basic.hp` 由 12 上调为 20（第一层深度 0，不触发每层 +38% 成长，实际进房 20 血）。
- **暴击率与冷却缩减卡牌接入小卡牌**：
  - 两张定稿卡图复制进 `Godot/assets/cards/`（`small_crit.png` / `small_cooldown.png`，1024×1536，已导入）。
  - 原 `hunt` 冷却小卡改为「冷却」：`effect` 改为「冷却缩减 -15%」、`art` 指向 `res://assets/cards/small_cooldown.png`，冷却 -15% 数值不变。
  - 新增 `crit`「暴击」小卡：售价 12，`effect`「暴击率 +8%」，`art` 指向 `res://assets/cards/small_crit.png`，修饰词 `crit +0.08`。小卡规则只强化插着的那张大卡：`soul_cards.gd` 的 `skill_of()` 汇总 `crit`，`_hurt()` 用 `player.crit + skill.crit` 判定该大卡技能暴击，`skill_text()` 显示「暴击 +8%」。
  - `data_registry.gd` 的 `SMALL_CARD_STATS` 增加 `crit`；小卡条目支持可选 `name` 覆盖显示名（`hunt` 显示「冷却」、`crit` 显示「暴击」）；`data/README.md` 同步说明。小卡池从 6 张变为 7 张，商店与战斗房掉落按原随机逻辑自动包含。
  - 测试：`tests/data_system_test.gd` 断言小卡 7 张、两张卡面路径/名称/效果；`tests/soul_cards_test.gd` 增加暴击小卡只作用于宿主大卡、技能文本显示、技能暴击按暴击伤害结算的断言。
- **验证**（Godot 4.8）：`data_system_test`、`soul_cards_test`（911 项 0 失败）、`migration_smoke`、`hit_feel_test`、`spider_combat_test`、`spider_reaper_test`（166 项 0 失败）、`spider_colossus_test`（1418 项 0 失败）、`cavern_props_test`、`cavern_layout_test`、`town_ui_test`、`treasure_smoke_test`、`jux_phantom_test`、`jux_blink_test`、`demon_rage_pursuit_test`、`hp_scale_test`、`floor1_rules_test`、`attack_token_test`、`qi_collision_test` 均通过。
- **版本与构建**：`export_presets.cfg` 升至 `version/code=116`、`version/name="2.15"`、Windows `2.15.0.0`。
  - `apk/冷刃回廊.apk`：138,545,760 B，md5 `c3d44ac4f40e3d1bd40c956433617c26`，aapt2 确认 versionCode 116 / versionName 2.15，仅 arm64-v8a，已删除 `.idsig`，包内含两张小卡压缩纹理。
  - `exe/冷刃回廊.exe`：252,035,912 B，md5 `7728e304b0584dd155e1f3f70046e5e3`，版本资源 2.15.0.0，需与同目录 `libspine_godot.windows.template_release.x86_64.dll`（1,728,000 B，md5 `65b966f1ba52782609fadaff546013f4`）一起使用。


## 2026-12-31 打击感材质重排 + 并入怪物落点改版 + 构建 v2.14（versionCode 115）

- **打击感材质性格**：按「血肉更顿、硬物更脆」重排 13 种材质。
  - `Godot/combat_feedback.gd`：`_hold_of()` 统一读取材质自己的 `stop_duration`（原来 `flesh` / `metal` 被硬编码到全局 0.090 / 0.110，材质表调了不生效）；重调基础顿帧：血肉/死肉 0.110、甲壳 0.095、骸骨 0.085、木/轻甲/石 0.075、重甲 0.070、盾牌/晶体 0.060、陶器 0.055、蛛丝/灵体 0.050。招式重量档（0.6 / 1.0 / 1.2 / 1.55）、暴击 +20ms、击杀 +30ms、200ms 上限和 0.12s 连扫四成不变。大劈砍血肉 171ms，砍重甲 109ms（不大于月斩砍血肉 110ms）；盾牌格挡 60ms。
  - 新增 `jolt_amp` / `jolt_hz` / `shake_time`：血肉 1.30 / 9Hz、死肉 1.30 / 8Hz、甲壳 1.00 / 13Hz、骸骨 0.85 / 18Hz、木 0.80 / 15Hz、重甲 0.55 / 28Hz、轻甲 0.65 / 24Hz、盾 0.60 / 22Hz、石 0.35 / 30Hz、晶体 0.70 / 30Hz、陶 0.55 / 22Hz、蛛丝 0.50 / 8Hz、灵体 0.40 / 6Hz；`jolt_of()` 从统一 15Hz 方波硬抖改为余弦衰减，只动画面不改判定。
  - 震屏 `shake_scale` 血肉/死肉 1.0、甲壳/骸骨/石 0.85、轻甲 0.80、重甲 0.75、木 0.70、盾 0.65、晶体 0.60、陶 0.55、蛛丝/灵体 0.35；持续时间乘 `shake_time`（重甲 0.65、盾 0.60、石 0.80、灵体 0.45）。Boss 砸地等独立 `trigger_shake` 不变。
  - `Godot/data_registry.gd` 材质加载白名单透传 `jolt_amp` / `jolt_hz` / `shake_time`，否则 JSON 字段不会进入运行时材质表。
  - 测试：`tests/hit_feel_test.gd` 新增材质性格断言（同重量下血肉顿帧 > 重甲 1.4 倍、血肉震屏幅度/时长 > 重甲、血肉颤动幅度 > 重甲且频率更低、重击重甲不高于轻击血肉）；`tests/migration_smoke.gd` 旧的 90/110ms 期望改为 110/70ms，补上连扫窗口清零。
- **并入怪物落点改版（上一对话的未提交改动）**：
  - `Godot/data/dungeon.json`：第一层 `spawn_budget` 8–10 → 4–6，`spider_basic` 增加 `max: 5`；洞窟 `wake_distance` 330 → 260、`wake_group` 130 → 85。
  - `Godot/run.gd`：进房首波刷怪改为 `_spawn_position(player.pos, SPAWN_SAFE_DISTANCE=230, true)`，新增 `SPAWN_SECTORS=8` 与 `SPAWN_SECTOR_CAPS=[1,2,99]`，绕玩家八扇区轮流放怪，逐级放宽后仍无空位才退回 170 距离逐格扫描；新增 `_spawn_sector_open()` / `_spawn_sector_of()`。
  - `tests/spider_combat_test.gd` 第一层名额范围期望同步为 4–6。
- **验证**（Godot 4.8）：`hit_feel_test`、`migration_smoke`、`data_system_test`、`spider_combat_test`（含名额与战斗）、`spider_reaper_test`（166 项）、`spider_colossus_test`（1418 项）、`soul_cards_test`、`treasure_smoke_test`、`jux_phantom_test`、`jux_blink_test`、`hp_scale_test`、`attack_token_test`、`floor1_rules_test`、`cavern_layout_test`、`cavern_props_test`、`qi_collision_test`、`demon_rage_pursuit_test`、`town_ui_test` 全部通过；6 组原速/4× 慢放对照预览已先行确认。
- **版本**：`export_presets.cfg` 升至 `version/code=115`、`version/name="2.14"`、Windows `2.14.0.0`。
- **构建产物**：
  - `apk/冷刃回廊.apk`：138,479,800 B，md5 `a25277caa218eda83a49fec03326b6b8`，`--export-debug "Android"`，aapt2 确认 versionCode 115 / versionName 2.14，仅 arm64-v8a，已删 `.idsig`。
  - `exe/冷刃回廊.exe`：251,959,824 B，md5 `971c465e844cb5a39cde5be09720b488`，`--export-release "Windows Desktop"`，版本资源 2.14.0.0，需与同目录 `libspine_godot.windows.template_release.x86_64.dll`（1,728,000 B，md5 `65b966f1ba52782609fadaff546013f4`）一起使用。


## 2026-12-31 商店道具更新（裂魂护腕/凝霜沙漏）+ 合并 GitHub 灵魂卡牌与打击感重做 + 构建 v2.13（versionCode 114）

- **商店道具替换**：`Godot/data/items.json` 中 `long_bracer`「长臂护腕 · 攻击距离 +16%」改为 `crit_bracer`「裂魂护腕 · 暴击伤害 +30%」（价格 12）；`snow_boots`「踏雪靴 · 移速 +12%」改为 `frost_hourglass`「凝霜沙漏 · 主动技能冷却 -15%」（价格 10）。
- **暴击伤害与冷却缩减系统**：`Godot/run.gd` Player 新增 `crit_damage`（初始倍率 2.0）与 `cooldown_reduction`（上限 60%）；新增 `cooldown_multiplier()` / `dash_cooldown_total()`，闪避与宝物冷却均乘冷却倍率（SP 化魔时长不受影响）；普攻、幻影、灵魂卡牌技能（`soul_cards.gd`）暴击均改读 `player.crit_damage`；存档读写同步。`Main.gd` 手机端闪避冷却圈改用 `run.dash_cooldown_total()`；`pc_hub_ui.gd` 角色面板「移速/距离」改为「暴伤/冷却」；`tests/data_system_test.gd` 断言同步。
- **合并 GitHub origin/master（18ab836）**：带入灵魂卡牌（大小卡）系统、大卡 Boss 虚影「横剪/冲锋」、负岳蛛遁地后出招随机性、打击感重做（真闪白、分轻重顿帧、碎屑粒子、打击声换真实录音并去鼓声）与过时测试修正。本地改动与远端仅在 `Godot/run.gd` 普攻暴击一处冲突，已合并为同时使用 `player.crit_damage` 与 `move.weight`；`soul_cards.gd` 技能暴击倍率同步改读 `player.crit_damage`。
- **验证**（Godot 4.8 无界面）：`data_system_test`、`migration_smoke`、`soul_cards_test`（907 项）、`hit_feel_test`、`treasure_smoke_test`、`jux_phantom_test`、`hp_scale_test` 全部通过。
- **版本**：`export_presets.cfg` 升至 `version/code=114`、`version/name="2.13"`、Windows `2.13.0.0`。


## 2026-12-31 打击感重做：真闪白、分轻重的顿帧、碎屑粒子，打击声换成分层混音

- **原因**：玩家反馈每次砍起来声音都差不多，也看不到闪白、顿帧和粒子。逐帧截图查实：
  - 闪白是把贴图颜色乘 1.5 倍，黑色的蜘蛛乘完还是黑的，等于没有。
  - 火花和血只有 25 像素上下、0.11～0.18 秒，大多被主角挡住。
  - 顿帧有，但月斩和大劈一样长，震屏、声音也一样。骷髅的骨架在顿帧里还在动。
  - 每种材质 3 个变体出自同一配方，频谱相似度大多 0.87～0.95，音高只浮动 ±2%，所有招式共用。
- **轻重分档**（`Godot/data/materials.json` 新增顶层 `impact`）：`moves.json`、`demon_moves.json` 每招新增 `weight`，落进擦伤、轻、中、重四档，统一放大材质自己的顿帧、震屏、碎屑、刀痕，切得动的材质再叠一层刀切声；暴击、击杀再加一层。血肉顿帧：轻 90 ms、中 108 ms、重 140 ms，最长 200 ms。影袭、大卡技能、幻影、中毒跳血各有轻重（`run.gd`、`soul_cards.gd` 的常量）。
- **横扫一群不卡**：顿帧刚停 0.12 秒内又扫到别的怪，只停四成；以前每只都停满，会连着卡。
- **闪白**：强度藏在绘制颜色的红通道（`SpiderArt.pack_flash()`），由 `shaders/hit_flash.gdshaderinc` 拆出来混成纯白，不受灯光影响。大房间用 `cavern/entities.gdshader`，单屏房间新增 `shaders/entity_flat.gdshader`。先全白 0.05 秒，到 0.12 秒退完；Boss 六成，石质、盾牌挡下时四成左右。
- **定住时**：挨打的怪沿刀的方向来回颤，骷髅骨架也停住。命中处软的划一道长口子，硬的迸十字星。
- **碎屑**（新增 `Godot/hit_debris.gd`）：血滴、火星、碎块、灵光、丝缕，按材质的 `debris` 配。有重力，会弹，血落地留一小片血迹，2.4 秒后消失。同屏最多 220 粒、48 片血迹。
- **打击声**：每种材质 6～9 个变体，全部取自 CC0 真实录音（见下面三条），音高浮动 ±7%；再按招式轻重、暴击、击杀各叠一层。只有暴击的刀鸣和普攻破风声由本机 Stable Audio 3 出（`art/spider-2d/tools/fx/sfx/impact.py`，不在仓库里），破风声从 3 个变体换成 6 个。打击声走单独的 `Hit` 总线，带限幅器。
- **石、木、骨、陶改用真实录音**：玩家试听后说砍石头和砍木头太像，要求以真实为准。旧做法叠了太多料，两者的频率重心都在 300 Hz 上下。现在每个变体是 Freesound 录音（CC0，共 18 条）里的一下，只切头去尾、调响度，小件录音放慢到 0.66～0.84 倍：石头 9 个（金属砸岩石、剑砍石头、手斧砍石头）、木头 8 个（斧头劈柴）、骨头 6 个、陶器 6 个。来历见 `art/spider-2d/sfx-src/SOURCES.md`，剪法见 `impact.py` 的 `CUTS`（都不在仓库里）。
- **重甲、轻甲、盾牌也改用真实录音**：取自 OpenGameArt 的 Medieval sound effects（CC0），各 8 个变体。重甲是钉头锤砸刀身，放慢到 0.76 倍；轻甲是刀刃对刀刃；骷髅的盾是木板包铁边，所以盾牌用刀刃砍木柄、木柄撞刀身，以前按铁盾做是错的。
- **血肉、甲壳、蛛丝、晶体、灵体也改用真实录音**：按拟音师的做法找替身，取自 Freesound（CC0，17 条）。血肉和死肉 8 个（刺水果和鸡腿肉、刀刺卷心菜），甲壳 8 个（毛巾里砸核桃、掰蟹腿），蛛丝 6 个（扯魔术贴、撕布），晶体 7 个（敲冰加水晶碗余音，滤掉冰面往下滑的「啾」），灵体 6 个（吹灭蜡烛，加放慢的撕布声当火苗的呼气）。灵体以前比别的材质轻 4～10 dB，现在一样响。
- **去掉鼓声，叠加层改成刀切声**：玩家反馈每种材质都带一声像鼓的低音。查出是重招、击杀的叠加层里有一个音高下滑的正弦（鼓机底鼓的做法），160 Hz 以下占 82% 的能量。现在轻、中、重三档叠的是刀切声，击杀叠撕裂声，都取自上面的录音，参考《对马岛之魂》突出锋利、不靠闷击的做法。叠加层新增 `cut_only`，材质新增 `cuttable`，只给血肉、死肉、甲壳、蛛丝叠；切不动的材质，重招和击杀靠把材质声放得更低、更响来表现（`crit`、`kill` 可写 `pitch`、`volume_db`）。
- **材质声切掉低频**：110 Hz 以下多是桌子和话筒的闷响，一律切掉；木头、陶罐切到 260、220 Hz，免得重招放慢后又成了「咚」。
- **主角三个声音也去掉鼓声**：化魔启动、化魔下砸、主角受伤原来是模型按「低音轰鸣」「沉闷重击」出的，160 Hz 以下最高占九成。改用已有的真实录音重配：启动是放慢的撕纸板、撕布加吹蜡烛（火蹿起来），3 个变体；下砸是放慢的砸石头加碎瓦渣，由 3 个变体加到 4 个；受伤是骨裂加衣服撕开，由 3 个加到 6 个。播放音量不变。
- **接口变化**：`material_hit` 信号多了 `weight`、`crit`、`killed` 三个参数，监听它的函数要收齐 8 个；`damage_enemy()` 末尾多一个可选的 `weight`。
- **验证**（Godot 4.8）：
  - 新增 `tests/hit_feel_test.gd`（分档、连扫、闪白、碎屑上限、叠加声）和 `tests/hit_feel_capture.gd`（真实出招逐帧截图）。大劈砍小蜘蛛的顿帧由 4 帧变为 7 帧，月斩仍是 4 帧；蛛巢和单屏房间里 6 种怪、9 种打法改动前后对照过。
  - 无界面通过：`data_system_test`、`migration_smoke`、`hit_feel_test`、`spider_reaper_test`、`spider_colossus_test`、`spider_combat_test`、`soul_cards_test`、`cavern_props_test`、`cavern_layout_test`、`town_ui_test`、`treasure_smoke_test`、`jux_phantom_test`、`jux_blink_test`、`demon_rage_pursuit_test`、`hp_scale_test`、`floor1_rules_test`、`attack_token_test`、`qi_collision_test`。开窗口通过：`demon_heavy_shop_test`、`spider_reaper_view_test`、`cavern_flow_test`。`spider_reaper_test`、`cavern_props_test` 的监听函数随信号补了参数。
  - 碎屑满员 220 粒时，模拟 0.11 ms、绘制中位数 0.19 ms（RTX 4080 SUPER 电脑）。实战录音峰值 -0.8 dB，没有削波。
  - 换成真实录音后重跑通过：`hit_feel_test`（新增两类断言：刀切声只给切得动的材质叠；每条打击声按游戏里最慢的速度播放，160 Hz 以下不得超过三成）、`data_system_test`、`migration_smoke`、`spider_reaper_test`、`spider_colossus_test`、`spider_combat_test`、`soul_cards_test`、`cavern_props_test`。引擎内录全部 13 种材质的轻、中、重、击杀共 65 下，峰值 -1.0 dB，没有削波。
  - 换主角三个声音后重跑通过：`hit_feel_test`（低频检查加上这三个）、`data_system_test`、`migration_smoke`、`demon_rage_pursuit_test`、`jux_phantom_test`、`soul_cards_test`、`hp_scale_test`、`floor1_rules_test`。引擎内录音低频最多占 13%，比砍怪声低 2～4 dB。
- **待验证**：声音只做了频谱、起音和响度的测量，像不像、好不好听要玩家试听；手机上的帧时间没测；还没有打包新版本。

## 2026-12-30 两项过时的蓄力测试改成 SP 化魔规则

- **原因**：v2.11 取消了蓄力，`treasure_smoke_test`（1 处）和 `jux_phantom_test`（2 处）还在断言能蓄力，一直失败。只改测试，游戏代码不变。
- **`Godot/tests/treasure_smoke_test.gd`**：隐身烟雾下砸前按 SP 不能化魔、也不消耗积满的 SP；下砸后立刻能化魔，且不打断隐身。
- **`Godot/tests/jux_phantom_test.gd`**：按住旧蓄力键，主角和幻影都不蓄力；主角化魔后「并列」不中断，幻影晚 0.5 秒才变身。
- **验证**（Godot 4.8 无界面）：两项测试通过；在独立副本里把相关代码改坏 5 种写法，新断言全部报错。

## 2026-12-30 合并 master（v2.05～v2.12）到卡牌分支，卡牌适配 100 血制与 SP 化魔

- **原因**：`master` 已更新到 v2.12（100 血制、新刀光、取消剑气与龙族、SP 化魔），与卡牌分支在 5 个文件上冲突，推送后无法直接合入。
- **冲突处理**：
  - `Godot/run.gd`：`tick()` 末尾两边各加了一个参数，合并后顺序为 `sp_pressed`、`skill_pressed`；`Pickup` 保留两种卡牌拾取物。
  - `Godot/Main.gd`：手机按键改用 SP 逻辑，保留 16:9 触点换算；技能槽、卡牌弹窗与新血条、SP 条都保留，去掉已取消的气息条。
  - `Godot/pc_hub_ui.gd`：典籍页去掉奇遇，保留卡牌页；`Godot/data_registry.gd`：沿用抽出的 `_make_modifiers()`，生命上限默认封顶改为 334。
- **卡牌适配（`Godot/data/cards.json`）**：「厚生」由生命上限 +1 改为 +34（封顶 334）；剑气已取消，「阔气」（剑气宽度 +10%）换成「久怒」（血怒时间 +12%），词条不再接受 `wave_width`。
- **文档**：`README.md` 操作表的「蓄力剑气」改为「化魔（SP）」；`Godot/data/README.md` 更新词条可用属性。
- **验证**（Godot 4.8）：
  - 无界面通过 15 项：`soul_cards_test`（907 项）、`data_system_test`、`migration_smoke`、`hp_scale_test`、`spider_colossus_test`、`spider_reaper_test`、`spider_combat_test`、`town_ui_test`、`floor1_rules_test`、`attack_token_test`、`jux_blink_test`、`qi_collision_test`、`demon_rage_pursuit_test`、`cavern_layout_test`、`cavern_props_test`。
  - 开窗口通过 5 项：`cavern_flow_test`、`demon_heavy_shop_test`、`spider_reaper_view_test`、`town_life_test`、`town_sky_test`；电脑与触屏布局、两招虚影 6 个朝向截图检查。
  - 未通过 2 项：`treasure_smoke_test`（1 处）、`jux_phantom_test`（2 处），断言的都是已取消的蓄力；在未合并的 `master` 上失败相同，本次没有改。

## 2026-12-30 两张大卡改用「横剪」「冲锋」，释放时身上现出 Boss 虚影

- **原因**：上一条里两张大卡的技能是占位。现在定为葬刀蛛的横剪、负岳蛛的冲锋，释放时像从异世界把那只 Boss 召来：只有出招的头和前爪现出实形，后面的身体用粒子过渡掉。
- **行为变化**：
  - 葬刀蛛大卡「横剪」：起手 0.32 秒，打身前 180°、半径 150，伤害 70，冷却 9 秒。葬刀蛛的头和两把镰刀在主角身前现形，张开再合上，合上的那一刻才算打中。
  - 负岳蛛大卡「冲锋」：起手 0.30 秒，朝瞄准方向冲出 250（途中无敌、不接受操作），撞到的敌人各挨一次六成伤害并被推向两边，到头砸地打半径 125、伤害 55，冷却 12 秒。撞墙、撞上没碎的卵或被抓住时当场砸地，不会穿墙。
  - 虚影起手时粒子从身后聚过来，冲锋时沿路留下，打完后头和爪子也碎成粒子散掉。
  - 「回响」对冲锋只再砸一次地；「范围」同时加宽冲锋的路线。起手和冲锋时主角转向要打的方向。
- **改动**：
  - 新增 `Godot/spiders2d/boss_phantom.gd`、`phantom_pixel.gdshader`：借 Boss 自己的骨架、动作、声音和地面特效画虚影，分核心（头、前爪）和身体两层，身体离头越远碎得越稀，再加一群会动的粒子。带着大卡时在镇上就把骨架读好；没装 Spine 运行库时照旧只画范围圈。
  - `Godot/soul_cards.gd`：技能分 `fan` / `charge` 两种，新增冲锋的位移、沿途判定和收尾；`Godot/run.gd` 在主角位移那一步推进冲锋。
  - `Godot/battlefield.gd`：画虚影与冲锋路线，有虚影时范围圈调淡；`Godot/spiders2d/reaper_troop.gd` 加 `bones_of()`。
  - `Godot/data/cards.json`、`Godot/data_registry.gd`：技能加 `kind`、冲锋参数和 `phantom`，读取时校验动作名、事件名和特效 id。`README.md`、`Godot/data/README.md` 补说明。
- **验证**（Godot 4.8）：
  - 无界面 16 项通过：`soul_cards_test`（新增冲锋的位移、沿途与终点判定、撞墙、回响、换房间）、`data_system_test`（新增虚影动作校验）、`migration_smoke`、`town_ui_test`、`spider_reaper_test`、`spider_colossus_test`、`spider_combat_test`、`treasure_smoke_test`、`floor1_rules_test`、`attack_token_test`、`jux_blink_test`、`jux_phantom_test`、`qi_collision_test`、`demon_rage_pursuit_test`、`cavern_layout_test`、`cavern_props_test`。
  - 开窗口 5 项通过：`cavern_flow_test`、`spider_reaper_view_test`、`demon_heavy_shop_test`、`town_life_test`、`town_sky_test`。
  - 两招各 6 个朝向、每个朝向 6 个时刻截图检查；摆姿势与粒子更新平均每帧 0.7 毫秒（不含绘制）。
- **待确认**：数值是占位；主角自己还没有专属的放技能动作；声音只确认了会触发，没有试听；没有在真机上试过。

## 2026-12-30 灵魂卡牌（大小卡）系统雏形

- **原因**：要一套局内外都有积累的构筑：大卡来自 Boss、带一个主动技能和 3 个随机词条、能带出局外养成；小卡来自房间结算和商店、只强化它插着的那张大卡的技能、每局清空。先做能玩的雏形，立绘、词条、数值都是占位。
- **规则**：
  - 最多带 3 张大卡，每张插 2 张小卡。同名大卡同局只带 1 张，所以眼下两只 Boss 最多带 2 张、插 4 张小卡，第 3 个位子要等新 Boss。
  - 葬刀蛛掉「葬刀剪」（身前 180°，冷却 9 秒），负岳蛛掉「负岳震」（周身一圈，冷却 12 秒）。打守关 Boss 必掉，有空位当场装上；忘了捡，过门时自动收走。
  - 普通战斗房清完有 30% 概率掉一张小卡，商店固定摆一张。身上没有大卡时既不掉也不卖。换下来的小卡留在原地，可以再插到别处。
  - 通关、阵亡、关窗、放弃断点都会把本局得到的大卡收进收藏；中途主动放弃不保留，与余烬一致。小卡一律清空。
  - 局外用余烬升级大卡（20 / 40 / 70 / 110，最高 5 级），每级技能伤害 +15%。
- **改动**：
  - 新增 `Godot/data/cards.json`（规则、8 个词条、2 张大卡、6 张小卡）与 `Godot/data_registry.gd` 的读取校验；`HUB_TAB_COUNT` 改为 7，新增 `HUB_PANEL_TABS`，卡牌页在主城没有对应建筑。
  - 新增 `Godot/soul_cards.gd`：局内的装备、插槽、抽卡、技能释放、断点存取。抽卡用独立随机源，同种子的房间和战斗不变；技能打两只蜘蛛 Boss 走部位判定，石甲照样挡。
  - 新增 `Godot/card_art.gd`：立绘入口，`art` 留空时画砂岩占位。
  - `Godot/run.gd`：`Mode.CARD` 弹窗、两种拾取物、掉落与上架、各结算点统一走 `_settle()`；`Godot/meta.gd`：存档加 `cards` / `deck`；`Godot/dungeon.gd`：地上的卡进断点存档。
  - `Godot/Main.gd`：1 / 2 / 3 放技能，屏幕下方技能槽，得卡与插卡弹窗，结算页显示带回几张；`Godot/battlefield.gd`：掉落物和技能范围；`Godot/touch_controls.gd`：不要钱的东西按钮写「拾取」。
  - `Godot/pc_hub_ui.gd` 加「卡牌」页（带 / 养 / 小），`Godot/town/town_ui.gd` 加入口按钮。
  - 顺带修正：手机画布为 16:9 时界面居中右移 53.5 像素，触点没有换算，点弹窗按钮会偏。现在在 `Main.gd` 读入触点时统一换算。
  - `docs/剧情设定稿-血石山.md`：「大卡词条数由品质决定」改为固定 3 个随机抽取；`README.md`、`Godot/data/README.md` 补操作与字段说明。
- **验证**（Godot 4.8）：
  - 无界面：新增 `soul_cards_test.gd` 892 项，失败 0；`data_system_test`、`migration_smoke`（商店件数断言改为带着大卡时多一张）、`town_ui_test`、`spider_reaper_test`、`spider_colossus_test`、`spider_combat_test`、`treasure_smoke_test`、`floor1_rules_test`、`attack_token_test`、`jux_blink_test`、`jux_phantom_test`、`qi_collision_test`、`demon_rage_pursuit_test`、`cavern_layout_test`、`cavern_props_test` 通过。
  - 开窗口：`cavern_flow_test`、`spider_reaper_view_test`、`demon_heavy_shop_test` 通过；电脑与 `--touch` 两种布局截图检查了技能槽、弹窗、结算页和卡牌页，按键 1 与带偏移的触点都能放出技能、点中插槽。
- **待确认**：词条池、数值和掉率、升级方式、壁画与小故事都还没定；没有在真机上试过。
## 2026-12-30 恢复普通形态第三下普攻「大劈」（不放剑气）+ 构建 v2.12（versionCode 113）

- **第三下普攻回归**：`data/moves.json` 恢复第三段 `wave`（显示名「大劈」，31 帧 / 1.0333s，命中 f19–f22，伤害 32、范围 190° / 64px、击退 150、冷却 1.1s），普通形态连段恢复为「月斩 → 横抹 → 大劈」。
- **仍然无剑气**：第三下只保留近战大劈判定与 `Regular_C` 动作，不发射剑气弹体；蓄力剑气、龙族普攻剑气、满蓄释放动画、幻影剑气均保持关闭。
- **文案**：主城图鉴兵刃/凡刃预览/招式说明恢复三段连斩描述并注明大劈不放剑气。
- **测试**：`data_system_test`、`migration_smoke` 通过，并校验第三下不产生剑气。
- **构建**：版本号升至 `version/code=113`、`2.12`；APK `137,505,349 B`（md5 `7b1d014b0d98fe30e757236c7dda145c`，aapt2 确认 versionCode 113 / versionName 2.12）；EXE `250,948,408 B`（md5 `414a5efc620af5a3cfb4c2863e3c1f1e`，2.12.0.0，需同目录 Spine DLL）。

## 2026-12-30 取消魔息龙息与剑气体系 / 龙族暂时下放 / 新增 SP 化魔系统 + 构建 v2.11（versionCode 112）

- **取消魔息与龙息**：移除气息累计、60 阈值觉醒、事件加减气息与 HUD 气息条；奇遇选项改为生命等实际收益。
- **取消剑气类技能**：普攻改为「月斩 → 横抹」两段；停用蓄力放剑气、龙族普攻剑气、满蓄释放动画与幻影复制剑气；旧存档飞行剑气不再恢复；下架霜纹符（剑气加宽），血怒符保留并继续生效。
- **龙族暂时下放**：主城图鉴龙族预览卡、目标卡、传承页 D1~D4 隐藏并禁购，旧存档龙族读档回凡刃；魔族重击四连、影袭、M1~M4 保留。
- **不再生成奇遇房**：副本生成阶段关闭 EVENT 房。
- **SP 系统**：K / 右键 / 手机按钮改为 SP 键；血条下方新增 Seedream SP 槽（暗铁雕花框 + 血气填充）；击杀 20 只积满，按下化魔 30 秒并自动血怒（复用魔族觉醒横幅）；变身期间不累计，结束后清空重新计数；血怒符与 M2 可延长血怒时长。
- **同步远端**：合并 GitHub `493256f`（蛛巢高物遮挡层石柱发黑/错位/遮挡提前失效修复）。
- **构建**：版本升至 `version/code=112`、`2.11`；APK `137,505,349 B`（md5 `5a2ed34317485a3434bb3f5bb5aa282a`，aapt2 确认 versionCode 112 / versionName 2.11）；EXE `250,948,008 B`（md5 `4573882e39441b979c26e268344afc12`，2.11.0.0，需同目录 `libspine_godot.windows.template_release.x86_64.dll`）。

## 2026-12-30 隐身烟雾轮廓改冷蓝反光描边（方案 A）+ 构建 v2.10（versionCode 111）

- **隐身描边（`Godot/shaders/stealth_rim.gdshader`）**：旧版纯黑框（`#040306`、radius 1.6、α 0.95）改为方案 A 冷蓝反光细边：`rim_color=(0.62,0.85,1.0)`、radius 1.15px、α 0.58，另加 12 方向采样的淡外柔晕（`glow_alpha 0.20`、`glow_radius 3.0`）；仍只画人物外轮廓、不覆盖本体，隐身本体不透明度保持 20%。
- **预留开关（`Godot/battlefield.gd`）**：新增 `stealth_body_opacity := 0.0`（>0 时覆盖隐身本体不透明度下限，A+C 方案用 0.38），当前保持 0.0。
- **验证**：xvfb+opengl3 实机抓帧对比 现状 / A / A+C（下砸瞬间、烟雾扩散中、消散三个时段），确认 A 方案冷蓝细边在深色地砖与灰烟上轮廓清晰且无黑框。
- **版本**：`export_presets.cfg` 升至 `version/code=111`、`version/name="2.10"`、Windows `2.10.0.0`。
- **构建产物**：`apk/冷刃回廊.apk`（md5 `a816a70cd4a98c8f8602b61ebf13768d`，versionCode 111 / versionName 2.10）；`exe/冷刃回廊.exe`（md5 `70fa7328be5d04c9a82cb30cf6fd8103`，2.10.0.0，需与同目录 `libspine_godot.windows.template_release.x86_64.dll` 一起使用）。


## 2026-12-30 普攻刀光第三代重做（双插槽真实挥砍逐帧挤出扇形拖尾）+ 游戏内刀光统一 + 构建 v2.09（versionCode 110）

- **推翻旧刀光**：删除 `Godot/blade_trail_fx.gd`、`Godot/shaders/blade_trail.gdshader`（旧双插槽 40px 外扩/预采样整段弧表/月牙参数化体系）及 `armed_motion.gd` 中 Old Trail 插槽/缓存/采样函数；不再外扩剑尖。
- **新刀光 `Godot/blade_slash_fx.gd` + `Godot/shaders/blade_slash.gdshader`**：
  - 绑死 `hand_R/Moonlit` 武器本地双插槽：剑柄 `(0,0,0)`、剑尖 `(0,0.08536,-0.757)`（真实刀尖），3D 正交相机投影换算为游戏像素（`SIZE.x/CAMERA_SIZE`，减 `ANCHOR`）。
  - 不改动作速度（原 30fps 逐帧踩点，无时间变速）；`ArmedMotion.sample_blade_arc()` 每帧在 `[上一帧动画时间 → 当前帧动画时间]` 按 1/4 动画帧细分采样真实插槽，`BladeSlashFx` 将「剑柄→剑尖」线段逐段挤出扇形网格（内缘=剑柄轨迹、外缘=剑尖轨迹），采样点固定在世界屏幕坐标，收招/中断后定格 0.14s 从起手端向刃端蚀刻淡出（最多保留 4 道）。
  - 线条平滑：每帧对整条历史轨迹做 Chaikin 角切平滑 ×2（端点与当前刀线不动）；shader 用高斯柔带刃线（rim/rim_core/edge）+ 低频柔丝 + 外柔晕，内缘柔化透明。
  - 图层：作为 `battlefield` 子节点绘制在战场 `_draw` 之上（主角之上、地板之上），无 `show_behind_parent`。
- **游戏内刀光统一到新系统（`Godot/battlefield.gd`）**：普通三连（月斩/横抹/剑气）、魔族重击四连（`HEAVY_ACTIVE_RATIO = [0.7727,0.6667,0.8095,0.6071]`，沿用 `run.blade_tint()` 猩红/龙族金色调色）、「并列」幻影（独立 `_phantom_slash_fx`，青蓝色、整体不透明度 0.55）全部改由 `BladeSlashFx` 绘制；删除幻影的旧 `katana.draw_smear` 绘制；仅 `--classic-idle` 2D 回退保留旧程序化挥砍。
- **测试与验证**：`data_system_test`、`migration_smoke`、`attack_token_test`、`jux_phantom_test` 通过；xvfb+opengl3 实机抓帧确认普通三连（含血脉调色）、魔族重击四连红扇面、八向连段正常，刀光位于主角上层。
- **版本**：`export_presets.cfg` 升至 `version/code=110`、`version/name="2.09"`、Windows `2.09.0.0`。
- **构建产物**：`apk/冷刃回廊.apk`（131 MiB，md5 `e7dece1a09bfbbc5e6a8df9c7572e126`，aapt2 确认 versionCode 110 / versionName 2.09，无 tools/tmp 残留）；`exe/冷刃回廊.exe`（239 MiB，md5 `a2e3aadebc06c442a373179eebee4cec`，版本资源 2.09.0.0，需与同目录 `libspine_godot.windows.template_release.x86_64.dll` 一起使用）。


## 2026-12-29 普攻刀光重做：弧线平滑 + 起手缓入 + 大劈收招压缩 + 收招后 0.1s 留场 / 0.2s 流体消散 + 剑尖插槽前伸 40px + 构建 v2.08（versionCode 109）

- **弧线平滑（`Godot/blade_trail_fx.gd`）**：绑骨后的刀光轨迹先做 3 点二项式平滑（权重 0.25/0.5/0.25，首尾不动），再按向心 Catmull-Rom（α=0.5）高密采样，并按累计弧长均匀重采样为 30 段；内外弧共享平滑中线和法线，解决绑骨后弧度不规则。
- **起手不透明度缓入（`Godot/armed_motion.gd`）**：所有普攻（Regular_A/B/C 与 Heavy_A–D 共 7 个剪辑）统一使用 `pow(ramp, 2.2)`，起手 f0 为 0%、收招前 100%，收招帧起清空并归零；修复满蓄等非 ATTACK 分支未归零 `blade_trail_opacity` 的问题。
- **第三击大劈收招缩短（`Godot/armed_motion.gd`、`Godot/data/moves.json`）**：`Regular_C` 的 f0–f22 不变，f23–f30 线性映射源 f24.375–f41（f30 即源末帧 f41）；招式时长 1.4s→1.0333s（31 帧），同步调整 `contact_start/contact_end/wave_release/cooldown`，源 GLB 剪辑仍 42 帧。
- **收招刀光留场与流体消散（`Godot/blade_trail_fx.gd`、`Godot/shaders/blade_trail.gdshader`、`Godot/battlefield.gd`）**：取消旧版“冻结残影”，改为收招后最后一帧网格在场固定留 0.1 秒，随后 0.2 秒内由 `wipe` uniform 从起点拖尾向刃口呈流体擦除（沿弧噪声 + 下垂流纹 + 柔化前沿）；最多同时保留 4 道，不随角色移动。刀光改为每道独立 `MeshInstance2D` 子节点，修复 `_draw()` + `ArrayMesh.surface_set_material` 路径下冻结后 shader uniform 不更新的问题。
- **刀光剑尖插槽前伸（`Godot/armed_motion.gd`）**：`BladeTipSocket` 由实际刀尖 `(0,0.085,-0.757)`（距刀柄约 44.6px）沿刀身方向前伸 40px 至 `(0,0.1612,-1.4361)`（距刀柄约 84.6px），新增 `CAMERA_SIZE=2.733333`、`TRAIL_TIP_EXTEND_PX=40.0` 换算；刀身长度不变，刀光外缘随采样末端外扩。
- **测试与验证**：`tests/armed_combat_scene.gd` 的 `_check_clip_timing` 拆为源剪辑帧 `[14,17,42]` 与招式帧 `[14,17,31]`；`data_system_test`、`migration_smoke`、`attack_token_test`、`jux_phantom_test`（headless）与 `demon_heavy_shop_test`（xvfb+opengl3）此前回归通过。实机抓帧验证普攻三连 60fps 时间线（月斩→横抹→剑气）、八向连段、收招留场 0.1s/流体消散 0.2s 与剑尖前伸前后对比；xvfb+opengl3 抓帧渲染正常。
- **版本**：`Godot/export_presets.cfg` 升至 `version/code=109`、`version/name="2.08"`、Windows `2.08.0.0`。
- **构建产物**：
  - `apk/冷刃回廊.apk`：137,234,597 B，md5 `13cb8861e55ee73768793216ab31630e`，`--export-debug "Android"`，aapt2 确认 versionCode 109 / versionName 2.08，仅 arm64-v8a，无 tools/tmp 残留，已删除 `.idsig`。
  - `exe/冷刃回廊.exe`：250,680,120 B，md5 `a8d25ab1b29ab08c4d8ab121657b7ab6`，`--export-release "Windows Desktop"`，需与同目录 `libspine_godot.windows.template_release.x86_64.dll`（1.7 MB，md5 `65b966f1ba52782609fadaff546013f4`）一起使用，版本资源 2.08.0.0。

## 2026-12-29 怪物总体伤害下降 50% + 构建 v2.07（versionCode 108）

- **怪物输出统一减半（主角 100 血制与回复/吸血数值不变）**：`Godot/data/enemies.json` 基础伤害 14~34 → **7~17**（wisp/caster/corpse/splitter/五种小蜘蛛 8、charger/skeleton 13、mini 7、guardian/boss/岩甲/葬刀蛛/负岳蛛 17）；深度成长 +12%/层不变，`damage_cap` 50→**25**；燃烧 1.66→**0.83**/跳、中毒 2.0→**1.0**/跳；施法者子弹与 BOSS 弹幕固定伤害 8.0→**4.0**（`run.gd`）。招式内 `damage` 字段仍为 ×`enemy.damage` 的倍率，随基准自动减半。
- **默认值与图鉴**：`data_registry.gd` 缺省敌人伤害 16→8、`damage_cap` 50→25；`pc_hub_ui.gd` 图鉴缺省上限与文案同步为 25。
- **测试**：`hp_scale_test` 改为断言「100 血池 + 怪物 7~17 / 上限 25 / 血石 BOSS 17 / 固定弹道 4.0」；`spider_combat_test` 喷火预期按减半后伤害调整。`data_system_test`、`migration_smoke`、`spider_reaper_test`、`spider_colossus_test` 回归通过。
- **版本**：`export_presets.cfg` 升至 `version/code=108`、`version/name="2.07"`、Windows `2.07.0.0`；已构建 APK / EXE / Spine DLL。


## 2026-12-29 100 血制数值换算 + 透视烟雾动画替换 + 隐身黑框轮廓 + 构建 v2.06（versionCode 107）

- **100 血制（`Godot/run.gd`、`data/*.json`、`data_registry.gd`）**：主角初始生命统一上调到 **100**（`PLAYER_HP_BASE=100`、`HEART_POINTS=34`、`PLAYER_HP_HARD_CAP=334`、`BLOOD_VIAL_HEAL=34`、`PLAYER_HP_SCALE=100/3`）；敌人基础伤害 14~34（wisp/caster/corpse/splitter 16、charger/skeleton 26、mini 14、guardian/boss/岩甲/葬刀蛛/负岳蛛 34），深度伤害上限 50，燃烧 1.66/跳、中毒 2.0/跳；血瓶/休息/下一层/坚盾每级/铁护心 +34（铁护心 cap 334），事件 ±34（负面下限 34）；血怒命中回血 3.0、自损 1.84/s 下限 4.0；吸血按 100/3 折算；默认敌人伤害 16、`damage_cap` 50、道具 `cap` 334。`pc_hub_ui` 图鉴上限文案同步为 50。
- **崩溃存档迁移 v3（`run.gd`）**：`to_crash_save_dict` 的 `version` 2→3；`restore_from_crash_save` 对 v1（旧 3 格血制）按 100/3 一次换算 `player.hp/max_hp`、`enemies[].damage`、`bullets[].damage`，对 v2（50 血制）统一 ×2；迁移结果写回 `meta.crash_run` 并标 `version=3`，防止二次放大。`tests/data_system_test` 补 v1 与 v2 两条迁移断言。
- **烟雾动画重制（24° HD-2D 透视）**：按蛛巢俯角重做 `assets/fx/smoke_seedream_sheet.png`（4×2、每格 96×96、8 帧、1.0 秒、帧时序 ticks `[2,4,4,4,4,4,4,4]`），灰色硬边像素烟团，贴地横向椭圆扩散并向上隆起；已替换进游戏并通过 xvfb 实机裂隙实拍验证。
- **隐身黑框轮廓（`battlefield.gd` + `shaders/stealth_rim.gdshader`）**：新增 `StealthRim` 子节点与边缘描边 shader，主角隐身（20% 透明）时沿当前姿态（ArmedMotion / 蓄力序列 / 蓄力斩 / 2D 剑士）贴图外缘绘一圈黑色描边、不覆盖人物内部；非隐身与闪避消失期间隐藏。
- **测试**：`hp_scale_test`（100 血制全套数值）、`data_system_test`（v1/v2 存档迁移）、`treasure_smoke_test`（烟雾贴图 + 隐身黑框轮廓）、`floor1_rules_test`（血瓶 +34）、`migration_smoke`（半心 17 伤害）、`spider_combat_test`（100 血池）、`spider_reaper_test`、`spider_colossus_test` 等 headless 回归通过；xvfb+OpenGL 实机截图核对 100/100 血条、新烟雾 8 帧动画与隐身黑框轮廓。
- **版本**：`export_presets.cfg` 升至 `version/code=107`、`version/name="2.06"`、Windows `file_version/product_version="2.06.0.0"`。


## 2026-12-29 主角 50 血制数值换算 + 暗黑奇幻雕花血条 UI 接入 + 构建 v2.05（versionCode 106）

- **50 血制口径（`Godot/run.gd`）**：主角初始生命由旧 3 格改为 **50 点**（`PLAYER_HP_BASE=50`、`HEART_POINTS=17`，1 旧格≈17 点、`PLAYER_HP_HARD_CAP=167`、换算倍率 `PLAYER_HP_SCALE=50/3`）。
  - **敌人基础伤害**（`Godot/data/enemies.json`）：旧 0.4~1.0 → 7~17（wisp/charger 8/13、caster/corpse/splitter 8、mini 7、skeleton 13、guardian/boss/岩甲/葬刀蛛/负岳蛛 17、五种小蜘蛛 8/17），深度成长 +12%/层不变，`damage_cap` 1.5→25.0；招式里的 `damage`（喷火 0.16、毒液 0.8、葬刀蛛/负岳蛛各段 0.25~1.5 等）仍是 ×`enemy.damage` 的倍率不换算；施法者子弹与 BOSS 弹幕由固定 0.5 → 8.0。燃烧 0.05→0.83/跳（0.5s）、中毒 0.06→1.0/跳（0.8s）。
  - **血石地窟通用 BOSS 近战**（`run.gd` 进 BOSS 房处）：原先硬编码 `boss.damage = 1.0` 覆盖，改取数据表基准 `Data.enemy(BOSS).damage`（17 点、不吃层数成长），接触 17 / 砸地 19.6~23 点。
  - **回复类**：血瓶 / 休息点 / 下一层 / 铁护心 均 +17（铁护心 cap 167 并回满）；局外「坚盾」每级 +17；奇遇事件 HP ±17（负面事件下限 17）。
  - **血怒**：命中回血 0.09→1.5；每秒自损 0.055→0.92，血量下限 0.12→2.0。
  - **吸血**：吸血指环 +5% 按 50 血制折算（`damage × lifesteal × PLAYER_HP_SCALE`），保持旧 3 格血制下的回血占比。
  - **默认值**（`Godot/data_registry.gd`、`run.gd`）：敌人缺省伤害 8.0、`damage_cap` 缺省 25.0、道具修饰符 `cap` 缺省 167.0，`add_cap_heal` 在 cap≤0 时回退 167。
  - **崩溃存档 v1→v2**（`run.gd`）：`version` 1→2；读取 v1 存档时把主角 `hp/max_hp`、`enemies[].damage`、`bullets[].damage` 按 50/3 四舍五入迁移（玩家剑气 `waves` 不换算），迁移结果标 `version=2` 并回写内存缓存，避免同一快照二次迁移；迁移后 hp≤0 清档回新鲜开局。
- **血条 UI 接入**（Seedream 5.5 生成素材）：新增 `Godot/assets/ui/hp_bar_frame.png`（1024×171 暗黑奇幻金属荆棘雕花框）与 `hp_bar_fill.png`（1024×128 血色流光填充）；`Godot/Main.gd` 新增 `_draw_player_hp_bar()`：血条面板加宽为 60,18,300×44，框体画在 (102,23,222×37)，按槽位归一化 `(0.0802,0.2992,0.8393,0.4705)` 裁切填充贴图，`hp/max_hp` 比例实时裁切、空血不画填充，数字「当前/上限」压在槽内右侧（浅色字 + 深色阴影描边），显示取整 `ceil(hp-0.001)`；「生命」标签、龙息条位置不变。PC hub 敌人图鉴「接触伤害」改整数显示、描述由旧「最高 1.5 倍」改为「伤害上限 25 点」。
- **测试**：新增 `Godot/tests/hp_scale_test.gd`（50 血池/坚盾 2 级 84、16 种敌人伤害 7~17、深度成长 8.96 与封顶 25、血石第 3 层通用 BOSS 近战 17、wisp 接触实测扣 8、吸血 16×5%×50/3、血怒 0.92/s 与 2.0 下限、事件 ±17、铁护心 50→67 与 150→167 回满）；同步更新 `data_system_test`（50/50、吸血折算断言）、`migration_smoke`（`hurt_player(8.5)` → 41.5 血）、`spider_combat_test`（50.0）、`floor1_rules_test`（血瓶 +17）、`spider_reaper_test`（迷宫用例血池 3.0→50.0、归一化用例补注释）。
- **审核（子 Agent 只读审核 → 修复 → 复审 PASS）**：首轮发现 1 major（血石通用 BOSS 1.0 漏改）+ 5 minor（hub 文案 1.5 倍残留、葬刀蛛测试旧血池、迁移未回写缓存、缺数值回归断言、CHANGELOG），修复后复审 PASS；报告见 `/home/user/Doubao/chats/38461835732423170/hp_audit_report.md`。
- **验证**：headless 回归 `hp_scale_test`、`data_system_test`、`migration_smoke`、`floor1_rules_test`、`spider_reaper_test`（166 项 0 失败）、`spider_combat_test`、`spider_colossus_test`（1400 项 0 失败）、`attack_token_test`、`jux_blink_test`、`jux_phantom_test`、`treasure_smoke_test`、`qi_collision_test`、`cavern_layout_test`、`cavern_props_test`、`town_ui_test` 全部通过；xvfb + OpenGL 实机 HUD 截图核对 50/50、26/50、7/50、0/50、67/67、167/167 六种状态（`/home/user/Doubao/chats/38461835732423170/hp_bar_ingame_check.png`）。
- **版本**：`export_presets.cfg` 升至 `version/code=106`、`version/name="2.05"`、Windows `file_version/product_version="2.05.0.0"`。
- **构建 v2.05**：
  - `apk/冷刃回廊.apk`：137,213,808 B，md5 `2f96c169c126d76384e4fd3c353a63dd`，`--export-debug "Android"`，aapt2 确认 versionCode 106 / versionName 2.05，含 `hp_bar_frame.png / hp_bar_fill.png` 导入资源，仅 arm64-v8a，无 tools/tmp 残留。
  - `exe/冷刃回廊.exe`：250,669,824 B，md5 `d04826a358a2e7ece50dbd9b86fec625`，`--export-release "Windows Desktop"`，需与同目录 `libspine_godot.windows.template_release.x86_64.dll` 一起使用，版本资源 2.05.0.0。

## 2026-12-29 合并 GitHub 新内容（负岳蛛 / 第三层守关 / 新像素画法 / 母蛛隐身修复）并重新构建（v2.04，versionCode 105）

- **合并远端 `c26ca97`（PR #18，Maxiia）**：带入重型 Boss 负岳蛛及第三层守关、两只 Boss 与主角的新像素画法、母蛛待机/走路隐身修复（`COVER_ONLY` 避免遮挡裁边）、葬刀蛛规则与普攻场景测试修复；仅 `CHANGELOG.md` 有文本冲突，已保留双方全部条目。
- **回归**：`qi_collision_test`、`floor1_rules_test`、`data_system_test`、`migration_smoke`、`attack_token_test`、`cavern_layout_test`、`spider_colossus_test`（1400 项 0 失败）、`spider_reaper_test`（166 项 0 失败）全部通过；v2.03 的龙族穿透剑气 X 光剪影在合并后保留。
- **版本**：`export_presets.cfg` 升至 `version/code=105`、`version/name="2.04"`、Windows `file_version/product_version="2.04.0.0"`。


## 2026-12-29 龙族穿透剑气被高物遮挡时显示 X 光白色半透明剪影（v2.03，versionCode 104）

- **剑气 X 光（`Godot/battlefield.gd`）**：复用现有 `_xray` 层与 `xray.gdshader`（白色半透明 0.55）。`_refresh_over` 在检测敌人之余，遍历 `run.waves`：`wave.pierce` 为真且 `cavern.covers(wave.pos, radius * 1.2)` 有遮挡时显示 `_xray`；新增 `_qi_xray_covered(wave)` 与发光槽 `cover_cut` 共用同一遮挡判定，`_draw_qi_xray(on)` 在被高物挡住的位置用与发光槽同一格贴图、同一像素矩形、同一 `fade` 再画一遍，由 `xray.gdshader` 仅保留 `cover_tex` 盖住的像素并输出白色半透明剪影。普通不穿透剑气、小怪 X 光与主角遮挡逻辑不变；残辉/消散同样跟随 `fade` 淡出。
- **测试**：`qi_collision_test`、`floor1_rules_test` 通过；xvfb + OpenGL 实机截图确认龙族剑气飞到高物（石墙/柱子）后，被挡住部分显示为白色半透明月牙剪影、位置与贴图重合。
- **版本**：`export_presets.cfg` 升至 `version/code=104`、`version/name="2.03"`、Windows `file_version/product_version="2.03.0.0"`。


## 2026-12-29 修复蛛巢高物遮挡层发黑、比例错位与柱顶提前失效

- **原因**：
  1. `Godot/cavern/cavern.gd` 中 `_over_camera.cull_mask` 只看 `TALL_LAYER`（第 2 层），而全部 `Light3D` 默认只在第 1 层，在 Godot 4 中会被该相机剔除，导致 `over_view` 吃不到任何直接光照，石柱变成近黑剪影。
  2. `Godot/battlefield.gd` 用物理窗口尺寸 `get_viewport().size` 设置 `over_view.size`，`_draw_over()` 却按逻辑画布 `get_viewport_rect().size` 绘制；当窗口与逻辑画布宽高比不一致（如 16:10 逻辑画布跑在 16:9 窗口）时，`over_view` 被横向压缩，靠边的柱子重影明显偏移。
  3. `cavern.gd` 的 `_add_tall()` / `_behind()` 用正交近似 `height * cos(pitch) * TILE_SIZE` 估算遮挡范围，忽略了透视畸变，角色走到柱顶后方时提前退出遮挡，本体和影子直接浮在柱面上。
- **改动**：
  - `Godot/cavern/cavern.gd`：新增 `LIGHT_LAYERS := 1 | (1 << (TALL_LAYER - 1))`，给 `_hero_light`、`sun`、`fill`、`spot`（`_add_shaft`）、`o`（`_add_light`）统一设置 `layers = LIGHT_LAYERS`。
  - `Godot/battlefield.gd`：新增 `_over_view_size()`，按可见逻辑画布与窗口的等比缩放计算 `over_view.size`，使高物层宽高比与主画面严格一致。
  - `Godot/cavern/cavern.gd`：`_add_tall()` 记录世界基准位置 `at_w` 与高度 `top`；`_behind()` 改为按透视相机射线与高物竖直面的交点判定，无有效相机时保留原正交兜底。
- **验证**（Godot 4.8，RTX 4080 SUPER / Vulkan Forward+）：
  - 第 4 层母后房石柱实测：`over_view` 柱顶 RGB 由 `(0.012, 0.031, 0.043)` 恢复到 `(0.149, 0.220, 0.255)`，与主相机 `(0.137, 0.192, 0.243)` 一致。
  - `16:10` 逻辑画布 + `16:9` 窗口（`1633×918`）左侧柱子：`over_view.size` 自动匹配为 `1469×918`，横向错位由 `31.1 px` 降为 `0.04 px`。
  - 柱顶遮挡：`dy = -225`（脚底 `y = 203.9` 仍在柱顶 `y = 197.5` 下方）保持遮挡，`dy = -250`（`y = 185.9` 高于柱顶）正常退出遮挡。
  - 无界面测试通过：`migration_smoke.gd`、`cavern_props_test.gd`（21 kinds）。
- **待确认**：`front_view`（洞顶垂挂前景层）的 `_front_camera` 仍仅看 `FRONT_LAYER`，暂未改动光照掩码以保持洞顶暗角氛围。

## 2026-12-29 负岳蛛二阶段遁地后出招增加随机性

- **原因**：原逻辑按钻完地那一瞬间的距离 `> 240` 硬切换三连咬 / 破土跃击，玩家可通过卡身位固定诱导出招。
- **改动**：
  - `Godot/data/enemies.json`（`spider_colossus.colossus.burrow`）与 `Godot/data_registry.gd`（`COLOSSUS_DEFAULTS.burrow`）：新增 `leap_chance_near: 0.35` 和 `leap_chance_far: 0.65`。
  - `Godot/spiders2d/colossus_ai.gd`（`_next` 的 `burrow_in` 分支）：距离 ≤ `leap_from`（240）时按 35% 概率跳砸 / 65% 三连咬；> 240 时按 65% 概率跳砸 / 35% 三连咬。
  - `Godot/data/README.md`：补全两个概率字段说明。
  - `Godot/tests/spider_colossus_test.gd`：三连咬与跳砸结构验证改用换种子抽中目标分支，并新增近（150）/ 远（330）各 200 次统计检查，确认两档都能出两种招式且远处跳砸概率高于近处。
- **验证**（Godot 4.8 headless）：`data_system_test.gd` 通过；`spider_colossus_test.gd` 1402 项，失败 0。

## 2026-12-29 负岳蛛接入蛛巢第三层守关

- `Godot/data/dungeon.json`：蛛巢第 3 层写上 `guard: spider_colossus`。下层之门那间只刷它一只，房间按 Boss 房的大小长，打死它才开门去第 4 层。血量和石甲按层数 ×1.76（本体 1408），伤害 ×1.24。
- 新增楼层规则 `guard_center`（`data_registry.gd`、`run.gd`）：守关怪站在房间正中。默认站到离门最远处，平均约 1300 像素，负岳蛛一阶段每秒只走约 39 像素，主角站在门口要等 20～30 秒；改后抽 24 间，3～10 秒交上手。主角已经离正中不到 300 像素时仍站到最远处。葬刀蛛的站位不变。
- 测试：`spider_colossus_test.gd` 新增第三层守关（站位、血量、门口打得到、存读档、死后开门）；`spider_reaper_test.gd`、`cavern_layout_test.gd` 跟着改成第 3 层有守关怪。
- 验证：九套无界面测试通过；另在真实游戏窗口里从进门打到自爆、倒地、开门、进第 4 层。

## 2026-12-29 修好两套过时的测试

只改测试，没动游戏代码。两套在合并前的 v2.02 上也同样失败。

- `Godot/tests/spider_reaper_test.gd`：原来只打一场就要求每招都出过，房间生成一改、随机顺序一变就会碰巧漏掉投技。现在固定战斗种子连打四场，合起来每招都要出过，并检查每场半血都转了阶段。
- `Godot/tests/armed_combat_scene.gd`：
  - 主循环停着时没人摆镜头，主角其实在画面外，透视换算失真，第二下普攻因此打空。现在每一步都调用 `battlefield.place()`。
  - 敌人按屏幕瞄准方向摆放；剑气按吸附后的八方向比较。
  - 闪避朝向的容差放到 0.01 弧度：主角移动时，透视下的屏幕朝向实测会偏 0.16°。
- 验证：两套都通过（葬刀蛛规则 166 项，失败 0）。在临时副本里改坏剑气方向和近战判定、把投技权重降到接近 0，对应的测试都会报错。普攻场景要开窗口跑，锁屏时加 `--disable-vsync`，否则每秒只有约 4 帧。

## 2026-12-29 复查修复：母蛛待机/走路隐身 + 高物遮挡改用 COVER_ONLY 避免裁切 6px

- **修复 BOSS 母蛛待机/走路隐身（`Godot/battlefield.gd`）**：远端 v2.01（`2b1530e`）抽出 `_spider_sheet_pick()` 时漏传基础图集 `sheet`（`tex` 初始化为 `null`），导致母蛛在待机和走路帧完全隐身并每帧报 `Required object "p_texture" is null`（`_draw_spider_sheet` 与 `_draw_broodmother_xray` 均受影响）。现补回 `sheet` 参数并默认 `var tex: Texture2D = sheet`。
- **修复高物遮挡误走 `soften()` 裁切边缘（`Godot/battlefield.gd`、`Godot/spiders2d/reaper_troop.gd`）**：葬刀蛛、负岳蛛、母蛛、骷髅兵此前用 `SpiderArt.COVERED`（8.0），在 `entities.gdshader` 扣除 8.0 后得到 `r = 0.0 < 7.99`，仍会调用 `soften()` 并按 `SOFT_PAD`（6 px）裁掉贴图边缘。三处改用 `SpiderArt.COVER_ONLY`（16.0），只做遮挡挖空不走模糊（小蜘蛛有 `SOFT_PAD` 留边且需景深虚化，保持不变）。
- **验证**：Godot 4.8 headless `data_system_test.gd`、`migration_smoke.gd` 全部通过；GPU 实机复查（RTX 4080 SUPER / Vulkan Forward+）母蛛（待机/走路 + 遮挡 X 光）、负岳蛛（整身遮挡、破土探头 `cut_of` 裁切、完全遁地无 X 光残影）、葬刀蛛（整身遮挡 + X 光）截图核查全部正常，零脚本/渲染报错。
- **已知**：`tests/spider_reaper_view_test.gd` 本次后台运行超 90s 无输出被取消，未完成该脚本校验。

## 2026-12-29 合并 origin/master（v2.02）到 feature/spiders2d-and-audio

- **合并冲突**：仅 `Godot/spiders2d/reaper_troop.gd` 与 `CHANGELOG.md` 有文本冲突。
  - `Godot/spiders2d/reaper_troop.gd`：`draw_enemy()` 同时保留本地负岳蛛分部位/洞口裁切绘制与远端高物遮挡挖空（`SpiderArt.pack_alpha`）；`draw_xray()` 补齐负岳蛛分支（遁地时跳过，探头时按同一洞口多边形裁切）。
  - `Godot/battlefield.gd`：`_enemy_cover_half()` 与 `_draw_enemy_xray()` 的 `enemy.ai == "reaper"` 改为 `ReaperAi.rigged(enemy)`，让负岳蛛也走统一的高物遮挡半宽和 Spine X 光剪影。
  - `CHANGELOG.md`：保留双方全部条目（含工作区同期新增的「工程规范新增怪物画风」记录，与 `AGENTS.md` 一同提交）。
- **验证**（Godot 4.8 headless）：`--import`、`data_system_test.gd`、`floor1_rules_test.gd`、`qi_collision_test.gd`、`attack_token_test.gd`、`migration_smoke.gd`、`spider_colossus_test.gd`（1346 项，失败 0）、`spider_combat_test.gd` 全部通过。
- **已知**：`tests/spider_reaper_test.gd` 的随机战斗段（162 项中 1 项失败：`90 秒里没出过 grab_thrust`）因远端 v2.02 在 `dungeon.json` 第 1 层加入 `shop: 1` 后改变了 `seed=3` 的 RNG 序列；实测 `seed=3` 在 121.1s 仍正常出过 `grab_thrust`，`seed=1/2/5/6` 均正常触发，本次合并未改该测试。负岳蛛遮挡与 X 光剪影在真实洞穴灯光下的画面待有显示环境后复查。

## 2026-12-29 工程规范新增怪物画风

- `AGENTS.md` 新增「怪物画风」一节：以后新做或重做的怪物，都用葬刀蛛、负岳蛛现在的干净像素画法，写明色块、杂点、纹路、色板、描边和出图的要求。
- 只改文档，没动代码和素材，没跑测试。

## 2026-12-29 主角像素不再乱跳，画面也干净了

主角是 3D 模型实时转像素。原来每个点只取 4 个样本、按亮度硬分档，动作又每帧都在变，所以边界上的点来回跳，头发和围巾也全是碎点。

- `Godot/hero_label.gdshader`（新）：每个点看满 16 个样本投票认材质（刀、围巾、皮肤、蓝衣、灰、米白、金），明暗按同材质的一圈取平均；参考上一帧，差得不明显就不换档。
- `Godot/hero_paint.gdshader`（新）：按固定色板上色，四周没有同色的孤点并进旁边，再描一圈墨边。护手改金色，腰带和绑腿米白，刀背和刀刃分两色。
- `Godot/armed_motion.gd`：画面按格走：走、跑每个循环 8 格，待机每秒 5 格，出招、闪避、受击每秒 30 格；走路转身时画面只取 16 个角度。步幅、朝向、出招进度、命中判定和脚步声仍是连续的，数值没动。两只眼睛按头骨位置点上，转到背面不画。
- `Godot/assets/swordsman-charge-breath.png`、`swordsman-charge-slash.png`：蓄力和蓄力斩是预先烘好的图，源动作文件已不在仓库里，用 `Godot/tools/repaint_charge_sheets.py`（新）按同一套颜色重新上色，轮廓一个点都没变。以后重新烘焙完要再跑一遍这个脚本。
- `Godot/run.gd`：`ReplayPlayer` 补上 `knockdown`、`knockdown_max`。缺了它们，「并列」宝物的分身每帧报错、姿势不更新。
- 实测（每帧变色的点）：待机 11.8 → 3.4，走路 134 → 45，奔跑 226 → 94，出招 205 → 105；待机时 0.1 秒内跳去又跳回的点从每秒 98 次降到 0。孤点占比从约 33% 降到约 11%。
- 已知：`tests/armed_combat_scene.gd` 的「Wave aim diverged」在上次提交的版本里就失败，这次没动。

## 2026-12-29 两只 Boss 换成干净的像素画法（A1）

- **画法**：全部部件重画成大块平涂，亮、中、暗分得清，零碎的杂点并掉，细节留给脸和爪。每种材质用一条固定色阶，各个朝向颜色一致；暗部只留一点冷色，不再发蓝。色阶整体压暗，抵掉洞窟给怪物的提亮（`cavern.json` 的 `enemy_boost`）。
- **葬刀蛛腹部**：重新画了粗皮褶和旧伤疤，五个角度的褶子位置对得上。
- **负岳蛛**：自爆前的浆液先从石缝里亮，再沿石片交界裂成一张越来越亮的网；磨损时掉的石片更大块，不再像马赛克，也不挡眼睛。投石、落石和碎石特效换成石甲的颜色。
- **没变**：体型、骨架、动作、时间表、数值和伤害判定。
- **工具**（`art/spider-boss/tools`）：`clean_gen.py` 用千问重画原图（8 步），`abd_guide.py` 画腹部皮褶底稿，`dots.py` 加了固定色阶、并碎点和细缝优先取色；`boulder.py` 与 `stone-blast.gd` 换色。

## 2026-12-28 Boss 预警圈统一成葬刀蛛的画法

- **画法**：细描边就是伤害范围，淡黄色从中间往外铺，铺满的那一刻命中并整块变红。负岳蛛原来顺时针走的粗环去掉，冲锋路线和终点、投石、落石、震地、自爆、破土都改过来；命中后红 0.12 秒（`HIT_SHOW`）。范围、伤害和预警时间不变。
- **代码**：抽成 `ReaperTroop.paint_mark()`，两只 Boss 共用；葬刀蛛的画面不变。
- **修正**：蜕壳后冲锋提速了，终点圈的进度还按旧速度算，现在按实际速度，铺满时正好冲到。

## 2026-12-28 葬刀蛛重切部件找回纹路；负岳蛛蜕壳后提速

- **葬刀蛛模型**：旧部件缩到主角的大像素时取了平均值，步足还顺着长度抹平过，所以纹路全没了。现在和负岳蛛一样，1 点 = 1 个游戏单位（`enemies.json` 的 `dot` 设为 1），直接取原图颜色。头和腹部重画成大块像素，甲片接缝、皮褶、旧疤看得清；步足从定稿放大重画后再切；十二把兵器和镰刀按原图重切。体型、骨架、动作、判定和时间表都没变。
- **负岳蛛蜕壳后**：走速 36 → 120，转身间隔 0.34 → 0.06 秒，都和二阶段葬刀蛛一样，换了轻快的走路动作 `p2_walk`；冲锋 2400 → 2880（1.2 倍）；投石、震地、砸地、钻地、爬出来加快 1.5 倍；破土跃击滞空 0.18 → 0.15 秒（葬刀蛛 0.23 秒）。冲锋压身仍只快 1.15 倍，留给主角跑开。新字段 `turn_rage`、`windup_rate`、`charge.speed_rage`。
- **工具**：取色、描边、放大抽成 `art/spider-boss/tools/dots.py`，两只 Boss 共用；`sheet_gen.py` 默认步数改为 8。

## 2026-12-28 负岳蛛拆件：岩石、血肉两套部件进游戏，去掉换色

- **两套部件**：照定稿切出头、胸、腹部、前足、步足、獠牙，岩石和血肉各一套，图集 `Godot/spiders2d/colossus/`。上半张岩石、下半张血肉，同一部件错开半张，`colossus_pixel.gdshader` 按石甲剩余量逐点选用：磨损时石片一块块掉，结壳时先糊浆液再凝成石头，石山最后长出来。以前靠缩放部件变细、换色的写法删了。
- **头和腹部连上了**：补了一截胸，始终夹在头和腹部中间，两头都伸进去；步足从胸两侧长出来。冲锋砸地时腹部翘起的幅度调小。
- **石头不再发软**：腹部裹着石头时完全不晃不变形，整体受击形变减八成；露出血肉才软着晃，结壳时一点点变硬（`ColossusLook.hardness` / `stiffen`）。
- **像素更细**：`enemies.json` 的 `reaper` 新增 `dot`（一个像素点占几个游戏单位，默认 2，和主角一样）；负岳蛛用 1，设定图的石纹和肌肉才留得住。葬刀蛛不变。
- **工具**（`art/spider-boss/tools/`）：`parts_colossus.py` 切部件出图集，`colossus_rig.py` 和 `colossus_size.py` 定新体型，`colossus_to_game.py` 导出 8 个朝向的骨架。

## 2026-12-28 负岳蛛造型设定图：岩石、血肉两套（像素风）

- 设定图 `art/spider-boss/design-colossus-sheet.png`（本地千问 2.1 直接画的像素画，没有后期转换），左岩石、右血肉，从三个候选里选定了第一个。底子是蜘蛛：头胸和大腹分明，一对加粗、内侧带刺、末端单根弯钩的前足，加六条拱起的步足，共八条，发光的眼睛和弯钩獠牙；去掉了原来的大钳子。
- 血肉形态是拿同一张岩石图"剥壳"画的，所以两套姿势、足的位置一致。出图顺序：自由出造型（`rock_free`）→ 重画成大格子像素画（`rock_px`）→ 加粗前足（`rock_fore`）→ 剥壳（`flesh_fore`）。
- 出图脚本 `concept_colossus.py`：步数从 25 改回 turbo 模型自带的 8，25 步会烧出噪点。提示词缩短，不再用线稿锁死姿势；线稿 `colossus_guide.py` 改成蜘蛛体型，留着以后画别的角度。
- 转面图 `art/spider-boss/design-colossus-turnaround.png`：正面、斜前、侧面、斜后、背面，岩石和血肉各五张，另外三个朝向靠镜像。

## 2026-12-28 负岳蛛第四版：遁地山崩地裂、土里不死、碎甲炸开

- **遁地震屏**：从钻地到爬出来地面一直抖，越往下钻越猛，快冲出来时猛地加剧；刨地、沉底、破土、咬、落地各再重震一下。新信号 `Run.ground_rumble` → `combat_feedback.rumble()`，和单下的震动叠加。
- **震屏叠加规则**：`trigger_shake` 改为新的更猛就从头震，更弱就不打断；以前两下会合成一下，连着的重击第二下没感觉。所有 Boss 重击都受影响。
- **崩土**：钻地和破土加了裂纹和更多崩起的石块（特效 `quake_small`、`quake_big`）。
- **土里锁血**：身子没全出来时挨致命一击只留 1 点血，不再接着咬，爬出来落地才死，奖励照常结算一次（`ColossusAi.locked`、`Enemy.doomed`）。修掉连咬时死亡只剩一截身子的问题。
- **碎甲炸开**：哪块石甲碎，就在哪块身上炸开碎石，腿和手臂按关节分段炸；只有画面，不伤人（特效 `armor_small`、`armor_big`）。
- **测试**：`spider_colossus_test.gd` 补上四个遁地动作里的致命一击、一路震屏、碎甲不伤人；演示加了「地下挨致命一击」一段。
- **设计稿**更新到 v5；岩石和血肉两套正式部件留到做模型时再做，现在仍是换色。

## 2026-12-28 负岳蛛第三版：真快的冲锋、砸主角的落石、石头慢慢长回来、碎后变小

- **冲锋**：冲刺每秒 1050 → 2400 像素（300 像素约 0.13 秒），去掉残影，沿途按距离扬土；一帧跨几十像素，撞人改为逐段判定。路上的石头不再挡住它，直接撞穿并崩出碎石，只要求终点站得下（`ColossusAi._charge_end`）。
- **落石**：10 / 14 块 → 18 / 24 块，七成砸在主角身边 150 像素内、越近越密，并按主角的走向提前罩住去路；其余散落全场。
- **破甲**：倒地 3 → 4.5 秒；重新结壳 1.3 → 2.7 秒，先糊一层黏液，再一块一块凝成石头，长满那一刻才算石甲，之前仍打得到血肉。
- **身形**：石头裹着时部件加粗，碎掉后变细变小（腹部 1.10 → 0.74，肢体粗细 1.32 → 0.74），结壳时再裹粗，背上的石刺慢慢顶出来。只动画面，判定范围没变。
- **走路**：走速 48 → 36，二阶段不再加快（`rage_pace` 1.15 → 1.0），步伐周期 1.24 → 2.0 秒，身子起伏加大；转 45° 0.22 → 0.34 秒。
- **测试**：`spider_colossus_test.gd` 补上撞穿石头、落石七成在主角身边、石头长到一半不算石甲。
- **设计稿**更新到 v4。

## 2026-12-28 负岳蛛第二版：冲锋提前锁定、自爆转阶段、只探头咬

- **冲锋**：目标在压身 0.35 秒时定死（原来 0.60），之后留 0.8 秒给主角跑；冲刺每秒 520 → 1050 像素，带残影和一路扬土；到点的同一帧就震开，不再先立起来再砸。
- **投石**：落点半径 90 → 110，石头落地炸开，碎石铺满伤害范围，并把主角往外掀。
- **转二阶段**：`rage_at` 0.5 → 0.4；新动作 `shed` 蜷身憋劲 1.9 秒，裂缝发亮，地上走环形进度条，然后把全身石头炸开（新配置 `blast`：半径 250，伤害 1.2，震飞倒地）。憋劲时打不断；正在僵直就先躺完。
- **破土咬**：只探出头和前爪，腹部、步足不画也打不到（`ColossusAi.hidden`）；第三口卡在洞口喘气后缩回，再用新动作 `burrow_out` 爬出来。动作共 16 段。
- **特效**（`art/spider-2d/tools/fx/own/` 新增 `stone-blast`、`dirt-burst`、`dirt-rim`，画法取自 pixelfx 库的 `earth-spike`、`dirt-explosion`）：导出 12 张图集。破土的土分前后两半，把身子夹在中间；探头时洞口一直围一圈土，身子沿洞口弧线裁掉，盖住地面和身体的接缝。
- **测试**：`spider_colossus_test.gd` 改为 800 项，补上锁定后不跟踪、到点即震、自爆圈内挨炸圈外没事、探头时只打得到头和前爪。
- **设计稿**更新到 v3。

## 2026-12-28 负岳蛛灰盒：借葬刀蛛的骨架，能打一整场

- **规则**（新增 `Godot/spiders2d/colossus_ai.gd`，数值在 `enemies.json` 的 `spider_colossus`）：石甲按头、腹、左右腿、左右臂六个部位算，打穿哪块碎哪块，露出血肉并僵直 3 秒，之后重新凝成石头；本体半血时全碎、不再长回来。招式为冲锋、投石（七成接冲锋）、跃击震地加天花板落石，二阶段加遁地（近处连咬三口、远处破土跃击）。
- **动作**：`art/spider-boss/tools/colossus.py` 编了 15 段，`colossus_to_game.py` 导出 8 个朝向的骨架、`data/colossus_boss.json` 时间表和影子数据；图集直接用葬刀蛛的。`boulder.py` 画石头占位图。
- **画面**（新增 `colossus_look.gd`、`colossus_pixel.gdshader`）：石头和血肉按部位换色，石甲越薄裂缝越多；落石、投石、冲锋终点、震地、破土都在地上画环形进度条，走满一圈时判定；大血条下加六格石甲。
- **通用化**：`ReaperAi`、`ReaperTroop`、`DataRegistry` 改为按 Boss 选骨架目录和时间表，默认仍是葬刀蛛的，它的数值和招式没变。`run.gd` 加了石头落点（`Rockfall`），换房间时清空。
- **顺带修正**：走路超过一个循环后，骨架 Boss 的影子会停在最后一帧，现在跟着循环走（葬刀蛛也受益）。
- **范围**：没有放进任何一层的守关房，正常流程碰不到；外形、石头都是占位。试打和演示用 `tests/spider_colossus_show.gd`，规则测试是 `tests/spider_colossus_test.gd`。
- **测试**：`spider_reaper_view_test.gd` 改为按真实时间等骨架读完。原来只等 110 帧，单独跑时骨架（约 1 秒）还没读完就误报失败。
- **设计稿**更新到 v2：分部位石甲、3 秒僵直、重新凝固、环形进度条，去掉落石最小间距。

## 2026-12-28 新增第二个 Boss「负岳蛛」（暂名）设计稿

- **内容**（`docs/Boss设计稿-负岳蛛.md`）：重型 Boss，一阶段全身石甲（单独血量，没有背后弱点），打碎后大僵直并露出血肉；招式为冲锋、投石、跃击震地（天花板落石），二阶段新增遁地（破土连咬、破土跃击）。
- **动作复用**：需要 12 个动作，3 个直接用葬刀蛛的，7 个由现有动作剪辑，2 个新做；另列出可复用的规则、特效、声音，以及必须新做的部分和制作顺序。
- **范围**：只有文档，没改代码、配置和素材；数值是按现有代码推算的起始值，没有试玩。

## 2026-12-29 第一层固定商店房 + Boss 房前一间小地图预知红标 + 商店刷新池加入血瓶（v2.02，versionCode 103）

- **第一层固定 1 间商店（`Godot/data/dungeon.json`）**：蛛巢深渊 `floor_rules[0].specials` 由 `{treasure:1, rest:1, event:1}` 改为 `{treasure:1, shop:1, rest:1, event:1}`；商店仍只落在岔路房（不占通往守关房的主路）。80 个种子逐个校验第 1 层恰有 1 间商店。
- **Boss 房前一间小地图标红（`Godot/dungeon.gd`、`Godot/Main.gd`）**：新增 `Dungeon.next_boss_room()`——玩家当前房直接连着、尚未去过的 Boss 类房（正式 BOSS 房 / 守关房 / 下层之门）时返回其编号。`_draw_minimap()` 把这间房提前画出来并用红色 `#e2353f` 填充、补上通往它的连线（对应门头短线不再重复画），小地图边框同步扩展保证红格在面板内；进过 Boss 房后恢复原显示。
- **血瓶进商店刷新池（`Godot/data/items.json`、`Godot/data_registry.gd`、`Godot/run.gd`、`Godot/battlefield.gd`、`Godot/pc_hub_ui.gd`）**：新增消耗品道具 `blood_vial`「血瓶」，8 金、立即回复 1 点生命，`consumable=true`。仅商店 3 个商品格的刷新池追加血瓶（可同时刷出多瓶），宝箱二选一 / 奇遇奖励池与图鉴奇珍 9 种不变；场景内画独立红玻璃瓶图标，靠近提示「血瓶 · 回复 1 点生命 · 8 金」。受伤时按购买键回 1 血并消耗商品；满血时不显示购买提示、不能买。商店固定 2 件不同宝物与 3 件商品数量不变。
- **测试**：新增 `Godot/tests/floor1_rules_test.gd`（第一层固定 1 商店、商店固定 3 商品 + 2 不同宝物、血瓶可刷出、买血瓶回 1 血扣 8 金、满血不卖、Boss 房前一间可预知且进入后取消）；`data_system_test`（物品数 9→10 并校验血瓶为消耗品）、`migration_smoke`（购买测试避开满血血瓶）同步更新。回归通过：floor1_rules_test / data_system_test / treasure_smoke_test / migration_smoke / cavern_layout_test / cavern_props_test。
- **版本**：`export_presets.cfg` 升至 `version/code=103`、`version/name="2.02"`、Windows `file_version/product_version="2.02.0.0"`。
- **构建**：APK `冷刃回廊.apk`（132,901,610 B，md5 `762cbd1917454b8855f00eea74fc381d`，versionCode 103 / 2.02）；EXE `冷刃回廊.exe`（231,432,864 B，md5 `89e50d9a26d7e0565358c411f580f504`，需与同目录 `libspine_godot.windows.template_release.x86_64.dll` 一起使用）。

## 2026-12-28 高物遮挡：怪物被挡住的部分不再画在摆件上，改为白色半透明剪影 + 剑气对地图环境的判定缩小（v2.01，versionCode 102）

- **怪物高物遮挡挖空（`Godot/battlefield.gd`、`Godot/spiders2d/reaper_troop.gd`、`Godot/spiders2d/spider_troop.gd`、`Godot/skeleton_squad.gd`）**：此前只有小蜘蛛按高物层 `cover_tex` 挖空，葬刀蛛（`ReaperTroop._stamp`）、骷髅兵（`_draw_soldier`）、BOSS 母蛛图集都把完整彩色贴图画在高物（柱子/岩石）上面。
  - 新增 `battlefield._enemy_cover_half(enemy)` 统一各怪的高物遮挡判定半宽（小蜘蛛 `half_width`、葬刀蛛按 `hurt_radius*1.25`、骷髅 `radius*1.6`、BOSS `radius*2`），`_refresh_over` 把所有怪都按这个半宽登记进 `update_occluders` 的 masked 列表（不触发整层半透明 veil，只打开挡路的高物）。
  - 葬刀蛛 / 骷髅 / 母蛛被高物挡住时把透明度打包为 `SpiderArt.pack_alpha(alpha, SpiderArt.COVERED)`，在 `entities.gdshader` 里按 `cover_tex` 挖掉被挡像素；`ReaperTroop._stamp` 只对景深虚化（软半径 < 7.99）外扩 `SOFT_PAD`，遮挡挖空不再外扩取样。
- **高物遮挡白色半透明剪影（新增 `Godot/cavern/xray.gdshader`，`battlefield._xray` 层）**：在 `_over`（高物层）之上、`_front`（洞顶前景）之下新增 `_xray` 画布，材质 `xray.gdshader` 只保留「贴图 alpha × 高物层 cover_tex alpha」的像素并输出白色半透明（`XRAY_ALPHA=0.55`）。`_refresh_over` 每帧检测有敌人被 `cavern.covers()` 挡住就显示并重画；`_draw_enemy_xray` 按怪种分别调 `SpiderTroop.draw_xray` / `ReaperTroop.draw_xray` / `SkeletonSquad.draw_xray` / `_draw_broodmother_xray`（帧选择与普通绘制共用新抽出的 `_spider_sheet_pick`），兜底画白色圆。玩家仍保持原有遮挡行为不动。
- **剑气对地图环境判定缩小、对怪不变（`Godot/run.gd`、`Godot/tests/qi_collision_test.gd`）**：新增 `QI_ENV_SCALE=0.72`；`_wave_polygon` / `_wave_sweep_polygons` 增加 `shrink` 参数，环境用时把轮廓朝「该方向该帧实测轮廓的最前缘点」位似收拢到 72%（两翼/后缘明显收窄，前缘点保持原位，8 向 × 8 帧任何一点都不比原轮廓更靠前，`wave.pos` 不会插进墙里）；`_wave_wall_contact`（实心墙/关着的门）与 `_wave_hard_fixture` / `_strike_fixtures`（石/金属/晶体/骨/木等硬摆件）改用缩小轮廓；敌人（含葬刀蛛分部位 `ReaperAi.hit_in_polygons`）、虫卵、敌方弹体仍用完整 `sweep`，判定不变。新增 `_test_env_shrink_not_enemy`（面积明显缩小、前缘微退、只被完整轮廓擦到的侧向小怪仍被命中）。
- **手动渲染验证（xvfb + OpenGL 软渲染截图）**：在蛛巢房间把骷髅兵 + 小蜘蛛放到柱子正后方，被柱子盖住的部分只显示白色半透明剪影，柱子外的部分仍是正常彩色贴图；剑气相关 headless 回归全过（qi_collision / attack_token / migration_smoke / data_system / spider_reaper 162 项 / spider_combat / treasure_smoke / jux_phantom / jux_blink / demon_rage_pursuit / cavern_layout / cavern_props）。
- **审核修复（子 Agent 只读复审 PASS）**：`_draw_enemy_xray` 开头统一按 `_near(enemy.pos)` 套 HD-2D 透视矩阵（骷髅 / 母蛛 / 兜底白圆不再错位缩小），循环结束复位 `Transform2D.IDENTITY`（矩阵不再串到下一只怪）；环境轮廓前缘改按实测轮廓最大投影点定位（消除 S/N 压扁向与第 0 帧的前伸）；蜘蛛等死亡淡出尸体同样挖空并画对应淡出剪影；测试补 8 向 × 8 帧面积缩小且前缘不超前断言。复审实测骷髅/母蛛剪影与正常绘制重合、SPIDER→SKELETON 顺序无矩阵残留。
- **版本**：`export_presets.cfg` 升至 `version/code=102`、`version/name="2.01"`、Windows `file_version/product_version="2.01.0.0"`。
- **构建**：APK `冷刃回廊.apk`（132,885,061 B，md5 `194dec591274f8145a67212a45292e9a`，versionCode 102 / 2.01）；EXE `冷刃回廊.exe`（231,421,216 B，md5 `d2505969fad2fc473e80255699ee4b35`）。

## 2026-12-28 剑气八向偏移修正（屏幕系罗盘角统一 + 逐向贴图轮廓碰撞）+ 手机端普攻改按主角面前方向 + 构建 v2.00（versionCode 101）

- **剑气流向/偏移根因（`Godot/Main.gd`、`Godot/run.gd`、`Godot/battlefield.gd`）**：此前瞄准角混用了两套坐标系——鼠标 `to_map(mouse)` 给的是「世界方向」，而朝向贴图、剑气 8 向图集和 `fan_world_dir` 扇角补偿都是按「屏幕方向」定义的，HD-2D 24° 俯角下两者最多差二十多度，屏幕正下打出去会斜一截，且八向选图会选到相邻档位（如正下被算成 115°→选 SW 贴图，月牙和轨迹不共轴）。
  - 统一约定：`player.aim` / `swing.angle` / 鼠标瞄准 / 触屏方向一律为「屏幕系罗盘角」（0°=右，顺时针）；只在进入世界几何（剑气飞行、近战扇弧、追击、烟雾下砸）时经 `_fan_angle` → `battlefield.fan_world_dir` 换算成世界方向；新增逆变换 `battlefield.screen_angle_to` / `run._screen_angle` 供魔族追击锁定用。
  - 出波 `run._qi_launch(origin, aim_screen)`：先把屏幕瞄准角吸到最近 45° 档（`qi_octant`），再扇角补偿成世界发射方向，返回 `{di, angle, wdir}`；`Shot.qi_di` 随剑气存档（旧存档 -1 时按速度角回退），`battlefield._qi_wave_state` / `_draw_qi_fx` 改用 `wave.qi_di` 选图，不再拿世界速度角去凑档位。
- **剑气碰撞轮廓逐向实测（`Godot/run.gd`、`Godot/tools/qi_outline_table.py`、`Godot/tests/qi_collision_test.gd`）**：`QI_OUTLINE_RADII`（仅 E 向、旋转 45° 复用）换成 `QI_OUTLINE_DIRS`（8 向 × 8 帧，每帧 36 个 10° 档，由各向 `base_<DIR>.bin` 实测生成）；`_wave_polygon` 把贴图格/屏幕坐标里的轮廓经 `to_screen` → `to_map` 反投影回地面世界坐标，墙/硬摆件/敌人/虫卵共用同一份轮廓，消散碎光也按逐向轮廓起飞。
- **手机端普攻改按主角面朝方向（`Godot/Main.gd`、`Godot/touch_controls.gd`、`Godot/run.gd`）**：触屏「斩」键只负责出招，删掉 `touch_controls.aim_vec` 的拖动瞄准与方向指示线、删掉 `Main._resolve_aim` 的「拖动定向 / 轻触自动瞄最近敌人」逻辑；普攻与蓄力起手统一取 `run.facing_angle()`（蓄力看 aim、出招看招式朝向、闪避看冲刺方向，否则看最后移动方向，并吸到 8 向档位，与朝向贴图一致）。PC 端 WASD/方向键出招同样吸 8 向；鼠标左/右键仍按鼠标屏幕方向瞄准。
- **测试**：`tests/qi_collision_test.gd` 改为逐向轮廓断言（E 前缘/翼宽、S/N 透视压缩形状差异、`_qi_launch` 22°/23° 吸附档位、`qi_di` 存档往返）；headless 回归：`qi_collision_test`、`attack_token_test`、`migration_smoke`、`data_system_test`、`spider_reaper_test`（162 项）、`spider_combat_test`、`treasure_smoke_test`、`jux_phantom_test`、`jux_blink_test`、`demon_rage_pursuit_test`、`cavern_layout_test` 全部通过。
- **版本**：`export_presets.cfg` 升至 `version/code=101`、`version/name="2.00"`、Windows `file_version/product_version="2.00.0.0"`。
- **独立审核（子 Agent 只读复审，多轮）**：第 1 轮抓到闪避无输入时把屏幕 aim 当世界位移、龙族 D3 收尾剑气把世界 dash_dir 角写回屏幕 aim；第 2 轮抓到 `dash_dir` 改为世界向量后 `move_dir`、3D 剑士闪避朝向（`battlefield.player_motion_heading`、`armed_motion` DODGE `_heading`）仍直接用 `dash_dir.angle()`；修法：新增 `run._world_dir_screen_angle(dir) = _screen_angle(pos, pos+dir)` 统一收口，`dash_dir`/`blink_dir` 只作世界位移，`move_dir`/朝向/镜头方位一律走该函数；魔族残影朝向按 `afterimage_pos` 换算。最终复审 PASS（360 采样：闪避位移 0.0001°、闪避中/后 `facing_angle` 错判 0/360、并列幻影 facing/heading 0 错判、headless 回归全过）。
- **已知小项（不阻塞）**：pre-2.00 老存档里 `smoke_angle`/`swing.angle`/`dash_dir` 仍是世界角，升级瞬间的旧快照可能有 ≤1 档偏差，新存档正常；击飞倒地 `knock_dir` 镜头方位仍是既有世界角用法，未在本版改动。
- **构建 v2.00**：
  - `apk/冷刃回廊.apk`：125,067,637 B，md5 `d16cf29765f2ad71fd3b33899ce74f94`，versionCode 101 / versionName 2.00。
  - `exe/冷刃回廊.exe`：200,941,112 B，md5 `b8f55cde32d1c9f5ea17b7e9dae2f9a5`。
- 构建产物未入库；本轮改动已本地提交（v1.99 与 v2.00 均尚未 push）。

## 2026-12-28 攻击令牌攻击后休眠 1.5 秒再发放 + 手机端蓄力改按角色面前方向起手 + 构建 v1.99（versionCode 100）

- **攻击令牌休眠（`Godot/run.gd`）**：怪物一次攻击结束后令牌不再立刻归还，而是进入 `ATTACK_TOKEN_REST_TIME=1.5s` 休眠（池级 `attack_token_rests`：`{kind, t, owner}`）；休眠期间 `attack_tokens_in_use` 仍计入占用，别的怪拿不到、原持有者也不能立刻再拿，t 归零才回到令牌池。到期那一帧原持有者先让位 `ATTACK_TOKEN_YIELD_TIME=0.06s`（避免数组靠前的怪每次抢先拿回导致后面的怪永远轮不到）；敌人死亡仍立即 `_free_attack_token` 不占池；换房/新局 `_reset_attack_token_rules` 清空休眠表。瞬发型（接触/施法/齐射，`token_hold`）同样在 hold 结束 → `release_attack_token` 时进入 1.5s 休眠；远程令牌的术士/吐丝蛛不受影响地单独用另一类令牌。
- **手机端蓄力方向（`Godot/Main.gd`、`Godot/touch_controls.gd`）**：蓄力不再用长按拖拽「蓄」按钮瞄准（删掉 `touch_controls.charge_aim_vec` 的拖动与方向指示线）；触屏上按住蓄力起手那一帧直接取角色当前面前方向 `player.move_dir`（空则退回当前朝向）作为剑气方向并锁定，蓄力期间推摇杆/推右摇杆都不再改方向。PC 端鼠标右键蓄力瞄准保持原样（`run.gd` 未改）。
- **测试**：`tests/attack_token_test.gd` 新增 `_test_rest_delay`（1.4s 仍占用、1.5s 后归还、原持有者让位、无人要时可拿回）并把三怪轮转窗口由 7s 放宽到 15s；headless 回归：`attack_token_test`、`qi_collision_test`、`migration_smoke`、`data_system_test`、`spider_reaper_test`（162 项）、`spider_combat_test`、`treasure_smoke_test`、`jux_phantom_test`、`jux_blink_test`、`demon_rage_pursuit_test`、`cavern_layout_test` 全部通过。
- **版本**：`export_presets.cfg` 升至 `version/code=100`、`version/name="1.99"`、Windows `file_version/product_version="1.99.0.0"`。
- **构建 v1.99**：
  - `apk/冷刃回廊.apk`：125,063,541 B，md5 `3533e03ea7ee4efedb95632cd0756c26`，versionCode 100 / versionName 1.99。
  - `exe/冷刃回廊.exe`：200,937,896 B，md5 `7efd96cb63dfa73602e4977fdf76c4e5`。
- 构建产物未入库；本轮改动已本地提交，未 push。

## 2026-12-28 再次合并 origin/master（PR #17 葬刀蛛震地特效/震飞倒地/横剪优先）+ 构建 v1.98（versionCode 99）

- **来源**：MaxiiaSun 提交 `2a55b7b`「葬刀蛛接入24°俯角震地特效、震荡波震飞倒地屏震与横剪优先判定」与合并提交 `7364c3a`（PR #17）。
- **合并**：v1.97（`4dfe709`）与 `origin/master` 合并为 `c6b4d60`；仅 `CHANGELOG.md` 有冲突（两边都在顶部追加记录），保留双方条目；`Godot/run.gd` 自动合并成功（本地 `QI_OUTLINE_RADII`/`afterglow` + 远端 `knock_player`/`knockdown`/`camera_shake` 均在）。带入 `combat_fx/ground_slam.png`、`heavy_landing.png`、`combat_fx.json`、`reaper_ai.gd`/`reaper_troop.gd`、`armed_motion.gd`、`Main.gd` 等。
- **回归**：headless `--import` 干净；`attack_token_test`、`qi_collision_test`、`migration_smoke`、`data_system_test`、`spider_reaper_test`（162 项 0 失败）、`spider_combat_test` 全部通过。
- **版本**：`export_presets.cfg` 升至 `version/code=99`、`version/name="1.98"`、Windows `file_version/product_version="1.98.0.0"`。
- **构建 v1.98**：
  - `apk/冷刃回廊.apk`：125,063,541 B，md5 `64a4780dae8fe8232dd6526f1985cb23`，versionCode 99 / versionName 1.98。
  - `exe/冷刃回廊.exe`：200,937,896 B，md5 `a42d0398de46531ea73463048b83f9cf`。
- 构建产物未入库；本轮改动已本地提交并推送 origin/master。

## 2026-12-28 合并 GitHub origin/master（PR #16 葬刀蛛分部位肉质/碰撞材质）+ 构建 v1.97（versionCode 98）

- **来源**：MaxiiaSun 提交 `b5115ac`「葬刀蛛分部位肉质与碰撞材质绑定，血肉禁火花，甲壳改红血」与合并提交 `7eb17ff`（PR #16）。
- **合并**：本地 `master`（`953a09f`，v1.96 剑气轮廓碰撞 + 消散/残辉 + PC 拉伸月牙修复）与 `origin/master` 合并为 `c226d0f`；`CHANGELOG.md` 与 `Godot/run.gd` 两边都改到，手工保留双方改动（本地 `QI_OUTLINE_RADII` 轮廓碰撞、`afterglow` 残辉/消散逻辑 + 远端 `hit_material` 肉质/材质受击与禁止火花逻辑），无冲突残留标记。带入远端 `combat_feedback.gd`、`data_registry.gd`、`data/enemies.json`、`data/materials.json`、`spiders2d/reaper_ai.gd` 与相关测试。
- **回归**：headless `--import` 干净；`attack_token_test`、`qi_collision_test`、`migration_smoke`、`data_system_test`、`spider_reaper_test`（葬刀蛛规则 151 项 0 失败）、`spider_combat_test` 全部通过。
- **版本**：`export_presets.cfg` 升至 `version/code=98`、`version/name="1.97"`、Windows `file_version/product_version="1.97.0.0"`。
- **构建 v1.97**：
  - `apk/冷刃回廊.apk`：125,018,067 B，md5 `78b08c2568e21e6c3020d3294ffe3bdb`，aapt2 确认 versionCode 98 / versionName 1.97。
  - `exe/冷刃回廊.exe`：200,895,168 B，md5 `65f1919c592c0461ebfff7d5ba8acb90`。
- 构建产物未入库；本轮改动已本地提交，未 push。

## 2026-12-28 修复「剑气很短就消失（像碰到地图）」+ 撞墙消散/残辉动画（v1.96，versionCode 97）

- **现象**：① 蛛巢深渊里贴墙/走廊放剑气，明明没碰到石头，月牙刚出手就在原地消散；② 撞到硬材质（墙/摆件）后剑气只是 0.1 秒原地线性淡出，没有消散动画，也没有残辉。
- **根因**：
  - ① 旧 `run._wave_wall_contact` 用扇环采样（弧心 `wave.pos - dir*0.84R`，半径 0.5R~1.3R，张角 ±span≈±1.12~1.22 rad=±64°~70°）。实测图集 `assets/fx/qi3d/base_E.bin`（4×2 格、每格 320px，1R≈96.5 贴图像素）月牙可见主体（alpha×max(rgb)≥0.30 最大连通块）前缘只到 1.28R（相对格中心）、横向半宽仅 0.60R；旧扇环侧翼在 ±70° 方向横向达 1.22R（=54px width1 / 88px 满蓄 1.65），比可见月牙宽一倍多 → 贴墙/走廊出手时看不见的侧翼先撞到 38px 网格实心墙，刚出手就消散。同时旧伤害多边形前缘相对 `wave.pos` 只探出 0.16R（贴图 0.44R），旧判定用精确角而贴图按 45° 档位选图，自由瞄准时朝向也有偏差。
  - ② 旧版撞硬材质仅设 `Shot.dissipate=0.10s`，`battlefield.gd` 里只把 alpha 乘线性衰减（帧冻结），另有 combat_feedback 的 0.11s 命中火花；没有消散动画与残辉（飞满时长末段只有 `life/0.32` 渐隐 + 第 8 帧碎散图）。
- **修复**：
  - `run.gd`：新增 `QI_FRAME_TICKS`、`QI_OUTLINE_ANGLES`、`QI_OUTLINE_RADII`（8 帧×角度半径表，由新增 `tools/qi_outline_table.py` 从 `base_E.bin` 掩码最大连通块实测生成，左右镜像）；`qi_frame_at` / `qi_outline` / `qi_sprite_angle`（45° 档位，与绘制 `di` 同公式）/ `_wave_polygon`；`_wave_wall_contact` 改为沿轨迹每 4px 采样、对轮廓多边形 AABB 内实心格用 `Geometry2D.intersect_polygons` 精确相交（返回相交重心作 contact）；敌人/虫卵命中沿用同一轮廓多边形（`_arc_polygon_touches_circle`），墙/摆件/敌人/虫卵共用同一份贴图轮廓，做到「看到哪里打到哪里」；删除旧 `WAVE_ARC_STEPS` / `WAVE_HARD_RADIUS_SCALE`（run.gd 内）。`QI_DISSIPATE_TIME` 0.10→0.28s，新增 `QI_AFTERGLOW_TIME=0.50s`、`Shot.afterglow`（写入/读取存档）；`update_waves` 状态机：飞行 → 消散 0.28s（原地）→ 残辉 0.50s（原地）→ 移除，两阶段不移动不结算命中；龙族 `pierce` 不变。
  - `battlefield.gd`：`QI_SLOT_COUNT` 6→8；新增 `QI_AFTERGLOW_TIME=0.50`、`QI_AFTERGLOW_FRAME=5`、`QI_AFTERGLOW_ALPHA=0.34`；`_qi_wave_state` 增加消散分支（帧推进到碎散帧 7、scale 1→1.22、fade=`(1-dp)^1.35`、前半段保留贴地影）与残辉分支（图集第 5 帧、scale 1.16→1.32、fade=`0.34*smoothstep(0,0.12,ap)*(1-ap)^1.5`、无阴影），新增 `shadow` 标志供 `_draw_wave_shadows` 跳过；新增加色碎光层 `_qi_fx`（`QiFxDraw`，`CanvasItemMaterial BLEND_MODE_ADD`，位于前后发光槽之后、`_over` 之前）与 `_draw_qi_fx`（16 个确定性像素块从轮廓外飞散，HD-2D 走 `to_screen/_near` 换算，不占用 run 随机数）。
  - 新增 `tests/qi_collision_test.gd`（轮廓表/多边形/墙碰撞/消散残辉状态机回归）、`tools/qi_outline_table.py`（`--overlay` 可出叠加校验图）。
- **量化对比**（真实蛛巢第 1 层 seed 4567，240 个合法出手位×16 方向，<60px 就消散占比）：width=1.0 旧 48.3% → 新 25.0%；width=1.65（满蓄）旧 68.8% → 新 33.3%（新版剩余部分是正对墙的自然撞墙）；平均飞行距离 91→152px / 53→123px。
- **独立审核**（子 Agent）：
  - 代码审核 PASS：独立复测图集 8 帧前缘/半宽、重跑 `qi_outline_table.py` 与 `run.gd` 常量逐值一致（0 不匹配）；墙碰撞遍历方向/插值/OOB/关门/穿透/硬材质路径均正确；性能 34µs/次 vs 旧 148µs/次（约快 4.2 倍）；残留低严重级观察项 4 条（测试仅断言静态表、缺前缘追击用例、消散末段 scale 1.22→残辉 1.16 在 alpha≈0 时交接、碎光不走 cover_cut）不阻塞。
  - 真机视觉验收 PASS（Windows RTX 4070 Vulkan Forward+，1600×900 CANVAS_ITEMS，探针跑真实 Main.tscn 蛛巢第 1 层）：贴墙平行发射飞 27 tick≈397px 才撞右端墙（旧版 tick0 即消散）；正对墙 tick11 `pos=(479,558)` 接触墙格 (11,13)、gap_x=20px 未插墙；消散 8 帧≈0.267s、残辉 16 帧≈0.533s、`seen_glow=true`、残辉阶段无地面阴影、无闪回/遮挡错误；普通飞行月牙完整（v1.95 渲染未回退）；stderr 0 字节、无 SCRIPT/shader 报错。
- **验证**（vm headless）：`qi_collision_test`、`migration_smoke`、`attack_token_test`、`data_system_test`、`jux_phantom_test`、`jux_blink_test`、`treasure_smoke_test`、`demon_rage_pursuit_test`、`spider_combat_test`、`spider_reaper_test`、`town_ui_test`、`cavern_layout_test`、`cavern_props_test` 全部 PASS（回退旧扇环的副本上 `qi_collision_test` 可复现原 bug 失败）。
- **版本**：`export_presets.cfg` 升至 `version/code=97`、`version/name="1.96"`、Windows `file_version/product_version="1.96.0.0"`（含上一轮 v1.95 未提交的 PC 拉伸月牙修复一并入库）。
- **构建 v1.96**：
  - `apk/冷刃回廊.apk`：125,009,875 B，md5 `3b2d0dba2fee07ced52305c145921ffe`，`--export-debug "Android"` 导出，aapt2 确认 versionCode 97 / versionName 1.96，debug 签名，仅 arm64-v8a，包内 `assets/fx/qi3d/` 24 个 `.bin`，无 tools/tmp 残留，已删 `.idsig`。
  - `exe/冷刃回廊.exe`：200,886,192 B，md5 `bdbfa7c6487f72d02727e4667d5efe5b`，PE32+ 单文件（内嵌 pck），FileVersion/ProductVersion 1.96.0.0。
- 构建产物未入库；本次改动已本地 commit，待用户确认后推送 origin/master。

## 2026-12-28 修复 PC 实机「剑气只有贴地阴影、没有月牙光效」+ 构建 v1.95（versionCode 96）

- **现象**：v1.94 在 PC 上实机游玩时，剑气仍有判定与地面椭圆阴影，但发光月牙完全不显示（Android / 960×600 小窗不复现）。
- **根因**：PC 洞窟里 `Main._sync_pc_title_scale_mode()` 会把 root window 切到 `Window.CONTENT_SCALE_MODE_CANVAS_ITEMS`，窗口被拉伸后渲染目标 `rt` 远大于画面内容（1600×900 → rt 2400×1348；1920×1080 → rt 3455×1941），而 `shaders/qi_glow.gdshader` 的像素栅格与遮挡采样用的是 `SCREEN_UV / SCREEN_PIXEL_SIZE`（屏幕像素），`rect_origin` 却是画布内容坐标（1:1）；两者对不上导致 `uv01` 整块越界被 `discard`，整个月牙不绘。阴影层 `_draw_wave_shadows` 走 `draw_colored_polygon`，不依赖屏幕 UV，所以只看得见影子。
- **修复**（`battlefield.gd`、`shaders/qi_glow.gdshader`、`shaders/qi_shadow.gdshader`）：
  - `qi_glow.gdshader`：不再用 `SCREEN_UV/SCREEN_PIXEL_SIZE`；由绘制矩形自身的 `UV → uv01_in → local_px = rect_origin + uv01_in*rect_size` 还原画布局部像素再量化到 `pixel`（2px）栅格；遮挡采样改用 `block_center * cover_uv_scale + cover_origin_uv`（新增 uniform `cover_uv_scale`、`cover_origin_uv`）。4×4 盒式平均、`blend_add, unshaded`、fade / cover_cut 逻辑不变。
  - `qi_shadow.gdshader`：遮挡采样改为 `texture(cover_tex, UV)`，UV 由 `_draw_wave_shadows` 的 `draw_polygon(pts, cols, uvs)` 传入（画布像素 × `cover_uv_scale` + 高物层原点偏移）。
  - `battlefield.gd`：`_qi_wave_state` 去掉 `get_global_transform_with_canvas()` 换算，`corner = sc - size/2` 直接在战场局部（=画面内容像素）对齐 2px 栅格；`_draw_wave_sprite` 新增 `cover_uv_scale/cover_origin_uv` 参数；新增 `_qi_cover_uv_scale()`（`1 / get_viewport_rect().size`）；`_draw_wave_shadows` 改 `draw_polygon` 带 UV。
- **验证**（Windows 真机 RTX 4070 Vulkan Forward+，探针 exe = 仓库 fc7fceb + 本修复 + `_probe_main.gd`，跑真实 Main.tscn / cavern / run.tick 满蓄放剑气）：
  - 修复前：`CANVAS_ITEMS` 1600×900 复现「有阴影无月牙」；`VIEWPORT` 模式一切正常。
  - 修复后：A(VIEWPORT 1067) / B(CANVAS 1600×900，rt 2400×1348) / C(CANVAS 1920×1080，rt 3455×1941) / D(CANVAS 1067) / E(1920×1080 朝北，后层槽) 五个环境全部出月牙，2px 像素块正确；C/E 中墓碑等摆件的 `over_view` 遮挡仍能正确挖掉被挡部分；日志 `PROBE_DONE` 无 shader 报错。
  - vm headless 回归：`--import` 干净；`attack_token_test`、`migration_smoke`、`data_system_test` 均 PASS（`custom_samplers` 报错为 headless dummy 渲染器既有无害噪声）。
- **版本**：`export_presets.cfg` 升至 `version/code=96`、`version/name="1.95"`、Windows `file_version/product_version="1.95.0.0"`。
- **构建 v1.95**：
  - `apk/冷刃回廊.apk`：124,997,422 B，md5 `15a69e24de9b7c16b0c2eaa416a7e307`，aapt2 确认 versionCode 96 / versionName 1.95，debug 签名。
  - `exe/冷刃回廊.exe`：200,882,272 B，md5 `c723338af97fab14c3be440f9d85e084`，PE32+ 单文件（内嵌 pck）。
- 构建产物未入库；本轮改动未 commit/push。

## 2026-12-28 跃斩落地横剪优先结算伤害

- **原因**：`leap_scissor` 落地触发震荡波 `0.5` 会先上 `0.85s` 无敌保护，挡掉紧随其后的 `1.5` 横剪，导致站在正面吃砸反而比只吃横剪少掉血。
- **改动**（`Godot/spiders2d/reaper_ai.gd`）：`_slam_wave()` 判定时若主角同时处于同一招后续 `hit_on` 横剪扇形内，按 `act` 名称查表（去掉 `p2_` 前缀）优先以横剪伤害倍率 `1.5` 结算（并同样震飞倒地 + 屏震 + 触发 `0.85s` 无敌防止后续 `hit_on` 重复扣血）；仅在背面/侧面圈内不在横剪范围时结算震荡波 `0.5`。
- **验证**（`Godot/tests/spider_reaper_test.gd`）：补充正面优先结算 `1.5` 与背面圈内结算 `0.5` 断言，`data_system_test.gd`（PASS）与 `spider_reaper_test.gd`（162 项，失败 0）通过。

## 2026-12-28 调整葬刀蛛横剪与跃斩横剪伤害

- **改动**（`Godot/data/enemies.json`）：`spider_reaper.reaper.attacks` 中 `scissor` 伤害倍率 `0.75 → 1.0`，`leap_scissor` 伤害倍率 `0.9 → 1.5`。
- **验证**：`data_system_test.gd`（PASS）与 `spider_reaper_test.gd`（161 项，失败 0）通过。

## 2026-12-28 震荡波击飞接入主角后仰倒地动画与 Boss 砸地振荡屏震

- **原因**：原 `Hurt` 受击动画仅 0.33s 轻微后仰，配合震飞 110px 打击感偏弱，且缺少砸地屏幕震动。
- **配置与数据**（`Godot/data/enemies.json`、`Godot/data_registry.gd`、`Godot/data/README.md`）：`slam_wave` 新增 `knockdown: 0.72`、`shake_scale: 3.5`、`shake_duration: 0.28`，并由 `DataRegistry._make_reaper()` 校验。
- **后仰倒地与起身**（`Godot/run.gd`、`Godot/armed_motion.gd`）：`Run.Player` 新增 `knockdown` / `knockdown_max` / `knock_dir`，`knock_player()` 同步写入；倒地期间锁定输入，由 `armed_motion.gd` 复用现有 `DEFEAT`（`Defeat`）剪辑按「0–45% 快速后仰倒地 → 45–72% 短暂躺平 → 72–100% 倒播起身」播放，并朝向冲击波来源。
- **屏幕震动**（`Godot/combat_feedback.gd`、`Godot/run.gd`、`Godot/Main.gd`、`Godot/spiders2d/reaper_ai.gd`）：`CombatFeedback` 新增独立 `trigger_shake(direction, scale, duration)`（带余震振荡衰减与整像素对齐，不影响常规受击单向短震）；`run.camera_shake` 信号连接至 `Main.gd`，由 `ReaperAi._slam_wave()` 在砸地瞬间触发。
- **测试与验证**（`Godot/tests/spider_reaper_test.gd`）：`_slam_wave()` 补充 `knockdown` 与 `camera_shake` 校验；`data_system_test.gd`（PASS）与 `spider_reaper_test.gd`（161 项，失败 0）全部通过，RTX 4080 SUPER 实景录帧确认后仰→倒地→起身与振荡屏震表现正常。待真人试玩确认震幅与倒地时长手感。

## 2026-12-28 葬刀蛛落地/砸地震荡波接入攻击判定与震飞主角

- **原因**：让葬刀蛛跃斩落地与转阶段咆哮砸地的大圈震荡波具有真实攻击判定，击中未无敌的主角时将其向外震飞一段距离。
- **配置与解析**（`Godot/data/enemies.json`、`Godot/data_registry.gd`、`Godot/data/README.md`）：`spider_reaper.reaper` 新增可选字段 `slam_wave`（`radius: 244.0` 与 `ground_slam` 2× 外圈半径一致、`damage: 0.5`、`knock_speed: 620.0`、`knock_drag: 6.5`、`lock: 0.22`）；`DataRegistry._make_reaper()` 解析并校验参数合法性。
- **击飞与判定**（`Godot/run.gd`、`Godot/spiders2d/reaper_ai.gd`、`Godot/spiders2d/reaper_troop.gd`）：
  - `Run.Player` 新增 `knock` 与 `knock_drag`，新增 `knock_player(velocity, drag, lock)`；每帧主角移动段统一经 `_move_player()` 推进击飞并指数衰减（不穿墙、不影响旧存档兼容）。
  - `ReaperAi._slam_wave()` 在 `leap_scissor` / `p2_leap_scissor` 的 `land` 事件及 `phase2_enter` 的 `slam` 事件触发（`death` 不伤害主角）：按地面距离判定，未处于无敌/隐身/被钉住时扣血（二阶段附带毒）并沿远离圆心方向震飞与短暂硬直；闪避无敌帧与圈外可完整躲避。因受击自带 `0.85s` 无敌保护，吃中震荡波被震飞后不会再紧接着吃同招横剪。
  - `ReaperTroop.draw_marks()` 在跃斩落地前绘制 `slam_wave.radius` 的淡色地面预警椭圆圈。
- **测试与验证**（`Godot/tests/spider_reaper_test.gd`）：同步更新跃斩命中与绕背躲避断言，新增 `_slam_wave()` 覆盖圈内扣血震飞硬直、撞墙保护、无敌帧躲避、圈外不中、`phase2_enter` 砸地震飞与 `death` 砸地不伤人；`data_system_test.gd`（PASS）与 `spider_reaper_test.gd`（160 项，失败 0）全部通过。待真人试玩确认击飞距离、硬直时长与预警圈透明度手感。

## 2026-12-28 葬刀蛛 Boss 接入 24° 俯角纯物理震地特效（走路轻震 + 跃斩重落地）

- **原因**：为大体型 Boss「葬刀蛛」补充区分于爆炸特效的纯物理震地反馈（无火光、无火星、无高烟柱），覆盖沉重走路落步与跃起落地/重砸场景。
- **新特效入库**（`art/spider-2d/tools/fx/own/{heavy-landing,ground-slam}.gd`、`list.json`、`run.sh`、`Godot/combat_fx/{heavy_landing,ground_slam}.png{,.import}`、`Godot/data/combat_fx.json`）：基于 `pixelfx-godot` 的 `impacts/heavy-landing` 与去爆炸冷灰版 `impacts/ground-slam`，按项目现有 24° 俯角管线（`Floor.SY = 0.4067`、`UP = 0.9135`）与 14 色硬边真像素导出（`fix_alpha_border=false`）：
  - `heavy_landing`（`29×14`，15 帧，20 fps，紧凑单脚版）：去掉外层白圆圈，仅保留扁平受压点、浅凹与 4 条冷灰短裂纹、轻尘与 5 颗震跳小石子，适配单只步足脚尖。
  - `ground_slam`（`243×99`，35 帧，20 fps，大体型 Boss 版）：游戏 2× 渲染尺寸 `486×198 px`（显著大于整只 Boss），去掉橙黄火光、火星与高耸烟柱，保留扁平冷白压闪、冷暗凹坑与 12 条放射干裂纹、双层同心 24° 冲击波圈、低矮滚尘环与 34 颗弹跳石块。
  - `Godot/data/combat_fx.json` 保留原有 15 条记录不变，仅新增上述 2 条（共 17 条）。
- **接入葬刀蛛动作**（`Godot/spiders2d/reaper_troop.gd`）：新增 `_bursts` 队列、`STEP_FX` / `SLAM_FX` 与 `Show.leg_air`，复用 `field.spiders.under` 画在角色脚下层：
  - `walk` / `p2_walk` 对 `fposmod(time, seconds)` 取模读取 `shade.json` 六条步行腿的真实三维脚尖 `z` 高度，每条腿从悬空（`z > 0.45`）落回地面那一拍，按 `Vector2(tip.x, tip.y).rotated(facing * PI/4) * Vector2(1.0, TILT) * (scale / DOT)` 精确在对应脚尖像素处触发单脚 `heavy_landing`。
  - `move.events` 命中 `land`（`leap_scissor` / `p2_leap_scissor`）或 `slam`（`phase2_enter`、`death`、`p2_death`）时在 Boss 脚下触发大圈 `ground_slam`。
  - 切换房间时清空 `_bursts`。未改动任何判定、数值或音效配置。
- **验证**：RTX 4080 SUPER Forward+ 实景渲染 8 向（E/SE/S/SW/W/NW/N/NE）走路与跃斩落地序列帧，确认每条腿落尘精准对齐脚尖、大圈冲击波完整包覆并大于整只 Boss 且无异常白块/遮挡；`data_system_test.gd`（PASS）与 `spider_reaper_test.gd`（151 项，失败 0）全部通过。待真人试玩确认步频密度与是否配屏震。

## 2026-12-27 葬刀蛛 Boss 接入分部位肉质与碰撞材质绑定（腿/镰刀臂金属）

- **原因**：让葬刀蛛的蜘蛛腿和镰刀臂改为金属硬部位并绑定现有碰撞材质系统（`materials.json` + `material_hit`），同时实现分部位伤害倍率；给所有血肉材质（`flesh`、`dead_flesh`）关掉火花；并将甲壳类（`chitin`）血色改为红血（与 `flesh` 同色）。
- **材质火花开关与血色**（`Godot/data/materials.json`、`Godot/data_registry.gd`、`Godot/combat_feedback.gd`）：新增可选字段 `spark`（默认 `true`）；`flesh` 和 `dead_flesh` 设为 `false`，全游戏所有血肉/死肉敌人命中后只飙血不出火花。`chitin` 的 `blood_color` / `blood_dark_color` / `blood_drop_color` 由绿（`#6bc47d` / `#2b5e43` / `#52a866`）改为红血（`#e3314c` / `#8c1631` / `#c62643`）。`CombatFeedback.Impact` 保存 `spark`，`draw_impacts()`、`on_material_hit()` 和 `advance()` 按 `spark` / `blood` 独立判断存留与绘制。
- **配置**（`Godot/data/enemies.json` 的 `spider_reaper.reaper.hitzones`、`Godot/data_registry.gd`）：新增可选 `hitzones` 配置块，由 `DataRegistry._make_reaper()` 解析校验，并新增 `DataRegistry.reaper_shade()` 懒加载缓存 `spiders2d/reaper/shade.json`（无需 Spine 运行库）。
  - `arm`（两条镰刀臂，关节组 `[6, 7]`）：`metal`（只出火花不出血），伤害倍率 `0.05`
  - `leg`（六条蜘蛛腿，关节组 `[0..5]`）：`metal`（只出火花不出血），伤害倍率 `0.15`
  - `head`（头部，点 `33`）：`chitin`（出血 + 火花），伤害倍率 `0.6`
  - `abdomen`（腹部，点 `32`）：`flesh`（只飙血不出火花，可吸血），伤害倍率 `1.3`
- **判定与结算**（`Godot/spiders2d/reaper_ai.gd`、`Godot/run.gd`）：新增 `has_hitzones`、`hit_in_arc`、`hit_on_segment`、`hit_in_polygons`，按带符号表面距离选出最先吃刀/最深入的部位；近战挥砍、幻影挥砍、剑气、影袭与幻影影袭五个入口全部接入，将命中的部位传入 `damage_enemy(..., hitzone)`。
  - 命中金属部位（腿/镰刀臂）通过 `material_hit` 发送 `"metal"`，触发金属音效（`hit-metal-*.ogg`）、金色火花、硬甲顿帧，且不流血、不吸血、不触发血怒回血；命中头部发送 `"chitin"`（红血 + 火花）；命中腹部发送 `"flesh"`（红血、无火花、可吸血）。
  - 飘字区分：倍率 `> 1.0` 用 `KHAKI`，`< 0.5` 用浅灰，`< 1.0` 时保留一位小数以免低倍率刮痧显示 `0`。
  - 未传 `hitzone` 的直接 `damage_enemy` 调用与普通敌人保持原行为不变；`reaper.sounds.clash` 原先已绑定 `light_metal`。
- **文档与测试**：更新 `Godot/data/README.md` 补充 `spark` 与 `hitzones` 字段说明；`tests/spider_reaper_test.gd` 新增 `_hitzones()` 校验四部位配置、挥砍/影袭/剑气命中、倍率伤害与 `material_hit` 信号；`tests/data_system_test.gd` 新增 `spark`/`blood` 组合及 `CombatFeedback` 实际播放金属受击音校验。
- **合并与验证**：已快进合并 `origin/master`（`fc7fceb`，攻击令牌 + 八向剑气 v4），`Godot/run.gd` 自动合并成功，`CHANGELOG.md` 顶部冲突已同时保留两边记录；`spider_reaper_test.gd`（151 项，0 失败）、`attack_token_test.gd`（PASS）与 `data_system_test.gd`（PASS）全部通过；真人听感与真机/实景打击手感待试玩确认。

## 2026-12-27 合并剑气 v4（八向 2D「月牙·流光」图集 + 硬材质消散 + 屏幕方向补偿），重构 v1.94（versionCode 95）

- **来源**：上一会话在临时副本 `.work_sword_qi_dbl/ingame/Godot`（基于 `d7e35de`）做的整套剑气改造，此前从未进正式仓库。本轮以 `d7e35de` 为 base、当前 `3fdcc6b`+攻击令牌为 ours、临时副本为 theirs 做三方合并，落在 `battlefield.gd`、`run.gd`、`Main.gd`、`cavern/cavern.gd` 四个文件；只有 `battlefield.gd` `_ready()` 一处冲突（新到的 `reapers` 节点与剑气三层槽位并留，前层槽仍排在 `_over` 之前）。
- **并入内容**：
  - 八向 2D 图集「月牙·流光」：`assets/fx/qi3d/{base,gold,red}_{E,SE,S,SW,W,NW,N,NE}` 24 张 1280×640（4×2 格、每格 320，即 v3 曝光校正版，`cmp` 与 `out_v3/atlas` 24 张逐字节一致）；`QI3_ARC_RADIUS_640=193`、2px 像素块 `shaders/qi_glow.gdshader`（`blend_add`，4×4 均匀采样 + 高物遮挡挖除 + fade）+ 贴地阴影层 `shaders/qi_shadow.gdshader`；每层前后各 6 个发光槽（按剑气落点与主角 y 决定前后），前层排在 `_over` 高物遮挡层之前。
  - 硬材质碰撞：`run._wave_wall_contact`（1.3R 轮廓沿轨迹扫实心墙/关门）与 `_wave_hard_fixture`（石/金属/晶体/骨/木/轻金属/盾 摆件）→ 停在原地 `QI_DISSIPATE_TIME=0.10s` 淡出（`Shot.dissipate`，写入存档字段）；龙族穿透剑气除外。
  - 屏幕方向补偿（v4）：`battlefield.fan_world_dir`（屏幕直线 `S0+aim*120` 经 `to_map` 反求世界方向）+ `run._fan_angle`，英雄 3 处 + 幻影 3 处剑气生成及出生偏移（28；龙族双发第二道 72）统一改用补偿方向；`Main.gd` 注入 `run.battlefield`；非 HD-2D 不补偿，敌人子弹不补偿。`tests/qi_hd2d_preview.gd` 日志加 `scr=`/`ps=` 字段。
  - `cavern.update_occluders(hero, others, masked, waves)`：飞过高物身后的剑气也会打开该高物，供 `over_view` 遮挡。
- **为正式仓库做的适配**（与临时副本不同处）：
  - **图集打包**：临时副本用 `Image.load_from_file(ProjectSettings.globalize_path("res://…png"))` 直读源 png，导出的 APK/EXE 里没有源 png 会读不到（且导入成 .ctex 后近透明像素 RGB 与烘焙产物不一致）。本仓库把 24 张图集按原始 PNG 字节存为 `assets/fx/qi3d/*.bin`，三个导出预设的 `include_filter` 追加 `assets/fx/qi3d/*.bin`，`_qi3_sheet` 改为 `FileAccess.get_file_as_bytes` + `load_png_from_buffer` + `ImageTexture.create_from_image`（无 mipmap、逐字节无损）。
  - 删掉临时副本里没用到的残留常量 `QI_SHEET / QI_SHEET_GOLD / QI_ARC_RADIUS_512`（引用了未入库的 `sword_qi_seedream_sheet*.png`）。
  - 不带入旧备份素材 `qi3d_moon3d_bak/`、`qi3d_yueya_backup/`、`sword_qi_seedream_sheet*.png` 和 `tools/tmp_*`；带入 `tests/qi_hd2d_preview.gd`、`qi_hd2d_probe.gd`、`qi_ingame_preview.gd`、`qi_room_probe.gd`、`qi_spot.gd`、`tex_check.gd`。
  - `tests/migration_smoke.gd`：四处把场地铺平（`tiles.fill(FLOOR)`）后同时清空 `dungeon.fixtures` —— 硬质摆件现在会挡住剑气，原测试只清 tiles，第三段剑气会在 (694,281) 的石块处消散、离木桩差 8px 打不到。
- **回归验证**：
  - headless 全部通过：`attack_token_test`、`data_system_test`、`migration_smoke`（28104 door checks）、`spider_combat_test`、`spider_reaper_test`（132 项）、`cavern_layout_test`、`cavern_props_test`、`spider2d_bake`、`jux_phantom_test`、`jux_blink_test`、`treasure_smoke_test`、`town_ui_test`、`demon_rage_pursuit_test`。
  - OpenGL 3（xvfb + llvmpipe）独立着色器烟测：`qi_glow.gdshader` + `.bin` 解码的 ImageTexture 编译、绘制正常（朝右月牙、2px 像素块、加色发光均正确）。
  - 实机整套采集脚本 `tests/qi_hd2d_preview.gd` 在新版 4 层蛛巢第 1 层（摆件/植被/光照比 v1.92 重得多）下，llvmpipe 软件渲染 960×600 跑满 900s 仍未出第一张截帧（预热 14 帧都没走完），属环境渲染耗时，未记为通过；剑气绘制链路的着色器与槽位逻辑与此前已审核的 v4 临时副本逐行一致，仅图集改走 `.bin` 字节解码（24 张与 `out_v3/atlas` 逐字节一致）。
- **版本**：`export_presets.cfg` 升至 `version/code=95`、`version/name="1.94"`、Windows `file_version/product_version="1.94.0.0"`。
- **构建 v1.94**（`--headless --import` 后导出）：
  - `apk/冷刃回廊.apk`：124,997,422 B，md5 `de95664128fa2a6beec609f896106efe`，aapt2 确认 versionCode 95 / versionName 1.94，debug 签名（`CN=Android Debug`），仅 arm64-v8a，minSdk 24，已去掉 `.idsig`；包内 `assets/assets/fx/qi3d/` 共 24 个 `.bin`，抽检 `base_E.bin` md5 与仓库一致。
  - `exe/冷刃回廊.exe`：200,881,104 B，md5 `5c2cf8347a7b934fd17c4c9392e2a0dd`，PE32+ GUI x86-64 单文件（内嵌 pck），FileVersion/ProductVersion 1.94.0.0；pck 目录含 24 个 `qi3d/*.bin` 条目（+6.4 MB 即图集字节）。
- 构建产物未入库；本轮改动未 commit/push。

## 2026-12-27 整合攻击令牌 + GitHub 最新代码（蛛巢 4 层 / 迷宫与战争迷雾 / 葬刀蛛）并构建 v1.93（versionCode 94）

- **拉取**：本地 `d7e35de`（v1.92 基线）→ `origin/master` `3fdcc6b`（fast-forward 3 个提交，Merge PR #15）。新内容：`d4163d5` 蛛巢深渊扩成 4 层（前三层房间数递增的迷宫式长主路，下层之门固定在最远房间，奖励房在岔路；地图只显示去过的房间即战争迷雾；副本各自独立，打完首领结算回小镇）；`9d53431` 第 1 层守关精英 Boss「葬刀蛛」（`EnemyType.SPIDER_REAPER`，`spiders2d/reaper_ai.gd` + `reaper_troop.gd` 8 向 Spine 骨骼动画，`data/spider_boss.json`、`data/enemies.json` 的 `reaper` 段、`tests/spider_reaper_test.gd` 等）；`3fdcc6b` 合并 PR #15；共 153 个文件 +4285/−467。
- **合并方式**：先把本地未提交的 `run.gd`（攻击令牌）与 `CHANGELOG.md`（v1.92 记录）stash，`git merge --ff-only origin/master` 后再 pop。`run.gd` 自动合并成功；`CHANGELOG.md` 顶部冲突保留上游 111 行新记录，本地 v1.92 记录段原样接在其后。`spider_ai.gd`、`export_presets.cfg`、4 张 `baked/*_shade.png` 上游未改动，原样保留。
- **攻击令牌（上一会话完成、本轮首次入库）**：开局近战 2 / 远程 1；蜘蛛招式只从有空位令牌的招里随机（吐丝/吐毒走远程，咬/扑/砸/喷火走近战），骷髅剑盾、冲锋怪、母蛛俯冲、齐射 Boss、术士施法、接触伤害都要先拿到对应令牌；一招结束 / 死亡即 `release_attack_token`；每首次踏入 5 间新房总令牌 +1 随机分配；令牌数量与 `rooms_passed` 写入崩溃存档，读档恢复。`tests/attack_token_test.gd` 覆盖初始值、近战/远程上限、5 房扩容与重复进房不计数、保存字段、招式分类。新 Boss 葬刀蛛只作为守关怪独占一间房（`room.guard`），不与其他怪争用令牌，死亡时走统一的令牌回收。README 增加「怪物攻击令牌」小节。
- **回归验证**（headless）：`attack_token_test`、`data_system_test`、`migration_smoke`、`spider_combat_test`（含 3 层刷怪统计）、`spider_reaper_test`（葬刀蛛规则 132 项）、`cavern_layout_test`（821 间房）、`cavern_props_test`、`treasure_smoke_test`、`town_ui_test`、`spider2d_bake`、`jux_phantom_test`、`jux_blink_test`、`demon_rage_pursuit_test` 全部通过；xvfb（OpenGL 3 软件渲染）启动主场景 40 帧无脚本报错。`cavern_flow_test` 在 llvmpipe 下极慢，未跑。
- **版本**：`export_presets.cfg` 升至 `version/code=94`、`version/name="1.93"`、Windows `file_version/product_version="1.93.0.0"`。
- **构建 v1.93**（`--headless --import` 后导出）：
  - `apk/冷刃回廊.apk`：118,629,272 B，md5 `7390d0f5e5c4875aee26db12de3cb246`，aapt2 确认 versionCode 94 / versionName 1.93，debug 签名（`CN=Android Debug`），仅 arm64-v8a，minSdk 24，已去掉 `.idsig`。
  - `exe/冷刃回廊.exe`：194,437,424 B，md5 `1984e12256130fde796aab6b923811de`，PE32+ GUI x86-64 单文件（内嵌 pck，测试与 tools 不入包），FileVersion/ProductVersion 1.93.0.0。
- 构建产物未入库；本轮改动（攻击令牌 + 冲突解决、README、export_presets、CHANGELOG、4 张 shade 图集）未 commit/push。

## 2026-12-27 新增蜘蛛精英 Boss「葬刀蛛」（原型叫镰爪蛛）：8 向 Spine 骨骼动画，已能在游戏里打

- **原因**：要一个近战远程都有、以镰刀前爪为主的精英 Boss，用 Spine 运行库保证动作质量。
- **一阶段**：180° 横向剪切；左右爪前刺接 90° 横扫；远程是跃起扑向主角，落地接 180° 剪切。起跳前 0.12 秒落点锁定，可以绕到背后躲开。
- **二阶段**（半血）：双爪渗毒，攻击附带中毒，动作快 1.2 倍；新增投技：右爪刺中就钉住，左爪连刺三下再甩飞。闪避、受击保护和隐身都能躲开，刺空后刀会卡住一会儿。
- **提速**（同日按试看意见）：所有出招、转阶段和走路比初版快 1.2 倍，二阶段仍在此基础上再快 1.2 倍；跃斩离地到落地另外再快 1.5 倍，滞空 0.49 → 0.27 秒（二阶段 0.23 秒）。待机、死亡和出招间隔没变。一处调整：`art/spider-boss/tools/moves.py` 的 `PACE` 和 `JUMP`；走速在 `enemies.json`（64 → 77）。
- **软体变形**（同日按试看意见）：腹部改成软的，五个质点用弹簧拴在身上，按这一招的真实加速度拖后、压扁、鼓出、回弹，体积大致守恒；动作越重变形越大（走路约 5%，横剪约 10%，跃斩约 40%～50%），头胸硬壳只压一点。这部分烘焙在骨架动画里，强度在 `moves.py` 每招的 `heft` 和 `rig.py` 的 `BELLY`。挨打、起步、急停的晃动在 `reaper_troop.gd` 里实时算，顺着受击方向推。镰刀不受影响，伤害判定没变。
- **衔接**：转身改成 45° 一格转过去，不再直接跳；换朝向时动作过渡不中断；收招过渡 0.10 → 0.22 秒；走路不再按整像素抖动；关键帧按 120 帧烘焙，刀尖不再偏离刀光。
- **规则**：`spiders2d/reaper_ai.gd`。数值在 `enemies.json` 的 `spider_reaper`，招式时间表在新的 `spider_boss.json`；规则不依赖运行库。`run.gd` 加了被钉住的状态 `player.held` 和无视受击保护的 `gore_player()`，`Main.gd` 给 `elite` 怪显示大血条。
- **画面**：`spiders2d/reaper_troop.gd` 把骨架画进离屏画布，再按前后顺序贴进战场；地上的预警圈就是判定范围。钉在爪上的主角用的是游戏里主角的受击姿势。素材在 `spiders2d/reaper/`（8 份骨架共 31 MB，一张图集）。
- **运行库**：用官方 spine-godot 4.3，放在 `Godot/bin/`，已加进 `.gitignore`；安装和授权见 `docs/spine-runtime.md`。没装时照样能打，Boss 画成多边形。
- **正式造型**（同日按定稿设定图）：原型用的幼蛛素材全部换掉，改名「葬刀蛛」。背上插着十二把不同的兵器，各自是独立部件，跟着软肚子一起动，被甩时会颤；步足和前臂直接从设定图上切，腿长和站姿也按图改。二阶段只有两把镰刀淌毒，眼睛变黄绿。招式、判定和数值没变。
- **真像素和体型**（同日按试看意见）：画面改成和蜘蛛小怪同一套真像素：1 点等于 2 个单位、非实心即空、56 色、描墨边、对齐屏幕像素，每秒摆 10～24 次姿势；影子由三维关节照主光投出来（`reaper/shade.json`）；它不跟着远近虚化。镰刀换成设定图全身像上那把（宽刃、暗芯、内侧锯齿）。体型放大 1.5 倍，招式范围、站位距离一起放大，走速 77 → 100；挨刀范围单独配成 `hurt_radius`，撞墙半径不变，否则过不了岩缝。
- **修正**：Boss 判断「隔着墙不出手」改按主角的宽度看，以前按自己的身宽，体型一大，主角贴墙站着它就不出手。
- **数值**（同日按试玩意见）：基础血量 320 → 1350。主角贴身站桩每秒打 44～80 点，原来 4～7 秒就能打死；用自动对打模拟，1 级主角在第 1 层打一场约 40～60 秒。伤害、冷却和二阶段的半血线没改。
- **第 1 层守关**（同日）：葬刀蛛守在蛛巢第 1 层的下层之门，那间只刷它一只，打死才开门；房间换成 Boss 房的大小和外形（地面是旧房间的 3～4 倍），不抽环形。由 `dungeon.json` 的 `floor_rules` 新字段 `guard` 配置，外形能不能用看 `shapes` 的 `guard`；骨架在进这一层时就先读好。打到一半的旧存档，当前层照旧刷小怪。Boss 名字下面垫了深色底。
- **素材来源**：头、肚子、镰刀和兵器由本地 Qwen-Image 生成，图集 2048×888，8 份骨架共 31 MB。生成脚本在仓库外的 `art/spider-boss/tools/`（`parts_blades.py` 拆件，`pixel.py` 变成游戏像素，`rig.py` 出骨架，`to_game.py` 导入）。
- **性能**（RTX 4080 SUPER，960×600，不限帧）：每帧中位数 2.6 → 2.9 ms，99% 分位 3.0 → 4.6 ms（改真像素后重测）；骨架在线程里加载，Boss 首次出场最慢一帧 21 ms。
- **测试**：新增 `spider_reaper_view_test`（转身、挨打晃动、回位，要开窗口）、`spider_reaper_test`（132 项：八向判定、跃斩落点和躲避、二阶段提速和中毒、投技三连和释放、贴墙站也会挨打、90 秒自动对打、存读档、第 1 层守关流程）和 `spider_reaper_show`（演示；加 `-- --play` 直接进守关房自己打）。`data_system_test` 的怪物数量改为 15；`cavern_layout_test` 加查守关房的大小，以及 60 个种子里它都走得到每扇门。
- **验证**：上面两项、`migration_smoke`、`spider_combat_test`、`cavern_*`、`jux_*`、`demon_*`、`treasure_smoke_test` 通过；装和没装运行库都跑过。
- **没做 / 没验证**：数值没经真人试玩；击杀奖励还和普通怪一样（40 经验、0～2 金币）；声音只确认有输出，没听过；没测手机和网页版；骨架没能用本机的 Spine 编辑器打开（启动报 `Unable to load fonts`）。演示脚本退出时偶尔报一条 `Attempted to free invalid ID`，没查原因。

## 2026-12-26 地图加战争迷雾：只显示去过的房间

- **原因**：地图一开局就画出整层，长主路和岔路都失去了探索的意义。
- **做法**：`dungeon.gd` 新增 `seen_map()`，只给出去过的房间和它们之间的通道；右上角小地图（`Main.gd`）和面板地图页（`pc_hub_ui.gd`）都改用它，所有副本通用。没去过的房间不画，去过的房间里还没走过的门画一小截短线。
- **不漏底**：地图的框和居中位置只按去过的房间算；下层之门所在的房间不再提前标红，走到了才显示；「探索进度」只写已探索几间，不写总数。
- **存档**：去过哪些房间本来就存着，读档后地图照旧。
- **测试**：`data_system_test` 新增迷雾检查：逐间走 12 步，每步都只显示去过的房间，地图范围不泄露整层大小。
- **验证**：9 项无界面测试、`cavern_flow_test`、`hub_city_p6`、`hub_city_mobile` 通过。手机真机没测。

## 2026-12-26 蛛巢下层之门固定在最远的房间，奖励房全部放到岔路上

- **原因**：门原来出现在最后清完的那间，长主路的终点没有意义；宝箱、商店等又常常挡在必经之路上。
- **门**（`dungeon.gd` 的 `gate`、`run.gd`）：前三层的下层之门固定在离起点最远的房间，清完那间就开，不用清完全层。这间总是战斗房，也是全层名额最高的一档。
- **奖励房**（`_grow_rooms`、`_deal_specials`）：宝箱、商店、休整、奇遇都放在岔路上，不占去门的最短路线；而且不再占房间名额，在 6～8 / 10～15 / 18～24 间之外另加，总房间数为 9～11 / 14～19 / 25～31。已觉醒血脉后不出奇遇房，也不会补成战斗房。
- **主路**：从起点到门至少隔战斗房数量的 65%。环路打通后如果抄了近道，或把奖励房变成必经之路，就撤回。
- **地图**：小地图和地图页用红色标出门所在的房间，没去过也一直亮着；图例和说明同步改了。
- **存档**：多存一个 `gate`。打到一半的旧存档没有它，当前层仍按清完全层开门。
- **测试**：`data_system_test` 每层查 300 个种子：门在唯一最远的房间、必经之路上没有奖励房、战斗房数量在范围内、奖励房一间不少；`migration_smoke` 改为只清门那间就能下楼；`cavern_layout_test` 新增存读档和旧存档检查。
- **验证**：9 项无界面测试、`cavern_flow_test`、`hub_city_p6`、`hub_city_mobile` 通过。手机真机没测。

## 2026-12-26 蛛巢房间图改成长主路：最远的房间至少隔 65% 的房间

- **原因**：上一版房间连得太通，第 3 层二十来间房，走 7 间左右就到最远处。
- **生成**（`dungeon.gd` 的 `_grow_rooms`、`_try_rooms`）：先铺一条不回头的主路，长度为房间数的 65%（向上取整），剩下的房间挂成岔路和死胡同。环路减到每层 0 / 0～1 / 1～2 处，打通后最远距离变短的会撤回。每间房最多 3 扇门。
- **数据**：`dungeon.json` 的 `floor_rules` 新增 `reach`（主路占房间数的几成）。房间数、名额、刷怪表、特殊房数量没变。
- **结果**（每层 300 个种子，数的是最短路线）：

| | 第 1 层 | 第 2 层 | 第 3 层 |
|---|---|---|---|
| 最远的房间隔几间（平均） | 5.2 | 9.2 | 14.5 |
| 只有 1 / 2 / 3 扇门的房间 | 37% / 55% / 8% | 24% / 63% / 13% | 17% / 64% / 20% |

- **测试**：`data_system_test` 新增断言：每个种子最远距离不少于 65%，没有四扇门的房间，三扇门的不到三成。
- **验证**：9 项无界面测试、`cavern_flow_test`、`hub_city_p6`、`hub_city_mobile` 通过；换层耗时最多约 26 ms。手机真机没测。

## 2026-12-26 蛛巢前三层：越往下房间越多、越绕，刷怪分层

- **原因**：前三层原来房间数差不多，挨着的房间全部打通，刷怪表和名额也一样，往下走没有变化。
- **数据**：`dungeon.json` 的蛛巢主题新增 `floor_rules`，每层一条，写房间数、网格、岔路、环路、特殊房、名额和刷怪表；原来的 `spawn_budget`、`spawns` 并入其中。没写 `floor_rules` 的主题照旧。

| | 第 1 层 | 第 2 层 | 第 3 层 |
|---|---|---|---|
| 房间 | 6～8 | 10～15 | 18～24 |
| 每间名额 | 8～10 | 12～17 | 18～25 |
| 蜘蛛 | 幼蛛、毒囊蛛 | 加织网蛛、熔火蛛 | 再加岩甲蛛 |
| 宝箱 / 商店 / 休整 / 奇遇 | 1 / 0 / 1 / 1 | 1 / 1 / 1 / 1 | 2 / 1 / 2 / 2 |

- **房间图**（`dungeon.gd` 的 `_grow_rooms`、`_deal_specials`）：先长成一棵有岔路和死胡同的树，再打通几处绕得远的邻房连成环路；起点位置随机，宝箱优先放在死胡同里。300 个种子平均：最远的房间隔 4.5 / 6.2 / 7.7 间，环路 0.2 / 1.2 / 3.8 处。
- **名额**：层内仍是离起点越远越多。小怪血量、速度、伤害随层数增长的规则没改。
- **小地图**（`Main.gd`、`pc_hub_ui.gd`）：房间多时缩小格子、框自动放大；手机上往左让开暂停键。
- **存档**：打到一半的旧存档保留已生成的房间，下一层起用新规则。
- **测试**：`data_system_test` 新增 300 个种子 × 3 层的房间图检查；`spider_combat_test` 改为逐层检查名额和蜘蛛种类；`cavern_props_test` 抽样加到 24 个种子（稀有的卵堆原来可能抽不到）。
- **验证**：9 项无界面测试、`cavern_flow_test`、`hub_city_p6`、`hub_city_mobile` 通过；第 3 层 28 只怪全醒时电脑上 60 帧。手机真机没测。

## 2026-12-26 副本各自独立：打完首领就结算回小镇

- **原因**：原来打完一个区域会接着进下一个，一局要走完整条路线。现在一局只打选中的那一个副本。
- **流程**（`dungeon.gd`）：`theme_order` 只放所选主题自己的层数（蛛巢 4、血石地窟 3、其余各 1）。末层打完首领，过门弹出「通关」结算，按键回到小镇出发前的位置。蛛巢末层的母后还是占位，走到北边出口就算通关。
- **选副本**（`pc_hub_ui.gd`、`Main.gd`、`town/`）：小镇的「区域」页改叫「副本」。在这一页按 F 进入选中的副本（原来不管选哪个都从蛛巢开始）；在别的页按 F 仍进蛛巢。末层的门显示「返回小镇」，「登顶」改为「通关」，结算画面写明副本名。
- **怪物种类**（`dungeon.json` 新增 `tier`）：怪物种类、Boss 变体和商店原来按总层数解锁，拆开后层数从头数，铁卫、分裂体等会再也刷不出来。`tier` 记下每个副本在原路线里的位置，只用来决定这三样。血量、速度、伤害从副本自己的第 1 层算起。
- **存档**：打到一半的旧存档打完眼下这个副本就结算，不再接后面的路线。
- **测试**：`migration_smoke`、`data_system_test` 改为逐个副本检查（只含自己的层、只有末层有 Boss、每种怪都还刷得出来）；`cavern_layout_test` 新增旧存档截断检查；`hub_city_p6` 新增选副本、斩首领、过门、结算、回城的完整流程。`jux_blink_test`、`jux_phantom_test`、`demon_rage_pursuit_test` 改为直接开血石地窟，其中 `jux_blink_test` 是被上一条「扩成 4 层」弄坏的，现已恢复。`cavern_flow_test` 一直失败的两项是测试自己的问题：岩甲蛛正面格挡了清怪的那一刀，门因此没开；已修。
- **验证**：上面这些测试加上 `cavern_props_test`、`spider_combat_test`、`treasure_smoke_test`、`hub_city_mobile`、`town_ui_test` 全部通过。手机真机没测。

## 2026-12-26 蛛巢深渊扩成 4 层，末层是固定的正圆巨厅

- **原因**：蛛巢要有 3 层自由房间，最后一层是蜘蛛母后所在的固定房间。这次只做房间，母后用占位。
- **层数**：每个主题连着几层改由 `dungeon.json` 的 `floors` 定（蛛巢 4、血石地窟 3、其余 1），`dungeon.gd` 里写死的常量去掉；全程从 9 层变成 12 层。多层主题只有末层有 Boss，前面几层清完战斗房就开门（原来只有血石地窟这样）。
- **第 1～3 层**：照旧由种子生成八种外形的房间，不再有 Boss 房；刷怪名额改为离起点越远越多。
- **第 4 层**：整层只有一间房，参数在 `dungeon.json` 的 `cavern.lair` 和 `rooms.lair`，种子写死，每一局都一样。新外形 `round`，半径 18～19.5 格，约 1120 格地面。八根石柱围成一圈，北边四根完整、南边四根残断；正中是神殿的圆形石板和一张 18 格宽的巨网，用丝吊在柱子上；卵堆、残骸、茧和蛛网围着正中摆，岩壁下有 6 处巢。
- **蜘蛛母后**：正中只有一个带字的素色占位体，占 10×3 格、挡路，没有造型、动画和战斗。进房就算清完，出口在北边。原来的「卵囊母蛛」不再在新的一局里出现，代码和贴图没删；主题 Boss 名改为「蜘蛛母后」。
- **素材**：`cavern/flora/` 新增 `brood`、`brood_b`（卵堆）和 `web_lair`（巨网），由 `art/cavern/queen.py` 逐点生成；柱子上的丝在进房时按成品尺寸逐点画（`cavern.gd` 的 `_add_rope`）。
- **存档**：房间多存一个 `lair`。旧存档保留自己的 9 层顺序，没打的旧 Boss 房照旧刷 Boss。
- **测试**：`cavern_layout_test` 新增第 2、3 层抽查、圆厅（每局相同、够圆、出口走得到、存读档一致）和旧存档检查；`migration_smoke`、`data_system_test`、`spider_combat_test`、`cavern_flow_test` 按新层数更新；`cavern_capture.gd` 新增 `--floor`、`--at`。
- **验证**：`data_system_test`、`cavern_layout_test`（470 间房）、`cavern_props_test`、`migration_smoke`、`spider_combat_test`、`treasure_smoke_test` 通过。圆厅在 PC 上 60 帧，搭建约 225 ms（单独启动后第一间，含载入素材）；手机渲染模式在电脑上看过画面，真机没测。`cavern_flow_test` 仍失败两项：`Doors did not open`、`Could not walk through the door`，与改动前相同。

## 2026-12-26 蛛巢摆件重做：去掉滑稽素材，卵和菌贴着岩壁长

- **原因**：蛛巢的摆件偏卡通（裹着蛛丝露出鞋子的人、剖开见骷髅的茧），位置随机，卵没有接触阴影、像飘在空中，贴图也不是真像素。
- **素材**（`Godot/cavern/flora/`）：茧、碎骨、蜕壳、空卵膜和 9 款发光蘑菇（`mush_a/b/c` 系列）改由脚本按成品尺寸逐点生成，1 点就是成品 1 点，没有半透明；茧全部封死，不露人形。新增图集 `grow_egg` 和悬茧 `cocoon_h2`。蘑菇是弯柄、歪盖、破边、挂黏丝的样子，盖面画暗，只有盖底菌褶和黏丝发光；`data/cavern.json` 里三种蘑菇的 `glow` 相应调低。
- **植物**：蕨（3 款）、草、苔藓、铃兰也改成逐点生成，新增 `grass_b`、`moss_b`；旧图被同名覆盖。
- **蘑菇分两种**：带柄的（`mushroom`、`mushroom2`、`mush_tree`）只从地里长，脚边有顶开的碎土，小的离岩石至少 0.8 格，大的不再靠墙；岩壁上的（`mush_wall`）换成没有柄的檐菇（图集 `grow_petal`），一瓣瓣错层叠着从石缝伸出来，只长在天然岩壁上，不长在残墙上。
- **卵和墙上的菌瓣**：不再是一整张贴片。`cavern.gd` 的 `_grow`（卵）从一点往外一颗颗蔓延，`_grow_petals`（菌瓣）一层层往下叠，逐个量出岩面位置再贴上去，背后没有岩石的不长；新增着色器 `cavern/growth.gdshader`。
- **摆放**（`cavern_layout.gd`，`VERSION` 3）：每间房先在岩壁下定几处巢，卵、茧、尸骨、蛛网聚在巢边；大卵、小卵和卵堆都靠岩壁；地上的蘑菇只长在岩壁、石柱等东西附近的泥地上。数量和分组在 `data/dungeon.json`（`nests`、`egg_nooks`、`damp`、`props`），`DataRegistry` 增加对应校验。
- **阴影**：贴地小件底边埋进地面，加接触暗影，投影改由不显示的椭球代投；墙上的东西在岩面印一圈暗影。
- **不再引用的旧图**：`cocoon_b`、`eggs`、`eggs_b`、`eggs_c`、`bones_d`、`bones_e` 保留原文件，没有删。
- **测试工具**：`tests/cavern_capture.gd` 新增 `--find=<巢或摆件>` 近景截图；`tests/cavern_layout_test.gd` 新增断言：卵、挂茧、菌瓣必须背靠岩壁；带柄的蘑菇要在岩壁或石柱附近，但不能贴上去。
- **验证**：`data_system_test`、`cavern_layout_test`（389 间房）、`cavern_props_test`、`migration_smoke`、`spider_combat_test`、`treasure_smoke_test` 通过。`cavern_flow_test`（PC 和触屏）失败两项：`Doors did not open`、`Could not walk through the door`；改动前的代码 PC 跑也是同样两项，未处理。画面保持 60 帧，GPU 3.4～5.5 毫秒（改前 3.2～5.7）；进房搭建由约 15 毫秒增至 33～47 毫秒，首间由 152 毫秒增至 204 毫秒。手机真机未测。未打包，未 commit/push。

## 2026-12-26 拉取 GitHub 最新代码整合并构建 v1.92（versionCode 93）

- **拉取**：本地 `89a262f`（v1.91）→ `origin/master` `d7e35de`（fast-forward 13 个提交，Merge PR #14）。新内容：蛛巢深渊改为 HD-2D 大房间/洞窟（八种房间外形、摆件、景深、高物遮挡），真像素 2D 蜘蛛（猎杀幼蛛/织网蛛/岩甲蛛/熔火蛛/毒囊蛛）接入战斗替换旧小怪，主角 20 项 / 怪物与 Boss 16 项 / 蜘蛛移动·嘶叫·死亡音效（含 3 颗独立种子重出的 120 组）。拉取时仅一处冲突：未跟踪的 `Godot/tests/town_sky_test.gd.uid` 与传入文件内容相同，删除重复未跟踪文件后完成 ff。
- **整合修复**：`tests/spider2d_bake.gd` 初跑报 `basic/silk/rock/fire` 影子图集过期（上游改了主光投影与 12 帧走路后未重存），按脚本说明执行 `--save` 重烘 `Godot/spiders2d/baked/{basic,fire,rock,silk}_shade.png`（venom 无需变化），复跑 `spider2d_bake` 通过，随后重新 `--import`。
- **回归验证**：headless 通过 `data_system_test`、`migration_smoke`、`spider_combat_test`、`cavern_props_test`、`cavern_layout_test`、`town_ui_test`、`spider2d_bake`、`jux_phantom_test`、`jux_blink_test`、`treasure_smoke_test`、`demon_rage_pursuit_test`；xvfb 桌面渲染通过 `armed_combat_scene`、`demon_heavy_shop_test`、`skeleton_soldier_scene`、`town_life_test`、`town_sky_test`。`cavern_flow_test` 在 llvmpipe 软件渲染下极慢：1600×1000 跑 480 s 仅出城镇/第 1 层两张图，降到 800×500 跑 270 s 出到第 3 张（城镇 → 第 1 层 → 贴身接战），三张画面均正常（HD-2D 蛛巢 + 2D 蜘蛛 + 宝物 UI），判为环境渲染耗时未跑完完整流程，不计为通过。
- **构建 v1.92**：`export_presets.cfg` 版本 `version/code=93`、`version/name="1.92"`、Windows `file_version/product_version="1.92.0.0"`。
  - `apk/冷刃回廊.apk`：118,022,565 B，md5 `29c223be71b62bec394322cb8cb4da00`，aapt2 确认 versionCode 93 / versionName 1.92，debug 签名（`CN=Android Debug`），arm64-v8a，minSdk 24，已删 `.idsig`。
  - `exe/冷刃回廊.exe`：193,490,120 B，md5 `abaf45883f71cc7cf1f79b341878bb7a`，PE32+ GUI x86-64 单文件（内嵌 pck），FileVersion/ProductVersion 1.92.0.0。
- 构建产物未入库；本轮改动（export_presets、4 张 shade 图集、本记录）未 commit/push。

## 2026-12-26 全部主角/怪物/蜘蛛音效改为 3 颗独立种子重出

- **原因**：此前 `hero.py`、`enemy.py`、`spider_move.py` 对同一动作的 3 个变体共用一颗种子一次出 6 条，并按频谱最相似（`far` 最小）筛选，导致变体过于雷同；且尾音淡出偏短。
- **改动**：`hero.py`（20 项）、`enemy.py`（16 项）、`spider_move.py`（4 项）全部改为 **3 颗独立种子 × 2 候选**，每变体单独选 1 条最干净的，去掉 `far` 相似度筛选，尾音保留阈值放宽至 `0.002`、淡出延长至 `0.16~0.18s`；已按独立种子与自然尾音调好的 `spider_death_cry` / `spider_death_cry_heavy` 保持不变。
- **验证**：全部 120 组（40 项 × 3 变体）已重出并经 Godot `--headless --import` 导入，3 份离线试听页已刷新；`tests/data_system_test.gd` 校验通过。未打包，未 commit/push。

## 2026-12-26 补齐五种蜘蛛移动、前摇嘶叫与死亡音效

- **原因**：`spiders2d/spider_troop.gd` 此前只给招式特效、地面区域和远程弹体播音，蜘蛛爬行、出招前摇和常规死亡无音效。
- **生成与素材**：新增 `art/spider-2d/tools/fx/sfx/spider_move.py` 与 `spider_cry.py`，本机 ComfyUI（8388）生成 6 项，每项保留 3 变体输出至 `Godot/combat_fx/sounds/`（18 个 `.ogg`）：`spider_step`（0.09s 轻碎甲壳脚步）、`spider_step_heavy`（0.26s 岩甲蛛重步）、`spider_hiss`（0.17s 扑击/吐射/撕咬前摇嘶叫）、`spider_death`（常规死亡倒地）；死亡叫声改为 3 组不同种子与描述独立生成（`spider_death_cry`：0.50s / 0.35s / 0.62s；`spider_death_cry_heavy`：0.85s / 0.78s / 1.49s），避免同种子挑出相似变体。
- **代码改动**：`spiders2d/spider_troop.gd` 新增 `_follow_sfx()`，按 `now.time` 半周期同步触发脚步（`rock` 用重步，其余按体型反比微调音高），死亡时叠播 `spider_death_cry` / `spider_death_cry_heavy` + 延迟 `0.08s` 的 `spider_death` 倒地声，复用现有 `CombatSound` 的 2D 声道与 `SAME = 2` / `GAP = 0.07s` 限流。
- **验证**：Godot `--headless --import` 导入全部 12 个 `.ogg`；`tests/data_system_test.gd` 校验通过，已打开离线试听页供人工试听。未打包，未 commit/push。

## 2026-12-26 补齐现有怪物与 Boss 16 项动作音效

- **原因**：现有非 `draft` 怪物（9 种）与 3 种 Boss 变体仅挨打有材质受击声，苏醒、死亡、分裂、出招、破防、召唤、砸击、齐射、瞬移与狂暴均无音效。
- **生成与素材**：新增 `art/spider-2d/tools/fx/sfx/enemy.py`（复用 `sa3.py`、`pick.py`、`ring.py`），通过本机 ComfyUI（8388）`stable_audio_3_small_sfx.safetensors` + `t5gemma_b_b_ul2.safetensors`（8 步、cfg 1.0、lcm、simple）生成 16 项 × 6 候选（41 秒），裁切去静音、调平响度、筛选金属余音后每项保留 3 个变体，输出至 `Godot/assets/audio/`（共 48 个 `.ogg`，398.2 KB）。
- **覆盖动作**（`Godot/data/enemy_sounds.json`）：通用（`enemy_wake`、`enemy_death_flesh`、`enemy_death_metal`、`enemy_death_bone`、`enemy_death_spirit`、`enemy_split`）、小怪出招（`caster_cast`、`charger_windup`、`charger_dash`、`skeleton_swing`、`skeleton_break`）、Boss 招式（`boss_summon`、`boss_slam`、`boss_volley`、`boss_teleport`、`boss_rage`）。
- **代码改动**：新增 `Godot/enemy_audio.gd`（`AudioStreamRandomizer` 防连播、`max_polyphony = 2`、冷却防怪群炸麦）；`data_registry.gd` 加载并校验 `enemy_sounds.json` 及 `death_by_material` 映射；`run.gd` 新增 `enemy_action(action_id, position)` 信号及 `Enemy.raged` 标记，并在上述动作处触发（`spider` AI 仍走 `CombatSound`，不重复发旧怪死亡/苏醒声）；`Main.gd` 挂载 `EnemyAudio` 并连接信号。`Godot/data/README.md` 同步登记配置表。
- **验证**：Godot `--headless --import` 导入全部 48 个 `.ogg`；`tests/data_system_test.gd` 新增怪物/Boss 音效加载与 `boss_slam` 触发校验，结果 `PASS`。已生成离线试听页供人工试听确认（重点听 `enemy_wake`、`boss_summon`、`boss_rage` 的谐波）；未打包，未 commit/push。

## 2026-12-26 蜘蛛改成真像素拼装，不再乱跳，并跟着镜头景深变虚

- **真像素**：部件图（`spiders2d/skins/`）改为 1 点就是成品 1 点，每种 20 色、没有半透明，可直接用像素画软件修改。拼帧（`SpiderBaker`）时关节和身体落在整格、身体转角 15 度一档、颜色照搬，姿势没变像素就不动；墨边在拼好后统一描。原来是高清部件每帧现缩，所以点一直在变。
- **固定 2×2**：蜘蛛和它身上的特效在战斗里固定放大 2 倍并对齐屏幕像素，不再随远近缩放。
- **移轴**：蜘蛛和它们的特效按离主角的前后距离变虚，曲线与场景的镜头景深相同，强度是 `data/cavern.json` 的 `entity_blur`。着色器共用 `shaders/sprite_soften.gdshaderinc`。手机版没有镜头景深，整屏由后期虚化，不重复处理。
- **前后遮挡**：蜘蛛站在树、石柱、石棺等摆件后面时，被挡住的部分真的藏到后面（原来总画在最上层，看着像挂在树上）。画面上高过 26 像素的摆件自动登记为高物，不再靠 `cavern.json` 的 `tall`；主角在它们后面时仍是半透明盖一层，保证看得见自己。
- **影子**：蛛巢里蜘蛛和主角的圆盘影子、3D 替身投影都去掉，改成一套真投影。蜘蛛按骨架关节的离地高度顺着主光算到地面（`SpiderBaker.bake_shade`，存 `baked/*_shade.png`），主角用当前帧身形从脚底放倒；方向取自 `cavern.json` 的 `key`，改了主光要重跑烘焙。
- **走路 12 帧**：`spider_rig.json` 的 `walk.frames` 由 8 改 12，图集重新烘焙。
- **受击声更贴近选定的原声**：实战里受击声从 -9 dB 提到 -3 dB，不再被挥刀声盖住；受击和蜘蛛招式的随机音高收窄到 ±2%。声音文件没变。
- 改了部件图后跑 `tests/spider2d_bake.gd -- <目录> --save` 重新拼图集。`spiders2d/spider_pixel.gdshader` 不再需要，已删。

## 2026-12-26 五种蜘蛛接入战斗，替换蛛巢旧小怪；按名额随机刷怪

- **刷怪名额**：怪物表新增 `spawn_cost`（占房间几个名额，默认 1）。主题可在 `dungeon.json` 写自己的刷怪表 `spawns`（`enemy`、`weight` 权重、`max` 每间上限），按权重抽，抽到就扣名额，直到放不下。猎杀幼蛛 0.5、织网蛛 1、毒囊蛛 1、熔火蛛 1.5、岩甲蛛 2。没有刷怪表的主题照旧从 `spawn_pool` 抽。
- **越靠近 Boss 房怪越多**：蛛巢每间房的名额改为 8～25（`dungeon.json` 的 `spawn_budget`），按走到 Boss 房要几步算，不再跟层数和 `enemy_scale`（已删）走；每种怪的 `max` 随名额按比例放宽。
- **织网蛛重做**：原来要连中两发才定身，而且吐丝的冷却也拦着撕咬，几乎咬不到人。现在抛网铺在地上（`silk_web`，半径 92，踩着才减速，6 秒，全场最多 4 张），和直射的缠身弹是两个技能，每次随机出一个；缠身一发即定身 1.5 秒，随后冲上来咬。挨打或闪避立刻松绑，6 秒内所有织网蛛都不能再缠。
- **特效真像素**：`art/spider-2d/tools/fx/solid.py` 把全部特效转成无半透明、每个最多 14 种颜色的硬边像素；播放固定 2 倍、对齐屏幕像素，不再旋转缩放；喷火改为 11 个预转角度。`combat_fx.json` 改为每个角度一份格子（`turns`）。
- **特效有头有尾**：弹体从嘴里飞出，尾巴随飞行长出来，朝里吐时画在蜘蛛身后，不再穿模；喷火有喷起和断火飘散两段，灼烧、中毒、背火结束时烧完再消失（`combat_fx.json` 的 `intro` / `outro`）。
- **打法**（`spiders2d/spider_ai.gd`，参数在 `enemies.json` 的 `spider`）：猎杀幼蛛绕圈找机会扑击；织网蛛保持距离边退边绕，吐丝减速，减速时再中就定身，定住才冲上来咬；岩甲蛛正面免伤、转身慢，砸地前有预警圈；熔火蛛贴近持续喷火并点燃；毒囊蛛远处抛毒液（有落点圈，落地留毒滩）、贴近撕咬，死后爆毒雾。蜘蛛不再有碰到就掉血的接触伤害。
- **状态**（`enemies.json` 的 `ailments`）：减速、定身、灼烧、中毒，随崩溃存档保存。闪避可挣脱蛛丝；定身后 4.5 秒内不会再被定。持续掉血不触发受击保护，隐身时不掉。
- **画面**：`spiders2d/spider_troop.gd` 播放烘好的图集（`spiders2d/baked/`，改骨架后用 `tests/spider2d_bake.gd -- <目录> --save` 重存）、招式特效和声音；站在主角前面的蜘蛛画在主角之上。喷火特效重出，缩短并改成五个角度。
- 卵囊母蛛改为召唤猎杀幼蛛；Boss 本身的画面和打法没变。旧小蜘蛛的绘制代码已删，图集文件（`assets/spiders/baked/stalker_*`）留着没用到。
- 新增 `tests/spider_combat_test.gd`（规则）和 `tests/spider_combat_show.gd`（实战演示）；`migration_smoke`、`cavern_layout_test` 的开局怪物断言按新刷怪表更新。

## 2026-12-26 补齐主角 20 项动作音效并接入配置表

- **原因**：此前游戏实际仅接通受击材质声，主角挥刀、剑气、蓄力、闪避、影袭、血怒、受击、死亡、宝物与脚步均无音效。
- **生成与素材**：新增 `art/spider-2d/tools/fx/sfx/hero.py`（复用 `sa3.py`、`pick.py`、`ring.py`），通过本机 ComfyUI（8388）`stable_audio_3_small_sfx.safetensors` + `t5gemma_b_b_ul2.safetensors`（8 步、cfg 1.0、lcm、simple）生成 20 项 × 6 候选，裁切去静音、高通滤波、响度调平并筛选金属余音后每项保留 3 个变体，输出至 `Godot/assets/audio/hero-*.ogg`（共 60 个文件，440.1 KB）。
- **覆盖动作**（`Godot/data/hero_sounds.json`）：基础三连（`swing_slash`、`swing_sweep`、`swing_wave`）、魔族四连（`heavy_chop`、`heavy_sweep`、`heavy_thrust`、`heavy_slam`）、剑气释放（`wave_cast`）、蓄力起手与蓄满（`charge_start`、`charge_ready`）、地牢/小镇脚步（`step_stone`）、闪避（`dash`）、影袭虚化与现身斩（`blink_start`、`blink_strike`）、血怒开启（`rage_start`）、受击/死亡（`hero_hurt`、`hero_death`）、隐身烟雾（`smoke_cast`）、并列幻影开启/消散（`jux_start`、`jux_end`）。
- **音画对位**：7 招挥刀/重击由 `start_swing` 前摇第 0 帧改为在 `update_swing`（及幻影复读）按 `hero_sounds.json` 的进度 `at` 触发，随攻速同步且闪避取消不误响（如「坠月」`at=0.49` 对齐砸地瞬间、「剑气」`at=0.38` 对齐下劈）；地牢脚步改为直接同步 `ArmedMotion._phase` 半圈（`0.0` / `0.5`），小镇脚步改为同步 `city.anim_frame`（`[0, 6]`），并同步回退间隔为 `0.186s / 0.144s` 与 `0.353s / 0.24s`（`step_stone` 冷却 `0.14s → 0.10s`）。
- **代码改动**：新增 `Godot/hero_audio.gd`（`AudioStreamRandomizer` 防连播重复、`max_polyphony = 2`、冷却与音高抖动，幻影复读自动降 6.5 dB 并升调 1.14 倍）；`data_registry.gd` 加载并校验 `hero_sounds.json` 及招式/脚步引用；`run.gd` 新增 `hero_action(action_id, phantom)` 信号并在对应动作与幻影复读处发出；`Main.gd` 挂载 `HeroAudio`、连接信号并在地牢/小镇移动时按步频驱动 `step_stone`。`Godot/data/README.md` 同步登记配置表。
- **验证**：Godot `--headless --import` 导入全部 60 个 `.ogg`；`tests/data_system_test.gd` 新增主角音效加载、招式映射与触发校验，与 `migration_smoke.gd`（22160 门检查）、`jux_phantom_test.gd`、`jux_blink_test.gd`、`demon_rage_pursuit_test.gd`、`treasure_smoke_test.gd` 全部 `PASS`。待人工进游戏试听各动作听感与音量平衡（尤其是 `jux_start`/`jux_end` 的清鸣谐波与 `rage_start`/`smoke_cast` 的尾音长度），未打包，未 commit/push。

## 2026-12-26 受击声按材质分开，正面硬壳与吸血规则

- **原因**：11 种材质里 8 种没有自己的受击声，都借用血肉或金属声；岩甲蛛要正面是石头、背面是肉；吸血对石头、骨头也生效，不合理。
- **受击声**：12 种声音各 3 个变体（`assets/audio/hit-<材质>-1~3.ogg`），随机换着播，响度统一。由本机 Stable Audio 3 音效版出材料，再叠成「厚实的底 + 材质特征」（`art/spider-2d/tools/fx/sfx/layers.py`），风格由用户试听选定：血肉利刃砍肉、甲壳沉重打击、重甲 `metal` 厚重、轻甲 `light_metal` 清脆（暂时没有怪物用）、盾牌 `shield` 刮擦并加大火花、石质闷击带崩裂、骸骨骨架散响、木质深劈、陶器闷破、蛛丝湿撕、晶体清鸣、灵体幽魂。原有的 `hit-flesh.wav`、`hit-metal.wav` 音质差，已删。`materials.json` 新增 `sound_takes`，`sound_path` 里的 `%d` 换成变体号；声音只在这里配，不再写在 `Main.tscn`。前一天临时加的「岩壳」并回「石质」。
- **正面硬壳**：`enemies.json` 新增可选的 `front`（`material`、`arc_degrees`、`immune`、`open_on_attack`、`notice`）。攻击从正面来就用它的材质；`immune` 时不掉血、不击退，飘字「无效」。骷髅剑盾兵正面 120° 是盾牌，平时挡下全部伤害（飘字「格挡」），连续挡 3 下就破防 2.5 秒，2 秒没挨打则重新计数（`blocks`、`block_reset`、`broken_time`），前摇、出手、收势时盾挪开可以正面打；侧后是骨头。
- **吸血**：`materials.json` 新增 `lifesteal`，只有血肉为真，其余材质（包括甲壳）命中不回血。血怒的命中回血只对活物有效（新增 `living`：血肉、甲壳为真），被挡下的不回。幽火的材质从血肉改为灵体；行尸改为新增的「死肉」`dead_flesh`：声音同血肉但更低沉，血色更暗，吸血和血怒都不回血。
- **验证**：`data_system_test` 新增每种材质都有声音、岩甲蛛前后两面、骷髅格挡、破防、恢复与出手破绽、吸血只对血肉、血怒只对活物；`migration_smoke`、`skeleton_soldier_scene`、`treasure_smoke_test`、`demon_rage_pursuit_test`、`jux_phantom_test`、`jux_blink_test`、`cavern_props_test`、`cavern_layout_test`、`spider2d_bake`、`town_ui_test` 通过。

## 2026-12-25 五种蜘蛛小怪 2D 分层骨骼（已于 2026-12-26 接入战斗）

- **原因**：现有蜘蛛是 3D 模型按 45° 俯角烘的八向图，画风不满意，换一种怪就要重做模型；蛛巢镜头也已改为 24°。改为 2D 分层骨骼，并按打法做五种外形不同的蜘蛛。
- **五种**（`data/spider_rig.json` 的 `kinds`，括号内为体型倍率）：猎杀幼蛛 basic（0.82，镰刀前腿，扑击）、织网蛛 silk（1.0，长腿高身，吐丝、撕咬）、岩甲蛛 rock（1.32，盾形头甲、背后软腹，砸地、格挡）、熔火蛛 fire（0.94，背上着火、死后熄灭，喷火循环）、毒囊蛛 venom（0.82，毒液弹、撕咬，死亡时毒囊鼓起爆开）。基础蛛腿展约为主角身高 1.2 倍，其余为它的 1.22、1.61、1.15、1.0 倍。
- **做法**（`spiders2d/`）：身体、头胸、毒牙、八条腿各三节分层贴图挂在 `Skeleton2D` 上，另可挂一直播放的特效（背火）。只画右下、右上两个视角，左侧镜像。落脚点在地面上按 3D 算，再按 24° 俯角投到画面，着地的脚不打滑。前后层次为远侧腿 → 身体 → 近侧腿，髋在身体侧面。
- **公共骨架加差异**：每种只写与公共骨架不同的字段，`DataRegistry.spider_kind()` 逐键合并后校验。加一种怪只需几行差异和一张 1024×576 部件图（`spiders2d/skins/`）。
- **动作**：待机、行走、跑步、扑击、吐射、撕咬、砸地、格挡、喷火、受击、死亡，每种只烘自己用到的。姿势写成数据，脚本只插值和解腿。`SpiderRig.muzzle_of()` 给出出手时嘴的位置。
- **特效**（`combat_fx/`、`data/combat_fx.json`）：14 个序列帧，取自 [pixelfx-godot](https://github.com/winkidney/pixelfx-godot)（MIT，许可见 `combat_fx/LICENSE-pixelfx.txt`），替换掉原先自画的弹体、落点和背火贴图。蛛丝弹与缠身、毒液弹与酸液、毒雾、喷火、背火、灼烧、中毒、砸地、火花、三种爪痕。颜色和光合成一张预乘透明图，`CombatFx` 一层画完；贴图导入须关闭 `fix_alpha_border`。弹体预先转好 9 个角度，朝左翻转。原库按横版侧视绘制，贴地的（酸液、砸地、缠身、毒雾、毒圈）改为粒子在左右、前后、高度三个方向上运动，再按镜头 24° 俯角投影（`tools/fx/own/floor.gd`）。
- **音效**：41 段 ogg 由本机 Stable Audio 3 音效版合成（`art/spider-2d/tools/fx/sfx/run.sh`），岩石蛛砸地是重踏、低频余震、地面开裂三层叠成的，配在 `data/combat_sounds.json`，由新增的 `CombatSound` 跟着特效的时间点响，按位置分左右；多数声音有 3 个变体随机换，同一声音最多叠 2 个、隔 0.07 秒，音高每次略有不同。打中的声音走材质。灼烧、中毒只在刚中招时响一下。
- **开销**：开局时每种烘成一张图集，约 50～90 ms，单批画面边长不超过 4096；之后每只怪只画一张图。
- **素材**：由仓库外 `art/spider-2d/tools` 生成（`gen.py` 出图、`split.py` 切设定图、`pack.py` 拼部件图）；特效用 `tools/fx/run.sh` 重出，约 7 秒。
- **预览**：`tests/spider2d_preview.gd`（1～5 换蜘蛛，左右键换动作，空格切换台面和蛛巢）；`tests/spider2d_bake.gd` 检查空帧、出格、打滑、动作衔接和特效图集。
- **验证**：`spider2d_bake`、`data_system_test`、`migration_smoke`、`cavern_layout_test` 通过。战斗里仍是旧蜘蛛，五种的 AI 和减速、定身、灼伤、中毒的实际效果都还没做；未在真机手机上测试，未打包。

## 2026-12-25 蛛巢深渊的房间形状做得更分明：八种外形，同一层不重复

- **原因**：原来五种外形里，厅、洞穴、十字看着都是一大块空地。外形是在定好外框之后才抽的，挖深了地面就不够大。
- **外形**（`cavern_layout.gd`，配置在 `dungeon.json` 的 `cavern.shapes`）：先定外形，再按外形放大外框（`grow`）。十字挖深到四臂分明，洞穴改成椭圆，沙漏收腰更窄，折角缺口更大；新增环形（绕着中间石台打）、双厅（两厅错开，窄道相连）、长廊（弯曲的长通道）。地面仍是旧房间的 2～3 倍，Boss 房 3～4 倍；长廊外框最宽约 50 格，走动距离变长。
- **分配**：像发牌一样分给各房间，用完八种才重复，所以同一层不会撞形状。Boss 房不用双厅和长廊，挡路物四周至少空 3 格。
- **配套**：房间中心点（宝箱、货摊、休整点）跟着外形走，环形挪到环上；门优先开在离地面近的墙段，不再挖长过道；怪物、Boss 和传送门的落点改为全房间找空地。
- **画面**：四面都是空地的孤立岩体压低提亮，人能越过它看到对面。
- **存档**：记录格局版本 `cavern_version`；蛛巢里打到一半的旧存档会按新形状重算地形，陷在岩壁里的主角和怪物挪到空地。
- **测试**：`cavern_layout_test` 新增外形不重复、挖得够深、环形中间是岩石、每扇门接上地面、旧格局存档不卡人；`treasure_smoke_test` 的站位改用当前房间中心。
- **验证**：`data_system_test`、`migration_smoke`、`treasure_smoke_test`、`cavern_layout_test`（389 间房）、`cavern_props_test`、`jux_phantom_test`、`jux_blink_test`、`demon_rage_pursuit_test`、`town_ui_test`、`town_life_test`、`town_sky_test`、`demon_heavy_shop_test`、`skeleton_soldier_scene`、`armed_combat_scene` 通过；`cavern_flow_test` 在 PC 和触屏 + Mobile 渲染器下通过。截图时 60 帧。未在真机手机上测试，未打包。

## 2026-12-25 蛛巢深渊的荧光菇持续飘散孢子

- **原因**：空中只有白色浮尘，孢子只在人碰到菇时散一小撮，和满洞荧光菇不相称。
- **做法**：新增 `cavern/spores.gdshader`，每丛荧光菇按 `cavern.json` 里 `props` 的 `spores` 持续冒出同色孢子，一半绕着菇升起，一半飘到最远约 7 米外；镜头跟前另有 34 颗大而虚的，画在前景层，会从角色前面飘过。角色和怪物经过时孢子会被拨开；菇被砍掉，那一丛就不再冒。
- **开销**：一间房的孢子用一个 MultiMesh 画完，位置在着色器里按时间计算；Mobile 渲染器数量减半。白色浮尘由 90 颗减到 36 颗（Mobile 40 → 18）。
- **验证**：`data_system_test`、`migration_smoke`、`treasure_smoke_test`、`cavern_layout_test`、`cavern_props_test`、`jux_phantom_test`、`jux_blink_test`、`demon_rage_pursuit_test`、`town_ui_test` 通过；`cavern_flow_test` 在 PC 和触屏 + Mobile 渲染器下通过。抽查一间房 884 颗孢子，60 帧，GPU 每帧 4.7 ms。未在真机手机上测试，未打包。

## 2026-12-25 蛛巢深渊补齐小镇的移轴、暗角和投影，改成天然洞窟，摆件可互动

- **原因**：上一版景深强度只有小镇的三分之一，没有暗角、色散和颗粒；主光从镜头方向照来，影子都落在物体背后；同一款素材反复出现；满地石板像广场；摆件只是布景。
- **后期**：直接用小镇的 `hub_tilt_shift.gdshader` 和同一组参数（`cavern.json` 的 `post`），景深数值与小镇相同并对焦在主角身上，清晰带跟着主角走。
- **投影**：主光改到侧后方，影子朝镜头铺开，另加一盏不投影的补光；软阴影档位同小镇；火盆、晶体等点光也投影；每件东西脚下有接触暗影；画布上的主角和怪物各配一个只投影的隐形身体。
- **天然洞窟**：地面改为岩床、湿泥和苔藓花圃，石板只留在门口和几处残迹；墙根长小石笋；画面上方新增跟着镜头滑动的前景（`canopy`：钟乳石、树根、吊茧，两层速度不同，中间收短不挡打斗）。
- **素材**：Blender 部件 42 → 101 款（新增晶簇、神像、石碑、石棺、塌落石料、陶瓮、铁笼、兽骨、蜡烛、冒险者遗物等），2D 面片新增 20 款，蛛网和长幡新增 8 款。同一间房优先用出现最少的款式，同一种类摆得越多越不容易再抽中。
- **互动**（`dungeon.json` 的 `cavern.fixtures`，共 21 种）：陶罐、茧、晶体、骨堆、卵堆、小石笋等可砍碎，挡路的碎了就能走；火盆挨刀窜火星；草、蕨、菌菇被人推弯、可割断；荧光植物有人靠近会亮起散孢子；踩水有涟漪；没割掉的蛛网让移动降到 72%，冲刺不受影响。碎掉的摆件写进存档。陶罐、茧有概率掉 1 枚钱，由地图种子决定，不动用战斗随机数。
- **材质**：`materials.json` 新增 `clay`、`silk`、`crystal`，暂用已有音效变调。
- **修复**：涟漪和浮尘的叠加面片会吃到洞里的雾，露出浅色方块；关掉雾的影响，涟漪改为 32 纹素/米的像素圆环，并裁在水面以内。主角在画布上的投影身体原先按宝物的隐身透明度判断，始终不出现，导致主角没有投影、踩水无涟漪、草不弯；改为只在隐身时隐藏。Boss 房生成时要求大片空地连通（`roomy`），母蛛不会卡在窄缝里。
- **测试**：新增 `cavern_props_test`；`data_system_test` 的材质数量改为 10。
- **验证**：`data_system_test`、`migration_smoke`、`treasure_smoke_test`、`cavern_layout_test`（389 间房）、`cavern_props_test`、`jux_phantom_test`、`jux_blink_test`、`demon_rage_pursuit_test`、`town_ui_test`、`town_life_test`、`town_sky_test`、`demon_heavy_shop_test`、`skeleton_soldier_scene`、`armed_combat_scene` 通过；`cavern_flow_test` 在 PC 和触屏 + Mobile 渲染器下通过。抽查 28 间房，每间平均用到 62 款不同素材。截图时 60 帧，GPU 每帧 2.3～6.1 ms。未在真机手机上测试，未打包。

## 2026-12-25 蛛巢深渊场景按小镇标准全部重做，镜头改为斜视

- **原因**：上一版俯角 50°，地面贴图又随坐标一起拉长，看着像正俯视；岩壁是高度网格，石柱、祭坛等硬物是 2D 立牌，都不合小镇的规矩。只保留青蓝冷调、荧光菌、蛛丝和火光的风格，场景全部重做。格局生成、战斗数值不变，仅「裹尸茧」权重 4 → 2，新增「巨菇」。
- **镜头**：俯角 24°、视场角 22°，与小镇相同；地面贴图按真实地面铺，远处自然收窄。北侧多露一段岩壁，拱门不被顶部界面挡住。
- **角色透视**：`entities.gdshader` 不再逐顶点变形；`Battlefield.plant()` 按脚底远近整体缩放角色、剑气和飘字，画面边缘的人物不再歪斜。可击碎的卵改为 3D 场景里的面片，会被前面的石柱正确挡住。
- **硬质物件 = Blender 模块**（`cavern/cavern_kit.glb`，由仓库外 `art/cavern/cavern_kit.py` 生成，沿用小镇的部件写法）：崖壁高/中/低各 4 款、岩顶、碎石、神殿残墙、石柱、石笋、枯树、火盆、祭坛、行李、门墩和拱门。崖壁用 MultiMesh 按格摆放，贴着地面的一圈压低，不挡战斗。
- **贴图**：石板、湿泥、岩壁、石料重新用本地 Qwen-Image 生成，80 纹素/米带法线，切缝拼成无缝（`art/cavern/gen.py`、`prep.py`）。
- **2D 件 = 像素面片**（`cavern/flora/`，32 纹素/米、硬边、体积法线）：菌菇、蕨、茧、骨、卵；蛛网和神殿长幡逐像素画，8 帧循环。
- **水洼**：地面镂空，水面直接用小镇的 `river.gdshader`。
- **删除**：`terrain.gdshader`、`cavern/props/` 旧立牌、旧岩壁贴图。`data_registry.gd` 校验每个摆件恰有 `model` 或 `tex` 之一，且贴图存在。
- **验证**：`data_system_test`、`migration_smoke`、`treasure_smoke_test`、`cavern_layout_test`、`jux_phantom_test`、`jux_blink_test`、`demon_rage_pursuit_test`、`town_ui_test`、`town_life_test`、`town_sky_test`、`demon_heavy_shop_test`、`skeleton_soldier_scene`、`armed_combat_scene` 通过；`cavern_flow_test` 在 PC 和触屏 + Mobile 渲染器下通过。截图时帧时间 16.7 ms，GPU 每帧 2.3～5.8 ms。未在真机手机上测试，未打包。

## 2026-12-25 蛛巢深渊改为 HD-2D 大房间，格局由种子生成

- **原因**：第 1 层蛛巢深渊还是单屏平面房，和 HD-2D 的蔓芭小镇画风脱节。保留过门切换；普通房地面为旧房间（190 格）的 2～3 倍，Boss 房 3～4 倍，用怪物、卵囊和洞窟摆件填满。其余主题不变。
- **房间格局**（新增 `Godot/cavern_layout.gd`，配置在 `data/dungeon.json` 的 `cavern`）：五种外形（厅、洞穴、十字、沙漏、折角）加房间中部岩丘，门的位置也随种子偏移；石柱、石笋、裹尸茧挡路，水潭、菌菇、骸骨、蛛网只作装饰。格局用独立随机数，只存房间尺寸，读档时按种子重算；没有尺寸的旧存档仍是原来的单屏房。
- **HD-2D 场景**（新增 `Godot/cavern/`、`data/cavern.json`）：3D 地形、火盆与菌菇灯光、雾、光柱、浮尘；门口蛛网封门，清完怪后消散。战斗仍按 2D 地图像素计算，`entities.gdshader` 给角色做同样的透视，瞄准和点击经 `Battlefield.to_map` 换算。高物挡住角色时半透明显示。素材用本地 Qwen-Image 生成。
- **战斗**：怪物数量起始房 ×1.35、战斗房 ×1.7（第 1 层经验和金币随之变多）；怪物先沉睡，玩家靠近且无遮挡、或被打中才醒，并叫醒附近同伴；会绕开岩石追人；只剩 3 只以内时屏幕边缘标出方向。洞窟里小怪提亮、卵囊压暗，怪物素材未改。
- **接入**：`dungeon.gd`、`run.gd`、`battlefield.gd`、`Main.gd`、`data_registry.gd`（校验 `cavern` 引用）；过门时短暂淡入。
- **测试**：新增 `cavern_layout_test`（格局、连通、刷怪、存档、追击、坐标换算）、`cavern_flow_test`（小镇 → 第 1 层 → 过门 → 第 2 层 → 回小镇）、`cavern_capture`（截图与帧时间）。`migration_smoke`、`treasure_smoke_test`、`data_system_test` 改用当前房间中心和新的开局怪物数，其中 `migration_smoke` 只测招式的几段先铺平场地，断言不变。
- **验证**：上述测试与 `jux_phantom_test`、`jux_blink_test`、`demon_rage_pursuit_test`、`town_ui_test`、`town_life_test`、`town_sky_test`、`demon_heavy_shop_test`、`skeleton_soldier_scene`、`armed_combat_scene` 全部通过。389 个房间的地面倍率：普通房 2.0～2.92，Boss 房 3.02～3.99。`cavern_flow_test` 在 PC、触屏和 Mobile 渲染器下均通过；RTX 4080 SUPER 上稳定 60 帧，GPU 每帧 2.5～6.6 ms。未在真机手机上测试，未打包。

## 2026-12-25 「并列」幻影蓄力改用最新 30 帧蓄力动画 + 幻影不透明度降低 50% + 构建 v1.91（versionCode 92）

- **幻影蓄力动画更新**：`battlefield._record_phantom_visual_snapshot` 增加 `blink`；`_refresh_phantom_motion` 在快照满足蓄力条件（`charging`、站定、存活、未受击/未闪避、未影袭、未烟雾）时置 `phantom_charge_breath` 并按 `charge_time / CHARGE_TIME` 计算帧号（0–29，蓄满停在最后一帧）、按 `aim` 取八向行号；`_draw_phantom` 改用与主角相同的 `CHARGE_BREATH_SHEET`（10 列 × 3 行/朝向，每帧 80×80，同一锚点/青色辉光错位叠色），不再绘制 ArmedMotion 的旧 `Charge_Stand` 姿态。无渲染环境（headless）也会计算该状态，便于测试。
- **幻影不透明度降低 50%**：`_draw_phantom` 新增 `PHANTOM_OPACITY_SCALE := 0.5`，脚下阴影、光环、外发光、影袭斩痕、青色刀光、蓄力序列与 ArmedMotion 像素视图及回退小人的 alpha 全部在当前基础上乘 0.5（主体 0.72→0.36、辉光 0.20→0.10、刀光 0.95→0.475 等）。
- **测试/文档**：`jux_phantom_test.gd` 新增 D 段（主角按住蓄力后，幻影在 0.5 秒延迟后进入最新蓄力序列且帧号不回退，`PHANTOM_OPACITY_SCALE == 0.5`）；全套测试通过：`jux_phantom_test`、`jux_blink_test`、`data_system_test`、`treasure_smoke_test`、`migration_smoke`、`demon_rage_pursuit_test`、`armed_combat_scene`、`demon_heavy_shop_test`（后两项在 xvfb 桌面渲染下 PASS）。`README.md`、`Godot/data/README.md` 同步更新。
- **构建 v1.91**：
  - `apk/冷刃回廊.apk`：108,101,588 B，md5 `462219250231bd26abb790b8167a90bd`，aapt2 确认 versionCode 92 / versionName 1.91，debug 签名并已删除 `.idsig`。
  - `exe/冷刃回廊.exe`：183,491,584 B，md5 `805d393c95b8e16a680334bb559a7403`，文件版本 1.91.0.0（release 导出，单 GUI exe）。
- 未执行 commit / push（按要求功能完成后先给用户确认）。

## 2026-12-25 修复影袭期间「并列」幻影伤害/隐藏 + 单宝物槽 + 并列 30 秒冷却 + 构建 v1.90（versionCode 91）

- **幻影复刻影袭并造成伤害**：`_capture_phantom_snapshot` 增加 `blink`、`blink_serial`（`_blink_strike` 开头自增 `_hero_blink_serial`）、`blink_trail`、`dash_origin`、`blink_attack`（已解锁 M3 影袭）；`_apply_phantom_snapshot` 在快照 `blink > 0` 时置 `phantom_hidden = true` 并暂停幻影出招；`blink_serial` 变化且影袭已解锁时调用 `_phantom_blink_strike`，按主角影袭路径（`dash_origin..to`）对敌人与蛋结算 `30 × 伤害倍率 × 20%` 的幻影影袭伤害（来源标记为幻影，独立于主角伤害），命中才播放 0.34 秒青色纺锤形斩痕。
- **影袭期间幻影消失**：`phantom_hidden` 期间 `battlefield._refresh_phantom_motion` 不再驱动幻影动画、`_draw_phantom` 直接不绘制，直到幻影自身复读完影袭（`hidden` 解除）才重新出现；激活/复位时用当前快照的 `blink_serial` 初始化，避免误触发旧影袭。
- **单宝物槽**：`apply_treasure` 拥有新宝物前先 `_clear_treasure_effects()`（清空 `treasure_cds`、烟雾/隐身/并列持续与幻影状态并 `_reset_phantom_state()`），随后清空 `player.treasures` 只保留新宝物，提示“获得宝物 X · 顶掉 Y”；存档读取同样只保留最后获得的一件并清理已失去宝物的冷却记录。
- **并列冷却 30 秒**：`data/treasures.json` 的 `juxtaposition.cooldown` 10 → 30（激活时开始计时，10 秒持续结束后还剩约 20 秒）；`_try_use_juxtaposition` 读取 `treasure_cooldown_total`，N / 「宝」键仅在冷却归零后才可再次激活。
- **测试/文档**：`tests/jux_blink_test.gd` 新增（幻影延迟 0.5 秒复读影袭、命中为幻影伤害且为主角 20%、影袭期间隐藏 28–32 帧且期间无幻影伤害、结束后重新出现）；`jux_phantom_test.gd` 改为 30 秒冷却（到期剩 ~20 秒、冷却期按 N 不激活、~20 秒后可再次激活）并新增单槽 C 段（顶替清冷却/清持续状态）；`data_system_test.gd`、`treasure_smoke_test.gd` 同步 30 秒。全部通过：`jux_phantom_test`、`jux_blink_test`、`data_system_test`、`treasure_smoke_test`、`migration_smoke`、`demon_rage_pursuit_test`、`demon_heavy_shop_test`、`armed_combat_scene`（后两项在 xvfb 桌面渲染下 PASS）。`README.md`、`Godot/data/README.md` 同步更新。
- **构建 v1.90**：
  - `apk/冷刃回廊.apk`：108,101,588 B，md5 `61233aafb185917c59bf95696bc2f877`，aapt2 确认 versionCode 91 / versionName 1.90，debug 签名并已删除 `.idsig`。
  - `exe/冷刃回廊.exe`：183,490,768 B，md5 `8c40a8b07958b2d13e8aff10e4b64648`，文件版本 1.90.0.0（release 导出，单 GUI exe）。
- 未执行 commit / push（按要求功能完成后先给用户确认）。

## 2026-12-25 「并列」改为按 N 激活 10 秒 + 幻影改为 0.5 秒前轨迹移动（不贴主角、去掉头顶蓝点）+ 魔族血怒坠月追击 + 构建 v1.89（versionCode 90）

- **「并列」改为主动宝物**：`Godot/data/treasures.json` 的 `juxtaposition` 移除 `passive`，新增 `active_duration: 10.0`、`cooldown: 10.0`（`delay: 0.5` 保留）；`DataRegistry` 解析 `active_duration`，校验改为：被动宝物校验 `delay > 0`，无 `action` 的主动宝物校验 `active_duration > 0`，带动作的主动宝物仍校验 `duration` / `stealth_duration`。`Run._try_use_treasure` 拆为 `_try_use_juxtaposition` / `_try_use_smoke`：按 N（或手机「宝」键）激活已拥有且就绪的主动宝物；并列激活后 `player.jux_time = 10.0`，冷却 10 秒从激活开始计时，10 秒后幻影自动消散、可再次激活；多件宝物同时拥有时按 N 一起激活。`Player.jux_time` 纳入崩溃存档/读档与 `reset_transient_state`。PC 宝物按钮与手机「宝」键同步支持两件宝物的名称/图标/剩余时间/冷却显示。
- **幻影不再贴在主角身上**：`Run._update_phantom` 不再每帧把 `phantom_pos` 插值到主角当前位置，而是在激活时于主角位置生成并记录起点快照，之后按 `phantom_clock - 0.5s` 取主角历史快照，直接沿主角 0.5 秒前的真实移动轨迹/朝向/出招前进（同一套移动、奔跑、闪避、碰撞结果，不黏角色）；`_capture_phantom_snapshot` 增加 `facing`，新增 `phantom_start_clock`，`battlefield._refresh_phantom_motion` 在激活前 0.5 秒用起点姿态，之后回放 0.5 秒前姿态。`battlefield._draw_phantom` 去掉幻影头顶两枚青蓝菱形标记，其余青蓝半透明幻影/光环/青蓝刀光保留。
- **魔族血怒「坠月」追击**：`start_swing` 在魔族第四下「坠月」（`demon_heavy_slam`）且 `player.buff_time > 0` 时调用 `_acquire_demon_pursuit_target()`：在主角当前朝向 ±55° 锥形、220px 范围内选最近的存活敌人，锁定 `swing.angle`/`player.aim` 转向目标，并记录 `pursuit_target`；`update_swing` 在命中窗（`contact_start`）之前以 620px/s 沿目标方向追击（走 `_move_player` 同一套墙体/蛋阻挡），到目标身前 `PLAYER_RADIUS + 目标受击半径 + 18px` 停住落锤，命中后照常结算；目标死亡/离开、闪避取消、烟雾顶招、出招收尾或换房都会清空 `pursuit_target`。非血怒、目标在侧面 90° 或超出 220px 时不触发。
- **测试/文档**：`jux_phantom_test.gd` 重写为校验未按 N 不生成幻影、按 N 激活 10 秒（约 600 tick）、同位置生成、0.5 秒延迟轨迹移动（移动 0.75s 时幻影落后 >25px、停下 0.5s 后追上停点）、到期消散与冷却归零、攻击复读延迟 0.5 秒与 20% 伤害；新增 `demon_rage_pursuit_test.gd`（血怒锁定/贴近/命中、非血怒不追、90° 与 260px 不锁定）；`data_system_test.gd`、`treasure_smoke_test.gd` 同步为主动 10 秒并列。全部通过：`jux_phantom_test`、`demon_rage_pursuit_test`、`data_system_test`、`treasure_smoke_test`、`migration_smoke`、`demon_heavy_shop_test`、`armed_combat_scene`（后两项在 xvfb 桌面渲染下 PASS）。`README.md`、`Godot/data/README.md` 同步更新。
- **构建 v1.89**：
  - `apk/冷刃回廊.apk`：108,093,237 B，md5 `fffebaf02ef721a1ff33efc9c195a05e`，aapt2 确认 versionCode 90 / versionName 1.89，debug 签名并已删除 `.idsig`。
  - `exe/冷刃回廊.exe`：183,487,728 B，md5 `be17c14485d6cf6bab30cc0a54c724f1`，文件版本 1.89.0.0（release 导出，单 GUI exe）。
  - 未执行 commit / push（按要求功能完成后先给用户确认）。

## 2026-12-25 新增被动宝物「并列」（同位置幻影复读 0.5 秒前攻击、20% 伤害）+ 商店双宝物 + 构建 v1.88（versionCode 89）

- **新增被动宝物「并列」**：`Godot/data/treasures.json` 新增 `id=juxtaposition`（名称「并列」、售价 28、`passive: true`、`delay: 0.5`、颜色 `#8fd7ff`），`DataRegistry._load_treasures()` 解析 `passive` / `delay`，校验改为非被动宝物才要求 `action` / 正数 `duration` / `stealth_duration`，被动宝物要求 `delay > 0`。
- **商店双宝物**：`Run._enter_room` 的商店分支从「随机 1 件宝物」改为从宝物池不重复抽最多 2 件（当前宝物池 2 件：隐身烟雾 + 并列），位置 `CENTER+(-58,56)` 与 `CENTER+(58,72)`；商店共 5 件商品（3 件被动道具 + 2 件宝物），已拥有的宝物仍显示但不可重复购买，买不起不扣钱不消失，房间快照继续保存/恢复宝物槽。
- **同位置青蓝幻影**：获得并列后 `Run._update_phantom()` 让 `phantom_pos` 每帧跟随主角位置（`PHANTOM_BACK = 0.0`，与主角重合）及主角朝向；`battlefield._draw_phantom()` 先于主角绘制青蓝半透明幻影（外发光、脚下光环、头顶两枚菱形、青色刀光），`_draw_juxtaposition_icon()` 新增「并列」双人图标（青色半透明幻影 + 实体主角并肩）。
- **0.5 秒前攻击复读 + 20% 伤害**：`Run` 以 60Hz 快照环形缓冲记录主角状态/出招，幻影按 `phantom_clock - delay`（30 tick = 15 帧 @30fps）取快照重放；`run.gd` 新增内部类 `ReplayPlayer/ReplaySwing/ReplayRun`，`battlefield._refresh_phantom_motion()` 用第二个 `ArmedMotion` 回放 0.5 秒前的持刀姿态与动作；幻影的月斩/横扫近战判定与剑气弹道（含龙族双剑气、非终结剑气、蓄力/暴击）伤害统一乘 `PHANTOM_DAMAGE_SCALE = 0.2`，幻影独立掷暴击骰。`armed_motion.update_pose()` 的 `run` 参数改为无类型并显式标注局部变量类型以兼容 `ReplayRun`。
- **测试/文档**：新增 `tests/jux_phantom_test.gd`（数据/被动延迟/同位置/0.5s 延迟/20% 伤害）；`data_system_test.gd`、`treasure_smoke_test.gd`、`migration_smoke.gd` 同步为 2 件宝物、商店 3 道具 + 2 宝物共 5 件；`README.md`、`Godot/data/README.md` 同步宝物说明。全部回归通过：`jux_phantom_test`、`data_system_test`、`treasure_smoke_test`、`migration_smoke`（22160 门检查）、`demon_heavy_shop_test`、`armed_combat_scene`（后两项在 xvfb 桌面渲染下 PASS）。
- **构建 v1.88**：
  - `apk/冷刃回廊.apk`：108,072,580 B，md5 `43c386f7304b7a59ad5ed7f2493635e9`，aapt2 确认 versionCode 89 / versionName 1.88，debug 签名并已删除 `.idsig`；包内 `assets/data/treasures.json` 含 `juxtaposition`（passive/delay 0.5）。
  - `exe/冷刃回廊.exe`：183,471,248 B，md5 `d74b6ebb01698b05f525192f79e7179b`，文件版本 1.88.0.0（release 导出，单 GUI exe）。
  - 未执行 commit / push（按要求功能完成后先给用户确认）。

## 2026-12-24 隐身烟雾替换为 Seedream 8 帧灰色像素烟雾动画 + 构建 v1.87（versionCode 88）

- **烟雾动画素材**：新增 `Godot/assets/fx/smoke_seedream_sheet.png`（384×192，4 列×2 行，每格 96×96，透明底，8 帧硬边二值 alpha、6 级中性灰、完全不透明不设淡出）；帧顺序按从左到右、从上到下，30fps 时序 `[2,4,4,4,4,4,4,4]` tick（合计 30 tick = 1.0 秒），第 1 帧自带冲击亮环，无需额外叠加冲击环/亮闪/亮屑/落地罐。
- **游戏内实现**：`battlefield._draw_smoke_fx()` 由旧程序化 29 团烟 + 冲击环 + 落地罐整套替换为单张精灵图逐帧绘制（`SMOKE_FX_SHEET/CELL/COLS/TICKS/DRAW_SIZE/FPS`，新增 `_smoke_fx_frame(t)` 映射帧号）；绘制尺寸 180×180 世界像素（最大烟团约 157×148，覆盖范围与旧烟团一致），以 `run.smoke_fx_pos` 为中心；移除不再使用的 `_draw_landed_smoke_can()` 与旧烟团/亮屑绘制。宝物图标仍保留 `SMOKE_PUFFS` 三张灰烟团 + 烟雾罐绘制不受影响。`Run.smoke_fx_life()` 仍为 1.0 秒，到点清除 `smoke_fx_time`；隐身 5 秒/20% 透明/无敌、永久宝物 10 秒冷却、下砸无硬直均不变。
- **测试/文档**：`tests/treasure_smoke_test.gd` 新增 `_test_smoke_fx_sheet()`：校验帧时长 `[2,4,4,4,4,4,4,4]`、8 个时间采样点帧号 0–7、精灵图 384×192；`Godot/data/README.md` 同步为 Seedream 8 帧精灵图描述。`data_system_test`、`migration_smoke`（22160 门检查）、`treasure_smoke_test`、`armed_combat_scene`、`demon_heavy_shop_test` 全部 PASS。
- **实机验证**：逐帧抓取 960×600 实机画面确认 t=0.05（亮环+小烟团）→ 0.15（鼓出）→ 0.28/0.40/0.53（最大烟团）→ 0.68/0.80（外圈分裂）→ 0.93（残烟，近 1s 仍在）→ 1.03（已完全清除，HUD 仍显示隐身剩余 4.0s），全帧硬边不透明灰色无淡出。预览图：`/home/user/Doubao/chats/38461835732423170/隐身烟雾-v1.87-Seedream实机预览.png`。
- **构建 v1.87**：
  - `apk/冷刃回廊.apk`：108,051,937 B，md5 `020b1cd7c8738fc9437c35eba8196e4c`，aapt2 确认 versionCode 88 / versionName 1.87，包内已打入 `smoke_seedream_sheet.png` 导入资源，沿用 debug 签名并已删除 `.idsig`。
  - `exe/冷刃回廊.exe`：183,457,744 B，md5 `f7a9befefa03c70b87fe10861769bbbf`，文件版本 1.87.0.0。
  - 未执行 commit / push（按要求功能完成后先给用户确认）。

## 2026-12-24 隐身烟雾改为灰色烟团 + 地上烟雾动画缩短为 1 秒 + 构建 v1.86（versionCode 87）

- **烟雾颜色改灰**：`Godot/assets/fx/smoke_puff_0..2.png` 三张像素烟团贴图改为中性灰（保留原三层明暗层次，RGB 三通道相等、无青绿色偏）；`battlefield._draw_smoke_fx()` 的核心/外层烟团着色、冲击环、中心亮闪与亮屑全部改为中性灰白；宝物图标里垫底的两团烟雾随贴图一并变灰，落地橄榄绿烟雾罐保持不变。烟团仍全部 alpha=1.0 不透明，靠膨胀、漂移与末段尺寸收缩消散，不设置任何不透明度。
- **烟雾动画缩短到 1 秒**：`Run.smoke_fx_life()` 2.0→**1.0** 秒，`tick` 到 1 秒即清除 `smoke_fx_time`；`battlefield._draw_smoke_fx()` 同步减半各阶段——冲击环 0~0.16s、中心亮闪 0~0.04s、亮屑 0~0.14s、落地罐可见窗口 0.52s、11 团核心寿命 0.625–0.935s（+延迟 ≤0.05s）、18 团外层寿命 0.475–0.80s（+延迟 ≤0.175s），约 0.99s 内全部收完。下砸瞬间、20% 透明 + 无敌 5 秒、永久宝物 + 10 秒冷却、下砸无硬直均不变（1 秒后隐身仍剩约 4 秒）。
- **测试/文档**：`tests/treasure_smoke_test.gd` 改为验证 1 秒烟雾（触发后 0.983s 烟雾仍存在、1.0s 被清除、清除时隐身仍剩 >3.9s，5 秒隐身结束时烟雾早已消失）；`Godot/data/README.md` 同步为「不透明灰色像素烟团、只持续 1 秒」。
- **验证**：`data_system_test`、`armed_combat_scene`、`treasure_smoke_test` 全部 PASS；实机逐帧截图确认 t=0.06/0.20/0.40/0.60/0.80/0.93s 灰色烟团、t=1.03s 已完全消失且 HUD 仍显示「隐身 4.0s」。预览图：`/home/user/Doubao/chats/38461835732423170/隐身烟雾-v1.86-灰色1秒预览.png`。
- **构建 v1.86**：
  - `apk/冷刃回廊.apk`：108,035,328 B，md5 `c731aa7c1733da28fc47d7589e8fbd8d`，aapt2 确认 versionCode 87 / versionName 1.86，沿用 debug 签名并已删除 `.idsig`。
  - `exe/冷刃回廊.exe`：183,440,024 B，md5 `b5b04e4b68ea9f81affdf340905da7b2`，文件版本 1.86.0.0。
  - 未执行 commit / push（按要求功能完成后先给用户确认）。

## 2026-12-24 蓄力剑气改为 UAL2 突进斩动作（原地无滑行、40 帧旋斩释放）+ 构建 v1.85（versionCode 86）

- **动作替换（经 game-action-workflow 过审并采纳）**：蓄力剑气由旧居合斩替换为 UAL2 `Sword_Dash_RM` 重定时动作，源根位移全部去除、原地释放。
  - 蓄力 `Qi_Charge`：30 帧 @30fps＝1.000s，站立→下蹲压低成右脚前、左脚后的低弓步→刀抬至肩后上方，f29 压低定格不循环；root 锁死零位移。
  - 释放 `Qi_Release`：40 帧 @30fps＝1.333s，源 f7→f12 的 5 帧水平旋斩拉伸到 f0–f12（0.4s，约 30°/帧），后续随挥、收招压缩到 f13–f39；f0 承接蓄力末，f24–f39 起身收招；root 零位移。
  - 出手改为释放动画 **f7（t=0.233s）**，刀尖线速度峰值 24.22 m/s；取消窗口自 f14（t=0.467s）起。
- **游戏资源与逻辑**：
  - 重烘 8 朝向像素图集替换 `Godot/assets/swordsman-charge-breath.png`（800×1920，8 朝向×3 行×10 列，30 帧）与 `Godot/assets/swordsman-charge-slash.png`（800×2560，8 朝向×4 行×10 列，40 帧），相机与像素化着色参数沿用旧图集口径。
  - `Godot/battlefield.gd`：`CHARGE_SLASH_ROWS_PER_DIR` 5→4、`CHARGE_SLASH_FRAMES` 49→40（按 30fps 播完 1.333s），蓄力呼吸图集仍 30 帧/3 行。
  - `Godot/run.gd`：`CHARGE_LUNGE_OFFSETS` 8 方向全部置零（蓄力不再前踏）；`WAVE_RELEASE_PROGRESS` 0.30→0.4487（＝(7/30)/0.52，满蓄剑气波在释放 f7 生成）；满蓄近身判定窗口 `contact_end` 0.9→0.468s，与 f7 出手对齐；`CHARGE_TIME=1.0`、`CHARGE_OVERHOLD=1.8`、`CHARGED_SWING_DURATION=0.52` 不变。
- **测试**：`Godot/tests/armed_combat_scene.gd` 更新为新口径——蓄力全程判定原地不动（lunge=ZERO）、释放 f7 前不发波（0.2167s 未发、0.2417s 已发）、释放不滑行、释放动画 40 帧/1.333s 并在挥砍判定结束后继续播完再结束；`data_system_test`、`migration_smoke`（22160 门检查）、`treasure_smoke_test`、`armed_combat_scene` 全部 PASS；实机抓帧确认下蹲蓄力→f7 出刀并出剑气→旋斩收招。
- **构建 v1.85**：
  - `apk/冷刃回廊.apk`：108,031,232 B，md5 `ebd7c96d8aee780f6687b3ee907e4c3b`，aapt2 确认 versionCode 86 / versionName 1.85，沿用 debug 签名并已删除 `.idsig`。
  - `exe/冷刃回廊.exe`：183,439,992 B，md5 `681f46c1b39fa6d10ff4afc55f71ff23`，文件版本 1.85.0.0。
  - 未执行 commit / push（按要求功能完成后先给用户确认）。

## 2026-12-24 地上烟雾动画缩短为 2 秒 + 构建 v1.84（versionCode 85）

- **烟雾特效时长改为 2 秒**：`Run.smoke_fx_life()` 由 `stealth_duration()+0.35`（5.35s）改为固定 `2.0` 秒，`tick` 到 2 秒即清除 `smoke_fx_time`；`battlefield._draw_smoke_fx()` 的 29 团不透明像素烟寿命同步压缩（核心 1.25–1.87s + 延迟 ≤0.10s，外层 0.95–1.60s + 延迟 ≤0.35s，约 1.97s 内收完），落地罐可见窗口收至 1.05s，仍以尺寸收缩消散、不设置任何不透明度。下砸瞬间、20% 透明 + 无敌 5 秒、永久宝物 + 10 秒冷却、下砸无硬直均不变（2 秒后隐身还剩约 3 秒）。
- **测试/文档**：`tests/treasure_smoke_test.gd` 新增独立 2 秒烟雾验证：触发后 1.983s 烟雾仍存在、2.0s 被清除、清除时隐身仍剩 >2.9s；5 秒隐身结束时确认烟雾已消失。`Godot/data/README.md` 同步为「烟雾动画持续 2 秒」。
- **验证**：`data_system_test`、`migration_smoke`（22160 门检查）、`treasure_smoke_test`、`demon_heavy_shop_test` 全部 PASS；实机逐帧截图确认 0.55s / 1.20s 烟团饱满、1.80s 收缩、2.05s 已无烟雾且 HUD 仍显示「隐身 3.0s」、4.60s 仍剩 0.4s 隐身、5.40s 恢复不透明进入冷却。预览图：`/home/user/Doubao/chats/38461835732423170/隐身烟雾-v1.84-烟雾2秒预览.png`。
- **构建 v1.84**：
  - `apk/冷刃回廊.apk`：108,059,904 B，md5 `5289d03bc4113b7482de6f812799f381`，aapt2 确认 versionCode 85 / versionName 1.84，沿用 debug 签名并已删除 `.idsig`。
  - `exe/冷刃回廊.exe`：183,464,744 B，md5 `30b2927994f5326f498cf9ddd951a09a`，文件版本 1.84.0.0。
  - 未执行 commit / push（按要求功能完成后先给用户确认）。

## 2026-12-24 隐身烟雾规则调整：永久宝物 + 10 秒冷却、隐身 5 秒、下砸即无硬直、不透明烟团 + 构建 v1.83（versionCode 84）

- **宝物不再消耗次数，改为 10 秒冷却**：
  - `Godot/data/treasures.json` 新增 `cooldown: 10.0`（`stealth_duration` 改为 `5.0`，`effect` 文案同步），`DataRegistry._load_treasures()` 解析 `cooldown`。
  - `Run.Player.treasures` 改为永久拥有标记 `id -> true`，新增 `treasure_cds`（`id -> 剩余秒数`）；`Run.apply_treasure()` 幂等入库、`has_treasure()` 判定拥有、`treasure_cooldown()/treasure_cooldown_total()` 读冷却；旧存档里的数量值（`int > 0`）自动迁移为永久拥有，存档新增 `treasure_cds` 往返恢复；`reset_transient_state()` 清空冷却但保留拥有。
  - `_try_use_treasure()` 不再扣次数：未拥有提示「尚未拥有宝物」，冷却中提示「宝物冷却中 x.x 秒」且不重置冷却、不起手；按下使用即写入 10 秒冷却（与 5 秒隐身独立计时，归零后立即可再次使用）。
  - 商店仍每间必刷 3 件道具 + 1 件宝物；已永久拥有的宝物在场景里显示「已拥有」并压暗、不可重复购买（不扣金币），`nearby_shop_pickup()` 与 PC 商店提示跳过它（手机不弹「购买」键）。
- **PC 与手机按钮改为冷却/隐身表现**：PC HUD 按钮不再显示 `×数量`，按状态显示「就绪 / 下砸中 / 隐身 x.xs（5 秒进度条）/ 冷却 x.xs（冷却恢复进度条）」；手机「宝」按钮去掉 `×N` 角标，拥有后常亮，隐身中显示亮环 + 剩余秒数，冷却中显示恢复环 + 冷却剩余秒数，未拥有时压暗；`Main` 每帧把 `treasure_owned / treasure_active / treasure_time / treasure_ratio / treasure_cd / treasure_cd_ratio` 同步给触屏层。
- **下砸后不再有硬直**：`Run.tick` 的隐身烟雾动作时间轴只推进到 f13=0.4333s（26 tick @60Hz），下砸瞬间触发隐身后立刻把 `smoke_time` 置 `-1`，同一 tick 就恢复移动/出刀/闪避/蓄力判定（下砸前 0.4333s 仍站定、受击扣血但霸体继续）；`ArmedMotion` 移除不再需要的落地罐 3D 轨迹节点，仅保留 f0–f12 手持罐（动作一结束立刻恢复显示太刀）；落地弹跳罐与烟团改由 `battlefield._draw_landed_smoke_can()` 在固定世界坐标用 2D 像素绘制（f13 触地→f14 弹起→f15 再触地→f18 停稳，随后被烟团盖住）。
- **隐身 5 秒 + 烟雾全不透明**：
  - 下砸瞬间赋予 `stealth_time=5.0`：5 秒内 `hurt_player` 完全免伤、主角本体与影子等维持 20% 透明，到期恢复 100% 不透明并可受击；隐身期间可自由移动/攻击/再闪避。
  - `battlefield._draw_smoke_fx()` 改为随 `run.smoke_fx_life()`（5.35s）驱动：删除半透明烟幕底层，冲击环、中心亮闪、亮屑均为实色；29 团像素烟（11 核心 + 18 外层）全部以 alpha=1.0 的不透明实色绘制，不再做淡入/淡出/半透明，改以膨胀、外扩漂移与末段尺寸收缩消散，烟团寿命延长到约 4.97 秒覆盖整个 5 秒隐身窗口；落地暗斑保留固定 0.30 alpha（地面投影，非烟雾）。
- **测试/文档**：`tests/treasure_smoke_test.gd` 重写并覆盖：新数据校验（5s/10s）、多随机种子多层商店 3+1、金币不足/购买永久拥有/重进不补货/已拥有不可重复买且 `nearby` 跳过、永久拥有与冷却的存档往返及旧数量存档迁移、按下不扣拥有且冷却=10s、f13 精确第 26 tick 触发（0.4333s）、下砸同一 tick 已可移动、下砸后下一 tick 可攻击/闪避/蓄力、下砸前受击扣血且霸体、5.000s 全程无敌、5.35s 后烟雾清除、冷却中按键被拒且不重置、10 秒冷却归零后无需重购可再次使用、N 键真触发不消耗、触屏命中区与字段；`tests/data_system_test.gd` 断言更新为 `stealth_duration=5.0`、`cooldown=10.0`；`README.md` 与 `Godot/data/README.md` 同步。
- **验证**：`data_system_test`、`migration_smoke`（22160 门检查）、`treasure_smoke_test`、`demon_heavy_shop_test` 全部 PASS；PC 与 `--touch` 实机截图核对商店 3+1 / 已拥有状态、HUD「就绪→隐身 5.0s→冷却→就绪」、手机「宝」按钮就绪/隐身倒计时环/冷却恢复环、下砸瞬间落地罐与 0.55s 已走出不透明烟团、2.5s 烟团持续、4.7s 尾段仍有烟团且隐身 0.3s、5.7s 人物恢复不透明并进入冷却。预览图：`/home/user/Doubao/chats/38461835732423170/隐身烟雾-v1.83-PC预览.png`、`/home/user/Doubao/chats/38461835732423170/隐身烟雾-v1.83-手机预览.png`。
- **构建 v1.83**：
  - `apk/冷刃回廊.apk`：108,055,808 B，md5 `35a2efe0eafd8b6cfa95a53bbd2b11e2`，aapt2 确认 versionCode 84 / versionName 1.83；包内 `data/treasures.json` 含 `stealth_duration=5.0`、`cooldown=10.0`，沿用 debug 签名并已删除 `.idsig`。
  - `exe/冷刃回廊.exe`：183,464,776 B，md5 `2aab8c95c311532c2aba9c6f5d12ac87`，文件版本 1.83.0.0；内嵌 PCK 检出更新后的 `treasures.json`。
  - 未执行 commit / push（按要求功能完成后先给用户确认）。

## 2026-12-24 宝物系统与隐身烟雾接入（商店必刷宝物、PC N / 手机「宝」按钮、Smoke_Slam 下砸隐身 2 秒）+ 构建 v1.82（versionCode 83）

- **新增宝物「隐身烟雾」**：`Godot/data/treasures.json` 新增主动宝物表（`id=invisibility_smoke`、价格 24、动作 `Smoke_Slam`、总时长 1.3333s、下砸时刻 f13=0.4333s、隐身不透明度 0.2、隐身+无敌 2.0s）；`DataRegistry` 新增 `treasures()` / `treasure(index)` / `treasure_by_id()` / `treasure_index()` 并在 `Data.validate()` 里校验。
- **商店必定额外刷新一件宝物**：`Run._enter_room` 的商店分支在原有 3 件被动道具之外固定追加 1 个宝物商品（`Pickup.TREASURE=-4`，位于货架下方 `CENTER+(0,58)`，售价读取配置），场上共 4 件商品、3 件道具 + 1 件宝物；靠近后按 J / 手机「购买」用金币购买，买不起只提示金币不足、不扣钱不消失；已买走的宝物重进商店不再补货；房间快照（`dungeon.gd`）保存/恢复宝物槽，崩溃存档保存/恢复 `treasures` 持有数量与 `stealth_time`。宝物拾取物有独立图标（像素烟雾团 + 橄榄绿烟雾罐）、青色可购买光圈、`宝物 · 隐身烟雾 · 24 金` 浮字与底部商店提示。
- **PC 与手机按钮**：
  - PC：新增 `treasure` 输入动作绑定 `N`；HUD 左上（道具栏下方）新增宝物按钮 `Rect2(82,118,216,36)`，显示「烟」图标、`隐身烟雾 ×数量` / `宝物 · 空`、键帽 `[N]`，鼠标点按等同按 N（同时屏蔽该次左键出刀）；生效期间底边显示剩余时间条与 `x.xs`，起手阶段显示「下砸中」。
  - 手机：`touch_controls.gd` 新增圆形「宝」按钮 `TREASURE_CENTER=(692,392)`、半径 34，位于「蓄」左下方 / 「闪」左上方且与摇杆、斩、蓄、闪、暂停命中区均不重叠；有库存时点亮并带 `×数量` 角标，隐身生效时外圈高亮并画 2 秒剩余进度环。
- **隐身烟雾玩法**：按按钮消耗 1 个「隐身烟雾」并起手 `Smoke_Slam`（锁定移动/普攻/蓄力/闪避 1.3333s，打断当前出招与蓄力；下砸前受击仍会扣血，但动作霸体继续且只闪白）。**f13 罐底触地/下砸瞬间**（0.4333s）立刻赋予 `stealth_time=2.0`：`hurt_player` 在 `stealth_time>0` 时直接免疫所有伤害（独立于 0.85s 受击无敌与闪避无敌）；主角本体所有像素绘制路径（`armed_motion`、`side_run`、蓄力/居合斩序列、fallback）经 `_player_tint()` 乘以 alpha=0.2 即 20% 不透明，影子、残影、奔跑线、血脉光环/眼芒同步压暗或隐藏，受击无敌红圈在隐身时不显示；动作结束后可自由移动/出刀且剩余隐身仍保持 20% 透明与无敌，2 秒到期自动恢复 100% 不透明与正常受击。隐身期间再次使用会重新起手并刷新效果。
- **Smoke_Slam 动作接入**：将过审的 `Smoke_Slam.tres`（40 条骨骼轨、41 键、30fps、长度 1.3333s、root 零位移）与 `smoke_grenade.glb`、3 张 48×48 像素烟团复制进 `Godot/assets/` 并重新导入。`armed_motion.gd` 在 `_ready` 用 `AnimationLibrary("smoke")` 注册 `smoke/Smoke_Slam`；`BoneAttachment3D("SmokeAttach", hand.R)` 按过审参数 `pos=(0,0.036,-0.008)`、`rot=(-90,10,0)` 挂载烟雾弹，动作期间隐藏 `Moonlit` 刀、f0–f12 手持罐、f13 起切换为模型空间落地罐；用 f13 手骨变换预生成与过审预览同公式的落地弹跳/翻滚轨迹（f13 `(0.102219,-0.390872,0.446961)`、f18/f40 `(0.091219,-0.4435,0.601961)`，实测与预览逐位一致）。`battlefield.gd` 新增 2D 像素烟雾特效：下砸瞬间落点亮闪、椭圆冲击环（0.32s）、29 团像素烟雾（11 团核心厚烟 + 18 团外层翻滚，固定分布不消耗随机数）与亮屑，2.6s 内淡出；落点暗斑与落地罐位于主角面前约 27px，烟雾在动作结束后继续留在原地，不会跟随角色移动/转向。
- **文档/测试**：`README.md` 操作表与模块说明、`Godot/data/README.md` 宝物表说明同步更新；新增 `Godot/tests/treasure_smoke_test.gd`（数据校验、5 个种子/多层商店必出 3 道具+1 宝物、金币不足/正常购买/重进不补货、附近商品识别、房间与崩溃存档往返、N 键经 `Main._physics_process` 真触发、触屏「宝」键与命中区不重叠、f13 触发时机与 2.000s 无敌窗口、下砸前受击扣血/下砸后免伤、动作 80 tick=1.333s、动作结束后可移动且仍隐身、`_player_tint` alpha=0.2→1.0）；`tests/data_system_test.gd` 与 `tests/migration_smoke.gd` 的商店库存期望同步为 3 道具+1 宝物。用临时截图脚本在 PC 与 `--touch` 下逐帧截图核对（f0/f8/f10/f12/f13/f15/f17/f20/f26/f32/f39、隐身移动/出刀、2 秒后恢复；商店 4 件商品与提示、手机「宝 ×1」与「购买」）。
- **验证**：`data_system_test`、`migration_smoke`（22160 门检查）、`treasure_smoke_test`、`demon_heavy_shop_test` 全部 PASS；实机截图中 f13 玩家 alpha=0.20、下砸前 1.00、隐身结束后 1.00；f13→f18 落地罐位置与过审 G2 报告一致。
- **构建 v1.82**：
  - `apk/冷刃回廊.apk`：108,055,808 B，md5 `01f387d55b8443f26d9fd29551bbe4bd`，aapt2 确认 versionCode 83 / versionName 1.82；包内含 `Smoke_Slam.res`、`smoke_grenade` 导入场景、`smoke_puff_0/1/2` 贴图与 `data/treasures.json`，已删除 `.idsig`。
  - `exe/冷刃回廊.exe`：183,465,848 B，md5 `576aa92d7eebb6845181676a7861fd0e`，文件版本 1.82.0.0；内嵌 PCK 检出 `res://assets/anim/Smoke_Slam.tres`、`smoke_grenade`、`smoke_puff_*` 与 `treasures.json`。
  - 未执行 commit / push（按要求功能完成后先给用户确认）。

## 2026-12-24 龙族血脉觉醒横幅睁眼与长睫毛精修并接入构建（v1.81，versionCode 82）

- **龙族觉醒横幅（4.0 秒 / 60fps / 240 帧）**：
  - 睁眼提前到横幅放大前的 0.40 秒开始，上眼睑从原闭眼睫毛线连续抬起；起势加入短交叉淡化，避免旧闭眼睫毛（左眼外尾）在切入净底板的第一帧突然变短；上一轮接入 v1.80 的素材仍是旧的 1.36 秒起势版本，本次已替换。
  - 双眼完全睁开（约 1.70 秒）后虹膜周围才逐渐浮现淡金色微光；定格段沿用原垂眸视角。
  - 睫毛采用原画风目标图 + 独立透明叠加层加长：右眼单条自然睫毛翼、左眼外眼角补回并带下挑睫毛尾；只露出眼裂范围内睫毛，不覆盖眉毛，修复右眼多黑线与左眼角缺角。
- **游戏内同步**：重新生成 `Godot/assets/banner/awaken_{dragon,demon}_{band,fx}.ogv`（960×600 Theora 60fps；魔族内容不变）；`Main.gd` 的 4 秒时间轴与 `BRANCH_BANNER_TIMEOUT` 无需改动；导出预设版本升到 1.81。
- **验证**：`data_system_test`、`migration_smoke`、`town_sky_test` 均 PASS；`tools/tmp_awaken_banner_check.gd` 在桌面与 `--touch` 下均 PASS，实机截图确认龙族横幅闭眼起势→睁眼→脸部定格与金光渐显正常；逐帧扫描 240 帧未见孤立跳帧。APK 解包核对四个 ogv 与工程资源 MD5 一致；EXE 内嵌 PCK 含最新横幅资源。
- **构建 v1.81**：
  - `apk/冷刃回廊.apk`：107,968,498 B，md5 `de668aa46006a2668f3a3881e31e5ef7`，aapt2 确认 versionCode 82 / versionName 1.81；使用既有 `--export-debug` + debug keystore 签名（环境无 release keystore），已删除 `.idsig`。
  - `exe/冷刃回廊.exe`：183,372,216 B，md5 `5554c8cd77abe55c6737fa6dac092bf8`，文件版本 1.81.0.0，内嵌 PCK 已替换为新版龙族横幅。

## 2026-12-23 血脉觉醒横幅改为 4 秒版并拉近龙族脸部特写 + 合并 GitHub PR #10（v1.80，versionCode 81）

- **合并 GitHub 最新代码**：快进到 `origin/master` 的 `21202e6`（PR #10 `feature/town-polish-and-lore`，作者 Maxiia / MaxiiaSun），并入小镇昼夜、移轴虚焦、地形投影、黑场过渡与加载圈、骷髅/遮挡淡出预热、血石山剧情设定稿等更新；合并时仅 `CHANGELOG.md` 顶部条目冲突（保留双方记录），`Main.gd` 自动合并后同时保留横幅时间轴与场景过渡逻辑。
- **龙族觉醒横幅（4.0 秒 / 60fps / 240 帧）**：
  - 开场删除原左上角金龙首特写，改为与魔族一致的主角双眼特写切入（闭眼、无金色光效），随后镜头拉远到整张脸并定格；闭眼阶段不再叠加金色光。
  - 定格取景拉近（`cw_f` 1536 → 1060，并重新居中到脸部），脸部在横幅中更突出；脸部定格后仍按垂眸方向上下眼睑分开慢慢睁眼，虹膜周围的淡金微光改为双眼完全睁开（约 2.66 秒）后才开始渐强。
- **魔族觉醒横幅（4.0 秒 / 60fps / 240 帧）**：沿用原红眼特写 → 邪笑脸部定格 → 斜斩收束内容，时间轴压缩到 4 秒。
- **游戏内同步**：`Main.gd` 的 `BRANCH_BANNER_TIMELINES` 两段分支改为新时间轴（`t_slit=0.12, t_w=0.36, t_open=0.56, t_hold=0.82, t_face=1.30, t_out0=3.24, t_out1=3.78`），兜底超时 `BRANCH_BANNER_TIMEOUT` 5.3 → 4.25；重新生成 `assets/banner/awaken_{dragon,demon}_{band,fx}.ogv`（960×600 Theora 60fps）。
- **验证**：`data_system_test`、`migration_smoke`、`town_sky_test` 均 PASS；`tools/tmp_awaken_banner_check.gd` 在桌面与 `--touch` 下均 PASS（两段视频播放、游戏时间冻结、播完恢复、触屏隐藏/恢复），截图确认龙族开场为闭眼双眼特写且无金光、定格为拉近后的脸部，魔族 4 秒版正常，背景仍为实时房间画面与 HUD。
- **构建 v1.80（合并 PR #10 后重打）**：
  - `apk/冷刃回廊.apk`：107,948,018 B，md5 `aac4a5f0ae733f4d30912bd36066829f`，aapt2 确认 versionCode 81 / versionName 1.80；内含新的四个 `assets/assets/banner/awaken_{dragon,demon}_{band,fx}.ogv`，以及 `data/town_sky.json`、`transition.gdc` 等合并后的新资源，已删除 `.idsig`。
  - `exe/冷刃回廊.exe`：183,350,008 B，md5 `50c82fc8e3b2e767894087bd9915d08d`，文件版本 1.80.0.0，内嵌 pck 含新横幅资源与 `town_sky` 等新脚本/数据。

## 2026-12-23 血石山剧情设定稿

- **新增**：`docs/剧情设定稿-血石山.md`，写明世界规则、教团历史、小镇、主角、灵魂卡牌的剧情含义、六个副本和结局；已确认的设定与提案分别标注，文末列出待确认项。
- **范围**：只有文档，游戏代码和数据未改。

## 2026-12-22 切场景加黑场淡入淡出和加载圈

- **改动**：进小镇（标题进入、局后返回）和从小镇出发时先淡到黑场、完成后淡回（各 0.3 秒，`transition.gd`）；黑场后还在加载时右下角转圈。小镇资源在后台线程读取，场景搭建分段进行、段间让出一帧（`staged`），让圈能转动。
- **范围**：只在游戏正常启动时启用；测试脚本直接挂 `Main` 时仍同步切换。标题启动本身的加载不在内。
- **验证**：脚本走进镇、出发、返回并截图，返回后主角位置还原。进镇约 2.5 秒、返回约 1.7 秒；搭建中仍有约 0.1 秒的停顿，末尾首次绘制有一次约 0.36 秒，圈会顿一下。`town_sky_test`、`town_life_test`、`town_ui_test`、`hub_city_p6`、`hub_city_capture`、`hub_city_mobile`、`data_system_test` PASS。

## 2026-12-22 主角影子贴着桥面和栏杆走

- **问题**：走上拱桥后影子残缺、悬空；靠着栏杆时栏杆上没有影子。
- **原因**：影子是脚底高度上的一张水平面，不贴合地形。
- **改动**：改为按屏幕深度投射（`hub_shadow.gdshader`）：对盒子范围内看到的每个表面点，朝太阳方向反查是否被当前帧剪影挡住；比脚底低 0.9 米以上的表面（桥下水面、河岸）不接影子。`hub_city.gd` 只负责给盒子和参数，旧主城共用。
- **验证**：实走过桥（桥中间和靠栏杆）、平地，上午和傍晚截图目检；Mobile、Compatibility 渲染器下桥边位置也目检。`town_sky_test`、`town_life_test`、`town_ui_test`、`town_capture`、`hub_city_p6`、`hub_city_capture` PASS。手机真机未测。

## 2026-12-22 出发时预热骷髅兵渲染器

- **改动**：刷怪池（`enemies.json` 的 `spawn_pool`）里有 `soldier` 类怪时，出发那一刻就建好骷髅渲染器并画 3 帧（`skeleton_squad.gd` 的 `warm`），不再等第一只出场。
- **现状**：上游 v1.79 已将 `skeleton` 加入 `spawn_pool`，合并后该预热逻辑自动生效。
- **验证**：临时把 `skeleton` 加进刷怪池，出发时完成预热，第一只出场时新增管线为 0；改完已还原数据。`data_system_test`、`skeleton_soldier_scene` PASS。

## 2026-12-22 小镇第一次遮挡淡出时的卡顿

- **问题**：打开游戏后第一次被房屋挡住主角时卡一下（出生点往下过桥处可复现，该帧 57 ms）。
- **原因**：淡出用的半透明着色器和渲染管线到第一次遮挡那一帧才生成、编译。
- **改动**：进镇时把房屋和花草树木的淡出材质缩成一个小点在镜头前画 3 帧（`occlusion_fade.gd` 的 `warm`）；着色器变体改为跨场景保留。
- **验证**：正式入口下脚本走过桥，首次淡出帧 16.7 ms（原 57 ms），走动中没有新增管线编译；回城第二次同样如此。`town_capture --fade` PASS。进镇加载约多 0.1 秒（单次对比）。树的淡出未单独走查。

## 2026-12-22 小镇移轴虚焦：树不再左右各半，虚实改为连续渐变

- **问题**：有的树左半糊、右半清楚，有的柏树上清下糊；虚焦还有明显的分界线。例：白天站在 (-29, -12) 看左侧的树。
- **原因**：① 主角身前淡成半透明的树和房子，会把自己覆盖的整片画面改按主角的距离对焦，后面、甚至前面的树被它的轮廓切成两半；② 一棵树的叶团前后错开约 1.6 米，各虚各的；③ 主角前 6 米、后 3 米内完全不虚，过线后几米内就糊到底，圆形虚焦算法起点还会突变。
- **改动**：半透明层透出什么，就按什么的距离虚焦（`ghost.gdshaderinc`）；阔叶树、垂柳、柏树整棵按树根的距离虚焦（`flora_card.gdshader` 的 `TREE_FOCUS`，画面最后改写深度，不影响遮挡）；焦平面放在主角胸口，向前后连续变虚（`hub_city.json` 的 `lighting.dof`）；虚焦算法由圆形改为六边形（`project.godot`）。旧主城共用虚焦参数和算法，一起变化。
- **验证**：只留石板地面量清晰度（1 = 不虚焦），主角往远 2～7 米：原来 0.99 0.99 0.99 0.86 0.66 0.46，现在 0.94 0.92 0.83 0.74 0.61 0.50。`data_system_test`、`town_capture --fade`、`town_capture`（Mobile 渲染器）、`town_sky_test`、`flora2d_capture`、`hub_city_p6`、`hub_city_capture` 均 PASS；白天 16 处截图目检。
- **性能**（1080p、RTX 4080 SUPER）：七处 GPU 白天 4.8～5.9 ms、夜晚 5.1～5.9 ms，改动前为 4.4～5.8、4.9～5.9 ms。
- **已知问题**：手机和网页不按距离虚焦，仍是画面上下模糊，本次未改。

## 2026-12-22 小镇昼夜跟随设备时间

- **原因**：正式游戏里小镇固定是黄昏；改为按设备本地时间连续变化。
- **行为变化**：太阳早晨在右、正午在镜头背后、傍晚在左，影子随之转向和伸缩；5:00～19:00 为太阳，其余为月亮。天色、雾、调色、水色、窗玻璃、树冠受光一起渐变；路灯和火盆约 17:12 起点亮、6:12 熄灭，窗灯 22:30 后逐渐暗下来。日出日落时刻固定，不随季节和纬度变。
- **做法**：场景只建一次，灯全部先建好；新增 `town/town_sky.gd` 每秒对一次表，把当前钟点的参数写进场景。日月共用一盏主光，在亮度为 0 时换位。路灯只改亮度不改半径（改半径会重画阴影），因此黄昏的灯光圈与夜晚一样大。
- **数据**：新增 `data/town_sky.json`，由 `DataRegistry.town_sky()` 读取并校验；原来写在 `town.gd` 里的夜晚光照、水色、玻璃配色移到这里。
- **预览**：单独运行小镇时 1 / 2 / 3 / 4 = 白天 / 黄昏 / 夜晚 / 清晨，按住 `,` `.` 拨时间，0 回到设备时间，不再重载场景。`--preset=` 仍可用，另加 `--hour=17.5`。
- **顺带**：`hub_city.gd` 的主角投影拆成可重算的函数，旧主城画面不变；`occlusion_fade.gd` 改材质参数时同步半透明副本。
- **验证**：新增 `tests/town_sky_test.gd`，逐分钟检查一天无跳变、日月交接时主光熄灭、灯按时亮灭。它与 `data_system_test`、`town_capture --fade`、`town_life_test`、`town_ui_test`、`flora2d_capture`、`hub_city_p6`、`hub_city_mobile`、`hub_city_capture` 均 PASS；`town_sky_test` 在 Mobile 渲染器下也 PASS 并目检截图。`migration_smoke` 失败（骨骼侧跑动画 44 条报错），改动前的代码同样失败，与本次无关。
- **性能**（1080p、RTX 4080 SUPER）：每次对表 CPU 约 0.1 ms，每秒一次；七处 GPU 中位数白天 4.4～5.8 ms、黄昏 4.9～5.8 ms、夜晚 4.9～5.9 ms，改动前为 4.3～5.8、5.0～5.9、4.7～5.9 ms（垂直同步未关掉，数值偏高，只作前后对比）。
- **已知问题**：未在真机测试。

## 2026-12-22 修复血脉觉醒动画背景穿帮（v1.79，versionCode 80）

- **问题**：v1.78 的两段觉醒动画把旧游戏截图 `screenshots/bloodstone-combat.png` 连同 HUD 一起烘焙进了整屏视频，播放时背景不是实时游戏画面，和当前房间/界面明显对不上。
- **修复**：把每段动画拆成两层播放，背景不再进入视频：
  - `assets/banner/awaken_{dragon,demon}_band.ogv`：只保留不透明横幅主体（黑底）；`Main.gd` 用 `ShaderMaterial` 按与视频一致的时间轴（`BRANCH_BANNER_TIMELINES`）把视频裁成动态横幅矩形（含横向展开、纵向开合）。
  - `assets/banner/awaken_{dragon,demon}_fx.ogv`：只保留金色/猩红光边、飘浮火星、开场/退场斜斩与闪白，以 `blend_add` 加色叠加在实时画面上。
  - 全屏压暗与暗角改由游戏内 `ColorRect` + 着色器实时完成（按血脉给暗红/暗金色调），所以背后始终是当前关卡画面、HUD 和实时渲染结果。
  - 时间轴、画面风格与 v1.78 一致：魔族红眼特写→脸部定格，龙族左上龙首→闭眼脸部定格；两段同步播放，5.3 秒超时兜底，期间仍冻结游戏逻辑并屏蔽输入。
- **验证**：`data_system_test`、`migration_smoke` PASS；实机检查脚本在桌面与 `--touch` 下均 PASS（两层视频同时播放、游戏时间冻结、播完恢复、触屏隐藏/恢复）；截图确认龙族/魔族横幅背后均为当前种子对应的实时房间画面与 HUD，而不是旧截图。
- **构建 v1.79**：
  - `apk/冷刃回廊.apk`：110,147,058 B，md5 `4dbac51d6a899b3e64d8f4f4f6698a37`，aapt2 确认 versionCode 80 / versionName 1.79；内含 `assets/assets/banner/awaken_{dragon,demon}_{band,fx}.ogv`，已删除 `.idsig`。
  - `exe/冷刃回廊.exe`：185,864,256 B，md5 `516b8663867550cb73d92b2f2dcce63c`。

## 2026-12-22 血脉觉醒全屏动画接入（v1.78，versionCode 79）

- **龙族 / 魔族觉醒动画**：血脉气息达到阈值自动觉醒，或十级手动选择血脉时，全屏播放对应动画；播完自动恢复战斗。播放期间不推进游戏时间、锁住键盘与触屏输入，并暂时隐藏触屏按键。
- **资源**：初版为 `assets/banner/awaken_dragon.ogv`、`awaken_demon.ogv`（960×600 / 60fps / 5.2 秒，Theora，无音频）；v1.79 已拆分为 `_band` / `_fx` 四个文件，见上。
- **实现**：`run.gd` 新增 `branch_awakened(branch)` 信号；`Main.gd` 在独立 `CanvasLayer`（layer 40）上用 `VideoStreamPlayer` 播放，5.3 秒超时兜底，期间清掉旧的「血脉觉醒」文字横幅，结束后恢复触屏并吞掉按住的攻击输入；`touch_controls.gd` 新增 `reset_all()`。
- **验证**：`data_system_test`、`migration_smoke` PASS；临时实机检查脚本（桌面与 `--touch`）确认两段动画均能播放、游戏时间冻结、播完恢复。
- **构建 v1.78**：
  - `apk/冷刃回廊.apk`：111,678,779 B，md5 `ae819daa8d507d85c818abec3dae4c5c`，aapt2 确认 versionCode 79 / versionName 1.78，已删除 `.idsig`。
  - `exe/冷刃回廊.exe`：186,041,472 B，md5 `54fe206fbc0d3c385e465ac11518bcca`。

## 2026-12-22 骷髅兵加入刷怪池 + 剑气绘制与命中判定统一（随 v1.79 一并提交）

- **骷髅兵刷怪池**：`data/enemies.json` 的 `spawn_pool` 新增 `skeleton`（10 → 11 项），各层刷怪池上限改为 `[4, 5, 8, 9, 11]`；`tests/data_system_test.gd` 同步断言。
- **剑气判定**：`run.gd` 与 `battlefield.gd` 共用同一套 12 段刀弧几何（`WAVE_ARC_STEPS`、`_wave_metrics`、刀弧多边形与扫掠采样），命中敌人/卵/弹幕改为新月形刀弧多边形与目标圆求交，并按飞行轨迹每 4 像素采样防止穿透；剑气视觉同步改为更亮的电光蓝多层刀弧（残弧、外辉光、白亮刀芯、碎光与出鞘爆点），使“看着打到了”和实际判定一致。

## 2026-12-22 蔓芭小镇接入正式主城

- **主城换成蔓芭小镇**：标题进入、局后返回都到小镇；`Main.CITY_SCENE` 一处常量决定用哪个场景，旧主城 `hub_city.tscn` 保留。
- **搬家**：`tests/town` → `town/`，植物与喷泉水的脚本、着色器、贴图 → `town/flora/`（PC 导出会排除 `tests/`）；植物样板场景仍在 `tests/flora2d`。
- **回廊之门**：先打开「区域」页，选好再出发；传承、招式、区域从按钮或 Tab 打开，主角留在原地。
- **小镇地图**：M 或按钮打开，Esc / 返回键只收起地图；纸上加了镇名。进镇时显示地名。
- **手机**：按钮移到左上角并放大，摇杆、交互键、切换地点沿用。
- **文字**：界面里的「主城」改为「小镇」；局外「地图」页签改名「区域」，局内仍是「地图」。README 与截图同步。
- **进镇速度**：草坪位置只算一次，再次进镇的建场时间由约 0.84 秒降到约 0.56 秒。
- **测试**：`hub_city_p6`、`hub_city_mobile`、`migration_smoke` 改按小镇流程检查；另用 `--export-pack` 导出 PC 资源包，从包里启动进镇正常。
- **已知问题**：没有真机测试；首次进镇约停顿 1.2 秒（RTX 4080 SUPER 电脑实测）。

## 2026-12-22 小镇手绘地图；测试不再读写玩家存档

- **城镇地图**（`tests/town/town_map.gd`）：按 M 或点右下角「M 城镇地图」打开，是主角自己随手画的一张纸。红箭头是主角的位置和朝向；指着地标会圈出红圈，点一下直接过去；M / Esc 或点纸外收起。原来的「地图」按钮改名「区域」，内容不变。
- **地图做法**：`art/hub-city/modular/town_map_art.py` 按布局数据画草稿（地名位置在 `map/labels.json`）→ 千问重画（`map/qwen_hand.png`）→ `town_map_finish.py` 收尾并核对对位。改了布局要按这三步重做。
- **存档隔离**：`meta.gd` 的存档目录改为可替换（`Meta.save_dir`，默认仍是 `user://`）；新增 `tests/test_saves.gd`，`data_system_test.gd` 和 `hub_city_mobile.gd` 改在 `user://test_saves/` 下读写。
- **`hub_city_mobile.gd`**：跟上标题页的存档槽选择，并检查手机镜头已放大。
- **检查**：`data_system_test`、`hub_city_mobile`、`hub_city_walk`、`town_ui_test`（电脑和 `--touch`）、`town_capture --walk / --fade` 均 PASS；跑测试前后玩家存档和设置文件的 MD5 一致。
- **其余 6 个启动主场景的旧测试也已隔离存档**：`armed_combat_scene`、`demon_heavy_shop_test`、`hub_city_p6`、`hub_idle_capture`、`migration_smoke`、`skeleton_soldier_scene`，全部跑通。
- **顺带修好两个过时的测试**：`hub_city_p6` 的镜头落点按实际画面宽度计算（原来写死 960，16:9 下必失败）；`hub_idle_capture` 跟上标题页的存档槽选择。

## 2026-12-22 手机版主城镜头放大

- **问题**：手机和电脑共用同一视野，手机上主角太小。
- **改动**：`hub_city.json` 新增 `camera.touch`，手机上视场由 22° 收到 14°，主角约放大 1.6 倍；机位和俯角不变，遮挡关系与电脑一致。`hub_city.gd` 的 `is_phone()` 判断手机（含手机浏览器，`--touch` 供自检），带触摸屏的电脑不受影响。正式主城和小镇预览都生效。
- **面板**：开面板时主角大小与原来一致，不再二次推近。
- **验证**：`data_system_test.gd`、`hub_city_walk.gd`、`town_capture.gd --walk`、`town_ui_test.gd` PASS；手机流程用跳过标题页的临时脚本检查通过。未在真机测试。
- **已知问题**：`tests/hub_city_mobile.gd` 仍按旧标题流程编写，标题加入存档槽选择后第一步就失败（与本次改动无关）。

## 2026-12-22 小镇预览：主角拨开草地

- **新增**：主角脚下的草往左右两侧倒，走过的地方约 1.5 秒内弹回；`town.gd` 的 `_bend_lawn()` 把当前位置和最近 11 个足迹交给 `lawn.gdshader`，按整格像素倾斜。
- **范围**：只影响草坪，花丛、灌木和小动物不会拨动草。
- **验证**：`town_capture.gd --walk`、`--fade --preset=night`、`town_life_test.gd`、`flora2d_capture.gd`、`town_ui_test.gd` 均 PASS；GPU 每帧增加不超过约 0.03 ms（RTX 4080 SUPER，1080p）。

## 2026-12-22 小镇预览：密铺草坪

- **新增**：`tests/town/lawn.gdshader` + `lawn.gdshaderinc`，草坪由平铺贴图改为密铺的像素草簇；`town.gd` 的 `_build_lawn()` 按遮罩和地形铺草，避开房屋，每 8 米一块，不投影。
- **做法来源**：参考 3DPixelArt_Tutorial_Vegetation（MIT，Copyright (c) 2026 Eduardo Schildt）的草地：草叶取地面色、按根部受光、滚动噪声风。贴图未使用，草叶图集由 `art/hub-city/modular/lawn_blades.py` 生成。
- **改动**：地面草色改由 `lawn.gdshaderinc` 统一计算；移除原来零散的 `tuft_*` 草丛。
- **验证**：`town_capture.gd --walk`、`--fade --preset=night`、`town_life_test.gd`、`flora2d_capture.gd`、`town_ui_test.gd` 均 PASS；1080p GPU 每帧增加约 0.03～0.12 ms（RTX 4080 SUPER）。

## 2026-12-22 小镇预览：功能面板

- **决定**：余烬祭坛、门前石碑、演武场暂不做模型，对应的传承、地图、招式改从界面打开。
- **新增**：`tests/town/town_ui.gd` 复用 `pc_hub_ui.gd` 的六个页签；按 Tab 或点右下角按钮随处打开，主角留在原地。工坊、告示板、藏经阁走近按 J 打开对应页签，回廊之门打开地图页。
- **存档**：预览只读真实存档，点亮传承不写回文件；「进入回廊」在预览里只给提示，不开局。
- **Q / E**：只在四处有建筑的地标间移动。
- **验证**：新增 `tests/town_ui_test.gd`；与 `town_capture.gd --walk`、`--fade --preset=night`、`town_life_test.gd`、`flora2d_capture.gd` 均 PASS。

## 2026-12-22 小镇预览：减面

- **看不见的面**：新增 `slim.py`，导出时从俯视镜头可能的方向试射，删掉一条都射不出去的面（木梁贴墙的背面、石块侧面等）；高层房屋每栋约减三成。
- **影子简模**：房屋和较大部件另导出 `<名字>__sh`，只含墙芯、屋面底板和伸出墙面的构件，约为原面数的一成，只投影不显示；半透明淡出时沿用它。河岸仍用原模型投影。
- **石缝**：房屋灰浆调暗，补回石块不再投下的细影。
- **结果**（夜晚、1080p、关闭垂直同步、RTX 4080 SUPER）：广场 516 万 → 244 万三角面，绘制 8404 → 6026 次，GPU 4.31 → 4.01 ms；其余六处 GPU 减少 0.05～0.27 ms。
- **验证**：`town_capture.gd --walk`、`--fade --preset=night`、`town_life_test.gd`、`flora2d_capture.gd` 均 PASS；同机位截图对比。
- **已知问题**：白天受光的房屋石缝比原来略亮；手机和低端显卡未测。

## 2026-12-22 小镇预览：桥头火盆

- **新增**：12 只火盆，三座桥每头两只，立在路的两侧，给行人照路；黄昏和夜晚点燃，白天只有木炭。盆身为 Qwen 出图的 2D 面片，火焰为 12 帧像素序列帧（`fire_frames.py` 生成 `fx_fire.png`，`tests/town/fire.gdshader` 播放）。
- **灯光**：火盆带会跳动的暖光和碰撞，并计入河面火光。
- **摆放规则**（`town_river.py`）：桥头成对；主要街道离最近灯火超过 8 米且路边放得下时才补。目前街道补了 0 只。
- **未改**：主角的水中倒影，试改后按要求恢复原样。
- **验证**：`town_capture.gd --walk`、`--fade --preset=night`、`town_life_test.gd`、`flora2d_capture.gd` 均 PASS；夜晚 1080p 关闭垂直同步，GPU 每帧 2.9～4.3 ms（RTX 4080 SUPER）。
- **已知问题**：夜晚广场约 516 万三角面，接入正式主城前需减面。

## 2026-12-22 · 小镇预览：水面倒影、灯火粼粼、窗玻璃反光

- **涉及文件**：`Godot/tests/town/river.gdshader`、`solid.gdshader`、`town.gd`、`occlusion_fade.gd`。
- **行为变化**：水面用屏幕空间追踪倒映岸上景物；黄昏和夜晚，靠河且没被房子挡住的路灯在水上拉出碎金光带并随波明灭；窗玻璃映天色，斜光条随镜头滑动，三个时段各有配色（`GLASS`）。
- **验证**：三时段截图目检；`town_capture.gd --walk`、`--fade`（夜晚）PASS，`town_life_test.gd`、`flora2d_capture.gd` PASS。
- **性能**：1080p、RTX 4080 SUPER、关闭垂直同步，河边整帧白天 2.28 ms（最早的旧水面 2.20）、夜晚 3.54 ms（旧 3.45）。
- **已知问题**：倒影只能映出画面里看得到的东西，画面外的房屋和屋檐底面映不出来；窗玻璃是按天色计算的效果，不映对面房屋；手机和低端显卡未测。正式主城未改。

## 2026-12-22 · 小镇预览：河水重做（单着色器、沿河流动）

- **涉及文件**：新增 `Godot/tests/town/river.gdshader`、`town_river.json`、`tests/town/tex/river_ctrl.png`、`water_noise.png`、`riverbed.png`，`tests/flora2d/tex/` 的 `rock_*`、`lily_*`；修改 `tests/town/town.gd`、`town.json`（小船抬高 0.1 米）、`tests/flora2d/flora2d_test.gd`。仓库外：新增 `art/hub-city/modular/town_river.py`，修改 `town_layout.py`、`flora2d/gen.py`、`pixelize.py`、`fix_import.py`。
- **行为变化**：按 `2D高性能水面制作方法总结.md` 实现深度水色、河床折射、焦散、沿河流动（9 档流速、相邻档交叉淡化）、天空倒影、波光、岸线白边；三个时段各有水色（`WATER_LOOK`）；喷泉水盘用同一着色器的静水模式。河里新增 26 块石头、20 丛睡莲。修正小船舱底被水面盖住。
- **验证**：`town_capture.gd` 三时段截图目检，`--walk`、`--fade` PASS；`town_life_test.gd`、`flora2d_capture.gd` PASS。
- **性能**：1080p、RTX 4080 SUPER、关闭垂直同步：新水面整帧 2.44 ms，旧水面 2.42 ms，隐藏水面 2.36 ms。因此没有做文档里的 0.35 倍分辨率和隔帧复用。
- **已知问题**：船和鸭子没有尾迹；手机和低端显卡未测。正式主城的水面未改。

## 2026-12-22 · 小镇预览：生活气息（彩旗、长幡、雕像、摆件、小动物、炊烟）

- **涉及文件**：新增 `Godot/tests/town/town_life.gd`、`town_life.json`、`town_life.glb`、`Godot/tests/town_life_test.gd`；修改 `tests/town/town.gd`、`tests/flora2d/flora2d_test.gd`、`tests/town_capture.gd`、`tests/flora2d/tex/`。仓库外：`art/hub-city/modular/town_life.py`（摆放）、`town_life_kit.py`（3D 部件）、`flora2d/gen.py`、`pixelize.py`。
- **行为变化**：旗杆、幡架、石狮矮座为 3D；旗布、长幡、炊烟、鸽子、鸡、鸭、猫、蝴蝶为 8 帧 2D 序列；雕像、花瓮、花桶、果篮、粮袋为 Qwen 出图后像素化的 2D 面片。主角走近 2.3 米内整群鸽子飞走，约 9 秒后且主角离开 5 米外才落回。
- **摆放规则**：石狮只守回廊之门，学者像立在藏经阁门前轴线上，石花瓮只成对放在地标门口和中央喷泉四角；民居门口只有粮袋、果篮和猫；彩旗只挂广场、主街和东西集市口。
- **验证**：`town_life_test.gd` PASS（鸽群飞走并落回、鸭子不离开水面）；`town_capture.gd --walk`、`--fade` PASS。
- **性能**：夜晚 `--bench`（1080p、RTX 4080 SUPER）GPU 每帧 5.4～6.3 ms，最多约 437 万三角；会移动的小动物不投影，否则所有路灯每帧重画阴影。
- **已知问题**：骑士像、少女像贴图已生成但未摆放（骑士留给演武场）；草垛仍是棱角明显的 3D；手机和低端显卡未测。

## 2026-12-22 · 小镇预览：阔叶树树冠改为下宽上窄

- **原因**：叶团按前、中、后三排随机摆放，高处的大叶团会盖在低处叶团前面，不符合树的生长结构。
- **涉及文件**：`Godot/tests/flora2d/flora2d_test.gd`（`broadleaf`）。
- **行为变化**：树冠由下往上一圈圈搭，每层更窄、更靠里，下层叶团压住上层底边；顶层只用小叶团，扁长叶团只垫在底层后面。同一编号仍长成同一棵，但所有阔叶树的外形都变了；树干位置和碰撞不变，垂柳不变。
- **验证**：三个时段截图目检；`town_capture.gd --fade` PASS，`flora2d_capture.gd` PASS；面片总数 15326 → 14634。

## 2026-12-22 · 小镇预览：树的受光方向统一，保留叶团层次

- **原因**：叶团贴图自带画死的左上高光，又被随机左右翻转，还互相投硬影，同一棵树上受光方向互相矛盾。
- **涉及文件**：`Godot/tests/flora2d/flora_card.gdshader`、`flora2d_test.gd`、`tex/clump_*`；`art/hub-city/flora2d/pixelize.py`（仓库外）。
- **行为变化**：叶团贴图去掉大块明暗，只留叶子细节，三种叶团笔触统一；非草丛植物不再左右翻转。树冠明暗由着色器按主光方向实时算：每个叶团按球体受光并分 4 档色阶，再叠加整棵树冠的明暗；后排叶团更暗；阴影在迎光一侧取样，避免叶团互投硬影；黄昏逆光时叶子透亮。阔叶树和垂柳都适用。
- **验证**：白天、黄昏、夜晚截图目检；`town_capture.gd --fade` PASS，`flora2d_capture.gd` PASS；夜晚 `--bench` GPU 每帧 5.2～6.3 ms（1080p、RTX 4080 SUPER）。
- **已知问题**：相邻的树仍会互相投影，树冠上可能出现大片影子；柏树、灌木和花仍用贴图自带的左上受光，黄昏时与主光不完全一致。

## 2026-12-22 · 小镇预览：提亮夜晚

- **原因**：夜晚月光从画面深处朝镜头照，主角和朝镜头的墙面都在背光里，环境光又弱，路灯以外几乎全黑。
- **涉及文件**：`Godot/tests/town/town.gd`（`NIGHT`、`HERO_LIGHT`）；未改 `data/hub_city.json`。
- **行为变化**：正式主城无变化。小镇夜晚的月光改从镜头左后方照来，环境光提亮为深蓝，暗角减弱；主角在夜晚和黄昏带一圈很弱的随身光（不投影）。小镇花箱面片在斜墙上向箱子中间对正。
- **验证**：同机位六处对比，画面近黑像素占比由 13%～37% 降到 1%～9%，主角亮度由 8～57 升到 57～93（0～255，第 75 百分位）；`town_capture.gd` 夜晚 `--fade` PASS，`--bench` GPU 每帧 2.5～5.7 ms（1080p、RTX 4080 SUPER）。
- **已知问题**：未在手机渲染器和低端显卡上测试；夜晚最多仍约 318 万三角。

## 2026-12-22 · 小镇预览：窗台花、藤蔓、石缝草改为 2D 序列帧

- **原因**：窗台花箱、墙上常春藤、河岸石缝藤草和摊位卷心菜仍是 3D 叶片，与地面的 2D 花草画风不一致。
- **涉及文件**：`Godot/tests/town/`（`town_flora.json`、`bank_flora.json` 新增；`town_kit.glb`、`town_banks.glb` 重新导出；`town.gd`、`occlusion_fade.gd`）、`Godot/tests/flora2d/`（`box_*`、`ivy_*`、`creep_*`、`veg` 贴图新增；`flora_card.gdshader` 支持横排序列帧；`flora2d_test.gd`）；仓库外 `art/hub-city/modular/`（`houses_sample.py`、`town_props.py`、`town_kit.py`、`town_banks.py`）、`art/hub-city/flora2d/`（`pixelize.py`、`fix_import.py`）。
- **行为变化**：正式主城无变化。模型只输出种植点，花草由 Godot 摆 8 帧循环的像素面片；花箱有红、粉、白三种花色，一户一种；房子淡出时花草一起淡。地面花草和树沿用原来的 2D 面片加逐帧整像素摆动。
- **验证**：导出文件中不再有叶片和花瓣网格（`petal_*` 只剩摊位水果、告示板图钉和酒馆招牌）；`town_capture.gd` 的 `--fade`、`--walk`（20 条）PASS；`flora2d_capture.gd` PASS；GPU 每帧白天 2.1～5.5 ms、夜晚 2.5～8.0 ms（1080p、RTX 4080 SUPER）。
- **已知问题**：`h_gable3_tall` 去掉藤叶后模型平移约 9 厘米，`town.json` 中的占地要到下次重跑布局才更新；常春藤仍保留细的 3D 藤茎。

## 2026-12-22 · 修正披屋和老虎窗的瓦片贴图方向

- **原因**：这两种屋面在部件内转了 90°，贴图横向仍按部件 x 轴计算，瓦片被拉成长条。
- **涉及文件**：`Godot/tests/town/town_kit.glb`（重新导出）；仓库外 `art/hub-city/modular/houses_sample.py`。
- **行为变化**：正式主城无变化。预览小镇的披屋、老虎窗瓦片与主屋顶一致；尺寸和碰撞不变。
- **验证**：`town_kit.py` 导出退出码 0；`town_capture.gd` 截图目检，`--fade` PASS。
- **已知问题**：`out/` 中较早的 Blender 出图仍是旧瓦片。

## 2026-12-22 · 小镇预览：遮挡主角的建筑和树整体半透明

- **原因**：原来在遮挡物上开圆洞露出主角，切断建筑轮廓，观感粗糙。
- **涉及文件**：`Godot/tests/town/occlusion_fade.gd`、`ghost.gdshaderinc`（新增）；`town.gd`、`solid.gdshader`、`Godot/tests/flora2d/flora_card.gdshader`、`Godot/tests/town_capture.gd`（新增 `--fade` 检查）。
- **行为变化**：正式主城无变化。镜头到主角的视线被哪栋房、哪棵树或摊位等大部件挡住，就整体 0.22 秒淡到 12% 不透明度，同时抹平贴图细节（免得瓦缝叠在后面的路和墙上），离开后 0.4 秒恢复；影子保留，不露出屋内结构，窗光同步变暗，透出的主角不受近景景深模糊。
- **验证**：`town_capture.gd --fade` 八处位置淡出到位，离开后材质和节点全部复原；`--walk` 20 条路线全部走通；`flora2d_capture.gd` PASS；白天、夜晚截图目检。
- **已知问题**：夜晚无路灯处主角仍偏暗；未在手机渲染器和低端显卡上测试。

## 2026-12-22 · 小镇预览：连续驳岸与草坪补景

- **原因**：驳岸用 4 米直段拼弯道，接缝错口、桥头露缝；草坪只有随机撒花，显得空旷。
- **涉及文件**：`Godot/tests/town/`（`town_banks.glb` 新增；`town.json`、`mask.png`、`town_kit.glb`、`town.gd`、`solid.gdshader`）、`Godot/tests/flora2d/`（新增芦苇、卷心菜、向日葵、野草、虞美人和三种草丛贴图；`flora2d_test.gd`）；仓库外 `art/hub-city/modular/`（`town_banks.py` 新增；`town_layout.py`、`town_kit.py`）、`art/hub-city/flora2d/`（`gen.py`、`pixelize.py`、`fix_import.py`）。
- **行为变化**：正式主城无变化。驳岸、水面遮罩、空气墙共用同一条岸线，石墙连续砌筑，只在桥头断开；新增河边土路、菜园、果树、后院、小花园、草垛、长椅和沿路沿岸野花；房屋由 66 栋变为 72 栋；遮挡镂空不再作用于河岸和离地 0.9 米以下的部分。改河道后须先跑 `town_layout.py` 再跑 `town_banks.py`。
- **验证**：`town_capture.gd --walk` 20 条路线全部走通（含新增土路）；白天、黄昏、夜晚截图 PASS。可走范围内最大空地半径由 10.9 米降到 1.4 米（脚本按布局计算，不含小草丛）。1080p、RTX 4080 SUPER：GPU 每帧白天 2.1～4.8 ms，夜晚 2.5～8.1 ms；夜晚最多约 323 万三角、4361 次绘制。
- **已知问题**：夜晚无路灯处偏暗；夜晚面数和绘制次数比上一版更高，低端显卡和手机未测；南侧部分街道仍会被前排房屋挡住，靠镂空显示主角。

## 2026-12-22 · 河湾小镇预览场景

- **原因**：主城要做成欧洲古典小镇，街道和房屋不能横平竖直；第一版单街加直河的布局仍像一条线，改为河湾老城加网状街道。
- **涉及文件**：`Godot/tests/town/`（新增：`town.tscn/.gd`、`town.json`、`mask.png`、`town_kit.glb`、`ground.gdshader`、`solid.gdshader`、`tex/`）、`Godot/tests/town_capture.gd`（新增）；`Godot/tests/flora2d/`（随机组树、新树干 / 叶团 / 柏树 / 灌木贴图、遮挡镂空）；生成脚本在仓库外 `art/hub-city/modular/`（`town_kit.py`、`town_layout.py`）。
- **行为变化**：正式主城无变化。预览场景可走范围约 156 × 92 米：66 栋房子（19 种房型节点 × 6 套配色）、13 条街、3 座桥、3 个广场和一处小天井；阔叶树和垂柳按种子随机组合；房屋和树挡住主角时，主角周围镂空。1 / 2 / 3 切换时段，Q / E 在地标间移动。
- **验证**：`town_capture.gd --walk` 13 条街全部走通（含三座桥）；三个时段截图 PASS。1080p、RTX 4080 SUPER（同时有其他显卡任务）：GPU 每帧白天约 3.0～5.5 ms，夜晚约 3.6～7.7 ms（夜晚路灯投影，最多约 260 万三角面、3500 次绘制）。未测手机和低端显卡。
- **已知问题**：未接入正式主城的交互和面板；祭坛、石碑、演武场只有位置没有模型；部分模型面朝向反了，暂用双面显示；66 栋里 37 栋是单层矮屋。

## 2026-12-21 · 2D 植物与喷泉水序列帧测试场景

- **原因**：3D 建模的花草树木观感差、面数高；按 HD-2D 常见做法改用 2D 面片，水流改用序列帧，先做小样看实机效果。
- **涉及文件**：`Godot/tests/flora2d/`（新增：`flora2d_test.tscn/.gd`、`flora_card.gdshader`、`water_fx.gdshader`、`set.glb`、`tex/`）、`Godot/tests/flora2d_capture.gd`（新增）；素材脚本在仓库外 `art/hub-city/flora2d/`（`gen.py`、`pixelize.py`、`water_frames.py`、`bake_tint.py`、`export_scene.py`、`fix_import.py`）。
- **行为变化**：正式主城无变化。测试场景继承 `hub_city.gd`，光照、镜头、主角与主城一致；含阔叶树、垂柳、薰衣草、绣球、雏菊和喷泉水柱 / 水花 / 涟漪（8 帧循环），32 纹素/米；植物按整纹素逐行摆动，花草按种类合批。1 / 2 / 3 切换时段，H 显示 / 隐藏 2D 层。
- **验证**：`flora2d_capture.gd` 三个时段均 PASS，按键切换、行走碰撞实测正常。耗时（`--bench`，1080p、RTX 4080 SUPER）：各场景 GPU 每帧 1.8～4.7 ms，三轮之间波动大于 2D / 3D 树的差别，不能判定谁更快；未测手机和低端显卡。
- **已知问题**：小样模型部分面朝向反了，测试场景暂时关闭背面剔除，正式入库前需统一；该目录会被未排除 `tests/*` 的导出预设打包。

## 2026-12-21 · 去掉石块、木板上的假直缝（仅 Blender 出图）

- **原因**：`ashlar`、`planks` 贴图自带砖缝和板缝，喷泉台面、路牌等单块构件直接铺用，表面出现多余直线；喷泉各层为十六边形，边缘过于平直。
- **涉及文件**：`art/hub-city/modular/plain_tex.py`（新增）、`tex/stone_plain*.png`、`tex/wood_plain*.png`（新增）、`houses_sample.py`、`town_props.py`（均在仓库外美术目录）；`out/plaza.png`、`props.png`、`close.png` 重出。
- **行为变化**：游戏无变化。单块石料、木料改用无缝贴图，缝只由几何体产生；喷泉和水井改为宽窄、高低略有差异的弧形石料；路牌改为边缘起伏的倒角木牌；每根木头取不同木纹。
- **验证**：两个脚本经 `run_blender.ps1` 运行并目检出图。`riverside.png`、`town.png`、`street.png` 等其余图和 `town_props.blend` 尚未重出，仍是旧贴图。

## 2026-12-21 · 河畔小镇部件与扩大布局预览（仅 Blender 出图）

- **原因**：小样 v2 的花草是低面球团，显粗糙；主城只有一个街区，需要喷泉、路灯、桥等部件，并评估扩大后的布局。
- **涉及文件**：`art/hub-city/modular/town_props.py`（新增）、`art/hub-city/modular/houses_sample.py`（均在仓库外美术目录）；`out/` 新增 `riverside.png`、`plaza.png`、`plants.png`、`props.png`、`town.png`、`props_stats.json`、`town_props.blend`。
- **行为变化**：游戏无变化。花箱、常春藤改为带中脉折痕的叶片和五瓣花；新增喷泉、单双臂木柱路灯、石拱桥、驳岸、码头、水井、市集摊位、货车、告示板、路牌、长椅、栏杆、挂牌、花坛、盆花、绣球、薰衣草、草丛、芦苇、睡莲、阔叶树、垂柳等；布局预览为约 132 米宽、临河街加北侧 4 米高台地，共 20 栋房子。
- **修复**：山墙灰泥为大三角面，整栋变形后盖住阁楼窗和斜撑，改为细分底面；`mathutils.noise` 每次启动 Blender 结果不同，改用固定公式 `drift()`，同一脚本可复现同一模型。
- **验证**：两个脚本经 `run_blender.ps1` 退出码均为 0，目检出图。待办：垂柳约 2.4 万、阔叶树约 0.7 万三角，植物入库前需改叶片面片或减面；未做 Godot 实机、碰撞和三时段光影检查。

## 2026-12-21 · 民居小样 v2：砖缝、塔楼嵌合、烟囱与接缝收口（仅 Blender 出图）

- **原因**：小样 v1 的凸石与贴图砖缝错位，塔楼直接插进主楼像穿模，烟囱是方盒子，屋面与墙的相交处没有收口。
- **涉及文件**：`art/hub-city/modular/houses_sample.py`（仓库外美术目录）；`out/` 新增 `detail_tower.png`、`detail_roof.png`。
- **行为变化**：游戏无变化。石墙改为逐块几何石，墙、转角、塔楼统一 0.4 米一皮并错缝；塔心放在主楼墙角，主楼落在塔内的几何用 `carve()` 切除，圈梁与主楼楼板同高；烟囱改为八角收分石砌加陶管；屋面天沟、烟囱和老虎窗根部、披屋靠墙处增加铅皮收口条，侧翼降低一皮使屋脊收在主屋檐或屋脊以下。
- **验证**：`run_blender.ps1` 退出码 0，目检街景、近景和两张接缝特写。待办：每栋约 1.6～2.2 万三角，入库前需减面；未做 Godot 实机、碰撞和三时段光影检查。

## 2026-12-21 · 主城半木民居模块化小样（仅 Blender 出图，未接入游戏）

- **原因**：现有 `kit.py` 建筑只有单个长方体墙芯加简单屋顶，观感像方盒子；验证能否用一套 3D 部件拼出结构相似、轮廓不同的欧式木屋。
- **涉及文件**：`art/hub-city/modular/houses_sample.py`（新增，位于仓库外的美术目录），输出在 `art/hub-city/modular/out/`。
- **行为变化**：游戏无变化。脚本按 2 米开间拼出 3 栋民居（山墙朝街加披屋、L 形加老虎窗、三层加矮翼和八角塔），拼好后整栋做连续变形（屋脊下垂、墙体微斜）；贴图复用 `hdtex/d80` 并按 P8/P9 色板重新着色。
- **验证**：`run_blender.ps1` 退出码 0，目检街景、近景、部件表三张图。待办：面数为每栋约 1.2～1.9 万三角，入库前需减面；未做 Godot 实机、碰撞和三时段光影检查。

## 2026-12-21 · 修复主城主角紧贴灯杆/墙柱时头脸穿模被遮挡

- **原因**：主城主角此前使用全向公告板（`BILLBOARD_ENABLED`）且 `hub_sprite_rim.gdshader` 沿全向镜头矩阵旋转；在 `24°` 俯角下角色绕脚底向画面深处（`-Z`）仰倒，身高 2 米的角色胸口后退约 `0.41m`、脸部后退约 `0.57m`、头顶后退约 `0.73m`，均大于主角胶囊碰撞半径 `0.35m`。因此主角紧贴路灯杆、石柱或墙面正前方时，虽然脚在前面，头和脸却穿进了身后垂直物件内部，导致灯杆劈脸、门柱断头。
- **涉及文件**：`Godot/hub_city.gd`、`Godot/shaders/hub_sprite_rim.gdshader`。
- **行为变化**：将主角精灵与 `hub_sprite_rim.gdshader` 统一改为 `BILLBOARD_FIXED_Y`（仅绕世界 Y 轴朝向镜头，身体始终垂直地面，与场景中火焰精灵一致），脚底到头顶 Z 深度一致，站在垂直物件前时不再后仰穿模，站在物件后时仍正确被遮挡。碰撞体审计确认 8 盏路灯及所有实体建筑/家具/树木均已带碰撞。
- **验证**：实拍对比紧贴 `lamp_c` 与 `gate_pillar_l/r` 正前方（`Forward+`）：修复前灯杆劈脸、门柱处主角肩膀以上消失；修复后角色完整位于灯杆与石柱前方。`tests/data_system_test.gd` `PASS`。

## 2026-12-21 · 主城主角改用平滑体积法线并收柔轮廓光（C 档）

- **原因**：PC（Forward+）与手机（Mobile）端主城主角此前使用 `pseudo_normal.py --sheet`（`bevel=5, lum_w=0.35, strength=4.5`）生成的法线表，五官/头发/描边的亮度突变产生大量高频噪点，斜射灯光下脸上出现灰紫脏斑；且轮廓光 `rim_strength`（黄昏 0.35 / 夜晚 0.30 / 白天 0.15）、`side = 0.25` 与 shader 默认 `rim_tint = 0.5` 偏强偏白，深色头发和衣服边缘泛出明显亮边。
- **涉及文件**：`art/hub-city/pseudo_normal.py`、`Godot/assets/hub_city/hero_sheet_n.png`、`Godot/assets/hub_city/hero_fidget_sheet_n.png`、`Godot/data/hub_city.json`、`Godot/data_registry.gd`、`Godot/hub_city.gd`。
- **行为变化**：
  - `pseudo_normal.py`：新增 `--volume` 模式（Chamfer 欧几里得距离场圆润胶囊 + 按行圆柱水平弧面 + 浮点盒子平滑），完全不读取亮度突变，消除脸部噪点脏斑的同时保留随灯光左右翻转的柔和体积明暗面。以 C 档（`cyl_w = 0.60, strength = 3.4, z_bias = 0.72`）重新生成 `hero_sheet_n.png`（224 格）和 `hero_fidget_sheet_n.png`（640 格）。
  - `data_registry.gd` 与 `hub_city.gd`：新增 `player_sprite.rim.tint`（校验 0..1，默认 0.5）并透传给 `hub_sprite_rim.gdshader` 的 `rim_tint`。
  - `hub_city.json`：`rim.side 0.25 → 0.15`、`rim.tint → 0.7`、`rim.strength 0.8 → 0.15`；各时段 `rim_strength` 改为 `night 0.12`、`dusk 0.15`、`day 0.08`。
- **验证**：`--import` 重新导入法线表；`tests/data_system_test.gd` `PASS`；使用正式资产实拍验收 `Mobile`（`night`，`rim=0.12, side=0.15, tint=0.7`）与 `Forward+`（`dusk`，`rim=0.15, side=0.15, tint=0.7`）路灯旁正面与侧脸，脸部脏斑与过强发白描边均已消除，明暗随灯光方向柔和过渡。

## 2026-12-21 · 暂停菜单与局内面板新增「返回主城 / 结束游戏」及放弃奖励确认

- **原因**：此前局内中途只能强制结束游戏回标题页，缺少「返回主城」入口，且未提醒玩家中途结束会失去本局获取的奖励。
- **涉及文件**：`Godot/run.gd`、`Godot/Main.gd`、`Godot/pc_hub_ui.gd`、`Godot/tests/hub_city_p6.gd`。
- **行为变化**：
  - `run.gd`：`quit_active_run(keep_rewards := true)` 与 `end_run(keep_rewards := true)` 增加可选参数；传 `false` 时只清崩溃恢复快照、不调用 `meta.settle()`（`ember_kept = 0`，余烬与战绩不增加）。死亡/通关结算和 PC 主动关窗默认行为不变。
  - `Main.gd`：暂停菜单新增「返回主城（按 T）」与「结束游戏（按 R）」两个按钮及常驻红字提醒「提示：中途结束无法保留本局获取的奖励」；点击或按快捷键先进入二次确认框，明确提示本局余烬、等级与道具将全部放弃；按 `J`/点击确认调用 `quit_active_run(false)` 后分别回到主城出发前位置或标题界面，按 `Esc`/点击取消或面板外退回暂停菜单。
  - `pc_hub_ui.gd`：局内模式右下角操作栏改为 4 个按钮（`J / 点击 确认`、`T 返回主城`、`R 结束游戏`、`ESC 返回战斗`），点击或按 `T`/`R` 统一走 `Main.gd` 的二次确认弹窗。
- **验证**：`tests/data_system_test.gd` `PASS`；`tests/migration_smoke.gd` `PASS`（22160 项门检测通过）；`tests/hub_city_p6.gd`（`--headless`）中新增的暂停取消保留进度、确认返回主城放弃奖励并复位、确认结束游戏放弃奖励并回标题等断言全部通过（既有 6 项 `focus_screen` 检查在 `--headless` 下因 1066×600 视口偏移 53px 失败，与本次改动无关）。待桌面端实机确认暂停菜单与局内四按钮排版。

## 2026-12-21 · 死亡/通关结算返回主城并恢复出发前位置

- **原因**：`run.gd` 的 `Mode.OVER` / `Mode.WIN` 结算确认后直接置为 `Mode.TITLE`（v1.34 引入主城前的旧流程），且 `Main.gd` 退出主城时直接销毁节点、重进时重建在默认出生点，未记录出发前的位置和朝向，导致玩家死亡返回后直接回到标题页。这不是存档逻辑问题，而是主城接入后结算流转未更新。
- **涉及文件**：`Godot/Main.gd`、`Godot/hub_city.gd`、`Godot/tests/hub_city_p6.gd`。
- **行为变化**：
  - `Main.gd`：新增 `_hub_return_valid` / `_hub_return_pos` / `_hub_return_facing` 状态；在从主城出发的三个入口（回廊之门 `_on_city_point`、`_on_hub_start_run`、`_on_hub_start_region`）销毁主城前记录主角坐标与朝向；新开局、切换存档槽位或删除当前槽位时清空记录。
  - `Main.gd`：在 `run.tick()` 前拦截 `Mode.OVER` / `Mode.WIN` 下的确认/重开输入（PC 按 `R`/`J`/`Space`/点击，移动端轻触），改为调用 `_return_to_city()` 返回主城并恢复出发前位置与朝向；结算面板提示文案同步改为「按 R / J 返回主城」/「轻触返回主城」。
  - `hub_city.gd`：新增 `restore_pose(pos, dir_name)`（直接放回位置/朝向并把镜头 snap 到目标，不做平滑滑移）与 `set_return_guard(seconds := 0.25)`（短暂屏蔽残留的交互/返回键，避免站在回廊之门时按 `J` 返回立刻再次开局）。
  - `run.gd` 的 `Mode.OVER`/`Mode.WIN -> Mode.TITLE` 纯逻辑行为保持不变，不影响不挂主城的独立测试。
- **验证**：`tests/data_system_test.gd` `PASS`；`tests/migration_smoke.gd` `PASS`（22160 项门检测通过）；`tests/hub_city_p6.gd`（`--headless`）中新增的死亡按 `J` 返回回廊之门、防穿透、镜头对齐及通关按 `R` 返回铁匠铺的断言全部通过（既有 6 项 `focus_screen` 检查在 `--headless` 下因 1066×600 视口偏移 53px 失败，与本次改动无关）。待桌面渲染器实机复测 `hub_city_p6.gd` 与 `armed_combat_scene.gd`。

## 2026-12-21 · 四种骷髅兵：8 向全动作序列帧（素材，尚未接入游戏）

- **内容**：剑盾、斧、矛、弓四种骷髅兵，各有待机、走路、攻击、受击和三种死亡（散架、掉头、炸碎），全部 8 向单独生成，不镜像。受击时头骨会弹离脖子再接回去。
- **做法**：沿用跳劈的视频抽帧流程。每格 96×96，待机、走路 8 帧，受击 6 帧，攻击 10 帧，死亡 12 帧；剑盾兵攻击沿用已定稿的 64×64 表。
- **正面和背面**：矛和弓朝镜头方向出手会缩短或被身体挡住，改为沿画面上下方向刺、射。
- **弓兵**：8 向都在第 7 格放箭，飞出去的箭不在图里，留给游戏的投射物；箭杆太细，像素化会丢，按坐标直接画在格子上。
- **斧兵**：视频里斧影太弱的朝向补画了弧光。
- **文件**：`art/skeleton-soldier/tools/soldier2d.py`（首帧、视频）、`soldier2d_pixel.py`（抽帧像素化）、`soldier2d_overview.py`（总览动图）、`soldier2d_look.py`、`soldier2d_sheet.py`、`soldier2d_review.py`（检查图）；成品 `art/skeleton-soldier/frames2d/<兵种>/<动作>.png`，帧号和时长在 `plan.json`，手工取帧在 `pick.json`。
- **验证**：四种兵全部动作的 8 向成品逐张看图；游戏代码和数据未改。
- **已知瑕疵**：炸碎动作有少量碎骨飞出格子，头骨完整；矛兵正面炸碎从站立直接跳到炸开。

## 2026-12-21 · 骷髅剑盾兵：8 向跳劈序列帧（素材，尚未接入游戏）

- **原因**：3D 模型挥剑偏软；视频抽帧的 2D 序列帧更接近手绘像素风，剑盾兵决定整体改用序列帧。
- **做法**：设定图加剑盾图 → 千问出 8 向首帧 → MiniMax H3 出攻击视频 → 每向抽 10 帧，锁 17 色像素化为 64×64。左右不镜像，每个朝向单独生成。
- **剑影**：抠图会删掉半透明的运动模糊，改用「背景减画面」找回来，分三档铁色垫在身体后面。右、右前、背三向的视频里剑影太弱，按剑尖轨迹补画弧光。
- **文件**：`art/skeleton-soldier/tools/attack2d.py`（首帧、视频）、`attack2d_pixel.py`（抽帧像素化）、`attack2d_gif.py`（预览）；成品 `art/skeleton-soldier/attack2d/attack_sheet.png`，选帧记录 `pick.json`。
- **验证**：8 向 80 帧逐格看图，没有画到格子外；游戏代码和数据未改。

## 2026-12-21 · 骷髅剑盾兵：动作改为每秒 12 格

- **原因**：连续播放的 3D 动作太顺滑，缺少 2D 序列帧的节奏，细小图案也会逐帧跳动。
- **做法**：`skeleton_squad.gd` 新增 `POSE_FPS := 12.0`（0 为连续播放），姿势和转身按格更新，移动仍是每秒 60 次。换动作或换攻击阶段时立刻换格；出手直接显示这一格结束时的姿势，剑落下和伤害判定同步。定格时不做动作间的混合过渡。
- **修正**：`battlefield.gd` 骷髅血条上移，不再压住放大后的头顶。
- **录像**：`art/skeleton-soldier/tools/record_pose_fps.gd` 录同一段战斗，对比视频 `art/skeleton-soldier/pose-fps-compare.mp4`。
- **验证**：两种播放方式下敌人的移动轨迹数值一致；`tests/skeleton_soldier_scene.gd` 新增换格速率、前摇和出手不延迟三项检查，与 `data_system_test.gd`、`migration_smoke.gd`、`armed_combat_scene.gd` 均通过。
- **性能**（桌面 Forward+，8 只）：`refresh` 脚本 0.105 → 0.051 ms，骷髅视口显卡耗时 0.055 → 0.049 ms；画面中每帧变化的像素减少约 39%。

## 2026-12-21 · 骷髅剑盾兵：按像素尺度重画图案和明暗

- **原因**：实机里身上的图案糊成灰黄一片，看不出美术风格。高模烘出的细纹比一个像素还小，像素化又取 16 个采样的平均值，肋骨亮条和缝隙混成了灰；普通光照还带来大量渐变色。
- **贴图**：新增 `art/skeleton-soldier/tools/paint.py`，按最终像素宽度画纯色块（眼窝、鼻孔、牙缝、肋骨条、肩甲亮边、绷带、腰带扣、盾沿铆钉、木板缝、剑刃和锈斑），取代烘焙固有色和法线；两者不再进游戏，删除三张 `*_baked_normal.png`。
- **模型**：四对细肋骨改为一个肋骨笼加贴图肋骨条，躯干拉长，四肢加粗，头抬高 20°，剑身加宽加厚、护手缩小；身体 1562 → 1234 三角面。修正盾牌朝向：此前骷髅面向镜头时露出的是盾背。
- **着色**：新增 `skeleton_flat.gdshader`（亮/中/暗三档硬切）和 `skeleton_ink.gdshader`（剑、盾的墨线外壳）；`skeleton_pixel.gdshader` 改取每块里出现最多的颜色。`skeleton_squad.gd` 去掉实时灯光，骷髅放大到 1.12 倍（约 36 像素高，主角约 28），像素密度仍与主角一致。
- **验证**：7 种状态 × 8 朝向逐格看图并对照设定图；`tests/skeleton_soldier_scene.gd`、`data_system_test.gd`、`migration_smoke.gd`、`armed_combat_scene.gd` 通过。
- **性能**（桌面 Forward+，8 只）：整帧 0.88 → 0.82 ms，`refresh` 脚本 0.104 → 0.104 ms，骷髅视口显卡耗时 0.065 → 0.055 ms。

## 2026-12-21 · 骷髅剑盾兵：低模 3D 实时像素化，跑通全流程

- **原因**：新小怪走「高模烘给低模、低模 3D 直接进游戏、实时像素化 64×64」的路线，不烘八向图集。
- **模型**：`Godot/assets/skeleton/skeleton_soldier.glb`。身体 1562、剑 112、盾 224 三角面，每段骨头刚性绑一根骨骼；剑、盾是挂在 handslot 上的独立网格。骨架和 7 段动作取自 KayKit Skeletons 1.0（CC0），改了腿长和躯干比例，死亡动作压缩了散落距离。源文件和重建脚本在 `art/skeleton-soldier/tools/build.sh`。
- **渲染**：新增 `skeleton_squad.gd`、`skeleton_pixel.gdshader`。所有骷髅共用一对视口，每只占一个 64×64 格，像素密度与主角一致；没有骷髅时视口停用。
- **玩法**：`run.gd` 在 `EnemyType` 末尾加 `SKELETON`，新增 `ai: soldier`：靠近停步 → 前摇锁向（扇形提示）→ 出手判定一次 → 收势；不造成接触伤害。参数在 `data/enemies.json` 的 `melee`、`weapons`、`death_time`，由 `DataRegistry` 解析并校验。盾牌暂无格挡效果。
- **未改**：没有加进 `spawn_pool`，正常游玩还遇不到。
- **验证**：`tests/data_system_test.gd`（新增挥砍阶段、命中一次、躲开不掉血的断言，怪物数 8→9）、`tests/migration_smoke.gd`、`tests/armed_combat_scene.gd`、新增 `tests/skeleton_soldier_scene.gd`（7 种状态 × 8 朝向都不出格）通过。
- **性能**（桌面 Forward+，关闭垂直同步）：0 只 / 1 只 / 8 只时整帧约 0.67 / 0.64 / 0.88 ms，`refresh` 脚本 0.023 / 0.040 / 0.104 ms，骷髅视口显卡耗时 8 只约 0.065 ms。

## 2026-12-21 · 骷髅兵小怪设定图（已通过）

- 原因：计划新增 3D 骷髅兵小怪，使用免费素材库动作，可更换武器。先出设定图，不改游戏工程。
- 仓库外工作区 `art/skeleton-soldier/`：`body-3view.png`（空手 A 字站姿三视图）、`weapons.png`（剑、圆盾、双手斧、长矛、短弓）、`armed-lineup.png`（四种持械效果）。`gen_concept.py` 用 Qwen-Image 2.1 出初稿；三视图选种子 202，再以它为参考图生图（种子 11）补上下颌骨和背面绷带；持械图同为图生图（种子 22）。全部候选在 `concept/`。
- 验证：逐张看图检查，三视图的肩甲、绷带、腰布左右一致。已知问题：侧视图略偏四分之三角度；持械图只作搭配示意，没有下颌骨和绷带，长矛兵多一块肩甲。未建模、未接入 Godot。

## 2026-12-21 · 铁卫套用同一套骨骼动作的小样

- 原因：验证不同体型、不同武器能否共用主角小样的动作数据，不改游戏工程。
- 仓库外工作区 `art/bone-test/`：新增 `guard.py`，用脚本绘制宽体型铁卫（头盔、肩甲、披风、长柄斧），`walk_pose` 与 `ATTACK` 的角度数据不改。`bone.py` 的 `render` 增加关节位置、两腿间距、武器距离三个参数，主角输出与改前逐字节一致。`guard_attack_heavy.gif` 只改每帧时长。
- 验证：铁卫 22 帧最低点都在地面行、不触边，逐帧放大检查。只有侧面朝左，未接入 Godot。

## 2026-12-21 · 48×64 像素骨骼动作复用小样

- 原因：验证一套骨骼动作能否给不同外观的角色套皮，不改游戏工程。
- 仓库外工作区 `art/bone-test/`：`bone.py` 把主角 `hero_sheet.png` 的一帧侧面站姿分成部件，用同一份角度数据输出走路 12 帧、攻击 10 帧，外观为主角和换色并去掉马尾、围巾的行尸。4 倍画布最近邻旋转，再按多数票缩回。眼睛、手、鞋、刀和刀光为脚本补画。
- 验证：22 个动作帧脚底行一致、不触边；逐帧放大检查。只有侧面朝左一个方向，未接入 Godot，未试体型不同的角色。

## 2026-12-21 · 移除 64px 测试 NPC 样片

- 原因：剑客、铁匠、商人三个测试 NPC 不再需要（此前已评定不达标，NPC 另行重做）。
- 仓库外工作区 `art/npc64/`（16 个文件，约 1.9 MB）整体移到系统回收站，游戏工程没有引用，运行时行为不变。下文 2026-12-18 的实验记录保留作历史。

## 2026-12-21 · 崩溃恢复快照异步写盘与性能调优

- 原因：实测原同步原子写盘（`tmp`+`flush`+`rename`）与冗余 `data.duplicate(true)` 在战斗中每秒心跳触发一次会产生 3.0～6.4 ms 的主线程单帧尖刺（占 60 FPS 单帧预算 18%～38%）。
- 涉及文件：`Godot/meta.gd`、`Godot/run.gd`、`Godot/Main.gd`。
- 行为变化：
  - `meta.gd`：新增 `static` 单写盘后台队列（`WorkerThreadPool` + `Mutex` 串行消费、同路径最新覆盖合并），异步写盘只把 `JSON.stringify` 与原子落盘移至后台（Web 单线程导出自动回退同步写入）；`save_crash_run()` 直接接管新字典去掉多余 `duplicate(true)`；`clear_crash_run()` 与 `_clear_memory()` 改用 `crash_run = {}` 替换引用避免与后台线程序列化竞态。同步写盘（`settle`、`buy`、`clear_crash_run`、主动退出）、读档与删档均先取消同路径待写快照并 `flush_writes()`，防止旧快照覆盖新状态。
  - `run.gd`：`CRASH_AUTOSAVE_INTERVAL` 由 `1.0s` 放宽至 `2.5s`；`save_crash_snapshot(mode_override := -1, sync := false)` 默认异步落盘。
  - `Main.gd`：移动端 `NOTIFICATION_APPLICATION_PAUSED` 改为同步落盘（`sync = true`），防止切后台立刻被系统回收导致快照未写完。
- 性能测量（Godot 4.8 headless，本机 Windows，单次触发主线程耗时）：
  - `Light(FL1, 7房, ~8.4KB)`：`2.997 ms → 0.196 ms`（-93.5%，占单帧 1.2%）。
  - `Heavy(FL6, 11房, ~21.0KB)`：`4.305 ms → 0.494 ms`（-88.5%，占单帧 3.0%）。
  - `Extreme(11房, ~38.1KB)`：`6.408 ms → 0.718 ms`（-88.8%，占单帧 4.3%）。
- 验证：`data_system_test.gd` `PASS`（含异步写盘与同步 `read_slot_summary`/`quit_active_run` 竞态校验）；`migration_smoke.gd` `PASS`（22160 项门检测通过）。

## 2026-12-21 · 局外存档与防崩溃断点续玩分离

- 原因：此前槽位存档中混入常驻 `player` 角色快照，且 `Main.gd` 在每次进入副本后把 `pending_restore_player` 置回 `true`，导致非正常退出/未结算后重开仍会继承上一局的等级、属性、道具与血脉，违背肉鸽“每次入局从 Lv.1 按局外属性全新生成”的规则；同时缺少完整的楼层/房间清理进度序列化，也无法区分“主动退出”与“异常崩溃”。
- 涉及文件：`Godot/meta.gd`、`Godot/dungeon.gd`、`Godot/run.gd`、`Godot/Main.gd`、`Godot/pc_hub_ui.gd`、`Godot/tests/data_system_test.gd`。
- 行为变化：
  - `meta.gd`：移除常驻 `player_data`（加载旧存档时忽略旧 `"player"` 字段），改为独立 `crash_run` 崩溃恢复快照；`save_meta()` 改为临时文件 + `rename` 原子写盘，避免写盘瞬间崩溃损坏存档。`read_slot_summary()` 改为返回局外摘要与崩溃恢复元数据（`has_crash_run`、`crash_floor`、`crash_level`、`crash_cleared`、`crash_total_rooms`）。
  - `dungeon.gd`：新增 `Obstacle`、`Egg`、`Room` 与 `Dungeon` 的完整 `to_save_dict()` / `from_save_dict()`，含 `theme_order`、`map_seed`、`depth`、`index`、`door_open`、`tiles`（base64）及各房间的 `visited`/`cleared`/`spawned`/`pickups`/`obstacles`/`decor`/`eggs`（含碎裂与碰撞开启状态）。
  - `run.gd`：
    - 日常开局彻底去掉跨局继承，`start()` 一律通过 `_new_fresh_player()` 从 Lv.1 起按当前局外节点（`G2` 坚盾）重新生成初始属性。
    - 新增 `to_crash_save_dict()`、`save_crash_snapshot()`、`has_recoverable_crash_run()`、`restore_from_crash_save()`、`quit_active_run()`、`abandon_crash_run()`，完整序列化并恢复 `mode`、`rng.state`/`rng.seed`、玩家全部战斗/状态字段、敌人 AI/血量/阶段字段、弹幕与剑气（含对敌人与卵的已命中对象索引）、当前挥砍 `swing`（含已命中对象索引）以及 `kills`/`combo`/`time`/`ember_gained`/`offers`/`event_index` 等。
    - 快照在开局、换房、清房、破卵、休整、开箱、拾取/购买、升级、奇遇开始/结算、血脉觉醒、下层、暂停、打开局内面板时立即落盘，并在战斗中每 1.0 秒节流自动心跳保存（后续优化为 2.5 秒异步写盘）。
    - `Mode.REWARD` 确认奖励时改为先清空 `offers` 并切回 `PLAY` 再调用 `apply_item()`，避免在保存快照瞬间崩溃后重复领取。
    - 死亡、通关、暂停「结束游戏」与主动退出（`quit_active_run()`）均清空 `crash_run` 并结算局外余烬与战绩；仅异常崩溃保留快照。
  - `Main.gd`：
    - 移除 `pending_restore_player`；主城所有入局入口一律调用 `run.start(...)` 从 Lv.1 开始。
    - `NOTIFICATION_WM_CLOSE_REQUEST`（PC 主动关窗）视为退出游戏，对局中调用 `run.quit_active_run()` 清空续玩快照并结算余烬；移动端 `NOTIFICATION_APPLICATION_PAUSED` 更新一次崩溃恢复快照以防系统杀后台。
    - `CONTINUE` 选中存在 `crash_run` 的槽位时弹出「检测到中断对局」二选一界面（继续对局 / 放弃并进主城）；选继续 100% 恢复崩溃前进度，选放弃结算已得余烬、清掉快照并正常进主城。
    - PC 与手机选档槽位 UI 平时只展示局外信息（余烬、最深层、登顶次数、斩杀数）；存在 `crash_run` 时高亮显示中断层数、等级与房间清理进度。
  - `pc_hub_ui.gd`：`_has_live_player()` 仅在局内（`in_run`）为真；修正局外基础属性面板误将 `M1`、`D2` 计入 Lv.1 初始攻速/距离的问题。
- 验证：
  - `E:\Godot\Godot_v4.8-stable_win64_console.exe --headless --path Godot --script res://tests/data_system_test.gd`：`PASS data_system_test: DataRegistry, items, enemies, moves, dungeon themes, Main scene, crash recovery`。
  - `E:\Godot\Godot_v4.8-stable_win64_console.exe --headless --path Godot --script res://tests/migration_smoke.gd`：`PASS`（22160 项门检测通过）。
- 待验证：PC 与手机实机人工测试「检测到中断对局」弹窗排版、真实强杀进程（Task Manager 结束进程）后重开恢复手感，以及 2.5 秒异步心跳在低端移动设备上的写入耗时。

## 2026-12-20 · 手机 / Web 回退光照同步

- 原因：Mobile 和 Compatibility 渲染没有体积雾，走 `lighting.presets.*.compat` 回退参数，这些参数在本轮调光时一直没同步。手机上白天和夜晚各有一大片硬白光束（回退光束透明度 0.2 / 0.18，叠加新加宽的光束），白天整屏发灰，夜晚还是偏蓝。
- 涉及文件：`Godot/data/hub_city.json`（`lighting.presets.{day,dusk,night}.compat`）。
- 行为变化：
  - 白天：`shaft_alpha 0.2 → 0.05`，`fog_energy 0.72 → 0.4`，`fog_density 0.002 → 0.001`，`grade [0.84, 1.12, 1.15] → [1.05, 1.12, 1.22]`。
  - 黄昏：`fog_density 0.0025 → 0.00125`，`grade` 亮度 `0.82 → 0.9`。
  - 夜晚：`background #1c1a30 → #1a1a22`，`fog_color #3a4a78 → #4a4e60`，`shaft_alpha 0.18 → 0.06`，`grade [0.9, 1.12, 1.15] → [1.1, 1.12, 1.0]`。
  - 轮廓光、法线、窗户熄灭、路灯投影、暗角 / 颗粒这些不走 `compat`，手机上本来就同步。
- 验证：`data_system_test` `PASS`；`hub_city_capture --rendering-method mobile` 三个时段均 `PASS`，GPU 平均 0.25–0.32 ms（本机）。左机位亮度均值（PC / 手机改前 / 手机改后）：白天 104.3 / 109.7 / 105.4，黄昏 48.2 / 40.6 / 43.0，夜晚 47.3 / 51.9 / 47.0。对比图 `art/hub-city/mobile_{day,dusk,night}.png`。Web 导出未实测（同一套 `compat` 参数）。

## 2026-12-20 · 黄昏、夜晚轮廓光减弱

- 原因：月光加到 1.4、路灯加到 2.0 且照射范围放大后，沿用默认 0.8 的轮廓光在夜晚变成头发、背、围巾的一圈白描边，黄昏头发也有明显金边。
- 涉及文件：`Godot/data/hub_city.json`（`lighting.presets.{dusk,night}.rim_strength`）。
- 行为变化：黄昏 `rim_strength 0.35`、夜晚 `0.3`（原先都用默认的 `player_sprite.rim.strength 0.8`）。白天保持 0.15。
- 验证：`data_system_test` `PASS`；`hub_rim_capture` 黄昏、夜晚 `PASS frames=100`。3 倍特写对比（关 / 0.8 / 新值）：`art/hub-city/rim_{dusk,night}_fix.png`，新值下只在头发、肩背边缘留淡亮边。

## 2026-12-20 · 白天关掉窗、灯笼的补光；黄昏路灯投影

- 原因：逐时段检查光源和自发光件是否一致。白天窗户、灯笼熄灭了，但对应的补光（`library_window_a/b`、`board_lantern`，按 `emit_scale 0.35` 缩放）还在给墙面打暖光。黄昏路灯亮着却不投影，灯光会穿过柱子、长椅和人物。夜晚没有发现问题；招牌 `sign_library` 是普通贴图，不是自发光。
- 涉及文件：`Godot/hub_city.gd`（`_build_lights`）、`Godot/data/hub_city.json`（`lighting.presets.dusk.lamp_shadows`、`lighting._doc`）。
- 行为变化：光源 id 含 `emit_off` 中某个名字时（`library_window_a` → `window`，`board_lantern` → `lantern`）不创建该光源。黄昏 `lamp_shadows false → true`。
- 验证：`data_system_test` `PASS`；`hub_city_capture` 白天、黄昏 `PASS`，GPU 平均：白天 2.77 ms，黄昏 3.02 → 3.87 ms（多了 8 盏路灯的阴影）。对比图 `art/hub-city/day_filloff.png`、`dusk_lampshadow.png`。

## 2026-12-20 · 白天窗户、灯笼熄灭并受阳光和阴影影响

- 原因：窗户、灯笼是 `_emit` 自发光材质，且一律不受光（unshaded）。白天仍显示点灯的暖黄贴图，也不会被屋檐、树影遮暗，和阳光、阴影的方向对不上。
- 涉及文件：`Godot/hub_city.gd`（自发光材质构建）、`Godot/data_registry.gd`、`Godot/data/hub_city.json`（`lighting.presets.day`）。
- 行为变化：新增时段参数 `emit_off`（熄灭的自发光贴图名列表）和 `emit_off_tint`（熄灭后贴图的压暗色）。列表里的件改为受光材质、关闭自发光；炉火、火盆等其余自发光件照旧。白天设 `emit_off ["window", "lantern"]`、`emit_off_tint #5a6070`。黄昏、夜晚不变。
- 验证：`data_system_test` `PASS`（exit 0）；`hub_city_capture` 白天、夜晚均 `PASS`（GPU 平均 2.57 / 3.69 ms）。目视：白天窗户变成深色玻璃，灯笼不亮，屋檐和树影能落在窗上；炉火仍发光。对比图 `art/hub-city/day4_{left,right}.png`。

## 2026-12-20 · 白天降曝光、减弱轮廓光

- 原因：去掉遮光板后白天整体过亮、刺眼；太阳从左后方打来，主角处于逆光，0.4 的轮廓光变成一圈白描边。
- 涉及文件：`Godot/data/hub_city.json`（`lighting.presets.day`）。
- 行为变化：`exposure 1.0 → 0.85`，太阳 `energy 3.2 → 2.6`，`rim_strength 0.4 → 0.15`。
- 验证：`data_system_test` `PASS`（exit 0）；`hub_city_capture --preset=day` `PASS`；`hub_rim_capture --preset=day` `PASS frames=100`。亮度均值 / p99 / 高于 235 占比：左 123.6 / 235 / 0.9% → 106.0 / 218 / 0.3%，右 113.3 / 237 / 1.1% → 95.7 / 223 / 0.6%。主角特写：轮廓光只在头发、肩膀留一道淡亮边。对比图 `art/hub-city/day3_{left,right}.png`、`day3_rim.png`。

## 2026-12-20 · 主城镜头感：更柔更强的暗角、边缘色散、胶片颗粒；黄昏环境光 1.1

- 原因：黄昏雾减半后偏暗；画面缺少镜头感。
- 涉及文件：`Godot/shaders/hub_tilt_shift.gdshader`、`Godot/data_registry.gd`、`Godot/data/hub_city.json`（`post`、`lighting.presets.dusk.ambient`）。
- 行为变化：
  - 后处理新增 `vignette_start`（暗角从哪开始，0 = 中心，1 = 四角，默认 0.23）、`chroma_px`（四角处红蓝通道错开的像素数，中心为 0；只在不做移轴模糊的像素上算，PC 上全屏生效）、`grain`（胶片颗粒，按 `lum*(1-lum)` 主要落在中间调，每帧变化）。暗角公式改为 `smoothstep(vignette_start, 1, d²)`。`DataRegistry` 校验取值范围。
  - `post`：`vignette 0.35 → 0.7`，`vignette_start 0.05`，`chroma_px 2.5`，`grain 0.04`。对三个时段都生效。
  - 黄昏环境光 `0.9 → 1.1`。
- 验证：`data_system_test` `PASS`（exit 0）；`hub_city_capture` 黄昏、白天、夜晚均 `PASS`（GPU 平均 3.56 / 2.51 / 3.47 ms）。黄昏左侧中心 / 四角亮度：66.2 / 28.7 → 69.3 / 22.5；右侧 62.6 / 31.9 → 65.6 / 24.3（中间提亮、四角压暗）。放大四角可见窗框红蓝色边和颗粒。对比图 `art/hub-city/dusk_lens_{left,right}.png`、`lens_day_night.png`。

## 2026-12-20 · 黄昏雾减半

- 原因：黄昏雾太浓，远处建筑发灰。太阳方向（`yaw 125`，影子朝右下，西落）保持不变。
- 涉及文件：`Godot/data/hub_city.json`（`lighting.presets.dusk`）。
- 行为变化：雾 `density 0.02 → 0.01`，雾中散射 `volumetric 4.0 → 2.0`。
- 验证：`data_system_test` `PASS`（exit 0）；`hub_city_capture --preset=dusk` `PASS`，GPU 平均 3.23 → 2.66 ms。亮度均值 / 标准差：左 76.0 / 35.2 → 54.2 / 40.0，右 77.8 / 39.5 → 56.7 / 43.5（雾光少了，整体变暗、对比变强）；无过曝。对比图 `art/hub-city/dusk_thin_{left,right}.png`。

## 2026-12-20 · 白天影子改回右上方，雾减半

- 原因：白天雾气太重；影子朝右上方（原太阳方向）更好看。
- 涉及文件：`Godot/data/hub_city.json`（`lighting.presets.day`）。
- 行为变化：太阳 `yaw 125 → 50`（遮光板仍不放），雾 `density 0.012 → 0.006`，雾中散射 `volumetric 1.6 → 0.8`。
- 验证：`data_system_test` `PASS`（exit 0）；`hub_city_capture --preset=day` `PASS`，GPU 平均 2.89 ms。亮度均值 / 标准差（对比度）：左 120.0 / 48.4 → 135.2 / 54.9，右 117.2 / 50.7 → 124.2 / 58.6；过曝 ≤ 0.4%。对比图 `art/hub-city/soft_day2_{left,right}.png`。

## 2026-12-20 · 白天去掉遮光板，主光改侧前方，柔光束

- 原因：白天同样开着 `volumetric_beams` 遮光板，后排建筑整片在阴影里，墙面没有被太阳照亮的面。
- 涉及文件：`Godot/data/hub_city.json`（`lighting.presets.day`）。
- 行为变化：太阳 `yaw 50 → 125`；`beam_occluder false`、`beam_groups [1, 2]`（5 道）、`shaft_width_scale 2.2`、`shaft_streak 0.15`、`shaft_alpha 0.12 → 0.06`。颜色不变。
- 验证：`data_system_test` `PASS`（exit 0）；`hub_city_capture --preset=day` `PASS`，`shafts=5`，GPU 平均 3.18 ms。亮度均值：左 114.5 → 123.5，中 113.0 → 125.8，右 106.6 → 120.6；过曝 ≤ 0.3%。对比图 `art/hub-city/soft_day_{left,right}.png`。

## 2026-12-20 · 夜晚去蓝、加回柔和光束

- 原因：夜晚整体偏蓝（月光、环境光、雾都是蓝色，饱和度又是 1.18，雾中散射还加到了 3.0）；去掉光束后少了氛围，参考图要的是宽、柔、淡的雾光，而不是之前那种窄、带条纹的硬光柱。
- 涉及文件：`Godot/hub_city.gd`（`_build_beams` / `_build_shaft_quads`）、`Godot/data_registry.gd`、`Godot/data/hub_city.json`（`lighting.presets.night`）。
- 行为变化：
  - 新增时段参数：`beam_occluder`（false = 不放遮光板，只留光束面片，不挡建筑自身光影）、`beam_groups`（只取部分组的落点）、`shaft_width_scale`（光束宽度倍数）、`shaft_streak`（0 = 平滑柔光，1 = 原条纹；平滑时边缘衰减更柔）。`DataRegistry` 校验取值范围和组索引。不设时保持原行为，黄昏、白天不变。
  - 夜晚：`volumetric_beams true` + `beam_occluder false` + `beam_groups [1, 2]`（5 道）+ `shaft_width_scale 2.2` + `shaft_streak 0.15` + `shaft_alpha 0.1 → 0.05`。
  - 夜晚颜色：月光 `#a8bff5 → #c2cbe0`，环境光 `#34406a → #353a50`，雾 `albedo #8796c8 → #9a9eb2`、`emission #0b1124 → #0d0f18`，雾中散射 `3.0 → 1.5`，调色饱和度 `1.18 → 1.0`。
- 验证：`data_system_test` `PASS`（exit 0）；`hub_city_capture --preset=night` `PASS`，`shafts=5`，GPU 平均 3.25 ms。全屏蓝减红均值：左 29.4 → -10.7，中 37.2 → -6.5（由明显偏蓝变为中性略暖）。亮度均值 / 接近全黑占比：左 50.8 / 27%，中 55.0 / 21%，右 48.6 / 33%。对比图 `art/hub-city/soft_night_{left,center}.png`。

## 2026-12-20 · 夜晚、黄昏主光改为侧前方，黄昏去掉遮光板

- 原因：主光从镜头一侧往画面里打，建筑影子大多落在建筑背后，镜头看不到；黄昏同样开着 `volumetric_beams` 遮光板，建筑自身的投影和亮面被它的阴影盖掉。
- 涉及文件：`Godot/data/hub_city.json`（`lighting.presets.night` / `dusk`）。
- 行为变化：
  - 夜晚：月光 `yaw 60 → 120`（光往右、朝镜头方向走，影子落在建筑和灯柱的右前方），`energy 1.0 → 1.4`，`volumetric 0.5 → 3.0`。
  - 黄昏：`volumetric_beams false`（去掉遮光板和光束面片），太阳 `yaw 70 → 125`，`volumetric 5.0 → 4.0`。
  - 白天不变（同样开着遮光板，后排建筑整片在阴影中，待定）。
  - Web（Compatibility）没有体积雾，两个时段在 Web 上都不会有光束。
- 验证：`data_system_test` `PASS`（exit 0）；`hub_city_capture` 夜晚、黄昏均 `PASS`，`shafts=0`。全屏亮度（均值 / 接近全黑占比）：夜晚左 38.7 / 41% → 46.1 / 25%，中 43.2 / 36% → 51.9 / 18%，右 41.0 / 40% → 49.4 / 25%；黄昏中 75.1 / 5% → 86.0 / 7%。过曝 ≤ 0.1%。GPU 夜晚 3.69 → 3.10 ms，黄昏 3.45 → 3.59 ms。目视：门柱、灯柱、长椅、树的影子落在镜头一侧的地面上。体积雾只表现为朝镜头方向的整体雾光，没有形成清晰的光束。对比图 `art/hub-city/side_{night,dusk}_{left,center}.png`、`day_occluder.png`。

## 2026-12-20 · 夜晚月光改为直接照射场景

- 原因：夜晚空中光束很硬，但地面没有对应光斑，房子没有月光投影，也没有朝月 / 背月的明暗。排查发现夜晚开着 `volumetric_beams`：11 米高的遮光板（只投影）盖住后排建筑整片区域和步行区大块区域，月光只从几个洞漏下。房子自身的投影和亮面全被这块板的阴影吞掉；同时月光已压到 0.6，漏下的光斑也很弱。
- 涉及文件：`Godot/data/hub_city.json`（`lighting.presets.night`）。
- 行为变化：夜晚 `volumetric_beams false`，去掉遮光板和 12 道光束面片，月光直接照射全场景；`key.energy 0.6 → 1.0`；`key.volumetric 2.0 → 0.5`，雾里只剩淡淡的月光散射。路灯设置不变（`lamp_scale 2.0`、`lamp_range_scale 1.4`）。黄昏、白天不变。
- 验证：`data_system_test` `PASS`（exit 0）；`hub_city_capture --preset=night` `PASS`，`shafts=0`。中屏 GPU 平均 4.09 → 3.69 ms。全屏亮度（均值 / 接近全黑占比）：左 45.2 / 33% → 38.7 / 41%，中 46.9 / 29% → 43.2 / 36%，右 35.1 / 49% → 41.0 / 40%。之前雾里的光束把整屏抬亮，所以左、中两个机位均值略降。目视确认：屋顶、树冠、门柱有月光亮面，灯柱、门柱、树在地面投出斜影。前后对比 `art/hub-city/moon_{left,center,right}.png`。

## 2026-12-20 · 加大主角伪法线、夜晚放大路灯光圈

- 原因：伪法线在游戏里效果偏弱；夜晚削弱月光后，步行区域偏暗。
- 涉及文件：`Godot/assets/hub_city/hero_sheet_n.png`、`hero_fidget_sheet_n.png`（重新生成）、`../art/hub-city/pseudo_normal.py`（新增 `strength` 参数）、`Godot/hub_city.gd`、`Godot/data_registry.gd`、`Godot/data/hub_city.json`。
- 行为变化：
  - 法线表改用倒角 5 纹素、倾斜强度 4.5 重新生成（原为 3 / 2.5）。
  - 新增 `lighting.presets.*.lamp_range_scale`，只作用于 `lamp_*` 路灯的照射半径，`DataRegistry` 校验 0.5～3。夜晚设 `1.4`（6.5 → 9.1 米），`lamp_scale` 维持 `2.0`。
- 验证与测量：
  - `data_system_test` `PASS`（exit 0），`hub_city_capture --preset=night` `PASS`。
  - 夜晚全屏亮度（0～255 均值 / 接近全黑像素占比）：调整前左 40.2 / 39%、中 40.3 / 37%、右 30.0 / 55%；`lamp_scale` 提到 2.8 几乎无改善（右 32.8 / 53%，已回退）；`lamp_range_scale 1.4` 后左 45.2 / 33%、中 46.9 / 29%、右 35.1 / 49%。过曝像素 ≤ 0.1%。
  - 夜晚中屏 GPU 平均 2.94 → 4.09 ms（光照半径变大，带阴影的路灯覆盖更多像素）。
  - 伪法线开关的亮度差（夜晚人物区域）：99 分位 19.4 → 27.0。
  - 夜晚总览图 `art/hub-city/night_overview.png`，对比动图 `art/hub-city/normal2_night.gif`。

## 2026-12-20 · 夜晚、黄昏增强路灯、削弱主光

- 原因：让灯笼成为主角的主要光源，突出伪法线和轮廓光的方向感。
- 涉及文件：`Godot/data/hub_city.json`（`lighting.presets`）。
- 行为变化：夜晚 `lamp_scale 1.25 → 2.0`、月光 `key.energy 1.1 → 0.6`；黄昏 `lamp_scale 0.8 → 1.4`、主光 `key.energy 2.1 → 1.4`。白天不变（`lamp_scale 0`，路灯不亮）。主角投影透明度按主光强度缩放，夜晚、黄昏的影子会淡一些。
- 验证：`data_system_test` `PASS`（exit 0）。`hub_rim_capture --toggle=normal_amount` 夜晚、黄昏均 `PASS frames=100`，输出 `art/hub-city/lamp_normal_{night,dusk}.gif`。伪法线开关的亮度差与调整前基本相同（夜晚平均 1.10 / 99 分位 19.4，黄昏 1.52 / 22.7）。

## 2026-12-20 · 主城主角接入自动伪法线表

- 原因：在轮廓光之外，给序列帧主角加上随灯光方向变化的明暗，且不手画法线、不改骨骼方案。
- 涉及文件：`Godot/assets/hub_city/hero_sheet_n.png`、`hero_fidget_sheet_n.png`（新，含 `.import`：无损、关闭法线压缩与 mipmap）、`Godot/shaders/hub_sprite_rim.gdshader`、`Godot/hub_city.gd`、`Godot/data_registry.gd`、`Godot/data/hub_city.json`、`Godot/tests/hub_rim_capture.gd`、`../art/hub-city/pseudo_normal.py`、`../art/hub-city/rim_gif.py`。
- 行为变化：
  - `pseudo_normal.py --sheet` 逐格生成法线表（布局与颜色表一致）：常规表 224 帧，长待机表 640 帧。
  - shader 新增 `normal_sheet` / `normal_amount`：只取 rg 重建 z，与导入压缩方式无关；公告板视空间即精灵平面，可直接当法线用。
  - `hub_city.json`：`player_sprite.normal_texture`、`fidgets.normal_texture`、`rim.normal_amount = 1.0`。`DataRegistry` 校验法线表存在且与颜色表同尺寸。换表时 `_sync_sheet()` 一并切换法线表，没有对应法线表时退回平面受光。
  - `hub_rim_capture.gd` 新增 `--toggle=<shader 参数>`，`rim_gif.py` 新增标签参数。
- 验证：
  - `--import` 成功；`data_system_test`：`PASS`（exit 0）。
  - `hub_rim_capture --toggle=normal_amount`：白天、黄昏、夜晚均 `PASS frames=100`，输出 `art/hub-city/normal_compare_{day,dusk,night}.gif`。
  - 人物区域亮度差（开减关，0～255）：平均约 1.3～1.6，99 分位约 20～22。效果偏弱，主要体现在轮廓边缘 3 纹素内。

## 2026-12-20 · 主角伪法线样张工具

- 原因：评估在不手画、不改骨骼方案的前提下，能否给序列帧主角自动生成法线图。
- 涉及文件：`../art/hub-city/pseudo_normal.py`（新），输出 `../art/hub-city/pseudo_normal/`。游戏代码与数据未改。
- 行为：取 `hero_sheet.png` 中 4 帧（正面待机、右行走、左后奔跑、右前待机）。高度由剪影倒角（3 纹素圆角）与亮度（权重 0.35）混合，梯度转为法线（y 向上）。生成「原图 / 法线 / 平面受光 / 伪法线受光」对比，灯绕人物转一圈，输出 GIF。
- 验证：脚本 exit 0，输出 `pseudo_normal_preview.gif`（576×782，36 帧，约 0.9MB）与静帧。目视确认受光一侧的头发、肩膀、裤腿边缘有明暗变化，背光一侧变暗。

## 2026-12-20 · 主城主角加剪影轮廓光

- 原因：主角是正对镜头的 `Sprite3D`，受光只能整体变亮变暗，侧光、背光时没有亮边，人物和场景不贴合。
- 涉及文件：`Godot/shaders/hub_sprite_rim.gdshader`（新）、`Godot/hub_city.gd`、`Godot/data_registry.gd`、`Godot/data/hub_city.json`、`Godot/tests/hub_rim_capture.gd`（新）、`../art/hub-city/rim_gif.py`（新）。
- 行为变化：
  - 主角 `Sprite3D` 改用 `material_override = hub_sprite_rim`：公告板与原来一致；片元向外找透明邻居得到剪影外法线，`light()` 中每盏灯点亮朝灯一侧的边，灯在人物背后时最亮。亮边走 `SPECULAR_LIGHT`，不乘固有色，所以深色衣服的边缘也能亮起来。不需要法线贴图。
  - `hub_city.json` 新增 `player_sprite.rim`（`width 1` / `strength 0.8` / `side 0.25`），`strength 0` 时回退原受光材质；`DataRegistry` 校验取值范围。
  - 换表（常规 ↔ 长待机）和换帧时，投影与轮廓光材质统一通过 `_sync_sheet()` 与 `_apply_frame()` 同步。
  - 修正 `player_sprite._doc` 中过时的「20 纹素/米」说明（实际 `pixel_size 0.03125` = 32 纹素/米）。
- 验证：
  - `tests/data_system_test.gd`：`PASS`（exit 0）。
  - `tests/hub_rim_capture.gd -- <dir> --preset=night`：`PASS frames=100`。Sprite3D 原材质与 `rim_strength 0` 的基线截图目视亮度一致。生成对比动图 `art/hub-city/rim_compare.gif`。
  - 白天、黄昏对比截图：黄昏暖色亮边效果最好；白天太阳强，0.8 时头发边缘接近过曝，新增 `lighting.presets.*.rim_strength` 按时段覆盖，白天设为 `0.4`，黄昏和夜晚沿用 `0.8`。复跑 `data_system_test` 与 `hub_rim_capture --preset=day` 均 `PASS`，生成 `rim_compare_day.gif` / `rim_compare_dusk.gif`。
  - 待验证：Web（Compatibility）渲染下的表现。

## 2026-12-21 · 魔族普攻改为重击四连 + 手机端购买改按「购买」键 + 构建 v1.75

- 魔族重击四连：
  - 新增 `Godot/data/demon_moves.json`：独立于基础三连的 4 段数据（重斩→横扫→突刺→坠月），`Godot/data_registry.gd` 新增 `demon_moves()` / `demon_move()` / `demon_move_index()` 读取并校验恰好 4 条；基础 `moves.json` 与凡刃/龙族三连不变。
  - 将已验收的 `Heavy_A`（23 帧/0.733s）、`Heavy_B`（16 帧/0.5s）、`Heavy_C`（22 帧/0.7s）、`Heavy_D`（57 帧/1.867s，含 C→D 0.23s 衔接过渡与落地刀不插地修正）合入 `Godot/assets/swordsman-armed-idle.glb`（原文件备份 `/tmp/swordsman-armed-idle_v174.glb`），现共 30 个动画。
  - `Godot/run.gd`：魔族普攻按 0..3 循环四连，伤害/冷却/命中窗口/范围/突进分别取自 `demon_moves.json`；魔族普攻全程不放剑气，第四段坠月命中窗口为 f29–f33；蓄力满仍只触发血怒。
  - `Godot/armed_motion.gd`：魔族攻击按 `HEAVY_ATTACKS` 播放 Heavy_A/B/C/D，并按当前招式时长逐帧踩点；凡刃/龙族维持 `Regular_A/B/C`。
  - `Godot/Main.gd`、`Godot/pc_hub_ui.gd`：战斗 HUD 与主城招式页在魔族时显示四连招式与说明。
  - `Godot/katana_rig.gd`：经典显示兜底补齐第四段刀光参数并对索引做钳制，避免切回经典显示时第四招越界。
- 手机端购买：
  - `Godot/run.gd::_update_pickups`：商品不再因轻触成交；必须靠近到 `SHOP_BUY_RADIUS`（46px）内并触发购买输入；金币不足只提示「金币不足」，不扣款；门/宝箱/休整点仍保留轻触交互。
  - `Godot/Main.gd`：靠近可购买商品时同步触屏按钮状态；按下已变形的攻击键只触发购买，不出刀、不触发确认；买完仍按住时等待松手后才能再次出刀。
  - `Godot/touch_controls.gd`：攻击盘在靠近商品时变形为「购买」按钮，显示价格或「金币不足」；离开范围恢复为「斩」。
  - `Godot/Main.gd::_draw_shop_hint`、`README.md`、`README.en.md`：更新手机端购买提示文案与操作说明。
- 回归测试：
  - `Godot/tests/data_system_test.gd`：新增魔族四连数据/时长/循环/无剑气断言，以及手机轻触不成交、靠近按购买成交、远离与金币不足不成交断言；PASS。
  - `Godot/tests/demon_heavy_shop_test.gd`：xvfb OpenGL 下验证魔族四连实际播放 Heavy_A→B→C→D→A、剪辑时长与数据一致、无剑气，以及手机购买按钮变形/按下购买/不出刀/按住锁/金币不足/远离；PASS。
  - `Godot/tests/migration_smoke.gd`：PASS（22160 door checks）；`Godot/tests/armed_combat_scene.gd`：xvfb OpenGL 两条 PASS。
- 构建 v1.75（Android versionCode 76 / versionName 1.75；Windows 1.75.0.0）：
  - `apk/冷刃回廊.apk`：79,640,162B，md5 `38a3e68b1cb916c458e76d390638c463`，aapt2 确认 versionCode 76 / versionName 1.75，已含 `assets/data/demon_moves.json` 与新主角 GLB 导入产物；已删除 `.idsig`。
  - `exe/冷刃回廊.exe`：156,249,544B，md5 `ea88f85cfa66e743d9acbe057484c69b`，文件/产品版本均为 1.75.0.0，已含 `demon_moves.json`。
  - v1.74 备份：`/tmp/冷刃回廊_v174.apk`、`/tmp/冷刃回廊_v174.exe`；未在安卓真机与 Windows 实机试玩。


## 2026-12-20 · 修复阵亡后重进副本继承上一局角色状态 + 构建 v1.74（未提交）

- 问题：3 槽位存档上线后，角色快照（等级/经验/道具/血脉/属性）会随槽位持久化；`Main.gd` 开局后把 `pending_restore_player` 保持为 `true`，之后每次从主城进副本都会 `restore_player_from_save()`；阵亡/通关/结束游戏时也只 `save_player_snapshot()` 而未清空，导致死后重进副本继承上一局角色。
- 修复：
  - `Godot/run.gd`：阵亡结算、最终层通关、暂停中“结束游戏”改为 `meta.clear_player_data()` 后再 `meta.settle(...)`，只保留余烬、局外成长与战绩，下次进副本从 Lv.1 / 无道具 / 未觉醒开始；正常下一层推进仍保存角色。
  - `Godot/run.gd::restore_player_from_save()`：若旧存档残留 `hp <= 0` 的阵亡快照，视为无效并清空，不再以满血复活旧角色。
  - `Godot/Main.gd`：切后台/关闭窗口仅在活跃对局模式（PLAY/PAUSE/BRANCH/REWARD/EVENT，或 META 且 `hub_in_run`）保存角色快照；进入 OVER/WIN 时将 `pending_restore_player` 置回 `false`，防止结算界面把阵亡角色重新写回存档。
- 回归测试（`Godot/tests/data_system_test.gd`）：新增死亡、通关、结束游戏后无角色快照且 `start(..., true)` 重建 Lv.1 角色；旧版 `hp=0` 阵亡快照不能被复活。
- 测试结果：`data_system_test.gd`、`armed_combat_scene.gd`、`migration_smoke.gd`（22160 door checks）全部 PASS。
- 构建 v1.74（Android versionCode 75 / versionName 1.74；Windows 1.74.0.0）：
  - `apk/冷刃回廊.apk`：79,586,667B，md5 `f91ff74b9d4ee75881f92e77d698a16a`，aapt2 确认 versionCode 75 / versionName 1.74。
  - `exe/冷刃回廊.exe`：156,205,400B，md5 `5291f88f19fe7a09aab0f49003cdc46a`，文件/产品版本均为 1.74.0.0。
  - v1.73 备份：`/tmp/冷刃回廊_v173.apk`、`/tmp/冷刃回廊_v173.exe`；未提交/推送。

## 2026-12-20 · 修复按住 Shift 奔跑时按 L 不触发闪避 + 构建 v1.73（未提交）

- 问题：Shift 与 L 都映射到同一个 `dash` 动作；按住 Shift 时 `dash` 已处于 pressed 状态，再按 L 时 `Input.is_action_just_pressed(&"dash")` 不会再次触发；反向按住 L 再按 Shift 同样失效。
- 修复（`Godot/Main.gd`）：
  - 新增 `_dash_shift_down`、`_dash_l_down` 两个物理键状态，在 `_physics_process` 中检测 `KEY_SHIFT` / `KEY_L` 的按下沿，任意一个新按下就把 `dash_pressed` 置为 `true`。
  - Shift / L 的动作绑定、长按 Shift 奔跑、闪避持续时间、无敌帧与冷却规则均保持不变。
- 回归测试（`Godot/tests/data_system_test.gd`）：使用 `Input.parse_input_event` 搭配真实 `physics_frame` 验证：按住 Shift 等冷却结束后按 L 触发闪避、按住 L 再按 Shift 也触发闪避；并在测试输入前调用 `fb.clear()` 清除前面材质命中测试遗留的 hit-stop。
- 测试结果：`data_system_test.gd`、`migration_smoke.gd`（22160 door checks）、`armed_combat_scene.gd` 全部 PASS。
- 构建 v1.73（Android versionCode 74 / versionName 1.73；Windows 1.73.0.0）：
  - `apk/冷刃回廊.apk`：79,586,667B，md5 `973ae85692930d0e23d54da02f17cc67`，aapt2 确认 versionCode 74 / versionName 1.73。
  - `exe/冷刃回廊.exe`：156,205,240B，md5 `b34ad105f4a6da8a26a14aa27ecdb26a`，文件/产品版本均为 1.73.0.0。
  - v1.72 备份：`/tmp/冷刃回廊_v172.apk`、`/tmp/冷刃回廊_v172.exe`；未提交/推送。

## 2026-12-20 · 合并 GitHub 最新代码（3 槽位存档 / 画面比例 / 主城抗锯齿 / 主角 8 向 stride-12）+ 构建 v1.72（未提交）

- 合并 `origin/master` 至 `dfb5ea0`（PR #4 `4ce50b2`、PR #5 `2d14bfe`）：本地未提交改动先 `git stash`，快进后 `stash pop`；冲突 2 处均已手动解决：
  - `CHANGELOG.md`：双方都在顶部新增记录，保留双方全部条目（远端 260 行在前，本地 v1.71 等记录接在其后）。
  - `Godot/pc_hub_ui.gd`：招式页冲突合并为本地三连招「血怒大劈」（`Data.move_index("wave")`）+ 远端 `_has_live_player()` 存档角色展示；保留「闪避: Shift / L」提示。
  - 自动合并保留：`Main.gd`（远端 3 槽位选档/画面比例/移动端槽位面板 + 本地 L 键闪避、键盘朝面向、白色受击闪烁）、`run.gd`（远端存档/读档 + 本地攻速时间轴修复/hit_flash）、`hub_city.gd`/`hub_city.json`/`data_registry.gd`（远端 8 向 stride-12 主角与 8 向长待机小动作、PC 抗锯齿）、`migrations` 等。
- 远端合并内容：3 槽位独立存档与 NEW GAME/CONTINUE 选档、PC 画面比例（自动/16:9/16:10）、PC 主城 MSAA 4× + TAA + 超采样、主城主角 8 方向 12 帧行走/奔跑与 8 向长待机小动作、斜向待机围巾翘起修复、3 个主城对比预览脚本。
- 测试：
  - PASS：`data_system_test.gd`、`migration_smoke.gd`（22160 door checks）、`armed_combat_scene.gd`（两条）、`hub_city_walk.gd`、`hub_city_p6.gd`。
  - FAIL（非合并导致）：`hub_city_mobile.gd -- --touch` 的 `start enters META` / `start enters the city`；在纯 `origin/master` 上同样复现，原因是远端新增 3 槽位选档后手机端「开始」先进入选档面板，而该旧测试未同步更新（仍直接期待进入主城）。
- 构建 v1.72（`export_presets.cfg` Android versionCode 72→73 / versionName 1.72；Windows 文件与产品版本 1.72.0.0）：
  - `apk/冷刃回廊.apk`：79,582,571B，md5 `e23694fcd3d05687dd6b50a3c2b36e0d`，aapt2 读到 versionCode 73 / versionName 1.72；`Main/Meta/PcHubUi/Run/HubCity` 的 gdc 与 v1.71 相比均已更新，主城新主角贴图已打入。
  - `exe/冷刃回廊.exe`：156,205,064B，md5 `a75299ed6b7d8cee64c92510372de37a`，文件/产品版本字符串均为 1.72.0.0。
  - v1.71 旧产物与合并前仓库备份：`/tmp/冷刃回廊_v171.apk`、`/tmp/冷刃回廊_v171.exe`、`/tmp/冷刃回廊-godot_before_pull_v171`；未提交/推送；未在安卓真机与 Windows 实机试玩。

## 2026-12-20 · 补齐主城主角 8 向长待机小动作并修复斜向待机围巾翘起

- 原因：
  1. 此前 `hero_fidget_sheet.png`（`hair` / `kick` / `stretch`）仅有 4 向，斜向站立时无法播放对应小动作。
  2. 斜向普通待机 `front_left_idle` 沿用了正面的 `[36, 38, 41, 44]`，但 `h3[36]` 处于围巾被风吹宽 `32 px` 的峰值帧，循环时围巾会突然翘起。
- 涉及文件：`Godot/assets/hub_city/hero_sheet.png`、`Godot/assets/hub_city/hero_fidget_sheet.png`、`Godot/data/hub_city.json`、`art/hub-city/sprite_pipeline/hero_oblique_fidget_90.json`、`hero_oblique_fidget_124.json`（原 4 向小动作表已备份至 `work_48x64/hero_fidget_sheet_4dir.png`）。
- 行为变化：
  - `hero_sheet.png`：将 `front_left_idle` 与 `back_left_idle` 换为最安静的 `[44, 47, 50, 53]`（围巾自然垂落无翘起）。
  - `hero_fidget_sheet.png`：通过 MiniMax H3 新增 6 段斜向长待机小动作视频（`front_left` / `back_left` × `idle_hair_long` 90f、`idle_kick_long` 90f、`idle_stretch_xl` 124f），镜像得到右斜向，锁定第 0 帧站姿 `(cx0, ground0)` 防止脚滑与浮空，扩展为 `24 行 × 32 列`（`1536×1536`，仍兼容 WebGL 2048 贴图限制）。
  - `hub_city.json`：`fidgets.dir_count` 设为 `8`，三套动作 `row_base` 改为 `0 / 8 / 16`。
  - `hub_city.gd`：移除 `_apply_frame()` 中残留的 `_fidget_dir(facing)` 4 向回落逻辑，改为直接使用当前 8 向 `facing` 索引 `hero_fidget_sheet.png`。
- 验证：
  - `Godot_v4.8-stable_win64_console.exe --headless --path Godot --import --quit` 重新导入 `hero_sheet.png` 与 `hero_fidget_sheet.png` 成功（exit 0）。
  - `tests/data_system_test.gd`：`PASS`（exit 0）。
  - 待验证：桌面实机 8 向长待机触发与斜向围巾呼吸待机观感。

## 2026-12-20 · 主城主角扩展为 8 方向（含待机 / 行走 / 奔跑）

- 原因：此前主城主角仅支持 4 个正交朝向（`front` / `back` / `left` / `right`），斜向移动时只有正交切换。
- 涉及文件：`Godot/assets/hub_city/hero_sheet.png`、`Godot/data/hub_city.json`、`Godot/data_registry.gd`、`Godot/hub_city.gd`、`art/hub-city/sprite_pipeline/hero_oblique.json`（及 `work/anchor`、`work/h3` 下新增 `front_left` / `back_left` 素材，原 4 向表备份至 `work_48x64/hero_sheet_4dir_12f.png`）。
- 行为变化：
  - 使用 Qwen-Image 2.1 + BiRefNet 生成 `front_left` / `back_left` 两个 45° 站姿锚点（seed `20261221`），再用 MiniMax H3 生成 6 段动作视频（`idle` / `walk` / `run`），并镜像出 `front_right` / `back_right`。
  - 精灵表扩展为 **`8 朝向 × stride=12`（`4608×192`）**，沿用原 3 锚点共用色板与单周期弧长均匀采样（`idle` 4 帧、`walk` / `run` 各 12 帧）：
    - `front_left_idle`: `[36, 38, 41, 44]`（`P=10`）；`front_left_walk`: `[15, 17, 19, 21, 23, 25, 26, 28, 31, 33, 35, 37]`（`P=24`）；`front_left_run`: `[11, 12, 14, 15, 16, 17, 19, 20, 21, 22, 23, 25]`（`P=15`）。
    - `back_left_idle`: `[36, 38, 41, 44]`（`P=10`）；`back_left_walk`: `[17, 19, 21, 23, 25, 26, 28, 30, 33, 35, 37, 38]`（`P=23`）；`back_left_run`: `[24, 26, 27, 28, 29, 30, 32, 33, 34, 36, 37, 38]`（`P=16`）。
  - `hub_city.json`：`columns` 新增 `front_left: 4`、`front_right: 5`、`back_left: 6`、`back_right: 7`（保留前 4 向列序号不变）。
  - `data_registry.gd`：加载 `columns` 中的全部扩展朝向键（仍校验包含基础 4 向）；`fidgets` 校验高度改为按 `dir_count`（默认 `4`）与主角总朝向数解耦。
  - `hub_city.gd`：`_update_facing()` 在配置含斜向键时按 45° 分 8 扇区切换朝向；斜向待机时不触发仅含 4 向的长待机小动作（`hair` / `kick` / `stretch`），避免角色突然转回 4 向、播完再弹回 8 向。
- 验证：
  - `Godot_v4.8-stable_win64_console.exe --headless --path Godot --import --quit` 重新导入 `hero_sheet.png` 成功（exit 0）。
  - `tests/data_system_test.gd`：`PASS`（exit 0；退出时仍报原有 `2 resources still in use`）。
  - 待验证：桌面实机 8 向移动与斜向转正交衔接手感。

## 2026-12-20 · 优化主城主角跑步与行走序列帧（单周期弧长 12 帧 + 重出正面跑步 + 保留走跑相位）

- 原因：检查发现原 `hero_sheet.png`（`stride=6`）的奔跑序列帧存在三个问题：
  1. `pixelize.py` 自动选周期给 `back_run`（`P=29`）和 `left_run`（`P=25`）选进了 2 个完整左右步循环（4 步），硬塞进 6 帧相当于每步仅 1.5 帧，导致 `left_run` 腾空帧跳高 3 纹素、相邻帧跨度极不均匀。
  2. 原 `front_run` 视频动作幅度弱、眼睛像素在 `7~18` 之间闪烁，且 `h3[24]` 与 `h3[25]` 几乎重复（IoU `0.994`）。
  3. 移速 `run_speed = 6.0` 与 `6 帧 @ 14 fps` 未对齐，且 `hub_city.gd` 切换 `walk` ↔ `run` 会硬重置到第 0 帧。
- 涉及文件：`Godot/assets/hub_city/hero_sheet.png`、`Godot/data/hub_city.json`、`Godot/hub_city.gd`、`art/hub-city/sprite_pipeline/hero_48x64.json`（及 `work/h3/front_run`，旧版已备份至 `work/h3/front_run_old` 与 `work_48x64/hero_sheet_old_6f.png`）。
- 行为变化：
  - 使用本地 ComfyUI 重出 `front_run`（seed `20261220`，强化抬膝摆臂与双眼清晰度，振幅 `amp` 由 `0.061~0.072` 提升至 `0.080~0.093`）。
  - 精灵表先试 `stride=8`，确认后进一步升级为 **`stride=12`（`2304×192`）**：`idle` 保持 4 帧，`walk` 与 `run` 统一改用**单周期（2 步）+ 按运动弧长均匀采样 12 帧**（其中 `left_run` 为 12/12 逐帧全取）：
    - `front_walk`: `[12, 14, 16, 17, 20, 21, 23, 25, 27, 29, 31, 33]`（`P=22`）；`back_walk`: `[11, 13, 14, 17, 19, 21, 23, 25, 26, 29, 31, 33]`（`P=24`）；`left_walk`: `[22, 25, 26, 28, 30, 32, 34, 37, 38, 40, 42, 44]`（`P=24`）。
    - `front_run`: `[31, 33, 34, 35, 36, 37, 38, 40, 41, 42, 44, 45]`（`P=15`）；`back_run`: `[32, 33, 34, 36, 37, 38, 39, 41, 42, 43, 44, 45]`（`P=14`）；`left_run`: `[17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28]`（`P=12`，相邻差 `11.63~15.36`，接缝 `13.08`）。
  - `hub_city.json`：`stride` 改为 `12`，`walk` 改为 `12 帧 @ 17 fps`、`run` 改为 `12 帧 @ 25 fps`，`run_speed` 由 `6.0` 微调至 `5.6` 以匹配步幅。
  - `hub_city.gd`：`_play()` 在 `walk` ↔ `run` 之间切换时保留归一化步态相位，不再硬跳回第 0 帧。
- 验证：
  - `Godot_v4.8-stable_win64_console.exe --headless --path Godot --import --quit` 重新导入 `hero_sheet.png` 成功（exit 0）。
  - `tests/data_system_test.gd`：`PASS`（exit 0；退出时仍报原有 `2 resources still in use`）。
  - 待验证：桌面实机跑动与 PC 主城 TAA 开关对比观感。

## 2026-12-20 · 道具预览脚本加「正式游戏模式」截图

- 原因：`hub_prop_preview.gd` 默认走项目设置的 viewport 模式（960×600 渲染再放大），只是单独运行场景时的样子；正式游戏 PC 主城是 canvas_items 模式，3D 按窗口像素渲染，旧截图会低估贴图细节。
- `Godot/tests/hub_prop_preview.gd`：新增 `--game=宽x高`，窗口设为该分辨率、`content_scale_mode = canvas_items`、逻辑尺寸按宽高比取 1067×600 或 960×600（同 `Main.gd`），3D 按窗口像素渲染；`PREVIEW` 行加打印截图尺寸和 `scaling_3d_scale`。不加参数时行为不变。
- 验证：小船（80 纹素/米）`--game=1920x1080`、`--game=2560x1440`、默认三次均 exit 0，截图 1920×1079 / 2560×1439 / 960×600（高度少 1 像素是窗口被屏幕高度限制）。
- 同日评估结论（未改项目文件）：PixelArtistry 仓库流程（VecShape→Direct3D-V3→UltraTex）、Qwen 多视角/顺序补画贴图、Pixal3D 完整高模（840 万面）烘法线和 AO，烘到同一 696 三角低模后游戏机位都不比原流程好；完整高模烘 AO 出黑色条纹。道具流程保持不变。

## 2026-12-19 · 图生 3D 加入 TRELLIS.2 路线，与 Pixal3D 用小船对比

- 原因：确认 ComfyUI 模板「Pixal3D & TRELLIS.2」两条路线哪条更适合当烘焙细节源。
- 下载 `trellis_2_int8_convrot.safetensors`（Comfy-Org/TRELLIS.2，5.25 GB）到 ComfyUI `models/diffusion_models/`。
- `art/hub-city/model3d/img2model.py`：新增 `--model pixal3d|trellis2`（切换模板节点 316），默认仍为 Pixal3D。
- 测试：同一参考图 `ref/boat_20261219/ComfyUI_00134_.png`、seed 42、6 万面、2048 贴图，摆正到 3.6 米；对比图 `out/cmp/boat_pixal3d_vs_trellis2.jpg`。
- 结论：继续用 Pixal3D。TRELLIS.2 船桨中段出现片状破面，铆钉、缆绳等几何细节更弱；外壳更光顺、贴图木板条略清楚。只测了一件一个 seed。
- 追加：本地 ComfyUI 从 0.41.0（`bdc63e72f`）升到 v0.49.3，回滚信息在 `G:\ComfyUI_ROB3901\_upgrade_backup`；下载 Direct3D-V3 1.1 int8 三级权重 + DINOv3 ViT-H。
- 新增 `art/hub-city/model3d/d3v3_refine.py`：Pixal3D 粗形 → Direct3D-V3 512/1024/1536 几何细化，正面图可选彩色参考图或 MoGe 法线图，`--save_stages` 另存各级。
- 小船实测（`out/cmp/boat_d3v3_stages.jpg`、`boat_d3v3_stages_zoom.jpg`）：彩色正面图明显好于 MoGe 法线图；1024 级木板缝、缆绳、铆钉最干净，1536 级多出表面颗粒（结果减到 50 万面，比较不完全公平）。三级采样耗时 11 s / 2 min 04 s / 4 min 37 s。
- `clean_glb.py` 新增 `CLEAN_ALSO=源=目标`：把同一摆正缩放变换（最小二乘求仿射，残差 1e-7 m）套到同坐标系的另一模型；`bake_onto.py` 新增 `BAKE_NORMAL_FROM`：法线从另一个高模烘，固有色仍取第一个。
- 烘焙实测（同一 696 三角低模、80 纹素/米、440 px）：Direct3D-V3 1024 的法线贴图木板缝更连贯、噪点少，但船舱内有几处射线打错的黄斑；游戏机位截图（`out/cmp/boat_bake_game_zoom.jpg`、法线贴图 `boat_bake_normal_maps.jpg`）两者几乎看不出差别。建议：小道具默认不加 Direct3D-V3（待定）。
- 决定（用户定）：删除 TRELLIS.2 权重，保留 Direct3D-V3 权重；小道具不加 Direct3D-V3，只在 Pixal3D 高模烘到低模后游戏内观感不佳时再用。`d3v3_refine.py` 默认改为彩色正面图、跑到 1024 级（`--max_res`）；`img2model.py` 帮助文字注明 TRELLIS.2 已删；skill `hd2d-3d-prop` 写入此规则和用法。
- AO 通道：`bake_onto.py` 新增 `BAKE_AO=1`（`BAKE_AO_DIST` 默认 0.4 m、`BAKE_AO_SAMPLES` 默认 128），从高模几何烘环境光遮蔽，经「glTF Material Output」节点组写进 glTF `occlusionTexture`，Godot 导入为 `ao_texture`（只压暗环境光）。`Godot/tests/hub_prop_preview.gd` 像素档缩图加入 AO 槽，并打印 `PREVIEW_MAT ao=... normal=...`。
- AO 小船实测（`out/cmp/boat_ao_presets.jpg`、`boat_ao_compat.jpg`，同一 696 三角低模）：Forward+ 下船身变暗超过 4 级灰度的像素 day 7.2% / dusk 0.8% / night 0%，肉眼几乎看不出（SSAO 已覆盖大部分）；Compatibility（Web）下 day 6.3% / dusk 7.2%，船舱内侧和座板边缘略有加深。烘焙多 2～4 秒、多一张贴图。
- 决定（用户定）：AO 默认开启——`bake_onto.py` 改为默认烘 AO（`BAKE_AO=0` 关闭）；skill `hd2d-3d-prop` 第 5 步写明 AO 输出与「只烘 AO、不烘光照」的理由，并把道具烘焙密度更正为 80 纹素/米。
- 清理：测试中间网格和渲染图（约 2.8 GB，含 ComfyUI output/input 里的 `hub_cmp_*`）已删（AO 测试的中间文件同样删除），只保留 9 张对比图在 `art/hub-city/model3d/out/cmp/`。

## 2026-12-19 · 主城环境贴图定为 80 纹素/米（高清重绘 + 三档密度实测，设计稿 v2.9）

- 原因：环境贴图整体改为高清，需要先测多高的纹素密度适合风格化画面。
- 新增 `art/hub-city/hdtex/`：`gen_hdtex.py`（本地图生图把 11 张主材质重绘成 1024 px，`raw/`）、`prep_hdtex.py`（按原像素贴图校正配色、做无缝、输出 40 / 80 / 160 纹素/米三档及法线贴图，`d40/ d80/ d160/`）。每张仍覆盖 3.2 米，模型 UV 不变。
- 新增 `Godot/tests/hub_hdtex_compare.gd`：PC 画质下同一机位依次换四档贴图截图，只在内存里换，不改项目文件。
- 验证：白天、黄昏、夜晚三次运行均 exit 0，输出 `HDTEX_COMPARE ... mats=10 size=(1920, 1200)`。
- 游戏贴图 `assets/hub_city/tex` 未替换。
- 结论：定为 80 纹素/米（每张 256 px 覆盖 3.2 米），道具烘焙入库同一密度，人物保留像素风；写入设计稿 v2.9（`art/hub-city/design-v1.html`，新增对比图 `p11-hdtex.jpg` 与路线 P11）。

## 2026-12-19 · 升级为 3 槽位独立存档（NEW GAME 真正从零开始）

- 原因：此前单存档模式下 `NEW GAME` 仍保留余烬/传承/战绩，无法真正从头开档，也无法同时保留多份进度。
- 涉及文件：`Godot/meta.gd`、`Godot/run.gd`、`Godot/Main.gd`、`Godot/pc_hub_ui.gd`、`Godot/tests/migration_smoke.gd`。
- 行为变化：
  - `meta.gd`：支持 3 个独立槽位（`user://coldsteel_slot_1.json` ~ `3.json`），每个槽位各自独立保存 `ember`、`levels`、`stats`、`player`（含背包）与 `updated_at`；旧版 `user://coldsteel_meta.json` 自动兼容为槽位 1 读取。新增 `slot_path()`、`read_slot_summary()`、`any_save_exists()`、`delete_slot()`、`set_slot()`、`reset_all()`。
  - `run.gd`：新增 `start_new_game_in_slot(slot_idx)`（彻底清零余烬、传承、战绩、角色属性与背包，从 Lv.1 / 3 HP 重新开始）与 `load_slot(slot_idx)`（完整恢复指定槽位）。
  - `Main.gd`：PC 与手机端点击 `NEW GAME` / `CONTINUE` 均弹出左侧 3 槽位选择面板（显示槽位等级、余烬、行囊数、最深层数与登顶次数）：
    - `NEW GAME` 默认选中首个空槽位；选中已有存档需二次点击/确认才会覆盖清空。
    - `CONTINUE` 按 `Meta.any_save_exists()` 动态亮起/置灰；仅允许进入已有存档槽位。
    - PC 选档界面按两次 `DEL` 可删除当前选中槽位。
  - `pc_hub_ui.gd`：典籍页脚存档路径改为显示当前槽位文件 `run.meta.current_path()`。
  - `tests/migration_smoke.gd`：同步适配「`NEW GAME` → 选档 → 进主城」流程，并在测试中关闭 `persist` 避免写入用户真实存档。
- 验证：
  - `Godot_v4.8-stable_win64_console.exe --headless --path Godot --quit` 正常退出（0）。
  - `tests/data_system_test.gd`：`PASS`。
  - `tests/migration_smoke.gd`：`PASS`（22160 door checks）。
  - 磁盘多槽位隔离测试：`PASS multislot_save_check`（槽位创建、读写隔离、覆盖彻底归零、删除清空与旧档兼容均通过，测试后已完整恢复原 `user://` 文件）。
  - 待验证：桌面与手机端实机操作 3 槽位界面排版及交互手感。

## 2026-12-19 · 接入简单版存档与 CONTINUE（完整角色数据 + 背包，不含楼层/房间）

- 原因：标题菜单 `CONTINUE` 此前写死置灰（`disabled := (i == 1)`）且没有局内角色存档，导致每次只能点 `NEW GAME`。
- 涉及文件：`Godot/meta.gd`、`Godot/run.gd`、`Godot/Main.gd`、`Godot/pc_hub_ui.gd`。
- 行为变化：
  - `meta.gd`：在 `user://coldsteel_meta.json` 中新增 `player` 字段（向后兼容旧存档），提供 `has_player_save()`、`has_save()`、`save_player_data()`、`clear_player_data()`。
  - `run.gd`：`Run.Player` 新增 `to_save_dict()` / `from_save_dict()` / `reset_transient_state()`，保存完整角色数据（`hp`/`max_hp`、等级/经验、金币、`next_move`、各项战斗属性、龙/魔血脉与气息值）和背包道具列表 `inventory`（校验道具下标范围），不保存楼层与房间。
    - `start(seed_value, start_theme := -1, restore_player := false)` 新增可选参数 `restore_player`（默认 `false` 保持既有调用与测试兼容）；恢复时若存档 `hp <= 0` 则回满至 `max_hp`。
    - 在开局、拾取道具、升级、事件结算、血脉觉醒、切换楼层、暂停、结算死亡/通关与结束对局时自动落盘角色快照（无每帧开销）。
  - `Main.gd`：PC 与手机端 `CONTINUE` 改为按 `run.meta.has_save()` 动态亮起/置灰；`NEW GAME` 调用 `reset_character_for_new_game()`（清空 `player` 快照但保留余烬/传承/战绩）并进主城；`CONTINUE` 调用 `restore_player_from_save()` 并在随后进地牢时沿用该角色与背包。关闭窗口/切后台（`NOTIFICATION_WM_CLOSE_REQUEST` / `NOTIFICATION_APPLICATION_PAUSED`）时补存一次快照。
  - `pc_hub_ui.gd`：新增 `_has_live_player()`（`in_run or run.meta.has_player_save()`），使在局外主城面板中也能直接查看已保存的等级、血量、属性、血脉气息、金币与背包道具；顶栏在局外同时显示金币时自动收紧间距，避免 `斩杀` 越出 `TOP_RIGHT_RECT`。
- 验证：
  - `Godot_v4.8-stable_win64_console.exe --headless --path Godot --quit` 正常退出（0）。
  - `tests/data_system_test.gd`：`PASS`。
  - `tests/migration_smoke.gd`：`PASS`（22160 door checks）。
  - 内存 JSON 往返测试脚本：`PASS player_save_continue_check`（覆盖空档判定、`apply_item` 自动存档、JSON 序列化/反序列化、`start(..., true/false)`、`hp <= 0` 钳位、`reset_character_for_new_game` 保留余烬）。
  - 待验证：桌面实机运行一局拾取道具后退出重启，确认标题 `CONTINUE` 亮起及主城顶栏/背包显示效果。

## 2026-12-19 · 设置新增画面比例选项（自动 / 16:9 / 16:10）

- 原因：PC 主流显示器为 16:9，此前逻辑画布写死 `960 × 600`（16:10），导致 16:9 下存在黑边且 PC 标题原图（2560 × 1440）左右被裁掉 128px。
- 涉及文件：`Godot/Main.gd`、`Godot/hub_city.gd`。
- 行为变化：
  - `Main.gd` 的 PC `OPTION` 菜单新增「画面比例 / ASPECT」项（位于显示模式下方），支持 **自动（跟随设备，默认） / 16:9 / 16:10**，并持久化到 `user://settings.cfg`；手机端选项索引同步顺延（`_apply_mobile_option`），底部操作提示改为相对「返回」行动态下移（修复新增一行后与 `返回` 文字在 `y=476` 重叠的问题）。
  - 16:9 模式下将 `content_scale_size` 设为 `1067 × 600`（16:10 保持 `960 × 600`），窗口模式下同步调整窗口宽度并居中；`Main` 节点水平居中偏移（`+53.5px`），保证现有 2D UI、按钮热区与战斗坐标无需改动。
  - PC 标题背景（`title_bg_empty_pc.png` / `title_char_orig_pc.png`）改用完整 `2560 × 1440` 区域按等比缩放渲染并左移 `128 * scale`：16:10 保持原裁剪效果，16:9 无黑边铺满全图且与 `BranchContacts` 严格对齐。
  - `hub_city.gd`：`_follow_goal`、`_screen_goal`、`_focus_goal` 改为读取实际视口尺寸（`focus_screen` 自动按 `(vp_w - 960) * 0.5` 右移），新增 `update_camera_aspect()` 并绑定 `size_changed` 动态重算 `aspect` 与 `_cam_limit`。
  - 无头模式（`headless`）下「自动」回退为 `16:10`，保证现有自动化测试行为不变。
- 验证：
  - `Godot_v4.8-stable_win64_console.exe --headless --path Godot --quit` 正常退出（0）。
  - `tests/data_system_test.gd`：`PASS`（退出码 0）。
  - 无头脚本实测 `_apply_pc_option(1, 1, true)` 在 `auto` → `16:9`（`1067×600`, `position.x = 53.5`）→ `16:10`（`960×600`, `position.x = 0.0`）→ `auto` 间切换正常（`PASS aspect_option_check`）。
  - 待验证：真机 16:9 桌面窗口 / 全屏观感与主城左右极限边界实拍。

## 2026-12-19 · PC 主城抗锯齿；建模路线定为「自建低模 + 法线烘焙」（设计稿 v2.8）

- PC 抗锯齿（只对 Forward+ 生效，手机和 Web 不变，方案待定）：
  - `hub_city.json` 新增 `render.pc`：`min_width` 1920、`msaa` 4、`taa`、`aniso`；`DataRegistry` 解析并校验（msaa 只能是 0/2/4/8，min_width 0～3840）。
  - `hub_city.gd`：进主城时开 MSAA 4× 和 TAA；3D 内部宽度不足 1920 时用 `scaling_3d_scale` 超采样（最多 2 倍）；像素贴图改为线性 + 各向异性过滤。离开主城时恢复原值。正式游戏里 PC 主城本来就按窗口像素渲染（Main 切到 canvas_items），超采样只在窗口较窄或单独运行时起作用。
  - 验证：`data_system_test` PASS；`hub_city_capture` 白天、黄昏、夜均 PASS，中屏 GPU 平均 2.64 / 3.61 / 3.86 ms（之前约 1.0～1.6 ms，RTX 4080 SUPER）。
  - 已知问题：TAA 让换帧的像素精灵（奔跑的主角、火苗、火星）有轻微拖影。
- 设计稿 `art/hub-city/design-v1.html` 更新到 v2.8，artifact 已同步：
  - 「建模工作流」改为全部素材自建低模 + 烘焙固有色和法线，建筑和大面积材质用可平铺贴图 / 装饰条贴图共用；新增「低模怎么来：四种方案实测」（体素减面、QuadriFlow、AutoRetopo、自建低模），配图 `p9-retopo.jpg`、`p9-boat-proxy.jpg`、`p9-boat-ingame.jpg`。
  - 光影一节加「抗锯齿（PC）」，路线加 P10，P9e 改为「素材入库：自建低模 + 法线烘焙」；待定事项加「环境贴图密度」和「手机抗锯齿」。
- 工作流另写成个人 skill `hd2d-3d-prop`（在 `~/.claude/skills/`，不在仓库里）。

## 2026-12-19 · 主城图生 3D 流程跑通：一键生成与「自建低模 + 烘焙高模纹理」（仅工具，未改游戏）

- 原因：图生 3D 出的高模面数太多，自动减面又容易破面，需要另一条稳定出完整低模的路子。
- `art/hub-city/model3d/` 新增：
  - `make_prop.py`：一条命令跑完整条流程。依次是参考图、Pixal3D（模板只减到 6 万面）、清理（体素重建、减面、烘固有色和法线，默认 60 纹素/米）、检查图。
  - `bake_onto.py`：把高模的固有色和法线烘到任意现成低模上，低模可以是程序搭的、手工拓扑的或其他工具生成的。
  - `lamp_lowpoly.py`：示例，用 7 个盒子（84 三角）搭的提灯低模，尺寸按高模分段量出。烘焙后木纹、石墩和玻璃都在。
  - `clean_glb.py` 新增 `CLEAN_SAVE_HI`（另存摆正、缩放后的高模）和 `CLEAN_RETOPO=quad`（QuadriFlow 四边面重拓扑，前面先清成严格流形）。
  - `gen_ref.py` 新增道具 `barrels`（木桶堆）。
- 实测：
  - QuadriFlow 在 600～800 个四边面时，船壳被压塌，提灯的吊杆也断了，比「体素重建 + 减面」差，所以不作默认。
  - 自建低模再烘焙的效果最稳。
  - 木桶堆用 `make_prop.py` 从头到尾跑通：共 460 秒，结果 2500 三角，贴图 248 × 248。
    - 主方向分析会把立着的桶摆成躺倒，所以新增 `--up base`（`CLEAN_UP=base`）：用凸包上面积最大的支撑面落地。
    - `make_prop.py` 新增 `--skip-gen`，可复用已生成的高模，只重跑清理。
  - 试用 AutoRetopo（github.com/visualbruno/AutoRetopo，装在不进仓库的 `model3d/_ext/`，独立虚拟环境）：
    - 小船 3000 面、默认参数：用时 5.7 秒，结果封闭；但船舷被啃出缺口，船舱被填平，最大偏差是对角线的 7.8%。
    - 提高体素精度后：船壳碎成丝状。
    - 结论：不适合图生 3D 的双层薄壳。另外它的许可证是 PolyForm Noncommercial，不进正式流程。
  - 小船改为「自建低模 + 烘焙」：新增 `model3d/boat_lowpoly.py`。
    - 按高模逐站量出船壳截面（13 站 × 6 个高度），放样成外壳、内壳和船舷，再加两块横座板；船壳平滑着色。
    - 结果 696 三角（原体素减面方案 3000），`bake_onto.py` 烘固有色和法线，贴图 1024²；木纹、铆钉、船桨和座板都在贴图里。
    - 输出 `out/boat60k/proxy/boat_proxy.glb`，对比图 `model3d/retopo_boat.jpg`。
  - 新增 `Godot/tests/hub_prop_preview.gd`：运行时载入任意 glb（不进 assets、不改 hub_city.json），摆进池塘水面，分别截「烘焙原贴图」和「缩到 20 纹素/米像素密度」两张图，用于评估道具在游戏机位下的效果。小船的截图见 `model3d/boat_ingame.jpg`。
  - 新增 `Godot/tests/hub_aa_compare.gd`：同一机位截四张图排查摩尔纹（现状、TAA + MSAA 4×、各向异性过滤、1920×1200 渲染加全部抗锯齿），对比图 `art/hub-city/aa/aa_compare.jpg`。
    - 结论：摩尔纹主要来自 960×600 低分辨率渲染且完全没开抗锯齿，窗格、铁栏杆、远处鹅卵石最明显；只改贴图过滤基本没用。

## 2026-12-19 · 主城设计稿 v2.7：运河小镇方案（P9）与本地图生 3D 实测（仅设计，未改游戏）

- 原因：把运河小镇概念图落成设计方案；评估本地 ComfyUI 的图生 3D 工作流能不能用来做主城道具。
- 设计稿 `art/hub-city/design-v1.html` 升到 v2.7，新增「欧式木构运河小镇（P9）」一节：
  - 半木结构的风格要点，以及建筑、门、祭坛、路灯、栏杆、前景、远景、植被的改法。
  - 前景运河的位置与尺寸、驳岸、栈道、小船和水面。栈桥定为纯装饰，不通往任何地方。
  - 新构件与道具清单、数据改动清单；路线新增 P9a～P9e。
  - 建模工作流：建筑和规则道具用程序化套件，不规则单件用图生 3D 再清理，远景用立面卡，人物仍是 2D 序列帧。
  - 本地图生 3D 的实测数据和结论。
  - 「需要你确认的事」更新为 8 项：新增门后远景、名称是否欧化；前景改河岸一项已确定，移除。
- 新增配图：`art/hub-city/p9-canal-compare.jpg`、`p9-canal-times.jpg`、`p9-model3d.jpg`。
- 新增工作区 `art/hub-city/model3d/`：
  - `gen_ref.py`：用 Qwen-Image 2.1 生成单件道具参考图。
  - `pixal3d_api.json` 和 `img2model.py`：提交 Pixal3D 图生 3D 并下载结果。API 版工作流从 ComfyUI 前端导出，因为 `comfy_gen.py` 转换这个模板时参数会错位。
  - `clean_glb.py`：Blender 清理。依次是摆正、扶直立柱、缩放、可选的体素重建、减面、重展 UV、按 20 纹素/米烘固有色、量化到 24 色。
  - `inspect_glb.py`、`clay_views.py`、`compose_fig.py`：生成检查图和配图。
- 实测：
  - 木柱提灯：生成 169 秒，原始网格 307 万面，模板减到 3994 三角。清理后 1500 三角、816 × 816 固有色加法线贴图，形体完整，可以用。
  - 小木船：模板减到 4000 面时船壳碎裂，不能用；改成模板保留 6 万面（308 秒），清理时先体素重建（0.03 米）再减到 3000 三角，形体完整。
  - 清理默认按 20 纹素/米烘焙，木纹会糊。新增 `CLEAN_TEXEL`、`CLEAN_MAXTEX`、`CLEAN_NORMAL` 三个开关：可以按更高密度烘固有色，并从高模烘法线贴图。颜色数填 0 则不量化。

## 2026-12-19 · 主城欧式木构运河小镇概念图（仅概念，未改游戏）

- 原因：评估主城整体改成欧式木构风格、前景改成运河后的效果。前景改运河对应 P8 待定事项「前景改河岸」。
- 范围：
  - 建筑全部改为半木结构，藏经阁用铜绿屋顶。
  - 回廊之门改为石拱门加半木门楼；祭坛的两个火盆上方加一座木柱小亭。
  - 路灯改为木柱提灯；铁艺栏杆改为木栏杆和矮石墙。
  - 前景石栏和草坡改为运河，带石砌驳岸、木栈道、木桩和小木船；中屏加一座木栈桥，从广场中轴通向镜头方向。
- 素材：工作区 `art/hub-city/canal/`。
  - `gen_canal.py`：Qwen-Image 2.1 参考图生图，以 P8 现状截图为底图。其中 `center2` 是中屏第二版提示词，补齐了四盏路灯、突出回廊之门。
  - `gen/`：三屏白天、中屏黄昏、中屏夜各 2 个 seed；中屏第二版白天 3 个 seed。
  - `compose_grid.py` 和两张对比图：`canal-compare.jpg` 是三屏白天的现状与概念对比，`canal-times.jpg` 是中屏三个时段的现状与概念对比。
- 验证：
  - 逐区域对照现状截图：广场范围、道具、路灯、长凳、告示板、池塘和人物的位置基本不变。
  - 中屏第一版白天的两张都漏了前排两盏路灯，已用第二版提示词重新生成。
  - 两侧屏原本能看到回廊之门的一角，概念图里被房子挡住；中屏的两根方石柱向内移到了台阶两侧。
  - `look_stats.py` 测中屏白天 / 黄昏 / 夜：平均亮度 .36 / .24 / .19，饱和度 .37 / .53 / .53，暗部冷色 21% / 38% / 73%。概念图暗部偏暖、偏艳，达不到 P8 的色彩线，只用来定建筑和氛围；落地时仍按 P8 参数打光。

## 2026-12-19 · 主城半木结构建筑概念图（仅概念，未改游戏）

- 原因：评估把主城建筑改成欧洲半木结构（木骨架外露、白灰泥墙、石板瓦）的效果，这是参考 HD-2D 截图里的同类建筑风格。
- 素材：工作区 `art/hub-city/timber/`。
  - `gen_timber.py`：用 Qwen-Image 2.1 参考图生图，以 P8 白天左屏、右屏的现状截图为底图，只换建筑外观。
  - `gen/`：左右屏各两个 seed 的生成结果。
  - `compose.py` 和对比图 `timber-compare.jpg`：上排现状，下排概念图，用的是 seed 20261219。
- 验证：
  - 逐区域对照现状截图：地面、道具、树、路灯、栏杆、告示板、池塘和人物的位置都没变。
  - 工坊门洞的红色炉光丢了，炉子和铁砧还在。
  - `look_stats.py`：有色像素从 50% / 56% 升到 71% / 74%。最大色相段从 41% / 22% 变为 45% / 42%，因为概念图打光偏暖，不代表落地后的颜色。

## 2026-12-19 · HD-2D 主城质感升级设计（P8 三时段，仅设计，未改游戏代码）

- 原因：主城和参考 HD-2D 截图比，质感差距主要不在模型精度。一是固有色几乎都落在暖棕一个色相段：28 张非自发光贴图里 17 张平均色相在 18°～41°，平均明度超过 0.5 的只有 4 张，灰泥墙是暗紫灰 `#5c5767`。二是地面整片铺鹅卵石，满屏高频噪点。三是体积雾和光束铺满全屏。三个时段的现状统计：白天发灰（有色像素 33%，参考图 60%）；黄昏单色（81% 落在 0°～30°，暗部冷色 3%）；夜死黑、暖光弱（5% 分位亮度 0，亮部暖色 22%）。
- 设计稿：工作区 `art/hub-city/design-v1.html` 更新到 v2.6，新增「质感升级（P8）」一节。内容包括：
  - 现状与定调对比图、色相构成条图、差距统计表、八条规则。
  - 材质色板：现状均色 → 目标均色，附法线强度和粗糙度。
  - 白天、黄昏、夜三个时段的光影参数表，附石板受光 / 背光的成像估算（按 Godot ACES 色调映射算）。固有色调亮后，主光要相应调低，白天从 3.2 降到 1.8。
  - 造型与地面规则：石板安静区、0.05 米倒角、打断长轮廓、去对称。
  - 时段切换方案：每次从回廊归来推进一个时段。
  - 后期与 LightmapGI 方案、验收指标表。
  - 路线新增 P8a～P8e，待定事项新增 4 条。
- 工具：新增工作区 `art/hub-city/look_stats.py`，统计平均亮度、5% / 95% 分位、饱和度、有色占比、色相段数、最大段占比、暗部冷色、亮部暖色，作为 P8 的验收脚本。
- 素材：工作区 `art/hub-city/p8/`，包括：
  - 三个时段 × 左中右三个机位的现状截图。
  - Qwen-Image 2.1 图生图定调图：v1 三张定光色；v2 只采用白天一张，作地面铺装示意。
  - 生成脚本。
  - 设计稿配图 `art/hub-city/p8-*.jpg`。
- 验证：
  - `hub_city_capture.gd --preset=day/dusk/night` 均 PASS，Forward+ 中屏 GPU 平均分别为 1.04 / 1.58 / 1.55 ms。
  - `look_stats.py` 统计：三张定调图全部落在验收范围内；现状中屏白天 2 项、黄昏 4 项、夜 2 项不达标。
  - 设计稿在浏览器的桌面和 375 px 手机宽度下打开，无脚本错误、无横向溢出，色相条图悬停提示正常。

## 2026-12-20 · 新增 L 键闪避 + 攻击期间受击改白色闪烁 + 普通受击同款淡白闪烁 + 构建 v1.71（未提交）

- 新增 L 键闪避（`Godot/Main.gd`）：
  - `dash` 动作绑定由 `[KEY_SHIFT]` 改为 `[KEY_SHIFT, KEY_L]`，L 与 Shift 都是闪避；长按 Shift 奔跑逻辑保留。
  - 主城招式页提示改为「闪避: Shift / L」（`Godot/pc_hub_ui.gd`），`README.md` / `README.en.md` 操作表同步更新。
  - `tests/data_system_test.gd` 新增断言：InputMap 的 `dash` 同时绑定 SHIFT 与 L；实机预览脚本用 `Input.parse_input_event` 模拟物理键 L，确认进入 `Dodge` 动画（`dash_time=0.16`）。
- 攻击动作期间受击不再播放受击动画，改为白色闪烁（`Godot/run.gd`、`Godot/armed_motion.gd`、`Godot/battlefield.gd`）：
  - `Player` 新增 `hit_flash`（`HIT_FLASH_DURATION=0.36`，每秒衰减 `1/0.36`）；`hurt_player()` 在 `swing.active` 时只置 `player.hit_flash = 1.0`，不置 `player.hurt`；非攻击且非蓄力时仍置 `player.hurt = 1.0`；`_enter_room()` 清 `hit_flash`。
  - `armed_motion.gd` 中 `attacking = swing.active and not defeated` 优先于 `hurt`（`hurt = player.hurt>0 and not attacking`），攻击动作期间不会切到 `Hurt` 剪辑，保持 Regular_A/B/C 或 Charged_Left/Right 继续播放。
  - `battlefield._player_tint()` 统一淡白闪烁：`Color(1,1,1,0.55).lerp(Color(2.4,2.4,2.4,1.0), abs(sin(flash * 20.0)))`（经 8 倍 → 2.4 倍 → 1.65 倍 → 2.4 倍几轮预览定稿）；攻击受击用 `hit_flash`，普通受击动画（`player.hurt > 0`）复用同一公式，原 `#ff7780` 红染已移除；原 Hurt 动画、0.85 秒受击无敌等规则不变。
  - `tests/armed_combat_scene.gd` 更新断言：攻击中受击后 `_clip == Regular_A`、`hurt <= 0`、`hit_flash > 0`、着色为白色系且非纯白；数帧后仍保持攻击姿态；非攻击受击仍进入 `Hurt` 且 `hit_flash <= 0`、同款白色系着色。全部 PASS：
    - `data_system_test.gd`、`migration_smoke.gd`（headless，22160 door checks）、`armed_combat_scene.gd`（xvfb OpenGL，两条）。
- 实机预览：`tmp_ual/攻击受击淡白闪烁与L键闪避_实机预览_v1.71.mp4`（4 段：普攻 A 受击闪白 / 满蓄居合斩受击闪白 / 非攻击受击保留 Hurt 并淡白闪烁 / 物理 L 键触发闪避；358 帧 60fps 循环 2 次）。
- 构建 v1.71（`export_presets.cfg` Android versionCode 71→72 / versionName 1.71；Windows 文件与产品版本 1.71.0.0）：
  - `apk/冷刃回廊.apk`：79,405,956B，md5 `94b35deb5849d8a22e9892bd4720b0aa`，aapt2 读到 versionCode 72 / versionName 1.71；`Main.gdc` / `run.gdc` / `battlefield.gdc` / `armed_motion.gdc` 校验和相对 v1.70 均已更新。
  - `exe/冷刃回廊.exe`：156,037,048B，md5 `e0efc38d8b418efbe8b836d9174dfd8a`，文件/产品版本字符串均为 1.71.0.0。
  - v1.70 旧产物备份在 `/tmp/冷刃回廊_v170.apk`、`/tmp/冷刃回廊_v170.exe`；未提交/推送；未在安卓真机与 Windows 实机试玩。

## 2026-12-20 · 刀光像素化 + 键盘攻击朝面向 + 攻速加成真正加速出招 + 构建 v1.70（未提交）

- 刀光像素化（`Godot/katana_rig.gd`）：
  - `draw_smear()` 由原来的 `draw_primitive` 贴平滑半透明弧光贴图改成按世界像素块（`SMEAR_PIXEL = 2.0`）密集光栅化的像素刀光：外缘亮月牙（径向 76%–94%，峰值约 85%）+ 内侧淡扫痕，同一格取最亮采样，透明度按 6 档 `[0.0, 0.12, 0.24, 0.40, 0.56, 0.72]` 量化。
  - 每列强制把峰值位置（径向 85%）落一格，并对斜向角碰的格补边相邻桥接格，保证细月牙连成像素台阶；A/B 两式为冷白，C 式为青绿，保留原有 `tint_override` 与经典 2D 兼容路径。
  - 改前/改后同帧对比：`tmp_ual/刀光像素化_改前改后对比.png`；实机预览：`tmp_ual/刀光像素化与键盘瞄准_实机预览_v1.70.mp4`。
- 键盘攻击/蓄力改为朝角色面向（`Godot/Main.gd`、`Godot/run.gd`）：
  - 新增 `_keyboard_attack_pressed()`：用 `Input.is_physical_key_pressed()` 识别实体键 `J / 空格 / K`，不影响触屏与测试里的合成动作。
  - 新增 `_keyboard_facing_dir(movement)`：正在按移动键（>0.2）取移动方向，冲刺中取 `dash_dir`，否则取 `player.move_dir`，兜底向右；`PLAY` 状态下检测到键盘攻击/蓄力时把 `aim_point` 设为 `player.pos + facing * 240`，随后触屏逻辑仍可覆盖；鼠标左键攻击继续跟随鼠标瞄准。
  - `run.gd` 在 `start_swing()`、`_start_dash()`、`_blink_strike()` 中同步写入 `player.move_dir`，保证“面前方向”与画面朝向一致（含龙族 D3、魔族闪现后）。
- 修复所有攻速来源实效不足（`Godot/run.gd`）：
  - 根因：`start_swing()` 只把攻速用于缩短 `player.cooldown`，而 `update_swing()` 中 `swing.elapsed += dt` 仍固定推进，动画/命中窗口/后摇/剑气释放不加速；出手又要求 `not swing.active and cooldown <= 0`，攻速一旦把冷却缩到短于动画时长就被动画卡死。迅捷之心 +12%、事件攻速、魔族攻速成长、血怒 +50% 全部受影响，表现为“所有攻速都没生效”。
  - 修复：`Swing` 新增 `speed`，`Run.attack_speed_factor()` 返回 `maxf(0.1, player.attack_speed * (1.5 if buff_time > 0 else 1.0))`；`start_swing()` 锁定该倍率到 `swing.speed` 并同时缩放冷却（保留魔族终结第三式 ×0.72）；`update_swing()` 改为 `swing.elapsed += dt * swing.speed`，整套出招时间轴同步加速。
  - 120Hz 实测三刀间隔（A/B/C，12 秒内出刀数）——改前：基础 0.500/0.625/1.408s（15 刀），+12% 与血怒 +50% 都只有 0.475/0.575/1.408s（15 刀）；改后：基础 0.500/0.625/1.408s（15），+12% 0.450/0.558/1.250s（17），血怒 +50% 0.333/0.417/0.942s（22），两者叠加 ×1.68 为 0.300/0.375/0.833s（24）。
- 测试：`data_system_test.gd` 新增攻速回归断言（迅捷之心叠层、血怒×道具因子 1.68、`swing.speed` 锁定、冷却与 `swing.elapsed` 同步按 1.68/1.12 加速）；`data_system_test.gd`、`migration_smoke.gd`（headless，22160 door checks）、`armed_combat_scene.gd`（xvfb OpenGL，两条）全部 PASS。
- 文档：`README.md` / `README.en.md` 更新操作说明——鼠标左键仍按鼠标瞄准，键盘 J / 空格攻击朝角色面向（按住移动键时取移动方向），并说明攻速加成同时加快出招动画与冷却。
- 构建 v1.70（`export_presets.cfg` Android versionCode 70→71 / versionName 1.70；Windows 文件与产品版本 1.70.0.0）：
  - `apk/冷刃回廊.apk`：79,401,860B，md5 `434d92cea59fb75bec87d3f489e830b6`，aapt2 读到 versionCode 71 / versionName 1.70；`Main.gdc` / `run.gdc` / `katana_rig.gdc` 校验和相对 v1.69 均已更新。
  - `exe/冷刃回廊.exe`：156,036,872B，md5 `d328b9d0c80e1ee69b70875c89f2fab2`，文件/产品版本字符串均为 1.70.0.0。
  - v1.69 旧产物备份在 `/tmp/冷刃回廊_v169.apk`、`/tmp/冷刃回廊_v169.exe`；未提交/推送；未在安卓真机与 Windows 实机试玩。

## 2026-12-20 · 缩短大劈收招 + 所有攻击/蓄力可被闪避取消 + 构建 v1.69（未提交）

- 普攻第三下「大劈 / 剑气」`Regular_C` 后摇缩短：
  - 用 `tmp_ual/shorten_combo_c.py`（Blender）重烘焙 `Godot/assets/swordsman-armed-idle.glb` 中的 `Regular_C`：f00–f25 原速保留（f00–f18 举刀、f19–f21 下劈命中、f22–f25 低伏收势定格），起身 f30–f60 每 2 帧取 1 帧接到新 f26–f41，总帧数 **61 → 42 帧**（动作时长 2.0333 → **1.4s**，剪辑长 1.3667s）；命中后收招从 1.33s 缩到 **0.67s**。备份旧资产在 `/tmp/swordsman-armed-idle.v168.glb`。
  - `data/moves.json` wave 式：`duration` 1.4、`cooldown` 2.05 → **1.45**（与另两式一样＝动作时长 + 约 0.05s 缓冲）、`contact_start` 0.3115 → **0.4524**（f19/42）、`contact_end` 0.3607 → **0.5238**（f22/42）、新增 `wave_release` **0.4286**（f18/42 下劈起始发剑气）；`data_registry.gd` 读取 `wave_release`（默认 0.30）。
  - `run.gd::update_swing()` 普攻剑气按 `move.wave_release` 触发；满蓄居合斩仍用旧 `WAVE_RELEASE_PROGRESS=0.30` 与 `CHARGED_SWING_DURATION=0.52` 节奏不变。
- 闪避取消（`run.gd`）：
  - 新增 `_cancel_attack_for_dodge()`，在 `_start_dash()` 开头调用：清 `player.charging / charge_time / charge_lunge`，并把 `swing.active/charged/fired/boost/hits/egg_hits` 全部清掉（未发出的剑气不再放、居合斩像素序列由 `_update_charge_slash` 的 `dash_time>0` 中断），记录 `player.dash_cancel`。
  - 删掉蓄力期间强制 `dash_pressed = false` 的限制（只保留 `attack = false`），蓄力未满 / 满蓄停留都能按闪避；闪避当帧不再触发新普攻（`attack and ... and player.dash_time <= 0.0`）。
  - 冲刺结束 `swing.active=false / charging=false` → 进入正常移动分支；`_on_dash_end()` 中龙族「御风」D3 在 `dash_cancel=true` 时不再自动甩剑气（普通闪避仍触发），避免取消后又被剑气锁住；魔族闪避的 blink/input_lock 行为未改。
- 测试：`tests/armed_combat_scene.gd` 更新 `_check_clip_timing` 帧数 `[14,17,42]`、剑气触发断言改用 `wave_release`；`_input_rules` 规则 3 逐招验证 A/B/C 闪避取消并随后移动（C 在 0.83s 收招中取消），规则 4 验证未满蓄力 / 满蓄停留 / 满蓄释放三种闪避取消（不出剑气、无残留蓄力、冲刺后移动），规则 5 验证龙族 D3 取消时不触发、普通闪避仍触发；`tests/data_system_test.gd` 剑气触发改按 `wave_release`、补 `dash_cancel` 抑制 D3 断言。全部 PASS：
  - `data_system_test.gd`、`migration_smoke.gd`（22160 door checks）、`hub_city_walk.gd`、`hub_city_p6.gd`、`hub_city_mobile.gd -- --touch`（均 headless）PASS。
  - `armed_combat_scene.gd`（xvfb OpenGL）两条 PASS（3-hit UAL2 Regular combo；dodge-cancels combo/charge/charged release then moves freely）。
- 实机预览：`tools/tmp_cancel_v14_test.gd` 在真实 `Main.tscn` 抓 6 段共 857 帧（60fps）：新三连收招后走位 / A、B、C 三招收招中闪避取消 / 蓄力中途取消 / 满蓄停留取消，合成为 `tmp_ual/收招缩短与闪避取消_实机预览_v1.69.mp4`；抽帧在 `tmp_ual/cancel_v14/`。
- 构建 v1.69（`export_presets.cfg` Android versionCode 69→70 / versionName 1.69；Windows 文件与产品版本 1.69.0.0）：
  - `apk/冷刃回廊.apk`：79,401,860B，aapt 读到 versionCode 70 / versionName 1.69，`assets/data/moves.json` 已是新参数（cd 1.45 / duration 1.4），不含 `tools/`。
  - `exe/冷刃回廊.exe`：156,034,680B，文件/产品版本 1.69.0.0，内嵌 pck 不含 `tests/`、`tools/`。
  - 未做：未提交/推送；未在安卓真机与 Windows 实机试玩。

## 2026-12-20 · 普攻接入 UAL2 修复版 Regular 三连 + 构建 v1.68（未提交）

- 主角模型 `Godot/assets/swordsman-armed-idle.glb` 合入从 Quaternius UAL2 `Sword_Regular` 重定向并修复右手持刀后的三段动作：`Regular_A`（斜撩，14 帧 / 0.4667s）、`Regular_B`（横抹，17 帧 / 0.5667s）、`Regular_C`（大劈 + 原速低伏定格 + 起身，61 帧 / 2.0333s）。Blender 合并脚本 `tmp_ual/merge_combo.py`，骨架/节点/挂点路径不变。旧动作剪辑仍保留在 glb 内但普攻不再引用。
- 普攻从 4 式（月斩/突刺/环斩/剑气）改为 3 段连招，`Godot/data/moves.json`、`data_registry.gd` 新增 `arc_offset` / `contact_end`：
  - `slash` 月斩 → `Regular_A`：伤害 16，cd 0.50，扇面 170° 偏移 −55°，reach 56，push 96，lunge 96，命中窗口 progress 0.50–0.7143（f07–f09）。
  - `sweep` 横抹（取代突刺）→ `Regular_B`：伤害 24，cd 0.62，扇面 170° 偏移 +35°，reach 58，push 110，lunge 96，命中窗口 0.4118–0.5588（f07–f09）。
  - `wave` 剑气（大劈取代环斩并吸收第四式剑气）→ `Regular_C`：伤害 32，cd 2.05，扇面 190° 偏移 −15°，reach 64，push 150，lunge 48，命中窗口 0.3115–0.3607（f19–f21）；`WAVE_RELEASE_PROGRESS=0.30`（f18 下劈起始）发剑气。C 段 lunge 由 96 降为 48，避免 2s 长招冲过身前目标。
- `Godot/run.gd`：新增 `CHARGED_SWING_DURATION=0.52`，`swing_progress()` 对 `swing.charged` 用独立时长，保留居合斩/蓄力判定节奏（满蓄 contact_end=0.9、arc_offset=0）；连段改为 3 式取模，`time - last_attack > 1.15` 重置。龙族删去“跳过第 2 式”逻辑：三刀全带剑气（move0 ×0.55/伤 ×0.50，move1 ×0.75/×0.60，wave 非魔族终结 ×1.0 与 D4 双流）；魔族第三式改 `swing.boost=true` 成范围更大更快的血怒大劈（不再发剑气），冷却 ×0.72、reach ×1.42。
- `Godot/armed_motion.gd`：`ATTACKS = [Regular_A, Regular_B, Regular_C]`；满蓄释放仍用 `Charged_Left/Right` 底层剪辑（被居合斩图集覆盖）；普攻按 `duration` 踩 30fps 帧播放；删除 `_align_attack_blade` 刀/手 IK 强制对齐，刀改走骨架烘焙动作；朝向在 0→0.16 转入 `swing.angle`、0.86→1.0 转回 heading。
- `Godot/katana_rig.gd` / `battlefield.gd`：刀光按三段动作重设 `STROKES=[(0.42,0.64),(0.36,0.54),(0.295,0.36)]`、`SWEEP_OFFSETS` 与逐招半径，固定右手方向不再按 side 镜像；第三式刀光偏青绿；删除突进/环斩专属刀光分支；满蓄释放时不再叠加通用刀光（由居合斩图集自带）。经典 2D 回退同步去掉环斩旋身分支。
- UI/文案：`Main.gd`、`pc_hub_ui.gd` 招式页改为 3 条新三连说明，剑气位按血脉显示「血怒大劈 / 龙吟剑气」；`touch.charge_unlocked` 改读 wave 招等级。
- 测试：更新 `data_system_test.gd`（moves=3、wave 索引 2、龙族剑气 0.75/1.0）、`migration_smoke.gd`（经典帧按新 duration、文案 Sweep）、`armed_combat_scene.gd`（3 招循环、`_check_clip_timing` 校验剪辑名/长度/duration/命中窗口、3 招 × 2 side × 8 朝向剪辑保持、去掉 blade IK 断言、敌人设 damage=0/contact=999/speed=0）。全部 PASS：
  - `data_system_test.gd`（headless）PASS。
  - `migration_smoke.gd`（headless）PASS（22160 door checks）。
  - `armed_combat_scene.gd`（xvfb OpenGL）两条 PASS（3-hit UAL2 Regular combo；charge/dodge/death/restart/demon blink/classic fallback）。
  - `hub_city_walk.gd`、`hub_city_p6.gd`（headless）PASS；`hub_city_mobile.gd -- --touch` PASS。
- 实机预览：真实 `Main.tscn` 连续按攻击 4.4s 抓 264 帧（60fps，A→B→C→A→B，命中 16/24/32 正常），`tmp_ual/三连_实机预览_v1.68.mp4`；抽帧 `tmp_ual/gameplay_combo_sheet.png`。
- 构建 v1.68（`export_presets.cfg` Android versionCode 68→69 / versionName 1.68；Windows 文件与产品版本 1.68.0.0）：
  - `apk/冷刃回廊.apk`：79,401,860B，aapt 读到 versionCode 69 / versionName 1.68（`--export-debug`，debug keystore 签名；release 签名缺 keystore），不含 `tools/`。
  - `exe/冷刃回廊.exe`：156,037,720B，文件/产品版本 1.68.0.0，内嵌 pck 不含 `tests/`、`tools/`。
  - 未做：未提交/推送；未在安卓真机与 Windows 实机试玩。

## 2026-12-20 · 居合斩 v11 接入游戏 + 构建 v1.67（未提交）

- 蓄力与释放剑气改用居合斩 v11 像素序列（来源：Blender 居合斩 v8，70 帧 2.3s，经 `tools/tmp_iai_pixel_capture.gd` 的游戏同款像素化管线按 8 朝向抓帧）：
  - `Godot/assets/swordsman-charge-breath.png`（800×1920，8 朝向 × 30 帧，每格 80×80）：v8 f00~f20「起势 → 沉身 → 入居合架势」均匀重采样拉长到 30 帧（1.0s @30fps＝`Run.CHARGE_TIME`）。排帧 `row = dir*3 + frame//10, col = frame%10`。
  - `Godot/assets/swordsman-charge-slash.png`（800×3200，8 朝向 × 49 帧）：v8 f21~f69「拔刀斩 → 收刀蓄势 → 横劈 → 残心 → 举刀过顶 → 收招纳刀」，30fps 播 1.633s。排帧 `row = dir*5 + frame//10, col = frame%10`。两张图集按目录朝向 d0 朝右、d2 朝下、d4 朝左、d6 朝上，与 `_facing_row()` 行序一致。
- `Godot/battlefield.gd`：
  - 蓄力：`_charge_breath_frame()` 0~1.0s 线性走 0→29 帧（30fps），满蓄后停在最后一帧居合架势（不再有旧的 45~95 尾段循环）；蓄力条仍为原有 `_draw_charge_bar`。蓄力贴图改画在判定圆心 `pos`（新序列帧里没有预置前踏；`run.gd` 的 `charge_lunge_offset` 判定前移逻辑保持不变）。
  - 释放：新增 `_update_charge_slash(dt)`（在 `refresh` 里、`_refresh_armed_motion` 之前调用）。满蓄剑气起手时开始计时并锁定朝向行；剑气判定（`swing`，0.52s）结束后动画继续按 30fps 播完 49 帧，玩家移动 / 冲刺 / 再出招 / 蓄力 / 受击 / 死亡时中断收尾。`_show_charge_slash()` / `_charge_slash_frame()` / `_draw_charge_slash()` 改读新状态。
- `Godot/tests/armed_combat_scene.gd`：更新 `_charge()` 断言——满蓄落到最后一帧并保持；松手首 tick 从第 0 帧起播且朝向行正确；判定结束后动画继续推进、1.633s 后结束；超时自动释放同样播动画且移动会打断。
- 验证：
  - `tests/armed_combat_scene.gd` 全 PASS（10948 blade samples，grip 0.0000px / tip 0.0001px）；`tests/migration_smoke.gd` PASS。
  - 实机抓帧 210 帧（`tools/tmp_charge_v12_test.gd`，真实游戏里按住蓄力 1.35s 再松手 2.15s，60fps 采样）：蓄力段 3D 像素起势→架势与蓄力条 0→满脉冲正常，松手后居合斩 49 帧连播至收招再回常驻像素视图，未见错位/旧图残留。预览：`居合斩v11_实机预览_v1.67.mp4`。
- 构建 v1.67（版本号 1.66 → 1.67，`export_presets.cfg` Android versionCode 67→68 / Windows 文件与产品版本 1.67.0.0 同步）：
  - `apk/冷刃回廊.apk`：79,369,092B，versionCode 68 / versionName 1.67，1367 个条目，不含 `tools/`；内置两张新图集 ctex 与本地重导入产物 md5 一致。
  - `exe/冷刃回廊.exe`：156,006,056B，文件版本 1.67.0.0，内嵌 pck 含两张新图集 ctex，不含 `tests/`、`tools/`。
  - 未做：未提交/推送；未在安卓真机与 Windows 实机试玩。

## 2026-12-19 · 释放剑气取消前踏步（原地弓步，未构建、未提交）

- `Godot/run.gd::update_swing()`：满蓄放出的剑气（`swing.move == 3 and swing.charged`，同款拔刀斩动作的龙族闪避甩剑气也算）不再执行 `moves.json` move3 的 `lunge = 70` 前滑步（原先在进度 0~0.55 内按 sin 曲线往前滑约 12.7px）；人留在蓄满前踏后的位置原地弓步出手，其余招式的 lunge 不变。
- `Godot/tests/armed_combat_scene.gd::_charge()`：新增断言「松手后 25 tick 位置仍等于 `stand_from + lunge`」，防止释放剑气再次滑步。实测全 PASS（grip 0.0000px / tip 0.0001px，cutting edge 1.0000）。
- 实机抓帧预览：`释放剑气原地弓步_实机预览.mp4`（0.5×，青线＝松手时站位）、`释放剑气原地弓步_20帧拆解.png`（青线同上）。

## 2026-12-19 · 构建 v1.66（合并后的 HD-2D 主城 + LOD15k 30Hz 主角 + 拔刀斩，未提交）

- 版本号 1.65 → 1.66（versionCode 66 → 67，`export_presets.cfg` 的 Android 与 Windows 预设同步）。
- 构建内容＝`origin/master`（27f8c28，HD-2D 主城/手机端/标题界面/固定区域顺序）＋本地未提交改动（LOD15k 30Hz 主角 glb、`battlefield.gd` 20 帧拔刀斩、`swordsman-charge-slash.png`、`tools/`）。
- 构建产物：
  - `apk/冷刃回廊.apk`：79,410,052B，versionCode 67 / versionName 1.66；1367 个条目，含 `hub_city/tex` 37 张、主城 glb 等；`swordsman-armed-idle.glb-…scn` = 756,696B（md5 `8750fac6…`）；不含 `tools/`。
  - `exe/冷刃回廊.exe`：156,046,680B，文件版本 1.66.0.0；内嵌 pck 同为新 scn 756,696B，含 `hub_city`/`title_bg_pc` 等新资源，不含 `tools/blender`、`protagonist_source`。

## 2026-12-19 · 合并 GitHub 最新 master（27f8c28，HD-2D 主城）


- `git fetch origin` 后 `merge --ff-only origin/master`：`2ff26c7` → `27f8c28`（HD-2D 主城、手机端触控/返回键、新标题界面、固定区域顺序等，140 个文件）。本地未提交改动先 `git stash` 再 `stash pop`。
- 冲突 2 个（均已手动解决）：
  - `CHANGELOG.md`：双方都在顶部新增记录 → 保留双方全部条目（远端 260 行记录在前，本地 v1.64/v1.65 记录在后）。
  - `Godot/assets/swordsman-armed-idle.glb`：远端把 120k 高模换成了 15k LOD 包内自带的 4,330,508B glb（24fps 采样丢失 30Hz 键）；本地保留由源 `.blend` 重导的 30Hz 版 4,748,796B（同一 LOD15k 网格/骨骼/贴图/23 个动作名，动作键数 31/25/16/73 完整），语义上等同远端意图且动作保真。
- 其余本地改动（`Godot/battlefield.gd`、`Godot/export_presets.cfg`、`Godot/tools/` 拔刀斩烘焙脚本与 `protagonist_source/`、`swordsman-charge-slash.png` 图集）与远端改动文件无重叠，自动保留；未提交。
- 验证：`--import` 导入主城新资产；`tests/data_system_test.gd`、`tests/armed_combat_scene.gd`（全 PASS，grip 0.0000px / tip 0.0001px）、`tests/migration_smoke.gd`（22160 次房门检查 PASS）、`tests/hub_city_walk.gd`、`tests/hub_city_p6.gd`、`tests/hub_city_mobile.gd -- --touch` 全 PASS。

## 2026-12-19 · HD-2D 主城手机端（P7 手机部分）

- 入口：手机标题「开始」改为进入 3D 主城（与 PC 一致），从回廊之门开局；原手机局外界面 `_draw_meta` 只在不进城时使用。
- 触屏：`touch_controls.gd` 新增 `city_mode`——左摇杆行走，推到外圈（≥ 0.9）奔跑并显示「奔跑」；靠近交互点时右下出现写着地点名的交互键；交互键上方左右键按 `interact.order` 快速移动；右上「返」回标题。页签面板打开时切回 `ui_mode`，轻触交给面板。
- 面板：`pc_hub_ui.handle_tap()`——项目关了触摸模拟鼠标，原面板只认鼠标点击，现在由 Main 把轻触位置转给面板，页签、子分类、列表、主操作、「返回主城」都可轻触；`touch_mode` 下提示去掉按键名。主城头顶提示在手机上不带「J」（`hub_city.prompt_key`）。
- 安卓返回键：`project.godot` 设 `application/config/quit_on_go_back=false`，`Main._notification` 接 `NOTIFICATION_WM_GO_BACK_REQUEST`：标题页退出游戏，其余等同暂停 / 返回（面板开着先收面板，城中回标题，局内暂停）。原来按返回键在任何界面都直接退出游戏。
- 渲染：安卓默认 Mobile 渲染器沿用 Web 那套近似（贴地雾、加亮光束、移轴着色器），另外打开像素法线贴图（Mobile 支持，Compatibility 不开）。本机 `--rendering-method mobile` 黄昏 GPU 平均 0.64 ms（Forward+ 约 1.0～1.7 ms），对比图 `art/hub-city/p7/fplus_vs_mobile.jpg`。手机上仍按 960 × 600 渲染后放大（viewport 缩放），不按屏幕原生分辨率渲染 3D。
- 测试：新增 `tests/hub_city_mobile.gd`（`-- --touch`），全程触屏事件：标题轻触进城、摇杆走 / 跑 / 松手停、交互键显示地点名并打开页签、轻触页签镜头跟到石碑、「返回主城」、切换地点、系统返回键收面板、「返」回标题、回廊之门开局、局内返回键暂停，headless 与窗口（Mobile 渲染器）都 PASS。`data_system_test`、`hub_city_walk`、`migration_smoke`、`hub_city_p6`、`hub_city_capture`、`armed_combat_scene` PASS。截图在工作区 `art/hub-city/p7/`，设计稿更新到 v2.5。
- 未做：安卓实机未测（本机无 Godot 4.8 导出模板和 Android SDK，未出 APK）；面板列表不支持手指拖动滚动；面板里部分按键提示（Q / E、Z / C、「J / 点击确认」「F 进入回廊」）仍是 PC 文案；NPC。

## 2026-12-19 · README 补充 HD-2D 主城截图

- 原因：在自述文件「游戏截图」章节补上最新 HD-2D 主城实机图与主城六页签整备界面汇总图。
- 涉及文件：`README.md`、`screenshots/hub-city.png`、`screenshots/hub-city-ui.png`。
- 验证：核对图片引用路径与文件内容无误。

## 2026-12-19 · 更新 README（HD-2D 主城与最新操作说明）

- 原因：同步最新合入的 HD-2D 主城与上游 v1.55~v1.63 改动，修正 README 中过时的蓄力解锁等级并补充主城操作与代码导航。
- 涉及文件：`README.md`。
- 验证：文档改动，核对链接路径与按键映射与当前代码一致。

## 2026-12-19 · 合并上游 GitHub master（v1.53~v1.63）

- 合并 `https://github.com/NikolaKobe/cold-steel` 的 `master` (`2ff26c7`) 到本地分支 `feature/hub-city-ui`。
- 冲突处理：
  - `CHANGELOG.md`：保留本地与上游双方开发记录。
  - `Godot/run.gd`：`start()` 内同时保留 `dungeon.forced_start_theme = start_theme` 与 `ui_confirm_latch = false`。
- 合并后适配：`Godot/Main.gd` 的 `_on_hub_start_run()` 与 `_on_hub_start_region()` 在 `run.start()` 后补设 `run.ui_confirm_latch = true`（与上游 `Mode.TITLE` 保持一致），修复从主城/地图页按确认键开局时立刻触发挥刀锁移动的问题。
- 验证：已执行 Godot `--import` 导入上游新资产；`tests/data_system_test.gd` PASS；`tests/migration_smoke.gd` PASS（22160 次房门检查）。

## 2026-12-19 · 修复主界面左侧压暗渐变竖线

- 原因：`pc_hub_ui.gd` 的 `_draw_city_veil()` 与 `_draw_backdrop()` 使用循环绘制带 `1px` 重叠宽度的半透明 `draw_rect` 模拟渐变，alpha 叠加导致等间隔暗色竖线。
- 涉及文件：`Godot/pc_hub_ui.gd`。
- 行为变化：新增 `_draw_horiz_gradient()`，改用 `draw_polygon` 顶点色线性渐变绘制左侧暗幕，消除竖线与色阶断层。
- 验证：`E:\Godot\Godot_v4.8-stable_win64_console.exe --headless --path cold-steel/Godot --script res://tests/migration_smoke.gd` PASS；实机视觉待用户打开城镇界面复核。

## 2026-12-19 · 移除 PC 与手机版开始界面血脉传承按钮

- 原因：按用户需求去掉 PC 开始界面左下角的「主界面 · 血脉传承 (T) · 余烬」按钮，以及手机版开始界面的「血脉传承」菜单项。
- 涉及文件：`Godot/Main.gd`。
- 行为变化：
  - PC 端：移除 `PC_META_BUTTON` 常量、绘制逻辑及鼠标点击判定，保留 `T` 键快捷键进入主城「传承」页签。
  - 手机端：从 `MOBILE_MAIN_RECTS`、`_draw_mobile_main_menu` 与 `_handle_mobile_title_input` 中移除「血脉传承」项，后续「系统设置」「退出游戏」自动上移补齐（索引改为 `0..3`）；保留 `meta_pressed`（`T` 键）入口。
- 验证：`E:\Godot\Godot_v4.8-stable_win64_console.exe --headless --path cold-steel/Godot --script res://tests/migration_smoke.gd` PASS（无报错）。

## 2026-12-18 · HD-2D 主城主角四朝向长待机小动作

- 原因：主角长时间静止时仅有呼吸待机略显呆板，新增三套多拍完整版长待机小动作（揉头发 3.0s、踢两下脚 3.0s、加长版伸懒腰打哈欠 4.0s）。
- 素材：`art/hub-city/sprite_pipeline/work/h3/` 新增 `front/back/left` × `idle_hair_long`（90 帧）、`idle_kick_long`（90 帧）、`idle_stretch_xl`（124 帧）共 9 段 MiniMax H3 视频；复用 `hero_48x64.json` 同色板与眼睛参数（`colors: 32`、`dark_weight: 0.8`、`eye.min_frac: 0.22`），右向镜像左向，打包为独立精灵表 `Godot/assets/hub_city/hero_fidget_sheet.png`（12 行 × 32 列 = `1536 × 768`，兼容 WebGL 2048 贴图限制）。
- 配置与逻辑：
  - `Godot/data/hub_city.json`：新增 `player_sprite.fidgets`（`texture`、`frame: [48, 64]`、`stride: 32`、`delay_range: [6.0, 12.0]`、`anims: {hair: 24f@8fps, kick: 24f@8fps, stretch: 32f@8fps}`）。
  - `Godot/data_registry.gd`：补充 `fidgets` 的贴图存在性、尺寸、帧数、`fps` 与 `delay_range` 校验。
  - `Godot/hub_city.gd`：待机超过 `delay_range` 随机秒数后自动随机触发一套（不连续重复），播放完无缝切回呼吸待机；移动或切换朝向时立即打断并恢复 `hero_sheet.png`；`_shadow_mat` 同步切换 `sheet` 与 `region`，投影剪影实时跟随长待机动作。
- 验证：Godot `--import` 重导通过；`data_system_test.gd` PASS；`hub_city_capture.gd`（黄昏、Forward+）PASS（`gpu_ms avg=1.65 max=2.91`、`corners=309 max_err_px=0.0`）；`verify_fidget.gd` 实机截图确认伸懒腰动作与地面投影同步更新，且移动打断后正确恢复 `hero_sheet.png`（`ok_cancel=true`）。预览及接触表在 `art/hub-city/sprite_pipeline/work_48x64/fidgets/`。
- 修复：`hero_fidget_sheet.png` 第 4 行（`front_idle_kick_long`）原按 `max(bbox)` 取整段最低像素作脚底线，被飞出脚下的小石子拉低 17 原始像素（`y=727` vs 站姿脚底 `y=710`），导致踢石头动作整个人轻微浮空；同时抓头发时单侧抬手将每帧 `torso_cx` 拉偏 25～42 原始像素（实际脚底仅波动 0～0.5 像素），导致人物横向滑移。现全部 12 行统一锁定第 0 帧站姿的 `(cx, ground)` 并重导资产，双脚全程纹丝不动。

## 2026-12-18 · HD-2D 主城主角精灵表升级 48×64

- 原因：原 `32 × 40` 主角序列帧像素格偏少，头发、围巾、衣褶、绑腿与五官细节不足。复用 `art/hub-city/sprite_pipeline/work/` 下已有的高分辨率锚点与 H3 动作视频帧，按 **`48 × 64`** 重跑像素化拼表（`art/hub-city/sprite_pipeline/hero_48x64.json`，`body_h: 56`、`foot_pad: 2`、`colors: 32`）。
- 眼睛微调：对比 `dark_weight` 与 `eye.min_frac` 四组参数后选定 `dark_weight: 0.8`、`eye.min_frac: 0.22`，避免正面眼睛与刘海阴影粘连，保持清晰五官轮廓。
- 涉及文件：`Godot/assets/hub_city/hero_sheet.png`（`768 × 120` → `1152 × 192`）、`Godot/data/hub_city.json`（`player_sprite.frame: [32, 40]` → `[48, 64]`，`player_sprite.pixel_size: 0.05` → `0.03125`，保持世界身高约 1.75m 不变，城镇结构/碰撞/镜头参数无需改动）。
- 验证：已执行 Godot `--import` 重导纹理；`data_system_test.gd` PASS；`hub_city_capture.gd`（黄昏、Forward+）PASS（`gpu_ms avg=1.59 max=2.78`、`corners=309 max_err_px=0.0`、`sprite_height_px=75.8`）。实机截图核对主角与台阶、火盆、长凳、路灯比例一致且清晰度明显提升（预览及对比图在 `art/hub-city/sprite_pipeline/work_48x64/`）。
- 修复：`Godot/hub_city.gd` 的 `_build_player_shadow()` 末尾补调 `_apply_frame()`。原 `_set_facing("front")` 在 `_shadow_mat` 创建前执行，导致主角静止未切换动作/朝向时，`hub_shadow.gdshader` 的 `region` 停留在默认 `vec4(0, 0, 1, 1)`，把整张精灵表压成脚旁斜纹摩尔纹；补调后投影恢复为当前帧完整清晰剪影。
- 待办/已知：后续新增主城 NPC 建议同步采用 `48 × 64` + `0.03125` 规格以统一纹素密度；`hub_city_capture.gd` 日志中有一处硬编码提示文本（`36 纹素 × pixel_size 0.05`）未改动。

## 2026-12-18 · HD-2D 主城：镜头前后跟随、主角剪影投影

- 镜头：自由行走时前后也跟随主角，按真实视线反解镜头位置，让主角胸口始终落在屏幕 (480, `post.focus_center` × 600)，移轴清晰带和景深对焦一直在主角身上，往上走时城市整体向下滚动。`camera.bounds_z` = [−13, −1] 限制注视点前后范围（> −1 画面底部露出城外，< −13 越过门楼）；到边界后主角才离开画面中心。推近（`_screen_goal`）改为同样的精确解法，并按主角实际站立位置计算：原近似在高台上的石碑点偏 45 像素，现 6 个交互点都正好落在 (754, 330)。
- 投影：`_build_player_shadow` 把当前帧剪影（新着色器 `shaders/hub_shadow.gdshader`，按帧区域采样、透明裁切、纯黑）铺在地面 0.07 米高（高于石板路面），沿主光水平方向拉长，长度 = 身高 × 水平/竖直分量，上限 `shadow.max_len` 倍；剪影按「人物正对太阳」摆放，严格按正对镜头的面片投影在侧光下会压成一条线。浓度 `shadow.alpha` 0.8 × 主光强度系数（主光 ≥ 2.0 为满值，夜里月光减半）。原脚下暗斑保留。
- 数据：`hub_city.json` 新增 `camera.bounds_z`、`player_sprite.shadow`（alpha / max_len），`DataRegistry` 校验（min ≤ max、alpha 0～1、max_len > 0），反例两条都报错，测完已恢复。
- 测试：`hub_city_p6` 改为按主角实际位置量屏幕坐标，并新增「主角站在地面上」检查，PASS。`data_system_test`、`hub_city_walk`、`migration_smoke`、`hub_city_capture`（黄昏 1.04 ms，角点误差 0.0）、`armed_combat_scene` PASS。实机从广场走到回廊之门：主角屏幕 y 在 330～333 之间，到后边界后才上移。截图与动图在工作区 `art/hub-city/p6/`（`p6-follow-walkup.gif`），设计稿更新到 v2.4。

## 2026-12-18 · HD-2D 主城 P6 接入主界面（PC）

- 入口：PC 标题「开始」改为进入 3D 主城自由行走（`Main._enter_city`，按需加载 `hub_city.tscn`，期间隐藏战斗画面）；标题 T / 局外按钮直接推近到余烬祭坛并打开「传承」。开局（回廊之门、F、地图选区）时释放主城。局内 Tab 暂停仍用原全屏面板。手机端仍走原来的局外界面，未改。
- 交互：`hub_city.gd` 新增交互提示（主角头顶「J 名称」，CanvasLayer 1，在移轴层之上）、`point_activated` 信号、`focus_point / focus_tab / close_focus / travel`。J / 空格 / 回车触发：回廊之门直接开局，其余打开对应页签；Esc 收回镜头并关面板，自由行走时 Esc / T 回标题。自由行走时 Q / E 按 `interact.order` 在交互点间快速移动，面板开着时 Q / E 仍切页签，镜头跟到该页签的交互点（`pc_hub_ui.tab_selected`）。
- 镜头：状态改为（横向 x、注视点 z、距离），推近到 `interact.focus_distance`（24 米），按注视平面像素尺度反解，把主角放到屏幕 `focus_screen`（754, 330，右侧舞台区）；过渡 `glide` 秒用 smoothstep。景深对焦距离跟随镜头距离。`set_camera_x` 行为不变。
- 面板：`pc_hub_ui.city_mode` 下不画静态背景和立绘舞台，只压暗左侧；右下提示改为「ESC 返回主城」。城中不再显示血脉形态立绘预览。
- 后处理：移轴层从 CanvasLayer 10 改到 -1，只模糊 3D 画面，不再模糊叠在上面的界面。
- 数据：`hub_city.json` 新增 `interact`（radius / focus_distance / focus_screen / glide / order），`DataRegistry` 校验（数值 > 0、order 覆盖全部交互点且不引用未知点），反例三条都报错，测完已恢复。`anvil_coals` 灯从铁砧前 0.4 米挪到铁砧上方，原位置正好在工坊交互点主角头部，推近后脸被灯晕盖住。
- 修复：典籍「敌人」页描述里的 `+38%` 等未转义，`%` 格式化报 unsupported format character（原有问题，打开典籍页就会出现）。
- 测试：新增 `tests/hub_city_p6.gd`，从 Main 进城后用真实按键走通 6 个页签交互点（面板可见、页签正确、主角落在 focus_screen ±40 像素内，实测 (758, 330)）、Esc 复位、面板中 E 切页签镜头跟随、Q / E 快速移动、回标题再进、回廊之门开局并释放主城，PASS。`migration_smoke` 的开局路径改为「进城 → 石碑 → 地图页选区」，PASS。`data_system_test`、`hub_city_walk`、`hub_city_capture`（黄昏 1.77 ms，角点误差 0.0）、`armed_combat_scene` PASS。截图在工作区 `art/hub-city/p6/`，设计稿更新到 v2.3。
- 未做：NPC（现有 npc64 样片不达标，挪到 P7 重做）；手机虚拟摇杆与触摸交互。

## 2026-12-18 · HD-2D 主城 P5 火焰动画、灯光明灭、Web 回退

- 火焰：`art/hub-city/textures.py` 新增 `p5_textures`，生成 `fire_dragon` / `fire_demon` / `fire_forge` 三张 8 帧 16 × 24 像素火焰横条（两层可平铺值噪声，每帧上滚 1/8 周期，首尾无缝；火舌随高度左右摆，4 级色板）。`hub_city.json` 新增 `fires`（祭坛两盆、炉口一处），`hub_city.gd._build_fires` 用 Sprite3D（绕 Y 轴朝镜头、最近邻、透明裁切、HDR 亮度过辉光阈值）播放，各火焰起始帧错开。`blockout.py` 的火盆去掉原占位锥体，改为盆中炭火。
- 明灭：`lights[].flicker = [幅度, 速度]`，`_process` 用 simplex 噪声让灯在 1±幅度 间起伏（火盆、炉口 0.25～0.3 快闪，路灯 0.05，窗光 0.08，门洞 0.18 慢呼吸）；`materials.emit_follow` 让炉口、炭火、门洞自发光材质跟随所绑灯的同一系数，火焰精灵也跟随。连拍 16 帧确认 8 帧都出现、路灯系数 0.97～1.04。
- Web 回退：`lighting.presets.<时段>.compat`（背景色、普通雾颜色 / 亮度 / 主光散射 / 浓度、贴地高度雾、光束面片亮度、回退专用调色）。Compatibility 下体积雾、SSAO、按深度景深都没有，原先天空发黑、画面偏白；现在黄昏与 Forward+ 接近，白天仍偏淡。对比图 `art/hub-city/p5-compat.jpg`。
- 分辨率：项目 `stretch/mode="viewport"`，3D 固定按 960 × 600 渲染后放大，`hub_city_capture` 在 1920 × 1080、2560 × 1440、3840 × 2160 窗口下视口仍为 960 × 600，帧时间与 960 × 600 相同（Forward+ 平均 1.2～1.9 ms，回退 0.45～0.57 ms，RTX 4080 SUPER）。
- `DataRegistry`：校验 `fires`（贴图存在、height / fps > 0、绑定的灯存在）、`flicker`（幅度 0～1、速度 ≥ 0）、`emit_follow`（材质在 `emit_energy`、灯存在）。反例（未知灯、幅度 1.5）两条都报错，测完已恢复数据。
- 测试：`data_system_test`、`hub_city_walk`、`migration_smoke` PASS；`hub_city_capture` 三个时段 PASS（黄昏 1.15 ms、夜 2.35 ms、白天 1.23 ms，峰值 ≤ 4.0 ms）。截图在工作区 `art/hub-city/p5/`，设计稿更新到 v2.2。
- 未做：低端显卡与安卓（Mobile 渲染器）实机未测；白天回退偏淡未再调。

## 2026-12-18 · HD-2D 主城 P4 道具、植被、地面分区与收口

- 贴图（`art/hub-city/textures.py` 新增 `p4_textures`，独立随机种子，不影响旧贴图）：草地、泥土、木板、稻草、麻布、亮 / 暗阔叶、木桶、货箱、告示板、炉口，以及 96 × 16 的草花图集 `flora.png`（草丛、黄 / 粉 / 白花、蕨、睡莲）。
- 造型（新增 `art/hub-city/props.py`，由 `blockout.py` 按 kind / model 分派）：阔叶树（树干 + 7 团起伏叶球，亮暗叶分层）、灌木、树篱、花坛（石沿 + 草 / 土顶）、池塘（四面压顶石 + 内壁 + 底）；道具铁砧、炉口、木人、兵器架、告示板、木桶、货箱、麻袋、长凳。灰盒 glb 249 个物体、31 种材质。
- `hub_city.json`：新 kind `bed`、`canal`、`bush`、`hedge`、`prop`（`model` 字段），原灰盒铁砧、木人、兵器架、告示板改为 prop，四棵锥形树改阔叶；新增石板路、睡莲池塘、5 个花坛、3 丛灌木、2 道树篱、6 棵收口大树、2 栋远景民居、炉口和木桶货箱等；地面两侧延到 ±36 米并按草地 / 鹅卵石分块（池塘处留洞），崖壁加宽到 76 米；`walk_bounds.z` 上限 6.6 → 4.3（前排草岸不可走）；新增 `scatter`（12 组草花）与 `water`（水面参数）。
- `hub_city.gd`：花坛、灌木、树篱、道具加碰撞，池塘整块挡住，阔叶树只挡 0.6 米树干；`_build_water` 按 canal 体块铺水面（新着色器 `shaders/hub_water.gdshader`，按 20 纹素/米量化的四级色阶波纹 + 横向闪光短线）；`_build_scatter` 把草花合成一个网格（`shaders/hub_flora.gdshader`，透明裁切、法线朝上、顶部随风摆），草花高 0.7～0.85 米，接近 20 纹素/米。
- `DataRegistry`：校验新 kind、prop / tree 的 model、scatter（图集存在、格子序号不超出图集、rect / size / count / mix）和 water 颜色。反例测试（未知 model、格子序号 9）两条都报错，测完已恢复数据。
- 调整：水渠原计划放在前排石栏后（z 4.6～6.4），实机截图发现 1.1 米高的石栏在 24° 俯角下挡住身后约 2.5 米地面，水渠完全看不见，改为藏经阁旁的睡莲池塘；前排草岸只留虚化的前景草花。
- 测试：`data_system_test`、`hub_city_walk`、`migration_smoke` PASS；`hub_city_capture` 黄昏 PASS（GPU 平均 1.62 ms、峰值 2.55 ms，角点 309 个、误差 0.0 像素）。镜头到左右极限（x = ±15.18）的截图两侧都没有露底，截图在工作区 `art/hub-city/p4/shots/`，设计稿 `design-v1.html` 更新到 v2.1。
- 未做：夜 / 白天时段只跑测试没逐张看；草花在 Compatibility 回退下未截图；`data_system_test` 退出时 “1 resources still in use” 来源未查。

## 2026-12-18 · HD-2D 主城 P2.5 光影定调（桌面改 Forward+）

- 渲染器：`project.godot` 桌面改 `forward_plus`，新增 `rendering_method.web="gl_compatibility"`，安卓仍走默认的 Mobile；景深光斑改圆形高质量，体积雾网格 128 × 128 × 128。切换前后地牢回归：`armed_combat_scene` 全部 PASS，连拍图与切换前逐像素平均差 0.24。
- `hub_city.json` 新增 `lighting`：夜 / 黄昏 / 白天三个时段预设（背景、环境光、ACES 色调映射、主光俯角与朝向、雾、辉光、调色、路灯与自发光倍率、光束亮度），`preset` 选时段，命令行 `-- --preset=<名>` 可覆盖；另有 SSAO、SSIL、景深、路灯投影、雾体积范围、5 道光束、每种贴图的法线强度与粗糙度、7 组粒子。`DataRegistry._hub_lighting` 校验时段、颜色、色调映射、数组长度、雾体积与粒子范围、光束尺寸。
- `hub_city.gd`：主光平行光（柔和阴影、两级级联）；Forward+ 下开 SSAO、SSIL、城市范围 FogVolume（全局雾浓度为 0，避免镜头前 30 多米空气发灰）、相机按深度景深（移轴模糊在 Forward+ 下关掉、只留暗角）、路灯投影、由贴图亮度实时生成的像素法线（17 张）；两种渲染器都有的光束面片（柔边加色、proximity fade）和 2 纹素方块粒子（光尘、萤火、炉口与烟囱火星、门洞光点、祭坛两色火苗）。白天时段路灯不建，修掉了先建后跳过导致的灯光 RID 泄漏。
- 调参记录：体积雾逆光在 38 米机位下整屏发蓝、出不了清晰光束，改为雾体积 + 光束面片；AgX 发灰，改 ACES；夜间主光改为左前方打光（yaw 60），贴图和石块法线才看得清。
- `hub_city_capture` 加 `--preset`、体积雾收敛等待和中屏 GPU 计时。RTX 4080 SUPER、960 × 600：夜 1.13 ms（峰值 2.35）、黄昏 1.17 ms、白天 0.77 ms；三个时段 PASS，角点误差 0.0 像素；`--rendering-method gl_compatibility` 回退 PASS（1.58 ms，法线 0）。截图在工作区 `art/hub-city/p25/`，对比图 `p25-compare.png`。
- `data_system_test`、`hub_city_walk`、`migration_smoke`（无界面）PASS。已知：`migration_smoke` 开窗口运行时报 “Only sideways running should show the skeletal sprite”，Compatibility 下同样出现，与本次切换无关，未修。
- 未做：1080p / 4K 与低端显卡帧时间、Web 实测。
- 跟进：默认时段改为黄昏（`lighting.preset = "dusk"`），并加局部体积光束。`lighting.beams.groups` 每组写地面上一片树冠阴影（椭圆 + 噪声缺口）和其中的光斑落点；`hub_city.gd._build_beams` 沿主光方向把它们反推到 7 米高的遮光板（只投影、不显示），主光从洞里穿过体积雾形成光柱，同一光线上再叠柔边光束面片（轴向公告板）。原先手写位置和倾角的 `shafts` 删除：它的倾角是固定的，和主光方向无关，黄昏下光束朝左、影子也朝左，逻辑矛盾。现在光束、光斑、阴影同源，三个时段探针确认光束屏幕方向与影子一致。黄昏太阳抬到 32°，避免光束横穿整屏。路灯投影改为按时段（`lamp_shadows`，只在夜里开），免得日光下两套影子方向打架。`DataRegistry` 校验 `beams`（高度、宽度、阴影范围、落点在范围内）。`hub_city_capture` 三个时段 PASS（黄昏 1.13 ms、夜 0.76 ms、白天 0.84 ms，光束 10 道），`data_system_test`、`hub_city_walk`、`migration_smoke` PASS。
- 二次调整（按反馈：后排遮光那版不错，加天上打下来的光束，雾再薄，修后方景深）：遮光组支持 `shape: "rect"`，默认换成门楼一线的整条后排遮光带（7 个光斑落点）；新增 `beams.shaft_height = 20`，光束面片顶端拉到高空。黄昏太阳 32° → 45°（影子更短、光束更陡，看起来从天上落下），`angular` 0.8、体积光 5；雾密度 0.016 → 0.02、自发光 0.4 → 0.15（更薄、不发灰）。景深：原来焦点后 6 米起、12 米过渡，门楼约 44～47 米只轻微虚化，而且这个俯角下高物体顶端比底部更近，看起来后方不糊；改成焦点后 3 米起、6 米过渡、强度 0.15，祭坛清楚、后墙轻糊、门楼明显糊。四个太阳高度变体对比 `art/hub-city/p25/p25-sun-variants.png`。`hub_city_capture` 三个时段 PASS（黄昏 0.85 ms、夜 1.18 ms、白天 1.01 ms），`data_system_test`、`hub_city_walk`、`migration_smoke` PASS。
- 三次调整（按反馈「光线太硬」，对照 HD-2D 参考图）：参考图的光是软而成片的：柔边影子、大块斑驳树影、宽而淡的光束、暗部有环境光托底。改动：`hub_city.gd` 在 Forward+ 下把方向光软阴影过滤设为 SOFT_ULTRA、点光为 SOFT_HIGH，`key.shadow_blur` 可配；新增 `glow_blend`（softlight / screen / additive）；光束面片宽度按 0.7～1.6 倍随机，避免等宽硬条。黄昏：太阳视直径 0.8° → 2°、`shadow_blur` 1.5、环境光 `#6c6c9c` 0.9、辉光 [0.9, 0.1, 1.0]、光束亮度 0.12 → 0.08、宽 1.6 → 2.6 米；`beams.groups` 加 `tree_west`、`tree_east` 两片广场树冠影。试过视直径 4°～8° 加 screen 辉光，影子几乎消失、画面发灰，没采用；变体对比 `art/hub-city/p25/p25-soft-variants.png`。`hub_city_capture` 三个时段 PASS（黄昏 1.84 ms，软阴影过滤比之前多约 0.7 ms），`data_system_test`、`hub_city_walk`、`migration_smoke` PASS。

## 2026-12-18 · HD-2D 主城 P3 模块套件 + 序列帧 skill

- 序列帧流水线提炼为全局 skill `hd2d-sprite-frames`（`~/.claude/skills/hd2d-sprite-frames/`）：角色相关常量全部移进 JSON 配置，主角配置为仓库外 `art/hub-city/sprite_pipeline/hero.json`，原目录的脚本删除、改为 README。用 skill 重跑 pixel 与原 `hero_sheet.png` 逐像素一致；单方向 anchor → H3 video → pixel 端到端跑通。
- 套件（仓库外 `art/hub-city/kit.py`，由 `blockout.py` 调用）：台基、内收墙芯、角柱、开间柱、楼层梁、檐梁、格子窗（自发光）、双开门、招牌与吊杆、檐下托木、挂灯、人字顶（墙面材质山墙 + 出挑瓦面板 + 封檐板 + 屋脊）、攒尖顶。`blockout.py` 新增装饰条 UV（沿最长轴 20 纹素/米平铺、另一轴压进 trim.png 指定横带）、`gable_roof`、`pyramid_roof`、`place_rot`。glb 149 个物体、22 种材质。
- 贴图：`textures.py` 新增 `trim`（64×32，六条横带：深/浅木梁、石窗台、屋脊筒瓦、金菱封檐板、铁箍）、`window`（24×28）、`doorwood`（32×48）、`sign_forge`、`sign_library`（32×16），独立随机数，已有 16 张贴图逐字节不变。
- 数据：`hub_city.json` 的 forge、library、library_tower、house_l、house_r 加 `kit`（台基、层高、开间宽、每层开间字符串 W/D/P、屋顶类型与出挑、墙面材质、招牌、挂灯）；`materials.emit_energy` 加 `window` 1.5。`DataRegistry` 新增 `_hub_check_kit`：台基 + 层高须等于体块高、开间字符只许 W/D/P、屋顶类型、套件贴图齐全（反例测试能报出两条错误）；box 字典带出 `kit`。碰撞仍按体块。
- AI 贴图试验：本机 ComfyUI 装了 perfectPixel 节点（`custom_nodes/perfectPixel-ComfyUI` 两个文件 + `perfect-pixel` 0.1.4，未改其他依赖），仓库外 `art/hub-city/kit_ai_tex.py` 串 Qwen-Image 2.1 → 拆 alpha → PerfectPixel → 众数缩放。Qwen 的像素网格比 20 纹素/米细 3～4 倍（窗还原出 86×101，目标 24×28），提示词要求粗像素也无效，缩小后窗格成噪点；门窗招牌改为程序生成，试验图留在 `art/hub-city/p3/ai_tex*`。
- 验证：`hub_city_capture` PASS（角点误差 0.0 像素，截图 `art/hub-city/p3/shots/`），`hub_city_walk`、`data_system_test`（新增工坊须为套件建筑）、`migration_smoke` 均 PASS。告示板、演武场道具仍是灰盒（P4）。

## 2026-12-18 · HD-2D 主城 P2b 主角序列帧

- 流水线（仓库外 `art/hub-city/sprite_pipeline/`）：整合 GameAssetStudio 的做法与本机 ComfyUI 工作流。`hd2d_sprite.py anchor` 用 Qwen-Image 2.1（代替仓库用的 Qwen-Image-Edit-2511，2.1 已把编辑并入主模型）从 Q 版三视图出正/背/左三向站姿锚点；`video` 用本机 MiniMax H3（Cobijada Hybrid + turbo 8 步 LoRA）首尾帧均为锚点，生成 56 帧原地待机/行走/奔跑；两步都接 ComfyUI 内置 BiRefNet 抠图（模板 `workflow_hd2d_keyframes_api.json`、`h3_api.py`）。`keys`（Qwen 2×2 关键帧）实测步态不连贯，仅作备选。`comfy_api.run(control=...)` 补上仓库关键帧模式的姿态控制（本机 Qwen-Image 2.1 Fun ControlNet Union，可接 DWPose 骨架或 Depth Anything V2 深度）：Q 版比例下 DWPose 检测不到骨架；深度控制下四格构图和角色一致，但正面走路的腿部姿势仍被锚点拉回站姿。
- 像素化 `pixelize.py`：自动找可无缝循环的片段取帧（待机另选幅度最小段），每段统一缩放、躯干与脚底对齐；色板从三张锚点 k-means 取 24 色全表共用，高清图先映射色板再按块投票缩小（深色加权），头部瞳孔色单独保成眼睛点，外加 1 纹素描边；右向由左向镜像（主城不持刀，近似对称）。
- 资源：`Godot/assets/hub_city/hero_sheet.png`（768×120，行=待机/行走/奔跑，列=朝向×6+帧，待机 4 帧、走跑各 6 帧）。旧 `hero_placeholder.png` 不再引用，保留未删。
- 数据与场景：`hub_city.json` 的 `player_sprite` 新增 `stride`、`anims`（行、帧数、帧率）、`walk_speed` 3.2 / `run_speed` 6.0 米/秒；`DataRegistry` 校验帧数、帧率和精灵表尺寸。`hub_city.gd` 去掉 `WALK_SPEED` 常量，按动作播放序列帧，Shift（`hub_run`）奔跑，测试可用 `drive_run`。
- 验证：`data_system_test` PASS（新增动作与速度检查；退出仍有 "2 resources still in use"）；`hub_city_walk` PASS；`hub_city_capture` PASS（208 角点误差 0.0 像素，新增向右走/跑连拍，动作与帧号切换正确），截图存 `art/hub-city/p2b/shots/`，动画预览 `art/hub-city/p2b/hero_anim.gif`。未做逐帧脚底滑步校准（走速与步幅未对齐测量），未测安卓。

## 2026-12-18 · HD-2D 主城 P2 中屏样张

- 定调：用 P1 灰盒中屏截图作参考图，经本地 ComfyUI（Qwen-Image 2.1 图生图）生成概念图，存仓库外 `art/hub-city/p2/concept/`，据此定石材、苔藓、铁艺配色和光的分布。
- 贴图：仓库外 `art/hub-city/textures.py` 程序生成 16 张可平铺像素贴图到 `Godot/assets/hub_city/tex/`（鹅卵石、石板、浅/深砌石、崖石、屋瓦、铁、树皮、柏叶、沙地、木板、灰泥、铁栏杆，以及灯笼、门洞、龙焰、魔焰自发光），统一 20 纹素/米，导入开 mipmap。
- 数据：`hub_city.json` 每个体块和地面加 `mat`（侧面）/`top`（顶面）贴图名，新增 `post`（移轴参数）和 `materials`（自发光强度、alpha 裁切）。`DataRegistry.hub_city()` 校验贴图文件存在并返回这些字段，新增 `hub_texture_path()`。回廊之门按概念图收窄为 6.4×7 米，门洞光板移到门洞内侧；路灯光改为 range 6.5、energy 3.0，祭坛双焰光抬高到 2.7 米并降到 1.3。
- 模型：`art/hub-city/blockout.py` 改为按世界坐标平面投影铺 UV（20 纹素/米，跨物体接缝对齐），中屏细化门拱（布尔开拱 + 拱券）、门下台基、高台压顶、门柱底座/顶饰、铁栏杆杆头、路灯底座/灯笼/灯帽、两层祭坛、四腿火盆和火焰锥、三层柏树、石碑、起伏崖壁、民居与工坊人字顶；前景石栏按 8 米一段合并。碰撞仍由 Godot 按原体块重建，外轮廓未变。glb 不带图片，149 个物体、17 种材质。
- `Godot/hub_city.gd`：按材质名换成像素贴图材质（最近邻 + mipmap，自发光无光照，栏杆 alpha 裁切）；新增 `shaders/hub_tilt_shift.gdshader` 屏幕空间移轴景深（16 采样黄金角圆盘，清晰带中心 0.55、半宽 0.16，下方前景模糊 1.4 倍）和暗角；路灯加加色公告板光晕；点光衰减 1.6 形成光池；辉光 1.2、对比 1.08、饱和 1.1。
- 验证：`hub_city_capture` PASS（208 角点投影误差 0.0 像素，主角 75.8 像素高），截图存 `art/hub-city/p2/shots/`，与概念图对照图 `p2/compare_concept_vs_engine.png`；`hub_city_walk`、`data_system_test`（新增贴图与 post 检查）、`migration_smoke` 均 PASS。`data_system_test` 退出时仍有 "2 resources still in use"，来源未查。火焰仍为静态锥体，未测帧时间和安卓性能。

## 2026-12-18 · 64px 主城 NPC 动作复用实验

- 为验证不同服饰共用动作，在仓库外工作区 `art/npc64/` 新增独立样片，未改主城或 Main。用 Python + Pillow 运行 bake.py，程序绘制剑客、铁匠、商人分层并按同一套 9 骨骼动作输出三张图集、motion.json 和 preview.gif。Blender 后台运行 rig.py 从同一数据生成可编辑 npc64.blend，图集由 Python 直接烘焙，修改 blend 不会回写图集。
- 12 fps，每人 96 帧，前半呼吸眨眼，后半点头挥手。288 帧检查未触边、底部 14 行不动、周期末回到起始姿势。Godot 4.8 独立项目 demo.tscn 以 --headless --fixed-fps 60 -- --check 验证三个 AnimatedSprite3D 循环通过（系统证书读取警告不影响本地播放），窗口 -- --capture 核对 engine.png。实际 AI 拆层、跨体型适配和主城镜头效果待验证。

## 2026-12-18 · 主城人物改为 2D 像素序列帧公告板

- 原因：确认主城按 HD-2D 做，即 3D 场景配 2D 像素人物，不复用地牢里的实时 3D 像素化剑士。灰盒里的白色胶囊占位已移除。
- 规格写入 `Godot/data/hub_city.json` 的 `player_sprite`，由 `DataRegistry.hub_city()` 校验朝向列和贴图路径：单格 32×40 纹素，脚底在最底行、水平居中，`pixel_size` 0.05 米，与环境贴图同为 20 纹素/米；四个朝向列 front、back、left、right。
- `Godot/hub_city.gd`：主角改为 Sprite3D 全向公告板（正对镜头平面，纹素不被压扁），最近邻采样、受点光照亮、alpha 裁切写深度，不投实时阴影，脚下加圆形渐变暗斑。按移动方向切换四个朝向。
- 占位图 `Godot/assets/hub_city/hero_placeholder.png` 由工作区 `art/hub-city/sprite_placeholder.py` 从 Q 版三视图缩成 36 纹素高，20 色量化加 1 纹素描边，只用于定比例，正式序列帧待画。
- 验证：
  - `hub_city_capture.gd`：新增门柱旁遮挡、路灯下侧身两张截图。1.8 米精灵在屏幕上 75.8 像素高，约 2.1 屏幕像素一纹素。前方路灯杆能正确挡住精灵，暖光照在发顶。投影对照仍为 208 点、误差 0.0 像素，PASS。
  - `hub_city_walk.gd` PASS。
  - `data_system_test.gd` PASS。

## 2026-12-18 · HD-2D 主城 P1 灰盒（独立场景，未接入 Main）

- 原因：按设计稿默认镜头（竖直视场 22°、俯角 24°、距目标 38 米）把城市结构落到 Godot 里，先验证镜头构图、体量和动线，再进入美术样张。
- 新增 `Godot/data/hub_city.json`：镜头、出生点、可走边界、地面、45 个体块（含台阶与门前石碑）、16 盏点光、7 个交互点（6 个页签 + 出发）。`DataRegistry.hub_city()` 读取并校验：体块 kind、尺寸、页签 −1～5 各有且只有一个落点。设计稿同步修正：台阶改为 2.4 米深、升高 1.2 米与高台齐平，原 0.6 米台阶上不了高台。
- 工作区 `art/hub-city/blockout.py`：Blender 5.2 无界面按 JSON 生成 `Godot/assets/hub_city/hub_blockout.glb`（158 个物体、29 种纯色材质）。地面按 4 米切块，Compatibility 渲染器限制单个物体受影响的点光数，整块地面会丢灯。
- 新增 `Godot/hub_city.gd` / `hub_city.tscn`：加载 glb，按数据重建碰撞（台阶用斜坡碰撞）、点光、冷色月光与 Glow；白色胶囊占位主角（1.7 米）可用 WASD 行走，镜头只沿 x 跟随并夹在 ±15.18 米。可用 `Godot --path Godot res://hub_city.tscn` 单独打开。
- 新增测试：
  - `tests/hub_city_capture.gd`（窗口模式）：左、中、右三机位截图到工作区 `art/hub-city/p1/`，208 个体块角点的 Camera3D 投影与设计稿透视公式对照，最大误差 0.0 像素，PASS。
  - `tests/hub_city_walk.gd`（headless）：用真实碰撞体探测 0.5 米可走网格，A* 寻路后让角色依次实际走到 7 个交互点，全部到达，高台上两点 y=1.2，PASS。
  - `data_system_test.gd` 增加主城数据检查，PASS（退出时有 “2 resources still in use” 提示，未确认是否本次引入）；`migration_smoke.gd` PASS（22,240 项房门检查）。
- 未做：移轴景深、像素贴图、主角像素精灵、与 `pc_hub_ui.gd` 页签面板的接线；安卓性能未测。

## 2026-12-18 · HD-2D 主城结构设计稿 v1（仅设计，未改游戏代码）

- 原因：计划把局外主界面从面板式改为 HD-2D 城镇场景。先定城市结构、镜头和功能落点，再做灰盒和建模。
- 工作区 `art/hub-city/design-v1.html`：暂名「霜渡城」，约 54 米宽、三屏横移。左屏刀匠工坊（兵刃）与演武场（招式），中屏回廊之门（地图、出发）、门前高台与余烬祭坛（传承），右屏悬赏告示板（目标）与藏经阁（典籍）。平面图、剖面和灰盒镜头预览由页面内同一组米制坐标生成，可调俯角、视场角、机位距离并实时显示纹素密度建议。
- 默认镜头：竖直视场 22°、俯角 24°、距目标 38 米，对焦面 1 米约 40 屏幕像素，环境贴图按 20 px/m；局内暂停仍用现有 `pc_hub_ui.gd` 面板。
- 已知约束：工程为 `gl_compatibility` 渲染器，不支持相机景深，景深需自写屏幕空间移轴着色器（待验证）。
- 验证：浏览器打开页面，无脚本错误（仅离线时 Google 字体加载失败），平面图、预览与剖面随滑块同步更新。

## 2026-12-18 · 局外主界面霜月剑士像素骨骼待机重制

- 从标题页进入「兵刃」时，旧版 2 倍放大使眼睛和衣褶细节丢失。使用本地 Qwen 2.1 参考图工作流，沿用原剑士发型、服饰和握刀姿态，弃用偏离角色的文生图候选。标题画面和左侧头像未改。
- 工作区 art/frost/2.png 经 See-through 拆为 21 层，pixel.py 修刀刃和眼睛，layers.py 分离飘带、马尾及闭眼层，rig.py 绑定 Blender 骨架。build/hub_idle.blend 内嵌贴图，pack.py 导出 Godot/assets/hub_idle 图集和元数据。pc_hub_ui.gd 初始化时预计算 8 列图集区域，按 1:1 播放 250×480、12 fps、4 秒循环，游戏内使用预渲染序列。
- 测试时鼠标停在 CONTINUE 会误进无存档提示。Godot/tests/hub_idle_capture.gd 在发送确认前固定初始菜单项及悬停位置。Godot 4.8 从 Main.tscn 进入主界面，960×600 截取 48 帧通过，检查首尾、吸气及眨眼帧，脚底 y=472，底部 40 行逐帧一致。art/frost/idle.gif 为实机截图预览。
- 同机同分辨率执行 hub_idle_capture.gd，成功运行的 48 帧截图总时间旧版 5.71 秒、新版 6.11 秒（含启动、写盘，单次，不能代表帧耗时）。无 mipmap 的 RGBA8 图集按宽×高×4 估算从 5.56 MiB 增至 21.97 MiB。未测低显存设备。

## 2026-12-18 · 主角3D模型减面（12万 → 1.5万三角面，已替换进 Godot）

- 原因：`Godot/assets/swordsman-armed-idle.glb` 主体 `Mesh_0` 有 119,575 个三角面、90,250 个顶点，带 20 根骨骼蒙皮，性能开销大。分析发现模型看起来"碎"并不是几何断开：在 1e-4 距离焊接后只剩 4 个连通部件；1849 块碎片和 57k 条开放边全部来自 AI 生成网格的 UV 分块，每块都单独复制了顶点。
- 做法（工作区 `art/retopo/`）：
  - `analyze.py`：统计各网格面数、连通块、开放边、权重组、贴图。
  - `decimate_keepuv.py`：先焊接重复顶点（UV 仍按面角保存，接缝不丢）→ 在骨骼修改器之前做塌陷减面 → 权重随减面插值，限制每顶点 4 根骨骼并归一化 → 导出 glb（含全部 20 个动作）。原 UV 与三张 1024 贴图原样沿用，无需重新烘焙。
  - 曾尝试"新 UV + 从高模烘焙"方案：减面后网格折角很多，Smart UV 切出 3000+ 个 UV 块，已放弃，脚本已删除。
- 产物：`art/retopo/out/keepuv_15000/swordsman-armed-idle_lod15000.glb`（14,997 三角面，导出顶点 18,679，约为原来的 1/8 面数、1/4.8 顶点）。8k 版本只用于比较，已删除。
- 验证：`compare_render.py` 渲染原模型 / 15k / 8k 的正、侧、背三视图，分别在绑定姿势和 `Slash_Right` 第 8 帧下对比。15k 版本外形、头发、围巾、面部贴图与原模型基本一致；8k 版本眼睛和脸部贴图明显变形，不建议用。
- 面部保护（评审意见：统一减到 15k 后眼睛仍有变形）：`decimate_keepuv.py` 新增面部分区。面部区域 = `head` 骨权重 > 0.5、朝前、贴图为肤色的面，加上离肤色面 1.2cm 以内的面（这样能把眼睛、睫毛一起圈进来，刘海大多排除在外），原模型中约 1 万面。减面修改器用顶点组控制：面部顶点权重 0.3，其余为 1，系数 1；总面数仍为 14,997。
  - 注意：Blender 减面修改器中权重为 0 的顶点会被完全锁死不减，面部给 0 时总面数超标到 18.7k，所以改用小权重。
  - 编辑模式的 `mesh.decimate` 只按面选择减面不可靠：导入的网格默认全选顶点，面部还是会被减掉，所以没有采用。
  - 结果：面部保留约 5.7k 面（统一减面时约 1.2k），面部特写中眼睛形状与原模型一致；头发、围巾的面数相应减少，近看棱角稍明显，全身视角可接受。系数 5 时身体棱角过重，没有采用。
  - 产物：`art/retopo/out/face_protect_15000/swordsman-armed-idle_lod15000_face.glb`。对比图在 `out/compare_face/`（面部特写）和 `out/compare2/`（全身）。
- 替换：`Godot/assets/swordsman-armed-idle.glb` 已换成面部保护版，原文件备份到工作区 `art/retopo/backup/swordsman-armed-idle_orig_120k.glb`。节点名（`Mesh_0`、`hand_R/Moonlit`）、材质名、贴图名和 20 个动作名都没变，`armed_motion.gd` 不用改；导入设置沿用原 `.import`。
- 验证：
  - `tests/armed_combat_scene.gd`（需用桌面渲染器，不能加 `--headless`）在替换前后都通过，退出码均为 0：10948 个刀身采样点，握把误差 0.0000px、刀尖误差 0.0001px，刃口对齐 1.0000；4 种攻击、蓄力、闪避、受击、死亡和恶魔瞬移检查全部 PASS。
  - 性能（Godot 4.8，30 个角色同屏播放 `Armed_Run`，关闭垂直同步，开启平行光阴影，预热 120 帧后取 1200 帧平均，各跑两轮；临时脚本和临时资源测完已删除）：

    | 指标 | 原模型 | 减面后 |
    |---|---|---|
    | GPU 渲染时间 | 0.647 / 0.708 ms | 0.512 / 0.501 ms（约 -25%） |
    | 整帧时间 | 0.918 / 0.977 ms | 0.885 / 0.920 ms |
    | 每帧图元数（含阴影 pass） | 3,021,996 | 2,012,916 |
    | 显存占用 | 102.6 MB | 30.3 MB |

  - 本机整帧时间主要花在 CPU 一侧，所以整帧只快了 4–6%；GPU 时间和显存下降明显，在显卡较弱的机器上收益会更大。
- 待办：在实际游戏场景里用 Profiler 再确认一次。

## 2026-12-18 · 局外主界面角色改为像素风待机序列帧

- 原因：主界面右侧的角色原来是一张静态立绘（`hub_hero_pc.png`），只有整张图上下浮动。本日先试过“各部件像素化后在 Godot 里逐像素平移”，评审意见是画面糊、不像像素风，手是黑的，呼吸一卡一卡，各部位各动各的，所以那一版已废弃（`hub_hero_rig.gd`、两个 shader 和 `assets/hub_rig/` 均已删除，从未提交）。
- 新流程（素材与脚本都在工作区 `art/`，经过三轮评审）：
  - 第一轮：高清平涂立绘 → 逐帧像素化。评审意见是“一团马赛克在动”。
  - 第二轮：图层先像素化，再按像素锁定渲染。评审要求改成原生像素风。
  - 最终版：
    1. 用千问 2.1 参考图生图，以平涂立绘为参考，生成原生像素风立绘（`art/menu-idle-px/ComfyUI_00102_.png`）。
    2. `pixel_grid.py` 检测 AI 像素画的伪像素网格（周期 6.25px），每格取中心众数色，还原成 163×244 的真实像素图。背景按“与画面边缘连通”来判定，被角色包围的背景空隙也挖掉，但刀刃高光保留（按周围是不是银灰色区分）。
    2b. `blade_fix.py` 重画刀身。还原后的刀身是断续的灰白杂点，现在拟合成一条直线，擦掉旧刀身，重画成 3 像素宽：刃口高光、刀身、刀背暗面三条色带，尖端收窄。刀身蒙版通过 `prepix_layers.py --force objects:blade_mask.png` 固定归刀层，跟着手一起动。
    3. 用 See-through 拆层（`art/swordsman-px-spine/`），只用来补被遮挡的部分。围巾按红色从原图单独抠成一层，放在上衣上面。
    4. `prepix_layers.py --native`：静止时每格最上层的图层直接换成原生像素，所以静止合成就是原图；没有图层覆盖的像素（鞋等）交给相邻的静止图层。
    5. `build_idle.py ... px`：最近邻 1:1 渲染。身体不旋转，只靠胸腔和脊柱纵向伸缩，让肩、头、手臂整体平移 1 像素来呼吸；围巾骨链波动。
    6. `pixelize_frames.py --px-palette`：吸附 32 色调色板，加外描边，脚底按实际像素定位。输出 `Godot/assets/hub_idle/hub_idle_sheet.png`（48 帧，每帧 123×247）。
- `Godot/pc_hub_ui.gd`：不再绘制 `TEX_HERO` 静态立绘，也去掉了整图浮动。改为读取 `hub_idle.json`，按 `anim_time` 播放序列帧，2 倍整数放大，脚底对齐 y=538，中线移到 x=700（`HERO_CX`），避开右上角“凡刃·未觉醒”牌子；血脉色调和光晕保持不变。旧的 `hub_hero_pc.png` 保留，但不再引用。
- 新增 `Godot/tests/hub_idle_capture.gd`：从 Main.tscn 进入主界面，冻结计时，逐帧截图。
- 验证：
  - Godot 4.8 在 960×600 下 `hub_open=true frames=48`。放大对比静止、吸气峰、眨眼三帧：手部明亮，围巾、下巴、腰带都没有裂缝。
  - 原生像素版：吸气峰值时，脸、围巾结、胸口、双手整体上移 1 像素，腰带和腿不动；放大检查静止帧和眨眼帧，没有白点、裂缝。
  - `data_system_test.gd`、`migration_smoke.gd`（22,240 项房门检查）均 PASS。
  - 绘制调用与旧静态立绘相同，都是 195 次，帧率 60。
- 未验证：
  - 左侧头像 `hub_hero_avatar.png` 还是旧角色。
  - 刀身反光这一版没有做。
  - Web 和 Android 导出未实测；序列帧图宽 6048 像素，没超过 Godot 的纹理上限，但移动端没有测试。

## 2026-12-17 · 恢复开始界面鞋底和指尖的接触阴影

- 复现方式：进入开始界面，观察左侧凉鞋与苔藓之间的空隙，以及右侧鞋底和撑地手指下方。人物抠像去除了投影，空背景的树枝轮廓也与原画不一致。
- 在 `Godot/Main.gd` 的 EmptyBg 和 TitlePortrait 之间加入静态 BranchContacts，从 `Godot/assets/title_bg_pc.png` 取回树枝和原画阴影，外围用顶点透明度渐隐。范围限定在原图 y ≥ 1120 的固定区域，保留现有背景、人物素材及动画着色器。
- 通过 Godot 4.8 的 Main.tscn 在 2304×1440 下按 0.2375 秒间隔对照修复前后各 17 帧。差异仅在树枝局部，双脚和指尖接触区、月亮、头顶星空、两侧树林与两条围巾之间的可见天空采样区跨帧均为零变化。另检查 960×600 截图，鞋底下方空隙已补齐，指尖阴影贴合。相同场景关闭和开启补片后，绘制调用从 14 次增至 15 次。未做手机真机验证。

## 2026-12-17 · 接入 PC 与手机端像素风开始界面与多级菜单

- `Godot/assets/title_bg_empty_pc.png`（由本地 ComfyUI 生成的纯净无人 2K 夜林背景）作为静态底层与 `Godot/assets/title_char_orig_pc.png`（基于原图经 ComfyUI BiRefNet 提取并做边缘溢色净化的 `2560×1440` 前景透明人物）叠加，配合 [title_pose.gdshader](Godot/title_pose.gdshader) 与 `Main.gd` `_update_title_pose()` 按 `3.8s` 周期驱动头胸呼吸、上臂/前臂/握刀手三级联动及围巾飘带行波，彻底锁死星空、月光与周围树影（PC 与手机端共用）。
- `Godot/Main.gd`：新增 `_is_pc_title()` 平台区分，并在标题阶段通过 `CONTENT_SCALE_MODE_CANVAS_ITEMS` 保留高分屏幕与字体锐利度（进局切回 `CONTENT_SCALE_MODE_VIEWPORT`）：
  - **PC 端**：左侧排布 `NEW GAME`、`CONTINUE`、`OPTION`、`EXIT` 四个全大写菜单项与左下角 `血脉传承 (T)` 入口；`OPTION` 在左侧暗部区域平滑滑入/淡入切换，支持显示模式、主音量、角色画面与语言（`OS.get_locale()` 启动自动适配）并实时更新设置文本。
  - **手机 / Android 端（含 `--touch`）**：沿用同款 2K 像素风夜林背景与 `Cold / Steel` 标题，左侧做平滑渐变暗化托底；主菜单与 `系统设置` 均采用无矩形边框的纯文字 + 图标 + 选中装饰排版，保留 `58–66px` 大触控高度与 `20–24px` 大字号并拉开纵向间距，点击时触发柔和背景光效、高光下划线与短暂缩放反馈；支持 `开始游戏`、`继续游戏`、`血脉传承`、`系统设置`（主音量 / 角色画面 / 语言 / 返回主界面）及 `退出游戏`，随语言切换实时更新中英文。
- 验证：
  - `Godot/tests/data_system_test.gd` PASS（含当前角色分层素材与 Shader 导入及 `Main` 场景实例化）。
  - 动画逐帧渲染检查（`verify_rig_anim.gd` 16 帧全周期）：围巾飘动、头胸呼吸、持刀手臂微晃均生效且底部树枝/凉鞋保持零偏移；早期桌面端与 `--touch` 手机端实拍核对主界面、二级设置页、中英文切换正常。
## 2026-12-19 · 主角 3D 模型换成完整源工程的 LOD15k 版（未提交）

- 源工程包 `protagonist_3d_source.zip` 原样存入 `Godot/tools/blender/protagonist_source/`（`01_current_game_lod15k` 15k 减面源工程、`02_highpoly_120k_with_actions` 原 120k 源工程、原始网格、减面脚本、设定图；该目录与 `Godot/tools/blender/` 各放了一份 `.gdignore`，避免 Godot 扫描 `.blend` 时因无 Blender 路径报错中断 `--import` 队列）。
- 游戏主角资产 `Godot/assets/swordsman-armed-idle.glb`：原 120k 高模（119,831 面 + 256 面刀，9.5MB）→ 换为 `01_current_game_lod15k/swordsman-armed-idle_lod15000_face.blend` 的 LOD15k（身体 14,997 面 + 刀 256 面，glb 4.75MB）。骨骼 20 根同名同静置姿态、`hand_R/Moonlit` 挂点与 7 段刀身材质、三张贴图（字节一致，原 .s3tc/.etc2 ctex 直接复用）、23 个动作名全部不变。
- 包内自带的 lod15k glb 未直接使用：它的动作按场景 fps=24 采样，把源工程里 0.8 帧一格的 30Hz 键丢成 24Hz（1 秒动作 25 键，原 31 键），快速挥砍弧线被削平（对比原 120k glb 最大偏差：Slash_Right forearm.R 76.7°、Charged_Left 50°、Spin/Wave 达 166~179°）。改为用 `Godot/tools/blender/reexport_protagonist_glb.py` 从源 .blend 重新导出（关键帧 x×1.25、场景 fps 30 → 31/25/16/73 键，30Hz），日志见 `Godot/tools/blender/protagonist_source/LOCAL_NOTES.md`。
- 验证：新 glb 与原 120k glb 逐帧对比 23 个 clip（60Hz 采样）最大位移 0.0000m、最大旋转 0.06°；用游戏同款像素管线（`armed_idle.gdshader`，320→80）渲染 28 个姿势（待机 4 向/行走/奔跑/转身/闪避/受击/倒地/四招普攻/蓄力/拔刀/蓄力前踏四向）对比：轮廓差 10~15 像素/格、内部像素中位差 0，其余为边缘抗锯齿 1 像素差（LOD 减面后包围盒小 0.4%）。`--headless --import` 重导 scn（3.69MB → 0.76MB）；`tests/data_system_test.gd` PASS、`tests/armed_combat_scene.gd` 全 PASS（10948 次刀身采样 grip 0.0000px / tip 0.0001px，cutting edge 1.0000），实机 combat contact sheet 正常。
- 派生工具同步：`Godot/tools/blender/build_slash_clip.py` 以新 lod15k 底座重跑 → `swordsman-slash-3d.glb`（3.95MB，`Slash_Released` 20 帧 blade_err 0.00°）与 `swordsman-ik-rig.blend`（17.7MB）已是 LOD15k 版本；已烘图集 `swordsman-charge-slash.png`（原 120k 底座）经新底座重烘 dir0 对比仅边缘 AA 差（约 100 像素/帧），`swordsman-charge-breath.png` 同理沿用，未重烘。
- 版本号 1.65（versionCode 66，`export_presets.cfg` 的 Android 与 Windows 预设同步），构建产物（APK 69,440,388B，较 v1.64 小约 2.9MB；EXE 146,088,112B）：两者内嵌的 `swordsman-armed-idle.glb-…scn` 均为新 756,696B 版（md5 `8750fac6…`），不含 `tools/`、`protagonist_source`。
  - `apk/冷刃回廊.apk`
  - `exe/冷刃回廊.exe`

## 2026-12-19 · 蓄力剑气「拔刀斩」重做：Blender 3D clip → 20 帧逆袈裟·贴地扫上撩斩（v1.64，versionCode 65，未提交）

- 动作重做（不再用过顶劈砍）：用 Blender 4.5 headless（`Godot/tools/blender/build_slash_clip.py`，在 `swordsman-armed-idle.glb` 骨架上建 IK 控制骨逐帧摆姿再烘成纯 FK）导出 `Godot/tools/blender/swordsman-slash-3d.glb` 的 `Slash_Released` clip（20 帧 @30fps，0.633s）。节奏：f0 对齐蓄力尾段（刀藏身后、微沉，格内已扣前踏位移）→ f1~f3 沉身下压、刀沿身后转到左下 → f4~f5 贴地扫到体侧下方（f4 刀竖直朝下 / f5 前下方）→ f6 上撩斩（松手后 0.30 进度＝剑气出手帧）→ f7~f10 撩到前上方定势（约 68°）→ f12~f16 收势 → f19 与 `Armed_Idle` 首帧对齐（像素差 1.05）。
- 烘焙管线改为「Blender 动作即唯一来源」：`Godot/tools/bake_swordsman_charge_slash.gd` 重写为运行时 `GLTFDocument` 读 glb 的 `Slash_Released` clip，用游戏同款像素着色器（`armed_idle.gdshader`，正交机位 size 2.733，320→80 像素格）逐帧渲染 8 朝向（一朝向一进程再 `stitch_charge_slash.py` 纵向拼接），不再自己解 IK。产出 `Godot/assets/swordsman-charge-slash.png`（1920×2560，8 朝向 × 20 帧）。
- `Godot/battlefield.gd`：`CHARGE_SLASH_FRAMES` 16 → 20，并更新释放动画注释。
- 验证：`tests/armed_combat_scene.gd` 全 PASS；实机抓帧朝右/朝左各 20 帧正常，剑气在松手后 tick99 / frame6 / prog 0.32 出手，与上撩斩同步。
- 版本号 1.64（versionCode 65，`export_presets.cfg` 的 Android 与 Windows 预设同步），构建产物：
  - `apk/冷刃回廊.apk`
  - `exe/冷刃回廊.exe`

## 2026-12-18 · 蓄力动画压到 45 帧加快 + 尾段循环 + 取消蓄力气焰（v1.63，versionCode 64，未提交）

- `Godot/battlefield.gd` 蓄力动画节奏：蓄满前把素材第 0~44 帧（`CHARGE_BREATH_CHARGE_FRAMES = 45`）线性压进 1.0 秒（等效 45fps，比之前 35fps 更快；第 35 帧「刀藏身后」定格提前到约 0.78 秒出现，第 44 帧在蓄满时收完）；满蓄之后从第 45 帧起按原 30fps 循环剩下的第 45~95 帧（`CHARGE_BREATH_TAIL_START = 45`，51 帧 ≈ 1.7 秒一圈）当尾段呼吸。移除 `CHARGE_BREATH_FREEZE_FRAME`。
- `Godot/run.gd` 判定前踏同步折算（动画提速到 45/30）：`CHARGE_LUNGE_START` 0.274 → 0.213、`CHARGE_LUNGE_DURATION` 0.531 → 0.413（0.213 秒起踏、0.626 秒踏完）。
- `Godot/battlefield.gd` 取消蓄力气焰：`_draw()` 不再调用 `_draw_charge()`，删除 `_draw_charge()` 与 `CHARGE_AURA_*` 常量（素材 `charge-aura-6f.png` 留在工程里未删）；蓄力期间只画脚下蓄力条 + 拔刀像素动画。
- `Godot/tests/armed_combat_scene.gd`：动画断言改为 45fps 映射；满蓄瞬间 `_charge_breath_frame() == CHARGE_BREATH_TAIL_START`（45），再按住 0.3 秒走到 54 帧（尾段 30fps 前进）。
- 版本号 1.63（versionCode 64，`export_presets.cfg` 的 Android 与 Windows 预设同步）。

## 2026-12-18 · 蓄力时禁止移动 + 蓄力中受击不播受击动画（v1.62，versionCode 63，未提交）

- `Godot/run.gd` 蓄力时不再能移动：移动分支的拦截条件加上 `player.charging`（`elif swing.active or player.charging or (attack and player.cooldown <= 0.0)` → `movement_input = Vector2.ZERO`、不移动），按住蓄力键期间按任意方向移动键都原地站定；原来「边走边蓄」的 Charge_Steps 步法不再触发。
- `Godot/run.gd::hurt_player()`：蓄力中受击（`player.charging`）不再置 `player.hurt = 1.0`——不切 3D Hurt 受击动画、不变红、不中断蓄力架势/前踏（拔刀像素动画继续）；受击保护照给：`player.invulnerable = 0.85`（0.85 秒无敌与红圈闪烁提示保留）、伤害扣血、`dodge_check` 清零与 `hurt_slowdown` 照旧；不在蓄力时受击行为不变。
- 测试 `tests/armed_combat_scene.gd`：`_charge()` 的「边走边蓄四向步法」段改成断言「蓄力时四个方向按移动键 `movement_delta == 0`、`movement_input` 清零、姿态仍是 Charge_Stand + 拔刀像素动画、贴图锚点钉在原格位」；`_reactions()` 的蓄力受击段改成断言「受击后仍是 Charge_Stand/拔刀像素动画、`player.hurt == 0`、掉血、`invulnerable > 0`、无敌期间第二次受击不掉血，松手后回 IDLE」。
- 版本号 1.62（versionCode 63，`export_presets.cfg` 的 Android 与 Windows 预设同步）。

## 2026-12-18 · 蓄力动画节奏与蓄力时间对齐（v1.61，versionCode 62，未提交）

- 原问题：拔刀蓄力动画素材 96 帧按 30fps 播是 3.2 秒，动作段到第 35 帧（1.17 秒）才「刀藏身后」定格，而蓄力 1.0 秒就蓄满（第 30 帧还在收势）、1.8 秒上限自动放出（只播到第 54 帧，55~95 帧永远看不到）。
- `Godot/battlefield.gd`：`_charge_breath_frame()` 改为按蓄力进度取帧——蓄满前把 0~`CHARGE_BREATH_FREEZE_FRAME`（35）帧线性压进 1.0 秒（等效 35fps），蓄满那一刻正好踩在定格帧；满蓄后从定格帧往后按原 30fps（`CHARGE_BREATH_TAIL_FPS`）播尾段呼吸，1.8 秒上限时到第 59 帧。移除不再使用的 `CHARGE_BREATH_FPS`。
- `Godot/run.gd`：判定前踏时间轴同步折算（动画提速 35/30）：`CHARGE_LUNGE_START` 0.32 → 0.274、`CHARGE_LUNGE_DURATION` 0.62 → 0.531（0.274 秒起踏、0.805 秒踏完），判定仍跟着画面里踏出去的身子走。
- `Godot/tests/armed_combat_scene.gd`：断言蓄满瞬间 `_charge_breath_frame() == CHARGE_BREATH_FREEZE_FRAME`、0.1 秒时帧号符合 35fps 进度。
- 版本号 1.61（versionCode 62，`export_presets.cfg` 的 Android 与 Windows 预设同步）。

## 2026-12-18 · 蓄力条移到人物脚下（v1.60，versionCode 61，未提交）

- `Godot/battlefield.gd` 新增 `_draw_charge_bar()`（`_draw()` 中 `run.player.charging` 时在 `_draw_charge()` 之后调用）：按住蓄力期间在人物脚下（影子正下方、与血怒条同位置：`pos + (-18, 15)`，36×5）画一条蓄力条，按 `charge_time / Run.CHARGE_TIME`（1.0 秒）填充，未满为青色 `#7fe7ff` 渐亮，蓄满变白并在外圈加一圈呼吸白框；松手/取消即消失；魔族蓄满转血怒后同位置接红色血怒条。死亡时不画。
- 版本号 1.60（versionCode 61，`export_presets.cfg` 的 Android 与 Windows 预设同步）。

## 2026-12-18 · 蓄力锁方向 + 出招期间禁用移动键 + 修正朝左蓄力气焰错位（未提交、未重新构建）

- `Godot/run.gd` 蓄力锁定方向：起手按住蓄力键那一帧按当前瞄准 `aim_point` 定住 `player.aim`（`if charge_held and can_charge` 且原本未蓄力时写入），之后蓄力期间不再随鼠标/触屏更新朝向（`player.aim = ...` 只在 `not player.charging` 时更新）。朝向、蓄力前踏位移 `charge_lunge_offset()`（按锁定朝向取 octant）与松手/超时放出的蓄力剑气方向都沿锁定方向。
- `Godot/run.gd` 出招期间不接受移动键：移动分支改为 `elif swing.active or (attack and player.cooldown <= 0.0)` 时 `movement_input = Vector2.ZERO`、不发生移动（`movement_delta = 0`）；招式自身的位移（突刺等）仍由 `update_swing` 驱动；招式收完后下一帧恢复移动；冷却中未出招时仍可正常走位。`Main.gd` 用「确认/攻击」键从主界面开局的那一下按住不算出招（`ui_confirm_latch`），避免一进关自动挥刀并锁移动。
- `Godot/battlefield.gd` 修正蓄力气焰错位：气焰改按「主角贴图格子」对齐（站着蓄力播拔刀像素动画时 `anchor = run.player.pos - run.charge_lunge_offset()`，和像素贴图同一格位锚点；边走边蓄时 `anchor = pos`），并加常量 `CHARGE_AURA_CENTER_FIX = 8.1` 把气焰素材自身偏格子中心左侧的轮廓（6 帧轮廓中点都在贴图 x=37 而非 40，横向 1.35× 后折合 −8.1 世界像素）补正到格子中心。改后 k0 朝右与原来一致（−1.1 px 不可见），k4 朝左气焰回正 +17.8 px 罩住主角，8 个朝向全部一致；脚底行 `CHARGE_AURA_FOOT_ROW = 53` 对齐格子内贴图脚底。
- 测试：`tests/armed_combat_scene.gd` 新增 `_input_rules()`（蓄力期间把瞄准转 90° 朝向/前踏位移不变、松手剑气方向为锁定方向；按下攻击 + 按右移 8 帧 `movement_delta = 0`、招式收完后移动恢复）；`tests/migration_smoke.gd::_test_swing_handoff` 改为「出招期间移动键不生效、收招后交接回走姿」。三套测试全部 PASS。

## 2026-12-18 · 蓄力动画换成「拔刀·刀藏身后」像素序列 + 蓄力特效换成满蓄气焰（v1.59，versionCode 60，未提交）

- 新增素材：
  - `Godot/assets/swordsman-charge-breath.png`：8 朝向 × 96 帧、每帧 80×80 的蓄力像素动画图集（1920×2560，24 列排帧、每朝向 4 行；帧号 = 列 + 行内偏移 × 24，朝向 k 对应瞄准角 k×45°）。用原生 3D 模型 + `armed_idle.gdshader` 像素管线逐帧烘焙，机位、锚点与 ArmedMotion 的 80×80 像素视图一致。
  - `Godot/assets/charge-aura-6f.png`：6 帧 80×80 的纯白气焰（B 站绿幕素材抠像压制版，峰值不透明度 50%，10fps 循环）。
- `Godot/battlefield.gd`：
  - 站着蓄力（`player.charging`、未移动、未受击/闪避/隐身）时 `_draw_player()` 改画 `swordsman-charge-breath.png` 的对应朝向帧；帧号 = `charge_time × 30fps`（0.32 秒起前踏下压转身，0.96 秒到「刀藏身后」定格，1.5 秒起腿部呼吸；蓄力时长上限 1.8 秒对应到第 54 帧）。朝向取 `_facing_row(player.aim)`。边走边蓄仍沿用 ArmedMotion 的四向 `Charge_Steps`（新序列是双脚钉地的原地架势，不能当步法用）。
  - `_draw_charge()` 移除原来的青色收拢光环、旋纹、瞄准箭头、扬尘与头顶蓄力条，改为只画满蓄气焰：`charge_time ≥ 1.0`（蓄满）后 0.3 秒内淡入、10fps 六帧循环、压在主角上层；横向 1.35×、纵向 0.95×，贴图第 53 行（脚底）对齐主角脚底。Classic 回退（无 ArmedMotion）时不画气焰。蓄力进度改由架势动作与气焰出现时机表达（触屏按钮的蓄力条仍保留）。
- `Godot/run.gd` / `Godot/battlefield.gd` 蓄力前踏的判定跟上位移：
  - 拔刀像素动画里的前踏是帧内身子（骨盆）往前送、80×80 格子不动，之前 `player.pos` 原地不动，画面踏出去了判定还留在原地。现按 8 个朝向实测骨盆的屏幕位移（`CHARGE_LUNGE_OFFSETS`，世界像素：朝右 (9.24, 0.70)、右下 (14.62, 2.82)、下 (11.26, 5.20)、左下 (1.08, 6.32)、左 (-9.66, 5.52)、左上 (-14.66, 3.38)、上 (-11.26, 1.16)、右上 (-1.48, 0.04)），在 `charge_time` 0.32~0.94 秒按 smoother 曲线（`charge_lunge_offset()`）把判定圆心推进去，撞墙/撞物被 `_move_player` 挡住。
  - 只在站着蓄力（播拔刀像素动画）时推进；边走边蓄、受击、闪避期间判定不动；松手/超时自动出招后位移保留（剑气起点、挥砍突刺都从踏出去的位置算），不回弹；换房间在 `_enter_room()` 里把蓄力与前踏位移一并清零。
  - `battlefield.gd`：只有拔刀像素序列的 80×80 贴图往回收 `run.charge_lunge_offset()` 钉在原格位（帧里身子本来就画在前踏后的位置，贴图锚点不动才和判定圆心 `pos` 重合）；影子、拖尾、速度线按 `pos` 画，气焰 `_draw_charge()` 的 `apex` 也改回 `run.player.pos`——前踏时影子跟着脚走、满蓄气焰围着前踏后的身子，不再钉在蓄力前的旧站位。
- `Godot/tests/armed_combat_scene.gd`：`_charge()` 增加断言：站着蓄力命中新像素动画（`_show_charge_breath()` 与帧号）、移动蓄力不触发、满蓄时到达保持帧（≥30）；起踏前判定不动、满蓄时判定前移 `CHARGE_LUNGE_OFFSETS[朝向]` 且绘制锚点钉在原格位、松手后判定留在踏出去的位置。
- 验证：`tests/armed_combat_scene.gd`（桌面渲染，刀刃采样 10948、全部 PASS）、`tests/data_system_test.gd`、`tests/migration_smoke.gd` 通过；逐帧截图核对 8 个瞄准方向的蓄力姿态、气焰位置与起始帧和待机姿态的衔接。
- 版本号 1.59（versionCode 60，`export_presets.cfg` 的 Android 与 Windows 预设同步），构建产物：
  - `apk/冷刃回廊.apk`（70 MB，`aapt2 dump badging` 确认 versionCode 60 / versionName 1.59）。
  - `exe/冷刃回廊.exe`（143 MB，Windows Desktop release）。


## 2026-12-17 · 普攻击杀敌人魔息 +1（v1.58）

- 新增魔息来源：使用普攻（普通挥砍与未蓄力剑气）击杀敌人时，每个击杀 **魔息 +1**；每道剑气按击杀数逐个 +1。
- 蓄力攻击（蓄力剑气）击杀不计入普攻击杀，不触发该魔息加成；影袭击杀同样不触发，保留自身魔息 +3 规则。
- 同步补充 `data_system_test.gd` 断言。
- 版本号 1.58（versionCode 59）。


## 2026-12-17 · 移除底部招式 UI + 剑气势恢复 100% 不透明度（v1.57）

- 游戏界面底部招式栏移除：`Godot/Main.gd` 不再调用 `_draw_moves()`，战斗 HUD 不再显示底部四格招式 UI。
- 剑气整体不透明度恢复 100%（`WAVE_OPACITY = 1.0`），保留 0.14 秒起始渐入与内外边缘羽化。
- 本次提交一并整合 v1.55 与 v1.56 的全部内容：四招与蓄力剑气 1 级解锁、气息达 60 即觉醒血脉、霜纹符仅龙族血脉掉落、剑气渐入与边缘羽化。
- 版本号 1.57（versionCode 58）。


## 2026-12-17 · 剑气表现调整：起始渐入 + 不透明度降低 + 边缘羽化（v1.56）

- 剑气起始渐入（`Godot/battlefield.gd`）：离刃后 0.14 秒内平滑渐入（`WAVE_FADE_IN`），不再瞬间满亮出现。
- 剑气整体不透明度降低 20%（`WAVE_OPACITY = 0.8`），拖尾、外层辉光、主体、碎光与出刃爆点统一生效。
- 剑气边缘羽化：`_blade_petal` 改为「透明内缘 → 亮脊 → 透明外缘」三层渐变三角带（10 段细分），两端收尖；移除原先硬边内芯弧线，保留中心亮脊与柔化辉光。
- 本次构建同时包含 v1.55 的全部改动：四招与蓄力剑气 1 级解锁、气息达 60 即觉醒血脉、霜纹符仅龙族血脉掉落。
- 版本号 1.56（versionCode 57）。


## 2026-12-17 · 招式全解锁 + 气息觉醒血脉 + 剑气道具限定龙族（v1.55）

- 普攻招式：`Godot/data/moves.json` 中月斩、突刺、环斩、剑气全部改为 Lv.1 解锁；剑气及蓄力剑气 1 级即可使用。
- 血脉觉醒改为气息阈值驱动：`Godot/run.gd` 新增 `BREATH_THRESHOLD = 60.0`，`add_breath` 后任一侧气息达到阈值立即觉醒对应血脉并弹出「血脉觉醒」横幅提示；移除 10 级觉醒判定。HUD 气息条阈值刻度与判断共用该常量。
- 道具池：`frost_talisman`（霜纹符）仅在觉醒龙族血脉后出现，未觉醒或魔族均不再刷出。
- 同步更新 `data_system_test.gd` 与 `data/README.md`。
- 版本号 1.55（versionCode 56）。


## 2026-12-17 · 母蛛阴影贴合地砖 + 取消 BOSS 受击动画（v1.54）

- 母蛛阴影（`Godot/assets/spiders/boss_shadow_soft.png`、`Godot/battlefield.gd`）：
  - 改为方形柔边贴图并固定 0° 绘制，边缘与房间地砖网格平行；显示尺寸 `side×2.85` 宽、`side×1.62` 高，横向覆盖蜘蛛腿展宽度，中心位于脚底上方 `r×0.22`，避免阴影顶到背部卵囊。
  - 保留受击（仅小怪）、扑击跃起放大变淡、死亡缩小淡出的阴影状态；BOSS 跳跃时阴影不再额外纵向漂移。
- 取消 BOSS 受击动画：`_draw_spider_sheet` 中 BOSS 受击时不再切换 Hit 图集，继续播放当前移动/前摇/扑击动画，仅保留受击提亮反馈；受击阴影也不再后退收缩。
- 版本号 1.54（versionCode 55）。


## 2026-12-17 · 母蛛卵囊改为腹部背部平铺满卵 + 合并远端主角 3D 动作（v1.53）

- 母蛛卵囊（`Godot/tools/build_spider_broodmother.gd`）：
  - 删除蛛网及旧的 4 层金字塔堆卵；改为贴合腹部椭球表面的单层交错卵阵，共 29 颗，范围覆盖腹部背部、两侧脚旁与尾部末端（按要求不考虑与腿部穿模）。
  - 每颗卵增加深色底托与更明显三档明暗，平铺后仍能分辨颗粒；移除旧 2D 卵贴图方案。
  - 母蛛 Walk/Hit/Death/Windup/Attack 五套八向图集全部重烘，逐帧检查 8 方向无边缘裁切。
- 合并 GitHub 远端 `840529a`：接入主角 3D 闪避、受击、倒地动作与结算返回标题界面等改动；`CHANGELOG.md` 双方记录均保留。
- 版本号 1.53（versionCode 54）。


## 2026-12-16 · 同步上游并验证 3D 主角动作

- 合入上游 `0f21412`。上游将胜利和失败结算统一改为返回标题界面，并加入魔族的 3D 残影。更新 `Godot/tests/armed_combat_scene.gd` 和 `Godot/tests/migration_smoke.gd`，验证结算后从标题重新开始、魔族隐身时保留残影，以及启动输入保护到期后可开局。
- Windows 桌面战斗回归通过四向倒地接地和 10,948 个刀刃采样。迁移冒烟通过 22,176 项房门检查，数据系统测试通过。

## 2026-12-16 · 修正 3D 倒地浮空感

- 触发方式为开启 3D 显示后受到致命伤。旧倒地动作以围巾的最低点对齐地面，抬高了人体，阴影还有额外的屏幕纵向偏移。重新烘焙倒地动作，以身体网格作为接地基准，沿地面摊开围巾。`armed_motion.gd` 和 `battlefield.gd` 将倒地阴影投到同一地面，并沿身体方向展开。
- Windows 正式战斗场景检查四个朝向的倒地高度和轮廓与阴影接触，迁移冒烟覆盖 22,176 项房门。放大实拍位于工作区 `art/style-test/armed-reactions/DefeatGrounding.png`。触屏、Web 和 Android 待实测。
- RTX 4080 SUPER 按上一版相同房间及进度复测，每轮 480 帧。3D 刷新至渲染完成耗时中位数为 0.636–0.642 ms，P95 为 0.802–0.829 ms。

## 2026-12-16 · 接入 3D 闪避、受击和倒地

- `Godot/armed_motion.gd`、`Godot/battlefield.gd` 和主角 GLB 接入短冲刺起步及收步、受击后仰和倒地定格。无移动输入时闪避采用起步瞄准方向，收步后保留该朝向。受击可暂时接管蓄力或挥刀的显示，沿用原战斗规则。倒地后的阴影跟随髋部，结算画面保留终帧，重开恢复持刀待机。魔族隐身沿用残影，F6 可切回经典显示。
- Blender 工程、导出脚本和游戏实拍分解图位于工作区 `art/style-test/armed-reactions/`。Windows 正式场景回归覆盖冲刺接招、受击时恢复持刀挂点、蓄力中受击、四个朝向倒地、重开、魔族隐身及经典显示，并重跑四招和 10,948 个刀刃采样。迁移冒烟通过 22,176 项房门检查。待审阅动作观感，触屏、Web 和 Android 待实测。
- RTX 4080 SUPER 同房间重复采样闪避、受击和倒地进度，关闭垂直同步及帧率上限，经典／3D 各两轮、每轮 480 帧。刷新至渲染完成耗时中位数为 0.444–0.454／0.626–0.664 ms，P95 为 0.521–0.591／0.831–0.867 ms。


## 2026-12-16 · 母蛛卵囊放大并蠕动 + 扑击撞边立即停住（v1.52）

- 虫卵强化（`Godot/tools/build_spider_broodmother.gd`）：
  - `EGG_SCALE` 1.42→1.76，卵粒整体放大一圈，卵色提亮（`#fff3dc` / `#f0d4a6`），背上卵囊更醒目；蛛丝同步外移到卵囊表面。
  - 骨架新增 `eggs_l` / `eggs_r` 左右两根卵团子骨骼，卵粒按左右分配权重并加入反向扭动/交替鼓缩轨道；`eggs` 主骨骼保留整体呼吸脉动、上下起伏与摇摆，Walk/Windup/Attack/Hit/Death 五套动画均带卵囊运动。
  - 母蛛五套八向图集全部重烘；烘焙取景 ortho 4.0→4.5 并微调 Attack 幅度，保证放大卵囊后所有帧无裁切。
- 扑击撞边停止（`Godot/run.gd`）：
  - Enemy 新增 `pounce_stuck`，触发扑击与进入俯冲时重置。
  - `_pounce_move` 删除撞墙后沿切线滑行的分支：当一帧实际位移不足预期 90%（斜向撞底边/侧边时 `move_circle` 会放行另一轴，45° 只剩 70.7%）即判定撞边，立即原地停住并清空冲量/击退，剩余俯冲时间原地收势；`charge_angle`/`facing` 仍保持锁定。
- 版本号 1.52（versionCode 53）。
- 验证：地图底边 45° 斜扑与正下扑、侧墙 45° 斜扑，撞边后 `pounce_stuck=true` 且之后 25 帧位移均为 0；五套图集 8 方向全部帧无边缘裁切。


## 2026-12-16 · 母蛛扑击改回起手锁定，整招期间方向不变（v1.51）

- `Godot/run.gd` `_charge`：撤掉 v1.50 的“蓄力期间跟踪主角、蓄力结束才锁定”机制，恢复到从前的起手锁定——扑击触发（phase 0→1）时就把 `charge_angle` 与 `facing` 对准主角并锁定，蓄力、俯冲、收势硬直全程不再修改方向。
- 保留 v1.50 的方向保护：俯冲阶段直线位移不受击退影响；`_pounce_move` 撞墙滑行只改位置不改方向；BOSS 在 phase 1~3 跳过通用朝向更新；非扑击阶段朝向只跟随主动靠近方向，受击击退不会翻转朝向。
- 验证：起手方向朝右后，蓄力中主角移到下方并施加受击、俯冲中主角绕后+700 击退冲量、收势阶段主角再换位，`charge_angle` 与 `facing` 均保持不变。
- 版本号 1.51（versionCode 52）。


## 2026-12-16 · BOSS 扑击方向锁定 + 阴影随形态变化 + 跃起更高（v1.50）

- `Godot/run.gd` 扑击方向：
  - 母蛛蓄力（phase 1）期间每帧面向并跟踪主角；蓄力结束进入俯冲（phase 2）的瞬间才把方向取整到八向并锁定 `charge_angle` 与 `facing`，整个俯冲过程不再转向。
  - `_pounce_move` 撞墙切线滑行只改位移，不再改写 `charge_angle` / `facing` / `impulse`（取代 v1.49 中“把方向转到滑行方向”的做法）。
  - phase 2 运动强制沿锁定方向直线俯冲，不受受击击退/冲量影响；phase 1~3 跳过通用朝向更新，防止受击/击退把朝向翻过去。
  - 母蛛非扑击阶段朝向只跟随主动靠近方向，受击击退不会把朝向翻成背对主角，修复“受击后扑击屁股对着主角”。
- `Godot/battlefield.gd` 阴影：
  - 普通状态阴影位置不变；受击时阴影沿后退方向跟随身体后缩并略收；扑击跃起时阴影随高度曲线放大（最大 +40% 宽 / +32% 高）并变淡；死亡时阴影随身体塌陷缩小淡出。
- 扑击跃起更高：`build_spider_stalker.gd` / `build_spider_broodmother.gd` 的 Attack 关键帧第 2、3 行提升高度（0.34→0.40、0.40→0.70，且不超过图集上边界无裁切），小怪与母蛛 Attack 图集已重建重烘。
- 版本号 1.50（versionCode 51）。
- 验证：无头模拟——蓄力中改主角方向会跟踪、进入 phase 2 后主角瞬移反向+施加 900 击退冲量，方向与朝向保持不变并直线位移 180px；受击后不再因击退翻转朝向；三态截图确认阴影变化，Attack 图集 8 方向顶部无裁切。


## 2026-12-16 · 修复 BOSS 扑击撞边急停：改为沿边缘切向滑行漂移（v1.49）

- 原因：扑击 `phase==2` 撞到地图边缘时位移被 `move_circle` 挡住，触发普通敌人的“被阻挡→侧身绕行”逻辑（`avoid_time=1.0`、`avoid_dir` 切成 1.15× 慢速），且正面撞墙时 `move_circle` 的两个轴分量都无法前进，扑击剩余 0.5s 位移被直接吞掉。
- `Godot/run.gd`：新增 `_pounce_move(enemy, step)`——BOSS 扑击阶段若完整位移被挡住超过 28%，按垂直于俯冲方向的切向尝试同长度位移（双向取走得通的一侧），成功则把 `charge_angle`、`facing`、`impulse` 转到滑行方向继续俯冲，剩余时长内沿边漂移；两方向都不通则停住。`update_enemies` 在扑击阶段跳过普通绕行检测，不再把冲势切成慢速绕行。
- 版本号 1.49（versionCode 50）。
- 验证：`data_system_test` PASS；无头模拟 BOSS 距右墙 75px 正对墙俯冲：`phase==2` 全程 `avoid_time=0`，路径长 247px（原约 75px 止步），沿墙切向滑行 Y 位移 76.5px 后停在边缘。


## 2026-12-16 · BOSS 阴影改为运行时软渐变贴图（v1.48）

- 撤销 v1.47 烘焙进图集的做法：母蛛 Walk/Hit/Death/Windup/Attack 五套八向图集重新以**无烘焙阴影**参数烘焙。
- 新增 `Godot/assets/spiders/boss_shadow_soft.png`（192×128 径向渐变椭圆，平滑衰减，最深 α≈0.78，暗部色 `#040A09`）。
- `Godot/battlefield.gd`：`_draw_spider_sheet` 对 BOSS 在角色下方先画这张软阴影贴图（显示尺寸 `side×1.95` × `side×0.78`，位置 `pos + (-sw/2, r×0.02)`，紧贴身体与脚掌下方），随死亡淡出；小怪沿用原动态椭圆阴影。
- 版本号 1.48（versionCode 49）；APK/EXE 已构建交付。


## 2026-12-16 · BOSS 阴影改为烘焙进八向图集（v1.47）

- `Godot/tools/bake_spider_frames.gd`：新增 `--bake_shadow=1`，像素化降采样后对每一帧做 2D 阴影合成 `_composite_shadow`（宽扁椭圆：中心格内 `0.5, 0.775`，半径 `0.315 / 0.110` 格，深墨绿 `#08120F`、核心 α0.50、边缘柔化，画在角色像素下层）。
- 用 `--bake_shadow=1 --profile=boss` 重新烘焙母蛛全部 5 套八向图集：`broodmother_walk / hit / death / windup / attack`，阴影随帧自带（受击/死亡/前摇/扑击同样带阴影，整体淡出时一起淡出）。
- `Godot/battlefield.gd`：移除 BOSS 运行时 `_draw_local_shadow` 调用（只给小怪保留动态阴影），避免叠两层。
- 版本号 1.47（versionCode 48）；APK/EXE 已构建并交付。


## 2026-12-16 · BOSS 朝向迟滞防鬼畜 + 阴影放大柔化（v1.46）

- `Godot/run.gd` 朝向去抖：`update_enemies` 取整前保留 `raw_motion`，朝向更新改为带迟滞——未取整移动方向偏离当前朝向超过 30°（点积 < 0.866）才切换到新的八向行；目标压在 45° 分界线上逐帧临界抖动时不再两行来回跳。母蛛扑击对齐判断改用未取整的玩家方向与朝向点积 > 0.924（±22.5°），避免八向取整临界闪烁。
- `Godot/battlefield.gd` 阴影：BOSS 改用两层扁宽软阴影（外圈 `side×0.95 / 0.32` α0.30 + 内圈 `side×0.62 / 0.22` α0.16），中心下移到身体下方 `r×0.52` 覆盖八腿投影范围；小怪阴影保持原样。
- 版本号 1.46（versionCode 47）。
- 验证：`data_system_test` PASS；无头模拟玩家在 22.5° 分界线附近每帧 ±1.2px 抖动 90 帧，BOSS 朝向切换 0 次；Xvfb 游戏内截图确认四朝向 BOSS 阴影自然、贴地、不再是一小块。
- APK/EXE 已重新构建并交付。


## 2026-12-16 · 卵囊母蛛出招逻辑调整：取消弹幕、八向对齐才扑击（v1.45）

- `Godot/run.gd`：卵囊母蛛（ranged 变体 1）不再调用 `_ranged_boss` 放弹幕，改为慢速向玩家靠近（冲刺冷却期 0.95 倍速 / 狂暴 1.15 倍速）。
- 扑击触发条件：冷却到点 + 距离 34~300px + **玩家正好落在母蛛当前八向朝向扇区内（±22.5°，八向点积 > 0.92）** 才进入蓄力；触发瞬间把 `facing` 和 `charge_angle` 都设为朝玩家方向的八向（面朝主角才扑），之后照旧 0.70s 蓄力 → 245px 俯冲 → 落地砸击 → 0.75s 硬直。
- 版本号 1.45（versionCode 46）。
- 验证：无头模拟——背对玩家 90 帧 `phase=0` 不触发、`bullets=0`；转向玩家后立即 `phase 0→1`，`charge_angle=-180°`（正对玩家），俯冲 245px、`slam_time=0.30`，全程无弹幕。`data_system_test` PASS。


## 2026-12-16 · 卵囊母蛛新增扑击流程（蓄力→俯冲→砸击→硬直）（v1.44）

- 原因：蛛巢主题 `_boss_variant()` 固定返回 1（远程弹幕变体），BOSS 走 `_ranged_boss` 只放弹幕；旧扑击只靠一次衰减冲量，实际位移仅约 70px，也没有落地砸击判定。
- `Godot/run.gd`：
  - `Enemy` 新增 `pounce_time`（攻击间隔计时，初始 2.4~3.6s）与 `slam_time`（砸击特效计时）。
  - 卵囊母蛛（`spider_boss := boss and variant == 1`）平时边走位边放弹幕；`pounce_time` 到点且玩家在 360px 内时进入 `phase=1` 蓄力前摇 0.70s（锁定方向），之后 `phase=2` 扑击、`phase=3` 落地硬直 0.75s，结束后回到弹幕循环。
  - `_charge`：BOSS 在 `phase=2` 期间持续以 `360 ×（1.25 狂暴）` 速度沿锁定方向真实俯冲 0.5s（实测位移约 245px），并保留起步冲量；`phase=2→3` 时若为砸击调用 `_boss_slam`。
  - `_boss_slam`：落地半径 `radius × 3.3` 内造成 `1.15×`（狂暴 `1.35×`）伤害并提示“砸击”。
- `Godot/battlefield.gd`：
  - 落地砸击按 `slam_time` 绘制两圈金色扩散冲击环 + 八方向尘线；`phase==3` 显示 Attack 第 5~6 帧收势硬直。
  - 重写 Attack 6 帧：蓄势下压 → 蹬地起跳前探 → 腾空俯冲 → 落地重砸（压低、头朝下、前腿砸地、后腿蹬开）→ 回弹 → 归位；重新烘焙 `stalker_attack_atlas.png` / `broodmother_attack_atlas.png`。
- 版本号 1.44（versionCode 45）。
- 验证：无头模拟 BOSS 从 `pounce_time` 触发：`phase 0→1→2→3→0`，pounce 阶段 0.52s 位移约 245px，`slam_time=0.30` 正常写入，之后 6.48s 再次进入蓄力；Xvfb 游戏内截图确认蓄力红线、俯冲姿态、金色砸击冲击环与收势姿态正确。


## 2026-12-16 · 第五步（2/2）：蜘蛛前摇 Windup 与扑击 Attack 动画（v1.43）

- `Godot/tools/build_spider_stalker.gd` / `build_spider_broodmother.gd`：两个模型新增 `Windup`（4 帧 @12fps，非循环：身体后缩下压、前半身微抬仰头，前两对腿高高抬起张开，后两对腿撑地蓄力）与 `Attack`（6 帧 @12fps，非循环：前压俯冲、身体先跃起再砸下，前两对腿向前下方抓咬、后两对腿向后蹬；BOSS 卵囊随动作滞后摆动），重新导出两个 glb。
- 八向烘焙（`--dirs=8 --loop=false`）：`stalker_windup_atlas.png`（64×4 帧）、`stalker_attack_atlas.png`（64×6 帧）、`broodmother_windup_atlas.png`（256×4 帧）、`broodmother_attack_atlas.png`（256×6 帧）。
- `Godot/run.gd`：`Enemy` 新增 `attack_time`（远程 BOSS 射弹、施法者出手后 0.35~0.5s 的挥击动作计时），每帧递减；远程 BOSS 开火与 CASTER 射弹命中时写入。
- `Godot/battlefield.gd`：`_draw_spider_sheet` 接入 Windup/Attack 图集，状态优先级 死亡 > 受击 > 前摇 > 扑击 > 走路：`phase==1`（冲刺怪/近战 BOSS 蓄力）与 `telegraph>0`（施法前摇）播 Windup 并停在蓄力末帧；`phase==2`（冲刺扑击）与 `attack_time>0`（远程出手）播 Attack；其余按走路循环。蓄力红线/前摇弧提示保留。
- 版本号 1.43（versionCode 44）；仍未提交 Gitee（等待用户确认提交）。
- 验证：`data_system_test` PASS；Xvfb 游戏内截图 BOSS 蓄力/扑击与小怪前摇/扑击/出手姿态正确。


## 2026-12-16 · 第五步（1/2）：蜘蛛受击 Hit 与死亡 Death 动画（v1.42）

- `Godot/tools/build_spider_stalker.gd` / `build_spider_broodmother.gd`：两个模型都新增 `Hit`（2 帧 @15fps，身体被顶退下沉侧倾、八腿缩一下再回弹）与 `Death`（6 帧 @12fps，身体侧翻沉地、八腿先外张再蜷缩收拢；母蛛卵囊子骨随倒伏摆动）两条非循环动画，重新导出 `stalker.glb` / `broodmother.glb`。
- 八向烘焙（`--dirs=8`，`--loop=false`，行=朝向、列=帧）：`stalker_hit_atlas.png`（64 格 × 2 帧）、`stalker_death_atlas.png`（64 格 × 6 帧）、`broodmother_hit_atlas.png`（256 格 × 2 帧）、`broodmother_death_atlas.png`（256 格 × 6 帧）。
- `Godot/run.gd`：`Enemy` 新增 `hurt` 字段；`damage_enemy` 每次受击置 `hurt = 0.22`，`update_enemies` 每帧递减。
- `Godot/battlefield.gd`：`_draw_spider_sheet` 增加 Hit/Death 图集参数，状态优先级 死亡 > 受击 > 走路：`hp<=0` 按 `1 - death/0.5` 取死亡帧、最后 0.12s 才淡出（不再提前缩小消失）；`hurt>0` 按受击时间取 Hit 两帧并叠加提亮闪白；其余按走路循环。小怪与 BOSS 共用。
- 版本号 1.42（versionCode 43）；仍未提交 Gitee、未重新构建 APK/EXE（等待用户确认）。
- 验证：`data_system_test` PASS；Xvfb 游戏内截图两只母蛛（受击 / 死亡）与三只小蜘蛛（受击 / 死亡早段 / 死亡后段）状态帧正确。


## 2026-12-16 · 小怪避让 + 第四步：BOSS 卵囊母蛛八向烘焙接入（v1.41）

- `Godot/run.gd` 小怪避让：
  - `update_enemies` 中非 BOSS 敌人加入软避让 `_separation_push`（间距小于期望间距时按反方向加权修正移动向量）与移动后硬分离 `_resolve_enemy_overlap`（重叠时各推一半并用 `dungeon.move_circle` 防止被推进墙里），避免小怪追人时模型叠在一起。
  - 期望间距按体型换算 `_enemy_spacing_ratio()`：蛛巢主题 2.5 倍半径和，其余主题 1.15 倍。
  - 临时测试：8 只蜘蛛围追 300 步最小间距比 2.17（阈值 2.25），基本不重叠。
- 第四步 BOSS 卵囊母蛛：
  - 新增 `Godot/tools/build_spider_broodmother.gd`：程序化生成大号母蛛 `assets/spiders/broodmother.glb`（26 骨骼：body + 八腿×3 节 + 卵囊子骨骼 `eggs`；Walk 10 帧 @10fps）。按用户反馈"作为 BOSS 可以更精细"做了细化：八腿张开角度加大露出完整轮廓，腿节加浅色膝环、硬刺、尖细跗节与关节球；头胸部加背甲脊线，八只红眼带深色眼窝，螯肢加弯毒牙与触肢，腹后加纺绩器；腹部改为面片上色的四道人字背纹（不再叠外壳防闪烁）；卵囊增至 23 颗带斑点/底阴的卵粒并缠绕 4 条蛛丝。
  - BOSS 烘焙配置升到 `grid 256 / render 1024 / display 512`，用 `bake_spider_frames.gd --dirs=8 --profile=boss --frames=10 --fps=10` 烘焙 `assets/spiders/baked/broodmother_walk_atlas.png`（8 行 × 10 帧，256 格），`battlefield.gd` 的 `BROOD_CELL` 改 256、锚点 `[128, 158.72]`。母蛛配色按用户参考图改为黑金琥珀主题：近黑褐躯干与腿节、琥珀金腿节环带（腿节/胫节各两道窄环）、琥珀人字背纹与关节、琥珀色眼、米金卵粒与暗金底阴、米白蛛丝；BOSS 提亮系数改为独立的 `Color(1.04, 1.02, 0.96)`。（此前试过红紫配色，用户觉得与背景不搭已替换。）
  - `Godot/battlefield.gd`：合并为通用 `_draw_spider_sheet()`，小怪与 BOSS 共用八向图集绘制（行=朝向、列=走路帧）；BOSS 用 `BROOD_SHEET`、放大系数 3.0、节点半径系数 2.9、描边/受击淡出与阴影保留；删除旧的 `SPIDER_BROOD` 三帧贴图、`SPIDER_BOB` 与 `_spider_footfalls`。
- 修复 BOSS 残影：`_draw_spider_sheet` 去掉了四方向偏移的半透明淡描边层（小怪 1.6px 还行，BOSS 偏移达 4.6px 又叠 4 层，放大后看成重影/残影）；烘焙帧本身已带 1px 墨线描边，删掉后边缘清晰。
- 版本号 1.41（versionCode 42）；按用户要求**暂未提交 Gitee、尚未重新构建 APK/EXE，等待确认**。
- 验证：Xvfb 游戏内截图 6 只朝向不同的母蛛，左右/斜向/上下朝向正确，卵囊与红眼清晰可辨，体型明显大于小怪。


## 2026-12-16 · 第三步：小怪蜘蛛八向绘制与八向移动接入（v1.40）

- `Godot/run.gd`：
  - 敌方移动去掉蛛巢专属的十字取整 `_snap_cardinal`（已删除），蜘蛛与其他敌人统一走 `_snap_octant`（45° 步进八向，斜向速度保持不变）；`enemy.facing = motion / pace` 因此天然落在 8 个方向上。
  - `Enemy` 新增 `walk_time` 字段，每帧 `+= dt * stride`，作为八向序列帧 12fps × 8 帧的时间轴（停住回到第 0 帧）。
- `Godot/battlefield.gd`：
  - 新增 `STALKER_SHEET` 图集常量与 `_draw_stalker_sheet()`：行号 `posmod(roundi(facing.angle() / (TAU/8)), 8)` 取朝向（0=右, 2=下, 4=左, 6=上），列号 `int(walk_time * 12) % 8`；不再镜像 `flip`、不再沿用旧侧姿；保留阴影、蓄力/攻击前摇提示、受击/死亡淡出与四向淡描边；去掉旧的脚掌假影子。
  - 烘焙帧在 64 格中实际内容约占 72%，显示框放大为 `body = side * 2.6`，锚点 `[32, 39.68]` 对齐 `enemy.pos`；敌人色相混合从 0.45 降到 0.25，保持烘焙的灰绿体色。
  - BOSS 分支（`SPIDER_BROOD` 与 `SPIDER_BOB`）原样保留，第 4 步再替换。
- 版本号 1.40（versionCode 41）；按用户要求**暂未提交 Gitee，等待确认**。
- 验证：
  - `tests/data_system_test.gd` PASS。
  - 临时棋盘测试：对角追逐 120 步 `enemy.facing` 角度均为 45° 整数倍，只出现 0°/45° 两档。
  - Xvfb 游戏内截图：蛛巢深渊房间摆放 8 只朝向不同的蜘蛛，各行贴图朝向正确、大小与旧贴图观感相当、清晰可辨。
  - 注：`tests/migration_smoke.gd` 在无头/Xvfb 下仍报旧的输入类失败（Start input failed 等），与本次改动无关。


## 2026-12-16 · 蜘蛛八腿步态按新规律重写（不改游戏版本）

- `Godot/tools/build_spider_stalker.gd`：新增 `LEG_GAIT` 表，腿命名 L1..L4 / R1..R4（从前到后）：
  R1/L1 左右反相（像人走路）；R4/L4 与 R1/L1 同频、摆动方向相反、推后 1 帧；R3/L3 与 R1/L1 状态一致推后 2 帧；R2/L2 与 R4/L4 状态一致、比 R4/L4 再推后 1 帧（共 2 帧）。
  抬脚 `max(0,sin)`、前后摆 `-cos`（反向腿 `+cos`），抬脚时胫节屈起。
- 重新导出 `assets/spiders/stalker.glb`（25 骨骼 + Walk）并重烘焙八向 `assets/spiders/baked/stalker_walk_*`（8 向 × 8 帧）与 `preview_stalker_8dir.mp4`。
- 文档 `docs/蜘蛛三渲二资产规格-v2.md` 增加 3.1 八腿命名与步态表。
- 未改游戏内绘制与版本号。


## 2026-12-16 · 八向蜘蛛：规格 v2 与八向烘焙（第 1 步重做，不改游戏版本）

- 新增 `docs/蜘蛛三渲二资产规格-v2.md`（v1 标记被取代）：推翻四向+左右镜像/上下沿用规则，改为 **八向移动**——方向索引 d0..d7 顺时针（右/右下/下/左下/左/左上/上/右上，每 45°），模型头朝 -X，第 d 向绕 Y 旋转 `180° - d*45°` 烘焙；运行时 `row = posmod(roundi(angle/(TAU/8)), 8)` 取行，不镜像；速度方向 8 向取整（斜向归一化）。
- `Godot/tools/bake_spider_frames.gd`：新增 `--dirs`（默认 8）：逐方向旋转模型烘焙，图集改为 8 行 × frames 列，单帧命名 `<out>_d<dir>_<frame>.png`，meta 写入 `dirs` / `dir_order` / `row_is_direction: true` / `mirror_for_right: false`。
- 用现有 `assets/spiders/stalker.glb`（8 腿 25 骨骼）实测烘焙：8 向 × 8 帧 = 64 张单帧 + `512×512` 图集 + meta；生成 `preview_stalker_8dir.mp4` 预览。
- 未改动 `battlefield.gd`，未改版本号（游戏内仍是旧四向蜘蛛，第 3 步接入）。
- 验证：八向图集逐行核对头朝向正确；预览视频逐向抽帧核对（右→右下→下→左下→左→左上→上→右上）无镜像复用。


## 2026-12-16 · 小怪蜘蛛改为八条腿（第 2 步修正，不改游戏版本）

- `Godot/tools/build_spider_stalker.gd`：按蜘蛛真实形态改为 8 条腿（每侧 4 条，slot 前/中前/中后/后），骨架 25 根骨骼（`body` + `leg0..7_{coxa,femur,tibia}`）；`Walk` 改为交替四足步态：左0+左2+右1+右3 ↔ 左1+左3+右0+右2 两组交替抬落。
- 重新导出 `assets/spiders/stalker.glb`（含 25 骨骼与 Walk）并烘焙 `assets/spiders/baked/stalker_walk_*`（8 帧，cell 64，display 128，meta bones=25）。
- 未改游戏内绘制与版本号。
- 验证：GLB 重导后 meta bones=25；8 帧图集透明底、帧间抬腿有差异；已生成 `preview_stalker_walk.mp4` 预览。


## 2026-12-16 · 小怪蜘蛛 3D 骨架与走路动画（第 2 步，不改游戏版本）

- 新增 `Godot/tools/build_spider_stalker.gd`：程序化生成小怪蜘蛛（头朝 -X、身体中心在原点）——低面数平直着色网格（头胸部/腹部/腹背三条浅色横纹/螯牙/红眼 + 6 条腿各 3 节棱柱与关节球）、`Skeleton3D` 19 根骨骼（`body` + `leg{0..5}_{coxa,femur,tibia}`）、蒙皮 `Skin`、`AnimationPlayer` 的 `Walk`（8 键循环，长度 8/12 秒，三角步态：左前+左后+右中 ↔ 右前+右后+左中交替抬腿、前后摆、胫节屈伸，身体两次起伏）。
- 产出 `Godot/assets/spiders/stalker.glb`（含骨架与 Walk 动画）与可编辑源 `stalker_rig.tscn`。
- 用 `tools/bake_spider_frames.gd --profile=small --frames=8` 烘焙出 `assets/spiders/baked/stalker_walk_000..007.png`、`stalker_walk_atlas.png`、`stalker_walk_meta.json`（bones=19，cell=64，display=128）。
- 修 `tools/spider_pixel.gdshader` 色阶改为取档位中点（原向下取整会让橄榄绿偏成荧光绿）；`spider_pixel.gdshader` 默认色阶 8。
- 导出 GLB 前调用 `Skeleton3D.reset_bone_poses()`：glTF 导出读的是 pose 而非 rest，否则全部骨骼落在原点。
- 未改动 `battlefield.gd`，未改游戏版本号。
- 验证：GLB 重新导入后 `bones=19`、动画列表 `["Walk"]`；烘焙 8 帧帧间腿部抬落有差异、图集连续、透明底正常；临时调试脚本已删。


## 2026-12-16 · 蜘蛛三渲二规格与离线烘焙工具（不改游戏版本）

- 新增 `docs/蜘蛛三渲二资产规格-v1.md`：定稿 3D→2D 烘焙管线（正交 45° 俯视、4x 超采样、1 输出像素 = 2 屏幕像素）、`small`（64 格/显示 128）与 `boss`（128 格/显示 256）两档规格、只烘焙左向+运行时镜像/上下沿用上次朝向、锚点 `[grid/2, grid*0.62]`、动画命名（Walk/Idle/Windup/Attack/Hit/Death）与文件路径约定。
- 新增 `Godot/tools/bake_spider_frames.gd` 与 `Godot/tools/spider_pixel.gdshader`：读取 .glb/.tscn 模型与 AnimationPlayer clip，离线输出单帧 PNG、横向图集 `*_atlas.png` 与 `*_meta.json`；降采样着色器做 4x4 alpha 加权平均、α<0.40 透明、邻格描墨线、5 级色阶。
- 未改动 `battlefield.gd` 的 `_draw_spider`，未改游戏版本号。
- 验证：临时方块骨架（Body+Leg+AnimationPlayer "Walk"）用 Xvfb 跑通 `--profile=small --frames=6`：输出 6 帧 + 384×64 图集 + meta，帧间有差异、描边/色阶正常；临时测试文件已清理。


## 2026-12-16 · 魔族闪避残影增强（v1.39）

- `Godot/battlefield.gd` `_draw_blink_afterimage()` 重写：残影改用主角当前 3D 渲染帧（`ArmedMotion.pixel_view`）而非旧 2D 剑士图集，先错位 8 次叠亮红描边，再以近白偏粉主体叠加，外加双层血色光晕与脚下余影，0.2 秒闪烁期间在暗色房间背景上清晰可见。
- 同时修掉残影里误调用 `background.draw_colored_polygon`（在 `battlefield._draw` 内不允许）导致的绘制报错，改用自身 `draw_set_transform` + `draw_circle`。
- 版本号 1.39（versionCode 40）。

验证：
- `tests/data_system_test.gd` PASS；Xvfb 截图核对残影（红边 + 光晕 + 主角剪影）可辨。


## 2026-12-16 · 标题按钮文字改回「开始游戏」（v1.38）

- `Godot/Main.gd`：主界面开始按钮文案「无尽模式」改回「开始游戏」（PC/触屏两处）；按钮区域、点击逻辑与 PC 提示行不变。
- 版本号 1.38（versionCode 39）。

验证：
- `tests/data_system_test.gd` PASS；重新导出 Android APK 与 Windows EXE。


## 2026-12-16 · 蓄势改为成长型（v1.37）

- `Godot/data/meta.json` D1「蓄势」由一次性「蓄力速度 +4%」改为「每级蓄力速度成长 +1%」，可升 4 级，价格 15 / 25 / 40 / 60（无前置）。
- `Godot/run.gd`：`_take_branch` 龙族不再一次性加 `0.04 * D1`；`_apply_branch_growth()` 龙族每级改为 `0.02 + 0.01 * D1 等级`，即满 4 级每级 +6%、10 级累计 +60%（20 级蓄满约 0.625 秒），1 级每级 +3%、累计 +30%（约 0.77 秒），不买则维持原基础 +2%/级。
- `tests/data_system_test.gd` 补 D1 1 级 20 级蓄力速度 1.3 断言；版本号 1.37（versionCode 38）。

验证：
- `tests/data_system_test.gd` PASS；临时脚本核对 无蓄势 1.2 / 1 级 1.3 / 满 4 级 1.6，觉醒瞬间不再给固定加成。


## 2026-12-16 · 道具栏、无尽模式标题、暂停结束游戏（v1.36）

- HUD 生命面板下方新增已获道具栏（`Main.gd` `_draw_items()`）：按道具类型排列在 (82, 84) 起每格 26px，有图集的画图集图标、无图集的画首字，重复道具在右下角显示 `xN` 数量角标。
- 主界面开始按钮文字由「轻触开始 / 按 J 开始」改为「无尽模式」，PC 端在按钮上方补充一行「按 J / 空格 或点击下方按钮开始」提示，按钮仍只认 `START_BUTTON` 区域。
- 暂停界面改造（`_draw_pause()`）：保留按 P / Esc 或轻触空白处继续，新增「结束游戏」按钮（`PAUSE_END_BUTTON`，PC 也可按 R）：调用 `run.end_run()` 按阵亡规则结算余烬（`meta.settle(..., false, ...)`，保留 50% 并写入存档与统计）后回到主界面。
- 验证：`tests/data_system_test.gd` PASS；临时脚本核对暂停 → 结束游戏 → 主界面、余烬按 50% 结算并记录局数；Xvfb 截图核对道具栏（含 x3 角标）、标题「无尽模式」按钮、暂停界面「结束游戏」按钮。
- 版本号 1.36（versionCode 37）。


## 2026-12-16 · 十级后不再出奇遇房；魔族道具池改为血怒符（v1.35）

- 血脉奇遇房只在血脉未觉醒（十级前）出现：`Godot/dungeon.gd` 的 `generate(floor_index, rng, allow_event := true)` 新增开关，`run.gd` 在 `player.branch != 0` 时调用 `generate(..., false)`，不再生成 `Kind.EVENT`；本层已生成但还没进的奇遇房，在觉醒后进入时改回普通 `FIGHT` 房（地图标记与刷怪同步）。
- 新增道具 `血怒符`（`Godot/data/items.json`，id `blood_rage_charm`，价 18，效果「血怒时间 +12%」，新 modifier stat `rage_duration`）：魔族血脉的道具池（行商、宝箱、奇遇随机道具）不再刷出强化剑气的「霜纹符」，改由「血怒符」占位；龙族及未觉醒时只刷霜纹符、不刷血怒符。`run.gd` `Player.rage_duration_bonus` 乘到血怒时长上（`(20 + M2 的 3 秒) × (1 + 加成)`），血怒进度条按实际时长归一。
- `tests/data_system_test.gd` 更新道具数量为 9，并补充魔族道具池互斥、血怒 +12% 时长、觉醒后不生成奇遇房断言；`Godot/data/README.md` 补 `rage_duration` 说明。版本号 1.35（versionCode 36）。

验证：
- `tests/data_system_test.gd`：PASS。
- 临时脚本：觉醒后进入本层残留奇遇房会变成战斗房并刷怪，未觉醒保持事件房。


## 2026-12-16 · 死亡回主界面、启动停在主界面、影袭与长影调整（v1.34）

- 死亡 / 通关结算后不再直接重开第一层：按 R / J 或轻触结果界面回到主界面（标题页），由玩家自己重新开始。结算提示文案同步改为「返回主界面」。
- 启动更稳地停在主界面：启动最初 0.3 秒屏蔽输入；主界面左键 / 轻触只认「开始」按钮（`START_BUTTON`），点标题其他位置（如点击窗口获取焦点、模拟鼠标事件）不会再误触开局；键盘 J / 空格仍可直接开始。
- 局外传承 `M3 影袭` 改为「回避时对路径敌人造成伤害」：魔族闪避的路径伤害与斩痕改由 M3 解锁，未解锁时闪避只位移不伤人；伤害段从闪避起点（新增 `player.dash_origin`）一直算到落点，斩痕同步拉满整段。
- 局外传承 `M4 长影` 改为「十五级起闪避距离 ×1.5 · 影袭击杀刷新闪避」：十五级闪避距离 ×1.5 保留，影袭击杀后刷新闪避 CD 从原 M3 挪到 M4（拥有 M4 即可生效，不再要求等级）。
- `Godot/data/meta.json` 同步更新 M3 / M4 描述；版本号 1.34（versionCode 35）。

验证：
- `tests/data_system_test.gd`：PASS。
- 临时脚本校验：死亡 → OVER → 按 R 回 TITLE → 确认重新开局；M3 未解锁闪避不伤敌、M3 解锁后路径伤害且斩痕起点为闪避起点、M4 击杀刷新闪避、15 级闪避距离 ×1.5（15 级前不增距）。


## 2026-12-16 · 合入主角持刀动作后重新构建（v1.33）

- 拉取上游 `!4 feat: 接入主角全向持刀动作并保留收招朝向`（`ee09988`），版本号提到 1.33（versionCode 34），重新导出 Android APK 与 Windows 单文件 EXE。
- 验证：`tests/data_system_test.gd` 通过（数据表、奇遇与局外传承、Main 场景实例化）。

## 2026-12-16 · 收招保留攻击朝向

- `battlefield.gd` 在出刀时记录攻击方向，`armed_motion.gd` 按记录的方向收势。先向左走停下再向右砍，收招和待机保持朝右，后续有效移动输入接管朝向。
- Windows 正式战斗场景与迁移冒烟均通过。覆盖左走右砍、移动瞄准点后保持朝向、新移动输入接管、持续移动衔接，以及 10,948 个刀刃采样和 22,176 项房门检查。基于上游 v1.32 复测，数据系统测试也通过。触屏、Web、Android 测试暂缓。

## 2026-12-16 · 修正出刀时的刀锋朝向

- `armed_motion.gd` 将刀模实际刃口朝向挥刀方向，上撩时刃朝上，下劈时刃朝下。左右出刀分别调整刀身滚转，继续沿用原 2D 刀路。
- Windows 正式场景以 24 个角度、左右出刀和 1% 动作进度步长遍历四招及蓄力剑气。10,948 个挥刀区间采样通过握点与刀尖核对，像素化前最大刀尖误差为 0.0001 像素。有角位移的切削帧另用刀模刃口与刀背核对朝向。触屏、Web、Android 测试暂缓。


## 2026-12-16 · 以原 2D 动作为基准重做四招

- 修正 3D 刀身和旧刀光分别计算轨迹导致的错位。沿用 `katana_rig.gd` 的刀路，以原 2D 肩位和握点连续插值，驱动 3D 持刀手和刀尖。环斩转体跟随同一条刀路，血脉颜色由同一条刀光绘制。
- Blender 重做四招与蓄力剑气的压身预备、踏步、伸展、甩身和回脚收势。加大站立蓄力的举刀，以及移动蓄力的抬脚、肩胯摆动和围巾回摆。Windows 同进度对照图位于工作区 `art/style-test/armed-combat/ArmedCombat.png`，每招上排 3D、下排经典 2D。
- Windows 正式场景验证 724 个握点／刀尖采样，覆盖 12 个角度和左右出刀，误差小于 0.001 游戏像素（像素化前）。四招命中、顿帧和剑气发射对照及 22,080 项房门检查通过。RTX 4080 SUPER 同场景各 480 帧，经典／3D 刷新至渲染完成耗时中位数 0.545／0.746 ms，P95 0.733／1.062 ms。触屏、Web、Android 测试暂缓。


## 2026-12-16 · 四招、蓄力与战斗步法

- 正式 Godot 主场景接入月斩、突刺、环斩、剑气和蓄力剑气的全身动作，以及站立、前移、左右横移和后撤蓄力。步法按实际位移推进，提前松手回到持刀姿势，蓄满松手及按住超时使用蓄力剑气动作。
- `armed_motion.gd` 按 `swing_progress()` 播放，首次命中或剑气发射对准发力关键姿势，反向月斩在命中前完成转身。`battlefield.gd` 复用原有刀光、环斩气流、圆环、命中特效和蓄力提示，F6 可切回经典画面。
- Windows 正式场景测试 `tests/armed_combat_scene.gd` 通过，比较四招在经典和 3D 显示下的命中、顿帧、剑气及收势时刻，并核对反向奔跑出招、后撤蓄力和取消及释放。迁移冒烟另通过 22,080 项房门检查。Blender 源工程与 Windows 实拍动作分解图位于工作区 `art/style-test/armed-combat/`。
- RTX 4080 SUPER 在同一房间循环播放四招，关闭垂直同步后各采样 480 帧。经典和 3D 显示的刷新至渲染完成耗时中位数分别为 0.537、0.705 ms，P95 分别为 0.692、0.883 ms。触屏、Web、Android 测试暂缓。


## 2026-12-16 · 加快角色转身

- `Godot/armed_motion.gd` 将普通行走、持刀奔跑和原地微调的转身角速度提高 30%。急停后左右换步的时长缩为原来的 1/1.3。
- Windows 正式主场景验证通过，实测走、跑、原地微调角速度为 18.2、14.3、10.4 rad/s，并验证左右换步时长、92 帧动作渲染、连续位移和出刀切换。触屏、Web 和 Android 测试暂缓。


## 2026-12-16 · 正式游戏接入普通行走、持刀奔跑和自然转身

- Godot 主场景默认启用 3D 基础动作。普通行走按左右支撑脚交替落步，奔跑沿用持刀跑姿，走跑按实际位移推进同一循环相位。转弯连续调整朝向，急停后遇较大角差使用对应的左／右换步动作，切换时混合骨骼约 90 ms。摇杆常规位移保留连续角度，键盘组合方向、速度、碰撞和战斗规则沿用原版。F6 可切回 2D。
- Blender 检查五个动作的首尾和刀尖离地。Windows 正式场景录制 92 个连续姿势，验证普通行走、走跑转换、急停、左右转身、非八向实际位移和出刀切换；迁移冒烟复跑通过 22,080 项房门检查。体验样片及 Blender 工程位于工作区 art/style-test/armed-motion/。
- RTX 4080 SUPER 静止房间关闭垂直同步，各采样 480 帧，原版、新版帧间隔中位数分别为 0.613、0.704 ms，P95 分别为 0.788、0.870 ms。待审阅动作脚感并在触屏、Web 和 Android 实测。


## 2026-12-16 · 持刀待机连续朝向

- 持刀待机从八向改为连续朝向，保留最后一次有效移动的原始输入角度。沿用原位移、攻击和二维行走规则。
- Windows 正式主场景以 24 个非八向角度验证从输入到待机渲染，全部保留连续角度且相邻画面不同。迁移冒烟复跑通过。


## 2026-12-16 · 正式游戏接入持刀待机

- 正式 Godot 主场景默认播放已验收的 2.4 秒持刀待机。实时 80×80 像素化，按玩家八向朝向绘制，使用原脚底位置与影子；移动、蓄力、出刀、闪避、受击和死亡使用原动作。F6 或启动参数 --classic-idle 可切换原待机，未显示待机时停止两级视口渲染。
- Godot 4.8 桌面实测八方向、循环、门槛状态和 F6 切换；migration_smoke.gd 通过 22,080 项房门检查及战斗和关卡回归。同一静止房间、关闭垂直同步、本机 RTX 4080 SUPER 各采样 480 帧，原待机帧间隔中位数 / P95 为 0.600 / 0.755 ms，新待机为 0.731 / 0.940 ms。Web、Android 尚待实测。


## 2026-12-16 · 强化持刀待机肩部轮廓

- 为让呼吸在游戏原尺寸下可读，增加吸气抬肩和呼气落肩，维持 2.4 秒循环。更新 Blender 工程、GLB 和四视角像素 GIF。
- Blender 测得双肩从呼气到吸气平均抬升 0.056 场景单位，双脚固定、握点稳定。Godot 80×80 像素化预览对照了呼气与吸气的原尺寸肩线，四视角循环首尾逐像素一致。


## 2026-12-16 · 再增强持刀待机呼吸

- 胸部呼吸俯仰由 7.6° 增至 10.4°，脊柱与颈部同步调整。沿用 2.4 秒节奏和围巾的局部摆幅，更新 Blender 工程、GLB 与四视角像素 GIF。
- Blender 逐帧检查脚底、握点、刀尖离地和循环闭合。Godot 四视角首尾画面逐像素一致，GIF 解码确认 36 帧、2.4 秒。


## 2026-12-16 · 加快持刀待机节奏

- 按反馈将持刀待机循环从 3 秒缩短至 2.4 秒，沿用调整后的摆幅并更新 Blender 工程、GLB 和四视角 GIF。
- Blender 检查脚底、握点和刀尖离地。Godot 独立预览导入 2.4 秒动画，首尾画面逐像素一致。GIF 解码确认 36 帧，总长 2.4 秒。


## 2026-12-16 · 增强持刀待机呼吸与围巾摆幅

- 按预览反馈，将胸部呼吸俯仰和围巾摆幅上调约三成，重出 ArmedIdle.blend、ArmedIdle.glb 和四视角强化像素 GIF。
- Blender 逐帧验证脚底固定、握点稳定和刀尖离地。Godot 四视角闭合帧逐像素一致，GIF 解码确认循环 3 秒；待审阅新摆幅。


## 2026-12-16 · 持刀待机首版

- 按 3D 动作迁移设计稿制作 3 秒原地循环，沿用右手正握、保留加长红围巾，以双脚错位站稳、肩胸呼吸和围巾迟滞轻摆表现持刀待机。工程、GLB 和预览位于工作区 `art/style-test/armed-idle/`。
- Blender 检查 72 个采样帧及闭合帧，双脚骨骼无位移、刀柄相对右手的矩阵变化小于 0.000001、刀尖始终离地、首尾骨骼一致。Godot 独立预览读取 3 秒 GLB，使用 80×80 强化像素化输出正面、侧面、背面和斜向，首尾画面逐像素一致。
- 待用户审阅呼吸幅度、握持观感及像素轮廓。正式游戏尚未接入。


## 2026-12-16 · 主角像素风格选择

- 依据视频反馈，在 3D_ACTION_MIGRATION_PLAN.md 记录中间的强化像素版。已核对独立预览 coarse.gd 的第二栏对应 80×80、最近邻放大两倍。仅更新文档，正式游戏未改动。

## 2026-12-16 · 持刀跑步预览与替换计划

- 根据独立 Godot 副本的持刀跑步预览，更新 3D_ACTION_MIGRATION_PLAN.md，记录正握版本、五阶段验收清单和首项持刀待机任务。
- 已核对 Armed.blend、Armed.glb 和 Style.mp4 及阶段顺序。本次仅改文档，正式游戏无变化，输入驱动的全向移动和战斗尚待实测。

## 2026-12-16 · 主角全向动作五阶段设计

- 为评估保留原版像素风格的全向移动与出招，修订 3D_ACTION_MIGRATION_PLAN.md，补充五阶段验收、协调转身、三种显示路线和实机对照测试。
- 核对 run.gd、battlefield.gd、side_run.gd、katana_rig.gd、moves.json 与冲刺 GLB。仅修改文档，游戏行为不变，实机视觉与性能对照尚未执行。

## 2026-12-16 · 3D 跑步动作第二版

- 参考 `Godot/side_run.gd` 的左右支撑交替、摆动腿收膝、脚掌抬落与手臂反向摆动，制作 `CS_Run_Cycle_v06`，24 帧、24 fps。
- 新增 `art/swordsman-rigging/ColdSteel_Player_Rig_v03.blend` 与 `run_cycle_preview_v06.gif`。膝部屈伸比上一版明显，肘部仍受宽袖遮挡与前臂权重覆盖不足影响。
- Blender 5.2.2 无头渲染完整 24 帧预览；动作尚未接入 Godot，形变仍待逐关节复查。

## 2026-12-16 · 3D 跑步动作躯干与手臂修正

- 按反馈保留腿部步态，缩小手臂摆幅并让持刀手靠近躯干，降低躯干摆动，增加朝角色前进方向（-Y）的前倾。
- 新增 `CS_Run_Cycle_v07`、`ColdSteel_Player_Rig_v04.blend` 与 `run_cycle_preview_v07.gif`。Blender 5.2.2 无头渲染 24 帧。

## 2026-12-16 · 3D 跑步动作参考与衣物骨骼权重

- 依据用户提供的本地跑步循环教学视频，改用明确的支撑／摆动姿势、前倾、躯干扭转与重心起伏节奏，制作 `CS_Run_Cycle_v09`。
- 对合并网格中袖子和裤腿所在区域重分配顶点权重，使其跟随上臂、前臂、大腿、小腿及脚骨骼；未加入布料模拟或独立衣物效果。
- 新增 `ColdSteel_Player_Rig_v06.blend` 与 `run_cycle_preview_v09.gif`。Blender 5.2.2 成功渲染 24 帧；衣物局部权重仍需逐关节目视检查。

## 2026-12-16 · 3D 主角关节接缝修整与跑步动作首版

- 更新 `art/swordsman-rigging/ColdSteel_Player_Rig_v02.blend`，在肩、肘、髋、膝接缝处将越界权重移交给相邻父骨骼，逐项检查双侧关节、脊柱与颈部的单关节摆姿；89,587 个顶点仍全部有权重。
- 新增 `CS_Run_Cycle_v05`，24 帧、24 fps 原地循环。腿与手臂改为绕骨骼本地 X 轴前后摆动，并降低宽袖的摆幅。
- 新增 `art/swordsman-rigging/run_cycle_preview.gif` 供动作审阅；Blender 输出 24 张 PNG 序列帧，由系统 GIF 编码器合成，解码确认 12 帧。
- Blender 5.2.2 渲染成功。袖子与裤裙仍需继续修形，动作尚未接入或验证 Godot。
## 2026-12-16 · 3D 主角骨架首版与动作迁移设计稿

- 检查发现工作区根目录 `swordsman-chibi-pixal3d-3view_00001_.glb` 为无骨架的单网格角色；`art/swordsman-4a-preview` 已含 19 根骨骼与一个动作，未作为本次绑定目标。
- 新增 `art/swordsman-rigging/ColdSteel_Player_Rig_v01.blend`，含 20 根基础骨骼及全顶点初始权重，源 GLB 保持不变。Blender 热权重求解失败后，改用骨骼段距离生成平滑初始权重；关节变形及各部位权重仍待 Blender 内人工检查。
- 新增 `3D_ACTION_MIGRATION_PLAN.md`，记录绑定、基础动作、战斗动作、冲刺与受击、Godot 接入各阶段及待定事项。
- 验证：Blender 5.2.2 无头检查模型、生成并保存绑定文件；所有 89,587 个顶点均已分配权重；渲染单臂姿势预览供初步检查。最终变形质量和 Godot 导入尚未验证。

## 2026-12-16 · 血脉气息判定与局外成长（v1.32）

原因：按第二稿设计把「十级血脉自动觉醒」与「局外传承」落地。血脉气息分龙息/魔息两条 0~100 的独立轴，本局清零、只增不减；十级时任一气息 ≥60 且高于另一条就自动觉醒对应血脉，两条都没到 60 才保留原来的手动二选一。

改动范围：
- 新增 `Godot/data/events.json`（10 条奇遇事件，每条二选一互斥，增减 ±5~15 气息，附金币 / 生命 / 攻速 / 经验 / 随机道具等副效果）与 `Godot/data/meta.json`（10 个传承节点 D1 蓄势、D2 广大、D3 御风、D4 双流、M1 狂血、M2 嗜魂、M3 影袭、M4 长影、G1 余烬掌控、G2 坚盾，以及余烬结算参数），由 `Godot/data_registry.gd` 加载校验（事件必须恰好 2 个选项且影响气息、节点前置必须存在）。
- `Godot/dungeon.gd`：`Kind` 新增 `EVENT`，每层在宝箱/行商/刀冢之后把一间剩余战斗房改为奇遇房（血石地窟无 Boss 层同样适用）。
- `Godot/run.gd`：新增 `Mode.EVENT` / `Mode.META` 与 `breath_dragon` / `breath_demon`；进奇遇房弹出事件卡，选项结算气息与副效果；战斗行为副渠道：蓄满剑气命中 ≥3 目标龙息 +2（每发一次）、闪避后 0.26 秒未受伤龙息 +1、血怒期间每 5 杀魔息 +2、闪避斩每杀魔息 +3、打碎蜘蛛卵魔息 +1；十级 `_auto_branch()` 自动判定。局外节点接管原白送机制：D1 蓄势 +4% 蓄力速度、D2 广大 +3% 剑气范围（最多 3 级）、D3 御风让龙族闪避收尾甩剑气、D4 双流开 15 级双发、M1 狂血每级攻速成长 1.5%、M2 嗜魂血怒 +3 秒（血怒条按实际时长归一）、M3 影袭闪避斩击杀重置 CD、M4 长影 15 级闪避距离 ×1.5、G1 余烬掌控结算 +15%、G2 坚盾初始生命 +1（最多 2 级）。余烬：过一层 +5、Boss +20、通关 +60、当日首胜额外 +30，登顶全额保留、刀折保留 50%。
- 新增 `Godot/meta.gd`：余烬与节点存档 `user://coldsteel_meta.json`，提供购买、前置校验、每日首胜与结算（测试时可设 `persist = false` 不落盘）。
- `Godot/Main.gd`：顶部生命/金币面板下新增左右两条气息条（60 处画刻度，过线提亮）；标题界面新增「血脉传承 (T)」入口；新增奇遇卡界面（A/D 或点击选择、J 确认）与血脉传承界面（点击节点消耗余烬解锁、显示前置/满级/余烬不足提示）；结算界面显示本次余烬。
- `Godot/tests/data_system_test.gd`：补充事件表/传承表校验、奇遇房进入-结算-开门、十级气息自动觉醒、D3 节点门槛与死亡结算 50% 断言。
- 版本号 1.32（versionCode 33）。

验证：
- `Godot_v4.8-stable_linux.x86_64 --headless --path Godot --script res://tests/data_system_test.gd`：PASS（数据校验 + 奇遇 + 气息觉醒 + 局外门槛 + 结算）。
- `tests/migration_smoke.gd`：PASS（22176 door checks）。
- Xvfb 960x600 截图核对：标题页传承入口、传承界面（已满/可买/缺前置/余烬不足四态）、局内双气息条、奇遇卡界面。


## 2026-12-15 · 血石地窟改为随机池内的 3 层结构（方案 B）

原因：保留第 1 层为蛛巢深渊（单层含卵囊母蛛 Boss），将其余主题（含血石地窟）放入第 2 层起的随机洗牌池；其中血石地窟扩展为连续 3 层，前 2 层仅小怪且全层肃清后生成下一层入口，第 3 层击败屠夫 Boss 后继续进入后续随机层或通关。

改动范围：
- `Godot/dungeon.gd`：新增 `INTRO_THEME := 1`、`BLOODSTONE_THEME := 0`、`BLOODSTONE_FLOORS := 3`、`floor_count()` 与 `has_boss()`；`_roll_themes()` 固定第 1 层为蛛巢深渊，其余主题洗牌排入后续层并在抽到血石地窟时连续展开 3 层（共 9 层）；血石前 2 层（`has_boss() == false`）不生成 `Kind.BOSS` 房间；血石障碍随机种子 `hash([rng.seed, depth, room.cell])` 补入 `depth`。
- `Godot/run.gd`：`next_floor()` 改为按 `dungeon.floor_count()` 判定通关；无 Boss 层清光所有 `START`/`FIGHT` 战斗房后，在避开蜘蛛卵与阻挡物的空位生成 `Pickup.GATE`（`_remaining_combat_rooms()` / `_floor_has_gate()` / `_gate_position()`）；新增 `_boss_variant()` 使血石屠夫固定使用 `variant 0`（冲锋 AI）、蛛巢母蛛使用 `variant 1`。
- `Godot/tests/data_system_test.gd` 与 `Godot/tests/migration_smoke.gd`：验证第 1 层蛛巢 Boss、随机池内血石连续 3 层（前 2 层无 Boss 清全层开门、第 3 层屠夫 Boss）及全 9 层通关重启流程。

验证：
- 运行 `E:\Godot\Godot_v4.8-stable_win64_console.exe --headless --path Godot --script res://tests/data_system_test.gd`：通过（`PASS data_system_test`，`exit=0`）。
- 运行 `E:\Godot\Godot_v4.8-stable_win64_console.exe --headless --path Godot --script res://tests/migration_smoke.gd`：通过（`PASS ... 22080 door checks`，`exit=0`）。

## 2026-12-15 · 补齐配置表与碰撞材质规范文档

原因：将配置表驱动与碰撞材质扩展约定固化进工程规范，避免后续开发回退到硬编码表或分散分支。

改动范围：
- `AGENTS.md`：新增「数据与打击反馈」工程约定（含新功能开发前的数据驱动评估原则）。
- 新增 `Godot/data/README.md`：说明 `items.json`、`enemies.json`、`moves.json`、`dungeon.json`、`materials.json` 的结构与新增道具/怪物/音效的操作方式。

验证：文档改动，已核对路径与命令同当前仓库一致；此前代码与测试已通过 `data_system_test.gd`（`exit=0`）。

## 2026-12-15 · 碰撞材质系统（materials.json + CombatFeedback）

原因：原打击反馈与音效仅按 `armored` 布尔值硬编码区分「血肉 / 金属」，不便于后续扩展多种受击音效、粒子表现及蜘蛛卵/墙体等环境碰撞反馈。

改动范围：
- 新增 `Godot/data/materials.json`，定义 `flesh`（血肉）、`metal`（金属）、`chitin`（甲壳）、`bone`（骸骨）、`spirit`（灵体）、`stone`（石质）、`wood`（木质）7 种碰撞材质，包含 `armored`、`stop_duration`、`shake_scale`、火花/血滴配色、音高区间与 `sound_key` / `fallback_sound_key` / `sound_path`。
- `Godot/data/enemies.json` 与 `Godot/data/dungeon.json` 补充 `hit_material`、`wall_material`、`egg_material` 字段，并由 `Godot/data_registry.gd` 在启动时统一校验。
- 改造 `Godot/combat_feedback.gd`：新增 `on_material_hit` 与材质音频播放器注册/回退机制（`material_sounds` 字典与 `sound_path` 自动加载），`Impact` 按材质配置驱动火花、血液配色、顿帧与震屏倍率；保留 `on_enemy_hit`、`flesh_sound`、`metal_sound` 向后兼容。
- `Godot/run.gd` 与 `Godot/Main.gd` 新增 `material_hit` 信号，接入怪物受击、蜘蛛卵受击（`chitin`，不触发卡肉顿帧）及非穿透剑气撞墙（`wall_material`，不触发顿帧）。
- 更新 `Godot/tests/data_system_test.gd` 补充材质表校验与血肉/金属/甲壳/灵体受击断言。

验证：
- 运行 `Godot_v4.8-stable_win64_console.exe --headless --path Godot --script res://tests/data_system_test.gd`：通过（`PASS data_system_test`，`exit=0`）。

## 2026-12-15 · 静态配置表迁移（DataRegistry + JSON）

原因：将分散硬编码在脚本里的道具、怪物、招式与地牢主题配置抽离为独立数据表，方便后续新增内容及接入第二稿的随机事件 / 局外传承系统，同时保持 Web / Android / 桌面三端零外部依赖。

改动范围：
- 新增 `Godot/data/items.json`、`Godot/data/enemies.json`、`Godot/data/moves.json`、`Godot/data/dungeon.json` 四张静态配置表。
- 新增 `Godot/data_registry.gd`（`DataRegistry`），在首次访问时加载、缓存并校验各表引用（包括前置招式解锁、分裂召唤目标、Boss 变体、颜色与图集坐标）。
- 迁移 `Godot/run.gd`、`Godot/dungeon.gd`、`Godot/battlefield.gd`、`Godot/Main.gd` 及 `Godot/tests/migration_smoke.gd`，移除 `ITEMS` / `WAVE_ITEMS` / `ENEMY_STATS` / `ENEMY_XP` / `SPAWN_POOL` / `MOVES` / `THEMES` / `BLOCKERS` / `EGG_WEIGHTS` / `ENEMY_COLORS` 硬编码常量，道具效果改为读取 `modifiers` 列表通用驱动。
- 新增 `Godot/tests/data_system_test.gd` 回归测试。

行为变化：保持现有数值、解锁条件、Boss 变体与画面表现不变；数据改为启动后按需一次加载缓存。

验证：
- 运行 `Godot_v4.8-stable_win64_console.exe --headless --path Godot --script res://tests/data_system_test.gd`：通过（`PASS data_system_test`，覆盖配置校验、8 件道具效果与剑气前置解锁、8 类怪物缩放/分裂/Boss 命名、7 层主题及 `Main.tscn` 奖励界面渲染，`exit=0`）。
- 运行 `tests/migration_smoke.gd`：无新增数据访问报错；其原有的 `_test_progression` 在迁移前即已存在失败（`exit=1`），本次未改动该旧测试逻辑。

## 2026-12-15 · 血怒 CD 真正开始倒计时（v1.27）

问题：30 秒 CD 从来没被设上。旧代码把 `buff_cd = 30` 塞在 `elif player.charging:` 分支里，可是蓄满那一刻 `charging` 已经被置回 false，所以这个分支进不去 —— CD 永远是 0，按钮永远满格，实际 20 秒（血怒结束）就又能按了。

修法：
- `Player.charge_was_held` 记住上一帧蓄力键状态，松手那一帧（`charge_was_held and not charge_held`）把 `buff_cd` 置 30。不管按满后是立刻松手还是一直按着，都能正确起算。
- 触屏按钮：`charge_ratio` 在 CD 期间 = `1 - buff_cd / 30`（细弧从空长满），血怒生效时整圈转红并保持满亮，新增 `charge_ready` 区分这两种状态。
- 魔族分支下按钮文字从「蓄」改成「血」，免得看不出这键现在干的是喂血怒。
- 版本号 1.27（versionCode 28）。

验证：脚本按住 70 帧 → buff 19.8 / cd 0；松手 2 帧 → cd 30；再过 2 秒 → buff 17.9 / cd 28.1。触屏截图确认 CD 细弧与血怒满圈两种外观。

## 2026-12-15 · 瞄准攻击改回来（v1.26）

- `player.aim` 重新跟 `aim_point`（鼠标 / 触屏拖拽 / 自动吸附）走，出手方向不再锁在面朝方向。
- 八向移动保留：走位仍吸附 45° 网格，只是出手方向独立。
- 版本号 1.26（versionCode 27）。

## 2026-12-15 · 八向移动、刀光去白、剑气开销（v1.25）

### 八向
- `_snap_octant()`：把任意方向吸附到 45° 网格。主角的移动输入先过一遍它，所以走动、冲刺、出手都是八向。
- 敌人分两套：蛛巢（`theme == 1`）仍走 `_snap_cardinal()` 四向；其余层走八向，斜着追人不会贴墙打滑。

### 刀光里的白
白了三处，逐个掐掉：
- 突刺的拖尾贴图原来是 `Color(1,1,1,strength)` 硬编码白色，改成读 `tint_override`。
- 剑气内芯那条 `draw_arc` 用的是纯白，改成血脉色提亮一点。
- 挥刀的弧形刀光第二层原来是 `(1.0, 0.98, 0.92)` 近白，改成血脉色 + 提亮 22%。

### 剑气掉帧
`_blade_petal()` 每片月牙要发 32 次 `draw_primitive`，一发剑气 5 片、十五级后两发同时在场，一帧三百多次独立绘制。
- 段数 16 → 8，每片降到 16 次。
- 拖尾从 3 片压到 1 片（靠透明度做残影）。
- 整体从每剑气约 160 次绘制压到 48 次，实测 llvmpipe 软件渲染下同场景 59~60 fps。

## 2026-12-15 · 面向出手、双剑气重排、闪避斩收益（v1.24）

- 取消指针瞄准：`player.aim` 不再跟鼠标/摇杆指向，改成 `move_dir.angle()` —— 出手方向就是角色当前面朝的方向，边走边砍自然带方向，站着不动沿用最后一次移动朝向。蓄力时想改方向就推一下摇杆。
- 龙族双剑气重排：十五级后贴近人物那发宽 ×1.2，后面那发用基础宽度，两发间距从 38 px 拉到 72 px，先宽后窄、层次拉开。
- 魔族闪避斩特效重做：刀痕从三条平行线改成纺锤形（两端收尖、中段最宽，外层暗红 + 内层亮红 + 一道近白刀芯），落点十字爆闪加双层扩散环。
- 闪避斩杀敌会立刻把闪避 CD 清零（`killed > 0` 时 `dash_cooldown = 0`），可以接着连闪。
- 版本号 1.24（versionCode 25）。

## 2026-12-15 · 刀身染色、闪避斩痕、CD 可见（v1.23）

- 魔族闪避后的那圈脉动血光（就是看着像泡泡的那个）删掉了，消失期间屏幕上什么都不画。
- 闪避斩真的砍到东西时才出斩痕：从起点到落点一道亮线、落点十字散开、一圈冲击环，0.34 秒淡出；没砍中就直接现身。
- 刀身终于跟着血脉变色了：`draw_blade()` 加了 `tint` 参数（原来用 `draw_texture` 没法染色，换成 `draw_texture_rect`），龙族偏金、魔族偏红，浓度跟 `blade_glow` 走，二十级最明显。
- 闪避冷却从 0.52 秒提到 2 秒，触屏「闪」按钮上的进度弧直接读 `DASH_COOLDOWN`，所以自动跟着变。
- 血怒期间角色脚下多一条细进度条（20 秒倒完），蓄力按钮在魔族分支下显示的是 30 秒 CD 的恢复进度。
- 版本号 1.23（versionCode 24）。

## 2026-12-15 · 桌面版导出（v1.22）

- `export_presets.cfg` 加 `Windows Desktop` 预设：x86_64、单文件（`binary_format/embed_pck=true`）、排除 `tests/*`。
- 导出产物 `冷刃回廊.exe`，约 108 MB，pck 内嵌在 exe 尾部，拷走一个文件就能玩。
- 桌面没有触屏，走键鼠：WASD 移动、鼠标瞄准、左键/J 挥刀、Shift 闪避（按住跑）、K 或右键蓄力、P/Esc 暂停、R 重开。
- 窗口是 960×600 的等比拉伸，拉大窗口画面跟着放大。

## 2026-12-15 · 二十级上限与双血脉分支（v1.22）

### 等级
- 上限从 9 提到 `MAX_LEVEL = 20`，九级后再不会卡经验条。
- 九级以后经验曲线从每级 ×1.18 放缓到 ×1.11，否则二十级要刷到天荒地老。

### 十级选血脉
- 新 `Mode.BRANCH`：升到十级瞬间暂停游戏，弹出「龙族血脉 / 魔族后裔」两张卡，点卡片或 A/D + J 选择，选完不可更改。
- `Player.branch`（0 未选 / 1 龙 / 2 魔）、`branch_level` 记已结算到的等级，`_apply_branch_growth()` 按级补差额，不会重复加。
- 底部技能栏跟着改名：龙族把「突刺」显示为「龙息」、「剑气」为「龙吟剑气」；魔族第四格显示「血环斩」。

### 龙族血脉
- 砍掉突刺：`start_swing()` 里轮到索引 1 直接跳到 2，动作链变成 月斩 → 环斩 → 剑气。
- 剑气穿透：`Shot.pierce`，`_step_shot()` 遇到实心格不再销毁，撞墙也照飞。
- 十级起每级：蓄力速度 +2%（`charge_speed`，乘在 `charge_time` 的增量上）、剑气宽度 +6%（`wave_width`）。
- 十五级起：每次放剑气（普攻第四下、蓄力、闪避收尾）第一发后面再跟一发，宽度 ×1.2，速度略快。
- 闪避攻击：冲刺结束立刻朝冲刺方向甩一发满蓄力剑气（`_on_dash_end()`）。
- 视觉：`blade_glow = (level - 10) / 10`，刀光弧从青白偏金黄，剑气颜色 `wave_color()` 从暖金渐变到亮金，剑身周围加一圈呼吸光。

### 魔族后裔
- 蓄力键不再放剑气，蓄满直接进「血怒」：攻速 ×1.5、每秒掉 0.055 血（保底 0.12 不自杀）、每次命中回 0.09 血，持续 20 秒。
- 冷却 30 秒，且从蓄力键松开那一刻才开始倒计时（按满后一直按着不计 CD）。CD 中蓄力键不可用，触屏按钮显示的是恢复进度。
- 普攻第四下不再是剑气，换成环斩的强化版：`swing.boost` 让距离 ×1.42、冷却 ×0.72。
- 十级起每级攻速 +3%。
- 闪避攻击：冲刺结束时人消失 0.5 秒（只剩一圈脉动的血光），随后沿冲刺方向瞬移 96 px（十五级后 144 px），对路径上的敌人和蜘蛛卵结算伤害（点到线段距离判定）。
- 视觉：刀光与剑气转猩红，角色头部加一对红眼，`eye_glow` 随等级到 20 级最亮。

### 顺手
- `damage_enemy()` 在血怒期间回血。
- `Enemy.last_flip` / `avoid_dir` 等上一版字段继续保留。

验证：脚本跑通道——十级触发 BRANCH、龙族 12 级蓄力 1.04/剑宽 1.12、月斩后 next_move 跳过 1、16 级剑气一次发 2 发且 pierce=true；魔族蓄满 buff=19.7 且 CD 未启动、11 级攻速 1.03、第四下 swing.move=2 boost=true。截图核对分支界面、金色双剑气、猩红刀光与红眼。

## 2026-12-15 · 敌人被阻挡物卡住会绕开（v1.21）

之前敌人只会朝玩家直线冲，撞上石柱就贴着墙原地磨，永远绕不过去。

- `Enemy` 加 `avoid_time` / `avoid_dir`。每帧先按原方向走一步，如果实际位移不到期望的 45%，判定为被挡。
- 被挡时左右各探 36 px（`dungeon.blocks_circle`），挑走得通的那一侧定为绕行方向，持续 1 秒。这 1 秒里完全走侧向（1.15 倍速），不叠原方向，否则会斜着顶在墙角原地磨。
- 两侧都不通（死角）时退回"离玩家更近的一侧"作为兜底。
- 绕行时段结束后恢复正常追踪，如果又被挡会重新判定，所以绕过一个柱角能接着追。

验证：枯骨祭坛层，敌人在石柱正下方、玩家在正上方。旧逻辑 3 秒内原地不动；现在约 0.8 秒横向绕到柱侧，越过柱角后继续接近玩家（轨迹见交付图）。

## 2026-12-15 · 向左就是原图，向右走镜像（v1.20）

贴图这个姿态本身就是朝左走的，之前按 `facing.angle()` 去转，等于在"已经朝左"的基础上再转 90°，所以向左走反而是歪的。

- 向左走 = 原图不动（`flip = 1`），向右走 = 水平镜像（`flip = -1`），两者是同一张图的镜像关系。
- 上下走读 `Enemy.last_seen_flip`（默认 1，即向左姿），只有左右移动才更新它。
- 删掉 `spin` 角度插值，不再旋转贴图。

验证：四向截图——向左是原图，向右是干净的水平翻转，上下继承各自之前那一侧。

## 2026-12-15 · 上下走沿用上次的横向姿态（v1.19）

- 向下走不再用贴图原始的朝下姿态，而是跟向左一致；向上同理，也不是原地不动。
- `Enemy` 加 `last_spin`（默认 `+PI/2`，即向左）：只有左右移动会更新它，上下移动直接读这个值，所以蜘蛛朝哪边走、竖着走时身子还保持着刚才那个侧姿。
- 向右的 -90° 就是向左 +90° 的镜像，两边互为镜像而不是各自转圈。

验证：四向截图——向右头朝右、向左头朝左、向上继承了向上之前的左姿、向下继承了右姿。

## 2026-12-15 · 只左右转头（v1.18）

上下走的时候整只蜘蛛跟着转圈，看着像在翻滚。改成只认横向：

- `target_spin = -signf(heading.x) * PI * 0.5`：左右移动转到头朝左/右，上下移动（`heading.x == 0`）回到贴图原本的朝下姿态。
- 插值保留，来回换向时是转过去的。

验证：四向截图，向上和向下都是原始姿态，向左向右各转 90°。

## 2026-12-15 · 蜘蛛头朝移动方向 + 消掉闪烁（v1.17）

### 头不朝走的方向
之前为了保住"45° 斜俯视"的手感，只做了左右镜像、不做旋转，结果横着走的时候头和身子还是冲着镜头下方。

- 贴图原本头朝 +Y（朝下），现在按 `facing.angle() - PI/2` 整张转到移动方向上；四向移动就是四个朝向，向右走头就朝右。
- 转向用 `lerp_angle` 每帧插值 0.20，换方向时是转过去而不是瞬间翻转。`Enemy` 新增 `spin` 字段存当前渲染角。

### 一闪一闪
两个来源叠在一起：

- 三帧贴图的平均亮度差得太多（猎蛛 77.5 / 89.1 / 96.5），每换一帧就亮一档，看起来像在放电。用 PIL 做整体增益把六张贴图统一到固定亮度（猎蛛 84、母蛛 117），色相不动。
- 三帧的轮廓重心不一致，抬腿那帧整体偏出去几像素，切换时整只蛛在跳。按 alpha 质心把每帧挪回同一重心（母蛛的迈步帧偏了 18 × 23 px，最明显）。
- 顺手把上版为了"显眼"堆的发光降下来：删掉脚下那圈暖色光斑，描边从八向 0.44 收到四向 0.26，染色权重 0.60 → 0.45，提亮 1.38 → 1.24。小怪在暗底上仍然认得出，但不再发亮。

验证：四向截图确认朝向；三帧截图确认腿在换、亮度与位置不再跳。

## 2026-12-15 · 蜘蛛真的迈腿了 + 刀砍到就掉血（v1.16）

### 腿为什么不动
之前是两帧整图交替，`int(gait * 0.3) % 2` 每 0.42 秒才换一次，而且两张图只差一点点，实机上几乎看不出来。现在改成三帧走一个 cycle：

- 用 image_edit 基于原贴图再生成一张"另一侧三条腿抬起"的帧，和原来的两帧凑成 `原图 → 抬腿 → 伸腿` 三帧，`gait * 1.25` 驱动，一个步态周期约 0.3 秒。
- 每帧配一个固定的身体高度 `SPIDER_BOB = [0, -1.05, 0.72]`：抬腿那帧身子略沉、撑地那帧略升。是阶梯式的、跟着帧走，不是原来那种连续正弦上下颠，所以看着像踏步而不是抖。
- 幅度按 `side / 66` 缩放，小怪和首领的起伏比例一致。

### 刀尖砍到却没有判定
蜘蛛贴图按 `2.35 × radius` 放大，视觉半径差不多是碰撞圈的 2.3 倍，而命中判定只用了 `enemy.radius`，等于刀要扎进身体中心才算。

- 新增 `_hurt_radius()`：蛛巢层的判定半径按 `1.7 ×`（首领 `1.9 ×`）放大，近战扇形和剑气命中都改用它。
- 判定仍然小于视觉半径，打的是"身体"而不是"腿外围的空气"，但不会再出现刀尖压在腿上了还不掉血。

验证：GUARDIAN（radius 26）在 46 / 56 / 66 / 76 px 四档距离下挥刀全部命中；三帧截图可见抬腿与落地的差别。

## 2026-12-15 · 蜘蛛从暗底里衬出来（v1.15）

起因：小蜘蛛本体是墨黑的，蛛巢地砖也是深青灰，两者亮度几乎一样，实机上一堆敌人糊在背景里看不清。

- 小怪整体提亮：`_draw_spider()` 里对贴图染色后再乘 `1.38 / 1.34 / 1.24` 的亮度；首领只乘 `1.10 / 1.06 / 0.96`，保住卵囊原本的青灰绿，不然会烤成橘色。
- 染色权重分级：小怪 0.60（兵种配色更明显，紫、红、蓝、青一眼分开），首领 0.22（基本保持原画）。
- 加淡描边：按四正四斜八个方向各错开 `1.8～side*0.062` px 画一层 `Color(0.93, 0.99, 0.95, 0.44)` 的剪影，再用原色盖上去，轮廓从地砖上浮起来。
- 脚下暖光与更实的投影：`_draw_local_shadow` 的 alpha 从 0.30 提到 0.42，另加一圈很淡的暖色光斑，深色蜘蛛不再像贴纸陷进地面。
- `export_presets.cfg` 升到 `version/code=16`、`version/name="1.15"`。

验证：Xvfb 960 × 600 同场景前后对比，五兵种小怪在暗地砖上的轮廓、配色与首领的卵囊色调都能分开。

## 2026-12-15 · 蜘蛛回到 45° 斜俯视、改成两帧迈步（v1.14）

起因：v1.13 把蜘蛛身体转到四个方位，朝左右时整个身子横过来像躺在地上；程序化画的六条腿不管怎么调都像插在身体上的木棍，跟手绘贴图完全不是一个质感。

- 视角回归：`_draw_spider()` 不再按 `facing` 整圈旋转，固定用贴图原本的 45° 斜俯视，只按左右镜像（`mirror`），走动时最多 0.06 弧度侧倾。
- 迈步改为两帧图集：新增 `assets/spider-stalker-walk.png`、`assets/spider-brood-walk.png`，用图像编辑基于原贴图重画成「另一条腿相位」的同一只蜘蛛，再抠白底、按 alpha 裁切缩进 512 方框。`SPIDER_STALKER` / `SPIDER_BROOD` 改成两元素数组，按 `int(gait * 0.3) % 2` 每步交替，站着时回到第一帧。
- 删掉 v1.13 的 `_spider_legs()` 与 `_limb()`：几何腿与手绘身体拼不出可信的剖面，三版参数（细长／短粗／锥形肉腿）都是「木棍插在球上」的效果，回归贴图自带的腿。
- 保留 `stride` 平滑与 0.8 px 的轻微起落，幅度远小于 v1.12 的上下颠，不会再出现原地抽动。`export_presets.cfg` 升到 `version/code=15`、`version/name="1.14"`。

验证：Xvfb 960 × 600 截图确认首领与五兵种小怪都是 45° 斜俯视、朝左右走时只镜像不翻转；5 个 gait 相位下贴图在两帧间来回切，身体不再整体旋转。

## 2026-12-15 · 蜘蛛换成六条腿独立摆动、去掉身子抽动（v1.13）

起因：上一版把整张蜘蛛贴图连身子一起上下颠，看起来是一只蜘蛛在原地抽，脚一根都不动。

- 新增两张「只有身体、没有腿」的透明底贴图 `assets/spider-brood-body.png`、`spider-stalker-body.png`：原图先用 PIL 旋转对齐到头朝上（母蛛 -135°、猎蛛 -45°），按 alpha 裁切后放成 512 方框。
- 腿改为程序化绘制：`battlefield.gd` 新增 `_spider_legs()`，左右各三条，每条三段（髋—膝—踝—足尖），带深色描边和两个关节圆点。三角步态：左前／右中／左后为一组、其余为一组，两组相位差 π，用 `cos` 做前后摆、`sin` 做抬腿（抬起时腿收短、足尖上提）。
- 身体不再抖动：删掉原来的 `sin` 上下颠与侧倾，整只蜘蛛只按 `enemy.facing` 转身，位置由移动本身推进，视觉上是整体在爬而不是原地抽。四向移动时贴图跟着摆正（朝上 0°、朝右 90°、朝下 180°、朝左 270°）。
- 身体尺寸按兵种区分：首领 0.88 × 1.14 倍 `side`、小怪 0.80 × 1.26 倍，腿长统一 0.80 倍，首领腿更长更显眼；染色仍走 `ENEMY_COLORS`。
- 旧的整蛛贴图 `spider-broodmother.png`、`spider-stalker.png` 保留在仓库里当素材，不再参与绘制。`export_presets.cfg` 升到 `version/code=14`、`version/name="1.13"`。

验证：Xvfb 960 × 600 截 5 个步态相位（gait 0 / 0.4 / 0.8 / 1.2 / 1.6），六条腿前后错开、身体位置完全不动；四向追击脚本仍无斜向位移，90 帧只换一次主轴。

## 2026-12-15 · 蛛巢层换成蜘蛛贴图、四向爬行（v1.12）

起因：蛛巢深渊里跑的还是通用多边形小怪，跟满地蛛网卵堆完全不搭；敌人斜着追人时贴图朝向乱摆，也没有任何移动动作。

- 蛛巢层（`theme == 1`）的敌人改走新分支 `_draw_spider()`：小怪统一用 `assets/spider-stalker.png`（背卵猎蛛），首领用 `assets/spider-broodmother.png`（卵囊母蛛），按 `radius` 缩放（小怪 2.35×，首领 2.85×）；用 `ENEMY_COLORS` 以 0.42 权重染色区分兵种（魅光偏紫、冲撞偏红、术士偏蓝……），死亡时缩一圈淡出。
- 首领称号跟着主题走：蛛巢层的 BOSS 现在叫「卵囊母蛛」。
- 四向移动：`run.gd` 新增 `_snap_cardinal()`，蛛巢层敌人的合速度（含冲刺与击退）量化到十字方向，速度大小不变；两个轴接近相等时沿用上一帧的主轴（`Enemy.facing`），避免在 45° 上左右打摆。
- 爬行动作：`Enemy` 新增 `facing`、`gait`、`stride` 三个字段，`stride` 按是否在移动做平滑，`gait` 随位移推进。绘制时按 `sin(gait * 10)` 做上下颠（首领 3.2 px、小怪 2.8 px）、侧倾（0.06 / 0.09 rad）、横向挤压（±5%），移动中身后交替扬两点尘土；停下后起伏归零，不会定格在歪着的姿势。
- 其它层仍走原来的多边形绘制，不受影响。`export_presets.cfg` 升到 `version/code=13`、`version/name="1.12"`。

验证：90 帧追踪里敌人面对斜向目标只切换一次主轴、位移为纯竖直 `(430, 400) → (430, 295)`，逐帧检查没有任何一帧同时存在 x、y 位移；Xvfb 960 × 600 截图核对五兵种染色、首领体型，以及 5 个步态相位下的起伏与扬尘。

## 2026-12-15 · 蜘蛛卵限量与词条过滤（v1.11）

起因：蛛巢每间房固定四块大卵堆再加 0～4 个随机卵，最多能堆到八个，一间房挤满壳；商店和宝箱在剑气没解锁前还会刷出「剑气宽度 +18%」，买了等于没买。

- 每间房的蜘蛛卵总数改成 0～4 个，按 `EGG_WEIGHTS = [32, 26, 20, 13, 9]` 加权：0 个 32%、1 个 26%、2 个 20%、3 个 13%、4 个 9%，越往后越稀有。实测 773 间房的比例是 31/25/20/13/11。
- 大卵不再是固定四块：先抽总数，再从 `BLOCKERS[1]` 的四个固定位里洗牌取 `ceil(总数 / 2)` 个当 2×2 大卵，其余撒成 58～104 px 的小卵。所以 0 个卵的房间完全没有阻挡，4 个卵的房间是 2 大 2 小，尺寸梯度还在。
- `dungeon.gd` 的 `enter()` 把蛛巢单独拆成一支：清空 `Room.obstacles`，瓦片由 `_ensure_eggs()` 自己填；`_ensure_eggs()` 每次进房都会按当前 `broken` 状态重铺未碎大卵的碰撞，打碎的不会复活。
- 词条过滤：`run.gd` 新增 `WAVE_ITEMS = [7]` 与 `_item_pool()`，剑气（九级）没解锁前把「霜纹符」从池子里剔除；商店三个货位与宝箱两张卡都改从 `_item_pool()` 抽，宝箱去重也改成在池内轮转，不会再指向被剔除的词条。
- `export_presets.cfg` 升到 `version/code=12`、`version/name="1.11"`。

验证：120 个种子共 773 间房的卵数直方图 `[243, 192, 156, 100, 82]`；一级时词条池为 7 项（不含霜纹符）、九级时为 8 项；打碎大卵后 `blocks_circle` 由 true 转 false，重进房间仍为 false；Xvfb 960 × 600 截图核对 4 卵房（2 大 2 小）与单卵房的疏密。

## 2026-12-15 · 蓄力时可行走、可转瞄准（v1.10）

起因：按住蓄力时角色虽然逻辑上还能动，画面上一直是举刀那一个姿势，触屏上按住「蓄」也找不到改方向的办法，实际手感就是「站定锁死」。

- 边走边蓄有走动表现：`battlefield.gd` 的 `_swordsman_frame()` 原来在 `charging` 时直接返回第 5 帧（举刀），现在只有站着蓄力才摆举刀，一旦 `walking` 就回到正常行走帧，走位和蓄力能同时看出来；`_draw_charge()` 里在移动时补两点脚后浮尘。
- 触屏蓄力可转向：`touch_controls.gd` 新增 `charge_aim_vec`，按在「蓄」上的那根手指往外拖 22 px 以上就取出方向，松手清零；`_draw()` 在按钮外侧画出方向线和端点。
- 方向优先级：`Main.gd` 里改为「斩」拖动方向 → 蓄力拖动方向 → 蓄力时摇杆方向，摇杆推到哪剑气就朝哪；蓄力中 `aim_dir` 为空时不再吸附最近敌人，只在松手前保持玩家自己定的朝向，避免剑气被敌人拽走。
- 蓄力里加瞄准提示：`_draw_charge()` 沿当前方向画一条由短变长、由淡变实的指示线和箭头，满蓄时最醒目，拖着按钮转的时候能直接看到剑气往哪出。
- 蓄力移动速度不做削减，仍是正常步速；`export_presets.cfg` 升到 `version/code=11`、`version/name="1.10"`。

验证：脚本里按住蓄力同时推摇杆 66 帧，玩家位移 `(151.2, 38.5)`、`charge_time=1.10`、`aim=-2.60`，松手当帧 `swing.charged=true`、`swing.angle==aim`；触屏模拟按下「蓄」后拖到 `(766,356)` 得到 `charge_aim_vec=(-0.98, 0.20)`，再拖到 `(820,300)` 变 `(-0.36, -0.93)`，松手归零；Xvfb 960 × 600 加 `--touch` 截图核对行走帧、脚下浮尘、瞄准箭头与「蓄」按钮的方向线。

## 2026-12-15 · 首层固定蛛巢深渊、可打碎的蜘蛛卵（v1.9）

起因：第 1 层永远是血石地窟，重开一眼就认得出；蛛巢层的四块卵堆只是死挡路，玩家没理由去碰它们。

- 首层改为固定「蛛巢深渊」：`dungeon.gd` 的 `_roll_themes()` 由「首层血石 + 其余洗牌」改成 `theme_order = [1]`，随机池换成 `[0, 2, 3, 4, 5, 6]`，血石地窟降为第 2～7 层可能抽到的主题之一。`generate()` 里原本按 `depth == 0` 走血石分支，改为按 `theme == 0`，血石层无论落在第几层都用它那张专属整图和障碍图集；`run.gd` 里首领称号也改成跟 `theme` 走，屠夫回到血石层才会出现。
- 蛛巢卵变成可破坏对象：`dungeon.gd` 新增内部类 `Egg{pos, side, radius, spin, area, hp=4, broken, flash, break_time}` 与 `Room.eggs`、`_ensure_eggs()`。原来 `BLOCKERS[1]` 的四块 2 × 2 卵堆先登记成大蜘蛛卵（`area` 记下 2 × 2 格、`side=118`），再按 `hash([map_seed, depth, room.cell, 517])` 每间房随机追加 0～4 个尺寸 58～104 px 的小卵，避开墙格、阻挡物外扩 14 px、房间中心与出生点 84 px，且彼此不重叠。
- 打碎规则：`run.gd` 的 `_damage_egg()` 让每刀扣一点，四点打空即碎；大蜘蛛卵碎掉时调 `dungeon.open_area()` 把 2 × 2 格填回地面并掉 1 金币，小卵只碎不爆金币。近战（`Swing.egg_hits`）与剑气（`Shot.egg_hits`）各自去重，同一刀或同一发剑气只算一下。断裂的卵在离房重进后保持碎裂——`enter()` 重新填瓦片前先查 `_broken_egg_at()`，已碎的格子不再恢复成墙。
- 卵会挡路：`run.gd` 新增 `_egg_blocks()` 与 `_move_player()`，玩家行走和冲刺都改走这条分轴滑动路径，贴着卵也能蹭过去而不是硬顶。
- 绘制：`battlefield.gd` 新增 `_draw_eggs()`，画投影、按 `side` 缩放蛛巢卵图、每掉一点血补一道裂纹、挨打时白闪、打碎时扩散体液环加七点卵壳飞溅。大卵只当环境物，不给常驻标记；小卵带一圈极淡的活性光，四颗耐久点在玩家 150 px 内或已经掉血时才亮。蛛巢层的旧阻挡物绘制改为跳过，由蛋统一负责。
- 素材：`Godot/assets/spider-broodmother.png`、`spider-stalker.png` 两张 512 px 透明底手绘蜘蛛（卵囊母蛛、背卵猎蛛）入库备用。
- `export_presets.cfg` 升到 `version/code=10`、`version/name="1.9"`。

验证：三个种子首层均为「蛛巢深渊」，血石分别落到第 4 / 2 / 2 层；seed22 第 1 层起始房 2 个、第 2 层 4 个随机小卵，seed11 某房 0 个，覆盖 0～4 的上下限；连砍四刀 `hp 4→0 broken=true`，大卵所在格 `blocks_circle` 由 true 变 false，金币 +1，离房重进仍是碎的；朝卵走 30 帧被卡在距卵 29.7 px，剑气命中使 `hp 4→3`。Xvfb 960 × 600 截图核对大卵与小卵的尺寸梯度、裂纹和靠近才出现的耐久点。

## 2026-12-15 · 层主题随机化、剑气宽度与蓄力（v1.8）

起因：每局七层的主题顺序固定，重开几次就背下来了；霜纹符给剑气多发弹让手感变散；剑气一直只能点按，缺少一个「攒一刀」的手段。

- 层主题随机：`dungeon.gd` 新增 `theme_order`、`_roll_themes()`、`theme_at()`。第 1 层固定血石地窟，第 2～7 层从其余六个主题里洗牌后依次排入，每次开局重新洗。难度仍按层号递增，敌人数 `3 + depth + randi(0,1)`、血量 `1 + 0.38 * depth`、首领阶段与血量都只看 `depth`，不跟着主题走。
- 美术与碰撞跟着主题走：`battlefield.gd` 的 `ROOM_ART`、`ROOM_PROP`、`FLOOR_COLORS` 和 `dungeon.gd` 的 `BLOCKERS` 全部改为按 `theme` 索引，`enter()` 与 `_ensure_decor()` 也用 `theme == 0` 判断血石层。HUD 层名与进场横幅改读 `theme_at(depth)`。
- 剑气宽度：`player.extra_waves` 换成 `wave_width`，霜纹符效果由「剑气额外弹 +1」改为「剑气宽度 +18%」。剑气改为单发，宽度写进 `Shot.width`，绘制时放大弧半径并加粗刀身与辉光，命中判定改为 `28 * sqrt(width) + enemy.radius`。
- 九级蓄力：新增 `CHARGE_TIME 1.0`、`CHARGE_WIDTH 1.65`、`CHARGE_DAMAGE 1.45`、`CHARGE_OVERHOLD 1.8`。按住时角色站定举起太刀（复用第 5 帧蓄势动作），脚下画收拢光环与旋转气流，头顶画蓄力条；满一秒松手放出加宽 1.65 倍、伤害 1.45 倍的剑气，按住超过 1.8 秒自动放出，不到一秒就松手则取消。
- 触屏新增「蓄」按钮（`(836, 342)`、半径 38，仅在剑气解锁后出现），按住时用摇杆方向瞄准；桌面绑定 K 键与鼠标右键。
- `export_presets.cfg` 升到 `version/code=9`、`version/name="1.8"`。

验证：三个种子分别打出「血石→枯骨→熔铁→蛛巢→残刃→丝网→王庭」「血石→蛛巢→丝网→熔铁→枯骨→王庭→残刃」「血石→蛛巢→熔铁→枯骨→丝网→残刃→王庭」三套不同顺序；按住蓄力 72 帧后 `charging=true`、`charge_time=1.18`，松手当帧 `swing.charged=true`，随后放出 1 发 `width=1.65` 的剑气；Xvfb 960 × 600 截图核对满蓄条、松手后的加宽剑气以及六层随机主题下的阻挡物对齐。`--headless` 导出 APK 成功，`aapt` 读到 `versionCode='9' versionName='1.8'`。

## 2026-12-15 · 第 2～7 层手绘整图背景与主题阻挡物（v1.7）

起因：v1.5 用无缝纹理切 8 × 8 地砖平铺，再加上冷色压暗的墙块，实机看仍然是「一片纹理 + 一堆方块」，和第一层血石地窟那张 798 × 456 的手绘整图差距太大。这一版把非首层的地面、墙面和角落陈设全部换成整幅手绘房间图，并给每层配一套主题阻挡物。

- 新增 `Godot/assets/room-{cobweb,ossuary,forge,silk,throne,blade}.png`，各 798 × 456，与房间像素尺寸一致。六张由图像生成得到俯视手绘房间图，再用 PIL 放大、锐化（UnsharpMask 1.2/42%）并按各图自身亮度分布求 gamma（0.79～1.30）把均值归到 39～50，最后混 18% 灰度降饱和，避免六层色调跳变。
- 新增 `Godot/assets/prop-{cobweb,ossuary,forge,silk,throne,blade}.png`，各 512 × 512 带透明通道，分别是蜘蛛卵囊堆、骨堆骷髅、铁砧煤火、巨型丝茧、断裂金纹石柱、断刀盾牌堆。生成时直接输出透明底，按 alpha 裁切后等比缩放进 512 方框。
- `dungeon.gd` 新增 `BLOCKERS` 常量表，第 1～6 层各给一串 `Rect2i`，全部按 2 × 2 格布置；`enter()` 里不再写死 `_fill` 的墙位，而是读表填充并在 `Room.obstacles` 里记一份，供绘制层直接使用。第 2 层由原来的两根 2 × 6 柱改成四块分散的 2 × 2，让中间留出走位。
- `dungeon.gd` 新增 `Room.decor` 与 `_ensure_decor()`：每个非首层房间首次进入时按 `hash([depth, room.cell, 913])` 生成 5～8 个地面装饰格，跳过四个门廊、上下门口通道和房间中心，保证装饰不影响走位。
- `battlefield.gd` 的 `_draw_room()` 去掉 v1.5 的切砖分支和 `THEME_FLOOR` 常量：非首层改为 `draw_texture_rect` 整图铺满 798 × 456，再叠两层内容。阻挡物走新增的 `_draw_theme_prop()`，以碰撞区中心对齐、按格坐标决定水平翻转与 90° 旋转、外扩 42 px 让美术压到地面，绘制前先用 `_draw_ground_shadow()` 画一圈椭圆投影，物体不再像贴纸。地面装饰复用同一函数，压扁到 0.6、透明度 0.52，看起来是摊在地上的碎片而不是立着的物件。
- 删除 v1.5 的 `assets/theme-*.png` 与对应绘制路径。
- `touch_controls.gd`：「闪」按钮底色从 0.34 / 0.16 降到 0.27 / 0.13，冷却弧 0.76 → 0.61，文字 0.45 + 0.47 → 0.36 + 0.38，整体透明度下调 20%。
- `export_presets.cfg` 版本号升到 `version/code=8`、`version/name="1.7"`。APK 从 29.7 MB 增至 33.9 MB，增量全部来自六张整图和六张阻挡物。

验证：Xvfb 960 × 600 逐层截图六张，第 2～7 层的墙体、地砖、角落陈设与阻挡物均来自整图，无平铺接缝；带 `--touch` 截图确认「闪」按钮明显变淡。`--headless --export-debug "Android"` 导出成功，`aapt dump badging` 读到 `versionCode='8' versionName='1.7'`。`Godot/tests/migration_smoke.gd` 在 Xvfb 下会在命中反馈一段失败：`get_local_mouse_position()` 取到窗口中心，`Dungeon.CENTER.direction_to(...)` 退化成零向量，敌人被生成在玩家身上，后续断言连带失配。这是测试脚本依赖真实鼠标位置所致，与本轮改动无关；同一文件里直接构造 `Run` 的 `_test_combat` 仍然通过，玩家在真机上也能正常出刀。

## 2026-12-15 · 手机端与手感迭代（v1.1–v1.6）

这一段是从桌面版推到手机可玩之间的连续改动，此前只在本地迭代、未入库，本次一并提交。

- v1.1 触屏可玩：新增 `touch_controls.gd`（左下虚拟摇杆 + 右下「斩」按钮，多指分别处理），`project.godot` 关闭 `pointing/emulate_mouse_from_touch`、锁定横屏 `window/handheld/orientation=4`，开启 `textures/vram_compression/import_etc2_astc`；新增 `export_presets.cfg` 的 Android 预设（arm64-v8a、target 36、min 24）与 `assets/icon*.png` 三套启动图标。修掉真机上「奖励二选一卡住」和「换房后地图不刷新」两个 bug，后者由 `room_revision` 变化时补 `background.queue_redraw()` 解决。
- v1.2 商店可用：`_update_pickups` 支持轻触购买（点击点距商品 < 52 px 且玩家距商品 < 175 px 即成交，金币不足不扣不卖），`_draw_pickup` 给可买商品加金色描边、标签改成「名称 · N 金」，`Main._draw_shop_hint` 在 (480, 464) 画一条「名称 + 效果 + 价格 + 轻触购买」的商品说明。突刺位移从 380 降到 250。
- v1.3 剑气与环斩：`Run.Shot` 增加 `max_life`，剑气飞行改为 `move_toward(heading * 420, 480 * dt)` 逐渐减速；`_draw_wave` 换成 16 段逐顶点 alpha 的三角带，内缘亮、外缘 0.14、两端按 sin 收尖，并加后移残影、外层辉光、内芯白弧、碎光和出鞘爆点。环斩时 `_player_direction` 改取 `attack_angle` 对应的朝向，人跟着刀转；`_draw_spin_trail` 画三层残影加三条旋转气流弧，扫完补一圈扩散环，`katana_rig.draw_smear` 的环斩窗口从 0.105 拉到 0.22。
- v1.4 房间与首领：房间目标数改为 `mini(11, 5 + depth + randi(1, 2))`，游走上限 9000 次，实测第 2 层 7～8 间、第 3 层 8～9 间、第 4 层 9～10 间；`_boss_position` 从 7 个候选点里挑离玩家最远且 `blocks_circle(34)` 为空的位置，进首领房额外给 0.85 s 无敌，不再一进门就被贴脸。新增冲刺与奔跑：`DASH_SPEED 440`、`DASH_DURATION 0.16`、`DASH_COOLDOWN 0.52`、`DASH_INVULNERABLE 0.26`、`SPRINT_MULTIPLIER 1.45`，按下即冲、按住转奔跑，`dash_trail` 保留 8 个点画青色残影；触屏加「闪」按钮（中心 (714, 498)、半径 44、判定 ×1.28），用冷却弧和变暗表示不可用。
- v1.5 层主题地砖（已在 v1.7 撤回）：用图像生成六张 2048 × 2048 无缝石材纹理，PIL 统一缩到 912 × 912、亮度归一到 47、降饱和后裁中心 304 × 304 当 8 × 8 地砖片，墙面复用同片加冷色 `modulate` 和描边，四周叠三层渐暗。
- v1.6 特效补充：剑气补羽化拖尾（3 片后移残影，尺寸 0.95^i、alpha 0.15/i），奔跑时脚下画三条随时间流动的速度线和长尾线，配两点扬尘。

验证：每个版本都通过 Xvfb 截图与真机安装核对；v1.6 APK 为 versionCode 7 / 1.6，约 29.7 MB。

## 2026-12-15 · 60 帧设置

- 将 Godot 的渲染上限设为 60 FPS，物理和战斗固定更新从 120 Hz 降到 60 Hz，便于在高刷显示器上控制渲染开销。命中停顿仍按秒计时。
- 在同一台 180 Hz 显示器上以 960 × 600 窗口分别采样标题和战斗场景。两者从约 180 FPS 降至约 60 FPS。运行 `Godot/Play.cmd test`，启动、命中反馈和 13,568 次房门检查通过。

## 2026-12-15 · 工程规范

- 新增项目根目录 `AGENTS.md`，要求每次改动记录原因、范围、行为变化和验证结果，并明确可读性和性能验证要求。已核对本地与仓库中的规范一致。

## 2026-12-15 · Godot 原生版

- 将战斗、房间生成、输入、界面和绘制迁至 Godot。桌面版启动和回归测试由 `Godot/Play.cmd` 提供。
- 从主分支移除旧 C++ 扩展和历史截图。双语 README 更新为血石地窟近战和首领战的 Godot 实机截图。
- 血石地窟加入死牢背景、血迹、残骸、随机摆放障碍物和俯视铁门，首领命名为「屠夫」。进门后从相连的对面门口进入，并保留原来的门道位置。
- 主角换用八方向 Q 版像素动作。步态按实际位移推进，左右跑步使用骨骼，太刀绑定手腕。出刀使用各方向的斩击残影，收刀衔接站立或跑步。
- 新增独立的 [Combat Feedback](Godot/combat_feedback.gd) 节点。肉身命中产生火花和血滴，装甲命中产生金属火花，并触发相应音效、击退和短促的镜头位移。普通／装甲命中分别停顿 90／110 ms，随后在 60 ms 内恢复全速。
- `Godot/Play.cmd test` 覆盖启动、八方向、跑步和收刀衔接、命中反馈、奖励、关卡推进以及 13,568 次房门检查。
