---
name: czt-custom-skill
description: >-
  用于为《苍之涛》同人复刻项目（czt）设计、实现并实机验证原创 3D 战斗招式、自定义 Shader/粒子特效、复用原版武器/法宝 GLB 模型（如解封轩辕剑 item_4115_1.glb）及扩展灵动战斗（battle-e33）奥义。当用户要求新增自定义技能、原创大招、重做招式演出或制作 3D 战斗特效时使用本 Skill。
---

# 《苍之涛》原创 3D 招式与特效制作指南

本 Skill 总结了在 `battle-e33` 分支中制作并实机验证示范奥义「轩辕十方剑阵」（复用原版解封轩辕剑 3D 模型）的标准流程与避坑铁律。

## 适用范围与隔离红线

- **仅限《苍之涛》（`czt`）**：所有原创招式与特效入口必须由 opt-in 开关（如 `Game.battle_e33()`）守门，默认关闭，绝不影响原版经典战斗、《黑龙舞兮云飞扬》（`swd4`）及原版存档。
- **底座前提**：`e33_vfx.gd`、`e33_custom_skills.gd` 与 `battle.gd` 的最小接入钩子位于 `battle-e33` 分支（`6598e9e`）。若当前在 `main` 或其他未合入 `battle-e33` 的分支开发新招式，应先切到 `battle-e33` 或将上述底座文件按需移植。
- **绝不提交原版素材或临时文件**：严禁暂存 `extracted/`、`*.glb`、`out/`、`godot/override.cfg` 等文件；引用原版武器/法宝模型一律在运行时按 `Game.load_glb("game/held/item_XXX_1.glb")` 读取，并提供程序化回退几何体。
- **只做数据 Mod 时**：若用户只需要克隆原版技能并改名字/威力/消耗（不改动作和 3D 特效），请直接改用仓库根目录的 `mod_skill.md`（`skills.json`），无需走本 Skill。

## 标准 6 步制作流程

### Step 1：定义原创技能 Schema

在 `godot/scripts/battle/e33_custom_skills.gd` 的 `SKILLS` 注册表中添加新条目：

- **ID 范围**：使用 `90000+`（避开原版 `0–7516` 与 Mod `SKILL_BASE 30000000+`）。
- **必须填写 7 项 `elem`**：`Formula.elem_mod` 会读取索引 `5/6`（物理属性），只写 5 个 `0` 会导致 `Invalid access of index '5'` 运行报错，必须写作 `[0, 0, 0, 0, 0, 0, 0]`。
- **控制菜单文案长度**：`battle_hud_e33` 的清单右侧说明框宽度有限，建议 `note` 控制在 **11 字内**（单行，如 `"原创奥义 · 三拍QTE"`），`desc` 控制在 **2 行内**，防止折行拆分英文或底部裁切。
- **接入检查**：确认 `battle.gd` 的 `obj(id)`、`_skills_of(u, subs)`、`_skill_entries(u, subs)`、`_do_action(u, r, ts)` 四个钩子均由 `Game.battle_e33()` 守门，且 `static func obj(id)` 在原版记录为空时能返回 `E33CustomSkills.get_rec(id)`。

### Step 2：复用原版武器/法宝 GLB 与程序化 3D 特效

优先组合以下两类组件（完整签名与 Shader 铁律见 [vfx-recipes.md](./references/vfx-recipes.md)）：

1. **原版 3D 武器/法宝模型**：优先用 `Game.load_glb("game/held/item_XXX_1.glb")` 加载（例如解封轩辕剑 `item_4115_1.glb`）：
   - 为所有 `MeshInstance3D` 的每个 surface **独立克隆** `StandardMaterial3D` 设为 `surface_override_material`，开启 `SHADING_MODE_UNSHADED`、`CULL_DISABLED`，保留官方加法光效层的 `BLEND_MODE_ADD` 并关闭深度写入；
   - 自动播放 `"held"` 循环动画并调用 `HELD_MORPH.attach(glb_node, glb_path)`，激活官方逐帧 UV 光流变形；
   - 提供程序化几何体作为文件缺失时的回退方案，并保留克制的剑气外焰与俯冲彗尾。
2. **`E33Vfx` 6 大通用程序化组件**：地面 3D 八卦星宿剑阵、武器/古剑节点、地面冲击波扩散环、双层冲天流光柱、任意倾角 3D 弧形刀光带、`MultiMeshInstance3D` 3D 星火粒子。
   - **禁止使用 `GPUParticles3D` 做关键打击粒子**：在部分渲染器及 `--write-movie` 首帧容易延迟/丢粒子，统一用 `MultiMeshInstance3D` + `_process` 模拟。

### Step 3：遵守 3D 坐标、地面高度与镜头铁律

- **坐标换算**：游戏坐标与 Godot 坐标比例为 `bt.to_world(gpos) = gpos * 0.01`。
- **地面防 Z-fighting**：《苍之涛》战场默认地面高度为 `y = 83`（世界坐标 `0.83m`）。地面法阵抬高 `+0.06m`，地面冲击环抬高 `+0.08m`。
- **压暗氛围不暗主体**：用 `bt.tint_to({"from": [255, 255, 255], "to": [40, 36, 58], "speed": 18})` 仅压暗战场 WLD 地形，保持角色与 `unshaded` 3D 发光特效通透耀眼。
- **避免重复 2D 法阵抢戏**：技能自带地面 3D 法阵时，关闭 `er.set_domain(true)`，仅保留 `er.set_letterbox(true)` 宽银幕电影黑边。
- **构图与武器朝向**：
  - 我方正面英雄机位：`yaw` 取 `160°–200°`（从敌阵方向看我方正脸与背后阵势）；
  - 全景爆发机位：`yaw ≈ 344°`；敌阵终爆低仰特写：`yaw ≈ 312°`；
  - **蓄势武器不要直指镜头**：直指镜头只会看到横截面光片。蓄势期让武器朝上/斜外放射展开（如「万剑归宗」扇形剑冠），让武器宽面正对镜头完整展现纹饰；发射瞬间再 `orient_toward(node, target_world)` 调头俯冲。

### Step 4：按 5 阶段电影节奏编排并走正式结算

1. **降临与入场（~0.6s）**：隐藏 HUD 面板 → 开启宽银幕黑边与 `tint_to` 压暗 → 展开施术者与敌阵地面 3D 法阵 → 播蓄势动作 + 立绘 Cut-In + 音效 `527`。
2. **蓄势与多拍 QTE（~2.0–2.6s）**：生成悬空武器/法阵 → 逐拍推进相机扫镜并 `await er.run_synergy_beat(...)` → 每拍点亮一组武器、升级地面法阵 `set_charge(bi + 1)` 与 3D 星火爆发。
3. **齐发连段与前置分伤（~1.2–1.5s）**：切挥击动作与全景爆发机位 → 开启彗尾错拍飞向各存活目标 → 命中触发冲击环/光柱/刀光弧/星火/`bt.hurt(t)` 与递增音调音效；前置连段分伤需**保底 `hp >= 1`**，把最终斩杀与死亡判定留给终爆。
4. **巨物终爆与正式结算（~1.2–1.5s）**：
   - 巨型终结体高速坠入敌阵中心，触发 `er.hitstop(0.095, true)` + 震屏 + 速度线 + 双扩散环；
   - **瞬爆光柱快闪收束（`dur = 0.36s`）并适当抬高终结体落点**，让巨型武器/法宝主体在光柱散去后清晰镇立于敌阵法阵中央；
   - 正式伤害必须通过 `er.begin_synergy(mult)` → `bt.apply_settle(u, fe, rec, 1, all_perf)` → `er.end_synergy()` 结算，完整触发暴击、破势 `er.add_break`、击退 `fe.knock` 与死亡 `_check_down`。
5. **全量收招与清理（~0.5s）**：对所有法阵、飞剑、巨物调用 `fade_out()`，用 `bt.tint_to` 恢复 `[255, 255, 255]`，关闭 `set_letterbox(false)`，恢复角色待机姿态/原位、平滑恢复默认相机与 `bt.hud_panel = true`。全程做好 `is_instance_valid` 和 `bt.result != ""` 防护。

### Step 5：实机关键帧抓取、目检调优与短视频录制

使用 [verify-template.md](./references/verify-template.md) 中的模板：

1. 将自动驱动脚本放到对话 `scratch/` 目录，临时写入 `godot/override.cfg` 挂载为 `[autoload]`。
2. 以窗口模式运行（macOS 需在沙箱外执行）：
   `--path godot res://scenes/field.tscn -- --map=12403 --no-encounter --battle=24:1,2,3 --member-lv=40 --e33 --no-video --bg --park-mouse`
   （务必加 `--map=12403 --no-encounter --no-video` 避开开场视频与字幕遮挡。）
3. 抓取全部关键帧（菜单、降临 Cut-In、QTE 蓄势全点亮、齐发连段、终爆瞬间、光柱散去主体特写、收招恢复），用 `read_file` **逐张目检**，确认：
   - 零 `SCRIPT ERROR` / Shader 编译报错；
   - 武器正反面宽窄与剑尖朝向正确、无顶边裁切、无光柱过曝吞没主体；
   - 菜单文字无折行截断、伤害数字与破势正常结算。
4. 调优满意后加 `--write-movie ../out/<name>.avi --fixed-fps 30` 录制高清演示视频，用 `ffmpeg` 转码为 H.264 `yuv420p` `.mp4`。

### Step 6：原版战斗无头回归与彻底清理

1. 立即删除 `godot/override.cfg` 与中间 `.avi` 文件，并校验 `test ! -e godot/override.cfg`。
2. 运行无 `--e33` 的原版无头战斗回归：
   `Godot --headless --path godot res://scenes/field.tscn -- --map=12403 --no-encounter --battle=24 --auto-battle --no-video`
   确认日志出现 `BATTLE_END` 且零新增脚本错误。

## 参考手册

- 3D 特效组件、原版 GLB 复用与实战避坑：[vfx-recipes.md](./references/vfx-recipes.md)
- 实机自动驱动、抓帧录屏与回归命令模板：[verify-template.md](./references/verify-template.md)
