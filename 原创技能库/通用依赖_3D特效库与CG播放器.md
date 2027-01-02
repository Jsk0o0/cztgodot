# 通用依赖：3D 特效库与 CG 播放器

在导入 `原创技能库/` 中的任何单个技能前，请确认目标仓库已具备以下公共基础设施。

> **说明**：本分支（`custom-skills`）的 `godot/scripts/battle/e33_custom_skills.gd`、`godot/scripts/battle/e33_vfx.gd` 与 `godot/scripts/battle/battle.gd` 已内置全部依赖。如果你是要把技能迁移到其他分支（如 `battle-e33` 或衍生分支），请逐项核对。

## 1. `battle.gd` 挂载点（严格受 `Game.battle_e33()` 门控）

`godot/scripts/battle/battle.gd` 需要包含以下 4 处挂钩：

```gdscript
# 第 5 行左右：预加载
const E33CustomSkills := preload("res://scripts/battle/e33_custom_skills.gd")

# 查询技能记录（如 battle.gd 第 94 行左右）
if r.is_empty() and E33CustomSkills.has_skill(id):
	return E33CustomSkills.get_rec(id)

# 菜单列表注入（如 battle.gd 第 3189 / 3204 行左右，仅在 Game.battle_e33() 开启时注入）
for cid in E33CustomSkills.ids_for(u.member, subs):
	var cr := E33CustomSkills.get_rec(int(cid))
	...

# 执行分发（如 battle.gd 第 3309 行左右）
if Game.battle_e33() and E33CustomSkills.has_skill(int(r.get("id", 0))):
	await E33CustomSkills.execute(self, u, r, ts)
```

## 2. `e33_vfx.gd` 公共特效原语

`godot/scripts/battle/e33_vfx.gd` 需提供以下静态工厂函数（全部已在本分支就绪）：

- `spawn_bagua_seal(parent, pos, radius, col)`：地面 3D 太极八卦星宿阵，支持 `set_charge(level)` 与 `fade_out(dur)`。
- `build_spirit_sword(blade_col, edge_col, scale)`：优先加载原版解封轩辕剑 GLB（`game/held/item_4115_1.glb` + 101 帧流光 UV 动画），缺失时自动回退程序化古剑，支持 `set_lit(v)` / `set_trail(bool)` / `fade_out(dur)`。
- `orient_toward(node, target_world)`：让局部 `-Z` 指向目标世界坐标（自动避免与 `Vector3.UP` 共线）。
- `spawn_impact_ring(parent, pos, max_radius, col, dur)`：地面扩散冲击波圆环。
- `spawn_light_pillar(parent, pos, radius, height, col, dur)`：冲天能量光柱。
- `spawn_slash_arc(parent, pos, rot_deg, radius, col, dur)`：3D 斩击弧光。
- `spawn_sparks_3d(parent, pos, col, count, speed, dur)`：3D 爆发星火粒子。
- `spawn_video_vfx(bt, ogv_path, layer_idx, black_cut, boost)`：黑底视频 `blend_add` 加法混合特效层（默认 `layer = 4`，夹在 3D 战场与 HUD `layer = 7` 之间），内置四边软羽化消除矩形边。
- `spawn_mech_gear_array(...)` / `spawn_laser_bolt(...)` / `spawn_energy_cage(...)`：通用墨家齿轮阵 / 流光箭 / 坍缩星笼原语，供后续原创技能复用。

## 3. `e33_custom_skills.gd` 公共辅助函数

```gdscript
const E33Vfx := preload("res://scripts/battle/e33_vfx.gd")
const BattleE33React := preload("res://scripts/battle/battle_e33_react.gd")

static func has_skill(id: int) -> bool:
	return SKILLS.has(id)


static func get_rec(id: int) -> Dictionary:
	return (SKILLS[id] as Dictionary).duplicate(true) if SKILLS.has(id) else {}


static func ids_for(member: int, subs: Array) -> Array:
	var out: Array = []
	for id in SKILLS:
		var r: Dictionary = SKILLS[id]
		if int(r.get("member", 0)) == member and int(r.get("sub", 0)) in subs:
			out.append(int(id))
	out.sort()
	return out


static func _enemies_center(bt: Node, foes: Array) -> Vector3:
	if foes.is_empty():
		return Vector3(0.0, 83.0, 220.0)
	var sum := Vector3.ZERO
	var cnt := 0
	for fe in foes:
		if fe != null and not fe.dead and not fe.absent:
			sum += fe.home
			cnt += 1
	return (sum / float(cnt)) if cnt > 0 else Vector3(0.0, 83.0, 220.0)


static func _group_cam(bt: Node, focus_g: Vector3, yaw: float, pitch: float, dist: float, kt: float, roll := -2.0, instant := false) -> void:
	bt.cam.follow = null
	for ch in 3:
		bt.cam.set_mode(ch, 1 if instant else 3)
		if not instant:
			bt.cam.set_speed(ch, 4)
	bt.cam.set_target(focus_g)
	bt.cam.set_angles(pitch, yaw, 0.0)
	bt.cam.set_distance(dist)
	bt.cam.zoom_kt = kt
	bt.cam.roll_target = roll


static func _play_pose(u: BattleUnit, pose: int) -> void:
	if u != null and u.actor != null and is_instance_valid(u.actor) and u.actor.has_pose(pose):
		u.actor.play(pose)


static func _safe_fade(node) -> void:
	if node != null and is_instance_valid(node):
		if node.has_method("fade_out"):
			node.fade_out(0.42)
		else:
			node.queue_free()


## 查找原创奥义 CG 视频 (优先 extracted/video/<name>, 其次仓库 out/<name>; 缺失时优雅降级纯 3D)
static func _find_cg_path(cg_name: String) -> String:
	if cg_name == "":
		return ""
	var p1: String = Game.video_path(cg_name)
	if p1 != "" and FileAccess.file_exists(p1):
		return p1
	var p2 := ProjectSettings.globalize_path("res://../out/" + cg_name)
	if FileAccess.file_exists(p2):
		return p2
	return ""


## 播放原创奥义 CG (.ogv Theora+Vorbis): 金色闪光无缝切入/切出, 前 0.35s 忽略跳过防误触
static func _play_skill_cg(bt: Node, er, cg_name: String) -> bool:
	var path := _find_cg_path(cg_name)
	if path == "":
		return false
	var st := VideoStreamTheora.new()
	st.file = path
	var layer := CanvasLayer.new()
	layer.layer = 12
	bt.add_child(layer)

	var black := ColorRect.new()
	black.color = Color(0.0, 0.0, 0.0, 1.0)
	black.set_anchors_preset(Control.PRESET_FULL_RECT)
	black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(black)

	var vp := VideoStreamPlayer.new()
	vp.stream = st
	vp.expand = true
	vp.set_anchors_preset(Control.PRESET_FULL_RECT)
	vp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(vp)

	var flash := ColorRect.new()
	flash.color = Color(1.0, 0.88, 0.48, 0.85)
	flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(flash)

	vp.play()
	Game.fit_video(vp, path)

	var elapsed := 0.0
	var max_dur := 6.0
	while is_instance_valid(vp) and vp.is_playing() and elapsed < max_dur and bt.result == "":
		await bt.get_tree().process_frame
		var dt: float = bt.get_process_delta_time()
		elapsed += dt
		if is_instance_valid(flash):
			var fa := 1.0 - clampf(elapsed / 0.16, 0.0, 1.0)
			flash.color.a = fa * 0.85
		if elapsed >= 0.35 and Input.is_key_pressed(KEY_ESCAPE):
			break

	if is_instance_valid(layer):
		layer.queue_free()
	if er != null:
		er.trigger_flash(Color(1.0, 0.90, 0.52, 0.65), 0.24)
		er.trigger_speedlines(er.GOLD_BRIGHT, 0.65, 1.45)
	return true
```

## 4. Godot `.ogv` 三步转码管线（macOS Homebrew ffmpeg 无 libtheora）

所有由 ComfyUI MiniMax H3 导出的 `.mp4` 需按以下 3 步转为 Godot 4 支持的 Theora + Vorbis 48kHz `.ogv`：

```bash
ffmpeg -v error -y -i <in.mp4> -an -c:v ffv1 -level 1 /tmp/v.mkv
ffmpeg2theora /tmp/v.mkv --noaudio -v 9 -o /tmp/v.ogv || true
ffmpeg -v error -y -i /tmp/v.ogv -i <in.mp4> -map 0:v -map 1:a -c:v copy -c:a vorbis -strict -2 -q:a 5 -ar 48000 <out.ogv>
rm -f /tmp/v.mkv /tmp/v.ogv
```

## 5. AI 导入必避坑点

1. **ID 约定**：原创技能统一使用 `90000+`，避开原版 `0–7516` 与 Mod `SKILL_BASE 30000000+`。
2. **`elem` 必须为 7 元素数组**：`[木, 火, 土, 金, 水, 物5, 物6]`，否则 `formula.gd:89` 会报数组越界。
3. **`er` 变量勿写全局类型**：`BattleE33React` 无全局 `class_name`，请保持 `var er = bt._e33_r()`，从其上取颜色等字段时再加显式类型（如 `var gold: Color = er.GOLD_BRIGHT`）。
4. **`_safe_fade(node)` 保持无类型标注**：避免已释放节点传入时触发 `Invalid type`。
5. **朝向公式**：`field_actor.gd:555` 中 `set_facing(f)` 指向 `(sin f, 0, -cos f)`，面向敌方 `+Z` 是 `180°`，面向目标向量 `d = tgt - cur` 必须用 `rad_to_deg(atan2(d.x, -d.z))`。
6. **车芸本体 `u.figure` 归位**：凡在技能中移动过 `u.figure`，收招阶段必须显式执行 `u.figure.set_game_pos(bt.FIGURE_POS, false)`、`u.figure.set_facing(180.0)` 并切回待机动作。
7. **缩进风格**：GDScript 严格使用 Tab 缩进。
