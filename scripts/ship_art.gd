extends RefCounted
const ART = preload("res://scripts/art.gd")
const META = preload("res://scripts/ship_meta.gd")
## The player's ship, built from modules. Every upgrade line changes the silhouette.
## Local space: nose points along +x, about 60-70 units long before scaling.
##
## Two looks: painted sprites (art/ship/<part>_<level>_paint/_metal.png, rendered from Blender by
## tools/blender/ship_parts.py, anchors in ship_meta.gd) when present, otherwise the coded drawing below.
## Sprite parts stack back to front in ORDER; the paint layer is tinted with the livery colour.
##
## st (state) keys: t, speed (0..1), heat (0..1), heat_col, firing, scraping, scanning, vac, cargo (0..1), cargo_col, trail, specs (Array of Color)

const DARK := Color("1a140d")
const METAL := Color("3b2f1d")
const METAL2 := Color("2a2116")
const BELL := Color("4d4029")

static func _poly(ci: CanvasItem, pts: Array, col: Color) -> void:
	ci.draw_colored_polygon(PackedVector2Array(pts), col)

static func _outline(ci: CanvasItem, pts: Array, col: Color, w := 1.2) -> void:
	var p = PackedVector2Array(pts)
	p.append(pts[0])
	ci.draw_polyline(p, col, w)

static func _mirror(pts: Array) -> Array:
	var out = []
	for v in pts:
		out.append(Vector2(v.x, -v.y))
	return out

## Back-to-front stacking of the sprite parts. "base" is the hull every ship has.
const ORDER := ["thrust", "hold", "scrape", "base", "vac", "hull", "cryo", "tune", "stab", "scan", "laser"]

static func sprites() -> bool:
	return ART.tex("ship/base_0_metal") != null

static func _lv(up: Dictionary, part: String) -> int:
	return 0 if part == "base" else int(up.get(part, 0))

static func _meta(d: Dictionary, lvl: int):
	var best = null
	for k in d.keys():
		if int(k) <= lvl and (best == null or int(k) > best):
			best = int(k)
	if best == null:
		best = d.keys().min()
	return d[best]

static func nozzles(lvl: int) -> Array:
	if sprites():
		return _meta(META.NOZZLES, lvl)
	if lvl >= 2:
		return [Vector2(-27, -10), Vector2(-27, -4), Vector2(-27, 4), Vector2(-27, 10)]
	return [Vector2(-27, -7), Vector2(-27, 7)]

static func laser_tip(lvl: int) -> float:
	if sprites():
		return _meta(META.TIP, lvl)
	return [37.0, 41.0, 42.0, 46.0][clampi(lvl, 0, 3)]

## Where the salvage cutter bites, in ship-local units.
static func scrape_point(lvl: int) -> Vector2:
	if sprites() and lvl > 0:
		return _meta(META.DISC, lvl)[0]
	return Vector2(24, 15)

## Paint layers are rendered pale; this lifts the livery so the tinted result sits near its swatch.
static func paint_tint(liv: Color) -> Color:
	return Color(minf(liv.r * 1.18, 1.4), minf(liv.g * 1.18, 1.4), minf(liv.b * 1.18, 1.4), 1.0)

## st may carry "xf": the Transform2D the caller set with draw_set_transform, so parts can spin about their own centre.
static func draw(ci: CanvasItem, up: Dictionary, liv: Color, st: Dictionary) -> void:
	if sprites():
		_draw_sprites(ci, up, liv, st)
		return
	var t: float = st.get("t", 0.0)
	var lv_laser: int = up.get("laser", 0)
	var lv_hold: int = up.get("hold", 0)
	var lv_hull: int = up.get("hull", 0)
	var lv_thr: int = up.get("thrust", 0)
	var lv_scan: int = up.get("scan", 0)
	var lv_vac: int = up.get("vac", 0)
	var lv_stab: int = up.get("stab", 0)
	var lv_scr: int = up.get("scrape", 0)
	var heat_col: Color = st.get("heat_col", D.MINT)
	var heat: float = st.get("heat", 0.0)
	var plate = liv.darkened(0.5)
	var plate_hi = liv.darkened(0.2)

	# --- engine flames (behind everything)
	var spd: float = st.get("speed", 0.0)
	var trail: Color = st.get("trail", D.AMBER)
	var bell_w = 3.0 if lv_thr == 0 else 4.2
	for n in nozzles(lv_thr):
		if spd > 0.08:
			var ln = (10.0 + 22.0 * spd) * (1.0 + 0.25 * lv_thr) * randf_range(0.85, 1.15)
			_poly(ci, [n + Vector2(-5, -bell_w * 0.8), n + Vector2(-5 - ln, 0), n + Vector2(-5, bell_w * 0.8)], Color(trail.r, trail.g, trail.b, 0.85))
			_poly(ci, [n + Vector2(-5, -bell_w * 0.35), n + Vector2(-5 - ln * 0.45, 0), n + Vector2(-5, bell_w * 0.35)], Color(1, 0.96, 0.88, 0.95))

	# --- cargo pods on struts
	if lv_hold > 0:
		var rows = [19.0] if lv_hold < 3 else [18.0, 27.0]
		var x0 = -20.0 if lv_hold >= 2 else -16.0
		var x1 = 4.0 if lv_hold >= 2 else -2.0
		var fill: float = st.get("cargo", 0.0)
		var ccol: Color = st.get("cargo_col", D.AMBER)
		for y in rows:
			for sgn in [-1.0, 1.0]:
				var yy: float = y * sgn
				ci.draw_rect(Rect2(x0 + 6, minf(14.0 * sgn, yy), 3, absf(yy - 14.0 * sgn)), METAL2)
				var pod = Rect2(x0, yy - 4, x1 - x0, 8)
				ci.draw_rect(pod, METAL)
				ci.draw_rect(pod, plate_hi, false, 1.0)
				ci.draw_rect(Rect2(x0 + 2, yy - 1.2, (x1 - x0 - 4) * fill, 2.4), ccol)
				ci.draw_circle(Vector2(x1, yy), 4, METAL)
				ci.draw_circle(Vector2(x0, yy), 4, METAL)

	# --- engine nacelles and bells
	for n in nozzles(lv_thr):
		ci.draw_rect(Rect2(n.x - 1, n.y - bell_w - 1, 8, bell_w * 2 + 2), METAL2)
		_poly(ci, [n + Vector2(0, -bell_w * 0.7), n + Vector2(-5, -bell_w), n + Vector2(-5, bell_w), n + Vector2(0, bell_w * 0.7)], BELL)
		ci.draw_line(n + Vector2(-5, -bell_w), n + Vector2(-5, bell_w), Color(0, 0, 0, 0.6), 1.2)

	# --- scraper arm (port side, forward)
	if lv_scr > 0:
		var disc_r = 3.0 + lv_scr
		ci.draw_rect(Rect2(6, 12, 16, 4), METAL2)
		ci.draw_rect(Rect2(6, 12, 16, 4), plate_hi, false, 1.0)
		var dc = Vector2(24, 15)
		ci.draw_circle(dc, disc_r, BELL)
		var spin = t * (14.0 if st.get("scraping", false) else 1.5)
		for i in 4:
			ci.draw_line(dc, dc + Vector2.from_angle(spin + i * PI / 2) * disc_r, DARK, 1.0)
		if st.get("scraping", false):
			ci.draw_arc(dc, disc_r + 0.5, 0, TAU, 16, D.glow(Color("ff7a1e"), 1.6), 1.5)

	# --- hull core (painted hull replaces the coded one when art/ship/hull.png exists)
	var hull_art: Texture2D = ART.tex("ship/hull")
	var hull = [Vector2(24, -10), Vector2(30, -5), Vector2(30, 5), Vector2(24, 10), Vector2(4, 14), Vector2(-18, 14), Vector2(-26, 8), Vector2(-26, -8), Vector2(-18, -14), Vector2(4, -14)]
	if hull_art != null:
		ci.draw_texture_rect(hull_art, Rect2(-32, -24, 64, 48), false)
		var hg: Texture2D = ART.tex("ship/hull_glow")
		if hg != null:
			ci.draw_texture_rect(hg, Rect2(-32, -24, 64, 48), false)
	else:
		_poly(ci, hull, METAL)
		_poly(ci, [Vector2(24, -10), Vector2(30, -5), Vector2(30, 5), Vector2(24, 10), Vector2(18, 6), Vector2(18, -6)], plate_hi)
		_poly(ci, [Vector2(-18, -14), Vector2(-12, -14), Vector2(-12, 14), Vector2(-18, 14)], liv.darkened(0.15))
		ci.draw_line(Vector2(4, -14), Vector2(4, 14), DARK, 1.2)
		ci.draw_line(Vector2(-12, -14), Vector2(-12, 14), DARK, 1.0)
		ci.draw_line(Vector2(4, -7), Vector2(18, -6), DARK, 1.0)
		ci.draw_line(Vector2(4, 7), Vector2(18, 6), DARK, 1.0)
		_outline(ci, hull, liv, 1.4)

	# --- hull plating
	if lv_hull >= 1:
		var side = [Vector2(-16, -14), Vector2(2, -14), Vector2(0, -17.5), Vector2(-14, -17.5)]
		for pts in [side, _mirror(side)]:
			_poly(ci, pts, plate)
			_outline(ci, pts, plate_hi, 1.0)
	if lv_hull >= 2:
		var fwd = [Vector2(4, -14), Vector2(20, -10.5), Vector2(19, -13.5), Vector2(5, -17)]
		for pts in [fwd, _mirror(fwd)]:
			_poly(ci, pts, plate)
			_outline(ci, pts, plate_hi, 1.0)
		for x in [-12.0, -5.0, 9.0, 15.0]:
			for sgn in [-1.0, 1.0]:
				ci.draw_circle(Vector2(x, 15.5 * sgn), 0.9, plate_hi.lightened(0.3))
	if lv_hull >= 3:
		var ram = [Vector2(24, -10), Vector2(32, -7), Vector2(32, -3), Vector2(28, -4)]
		for pts in [ram, _mirror(ram)]:
			_poly(ci, pts, plate)
			_outline(ci, pts, plate_hi, 1.0)
		var shoulder = [Vector2(-26, -8), Vector2(-20, -16), Vector2(-14, -18.5), Vector2(-18, -14)]
		for pts in [shoulder, _mirror(shoulder)]:
			_poly(ci, pts, plate)
			_outline(ci, pts, plate_hi, 1.0)

	# --- cryo lining: frosted coolant bands round the aft hold, radiator fins at L3
	var lv_cryo: int = up.get("cryo", 0)
	if lv_cryo > 0:
		var frost = Color("dff3ff")
		for i in lv_cryo:
			var x = -22.0 + i * 4.0
			ci.draw_line(Vector2(x, -13.5), Vector2(x, 13.5), Color(frost.r, frost.g, frost.b, 0.75), 1.6)
			ci.draw_line(Vector2(x, -13.5), Vector2(x, 13.5), D.glow(frost, 1.2, 0.25), 3.5)
		if lv_cryo >= 3:
			for sgn in [-1.0, 1.0]:
				var fin = [Vector2(-26, 5 * sgn), Vector2(-33, 9 * sgn), Vector2(-33, 12 * sgn), Vector2(-24, 9 * sgn)]
				_poly(ci, fin, METAL2)
				_outline(ci, fin, frost.darkened(0.3), 1.0)

	# --- phase tuner: a tuning-fork mast on the spine, its node pulsing
	var lv_tune: int = up.get("tune", 0)
	if lv_tune > 0:
		var pink = Color("ff4fa3")
		ci.draw_line(Vector2(-10, 0), Vector2(-3, 0), METAL2, 2.0)
		for sgn in [-1.0, 1.0]:
			ci.draw_line(Vector2(-3, 0), Vector2(-1, 2.5 * sgn), METAL2, 1.6)
			ci.draw_line(Vector2(-1, 2.5 * sgn), Vector2(4 + 2 * lv_tune, 2.5 * sgn), plate_hi, 1.4)
		var pulse = 0.5 + 0.5 * sin(t * TAU / 8.0 * 2.0)
		ci.draw_circle(Vector2(-10, 0), 1.8 + 0.4 * lv_tune, D.glow(pink, 1.4 + pulse, 0.9))

	# --- ore vacuum intakes
	if lv_vac > 0:
		var w = 2.0 + lv_vac
		var scoop = [Vector2(16, -10), Vector2(26, -10 - w * 0.3), Vector2(26, -10 - w * 1.4), Vector2(16, -12 - w * 0.4)]
		var pull: bool = st.get("vac", false)
		for pts in [scoop, _mirror(scoop)]:
			_poly(ci, pts, METAL2)
			_outline(ci, pts, plate_hi, 1.0)
			if pull:
				var mid: Vector2 = (pts[1] + pts[2]) / 2
				ci.draw_circle(mid, 1.6 + 0.6 * sin(t * 10), D.glow(D.VIOLET, 1.8))

	# --- stabiliser core
	var core = Vector2(-4, 0)
	ci.draw_circle(core, 5.0, DARK)
	ci.draw_circle(core, 3.0, heat_col.lerp(D.RED, clampf(heat - 0.75, 0, 1) * 3) if st.get("firing", false) else Color("6b5a3a"))
	for i in lv_stab:
		var a0 = t * 1.5 + i * TAU / maxf(1, lv_stab)
		ci.draw_arc(core, 7.0, a0, a0 + 1.0, 6, D.glow(D.MINT, 1.3) if st.get("firing", false) else plate_hi, 1.6)

	# --- scanner dish
	var dish = Vector2(-17, 0)
	var dr: float = [2.0, 4.0, 5.0, 5.5][clampi(lv_scan, 0, 3)]
	ci.draw_circle(dish, dr, METAL2)
	ci.draw_arc(dish, dr, 0, TAU, 16, plate_hi, 1.0)
	if lv_scan >= 1:
		var sw = t * (6.0 if st.get("scanning", false) else 0.8)
		ci.draw_line(dish, dish + Vector2.from_angle(sw) * dr, D.glow(D.CYAN, 1.5) if st.get("scanning", false) else plate_hi, 1.2)
	if lv_scan >= 3:
		ci.draw_arc(dish, dr + 2, 0, TAU, 20, Color(D.CYAN.r, D.CYAN.g, D.CYAN.b, 0.5), 1.0)

	# --- mining laser emitter
	var tip = laser_tip(lv_laser)
	var firing: bool = st.get("firing", false) and not st.get("scraping", false)
	ci.draw_rect(Rect2(30, -2 - 0.4 * lv_laser, tip - 32, 4 + 0.8 * lv_laser), BELL)
	if lv_laser >= 1:
		ci.draw_rect(Rect2(32, -4, 3, 8), plate)
		ci.draw_rect(Rect2(32, -4, 3, 8), plate_hi, false, 1.0)
	if lv_laser >= 2:
		var fin_col: Color = plate.lerp(heat_col, heat) if firing else plate
		for sgn in [-1.0, 1.0]:
			ci.draw_rect(Rect2(35, 4.5 * sgn - 1, 4, 2), fin_col)
			ci.draw_rect(Rect2(36, 6.5 * sgn - 1, 3, 2), fin_col)
	if lv_laser >= 3:
		for y in [-5.0, 5.0]:
			_poly(ci, [Vector2(38, y - 1), Vector2(46, y * 0.25), Vector2(38, y + 1)], METAL2)
	ci.draw_circle(Vector2(tip, 0), 1.8, D.glow(heat_col, 2.0) if firing else Color("6b5a3a"))

	# --- cockpit visor
	_poly(ci, [Vector2(9, -4), Vector2(16, -2.5), Vector2(16, 2.5), Vector2(9, 4)], D.glow(D.AMBER, 1.6))
	ci.draw_line(Vector2(12, -3.3), Vector2(12, 3.3), Color(0, 0, 0, 0.35), 1.0)

	# --- guild marks for specialist upgrades
	var specs: Array = st.get("specs", [])
	for i in specs.size():
		var x = -16.5 + (i % 3) * 2.2
		var y = -9.0 + (i / 3) * 18.0
		_poly(ci, [Vector2(x - 1, y - 2), Vector2(x + 1.2, y), Vector2(x - 1, y + 2)], specs[i])

static func _flames(ci: CanvasItem, up: Dictionary, st: Dictionary) -> void:
	var spd: float = st.get("speed", 0.0)
	if spd <= 0.08:
		return
	var lv: int = up.get("thrust", 0)
	var trail: Color = st.get("trail", D.AMBER)
	var bw = [1.5, 1.8, 1.7][clampi(lv, 0, 2)]
	for n in nozzles(lv):
		var ln = (5.0 + 12.0 * spd) * (1.0 + 0.15 * lv) * randf_range(0.85, 1.15)
		_poly(ci, [n + Vector2(0, -bw), n + Vector2(-ln, 0), n + Vector2(0, bw)], Color(trail.r, trail.g, trail.b, 0.7))
		_poly(ci, [n + Vector2(0, -bw * 0.45), n + Vector2(-ln * 0.45, 0), n + Vector2(0, bw * 0.45)], Color(1, 0.96, 0.88, 0.95))

static func _draw_sprites(ci: CanvasItem, up: Dictionary, liv: Color, st: Dictionary) -> void:
	var t: float = st.get("t", 0.0)
	var rect: Rect2 = META.CANVAS
	var tint = paint_tint(liv)
	var heat_col: Color = st.get("heat_col", D.MINT)
	var firing: bool = st.get("firing", false)
	_flames(ci, up, st)
	for part in ORDER:
		var l = _lv(up, part)
		var key = "ship/%s_%d" % [part, l]
		var tm: Texture2D = ART.tex(key + "_metal")
		if tm == null:
			continue
		var tp: Texture2D = ART.tex(key + "_paint")
		if tp != null:
			ci.draw_texture_rect(tp, rect, false, tint)
		ci.draw_texture_rect(tm, rect, false)
		if part == "scrape":
			_disc(ci, l, st)
	# --- live bits over the sprites
	var lv_scan: int = up.get("scan", 0)
	var dish = _meta(META.DISH, lv_scan)
	if lv_scan >= 1:
		var sw = t * (6.0 if st.get("scanning", false) else 0.8)
		var dc: Vector2 = dish[0]
		ci.draw_line(dc, dc + Vector2.from_angle(sw) * dish[1] * 0.9, D.glow(D.CYAN, 1.6) if st.get("scanning", false) else Color(0, 0, 0, 0.35), 0.9)
	if st.get("scanning", false):
		ci.draw_arc(dish[0], dish[1] + 1.2, 0, TAU, 20, D.glow(D.CYAN, 1.4, 0.7), 0.8)
	var core: Vector2 = _meta(META.CORE, up.get("stab", 0))
	if firing:
		ci.draw_circle(core, 1.3, D.glow(heat_col.lerp(D.RED, clampf(st.get("heat", 0.0) - 0.75, 0, 1) * 3), 2.0))
		for i in int(up.get("stab", 0)):
			var a0 = t * 2.0 + i * TAU / maxf(1, up.get("stab", 0))
			ci.draw_arc(core, 3.4, a0, a0 + 1.0, 6, D.glow(D.MINT, 1.4), 0.8)
	var tip = laser_tip(up.get("laser", 0))
	if firing and not st.get("scraping", false):
		ci.draw_circle(Vector2(tip, 0), 1.3, D.glow(heat_col, 2.2))
	if st.get("vac", false) and up.get("vac", 0) > 0:
		for m in _meta(META.VAC, up.get("vac", 0)):
			ci.draw_circle(m, 1.0 + 0.4 * sin(t * 10), D.glow(D.VIOLET, 1.8))
	if up.get("tune", 0) > 0:
		var pulse = 0.5 + 0.5 * sin(t * TAU / 4.0)
		ci.draw_circle(_meta(META.TUNE, up.get("tune", 0)), 0.9, D.glow(Color("c08bff"), 1.2 + pulse, 0.85))
	var specs: Array = st.get("specs", [])
	for i in mini(specs.size(), META.SPECS.size()):
		var p: Vector2 = META.SPECS[i]
		_poly(ci, [p + Vector2(-0.6, -0.9), p + Vector2(0.7, 0), p + Vector2(-0.6, 0.9)], specs[i])

## The cutter disc is its own sprite so it can spin about its hub.
static func _disc(ci: CanvasItem, l: int, st: Dictionary) -> void:
	var td: Texture2D = ART.tex("ship/disc_%d_metal" % l)
	if td == null or not st.has("xf"):
		return
	var d = _meta(META.DISC, l)
	var c: Vector2 = d[0]
	var scraping: bool = st.get("scraping", false)
	var spin: float = st.get("t", 0.0) * (14.0 if scraping else 1.5)
	var xf: Transform2D = st.xf
	var b = META.DISC_BOX / 2.0
	ci.draw_set_transform_matrix(xf * Transform2D(spin, c))
	var tp: Texture2D = ART.tex("ship/disc_%d_paint" % l)
	if tp != null:
		ci.draw_texture_rect(tp, Rect2(-b, -b, b * 2, b * 2), false)
	ci.draw_texture_rect(td, Rect2(-b, -b, b * 2, b * 2), false)
	ci.draw_set_transform_matrix(xf)
	if scraping:
		ci.draw_arc(c, d[1], 0, TAU, 20, D.glow(Color("ff7a1e"), 1.6), 1.0)

## Where the ship emits light, for the additive glow layer. [local pos, radius, colour, alpha]
static func emitters(up: Dictionary, st: Dictionary) -> Array:
	var out = []
	var heat_col: Color = st.get("heat_col", D.MINT)
	if sprites():
		out.append([Vector2(11, 0), 7.0, D.AMBER, 0.35])
		out.append([_meta(META.CORE, up.get("stab", 0)), 5.0 + up.get("stab", 0), D.AMBER, 0.4])
	else:
		out.append([Vector2(13, 0), 9.0, D.AMBER, 0.45])
	var spd: float = st.get("speed", 0.0)
	if spd > 0.08:
		for n in nozzles(up.get("thrust", 0)):
			if sprites():
				out.append([n + Vector2(-4, 0), 5.0 + 3.5 * spd, st.get("trail", D.AMBER), minf(0.6, spd)])
			else:
				out.append([n + Vector2(-8, 0), 9.0 + 6.0 * spd, st.get("trail", D.AMBER), minf(0.8, spd)])
	if st.get("firing", false):
		out.append([_meta(META.CORE, up.get("stab", 0)) if sprites() else Vector2(-4, 0), 8.0, heat_col, 0.45])
		if not st.get("scraping", false):
			out.append([Vector2(laser_tip(up.get("laser", 0)), 0), 9.0, heat_col, 0.75])
	if st.get("scraping", false):
		out.append([scrape_point(up.get("scrape", 0)), 10.0, Color("ff7a1e"), 0.7])
	if st.get("scanning", false):
		out.append([_meta(META.DISH, up.get("scan", 0))[0] if sprites() else Vector2(-17, 0), 12.0, D.CYAN, 0.55])
	if st.get("vac", false):
		if sprites() and up.get("vac", 0) > 0:
			for m in _meta(META.VAC, up.get("vac", 0)):
				out.append([m, 7.0, D.VIOLET, 0.5])
		else:
			out.append([Vector2(24, -13), 8.0, D.VIOLET, 0.5])
			out.append([Vector2(24, 13), 8.0, D.VIOLET, 0.5])
	return out
