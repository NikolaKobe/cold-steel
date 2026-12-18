# 开发记录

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
