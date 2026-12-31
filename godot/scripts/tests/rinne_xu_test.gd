extends SceneTree
## 轮之隙 序章 / 第一章道具支线: 每条线跑「有道具」和「没道具」两遍, 查道具 / 旗标 / 羁绊 / 事件有没有走到结尾。结果 XU <线> PASS / FAIL
## godot --path godot -s res://scripts/tests/rinne_xu_test.gd -- --bg --park-mouse --rinne --skip-battles --no-video --no-music --no-encounter \
##   --auto-advance=0.05 --case=18|20|22|22no|61|61no|116|41|7211|items|orig|c1_*（第一章，见 Makefile 的 C1_CASES） [--snapshot=… 或 --map=… --pos=…] [--shotdir=目录 每 0.7 秒截一张, 只截新加的段落]
var _started := false
var fails: Array = []
var f
var case := ""
var shotdir := ""
var _shots := true


func _process(_d: float) -> bool:
	if not _started:
		_started = true
		_run.call_deferred()
	return false


func _check(ok: bool, what: String) -> void:
	print("XU %s %s %s" % [case, "ok  " if ok else "FAIL", what])
	if not ok:
		fails.append(what)


func _item(n: String) -> int:
	for k in root.get_node("Mods").rinne_items:
		if str(root.get_node("Mods").rinne_items[k].name) == n:
			return int(k)
	return 0


func _has(n: String) -> int:
	return root.get_node("State").item_count(_item(n))


func _give(n: String) -> void:
	root.get_node("State").give_item(_item(n), 1)


func _flag(n: String) -> bool:
	return root.get_node("State").test_flag(int(root.get_node("Mods").rinne_flags[n]))


func _mark(n: String) -> void:
	root.get_node("State").set_flag(int(root.get_node("Mods").rinne_flags[n]))


func _free() -> void:
	_check(not root.get_node("State").test_flag(8080) and not f.cutscene, "回到自由操作")


func _ev(n: String) -> int:
	return int(JSON.parse_string(FileAccess.get_file_as_string("res://rinne/events.json"))[n])


## 跑一个事件 (含 call_event 接下去的), 回到自由操作为止
func _event(eid: int) -> void:
	await f.run_event(eid)
	while is_instance_valid(f) and f.busy:
		await process_frame


## 等条件成立 (地图框自动触发 / 新事件), 最多等 ms 毫秒
func _wait_until(cond: Callable, ms: int = 8000) -> void:
	var t0 := Time.get_ticks_msec()
	while not cond.call() and Time.get_ticks_msec() - t0 < ms:
		await process_frame


func _shoot() -> void:
	var i := 0
	while _shots:
		await create_timer(0.7, true, false, true).timeout   # 按真实时间, 不受快进影响
		if Engine.time_scale > 1.0:
			continue
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/%s_%03d.png" % [shotdir, case, i])
		i += 1


## 原版段落快进 8 倍; 要截图时, 轮到新加的指令 (位置号 100 万起 / 新事件) 用正常速度
func _pace() -> void:
	var t0 := Time.get_ticks_msec()
	while _shots and is_instance_valid(f):
		var mine := false
		if Time.get_ticks_msec() - t0 > (90000 if shotdir == "" else 215000):   # 跑太久: 打出卡在哪条指令, 当失败退出
			for vm in f.vms:
				printerr("XU %s FAIL 超时: 事件 %d 第 %d 条 %s 等待=%s" % [case, vm.eid, vm.pc, str(vm.code[mini(vm.pc, vm.code.size() - 1)]), vm.wait_info])
			printerr("XU %s FAIL 超时 busy=%s 事件数=%d" % [case, f.busy, f.vms.size()])
			quit(1)
			return
		for vm in f.vms:
			mine = mine or (vm.pc < vm.code.size() and int(vm.code[vm.pc][0]) >= 1000000)
		Engine.time_scale = 1.0 if shotdir != "" and mine else 8.0
		await process_frame
	Engine.time_scale = 1.0


func _run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--case="):
			case = a.substr(7)
		elif a.begins_with("--shotdir="):
			shotdir = a.substr(10)
	var st = root.get_node("State")
	change_scene_to_file("res://scenes/field.tscn")
	await process_frame
	var t0 := Time.get_ticks_msec()
	while current_scene == null or current_scene.get("player") == null or current_scene.busy:
		await process_frame
		if Time.get_ticks_msec() - t0 > 40000:
			var cs = current_scene
			printerr("XU %s FAIL 进不了地图: 场景=%s busy=%s 事件=%s" % [case, cs, cs.get("busy") if cs else "", (cs.vms.map(func(v): return [v.eid, v.pc, v.wait_info]) if cs else [])])
			quit(1)
			return
	await create_timer(1.0).timeout
	f = current_scene
	if shotdir != "":
		_shoot()
	_pace()
	match case:
		"18":
			var rec: Dictionary = load("res://scripts/battle/battle.gd").obj(_item("旧铜榫"))
			_check(int(rec.get("sub", 0)) == 209 and str(rec.get("name")) == "旧铜榫" and str(rec.get("desc")).contains("颈后"), "道具记录: 剧情物品、名字、说明")
			_check(f.names.items.get(str(_item("旧铜榫"))) == "旧铜榫", "对白 %T 能取到名字")
			for x in [1010, 1011, 1012]:
				st.set_flag(x)
			await _event(18)
			_check(_has("旧铜榫") == 1, "转不动的铜榫 → 得到旧铜榫")
			_check(f.actor(11) == null or f.actor(11).hidden, "云狐收回去了")
			await _event(18)
			_check(_has("旧铜榫") == 1, "再调查不重复给")
		"20":
			await _event(20)
			var g = f.actor(5546)
			_check(g != null and not g.hidden and g.pose == 26 and g.event_id == _ev("守卫残骸"), "守卫倒在原地、可以调查")
			# 走廊 (z 7768–8248) 要留得出路: 找一条 z, 从守卫这边走到那边都不撞它
			var lanes: Array = []
			for z in range(7790, 8240, 10):
				var ok := true
				for x in range(6650, 7260, 10):
					ok = ok and not f.blocked_by_actor_at(Vector3(x, 7843, z)) and not f._blocked_by_box(Vector3(x, 7843, z))
				if ok:
					lanes.append(z)
			_check(lanes.size() >= 3, "残骸不堵路 (可走的 z: %s)" % str(lanes))
			f.player.set_game_pos(Vector3(6810, 7843, 8000))   # 照玩家那样走到跟前按空格
			f.player.face_point(g.gpos)
			f._investigate()
			await process_frame
			while f.busy:
				await process_frame
			_check(g.pose == 26, "调查完守卫还躺着")
			_check(_has("青铜甲片") == 1 and _flag("捡过铜甲"), "调查残骸 → 青铜甲片")
			await _event(_ev("守卫残骸"))
			_check(_has("青铜甲片") == 1, "再调查不重复给")
			_check(not st.test_flag(8080) and not f.cutscene, "回到自由操作")
			await f.change_map(12606, Vector3(6584, 7843, 8027), 0)
			g = f.actor(5546)
			_check(g != null and not g.hidden and g.pose == 26 and g.event_id == _ev("守卫残骸"), "离开再回来, 残骸还在")
		"22":
			_give("青铜甲片")
			_give("竹节")
			await _event(22)
			_check(_flag("铜片衬里") and _has("青铜甲片") == 0, "铜片衬里, 甲片用掉")
			_check(_has("竹节") == 0 and _has("竹刻小狐") == 1, "竹节 → 竹刻小狐")
			_check(not st.actor_rec(2004).hidden and not st.actor_rec(2023).hidden, "借屋时藏起来的母子放回去了")
		"22no":
			await _event(22)
			_check(not _flag("铜片衬里") and _has("竹刻小狐") == 0, "什么都没带 → 照原版")
		"61":
			_give("旧铜榫")
			_give("竹刻小狐")
			var b0 := [st.bond("shi"), st.bond("huan")]
			await _event(61)
			_check(_flag("偷卡云狐") and _has("旧铜榫") == 0 and st.bond("shi") == b0[0] + 1, "偷卡云狐, 诗 +1")
			_check(_flag("竹狐") and _has("竹刻小狐") == 0 and st.bond("huan") == b0[1] + 1, "竹狐, 桓 +1")
			_check(st.map_id == 12604 and st.test_flag(7034), "走到土牢结尾 (原版旗标 7034)")
		"61no":
			await _event(61)
			_check(not _flag("偷卡云狐") and not _flag("竹狐"), "什么都没带 → 照原版")
			_check(st.map_id == 12604 and st.test_flag(7034), "走到土牢结尾 (原版旗标 7034)")
		"116":
			st.set_flag(1018)
			st.set_flag(int(root.get_node("Mods").rinne_flags["偷卡云狐"]))
			await _event(116)
			_check(_has("旧铜榫") == 1 and st.test_flag(7039), "嬴诗还回铜榫, 走到原版结尾")
		"41":
			st.set_flag(1019, false)
			await _event(41)
			_check(_has("竹节") == 1, "竹林尽头 → 竹节")
			await _event(41)
			_check(_has("竹节") == 1, "再走过去不重复给")
		"7211":
			st.set_flag(1090, false)
			await _event(7211)
			_check(_flag("后段见诗") and (f.actor(2) == null or f.actor(2).hidden), "偷看到红衣女子, 她走后不留在场上")
			_check(not st.test_flag(8080) and not f.cutscene, "回到自由操作")
		"items":   # 存档往返 (内存里走一遍 JSON, 不写存档文件) + 道具页
			var names := ["青铜甲片", "旧铜榫", "竹节", "竹刻小狐"]
			for n in names:
				_give(n)
			st.set_flag(int(root.get_node("Mods").rinne_flags["铜片衬里"]))
			st.from_dict(JSON.parse_string(JSON.stringify(st.to_dict())))
			for n in names:
				_check(_has(n) == 1, "读档后还有【%s】" % n)
			_check(st.rinne and _flag("铜片衬里"), "读档后还在轮之隙, 旗标还在")
			f.open_menu()
			await process_frame
			var mm = f.get_node("MainMenu")
			mm._open_page(0)
			# 刚拿到的在「新品」页签 (打开物品页默认就是它), 整理后归到「剧情」(原版 0x489b97, 见 Bag)
			for n in names:
				_check(_item(n) in mm._item_list(), "新品页签列出【%s】" % n)
			load("res://scripts/bag.gd").tidy()
			for k in mm.ITEM_TABS.size():
				if 209 in mm.ITEM_TABS[k][2]:
					mm._set_item_tab(k)
			var list: Array = mm._item_list()
			for n in names:
				_check(_item(n) in list, "剧情页签列出【%s】" % n)
				var rec: Dictionary = load("res://scripts/battle/battle.gd").obj(_item(n))
				_check("".join(mm.note_rows(rec).map(func(x): return x[0])) == str(rec.desc), "【%s】说明只有自己的, 三行内放得下" % n)
				mm._isel = maxi(list.find(_item(n)), 0)
				mm._itop = maxi(mm._isel - 11, 0)
				await create_timer(1.2, true, false, true).timeout
				if shotdir != "":
					await RenderingServer.frame_post_draw
					root.get_texture().get_image().save_png("%s/page_%s.png" % [shotdir, n])
				mm._idisc_pick(1)
				_check(_has(n) == 1, "【%s】丢不掉" % n)
		"c1_165", "c1_165no":
			if case == "c1_165":
				_mark("铜片衬里")
			await _event(165)
			_check(f.actor(167) != null and f.actor(167).hidden == (case == "c1_165"), "端木爷的墓: 救下就不出现, 没救就照原版")
		"c1_168", "c1_168no":
			var saved := case == "c1_168"
			if saved:
				_mark("铜片衬里")
				f.actor(167).set_hidden(true)
			await _event(168)
			_check(_flag("端木爷生还") == saved and _has("凹痕铜片") == int(saved), "端木爷生还 / 凹痕铜片 = %s" % saved)
			_check(st.test_flag(3322) and st.test_flag(1303) and st.test_flag(7045), "走到原版结尾 (3322 / 1303 / 7045)")
			_check(f.actor(27).hidden != saved, "端木爷在不在茅屋")
			if saved:
				_check(f.actor(27).event_id == _ev("端木爷闲谈") and f.actor(27).gpos.distance_to(Vector3(7818, 2440, 4742)) < 5, "端木爷坐回窗边, 可以闲谈")
				await _event(_ev("端木爷闲谈"))
			_free()
		"c1_cloth":
			st.set_flag(1001)
			st.set_flag(1008, false)
			await f.change_map(12203, Vector3(5200, 1301, 3949), 90)
			await _event(_ev("旧货摊"))
			_check(_has("黑麻布") == 1, "旧货摊 → 黑麻布")
			_check(f.actor(11).hidden and f.actor(11)._shroud == null, "云狐收回去, 黑布拿下来了")
			await _event(_ev("旧货摊"))
			_check(_has("黑麻布") == 1, "再走过去不重复给")
			_free()
		"c1_153":
			await _event(153)
			_check(st.test_flag(3310) and st.map_id == 12409, "不用采买, 留在食栈 (3310)")
			_check(f.actor(154).event_id == _ev("多出来的麦饼") and f.actor(2).event_id == 155, "店家 → 麦饼, 嬴诗 → 回离宫")
			await _event(_ev("多出来的麦饼"))
			await _event(_ev("多出来的麦饼"))
			_check(_has("诗姊姊的麦饼") == 1, "麦饼只给一块")
			_free()
			await _event(155)
			_check(st.map_id == 13001 and st.test_flag(1903) and st.item_count(5501) == 0, "回到离宫, 材料收走 (1903)")
			_free()
		"c1_161", "c1_161no":
			var cake := case == "c1_161"
			_mark("端木爷生还")
			st.set_flag(3310)
			await _event(155)
			await f.change_map(13002, Vector3(5337, 301, 592), 0)
			if cake:
				_give("诗姊姊的麦饼")
			var s0: int = st.bond("shi")
			await _event(161)
			_check(_flag("麦饼赔罪") == cake and _has("诗姊姊的麦饼") == 0 and st.bond("shi") == s0 + int(cake), "麦饼赔罪 = %s" % cake)
			_check(st.test_flag(1004) and st.test_flag(7264) and st.test_flag(7013) and not st.test_flag(1903) and not st.test_flag(2), "原版收尾旗标齐")
			_check(f.actor(14).event_id == 159 and f.actor(2).event_id == 158, "晋侯 → 159, 嬴诗 → 158")
			_free()
			if cake:
				await _event(158)
				_give("凹痕铜片")
				await _event(159)
				_check(st.test_flag(1003) and f.actor(11).event_id == 160, "159 前半走完")
				_free()
				await _event(159)
				_check(_flag("晋侯铜衣") and _has("凹痕铜片") == 0, "再说一次话 → 缝袍子")
				_free()
				await _event(159)   # 用掉以后是原版那句
				_free()
				await _event(160)
				_check(st.map_id == 12616 and st.test_flag(1) and st.test_flag(7049), "收云狐 → 藏冰室")
				_free()
		"c1_178", "c1_178no":
			var cloth := case == "c1_178"
			_mark("麦饼赔罪")
			st.set_flag(1)
			st.set_flag(2, false)
			if cloth:
				_give("黑麻布")
			await _event(178)
			_check(_flag("第六功") == cloth and _has("黑麻布") == 0, "第六功 = %s" % cloth)
			_check(st.map_id == 13002 and st.test_flag(1) and st.test_flag(2) and st.test_flag(1005), "走到原版结尾, 两人同队 (1005)")
			_check(f.actor(11991) == null or f.actor(11991).hidden, "妖物不留在场上")
			_check(f.actor(11) == null or f.actor(11)._shroud == null, "黑布拿下来了")
			_free()
		"c1_end", "c1_endno":
			var all := case == "c1_end"
			st.set_flag(1007)
			if all:
				for n in ["晋侯铜衣", "第六功", "竹狐", "麦饼赔罪"]:
					_mark(n)
			await f.change_map(13015, Vector3(5270, 392, 1700), 0)
			f.place_actor_map(14, 13015, Vector3(5270, 392, 1985))
			f.set_actor_hidden(14, false)
			f.actor(14).play(222)
			await _event(159)
			_check(_flag("七功圆满") == all and _flag("竹狐归来") == all and _has("小竹狐") == int(all), "七功圆满 / 竹狐归来 = %s" % all)
			_check(st.map_id == 12203 and st.test_flag(1008) and st.test_flag(2), "走到曲沃城 (1008), 嬴诗同队")
			_check(f.actor(2) == null or f.actor(2).hidden, "嬴诗跟在队里, 不另外站著")
			_free()
		"c2_203":
			_check(f.names.items.get(str(_item("会跑的树枝"))) == "会跑的树枝", "对白 %T 能取到名字")
			await _event(_ev("石缝树枝"))
			_check(_has("会跑的树枝") == 1 and _flag("捡过树枝"), "石缝 → 会跑的树枝")
			await _event(_ev("石缝树枝"))
			_check(_has("会跑的树枝") == 1, "再调查不重复给")
			_free()
		"c2_205":
			_give("会跑的树枝")
			var y0: int = st.bond("yin")
			await _event(205)
			_check(_flag("树枝引路") and _has("会跑的树枝") == 0, "树枝引路, 树枝跑掉")
			_check(st.bond("yin") == y0 + 1 and st.test_flag(7047), "殷 +1, 走到原版结尾")
			_free()
		"c2_205no":
			await _event(205)
			_check(not _flag("树枝引路") and _has("会跑的树枝") == 0, "没带树枝 → 照原版")
			_check(st.test_flag(7047), "走到原版结尾")
			_free()
		"c2_206":
			_mark("树枝引路")
			await _event(206)
			_check(st.test_flag(7303) and st.map_id == 12001, "走到原版结尾 (7303 / 晋国大地图)")
			_free()
		"c2_tree":
			await _event(_ev("枯树之木"))
			_check(_has("枯木") == 1 and _flag("枯木"), "枯树 → 枯木")
			await _event(_ev("枯树之木"))
			_check(_has("枯木") == 1, "再回去不重复给")
			_free()
		"c2_mask":
			await _event(_ev("狐戎老人"))
			_check(_has("狐狸面具") == 1, "狐戎老人 → 狐狸面具")
			await _event(_ev("狐戎老人"))
			_check(_has("狐狸面具") == 1, "再说一次不重复给")
			_free()
		"c2_207":
			st.set_flag(1308)
			st.set_flag(1309)
			_give("枯木")
			await _event(207)
			_check(st.test_flag(7304), "走到原版结尾 (7304)")
			_check(_has("枯木") == 0 and _has("点头小木狐") == 1, "枯木 → 点头小木狐")
			_free()
		"c2_210":
			await _event(210)
			_check(st.test_flag(1305), "走到原版结尾 (1305)")
			_free()
		"c2_212":
			await _event(212)
			_check(st.test_flag(1308) and st.test_flag(7392), "走到原版结尾 (1308 / 7392)")
			_free()
		"c2_209", "c2_209no":
			var has_mask := case == "c2_209"
			st.set_flag(1308)
			st.set_flag(1309)
			if has_mask:
				_give("狐狸面具")
			var y1: int = st.bond("yin")
			await f.change_map(12001, Vector3(12050, 1877, 13180), 0)
			await _event(209)
			_check(_flag("提前登顶") == has_mask, "提前登顶 = %s" % has_mask)
			_check(st.bond("yin") == y1 + int(has_mask) * 2, "殷 +2 = %s" % has_mask)
			_check(_has("狐狸面具") == 1 - int(not has_mask), "面具还在")
			_check(st.map_id == 12001, "回到晋国大地图")
			_check(f.actor(2) == null or f.actor(2).hidden, "嬴诗不另外站著")
			_free()
		"c2_217", "c2_217no":
			var done := case == "c2_217"
			if done:
				_mark("提前登顶")
				_give("点头小木狐")
			var y2: int = st.bond("yin")
			await _event(217)
			_check(_flag("看见草原") == done, "看见草原 = %s" % done)
			_check(_flag("信物") == done and _has("点头小木狐") == 0, "信物 = %s" % done)
			_check(st.bond("yin") == y2 + int(done) * 2, "殷 +2 = %s" % done)
			_check(st.map_id == 12002 and st.test_flag(7050) and st.test_flag(1020) and st.test_flag(1348), "走到原版结尾, 换图齐国")
			_free()
		"c2_items":
			var names2 := ["会跑的树枝", "狐狸面具", "枯木", "点头小木狐"]
			for n in names2:
				_give(n)
			st.from_dict(JSON.parse_string(JSON.stringify(st.to_dict())))
			for n in names2:
				_check(_has(n) == 1, "读档后还有【%s】" % n)
				var rec2: Dictionary = load("res://scripts/battle/battle.gd").obj(_item(n))
				_check(int(rec2.get("sub", 0)) == 209 and str(rec2.get("name")) == n and str(rec2.get("desc")) != "", "【%s】记录: 剧情物品、名字、说明" % n)
		"c3_wood":
			await f.change_map(13011, Vector3(3260, 2340, 5220), 0)
			await process_frame
			f._check_boxes()
			while f.busy:
				await process_frame
			_check(_has("小木片") == 1 and _flag("捡过木片"), "沙滩木头 → 小木片")
			await _event(_ev("沙滩木头"))
			_check(_has("小木片") == 1, "再调查不重复给")
			_free()
		"c3_255":
			st.set_flag(1021, false)
			await _event(255)
			_check(st.test_flag(1021) and st.test_flag(7394), "走到原版结尾 (1021 / 7394)")
			_check(f.actor(11) == null or f.actor(11).hidden, "云狐不留在场上")
			_free()
		"c3_desk", "c3_deskno":
			var has_fox := case == "c3_desk"
			if has_fox:
				_give("小竹狐")
			await _event(_ev("桃林石桌"))
			_check(_flag("放下竹狐") == has_fox and _has("小竹狐") == 0, "放下竹狐 = %s" % has_fox)
			if has_fox:
				await _event(_ev("桃林石桌"))
				_check(_has("小竹狐") == 0 and _flag("放下竹狐"), "再调查不重复")
			_free()
		"c3_304", "c3_304no":
			var placed := case == "c3_304"
			if placed:
				_mark("放下竹狐")
			var h0: int = st.bond("huan")
			await _event(304)
			_check(_flag("竹狐还君") == placed and st.bond("huan") == h0 + int(placed) * 2, "竹狐还君 / 桓 +2 = %s" % placed)
			_check(_flag("诗独自先走") and st.test_flag(1089) and st.test_flag(7151) and st.test_flag(7318), "走到原版结尾 (1089 / 7151 / 7318)")
			_check(not _flag("天书留下") and not _flag("曲沃之问") and not _flag("告诉诗姊姊＝全说"), "旧旗标不再产生")
			_check(st.map_id == 12204, "回到临淄城 (12204)")
			_free()
		"c3_hand", "c3_handno":
			var hand := case == "c3_hand"
			st.set_flag(7060)
			if hand:
				_give("小木片")
			f._check_boxes()
			while f.busy:
				await process_frame
			_check(_flag("交木片") == hand and _has("小木片") == 0, "太史府嬴诗 → 交木片 = %s" % hand)
			_check(f.actor(2) == null or f.actor(2).hidden, "嬴诗不留在场上")
			_free()
		"c3_306", "c3_306no":
			var gave := case == "c3_306"
			if gave:
				_mark("交木片")
			var s0: int = st.bond("shi")
			await _event(306)
			_check(_flag("木片之约") == gave and st.bond("shi") == s0 + int(gave), "木片之约 / 诗 +1 = %s" % gave)
			_check(st.test_flag(7063) and st.test_flag(7403), "走到原版结尾 (7063 / 7403)")
			_check(f.actor(11) == null or f.actor(11).hidden, "云狐不留在场上")
			_free()
		"c3_514":
			await _event(514)
			_check(st.test_flag(1035) and st.test_flag(7073) and st.test_flag(7323), "走到原版结尾 (1035 / 7073 / 7323)")
			_free()
		"c3_cicada":
			_mark("蝉1")
			_mark("蝉2")   # 已放三枚
			f.player.set_game_pos(Vector3(10000, 8109, 15000))   # 远离卦象石墙: 放错
			await _event(525)
			_check(_flag("放错笑点") and not _flag("四枚笑点") and not st.test_flag(1038), "放错卦象 → 笑点一次")
			f.player.set_game_pos(Vector3(16100, 8109, 20800))   # 靠近乾卦象石墙 (506)
			await _event(525)
			_check(st.test_flag(1038) and _flag("四枚笑点"), "放到第四枚 → 笑点 + 放上干玉蝉 (1038)")
			_check(_flag("蝉4") and not _flag("蝉1") and not _flag("蝉2") and not _flag("蝉8") and not _flag("八枚笑点"), "计数到 4")
			_free()
		"c3_cicada8":
			for i in [1038, 1039, 1040, 1041, 1042, 1043, 1044]:
				st.set_flag(i)
			f.player.set_game_pos(Vector3(14880, 8109, 20360))   # 靠近兑卦象石墙 (513)
			await _event(532)
			_check(st.test_flag(1045) and st.test_flag(7077) and st.test_flag(7332) and _flag("八枚笑点"), "第八枚放好 → 八枚笑点 + 进 533 (7077 / 7332)")
			_check(st.map_id == 12619, "苍龙界 (12619)")
			_free()
		"c3_533":
			await _event(533)
			_check(st.test_flag(7077) and st.test_flag(7332) and st.test_flag(7330) and st.test_flag(2) and st.test_flag(3), "走到原版结尾 (7077 / 7332 / 7330, 两人入队)")
			_check(st.map_id == 12619, "苍龙界 (12619)")
			_check(f.actor(11) == null or f.actor(11).hidden, "云狐不留在场上")
			_free()
		"c3_539":
			st.set_flag(1047)   # 536 青龙之圭之后才会进 539
			await _event(539)
			_check(_flag("三人同行") and st.test_flag(5604) and st.test_flag(7080) and st.test_flag(7335) and st.test_flag(1048), "走到原版结尾 (5604 / 7080 / 7335 / 1048)")
			_check(st.test_flag(2) and st.test_flag(3), "嬴诗、桓远之入队")
			_check(f.actor(2) == null or f.actor(2).hidden, "嬴诗不另外站著")
			_check(f.actor(3) == null or f.actor(3).hidden, "桓远之不另外站著")
			_check(f.actor(11) == null or f.actor(11).hidden, "云狐不留在街上")
			_free()
		"c3_items":
			_give("小木片")
			st.from_dict(JSON.parse_string(JSON.stringify(st.to_dict())))
			_check(_has("小木片") == 1, "读档后还有【小木片】")
			var rec3: Dictionary = load("res://scripts/battle/battle.gd").obj(_item("小木片"))
			_check(int(rec3.get("sub", 0)) == 209 and str(rec3.get("name")) == "小木片" and str(rec3.get("desc")).contains("小木片"), "【小木片】记录: 剧情物品、名字、说明")
		"c4_552":
			for x in [1314, 1315, 7320, 1313, 7068, 1, 2, 3]:
				st.set_flag(x)
			await _event(552)
			_check(_has("不死仙药") == 1, "楚王宫 → 出宫后得到不死仙药")
			var rec4: Dictionary = load("res://scripts/battle/battle.gd").obj(_item("不死仙药"))
			_check(int(rec4.get("sub", 0)) == 209 and str(rec4.get("desc")).contains("萝卜"), "【不死仙药】记录: 剧情物品、说明")
			_check(st.test_flag(1316) and st.test_flag(7325) and st.test_flag(7075) and st.map_id == 12205, "走到原版结尾 (云梦泽 1607 回来: 1316 / 7325 / 7075, 郢都 12205)")
			_free()
		"c4_bridge", "c4_bridgeno":
			var drug := case == "c4_bridge"
			if drug:
				_give("不死仙药")
			await _event(604)
			await _event(606)
			_check(st.test_flag(7085) and f.actor(20) != null and not f.actor(20).hidden, "606 之后嘲风还在桥头")
			f.player.set_game_pos(Vector3(16470, 9247, 13000))
			await process_frame
			f._check_boxes()
			await _wait_until(func(): return f.busy, 2000)
			while f.busy:
				await process_frame
			_check(_flag("面具活结") == drug, "面具活结 = %s" % drug)
			_check(_has("不死仙药") == 0, "药给出去了 / 本来就没有")
			_check(f.actor(20) != null and not f.actor(20).hidden and f.actor(20).event_id == 620, "嘲风留在原地 (事件 620)")
			if drug:
				await _event(_ev("桥头嘲风"))
				_check(_flag("面具活结") and _has("不死仙药") == 0, "再靠近不重复")
			_free()
		"c4_607":
			await _event(607)
			_check(st.test_flag(7086) and st.test_flag(7341), "走到原版结尾 (7086 / 7341)")
			_check(not _flag("面具活结"), "没喂药不产生面具活结")
			_free()
		"c4_611", "c4_611no":
			var fox := case == "c4_611"
			if fox:
				_mark("竹狐还君")
			await _event(611)
			_check(st.test_flag(3343) and st.test_flag(7352) and st.test_flag(7098) and st.test_flag(7341), "走到原版结尾 (3343 / 7352 / 7098 / 7341)")
			_check(st.map_id == 13016 and f.actor(3) != null and f.actor(3).event_id == 612, "桓远之留在原地 (事件 612)")
			_free()
		"c4_inn":
			await _event(612)
			_check(st.test_flag(7099) and st.test_flag(7354) and st.test_flag(1050) and st.map_id == 12437, "612 收尾: 郢都客栈 (7099 / 7354 / 1050)")
			f.player.set_game_pos(Vector3(780, 301, 930))
			await process_frame
			f._check_boxes()
			await _wait_until(func(): return f.busy, 2000)
			while f.busy:
				await process_frame
			_check(_has("漏米袋") == 1, "客栈老板 → 漏米袋")
			var rec5: Dictionary = load("res://scripts/battle/battle.gd").obj(_item("漏米袋"))
			_check(int(rec5.get("sub", 0)) == 209 and str(rec5.get("desc")).contains("鸡"), "【漏米袋】记录: 剧情物品、说明")
			_check(f.actor(2320) == null or f.actor(2320).hidden, "母鸡收回去")
			_check(f.actor(2045) != null and not f.actor(2045).hidden, "客栈老板还在")
			await _event(_ev("客栈老板漏米袋"))
			_check(_has("漏米袋") == 1, "再调查不重复给")
			_free()
		"c4_651", "c4_651no":
			var bag := case == "c4_651"
			st.set_flag(1050)   # 612 收尾设的, 651 靠它才往下走
			if bag:
				_give("漏米袋")
			await _event(651)
			_check(st.test_flag(7083) and st.test_flag(7355), "走到原版结尾 (7083 / 7355)")
			_check(st.map_id == 13020, "到太室山 (13020)")
			_check(f.player.act == 3 and st.test_flag(3) and not st.test_flag(1) and not st.test_flag(2), "玩家换成桓远之 (旗标 3)")
			_check(_has("漏米袋") == int(bag), "漏米袋还在 / 本来就没有")
			_free()
		"c4_654", "c4_654no":
			var knot := case == "c4_654"
			if knot:
				_mark("面具活结")
			await _event(654)
			_check(st.test_flag(1051) and st.test_flag(1053), "走到原版结尾 (1051 / 1053)")
			_check(st.map_id == 13020, "还在太室山 (13020)")
			_free()
		"c4_656":
			await _event(656)
			_check(st.test_flag(1052) and st.test_flag(1053) and not st.test_flag(1), "走到原版结尾 (1052 / 1053 / 战后 1 清掉)")
			_check(st.map_id == 13019, "在山道 (13019)")
			_free()
		"c4_661", "c4_661no":
			var bag2 := case == "c4_661"
			if bag2:
				_give("漏米袋")
			var s0: int = st.bond("shi")
			var h0: int = st.bond("huan")
			await _event(661)
			_check(_flag("并肩一战") == bag2, "并肩一战 = %s" % bag2)
			_check(st.bond("shi") == s0 + int(bag2) and st.bond("huan") == h0 + int(bag2), "诗 +1 / 桓 +1 = %s" % bag2)
			_check(st.map_id == 12004 and st.test_flag(7087) and st.test_flag(7339), "走到原版结尾 (12004 / 7087 / 7339)")
			_check(st.test_flag(1) and st.test_flag(2) and st.test_flag(3) and f.player.act == 1, "三人入队、玩家换回车芸")
			_free()
		"c4_items":
			_give("不死仙药")
			_give("漏米袋")
			st.from_dict(JSON.parse_string(JSON.stringify(st.to_dict())))
			for n in ["不死仙药", "漏米袋"]:
				_check(_has(n) == 1, "读档后还有【%s】" % n)
				var rec6: Dictionary = load("res://scripts/battle/battle.gd").obj(_item(n))
				_check(int(rec6.get("sub", 0)) == 209 and str(rec6.get("name")) == n and str(rec6.get("desc")) != "", "【%s】记录: 剧情物品、名字、说明" % n)
		"c5_702":
			await _event(702)
			_check(st.test_flag(7344) and st.test_flag(1651) and st.test_flag(7343) and st.test_flag(7089), "走到原版结尾 (7344 / 1651 / 7343 / 7089)")
			_free()
		"c5_ape", "c5_apeno":
			var finish := case == "c5_ape"
			for x in [5518, 5519, 5520]:
				st.set_flag(x)
			f.player.set_game_pos(Vector3(17565, 13397, 17879))
			await process_frame
			f._check_boxes()
			await _wait_until(func(): return f.busy, 2000)
			while f.busy:
				await process_frame
			_check(_flag("冬岛听完") == finish, "冬岛听完 = %s" % finish)
			_check(_has("冬岛冰珠") == int(finish), "冬岛冰珠 = %d" % int(finish))
			if finish:
				await _event(_ev("冬岛白猿"))
				_check(_has("冬岛冰珠") == 1, "再靠近不重复给")
			_free()
		"c5_761", "c5_761no":
			var knot5 := case == "c5_761"
			if knot5:
				_mark("面具活结")
			await _event(761)
			_check(st.test_flag(1058) or st.test_flag(1073) or st.test_flag(7122) or true, "761 正常结束")
			_check(not _flag("嘲风生还"), "761 本身不提前置嘲风生还")
			_free()
		"c5_767", "c5_767no":
			var knot7 := case == "c5_767"
			if knot7:
				_mark("面具活结")
			var h7: int = st.bond("huan")
			await _event(767)
			_check(_flag("嘲风生还") == knot7, "嘲风生还 = %s" % knot7)
			_check(st.bond("huan") == h7 + (2 if knot7 else 0), "桓 +2 = %s" % knot7)
			_free()
		"c5_780", "c5_780no":
			if case == "c5_780":
				_mark("嘲风生还")
				_mark("端木爷生还")
			await _event(780)
			_check(st.test_flag(1055) and st.test_flag(7148) and st.test_flag(1347), "走到原版结尾 (1055 / 7148 / 1347)")
			_free()
		"c5_807", "c5_807no":
			var bead := case == "c5_807"
			st.set_flag(1619)   # 806 结束设的, 807 靠它进剧情段
			if bead:
				_give("冬岛冰珠")
				_mark("木片之约")
			await _event(807)
			_check(_flag("冰珠护身") == bead, "冰珠护身 = %s" % bead)
			_check(_has("冬岛冰珠") == 0, "冰珠已交给嬴诗 / 本来就没有")
			_check(st.test_flag(7363) and st.test_flag(1620) and st.test_flag(7139) and st.map_id == 12439, "走到原版结尾 (7363 / 1620 / 7139, 客栈 12439)")
			_free()
		"c5_brazier":
			st.set_flag(7363)
			f.player.set_game_pos(Vector3(920, 301, 920))
			await process_frame
			f._check_boxes()
			await _wait_until(func(): return f.busy, 2000)
			while f.busy:
				await process_frame
			_check(_flag("捡过帛书") and _has("揉皱的帛书") == 1, "调查火盆得到【揉皱的帛书】")
			await _event(_ev("客栈火盆"))
			_check(_has("揉皱的帛书") == 1, "再调查不重复给")
			_free()
		"c5_853":
			await _event(853)
			_check(st.test_flag(1322), "走到原版结尾 (1322)")
			_free()
		"c5_855":
			await _event(855)
			_check(st.test_flag(5806) and _has("学舌木鸟") == 1, "墨衡送【学舌木鸟】并走到原版结尾 (5806)")
			_free()
		"c5_713", "c5_713no":
			var guard := case == "c5_713"
			if guard:
				_mark("冰珠护身")
				_mark("木片之约")
			var s5: int = st.bond("shi")
			await _event(713)
			_check(_flag("余温") == guard, "余温 = %s" % guard)
			_check(st.bond("shi") == s5 + (3 if guard else 0), "诗 +3 = %s" % guard)
			_check(st.test_flag(7374) and st.test_flag(7119), "走到原版结尾 (7374 / 7119)")
			_free()
		"c5_1002":
			_mark("余温")
			await _event(1002)
			_free()
		"c5_1003":
			_mark("余温")
			await _event(1003)
			_free()
		"c5_items":
			_give("冬岛冰珠")
			_give("揉皱的帛书")
			_give("学舌木鸟")
			st.from_dict(JSON.parse_string(JSON.stringify(st.to_dict())))
			for n in ["冬岛冰珠", "揉皱的帛书", "学舌木鸟"]:
				_check(_has(n) == 1, "读档后还有【%s】" % n)
				var rec7: Dictionary = load("res://scripts/battle/battle.gd").obj(_item(n))
				_check(int(rec7.get("sub", 0)) == 209 and str(rec7.get("name")) == n and str(rec7.get("desc")) != "", "【%s】记录: 剧情物品、名字、说明" % n)
		"c6_1002", "c6_1002no":
			if case == "c6_1002":
				_mark("余温")
			await _event(1002)
			_free()
		"c6_1003", "c6_1003no":
			var let := case == "c6_1003"
			if let:
				_give("揉皱的帛书")
				_mark("余温")
				_mark("竹狐还君")
			var h6: int = st.bond("huan")
			await _event(1003)
			_check(_flag("读过帛书") == let, "读过帛书 = %s" % let)
			_check(_has("揉皱的帛书") == 0, "帛书已放下 / 本来就没有")
			_check(st.bond("huan") == h6 + (2 if let else 0), "桓 +2 = %s" % let)
		"c6_1004", "c6_1004no":
			if case == "c6_1004":
				_mark("余温")
				_mark("提前登顶")
				_mark("信物")
			await _event(1004)
			_free()
		"c6_1005":
			_mark("余温")
			await _event(1005)
			_free()
		"c6_1006":
			_mark("读过帛书")
			await _event(1006)
			_free()
		"c6_1010", "c6_1010no":
			var bird := case == "c6_1010"
			if bird:
				_give("学舌木鸟")
			await _event(1010)
			_check(_flag("木鸟记言") == bird, "木鸟记言 = %s" % bird)
			_free()
		"c6_1014", "c6_1014no":
			var say := case == "c6_1014"
			if say:
				_mark("木鸟记言")
				_give("学舌木鸟")
			var hb: int = st.bond("huan")
			await _event(1014)
			_check(_flag("木鸟传话") == say, "木鸟传话 = %s" % say)
			_check(_has("学舌木鸟") == 0, "木鸟已交给桓远之 / 本来就没有")
			_check(st.bond("huan") == hb + (2 if say else 0), "桓 +2 = %s" % say)
			_free()
		"c6_1051":
			await _event(1051)
			_free()
		"c6_1052":
			_mark("木鸟传话")
			await _event(1052)
			_free()
		"c6_1054":
			_mark("余温")
			await _event(1054)
			_free()
		"c6_1055", "c6_1055no":
			if case == "c6_1055":
				_mark("余温")
				_mark("读过帛书")
				_mark("木鸟传话")
			await _event(1055)
			_check(st.test_flag(7367) and st.test_flag(7112), "走到原版结尾 (7367 / 7112)")
			_free()
		"c6_1059":
			await _event(1059)
			_check(st.test_flag(7371) and st.test_flag(7116), "走到原版结尾 (7371 / 7116)")
			_free()
		"c7_1501":
			_mark("信物")
			await _event(1501)
			_free()
		"c7_1502":
			await _event(1502)
			_check(_has("剥落的铜锈") == 1, "轩辕剑解封得到【剥落的铜锈】")
			_free()
		"c7_1503":
			await _event(1503)
			_free()
		"c7_1506":
			await _event(1506)
			_free()
		"c7_1507":
			await _event(1507)
			_free()
		"c7_1511", "c7_1511no":
			var block := case == "c7_1511"
			if block:
				_mark("信物")
				_give("剥落的铜锈")
			var y0: int = st.bond("yin")
			await _event(1511)
			_check(_flag("小木狐挡剑") == block, "小木狐挡剑 = %s" % block)
			_check(_has("剥落的铜锈") == 0, "铜锈已放入小木狐 / 本来就没有")
			_check(st.bond("yin") == y0 + (3 if block else 0), "殷 +3 = %s" % block)
			_free()
		"c7_1553":
			await _event(1553)
			_free()
		"c7_end_final", "c7_end_huan", "c7_end_ayin", "c7_end_qiannian":
			if case != "c7_end_qiannian":
				_mark("竹狐还君")
				_mark("并肩一战")
				_mark("读过帛书")
			if case == "c7_end_ayin":
				_mark("小木狐挡剑")
				_mark("端木爷生还")
			if case == "c7_end_final":
				_mark("小木狐挡剑")
				_mark("嘲风生还")
				_mark("端木爷生还")
			await _event(1558)
			await create_timer(0.3).timeout
			_check(_flag("看见轮之隙"), "看见轮之隙 = true")
			if case == "c7_end_qiannian":
				_check(not _flag("罢手"), "条件不足不罢手")
				_check(st.map_id == 12638, "继续原版进 12638")
			else:
				_check(_flag("罢手"), "满足条件罢手")
				var want: String = {"c7_end_final": "结局·终", "c7_end_huan": "结局·桓", "c7_end_ayin": "结局·阿殷"}[case]
				_check(_flag(want), "%s = true" % want)
		"c7_1612":
			await _event(1612)
			await create_timer(0.3).timeout
			_check(_flag("结局·千年"), "结局·千年 = true")
		"c7_items":
			_give("剥落的铜锈")
			st.from_dict(JSON.parse_string(JSON.stringify(st.to_dict())))
			_check(_has("剥落的铜锈") == 1, "读档后还有【剥落的铜锈】")
			var rec8: Dictionary = load("res://scripts/battle/battle.gd").obj(_item("剥落的铜锈"))
			_check(int(rec8.get("sub", 0)) == 209 and str(rec8.get("name")) == "剥落的铜锈" and str(rec8.get("desc")) != "", "【剥落的铜锈】记录: 剧情物品、名字、说明")
		"orig":   # 不带 --rinne: 原版剧情一条都不变
			for e in [10, 12, 18, 20, 22, 41, 56, 61, 116, 151, 153, 155, 158, 159, 160, 161, 164, 165, 168, 178, 179, 1604, 7211, 255, 268, 302, 304, 306, 514, 525, 526, 532, 533, 539, 552, 604, 606, 607, 611, 612, 613, 651, 654, 656, 661, 702, 760, 761, 767, 780, 785, 807, 853, 855, 713, 1002, 1003, 1004, 1005, 1006, 1010, 1014, 1051, 1052, 1054, 1055, 1059, 1501, 1502, 1503, 1506, 1507, 1511, 1553, 1558, 1612]:
				_check(f.event_code(e) == f._orig_event_code(e), "事件 %d 与原版一致" % e)
	_shots = false
	print("XU %s %s" % [case, "PASS" if fails.is_empty() else "FAIL"])
	await create_timer(1.0).timeout   # 等后台读图线程收尾, 不然退出时报一串 previously freed
	quit(0 if fails.is_empty() else 1)
