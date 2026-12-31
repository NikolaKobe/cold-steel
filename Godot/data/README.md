# 静态配置与碰撞材质说明

所有静态数值表放在 `Godot/data/*.json`，由 `DataRegistry`（`res://data_registry.gd`）在首次访问时加载、缓存并校验引用，适配 Windows / Android / Web 三端。

## 配置文件一览

| 文件 | 用途 | 关键字段 |
| :--- | :--- | :--- |
| `items.json` | 道具表 | `id`、`name`、`effect`、`price`、`color`、`art_cell`（可选）、`requires_move`（可选）、`modifiers`（`stat`/`op`/`value`/`cap`） |
| `treasures.json` | 宝物表（主动 + 被动） | `treasures` 数组：`id`、`name`、`effect`、`price`、`color`、`action`（主动动作资源名）、`duration`（动作总时长）、`impact_time`（触发时刻）、`release_frame`、`opacity`（隐身时不透明度）、`stealth_duration`（隐身+无敌秒数）、`cooldown`（使用后冷却秒数）、`passive`（被动宝物）、`delay`（被动复读延迟秒数）、`active_duration`（主动宝物持续秒数，无动作的瞬发/持续型宝物用） |
| `enemies.json` | 怪物与 Boss 表 | `enemies`（`id`、`radius`、`hp`、`speed`、`damage`、`xp`、`color`、`armored`、`hit_material`、`push_factor`、`sides`、`ai`、`split_spawn`、`front`（可选，正面另一种材质：`material`、`arc_degrees` 正面占多大角度、`immune` 正面免伤、`open_on_attack` 出手时露出破绽、`notice` 挡住时的飘字、`blocks` 连续挡几下就破防（0 不会破）、`block_reset` 隔多久没挨打重新计数、`broken_time` 破防几秒）、`draft`（还没进游戏：不能刷新、不进图鉴）、`death_time`（尸体停留秒数）、`weapons`（骷髅显示的武器网格）、`melee`（`ai: soldier` 必填：`reach`、`arc_degrees`、`windup`、`strike`、`recover`、`cooldown`））、`depth_scaling`、`spawn_pool`、`boss_variants` |
| `moves.json` | 主角基础三连招式表（凡刃/龙族）+ 反击配置 | 招式：`id`、`name`、`damage`、`cooldown`、`arc`、`reach`、`push`、`weight`（这一刀多重，1 是普通一刀，决定顿帧、震屏、碎屑和重量声的档位，见 `materials.json` 的 `impact`）、`duration`、`contact_start`、`lunge`、`level`；顶层 `counter`：反击·突进斩的 `damage`、`weight`、`push`、`fps`、`charge_frames`（蓄力 30 帧 / 1s）、`guard_frames`（松手后前向判定体 20 帧）、`dash_frames`（突进斩 40 帧）、`timeout_frames`（按满未松的收招硬直 15 帧）、`guard_start` / `guard_length` / `guard_radius`（判定体前伸范围）、`dash_distance` / `dash_move_time`（位移 150px / 0.42s）、`dash_hit_from` / `dash_hit_to` / `dash_hit_radius`（路径判定时间窗与半径）、`parry_material` / `parry_weight` / `parry_shake` / `parry_shake_time`（弹反成功用盾牌材质与重震） |
| `demon_moves.json` | 魔族专用重击四连招式表 | 字段同 `moves.json`，必须恰好 4 条（重斩、横扫、突刺、坠月） |
| `dungeon.json` | 地牢主题与布局 | `egg_weights`、`themes`（`id`、`name`、`boss_name`、可选 `floors`：这个副本有几层，默认 1、可选 `tier`：内容档位，默认 0，加上层号决定怪物种类、Boss 变体和有没有商店、`wall_material`、`egg_material`、`blockers`、可选 `cavern`：HD-2D 大房间的尺寸、外形（`shapes`）、摆件密度和分组、巢（`nests`）和小卵（`egg_nooks`）的数量、怪物数量，以及 `fixtures`（能碰能砍的摆件），字段说明见其 `_doc`） |
| `cavern.json` | HD-2D 大房间的画面 | 镜头、地面色调、`water`（传给小镇河水着色器）、环境光、`enemy_boost`（小怪提亮）、`egg_tint`（卵囊压暗）、`kit_materials`（Blender 部件的材质）、`post`（移轴、暗角）、`canopy`（画面上方的前景）、`spores`（荧光孢子）、`props`（硬质物件用 `model`，软的和会动的用 `tex` 像素面片，卵和墙上的菌瓣用 `grow` 图集逐颗长在岩面上），字段说明见其 `_doc` |
| `materials.json` | 碰撞材质表 | `id`、`name`、`armored`、`stop_duration`、`shake_scale`、`spark`（是否出火花，默认是）、`spark_scale`、`spark_color`、`spark_core_color`、`blood`、`blood_color`、`blood_dark_color`、`blood_drop_color`、`living`（活物，血怒命中能回血，默认否）、`lifesteal`（肉体，能吸血，默认否）、`sound_key`、`fallback_sound_key`、`sound_path`、`sound_takes`（有几个变体，`sound_path` 里的 `%d` 依次换成 1、2……）、`cuttable`（刀切得进去，默认否；是的才叠刀切声和击杀的撕裂声）、`pitch_min`、`pitch_max`、`flash`（挨打闪白到几成，0～1，挡下不掉血的给低些）、`debris`（飞出的碎屑：`kind` 为 `drop` 血滴 / `spark` 火星 / `chip` 碎块 / `wisp` 灵光 / `shred` 丝缕，`count` 粒数，`colors` 由亮到暗）；顶层 `impact` 是轻重分档：`tiers`（`from` 起始 `weight`，`stop` / `shake` / `debris` / `mark` / `flash` 各放大几倍，`pitch`、`volume_db` 改材质声，`sound` / `takes` / `layer_db` 是叠上去的声音，`cut_only` 表示只给 `cuttable` 的材质叠）和 `crit`、`kill`（再乘一次，`stop_add` 多停几秒，`pitch`、`volume_db` 再改一次材质声） |
| `hero_sounds.json` | 主角动作音效表 | `phantom_volume_db`、`phantom_pitch_scale`、`footstep`（地牢/小镇脚步声与节拍）、`move_sounds`（招式 id → 音效 id）、`sounds`（`id`、`path`、`takes`、`volume_db`、`pitch_min`、`pitch_max`、`cooldown`） |
| `enemy_sounds.json` | 现有怪物与 Boss 音效表 | `death_by_material`（受击材质 → 死亡声）、`default_death`、`sounds`（`id`、`path`、`takes`、`volume_db`、`pitch_min`、`pitch_max`、`cooldown`） |
| `events.json` | 奇遇房事件表（血脉气息主渠道） | `id`、`title`、`desc`、`options`（固定 2 项：`text`、`fx`、`dragon`、`demon`、`hp`、`coins`、`attack`、`xp`、`item`） |
| `town_sky.json` | 小镇一天的光照 | `sun` / `moon`（钟点、yaw、pitch、颜色、亮度、雾中亮度，首尾亮度为 0）、`timeline`（钟点 → `looks`，首尾为 0 和 24 点）、`lamps` / `windows`（钟点、亮度）、`looks`（以 `hub_city.json` 的时段预设为 `base`）、`preset_hours` |
| `cards.json` | 灵魂卡牌（雏形，数值与词条都是占位） | `rules`、`affixes` 词条池、`big` 大卡、`small` 小卡，字段见下文第 5 节 |
| `meta.json` | 局外传承节点与余烬结算 | `nodes`（`id`、`branch`：1 龙 / 2 魔 / 0 通用、`name`、`desc`、`costs` 各级价格、`req` 前置节点 id）、`settle`（`floor_ember`、`boss_ember`、`win_ember`、`daily_win_ember`、`death_keep`、`ember_control_node`、`ember_control_bonus`） |

## 常用扩展方式

### 1. 新增道具
在 `treasures.json` 的 `treasures` 中新增条目可加入新的宝物；宝物买到后永久拥有、不消耗次数、不可重复购买。商店每间必定从宝物池不重复刷出最多 2 件宝物（当前 3 件被动道具 + 2 件宝物）。当前宝物：主动「隐身烟雾」对应 `Smoke_Slam` 动作：下砸前播到 f13=0.4333s，下砸瞬间即结束动作（无收招硬直，可立刻移动/出刀/闪避/蓄力），并赋予 5 秒 20% 透明与无敌，冷却 10 秒；地上的烟雾动画使用 Seedream 8 帧灰色像素烟雾精灵图（4×2、96px 硬边不透明中性灰、不设透明度淡出，30fps 帧时长 2/4/4/4/4/4/4/4 tick）、只持续 1 秒（隐身/无敌仍为 5 秒）。主动「并列」（`delay: 0.5`、`active_duration: 10.0`、`cooldown: 30.0`，按 N / 「宝」键激活 10 秒）在主角所在位置生成青蓝色半透明幻影，幻影按主角 0.5 秒前的移动轨迹与朝向移动（同一套主角移动/碰撞逻辑，不黏在主角身上），并复刻主角 0.5 秒前的攻击动作与攻击判定（月斩/横扫/剑气、闪避与魔族影袭等），幻影伤害为主角的 20%（独立暴击）；复刻影袭期间幻影从场上消失，影袭结束后重新出现；幻影蓄力时与主角共用最新的 30 帧 `swordsman-charge-breath.png` 蓄力序列（不再使用 ArmedMotion 的旧蓄力姿态），整体不透明度在原有基础上再降低 50%。宝物栏同一时间只能拥有一件宝物：获得新宝物会顶掉旧宝物，并清空旧宝物的冷却与生效状态。

在 `items.json` 的 `items` 中新增条目并指定唯一 `id` 与 `modifiers`（支持 `lifesteal`、`reach`、`damage`、`crit`、`attack_speed`、`speed`、`wave_width`、`rage_duration`（血怒持续时间比例加成）及 `max_hp` 的 `add_cap_heal`），无需改动 `run.gd`。

### 2. 新增怪物或修改材质
- `enemies.json` 的 `spawn_cost` 是这只怪占房间几个刷怪名额；`dungeon.json` 主题里的 `floor_rules` 每层一条：`rooms` 战斗房数（含起点）[最少, 最多]、`grid` 房间图占几列几行、`reach` 从起点走到下层之门（最远的房间）至少隔 `rooms` 的几成、`branch` 主路以外的房间另开岔路的概率、`loops` 打通几处环路 [最少, 最多]、`specials` 各种奖励房几间，不占 `rooms` 的名额、只放在岔路上（`treasure` / `shop` / `rest` / `event`），`guard` 守关的怪（`enemies.json` 的 id，可不写：下层之门那间就只刷它一只，房间按 Boss 房的大小和外形长）、`guard_center` 写 true 时它守在房间正中（走得慢的用，不然主角站在门口要等 20～30 秒；默认站到离门最远处），以及下面的 `spawns` 和 `spawn_budget`；没写 `floor_rules` 的主题用旧的 5×3 随机走法。`spawns` 是该层自己的刷怪表：`enemy`、`weight`（权重）、`max`（名额最少时每间最多几只，名额多了按比例放宽）。`spawn_budget` 是每间总名额 [最少, 最多]，离起点最近的房间最少，最远的最多，再浮动 ±1；没写的主题每间 = 3 + 层数 + 0～1。
- `enemies.json` 的 `spider`（`ai` 为 `spider` 时必填）：`skin` 用哪套骨架；`near` / `far` 想保持的距离；`strafe` / `retreat` / `rush` 绕圈、后退、冲上去咬时的速度倍率；`turn` 每秒转几度；`burst` 死后爆开的毒雾；`attacks` 里眼下能用的招随机挑一个，写了 `when` 的优先。招式字段：`act` 动作名（自动接 `_windup` 前摇，时长在 `spider_rig.json`）、`range` 出手距离、`aim_degrees` 要对准到几度内、`cooldown`、`recover` 收势、`damage` 伤害倍率、`ailment` 附带状态、`when` 玩家有这个状态才用；`unless` 玩家有这个状态或正免疫它时不用；扑击 `dash`；撕咬 `reach`、`arc_degrees`；砸地 `ahead`、`radius`；喷火 `hold` 持续几秒、`tick` 几秒烧一次、`turn`；吐弹 `shot`、`flight` 直飞几秒，或 `lob` 抛到落点并留下 `pool`（`fx` 特效、`radius`、`seconds`、`hold` 特效播到第几秒停住等时间到、`most` 全场最多几处；伤害为 0 的抛射物从头上飞过，只落地）。
- `enemies.json` 的 `elite`：为 true 时屏幕下方显示大血条。
- `enemies.json` 的 `reaper`（`ai` 为 `reaper` 时必填，葬刀蛛）：`scale` 骨架 1 单位等于几像素；`dot` 画布 1 点合几个游戏单位（默认 2，和主角一样粗；两只蜘蛛 Boss 都用 1，花纹才留得住）；`hurt_radius` 挨刀的范围（`radius` 只管撞墙和绕路，要小于岩缝）；`depth` 地面前后方向压扁多少；`near` 走到多近停下；`rage_at` 血量剩几成转二阶段，`rage_pace` / `rage_cooldown` 二阶段的走速和冷却倍率；`ailment` 二阶段攻击附带的状态；`heavy_stab` 投技最后一刺的伤害倍率；`sidestep` 前刺蓄力时横移对准的速度；`leap_short` 跃斩落在主角身前多远，`leap_most` 最远跳多远；`slam_wave`（可选）落地/转阶段砸地震荡波（`radius` 地面半径、`damage` 伤害倍率、`knock_speed` 击飞初速度、`knock_drag` 衰减系数、`lock` 震飞硬直秒数、`knockdown` 后仰倒地起身秒数、`shake_scale` / `shake_duration` 屏震倍率与时长）；`warn` / `hot` 预警和判定的颜色；`hitzones`（可选）分部位肉质与碰撞材质列表（`id`、`name`、`shape`: `point` 或 `capsules`、`point` / `groups` 对应 `shade.json` 索引、`radius` 骨架单位半径、`material` 引用 `materials.json`、`multiplier` 伤害倍率）；`sounds` 招式事件名 → 声音层；`attacks` 每招：`act`、`range` 出手距离 [近, 远]（地面距离，像素）、`weight`、`cooldown`、`rest` 用过后隔多久才能再用、`damage` 伤害倍率、`rage` 只在二阶段用。
- `enemies.json` 的 `colossus`（`ai` 为 `colossus` 时用，负岳蛛）：骨架、部位、招式表仍写在 `reaper` 里，多出几个字段：`moves` 时间表文件，`bones` 骨架目录，`atlas` 图集，`span` 画布盖住脚下周围多大（骨架单位：左、上、宽、高）；每个 `hitzones` 要有 `stone`（`hp` 石甲厚度，跟着层数涨；`material`、`multiplier` 打在石头上的材质和倍率）。`colossus` 里：`rage_rate` 蜕壳后动作加快几倍（咬和冲锋压身除外）；`windup_rate` 蜕壳后冲锋压身加快几倍，决定主角有多久跑开；`stun_damage` 僵直时打露肉部位的倍率；`turn` / `turn_rage` 蜕壳前后隔多久转 45°（蜕壳后的走速是 `speed` × `reaper.rage_pace`）；`charge` 冲锋（`speed` / `speed_rage` 蜕壳前后，像素/秒，`least` / `most` 最短最远冲多远，`half_width` 路线半宽，`damage` 撞人倍率，`radius` 终点圈）；`blast` 血掉到 `rage_at` 时炸开全身石头（`radius`，`damage`）；`throw` 投石（`flight` 飞多久，`radius`，`follow` 接冲锋的概率）；`rocks` 天花板落石（`count` / `count_rage` 块数，`first` 震地后多久落第一块，`spread` 多久内落完，`warn` 每块预警多久，`radius`，`damage`，`near` / `near_share` 几成落在主角多近以内，会按主角的走向提前）；`burrow` 遁地（`bites` 咬几口，`radius`、`damage` 咬的范围和倍率，`speed` 地下移动，`stand` 从主角身边多远钻出来，`leap_from` 超过这么远时跳砸概率从 `leap_chance_near` 切到 `leap_chance_far`（两档都留随机，防卡身位诱导出招），`leap_most`、`leap_radius`、`leap_damage`）。冲锋终点、投石、震地的伤害在 `attacks` 里
- `spider_boss.json` 是葬刀蛛的招式时间表（时长、判定开合的时刻和形状、投技里主角的位置），由 `art/spider-boss/tools/to_game.py` 导出，不要手改。播放骨骼动画要装 Spine 运行库，见 `docs/spine-runtime.md`。
- `enemies.json` 的 `ailments` 是主角身上的状态：`seconds`、`move` 移动倍率、`interval` / `damage` 隔多久掉多少血、`again` 重复中招时变成哪个、`resist` 多久内不再中、`dash_frees` 闪避能否挣脱、`hit_frees` 挨打是否挣脱、`fx` 身上的特效。
- 在 `enemies.json` 中调整 `hit_material`（如 `flesh` 血肉、`dead_flesh` 死肉、`metal` 重甲、`light_metal` 轻甲、`shield` 盾牌、`chitin`、`bone`、`spirit`、`stone`、`wood`）。
- `dungeon.json` 的 `cavern.lair` 是主题末层那间固定房（`seed` 写死，`set` 为写死位置的大件，`start` / `exit` 为进出口）；没有 `lair` 的主题末层照旧随机生成。`cavern.json` 里带 `stand_in` 的摆件是占位体，只显示一个素色椭球和名字。
- 场景元素可在 `dungeon.json` 中按主题设置 `wall_material` 和 `egg_material`。

### 3. 新增碰撞材质或受击音效
1. 把音频文件（`.wav` / `.ogg`）放入 `Godot/assets/audio/`。
2. 在 `materials.json` 新增或更新对应材质的 `sound_key`、`sound_path`（以及备选 `fallback_sound_key`）；也可直接在 `Main.tscn` 的 `CombatFeedback` 节点 Inspector 中配置 `material_sounds` 字典。
3. 战斗或环境碰撞触发时，发送 `run.material_hit` 或直接调用 `CombatFeedback.on_material_hit(target, pos, dir, material_id, apply_hit_stop, weight, crit, killed)`；监听 `material_hit` 的函数要收齐这 8 个参数。
4. 新材质要写 `debris`（碎屑）和 6 个左右的变体；一刀的轻重不写在材质里，写在招式的 `weight`，分档见 `materials.json` 的 `impact`。

### 4. 新增奇遇事件或局外传承节点
- 奇遇事件写在 `events.json` 的 `events` 中：每条恰好两个互斥选项，`dragon` / `demon` 是给对应血脉气息的增减（0~100 钳制），`hp`（±1 生命，扣血最低留 1）、`coins`、`attack`（本局攻速 +x）、`xp`（经验，可能触发升级）；龙息/魔息达到 60 时会立即觉醒对应血脉、`item`（随机一件道具）为可选效果；`fx` 是卡面显示的收益摘要。
- 局外节点写在 `meta.json` 的 `nodes` 中，`req` 必须是已有节点 id（或留空），`costs` 为逐级价格；新机制在 `run.gd` 中通过 `meta.level_of("节点id")` 读取后生效，保证「局外只解锁机制，选了对应血脉才生效」。

### 5. 灵魂卡牌
- `cards.json` 的 `rules`：`big_slots` 最多带几张大卡，`small_slots` 每张大卡几个插槽，`same_big` 同名大卡最多带几张，`affix_count` 每张抽几个词条，`room_small_chance` 战斗房清完掉小卡的概率，`shop_small` 商店摆几张小卡，`min_cooldown` 小卡最多把冷却压到原来的几成，`level_costs` 逐级升级要多少余烬（条数 + 1 就是满级），`level_damage` 每级技能伤害加几成。
- `affixes`：带着大卡就生效的被动。`modifiers` 与道具同一套写法，支持 `damage`、`crit`、`attack_speed`、`speed`、`reach`、`lifesteal`、`rage_duration`、`max_hp`（100 血制，一颗心是 34）。加词条只改这里；条数不能少于 `affix_count`。
- `big`：`boss` 是掉它的守关怪（一只 Boss 一张）；`glyph` / `color` 占位画用；`murals` 每幅壁画的 `title` 和 `art`（图片路径，留空画占位），掉落时随机一幅；`skill` 的 `windup` 是起手几秒，`degrees` 是扇形张角（360 为一圈），`sound` 用 `hero_sounds.json` 的音效 id。`kind` 是 `fan`（原地打一个扇形或一圈）或 `charge`（朝瞄准方向冲出去，到头再砸一圈）；冲锋另要 `distance` 冲多远、`speed` 每秒多快、`half_width` 路线半宽、`path_share` 沿途撞人打几成伤害。抓取、投掷这类要在 `soul_cards.gd` 里另写。
- `skill.phantom`：放技能时叠在主角身上的 Boss 虚影，不写就没有，只有骨架 Boss 能配。只有头和前爪现出实形，后面的身体由程序碎成粒子。`scale` 是大小（Boss 本体 5.1，随技能范围一起放大），`ahead` 往前探多少像素（免得挡住主角），`light` 原画偏暗时提亮几倍；`windup` / `run` / `strike` 是起手、冲锋、打中时播的动作，名字取自那只 Boss 的时间表（`spider_boss.json` / `colossus_boss.json`），`from` 是起手从第几秒播起，`hit` 是打中对应的事件名，起手结束时正好播到它，并放那只 Boss 这个事件的声音。`fx` 是地上的特效（`combat_fx.json` 的 id）：`start` 起跑、`trail` 沿途、`strike` 与 `debris` 砸地，后两个随范围缩放。
- `small`：`enemy` 是哪种小怪（默认取它的名字和颜色，可用 `name` 覆盖卡面显示名），`art` 是卡面图片路径（留空画占位），`modifiers` 的 `stat` 可以是 `damage` / `cooldown` / `area`（按比例加减）、`crit`（这张大卡的技能暴击率 +x）、`venom`（命中后 3 秒内再造成几成伤害）、`guard`（放技能时无敌几秒）、`echo`（隔 0.4 秒再打一下，打几成伤害；冲锋只再砸一次地，人不会再冲）。

## 校验测试

修改任一配置表或材质逻辑后，使用 Godot 控制台可执行文件运行校验：

```cmd
Godot_v4.8-stable_win64_console.exe --headless --path Godot --script res://tests/data_system_test.gd
```
