# 冷刃回廊 · Cold Steel Corridor

像素风俯视角肉鸽，主角只有一把「霜月太刀」。目前有两个版本，共用同一套玩法设定：

| 版本 | 位置 | 说明 |
| --- | --- | --- |
| 网页版 | [`index.html`](index.html) | 单文件 HTML + Canvas，双击即玩 |
| C++ 版 | [`cpp/`](cpp) | SDL-free 软件渲染，CMake 构建，可生成原生程序 |

网页版线上试玩：https://4mq829gbzjtfz.doubao.link/app/app_17kyw7mjwh1

---

## 网页版

整个游戏就是 `index.html` 一个文件，零依赖：下载后双击打开即可，推荐 Chrome / Edge 全屏。

- 移动 WASD / 方向键，鼠标瞄准，按住左键或空格出招，Esc 暂停
- 手机端：左半屏拖动移动，右半屏拖动瞄准并自动出招
- 逻辑分辨率 960×600，按窗口等比缩放
- 音效由 WebAudio 实时合成，不带音频文件

## C++ 版

`cpp/` 是同一款游戏的 C++17 重写，按职责拆成五层模块，渲染用自研软件光栅器（逐像素 Framebuffer + 点阵字库），不依赖任何图形库。

```
cpp/
  src/core/       数学、向量、确定性随机
  src/render/     帧缓冲、像素字库、色板
  src/platform/   输入、窗口（Win32 / SDL2）、PPM 输出
  src/game/       玩家、战斗、敌人、楼层、道具、特效
  src/view/       主题配色、场景绘制、HUD
  src/tests/      挥砍命中单测、场景快照
```

### Windows（零依赖）

解压到英文路径，双击 `cpp/build.bat`，产物是 `cpp/build/Release/coldsteel.exe`，再双击 `cpp/run.bat` 启动。
需要 CMake 与 Visual Studio（含 C++ 桌面开发）；窗口用系统 GDI，不需要 SDL2。

已经装了 MinGW / MSYS2 的话，也可以用 `cpp/build_mingw.bat` 一条命令编译。

### Linux / macOS

```bash
cd cpp
./build.sh                      # 或 cmake -S . -B build && cmake --build build -j
./build/coldsteel --headless --frames 300   # 无窗口，导出帧
```

装了 SDL2 可以加 `-DCOLDSTEEL_SDL2=ON` 开真窗口。

### 操作

| 按键 | 作用 |
| --- | --- |
| WASD / 方向键 | 移动 |
| 鼠标 | 瞄准 |
| J / 鼠标左键 | 出刀 |
| P / ESC | 暂停 |
| R | 重新开始 |

---

## 玩法

- 程序化生成的随机地牢，每层若干房间，最深处是守卫房
- 清空房间敌人后门才打开，走到门洞换房
- 每层有商店（金币买被动）和宝箱房（两件道具只能带走一件）
- 击败守卫后出现深渊入口，进入下一层，共七层

## 太刀招式

只有一把「霜月太刀」，连按出招自动换招，停手约 1 秒回到第一式：

| 等级 | 招式 | 特点 |
| --- | --- | --- |
| Lv1 | 月斩 | 基础弧斩，150° |
| Lv3 | 突刺 | 直线贯出，射程长、伤害高 |
| Lv6 | 环斩 | 原地转一圈，340° 打四周 |
| Lv9 | 剑气 | 蓄力后放出穿透气刃 |

等级上限 9 级，刀身光效随等级变化（素白 → 淬蓝 → 霜痕 → 电掣 → 月华），7 级后进入「极意」。

## 关于在线托管

Gitee Pages 已停止服务，本仓库只托管源码。需要可直接打开的网址时，可把 `index.html` 放到 GitHub Pages、Cloudflare Pages 或 Netlify 等静态站点服务，纯静态单文件无需构建配置。

## 许可

MIT
