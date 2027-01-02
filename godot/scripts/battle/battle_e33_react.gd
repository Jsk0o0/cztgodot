extends RefCounted
## 苍之涛 · 灵动战斗阶段 2 核心控制器 (即时格挡 / 闪避 / 全段格挡破招反击 / 攻击收缩环 QTE)
## 仅在 Game.battle_e33() 开启时启用; 不直接引用 Autoload, 避免预编译顺序依赖

const INK_DEEP := Color(0.045, 0.038, 0.033, 0.88)
const BAMBOO := Color(0.93, 0.86, 0.71, 0.96)
const GOLD := Color(0.90, 0.74, 0.40, 1.0)
const GOLD_BRIGHT := Color(1.0, 0.88, 0.55, 1.0)
const GOLD_DIM := Color(0.60, 0.47, 0.25, 0.82)
const VERMILION := Color(0.84, 0.22, 0.16, 0.98)
const PAPER := Color(0.96, 0.92, 0.84, 1.0)
const CYAN_DODGE := Color(0.45, 0.84, 0.92, 0.95)
const JADE_HEAL := Color(0.36, 0.86, 0.58, 0.98)
const JADE_BRIGHT := Color(0.58, 0.96, 0.72, 1.0)

const DODGE_WINDOW := 0.24     # 闪避有效窗口 (秒)
const PERFECT_DODGE := 0.11    # 极闪精准段 (秒)
const PARRY_WINDOW := 0.14     # 格挡有效窗口 (秒)
const PARRY_WINDOW_SHI := 0.17 # 嬴诗专属稍宽格挡窗 (秒)
const JUMP_WINDOW := 0.25      # 跳跃躲避下盘 / 全体震波有效窗口 (秒)
const INPUT_COOLDOWN := 0.30   # 防连点滥按冷却 (秒)
const WARN_LEAD := 0.44        # 命中预警提前量 (秒)
const JUMP_KWS := ["震", "扫", "踏", "裂", "地", "浪", "波", "崩", "冲", "吼"]
## 五行属性色与名称 (对应 Formula.elem_mod: 0木 1火 2土 3金 4水)
const ELEM_NAMES := ["木", "火", "土", "金", "水"]
const ELEM_COLS := [
	Color(0.28, 0.90, 0.56, 1.0),   # 木 · 翡翠青
	Color(0.98, 0.30, 0.16, 1.0),   # 火 · 朱砂焰
	Color(0.94, 0.72, 0.24, 1.0),   # 土 · 玄琥珀
	Color(1.00, 0.88, 0.44, 1.0),   # 金 · 赤鎏金
	Color(0.32, 0.78, 1.00, 1.0),   # 水 · 碧沧蓝
]
## 手柄虚拟键码 (与 Pad.* 对齐, 避免 RefCounted 预编译依赖 Autoload)
const PAD_Y := KEY_F13
const PAD_LB := KEY_F14
const PAD_RB := KEY_F15
const PAD_X := KEY_F16
const PAD_A := KEY_F18

var bt: Node
var game: Node

# ---- 攻击 / 回复技能多拍 QTE 状态 ----
var qte_active := false
var qte_mode := "atk"          # "atk" 进攻 / "heal" 回复 / "followup" 连招派生 / "finisher" 绝杀终连 / "synergy" 合击接力
var qte_beats := 1             # 总拍数: 普攻/回复 1 拍, 奇术/木甲 2 拍, 绝技/大招 3 拍
var qte_beat_idx := 0          # 当前第几拍 (0-based)
var qte_results: Array = []    # 每拍结果: "" / "perfect" / "good" / "miss"
var qte_t := 0.0
var qte_dur := 0.74
var qte_target := 0.50
var qte_grade := ""            # 最近一拍判定: "" / "perfect" / "good" / "miss"
var qte_mult := 1.0            # 当前招式伤害倍率 (1.0 ~ 1.60)
var qte_heal_mult := 1.0       # 当前招式治疗倍率 (1.0 ~ 1.25)
var qte_resolved := false
var qte_resolve_t := 0.0
var _qte_pressed := false
var _qte_last_perfect := false
var _qte_custom_glyph := ""
var _qte_custom_tip := ""
var _qte_custom_title := ""
var _qte_tween: Tween = null

# ---- 连招派生 / 全队气势合击 / 协同反击 / 破势失衡状态 ----
var synergy := 25.0            # 全队合击气势 (0~100, 满 100 可在主菜单 [5] 发动双人/三人合击技)
var _in_followup := false
var _in_melee_combo := false   # 贴身连招中 (QTE 锚定当前近身坐标, 不拉回原位)
var _followup_mult := 1.0
var _in_synergy := false
var _synergy_mult := 1.0
var _coop_bonus := 0.0
var _qte_elem_adv := {}        # {adv, idx, name, col} 五行克制信息
var break_val := {}            # BattleUnit -> float (0..100 破势值)
var broken_turns := {}         # BattleUnit -> int (失衡剩余跳过回合数, 期间承受 1.5× 伤害)
var parry_streak := 0          # 当前轮连续完美格挡次数 (音阶逐段递增)
var _hurt_t := 0.0
var _hurt_dur := 0.0
var _guide_left := 0.0         # 首战水墨操作提示卡剩余秒数

# ---- 本场灵动战斗战绩统计 (用于结算界面展示与无伤奖励) ----
var stat_qte_total := 0
var stat_qte_perf := 0
var stat_parry := 0
var stat_dodge := 0
var stat_jump := 0
var stat_breaks := 0
var stat_synergy := 0
var stat_damage_taken := 0

# ---- 敌方攻击即时防反状态 ----
var def_active := false
var def_is_jump := false       # 本次为下盘/全体震波跳跃技 (须按 W 纵身跃起并可触发凌空反劈)
var def_attacker = null
var def_targets: Array = []    # 可操作的我方受击目标
var parry_hits := {}           # BattleUnit -> 格挡成功次数
var jump_hits := {}            # BattleUnit -> 腾跃成功次数
var took_hits := {}            # BattleUnit -> 实际吃伤次数
var _action_kind := ""         # "parry" / "dodge" / "jump"
var _action_t := -10.0         # 按下时的单调时间 (秒)
var _action_cd := 0.0          # 冷却倒计时
var _in_counter := false       # 正在执行破招反击 / 凌空反劈 (不套娃触发 QTE / 防反)
var _counter_is_jump := false

# ---- 预警与视觉反馈特效 ----
var warnings: Array = []       # [{unit, rem, total, sound_done}]
var banners: Array = []        # [{text, sub, col, t, dur, big}]
var bursts: Array = []         # [{pos, col, t, dur, parry}]
var sparks: Array = []         # [{pos, vel, col, t, dur, len, w}] 物理飞溅火花粒子
var slashes: Array = []        # [{pos, ang, len, col, t, dur, thick}] 水墨斩击剑气光痕
var cutins: Array = []         # [{members, title, sub, col, t, dur}] 古风斜切立绘特写条
var _flash_col := Color(1, 1, 1, 0)
var _flash_t := 0.0
var _flash_dur := 0.0
var _speed_col := GOLD_BRIGHT
var _speed_t := 0.0
var _speed_dur := 0.0
var _speed_amp := 1.0
var _letterbox_on := false
var _letterbox := 0.0          # 0..1 电影宽银幕黑边展开比例
var _domain_on := false
var _domain := 0.0             # 0..1 合体技水墨玄暗结界 + 太极八卦大法阵展开比例
var _domain_col := GOLD_BRIGHT
var _domain_stage := 0         # 0..3 合击蓄势层数 (每敲中一拍点亮一层法阵!)
var _fx_time := 0.0
var _hitstop_left := 0.0       # 顿帧剩余真实时间 (秒)
var _prev_ts := 1.0
var _shake_left := 0.0


func _init(battle_node: Node, g: Node) -> void:
	bt = battle_node
	game = g


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


func _args() -> PackedStringArray:
	return OS.get_cmdline_user_args()


func _unit_controllable(u) -> bool:
	if u == null or not u.party or u.summon or u.dead or u.absent:
		return false
	# 睡眠(0x8) / 石化(0x10) / 混沌(0x800) 不能主动格挡闪避 (中毒/咒封/情绪仍可操作)
	var bad := 0x8 | 0x10 | 0x800
	return (int(u.status) & bad) == 0


func controllable_party() -> Array:
	var out: Array = []
	if bt == null:
		return out
	for u in bt.units:
		if _unit_controllable(u):
			out.append(u)
	return out


func add_synergy(amt: float) -> void:
	if amt <= 0.0:
		return
	var was_full := synergy >= 100.0
	synergy = clampf(synergy + amt, 0.0, 100.0)
	if not was_full and synergy >= 100.0 and controllable_party().size() >= 2:
		game.play_sound(521)
		add_banner("气 势 贯 虹", "全队合击就绪 · 主菜单按 [5] 发动", GOLD_BRIGHT, 0.95, false)


func synergy_ready() -> bool:
	return synergy >= 100.0 and controllable_party().size() >= 2


func consume_synergy() -> void:
	synergy = 0.0
	stat_synergy += 1


# ---------------- 破势 (Break / 失衡) 与五行克制系统 ----------------

func break_pct(u) -> float:
	if u == null:
		return 0.0
	return clampf(float(break_val.get(u, 0.0)) / 100.0, 0.0, 1.0)


func is_broken(u) -> bool:
	return u != null and int(broken_turns.get(u, 0)) > 0


## 给敌方叠加破势值; 满 100 触发「破势 · 失衡」(清空行动条、打断吟咒、下回合眩晕且承伤 1.5×)
func add_break(t, amt: float) -> void:
	if t == null or t.party or t.dead or t.absent or amt <= 0.0:
		return
	if is_broken(t):
		return
	var nv := clampf(float(break_val.get(t, 0.0)) + amt, 0.0, 100.0)
	break_val[t] = nv
	if nv >= 100.0:
		break_val[t] = 0.0
		broken_turns[t] = 1
		t.gauge = 0
		t.knock = int(t.knock) + 500
		if t.chanting:
			t.chanting = false
			t.chant_fx = 0
		stat_breaks += 1
		add_synergy(18.0)
		var sp := _unit_screen(t)
		game.play_sound(553, 0.85)
		hitstop(0.085, true)
		bursts.append({"pos": sp, "col": GOLD_BRIGHT, "t": 0.0, "dur": 0.52, "parry": true})
		spawn_sparks(sp, GOLD_BRIGHT, 42, 620.0)
		spawn_slash(sp, -0.45, 420.0, GOLD_BRIGHT, 0.42, 20.0)
		spawn_slash(sp, 0.45, 420.0, VERMILION, 0.40, 16.0)
		trigger_speedlines(GOLD_BRIGHT, 0.65, 1.35)
		trigger_flash(Color(1.0, 0.88, 0.45, 0.28), 0.22)
		zoom_punch(1.8, -3.0)
		add_banner("破 势 · 失 衡", "%s 防势崩溃 · 晕眩并承受 1.5 倍伤害！" % t.name, GOLD_BRIGHT, 1.15, true)


## 敌方回合开始前检查是否处于失衡晕眩; 若是则跳过本回合并恢复
func consume_broken_turn(u) -> bool:
	if u == null or u.party or int(broken_turns.get(u, 0)) <= 0:
		return false
	broken_turns[u] = int(broken_turns[u]) - 1
	if int(broken_turns[u]) <= 0:
		broken_turns.erase(u)
	u.gauge = 0
	if u.actor and u.actor.has_pose(25):
		u.actor.play(25)
	var sp := _unit_screen(u)
	bursts.append({"pos": sp, "col": GOLD, "t": 0.0, "dur": 0.35, "parry": false})
	add_banner("失 衡 晕 眩", "%s 无法行动！" % u.name, GOLD, 0.85, false)
	return true


## 检测本次我方招式是否对任一目标触发《苍之涛》五行相克 (Formula.elem_mod > 0)
func detect_elem_advantage(att, rec: Dictionary, targets: Array) -> Dictionary:
	var ae: Array = rec.get("elem", [])
	if bool(rec.get("_normal", false)) and att != null and att.has_method("attack_elem"):
		ae = att.attack_elem()
	if ae.size() < 5:
		return {"adv": false}
	var eidx := -1
	for i in 5:
		if int(ae[i]) > 0:
			eidx = i
			break
	if eidx < 0:
		return {"adv": false}
	for t in targets:
		if t == null or t.party or t.dead or t.absent:
			continue
		var de: Array = t.defense_elem()
		if de.size() >= 5 and int(de[(eidx + 2) % 5]) > 0:
			return {"adv": true, "idx": eidx, "name": ELEM_NAMES[eidx], "col": ELEM_COLS[eidx]}
	return {"adv": false}


## 我方吃伤时的暗红水墨边缘反差反馈 (与完美格挡金光形成鲜明对比)
func on_party_hurt(t, dmg: int) -> void:
	if t == null or not t.party or t.summon or dmg <= 0:
		return
	stat_damage_taken += dmg
	parry_streak = 0
	_hurt_t = 0.0
	_hurt_dur = 0.36
	if bt and bt.cam:
		bt.cam.shake(true)
		_shake_left = maxf(_shake_left, 0.14)


## 首战水墨操作提示卡 (每局游戏首次进入灵动战斗时轻量显示 5.5 秒, 任意按键可关闭, 不阻塞测试与自动战斗)
func maybe_show_guide() -> void:
	if game == null or bool(game.get("_e33_guide_shown")) or bt == null or bt.auto_pick() or bool(game.get("demo")):
		return
	if _args().has("--no-e33-guide"):
		return
	game.set("_e33_guide_shown", true)
	_guide_left = 5.5


func battle_summary() -> Dictionary:
	var rate := 0 if stat_qte_total <= 0 else int(roundf(float(stat_qte_perf) * 100.0 / float(stat_qte_total)))
	var flawless := stat_damage_taken == 0 and (stat_parry + stat_jump + stat_dodge) > 0
	return {
		"qte_total": stat_qte_total,
		"qte_perf": stat_qte_perf,
		"qte_rate": rate,
		"parry": stat_parry,
		"dodge": stat_dodge,
		"jump": stat_jump,
		"breaks": stat_breaks,
		"synergy": stat_synergy,
		"damage_taken": stat_damage_taken,
		"flawless": flawless,
	}


# ---------------- 每帧更新 (顿帧 / 冷却 / 预警 / 视觉特效) ----------------

func tick(delta: float) -> void:
	var real_dt := delta / maxf(Engine.time_scale, 0.05)
	_fx_time += real_dt
	if _hitstop_left > 0.0:
		_hitstop_left -= real_dt
		if _hitstop_left <= 0.0:
			_hitstop_left = 0.0
			Engine.time_scale = _prev_ts
	if _shake_left > 0.0:
		_shake_left -= real_dt
		if _shake_left <= 0.0 and bt and bt.cam:
			bt.cam.shake(false)
	if _action_cd > 0.0:
		_action_cd = maxf(0.0, _action_cd - real_dt)
	# 电影宽银幕黑边 & 合体技水墨八卦结界平滑进出
	var lb_target := 1.0 if (_letterbox_on or not cutins.is_empty()) else 0.0
	_letterbox = move_toward(_letterbox, lb_target, real_dt * 4.8)
	_domain = move_toward(_domain, 1.0 if _domain_on else 0.0, real_dt * 3.8)
	if _flash_dur > 0.0:
		_flash_t += real_dt
		if _flash_t >= _flash_dur:
			_flash_dur = 0.0
	if _speed_dur > 0.0:
		_speed_t += real_dt
		if _speed_t >= _speed_dur:
			_speed_dur = 0.0
	if _hurt_dur > 0.0:
		_hurt_t += real_dt
		if _hurt_t >= _hurt_dur:
			_hurt_dur = 0.0
	if _guide_left > 0.0:
		_guide_left = maxf(0.0, _guide_left - real_dt)
	# 更新预警倒计时
	for w in warnings:
		w.rem = float(w.rem) - delta
	warnings = warnings.filter(func(w): return float(w.rem) > -0.10)
	# 更新文字横幅、爆发光环、水墨刀光、斜切立绘与物理火花粒子
	for b in banners:
		b.t = float(b.t) + real_dt
	banners = banners.filter(func(b): return float(b.t) < float(b.dur))
	for p in bursts:
		p.t = float(p.t) + real_dt
	bursts = bursts.filter(func(p): return float(p.t) < float(p.dur))
	for s in slashes:
		s.t = float(s.t) + real_dt
	slashes = slashes.filter(func(s): return float(s.t) < float(s.dur))
	for ci in cutins:
		ci.t = float(ci.t) + real_dt
	cutins = cutins.filter(func(ci): return float(ci.t) < float(ci.dur))
	for sp in sparks:
		sp.t = float(sp.t) + real_dt
		var v: Vector2 = sp.vel
		sp.pos = (sp.pos as Vector2) + v * real_dt
		v *= pow(0.06, real_dt)
		v.y += 260.0 * real_dt
		sp.vel = v
	sparks = sparks.filter(func(sp): return float(sp.t) < float(sp.dur))


func set_letterbox(on: bool) -> void:
	_letterbox_on = on


func set_domain(on: bool, col := GOLD_BRIGHT, stage := 0) -> void:
	_domain_on = on
	_domain_col = col
	if not on:
		_domain_stage = 0
	else:
		_domain_stage = maxi(_domain_stage, stage)


func set_domain_stage(stage: int) -> void:
	_domain_stage = clampi(stage, 0, 3)


## 合体技全队综合战力补正: 避免等级偏低的主角在合击里打出刮痧数字
func synergy_power_scale(att) -> float:
	if not _in_synergy or att == null or bt == null:
		return 1.0
	var my_p := maxf(float(att.stat("atk")), float(att.stat("matk")))
	var best_p := my_p
	for u in controllable_party():
		best_p = maxf(best_p, maxf(float(u.stat("atk")), float(u.stat("matk"))))
	if my_p <= 1.0 or best_p <= my_p:
		return 1.0
	return clampf(lerpf(1.0, best_p / my_p, 0.85), 1.0, 4.5)


func trigger_flash(col: Color, dur := 0.20) -> void:
	_flash_col = col
	_flash_t = 0.0
	_flash_dur = maxf(dur, 0.05)


func trigger_speedlines(col := GOLD_BRIGHT, dur := 0.42, amp := 1.0) -> void:
	_speed_col = col
	_speed_t = 0.0
	_speed_dur = maxf(dur, 0.08)
	_speed_amp = amp


func spawn_sparks(pos: Vector2, col: Color, count := 24, spd := 480.0) -> void:
	for i in count:
		var ang := (float(i) / float(maxi(count, 1))) * TAU + randf_range(-0.22, 0.22)
		var mag := spd * randf_range(0.42, 1.25)
		sparks.append({
			"pos": pos + Vector2(cos(ang), sin(ang)) * randf_range(4.0, 14.0),
			"vel": Vector2(cos(ang), sin(ang)) * mag + Vector2(0.0, randf_range(-110.0, 40.0)),
			"col": col if i % 3 != 0 else PAPER,
			"t": 0.0,
			"dur": randf_range(0.28, 0.54),
			"len": randf_range(16.0, 38.0),
			"w": randf_range(1.6, 3.2),
		})


func spawn_slash(pos: Vector2, ang: float, length := 280.0, col := GOLD_BRIGHT, dur := 0.34, thick := 14.0) -> void:
	slashes.append({"pos": pos, "ang": ang, "len": length, "col": col, "t": 0.0, "dur": dur, "thick": thick})


func spawn_cutin(members: Array, title: String, sub: String, col := VERMILION, dur := 1.15) -> void:
	cutins.append({"members": members.duplicate(), "title": title, "sub": sub, "col": col, "t": 0.0, "dur": dur})


## 镜头瞬间猛推回弹 (Zoom Punch) + 轻荷兰角冲击
func zoom_punch(dz := 1.4, droll := -2.2) -> void:
	if bt == null or bt.cam == null:
		return
	bt.cam.zoom_k = clampf(bt.cam.zoom_k + dz, 8.0, 15.5)
	bt.cam.roll_deg = clampf(bt.cam.roll_deg + droll, -9.0, 9.0)


func hitstop(sec: float, shake := false) -> void:
	if _hitstop_left <= 0.0:
		_prev_ts = Engine.time_scale
	_hitstop_left = maxf(_hitstop_left, sec)
	Engine.time_scale = 0.06
	if shake and bt and bt.cam:
		bt.cam.shake(true)
		_shake_left = maxf(_shake_left, sec + 0.14)


func cleanup() -> void:
	if _hitstop_left > 0.0:
		_hitstop_left = 0.0
		Engine.time_scale = 1.0
	if _shake_left > 0.0 and bt and bt.cam:
		bt.cam.shake(false)
		_shake_left = 0.0
	if _qte_tween != null and _qte_tween.is_valid():
		_qte_tween.kill()
	_qte_tween = null
	_letterbox_on = false
	_letterbox = 0.0
	_domain_on = false
	_domain = 0.0
	_domain_stage = 0
	_flash_dur = 0.0
	_speed_dur = 0.0
	_hurt_dur = 0.0
	_guide_left = 0.0
	_in_melee_combo = false
	qte_active = false
	def_active = false
	warnings.clear()
	sparks.clear()
	slashes.clear()
	cutins.clear()


# ---------------- QTE 期间 3D 角色蓄势与敲击动作联动 ----------------

## QTE 每拍开始时给施法者 (特别是云狐 + 车芸本体) 播明确的蓄势起势动作, 避免停在待机或回位末帧显得僵直
func _qte_pose_start(u, is_heal := false, beat_idx := 0) -> void:
	if u == null or u.actor == null:
		return
	var a = u.actor
	if int(u.member) == 1:
		# 云狐 (act_11): pose 20 (大幅蓄势起势, 无 xform 翻转) / pose 15 (聚气循环) 交替; 车芸本体同步挥手指挥 (pose 21)
		var q := 15 if (is_heal or beat_idx % 2 == 1) else 20
		if a.has_pose(q):
			a.play(q)
		elif a.has_pose(50):
			a.play(50)
		if u.figure and is_instance_valid(u.figure):
			var fq := 15 if is_heal else (21 if beat_idx % 2 == 0 else 20)
			if u.figure.has_pose(fq):
				u.figure.play(fq)
		return
	var q2 := 15 if (is_heal or beat_idx % 2 == 1) else 20
	if a.has_pose(q2):
		a.play(q2)
	elif a.has_pose(50):
		a.play(50)


## 敲中 QTE 瞬间: 角色做出干脆利落的蓄力前压/轻跃微动, 云狐同步小跃蓄扑 + 车芸挥手呼应
func _qte_pose_hit(u, is_perfect: bool, is_heal := false) -> void:
	if u == null or u.actor == null:
		return
	var a = u.actor
	if _qte_tween != null and _qte_tween.is_valid():
		_qte_tween.kill()
	# 贴身连招时锚定当前近身站位, 避免瞬移回后排原点
	var base_w: Vector3 = a.global_position if _in_melee_combo else bt.to_world(u.home)
	var fwd := Vector3(0.0, 0.24 if is_perfect else 0.10, 0.34 if not is_heal else 0.0)
	if int(u.member) == 1:
		fwd = Vector3(0.0, 0.32 if is_perfect else 0.14, 0.42 if not is_heal else 0.0)
		if is_perfect and a.has_pose(20):
			a.play(20)
		if u.figure and is_instance_valid(u.figure) and u.figure.has_pose(21):
			u.figure.play(21)
	_qte_tween = bt.create_tween()
	_qte_tween.tween_property(a, "global_position", base_w + fwd, 0.075).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_qte_tween.tween_property(a, "global_position", base_w, 0.11).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)


## QTE 结束前精准复位, 保证随后 AtkRunner 冲刺/位移轨迹与原版分毫不差
func _qte_pose_end(u) -> void:
	if _qte_tween != null and _qte_tween.is_valid():
		_qte_tween.kill()
	_qte_tween = null
	if u != null and u.actor != null and not _in_melee_combo:
		u.actor.global_position = bt.to_world(u.home)


# ---------------- 输入处理 (由 BattleHud._input 转发; 完整支持键鼠 + 手柄) ----------------

func handle_input(e: InputEvent) -> bool:
	if _guide_left > 0.0 and ((e is InputEventKey and e.pressed and not e.echo) or (e is InputEventMouseButton and e.pressed)):
		_guide_left = 0.0   # 任意输入立即收起提示卡, 不吃掉本次操作
	if qte_active and not qte_resolved:
		var hit_qte := false
		if e is InputEventKey and e.pressed and not e.echo and e.keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER, KEY_J, PAD_A]:
			hit_qte = true
		elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			hit_qte = true
		if hit_qte:
			_qte_pressed = true
			return true
	if def_active:
		if e is InputEventKey and e.pressed and not e.echo:
			if def_is_jump and e.keycode in [KEY_W, KEY_UP, KEY_SPACE, PAD_Y, PAD_A]:
				return trigger_input("jump")
			if not def_is_jump and e.keycode in [KEY_SPACE, PAD_LB, PAD_X]:
				return trigger_input("dodge")
			if not def_is_jump and e.keycode in [KEY_E, KEY_SHIFT, PAD_RB]:
				return trigger_input("parry")
		elif not def_is_jump and e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_RIGHT:
			return trigger_input("parry")
	return false


func trigger_input(kind: String) -> bool:
	if kind == "qte" and qte_active and not qte_resolved:
		_qte_pressed = true
		return true
	if not def_active or _action_cd > 0.0:
		return false
	if kind not in ["parry", "dodge", "jump"]:
		return false
	_action_kind = kind
	_action_t = _now()
	_action_cd = INPUT_COOLDOWN
	# 立刻给出轻量起手动作反馈 (不挡后续结算动作)
	if kind == "parry":
		game.play_sound(game.SFX_UI_SELECT)
		for u in def_targets:
			if u.actor and u.actor.has_pose(24):
				u.actor.play(24)
	elif kind == "jump":
		game.play_sound(516)
		for u in def_targets:
			_jump_visual(u, 1.30, 0.36)
	else:
		game.play_sound(516)
		for u in def_targets:
			_sidestep_visual(u, 45.0, 0.16)
	return true


# ---------------- 我方技能 / 普攻多拍 QTE ----------------

## 计算拍数: 普攻 1 拍; 绝技(sub 305)/全体/高消耗大招 3 拍; 其余进攻技能 2 拍; 进攻道具 1 拍; 回复/辅助技能 1 拍
func _qte_plan(rec: Dictionary, is_heal: bool) -> int:
	if is_heal:
		return 1
	if bool(rec.get("_normal", false)):
		return 1
	if int(rec.get("kind", 0)) == 2:   # 攻击道具保持 1 拍, 不拖节奏
		return 1
	var sub := int(rec.get("sub", 0))
	var cost: Dictionary = rec.get("cost", {})
	var max_c := maxi(int(cost.get("mp", 0)), int(cost.get("sp", 0)))
	if sub == 305 or int(rec.get("scope", 0)) == 1 or max_c >= 60:
		return 3
	return 2


func _refund_cost(u, rec: Dictionary, pct: float) -> String:
	if pct <= 0.0 or bool(rec.get("_normal", false)):
		return ""
	var cost: Dictionary = rec.get("cost", {})
	var mp_c := int(cost.get("mp", 0))
	var sp_c := int(cost.get("sp", 0))
	var parts: Array = []
	if mp_c > 0:
		var back := maxi(2, int(roundf(float(mp_c) * pct)))
		u.mp = mini(int(u.mp_max), int(u.mp) + back)
		bt.hud.pop(u, "mp", back)
		parts.append("灵+%d" % back)
	if sp_c > 0:
		var back_s := maxi(2, int(roundf(float(sp_c) * pct)))
		u.sp = mini(int(u.sp_max), int(u.sp) + back_s)
		bt.hud.pop(u, "sp", back_s)
		parts.append("体+%d" % back_s)
	return " ".join(parts)


func run_action_qte(u, rec: Dictionary, is_heal := false, targets: Array = []) -> void:
	qte_mult = 1.0
	qte_heal_mult = 1.0
	_qte_last_perfect = false
	_qte_custom_glyph = ""
	_qte_custom_tip = ""
	_qte_custom_title = ""
	_qte_elem_adv = {}
	if _in_counter or _in_followup or _in_synergy or u == null or not u.party or u.summon or bt.auto_pick():
		return
	# 回复/辅助只给技能 (kind==3) 弹 QTE, 吃普通草药不打扰
	if is_heal and int(rec.get("kind", 0)) != 3:
		return
	if not is_heal and not targets.is_empty():
		_qte_elem_adv = detect_elem_advantage(u, rec, targets)
	qte_mode = "heal" if is_heal else "atk"
	qte_beats = _qte_plan(rec, is_heal)
	qte_results = []
	for _i in qte_beats:
		qte_results.append("")
	qte_active = true
	var auto_qte: bool = game.battle_e33_auto_qte()
	var scale := 1.30 if game.battle_e33_relaxed() else 1.0
	var tree: SceneTree = bt.get_tree()
	var perfect_cnt := 0
	var good_cnt := 0
	for b in qte_beats:
		qte_beat_idx = b
		qte_t = 0.0
		_qte_pose_start(u, is_heal, b)
		# 多拍逐拍略加速, 敲起来更有鼓点节奏感
		qte_target = 0.48 if qte_beats == 1 else maxf(0.36, 0.46 - b * 0.04)
		qte_dur = qte_target + 0.22
		qte_grade = ""
		qte_resolved = false
		qte_resolve_t = 0.0
		_qte_pressed = false
		while qte_active:
			await tree.process_frame
			var dt := tree.root.get_process_delta_time()
			if not qte_resolved:
				qte_t += dt
				if auto_qte and qte_t >= qte_target:
					_qte_pressed = true
				if _qte_pressed:
					_qte_pressed = false
					stat_qte_total += 1
					var diff := absf(qte_t - qte_target)
					if diff <= 0.085 * scale:
						qte_grade = "perfect"
						perfect_cnt += 1
						stat_qte_perf += 1
						game.play_sound(553 if not is_heal else 521, 1.0 + float(b) * 0.08)
						_qte_pose_hit(u, true, is_heal)
						var pcol: Color = JADE_BRIGHT if is_heal else (_qte_elem_adv.col if bool(_qte_elem_adv.get("adv", false)) else GOLD_BRIGHT)
						bursts.append({"pos": Vector2(400.0, 350.0), "col": pcol, "t": 0.0, "dur": 0.36, "parry": true})
						spawn_sparks(Vector2(400.0, 350.0), pcol, 26, 520.0)
						spawn_slash(Vector2(400.0, 350.0), -0.45 + b * 0.62, 310.0, pcol, 0.34, 15.0)
						trigger_speedlines(pcol, 0.38, 0.95)
						trigger_flash(Color(pcol.r, pcol.g, pcol.b, 0.20), 0.15)
						zoom_punch(1.4, -2.0 if b % 2 == 0 else 2.0)
					elif diff <= 0.175 * scale:
						qte_grade = "good"
						good_cnt += 1
						game.play_sound(game.SFX_UI_OK)
						_qte_pose_hit(u, false, is_heal)
						var gcol := JADE_HEAL if is_heal else GOLD
						bursts.append({"pos": Vector2(400.0, 350.0), "col": gcol, "t": 0.0, "dur": 0.26, "parry": false})
						spawn_sparks(Vector2(400.0, 350.0), gcol, 12, 360.0)
					else:
						qte_grade = "miss"
					qte_results[b] = qte_grade
					qte_resolved = true
					qte_resolve_t = 0.0
				elif qte_t >= qte_dur:
					stat_qte_total += 1
					qte_grade = "miss"
					qte_results[b] = "miss"
					qte_resolved = true
					qte_resolve_t = 0.10
			else:
				qte_resolve_t += dt
				var hold := 0.11 if b < qte_beats - 1 else 0.18
				if qte_resolve_t >= hold:
					break
	qte_active = false
	_qte_pose_end(u)
	# 汇总多拍结果并给奖励与横幅
	if is_heal:
		if perfect_cnt > 0:
			qte_heal_mult = 1.25
			_qte_last_perfect = true
			u.juji = mini(100, int(u.juji) + 10)
			add_synergy(12.0)
			var rf := _refund_cost(u, rec, 0.15)
			var sub := "效用 125%  ·  蓄劲 +10" + ("  ·  " + rf if rf != "" else "")
			add_banner("济 · 极", sub, JADE_BRIGHT, 0.78, false)
		elif good_cnt > 0:
			qte_heal_mult = 1.12
			u.juji = mini(100, int(u.juji) + 5)
			add_synergy(6.0)
			add_banner("济 · 润", "效用 112%  ·  蓄劲 +5", JADE_HEAL, 0.65, false)
		return
	var all_perf := perfect_cnt == qte_beats
	_qte_last_perfect = all_perf
	var has_elem := bool(_qte_elem_adv.get("adv", false))
	var elem_tag := "  ·  %s行破阵!" % str(_qte_elem_adv.get("name", "")) if has_elem else ""
	var elem_col: Color = _qte_elem_adv.col if has_elem else GOLD_BRIGHT
	if qte_beats == 1:
		if perfect_cnt == 1:
			qte_mult = 1.35
			u.juji = mini(100, int(u.juji) + 12)
			add_synergy(12.0)
			add_banner("破 · 极", "威力 135%  ·  蓄劲 +12" + elem_tag, elem_col, 0.78, false)
			hitstop(0.045, true)
		elif good_cnt == 1:
			qte_mult = 1.15
			u.juji = mini(100, int(u.juji) + 5)
			add_synergy(6.0)
			add_banner("劲", "威力 115%  ·  蓄劲 +5", GOLD, 0.60, false)
	elif qte_beats == 2:
		if all_perf:
			qte_mult = 1.45
			u.juji = mini(100, int(u.juji) + 16)
			add_synergy(18.0)
			var rf2 := _refund_cost(u, rec, 0.15)
			var sub2 := "威力 145%  ·  蓄劲 +16" + ("  ·  " + rf2 if rf2 != "" else "") + elem_tag
			add_banner("二连 · 破极", sub2, elem_col, 0.85, false)
			hitstop(0.052, true)
		elif perfect_cnt + good_cnt > 0:
			qte_mult = 1.0 + perfect_cnt * 0.18 + good_cnt * 0.09
			var j2 := perfect_cnt * 7 + good_cnt * 4
			u.juji = mini(100, int(u.juji) + j2)
			add_synergy(10.0)
			add_banner("连 劲", "威力 %d%%  ·  蓄劲 +%d" % [int(roundf(qte_mult * 100.0)), j2], GOLD, 0.68, false)
	else:
		if all_perf:
			qte_mult = 1.60
			u.juji = mini(100, int(u.juji) + 22)
			add_synergy(24.0)
			var rf3 := _refund_cost(u, rec, 0.20)
			var sub3 := "威力 160%  ·  蓄劲 +22" + ("  ·  " + rf3 if rf3 != "" else "") + elem_tag
			add_banner("三连 · 破极", sub3, elem_col, 0.92, false)
			hitstop(0.060, true)
		elif perfect_cnt + good_cnt > 0:
			qte_mult = 1.0 + perfect_cnt * 0.16 + good_cnt * 0.08
			var j3 := perfect_cnt * 6 + good_cnt * 3
			u.juji = mini(100, int(u.juji) + j3)
			add_synergy(12.0)
			add_banner("连 劲", "威力 %d%%  ·  蓄劲 +%d" % [int(roundf(qte_mult * 100.0)), j3], GOLD, 0.72, false)


## 普攻命中后的「连招派生 QTE」: stage=1 二段追击「追」, stage=2 三段绝杀终连「绝」
func run_followup_qte(u, stage: int) -> String:
	if _in_counter or _in_synergy or u == null or not u.party or u.summon or bt.auto_pick():
		return "miss"
	var is_fin := stage >= 2
	qte_mode = "finisher" if is_fin else "followup"
	qte_beats = 1
	qte_beat_idx = 0
	qte_results = [""]
	_qte_custom_glyph = "绝" if is_fin else "追"
	_qte_custom_title = "绝杀终连 · 三段" if is_fin else "连招派生 · 二段"
	_qte_custom_tip = "[Space / 左键] 绝杀拍！" if is_fin else "[Space / 左键] 追击连招！"
	qte_active = true
	qte_t = 0.0
	qte_target = 0.38 if is_fin else 0.44
	qte_dur = qte_target + 0.19
	qte_grade = ""
	qte_resolved = false
	qte_resolve_t = 0.0
	_qte_pressed = false
	var auto_qte: bool = game.battle_e33_auto_qte()
	var scale := 1.30 if game.battle_e33_relaxed() else 1.0
	var tree: SceneTree = bt.get_tree()
	_qte_pose_start(u, false, stage - 1)
	game.play_sound(527 if is_fin else game.SFX_UI_SELECT)
	while qte_active:
		await tree.process_frame
		var dt := tree.root.get_process_delta_time()
		if not qte_resolved:
			qte_t += dt
			if auto_qte and qte_t >= qte_target:
				_qte_pressed = true
			if _qte_pressed:
				_qte_pressed = false
				stat_qte_total += 1
				var diff := absf(qte_t - qte_target)
				if diff <= 0.088 * scale:
					qte_grade = "perfect"
					stat_qte_perf += 1
					game.play_sound(553, 1.0 + float(stage) * 0.10)
					_qte_pose_hit(u, true, false)
					var fcol := VERMILION if is_fin else GOLD_BRIGHT
					bursts.append({"pos": Vector2(400.0, 350.0), "col": fcol, "t": 0.0, "dur": 0.40, "parry": true})
					spawn_sparks(Vector2(400.0, 350.0), fcol, 34 if is_fin else 24, 580.0)
					spawn_slash(Vector2(400.0, 350.0), -0.35 if is_fin else 0.42, 420.0 if is_fin else 320.0, fcol, 0.38, 18.0 if is_fin else 14.0)
					if is_fin:
						spawn_slash(Vector2(400.0, 350.0), 0.52, 420.0, GOLD_BRIGHT, 0.38, 14.0)
					trigger_speedlines(fcol, 0.48 if is_fin else 0.36, 1.25 if is_fin else 0.95)
					trigger_flash(Color(fcol.r, fcol.g, fcol.b, 0.26 if is_fin else 0.18), 0.18)
					zoom_punch(2.0 if is_fin else 1.4, -3.2 if is_fin else -2.0)
				elif diff <= 0.175 * scale:
					qte_grade = "good"
					game.play_sound(game.SFX_UI_OK)
					_qte_pose_hit(u, false, false)
					bursts.append({"pos": Vector2(400.0, 350.0), "col": GOLD, "t": 0.0, "dur": 0.24, "parry": false})
					spawn_sparks(Vector2(400.0, 350.0), GOLD, 12, 360.0)
				else:
					qte_grade = "miss"
				qte_results[0] = qte_grade
				qte_resolved = true
				qte_resolve_t = 0.0
			elif qte_t >= qte_dur:
				stat_qte_total += 1
				qte_grade = "miss"
				qte_results[0] = "miss"
				qte_resolved = true
				qte_resolve_t = 0.08
		else:
			qte_resolve_t += dt
			if qte_resolve_t >= (0.14 if qte_grade != "miss" else 0.08):
				break
	qte_active = false
	_qte_pose_end(u)
	_qte_custom_glyph = ""
	_qte_custom_tip = ""
	_qte_custom_title = ""
	return qte_grade


func begin_followup(u, target, stage: int, grade: String) -> void:
	_in_followup = true
	if stage >= 2:
		_followup_mult = 1.35 if grade == "perfect" else 1.05
		u.juji = mini(100, int(u.juji) + 15)
		add_synergy(18.0)
		if target and not target.dead:
			target.knock = int(target.knock) + 240
		set_letterbox(true)
		hitstop(0.070, true)
		trigger_speedlines(VERMILION, 0.70, 1.35)
		trigger_flash(Color(1.0, 0.38, 0.18, 0.24), 0.22)
		spawn_cutin([int(u.member)], "绝 杀 · 终 连", "%s 三段终结 · 威力 %d%% · 行动击退" % [u.name, int(roundf(_followup_mult * 100.0))], VERMILION, 1.05)
	else:
		_followup_mult = 0.92 if grade == "perfect" else 0.75
		u.juji = mini(100, int(u.juji) + 10)
		add_synergy(12.0)
		if target and not target.dead:
			target.knock = int(target.knock) + 120
		hitstop(0.042, false)
		trigger_speedlines(GOLD_BRIGHT, 0.42, 0.95)
		add_banner("连 招 · 二 段", "%s 乘势追击 · 蓄劲 +10" % u.name, GOLD_BRIGHT, 0.72, false)


func end_followup() -> void:
	_in_followup = false
	_followup_mult = 1.0
	set_letterbox(false)


## 合击技单拍接力 QTE (配合每段角色特写)
func run_synergy_beat(u, title: String, glyph: String, step_idx: int, total_steps: int, is_heal := false) -> String:
	if u == null or bt.auto_pick():
		return "perfect"
	qte_mode = "heal" if is_heal else "synergy"
	qte_beats = total_steps
	qte_beat_idx = step_idx
	if step_idx == 0 or qte_results.size() != total_steps:
		qte_results = []
		for _i in total_steps:
			qte_results.append("")
	_qte_custom_glyph = glyph
	_qte_custom_title = "%s · %s" % [title, u.name]
	_qte_custom_tip = "[Space / 左键] 合击接力 (%d/%d)" % [step_idx + 1, total_steps]
	qte_active = true
	qte_t = 0.0
	qte_target = maxf(0.38, 0.48 - step_idx * 0.04)
	qte_dur = qte_target + 0.22
	qte_grade = ""
	qte_resolved = false
	qte_resolve_t = 0.0
	_qte_pressed = false
	var auto_qte: bool = game.battle_e33_auto_qte()
	var scale := 1.30 if game.battle_e33_relaxed() else 1.0
	var tree: SceneTree = bt.get_tree()
	_qte_pose_start(u, is_heal, step_idx)
	game.play_sound(527)
	while qte_active:
		await tree.process_frame
		var dt := tree.root.get_process_delta_time()
		if not qte_resolved:
			qte_t += dt
			if auto_qte and qte_t >= qte_target:
				_qte_pressed = true
			if _qte_pressed:
				_qte_pressed = false
				stat_qte_total += 1
				var diff := absf(qte_t - qte_target)
				if diff <= 0.095 * scale:
					qte_grade = "perfect"
					stat_qte_perf += 1
					game.play_sound(553 if not is_heal else 521, 1.0 + float(step_idx) * 0.09)
					_qte_pose_hit(u, true, is_heal)
					var scol := JADE_BRIGHT if is_heal else VERMILION
					bursts.append({"pos": Vector2(400.0, 350.0), "col": scol, "t": 0.0, "dur": 0.42, "parry": true})
					spawn_sparks(Vector2(400.0, 350.0), GOLD_BRIGHT if not is_heal else JADE_BRIGHT, 34, 580.0)
					spawn_slash(Vector2(400.0, 350.0), -0.50 + step_idx * 0.55, 440.0, scol, 0.38, 18.0)
					trigger_speedlines(scol, 0.48, 1.30)
					trigger_flash(Color(scol.r, scol.g, scol.b, 0.25), 0.18)
					zoom_punch(1.8, -3.0 if step_idx % 2 == 0 else 3.0)
				elif diff <= 0.185 * scale:
					qte_grade = "good"
					game.play_sound(game.SFX_UI_OK)
					_qte_pose_hit(u, false, is_heal)
					bursts.append({"pos": Vector2(400.0, 350.0), "col": JADE_HEAL if is_heal else GOLD, "t": 0.0, "dur": 0.26, "parry": false})
					spawn_sparks(Vector2(400.0, 350.0), GOLD, 14, 380.0)
				else:
					qte_grade = "miss"
				qte_results[step_idx] = qte_grade
				qte_resolved = true
				qte_resolve_t = 0.0
			elif qte_t >= qte_dur:
				stat_qte_total += 1
				qte_grade = "miss"
				qte_results[step_idx] = "miss"
				qte_resolved = true
				qte_resolve_t = 0.10
		else:
			qte_resolve_t += dt
			if qte_resolve_t >= 0.16:
				break
	qte_active = false
	_qte_pose_end(u)
	_qte_custom_glyph = ""
	_qte_custom_tip = ""
	_qte_custom_title = ""
	return qte_grade


func begin_synergy(mult: float) -> void:
	_in_synergy = true
	_synergy_mult = mult


func end_synergy() -> void:
	_in_synergy = false
	_synergy_mult = 1.0


func consume_attack_mult(att) -> float:
	if _in_synergy and att and att.party:
		return _synergy_mult
	if _in_followup and att and att.party:
		return _followup_mult
	if _in_counter and att and att.party:
		var base_c := (1.70 if int(att.member) == 2 else 1.55) if _counter_is_jump else (1.65 if int(att.member) == 2 else 1.45)
		return base_c + _coop_bonus
	if att and att.party:
		return qte_mult
	return 1.0


func consume_heal_mult(att) -> float:
	if att and att.party:
		return qte_heal_mult
	return 1.0


## 计算本次我方命中敌方时叠加的破势值 (完美 QTE / 绝杀 / 反击 / 合击 / 五行克制 均有大幅加成)
func calc_break_gain(att, t, rec: Dictionary) -> float:
	if att == null or not att.party or t == null or t.party:
		return 0.0
	var gain := 10.0
	if _in_synergy:
		gain = 36.0
	elif _in_counter:
		gain = 48.0 if _coop_bonus > 0.0 else 34.0
	elif _in_followup:
		gain = 36.0 if _followup_mult >= 1.2 else 22.0
	elif _qte_last_perfect:
		gain = 20.0 + float(qte_beats) * 7.0
	var ea := detect_elem_advantage(att, rec, [t])
	if bool(ea.get("adv", false)):
		gain *= 2.0
	return gain


func reset_attack_mult() -> void:
	qte_mult = 1.0
	qte_heal_mult = 1.0
	_qte_elem_adv = {}


# ---------------- 敌方攻击即时防御 (闪避 / 格挡 / 预警) ----------------

func _is_jump_attack(rec: Dictionary, targets: Array) -> bool:
	if _args().has("--e33-force-jump"):
		return true
	if targets.size() >= 2 or int(rec.get("scope", 0)) == 1:
		return true
	var nm := str(rec.get("name", ""))
	if nm != "" and not bool(rec.get("_normal", false)):
		for kw in JUMP_KWS:
			if nm.contains(kw):
				return true
	return false


func begin_defense(att, targets: Array, rec: Dictionary = {}) -> void:
	def_active = false
	def_is_jump = false
	def_attacker = null
	def_targets.clear()
	parry_hits.clear()
	jump_hits.clear()
	took_hits.clear()
	warnings.clear()
	_action_kind = ""
	_action_t = -10.0
	_action_cd = 0.0
	parry_streak = 0
	if _in_counter or att == null or att.party or bt.auto_pick():
		return
	for t in targets:
		if _unit_controllable(t):
			def_targets.append(t)
	if def_targets.is_empty():
		return
	def_active = true
	def_attacker = att
	def_is_jump = _is_jump_attack(rec, def_targets)
	if def_is_jump:
		# 跳跃技起手即亮金色「跃」字预警并响提示音
		game.play_sound(527)
		for t in def_targets:
			warnings.append({"unit": t, "rem": 0.48, "total": 0.48, "jump": true})


## 由 AtkRunner 在 pose 即将抵达 'd' 记号前提前调用 (自动覆盖全游戏怪物)
func warn_hit(t, rem: float) -> void:
	if not def_active or not def_targets.has(t):
		return
	if rem > WARN_LEAD or rem < 0.0:
		return
	for w in warnings:
		if w.unit == t and absf(float(w.rem) - rem) < 0.20:
			w.rem = rem
			return
	warnings.append({"unit": t, "rem": rem, "total": maxf(rem, 0.22)})
	game.play_sound(game.SFX_UI_SELECT)


## 在 Battle.apply_settle 扣血前拦截: 返回 true 表示本次攻击被格挡或闪避, 完全免伤
func try_defend(att, t, rec: Dictionary) -> bool:
	if not def_active or att == null or att.party or not def_targets.has(t):
		return false
	# 只拦截敌方伤害/有害攻击 (忽略纯补血)
	var sub := int(rec.get("sub", 0))
	if not rec.get("_normal", false) and sub in [202, 302]:
		return false
	var now := _now()
	var elapsed := now - _action_t
	var scale := 1.45 if game.battle_e33_relaxed() else 1.0
	var auto_p := _args().has("--e33-auto-parry")
	var auto_d := _args().has("--e33-auto-dodge")
	var auto_j := _args().has("--e33-auto-jump")
	if def_is_jump:
		# 跳跃技: 必须纵身跃起躲避 (宽松模式 1.45× 窗口)
		if auto_j or (_action_kind == "jump" and elapsed >= 0.0 and elapsed <= JUMP_WINDOW * scale):
			jump_hits[t] = int(jump_hits.get(t, 0)) + 1
			_on_jump_success(t)
			return true
		took_hits[t] = int(took_hits.get(t, 0)) + 1
		return false
	var pwin := (PARRY_WINDOW_SHI if int(t.member) == 2 else PARRY_WINDOW) * scale
	# 1. 完美格挡判定
	if auto_p or (_action_kind == "parry" and elapsed >= 0.0 and elapsed <= pwin):
		parry_hits[t] = int(parry_hits.get(t, 0)) + 1
		_on_parry_success(t)
		return true
	# 2. 闪避 / 极闪判定
	if auto_d or (_action_kind == "dodge" and elapsed >= 0.0 and elapsed <= DODGE_WINDOW * scale):
		var perfect := auto_d or elapsed <= PERFECT_DODGE * scale
		_on_dodge_success(t, perfect)
		return true
	# 3. 没按中 → 正常吃伤害
	took_hits[t] = int(took_hits.get(t, 0)) + 1
	return false


func _on_jump_success(t) -> void:
	stat_jump += 1
	game.play_sound(516)
	_jump_visual(t, 1.45, 0.42)
	var sp := _unit_screen(t)
	bursts.append({"pos": sp, "col": GOLD_BRIGHT, "t": 0.0, "dur": 0.44, "parry": true})
	spawn_sparks(sp, GOLD_BRIGHT, 18, 420.0)
	var j_gain := 20 if int(t.member) == 1 else 15
	t.juji = mini(100, int(t.juji) + j_gain)
	# 全体同跃时避免叠三条横幅与重复刷满气势
	for b in banners:
		if str(b.text) == "腾  跃" and float(b.t) < 0.15:
			return
	spawn_slash(Vector2(400.0, 340.0), -0.10, 560.0, GOLD_BRIGHT, 0.34, 14.0)
	trigger_speedlines(GOLD_BRIGHT, 0.40, 1.0)
	trigger_flash(Color(1.0, 0.90, 0.55, 0.20), 0.15)
	zoom_punch(1.2, -2.0)
	add_synergy(20.0)
	add_banner("腾  跃", "蓄劲 +%d  ·  凌空反劈就绪" % j_gain, GOLD_BRIGHT, 0.80, false)


func _jump_visual(u, height: float, dur: float) -> void:
	if u == null or u.actor == null:
		return
	var a = u.actor
	var home_w: Vector3 = bt.to_world(u.home)
	var peak_w := home_w + Vector3(0.0, height, 0.0)
	var tw: Tween = bt.create_tween()
	tw.tween_property(a, "global_position", peak_w, dur * 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(a, "global_position", home_w, dur * 0.58).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


func _on_parry_success(t) -> void:
	parry_streak += 1
	stat_parry += 1
	var pitch := 1.0 + minf(float(parry_streak - 1), 5.0) * 0.09
	game.play_sound(553, pitch)   # 清脆剑刃相击「铿！」, 连弹音阶逐段升高
	if t.actor and t.actor.has_pose(24):
		t.actor.play(24)
	hitstop(0.065, true)
	var sp := _unit_screen(t)
	bursts.append({"pos": sp, "col": GOLD_BRIGHT, "t": 0.0, "dur": 0.48, "parry": true})
	spawn_sparks(sp, GOLD_BRIGHT, 34 + mini(parry_streak, 4) * 6, 600.0)
	spawn_slash(sp, -0.58 + float(parry_streak % 2) * 1.1, 320.0, GOLD_BRIGHT, 0.36, 16.0)
	spawn_slash(sp, 0.58, 260.0, PAPER, 0.30, 10.0)
	trigger_speedlines(GOLD_BRIGHT, 0.46, 1.15 + float(parry_streak - 1) * 0.15)
	trigger_flash(Color(1.0, 0.92, 0.65, 0.28), 0.18)
	zoom_punch(1.6 + minf(float(parry_streak - 1), 4.0) * 0.35, 3.0 if parry_streak % 2 == 1 else -3.0)
	# 格挡瞬间也会直接震荡敌方架势 (+18 破势)
	if def_attacker and not def_attacker.dead:
		add_break(def_attacker, 18.0)
	# 三主角差异化资源回报
	var j_gain := 24 if int(t.member) == 1 else (18 if int(t.member) == 2 else 14)
	t.juji = mini(100, int(t.juji) + j_gain)
	var mp_gain := 0
	var sp_gain := 0
	if int(t.member) == 3:
		mp_gain = maxi(8, int(t.mp_max * 0.16))
	elif int(t.member) == 2:
		mp_gain = maxi(4, int(t.mp_max * 0.08))
		sp_gain = maxi(6, int(t.sp_max * 0.10))
	else:
		sp_gain = maxi(6, int(t.sp_max * 0.08))
	if mp_gain > 0:
		t.mp = mini(int(t.mp_max), int(t.mp) + mp_gain)
		bt.hud.pop(t, "mp", mp_gain)
	if sp_gain > 0:
		t.sp = mini(int(t.sp_max), int(t.sp) + sp_gain)
		bt.hud.pop(t, "sp", sp_gain)
	add_synergy(22.0)
	var sub := "蓄劲 +%d" % j_gain
	if mp_gain > 0:
		sub += "  ·  灵力 +%d" % mp_gain
	elif sp_gain > 0:
		sub += "  ·  体力 +%d" % sp_gain
	var title := "格  挡" if parry_streak == 1 else ("连 挡 ×%d" % parry_streak if parry_streak <= 3 else "神 挡 ×%d" % parry_streak)
	add_banner(title, sub, GOLD_BRIGHT, 0.85, false)


func _on_dodge_success(t, perfect: bool) -> void:
	stat_dodge += 1
	game.play_sound(516)
	_sidestep_visual(t, 82.0, 0.24)
	var sp := _unit_screen(t)
	bursts.append({"pos": sp, "col": CYAN_DODGE if not perfect else GOLD, "t": 0.0, "dur": 0.34, "parry": false})
	if perfect:
		add_synergy(12.0)
		var j_gain := 12 if int(t.member) == 1 else (8 if int(t.member) == 2 else 6)
		t.juji = mini(100, int(t.juji) + j_gain)
		var sub := "蓄劲 +%d" % j_gain
		if int(t.member) == 3:
			var mg := maxi(5, int(t.mp_max * 0.08))
			t.mp = mini(int(t.mp_max), int(t.mp) + mg)
			bt.hud.pop(t, "mp", mg)
			sub += "  ·  灵力 +%d" % mg
		add_banner("极  闪", sub, CYAN_DODGE, 0.72, false)
	else:
		add_synergy(5.0)
		add_banner("闪  避", "身法避开", PAPER, 0.58, false)


func _sidestep_visual(u, dist: float, dur: float) -> void:
	if u == null or u.actor == null:
		return
	var a = u.actor
	var side := -1.0 if int(u.member) == 3 else 1.0
	var home_w: Vector3 = bt.to_world(u.home)
	var off_w := home_w + Vector3(side * dist * 0.01, 0.0, -0.35)
	var tw: Tween = bt.create_tween()
	tw.tween_property(a, "global_position", off_w, dur * 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(a, "global_position", home_w, dur * 0.65).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)


## 结束本轮防守, 返回 {kind: "parry"|"jump", units: [...], coop: bool}
## 全体技下 ≥2 人共同完美格挡/腾跃时自动升级为「全队协同反击」!
func end_defense() -> Dictionary:
	var out := {"kind": "", "units": [], "coop": false}
	if def_active and def_attacker != null and not def_attacker.dead and not def_attacker.absent:
		if def_is_jump:
			for t in def_targets:
				if int(jump_hits.get(t, 0)) > 0 and int(took_hits.get(t, 0)) == 0 and _unit_controllable(t):
					out.kind = "jump"
					(out.units as Array).append(t)
		else:
			for t in def_targets:
				if int(parry_hits.get(t, 0)) > 0 and int(took_hits.get(t, 0)) == 0 and _unit_controllable(t):
					out.kind = "parry"
					(out.units as Array).append(t)
	out.coop = (out.units as Array).size() >= 2
	def_active = false
	def_is_jump = false
	warnings.clear()
	return out


func begin_counter(u, att, is_jump := false, coop_idx := -1, coop_total := 1, all_members: Array = []) -> void:
	_in_counter = true
	_counter_is_jump = is_jump
	_coop_bonus = 0.20 if coop_total >= 2 else 0.0
	set_letterbox(true)
	game.play_sound(553)
	if coop_total >= 2:
		if coop_idx <= 0:
			hitstop(0.090, true)
			add_synergy(25.0)
			var ms: Array = all_members if not all_members.is_empty() else [int(u.member)]
			var ccol := GOLD_BRIGHT if is_jump else VERMILION
			trigger_speedlines(ccol, 0.85, 1.45)
			trigger_flash(Color(ccol.r, ccol.g, ccol.b, 0.28), 0.22)
			spawn_slash(Vector2(400.0, 290.0), -0.32, 680.0, ccol, 0.44, 22.0)
			spawn_slash(Vector2(400.0, 290.0), 0.38, 620.0, GOLD_BRIGHT, 0.40, 16.0)
			spawn_sparks(Vector2(400.0, 290.0), GOLD_BRIGHT, 46, 660.0)
			zoom_punch(2.2, -3.8)
			if is_jump:
				spawn_cutin(ms, "全 军 凌 空 破", "%d人协同腾跃反杀 · 威力 +20%% · 强力击退" % coop_total, GOLD_BRIGHT, 1.25)
			else:
				var title := "三 才 齐 反" if coop_total >= 3 else "协 同 破 招"
				spawn_cutin(ms, title, "%d人合力反击 · 威力 +20%% · 强力击退" % coop_total, VERMILION, 1.25)
			if att and not att.dead:
				att.knock = int(att.knock) + 450
		else:
			hitstop(0.045, false)
			spawn_slash(Vector2(400.0, 300.0), -0.45 + coop_idx * 0.75, 420.0, GOLD_BRIGHT, 0.30, 14.0)
			spawn_sparks(Vector2(400.0, 300.0), GOLD_BRIGHT, 18, 480.0)
			zoom_punch(1.2, 2.2 if coop_idx % 2 == 1 else -2.2)
		return
	hitstop(0.080, true)
	var scol := GOLD_BRIGHT if is_jump else VERMILION
	trigger_speedlines(scol, 0.65, 1.25)
	trigger_flash(Color(scol.r, scol.g, scol.b, 0.24), 0.20)
	spawn_slash(Vector2(400.0, 290.0), -0.38, 560.0, scol, 0.40, 18.0)
	spawn_sparks(Vector2(400.0, 290.0), GOLD_BRIGHT, 36, 580.0)
	zoom_punch(2.0, -3.2)
	if is_jump:
		var jp := 170 if int(u.member) == 2 else 155
		spawn_cutin([int(u.member)], "凌 空 反 劈", "%s 腾跃反击 · 威力 %d%%" % [u.name, jp], GOLD_BRIGHT, 1.05)
		if att and not att.dead:
			att.knock = int(att.knock) + 320
	else:
		var mult_pct := 165 if int(u.member) == 2 else 145
		spawn_cutin([int(u.member)], "破 招 反 击", "%s 乘势反打 · 威力 %d%%" % [u.name, mult_pct], VERMILION, 1.05)
		if att and not att.dead:
			att.knock = int(att.knock) + 280   # 强力击退行动条 (可直接打断吟咒)


func end_counter() -> void:
	_in_counter = false
	_counter_is_jump = false
	_coop_bonus = 0.0
	set_letterbox(false)


func add_banner(text: String, sub: String, col: Color, dur := 0.85, big := false) -> void:
	banners.append({"text": text, "sub": sub, "col": col, "t": 0.0, "dur": dur, "big": big})


func _unit_screen(u) -> Vector2:
	if u and u.actor and bt.has_method("screen_pos"):
		return bt.screen_pos(u.actor.global_position + Vector3(0.0, 1.1, 0.0))
	return Vector2(400.0, 320.0)


# ---------------- 古风视觉渲染 (由 BattleHudE33 调用) ----------------

func _rot_diamond(c: Control, ctr: Vector2, r: float, rot: float, fill: Color, border: Color, bw := 1.8) -> void:
	var pts := PackedVector2Array()
	for k in 4:
		var a := rot + k * PI * 0.5
		pts.append(ctr + Vector2(cos(a), sin(a)) * r)
	if fill.a > 0.01:
		c.draw_colored_polygon(pts, fill)
	if bw > 0.0 and border.a > 0.01:
		c.draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]), border, bw, true)


func _diamond(c: Control, ctr: Vector2, r: float, fill: Color, border: Color, bw := 1.8) -> void:
	var pts := PackedVector2Array([
		ctr + Vector2(0, -r), ctr + Vector2(r, 0), ctr + Vector2(0, r), ctr + Vector2(-r, 0)
	])
	if fill.a > 0.01:
		c.draw_colored_polygon(pts, fill)
	if bw > 0.0 and border.a > 0.01:
		c.draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]), border, bw, true)


func _str(c: Control, s: String, pos: Vector2, size: int, col: Color, center := true, menu_font := true) -> void:
	var f: Font = game.font_menu if menu_font and game.font_menu else game.font_body
	var w := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var x := pos.x - (w * 0.5 if center else 0.0)
	var y := pos.y + size * 0.85
	c.draw_string_outline(f, Vector2(x, y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 4, Color(0.04, 0.03, 0.02, 0.92 * col.a))
	c.draw_string(f, Vector2(x, y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


func draw(c: Control) -> void:
	_draw_domain(c)
	_draw_letterbox(c)
	_draw_speedlines(c)
	_draw_warnings(c)
	_draw_bursts(c)
	_draw_slashes(c)
	_draw_sparks(c)
	if qte_active:
		_draw_qte(c)
	if def_active:
		_draw_def_prompt(c)
	_draw_cutins(c)
	_draw_banners(c)
	_draw_guide_card(c)
	_draw_hurt_vignette(c)
	_draw_flash(c)


## 合体技专属「水墨玄暗结界 + 三层旋转古铜太极八卦大法阵」
func _draw_domain(c: Control) -> void:
	if _domain <= 0.01:
		return
	var rx := float(game.ui_dx())
	var x0 := -rx - 20.0
	var vw := 840.0 + rx * 2.0
	# 四周压暗水墨暗场 (中间透亮凸显角色与 3D 华丽光效!)
	c.draw_rect(Rect2(x0, 0.0, vw, 600.0), Color(0.025, 0.016, 0.014, 0.28 * _domain))
	for i in 5:
		var band := 24.0
		var ba := 0.26 * _domain * (1.0 - float(i) / 5.0)
		var vc := Color(0.02, 0.012, 0.010, ba)
		c.draw_rect(Rect2(x0, i * band, vw, band), vc)
		c.draw_rect(Rect2(x0, 600.0 - (i + 1) * band, vw, band), vc)
		c.draw_rect(Rect2(x0 + i * band, 0.0, band, 600.0), vc)
		c.draw_rect(Rect2(x0 + vw - (i + 1) * band, 0.0, band, 600.0), vc)
	# 画面中央后景缓慢旋转的三层古铜八卦星阵 (随 QTE 敲中逐层点亮!)
	var ctr := Vector2(400.0, 292.0)
	var col := _domain_col
	var base_a := 0.30 * _domain + float(_domain_stage) * 0.10 * _domain
	var r1 := 148.0 * (0.75 + 0.25 * _domain)
	var r2 := 204.0 * (0.75 + 0.25 * _domain)
	var spin := _fx_time * (0.55 + float(_domain_stage) * 0.22)
	# 第一层: 内环古铜八芒星阵
	c.draw_arc(ctr, r1, 0.0, TAU, 48, Color(GOLD.r, GOLD.g, GOLD.b, base_a), 1.8, true)
	_rot_diamond(c, ctr, r1, spin, Color(0, 0, 0, 0), Color(GOLD_BRIGHT.r, GOLD_BRIGHT.g, GOLD_BRIGHT.b, base_a * 0.85), 1.5)
	_rot_diamond(c, ctr, r1, spin + PI * 0.25, Color(0, 0, 0, 0), Color(col.r, col.g, col.b, base_a * 0.75), 1.5)
	# 第二层: 八卦乾坤卦象刻度 (每 45° 一组三爻短横线)
	for g in 8:
		var ang := -spin * 0.65 + g * PI * 0.25
		var dir := Vector2(cos(ang), sin(ang))
		var tanv := Vector2(-dir.y, dir.x)
		var lit := _domain_stage >= 1
		var gc := Color(GOLD_BRIGHT.r, GOLD_BRIGHT.g, GOLD_BRIGHT.b, base_a * (1.25 if lit else 0.75))
		for bar in 3:
			var rr := r1 + 14.0 + float(bar) * 8.0
			var mid := ctr + dir * rr
			if ((g + bar) % 2) == 0:
				c.draw_line(mid - tanv * 14.0, mid + tanv * 14.0, gc, 2.0, true)
			else:
				c.draw_line(mid - tanv * 14.0, mid - tanv * 3.5, gc, 2.0, true)
				c.draw_line(mid + tanv * 3.5, mid + tanv * 14.0, gc, 2.0, true)
	# 第三层: 外环流光金圈 + 蓄满炽焰外星
	if _domain_stage >= 2:
		var a2 := clampf(base_a * 1.15, 0.0, 0.72)
		c.draw_arc(ctr, r2, 0.0, TAU, 56, Color(col.r, col.g, col.b, a2), 2.2, true)
		_rot_diamond(c, ctr, r2, -spin * 0.8, Color(0, 0, 0, 0), Color(GOLD_BRIGHT.r, GOLD_BRIGHT.g, GOLD_BRIGHT.b, a2 * 0.8), 1.8)
	if _domain_stage >= 3:
		var pulse := 0.70 + 0.30 * absf(sin(_fx_time * 8.0))
		c.draw_arc(ctr, r2 + 12.0, 0.0, TAU, 56, Color(1.0, 0.88, 0.48, 0.42 * _domain * pulse), 2.8, true)


## 吃伤时的暗红水墨四边反差闪光 (中间完全透亮, 仅四边暗红震慑)
func _draw_hurt_vignette(c: Control) -> void:
	if _hurt_dur <= 0.0:
		return
	var k := clampf(_hurt_t / _hurt_dur, 0.0, 1.0)
	var a := 0.48 * pow(1.0 - k, 1.4)
	if a <= 0.01:
		return
	var rx := float(game.ui_dx())
	var x0 := -rx
	var vw := 800.0 + rx * 2.0
	for i in 4:
		var band := 16.0
		var ba := a * (1.0 - float(i) / 4.0)
		var col := Color(0.68, 0.08, 0.06, ba)
		c.draw_rect(Rect2(x0, i * band, vw, band), col)
		c.draw_rect(Rect2(x0, 600.0 - (i + 1) * band, vw, band), col)
		c.draw_rect(Rect2(x0 + i * band, 0.0, band, 600.0), col)
		c.draw_rect(Rect2(x0 + vw - (i + 1) * band, 0.0, band, 600.0), col)


## 首战水墨操作提示卡 (首次开启灵动战斗时顶中浮现, 任意键或 5.5 秒后淡出)
func _draw_guide_card(c: Control) -> void:
	if _guide_left <= 0.0:
		return
	var a := minf(1.0, _guide_left / 0.6)
	var w := 520.0
	var h := 44.0
	var x := 400.0 - w * 0.5
	var y := 68.0
	var sk := 12.0
	var pts := PackedVector2Array([
		Vector2(x + sk, y), Vector2(x + w, y),
		Vector2(x + w - sk, y + h), Vector2(x, y + h),
	])
	c.draw_colored_polygon(pts, Color(0.045, 0.036, 0.030, 0.88 * a))
	c.draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]), Color(GOLD.r, GOLD.g, GOLD.b, 0.92 * a), 1.6, true)
	_str(c, "灵动战斗 · 操作速览", Vector2(400.0, y + 3.0), 13, Color(GOLD_BRIGHT.r, GOLD_BRIGHT.g, GOLD_BRIGHT.b, a), true, true)
	_str(c, "[1-5] 选招/合击  ·  [Space/左键/A] QTE与闪避  ·  [E/右键/RB] 格挡  ·  [W/Y] 跳跃", Vector2(400.0, y + 23.0), 11, Color(PAPER.r, PAPER.g, PAPER.b, 0.95 * a), true, false)


func _draw_letterbox(c: Control) -> void:
	if _letterbox <= 0.01:
		return
	var h := 44.0 * _letterbox
	var a := 0.90 * _letterbox
	var rx := float(game.ui_dx())
	var x0 := -rx - 20.0
	var vw := 840.0 + rx * 2.0
	c.draw_rect(Rect2(x0, 0.0, vw, h), Color(0.02, 0.015, 0.012, a))
	c.draw_rect(Rect2(x0, 600.0 - h, vw, h), Color(0.02, 0.015, 0.012, a))
	c.draw_line(Vector2(x0, h), Vector2(x0 + vw, h), Color(GOLD.r, GOLD.g, GOLD.b, 0.72 * _letterbox), 1.4)
	c.draw_line(Vector2(x0, 600.0 - h), Vector2(x0 + vw, 600.0 - h), Color(GOLD.r, GOLD.g, GOLD.b, 0.72 * _letterbox), 1.4)


func _draw_flash(c: Control) -> void:
	if _flash_dur <= 0.0:
		return
	var k := clampf(_flash_t / _flash_dur, 0.0, 1.0)
	var a := _flash_col.a * (1.0 - k) * (1.0 - k)
	if a <= 0.005:
		return
	var rx := float(game.ui_dx())
	var x0 := -rx - 20.0
	c.draw_rect(Rect2(x0, 0.0, 840.0 + rx * 2.0, 600.0), Color(_flash_col.r, _flash_col.g, _flash_col.b, a))


func _draw_speedlines(c: Control) -> void:
	if _speed_dur <= 0.0:
		return
	var k := clampf(_speed_t / _speed_dur, 0.0, 1.0)
	var env := minf(1.0, k / 0.10) * pow(1.0 - k, 1.35)
	if env <= 0.02:
		return
	var ctr := Vector2(400.0, 290.0)
	var n := 38
	for i in n:
		var ang := (float(i) / float(n)) * TAU + sin(float(i) * 3.7) * 0.04
		var dir := Vector2(cos(ang), sin(ang))
		var perp := Vector2(-dir.y, dir.x)
		var r_out := 560.0
		var r_in := 190.0 + fmod(float(i) * 53.0 + _speed_t * 280.0, 150.0) - 35.0 * _speed_amp
		var half_w := (2.6 + fmod(float(i) * 1.9, 4.2)) * _speed_amp
		var col := _speed_col if i % 3 != 0 else PAPER
		var a := env * (0.48 if i % 2 == 0 else 0.28)
		var pts := PackedVector2Array([
			ctr + dir * r_in,
			ctr + dir * r_out + perp * half_w,
			ctr + dir * r_out - perp * half_w,
		])
		c.draw_colored_polygon(pts, Color(col.r, col.g, col.b, a))


func _draw_slashes(c: Control) -> void:
	for s in slashes:
		var k := clampf(float(s.t) / maxf(float(s.dur), 0.01), 0.0, 1.0)
		var grow := clampf(k / 0.16, 0.0, 1.0)
		var fade := 1.0 - pow(k, 1.5)
		var ctr: Vector2 = s.pos
		var dir := Vector2(cos(float(s.ang)), sin(float(s.ang)))
		var perp := Vector2(-dir.y, dir.x)
		var half_l := float(s.len) * 0.5 * (0.35 + 0.65 * grow)
		var w := float(s.thick) * (1.25 - 0.85 * k)
		var col: Color = s.col
		# 外层水墨炽焰斩痕
		var p1 := ctr - dir * half_l
		var p2 := ctr + dir * half_l
		var mid_a := ctr + perp * w
		var mid_b := ctr - perp * w
		c.draw_colored_polygon(PackedVector2Array([p1, mid_a, p2, mid_b]), Color(col.r, col.g, col.b, 0.85 * fade))
		# 中心炽白剑刃芯
		var cw := w * 0.42
		c.draw_colored_polygon(PackedVector2Array([p1, ctr + perp * cw, p2, ctr - perp * cw]), Color(1.0, 0.98, 0.92, 0.95 * fade))


func _draw_sparks(c: Control) -> void:
	for sp in sparks:
		var k := clampf(float(sp.t) / maxf(float(sp.dur), 0.01), 0.0, 1.0)
		var a := pow(1.0 - k, 1.25)
		var pos: Vector2 = sp.pos
		var vel: Vector2 = sp.vel
		var spd := vel.length()
		var dir := vel / maxf(spd, 1.0)
		var tail := dir * minf(float(sp.len) * (1.0 - 0.5 * k), spd * 0.065 + 6.0)
		var col: Color = sp.col
		var w := float(sp.w) * (1.0 - 0.45 * k)
		c.draw_line(pos - tail, pos, Color(col.r, col.g, col.b, 0.92 * a), w, true)
		c.draw_circle(pos, maxf(1.2, w * 0.65), Color(1.0, 0.98, 0.90, a))


func _hero_portrait(member: int) -> Texture2D:
	if bt == null or bt.hud == null:
		return null
	var idx := 11 if member == 2 else (9 if member == 3 else 10)
	return bt.hud.main(idx)


## 古风斜切立绘特写 Cut-In (33号/P5风水墨朱砂鎏金卷轴条 + 主角立绘滑入)
func _draw_cutins(c: Control) -> void:
	for ci in cutins:
		var k := clampf(float(ci.t) / maxf(float(ci.dur), 0.01), 0.0, 1.0)
		var enter := 1.0 - pow(1.0 - clampf(k / 0.14, 0.0, 1.0), 3.0)
		var exit := 1.0 if k < 0.78 else maxf(0.0, 1.0 - (k - 0.78) / 0.22)
		var a := enter * exit
		var col: Color = ci.col
		var rx := float(game.ui_dx())
		var x0 := -rx - 30.0
		var vw := 860.0 + rx * 2.0
		var cy := 250.0
		var bh := 102.0 * (0.25 + 0.75 * enter)
		var y0 := cy - bh * 0.5
		# 斜切主玄墨红金横带
		var band := PackedVector2Array([
			Vector2(x0, y0 + 10.0), Vector2(x0 + vw, y0 - 10.0),
			Vector2(x0 + vw, y0 + bh - 10.0), Vector2(x0, y0 + bh + 10.0),
		])
		c.draw_colored_polygon(band, Color(0.045, 0.025, 0.022, 0.88 * a))
		# 内部流动红金光带
		var inner_h := bh * 0.68
		var iy0 := cy - inner_h * 0.5
		var inner_band := PackedVector2Array([
			Vector2(x0, iy0 + 8.0), Vector2(x0 + vw, iy0 - 8.0),
			Vector2(x0 + vw, iy0 + inner_h - 8.0), Vector2(x0, iy0 + inner_h + 8.0),
		])
		c.draw_colored_polygon(inner_band, Color(col.r * 0.45, col.g * 0.18, col.b * 0.14, 0.52 * a))
		# 流动高速斜切光条
		for li in 5:
			var lx := fmod(float(li) * 230.0 + float(ci.t) * 950.0, vw + 260.0) - 260.0 + x0
			var ly := cy - 30.0 + float(li) * 14.0
			c.draw_line(Vector2(lx, ly), Vector2(lx + 190.0, ly - 5.0), Color(GOLD_BRIGHT.r, GOLD_BRIGHT.g, GOLD_BRIGHT.b, 0.42 * a), 2.2)
		# 上下双层鎏金与朱砂刃线
		c.draw_line(band[0], band[1], Color(GOLD_BRIGHT.r, GOLD_BRIGHT.g, GOLD_BRIGHT.b, a), 3.0)
		c.draw_line(band[3], band[2], Color(col.r, col.g, col.b, a), 3.0)
		# 主角高清立绘斜切框滑入 (支持 1 人 / 2 人 / 3 人同框!)
		var members: Array = ci.members
		var mc := members.size()
		var slide_off := (1.0 - enter) * -180.0
		var start_x := 110.0 if mc == 1 else (75.0 if mc == 2 else 46.0)
		var step_x := 106.0 if mc >= 3 else 118.0
		for mi in mc:
			var tex := _hero_portrait(int(members[mi]))
			var px := start_x + mi * step_x + slide_off * (1.0 + mi * 0.25)
			var py := cy - 48.0
			var pw := 94.0
			var ph := 96.0
			var card := PackedVector2Array([
				Vector2(px + 18.0, py), Vector2(px + pw + 18.0, py),
				Vector2(px + pw, py + ph), Vector2(px, py + ph),
			])
			c.draw_colored_polygon(card, Color(0.14, 0.08, 0.05, 0.92 * a))
			if tex:
				var tsz := tex.get_size()
				var sc := maxf(pw / maxf(tsz.x, 1.0), ph / maxf(tsz.y, 1.0)) * 0.92
				var dw := tsz * sc
				var dst := Rect2(Vector2(px + 8.0 + (pw - dw.x) * 0.5, py + (ph - dw.y) * 0.35), dw)
				c.draw_texture_rect(tex, dst, false, Color(1.0, 0.98, 0.92, a))
			c.draw_polyline(PackedVector2Array([card[0], card[1], card[2], card[3], card[0]]), Color(GOLD_BRIGHT.r, GOLD_BRIGHT.g, GOLD_BRIGHT.b, a), 2.4, true)
		# 右侧超大烫金书法招式名
		var tx := (470.0 if mc == 1 else (515.0 if mc == 2 else 565.0)) + (1.0 - enter) * 140.0
		_str(c, str(ci.title), Vector2(tx, cy - 30.0), 40 if mc <= 2 else 36, Color(GOLD_BRIGHT.r, GOLD_BRIGHT.g, GOLD_BRIGHT.b, a), true, true)
		if str(ci.sub) != "":
			_str(c, str(ci.sub), Vector2(tx, cy + 16.0), 14, Color(PAPER.r, PAPER.g, PAPER.b, a * 0.95), true, false)


func _draw_qte(c: Control) -> void:
	var ctr := Vector2(400.0, 345.0)
	var inner_r := 34.0
	var is_heal := qte_mode == "heal"
	var is_crimson := qte_mode in ["finisher", "synergy"]
	var main_col := JADE_HEAL if is_heal else (VERMILION if is_crimson else GOLD)
	var bright_col := JADE_BRIGHT if is_heal else (GOLD_BRIGHT if not is_crimson else Color(1.0, 0.45, 0.25, 1.0))
	# 自定义小标题牌 (连招派生 / 绝杀终连 / 合击技名称)
	if _qte_custom_title != "":
		var tw := 228.0
		var ty := ctr.y - inner_r - (54.0 if qte_beats > 1 else 42.0)
		var pts := PackedVector2Array([
			Vector2(ctr.x - tw * 0.5 + 10.0, ty), Vector2(ctr.x + tw * 0.5, ty),
			Vector2(ctr.x + tw * 0.5 - 10.0, ty + 24.0), Vector2(ctr.x - tw * 0.5, ty + 24.0),
		])
		c.draw_colored_polygon(pts, INK_DEEP)
		c.draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]), bright_col, 1.6, true)
		_str(c, _qte_custom_title, Vector2(ctr.x, ty + 4.0), 14, bright_col, true, true)
	# 多拍节拍珠 (位于八芒星阵正上方: 2 拍 / 3 拍一眼看清进度)
	if qte_beats > 1:
		var step := 24.0
		var x0 := ctr.x - (qte_beats - 1) * step * 0.5
		var py := ctr.y - inner_r - 24.0
		for i in qte_beats:
			var pc := Vector2(x0 + i * step, py)
			var res := str(qte_results[i]) if i < qte_results.size() else ""
			var cur := i == qte_beat_idx
			var fill := bright_col if res == "perfect" else (main_col if res == "good" else (Color(0.35, 0.32, 0.28, 0.6) if res == "miss" else INK_DEEP))
			var bd := GOLD_BRIGHT if (cur or res == "perfect") else GOLD_DIM
			_diamond(c, pc, 8.0 if cur else 6.0, fill, bd, 2.0 if cur else 1.2)
	# 古风太极青铜八芒星阵背景 (双层反向慢旋)
	var spin := _fx_time * 1.4
	c.draw_arc(ctr, inner_r + 14.0, 0.0, TAU, 36, Color(main_col.r, main_col.g, main_col.b, 0.36), 1.4, true)
	for ti in 8:
		var ta := spin * 0.6 + ti * PI * 0.25
		var d := Vector2(cos(ta), sin(ta))
		c.draw_line(ctr + d * (inner_r + 10.0), ctr + d * (inner_r + 18.0), Color(GOLD.r, GOLD.g, GOLD.b, 0.55), 1.5, true)
	_rot_diamond(c, ctr, inner_r + 7.0, spin * 0.5, Color(0.04, 0.03, 0.02, 0.64), GOLD_DIM, 1.4)
	_rot_diamond(c, ctr, inner_r + 7.0, -spin * 0.5 + PI * 0.25, Color(0, 0, 0, 0), Color(main_col.r, main_col.g, main_col.b, 0.55), 1.2)
	_diamond(c, ctr, inner_r, Color(0.07, 0.05, 0.04, 0.84), main_col, 2.8 if is_crimson else 2.5)
	if not qte_resolved:
		var ratio := clampf(1.0 - qte_t / maxf(qte_target, 0.01), -0.35, 1.0)
		var outer_r := inner_r + maxf(ratio, -0.25) * 82.0
		var near_hit := absf(qte_t - qte_target) <= 0.095
		var ring_col := GOLD_BRIGHT if near_hit else Color(main_col.r, main_col.g, main_col.b, 0.96)
		# 三层拖尾残影收缩环 (清晰动感拖尾!)
		for tr in [2, 1]:
			var tr_r := maxf(14.0, outer_r + tr * 10.0)
			_diamond(c, ctr, tr_r, Color(0, 0, 0, 0), Color(main_col.r, main_col.g, main_col.b, 0.34 / float(tr)), 1.6)
		# 完美窗口点燃四向聚能光束 + 辉光脉冲
		if near_hit:
			_diamond(c, ctr, inner_r + 4.0, Color(ring_col.r, ring_col.g, ring_col.b, 0.24), GOLD_BRIGHT, 3.6)
			for k in 4:
				var a := k * PI * 0.5
				var d := Vector2(cos(a), sin(a))
				c.draw_line(ctr + d * (inner_r + 4.0), ctr + d * (inner_r + 36.0), Color(1.0, 0.96, 0.72, 0.85), 2.4, true)
		_diamond(c, ctr, maxf(14.0, outer_r), Color(0, 0, 0, 0), ring_col, 3.8 if near_hit else 2.6)
		# 外环四角旋转光钉
		for k in 4:
			var ang := k * PI * 0.5 + qte_t * (3.6 if is_crimson else 2.6)
			var p := ctr + Vector2(cos(ang), sin(ang)) * maxf(16.0, outer_r)
			_diamond(c, p, 4.4 if near_hit else 3.6, GOLD_BRIGHT if near_hit else main_col, Color(1, 1, 1, 0.5 if near_hit else 0.0), 1.0 if near_hit else 0.0)
		var glyph := _qte_custom_glyph if _qte_custom_glyph != "" else ("济" if is_heal else ("连" if qte_beats > 1 and qte_beat_idx > 0 else "破"))
		_str(c, glyph, ctr - Vector2(0.0, 15.0), 24, GOLD_BRIGHT if near_hit else PAPER)
		var tip := _qte_custom_tip if _qte_custom_tip != "" else ("[Space / 左键] (%d/%d)" % [qte_beat_idx + 1, qte_beats] if qte_beats > 1 else "[Space / 左键]")
		_str(c, tip, ctr + Vector2(0.0, inner_r + 16.0), 12, BAMBOO, true, false)
	else:
		var col := GOLD_BRIGHT if (qte_grade == "perfect" and not is_heal) else (bright_col if qte_grade == "perfect" else (main_col if qte_grade == "good" else Color(0.6, 0.55, 0.5, 0.7)))
		var lab := ("济" if is_heal else ("绝" if is_crimson else "极")) if qte_grade == "perfect" else (("润" if is_heal else "劲") if qte_grade == "good" else "──")
		_diamond(c, ctr, inner_r + 6.0, Color(col.r, col.g, col.b, 0.34), GOLD_BRIGHT if qte_grade == "perfect" else col, 3.4)
		_str(c, lab, ctr - Vector2(0.0, 16.0), 26, col)


func _draw_def_prompt(c: Control) -> void:
	var w := 340.0
	var h := 30.0
	var rect := Rect2(400.0 - w * 0.5, 396.0, w, h)
	var skew := 10.0
	var pts := PackedVector2Array([
		Vector2(rect.position.x + skew, rect.position.y),
		Vector2(rect.position.x + w, rect.position.y),
		Vector2(rect.position.x + w - skew, rect.position.y + h),
		Vector2(rect.position.x, rect.position.y + h),
	])
	c.draw_colored_polygon(pts, INK_DEEP)
	c.draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]), GOLD_BRIGHT if def_is_jump else GOLD_DIM, 1.8 if def_is_jump else 1.4, true)
	var now := _now()
	if def_is_jump:
		var j_lit := _action_kind == "jump" and (now - _action_t) <= JUMP_WINDOW
		_str(c, "[W / Space] 纵身跃起 · 躲避震波并触发反劈", Vector2(400.0, 402.0), 14, GOLD_BRIGHT if j_lit else GOLD, true, false)
	else:
		var d_lit := _action_kind == "dodge" and (now - _action_t) <= DODGE_WINDOW
		var p_lit := _action_kind == "parry" and (now - _action_t) <= PARRY_WINDOW_SHI
		_str(c, "[Space] 闪避", Vector2(325.0, 402.0), 14, CYAN_DODGE if d_lit else BAMBOO, true, false)
		c.draw_line(Vector2(400.0, 402.0), Vector2(400.0, 420.0), GOLD_DIM, 1.0)
		_str(c, "[E / 右键] 格挡", Vector2(478.0, 402.0), 14, GOLD_BRIGHT if p_lit else GOLD, true, false)


func _draw_warnings(c: Control) -> void:
	for w in warnings:
		var sp := _unit_screen(w.unit)
		var prog := clampf(float(w.rem) / maxf(float(w.total), 0.1), 0.0, 1.0)
		var is_j := bool(w.get("jump", false)) or def_is_jump
		var r := 22.0 + prog * 56.0
		var hot := float(w.rem) <= 0.16
		var col := GOLD_BRIGHT if is_j else (VERMILION if hot else GOLD_BRIGHT)
		_rot_diamond(c, sp, r + 6.0, _fx_time * 3.0, Color(0, 0, 0, 0), Color(col.r, col.g, col.b, 0.45), 1.4)
		_diamond(c, sp, r, Color(col.r, col.g, col.b, 0.22 if (is_j or hot) else 0.08), col, 3.2 if (is_j or hot) else 2.0)
		if is_j:
			_str(c, "跃", sp - Vector2(0.0, 15.0), 24, GOLD_BRIGHT, true, true)
		elif hot:
			# 精准格挡瞬间: 十字星芒闪光
			c.draw_line(sp - Vector2(r + 22.0, 0), sp + Vector2(r + 22.0, 0), GOLD_BRIGHT, 2.8, true)
			c.draw_line(sp - Vector2(0, r + 22.0), sp + Vector2(0, r + 22.0), GOLD_BRIGHT, 2.8, true)
			c.draw_circle(sp, 6.0, Color(1.0, 0.98, 0.85, 0.9))


func _draw_bursts(c: Control) -> void:
	for p in bursts:
		var k := clampf(float(p.t) / maxf(float(p.dur), 0.01), 0.0, 1.0)
		var a := pow(1.0 - k, 1.2)
		var col: Color = p.col
		var cc := Color(col.r, col.g, col.b, a)
		var r := 22.0 + k * (118.0 if bool(p.parry) else 76.0)
		# 双层冲击波扩散 (菱形 + 旋转八芒光环)
		_diamond(c, p.pos, r, Color(col.r, col.g, col.b, a * 0.20), cc, 3.6 * a + 0.8)
		_rot_diamond(c, p.pos, r * 0.78, PI * 0.25 + k * 1.4, Color(0, 0, 0, 0), Color(1.0, 0.96, 0.82, a * 0.85), 2.4 * a)
		c.draw_arc(p.pos, r * 0.92, 0.0, TAU, 32, Color(col.r, col.g, col.b, a * 0.55), 2.0 * a + 0.5, true)


func _draw_banners(c: Control) -> void:
	for b in banners:
		var k := clampf(float(b.t) / maxf(float(b.dur), 0.01), 0.0, 1.0)
		var a := minf(1.0, k / 0.06) * (1.0 if k < 0.74 else maxf(0.0, 1.0 - (k - 0.74) / 0.26))
		var col: Color = b.col
		var big := bool(b.big)
		var cy := (232.0 if big else 124.0) - k * 12.0
		if big:
			# 横贯水墨鎏金大横幅 (带速度流光)
			var band_h := 72.0
			c.draw_rect(Rect2(-200.0, cy - 10.0, 1200.0, band_h), Color(0.04, 0.025, 0.02, 0.86 * a))
			c.draw_line(Vector2(-200.0, cy - 10.0), Vector2(1000.0, cy - 10.0), Color(GOLD_BRIGHT.r, GOLD_BRIGHT.g, GOLD_BRIGHT.b, a), 2.8)
			c.draw_line(Vector2(-200.0, cy + band_h - 10.0), Vector2(1000.0, cy + band_h - 10.0), Color(VERMILION.r, VERMILION.g, VERMILION.b, a), 2.8)
		else:
			# 格挡 / 极闪 / 破极 精致斜切玄墨金边小横牌
			var bw := 264.0
			var bh := 54.0 if str(b.sub) != "" else 38.0
			var bx := 400.0 - bw * 0.5
			var by := cy - 4.0
			var sk := 14.0
			var pts := PackedVector2Array([
				Vector2(bx + sk, by), Vector2(bx + bw, by),
				Vector2(bx + bw - sk, by + bh), Vector2(bx, by + bh),
			])
			c.draw_colored_polygon(pts, Color(0.045, 0.036, 0.030, 0.84 * a))
			c.draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]), Color(col.r, col.g, col.b, 0.95 * a), 2.0, true)
		_str(c, str(b.text), Vector2(400.0, cy), 36 if big else 27, Color(col.r, col.g, col.b, a), true, true)
		if str(b.sub) != "":
			_str(c, str(b.sub), Vector2(400.0, cy + (42.0 if big else 31.0)), 13, Color(PAPER.r, PAPER.g, PAPER.b, a * 0.95), true, false)
