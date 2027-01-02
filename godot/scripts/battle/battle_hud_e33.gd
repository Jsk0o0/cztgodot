extends RefCounted
## 苍之涛 · 灵动战斗界面 (古风版 33 号远征队: 竹简 / 水墨 / 古铜金)
## 仅在 Game.battle_e33() 开启时由 BattleHud 委托绘制与命中检测; 关闭时完全走原版界面

# ---- 古风色板 (水墨玄漆 / 旧竹简暖米 / 古铜金 / 朱砂印) ----
const INK_BG := Color(0.065, 0.055, 0.048, 0.80)
const INK_DEEP := Color(0.045, 0.038, 0.033, 0.88)
const INK_SOFT := Color(0.08, 0.068, 0.058, 0.68)
const BAMBOO_SEL := Color(0.91, 0.84, 0.69, 0.95)
const BAMBOO_TEXT := Color8(46, 28, 14)
const PAPER_TEXT := Color(0.95, 0.91, 0.82, 1.0)
const MUTED_TEXT := Color(0.62, 0.56, 0.48, 0.72)
const GOLD := Color(0.84, 0.68, 0.37, 0.95)
const GOLD_DIM := Color(0.56, 0.44, 0.24, 0.78)
const GOLD_GLOW := Color(0.96, 0.80, 0.45, 0.32)
const VERMILION := Color(0.78, 0.21, 0.16, 0.96)
const VERMILION_DIM := Color(0.55, 0.15, 0.12, 0.85)
const BAR_BG := Color(0.03, 0.025, 0.02, 0.85)
const HP_COL := Color(0.32, 0.74, 0.46, 0.96)
const HP_FOX := Color(0.90, 0.56, 0.20, 0.96)
const HP_FOE := Color(0.80, 0.24, 0.20, 0.96)
const MP_COL := Color(0.30, 0.58, 0.88, 0.96)
const SP_COL := Color(0.88, 0.71, 0.28, 0.96)
const JUJI_COL := Color(0.95, 0.46, 0.20, 0.96)

## 主环显示顺序: 攻击(0) → 奇术/绝技(2) → 用器(3) → 防御(1) (→ 合击(4), 仅灵动模式且≥2可控队员时显示), 对应快捷键 1/2/3/4/5
const MAIN_ORDER := [0, 2, 3, 1, 4]
const MAIN_SUBTITLE := {0: "普攻", 2: "技·术", 3: "物·宝", 1: "守·蓄", 4: "气势"}
const SUB_ORDER := [0, 2, 3, 1]

var hud: CanvasLayer
var _c: Control
var _bt: Node
var _game: Node


func _init(h: CanvasLayer, g: Node) -> void:
	hud = h
	_c = h._c
	_bt = h.bt
	_game = g


func _R() -> float:
	return _game.ui_dx()


# ---------------- 基础几何绘制 (斜切竹简 / 菱形古铜印) ----------------

func _skew_poly(rect: Rect2, skew := 12.0) -> PackedVector2Array:
	var x0 := rect.position.x
	var y0 := rect.position.y
	var x1 := x0 + rect.size.x
	var y1 := y0 + rect.size.y
	return PackedVector2Array([
		Vector2(x0 + skew, y0),
		Vector2(x1, y0),
		Vector2(x1 - skew, y1),
		Vector2(x0, y1),
	])


func _draw_skew(rect: Rect2, fill: Color, border := GOLD_DIM, skew := 12.0, bw := 1.4) -> void:
	var pts := _skew_poly(rect, skew)
	_c.draw_colored_polygon(pts, fill)
	if bw > 0.0 and border.a > 0.01:
		var loop := PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]])
		_c.draw_polyline(loop, border, bw, true)


func _draw_diamond(center: Vector2, r: float, fill: Color, border := GOLD, bw := 1.4) -> void:
	var pts := PackedVector2Array([
		center + Vector2(0, -r),
		center + Vector2(r, 0),
		center + Vector2(0, r),
		center + Vector2(-r, 0),
	])
	_c.draw_colored_polygon(pts, fill)
	if bw > 0.0:
		var loop := PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]])
		_c.draw_polyline(loop, border, bw, true)


func _str(s: String, pos: Vector2, size: int, col := PAPER_TEXT, center := false, shadow := Color(0, 0, 0, 0.78), menu_font := false) -> void:
	var f: Font = _game.font_menu if menu_font and _game.font_menu else _game.font_body
	var w := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var x := pos.x - (w * 0.5 if center else 0.0)
	var y := pos.y + size * 0.85
	if shadow.a > 0.01:
		_c.draw_string_outline(f, Vector2(x, y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 3, shadow)
	_c.draw_string(f, Vector2(x, y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


# ---------------- 电影水墨边缘暗角 ----------------

func draw_vignette() -> void:
	var rx := _R()
	var vw := 800.0 + rx * 2.0
	var x0 := -rx
	# 底部保留原版大头立绘与木纹底框, 仅在顶部边缘加轻水墨暗角
	for i in 5:
		var h := 8.0
		var a := 0.24 * (1.0 - float(i) / 5.0)
		_c.draw_rect(Rect2(x0, i * h, vw, h), Color(0.02, 0.015, 0.01, a))


# ---------------- 行动顺序卷轴 (左上竖排) ----------------

func _turn_order(limit := 6) -> Array:
	var alive_units: Array = []
	for u in _bt.units:
		if u == null or u.absent or u.dead or u.actor == null:
			continue
		alive_units.append(u)
	var rows: Array = []
	for u in alive_units:
		var eta := 0.0
		if _bt.active == u:
			eta = -1.0
		else:
			var spd := maxf(1.0, float(u.base.get("spd", 10)))
			var rem := maxf(0.0, 1000.0 - float(u.gauge) + float(u.knock))
			eta = rem / spd
		rows.append({"u": u, "eta": eta})
	rows.sort_custom(func(a, b):
		if not is_equal_approx(a.eta, b.eta):
			return a.eta < b.eta
		return int(a.u.index) < int(b.u.index)
	)
	var out: Array = []
	for i in mini(limit, rows.size()):
		out.append(rows[i].u)
	return out


func draw_turn_order() -> void:
	var order := _turn_order(6)
	if order.is_empty():
		return
	var ox := 16.0 - _R()
	var oy := 16.0
	# 顶部卷轴小标题
	_draw_skew(Rect2(ox, oy, 74.0, 18.0), INK_DEEP, GOLD_DIM, 6.0, 1.0)
	_str("行 · 序", Vector2(ox + 39.0, oy + 2.0), 12, GOLD, true, Color(0, 0, 0, 0.7), true)
	var y := oy + 23.0
	for i in order.size():
		var u: BattleUnit = order[i]
		var is_now: bool = i == 0 and (_bt.active == u or u.gauge >= 1000)
		var w := 152.0 if is_now else 132.0
		var h := 32.0 if is_now else 25.0
		var rect := Rect2(ox + (0.0 if is_now else 4.0), y, w, h)
		var bg := Color(0.14, 0.11, 0.08, 0.90) if is_now else (INK_BG if u.party else Color(0.11, 0.05, 0.05, 0.76))
		var bd := GOLD if is_now else (GOLD_DIM if u.party else VERMILION_DIM)
		_draw_skew(rect, bg, bd, 8.0, 1.8 if is_now else 1.0)
		# 左侧色条 (我方古铜金 / 敌方朱砂)
		var strip_col := GOLD if is_now else (Color(0.75, 0.60, 0.32, 0.85) if u.party else VERMILION)
		_c.draw_colored_polygon(_skew_poly(Rect2(rect.position.x, rect.position.y, 11.0, h), 8.0), strip_col)
		if is_now:
			_str("行", Vector2(rect.position.x + 5.5, rect.position.y + 8.0), 12, BAMBOO_TEXT, true, Color(0, 0, 0, 0))
		# 头像 / 种族图
		var ix := rect.position.x + 15.0
		if u.party and not u.summon:
			var head: Texture2D = hud.tex(hud.HEADS % (clampi(u.member - 1, 0, 2) + (3 if is_now else 0)))
			if head:
				var sz := head.get_size()
				var sc := (24.0 if is_now else 20.0) / maxf(sz.x, sz.y)
				var dw := sz * sc
				_c.draw_texture_rect(head, Rect2(Vector2(ix + ((24.0 if is_now else 20.0) - dw.x) * 0.5, rect.position.y + (h - dw.y) * 0.5), dw), false)
		else:
			var sb := int(u.rec.get("sub", 110))
			var race := 9 if sb == 120 else clampi(sb - 110, 0, 10)
			var rtex: Texture2D = hud.tex(hud.RACE % race)
			if rtex:
				var rs := 20.0 if is_now else 16.0
				_c.draw_texture_rect(rtex, Rect2(Vector2(ix + 2.0, rect.position.y + (h - rs) * 0.5), Vector2(rs, rs)), false)
		# 名称 + 行动条细底线
		var tx := ix + (28.0 if is_now else 24.0)
		var nm := u.name if u.name.length() <= 5 else u.name.substr(0, 5)
		_str(nm, Vector2(tx, rect.position.y + (6.0 if is_now else 4.0)), 14 if is_now else 12, GOLD if is_now else PAPER_TEXT)
		# 行动槽进度细线
		var pct := clampf(float(u.gauge) / 1000.0, 0.0, 1.0)
		var bw := w - 48.0
		var bx := tx
		var by := rect.position.y + h - 4.0
		_c.draw_rect(Rect2(bx, by, bw, 2.0), BAR_BG)
		_c.draw_rect(Rect2(bx, by, bw * pct, 2.0), GOLD if u.party else VERMILION)
		if u.chanting:
			var pulse := 0.55 + 0.45 * absf(sin(hud._t * 5.0))
			_draw_diamond(Vector2(rect.position.x + w - 12.0, rect.position.y + h * 0.5), 4.5, Color(1.0, 0.85, 0.4, pulse), GOLD, 1.0)
		y += h + 5.0


	# 右上角合击气势条 (仅灵动战斗且全队≥2名存活主角时显示)
	draw_synergy_bar()


func draw_synergy_bar() -> void:
	if _bt == null or _bt.e33_react == null:
		return
	var er = _bt.e33_react
	if er.controllable_party().size() < 2:
		return
	var rx := _R()
	var w := 172.0
	var h := 40.0
	var x := 800.0 + rx - w - 16.0
	var y := 16.0
	var pct := clampf(float(er.synergy) / 100.0, 0.0, 1.0)
	var full := pct >= 0.999
	var pulse := 0.65 + 0.35 * absf(sin(hud._t * 5.2)) if full else 0.0
	if full:
		_draw_skew(Rect2(x - 3.0, y - 2.0, w + 6.0, h + 4.0), Color(0.95, 0.32, 0.16, 0.25 + 0.22 * pulse), Color(0, 0, 0, 0), 10.0, 0.0)
	_draw_skew(Rect2(x, y, w, h), INK_DEEP, Color(1.0, 0.84, 0.44, 0.85 + 0.15 * pulse) if full else GOLD_DIM, 10.0, 2.0 if full else 1.3)
	_draw_diamond(Vector2(x + 16.0, y + h * 0.5), 5.5 if full else 4.5, VERMILION if full else INK_SOFT, GOLD, 1.2)
	var title := "合击就绪 [5]" if full else "合 击 · 气 势"
	_str(title, Vector2(x + 28.0, y + 4.0), 13, Color(1.0, 0.88, 0.52, 1.0) if full else GOLD, false, Color(0, 0, 0, 0.85), true)
	_str("%d%%" % int(roundf(pct * 100.0)), Vector2(x + w - 40.0, y + 5.0), 12, Color(1.0, 0.92, 0.62, 1.0) if full else PAPER_TEXT, false)
	var bx := x + 28.0
	var by := y + 25.0
	var bw := w - 42.0
	_c.draw_rect(Rect2(bx - 1.0, by - 1.0, bw + 2.0, 9.0), GOLD_DIM, false, 1.0)
	_c.draw_rect(Rect2(bx, by, bw, 7.0), BAR_BG)
	if pct > 0.001:
		var fill_col := Color(0.98, 0.48 + 0.25 * pulse, 0.20, 0.98) if full else Color(0.88, 0.58, 0.24, 0.95)
		_c.draw_rect(Rect2(bx, by, bw * pct, 7.0), fill_col)
		if full:
			_c.draw_rect(Rect2(bx, by, bw, 2.5), Color(1.0, 0.95, 0.72, 0.55 + 0.35 * pulse))


# ---------------- 顶部目标信息条 ----------------

func draw_target() -> void:
	var u: BattleUnit = hud.target
	if u == null:
		var es: Array = _bt.alive(false)
		if es.size() == 1:
			u = es[0]
	if u == null or u.party:
		return
	var er = _bt.e33_react
	var broken: bool = er != null and er.is_broken(u)
	var brk_pct: float = er.break_pct(u) if er != null else 0.0
	var w := 264.0
	var h := 52.0
	var rect := Rect2(400.0 - w * 0.5, 14.0, w, h)
	var pulse := 0.65 + 0.35 * absf(sin(hud._t * 6.0)) if broken else 0.0
	_draw_skew(rect, INK_DEEP, Color(1.0, 0.78, 0.35, 0.9 + 0.1 * pulse) if broken else GOLD, 12.0, 2.0 if broken else 1.6)
	# 两侧菱形装饰钉
	_draw_diamond(Vector2(rect.position.x + 12.0, rect.position.y + h * 0.5), 4.5, GOLD if broken else VERMILION, GOLD, 1.0)
	_draw_diamond(Vector2(rect.position.x + w - 12.0, rect.position.y + h * 0.5), 4.5, GOLD if broken else VERMILION, GOLD, 1.0)
	var title := u.name + ("  ·  失衡 1.5×" if broken else "")
	_str(title, Vector2(400.0, rect.position.y + 3.0), 15, Color(1.0, 0.88, 0.45, 1.0) if broken else PAPER_TEXT, true, Color(0, 0, 0, 0.85), true)
	# 血条
	var bar_w := 184.0
	var bx := 400.0 - bar_w * 0.5
	var by := rect.position.y + 25.0
	var hp_ratio := clampf(float(u.hp) / float(maxi(u.hp_max, 1)), 0.0, 1.0)
	_c.draw_rect(Rect2(bx - 1.0, by - 1.0, bar_w + 2.0, 8.0), GOLD_DIM, false, 1.0)
	_c.draw_rect(Rect2(bx, by, bar_w, 6.0), BAR_BG)
	_c.draw_rect(Rect2(bx, by, bar_w * hp_ratio, 6.0), HP_FOE)
	# 破势 (Break / 失衡) 细金条
	var py := by + 12.0
	_str("破势", Vector2(bx - 26.0, py - 5.0), 10, GOLD, false, Color(0, 0, 0, 0.7))
	_c.draw_rect(Rect2(bx - 1.0, py - 1.0, bar_w + 2.0, 6.0), GOLD_DIM, false, 1.0)
	_c.draw_rect(Rect2(bx, py, bar_w, 4.0), BAR_BG)
	if broken:
		_c.draw_rect(Rect2(bx, py, bar_w, 4.0), Color(1.0, 0.52 + 0.35 * pulse, 0.22, 0.98))
	elif brk_pct > 0.001:
		_c.draw_rect(Rect2(bx, py, bar_w * brk_pct, 4.0), Color(0.95, 0.76, 0.30, 0.96))
	# 选目标提示小字
	if hud.cursor_unit != null:
		_str("← / → 切换目标 · 确认出手 · 右键返回", Vector2(400.0, rect.position.y + h + 4.0), 12, Color(0.95, 0.88, 0.72, 0.9), true)


## 战斗胜利结算顶部的古风「灵动战绩」荣誉条
func draw_victory_badge(stats: Dictionary) -> void:
	if stats.is_empty():
		return
	var flawless := bool(stats.get("flawless", false))
	var w := 520.0
	var h := 44.0
	var x := 400.0 - w * 0.5
	var y := 12.0
	_draw_skew(Rect2(x, y, w, h), INK_DEEP, Color(1.0, 0.86, 0.45, 0.96) if flawless else GOLD, 12.0, 1.8)
	var head := "灵动战绩 · 无伤绝妙 (经验/金钱 +15%)" if flawless else "灵动战斗 · 本场战绩"
	_str(head, Vector2(400.0, y + 3.0), 14, Color(1.0, 0.88, 0.50, 1.0) if flawless else GOLD, true, Color(0, 0, 0, 0.85), true)
	var detail := "格挡 %d  ·  腾跃 %d  ·  破势 %d  ·  合击 %d  ·  QTE 完美 %d%%" % [
		int(stats.get("parry", 0)), int(stats.get("jump", 0)), int(stats.get("breaks", 0)),
		int(stats.get("synergy", 0)), int(stats.get("qte_rate", 0))]
	_str(detail, Vector2(400.0, y + 23.0), 12, PAPER_TEXT, true, Color(0, 0, 0, 0.75))


# ---------------- 33 号古风斜向指令牌 (代替指令环) ----------------

## 返回当前显示的指令下标顺序 (子环跳过空标签; 主环动态支持第 5 槽「合击」)
func ring_slots(ring: Dictionary) -> Array:
	var out: Array = []
	var order: Array = SUB_ORDER if bool(ring.get("sub", false)) else MAIN_ORDER
	var n: int = (ring.labels as Array).size()
	for k in order:
		if k >= n:
			continue
		var lab := str(ring.labels[k])
		if lab == "":
			continue
		out.append(k)
	return out


func ring_slot_rect(ring: Dictionary, idx: int, k: int) -> Rect2:
	var rx := _R()
	var t := float(ring.get("t", 0.0))
	var slide := clampf((t - idx * 0.032) / 0.14, 0.0, 1.0)
	slide = 1.0 - pow(1.0 - slide, 3.0)   # easeOutCubic
	var sel: bool = (k == int(ring.sel)) and str(ring.labels[k]) != "" and bool(ring.enabled[k])
	var slots_n := ring_slots(ring).size()
	var step_y := 46.0 if slots_n >= 5 else 52.0
	var top_y := 130.0 if (not bool(ring.get("sub", false)) and slots_n >= 5) else (172.0 if bool(ring.get("sub", false)) else 154.0)
	var base_x := 536.0 + rx - idx * 9.0 + (1.0 - slide) * 48.0 - (14.0 if sel else 0.0)
	var base_y := top_y + idx * step_y
	return Rect2(base_x, base_y, 214.0 if sel else 198.0, 39.0 if slots_n >= 5 else 42.0)


func ring_hit(ring: Dictionary, mpos: Vector2) -> int:
	var slots := ring_slots(ring)
	for i in slots.size():
		var k: int = slots[i]
		if ring_slot_rect(ring, i, k).has_point(mpos):
			return k
	return -1


## 1/2/3/4 快捷键映射到当前显示的槽位对应的原环下标 (没有返回 -1)
func ring_shortcut(ring: Dictionary, num_idx: int) -> int:
	var slots := ring_slots(ring)
	if num_idx >= 0 and num_idx < slots.size():
		return int(slots[num_idx])
	return -1


func draw_ring(ring: Dictionary) -> void:
	var rx := _R()
	var slots := ring_slots(ring)
	# 当前行动角色名牌 / 子环母标题
	var header := ""
	if bool(ring.get("sub", false)):
		header = "%s  ·  选招" % str(ring.get("center", ""))
	elif _bt.active:
		header = "%s  ·  出招" % _bt.active.name
	if header != "":
		var hy := 96.0 if (not bool(ring.get("sub", false)) and slots.size() >= 5) else (118.0 if not bool(ring.get("sub", false)) else 136.0)
		var hr := Rect2(534.0 + rx, hy, 186.0, 26.0)
		_draw_skew(hr, INK_DEEP, GOLD, 9.0, 1.2)
		_c.draw_colored_polygon(_skew_poly(Rect2(hr.position.x, hr.position.y, 10.0, 26.0), 9.0), VERMILION)
		_str(header, Vector2(hr.position.x + 18.0, hr.position.y + 4.0), 14, GOLD, false, Color(0, 0, 0, 0.8), true)
	# 逐条画斜切竹简命令牌
	for i in slots.size():
		var k: int = slots[i]
		var lab := str(ring.labels[k])
		var en := lab != "" and bool(ring.enabled[k])
		var sel := (k == int(ring.sel)) and en
		var is_syn := (not bool(ring.get("sub", false))) and k == 4
		var rect := ring_slot_rect(ring, i, k)
		# 外发光与底部投影
		_draw_skew(Rect2(rect.position + Vector2(3.0, 4.0), rect.size), Color(0, 0, 0, 0.42), Color(0, 0, 0, 0), 14.0, 0.0)
		if sel:
			_draw_skew(Rect2(rect.position - Vector2(3.0, 2.0), rect.size + Vector2(6.0, 4.0)), GOLD_GLOW, Color(0, 0, 0, 0), 14.0, 0.0)
		elif is_syn and en:
			var sp := 0.24 + 0.18 * absf(sin(hud._t * 5.0))
			_draw_skew(Rect2(rect.position - Vector2(3.0, 2.0), rect.size + Vector2(6.0, 4.0)), Color(0.95, 0.30, 0.14, sp), Color(0, 0, 0, 0), 14.0, 0.0)
		var bg := BAMBOO_SEL if sel else ((Color(0.28, 0.08, 0.06, 0.92) if is_syn else INK_BG) if en else INK_SOFT)
		var bd := GOLD if (sel or (is_syn and en)) else (GOLD_DIM if en else Color(0.35, 0.30, 0.25, 0.5))
		_draw_skew(rect, bg, bd, 14.0, 2.2 if (sel or (is_syn and en)) else 1.2)
		# 选中态右侧朱砂细竖纹 + 顶部金丝
		if sel or (is_syn and en):
			_c.draw_line(rect.position + Vector2(18.0, 3.0), rect.position + Vector2(rect.size.x - 10.0, 3.0), GOLD, 1.2, true)
			_c.draw_colored_polygon(_skew_poly(Rect2(rect.position.x + rect.size.x - 14.0, rect.position.y, 8.0, rect.size.y), 14.0), VERMILION)
		# 左侧古铜菱形快捷键徽章 [1][2][3][4][5]
		var dc := Vector2(rect.position.x + 26.0, rect.position.y + rect.size.y * 0.5)
		_draw_diamond(dc, 12.0 if sel else 10.5, VERMILION if (sel or (is_syn and en)) else INK_DEEP, GOLD if en else GOLD_DIM, 1.6)
		_str(str(i + 1), dc - Vector2(0.0, 9.0), 14, PAPER_TEXT if en else MUTED_TEXT, true, Color(0, 0, 0, 0.6))
		# 主指令文字 + 副标
		var tc := BAMBOO_TEXT if sel else ((Color(1.0, 0.90, 0.58, 1.0) if is_syn else PAPER_TEXT) if en else MUTED_TEXT)
		var sh := Color(1, 0.96, 0.85, 0.35) if sel else Color(0, 0, 0, 0.85)
		_str(lab if lab != "" else "──", Vector2(rect.position.x + 48.0, rect.position.y + 8.0), 21 if sel else 19, tc, false, sh, true)
		if not bool(ring.get("sub", false)) and MAIN_SUBTITLE.has(k):
			var stxt := str(MAIN_SUBTITLE[k])
			if is_syn and _bt and _bt.e33_react != null:
				stxt = "就绪!" if en else "%d%%" % int(roundf(float(_bt.e33_react.synergy)))
			var sub_col := Color(0.45, 0.30, 0.14, 0.9) if sel else (Color(1.0, 0.86, 0.45, 0.95) if (is_syn and en) else Color(0.76, 0.64, 0.42, 0.8))
			_str(stxt, Vector2(rect.position.x + rect.size.x - 54.0, rect.position.y + 13.0), 12, sub_col, false, Color(0, 0, 0, 0))
	# 底部小提示
	var step_y := 46.0 if slots.size() >= 5 else 52.0
	var top_y := 130.0 if (not bool(ring.get("sub", false)) and slots.size() >= 5) else (172.0 if bool(ring.get("sub", false)) else 154.0)
	var hint_y := top_y + slots.size() * step_y + 4.0
	var hint := "按键 1-%d 直选 · 右键/Esc 返回" % slots.size() if bool(ring.get("sub", false)) else "按键 1-%d 直选 · ↑↓切换 · Enter确认" % slots.size()
	_str(hint, Vector2(534.0 + rx - slots.size() * 6.0, hint_y), 11, Color(0.86, 0.78, 0.62, 0.82))


# ---------------- 古风半透明竹简清单 (技能 / 物品列表) ----------------

func list_origin() -> Vector2:
	return Vector2(452.0 + _R(), 46.0)


func list_hit(lst: Dictionary, mpos: Vector2) -> Dictionary:
	var o := list_origin()
	if int(lst.tabs) >= 0:
		for k in 3:
			if Rect2(o + Vector2(18.0 + 78.0 * k, 32.0), Vector2(72.0, 24.0)).has_point(mpos):
				return {"tab": k}
	var es: Array = lst.pages[lst.page]
	for i in hud.LIST_ROWS:
		var k: int = int(lst.top) + i
		if k >= es.size():
			break
		if Rect2(o.x + 10.0, o.y + 66.0 + 28.0 * i, 304.0, 26.0).has_point(mpos):
			return {"row": k}
	return {}


func draw_list(lst: Dictionary) -> void:
	var o := list_origin()
	var w := 326.0
	var h := 384.0
	# 半透明玄墨卷轴底 + 双层古铜金框
	_draw_skew(Rect2(o + Vector2(4, 5), Vector2(w, h)), Color(0, 0, 0, 0.45), Color(0, 0, 0, 0), 10.0, 0.0)
	_draw_skew(Rect2(o, Vector2(w, h)), INK_DEEP, GOLD, 10.0, 1.8)
	_draw_skew(Rect2(o + Vector2(5, 5), Vector2(w - 10, h - 10)), Color(0, 0, 0, 0), GOLD_DIM, 8.0, 1.0)
	# 标题栏
	var title := str(lst.title)
	if int(lst.tabs) >= 0:
		title += " · " + ["攻击", "恢复", "辅助"][int(lst.page)]
	_str(title, o + Vector2(22.0, 8.0), 18, GOLD, false, Color(0, 0, 0, 0.85), true)
	# 页签条
	if int(lst.tabs) >= 0:
		var tab_names := ["攻击", "恢复", "辅助"]
		for k in 3:
			var tr := Rect2(o + Vector2(18.0 + 78.0 * k, 32.0), Vector2(72.0, 23.0))
			var on := k == int(lst.page)
			_draw_skew(tr, BAMBOO_SEL if on else INK_SOFT, GOLD if on else GOLD_DIM, 6.0, 1.4 if on else 1.0)
			_str(tab_names[k], tr.position + Vector2(36.0, 4.0), 13, BAMBOO_TEXT if on else PAPER_TEXT, true, Color(0, 0, 0, 0.0 if on else 0.7))
	else:
		_c.draw_line(o + Vector2(16.0, 56.0), o + Vector2(w - 16.0, 56.0), GOLD_DIM, 1.0)
	# 列表内容
	var es: Array = lst.pages[lst.page]
	if es.is_empty():
		_str("（暂无可用条目）", o + Vector2(w * 0.5, 145.0), 15, MUTED_TEXT, true)
	for i in hud.LIST_ROWS:
		var k: int = int(lst.top) + i
		if k >= es.size():
			break
		var e: Dictionary = es[k]
		var sel := k == int(lst.sel)
		var rr := Rect2(o.x + 12.0, o.y + 66.0 + 28.0 * i, w - 24.0, 25.0)
		if sel:
			_draw_skew(rr, BAMBOO_SEL, GOLD, 6.0, 1.2)
			_c.draw_colored_polygon(_skew_poly(Rect2(rr.position.x, rr.position.y, 7.0, 25.0), 6.0), VERMILION)
		var col := BAMBOO_TEXT if sel else (PAPER_TEXT if e.ok else MUTED_TEXT)
		var sh := Color(0, 0, 0, 0) if sel else Color(0, 0, 0, 0.75)
		_str(str(e.name), Vector2(rr.position.x + 16.0, rr.position.y + 4.0), 15, col, false, sh)
		var rtxt := str(e.right)
		var rcol := col
		if not sel and e.ok:
			if e.has("ricon"):
				var ri := int(e.ricon)
				rcol = SP_COL if ri == 1 else (MP_COL if ri == 0 else JUJI_COL)
			else:
				rcol = GOLD
		_str(rtxt, Vector2(rr.position.x + rr.size.x - 42.0, rr.position.y + 4.0), 14, rcol, false, sh)
	# 底部说明栏
	var dy := o.y + 296.0
	_c.draw_line(o + Vector2(16.0, dy), o + Vector2(w - 16.0, dy), GOLD_DIM, 1.0)
	if es.size() and int(lst.sel) < es.size():
		var cur: Dictionary = es[int(lst.sel)]
		var icon_path := str(cur.get("icon", ""))
		var tx0 := o.x + 18.0
		if icon_path != "":
			var itex: Texture2D = hud.tex(icon_path)
			if itex:
				_c.draw_texture_rect(itex, Rect2(Vector2(o.x + 16.0, dy + 10.0), Vector2(48.0, 48.0)), false)
				tx0 = o.x + 72.0
		var y2 := dy + 8.0
		var max_chars := 14 if icon_path != "" else 18
		for k2 in ["note", "desc"]:
			var desc := str(cur.get(k2, ""))
			while desc != "" and y2 < o.y + h - 18.0:
				_str(desc.substr(0, max_chars), Vector2(tx0, y2), 13, GOLD if k2 == "note" else PAPER_TEXT)
				desc = desc.substr(max_chars)
				y2 += 17.0

