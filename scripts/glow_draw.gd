extends Node2D
## Fake bloom that works on every renderer (web included): soft additive halos under everything that emits light.

var g  # main.gd
const ART = preload("res://scripts/art.gd")
var dot: Texture2D

func _ready() -> void:
	dot = make_dot(128)
	var m = CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = m
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED

static func make_dot(size: int) -> Texture2D:
	var gt = GradientTexture2D.new()
	gt.width = size
	gt.height = size
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.use_hdr = true
	var gr = Gradient.new()
	gr.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CUBIC
	var offs = PackedFloat32Array()
	var cols = PackedColorArray()
	for i in 17:
		var x = i / 16.0
		offs.append(x)
		cols.append(Color(1, 1, 1, exp(-x * x * 4.5) * (1.0 - x)))
	gr.offsets = offs
	gr.colors = cols
	gt.gradient = gr
	return gt

func halo(p: Vector2, r: float, c: Color, a: float) -> void:
	draw_texture_rect(dot, Rect2(p - Vector2(r, r), Vector2(r * 2, r * 2)), false, Color(minf(c.r, 1), minf(c.g, 1), minf(c.b, 1), a))

func line_halo(a: Vector2, b: Vector2, c: Color, w: float, alpha: float) -> void:
	var n = maxi(2, ceili(a.distance_to(b) / (w * 0.5)))
	for i in n + 1:
		halo(a.lerp(b, float(i) / n), w, c, alpha)

func _draw() -> void:
	var cpos: Vector2 = g.cam.get_screen_center_position()
	var view = Rect2(cpos - Vector2(g.W, g.H) / 2 - Vector2(120, 120), Vector2(g.W, g.H) + Vector2(240, 240))
	var t: float = g.t_now
	# stations
	for st in D.STA:
		if not view.has_point(st.pos):
			continue
		var sg: Texture2D = ART.tex("stations/%s_glow" % ("smelter" if st.id == "smelt" else st.id))
		if sg != null:
			draw_texture_rect(sg, Rect2(st.pos - Vector2(150, 150), Vector2(300, 300)), false, Color(1, 1, 1, 0.8 + 0.2 * sin(t * 1.5)))
		if st.id == "hold":
			halo(st.pos, 110 * (0.75 + 0.25 * g.story.brann_light()), D.AMBER, (0.55 + 0.1 * sin(t * 2)) * g.story.brann_light())
			halo(st.pos, 40, Color("fff1cf"), 0.8)
		else:
			halo(st.pos, 95, D.RED, 0.5 + 0.12 * sin(t * 3))
			halo(st.pos, 34, Color("ffd0a0"), 0.8)
		for i in 3:
			var act: bool = g.dock_info != null and g.dock_info.s == st and g.dock_info.i == i
			if act:
				var lp: Vector2 = st.pos + Vector2(137, 0).rotated(g.port_ang(i))
				halo(lp, 26, D.MINT if g.dock_info.ok else D.AMBER, 0.6)
	# rocks: veins, glints, crack glow, laser-lit face
	for r in g.rocks:
		if not view.has_point(r.pos):
			continue
		var vg_tex: Texture2D = ART.tex("rocks/%s_glow" % r.t)
		if vg_tex != null and r.scanned and r.has("geo"):
			draw_set_transform(r.pos, r.ang)
			var cc = PackedColorArray()
			cc.resize(r.geo.tri.size())
			cc.fill(Color(1, 1, 1, 0.75 + 0.25 * sin(t * 2 + r.ph)))
			RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), g.drawer._seq(r.geo.tri.size()), r.geo.tri, cc, r.geo.uvs, PackedInt32Array(), PackedFloat32Array(), vg_tex.get_rid())
			draw_set_transform(Vector2.ZERO, 0)
		for p in r.spots:
			var show: bool = r.scanned or (p.k == "vg" and r.comp.vg > 0.2 and sin(t * 3 + p.a * 5) > 0.85)
			if show and p.k != "fe":
				halo(r.pos + Vector2.from_angle(r.ang + p.a) * r.r * p.d, p.s * 3.8, D.ORE[p.k].col, 0.62)
		if r.prog > 0:
			halo(r.pos, r.r * 0.9, Color("ffb43a"), minf(0.45, r.prog / 200.0))
		match r.t:
			"lu":
				halo(r.pos, r.r * 0.8, D.ORE.lu.col, 0.16 + 0.08 * sin(t * 2.0 + r.ph))
				var gi = int(t * 3 + r.ph * 5) % r.shape.size()
				if gi % 2 == 0:
					halo(r.pos + Vector2.from_angle(r.ang + gi * TAU / r.shape.size()) * r.r * r.shape[gi], 10, Color("d8fbff"), 0.5 * absf(sin(t * 9.4)))
			"th":
				halo(r.pos, r.r * 1.3, D.ORE.th.col, 0.08 + 0.3 * (0.5 + 0.5 * sin(t * TAU / D.RT.th.pp + r.ph)))
			"ri":
				halo(r.pos, r.r * 1.25, D.ORE.ri.col, 0.1)
	# wrecks
	for w in g.wrecks:
		if not view.has_point(w.pos):
			continue
		if w.scanned:
			for p in w.plates:
				if p.hp <= 0:
					continue
				var wp: Vector2 = g.w_world(w, p.lp)
				if p.fuel:
					halo(wp, 14, D.RED, 0.45 + 0.25 * sin(t * 6))
				if p.comp and not p.got:
					halo(wp, 12, D.MINT, 0.55)
	if g.beam != null:
		line_halo(g.beam.pp, g.ship.pos, Color(0.35, 0.95, 1.0), 22, 0.2 * g.beam.k)
		halo(g.beam.pp, 40, Color(0.35, 0.95, 1.0), 0.6 * g.beam.k)
	for e in g.story.echoes:
		if view.grow(100).has_point(e.pos):
			halo(e.pos, 70, D.MINT if not e.heard else D.BRASS, (0.35 + 0.2 * sin(t * 2.0 + e.ang * 3.0)) if not e.heard else 0.12)
	# hazards
	if g.well != null and view.grow(300).has_point(g.well.pos):
		halo(g.well.pos, 160, D.VIOLET, 0.35)
	for py in g.pylons:
		if view.grow(300).has_point(py.pos):
			line_halo(py.pos, py.pos + Vector2.from_angle(py.a) * py.len, Color("ff5a3c"), 14, 0.22)
			halo(py.pos, 40, D.MINT, 0.25)
	if S.d.drill >= 3 and view.has_point(D.DRILL_POS):
		halo(D.DRILL_POS, 50 + 10 * S.d.drill, D.MINT if S.d.drill >= 5 else D.ORE.th.col, 0.25 + 0.05 * S.d.drill)
	# loose ore
	for c in g.chunks:
		halo(c.pos, 16, D.MAT[c.t].col, 0.7)
	# beams
	if g.laser_on:
		var k: float = g.laser_eff * g.P
		line_halo(g.muzzle(false), g.laser_hit, g.laser_col, 12 + 10 * k, 0.36)
		halo(g.laser_hit, 34 + 24 * k, g.laser_col, 0.95)
		halo(g.laser_hit, 14, D.WHITE_HOT, 0.9)
		if g.target != null:
			halo(g.target.pos + (g.laser_hit - g.target.pos) * 0.6, g.target.r, D.AMBER, 0.25 * g.P)
	if g.sal_on and g.sal_info != null:
		var hc: Color = D.RED if g.s_heat > 85 else (D.AMBER if g.s_heat > 60 else D.MINT)
		line_halo(g.muzzle(true), g.sal_info.pw, hc, 12, 0.28)
		halo(g.sal_info.pw, 28, Color("ff7a1e"), 0.9)
		halo(g.sal_info.pw, 12, D.WHITE_HOT, 0.8)
	# ship modules that emit light
	if not g.docked or g.tow != null:
		var st: Dictionary = g.ship_state()
		for e in preload("res://scripts/ship_art.gd").emitters(S.d.up, st):
			halo(g.ship.pos + (e[0] as Vector2).rotated(g.ship.a) * g.SHIP_SCALE, e[1] * g.SHIP_SCALE * 1.6, e[2], e[3])
	if g.tow != null:
		halo(g.tow.pos, 14, D.RED if int(t * 4) % 2 == 0 else D.AMBER, 0.7)
	# shock rings get a soft bloom too
	for rg in g.rings:
		draw_arc(rg.pos, rg.r, 0, TAU, 48, Color(minf(rg.col.r, 1), minf(rg.col.g, 1), minf(rg.col.b, 1), 0.25 * rg.l), 10.0 + 10.0 * rg.l)
	if g.clamp_t > 0:
		halo(g.ship.pos, 34, D.MINT, 0.4 * g.clamp_t)
