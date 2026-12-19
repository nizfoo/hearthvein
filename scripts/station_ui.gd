extends Control
## Docked screens: Hearthvein Hold (stores, contracts, upgrades, guilds) and Emberdeep Smelter (furnaces).

var g  # main.gd
var scroll: ScrollContainer
var box: VBoxContainer
var go_btn: Button
var job_refs = []
var ready_count = -1
var _tick_acc = 0.0
var tab = "contracts"
var _down_scroll = 0

func _ready() -> void:
	_fit()
	get_viewport().size_changed.connect(_fit)
	theme = _make_theme()
	var bg = Backdrop.new()
	bg.ui = self
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	scroll = ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.offset_bottom = -84
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.scroll_deadzone = 10
	add_child(scroll)
	var m = MarginContainer.new()
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 16 if side != "top" else 22)
	scroll.add_child(m)
	box = VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 10)
	m.add_child(box)
	var foot = PanelContainer.new()
	foot.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	foot.offset_top = -84
	var fsb = StyleBoxFlat.new()
	fsb.bg_color = Color(0.024, 0.027, 0.039, 1)
	fsb.content_margin_left = 16
	fsb.content_margin_right = 16
	fsb.content_margin_top = 14
	fsb.content_margin_bottom = 16
	foot.add_theme_stylebox_override("panel", fsb)
	add_child(foot)
	go_btn = Button.new()
	go_btn.custom_minimum_size = Vector2(0, 54)
	go_btn.add_theme_font_size_override("font_size", 19)
	go_btn.pressed.connect(_on_go)
	foot.add_child(go_btn)
	visible = false

## On a phone the menus fill the screen. On anything wider (a tablet, a desktop browser) they stay a
## phone-width column in the middle instead of stretching every card and button across the screen.
const MAX_W := 540.0

func _fit() -> void:
	var vs: Vector2 = get_viewport().get_visible_rect().size
	var w = minf(vs.x, MAX_W)
	position = Vector2(floorf((vs.x - w) / 2.0), 0)
	size = Vector2(w, vs.y)

func _make_theme() -> Theme:
	var t = Theme.new()
	t.default_font = D.font_body
	t.default_font_size = 15
	var n = _sb(D.AMBER, 6)
	var h = _sb(Color("ffbf55"), 6)
	var p = _sb(Color("d98a1c"), 6)
	var dis = _sb(Color("3a3326"), 6)
	for st in [["normal", n], ["hover", h], ["pressed", p], ["disabled", dis], ["focus", _sb(Color(0, 0, 0, 0), 6, D.INK)]]:
		t.set_stylebox(st[0], "Button", st[1])
	t.set_color("font_color", "Button", D.VOID)
	t.set_color("font_hover_color", "Button", D.VOID)
	t.set_color("font_pressed_color", "Button", D.VOID)
	t.set_color("font_focus_color", "Button", D.VOID)
	t.set_color("font_disabled_color", "Button", Color("7d715c"))
	t.set_type_variation("Ghost", "Button")
	var gn = _sb(Color(0, 0, 0, 0), 6, D.BRASS)
	t.set_stylebox("normal", "Ghost", gn)
	t.set_stylebox("hover", "Ghost", _sb(Color(1, 0.67, 0.18, 0.12), 6, D.AMBER))
	t.set_stylebox("pressed", "Ghost", _sb(Color(1, 0.67, 0.18, 0.2), 6, D.AMBER))
	t.set_stylebox("disabled", "Ghost", _sb(Color(0, 0, 0, 0), 6, Color("3a3326")))
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		t.set_color(c, "Ghost", D.AMBER)
	t.set_color("font_disabled_color", "Ghost", Color("7d715c"))
	t.set_color("font_color", "Label", D.INK)
	var vs = StyleBoxFlat.new()
	vs.bg_color = Color(0.73, 0.54, 0.24, 0.5)
	vs.corner_radius_top_left = 3
	vs.corner_radius_top_right = 3
	vs.corner_radius_bottom_left = 3
	vs.corner_radius_bottom_right = 3
	t.set_stylebox("grabber", "VScrollBar", vs)
	t.set_stylebox("grabber_highlight", "VScrollBar", vs)
	t.set_stylebox("scroll", "VScrollBar", StyleBoxEmpty.new())
	return t

func _sb(col: Color, rad: int, border := Color(0, 0, 0, 0)) -> StyleBoxFlat:
	var s = StyleBoxFlat.new()
	s.bg_color = col
	s.set_corner_radius_all(rad)
	s.content_margin_left = 12
	s.content_margin_right = 12
	s.content_margin_top = 8
	s.content_margin_bottom = 8
	if border.a > 0:
		s.set_border_width_all(1)
		s.border_color = border
	return s

# ---------------------------------------------------------------- building blocks
func _lbl(parent: Node, text: String, size := 15, col := D.INK, head := false) -> Label:
	var l = Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	if head:
		l.add_theme_font_override("font", D.font_head)
	parent.add_child(l)
	return l

func _btn(parent: Node, text: String, cb: Callable, enabled := true, ghost := false, small := false) -> Button:
	var b = Button.new()
	b.text = text
	b.disabled = not enabled
	b.custom_minimum_size = Vector2(0, 40 if small else 44)
	if small:
		b.add_theme_font_size_override("font_size", 14)
	if ghost:
		b.theme_type_variation = "Ghost"
	b.button_down.connect(func(): _down_scroll = scroll.scroll_vertical)
	b.pressed.connect(func():
		if absi(scroll.scroll_vertical - _down_scroll) < 6:
			A.play("click", -4.0)
			cb.call())
	parent.add_child(b)
	return b

func _card(parent: Node, edge := Color(0, 0, 0, 0)) -> VBoxContainer:
	var pc = PanelContainer.new()
	var s = StyleBoxFlat.new()
	s.bg_color = Color("16130f")
	s.set_corner_radius_all(6)
	s.set_border_width_all(1)
	s.border_color = Color("2c261d")
	s.content_margin_left = 12
	s.content_margin_right = 12
	s.content_margin_top = 10
	s.content_margin_bottom = 12
	if edge.a > 0:
		s.border_width_left = 3
		s.border_width_top = 0
		s.border_width_right = 0
		s.border_width_bottom = 0
		s.border_color = edge
		s.corner_radius_top_left = 0
		s.corner_radius_bottom_left = 0
	pc.add_theme_stylebox_override("panel", s)
	parent.add_child(pc)
	var v = VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	pc.add_child(v)
	return v

func _row(parent: Node, sep := 8) -> HBoxContainer:
	var h = HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	parent.add_child(h)
	return h

func _bar(parent: Node, frac: float, col: Color) -> ColorRect:
	var back = ColorRect.new()
	back.color = Color("2c261c")
	back.custom_minimum_size = Vector2(0, 10)
	back.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(back)
	var fill = ColorRect.new()
	fill.color = col
	fill.anchor_bottom = 1.0
	fill.anchor_right = clampf(frac, 0, 1)
	back.add_child(fill)
	return fill

func _section(title: String) -> void:
	var sp = Control.new()
	sp.custom_minimum_size = Vector2(0, 8)
	box.add_child(sp)
	_lbl(box, title, 24, D.BRASS, true)

func _note(text: String, edge: Color) -> void:
	if text == "":
		return
	var v = _card(box, edge)
	_lbl(v, text, 15)

# ---------------------------------------------------------------- open, close, tick
func open_station() -> void:
	visible = true
	render()
	if not g.at_smelter:
		_show_inbox()

func close_station() -> void:
	visible = false

func _on_go() -> void:
	if g.at_smelter:
		g.undock()
	else:
		g.launch()

func tick() -> void:
	_tick_acc += get_process_delta_time()
	if _tick_acc < 0.5:
		return
	_tick_acc = 0
	var rd = 0
	for j in S.d.jobs:
		if g.job_left(j) <= 0:
			rd += 1
	if rd != ready_count:
		render()
		return
	for ref in job_refs:
		var j: Dictionary = ref.j
		var left: float = g.job_left(j)
		ref.lbl.text = "Ready" if left <= 0 else _fmt(left)
		ref.fill.anchor_right = clampf(1.0 - left / j.dur, 0, 1)

func _fmt(t: float) -> String:
	var s = maxi(0, ceili(t))
	return "%dm %02ds" % [s / 60, s % 60] if s >= 60 else "%ds" % s

func _out_txt(o: Dictionary) -> String:
	var parts = []
	for k in D.REF:
		if o.get(k, 0) > 0:
			parts.append("%d %s" % [o[k], D.MAT[k].n])
	return ", ".join(parts) if parts.size() > 0 else "nothing (all lost)"

func render() -> void:
	for c in box.get_children():
		c.queue_free()
	job_refs.clear()
	ready_count = 0
	for j in S.d.jobs:
		if g.job_left(j) <= 0:
			ready_count += 1
	var dest: String = S.d.get("biome", "hearth")
	if not g.biome_open(dest):
		dest = "hearth"
	go_btn.text = "Undock" if g.at_smelter else ("Launch into a new sector" if dest == "hearth" else "Launch to %s" % D.BIOMES[dest].n)
	if g.at_smelter:
		_render_smelter()
	else:
		_render_hold()
	_passify(box)

## Let swipes that start on cards, bars or buttons reach the scroll container.
func _passify(n: Node) -> void:
	for c in n.get_children():
		if c is Control:
			if c is Button or c is PanelContainer or c is ColorRect or c is BoxContainer or c is HFlowContainer or c is HSeparator:
				c.mouse_filter = Control.MOUSE_FILTER_PASS
		_passify(c)

## Header: emblem, station name, credits badge and the menu button. Settings live behind the menu button.
func _header(title: String, sub: String, col: Color) -> void:
	var h = _row(box, 10)
	var em = Emblem.new()
	em.col = col
	em.smelter = g.at_smelter
	em.custom_minimum_size = Vector2(44, 44)
	em.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(em)
	var v = VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 0)
	h.add_child(v)
	var tl = _lbl(v, title, 27, col, true)
	tl.autowrap_mode = TextServer.AUTOWRAP_OFF
	tl.clip_text = true
	_lbl(v, sub, 12, D.DIM)
	var pill = PanelContainer.new()
	var ps = _sb(Color("120f0b"), 14, Color(0.79, 0.61, 0.29, 0.8))
	ps.content_margin_top = 4
	ps.content_margin_bottom = 4
	pill.add_theme_stylebox_override("panel", ps)
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(pill)
	var cr = _lbl(pill, "%d cr" % S.d.credits, 17, D.INK, true)
	cr.autowrap_mode = TextServer.AUTOWRAP_OFF
	var mb = MenuButton3.new()
	mb.custom_minimum_size = Vector2(40, 40)
	mb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mb.pressed.connect(func(): A.play("click", -4.0); _open_settings())
	h.add_child(mb)
	var div = Divider.new()
	div.custom_minimum_size = Vector2(0, 16)
	box.add_child(div)

# ---------------------------------------------------------------- settings panel
var settings: Control

func _open_settings() -> void:
	if settings != null:
		settings.queue_free()
	settings = Control.new()
	settings.set_anchors_preset(Control.PRESET_FULL_RECT)
	settings.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(settings)
	var dim = ColorRect.new()
	dim.color = Color(0, 0, 0, 0.7)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(func(e): if e is InputEventMouseButton and e.pressed: _close_settings())
	settings.add_child(dim)
	var pc = PanelContainer.new()
	var ps = _sb(Color("15120e"), 8, D.BRASS)
	ps.content_margin_left = 18
	ps.content_margin_right = 18
	ps.content_margin_top = 16
	ps.content_margin_bottom = 18
	pc.add_theme_stylebox_override("panel", ps)
	pc.custom_minimum_size = Vector2(minf(size.x - 48, 320), 0)
	var cc = CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	settings.add_child(cc)
	cc.add_child(pc)
	var v = VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	pc.add_child(v)
	_lbl(v, "Settings", 24, D.BRASS, true)
	_sbtn(v, "Sound: %s" % ("on" if A.enabled else "off"), func(): A.set_enabled(not A.enabled))
	_sbtn(v, "Music: %s" % ("on" if A.music_on else "off"), func(): A.set_music(not A.music_on), A.enabled)
	_sbtn(v, "Graphics: %s" % g.GFX_N[S.d.get("gfx", "balanced")], _cycle_gfx)
	if not g.at_smelter:
		_sbtn(v, "Replay the tutorial", _replay_tut, true, false)
		_sbtn(v, "Back to title", func(): _close_settings(); close_station(); g.title.show_title(), true, false)
	var close = Button.new()
	close.text = "Close"
	close.custom_minimum_size = Vector2(0, 46)
	close.pressed.connect(_close_settings)
	v.add_child(close)

func _sbtn(v: Node, text: String, cb: Callable, enabled := true, reopen := true) -> void:
	var b = Button.new()
	b.text = text
	b.disabled = not enabled
	b.theme_type_variation = "Ghost"
	b.custom_minimum_size = Vector2(0, 44)
	b.pressed.connect(func():
		A.play("click", -4.0)
		cb.call()
		if reopen:
			_open_settings())
	v.add_child(b)

func _close_settings() -> void:
	if settings != null:
		settings.queue_free()
		settings = null
	render()

# ---------------------------------------------------------------- drawn ornaments
class Backdrop extends Control:
	const ART = preload("res://scripts/art.gd")
	var ui
	var runes: PackedVector2Array
	func _ready() -> void:
		runes = ART.rune_ring(150.0, 30, 7.0, 53)
	func _draw() -> void:
		var W = size.x
		var H = size.y
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.028, 0.027, 0.033, 0.97))
		for i in 16:
			draw_rect(Rect2(0, i * 14, W, 14), Color(0.25, 0.16, 0.06, 0.07 * (1.0 - i / 16.0)))
		draw_set_transform(Vector2(W - 40, 120), 0.2)
		draw_multiline(runes, Color(0.79, 0.61, 0.29, 0.07), 1.5)
		draw_arc(Vector2.ZERO, 150, 0, TAU, 64, Color(0.79, 0.61, 0.29, 0.06), 1.0)
		draw_arc(Vector2.ZERO, 172, 0, TAU, 64, Color(0.79, 0.61, 0.29, 0.04), 1.0)
		draw_set_transform(Vector2.ZERO, 0)
		var c = Color(0.79, 0.61, 0.29, 0.55)
		var m = 6.0
		var L = 22.0
		for corner in [Vector2(m, m), Vector2(W - m, m), Vector2(m, H - 90), Vector2(W - m, H - 90)]:
			var sx = 1.0 if corner.x < W / 2 else -1.0
			var sy = 1.0 if corner.y < H / 2 else -1.0
			draw_line(corner, corner + Vector2(L * sx, 0), c, 1.5)
			draw_line(corner, corner + Vector2(0, L * sy), c, 1.5)
			draw_rect(Rect2(corner + Vector2(4 * sx, 4 * sy) - Vector2(2, 2), Vector2(4, 4)), c)

class Emblem extends Control:
	var col = Color("ffab2e")
	var smelter = false
	func _draw() -> void:
		var c = size / 2
		var n = 8 if smelter else 6
		var pts = PackedVector2Array()
		for i in n + 1:
			pts.append(c + Vector2.from_angle(i * TAU / n + PI / n) * 20)
		draw_colored_polygon(pts.slice(0, n), Color("1a1510"))
		draw_polyline(pts, Color(0.79, 0.61, 0.29), 2.0)
		draw_circle(c, 9, Color(col.r, col.g, col.b, 0.25))
		draw_circle(c, 5, col)
		draw_arc(c, 13, 0.3, 2.2, 12, Color(col.r, col.g, col.b, 0.7), 1.2)
		draw_arc(c, 13, 3.4, 5.3, 12, Color(col.r, col.g, col.b, 0.7), 1.2)

class MenuButton3 extends Button:
	func _ready() -> void:
		flat = true
		focus_mode = Control.FOCUS_NONE
		var sb = StyleBoxFlat.new()
		sb.bg_color = Color(0, 0, 0, 0)
		sb.border_color = Color(0.79, 0.61, 0.29, 0.6)
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(6)
		for st in ["normal", "hover", "pressed", "focus"]:
			add_theme_stylebox_override(st, sb)
	func _draw() -> void:
		var c = size / 2
		for i in 3:
			draw_rect(Rect2(c + Vector2(-9, -7 + i * 6) , Vector2(18, 2)), Color("c99b4a"))

class Divider extends Control:
	func _draw() -> void:
		var y = size.y / 2
		var W = size.x
		var c = Color(0.79, 0.61, 0.29, 0.8)
		draw_line(Vector2(0, y), Vector2(W / 2 - 10, y), c, 1.0)
		draw_line(Vector2(W / 2 + 10, y), Vector2(W, y), c, 1.0)
		draw_colored_polygon(PackedVector2Array([Vector2(W / 2, y - 5), Vector2(W / 2 + 5, y), Vector2(W / 2, y + 5), Vector2(W / 2 - 5, y)]), Color("ffab2e"))

func _done(msg = null) -> void:
	if msg != null:
		g.run_log = msg
	g.save_ship()
	S.persist()
	render()

# ---------------------------------------------------------------- Hearthvein Hold
func _render_hold() -> void:
	_header("Hearthvein Hold", "Prospectors' Guild station", D.AMBER)
	_note(g.run_log, D.AMBER)
	_destinations()
	_tabs([["contracts", "Jobs"], ["market", "Market"], ["ship", "Ship"], ["guilds", "Guilds"], ["drill", "Drill"], ["log", "Log"]])
	match tab:
		"contracts": _contracts(true)
		"market": _market()
		"ship": _ship_tab()
		"guilds": _guilds()
		"drill": _drill()
		"log": _log()
	_lbl(box, "%d contracts · %d sorties · %d units mined. Saved on this device." % [S.d.done, S.d.runs, S.d.mined], 12, Color(0.94, 0.9, 0.83, 0.35))

## A tab bar: plain words, the active one lit and underlined.
func _tabs(list: Array) -> void:
	var bar = _row(box, 0)
	for tb in list:
		var id: String = tb[0]
		var b = Button.new()
		b.text = tb[1]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 42)
		b.focus_mode = Control.FOCUS_NONE
		var on = tab == id
		var sb = StyleBoxFlat.new()
		sb.bg_color = Color(1, 0.67, 0.18, 0.1) if on else Color(0, 0, 0, 0)
		sb.border_color = D.AMBER if on else Color(0.79, 0.61, 0.29, 0.25)
		sb.border_width_bottom = 3 if on else 1
		for st in ["normal", "hover", "pressed", "focus", "disabled"]:
			b.add_theme_stylebox_override(st, sb)
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			b.add_theme_color_override(c, D.AMBER if on else Color(0.94, 0.9, 0.83, 0.6))
		b.add_theme_font_override("font", D.font_head)
		b.add_theme_font_size_override("font_size", 15)
		b.button_down.connect(func(): _down_scroll = scroll.scroll_vertical)
		b.pressed.connect(func():
			if absi(scroll.scroll_vertical - _down_scroll) < 6:
				A.play("click", -4.0)
				_set_tab(id))
		bar.add_child(b)

var dest_open = false

## Where the next sortie goes. One line with the current choice; tap to see every biome the drill has opened.
func _destinations() -> void:
	var open = D.BIOME_ORDER.filter(func(b): return g.biome_open(b))
	if open.size() <= 1:
		return
	var cur0: String = S.d.get("biome", "hearth")
	var r0 = _row(box, 8)
	var nl = _lbl(r0, "Next sortie", 14, D.DIM)
	nl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var pick = _btn(r0, "%s  %s" % [D.BIOMES[cur0].n, "×" if dest_open else "›"], func(): dest_open = not dest_open; render(), true, true, true)
	pick.add_theme_color_override("font_color", D.BIOMES[cur0].col)
	pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if not dest_open:
		return
	var flow = HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 6)
	flow.add_theme_constant_override("v_separation", 6)
	box.add_child(flow)
	var cur: String = S.d.get("biome", "hearth")
	for b in open:
		var bb: String = b
		var btn = _btn(flow, D.BIOMES[b].n, func(): S.d.biome = bb; dest_open = false; _done(), true, cur != b, true)
		if cur == b:
			btn.add_theme_color_override("font_color", D.BIOMES[b].col.darkened(0.6))
	_lbl(box, D.BIOMES[cur].d if D.BIOMES.has(cur) else "", 13, D.DIM)

# ---------------------------------------------------------------- the deep-void drill
func _drill() -> void:
	var st: int = int(S.d.drill)
	_section("The deep-void drill")
	var bl: float = g.story.brann_light()
	_lbl(box, "Old Brann's light: %d%%" % roundi(bl * 100), 15, Color("fff1cf"))
	_bar(box, bl, Color("ffd27a"))
	_lbl(box, "A guild megaproject beside the Hold. Every stage you finish opens a deeper biome. Contributions come from your stores.", 13, D.DIM)
	for i in D.DRILL.size():
		var stg: Dictionary = D.DRILL[i]
		var unl = ""
		for b in D.BIOME_ORDER:
			if int(D.BIOMES[b].stage) == i + 1:
				unl = D.BIOMES[b].n
		var done = i < st
		var cur = i == st
		var v = _card(box, D.MINT if done else (D.AMBER if cur else Color(0, 0, 0, 0)))
		var r = _row(v)
		_lbl(r, "%d. %s" % [i + 1, stg.n], 19, D.INK if (done or cur) else D.DIM, true)
		var tag = _lbl(r, "Built" if done else ("In progress" if cur else "Locked"), 13, D.MINT if done else (D.AMBER if cur else D.DIM))
		tag.size_flags_horizontal = Control.SIZE_SHRINK_END
		tag.autowrap_mode = TextServer.AUTOWRAP_OFF
		if done or cur:
			_lbl(v, stg.d, 13, D.DIM)
		if unl != "":
			_lbl(v, ("Opened " if done else "Opens ") + unl, 13, D.BIOMES[D.BIOME_ORDER[i + 1]].col if (done or cur) else D.DIM)
		elif i == D.DRILL.size() - 1:
			_lbl(v, "Fires the drill. Unlocks the Voidbreaker livery.", 13, D.VIOLET if (done or cur) else D.DIM)
		if cur:
			var paid: Dictionary = S.d.drill_paid
			var tot = 0.0
			var got = 0.0
			for k in stg.c:
				var need: int = stg.c[k]
				var have: int = int(paid.get(k, 0))
				tot += need
				got += have
				var stock: int = S.d.credits if k == "cr" else int(S.d.stores.get(k, 0))
				var nm: String = "Credits" if k == "cr" else D.MAT[k].n
				_lbl(v, "%s: %d / %d%s" % [nm, have, need, "" if have >= need else "  (you have %d)" % stock], 14, D.MINT if have >= need else (D.INK if stock > 0 else Color("ef8a75")))
			_bar(v, got / tot, D.AMBER)
			var br = _row(v, 6)
			var cb = _btn(br, "Contribute what I have", _contribute, _can_contribute())
			cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_track_btn(br, "drill")
	if st >= D.DRILL.size():
		_note("The drill has fired. Its light runs down into the deep, and the guilds sing your clan's name.", D.VIOLET)

func _can_contribute() -> bool:
	var st: int = int(S.d.drill)
	if st >= D.DRILL.size():
		return false
	for k in D.DRILL[st].c:
		var left: int = int(D.DRILL[st].c[k]) - int(S.d.drill_paid.get(k, 0))
		var stock: int = S.d.credits if k == "cr" else int(S.d.stores.get(k, 0))
		if left > 0 and stock > 0:
			return true
	return false

func _contribute() -> void:
	var st: int = int(S.d.drill)
	var stg: Dictionary = D.DRILL[st]
	var parts = []
	for k in stg.c:
		var left: int = int(stg.c[k]) - int(S.d.drill_paid.get(k, 0))
		if left <= 0:
			continue
		var q: int
		if k == "cr":
			q = mini(left, S.d.credits)
			S.d.credits -= q
		else:
			q = mini(left, int(S.d.stores.get(k, 0)))
			S.d.stores[k] -= q
		if q > 0:
			S.d.drill_paid[k] = int(S.d.drill_paid.get(k, 0)) + q
			parts.append("%d %s" % [q, "cr" if k == "cr" else D.MAT[k].n])
	var complete = true
	for k in stg.c:
		if int(S.d.drill_paid.get(k, 0)) < int(stg.c[k]):
			complete = false
	if complete:
		S.d.drill = st + 1
		S.d.drill_paid = {}
		g.story.on_drill_stage(st + 1)
		A.play("contract")
		var msg = "Stage %d, %s, is built!" % [st + 1, stg.n]
		for b in D.BIOME_ORDER:
			if int(D.BIOMES[b].stage) == st + 1:
				msg += " %s is open: pick it under Next sortie. %s" % [D.BIOMES[b].n, D.BIOMES[b].d]
				S.d.biome = b
		if S.d.drill >= D.DRILL.size():
			msg = "Ignition! The deep-void drill fires, a spear of violet light into the deep. The Voidbreaker livery is yours."
		_done(msg)
	else:
		if parts.is_empty():
			_done("Nothing in your stores that this stage still needs.")
			return
		A.play("pickup", -4.0, 0.8)
		_done("Contributed %s to the %s." % [", ".join(parts), stg.n.to_lower()])

# ---------------------------------------------------------------- story at the Hold
const LORE = preload("res://scripts/lore.gd")
const ART = preload("res://scripts/art.gd")

func _story_contracts() -> void:
	var qs = g.story.active_quests()
	if qs.is_empty():
		return
	_section("Story")
	for q in qs:
		var who: Dictionary = LORE.WHO[q.who]
		var v = _card(box, Color("f0c674"))
		_lbl(v, q.n, 19, Color("f0c674"), true)
		_lbl(v, "From %s · %d cr" % [who.n, q.cr], 13, D.DIM)
		_lbl(v, q.d, 14, D.INK)
		var prog: int = g.story.quest_prog(q)
		_bar(v, float(prog) / q.need, Color("f0c674"))
		_lbl(v, "%d / %d%s" % [prog, q.need, "  ·  hand over at the Hold by docking" if q.kind == "give" else ""], 14)

func _log() -> void:
	var total = LORE.CODEX.size()
	_section("The Log")
	_lbl(box, "%d of %d entries found. Echo-stones stand in every biome past the Hearthward; data-cores drop from wreck components." % [S.d.codex.size(), total], 13, D.DIM)
	if S.d.told.size() > 0:
		_section("Transmissions")
		var told: Array = S.d.told.duplicate()
		told.reverse()
		for id in told:
			if not LORE.TX.has(id):
				continue
			var tx: Dictionary = LORE.TX[id]
			var who: Dictionary = LORE.WHO[tx.who]
			var v = _card(box, who.col)
			_lbl(v, who.n, 15, who.col, true)
			_lbl(v, _voice(tx), 14, D.INK)
	for cat in LORE.CATS:
		var ids = S.d.codex.filter(func(id): return LORE.CODEX[id].cat == cat[0])
		var all = LORE.CODEX.keys().filter(func(id): return LORE.CODEX[id].cat == cat[0])
		_section("%s  %d/%d" % [cat[1], ids.size(), all.size()])
		if cat[0] == "echo":
			var r = _lbl(box, ", ".join(LORE.ECHO_BIOMES.map(func(b): return "%s %d/4" % [D.BIOMES[b].n.replace("The ", ""), g.story.echoes_heard(b)])), 13, D.DIM)
		for id in all:
			if not id in S.d.codex:
				continue
			var e: Dictionary = LORE.CODEX[id]
			var v = _card(box, D.MINT if cat[0] == "echo" else Color(0, 0, 0, 0))
			_lbl(v, e.n, 16, D.INK, true)
			_lbl(v, e.t, 14, D.INK if cat[0] != "echo" else Color(0.75, 1, 0.88))

## Brann and the Choir speak in fragments, set off in quotes.
func _voice(tx: Dictionary) -> String:
	return "\u201c%s\u201d" % tx.t if tx.who in ["brann", "choir"] else tx.t

# ---------------------------------------------------------------- transmission card
var tx_card: Control

## Every waiting transmission on one card, oldest first, scrolling if it runs long; one Continue clears them all.
func _show_inbox() -> void:
	if tx_card != null:
		tx_card.queue_free()
		tx_card = null
	var ids: Array = S.d.inbox.filter(func(i): return LORE.TX.has(i))
	if ids.is_empty():
		S.d.inbox.clear()
		return
	var first: Dictionary = LORE.TX[ids[0]]
	tx_card = Control.new()
	tx_card.set_anchors_preset(Control.PRESET_FULL_RECT)
	tx_card.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(tx_card)
	var dim = ColorRect.new()
	dim.color = Color(0, 0, 0, 0.75)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	tx_card.add_child(dim)
	var cc = CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tx_card.add_child(cc)
	var pc = PanelContainer.new()
	var ps = _sb(Color("120f0c"), 6, LORE.WHO[first.who].col)
	ps.border_width_left = 4
	ps.content_margin_left = 16
	ps.content_margin_right = 16
	ps.content_margin_top = 14
	ps.content_margin_bottom = 14
	pc.add_theme_stylebox_override("panel", ps)
	var w = minf(size.x - 28, 360)
	pc.custom_minimum_size = Vector2(w, 0)
	cc.add_child(pc)
	var v = VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	pc.add_child(v)
	var core_only = ids.all(func(i): return LORE.TX[i].who in ["brann", "choir"])
	_lbl(v, ("THE CORE STIRS" if core_only else "INCOMING TRANSMISSION") + (" · %d" % ids.size() if ids.size() > 1 else ""), 12, D.DIM, true)
	var sc = ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	var list = VBoxContainer.new()
	list.add_theme_constant_override("separation", 14)
	list.custom_minimum_size.x = w - 36
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(list)
	for i in ids.size():
		if i > 0:
			var sep = ColorRect.new()
			sep.color = Color(1, 1, 1, 0.08)
			sep.custom_minimum_size = Vector2(0, 1)
			list.add_child(sep)
		_tx_entry(list, LORE.TX[ids[i]], w - 36)
	var b = Button.new()
	b.text = "Continue"
	b.custom_minimum_size = Vector2(0, 46)
	b.pressed.connect(func():
		A.play("click", -4.0)
		S.d.inbox.clear()
		S.persist()
		_show_inbox())
	v.add_child(b)
	tx_scroll = sc
	tx_list = list
	_fit_tx.call_deferred()
	if not get_tree().process_frame.is_connected(_fit_tx):
		get_tree().process_frame.connect(_fit_tx, CONNECT_ONE_SHOT)
	A.play("scan_done", -6.0, 0.7 if first.who in ["brann", "choir"] else 1.0)

var tx_scroll: ScrollContainer
var tx_list: Control

## The scroll area takes what the messages need, up to most of the screen.
func _fit_tx() -> void:
	if is_instance_valid(tx_scroll) and is_instance_valid(tx_list):
		tx_scroll.custom_minimum_size.y = minf(tx_list.get_combined_minimum_size().y, size.y * 0.62)

## One speaker's message: portrait (art/portraits/<who>.png) beside name, role and text.
func _tx_entry(parent: Node, tx: Dictionary, w: float) -> void:
	var who: Dictionary = LORE.WHO[tx.who]
	var head = HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	parent.add_child(head)
	var pt: Texture2D = ART.tex("portraits/" + tx.who)
	if pt != null:
		var frame = PanelContainer.new()
		var fs = _sb(Color("0b0a08"), 4, who.col)
		for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
			fs.set_content_margin(side, 2)
		frame.add_theme_stylebox_override("panel", fs)
		var tr = TextureRect.new()
		tr.texture = pt
		tr.custom_minimum_size = Vector2(84, 84)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		frame.add_child(tr)
		head.add_child(frame)
	var names = VBoxContainer.new()
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.alignment = BoxContainer.ALIGNMENT_CENTER
	head.add_child(names)
	_lbl(names, who.n, 20, who.col, true)
	_lbl(names, who.role, 12, D.DIM)
	var body = _lbl(parent, _voice(tx), 16, D.INK if not tx.who in ["brann", "choir"] else Color(1, 0.95, 0.82))
	body.custom_minimum_size.x = w

func _cycle_gfx() -> void:
	var cur = g.GFX.find(S.d.get("gfx", "balanced"))
	var nq: String = g.GFX[(cur + 1) % g.GFX.size()]
	g.apply_gfx(nq)
	S.persist()
	_done({"high": "Graphics: High. Full sharpness, more heat and battery.", "balanced": "Graphics: Balanced. Sharp, and much lighter on the phone.",
		"battery": "Graphics: Battery saver. Lower resolution, no film grain. Coolest and longest-lasting."}[nq])

## Straight into the guided first flight, from wherever you are at the Hold.
func _replay_tut() -> void:
	S.d["tut_done"] = false
	S.persist()
	if settings != null:
		settings.queue_free()
		settings = null
	g.launch()

func _set_tab(id: String) -> void:
	tab = id
	render()
	scroll.scroll_vertical = 0

func _market() -> void:
	_section("Stores")
	var room: int = S.cap() - g.cargo_used()
	for k in D.ALL:
		var v = _card(box)
		var r = _row(v)
		var sw = ColorRect.new()
		sw.color = D.MAT[k].col
		sw.custom_minimum_size = Vector2(14, 14)
		sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		r.add_child(sw)
		var info = VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r.add_child(info)
		_lbl(info, "%s: %d" % [D.MAT[k].n, S.d.stores[k]], 15)
		_lbl(info, "%d cr each%s" % [D.MAT[k].price, (" · %d loaded" % g.cargo[k]) if (k in D.RAW and g.cargo[k] > 0) else ""], 13, D.DIM)
		var tn = _tracked_short(k)
		if tn > 0:
			_lbl(info, "Tracked goals need %d. Think before selling." % tn, 13, D.MINT)
		var bt = _row(v, 6)
		var have: int = S.d.stores[k]
		if k in D.RAW:
			var kk: String = k
			_btn(bt, "Load", func(): _load(kk), have > 0 and room > 0, true, true)
		var k2: String = k
		_btn(bt, "Sell 10", func(): _sell(k2, 10), have > 0, false, true)
		_btn(bt, "Sell all", func(): _sell(k2, -1), have > 0, true, true)
	_lbl(box, "Raw ore and scrap sell cheap. Load them into your hold and fly them to Emberdeep Smelter to make ingots. Hold: %d/%d." % [g.cargo_used(), S.cap()], 13, D.DIM)
	_section("Smelter jobs")
	_jobs(false)

var preview_flash = false

func _ship_tab() -> void:
	_tracking_summary()
	var pv = preload("res://scripts/ship_preview.gd").new()
	box.add_child(pv)
	if preview_flash:
		pv.flash = 0.6
		preview_flash = false
	var mh = S.max_hull()
	_section("Hull %d / %d" % [roundi(g.hull), mh])
	_bar(box, g.hull / mh, D.RED if g.hull / mh < 0.4 else D.MINT)
	var need = ceili(mh - g.hull)
	var afford = mini(need, S.d.credits / 2)
	_btn(box, "Hull at full strength" if need < 1 else "Repair %d hull (%d cr)" % [afford, afford * 2], _repair, need >= 1 and afford > 0)
	_section("Ship upgrades")
	for u in D.UPS:
		var l = S.up(u.id)
		var v = _card(box)
		var r = _row(v)
		_lbl(r, u.n, 21, D.INK, true)
		var pips = _row(r, 4)
		for i in u.c.size():
			var pip = ColorRect.new()
			pip.color = D.AMBER if i < l else Color("3a3326")
			pip.custom_minimum_size = Vector2(14, 8)
			pip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			pips.add_child(pip)
		_lbl(v, D.up_desc(u.id, l), 13, D.DIM)
		if l < u.c.size():
			var c: Dictionary = u.c[l]
			_lbl(v, _cost_txt(c), 13, D.MINT if g.can_buy(c) else Color("ef8a75"))
			var uid: String = u.id
			var br = _row(v, 6)
			var ib = _btn(br, "Install level %d" % (l + 1), func(): _buy(uid), g.can_buy(c))
			ib.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_track_btn(br, "up:" + uid)
		else:
			_lbl(v, "Fully upgraded", 14, D.MINT)
	_section("Livery")
	_chips("liv", D.LIV)
	_section("Engine trail")
	_chips("trl", D.TRL)

## Track / Tracking toggle for an upgrade level or the drill stage.
func _track_btn(parent: Node, key: String) -> void:
	var on: bool = g.is_tracked(key)
	var b = _btn(parent, "Tracking" if on else "Track", func(): _done(g.toggle_track(key)), true, not on, true)
	b.custom_minimum_size.x = 96
	if on:
		b.add_theme_color_override("font_color", D.VOID)

## What every pinned goal still needs, with progress bars and a button to build it right there.
## Shown at the top of the Ship tab.
func _tracking_summary() -> void:
	var goals = g.track_goals()
	if goals.is_empty():
		_note("Tap Track on an upgrade (or the current drill stage) to pin it. What it still needs then shows while you fly.", D.MINT)
		return
	_section("Tracking")
	for gl in goals:
		var v = _card(box, D.MINT if gl.ready else D.BRASS)
		var r = _row(v)
		var tl = _lbl(r, gl.name, 18, D.INK, true)
		tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var key: String = gl.key
		_btn(r, "Untrack", func(): _done(g.toggle_track(key)), true, true, true)
		var tot = 0.0
		var got = 0.0
		for ln in gl.lines:
			# every material weighs the same, so 400 credits can't drown out 8 ore
			tot += 1.0
			got += minf(1.0, float(ln.have) / ln.need)
			var nm: String = "Credits" if ln.k == "cr" else D.MAT[ln.k].n
			_lbl(v, "%s: %d / %d%s" % [nm, mini(ln.have, ln.need), ln.need, ("  (+%d smelting at Emberdeep)" % ln.smelt) if ln.smelt > 0 else ""], 14, D.MINT if ln.have >= ln.need else D.INK)
		_bar(v, got / maxf(1.0, tot), D.MINT if gl.ready else D.AMBER)
		# same purchase paths as the Ship and Drill tabs; solid once everything is in hand
		if key == "drill":
			_btn(v, "Contribute what I have", _contribute, _can_contribute(), not gl.ready, true)
		else:
			var uid: String = key.substr(3)
			var l: int = S.up(uid)
			for u in D.UPS:
				if u.id == uid:
					_btn(v, "Install level %d" % (l + 1), func(): _buy(uid), g.can_buy(u.c[l]), not gl.ready, true)

## How many of a material your pinned goals still need beyond what you hold (0 if none).
func _tracked_short(k: String) -> int:
	var short = 0
	for gl in g.track_goals():
		for ln in gl.lines:
			if ln.k == k:
				short = maxi(short, ln.need)
	return short

func _cost_txt(c: Dictionary) -> String:
	var parts = ["%d cr" % c.get("cr", 0)]
	for k in D.ALL:
		if c.has(k):
			parts.append("%d %s (have %d)" % [c[k], D.MAT[k].n, S.d.stores[k]])
	return "Needs: " + ", ".join(parts)

func _jobs(collect: bool) -> void:
	if S.d.jobs.is_empty():
		_lbl(box, "No smelting jobs.", 14, D.DIM)
		return
	var i = 0
	for j in S.d.jobs:
		var left: float = g.job_left(j)
		var done = left <= 0
		var v = _card(box)
		var r = _row(v)
		_lbl(r, D.meth(j.m).n, 19, D.INK, true)
		var tl = _lbl(r, "Ready" if done else _fmt(left), 15, D.MINT if done else D.AMBER)
		tl.size_flags_horizontal = Control.SIZE_SHRINK_END
		tl.autowrap_mode = TextServer.AUTOWRAP_OFF
		var fill = _bar(v, 1.0 - left / j.dur, D.MINT if done else D.AMBER)
		_lbl(v, _out_txt(j.out), 14, D.DIM)
		job_refs.append({"j": j, "lbl": tl, "fill": fill})
		if collect and done:
			var idx = i
			_btn(v, "Collect into hold", func(): _collect(idx), S.cap() - g.cargo_used() > 0)
		i += 1

func _contracts(with_offers: bool) -> void:
	if with_offers:
		_story_contracts()
	_section("Guild contracts")
	if S.d.active.is_empty():
		_lbl(box, "No active contracts.", 14, D.DIM)
	for c in S.d.active:
		var gd: Dictionary = D.GUILDS[c.g]
		var v = _card(box, gd.col)
		_lbl(v, c.txt, 19, D.INK, true)
		_lbl(v, "%s · %d cr · +%d standing" % [gd.n, c.cr, c.rep], 13, D.DIM)
		_bar(v, float(c.prog) / c.n, gd.col)
		var r = _row(v)
		_lbl(r, "%d / %d" % [c.prog, c.n], 14)
		if with_offers:
			var cid: String = c.id
			_btn(r, "Abandon", func(): _abandon(cid), true, true, true)
	if not with_offers:
		return
	_lbl(box, "Offers" + (" (three active is the most you can carry)" if S.d.active.size() >= 3 else ""), 14, D.DIM)
	for gk in D.GUILDS:
		var c: Dictionary = S.d.offers[gk]
		var gd: Dictionary = D.GUILDS[gk]
		var v = _card(box)
		var r = _row(v)
		_lbl(r, gd.n, 14, gd.col)
		var tn = _lbl(r, D.TNAME[g.tier_of(gk)], 13, D.DIM)
		tn.size_flags_horizontal = Control.SIZE_SHRINK_END
		tn.autowrap_mode = TextServer.AUTOWRAP_OFF
		_lbl(v, c.txt, 19, D.INK, true)
		_lbl(v, "%d cr · +%d standing" % [c.cr, c.rep], 13, D.DIM)
		var bt = _row(v, 6)
		var g2: String = gk
		_btn(bt, "Accept", func(): _accept(g2), S.d.active.size() < 3, false, true)
		_btn(bt, "Show another", func(): _pass(g2), true, true, true)

func _guilds() -> void:
	_section("Guild standing")
	for gk in D.GUILDS:
		var gd: Dictionary = D.GUILDS[gk]
		var t: int = g.tier_of(gk)
		var r_: int = S.d.rep[gk]
		var v = _card(box, gd.col)
		var r = _row(v)
		_lbl(r, gd.n, 21, gd.col, true)
		var tn = _lbl(r, D.TNAME[t], 14)
		tn.size_flags_horizontal = Control.SIZE_SHRINK_END
		tn.autowrap_mode = TextServer.AUTOWRAP_OFF
		_lbl(v, gd.d, 13, D.DIM)
		var nx: int = D.TIERS[t + 1] if t + 1 < D.TIERS.size() else -1
		_bar(v, float(r_ - D.TIERS[t]) / (nx - D.TIERS[t]) if nx > 0 else 1.0, gd.col)
		var stand = "%d standing · highest honour" % r_
		if nx > 0:
			stand = "%d / %d standing to %s" % [r_, nx, D.TNAME[t + 1]]
		_lbl(v, stand, 13, D.DIM)
		for x in D.SPECS:
			if x.g != gk:
				continue
			var line = HSeparator.new()
			v.add_child(line)
			var rr = _row(v)
			_lbl(rr, x.n, 15)
			var tl = _lbl(rr, D.TNAME[x.t], 13, D.DIM)
			tl.size_flags_horizontal = Control.SIZE_SHRINK_END
			tl.autowrap_mode = TextServer.AUTOWRAP_OFF
			_lbl(v, x.d, 13, D.DIM)
			if S.spec(x.id):
				_lbl(v, "Installed", 14, D.MINT)
			elif t >= x.t:
				_lbl(v, _cost_txt(x.c), 13, D.MINT if g.can_buy(x.c) else Color("ef8a75"))
				var sid: String = x.id
				_btn(v, "Install", func(): _spec(sid), g.can_buy(x.c))
			else:
				_lbl(v, "Locked until %s" % D.TNAME[x.t], 13, D.DIM)

func _chips(key: String, src: Dictionary) -> void:
	var flow = HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 6)
	flow.add_theme_constant_override("v_separation", 6)
	box.add_child(flow)
	for id in src:
		var o: Dictionary = src[id]
		var ok: bool = (not o.has("g") or g.tier_of(o.g) >= o.t) and (not o.has("drill") or int(S.d.drill) >= int(o.drill)) and (not o.has("echoes") or g.story.echoes_heard() >= int(o.echoes))
		var cur: bool = S.d.cos[key] == id
		var label: String = o.n
		if not ok:
			if o.has("echoes"):
				label = "%s · %d/%d echoes" % [o.n, g.story.echoes_heard(), o.echoes]
			elif o.has("drill"):
				label = "%s · drill fired" % o.n
			else:
				label = "%s · %s %s" % [o.n, D.GUILDS[o.g].n.split(" ")[0], D.TNAME[o.t]]
		var b = _btn(flow, label, func(): _cos(key, id), ok, not cur, true)
		if cur:
			b.text = "› " + label

# ---------------------------------------------------------------- Emberdeep
func _render_smelter() -> void:
	_header("Emberdeep Smelter", "Guild refinery · jobs run while you fly", Color("ff5a3c"))
	_note(g.run_log, Color("ff5a3c"))
	_section("In your hold")
	var any = false
	for k in D.ALL:
		if g.cargo[k] > 0:
			any = true
			var r = _row(box)
			var sw = ColorRect.new()
			sw.color = D.MAT[k].col
			sw.custom_minimum_size = Vector2(14, 14)
			sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			r.add_child(sw)
			_lbl(r, D.MAT[k].n, 15)
			var n = _lbl(r, str(g.cargo[k]), 15)
			n.size_flags_horizontal = Control.SIZE_SHRINK_END
	if not any:
		_lbl(box, "Empty.", 14, D.DIM)
	_lbl(box, "Hold %d/%d." % [g.cargo_used(), S.cap()], 13, D.DIM)
	_section("Start a smelt")
	var rw: int = g.raw_in()
	if S.d.jobs.size() >= 4:
		_lbl(box, "All four furnaces are busy. Collect a finished job first.", 14, D.DIM)
	else:
		for m in D.METH:
			var fee: int = m.fee * rw
			var out = _preview(m)
			var v = _card(box)
			var r = _row(v)
			_lbl(r, m.n, 21, D.INK, true)
			var y = _lbl(r, "%d%% yield" % roundi(g.yld(m) * 100), 14, D.AMBER)
			y.size_flags_horizontal = Control.SIZE_SHRINK_END
			y.autowrap_mode = TextServer.AUTOWRAP_OFF
			_lbl(v, "%s %s%s." % [m.d, _fmt(g.mt(m)), (", %d cr per unit" % m.fee) if m.fee > 0 else ", no fee"], 13, D.DIM)
			if rw > 0:
				_lbl(v, "%d raw in, %s out%s" % [rw, _out_txt(out), (" · %d cr" % fee) if fee > 0 else ""], 14)
			var mid: String = m.id
			_btn(v, "Smelt %d units" % rw if rw > 0 else "No raw material aboard", func(): _smelt(mid), rw > 0 and S.d.credits >= fee)
	_section("Furnaces")
	_jobs(true)
	_contracts(false)
	_lbl(box, "Each smelt takes all the raw ore and scrap in your hold. Scrap smelts into Ferrite ingots. Collected ingots ride in your hold; haul them to Hearthvein Hold to sell or spend.", 13, D.DIM)

func _preview(m: Dictionary) -> Dictionary:
	var out = {}
	for k in D.RAW:
		var rk: String = D.REFOF[k]
		out[rk] = out.get(rk, 0) + floori(g.cargo[k] * g.yld(m))
	return out

# ---------------------------------------------------------------- actions
func _sell(k: String, n: int) -> void:
	var q: int = S.d.stores[k] if n < 0 else mini(n, S.d.stores[k])
	S.d.stores[k] -= q
	S.d.credits += q * D.MAT[k].price
	if q > 0:
		A.play("coins", -3.0, randf_range(0.95, 1.08))
	_done("Sold %d %s for %d cr." % [q, D.MAT[k].n, q * D.MAT[k].price])

func _load(k: String) -> void:
	var q = mini(S.d.stores[k], S.cap() - g.cargo_used())
	S.d.stores[k] -= q
	g.cargo[k] += q
	_done("Loaded %d %s into your hold for the smelter." % [q, D.MAT[k].n])

func _repair() -> void:
	var pts = mini(ceili(S.max_hull() - g.hull), S.d.credits / 2)
	g.hull = minf(S.max_hull(), g.hull + pts)
	S.d.credits -= pts * 2
	S.d.hull = g.hull
	if pts > 0:
		A.play("install", -6.0, 1.25)
	_done("Repaired %d hull for %d cr." % [pts, pts * 2])

func _buy(id: String) -> void:
	for u in D.UPS:
		if u.id != id:
			continue
		var l = S.up(id)
		var c: Dictionary = u.c[l]
		if not g.can_buy(c):
			return
		S.d.credits -= c.get("cr", 0)
		for k in D.ALL:
			if c.has(k):
				S.d.stores[k] -= c[k]
		S.d.up[id] = l + 1
		if id == "hull":
			g.hull += 25
			S.d.hull = g.hull
		A.play("install", -2.0)
		preview_flash = true
		_done("%s upgraded to level %d." % [u.n, l + 1])

func _accept(gk: String) -> void:
	if S.d.active.size() >= 3:
		return
	S.d.active.append(S.d.offers[gk])
	S.d.offers[gk] = g.gen_offer(gk)
	_done("Contract accepted for the %s." % D.GUILDS[gk].n)

func _pass(gk: String) -> void:
	S.d.offers[gk] = g.gen_offer(gk)
	_done()

func _abandon(cid: String) -> void:
	S.d.active = S.d.active.filter(func(c): return c.id != cid)
	_done("Contract abandoned. No standing lost; the guilds understand the void.")

func _cos(key: String, id: String) -> void:
	S.d.cos[key] = id
	preview_flash = true
	_done("%s set: %s." % ["Livery" if key == "liv" else "Engine trail", (D.LIV if key == "liv" else D.TRL)[id].n])

func _spec(id: String) -> void:
	for x in D.SPECS:
		if x.id != id:
			continue
		if S.spec(id) or g.tier_of(x.g) < x.t or not g.can_buy(x.c):
			return
		for k in x.c:
			if k == "cr":
				S.d.credits -= x.c[k]
			else:
				S.d.stores[k] -= x.c[k]
		S.d.spec[id] = true
		A.play("install", -2.0, 0.9)
		preview_flash = true
		_done("%s installed." % x.n)

func _smelt(mid: String) -> void:
	var m = D.meth(mid)
	var rw: int = g.raw_in()
	var fee: int = m.fee * rw
	if rw == 0 or S.d.credits < fee or S.d.jobs.size() >= 4:
		return
	var inp = {}
	var out = _preview(m)
	for k in D.RAW:
		inp[k] = g.cargo[k]
		g.cargo[k] = 0
	S.d.credits -= fee
	S.d.jobs.append({"m": mid, "in": inp, "out": out, "start": S.now(), "dur": g.mt(m)})
	A.play("smelt", -2.0, 1.1 if mid == "quick" else (0.85 if mid == "anc" else 1.0))
	var msg = "%s started on %d units. Out in %s: %s." % [m.n, rw, _fmt(g.mt(m)), _out_txt(out)]
	var cm: String = g.ev("smelt", {"m": mid, "units": rw})
	_done(msg + (" " + cm if cm != "" else ""))

func _collect(idx: int) -> void:
	if idx >= S.d.jobs.size():
		return
	var j: Dictionary = S.d.jobs[idx]
	var moved = 0
	for k in D.REF:
		var q = mini(int(j.out.get(k, 0)), S.cap() - g.cargo_used())
		g.cargo[k] += q
		j.out[k] = int(j.out.get(k, 0)) - q
		moved += q
	var left = 0
	for k in D.REF:
		left += int(j.out.get(k, 0))
	if left == 0:
		S.d.jobs.remove_at(idx)
	_done("Collected %d ingots. %d still in the furnace; your hold is full." % [moved, left] if left > 0 else "Collected %d ingots into your hold." % moved)
