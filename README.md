# 冷刃回廊 · Cold Steel Corridor

[English](README.en.md) · [Godot 工程](Godot/project.godot) · [MIT 许可](LICENSE)

一款俯视角像素动作肉鸽。你带着一把霜月太刀进入随机生成的地牢，穿过战斗房、宝藏房和商店，在首领战前选择强化方向。用鼠标控制出刀方向，在移动中衔接月斩、突刺和剑气。

![早期 C++ 版本战斗画面](cpp/screenshots/combat.png)

*上图来自早期 C++ 版本。[更多历史截图](cpp/screenshots/)*

## 从源码运行

当前桌面版支持 **Windows x64**。安装 Godot 4.8 标准版和 Visual Studio Build Tools，勾选「使用 C++ 的桌面开发」及 Windows SDK。仓库已包含 GDExtension 接口头文件，首次运行需编译 DLL。

在仓库根目录打开 PowerShell，将第一行替换为本机 Godot 控制台程序路径。如果 PATH 中已有 `godot`，可跳过第一行。

```powershell
$env:GODOT_EXE = "C:\Tools\Godot\Godot_v4.8-stable_win64_console.exe"
.\Godot\Play.cmd test
.\Godot\Play.cmd
```

测试命令会重新编译扩展，运行房门和战斗回归测试，再无窗口验证标题、开始、暂停与恢复。成功时输出 `PASS title play pause resume`。普通启动仅在 DLL 缺失时编译。修改 C++ 后请关闭游戏和编辑器，再运行测试命令。

只需构建扩展时，运行 `.\Godot\native\build.cmd`。生成的 `Godot/corridor.dll` 可供编辑器加载。导入 `Godot/project.godot` 后按 F5 运行。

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
| [Main.gd](Godot/Main.gd) | 采集输入，按 120 Hz 固定步长推进模拟，更新 960 × 600 纹理 |
| [bridge.cpp](Godot/native/bridge.cpp) | 注册 CorridorCore，解码输入并返回 RGBA 帧和游戏状态 |
| [game](Godot/native/src/game/) | 战斗、敌人 AI、房间生成、物品与数值 |
| [render](Godot/native/src/render/) 和 [view](Godot/native/src/view/) | C++ 软件绘制、文字、界面和特效 |
| [tests](Godot/native/src/tests/) | 房门与战斗回归测试、快照工具源码 |

后续计划将界面、场景管理、动画和音效交给 Godot，并用着色器和粒子实现刀光、残影与环境光影。当前仍由 C++ 绘制完整画面。

[旧网页版](index.html) 可独立打开，内容与 Godot 版可能不同。旧桌面版的构建脚本可从 Git 历史查阅。
