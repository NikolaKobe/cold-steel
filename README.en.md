# Cold Steel Corridor · 冷刃回廊

[简体中文](README.md) · [Godot project](Godot/project.godot) · [Development log](CHANGELOG.md) · [MIT license](LICENSE)

A top-down pixel-art action roguelike. Take a katana through a procedurally generated dungeon, choose a route through combat rooms, treasure rooms, and shops, and face the boss of each floor. Mouse attacks aim with the mouse, while keyboard attacks (J / Space / K) strike toward the character’s facing direction; chain Moon Slash, Sweep, and the Great Cleave sword wave. Keyboard and mouse on desktop, an on-screen stick with two buttons on phones, all from the same Godot project that also exports an Android APK.

## Gameplay screenshots

Katana combat and the boss of the Bloodstone Cavern:

![Katana combat in the Bloodstone Cavern](screenshots/bloodstone-combat.png)

![The Butcher, boss of the Bloodstone Cavern](screenshots/butcher.png)

Floors 2 to 7 each get a hand-painted room backdrop and a matching set of obstacles:

![Six floor themes](screenshots/themes.png)

The on-screen stick and the Slash and Dash buttons on mobile:

![Touch controls on a phone](screenshots/mobile-touch.png)

## Run from source

Install Godot 4.8 Standard. Import `Godot/project.godot` and press F5, or use the commands below from the repository root on Windows. Skip the first line if `godot` is on PATH.

```powershell
$env:GODOT_EXE = "C:\Tools\Godot\Godot_v4.8-stable_win64_console.exe"
.\Godot\Play.cmd test
.\Godot\Play.cmd
```

The test command imports assets and runs the headless regression suite. Look for `PASS startup, eight directions, walk and swing handoff, combat, hit feedback, rewards, floor progression, 13568 door checks`.

## Export an Android APK

The `Android` preset in [export_presets.cfg](Godot/export_presets.cfg) targets arm64-v8a, target SDK 36, min SDK 24, landscape, package `com.lengrenhuilang.coldsteel`. You need the Android SDK with build-tools and platforms plus JDK 17. Signing uses a local debug keystore that is not part of the repository.

```bash
godot --headless --path Godot --import
godot --headless --path Godot --export-debug "Android" path/to/coldsteel.apk
```

Run `--import` after changing any asset, otherwise the export reuses a stale import cache. ETC2/ASTC texture compression is enabled in `project.godot`; delete the `.idsig` sibling file after exporting.

## Controls

| Action | Keyboard and mouse | Touch |
| --- | --- | --- |
| Move and aim | WASD or arrow keys move; left click aims at the mouse, while J / Space attacks toward the character’s facing (or the held movement direction) | Stick at the lower left, its direction is also the facing |
| Start, attack, confirm | J, Space, or left click. Hold to repeat attacks; attack-speed bonuses speed up both the swing animation and its cooldown | Slash button at the lower right, hold to keep attacking |
| Dash and sprint | Shift or L to dodge; hold Shift to sprint | Dash button: tap to dash, hold to sprint |
| Demon heavy combo | After awakening the Demon bloodline, basic attacks become Chop → Sweep → Thrust → Moonfall (leap slam); each has its own hit frames, and the sword stays above the ground on the finisher | Same combo, tap Slash to chain the four hits |
| Charged wave | Hold K or right mouse (from level 9) | Hold the Charge button, release at full to fire a wider wave |
| Select reward | A / D or left / right arrows | Tap left or right |
| Buy | J near an item | Approach an item: the lower-right Slash button turns into a Buy button; press it to purchase (tapping the item no longer buys) |
| Pause or resume | P or Esc | Pause button at the top right |
| Restart after a run | R | Tap the prompt |

## Dungeon and floor themes

Each floor generates 6 to 11 rooms, growing with depth. Floor 1 is always the Spider Nest; floors 2 to 7 shuffle the Bloodstone Cavern, Ossuary Altar, Molten Forge, Silk Gallery, Uncrowned Court, and Broken Blade Depths, so every run looks different. Difficulty still scales with the floor number, only the setting changes.

The Spider Nest uses dedicated hand-drawn spiders: egg-laden stalkers for regular enemies and a broodmother for the boss. They only walk along the four cardinal directions, turning at right angles to chase, with a crawling bob and dust puffs.

The Spider Nest scatters egg sacs through its rooms: the four large clusters are blockers, and every room also grows 0 to 4 smaller sacs. All of them break in four hits, a shattered large sac opens the tiles it occupied and drops a coin, and broken sacs never regrow during the run.

Every floor has one 798 x 456 hand-painted room image that already contains the brick walls, floor slabs, and corner clutter. Interior obstacles are single pieces of themed art laid over their collision area, and a handful of small props are scattered on the floor. Floor 1 also keeps its own large and small obstacle atlases. All interior blockers sit on a 2 x 2 tile grid so art and collision stay aligned.

## Source guide

| Location | Responsibility |
| --- | --- |
| [Main.gd](Godot/Main.gd) | Input, HUD, scene wiring, and 60 Hz simulation scheduling. Rendering is capped at 60 FPS |
| [run.gd](Godot/run.gd) / [dungeon.gd](Godot/dungeon.gd) | Combat, enemies, room generation, floor themes, obstacles, and door connections |
| [battlefield.gd](Godot/battlefield.gd) | Room backdrops, themed obstacles, character, weapon, and effect rendering |
| [touch_controls.gd](Godot/touch_controls.gd) | On-screen stick and the Slash and Dash buttons, including hit testing and cooldown visuals |
| [side_run.gd](Godot/side_run.gd) / [katana_rig.gd](Godot/katana_rig.gd) | Side-facing run rig and shoulder, elbow, wrist, and blade attack chain |
| [combat_feedback.gd](Godot/combat_feedback.gd) | Hit sparks, blood, shake, hit stop, and audio. Tune the `CombatFeedback` node in [Main.tscn](Godot/Main.tscn) |
| [export_presets.cfg](Godot/export_presets.cfg) | Web and Android export presets. The APK version code and name live here |
| [migration_smoke.gd](Godot/tests/migration_smoke.gd) | Startup, animation handoff, combat feedback, door, and progression regression tests |

The current game runs on GDScript. The [standalone web edition](index.html) remains available. The third-party atlas license ships alongside the asset in [Godot/tilemap](Godot/tilemap/).