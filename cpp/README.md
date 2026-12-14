# 冷刃回廊 · Cold Steel Corridor（C++ 版）

像素风俯视角肉鸽，主角只有一把「霜月太刀」。这是网页版的 C++ 重写：

- Windows x64 用 MSVC 和 CMake 构建。首次构建从 NuGet 获取 WebView2 SDK，并将上级目录 index.html 的绘图代码嵌入 EXE。运行需要 WebView2 运行时。
- Canvas 以最高 60 FPS 绘制 C++ 世界快照。最高层数和单局最高击杀保存在 %LOCALAPPDATA%\ColdSteel\records.txt。MinGW、无窗口模式及 SDL2 沿用软件渲染。
- 逻辑：固定 120Hz 步长，与画面刷新解耦

## 目录结构

```
src/
  main.cpp              入口：装配、主循环、命令行参数、无窗口自动驾驶
  core/                 纯数据与数学
    Types.h             Vec2/RectI/颜色/几何工具
    MathUtils.h         缓动、阻尼、极坐标
    Rng.h               确定性随机（同 seed 同局面）
  render/               绘制基础设施
    Framebuffer.h/.cpp  ARGB 帧缓冲、矩形/圆/线/混合
    PixelFont.h/.cpp    UTF-8 点阵文字排版
    font_glyphs.cpp     771 个中英文字形（自动生成）
    Palette.h           UI 色板
  platform/             平台层
    Input.h/.cpp        键位状态（按下/触发/释放）
    FrameSink.h         输出后端接口
    PpmSink.h/.cpp      无窗口：逐帧写 PPM
    Win32Sink.h/.cpp    Windows 原生窗口（GDI + StretchBlt）
    SdlSink.h/.cpp      SDL2 窗口（可选）
  game/                 玩法
    Config.h            全部平衡数值
    World.h             世界状态与子系统接口
    World.cpp           一局流程：开始/推进/暂停/结算
    Player.cpp          移动、瞄准、出招节奏、受击、升级
    Combat.cpp          挥砍扫掠判定、剑气、弹幕
    Enemies.cpp         三种敌人 AI + 守卫
    Level.cpp           楼层图生成、房间瓦片、碰撞、门
    Items.cpp           道具池、拾取、商店
    Effects.cpp         粒子、飘字、刀光弧
    Weapon.cpp          四式招式数据
  view/                 表现
    Themes.cpp          七层主题配色
    Renderer.cpp        地砖/墙/火把/敌人/武士/太刀/刀光/剑气
    Hud.cpp             血/金币/经验/招式栏/小地图/各类面板
  tests/
    swing_test.cpp      挥砍命中的单元测试
    snapshot.cpp        指定场景截图
```

## 构建

需要 CMake ≥ 3.16 与支持 C++17 的编译器。

### Windows（零依赖）

```
cmake -S . -B build
cmake --build build --config Release
build\Release\coldsteel.exe
```

也可以用 Visual Studio 2019/2022 直接「打开文件夹」，选中 CMakeLists.txt 即可编译运行。
Windows 后端走系统 GDI，不需要装 SDL2。

### Linux / macOS

```
cmake -S . -B build -DCMAKE_BUILD_TYPE=Release
cmake --build build -j
./build/coldsteel --headless --frames 300     # 无窗口，导出帧
```

装了 SDL2 可加 `-DCOLDSTEEL_SDL2=ON` 开真窗口：

```
sudo apt install libsdl2-dev
cmake -S . -B build -DCOLDSTEEL_SDL2=ON
```

## 操作

| 按键 | 作用 |
| --- | --- |
| WASD / 方向键 | 移动 |
| 鼠标 | 瞄准（没动鼠标时朝移动方向） |
| J / 鼠标左键 | 出刀 |
| P / ESC | 暂停 |
| R | 重新开始 |

连续出刀会切换招式：月斩 → 突刺 → 环斩 → 剑气。依次在 1、3、6、9 级解锁。
每级刀身发光更亮，7 级后进入「极意」。

## 命令行

```
coldsteel [--headless] [--auto] [--frames N] [--shot prefix] [--every N]
          [--seed S] [--level N] [--depth N] [--no-sdl] [--verbose]
```

- `--headless` 不开窗口，把帧写成 PPM（便于在服务器上验证画面）
- `--auto` 无窗口模式下自动游玩
- `--level/--depth` 直接跳到指定等级/层数看效果

## 测试

```
./build/swing_test        # 挥砍/突刺/剑气命中
./build/snapshot /tmp/x   # 生成一张战斗场景图
```

## 与网页版的差异

- 渲染管线换成软件光栅化，逻辑帧率固定，手感更稳
- 招式判定改为「按扫掠区间」结算，一次挥砍对同一目标只结算一次
- 楼层改成 5×3 房间图 + BFS 选最远房间做守卫房，每层房型不同
- 新增窗口后端的抽象，同一份玩法代码可以跑窗口、跑 PPM、跑单元测试

## 浏览器单文件版

在 Windows 上准备 Node.js 和 WASI SDK 25，将环境变量 WASI_SDK_PATH 指向 SDK 根目录。在 PowerShell 中运行 `./build_web.ps1`，脚本会在仓库上一级目录生成 `冷刃回廊-网页版.html`。用浏览器直接打开即可离线游玩，最高纪录保存在浏览器本地。原版 index.html 仍是绘图代码的来源。
