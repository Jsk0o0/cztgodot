class_name E33CustomSkills
extends RefCounted
## 灵动战斗 · 原创技能注册表与 3D 演出编排器
## 所有自定义技能仅在 Game.battle_e33() 开启时注入菜单与执行, 原版战斗零影响。
## ID 约定: 90000+ 为灵动战斗原创技能 (避开原版 0–7516 与 Mod SKILL_BASE 30000000+)

const E33Vfx := preload("res://scripts/battle/e33_vfx.gd")
const BattleE33React := preload("res://scripts/battle/battle_e33_react.gd")

const SKILLS := {
	90001: {
		"id": 90001,
		"member": 2,
		"name": "轩辕十方剑阵",
		"desc": "凝聚九把轩辕古剑，三拍鸣剑后巨剑天降重创敌全体。",
		"note": "原创奥义 · 三拍QTE",
		"kind": 3,
		"sub": 201,
		"side": 2,
		"scope": 1,
		"target_class": 0,
		"power": 3400,
		"cost": {"hp": 0, "mp": 0, "sp": 45, "juji": 0},
		"elem": [0, 0, 0, 0, 0, 0, 0],
		"atk_id": 90001,
		"cg": "e33_xuanyuan_cg.ogv",
		"_custom_e33": true,
	},
	90002: {
		"id": 90002,
		"member": 1,
		"name": "炎狐御龙破",
		"desc": "云狐引动烈焰火狐与水墨金龙双灵焚天，重创敌全体。",
		"note": "原创奥义 · 加法特效",
		"kind": 3,
		"sub": 201,
		"side": 2,
		"scope": 1,
		"target_class": 0,
		"power": 3300,
		"cost": {"hp": 0, "mp": 0, "sp": 42, "juji": 0},
		"elem": [0, 30, 0, 0, 0, 0, 0],
		"atk_id": 90002,
		"vfx_ogv": "e33_dragonfox_vfx.ogv",
		"_custom_e33": true,
	},
	90003: {
		"id": 90003,
		"member": 1,
		"name": "狐影穿云破",
		"desc": "车芸与云狐心意相通并肩冲锋，穿云连斩后凌空合击重创敌全体。",
		"note": "人狐合击 · 二拍QTE",
		"kind": 3,
		"sub": 201,
		"side": 2,
		"scope": 1,
		"target_class": 0,
		"power": 3500,
		"cost": {"hp": 0, "mp": 0, "sp": 45, "juji": 0},
		"elem": [0, 0, 0, 0, 0, 0, 0],
		"atk_id": 90003,
		"cg": "e33_cheyun_yunhu_cg.ogv",
		"_custom_e33": true,
	},
}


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
		# 进场 0.16s 金色闪光淡出, 衔接 3D QTE → CG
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


## 灵动原创技能统一执行入口
static func execute(bt: Node, u: BattleUnit, rec: Dictionary, ts: Array) -> void:
	match int(rec.get("id", 0)):
		90001:
			await _run_xuanyuan_ten_directions(bt, u, rec, ts)
		90002:
			await _run_flame_fox_dragon(bt, u, rec, ts)
		90003:
			await _run_cheyun_yunhu_pierce(bt, u, rec, ts)


## 示范原创 3D 奥义: 嬴诗 ·「轩辕十方剑阵」
static func _run_xuanyuan_ten_directions(bt: Node, u: BattleUnit, rec: Dictionary, _ts: Array) -> void:
	var er = bt._e33_r()
	if er == null or u == null or u.actor == null:
		return
	var world: Node = bt.world_node()
	var gold: Color = er.GOLD_BRIGHT
	var gold_edge := Color(0.98, 0.66, 0.18, 1.0)
	var crimson := Color(1.0, 0.36, 0.22, 1.0)

	var vfx_seals: Array = []
	var swords: Array = []
	var great_sword: Node3D = null
	var orig_home := u.home

	bt.hud_panel = false
	er.set_letterbox(true)
	bt._end_turn_cam()
	bt.tint_to({"from": [255, 255, 255], "to": [40, 36, 58], "speed": 18})

	# ========== 阶段 0: 剑阵降临 (~0.65s) ==========
	var foes0: Array = bt.alive(false)
	var ec_g := _enemies_center(bt, foes0)
	var caster_w: Vector3 = bt.to_world(orig_home)
	var ec_w: Vector3 = bt.to_world(Vector3(ec_g.x, orig_home.y, ec_g.z))

	var seal_caster := E33Vfx.spawn_bagua_seal(world, caster_w, 2.35, gold)
	var seal_foe := E33Vfx.spawn_bagua_seal(world, ec_w, 2.85, gold_edge)
	vfx_seals.append(seal_caster)
	vfx_seals.append(seal_foe)

	u.actor.set_game_pos(orig_home, false)
	u.actor.set_facing(180.0)
	_play_pose(u, 57)

	Game.play_sound(527)
	er.trigger_speedlines(gold, 0.78, 1.35)
	er.trigger_flash(Color(1.0, 0.88, 0.48, 0.22), 0.18)
	er.spawn_slash(Vector2(400.0, 260.0), -0.22, 700.0, gold, 0.38, 18.0)
	er.spawn_sparks(Vector2(400.0, 260.0), gold, 36, 560.0)
	er.spawn_cutin([2], "轩 辕 十 方 剑 阵", "剑意凌霄 · 九剑齐鸣 · 破阵十方", gold, 1.15)
	_group_cam(bt, orig_home + Vector3(0.0, 152.0, -25.0), 192.0, -3.5, 760.0, 11.0, -2.2, true)

	await bt.get_tree().create_timer(0.55).timeout

	# ========== 阶段 1: 九剑悬空 + 三拍节奏 QTE 蓄剑 ==========
	var sword_slots: Array = [
		# 上排 5 剑 (扇形剑冠, 完整展现原版轩辕剑全貌不被顶边切掉)
		Vector3(-170.0, 212.0, -76.0),
		Vector3(-92.0, 248.0, -84.0),
		Vector3(0.0, 265.0, -88.0),
		Vector3(92.0, 248.0, -84.0),
		Vector3(170.0, 212.0, -76.0),
		# 下排 4 剑 (翼展斜护, 避开人物脸部)
		Vector3(-196.0, 142.0, -62.0),
		Vector3(-118.0, 172.0, -68.0),
		Vector3(118.0, 172.0, -68.0),
		Vector3(196.0, 142.0, -62.0),
	]
	var sword_base_w: Array = []
	for si in sword_slots.size():
		var off: Vector3 = sword_slots[si]
		var sw := E33Vfx.build_spirit_sword(Color(1.0, 0.97, 0.80, 1.0), gold_edge, 1.05)
		var sw_w: Vector3 = bt.to_world(orig_home + off)
		sw.position = sw_w
		sw.set_lit(0.35)
		world.add_child(sw)
		# 阶段 1: 剑尖冲天呈放射状「万剑归宗」剑扇 (正面视角完整展现原版轩辕剑纹饰与剑格!)
		var fan_target := sw_w + Vector3(off.x * 0.0085, 3.2, 0.25)
		E33Vfx.orient_toward(sw, fan_target)
		E33Vfx.spawn_sparks_3d(world, sw_w, gold, 14, 3.8, 0.55)
		swords.append(sw)
		sword_base_w.append(sw_w)

	var glyphs := ["凝", "鸣", "破"]
	var yaws := [196.0, 180.0, 164.0]
	var dists := [835.0, 795.0, 755.0]
	var perf_cnt := 0
	er._in_melee_combo = true
	for bi in 3:
		if bt.result != "":
			break
		_group_cam(bt, orig_home + Vector3(0.0, 182.0, -30.0), yaws[bi], -2.0 + float(bi) * 0.5, dists[bi], 10.7 + float(bi) * 0.15, -2.0 if bi % 2 == 0 else 1.8, false)
		await bt.get_tree().create_timer(0.14).timeout
		var gr: String = await er.run_synergy_beat(u, "轩辕十方剑阵", glyphs[bi], bi, 3, false)
		if gr == "perfect":
			perf_cnt += 1
		# 每拍点亮 3 把轩辕古剑 + 升级地面 3D 八卦剑阵
		var lit_from := bi * 3
		var lit_to := mini(swords.size(), lit_from + 3)
		for k in range(lit_from, lit_to):
			var swk: Node3D = swords[k]
			if is_instance_valid(swk):
				swk.set_lit(1.0)
				E33Vfx.spawn_sparks_3d(world, swk.global_position, gold if bi < 2 else crimson, 22, 5.2, 0.62)
		if is_instance_valid(seal_caster):
			seal_caster.set_charge(float(bi + 1))
		if is_instance_valid(seal_foe):
			seal_foe.set_charge(float(bi + 1))
		er.zoom_punch(1.2, -2.0 if bi % 2 == 0 else 2.0)
	er._in_melee_combo = false

	var all_perf := perf_cnt == 3
	var total_mult := 1.0 + float(perf_cnt) * 0.28

	# ========== 阶段 1.5: MiniMax H3 3 秒电影级奥义 CG (QTE 全点亮 → 金闪无缝切入 → 万剑齐发接回 3D) ==========
	if bt.result == "" and rec.has("cg"):
		er.trigger_flash(Color(1.0, 0.88, 0.48, 0.65), 0.16)
		await _play_skill_cg(bt, er, str(rec.get("cg", "")))

	# ========== 阶段 2: 万剑齐发 · 逐剑贯地 ==========
	if bt.result == "":
		_play_pose(u, 64)
		bt._e33_synergy_barrage_cam()
		bt._message("轩辕十方剑阵")
		er.trigger_speedlines(gold, 0.90, 1.38)
		er.spawn_slash(Vector2(400.0, 290.0), -0.32, 740.0, gold, 0.42, 20.0)

		var rng := RandomNumberGenerator.new()
		rng.randomize()
		var live_foes: Array = bt.alive(false)
		var fly_tasks := [0]
		for si in swords.size():
			if bt.result != "":
				break
			var foes_now: Array = bt.alive(false)
			if foes_now.is_empty():
				break
			var target: BattleUnit = foes_now[si % foes_now.size()]
			var sw: Node3D = swords[si]
			if not is_instance_valid(sw):
				continue
			var land_off := Vector3(rng.randf_range(-0.65, 0.65), 0.12, rng.randf_range(-0.65, 0.65))
			var land_w: Vector3 = bt.to_world(target.home) + land_off
			fly_tasks[0] = int(fly_tasks[0]) + 1
			_launch_sword(bt, world, sw, land_w, target, si, total_mult, gold if si % 2 == 0 else crimson, fly_tasks)
			if si == 4:
				_play_pose(u, 63)
			await bt.get_tree().create_timer(0.085).timeout

		# 等待全部 9 把剑贯地插入
		var wf := 0
		while int(fly_tasks[0]) > 0 and wf < 150:
			await bt.get_tree().process_frame
			wf += 1

	# ========== 阶段 3: 轩辕巨剑天降 · 十方终爆 ==========
	if bt.result == "":
		var foes_fin: Array = bt.alive(false)
		if not foes_fin.is_empty():
			ec_g = _enemies_center(bt, foes_fin)
			ec_w = bt.to_world(Vector3(ec_g.x, orig_home.y, ec_g.z))
			# 敌阵低仰特写机位: 完整呈现巨型原版轩辕圣剑从天而降贯入敌阵八卦中心!
			_group_cam(bt, Vector3(ec_g.x, orig_home.y + 150.0, ec_g.z), 312.0, 9.5, 920.0, 10.7, -2.2, false)
			great_sword = E33Vfx.build_spirit_sword(Color(1.0, 0.99, 0.90, 1.0), gold, 2.7)
			great_sword.set_lit(0.90)
			great_sword.set_trail(true)
			var start_w := ec_w + Vector3(0.0, 9.2, -0.6)
			var end_w := ec_w + Vector3(0.0, 2.35, 0.0)
			great_sword.position = start_w
			world.add_child(great_sword)
			E33Vfx.orient_toward(great_sword, end_w)

			Game.play_sound(528, 0.85)
			var fall_dur := 0.34
			var ft := 0.0
			while ft < fall_dur and is_instance_valid(great_sword) and bt.result == "":
				await bt.get_tree().process_frame
				ft += bt.get_process_delta_time()
				var p := clampf(ft / fall_dur, 0.0, 1.0)
				var ease_p := p * p * p
				great_sword.position = start_w.lerp(end_w, ease_p)
			if is_instance_valid(great_sword):
				great_sword.position = end_w
				great_sword.set_trail(false)

			# 终爆震撼演出! (光柱快闪收束, 露出高达 5 米、纹饰清晰的原版轩辕圣剑傲立八卦中心!)
			er.hitstop(0.095, true)
			Game.play_sound(553, 1.08)
			er.trigger_flash(Color(1.0, 0.92, 0.58, 0.22), 0.18)
			er.trigger_speedlines(gold, 0.85, 1.45)
			er.zoom_punch(1.8, -3.0)
			E33Vfx.spawn_impact_ring(world, ec_w, 5.2, gold, 0.78)
			E33Vfx.spawn_impact_ring(world, ec_w, 3.8, crimson, 0.56)
			E33Vfx.spawn_light_pillar(world, ec_w, 0.52, 11.5, gold, 0.36)
			E33Vfx.spawn_slash_arc(world, ec_w + Vector3(0.0, 1.1, 0.0), Vector3(18.0, 22.0, 24.0), 3.6, gold, 0.45)
			E33Vfx.spawn_slash_arc(world, ec_w + Vector3(0.0, 1.3, 0.0), Vector3(-22.0, -35.0, -28.0), 3.2, crimson, 0.40)
			E33Vfx.spawn_sparks_3d(world, ec_w + Vector3(0.0, 0.6, 0.0), gold, 96, 9.6, 0.96)

			# 正式伤害 + 破势结算 (走 Battle.apply_settle, 完整触发暴击/破势/死亡判定)
			er.begin_synergy(total_mult)
			for fe in bt.alive(false):
				bt.apply_settle(u, fe, rec, 1, all_perf)
				if not fe.dead:
					er.add_break(fe, 28.0 if all_perf else 18.0)
					if all_perf:
						fe.knock = int(fe.knock) + 360
			er.end_synergy()

			if all_perf:
				await bt.get_tree().create_timer(0.42).timeout
				er.spawn_cutin([2], "轩 辕 剑 意 · 极", "十方俱灭 · 威力 %d%% · 全体重创破势" % int(roundf(total_mult * 100.0)), gold, 1.10)
				await bt.get_tree().create_timer(0.68).timeout
			else:
				await bt.get_tree().create_timer(0.65).timeout

	# ========== 阶段 4: 剑散归位 & 全量清理 ==========
	for sw in swords:
		_safe_fade(sw)
	_safe_fade(great_sword)
	for sl in vfx_seals:
		_safe_fade(sl)
	await bt.get_tree().create_timer(0.32).timeout

	bt.tint_to({"from": bt._scol, "to": [255, 255, 255], "speed": 18})
	er.set_letterbox(false)
	if u != null and not u.dead and u.actor != null and is_instance_valid(u.actor):
		u.actor.set_game_pos(orig_home, false)
		u.actor.set_facing(180.0)
		if u.actor.has_pose(bt.idle_pose()):
			u.actor.play(bt.idle_pose())
		bt.rest_face(u)
	bt._default_cam_smooth()
	bt.hud_panel = true


## 单剑高速俯冲贯地 + 前置剑雨小段分伤视觉 (保底 1 HP, 留给巨剑完成终结结算)
static func _launch_sword(bt: Node, world: Node, sw: Node3D, land_w: Vector3, target: BattleUnit, idx: int, mult: float, col: Color, done_ref: Array) -> void:
	var start_w := sw.global_position
	sw.set_trail(true)
	E33Vfx.orient_toward(sw, land_w)
	var dur := 0.22
	var t := 0.0
	while t < dur and is_instance_valid(sw) and bt.result == "":
		await bt.get_tree().process_frame
		t += bt.get_process_delta_time()
		var p := clampf(t / dur, 0.0, 1.0)
		sw.global_position = start_w.lerp(land_w, p * p)
	if is_instance_valid(sw):
		sw.global_position = land_w
		sw.set_trail(false)
	if bt.result == "":
		Game.play_sound(532, 0.94 + float(idx) * 0.045)
		E33Vfx.spawn_impact_ring(world, land_w, 2.0, col, 0.44)
		E33Vfx.spawn_light_pillar(world, land_w, 0.36, 5.2, col, 0.48)
		E33Vfx.spawn_slash_arc(world, land_w + Vector3(0.0, 0.75, 0.0), Vector3(randf_range(-28.0, 28.0), randf_range(0.0, 180.0), randf_range(-35.0, 35.0)), 1.9, col, 0.32)
		E33Vfx.spawn_sparks_3d(world, land_w + Vector3(0.0, 0.3, 0.0), col, 24, 5.8, 0.56)
		if target != null and not target.dead and not target.absent:
			var chip := maxi(1, int(roundf(float(target.hp_max) * 0.032 * mult)))
			chip = mini(chip, maxi(0, target.hp - 1))
			if chip > 0:
				target.hp = maxi(1, target.hp - chip)
				bt.hud.pop(target, "hp", chip)
			bt.hurt(target)
	done_ref[0] = int(done_ref[0]) - 1


## 示范原创 2D 加法混合 VFX 奥义: 车芸 & 云狐 ·「炎狐御龙破」
## 将 MiniMax H3 纯黑底水墨金龙/火狐视频以 BLEND_MODE_ADD 去黑底叠加在实时 3D 敌阵之上!
static func _run_flame_fox_dragon(bt: Node, u: BattleUnit, rec: Dictionary, _ts: Array) -> void:
	var er = bt._e33_r()
	if er == null or u == null or u.actor == null:
		return
	var world: Node = bt.world_node()
	var gold: Color = er.GOLD_BRIGHT
	var flame := Color(1.0, 0.42, 0.16, 1.0)
	var orig_home := u.home

	bt.hud_panel = false
	er.set_letterbox(true)
	bt._end_turn_cam()
	bt.tint_to({"from": [255, 255, 255], "to": [46, 30, 38], "speed": 18})

	# ========== 阶段 0: 蓄势降临 ==========
	var foes0: Array = bt.alive(false)
	var ec_g := _enemies_center(bt, foes0)
	var caster_w: Vector3 = bt.to_world(orig_home)
	var ec_w: Vector3 = bt.to_world(Vector3(ec_g.x, orig_home.y, ec_g.z))

	var seal_caster := E33Vfx.spawn_bagua_seal(world, caster_w, 2.25, flame)
	var seal_foe := E33Vfx.spawn_bagua_seal(world, ec_w, 3.05, gold)

	u.actor.set_game_pos(orig_home, false)
	u.actor.set_facing(180.0)
	_play_pose(u, 20)
	if u.figure and is_instance_valid(u.figure) and u.figure.has_pose(21):
		u.figure.set_facing(180.0)
		u.figure.play(21)

	Game.play_sound(527, 1.06)
	er.trigger_speedlines(flame, 0.72, 1.32)
	er.trigger_flash(Color(1.0, 0.56, 0.20, 0.22), 0.18)
	er.spawn_sparks(Vector2(400.0, 270.0), flame, 36, 560.0)
	er.spawn_cutin([1], "炎 狐 御 龙 破", "火狐啸天 · 金龙焚阵 · 双灵破灭", flame, 1.12)
	_group_cam(bt, orig_home + Vector3(0.0, 118.0, -10.0), 192.0, 4.0, 620.0, 11.0, -2.2, true)
	await bt.get_tree().create_timer(0.55).timeout

	# ========== 阶段 1: 二拍 QTE 蓄焰 (「燃」「啸」) ==========
	var glyphs := ["燃", "啸"]
	var perf_cnt := 0
	er._in_melee_combo = true
	for bi in 2:
		if bt.result != "":
			break
		_group_cam(bt, orig_home + Vector3(0.0, 125.0, -12.0), 190.0 - float(bi) * 24.0, 4.5, 590.0 - float(bi) * 35.0, 11.0 + float(bi) * 0.2, -2.4 if bi == 0 else 2.2, false)
		await bt.get_tree().create_timer(0.14).timeout
		var gr: String = await er.run_synergy_beat(u, "炎狐御龙破", glyphs[bi], bi, 2, false)
		if gr == "perfect":
			perf_cnt += 1
		if is_instance_valid(seal_caster):
			seal_caster.set_charge(float(bi + 1) * 1.4)
		if is_instance_valid(seal_foe):
			seal_foe.set_charge(float(bi + 1) * 1.4)
		E33Vfx.spawn_sparks_3d(world, caster_w + Vector3(0.0, 0.8, 0.0), flame if bi == 0 else gold, 32, 6.2, 0.72)
		er.zoom_punch(1.3, -2.0 if bi == 0 else 2.0)
	er._in_melee_combo = false

	var all_perf := perf_cnt == 2
	var total_mult := 1.0 + float(perf_cnt) * 0.35

	# ========== 阶段 2: 实时 3D 敌阵 + 纯黑底加法混合「水墨金龙 / 火狐」视频特效叠加 ==========
	var vfx_host = null
	if bt.result == "":
		_group_cam(bt, Vector3(ec_g.x, orig_home.y + 112.0, ec_g.z), 336.0, 11.5, 960.0, 10.6, -1.8, false)
		bt._message("炎狐御龙破")
		er.trigger_speedlines(flame, 0.90, 1.42)
		var vfx_path := _find_cg_path(str(rec.get("vfx_ogv", "")))
		if vfx_path != "":
			vfx_host = E33Vfx.spawn_video_vfx(bt, vfx_path, 4, 0.09, 1.42)

		var t_fx := 0.0
		var wave1 := false
		var wave2 := false
		var wave3 := false
		while t_fx < 2.95 and bt.result == "":
			await bt.get_tree().process_frame
			t_fx += bt.get_process_delta_time()
			# 第 1 波 (0.65s): 火焰冲击环 + 全体前置连段分伤
			if not wave1 and t_fx >= 0.65:
				wave1 = true
				Game.play_sound(532, 0.92)
				E33Vfx.spawn_impact_ring(world, ec_w, 3.8, flame, 0.55)
				E33Vfx.spawn_slash_arc(world, ec_w + Vector3(0.0, 1.0, 0.0), Vector3(14.0, 32.0, 22.0), 3.0, flame, 0.38)
				E33Vfx.spawn_sparks_3d(world, ec_w + Vector3(0.0, 0.5, 0.0), flame, 44, 7.6, 0.68)
				for fe in bt.alive(false):
					var chip := mini(maxi(1, int(roundf(float(fe.hp_max) * 0.065 * total_mult))), maxi(0, fe.hp - 1))
					if chip > 0:
						fe.hp = maxi(1, fe.hp - chip)
						bt.hud.pop(fe, "hp", chip)
					bt.hurt(fe)
			# 第 2 波 (1.45s): 双灵盘旋 + 冲天火柱 + 交叉刀光
			if not wave2 and t_fx >= 1.45:
				wave2 = true
				Game.play_sound(532, 1.12)
				E33Vfx.spawn_light_pillar(world, ec_w, 0.72, 10.5, gold, 0.45)
				E33Vfx.spawn_slash_arc(world, ec_w + Vector3(0.0, 1.3, 0.0), Vector3(-18.0, -38.0, -24.0), 3.4, gold, 0.40)
				E33Vfx.spawn_sparks_3d(world, ec_w + Vector3(0.0, 0.7, 0.0), gold, 52, 8.2, 0.75)
				for fe in bt.alive(false):
					var chip2 := mini(maxi(1, int(roundf(float(fe.hp_max) * 0.075 * total_mult))), maxi(0, fe.hp - 1))
					if chip2 > 0:
						fe.hp = maxi(1, fe.hp - chip2)
						bt.hud.pop(fe, "hp", chip2)
					bt.hurt(fe)
			# 第 3 波 (2.25s): 双灵合一终爆 + 正式 apply_settle 暴击伤害 / 破势 / 击退
			if not wave3 and t_fx >= 2.25:
				wave3 = true
				er.hitstop(0.095, true)
				Game.play_sound(553, 1.05)
				er.trigger_flash(Color(1.0, 0.72, 0.30, 0.28), 0.24)
				er.trigger_speedlines(gold, 0.85, 1.50)
				er.zoom_punch(1.8, -2.8)
				E33Vfx.spawn_impact_ring(world, ec_w, 5.4, gold, 0.72)
				E33Vfx.spawn_impact_ring(world, ec_w, 4.0, flame, 0.56)
				E33Vfx.spawn_sparks_3d(world, ec_w + Vector3(0.0, 0.8, 0.0), gold, 96, 9.8, 0.92)
				er.begin_synergy(total_mult)
				for fe in bt.alive(false):
					bt.apply_settle(u, fe, rec, 1, all_perf)
					if not fe.dead:
						er.add_break(fe, 30.0 if all_perf else 18.0)
						if all_perf:
							fe.knock = int(fe.knock) + 340
				er.end_synergy()
		if vfx_host != null and is_instance_valid(vfx_host):
			vfx_host.start_fade_out(0.28)
		if all_perf and bt.result == "":
			er.spawn_cutin([1], "炎 狐 御 龙 · 极", "双灵焚天 · 威力 %d%% · 全体破势灼创" % int(roundf(total_mult * 100.0)), gold, 1.05)
			await bt.get_tree().create_timer(0.55).timeout

	# ========== 阶段 3: 收招归位 ==========
	_safe_fade(seal_caster)
	_safe_fade(seal_foe)
	await bt.get_tree().create_timer(0.32).timeout
	bt.tint_to({"from": bt._scol, "to": [255, 255, 255], "speed": 18})
	er.set_letterbox(false)
	if u != null and not u.dead and u.actor != null and is_instance_valid(u.actor):
		u.actor.set_game_pos(orig_home, false)
		u.actor.set_facing(180.0)
		if u.actor.has_pose(bt.idle_pose()):
			u.actor.play(bt.idle_pose())
		bt.rest_face(u)
	if u != null and u.figure and is_instance_valid(u.figure) and u.figure.has_pose(bt.idle_pose()):
		u.figure.play(bt.idle_pose())
	bt._default_cam_smooth()
	bt.hud_panel = true


## 车芸 × 云狐 并肩合击原创奥义:「狐影穿云破」(挂入「云狐 · 攻击」菜单 sub=201)
## 暖金/琥珀/朱红古风色调: 人狐同框蓄势 + 二拍QTE + MiniMax H3 3s合击CG + 实时3D穿云连斩与凌空终斩
static func _run_cheyun_yunhu_pierce(bt: Node, u: BattleUnit, rec: Dictionary, _ts: Array) -> void:
	var er = bt._e33_r()
	if er == null or u == null or u.actor == null:
		return
	var world: Node = bt.world_node()
	var gold: Color = er.GOLD_BRIGHT
	var amber := Color(1.0, 0.68, 0.24, 1.0)
	var vermilion := Color(1.0, 0.36, 0.20, 1.0)
	var orig_home := u.home
	var has_fig := u.figure != null and is_instance_valid(u.figure)

	bt.hud_panel = false
	er.set_letterbox(true)
	bt._end_turn_cam()
	bt.tint_to({"from": [255, 255, 255], "to": [58, 44, 40], "speed": 18})

	# ========== 阶段 0: 人狐并肩蓄势 (~0.55s) ==========
	var foes0: Array = bt.alive(false)
	var ec_g := _enemies_center(bt, foes0)
	var caster_w: Vector3 = bt.to_world(orig_home)
	var ec_w: Vector3 = bt.to_world(Vector3(ec_g.x, orig_home.y, ec_g.z))

	var seal_caster := E33Vfx.spawn_bagua_seal(world, caster_w + Vector3(0.32, 0.0, -0.10), 2.35, gold)
	var seal_foe := E33Vfx.spawn_bagua_seal(world, ec_w, 2.75, amber)

	# 云狐居中偏左, 车芸紧靠云狐身侧同框站立 (双角色正面特写)
	u.actor.set_game_pos(orig_home, false)
	u.actor.set_facing(180.0)
	_play_pose(u, 20)
	var fig_side := orig_home + Vector3(76.0, 0.0, -28.0)
	if has_fig:
		u.figure.set_game_pos(fig_side, false)
		u.figure.set_facing(180.0)
		if u.figure.has_pose(21):
			u.figure.play(21)

	Game.play_sound(527, 1.04)
	er.trigger_speedlines(gold, 0.72, 1.32)
	er.trigger_flash(Color(1.0, 0.80, 0.38, 0.22), 0.18)
	er.spawn_sparks(Vector2(400.0, 270.0), amber, 32, 520.0)
	er.spawn_cutin([1], "狐 影 穿 云 破", "人狐同心 · 穿云连斩 · 凌空破阵", gold, 1.12)
	_group_cam(bt, orig_home + Vector3(38.0, 118.0, -18.0), 186.0, 4.0, 620.0, 11.0, -2.0, true)
	await bt.get_tree().create_timer(0.55).timeout

	# ========== 阶段 1: 二拍心意 QTE (「心」「跃」) ==========
	var glyphs := ["心", "跃"]
	var perf_cnt := 0
	var fig_side_w: Vector3 = bt.to_world(fig_side)
	er._in_melee_combo = true
	for bi in 2:
		if bt.result != "":
			break
		_group_cam(bt, orig_home + Vector3(38.0, 122.0, -18.0), 190.0 - float(bi) * 18.0, 4.2, 600.0 - float(bi) * 32.0, 11.0 + float(bi) * 0.2, -2.0 if bi == 0 else 2.0, false)
		await bt.get_tree().create_timer(0.14).timeout
		var gr: String = await er.run_synergy_beat(u, "狐影穿云破", glyphs[bi], bi, 2, false)
		if gr == "perfect":
			perf_cnt += 1
		if is_instance_valid(seal_caster):
			seal_caster.set_charge(float(bi + 1) * 1.4)
		if is_instance_valid(seal_foe):
			seal_foe.set_charge(float(bi + 1) * 1.4)
		var spark_col := gold if bi == 0 else vermilion
		E33Vfx.spawn_sparks_3d(world, caster_w + Vector3(0.0, 0.75, 0.0), spark_col, 24, 5.4, 0.64)
		if has_fig:
			E33Vfx.spawn_sparks_3d(world, fig_side_w + Vector3(0.0, 0.85, 0.0), spark_col, 24, 5.4, 0.64)
			var fpose := 22 if bi == 1 else 21
			if u.figure.has_pose(fpose):
				u.figure.play(fpose)
		if bi == 1:
			_play_pose(u, 65)
		er.zoom_punch(1.28, -2.0 if bi == 0 else 2.0)
	er._in_melee_combo = false

	var all_perf := perf_cnt == 2
	var total_mult := 1.0 + float(perf_cnt) * 0.35

	# ========== 阶段 1.5: MiniMax H3 3 秒「车芸 × 云狐」合击奥义 CG ==========
	if bt.result == "" and rec.has("cg"):
		er.trigger_flash(Color(1.0, 0.86, 0.44, 0.62), 0.16)
		await _play_skill_cg(bt, er, str(rec.get("cg", "")))

	# ========== 阶段 2: 实时 3D 车芸踏前指挥 + 云狐高速穿云贴身连斩 ==========
	if bt.result == "":
		var foes_live: Array = bt.alive(false)
		if not foes_live.is_empty():
			ec_g = _enemies_center(bt, foes_live)
			ec_w = bt.to_world(Vector3(ec_g.x, orig_home.y, ec_g.z))
			var mid_g := Vector3((orig_home.x + ec_g.x) * 0.5, orig_home.y + 108.0, (orig_home.z + ec_g.z) * 0.5)
			_group_cam(bt, mid_g, 336.0, 13.0, 1080.0, 10.6, -1.8, false)
			bt._message("狐影穿云破")
			er.trigger_speedlines(gold, 0.82, 1.38)

			# 车芸踏前指挥结印, 全程与云狐同在 3D 视野内
			var fig_cmd := orig_home + Vector3(68.0, 0.0, 125.0)
			if has_fig:
				u.figure.set_game_pos(fig_cmd, false)
				var fdir := ec_g - fig_cmd
				var fyaw := rad_to_deg(atan2(fdir.x, -fdir.z))
				u.figure.set_facing(fyaw)
				if u.figure.has_pose(20):
					u.figure.play(20)
				E33Vfx.spawn_sparks_3d(world, bt.to_world(fig_cmd) + Vector3(0.0, 0.7, 0.0), gold, 18, 4.6, 0.52)

			# 云狐 4 段高速贴身穿云连斩
			var atk_poses := [65, 17, 18, 61]
			var dash_sides := [-62.0, 62.0, -48.0, 48.0]
			for step in 4:
				if bt.result != "":
					break
				var foes_now: Array = bt.alive(false)
				if foes_now.is_empty():
					break
				var tgt: BattleUnit = foes_now[step % foes_now.size()]
				var tgt_pos: Vector3 = tgt.home
				var stand_g := Vector3(tgt_pos.x + dash_sides[step], orig_home.y, tgt_pos.z - 92.0)
				var start_g: Vector3 = u.actor.gpos
				var d_vec := tgt_pos - stand_g
				var face_yaw := rad_to_deg(atan2(d_vec.x, -d_vec.z))
				u.actor.set_facing(face_yaw)
				_play_pose(u, atk_poses[step])

				# 高速冲刺插值 (0.16s)
				var dash_dur := 0.16
				var dt_acc := 0.0
				while dt_acc < dash_dur and bt.result == "":
					await bt.get_tree().process_frame
					dt_acc += bt.get_process_delta_time()
					var p := clampf(dt_acc / dash_dur, 0.0, 1.0)
					var ease_p := 1.0 - (1.0 - p) * (1.0 - p)
					u.actor.set_game_pos(start_g.lerp(stand_g, ease_p), false)
				u.actor.set_game_pos(stand_g, false)

				# 车芸同步切换指挥姿态
				if has_fig:
					var fp := 22 if step % 2 == 0 else 20
					if u.figure.has_pose(fp):
						u.figure.play(fp)

				# 命中刀光 + 星火 + 小冲击环 + 保底 1 HP 分伤
				var hit_col := gold if step % 2 == 0 else vermilion
				var tgt_w: Vector3 = bt.to_world(Vector3(tgt_pos.x, orig_home.y, tgt_pos.z))
				Game.play_sound(532, 0.96 + float(step) * 0.055)
				E33Vfx.spawn_slash_arc(world, tgt_w + Vector3(0.0, 0.95, 0.0), Vector3(randf_range(-18.0, 18.0), randf_range(-35.0, 35.0), -34.0 if step % 2 == 0 else 34.0), 2.35, hit_col, 0.34)
				E33Vfx.spawn_impact_ring(world, tgt_w, 2.0, hit_col, 0.38)
				E33Vfx.spawn_sparks_3d(world, tgt_w + Vector3(0.0, 0.7, 0.0), hit_col, 24, 6.2, 0.56)
				if not tgt.dead and not tgt.absent:
					var chip := mini(maxi(1, int(roundf(float(tgt.hp_max) * 0.048 * total_mult))), maxi(0, tgt.hp - 1))
					if chip > 0:
						tgt.hp = maxi(1, tgt.hp - chip)
						bt.hud.pop(tgt, "hp", chip)
					bt.hurt(tgt)
				await bt.get_tree().create_timer(0.11).timeout

	# ========== 阶段 3: 凌空穿云终斩 · 破势结算 ==========
	if bt.result == "":
		var foes_fin: Array = bt.alive(false)
		if not foes_fin.is_empty():
			ec_g = _enemies_center(bt, foes_fin)
			ec_w = bt.to_world(Vector3(ec_g.x, orig_home.y, ec_g.z))
			_group_cam(bt, Vector3(ec_g.x, orig_home.y + 120.0, ec_g.z), 318.0, 10.0, 880.0, 10.7, -2.2, false)

			# 车芸高举右臂呼应结印
			if has_fig:
				if u.figure.has_pose(21):
					u.figure.play(21)
				E33Vfx.spawn_sparks_3d(world, bt.to_world(u.figure.gpos) + Vector3(0.0, 0.9, 0.0), amber, 26, 5.8, 0.62)

			# 云狐腾跃至敌阵正上方
			var apex_g := Vector3(ec_g.x, orig_home.y + 185.0, ec_g.z - 45.0)
			var slam_g := Vector3(ec_g.x, orig_home.y, ec_g.z - 68.0)
			var jump_from: Vector3 = u.actor.gpos
			u.actor.set_facing(180.0)
			_play_pose(u, 65)
			var jd := 0.22
			var jt := 0.0
			while jt < jd and bt.result == "":
				await bt.get_tree().process_frame
				jt += bt.get_process_delta_time()
				var jp := clampf(jt / jd, 0.0, 1.0)
				u.actor.set_game_pos(jump_from.lerp(apex_g, 1.0 - pow(1.0 - jp, 3.0)), false)
			u.actor.set_game_pos(apex_g, false)
			await bt.get_tree().create_timer(0.10).timeout

			# 加速俯冲劈落 (pose 64)
			_play_pose(u, 64)
			Game.play_sound(528, 0.98)
			var sd := 0.20
			var st := 0.0
			while st < sd and bt.result == "":
				await bt.get_tree().process_frame
				st += bt.get_process_delta_time()
				var sp := clampf(st / sd, 0.0, 1.0)
				u.actor.set_game_pos(apex_g.lerp(slam_g, sp * sp * sp), false)
			u.actor.set_game_pos(slam_g, false)

			# 终爆震撼演出!
			er.hitstop(0.095, true)
			Game.play_sound(553, 1.08)
			er.trigger_flash(Color(1.0, 0.84, 0.42, 0.28), 0.22)
			er.trigger_speedlines(gold, 0.85, 1.48)
			er.zoom_punch(1.8, -2.8)
			E33Vfx.spawn_impact_ring(world, ec_w, 5.0, gold, 0.72)
			E33Vfx.spawn_impact_ring(world, ec_w, 3.6, vermilion, 0.54)
			E33Vfx.spawn_slash_arc(world, ec_w + Vector3(0.0, 1.1, 0.0), Vector3(16.0, 26.0, 32.0), 3.6, gold, 0.45)
			E33Vfx.spawn_slash_arc(world, ec_w + Vector3(0.0, 1.2, 0.0), Vector3(-18.0, -30.0, -32.0), 3.3, vermilion, 0.42)
			E33Vfx.spawn_sparks_3d(world, ec_w + Vector3(0.0, 0.75, 0.0), gold, 96, 9.6, 0.92)

			er.begin_synergy(total_mult)
			for fe in bt.alive(false):
				bt.apply_settle(u, fe, rec, 1, all_perf)
				if not fe.dead:
					er.add_break(fe, 32.0 if all_perf else 20.0)
					if all_perf:
						fe.knock = int(fe.knock) + 360
			er.end_synergy()

			if all_perf and bt.result == "":
				await bt.get_tree().create_timer(0.32).timeout
				er.spawn_cutin([1], "人 狐 同 心 · 极", "穿云破阵 · 威力 %d%% · 全体重创破势" % int(roundf(total_mult * 100.0)), gold, 1.05)
				await bt.get_tree().create_timer(0.62).timeout
			else:
				await bt.get_tree().create_timer(0.58).timeout

	# ========== 阶段 4: 人狐双双归位清理 ==========
	_safe_fade(seal_caster)
	_safe_fade(seal_foe)
	await bt.get_tree().create_timer(0.30).timeout
	bt.tint_to({"from": bt._scol, "to": [255, 255, 255], "speed": 18})
	er.set_letterbox(false)
	if u != null and not u.dead and u.actor != null and is_instance_valid(u.actor):
		u.actor.set_game_pos(orig_home, false)
		u.actor.set_facing(180.0)
		if u.actor.has_pose(bt.idle_pose()):
			u.actor.play(bt.idle_pose())
		bt.rest_face(u)
	if u != null and u.figure and is_instance_valid(u.figure):
		u.figure.set_game_pos(bt.FIGURE_POS, false)
		u.figure.set_facing(180.0)
		if u.figure.has_pose(bt.idle_pose()):
			u.figure.play(bt.idle_pose())
	bt._default_cam_smooth()
	bt.hud_panel = true
