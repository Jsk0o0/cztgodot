extends Node
## 黑龙 韩国古墓 2 (13005): 烛台机关事件 282 / 妖怪关门事件 257 跑完不卡, 截图看画面。结果 TOMB PASS / FAIL
## Godot --path . res://scripts/tests/swd4_tomb_test.tscn -- --game=swd4 --map=13005 --pos=10855,1102,8436 --flags=1,2,3 --no-music --no-encounter --bg --park-mouse [--shots=目录] [--ev=282]
var fail := 0
var _shots := ""


func _ready() -> void:
	if get_parent() != get_tree().root or get_tree().current_scene == self:
		var r: Node = (get_script() as GDScript).new()
		r.name = "Tomb"
		get_tree().root.add_child.call_deferred(r)
		get_tree().change_scene_to_file.call_deferred("res://scenes/field.tscn")
		return
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			_shots = a.substr(8)
	_run.call_deferred()


func _ok(c: bool, s: String) -> void:
	print(("TOMB ok   " if c else "TOMB FAIL ") + s)
	if not c:
		fail += 1


func _shot(n: String) -> void:
	if _shots != "":
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_shots, n])


func _run() -> void:
	await get_tree().create_timer(4.0).timeout
	var f := get_tree().current_scene
	var evs := [282]
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--ev="):
			evs = Array(a.substr(5).split(",")).map(func(x): return int(x))
	f.dialog.auto_advance = 0.05
	_shot("before")
	for e in evs:
		if e == 2220:
			f.player.set_game_pos(Vector3(10450, 1100, 18058))
		var done := [false]
		var t0 := Time.get_ticks_msec()
		(func(): await f.run_event(e, 0xff01); done[0] = true).call()
		var k := 0
		while not done[0] and Time.get_ticks_msec() - t0 < 90000:
			await get_tree().create_timer(1.0).timeout
			k += 1
			if k % 3 == 0:
				_shot("ev%d_%02d" % [e, k])
		if not done[0]:
			var vm = f.vms[-1] if f.vms.size() else null
			print("TOMB stuck vm=", vm.eid if vm else -1, " pc=", vm.pc if vm and "pc" in vm else -1)
		_ok(done[0], "事件 %d 跑完 (%.1fs)" % [e, (Time.get_ticks_msec() - t0) / 1000.0])
		for id in [2219, 2220, 2216, 2215]:
			var ac = f.actors.get(id)
			if ac:
				print("TOMB actor %d pose=%d pos=%s hidden=%s" % [id, ac.pose, str(ac.gpos.round()), ac.hidden])
		_shot("ev%d_end" % e)
	_end()


func _end() -> void:
	print("TOMB %s (%d fail)" % ["PASS" if fail == 0 else "FAIL", fail])
	get_tree().quit()
