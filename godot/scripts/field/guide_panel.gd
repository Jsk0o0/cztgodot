class_name GuidePanel
extends CanvasLayer
## 创意工坊 tweaks.json guide: 大地图攻略面板 (原版没有; 字段见 mod_manager.gd 头部 guide 节)
## 布局 800×600: 左 200px 章节目录 (↑↓ 选 / 点击 / Enter 跳转), 右侧正文 (滚轮 / PgUp PgDn / 上下键滚动),
##   Space 或点「标记」按钮给当前段打标; 标记按攻略文件哈希存设置 (Game settings, mods/guide_mark_<hash>),
##   下次打开直接跳到标记段。guide.json 有 maps 联动表时, field 传 map_id → 打开直接定位当前地点章节 (顶栏提示)。
## 手柄: Guide 键开合 (pad.gd → KEY_F20), 十字键换段, A(Space) 标记, B(Esc) 关闭, LB/RB(F14/F15) 翻页, Y(F13) 跳标记段。
## Esc / 再按攻略键 / 点右上关闭。打开时 field 置 busy (玩家停走、地图事件暂停), 同主菜单的处理。

signal closed

var map_id := 0           # field 在 add_child 前写入; guide.json maps 命中 → 打开直接定位该章

const X0 := 40.0          # 面板左上
const Y0 := 30.0
const W := 720.0
const H := 540.0
const TOC_W := 200.0      # 左目录宽
const PAD := 14.0
const TOPBAR := 56.0      # 标题栏高 (标题 + 作者 + 关闭)
const LINE := 24.0        # 目录行高
const BODY_SIZE := 16
const TITLE_SIZE := 20
const BG := Color(0.06, 0.05, 0.04, 0.94)
const FRAME := Color(0.55, 0.45, 0.28)
const TITLE_COL := Color(0.95, 0.87, 0.66)
const BODY_COL := Color(0.92, 0.9, 0.86)
const DIM_COL := Color(0.6, 0.58, 0.54)
const SEL_COL := Color(1, 1, 1, 0.14)
const MARK_COL := Color(1, 0.75, 0.2)

var _g: Dictionary = {}
var _segs: Array = []
var _cur := 0             # 当前段序号
var _top := 0             # 目录滚动
var _scroll := 0.0        # 正文滚动 (px)
var _lines: PackedStringArray = PackedStringArray()
var _line_h := LINE
var _marked := ""         # 当前攻略的标记段 id (设置里读回)
var _from_map := false    # 本次打开是地图联动定位的 (顶栏提示用)
var _c: Control           # 绘制宿主
var _open := true


func _ready() -> void:
	layer = 13   # 主菜单 (12) 之上
	_g = Mods.tweaks.get("guide", {})
	_segs = _g.get("segments", [])
	_marked = str(Game.get_setting("mods", "guide_mark_%s" % str(_g.get("hash", "")), ""))
	var at := _segs.find_custom(func(s): return s.id == _marked)
	_cur = maxi(at, 0)
	# 地图联动: guide.json maps 命中当前地图 → 直接定位该章 (优先于上次标记; 命中提示显示在顶栏)
	var mp: Dictionary = _g.get("maps", {})
	if map_id != 0 and mp.has(str(map_id)):
		var mi := _segs.find_custom(func(s): return s.id == str(mp[str(map_id)]))
		if mi >= 0:
			_cur = mi
			_from_map = true
	_sync_marked_index()
	_c = Control.new()
	_c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_c.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_c)
	_c.draw.connect(_draw_all)
	set_process_input(true)


func close() -> void:
	if not _open:
		return
	_open = false
	emit_signal("closed")
	queue_free()


## 打开 / 标记变化后: 目录滚动到当前段可见
func _sync_marked_index() -> void:
	_rewrap()
	_top = clampi(_cur - 6, 0, maxi(_segs.size() - _toc_rows(), 0))


func _toc_rows() -> int:
	return int((H - TOPBAR - 34 - 56) / LINE)


# ---------------- 正文换行 (按字体实测宽, 支持 %N) ----------------

func _rewrap() -> void:
	_lines = PackedStringArray()
	_scroll = 0.0
	if _segs.is_empty():
		return
	var f := Game.font_body
	var maxw := W - TOC_W - 2 * PAD
	var src := str(_segs[_cur].get("text", ""))
	for part in src.split("%N"):
		var cur := ""
		for ch in part:
			var t := cur + ch
			if f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, BODY_SIZE).x > maxw and cur != "":
				_lines.append(cur)
				cur = ch
			else:
				cur = t
		_lines.append(cur)
	_line_h = int(f.get_string_size("文", HORIZONTAL_ALIGNMENT_LEFT, -1, BODY_SIZE).y) + 6


# ---------------- 输入 ----------------

func _input(e: InputEvent) -> void:
	if not _open:
		return
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode == KEY_ESCAPE:
			close()
			get_viewport().set_input_as_handled()
			return
		if Mods.guide_key(e):   # 再按攻略键 = 关
			close()
			get_viewport().set_input_as_handled()
			return
		match e.keycode:
			KEY_UP:
				_goto(_cur - 1)
			KEY_DOWN:
				_goto(_cur + 1)
			KEY_PAGEUP, Pad.LB:      # 手柄 LB 同 PgUp
				_scroll_body(-_body_view_h())
			KEY_PAGEDOWN, Pad.RB:    # 手柄 RB 同 PgDn
				_scroll_body(_body_view_h())
			KEY_SPACE, KEY_ENTER, KEY_KP_ENTER:
				_toggle_mark()
			Pad.Y:                    # 手柄 Y = 跳到标记段 (没标记时不动)
				_jump_mark()
			_:
				return
		get_viewport().set_input_as_handled()
	elif e is InputEventMouseButton and e.pressed:
		var p := Game.ui_point(e.position)
		if e.button_index == MOUSE_BUTTON_WHEEL_UP or e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_scroll_body(-120.0 if e.button_index == MOUSE_BUTTON_WHEEL_UP else 120.0)
			get_viewport().set_input_as_handled()
			return
		if not Rect2(X0, Y0, W, H).has_point(p):
			return   # 面板外: 当没按 (背景不吃点击, 防误关)
		if Rect2(X0 + W - 34, Y0 + 6, 28, 28).has_point(p):   # 右上角 ×
			close()
		elif Rect2(X0 + TOC_W + PAD, Y0 + H - 34, 120, 26).has_point(p):   # [标记] 按钮
			_toggle_mark()
		elif p.x < X0 + TOC_W and p.y > Y0 + TOPBAR:   # 目录行
			var k := _top + int((p.y - (Y0 + TOPBAR)) / LINE)
			if k < _segs.size():
				_goto(k)
		get_viewport().set_input_as_handled()


func _body_view_h() -> float:
	return H - TOPBAR - 78


func _goto(k: int) -> void:
	_cur = clampi(k, 0, _segs.size() - 1)
	_rewrap()
	if _cur < _top:
		_top = _cur
	elif _cur >= _top + _toc_rows():
		_top = _cur - _toc_rows() + 1
	_c.queue_redraw()


## 标记 = 把「当前段」记为本攻略的阅读位置 (存设置, 按攻略文件哈希分键); 再按一次取消
func _toggle_mark() -> void:
	var id := str(_segs[_cur].get("id", ""))
	_marked = "" if _marked == id else id
	Game.set_setting("mods", "guide_mark_%s" % str(_g.get("hash", "")), _marked)
	_c.queue_redraw()


## 手柄 Y: 跳到标记段 (没标记时不动)
func _jump_mark() -> void:
	if _marked == "":
		return
	var at := _segs.find_custom(func(s): return s.id == _marked)
	if at >= 0:
		_goto(at)


func _scroll_body(dy: float) -> void:
	var maxs := maxf(_lines.size() * float(_line_h) - _body_view_h() + 20.0, 0.0)
	_scroll = clampf(_scroll + dy, 0.0, maxs)
	_c.queue_redraw()


# ---------------- 绘制 ----------------

func _draw_all() -> void:
	var ci := _c
	ci.draw_rect(Rect2(0, 0, 800, 600), Color(0, 0, 0, 0.45))
	ci.draw_rect(Rect2(X0, Y0, W, H), BG)
	ci.draw_rect(Rect2(X0, Y0, W, 2), FRAME)
	ci.draw_rect(Rect2(X0, Y0 + H - 2, W, 2), FRAME)
	ci.draw_rect(Rect2(X0, Y0, 2, H), FRAME)
	ci.draw_rect(Rect2(X0 + W - 2, Y0, 2, H), FRAME)
	ci.draw_rect(Rect2(X0 + TOC_W, Y0 + 2, 1, H - 4), Color(FRAME, 0.5))
	# 标题栏 (超长标题按可用宽截断加 …)
	var tf := Game.font_title
	var t := str(_g.get("title", "攻略"))
	var maxw := W - 260 - PAD - 10   # 右侧留给作者信息与关闭按钮
	while t.length() > 1 and tf.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, TITLE_SIZE).x > maxw:
		t = t.substr(0, t.length() - 2)
	if t != str(_g.get("title", "攻略")):
		t += "…"
	_text(tf, t, Vector2(X0 + PAD, Y0 + 30), TITLE_SIZE, TITLE_COL)
	var by := str(_g.get("author", ""))
	if by != "":
		_text(Game.font_body, "作者: %s · %d 段" % [by, _segs.size()], Vector2(X0 + W - 260, Y0 + 28), 13, DIM_COL)
	_text(Game.font_body, "×", Vector2(X0 + W - 28, Y0 + 28), 20, DIM_COL)
	# 目录
	var rows := _toc_rows()
	for k in rows:
		var i := _top + k
		if i >= _segs.size():
			break
		var s: Dictionary = _segs[i]
		var y := Y0 + TOPBAR + 4 + k * LINE
		if i == _cur:
			ci.draw_rect(Rect2(X0 + 4, y - LINE + 5, TOC_W - 8, LINE), SEL_COL)
		if str(s.get("id", "")) == _marked:
			_text(Game.font_body, "●", Vector2(X0 + 8, y), 12, MARK_COL)
		_text(Game.font_body, str(s.get("section", s.get("id", ""))), Vector2(X0 + 22, y), 14,
			BODY_COL if i == _cur else DIM_COL)
	if _top > 0:
		_text(Game.font_body, "▲", Vector2(X0 + TOC_W / 2.0 - 6, Y0 + TOPBAR - 6), 12, DIM_COL)
	if _top + rows < _segs.size():
		_text(Game.font_body, "▼", Vector2(X0 + TOC_W / 2.0 - 6, Y0 + H - 22), 12, DIM_COL)
	# 正文
	var seg: Dictionary = _segs[_cur] if _cur < _segs.size() else {}
	var bx := X0 + TOC_W + PAD
	var byy := Y0 + TOPBAR + 8
	# 地图联动定位到本章时, 段头加一个提示 (只本次打开显示, 手动换段后消失)
	var tag := "　· 当前地点" if _from_map and str(seg.get("id", "")) == str(_g.get("maps", {}).get(str(map_id), "")) else ""
	_text(Game.font_body, "[%d/%d] %s%s" % [_cur + 1, _segs.size(), str(seg.get("section", "")), tag],
		Vector2(bx, byy), 15, TITLE_COL if tag == "" else MARK_COL)
	var f := Game.font_body
	var vy := byy + 14
	var drawn := 0.0
	var i0 := int(_scroll / _line_h)
	for i in range(i0, _lines.size()):
		var y := vy + (i - i0) * _line_h - fmod(_scroll, _line_h)
		if y > Y0 + H - 46:
			break
		ci.draw_string(f, Vector2(bx, y), _lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, BODY_SIZE, BODY_COL)
		drawn += _line_h
	var maxs := maxf(_lines.size() * float(_line_h) - _body_view_h() + 20.0, 0.0)
	if maxs > 0:   # 右侧滚动条
		var bh: float = maxf(_body_view_h() * _body_view_h() / (_lines.size() * float(_line_h)), 24.0)
		var tt := _scroll / maxs
		ci.draw_rect(Rect2(X0 + W - 8, vy + tt * (_body_view_h() - bh), 3, bh), Color(0.7, 0.6, 0.4, 0.7))
	# 底栏按钮与帮助
	var mtext := "取消标记" if _marked == str(seg.get("id", "")) else "标记此处"
	var hot := _marked == str(seg.get("id", ""))
	ci.draw_rect(Rect2(X0 + TOC_W + PAD, Y0 + H - 34, 92, 26), Color(FRAME, 0.35 if not hot else 0.7))
	_text(Game.font_body, mtext, Vector2(X0 + TOC_W + PAD + 10, Y0 + H - 15), 14, TITLE_COL)
	# 手柄插着时提示手柄键 (两套都写会超出底栏宽度)
	var pad_on := not Input.get_connected_joypads().is_empty()
	var help := "A 标记 · LB/RB 翻页 · 十字 换段 · B 关闭 · Y 跳标记" if pad_on \
		else "Space 标记 · 滚轮/PgUp PgDn 翻页 · ↑↓ 换段 · Esc 关闭"
	_text(Game.font_body, help, Vector2(X0 + TOC_W + 130, Y0 + H - 15), 13, DIM_COL)


func _text(f: Font, s: String, at: Vector2, size: int, col: Color) -> void:
	_c.draw_string(f, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
