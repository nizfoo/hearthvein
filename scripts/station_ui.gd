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
	var bg = ColorRect.new()
	bg.color = Color(0.03, 0.03, 0.04, 0.94)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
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

func _fit() -> void:
	position = Vector2.ZERO
	size = get_viewport().get_visible_rect().size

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

func _header(title: String, sub: String, col: Color) -> void:
	var h = _row(box)
	var v = VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	_lbl(v, title, 32, col, true)
	_lbl(v, sub, 13, D.DIM)
	var cr = _lbl(h, "%d cr" % S.d.credits, 28, D.INK, true)
	cr.size_flags_horizontal = Control.SIZE_SHRINK_END
	cr.autowrap_mode = TextServer.AUTOWRAP_OFF
	var tools = _row(box, 6)
	_btn(tools, "Sound: on" if A.enabled else "Sound: off", func(): A.set_enabled(not A.enabled); render(), true, true, true)
	_btn(tools, "Music: on" if A.music_on else "Music: off", func(): A.set_music(not A.music_on); render(), A.enabled, true, true)
	if not g.at_smelter:
		_btn(tools, "Replay tutorial", _replay_tut, S.d.get("tut_done", false), true, true)
	var tools2 = _row(box, 6)
	_btn(tools2, "Graphics: %s" % g.GFX_N[S.d.get("gfx", "balanced")], _cycle_gfx, true, true, true)
	var line = ColorRect.new()
	line.color = D.BRASS
	line.custom_minimum_size = Vector2(0, 2)
	box.add_child(line)

func _done(msg = null) -> void:
	if msg != null:
		g.run_log = msg
	S.persist()
	render()

# ---------------------------------------------------------------- Hearthvein Hold
func _render_hold() -> void:
	_header("Hearthvein Hold", "Prospectors' Guild station", D.AMBER)
	_note(g.run_log, D.AMBER)
	_destinations()
	var bar = _row(box, 4)
	for tb in [["contracts", "Contracts"], ["market", "Market"], ["ship", "Ship"], ["guilds", "Guilds"], ["drill", "Drill"]]:
		var id: String = tb[0]
		var b = _btn(bar, tb[1], func(): _set_tab(id), true, tab != id, true)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	match tab:
		"contracts": _contracts(true)
		"market": _market()
		"ship": _ship_tab()
		"guilds": _guilds()
		"drill": _drill()
	_lbl(box, "Contracts completed: %d. Runs flown: %d. Material gathered: %d units. Progress saves on this device." % [S.d.done, S.d.runs, S.d.mined], 13, D.DIM)

## Where the next sortie goes: one chip per biome the drill has opened.
func _destinations() -> void:
	var open = D.BIOME_ORDER.filter(func(b): return g.biome_open(b))
	if open.size() <= 1:
		return
	_lbl(box, "Next sortie", 13, D.DIM)
	var flow = HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 6)
	flow.add_theme_constant_override("v_separation", 6)
	box.add_child(flow)
	var cur: String = S.d.get("biome", "hearth")
	for b in open:
		var bb: String = b
		var btn = _btn(flow, ("● " if cur == b else "") + D.BIOMES[b].n, func(): S.d.biome = bb; _done(), true, cur != b, true)
		if cur == b:
			btn.add_theme_color_override("font_color", D.BIOMES[b].col.darkened(0.6))
	_lbl(box, D.BIOMES[cur].d if D.BIOMES.has(cur) else "", 13, D.DIM)

# ---------------------------------------------------------------- the deep-void drill
func _drill() -> void:
	var st: int = int(S.d.drill)
	_section("The deep-void drill")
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
			_btn(v, "Contribute what I have", _contribute, _can_contribute())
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

func _cycle_gfx() -> void:
	var cur = g.GFX.find(S.d.get("gfx", "balanced"))
	var nq: String = g.GFX[(cur + 1) % g.GFX.size()]
	g.apply_gfx(nq)
	S.persist()
	_done({"high": "Graphics: High. Full sharpness, more heat and battery.", "balanced": "Graphics: Balanced. Sharp, and much lighter on the phone.",
		"battery": "Graphics: Battery saver. Lower resolution, no film grain. Coolest and longest-lasting."}[nq])

func _replay_tut() -> void:
	S.d["tut_done"] = false
	_done("The tutorial will run on your next launch.")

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
			_btn(v, "Install level %d" % (l + 1), func(): _buy(uid), g.can_buy(c))
		else:
			_lbl(v, "Fully upgraded", 14, D.MINT)
	_section("Livery")
	_chips("liv", D.LIV)
	_section("Engine trail")
	_chips("trl", D.TRL)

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
		var ok: bool = (not o.has("g") or g.tier_of(o.g) >= o.t) and (not o.has("drill") or int(S.d.drill) >= int(o.drill))
		var cur: bool = S.d.cos[key] == id
		var label: String = o.n
		if not ok:
			label = "%s · drill fired" % o.n if o.has("drill") else "%s · %s %s" % [o.n, D.GUILDS[o.g].n.split(" ")[0], D.TNAME[o.t]]
		var b = _btn(flow, label, func(): _cos(key, id), ok, not cur, true)
		if cur:
			b.text = "● " + label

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
