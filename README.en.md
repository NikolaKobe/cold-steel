# Cold Steel Corridor · 冷刃回廊

[简体中文](README.md) · [Godot project](Godot/project.godot) · [Development log](CHANGELOG.md) · [MIT license](LICENSE)

A top-down pixel-art action roguelike. Take a katana through a procedurally generated dungeon, choose a route through combat rooms, treasure rooms, and shops, and face the boss of each floor. Aim with the mouse and chain slashes, thrusts, spinning strikes, and sword waves.

## Gameplay screenshots

![Katana combat in the Bloodstone Cavern](screenshots/bloodstone-combat.png)

![The Butcher, boss of the Bloodstone Cavern](screenshots/butcher.png)

## Run from source

Install Godot 4.8 Standard. Import `Godot/project.godot` and press F5, or use the commands below from the repository root on Windows. Skip the first line if `godot` is on PATH.

```powershell
$env:GODOT_EXE = "C:\Tools\Godot\Godot_v4.8-stable_win64_console.exe"
.\Godot\Play.cmd test
.\Godot\Play.cmd
```

The test command imports assets and runs the headless regression suite. Look for `PASS startup, eight directions, walk and swing handoff, combat, hit feedback, rewards, floor progression, 13568 door checks`.

## Controls

| Action | Input |
| --- | --- |
| Move and aim | WASD or arrow keys to move, mouse to aim |
| Start, attack, confirm | J, Space, or left click. Hold to repeat attacks |
| Select reward | A / D or left / right arrows |
| Buy | J near an item |
| Pause or resume | P or Esc |
| Restart after a run | R |

## Source guide

| Location | Responsibility |
| --- | --- |
| [Main.gd](Godot/Main.gd) | Input, HUD, scene wiring, and 60 Hz simulation scheduling. Rendering is capped at 60 FPS |
| [run.gd](Godot/run.gd) / [dungeon.gd](Godot/dungeon.gd) | Combat, enemies, room generation, obstacles, and door connections |
| [battlefield.gd](Godot/battlefield.gd) | Room, character, weapon, and effect rendering |
| [side_run.gd](Godot/side_run.gd) / [katana_rig.gd](Godot/katana_rig.gd) | Side-facing run rig and shoulder, elbow, wrist, and blade attack chain |
| [combat_feedback.gd](Godot/combat_feedback.gd) | Hit sparks, blood, shake, hit stop, and audio. Tune the `CombatFeedback` node in [Main.tscn](Godot/Main.tscn) |
| [migration_smoke.gd](Godot/tests/migration_smoke.gd) | Startup, animation handoff, combat feedback, door, and progression regression tests |

The current desktop game runs on GDScript. The [standalone web edition](index.html) remains available. The third-party atlas license ships alongside the asset in [Godot/tilemap](Godot/tilemap/).
