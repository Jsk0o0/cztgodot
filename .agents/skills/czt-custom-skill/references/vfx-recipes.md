# `E33Vfx` 特效组件、原版 GLB 复用与避坑参考

## 1. `E33Vfx` 核心组件速查（`godot/scripts/battle/e33_vfx.gd`）

全部特效均挂在 `bt.world_node()` 下，统一采用：

```glsl
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
```

（例外：实心剑身或需要遮挡感的主体可使用 `blend_mix` 且开启深度写入。）

| 方法 | 参数要点 | 用途与注意点 |
| --- | --- | --- |
| `spawn_bagua_seal(parent, pos, radius, col)` | `pos` 为 `bt.to_world(gpos)` | 地面 3D 太极八卦星宿法阵，自动 `+0.06m` 防 Z-fighting；支持 `.set_charge(0..3)` 和 `.fade_out(dur)` |
| `build_spirit_sword(col_core, col_edge, scale_f, glb_path)` | 默认 `glb_path = "game/held/item_4115_1.glb"` | 优先加载原版武器 GLB + 独立克隆材质 + `held` 动画 + `HELD_MORPH` UV 光流；失败自动回退程序化棱刃剑；局部 `-Z` 为剑尖；支持 `.set_lit(0..1)`、`.set_trail(bool)`、`.fade_out(dur)` |
| `spawn_impact_ring(parent, pos, max_radius, col, dur)` | 自动 `+0.08m` 防 Z-fighting | 地面 3D 剑气冲击波扩散环，含锯齿裂纹衰减，自动 `queue_free()` |
| `spawn_light_pillar(parent, pos, radius, height, col, dur)` | 终爆快闪推荐 `dur = 0.36` | 双层冲天流光柱（外层流光 + 内层白芯）；若终结体停在中央，勿将 `dur` 设太长或 `radius` 太大以免遮挡主体 |
| `spawn_slash_arc(parent, pos, rot_deg, radius, col, dur)` | `rot_deg` 控制空间倾角 | 扫掠溶解 3D 弧形刀光带，自动 `queue_free()` |
| `spawn_sparks_3d(parent, pos, col, count, speed, dur)` | 替代 `GPUParticles3D` | `MultiMeshInstance3D` 物理星火/剑屑爆发（阻力+重力+速度拉伸），跨渲染器与录屏 100% 稳定 |
| `orient_toward(node, target_world)` | 避免与 `UP` 共线报错 | 让节点局部 `-Z` 朝向 `target_world`（几乎竖直时自动切 `Vector3.RIGHT` 作 up） |

## 2. 复用《苍之涛》原版武器 / 法宝 GLB

### 查找可用武器编号与模型路径

```bash
ls extracted/game/held/item_*.glb | head -n 30
.venv/bin/python -I -c "import json
d=json.load(open('extracted/game/battle.json'))
for k,v in d['objs'].items():
    if '轩辕' in str(v.get('name','')) or '剑' in str(v.get('name','')):
        print(k, v.get('name'), 'sub=', v.get('sub'))
"
```

已确认经典示例：
- `game/held/item_4115_1.glb`：解封轩辕剑（附带 `item_4115_1.glb.morph.json`，含官方 101 帧剑身雷纹与金光流动画）
- `game/held/item_4101_1.glb` – `item_4114_1.glb`：各式剑类武器

### 检测新 GLB 轴向与骨骼挂点

```bash
.venv/bin/python -I -c "import struct, json
p='extracted/game/held/item_4115_1.glb'
data=open(p,'rb').read()
jlen=struct.unpack('<I', data[12:16])[0]
g=json.loads(data[20:20+jlen])
for n in g['nodes']:
    print(n.get('name'), 't=', n.get('translation'), 'r=', n.get('rotation'), 's=', n.get('scale'))
"
```

### 原版剑类模型对齐公式（以 `item_4115_1.glb` 为例）

`item_4115_1.glb` 自带根缩放 `0.01`，蒙皮后剑尖 `marker21` 在 `+Y ≈ 0.90m`，剑格 `marker22` 在 `+Y ≈ 0.19m`。对齐到 `SpiritSword` 局部 `-Z` 为前端的转换：

```gdscript
holder.scale = Vector3.ONE * 2.15          # 基础 scale_f=1.0 时实长 ~1.95m
holder.rotation_degrees = Vector3(-90.0, 0.0, 0.0)  # +Y 剑尖 → -Z, 宽面朝正面
holder.position = Vector3(0.0, 0.0, 0.42)  # 剑格靠近原点, 便于插地与扇形旋转
```

### 材质独立化与官方光流挂载清单

- 每个 `MeshInstance3D` 的每个 surface 必须 `duplicate()` 后设为 `set_surface_override_material(s, sm)`，避免多把剑共享同一材质导致 `fade_out` 或 `set_lit` 串扰。
- `sm.blend_mode == BaseMaterial3D.BLEND_MODE_ADD` 的光效层必须设 `sm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED`。
- 若 `AnimationPlayer` 存在 `"held"` 动画，设置为 `Animation.LOOP_LINEAR` 并播放。
- 调用 `HELD_MORPH.attach(glb_node, glb_path)`（无 `.morph.json` 时自动返回 `false`，安全无害）。
- `fade_out` 阶段对原版非透明材质临时设置 `sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA`，确保平滑淡出。

## 3. 《苍之涛》战场常量与安全动作

- **地面高度**：`PARTY_POS = {1: Vector3(-275, 83, -390), 2: Vector3(-65, 83, -340), 3: Vector3(100, 83, -400)}`，`FIGURE_POS = Vector3(-175, 83, -490)`。我方面朝 `180° (+Z)`，敌方面朝 `0° (-Z)`。
- **嬴诗已验证动作**（来自原版 `6423`）：`pose 57`（蓄势起手）、`pose 64`（挥剑释放）、`pose 63`（收剑过渡）、`pose 14`（待机）。
- **云狐已验证原地动作**（无根位移）：`pose 20` / `pose 15`。
- **车芸本体已验证动作**：`pose 21`。

## 4. 实战高频避坑清单

1. **`BattleE33React` 没有全局 `class_name`**：在独立脚本中直接写 `var er: BattleE33React` 会触发 Parse Error；改用无类型 `var er = bt._e33_r()`（配合 `var gold: Color = er.GOLD_BRIGHT` 显式标注）或 `preload("res://scripts/battle/battle_e33_react.gd")`。
2. **`Formula.elem_mod` 要求 `elem` 有 7 项**：必须写成 `[0, 0, 0, 0, 0, 0, 0]`（木/火/土/金/水/物理5/物理6），否则在 `apply_settle` 报越界错误。
3. **`er.qte_target` 是绝对秒数**：如 `0.48 / 0.44 / 0.40`，不是 `0..1` 归一化比例；自动测试脚本里用 `er.qte_t >= er.qte_target - 0.018` 判断。
4. **灵动菜单快捷键顺序**：`battle_hud_e33.gd` 的 `MAIN_ORDER := [0, 2, 3, 1, 4]` → `KEY_1` 攻击、`KEY_2` 技能、`KEY_3` 用器、`KEY_4` 防御、`KEY_5` 合击；`SUB_ORDER := [0, 2, 3, 1]` → `KEY_1` 武术/云狐/奇术。
5. **跳过开场字幕与过场视频**：调试启动 `field.tscn` 时务必带 `--map=12403 --no-encounter --no-video`。
6. **避免景深虚化近处剑阵**：项目开启 `Enhance.add_dof(_cam3d, 14.0)`（14m 焦点），若蓄势机位 `dist` 过近（如 `< 550`），背景悬空武器会轻微失焦；适当拉远至 `dist = 755–835` 并收拢武器到 `z = -62 ~ -88` 即可锐利呈现全部细节。
