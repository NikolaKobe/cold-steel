# Cold Steel Corridor · 冷刃回廊

[简体中文](README.md) · [Godot project](Godot/project.godot) · [MIT license](LICENSE)

A top-down pixel-art action roguelike. Take a single katana through a procedurally generated dungeon. Aim while moving, chain slashes and thrusts, and choose upgrades in treasure rooms and shops before facing the boss.

![Combat in the earlier C++ version](cpp/screenshots/combat.png)

*From the earlier C++ build. [More archived screenshots](cpp/screenshots/)*

## Build and play on Windows x64

Install Godot 4.8 Standard and Visual Studio Build Tools with Desktop development with C++ and a Windows SDK. The GDExtension interface header is included. The native DLL is built locally.

Open PowerShell at the repository root. Use your own Godot console executable path or skip the first line if `godot` is on PATH.

```powershell
$env:GODOT_EXE = "C:\Tools\Godot\Godot_v4.8-stable_win64_console.exe"
.\Godot\Play.cmd test
.\Godot\Play.cmd
```

The test command rebuilds the extension, runs door and combat regression tests, then checks the title screen, start, pause and resume in headless mode. Look for `PASS title play pause resume`. Normal launch builds only when the DLL is missing. Close the game and editor before rebuilding after C++ changes.

To build only the extension, run `.\Godot\native\build.cmd`. Once `Godot/corridor.dll` exists, import `Godot/project.godot` in the editor and press F5.

## Controls

| Action | Input |
| --- | --- |
| Move and aim | WASD or arrows to move, mouse to aim |
| Start, attack, confirm | J, Space or left click. Hold to repeat attacks |
| Select reward | A / D or left / right arrows |
| Buy | J near an item |
| Pause or resume | P or Esc |
| Restart after a run | R |

## Source guide

| Location | Responsibility |
| --- | --- |
| [Main.gd](Godot/Main.gd) | Input, fixed 120 Hz simulation steps and 960 × 600 texture updates |
| [bridge.cpp](Godot/native/bridge.cpp) | Registers CorridorCore, decodes input and returns RGBA pixels and game state |
| [game](Godot/native/src/game/) | Combat, enemy AI, dungeon generation, items and stats |
| [render](Godot/native/src/render/) and [view](Godot/native/src/view/) | C++ software rendering, text, HUD and effects |
| [tests](Godot/native/src/tests/) | Door and combat regression tests and snapshot utility source |

C++ currently draws the entire frame. Planned work includes Godot UI, scene management, animation and audio, plus shaders and particles for attack trails, afterimages and lighting.

The [legacy web edition](index.html) runs independently and may differ from the Godot game. Earlier desktop build scripts remain in Git history.
