extends Node2D
## Draws the game world in world coordinates. Matter is dark; only working things emit (HDR colours feed the glow).

var g  # main.gd

var stars = []
var nebulae = []
var soft: Texture2D
const SHIP = preload("res://scripts/ship_art.gd")
const ART = preload("res://scripts/art.gd")
var hold_runes: PackedVector2Array
var smelt_runes: PackedVector2Array
var drill_runes: PackedVector2Array
var echo_runes: PackedVector2Array

func _ready() -> void:
	soft = preload("res://scripts/glow_draw.gd").make_dot(256)
	for i in 160:
		stars.append({"p": Vector2(randf() * 2000, randf() * 2000), "s": randf_range(0.6, 1.8), "par": randf_range(0.15, 0.6), "a": randf_range(0.25, 0.8)})
	hold_runes = ART.rune_ring(79.0, 26, 4.2, 7)
	smelt_runes = ART.rune_ring(50.0, 16, 4.0, 19)
	drill_runes = ART.rune_ring(24.0, 10, 3.0, 31)
	# a vertical column of glyphs down the slab
	echo_runes = PackedVector2Array()
	var gl = ART.glyphs(5, 77)
	for i in 5:
		for p in gl[i]:
			echo_runes.append(Vector2(p.x * 3.0, -20 + i * 10 + p.y * 3.6))
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	nebulae = [
		{"p": Vector2(0.85, 0.15), "r": 360.0, "c": Color("1b6f86")},
		{"p": Vector2(0.1, 0.85), "r": 320.0, "c": Color("5a2a9e")},
		{"p": Vector2(0.5, 0.5), "r": 420.0, "c": Color("7a2414")},
	]

func _draw() -> void:
	var cpos: Vector2 = g.cam.get_screen_center_position()
	var tl: Vector2 = cpos - Vector2(g.W, g.H) / 2
	_backdrop(tl, cpos)
	if g.well != null:
		_well(g.well)
	if absf(D.DRILL_POS.x - cpos.x) < g.W / 2 + 200 and absf(D.DRILL_POS.y - cpos.y) < g.H / 2 + 200:
		_drill()
	for st in D.STA:
		if absf(st.pos.x - cpos.x) < g.W / 2 + 260 and absf(st.pos.y - cpos.y) < g.H / 2 + 260:
			_station(st)
	for e in g.story.echoes:
		if absf(e.pos.x - cpos.x) < g.W / 2 + 80 and absf(e.pos.y - cpos.y) < g.H / 2 + 80:
			_echo_stone(e)
	for py in g.pylons:
		if absf(py.pos.x - cpos.x) < g.W / 2 + 320 and absf(py.pos.y - cpos.y) < g.H / 2 + 320:
			_pylon(py)
	if g.beam != null:
		_tractor_beam(g.beam)
	for wv in g.waves:
		draw_arc(wv.o, wv.r, 0, TAU, 160, D.glow(D.ORE.th.col, 1.4, 0.55), 5.0)
		draw_arc(wv.o, wv.r - 14, 0, TAU, 160, Color(1, 0.31, 0.64, 0.18), 18.0)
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
## Biome paintings: how much bigger than the screen they are drawn, and how fast they slide as you fly.
const PLATE_ZOOM := 1.45
const PLATE_PAR := 0.07
var layout_seed = 1
var ruin_vp: SubViewport
var ruin_painter
var ruin_tex: Texture2D
var ruin_size = Vector2.ZERO
var ruin_seed = -1

var biome = "hearth"

## Each sector gets its own distant ruins; called from launch().
func reseed(n: int) -> void:
	layout_seed = n

## Biome colours the nebulae and decides which ruins hang in the distance.
func set_biome(b: String) -> void:
	biome = b
	var B: Dictionary = D.BIOMES[b]
	for i in nebulae.size():
		nebulae[i].c = B.neb[i]
	neb_tex = null
	ruin_seed = -1

## Ruins are drawn once into an off-screen viewport at reduced resolution (soft, cheap), then shown as one texture.
func _bake_ruins() -> void:
	ruin_size = Vector2(g.W, g.H)
	ruin_seed = layout_seed
	if ruin_vp == null:
		ruin_vp = SubViewport.new()
		ruin_vp.transparent_bg = false
		ruin_vp.disable_3d = true
		ruin_painter = RuinPainter.new()
		ruin_vp.add_child(ruin_painter)
		add_child(ruin_vp)
	var full = ruin_size + Vector2(NEB_M, NEB_M) * 2
	ruin_vp.size = Vector2i(roundi(full.x / 1.5), roundi(full.y / 1.5))
	ruin_painter.sz = Vector2(ruin_vp.size)
	ruin_painter.seed_v = layout_seed
	ruin_painter.kinds = D.BIOMES[biome].ruins
	ruin_painter.plate = plate_art()
	if plate_art() == null and nebulae.size() > 0:
		if neb_tex == null or neb_size != Vector2(g.W, g.H):
			_bake_nebulae()
		ruin_painter.under = neb_tex
	else:
		ruin_painter.under = null
	ruin_painter.queue_redraw()
	ruin_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	ruin_tex = ruin_vp.get_texture()

class RuinPainter extends Node2D:
	const ART = preload("res://scripts/art.gd")
	var sz = Vector2(260, 560)
	var seed_v = 1
	const BODY := Color(0.062, 0.066, 0.08)
	const RIM := Color(0.42, 0.5, 0.66, 0.32)

	var under: Texture2D
	var kinds = [0, 1, 2]

	var plate: Texture2D

	func _draw() -> void:
		# Opaque: this is the bottom of the frame, so blending stays simple and exact.
		draw_rect(Rect2(Vector2.ZERO, sz), Color("06070a"))
		if plate != null:
			draw_texture_rect(plate, Rect2(Vector2.ZERO, sz), false)
		elif under != null:
			draw_texture_rect(under, Rect2(Vector2.ZERO, sz), false)
		var rng = RandomNumberGenerator.new()
		rng.seed = seed_v * 7919 + 3
		var painted = []
		for i in 4:
			var tx = ART.tex("bg/ruin_%d" % (i + 1))
			if tx != null:
				painted.append(tx)
		if painted.size() > 0:
			var tx: Texture2D = painted[rng.randi() % painted.size()]
			var w = sz.x * rng.randf_range(0.8, 1.2)
			draw_texture_rect(tx, Rect2(Vector2(rng.randf_range(-0.3, 0.3) * sz.x, rng.randf_range(0.0, 0.5) * sz.y), Vector2(w, w)), false)
			return
		var ks = kinds.duplicate()
		ks.shuffle()
		for k in ks.slice(0, 2):
			match k:
				0: _ring(rng)
				1: _fleet(rng)
				2: _world(rng)

	func _light(p: Vector2, col: Color) -> void:
		draw_circle(p, 2.2, Color(col.r, col.g, col.b, 0.12))
		draw_circle(p, 0.9, Color(col.r, col.g, col.b, 0.85))

	## A colossal broken ring, seen edge-on from very far away.
	func _ring(rng) -> void:
		var c = Vector2(rng.randf_range(0.2, 0.8) * sz.x, rng.randf_range(0.1, 0.45) * sz.y)
		var R = sz.x * rng.randf_range(0.45, 0.7)
		var w = sz.x * 0.03
		var squash = rng.randf_range(0.3, 0.55)
		draw_set_transform(c, rng.randf_range(-0.4, 0.4), Vector2(1, squash))
		var a = rng.randf() * TAU
		for i in 7:
			var span = rng.randf_range(0.45, 0.85)
			draw_arc(Vector2.ZERO, R, a, a + span, 40, BODY, w)
			draw_arc(Vector2.ZERO, R - w * 0.5, a, a + span, 40, RIM, 1.2)
			for j in 3:
				if rng.randf() < 0.6:
					var la = a + rng.randf() * span
					_light(Vector2.from_angle(la) * R, Color("ffab2e") if rng.randf() < 0.6 else Color("4dffb5"))
			a += span + rng.randf_range(0.12, 0.35)
			# a broken-off chunk drifting in the gap
			var ca = a - rng.randf_range(0.05, 0.1)
			draw_rect(Rect2(Vector2.from_angle(ca) * (R + rng.randf_range(-w, w)) - Vector2(w, w) * 0.4, Vector2(w, w) * 0.8), BODY)
		draw_set_transform(Vector2.ZERO, 0)

	## A fleet of stepped monolith ships frozen in formation.
	func _fleet(rng) -> void:
		var c = Vector2(rng.randf_range(0.15, 0.85) * sz.x, rng.randf_range(0.2, 0.8) * sz.y)
		var ang = rng.randf_range(-0.6, 0.6)
		var n = rng.randi_range(3, 5)
		for i in n:
			var p = c + Vector2(rng.randf_range(-0.2, 0.2) * sz.x, rng.randf_range(-0.1, 0.1) * sz.y)
			var L = sz.x * rng.randf_range(0.04, 0.08)
			var H = L * 0.32
			draw_set_transform(p, ang)
			for tier in 3:
				var f = 1.0 - tier * 0.28
				draw_rect(Rect2(Vector2(-L * f / 2, -H * f / 2), Vector2(L * f, H * f)), BODY.lightened(tier * 0.03))
			draw_line(Vector2(-L * 0.45, -H / 2), Vector2(L * 0.45, -H / 2), RIM, 1.0)
			draw_line(Vector2(-L * 0.3, 0), Vector2(L * 0.3, 0), Color(0.3, 1.0, 0.71, 0.18), 0.8)
			_light(Vector2(-L / 2, 0), Color("ffab2e"))
		draw_set_transform(Vector2.ZERO, 0)

	## A dead forge-world at the edge of the screen, its crust split by old fire.
	func _world(rng) -> void:
		var left = rng.randf() < 0.5
		var R = sz.x * rng.randf_range(0.28, 0.42)
		var c = Vector2(-R * 0.3 if left else sz.x + R * 0.3, rng.randf_range(0.6, 0.95) * sz.y)
		draw_circle(c, R, Color(0.032, 0.033, 0.042))
		draw_arc(c, R - 1.5, PI * 1.05, PI * 1.6, 64, Color(0.45, 0.55, 0.72, 0.4), 2.5)
		for i in 6:
			var a = rng.randf() * TAU
			var p = c + Vector2.from_angle(a) * R * rng.randf_range(0.2, 0.85)
			var pts = PackedVector2Array([p])
			for j in 4:
				p += Vector2.from_angle(a + rng.randf_range(-1.2, 1.2)) * R * 0.08
				if p.distance_to(c) > R * 0.95:
					break
				pts.append(p)
			if pts.size() > 1:
				draw_polyline(pts, Color(1.0, 0.55, 0.2, 0.28), 1.2)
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

func plate_art() -> Texture2D:
	return ART.tex("bg/nebula_%d" % (1 + layout_seed % 3)) if ART.tex("bg/nebula_1") != null else null

## The biome's own painted background (art/bg/biome_<id>.png), if there is one. It carries its own landmarks,
## so the coded ruins are skipped when it is present.
func biome_plate() -> Texture2D:
	return ART.tex("bg/biome_" + biome)

## Background, back to front: the biome painting (or the baked nebula + ruins texture), then the star layers.
## Either way the backdrop drifts a little against the camera, so it reads as very far away.
func _backdrop(tl: Vector2, cpos: Vector2) -> void:
	var rs = (-cpos * 0.015).clamp(Vector2(-NEB_M, -NEB_M), Vector2(NEB_M, NEB_M))
	var bp = biome_plate()
	if bp != null:
		# The painting is drawn larger than the screen and slides slowly against the camera (true parallax),
		# so its landmarks come into view as you fly toward that part of the sector.
		var area = Vector2(g.W, g.H)
		var k = maxf(area.x / bp.get_width(), area.y / bp.get_height()) * PLATE_ZOOM
		var sz = Vector2(bp.get_width(), bp.get_height()) * k
		var slack = (sz - area) / 2
		var d = (-cpos * PLATE_PAR).clamp(-slack, slack)
		draw_texture_rect(bp, Rect2(tl + area / 2 - sz / 2 + d, sz), false)
	else:
		if ruin_tex == null or ruin_size != Vector2(g.W, g.H) or ruin_seed != layout_seed:
			_bake_ruins()
		draw_texture_rect(ruin_tex, Rect2(tl - Vector2(NEB_M, NEB_M) + rs, ruin_size + Vector2(NEB_M, NEB_M) * 2), false)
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
	var art: Texture2D = ART.tex("stations/" + ("smelter" if st.id == "smelt" else st.id))
	if art != null:
		_soft(Vector2.ZERO, 230, st.col if st.id == "hold" else Color(1.0, 0.24, 0.18), 0.16)
		draw_texture_rect(art, Rect2(-150, -150, 300, 300), false)
		var ring: Texture2D = ART.tex("stations/%s_ring" % ("smelter" if st.id == "smelt" else st.id))
		if ring != null:
			draw_set_transform(st.pos, t * D.SPIN)
			draw_texture_rect(ring, Rect2(-150, -150, 300, 300), false)
			draw_set_transform(st.pos, 0)
	elif st.id == "hold":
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
	# what moves and glows is always drawn live, over painted art or coded shapes alike
	if st.id == "hold":
		# rune band between the hall walls, turning against the arms
		draw_set_transform(st.pos, -t * 0.12)
		draw_arc(Vector2.ZERO, 79, 0, TAU, 72, Color(0.08, 0.07, 0.05), 13.0 if art == null else 9.0)
		draw_multiline(hold_runes, D.glow(D.MINT, 1.3, 0.55 + 0.25 * sin(t * 1.3)), 1.3)
		draw_set_transform(st.pos, 0)
		# Old Brann: dim at the start, brighter with every drill stage
		var bl: float = g.story.brann_light()
		var flick = 1.0 - 0.12 * (1.0 - bl) * (0.5 + 0.5 * sin(t * 7.3) * sin(t * 2.9))
		_soft(Vector2.ZERO, 60 * (0.7 + 0.3 * bl), Color(1.0, 0.62, 0.2), 0.8 * bl * flick)
		_soft(Vector2.ZERO, (18 + 8 * bl) + 2 * sin(t * 2), Color("fff1cf"), (0.55 + 0.45 * bl) * flick)
		_core_rings(t, D.AMBER, 34.0)
	else:
		draw_set_transform(st.pos, t * 0.2)
		draw_multiline(smelt_runes, D.glow(D.AMBER, 1.4, 0.5 + 0.3 * sin(t * 2.1)), 1.2)
		draw_set_transform(st.pos, 0)
		_soft(Vector2.ZERO, 48, Color(1.0, 0.32, 0.15), 0.85 if art == null else 0.6)
		_soft(Vector2.ZERO, 24 + 3 * sin(t * 3), Color("ffd0a0"), 1.0 if art == null else 0.75)
		_core_rings(t, Color("ff6a3c"), 30.0)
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

## A Forebear echo-stone: a tall carved slab with a rune seam that sings mint until it has been heard.
func _echo_stone(e: Dictionary) -> void:
	var t: float = g.t_now
	var col = D.MINT if not e.heard else D.BRASS
	var k = 0.55 + 0.45 * sin(t * 2.0 + e.ang * 3.0) if not e.heard else 0.35
	draw_set_transform(e.pos, e.ang)
	var stone_art: Texture2D = ART.tex("props/echo_stone")
	if stone_art != null:
		draw_texture_rect(stone_art, Rect2(-16, -36, 32, 72), false)
	else:
		var slab = PackedVector2Array([Vector2(-9, -30), Vector2(9, -30), Vector2(13, -22), Vector2(13, 24), Vector2(7, 32), Vector2(-7, 32), Vector2(-13, 24), Vector2(-13, -22)])
		draw_colored_polygon(slab, Color("1a1916"))
		var hi = PackedVector2Array([Vector2(-9, -30), Vector2(9, -30), Vector2(13, -22), Vector2(-13, -22)])
		draw_colored_polygon(hi, Color("2c2a25"))
		slab.append(slab[0])
		draw_polyline(slab, Color("4a453b"), 1.5)
	draw_multiline(echo_runes, D.glow(col, 1.2 + 0.8 * k, 0.4 + 0.6 * k), 1.2)
	draw_set_transform(Vector2.ZERO, 0)
	if not e.heard:
		var d: float = g.ship.pos.distance_to(e.pos)
		if d < 220:
			draw_arc(e.pos, 120, 0, TAU, 64, Color(0.3, 1, 0.71, 0.12 + 0.1 * k), 1.5)
		if e.sc > 0:
			draw_arc(e.pos, 48, -PI / 2, -PI / 2 + TAU * e.sc, 48, D.glow(D.MINT, 1.6), 3.0)

## The deep-void drill beside the Hold. Each finished stage adds a visible layer; at 6 it fires.
func _drill() -> void:
	var st: int = int(S.d.drill)
	var t: float = g.t_now
	draw_set_transform(D.DRILL_POS, 0)
	# ghost outline of what is still to come
	draw_arc(Vector2.ZERO, 92, 0, TAU, 48, Color(0.79, 0.61, 0.29, 0.18), 1.0)
	var painted = ART.tex("drill/stage_1") != null
	if painted:
		for n in range(1, mini(st, 6) + 1):
			var tx: Texture2D = ART.tex("drill/stage_%d" % n)
			if tx != null:
				draw_texture_rect(tx, Rect2(-110, -110, 220, 220), false)
	if st >= 1 and not painted:  # foundation: an octagonal slab
		draw_colored_polygon(_ngon(8, 90, 0.39), Color("1c1813"))
		draw_polyline(_close(_ngon(8, 90, 0.39)), Color("6b5634"), 2.0)
		for i in 8:
			draw_rect(Rect2(Vector2.from_angle(i * TAU / 8) * 80 - Vector2(3, 3), Vector2(6, 6)), D.glow(D.AMBER, 1.3, 0.7))
	if st >= 2 and not painted:  # lattice frame: square truss with cross-bracing
		for k in [56.0, 40.0]:
			var sq = _ngon(4, k, PI / 4)
			draw_polyline(_close(sq), D.BRASS, 2.0)
		for i in 4:
			var a = Vector2.from_angle(PI / 4 + i * PI / 2)
			draw_line(a * 40, a * 56, D.BRASS, 2.0)
			draw_line(a * 40, Vector2.from_angle(PI / 4 + (i + 1) * PI / 2) * 56, Color(0.79, 0.61, 0.29, 0.5), 1.0)
	if st >= 3:  # resonator crown: a pink ring breathing
		var k = 0.5 + 0.5 * sin(t * 1.6)
		draw_arc(Vector2.ZERO, 32 + 2 * k, 0, TAU, 40, D.glow(D.ORE.th.col, 1.3, 0.5 + 0.4 * k), 2.5)
	if st >= 4:  # lens array: cyan crystals at the corners
		for i in 4:
			var c = Vector2.from_angle(PI / 4 + i * PI / 2 + t * 0.1) * 66
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -7), c + Vector2(4, 0), c + Vector2(0, 7), c + Vector2(-4, 0)]), D.glow(D.ORE.lu.col, 1.4, 0.9))
	if st >= 5:  # rune-core: a turning band of runes
		draw_set_transform(D.DRILL_POS, -t * 0.3)
		draw_multiline(drill_runes, D.glow(D.MINT, 1.4, 0.8), 1.2)
		draw_set_transform(D.DRILL_POS, 0)
	# the bit: spins faster as the drill grows
	var spin = t * (0.3 + 0.5 * st)
	for i in 3:
		var a = spin + i * TAU / 3
		draw_line(Vector2.ZERO, Vector2.from_angle(a) * 22, Color("8a7a5a"), 4.0)
	draw_circle(Vector2.ZERO, 8, Color("2a2219"))
	if st >= 6:
		draw_circle(Vector2.ZERO, 10 + 2 * sin(t * 6), D.glow(D.VIOLET, 2.0))
	_text_c(Vector2(0, -112), "Deep-void drill · %s" % ("fired" if st >= 6 else "stage %d of 6" % st), 12, D.BRASS)
	draw_set_transform(Vector2.ZERO, 0)

func _well(w: Dictionary) -> void:
	var t: float = g.t_now
	for k in 5:
		var r = 60.0 + k * 55.0 + fposmod(t * 30.0, 55.0)
		draw_arc(w.pos, r, 0, TAU, 64, Color(0.64, 0.42, 1.0, 0.25 * (1.0 - r / 340.0)), 2.0)
	draw_set_transform(w.pos, t * 0.6)
	for i in 3:
		draw_arc(Vector2.ZERO, 85, i * TAU / 3, i * TAU / 3 + 1.4, 24, D.glow(D.VIOLET, 1.5, 0.7), 3.0)
	draw_set_transform(Vector2.ZERO, 0)
	draw_circle(w.pos, 62, Color(0.0, 0.0, 0.0))
	draw_arc(w.pos, 62, 0, TAU, 64, D.glow(D.VIOLET, 1.8), 1.5)

func _pylon(py: Dictionary) -> void:
	var dir = Vector2.from_angle(py.a)
	draw_line(py.pos, py.pos + dir * py.len, Color(1, 0.24, 0.18, 0.18), 16.0)
	draw_line(py.pos, py.pos + dir * py.len, D.glow(Color("ff5a3c"), 1.8, 0.9), 2.0)
	draw_set_transform(py.pos, py.a)
	draw_colored_polygon(PackedVector2Array([Vector2(-18, -10), Vector2(14, -6), Vector2(20, 0), Vector2(14, 6), Vector2(-18, 10)]), Color("201c18"))
	draw_polyline(PackedVector2Array([Vector2(-18, -10), Vector2(14, -6), Vector2(20, 0), Vector2(14, 6), Vector2(-18, 10), Vector2(-18, -10)]), Color("6b5634"), 1.5)
	draw_line(Vector2(-12, 0), Vector2(10, 0), D.glow(D.MINT, 1.3, 0.7), 1.2)
	draw_set_transform(Vector2.ZERO, 0)
	draw_circle(py.pos + dir * 20, 4, D.glow(Color("ff5a3c"), 2.4))

## The docking tractor beam: a soft cone from the port to the ship, with rings running inward.
func _tractor_beam(b: Dictionary) -> void:
	var t: float = g.t_now
	var k: float = b.k
	var pp: Vector2 = b.pp
	var sp: Vector2 = g.ship.pos
	var n = (sp - pp).normalized().orthogonal()
	var col = Color(0.35, 0.95, 1.0)
	draw_colored_polygon(PackedVector2Array([pp + n * 6, sp + n * 20, sp - n * 20, pp - n * 6]), Color(col.r, col.g, col.b, 0.1 * k))
	draw_line(pp + n * 6, sp + n * 20, Color(col.r, col.g, col.b, 0.45 * k), 1.2)
	draw_line(pp - n * 6, sp - n * 20, Color(col.r, col.g, col.b, 0.45 * k), 1.2)
	for i in 5:
		var f = fposmod(t * 1.4 + i / 5.0, 1.0)
		var p = sp.lerp(pp, f)
		var w = lerpf(20.0, 6.0, f)
		draw_line(p + n * w, p - n * w, D.glow(col, 1.6, k * (1.0 - f) * 0.9), 2.0)

## Thin broken rings hovering around a hearth-core, never touching it: the "impossibly advanced" note.
func _core_rings(t: float, col: Color, r0: float) -> void:
	for k in 2:
		var r = r0 + k * 7.0
		var rot = t * (0.6 if k == 0 else -0.4)
		for i in 3:
			var a = rot + i * TAU / 3
			draw_arc(Vector2.ZERO, r, a, a + 1.6, 18, D.glow(col, 1.2, 0.55 - 0.15 * k), 1.2)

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
	var seams = PackedVector2Array()
	var seam_cols = PackedColorArray()
	var rng = RandomNumberGenerator.new()
	rng.seed = hash(r.home)
	for p in r.spots:
		var sp = Vector2.from_angle(p.a) * r.r * p.d
		var col = D.glow(D.ORE[p.k].col, 1.8 if p.k != "fe" else 1.1)
		spots.append({"pos": sp, "s": p.s * 0.8, "col": col, "vg": p.k == "vg", "ph": p.a * 5})
		# kintsugi seam: a jagged crack of ore-light running from the spot toward the core
		if p.k != "fe":
			var q = sp
			for j in 3:
				var nq = q.lerp(Vector2.ZERO, 0.35) + Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)) * r.r * 0.12
				seams.append_array([q, nq])
				seam_cols.append(Color(col.r, col.g, col.b, 0.85 - j * 0.25))
				q = nq
	var uvs = PackedVector2Array()
	var uo = Vector2(rng.randf(), rng.randf())
	for v in tri:
		uvs.append(v / 256.0 + uo)
	r["geo"] = {"rr": r.r, "n": n, "pts": pts, "tri": tri, "fc": fc, "nrm": nrm, "seams": seams, "seam_cols": seam_cols, "uvs": uvs, "outline": _close(pts), "extra": extra, "inset": inset, "spots": spots,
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
	# Facets lit from the upper left; the centre vertex is a touch brighter so each rock reads as a dome.
	var amb_dir = Vector2(-0.7, -0.7).rotated(-r.ang)
	var surf: Texture2D = ART.tex("rocks/" + r.t)
	var base: Color = Color(0.85, 0.85, 0.85) if surf != null else BASE.get(r.t, Color("2e2821"))
	var cols = PackedColorArray()
	cols.resize(n * 3)
	var mid = base * 0.95
	mid.a = 1.0
	for i in n:
		var nm: Vector2 = G.nrm[i]
		var k = clampf(0.5 + 0.55 * nm.dot(amb_dir), 0.22, 1.12) * (0.85 + 0.15 * r.shade[i])
		var c = base * k
		c.a = 1.0
		cols[i * 3] = mid
		cols[i * 3 + 1] = c
		cols[i * 3 + 2] = c
	if surf != null:
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), _seq(n * 3), G.tri, cols, G.uvs, PackedInt32Array(), PackedFloat32Array(), surf.get_rid())
	else:
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), _seq(n * 3), G.tri, cols)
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
	if r.scanned and G.seams.size() > 0:
		draw_multiline_colors(G.seams, G.seam_cols, 1.3)
	if r.scanned or r.comp.get("vg", 0.0) > 0.2:
		for sp in G.spots:
			if r.scanned or (sp.vg and sin(g.t_now * 3 + sp.ph) > 0.85):
				draw_circle(sp.pos, sp.s, sp.col)
	draw_set_transform(Vector2.ZERO, 0)
	# tracked: a mint diamond over scanned asteroids that carry ore a pinned goal still needs
	if r.scanned and not g.track_raw.is_empty():
		for k in g.track_raw:
			if r.units.get(k, 0) > 0:
				var p = r.pos + Vector2(0, -r.r - 14)
				draw_colored_polygon(PackedVector2Array([p + Vector2(0, -6), p + Vector2(5, 0), p + Vector2(0, 6), p + Vector2(-5, 0)]), D.glow(D.MINT, 1.5, 0.9))
				break
	draw_set_transform(r.pos + jit, r.ang)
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
			# one paint scheme per wreck for its outer plates; inner framing varies plate to plate
			var vi: int = absi(int(p.lp.x * 7 + p.lp.y * 13)) % 4 if p.inner else absi(String(w.name).hash()) % 4
			var pt: Texture2D = ART.tex("wrecks/plate_%s_%d" % ["inner" if p.inner else "outer", vi])
			if pt != null:
				draw_texture_rect(pt, rect, false, Color(1, 1, 1, 0.35 + 0.65 * p.hp))
			else:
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
	var xf = Transform2D(g.ship.a, Vector2(g.SHIP_SCALE, g.SHIP_SCALE), 0.0, g.ship.pos)
	draw_set_transform_matrix(xf)
	var st = g.ship_state()
	st["xf"] = xf
	SHIP.draw(self, S.d.up, D.LIV[S.d.cos.liv].col, st)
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
	if g.title.visible:
		return
	var f: Font = D.font_body
	var wdt = f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	draw_string(f, pos - Vector2(wdt / 2, 0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)

