# 开发记录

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
