# 实机自动验证、关键帧抓取与录屏模板

> 临时脚本请放在对话的 `scratch/` 目录，`godot/override.cfg` 已在 `.gitignore` 中，验证完成后**必须立即删除** `godot/override.cfg` 与 `.avi` 中间文件。

## 1. 临时 `godot/override.cfg`

```ini
[autoload]
RecCustomSkill="/abs/path/to/scratch/rec_custom_skill.gd"
```

（只需追加新键名，原有 `Game` / `State` / `Mods` / `Pad` 四个 autoload 会自动保留。）

## 2. 自动驱动与关键帧抓取脚本模板（GDScript）

关键要点：
- 监测 `er._hitstop_left > 0.0` 可 100% 精准抓到终爆顿帧高潮；
- 在终爆后 `0.35s` 额外抓一帧，确认光柱散去后的主体（如巨型轩辕剑）清晰无遮挡；
- 将敌方 `hp_max` 暂时抬高至 `9500`，防止前置连段提前秒杀导致看不到终爆结算。

```gdscript
extends Node

const SHOT_DIR := "/abs/path/to/scratch/shots"
const TARGET_MEMBER := 2   # 1 车芸 / 2 嬴诗 / 3 桓远之

var _bt: Node = null
var _done := false
var _in_exec := false
var _exec_t := 0.0
var _post_t0 := 0.0
var _boom_t := -1.0
var _post_wait := 0.0
var _stage := 0
var _qte_fired := {}
var _shots := {}

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(SHOT_DIR)
	process_mode = Node.PROCESS_MODE_ALWAYS

func _find_battle(n: Node) -> Node:
	if n is Battle:
		return n
	for c in n.get_children():
		var r := _find_battle(c)
		if r != null:
			return r
	return null

func _send_key(kc: Key) -> void:
	var ev := InputEventKey.new()
	ev.keycode = kc; ev.physical_keycode = kc; ev.pressed = true
	Input.parse_input_event(ev)
	await get_tree().process_frame
	var ev2 := InputEventKey.new()
	ev2.keycode = kc; ev2.physical_keycode = kc; ev2.pressed = false
	Input.parse_input_event(ev2)

func _send_action(act_name: String) -> void:
	var ev := InputEventAction.new()
	ev.action = act_name; ev.pressed = true
	Input.parse_input_event(ev)
	await get_tree().process_frame
	var ev2 := InputEventAction.new()
	ev2.action = act_name; ev2.pressed = false
	Input.parse_input_event(ev2)

func _snap(label: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img != null:
		img.save_png("%s/%s.png" % [SHOT_DIR, label])
		print("REC_SNAP %s (%dx%d)" % [label, img.get_width(), img.get_height()])

func _process(delta: float) -> void:
	if _done:
		return
	if _bt == null or not is_instance_valid(_bt):
		_bt = _find_battle(get_tree().root)
		if _bt != null:
			_prep_battle()
		return
	var er = _bt.e33_react
	if er != null and er.qte_active:
		var qk := "%d" % int(er.qte_beat_idx)
		if float(er.qte_t) >= float(er.qte_target) - 0.018 and not _qte_fired.has(qk):
			_qte_fired[qk] = true
			if int(er.qte_beat_idx) == 1 and not _shots.has("03_qte"):
				_shots["03_qte"] = true
				_snap("03_qte")
			er.trigger_input("qte")
	if _in_exec:
		_exec_t += delta
		if _exec_t >= 0.36 and not _shots.has("02_cutin"):
			_shots["02_cutin"] = true; _snap("02_cutin")
		if _qte_fired.size() >= 3 and _post_wait == 0.0:
			if not _shots.has("03b_lit"):
				_shots["03b_lit"] = true; _post_t0 = _exec_t; _snap("03b_lit")
			elif not _bt.hud_panel and _exec_t - _post_t0 >= 0.72 and not _shots.has("04_rain"):
				_shots["04_rain"] = true; _snap("04_rain")
			elif not _bt.hud_panel and er != null and float(er._hitstop_left) > 0.0 and not _shots.has("05_boom"):
				_shots["05_boom"] = true; _boom_t = _exec_t; _snap("05_boom")
			elif _boom_t >= 0.0 and _exec_t - _boom_t >= 0.35 and not _shots.has("05b_stand"):
				_shots["05b_stand"] = true; _snap("05b_stand")
		if _bt.hud_panel and _exec_t > 2.0:
			_post_wait += delta
			if _post_wait >= 0.35 and not _shots.has("06_after"):
				_shots["06_after"] = true; _snap("06_after")
			if _post_wait >= 0.9:
				_done = true
				print("REC_DONE exec_t=%.2f qte=%d" % [_exec_t, _qte_fired.size()])
				get_tree().quit(0)
		elif _exec_t > 12.0:
			_done = true; get_tree().quit(0)
		return
	if _stage == 0 and _bt.hud != null and _bt.hud.awaiting_input() and _bt.active != null and int(_bt.active.member) == TARGET_MEMBER:
		_stage = 1
		_drive_menu()

func _prep_battle() -> void:
	await get_tree().create_timer(0.3).timeout
	for u in _bt.units:
		if u == null or u.absent:
			continue
		if u.party:
			if int(u.member) == TARGET_MEMBER:
				u.sp_max = maxi(u.sp_max, 200); u.sp = u.sp_max; u.gauge = 1000.0
			else:
				u.gauge = 0.0
		else:
			u.hp_max = maxi(u.hp_max, 9500); u.hp = u.hp_max; u.gauge = 0.0

func _drive_menu() -> void:
	await get_tree().create_timer(0.45).timeout
	await _send_key(KEY_2)   # 主环 KEY_2 = 技能
	await get_tree().create_timer(0.45).timeout
	await _send_key(KEY_1)   # 子环 KEY_1 = 武术/云狐/奇术
	await get_tree().create_timer(0.50).timeout
	await _snap("01_menu")
	await get_tree().create_timer(0.20).timeout
	await _send_action("ui_accept")
	await get_tree().create_timer(0.25).timeout
	if _bt != null and _bt.hud != null and _bt.hud.awaiting_input():
		await _send_action("ui_accept")
	_in_exec = true
	_exec_t = 0.0
```

## 3. 常用验证命令

```bash
# 1) 快速无头语法检查
/Applications/Godot-stable.app/Contents/MacOS/Godot --headless --path godot --quit

# 2) 实机截图验收（macOS 窗口模式）
/Applications/Godot-stable.app/Contents/MacOS/Godot --path godot res://scenes/field.tscn -- \
  --map=12403 --no-encounter --battle=24:1,2,3 --member-lv=40 --e33 --no-video --bg --park-mouse

# 3) 录制高清视频（30fps AVI）
/Applications/Godot-stable.app/Contents/MacOS/Godot --path godot \
  --write-movie ../out/custom_skill_demo.avi --fixed-fps 30 \
  res://scenes/field.tscn -- \
  --map=12403 --no-encounter --battle=24:1,2,3 --member-lv=40 --e33 --no-video --bg --park-mouse

# 4) 转码 MP4 并清理临时文件
ffmpeg -y -i out/custom_skill_demo.avi -c:v libx264 -preset medium -crf 19 \
  -pix_fmt yuv420p -c:a aac -b:a 192k -movflags +faststart out/custom_skill_demo.mp4
rm -f out/custom_skill_demo.avi godot/override.cfg
test ! -e godot/override.cfg && echo "override.cfg removed"

# 5) 原版经典战斗无头回归（不加 --e33）
/Applications/Godot-stable.app/Contents/MacOS/Godot --headless --path godot res://scenes/field.tscn -- \
  --map=12403 --no-encounter --battle=24 --auto-battle --no-video
```
