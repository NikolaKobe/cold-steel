# 静态配置与碰撞材质说明

所有静态数值表放在 `Godot/data/*.json`，由 `DataRegistry`（`res://data_registry.gd`）在首次访问时加载、缓存并校验引用，适配 Windows / Android / Web 三端。

## 配置文件一览

| 文件 | 用途 | 关键字段 |
| :--- | :--- | :--- |
| `items.json` | 道具表 | `id`、`name`、`effect`、`price`、`color`、`art_cell`（可选）、`requires_move`（可选）、`modifiers`（`stat`/`op`/`value`/`cap`） |
| `enemies.json` | 怪物与 Boss 表 | `enemies`（`id`、`radius`、`hp`、`speed`、`damage`、`xp`、`color`、`armored`、`hit_material`、`push_factor`、`sides`、`ai`、`split_spawn`、`death_time`（尸体停留秒数）、`weapons`（骷髅显示的武器网格）、`melee`（`ai: soldier` 必填：`reach`、`arc_degrees`、`windup`、`strike`、`recover`、`cooldown`））、`depth_scaling`、`spawn_pool`、`boss_variants` |
| `moves.json` | 主角基础三连招式表（凡刃/龙族） | `id`、`name`、`damage`、`cooldown`、`arc`、`reach`、`push`、`duration`、`contact_start`、`lunge`、`level` |
| `demon_moves.json` | 魔族专用重击四连招式表 | 字段同 `moves.json`，必须恰好 4 条（重斩、横扫、突刺、坠月） |
| `dungeon.json` | 地牢主题与布局 | `egg_weights`、`themes`（`id`、`name`、`boss_name`、`wall_material`、`egg_material`、`blockers`） |
| `materials.json` | 碰撞材质表 | `id`、`name`、`armored`、`stop_duration`、`shake_scale`、`spark_scale`、`spark_color`、`spark_core_color`、`blood`、`blood_color`、`blood_dark_color`、`blood_drop_color`、`sound_key`、`fallback_sound_key`、`sound_path`、`pitch_min`、`pitch_max` |
| `events.json` | 奇遇房事件表（血脉气息主渠道） | `id`、`title`、`desc`、`options`（固定 2 项：`text`、`fx`、`dragon`、`demon`、`hp`、`coins`、`attack`、`xp`、`item`） |
| `town_sky.json` | 小镇一天的光照 | `sun` / `moon`（钟点、yaw、pitch、颜色、亮度、雾中亮度，首尾亮度为 0）、`timeline`（钟点 → `looks`，首尾为 0 和 24 点）、`lamps` / `windows`（钟点、亮度）、`looks`（以 `hub_city.json` 的时段预设为 `base`）、`preset_hours` |
| `meta.json` | 局外传承节点与余烬结算 | `nodes`（`id`、`branch`：1 龙 / 2 魔 / 0 通用、`name`、`desc`、`costs` 各级价格、`req` 前置节点 id）、`settle`（`floor_ember`、`boss_ember`、`win_ember`、`daily_win_ember`、`death_keep`、`ember_control_node`、`ember_control_bonus`） |

## 常用扩展方式

### 1. 新增道具
在 `items.json` 的 `items` 中新增条目并指定唯一 `id` 与 `modifiers`（支持 `lifesteal`、`reach`、`damage`、`crit`、`attack_speed`、`speed`、`wave_width`、`rage_duration`（血怒持续时间比例加成）及 `max_hp` 的 `add_cap_heal`），无需改动 `run.gd`。

### 2. 新增怪物或修改材质
- 在 `enemies.json` 中调整 `hit_material`（如 `flesh`、`metal`、`chitin`、`bone`、`spirit`、`stone`、`wood`）。
- 场景元素可在 `dungeon.json` 中按主题设置 `wall_material` 和 `egg_material`。

### 3. 新增碰撞材质或受击音效
1. 把音频文件（`.wav` / `.ogg`）放入 `Godot/assets/audio/`。
2. 在 `materials.json` 新增或更新对应材质的 `sound_key`、`sound_path`（以及备选 `fallback_sound_key`）；也可直接在 `Main.tscn` 的 `CombatFeedback` 节点 Inspector 中配置 `material_sounds` 字典。
3. 战斗或环境碰撞触发时，发送 `run.material_hit` 或直接调用 `CombatFeedback.on_material_hit(target, pos, dir, material_id, apply_hit_stop)`。

### 4. 新增奇遇事件或局外传承节点
- 奇遇事件写在 `events.json` 的 `events` 中：每条恰好两个互斥选项，`dragon` / `demon` 是给对应血脉气息的增减（0~100 钳制），`hp`（±1 生命，扣血最低留 1）、`coins`、`attack`（本局攻速 +x）、`xp`（经验，可能触发升级）；龙息/魔息达到 60 时会立即觉醒对应血脉、`item`（随机一件道具）为可选效果；`fx` 是卡面显示的收益摘要。
- 局外节点写在 `meta.json` 的 `nodes` 中，`req` 必须是已有节点 id（或留空），`costs` 为逐级价格；新机制在 `run.gd` 中通过 `meta.level_of("节点id")` 读取后生效，保证「局外只解锁机制，选了对应血脉才生效」。

## 校验测试

修改任一配置表或材质逻辑后，使用 Godot 控制台可执行文件运行校验：

```cmd
Godot_v4.8-stable_win64_console.exe --headless --path Godot --script res://tests/data_system_test.gd
```
