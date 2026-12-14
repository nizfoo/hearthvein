extends Node2D
## Draws the game world in world coordinates. Matter is dark; only working things emit (HDR colours feed the glow).

var g  # main.gd

var stars = []
var nebulae = []
var soft: Texture2D
const SHIP = preload("res://scripts/ship_art.gd")

func _ready() -> void:
	soft = preload("res://scripts/glow_draw.gd").make_dot(256)
	for i in 160:
		stars.append({"p": Vector2(randf() * 2000, randf() * 2000), "s": randf_range(0.6, 1.8), "par": randf_range(0.15, 0.6), "a": randf_range(0.25, 0.8)})
	nebulae = [
		{"p": Vector2(0.85, 0.15), "r": 360.0, "c": Color("1b6f86")},
		{"p": Vector2(0.1, 0.85), "r": 320.0, "c": Color("5a2a9e")},
		{"p": Vector2(0.5, 0.5), "r": 420.0, "c": Color("7a2414")},
	]

func _draw() -> void:
	var cpos: Vector2 = g.cam.get_screen_center_position()
	var tl: Vector2 = cpos - Vector2(g.W, g.H) / 2
	_backdrop(tl, cpos)
	for st in D.STA:
		if absf(st.pos.x - cpos.x) < g.W / 2 + 260 and absf(st.pos.y - cpos.y) < g.H / 2 + 260:
			_station(st)
	if g.target != null:
		_target_marks(g.target)
	for r in g.rocks:
		if absf(r.pos.x - cpos.x) < g.W / 2 + 90 and absf(r.pos.y - cpos.y) < g.H / 2 + 90:
			_rock(r)
	for w in g.wrecks:
		if absf(w.pos.x - cpos.x) < g.W / 2 + w.R + 40 and absf(w.pos.y - cpos.y) < g.H / 2 + w.R + 40:
			_wreck(w)
	for c in g.chunks:
		_chunk(c)
	if S.up("vac") > 0 and not g.docked:
		_dashed_circle(g.ship.pos, D.VAC[S.up("vac")], Color(0.64, 0.42, 1.0, 0.22), 1.0, 40)
	if g.laser_on:
		_beam(g.muzzle(false), g.laser_hit, g.laser_col, g.laser_eff * g.P)
	if g.sal_on and g.sal_info != null:
		var hc: Color = D.RED if g.s_heat > 85 else (D.AMBER if g.s_heat > 60 else D.MINT)
		_beam(g.muzzle(true), g.sal_info.pw, hc, g.sal_info.eff * g.P)
		draw_arc(g.sal_info.pw, D.CELL * 0.75, 0, TAU, 24, D.glow(Color("ffd28a"), 1.4, 0.5), 1.0)
	for rg in g.rings:
		draw_arc(rg.pos, rg.r, 0, TAU, 48, Color(rg.col.r, rg.col.g, rg.col.b, rg.col.a * rg.l), 2.0 + 4.0 * rg.l)
	if g.tow != null:
		_tug()
	if not g.docked or g.tow != null:
		_ship()
	if g.clamp_t > 0:
		draw_arc(g.ship.pos, 24, -PI / 2, -PI / 2 + TAU * g.clamp_t, 32, D.glow(D.MINT, 2.0), 3.0)
	for f in g.floats:
		_text_c(f.pos, f.t, 12, Color(D.INK.r, D.INK.g, D.INK.b, minf(1.0, f.l * 1.5)))

# ---------------------------------------------------------------- backdrop
var star_layers = []
var star_size = Vector2.ZERO

func _bake_stars() -> void:
	star_size = Vector2(g.W, g.H)
	star_layers = []
	for li in 3:
		var par = [0.18, 0.35, 0.55][li]
		var L = {"par": par, "w": [1.0, 1.3, 1.8][li], "pts": PackedVector2Array(), "cols": PackedColorArray()}
		for s in stars:
			var b = 0 if s.par < 0.28 else (1 if s.par < 0.45 else 2)
			if b != li:
				continue
			var p = Vector2(fposmod(s.p.x, g.W), fposmod(s.p.y, g.H))
			L.pts.append(p)
			L.pts.append(p + Vector2(s.s, 0))
			L.cols.append(Color(D.INK.r, D.INK.g, D.INK.b, s.a))
		star_layers.append(L)

const NEB_M := 60.0
var neb_tex: ImageTexture
var neb_size = Vector2.ZERO

## The nebulae are three huge soft discs. Drawn live they cover the screen nine times over every frame;
## baked into one small texture they cost a single full-screen pass.
func _bake_nebulae() -> void:
	neb_size = Vector2(g.W, g.H)
	var full = neb_size + Vector2(NEB_M, NEB_M) * 2
	var iw = 96
	var ih = maxi(8, roundi(iw * full.y / full.x))
	var img = Image.create(iw, ih, false, Image.FORMAT_RGBA8)
	for j in ih:
		for i in iw:
			var sp = Vector2((i + 0.5) / iw * full.x, (j + 0.5) / ih * full.y) - Vector2(NEB_M, NEB_M)
			var acc = Color(0, 0, 0, 0)
			for n in nebulae:
				var x = sp.distance_to(Vector2(n.p.x * g.W, n.p.y * g.H)) / (n.r * 1.4)
				if x >= 1.0:
					continue
				var a = exp(-x * x * 4.5) * (1.0 - x) * 0.22
				acc = Color(n.c.r * a + acc.r * (1 - a), n.c.g * a + acc.g * (1 - a), n.c.b * a + acc.b * (1 - a), a + acc.a * (1 - a))
			if acc.a > 0.0001:
				img.set_pixel(i, j, Color(acc.r / acc.a, acc.g / acc.a, acc.b / acc.a, acc.a))
	neb_tex = ImageTexture.create_from_image(img)

func _backdrop(tl: Vector2, cpos: Vector2) -> void:
	if nebulae.size() > 0:
		if neb_tex == null or neb_size != Vector2(g.W, g.H):
			_bake_nebulae()
		var shift = (-cpos * 0.02).clamp(Vector2(-NEB_M, -NEB_M), Vector2(NEB_M, NEB_M))
		draw_texture_rect(neb_tex, Rect2(tl - Vector2(NEB_M, NEB_M) + shift, neb_size + Vector2(NEB_M, NEB_M) * 2), false)
	# stars: three parallax layers baked once, each drawn as a 2x2 tile with a transform. No per-star work per frame.
	if star_layers.is_empty() or star_size != Vector2(g.W, g.H):
		_bake_stars()
	for L in star_layers:
		var off = Vector2(fposmod(-cpos.x * L.par, g.W), fposmod(-cpos.y * L.par, g.H))
		for ty in [-1, 0]:
			for tx in [-1, 0]:
				draw_set_transform(tl + off + Vector2(tx * g.W, ty * g.H), 0)
				draw_multiline_colors(L.pts, L.cols, L.w)
	draw_set_transform(Vector2.ZERO, 0)

# ---------------------------------------------------------------- stations
func _station(st: Dictionary) -> void:
	var t: float = g.t_now
	draw_set_transform(st.pos, 0)
	if st.id == "hold":
		_soft(Vector2.ZERO, 230, Color(1.0, 0.62, 0.2), 0.16)
		for i in 6:
			var a = i * 1.047 + t * D.SPIN
			_rrect(Vector2.ZERO, a, Rect2(48, -7, 46, 14), Color("2a2219"))
			_rrect(Vector2.ZERO, a, Rect2(88, -11, 12, 22), Color("7d6036"))
		var outer = _ngon(6, 96, 0.52)
		draw_colored_polygon(outer, Color("1f1912"))
		draw_polyline(_close(outer), D.BRASS, 3.0)
		draw_colored_polygon(_ngon(6, 62, 0.52), Color("2d2418"))
		for i in 12:
			var a = i * 0.5236 + 0.26
			draw_rect(Rect2(Vector2.from_angle(a) * 76 - Vector2(3, 2), Vector2(6, 4)), D.glow(D.AMBER, 1.6))
		_soft(Vector2.ZERO, 60, Color(1.0, 0.62, 0.2), 0.8)
		_soft(Vector2.ZERO, 26 + 2 * sin(t * 2), Color("fff1cf"), 1.0)
	else:
		_soft(Vector2.ZERO, 210, Color(1.0, 0.24, 0.18), 0.16)
		for i in 6:
			var a = i * 1.047 + t * D.SPIN
			_rrect(Vector2.ZERO, a, Rect2(48, -7, 46, 14), Color("4a2a1e"))
			_rrect(Vector2.ZERO, a, Rect2(88, -11, 12, 22), Color("b5603a"))
		var oct = _ngon(8, 60, 0.39)
		draw_colored_polygon(oct, Color("2e1d16"))
		draw_polyline(_close(oct), Color("b5603a"), 3.0)
		for i in 3:
			var a = i * 2.094 + 1.05 + t * D.SPIN
			draw_rect(Rect2(Vector2.from_angle(a) * 38 - Vector2(7, 7), Vector2(14, 14)), Color("1d130f"))
		_soft(Vector2.ZERO, 48, Color(1.0, 0.32, 0.15), 0.85)
		_soft(Vector2.ZERO, 24 + 3 * sin(t * 3), Color("ffd0a0"), 1.0)
	# docking ports
	for i in 3:
		var a: float = g.port_ang(i)
		var act: bool = g.dock_info != null and g.dock_info.s == st and g.dock_info.i == i
		var ok: bool = act and g.dock_info.ok
		if act:
			for side in [-14.0, 14.0]:
				var p0 = Vector2(140, side).rotated(a)
				var p1 = Vector2(300, side).rotated(a)
				draw_dashed_line(p0, p1, D.glow(D.AMBER, 1.3, 0.55), 1.5, 6.0)
		_rrect(Vector2.ZERO, a, Rect2(96, -21, 42, 8), Color("4d4029"))
		_rrect(Vector2.ZERO, a, Rect2(96, 13, 42, 8), Color("4d4029"))
		_rrect(Vector2.ZERO, a, Rect2(92, -21, 8, 42), Color("4d4029"))
		var lc: Color = D.glow(D.MINT, 2.2) if ok else (D.glow(D.AMBER, 1.8) if act else Color("7d6a45"))
		_rrect(Vector2.ZERO, a, Rect2(134, -23, 7, 7), lc)
		_rrect(Vector2.ZERO, a, Rect2(134, 16, 7, 7), lc)
		_text_c(Vector2.from_angle(a) * (D.PORT_R + 48) + Vector2(0, 4), "ABC"[i], 12, D.BRASS)
	_text_c(Vector2(0, -150), st.n, 14, st.col)
	draw_set_transform(Vector2.ZERO, 0)

# ---------------------------------------------------------------- rocks
const BASE := {"lu": Color("1b2a34"), "th": Color("2c1b27"), "ri": Color("62788a")}
const RIM := {"lu": Color("3f8ea0"), "th": Color("6a3050"), "ri": Color("bcd6e6")}

func _inset(pts: PackedVector2Array, c: Vector2, f: float) -> PackedVector2Array:
	var out = PackedVector2Array()
	for p in pts:
		out.append(c + (p - c) * f)
	return out

var _seqs = {}

## 0..n-1 as an index array, cached.
func _seq(n: int) -> PackedInt32Array:
	if not _seqs.has(n):
		var a = PackedInt32Array()
		for i in n:
			a.append(i)
		_seqs[n] = a
	return _seqs[n]

## Each rock's geometry is built once in its own local space; every frame we only set a transform.
func _rock_geo(r: Dictionary) -> Dictionary:
	if r.has("geo") and r.geo.rr == r.r:
		return r.geo
	var n: int = r.shape.size()
	var pts = PackedVector2Array()
	for i in n:
		pts.append(Vector2.from_angle(i * TAU / n) * r.r * r.shape[i])
	var base: Color = BASE.get(r.t, Color("2e2821"))
	var tri = PackedVector2Array()
	var fc = PackedColorArray()
	var nrm = PackedVector2Array()
	for i in n:
		var c: Color = base * r.shade[i]
		c.a = 1.0
		tri.append_array([Vector2.ZERO, pts[i], pts[(i + 1) % n]])
		fc.append_array([c, c, c])
		nrm.append(((pts[i] + pts[(i + 1) % n]) / 2).normalized())
	var extra = PackedVector2Array()
	if r.t == "lu":
		for i in range(0, n, 2):
			extra.append_array([Vector2.ZERO, pts[i]])
	var inset = _close(_inset(pts, Vector2.ZERO, 0.72)) if r.t == "ri" else PackedVector2Array()
	var spots = []
	for p in r.spots:
		spots.append({"pos": Vector2.from_angle(p.a) * r.r * p.d, "s": p.s, "col": D.glow(D.ORE[p.k].col, 1.8 if p.k != "fe" else 1.1), "vg": p.k == "vg", "ph": p.a * 5})
	r["geo"] = {"rr": r.r, "n": n, "pts": pts, "tri": tri, "fc": fc, "nrm": nrm, "outline": _close(pts), "extra": extra, "inset": inset, "spots": spots,
		"crack": PackedVector2Array([Vector2(-0.5, -0.2) * r.r, Vector2(-0.05, 0.15) * r.r, Vector2(0.35, -0.35) * r.r]),
		"crack2": PackedVector2Array([Vector2(-0.05, 0.15) * r.r, Vector2(0, 0.6) * r.r])}
	return r.geo

func _rock(r: Dictionary) -> void:
	var G = _rock_geo(r)
	var jit = Vector2.ZERO
	if r.get("warn", 0.0) > 0.0:
		jit = Vector2(randf_range(-2.5, 2.5), randf_range(-2.5, 2.5))
	draw_set_transform(r.pos + jit, r.ang)
	var n: int = G.n
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), _seq(n * 3), G.tri, G.fc)
	if r.t == "lu":
		draw_multiline(G.extra, Color(0.37, 0.9, 1.0, 0.25), 1.2)
	elif r.t == "ri":
		draw_polyline(G.inset, Color(0.9, 0.97, 1.0, 0.22), 1.5)
	elif r.t == "th":
		var k = 0.5 + 0.5 * sin(g.t_now * TAU / D.RT.th.pp + r.ph)
		for f in [0.35, 0.6]:
			draw_arc(Vector2.ZERO, r.r * f * (0.9 + 0.15 * k), 0, TAU, 24, Color(1, 0.31, 0.64, 0.15 + 0.35 * k), 1.5)
	draw_polyline(G.outline, RIM.get(r.t, Color("4a4036")), 2.5)
	# rim light: cool ambient from the upper left, hot amber where the laser falls. Directions go into rock space.
	var amb_dir = Vector2(-0.7, -0.7).rotated(-r.ang)
	var lit: bool = g.laser_on and g.target == r
	var ship_dir: Vector2 = (g.ship.pos - r.pos).normalized().rotated(-r.ang)
	var pts: PackedVector2Array = G.pts
	var amb_pts = PackedVector2Array()
	var amb_cols = PackedColorArray()
	var lit_pts = PackedVector2Array()
	var lit_cols = PackedColorArray()
	for i in n:
		var nm: Vector2 = G.nrm[i]
		var amb = nm.dot(amb_dir)
		if amb > 0.3:
			amb_pts.append(pts[i])
			amb_pts.append(pts[(i + 1) % n])
			amb_cols.append(Color(0.55, 0.65, 0.8, 0.5 * amb))
		if lit:
			var k = nm.dot(ship_dir)
			if k > 0.2:
				lit_pts.append(pts[i])
				lit_pts.append(pts[(i + 1) % n])
				lit_cols.append(D.glow(D.AMBER, 1.0 + 1.4 * k * g.P, 0.9))
	if amb_pts.size() > 0:
		draw_multiline_colors(amb_pts, amb_cols, 1.8)
	if lit_pts.size() > 0:
		draw_multiline_colors(lit_pts, lit_cols, 2.0)
	# veins (Voidglass glints through even unscanned)
	if r.scanned or r.comp.get("vg", 0.0) > 0.2:
		for sp in G.spots:
			if r.scanned or (sp.vg and sin(g.t_now * 3 + sp.ph) > 0.85):
				draw_circle(sp.pos, sp.s, sp.col)
	# cracks glow as extraction progresses
	if r.prog > 0:
		var k = minf(1.0, r.prog / 90.0)
		var c = D.glow(Color("ffd27a"), 1.0 + 1.5 * k, k)
		draw_polyline(G.crack, c, 2.0)
		draw_polyline(G.crack2, c, 2.0)
	draw_set_transform(Vector2.ZERO, 0)

func _target_marks(r: Dictionary) -> void:
	var q: float = r.r + 12
	for s in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var c: Vector2 = r.pos + s * q
		draw_line(c, c - Vector2(s.x * 10, 0), D.glow(D.AMBER, 1.4), 2.0)
		draw_line(c, c - Vector2(0, s.y * 10), D.glow(D.AMBER, 1.4), 2.0)
	if not r.scanned and r.sc > 0:
		draw_arc(r.pos, r.r + 22, -PI / 2, -PI / 2 + TAU * r.sc, 48, D.glow(D.CYAN, 2.0), 2.5)
	if r.scanned:
		var T: Dictionary = D.RT[r.t]
		draw_arc(r.pos, r.r + T.c, 0, TAU, 72, Color(0.3, 1.0, 0.71, 0.1), T.w * 1.2)
		_dashed_circle(r.pos, r.r + T.c, Color(0.3, 1.0, 0.71, 0.45), 1.0, 60)
		var yy: float = r.pos.y - r.r - 26
		for i in range(D.OREK.size() - 1, -1, -1):
			var k: String = D.OREK[i]
			if r.units[k] > 0:
				_text_c(Vector2(r.pos.x, yy), "%s %d" % [D.ORE[k].n, r.units[k]], 11, D.ORE[k].col)
				yy -= 13

# ---------------------------------------------------------------- wrecks, chunks
func _wreck(w: Dictionary) -> void:
	draw_set_transform(w.pos, w.ang)
	var h = D.CELL / 2.0 - 1
	var cut = g.sal_info.p if (g.sal_on and g.sal_info != null and g.sal_info.w == w) else null
	for p in w.plates:
		var rect = Rect2(p.lp - Vector2(h, h), Vector2(h * 2, h * 2))
		draw_rect(rect, Color("3a3d42"), false, 1.0)
		if p.hp > 0:
			var base: Color = Color("666d75") if p.inner else Color("4d535b")
			base.a = 0.35 + 0.65 * p.hp
			draw_rect(rect, base)
			draw_rect(Rect2(rect.position + Vector2(0, h * 2 - 3), Vector2(h * 2, 3)), Color(0, 0, 0, 0.3))
			if p == cut:
				draw_rect(rect, D.glow(Color("ff7a1e"), 1.0 + 1.5 * (1 - p.hp), 0.5))
				draw_rect(rect, D.glow(Color("ffb43a"), 2.2), false, 2.0)
		if w.scanned and p.fuel and p.hp > 0:
			var k = 1.6 + 0.6 * sin(g.t_now * 6)
			draw_line(p.lp + Vector2(-4, -4), p.lp + Vector2(4, 4), D.glow(D.RED, k), 2.0)
			draw_line(p.lp + Vector2(4, -4), p.lp + Vector2(-4, 4), D.glow(D.RED, k), 2.0)
		if w.scanned and p.comp and not p.got:
			draw_circle(p.lp, 3.5, D.glow(D.MINT, 2.2))
	draw_set_transform(Vector2.ZERO, 0)
	if w == g.locked_w:
		_dashed_circle(w.pos, w.R + 14, D.glow(D.AMBER, 1.3), 2.0, 48)
		if not w.scanned and w.sc > 0:
			draw_arc(w.pos, w.R + 22, -PI / 2, -PI / 2 + TAU * w.sc, 48, D.glow(D.CYAN, 2.0), 2.5)

func _chunk(c: Dictionary) -> void:
	var col: Color = D.MAT[c.t].col
	var pts = PackedVector2Array()
	for v in [Vector2(0, -7), Vector2(5, 0), Vector2(0, 7), Vector2(-5, 0)]:
		pts.append(c.pos + v.rotated(c.ang))
	draw_colored_polygon(pts, D.glow(col, 1.7))
	draw_polyline(_close(pts), Color(1, 0.95, 0.85, 0.7), 1.0)

# ---------------------------------------------------------------- beams, ship, tug
func _beam(a: Vector2, b: Vector2, col: Color, k: float) -> void:
	draw_line(a, b, Color(col.r, col.g, col.b, 0.22), 14.0 + 10.0 * k)
	draw_line(a, b, D.glow(col, 1.8 + k, 0.95), 2.0 + 4.0 * k)
	draw_line(a, b, D.glow(D.WHITE_HOT, 2.6), 1.4)
	draw_circle(b, 4 + 3 * k, D.glow(D.WHITE_HOT, 3.0))

func _ship() -> void:
	draw_set_transform(g.ship.pos, g.ship.a, Vector2(g.SHIP_SCALE, g.SHIP_SCALE))
	SHIP.draw(self, S.d.up, D.LIV[S.d.cos.liv].col, g.ship_state())
	draw_set_transform(Vector2.ZERO, 0)

func _tug() -> void:
	var t: Dictionary = g.tow
	if t.ph == 1:
		draw_dashed_line(t.pos, g.ship.pos, Color("cdb68a"), 1.5, 4.0)
	draw_set_transform(t.pos, t.a)
	draw_colored_polygon(PackedVector2Array([Vector2(-16, -4), Vector2(-26 - randf() * 4, 0), Vector2(-16, 4)]), D.glow(D.AMBER, 2.0))
	draw_rect(Rect2(-16, -12, 30, 24), Color("57462a"))
	draw_rect(Rect2(-16, -12, 30, 5), D.AMBER)
	draw_rect(Rect2(-16, 7, 30, 5), D.AMBER)
	draw_rect(Rect2(6, -4, 7, 8), D.INK)
	draw_rect(Rect2(-4, -3, 6, 6), D.glow(D.RED if int(g.t_now * 4) % 2 == 0 else D.AMBER, 2.5))
	draw_set_transform(Vector2.ZERO, 0)

# ---------------------------------------------------------------- helpers
func _soft(p: Vector2, r: float, c: Color, a: float) -> void:
	draw_texture_rect(soft, Rect2(p - Vector2(r, r), Vector2(r * 2, r * 2)), false, Color(c.r, c.g, c.b, a))

func _ngon(n: int, rad: float, off: float) -> PackedVector2Array:
	var pts = PackedVector2Array()
	for i in n:
		pts.append(Vector2.from_angle(off + i * TAU / n) * rad)
	return pts

func _close(pts: PackedVector2Array) -> PackedVector2Array:
	var c = pts.duplicate()
	c.append(pts[0])
	return c

func _rrect(origin: Vector2, a: float, rect: Rect2, col: Color) -> void:
	var pts = PackedVector2Array()
	for v in [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]:
		pts.append(origin + v.rotated(a))
	draw_colored_polygon(pts, col)

func _dashed_circle(c: Vector2, r: float, col: Color, w: float, segs: int) -> void:
	for i in segs:
		if i % 2 == 0:
			var a0 = i * TAU / segs
			draw_arc(c, r, a0, a0 + TAU / segs, 3, col, w)

func _text_c(pos: Vector2, txt: String, size: int, col: Color) -> void:
	var f: Font = D.font_body
	var wdt = f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	draw_string(f, pos - Vector2(wdt / 2, 0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)

