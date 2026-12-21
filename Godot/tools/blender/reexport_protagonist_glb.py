"""从主角源工程 01_current_game_lod15k/swordsman-armed-idle_lod15000_face.blend 重新导出游戏用 GLB。

为什么要这个脚本（而不是直接用包里现成的 lod15000_face.glb）：
  源工程 .blend 的 23 个动作是完整 30Hz 采样，但场景 fps=24、键被放在 0.8 帧一格的时间线上
  （0, 0.8, 1.6, … 24.0）。包里那份 glb 是按 24fps 逐帧采样的，把 0.8 帧处的键丢掉了，
  1 秒动作只剩 25 个键（原 31 个），快速挥砍（Slash/Spin/Wave/Charged）的弧线被削平
  （对比原 120k glb：forearm.R 单帧最大偏差 76.7°、Spin 最大 179°）。
  本脚本先把所有动作的关键帧 x ×1.25（0.8 帧 → 1 帧，仍是整数帧）并把场景 fps 改 30，
  再导出 → 30Hz 键数与原版一致（31/25/16/73），逐帧对比原 120k glb 全部 23 个 clip 最大偏差 0.06°。

用法（仓库根下）：
  /home/user/opt/blender/blender -b Godot/tools/blender/protagonist_source/01_current_game_lod15k/swordsman-armed-idle_lod15000_face.blend \
      --python Godot/tools/blender/reexport_protagonist_glb.py -- Godot/assets/swordsman-armed-idle.glb
导出后需要让 Godot 重新导入（删掉 .godot/imported/swordsman-armed-idle.glb-*.{md5,scn} 再跑 --headless --import）。
注意：Godot/tools/blender/ 下有一份 .gdignore，避免 --import 扫描 .blend 时因无 Blender 路径报错中断导入队列。
"""
import bpy, sys

out = sys.argv[sys.argv.index("--") + 1]
sc = bpy.context.scene
for act in bpy.data.actions:
    for fc in act.fcurves:
        for kp in fc.keyframe_points:
            kp.co.x *= 1.25
            kp.handle_left.x *= 1.25
            kp.handle_right.x *= 1.25
        fc.update()
sc.render.fps = 30
sc.render.fps_base = 1.0
print("actions retimed; e.g. Armed_Walk range:", tuple(bpy.data.actions["Armed_Walk"].frame_range), "Idle:", tuple(bpy.data.actions["Armed_Idle"].frame_range))
for o in bpy.data.objects:
    o.select_set(False)
for n in ["ColdSteel_Player_Rig", "Mesh_0", "Moonlit"]:
    bpy.data.objects[n].select_set(True)
bpy.context.view_layer.objects.active = bpy.data.objects["ColdSteel_Player_Rig"]
bpy.ops.export_scene.gltf(filepath=out, export_format='GLB', use_selection=True, export_animations=True,
    export_animation_mode='ACTIONS', export_force_sampling=True, export_apply=False, export_yup=True,
    export_optimize_animation_size=False)
print("EXPORTED", out)