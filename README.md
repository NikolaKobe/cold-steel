# 冷刃回廊 · Cold Steel Corridor

[English](README.en.md) · [Godot 工程](Godot/project.godot) · [开发记录](CHANGELOG.md) · [MIT 许可](LICENSE)

一款俯视角像素动作肉鸽。带着霜月太刀深入随机地牢，在战斗房、宝藏房和商店之间选择路线，挑战各层首领。用鼠标控制出刀方向，在移动中衔接月斩、突刺、环斩和剑气。

## 游戏截图

![血石地窟中的太刀近战](screenshots/bloodstone-combat.png)

![血石地窟首领屠夫](screenshots/butcher.png)

## 从源码运行

当前桌面版使用 Godot 4.8 标准版。在 Godot 中导入 `Godot/project.godot`，按 F5 启动。Windows 也可以在仓库根目录运行以下命令。如果 `godot` 已在 PATH 中，可跳过第一行。

```powershell
$env:GODOT_EXE = "C:\Tools\Godot\Godot_v4.8-stable_win64_console.exe"
.\Godot\Play.cmd test
.\Godot\Play.cmd
```

`test` 会先导入素材，再运行无窗口回归测试。成功时输出 `PASS startup, eight directions, walk and swing handoff, combat, hit feedback, rewards, floor progression, 13568 door checks`。

## 操作

| 动作 | 输入 |
| --- | --- |
| 移动与瞄准 | WASD 或方向键移动，鼠标瞄准 |
| 开始、攻击、确认 | J、空格或鼠标左键，按住可连续攻击 |
| 选择奖励 | A / D 或左右方向键 |
| 购买 | 靠近商品按 J |
| 暂停与恢复 | P 或 Esc |
| 结算后重开 | R |

## 代码导航

| 位置 | 当前职责 |
| --- | --- |
| [Main.gd](Godot/Main.gd) | 输入、界面、场景接线及 60 Hz 模拟调度。渲染上限为 60 FPS |
| [run.gd](Godot/run.gd) / [dungeon.gd](Godot/dungeon.gd) | 战斗、敌人、房间生成、障碍物和门的连接 |
| [battlefield.gd](Godot/battlefield.gd) | 地图、角色、武器和特效绘制 |
| [side_run.gd](Godot/side_run.gd) / [katana_rig.gd](Godot/katana_rig.gd) | 左右跑步骨骼及肩、肘、腕、刀的攻击链 |
| [combat_feedback.gd](Godot/combat_feedback.gd) | 火花、血滴、震屏、命中停顿和音效。参数可在 [Main.tscn](Godot/Main.tscn) 的 `CombatFeedback` 节点调节 |
| [migration_smoke.gd](Godot/tests/migration_smoke.gd) | 启动、动作衔接、战斗反馈、房门和关卡推进回归测试 |

当前 Godot 版本直接运行 GDScript。[旧网页版](index.html)可独立打开。第三方图集的许可随素材存放在 [Godot/tilemap](Godot/tilemap/)。
