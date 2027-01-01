# Spine 运行库

负岳蛛和两张大卡的虚影用官方的 spine-godot 播放骨骼动画；葬刀蛛本体已改成逐帧像素图（`Godot/spiders2d/reaper_sprites.gd`），不需要它。运行库不在仓库里，没装时项目照样能跑，只是负岳蛛会画成普通多边形、大卡没有虚影。

## 安装

1. 在 <https://esotericsoftware.com/spine-godot> 下载 GDExtension（4.3，给 Godot 4.7.2 编译的那份；已在 Godot 4.8 上验证）。
2. 把压缩包里的 `bin/` 放到 `Godot/` 下，得到 `Godot/bin/spine_godot_extension.gdextension`。
3. 重新打开项目，让它导入 `Godot/spiders2d/reaper/`。

## 授权

运行库受 Spine Runtimes License 约束，学习用途和开源项目都没有豁免：

- 自己集成、评估不需要 Spine 编辑器授权。
- 把带运行库的游戏发给别人玩之前，要么自己持有有效的 Spine 编辑器授权，要么每位使用者各自持有。
- 分发运行库时必须附上它的许可证全文和版权声明。

以官方条款为准：<https://esotericsoftware.com/spine-runtimes-license>。

## 更新骨架

骨架、图集和招式时间表都由仓库外的 `art/spider-boss/tools/` 生成：先 `python rig.py`，再 `python to_game.py`。导出的数据版本必须和运行库同为 4.3。
