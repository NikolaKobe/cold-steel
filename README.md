# 冷刃回廊 · Cold Steel Corridor

[English](README.en.md) · [Godot 工程](Godot/project.godot) · [开发记录](CHANGELOG.md) · [MIT 许可](LICENSE)

一款俯视角像素动作肉鸽。带着霜月太刀深入随机地牢，在战斗房、宝藏房和商店之间选择路线，挑战各层首领。鼠标出刀跟鼠标瞄准、键盘攻击（J / 空格 / K）朝角色当前面向出刀，在移动中衔接月斩、横抹和大劈剑气。主城是 HD-2D 的蔓芭小镇，可自由行走，在工坊、告示板与藏经阁间整备，再从回廊之门选区域出发。桌面用键鼠，手机用虚拟摇杆和「斩」「闪」「宝」按钮（靠近商品时「斩」会变成「购买」按钮），同一套工程还能导出 Android APK。

## 游戏截图

蔓芭小镇（HD-2D 主城）与七页签整备界面：

![蔓芭小镇黄昏广场](screenshots/hub-city.png)

![主城交互与六页签整备界面](screenshots/hub-city-ui.png)

血石地窟的近战与首领战：

![血石地窟中的太刀近战](screenshots/bloodstone-combat.png)

![血石地窟首领屠夫](screenshots/butcher.png)

第 2 层到第 7 层各有一张手绘整图房间和一套主题阻挡物：

![六层主题背景：蛛巢深渊、枯骨祭坛、熔铁铸庭、丝网回廊、无冠王庭、残刃之底](screenshots/themes.png)

手机端的虚拟摇杆与「斩」「闪」按钮：

![手机触屏操作界面](screenshots/mobile-touch.png)

## 从源码运行

当前桌面版使用 Godot 4.8 标准版。在 Godot 中导入 `Godot/project.godot`，按 F5 启动。Windows 也可以在仓库根目录运行以下命令。如果 `godot` 已在 PATH 中，可跳过第一行。

```powershell
$env:GODOT_EXE = "C:\Tools\Godot\Godot_v4.8-stable_win64_console.exe"
.\Godot\Play.cmd test
.\Godot\Play.cmd
```

`test` 会先导入素材，再运行无窗口回归测试。成功时输出 `PASS startup, eight directions, walk and swing handoff, combat, hit feedback, rewards, floor progression, 13568 door checks`。

## 导出 Android APK

导出预设写在 [export_presets.cfg](Godot/export_presets.cfg) 的 `Android` 一节：arm64-v8a、目标 SDK 36、最低 24、横屏、包名 `com.lengrenhuilang.coldsteel`。需要 Android SDK（含 build-tools 与 platforms）和 JDK 17，签名使用本机调试密钥，不随仓库分发。

```bash
godot --headless --path Godot --import
godot --headless --path Godot --export-debug "Android" path/to/coldsteel.apk
```

改过素材或脚本后先跑一次 `--import`，否则导出会用到旧的导入缓存。`project.godot` 里开启了 ETC2/ASTC 纹理压缩，导出完成后记得删掉同目录的 `.idsig`。

## 操作

| 动作 | 键鼠 | 触屏 |
| --- | --- | --- |
| 移动与瞄准 | WASD 或方向键移动；鼠标左键攻击按鼠标瞄准，键盘 J / 空格攻击朝角色面向（正在按移动键时取其方向） | 左下虚拟摇杆，方向即朝向 |
| 开始、攻击、确认 | J、空格或鼠标左键，按住可连续攻击（攻速加成会同时加快出招动画与冷却） | 右下「斩」按钮，按住连续攻击 |
| 魔族重击四连 | 觉醒魔族后普攻变为重斩→横扫→突刺→坠月（跃起下砸），每段独立判定与命中帧；第四段落地收招刀不插地；血怒期间第四段会追击面前 ±55°、220 像素内最近的敌人 | 同左，点击「斩」逐段衔接四连 |
| 闪避与奔跑 | Shift 或 L（闪避）；Shift 长按转奔跑 | 右下「闪」按钮，按下冲刺，按住转奔跑 |
| 蓄力剑气 | 按住 K 或鼠标右键（1 级解锁，蓄力期间锁方向禁移动） | 按住「蓄」按钮，满一秒松手放出加宽剑气 |
| 主城整备（PC） | WASD 移动，Shift 奔跑，J/空格/回车交互，Q/E 切换地标或页签，M 小镇地图，Tab 整备面板，Esc 返回，标题页 T 直达传承，「副本」页按 F 进入选中的副本，其他页按 F 进蛛巢深渊 | — |
| 选择奖励 | A / D 或左右方向键 | 左右轻触 |
| 购买 | 靠近商品按 J | 靠近商品后右下角的「斩」变为「购买」按钮，按下购买（不再轻触商品购买） |
| 使用宝物 | 按 N 或点击左上角宝物按钮（主动宝物：「隐身烟雾」下砸后隐身+无敌 5 秒；「并列」激活后 10 秒内生成幻影，按主角 0.5 秒前的移动与攻击行动并造成 20% 伤害，影袭期间幻影消失、结束后重新出现；蓄力时同步播放最新蓄力动画，整体不透明度为原幻影的 50%；买到即永久拥有、不再消耗次数，使用/激活后 10 秒冷却（并列 30 秒）；同一时间只能拥有一件宝物，获得新宝物会顶掉旧宝物；商店每间 3 件道具 + 2 件宝物） | 右下角「宝」按钮（在「蓄」和「闪」之间，带剩余时间 / 冷却剩余秒数与恢复环） |
| 放大卡牌技能 | 1 / 2 / 3，或点击屏幕下方技能槽；用鼠标出刀时朝鼠标放，用键盘出刀时朝面前放 | 点屏幕下方技能槽，朝面前放 |
| 插小卡牌 | 靠近按 J，A / D 选插槽，J 插入，Esc 不要 | 按「拾取」或「购买」，点插槽选中，再点一次插入 |
| 暂停与恢复 | P 或 Esc | 右上角暂停键 |
| 结算后重开 | R | 轻触提示区 |

## 地牢与层主题

蛛巢深渊前三层随机生成 6～8、10～15、18～24 间战斗房，宝箱、商店等奖励房另加、都在岔路上；下层之门固定在最远的房间，清完那间就能下楼；地图只显示去过的房间；其他副本每层 6 到 11 间。七个副本各自独立，在小镇的「副本」页挑选：蛛巢深渊（4 层，最后一层是固定的圆形巨厅）、血石地窟（3 层）、枯骨祭坛、熔铁铸庭、丝网回廊、无冠王庭、残刃之底（各 1 层）。每局只打一个，打完首领就结算并返回小镇；难度在副本内按层号递增。

蛛巢深渊的敌人换成了专属手绘蜘蛛贴图：小怪是背卵猎蛛，首领是卵囊母蛛。这一层的蜘蛛只走上下左右四个方向，斜着追人时会先走主轴再拐弯，配上爬行的起伏和扬尘。

蛛巢深渊的房间里散布着蜘蛛卵：四块大卵堆原本就是障碍，另外每间房还会额外长 0 到 4 个大小不一的小卵。所有卵都是四刀打碎，大卵碎掉后占的格子会打开并掉一枚金币，被打破的卵不会在本局重新长回来。

每层都有一张 798 × 456 的手绘房间整图，砖墙、地砖和角落陈设画在同一张里；内部阻挡物用同主题的整块美术盖住碰撞区，地面再散落若干小件装饰。第 1 层另有一套大件障碍和一套小件障碍图集。所有内部阻挡都按 2 × 2 格布置，碰撞与美术一一对应。

## 怪物攻击令牌

怪物的出手受令牌限制：开局近战令牌 2 枚、远程令牌 1 枚，同一时间最多只有这么多只怪处于出招中；一招放完（蜘蛛招式收势结束、骷髅收招、冲锋硬直结束、瞬发的接触/施法/齐射在占用时间结束后）或怪物死亡即归还。每首次踏入 5 间新房（跨层累计，初始房与每层起点房各算 1 间，旧房重进不重复计），总令牌 +1，随机加到近战或远程池。吐丝、吐毒、术士施法、齐射 Boss 用远程令牌，咬、扑、砸、喷火、挥砍等近战招用近战令牌；守关的葬刀蛛只独占一间房，不与其他怪争令牌。令牌数量与已过房间数写入崩溃存档。

## 代码导航

| 位置 | 当前职责 |
| --- | --- |
| [Main.gd](Godot/Main.gd) | 输入、界面、场景接线及 60 Hz 模拟调度。渲染上限为 60 FPS |
| [town/](Godot/town/) | 主城「蔓芭小镇」：场景、草坪、河水、植物、小动物、按钮与手绘地图 |
| [hub_city.gd](Godot/hub_city.gd) / [pc_hub_ui.gd](Godot/pc_hub_ui.gd) | 主城基类（光照、镜头、行走、交互；旧主城仍可用）与七页签整备界面 |
| [data_registry.gd](Godot/data_registry.gd) | 统一读取与校验 `Godot/data/*.json`（道具、宝物、怪物、招式、地牢主题、材质与主城配置） |
| [run.gd](Godot/run.gd) / [dungeon.gd](Godot/dungeon.gd) | 战斗、敌人、房间生成、层主题、障碍物和门的连接 |
| [soul_cards.gd](Godot/soul_cards.gd) / [card_art.gd](Godot/card_art.gd) | 灵魂卡牌：局内的大小卡、主动技能；立绘（没有正式图时画砂岩占位）。放技能时的 Boss 虚影在 [boss_phantom.gd](Godot/spiders2d/boss_phantom.gd)，收藏与出战名单在 [meta.gd](Godot/meta.gd)，数值在 `cards.json` |
| [battlefield.gd](Godot/battlefield.gd) | 房间整图、主题阻挡物、角色、武器和特效绘制 |
| [touch_controls.gd](Godot/touch_controls.gd) | 触屏虚拟摇杆与「斩」「闪」「蓄」「宝」按钮，含按下判定、冷却与宝物进度表现 |
| [side_run.gd](Godot/side_run.gd) / [katana_rig.gd](Godot/katana_rig.gd) | 左右跑步骨骼及肩、肘、腕、刀的攻击链 |
| [combat_feedback.gd](Godot/combat_feedback.gd) | 火花、血滴、震屏、命中停顿和音效。参数可在 [Main.tscn](Godot/Main.tscn) 的 `CombatFeedback` 节点调节 |
| [export_presets.cfg](Godot/export_presets.cfg) | Web 与 Android 两套导出预设，APK 版本号也在这里 |
| [migration_smoke.gd](Godot/tests/migration_smoke.gd) | 启动、动作衔接、战斗反馈、房门和关卡推进回归测试 |

当前 Godot 版本直接运行 GDScript。[旧网页版](index.html)可独立打开。第三方图集的许可随素材存放在 [Godot/tilemap](Godot/tilemap/)。