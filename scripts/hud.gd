extends Control
## In-flight HUD, drawn in screen space. Same six lights as the world: colour is state.

var g  # main.gd

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = get_viewport().get_visible_rect().size
	get_viewport().size_changed.connect(func(): size = get_viewport().get_visible_rect().size)

func _txt(pos: Vector2, s: String, size: int, col: Color, align := 0, font: Font = null) -> void:
	var f: Font = font if font else D.font_body
	var w = f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var x = pos.x - (w / 2 if align == 1 else (w if align == 2 else 0.0))
	draw_string(f, Vector2(x, pos.y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)

func _bar(r: Rect2, frac: float, col: Color, bg := Color(0.94, 0.9, 0.83, 0.08)) -> void:
	draw_rect(r, bg)
	draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(frac, 0, 1), r.size.y)), col)

func _vbar(r: Rect2, frac: float, col: Color) -> void:
	var f = clampf(frac, 0, 1)
	draw_rect(r, Color(0.94, 0.9, 0.83, 0.12))
	draw_rect(Rect2(r.position.x, r.end.y - r.size.y * f, r.size.x, r.size.y * f), col)

func _wrap(s: String, w: float, size: int) -> Array:
	var out = []
	var line = ""
	for word in s.split(" "):
		var t = word if line == "" else line + " " + word
		if D.font_body.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > w and line != "":
			out.append(line)
			line = word
		else:
			line = t
	out.append(line)
	return out

## Units of ore delivered to the Hold after which the "tap an asteroid" line stops showing.
const HINT_UNTIL_MINED := 60

func _draw() -> void:
	var W: float = g.W
	var H: float = g.H
	if g.boom > 0:
		draw_rect(Rect2(0, 0, W, H), Color(1, 0.47, 0.31, g.boom * 0.3))
	if g.docked and g.tow == null:
		return
	var cpos: Vector2 = g.cam.get_screen_center_position()
	var ink = D.INK
	var ink8 = Color(ink.r, ink.g, ink.b, 0.8)
	# ---- top panel
	draw_rect(Rect2(0, 0, W, 64), Color(0.024, 0.027, 0.039, 0.85))
	draw_rect(Rect2(0, 64, W, 2), D.BRASS)
	var bx = 12.0
	var bw = W - 24
	var gx = W / 2
	var gy = H / 2 + 30
	var gh = 96.0
	var gt = gy - gh / 2
	if g.target != null and g.tow == null:
		var r: Dictionary = g.target
		var T: Dictionary = D.RT[r.t]
		var b: Vector2 = g.band_r(r)
		var ghost = Vector2.ZERO
		if T.has("pa") and S.up("tune") >= 1:
			ghost = g.band_r(r, 0.9)
		var d: float = r.pos.distance_to(g.ship.pos) - r.r
		var eff = exp(-pow((d - T.c) / T.w, 2))
		var sc: bool = r.scanned
		var in_w: bool = r.S >= b.x and r.S <= b.y
		var mcol: Color = (D.RED if r.S > 85 else Color("e8d9b5")) if not sc else (D.AMBER if r.S > b.y else (D.MINT if in_w else D.DIM))
		draw_rect(Rect2(bx, 12, bw, 12), Color(0.94, 0.9, 0.83, 0.08))
		if sc:
			if ghost != Vector2.ZERO:
				draw_rect(Rect2(bx + bw * ghost.x / 100, 12, bw * (ghost.y - ghost.x) / 100, 12), Color(1, 0.31, 0.64, 0.22))
			draw_rect(Rect2(bx + bw * b.x / 100, 12, bw * (b.y - b.x) / 100, 12), Color(0.3, 1, 0.71, 0.35))
		draw_rect(Rect2(bx + bw * 0.9, 12, bw * 0.1, 12), Color(1, 0.24, 0.18, 0.45))
		draw_rect(Rect2(bx + bw * minf(1, r.S / 100) - 2, 8, 4, 20), D.glow(mcol, 1.6))
		if g.flash > 0 and int(g.flash * 10) % 2 == 1:
			draw_rect(Rect2(bx, 12, bw, 12), D.glow(D.RED, 2), false, 2)
		_bar(Rect2(bx, 30, bw, 5), r.prog / 100.0, D.ORE[r.t].col if sc else Color("e8d9b5"))
		_txt(Vector2(bx, 54), "Stress", 12, ink8)
		var over: bool = r.S > b.y if sc else r.S > 85
		if r.get("warn", 0.0) > 0.0:
			_txt(Vector2(W / 2, 55), "Unstable pocket: ease off!", 15, D.glow(D.AMBER if int(g.t_now * 10) % 2 == 0 else D.RED, 1.5), 1)
		elif over:
			_txt(Vector2(W / 2, 55), "Overcharging: ease off" if sc else "Stress critical: ease off", 15, D.glow(D.RED if int(g.t_now * 6) % 2 == 0 else D.AMBER, 1.5), 1)
		else:
			var lbl = "%s-class · %d units" % [D.ORE[r.t].n, r["yield"]] if sc else ("Scanning %d%%" % roundi(r.sc * 100) if r.sc > 0 and g.P == 0 else "Unscanned · cut power to scan")
			_txt(Vector2(W / 2, 54), lbl, 12, ink8, 1)
		_txt(Vector2(W - 12, 54), "Out of range" if d >= D.RANGE else "Eff %d%%" % roundi(eff * 100), 12, ink8, 2)
		if d < D.RANGE:
			var lx = gx - 50
			var rx = gx + 42
			draw_rect(Rect2(lx - 3, gt - 3, 14, gh + 6), Color(0.024, 0.027, 0.039, 0.75))
			draw_rect(Rect2(rx - 3, gt - 3, 19, gh + 6), Color(0.024, 0.027, 0.039, 0.75))
			draw_rect(Rect2(lx, gt, 8, gh), Color(0.94, 0.9, 0.83, 0.12))
			if sc:
				if ghost != Vector2.ZERO:
					draw_rect(Rect2(lx - 3, gt + gh * (1 - ghost.y / 100), 3, gh * (ghost.y - ghost.x) / 100), Color(1, 0.31, 0.64, 0.7))
				draw_rect(Rect2(lx, gt + gh * (1 - b.y / 100), 8, gh * (b.y - b.x) / 100), Color(0.3, 1, 0.71, 0.5))
			draw_rect(Rect2(lx, gt, 8, gh * 0.1), Color(1, 0.24, 0.18, 0.65))
			draw_rect(Rect2(lx - 5, gt + gh * (1 - minf(1, r.S / 100)) - 2, 18, 4), D.glow(mcol, 1.8))
			_vbar(Rect2(rx, gt, 8, gh), eff, D.MINT if eff > 0.7 else (D.AMBER if eff > 0.35 else D.DIM))
			_vbar(Rect2(rx + 10, gt, 3, gh), r.prog / 100.0, D.ORE[r.t].col if sc else Color("e8d9b5"))
			var dd: float = d - T.c
			var hint = "closer" if dd > T.w * 0.45 else ("back off" if dd < -T.w * 0.45 else "")
			_txt(Vector2(lx + 4, gt + gh + 15), "stress", 11, Color(ink.r, ink.g, ink.b, 0.7), 1)
			_txt(Vector2(rx + 6, gt + gh + 15), hint if hint != "" else "sweet", 11, D.AMBER if hint != "" else D.MINT, 1)
		if over:
			var k = clampf((r.S - (b.y if sc else 85.0)) / (100 - (b.y if sc else 85.0)), 0, 1)
			draw_rect(Rect2(0, 0, W, H), Color(1, 0.35, 0.27, 0.25 + 0.5 * k * (0.6 + 0.4 * sin(g.t_now * 12))), false, 6 + 14 * k)
	elif g.locked_w != null and g.sal_info != null and g.tow == null:
		var w: Dictionary = g.locked_w
		var d: float = g.sal_info.d
		var eff: float = g.sal_info.eff
		var left = w.plates.filter(func(p): return p.hp > 0).size()
		var tot: int = w.plates.size()
		var hc: Color = D.RED if g.s_heat > 85 else (D.AMBER if g.s_heat > 60 else D.MINT)
		draw_rect(Rect2(bx, 12, bw, 12), Color(0.94, 0.9, 0.83, 0.08))
		draw_rect(Rect2(bx + bw * 0.6, 12, bw * 0.25, 12), Color(1, 0.67, 0.18, 0.3))
		draw_rect(Rect2(bx + bw * 0.85, 12, bw * 0.15, 12), Color(1, 0.24, 0.18, 0.45))
		draw_rect(Rect2(bx, 12, bw * clampf(g.s_heat / 100, 0, 1), 12), D.glow(hc, 1.3))
		_bar(Rect2(bx, 30, bw, 5), 1.0 - float(left) / tot, Color("93a9bf"))
		_txt(Vector2(bx, 54), "Heat", 12, ink8)
		if g.s_lock > 0:
			_txt(Vector2(W / 2, 54), "Scraper cooling %.1fs" % g.s_lock, 12, D.RED, 1)
		else:
			var lbl = "Scanning %d%%" % roundi(w.sc * 100) if (not w.scanned and w.sc > 0 and g.P == 0) else "%s · %d/%d plates" % [w.name, left, tot]
			_txt(Vector2(W / 2, 54), lbl, 12, ink8, 1)
		_txt(Vector2(W - 12, 54), "Out of range" if d >= 150 else "Eff %d%%" % roundi(eff * 100), 12, ink8, 2)
		if d < 150:
			var lx = gx - 50
			var rx = gx + 42
			draw_rect(Rect2(lx - 3, gt - 3, 14, gh + 6), Color(0.024, 0.027, 0.039, 0.75))
			draw_rect(Rect2(rx - 3, gt - 3, 14, gh + 6), Color(0.024, 0.027, 0.039, 0.75))
			draw_rect(Rect2(lx, gt, 8, gh), Color(0.94, 0.9, 0.83, 0.12))
			draw_rect(Rect2(lx, gt, 8, gh * 0.15), Color(1, 0.24, 0.18, 0.6))
			var hf = clampf(g.s_heat / 100, 0, 1)
			draw_rect(Rect2(lx, gt + gh * (1 - hf), 8, gh * hf), D.glow(hc, 1.4))
			_vbar(Rect2(rx, gt, 8, gh), eff, D.MINT if eff > 0.7 else (D.AMBER if eff > 0.35 else D.DIM))
			var dd = d - 45.0
			var hint = "closer" if dd > 11 else ("back off" if dd < -11 else "")
			_txt(Vector2(lx + 4, gt + gh + 15), "heat", 11, Color(ink.r, ink.g, ink.b, 0.7), 1)
			_txt(Vector2(rx + 4, gt + gh + 15), hint if hint != "" else "sweet", 11, D.AMBER if hint != "" else D.MINT, 1)
	else:
		# The how-to line is for new prospectors; once you've brought some ore home the panel stays quiet,
		# except to say the hold is full.
		var full = g.cargo_used() >= S.cap()
		if full or int(S.d.mined) < HINT_UNTIL_MINED:
			var msg = "Hold full. Haul it home or to Emberdeep." if full else "Tap an asteroid to mine it, or a wreck to salvage it."
			_txt(Vector2(W / 2, 40), msg, 12, Color(ink.r, ink.g, ink.b, 0.7), 1)

	# ---- minimap
	var mm = Rect2(12, 76, 92, 92)
	draw_rect(mm, Color(0.1, 0.09, 0.07, 0.8))
	draw_rect(mm, Color(0.73, 0.54, 0.24, 0.6), false, 1)
	var sc_m = mm.size.x / 2 / 2400.0
	var mc = mm.get_center()
	for w in g.wrecks:
		draw_rect(Rect2(mc + w.pos * sc_m - Vector2(2.5, 2.5), Vector2(5, 5)), Color("93a9bf"))
	for r in g.rocks:
		draw_rect(Rect2(mc + r.pos * sc_m - Vector2(1, 1), Vector2(2, 2)), D.ORE[r.t].col if r.scanned else Color("8a8478"))
	if g.well != null:
		draw_circle(mc + g.well.pos * sc_m, 3.5, D.VIOLET)
	for e in g.story.echoes:
		if not e.heard:
			var mp = mc + e.pos * sc_m
			draw_colored_polygon(PackedVector2Array([mp + Vector2(0, -3.5), mp + Vector2(2.5, 0), mp + Vector2(0, 3.5), mp + Vector2(-2.5, 0)]), D.MINT)
	for py in g.pylons:
		draw_rect(Rect2(mc + py.pos * sc_m - Vector2(1.5, 1.5), Vector2(3, 3)), Color("ff5a3c"))
	for c in g.chunks:
		draw_rect(Rect2(mc + c.pos * sc_m - Vector2(1, 1), Vector2(2, 2)), ink)
	for st in D.STA:
		draw_rect(Rect2(mc + st.pos * sc_m - Vector2(3, 3), Vector2(6, 6)), st.col)
	draw_circle(mc + g.ship.pos * sc_m, 2.5, Color.WHITE)
	if g.biome != "hearth":
		_txt(Vector2(mm.position.x, mm.end.y + 14), D.BIOMES[g.biome].n, 11, D.BIOMES[g.biome].col)

	# ---- story contracts first, then guild contracts (below the biome name when there is one)
	var i = 1 if g.biome != "hearth" else 0
	if g.tut < 0:
		for q in g.story.active_quests():
			if i >= 1:
				break
			var need = q.need
			var prog = g.story.quest_prog(q)
			var tq = "Story · %s %d/%d" % [q.n, prog, need]
			if q.kind == "heart" and g.story.heart_sc > 0:
				tq = "Story · scanning the heart %d%%" % roundi(g.story.heart_sc * 100)
			draw_rect(Rect2(12, 180 + i * 15, 3, 10), Color("f0c674"))
			_txt(Vector2(19, 189 + i * 15), tq, 11, Color("f0c674"))
			i += 1
	for c in S.d.active:
		if i >= 3:
			break
		var t = "%d/%d %s" % [c.prog, c.n, c.txt]
		var maxw = W - 80
		while D.font_body.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x > maxw and t.length() > 8:
			t = t.substr(0, t.length() - 2)
		if t != "%d/%d %s" % [c.prog, c.n, c.txt]:
			t += "…"
		draw_rect(Rect2(12, 180 + i * 15, 3, 10), D.GUILDS[c.g].col)
		_txt(Vector2(19, 189 + i * 15), t, 11, ink8)
		i += 1

	# ---- echo-stone hint
	if g.tut < 0:
		for e in g.story.echoes:
			if not e.heard and g.ship.pos.distance_to(e.pos) < 220:
				var msg = "Listening…" if e.sc > 0.05 else "Echo-stone. Fly close and hold still to listen"
				var tw = D.font_body.get_string_size(msg, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 24
				var r = Rect2(W / 2 - tw / 2 - 20, H - 186, tw, 28)
				draw_rect(r, Color(0.02, 0.04, 0.03, 0.85))
				draw_rect(r, Color(0.3, 1, 0.71, 0.6), false, 1.0)
				_txt(Vector2(r.get_center().x, r.position.y + 19), msg, 14, D.MINT, 1)
				break

	# ---- resource tracker: the strip right of the minimap, clear of messages and station labels
	if g.tut < 0 and S.d.track.size() > 0:
		var x0 = mm.end.x + 10
		var y = mm.position.y + 2
		var ybot = mm.end.y + 4
		var goals = g.track_goals()
		draw_rect(Rect2(x0 - 4, y - 2, W - 90 - x0 + 4, ybot - y + 2), Color(0.02, 0.02, 0.03, 0.55))
		for gi in goals.size():
			var gl = goals[gi]
			if y > ybot - 12:
				_txt(Vector2(x0, ybot - 2), "+%d more on the Ship tab" % (goals.size() - gi), 10, ink8)
				break
			_txt(Vector2(x0, y + 9), gl.name, 11, D.MINT if gl.ready else D.BRASS, 0, D.font_head)
			y += 13
			if gl.ready:
				_txt(Vector2(x0 + 4, y + 8), "Ready to build", 10, D.MINT)
				y += 12
			else:
				var shown = 0
				var short = gl.lines.filter(func(l): return l.have < l.need)
				for ln in short:
					if shown >= 3 or y > ybot - 10:
						_txt(Vector2(x0 + 4, y + 8), "+%d more" % (short.size() - shown), 10, ink8)
						y += 12
						break
					var nm: String = "Credits" if ln.k == "cr" else D.MAT[ln.k].n
					if ln.k != "cr":
						draw_rect(Rect2(x0 + 2, y + 2, 6, 6), D.MAT[ln.k].col)
					_txt(Vector2(x0 + 12, y + 8), "%s %d/%d%s" % [nm, mini(ln.have, ln.need), ln.need, (" +%d smelting" % ln.smelt) if ln.smelt > 0 else ""], 10, ink8)
					y += 12
					shown += 1
			y += 3

	# ---- station arrows
	var used = []
	for st in D.STA:
		var sp: Vector2 = st.pos - cpos + Vector2(W, H) / 2
		if sp.x < 0 or sp.x > W or sp.y < 0 or sp.y > H:
			var a = (sp - Vector2(W, H) / 2).angle()
			var e = Vector2(clampf(W / 2 + cos(a) * W, 60, W - 100), clampf(H / 2 + sin(a) * H, 190 if S.d.track.size() > 0 else 150, H - 140))
			for u in used:
				if u.distance_to(e) < 44:
					e.y += 48
			used.append(e)
			var tri = PackedVector2Array([e + Vector2(14, 0).rotated(a), e + Vector2(-8, -9).rotated(a), e + Vector2(-8, 9).rotated(a)])
			draw_colored_polygon(tri, D.glow(st.col, 1.3))
			_txt(e + Vector2(0, 26), "%s %d m" % ["Hold" if st.id == "hold" else "Smelter", roundi(st.pos.distance_to(g.ship.pos) / 10) * 10], 12, st.col, 1)

	# ---- power bar
	var pr: Rect2 = g.pwr_rect()
	draw_rect(pr, Color(0.1, 0.09, 0.07, 0.85))
	var pf: float = g.P
	draw_rect(Rect2(pr.position.x, pr.end.y - pr.size.y * pf, pr.size.x, pr.size.y * pf), D.glow(D.AMBER, 1.3 if g.pwr_id >= 0 else 1.0, 0.85))
	draw_rect(pr, D.BRASS, false, 1.5)
	for k in range(1, 4):
		draw_rect(Rect2(pr.position.x, pr.position.y + pr.size.y * k / 4.0, 8, 1), Color(ink.r, ink.g, ink.b, 0.25))
	draw_rect(Rect2(pr.position.x - 5, pr.end.y - pr.size.y * pf - 1.5, pr.size.x + 10, 3), ink)
	_txt(Vector2(pr.get_center().x, pr.position.y - 10), "PWR", 12, ink, 1)
	_txt(Vector2(pr.get_center().x, pr.end.y + 20), "%d%%" % roundi(pf * 100), 12, ink, 1)

	# ---- hull and hold
	var hy = H - 58
	var mh = S.max_hull()
	_txt(Vector2(12, hy), "Hull %d/%d" % [maxi(0, roundi(g.hull)), mh], 12, ink8)
	_bar(Rect2(12, hy + 6, 130, 6), g.hull / mh, D.RED if g.hull / mh < 0.35 else D.MINT, Color(0.94, 0.9, 0.83, 0.1))
	var cu: int = g.cargo_used()
	var cp = S.cap()
	_txt(Vector2(12, hy + 30), "Hold %d/%d" % [cu, cp], 12, ink8)
	if g.cargo.ri > 0 and D.SUBL[S.up("cryo")] > 0:
		_txt(Vector2(80, hy + 30), "· Rimefrost thawing", 12, D.glow(D.ORE.ri.col, 1.2, 0.6 + 0.4 * sin(g.t_now * 4)))
	draw_rect(Rect2(12, hy + 36, 130, 6), Color(0.94, 0.9, 0.83, 0.1))
	var cx = 12.0
	for k in D.ALL:
		var wdt = 130.0 * g.cargo[k] / cp
		draw_rect(Rect2(cx, hy + 36, wdt, 6), D.MAT[k].col)
		cx += wdt

	# ---- docking prompt
	var dm = dock_prompt()
	if dm != "":
		var tw = D.font_body.get_string_size(dm, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 28
		draw_rect(Rect2(W / 2 - tw / 2, H - 110, tw, 34), Color(0.1, 0.09, 0.07, 0.9))
		_txt(Vector2(W / 2, H - 88), dm, 14, D.MINT if g.dock_info.ok else D.AMBER, 1)
	if g.tow != null:
		_txt(Vector2(W / 2, H - 90), "Under tow. Tap to skip." if g.tow.ph == 1 else "Tug inbound. Tap to skip.", 14, D.AMBER, 1)

	# ---- joystick
	if g.stick != null:
		draw_arc(g.stick.o, 55, 0, TAU, 48, Color(ink.r, ink.g, ink.b, 0.18), 1.5)
		draw_circle(g.stick.o + g.stick.v, 18, Color(1, 0.67, 0.18, 0.3))

	# ---- tutorial: flashing arrows, labels and touch demos for every step
	if g.tut >= 0 and g.tow == null:
		_tutorial_guides(cpos, bx, bw)
		var cw = W - 82
		var lines = _wrap(g.TUT[g.tut], cw - 28, 15)
		var ch = 36 + lines.size() * 20 + 8
		var cy = H - 124 - ch
		var card = Rect2(12, cy, cw, ch)
		draw_rect(card, Color(0.04, 0.06, 0.06, 0.95))
		draw_rect(Rect2(12, cy, 4, ch), D.MINT)
		draw_rect(card, Color(0.3, 1, 0.71, 0.5), false, 1.5)
		_txt(Vector2(26, cy + 21), "FIRST FLIGHT · STEP %d OF %d" % [g.tut + 1, g.TUT.size()], 12, D.MINT, 0, D.font_head)
		_txt(Vector2(12 + cw - 14, cy + 21), "Skip", 13, D.AMBER, 2)
		g.tut_skip_rect = Rect2(12 + cw - 70, cy, 70, 34)
		for li in lines.size():
			_txt(Vector2(26, cy + 44 + li * 20), lines[li], 15, ink)
		if g.tut_intro > 0:
			var a = clampf(g.tut_intro / 0.6, 0, 1)
			draw_rect(Rect2(0, 190, W, 100), Color(0.02, 0.02, 0.03, 0.8 * a))
			_txt(Vector2(W / 2, 236), "YOUR FIRST SORTIE", 34, Color(0.94, 0.78, 0.45, a), 1, D.font_head)
			_txt(Vector2(W / 2, 268), "Follow the flashing arrows", 16, Color(0.3, 1, 0.71, a), 1)

	# ---- core messages
	if g.toast_t > 0:
		var a = minf(1.0, g.toast_t)
		var tw = minf(W - 130, D.font_body.get_string_size("Core › " + g.toast, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 24)
		var lines = _wrap("Core › " + g.toast, tw - 24, 14)
		var th = lines.size() * 19 + 14
		var tx = (W - tw) / 2 - 20
		# below every line drawn under the minimap (biome name, story and guild contracts)
		var ty = 184.0 + i * 15
		draw_rect(Rect2(tx, ty, tw, th), Color(0.1, 0.09, 0.07, 0.92 * a))
		draw_rect(Rect2(tx, ty, 3, th), Color(D.AMBER.r, D.AMBER.g, D.AMBER.b, a))
		for li in lines.size():
			_txt(Vector2(tx + 14, ty + 24 + li * 19), lines[li], 14, Color(ink.r, ink.g, ink.b, a))

# ---------------------------------------------------------------- tutorial guides
func _scr(p: Vector2, cpos: Vector2) -> Vector2:
	return p - cpos + Vector2(g.W, g.H) / 2

func _tutorial_guides(cpos: Vector2, bx: float, bw: float) -> void:
	var W: float = g.W
	var H: float = g.H
	var t: float = g.t_now
	var r = g.tut_rock if g.tut_rock != null and g.rocks.has(g.tut_rock) else null
	match g.tut:
		0:
			if r != null:
				_pointer(_scr(r.pos, cpos), "ASTEROID", D.MINT, r.r)
				# drag demo: a finger sweeping from the middle of the screen toward the rock
				var dir = (r.pos - g.ship.pos).normalized()
				var c0 = Vector2(W * 0.32, H * 0.66)
				var k = fposmod(t, 1.6) / 1.6
				var fp = c0 + dir * 70 * minf(1.0, k * 1.4)
				draw_line(c0, fp, Color(0.94, 0.9, 0.83, 0.35), 3.0)
				_finger(fp, k < 0.85)
				_txt(c0 + Vector2(0, -30), "DRAG TO FLY", 15, Color(0.94, 0.9, 0.83, 0.9), 1, D.font_head)
		1:
			if r != null:
				var sp = _scr(r.pos, cpos)
				_pointer(sp, "TAP THE ASTEROID", D.MINT, r.r)
				_finger(sp, fposmod(t, 1.0) < 0.5)
		2:
			if r != null:
				var sp = _scr(r.pos, cpos)
				_pointer(sp, "SCANNING", D.CYAN, r.r)
				draw_arc(sp, r.r + 14, -PI / 2, -PI / 2 + TAU * clampf(r.sc, 0, 1), 48, D.glow(D.CYAN, 1.6), 4.0)
		3:
			var pr: Rect2 = g.pwr_rect()
			var fl = 0.6 + 0.4 * absf(sin(t * 6))
			draw_rect(pr.grow(5), D.glow(D.MINT, 1.6, fl), false, 3.0)
			var ay = pr.position.y + pr.size.y * 0.55
			_arrow(Vector2(pr.position.x - 14 - 6 * sin(t * 6), ay), 0.0, D.MINT, fl)
			_label(Vector2(pr.position.x - 92, ay - 34), "SLIDE UP", D.MINT)
			var k = fposmod(t, 1.8) / 1.8
			_finger(Vector2(pr.get_center().x, pr.end.y - 20 - pr.size.y * 0.45 * minf(1.0, k * 1.3)), k < 0.85)
			_band_arrow(bx, bw)
		4:
			if r != null:
				_pointer(_scr(r.pos, cpos), "STAY IN THE TEAL RING", D.MINT, r.r + D.RT[r.t].c)
			_band_arrow(bx, bw)
		5:
			var best = null
			var bd = INF
			for c in g.chunks:
				var d = c.pos.distance_to(g.ship.pos)
				if d < bd:
					bd = d
					best = c
			if best != null:
				_pointer(_scr(best.pos, cpos), "FLY OVER THE ORE", D.AMBER, 10)
		6:
			var st: Dictionary = D.STA[0]
			var bi = 0
			var bd = INF
			for i in 3:
				var d = g.port_pos(st, i).distance_to(g.ship.pos)
				if d < bd:
					bd = d
					bi = i
			_pointer(_scr(g.port_pos(st, bi), cpos), "DOCK HERE", D.AMBER, 16)

## A big flashing arrow over a target with a label above; at the screen edge when the target is off-screen.
func _pointer(sp: Vector2, label: String, col: Color, rad: float) -> void:
	var W: float = g.W
	var H: float = g.H
	var t: float = g.t_now
	var fl = 0.55 + 0.45 * absf(sin(t * 6))
	if sp.x > 30 and sp.x < W - 70 and sp.y > 110 and sp.y < H - 150:
		draw_arc(sp, rad + 8 + 4 * absf(sin(t * 6)), 0, TAU, 48, D.glow(col, 1.5, fl), 3.0)
		var tip = sp + Vector2(0, -rad - 14 - 7 * absf(sin(t * 5)))
		_arrow(tip, PI / 2, col, fl)
		_label(tip + Vector2(-60, -64), label, col)
	else:
		var c = Vector2(W / 2, H / 2)
		var dir = (sp - c).normalized()
		var e = c + dir * 1000
		e.x = clampf(e.x, 50, W - 90)
		e.y = clampf(e.y, 210, H - 250)
		_arrow(e + dir * 6 * sin(t * 6), dir.angle(), col, fl)
		var dist = roundi((sp - c).length())
		var lp = e - dir * 54 + Vector2(-60, -14)
		lp.y = clampf(lp.y, 230, H - 270)
		_label(lp, "%s · %d m" % [label, dist], col)

## Arrow whose tip is at p, pointing along angle a.
func _arrow(p: Vector2, a: float, col: Color, fl: float) -> void:
	var pts = PackedVector2Array([Vector2(0, 0), Vector2(-20, -16), Vector2(-20, -7), Vector2(-42, -7), Vector2(-42, 7), Vector2(-20, 7), Vector2(-20, 16)])
	var out = PackedVector2Array()
	for q in pts:
		out.append(p + q.rotated(a))
	draw_colored_polygon(out, Color(col.r, col.g, col.b, fl))
	out.append(out[0])
	draw_polyline(out, Color(0.02, 0.02, 0.03, 0.9), 2.0)

func _label(p: Vector2, text: String, col: Color) -> void:
	var f: Font = D.font_head
	var w = f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 18
	var r = Rect2(p + Vector2(60 - w / 2, 0), Vector2(w, 26))
	r.position.x = clampf(r.position.x, 6, g.W - w - 6)
	draw_rect(r, Color(0.02, 0.03, 0.03, 0.9))
	draw_rect(r, col, false, 1.5)
	_txt(Vector2(r.get_center().x, r.position.y + 19), text, 15, col, 1, f)

## A ghost fingertip: a filled dot while pressed, a ring when lifted.
func _finger(p: Vector2, down: bool) -> void:
	if down:
		draw_circle(p, 16, Color(0.94, 0.9, 0.83, 0.25))
		draw_circle(p, 9, Color(0.94, 0.9, 0.83, 0.75))
	else:
		draw_arc(p, 16, 0, TAU, 32, Color(0.94, 0.9, 0.83, 0.5), 2.0)

## Points at the green band on the stress gauge at the top.
func _band_arrow(bx: float, bw: float) -> void:
	var tg = g.target
	if tg == null:
		return
	var b: Vector2 = g.band_r(tg)
	var x = bx + bw * (b.x + b.y) / 200.0
	var t: float = g.t_now
	var fl = 0.55 + 0.45 * absf(sin(t * 6))
	_arrow(Vector2(x, 28 + 5 * absf(sin(t * 5))), -PI / 2, D.MINT, fl)
	_label(Vector2(x - 60, 76), "KEEP STRESS IN GREEN", D.MINT)


## The docking hint at the bottom of the screen, or "" when none should show. Only while coming in:
## leaving a port, as every launch and undock does, shows nothing.
func dock_prompt() -> String:
	var di = g.dock_info
	if di == null or g.t_now <= g.beam_grace or not (g.tut < 0 or g.tut == 6) or di.d >= 220:
		return ""
	var vr: float = (g.ship.pos - di.s.pos).normalized().dot(g.ship.vel)
	if not ((di.d < 60 and vr < 5.0) or (di.sp > 5 and vr < 0)):
		return ""
	if di.ok:
		return "Clamping…"
	if g.beam != null and g.beam.k > 0.5:
		return "Tractor beam locked. Hold steady"
	if di.d > 60:
		return "Approach port %s between the guide rails" % "ABC"[di.i]
	if di.sp >= 35:
		return "Too fast: %d, ease below 35" % roundi(di.sp)
	return "Point your nose into the port" if di.al >= 0.6 else "Ease into the clamps"
