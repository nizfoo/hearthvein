extends Node2D
## Hearthvein: game state and simulation. Drawing lives in world_draw.gd, hud.gd and fx.gd.

var W = 390.0
var H = 844.0
var world: Node2D
var drawer: Node2D
var glow: Node2D
var fx: Node2D
var cam: Camera2D
var hud: Control
var ui: Control

var rocks: Array = []
var wrecks: Array = []
var chunks: Array = []
var floats: Array = []
var rings: Array = []
var ship = {"pos": Vector2(0, 170), "vel": Vector2.ZERO, "a": PI / 2}
var hull = 100.0
var cargo = {}
var P = 0.0
var docked = true
var at_smelter = false
var locked = null
var locked_w = null
var target = null
var sal_on = false
var sal_info = null
var s_heat = 0.0
var s_lock = 0.0
var flash = 0.0
var shake = 0.0
var boom = 0.0
var toast = ""
var toast_t = 0.0
var run_log = ""
var warn_full = false
var dock_info = null
var clamp_t = 0.0
var tow = null
var cause = ""
var ward_used = false
var min_h = 1.0
var t_now = 0.0
var laser_on = false
var laser_hit = Vector2.ZERO
var laser_col = Color.WHITE
var laser_eff = 0.0

# input
var stick = null
var pwr_id = -1
var keys = {}

func _ready() -> void:
	story.g = self
	randomize()
	for k in D.ALL:
		cargo[k] = 0
	# Whatever was in the ship's hold at the last station, and which station that was, survive a reload.
	var saved: Dictionary = S.d.get("cargo", {}) if typeof(S.d.get("cargo")) == TYPE_DICTIONARY else {}
	for k in saved:
		if cargo.has(k):
			cargo[k] = maxi(0, int(saved[k]))
	at_smelter = str(S.d.get("at", "hold")) == "smelt"
	hull = float(S.d.hull)
	_build_scene()
	# Phones with 120 Hz screens would otherwise run the whole game twice as often for no visible gain.
	Engine.max_fps = 60
	apply_gfx(str(S.d.get("gfx", "balanced")))
	if S.d.offers.is_empty():
		for g in D.GUILDS:
			S.d.offers[g] = gen_offer(g)
	if not S.d.intro:
		run_log = "Welcome to the guild, prospector. Your ship is small and your hold is smaller. Launch, mine the asteroid fields and strip the wrecks, then haul it home. Sell it, smelt it at Emberdeep, or keep it in stores: every upgrade needs material as well as coin."
		S.d.intro = true
		S.persist()
	title.show_title()

func _build_scene() -> void:
	# No WorldEnvironment glow: a full-screen blur chain is the single most expensive thing a phone GPU can be asked
	# for here. glow_draw.gd fakes the bloom with additive halos instead.
	world = Node2D.new()
	add_child(world)
	drawer = preload("res://scripts/world_draw.gd").new()
	drawer.g = self
	world.add_child(drawer)
	glow = preload("res://scripts/glow_draw.gd").new()
	glow.g = self
	world.add_child(glow)
	fx = preload("res://scripts/fx.gd").new()
	fx.g = self
	world.add_child(fx)
	cam = Camera2D.new()
	world.add_child(cam)
	cam.make_current()

	var hl = CanvasLayer.new()
	hl.layer = 10
	add_child(hl)
	hud = preload("res://scripts/hud.gd").new()
	hud.g = self
	hl.add_child(hud)

	var gl = CanvasLayer.new()
	gl.layer = 20
	add_child(gl)
	grain = ColorRect.new()
	grain.size = get_viewport().get_visible_rect().size
	get_viewport().size_changed.connect(func(): grain.size = get_viewport().get_visible_rect().size)
	grain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat = ShaderMaterial.new()
	mat.shader = load("res://shaders/grain.gdshader")
	grain.material = mat
	gl.add_child(grain)

	var ul = CanvasLayer.new()
	ul.layer = 30
	add_child(ul)
	ui = preload("res://scripts/station_ui.gd").new()
	ui.g = self
	ul.add_child(ui)

	var tl = CanvasLayer.new()
	tl.layer = 40
	add_child(tl)
	title = preload("res://scripts/title.gd").new()
	title.g = self
	tl.add_child(title)

# ------------------------------------------------------------------ helpers
var grain: ColorRect
var title
var story = preload("res://scripts/story.gd").new()

## The title screen hands over: straight into the guided first flight, or into the Hold.
func title_done(tutorial: bool) -> void:
	if tutorial:
		launch()
	else:
		ui.open_station()

## Graphics quality. Caps the render resolution (web), and Battery mode also drops the film grain.
const GFX := ["high", "balanced", "battery"]
const GFX_N := {"high": "High", "balanced": "Balanced", "battery": "Battery saver"}

func apply_gfx(q: String) -> void:
	if not q in GFX:
		q = "balanced"
	S.d["gfx"] = q
	if grain != null:
		grain.visible = q != "battery"
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.hvSetQuality && window.hvSetQuality('%s')" % q)

## The painted ship is drawn bigger so its detail reads on a phone; the coded fallback keeps the old size.
var SHIP_SCALE: float = 1.3 if SHIP_ART.sprites() else 0.7
## Camera zoom: close in while working, easing out a little at speed so you can see where you are going.
const ZOOM_NEAR = 1.3
const ZOOM_FAR = 1.08
var zoom_now = ZOOM_NEAR
const SHIP_ART = preload("res://scripts/ship_art.gd")

## Where the beam leaves the ship: the laser emitter tip, or the scraper disc.
func muzzle(scrape: bool) -> Vector2:
	var local = SHIP_ART.scrape_point(S.up("scrape")) if scrape else Vector2(SHIP_ART.laser_tip(S.up("laser")), 0)
	return ship.pos + local.rotated(ship.a) * SHIP_SCALE

## Everything the ship art needs to animate its modules.
func ship_state() -> Dictionary:
	var st = {"t": t_now, "speed": clampf(ship.vel.length() / 140.0, 0, 1.2) if tow == null else 0.0,
		"trail": D.TRL[S.d.cos.trl].col, "firing": laser_on or sal_on, "scraping": sal_on, "heat": 0.0, "heat_col": D.MINT}
	if laser_on and target != null:
		st.heat = clampf(target.S / 100.0, 0, 1)
		st.heat_col = laser_col
	elif sal_on:
		st.heat = clampf(s_heat / 100.0, 0, 1)
		st.heat_col = D.RED if s_heat > 85 else (D.AMBER if s_heat > 60 else D.MINT)
	st["scanning"] = (target != null and not target.scanned and target.sc > 0 and P == 0.0) or (locked_w != null and not locked_w.scanned and locked_w.sc > 0 and P == 0.0)
	var vac = false
	if S.up("vac") > 0:
		var reach: float = D.VAC[S.up("vac")]
		for c in chunks:
			if c.pos.distance_to(ship.pos) < reach:
				vac = true
				break
	st["vac"] = vac
	st["cargo"] = float(cargo_used()) / S.cap()
	var best = "fe"
	for k in D.ALL:
		if cargo[k] > cargo[best]:
			best = k
	st["cargo_col"] = D.MAT[best].col
	var specs = []
	for x in D.SPECS:
		if S.spec(x.id):
			specs.append(D.GUILDS[x.g].col)
	st["specs"] = specs
	return st

## Brief slow-motion on big impacts so they land.
func hitstop(t: float, scale := 0.12) -> void:
	Engine.time_scale = scale
	await get_tree().create_timer(t, true, false, true).timeout
	Engine.time_scale = 1.0

## Haptics. Works on Android browsers and native builds; iOS Safari ignores it.
func buzz(ms: int) -> void:
	Input.vibrate_handheld(ms)

func core(t: String) -> void:
	toast = t
	toast_t = 4.0

func cargo_used() -> int:
	var n = 0
	for k in D.ALL:
		n += int(cargo[k])
	return n

func raw_in() -> int:
	var n = 0
	for k in D.RAW:
		n += int(cargo[k])
	return n

func port_ang(i: int) -> float:
	return t_now * D.SPIN + i * 2.0944

func port_pos(st: Dictionary, i: int) -> Vector2:
	return st.pos + Vector2.from_angle(port_ang(i)) * D.PORT_R

func ang_diff(a: float, b: float) -> float:
	return absf(atan2(sin(a - b), cos(a - b)))

func band(T: Dictionary) -> Vector2:
	var st = S.up("stab")
	return Vector2(T.lo - 3 * st, minf(95.0, T.hi + 3 * st))

## A rock's live safe band. Thrumstone's band breathes; everything else is fixed.
func band_r(r: Dictionary, ahead := 0.0) -> Vector2:
	var b = band(D.RT[r.t])
	var o = pulse_off(r, ahead)
	return Vector2(b.x + o, minf(95.0, b.y + o))

func pulse_off(r: Dictionary, ahead := 0.0) -> float:
	var T: Dictionary = D.RT[r.t]
	if not T.has("pa"):
		return 0.0
	return T.pa * (1.0 - 0.35 * S.up("tune")) * sin((t_now + ahead) * TAU / T.pp + r.get("ph", 0.0))

func comp_txt(r: Dictionary) -> String:
	var parts = []
	for k in D.OREK:
		if r.comp.get(k, 0.0) > 0.005:
			parts.append("%s %d%%" % [D.ORE[k].n, roundi(r.comp[k] * 100)])
	parts.append("slag %d%%" % roundi(r.comp.sl * 100))
	return ", ".join(parts)

# ------------------------------------------------------------------ sector generation
func gen_sector() -> void:
	rocks.clear()
	var B: Dictionary = D.BIOMES[biome]
	var n = roundi((5 + randi() % 3) * B.rocks)
	for c in n:
		var a = randf() * TAU
		var dist = randf_range(500, 1900)
		var cen = Vector2.from_angle(a) * dist
		var tier = dist / 1900.0
		# The biome decides which clusters are given over to one of the special classes.
		var flavor = ""
		var roll = randf()
		for fk in B.flav:
			if roll < B.flav[fk]:
				flavor = fk
				break
			roll -= B.flav[fk]
		var m = 6 + randi() % 7
		for i in m:
			var p = cen + Vector2(_gauss(), _gauss()) * 260
			if p.length() < 300 or p.distance_to(D.STA[1].pos) < 330:
				continue
			var comp = {}
			var t = ""
			if flavor != "" and randf() < 0.8:
				t = flavor
				var main = randf_range(0.45, 0.8)
				var side = randf_range(0.0, 1.0 - main)
				comp = {flavor: main, "fe": side * (0.0 if flavor == "ri" else 1.0)}
				if flavor == "ri":
					comp[flavor] = main + side * 0.6
			else:
				var wf = randf_range(0.3, 1.0) * (1.25 - tier)
				var wc = randf() * (0.15 + tier)
				var wv = randf_range(0.08, 0.5) * (0.3 + tier) if randf() < (0.08 + 0.5 * tier) * B.vg else 0.0
				comp = {"fe": wf, "co": wc, "vg": wv}
			var sl = randf_range(0.1, 0.4) if t != "ri" else randf_range(0.05, 0.15)
			var sm = 0.0
			for k in comp: sm += comp[k]
			for k in comp: comp[k] = comp[k] / sm * (1.0 - sl)
			if t == "":
				t = "vg" if comp.vg >= 0.12 else ("co" if comp.co >= 0.25 else "fe")
			var T: Dictionary = D.RT[t]
			var clash = false
			for o in rocks:
				if o.home.distance_to(p) < o.r + T.r + 40:
					clash = true
					break
			if clash:
				continue
			rocks.append(make_rock(t, p, comp, sl, randi_range(9, 15) + (4 if t == "ri" else 0)))

## Build a rock of class t at p. comp holds ore fractions (any of D.OREK); sl is the slag fraction.
func make_rock(t: String, p: Vector2, comp: Dictionary, sl: float, tot: int) -> Dictionary:
	var T: Dictionary = D.RT[t]
	var units = {}
	var cmp = {"sl": sl}
	var y = 0
	for k in D.OREK:
		var w: float = comp.get(k, 0.0)
		cmp[k] = w
		units[k] = roundi(tot * w)
		if k == t or (k == "vg" and w > 0):
			units[k] = maxi(1, units[k])
		y += units[k]
	var spots = []
	for i in 9:
		var u = randf() * (1.0 - sl)
		var k = t
		for kk in D.OREK:
			u -= cmp[kk]
			if u <= 0 and cmp[kk] > 0:
				k = kk
				break
		spots.append({"k": k, "a": randf() * TAU, "d": randf_range(0.15, 0.7), "s": randf_range(2.0, 4.5)})
	var shape = []
	var shade = []
	for i in 11:
		if t == "lu":
			shape.append(randf_range(1.0, 1.22) if i % 2 == 0 else randf_range(0.62, 0.78))
		elif t == "ri":
			shape.append(randf_range(0.88, 1.08))
		else:
			shape.append(randf_range(0.78, 1.12))
		shade.append(randf_range(0.75, 1.3))
	return {"t": t, "home": p, "pos": p, "vel": Vector2.ZERO, "r": T.r * randf_range(0.9, 1.25),
		"ang": randf() * 6.0, "spin": randf_range(-0.4, 0.4) * (0.4 if t == "ri" else 1.0), "prog": 0.0, "S": 0.0, "qs": 0.0, "fr": 0,
		"comp": cmp, "units": units, "yield": y, "ph": randf() * TAU, "cz": 0.0,
		"scanned": false, "sc": 0.0, "spots": spots, "shape": shape, "shade": shade}

func _gauss() -> float:
	return randf() + randf() + randf() - 1.5

func gen_wrecks() -> void:
	wrecks.clear()
	var want = roundi((2 + randi() % 2) * D.BIOMES[biome].wrecks)
	var tries = 0
	while wrecks.size() < want and tries < 50:
		tries += 1
		var p = Vector2.from_angle(randf() * TAU) * randf_range(700, 2000)
		if p.distance_to(D.STA[1].pos) < 420:
			continue
		var bad = false
		for w in wrecks:
			if w.pos.distance_to(p) < 450:
				bad = true
		if bad:
			continue
		var cols = 9 + randi() % 5
		var rows = 4 + randi() % 3
		var plates = []
		for i in cols:
			for j in rows:
				var nx = (i - (cols - 1) / 2.0) / (cols / 2.0)
				var ny = (j - (rows - 1) / 2.0) / (rows / 2.0)
				if nx * nx * 0.85 + ny * ny >= 1.05 or ny * ny > 1.0 - maxf(0.0, nx - 0.45) * 1.7 or randf() < 0.1:
					continue
				plates.append({"lp": Vector2((i - (cols - 1) / 2.0) * D.CELL, (j - (rows - 1) / 2.0) * D.CELL), "hp": 1.0,
					"comp": false, "fuel": false, "got": false, "inner": absf(nx) < 0.6 and absf(ny) < 0.5})
		if plates.size() < 12:
			continue
		var inner = plates.filter(func(q): return q.inner)
		for q in 2 + randi() % 3:
			(inner.pick_random() if inner.size() > 0 else plates.pick_random()).comp = true
		for q in 1 + randi() % 3:
			var pl = plates.pick_random()
			if not pl.comp:
				pl.fuel = true
		var R = maxf(cols, rows) * D.CELL / 2.0 + 10.0
		rocks = rocks.filter(func(r): return r.home.distance_to(p) > R + r.r + 40)
		wrecks.append({"pos": p, "ang": randf() * TAU, "spin": randf_range(-0.03, 0.03), "plates": plates, "R": R, "relic": biome == "grave" and randf() < 0.8,
			"name": D.WNAMES.pick_random(), "scanned": false, "sc": 0.0, "acc": 0.0})

func w_local(w: Dictionary, p: Vector2) -> Vector2:
	return (p - w.pos).rotated(-w.ang)

func w_world(w: Dictionary, lp: Vector2) -> Vector2:
	return w.pos + lp.rotated(w.ang)

func near_plate(w: Dictionary):
	var lp = w_local(w, ship.pos)
	var best = null
	var bd = 1e9
	for p in w.plates:
		if p.hp <= 0:
			continue
		var d: float = p.lp.distance_to(lp)
		if d < bd:
			bd = d
			best = p
	return best

func lose_unit(r: Dictionary) -> void:
	var k = "fe"
	for o in D.OREK:
		if r.units[o] > r.units[k]:
			k = o
	if r.units[k] > 0:
		r.units[k] -= 1
		r["yield"] -= 1

# ------------------------------------------------------------------ main loop
func _process(delta: float) -> void:
	var dt = minf(delta, 0.05)
	t_now += dt
	var vs = get_viewport().get_visible_rect().size
	W = vs.x
	H = vs.y
	if not docked:
		update(dt)
	flash = maxf(0.0, flash - dt)
	shake = maxf(0.0, shake - dt)
	boom = maxf(0.0, boom - dt * 1.5)
	toast_t -= dt
	for f in floats:
		f.pos.y -= 20 * dt
		f.l -= dt * 0.8
	floats = floats.filter(func(f): return f.l > 0)
	for rg in rings:
		rg.r += rg.v * dt
		rg.l -= dt / rg.life
	rings = rings.filter(func(rg): return rg.l > 0)
	# In the station menus the world is hidden behind an opaque panel: don't draw it at all.
	var show_world: bool = not (docked and ui.visible and tow == null)
	world.visible = show_world
	hud.visible = show_world and not title.visible
	cam.position = ship.pos + Vector2(0, -30)
	var zt = lerpf(ZOOM_NEAR, ZOOM_FAR, clampf((ship.vel.length() - 60.0) / 160.0, 0, 1)) if tow == null else ZOOM_FAR
	zoom_now = lerpf(zoom_now, zt, 1.0 - exp(-dt * 1.5))
	cam.zoom = Vector2(zoom_now, zoom_now)
	if title.visible and docked:
		# a slow drift around the Hold behind the title
		cam.position = Vector2.from_angle(t_now * 0.05) * 30 + Vector2(0, -70)
	cam.offset = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * shake * 12.0
	fx.tick(dt)
	_sound(dt)
	if show_world:
		drawer.queue_redraw()
		glow.queue_redraw()
		hud.queue_redraw()
	if ui.visible:
		ui.tick()

var _scan_tick = 0.0

# ------------------------------------------------------------------ first-run tutorial
const TUT := [
	"Drag anywhere on the screen to fly. Head for the flashing asteroid.",
	"Tap the asteroid to lock your mining laser onto it.",
	"Hold still for a moment while your scanner reads what is inside the asteroid.",
	"Slide the power bar on the right up. Watch the stress gauge at the top: keep its marker in the green.",
	"Stay inside the teal ring around the asteroid while you cut. Mine it to 100%.",
	"It broke! Fly over the glowing ore to scoop it into your hold.",
	"Take it home. Follow the arrow to Hearthvein Hold and line up with a docking port. Its tractor beam pulls you in.",
]
var tut = -1
var tut_rock = null
var tut_skip_rect = Rect2()
var tut_intro = 0.0

func start_tutorial() -> void:
	tut = 0
	tut_intro = 2.5
	var p = Vector2.from_angle(port_ang(0) + 0.55) * 520
	rocks = rocks.filter(func(r): return r.home.distance_to(p) > 170)
	tut_rock = make_rock("fe", p, {"fe": 0.85}, 0.15, 10)
	tut_rock.r = 38.0
	tut_rock.spin = 0.15
	rocks.append(tut_rock)
	toast_t = 0

func _tut_next() -> void:
	tut += 1
	A.play("scan_done", -6.0, 1.3)
	buzz(15)

func _tutorial(dt: float) -> void:
	if tut < 0:
		return
	tut_intro = maxf(0.0, tut_intro - dt)
	if tut <= 4 and not rocks.has(tut_rock):
		tut = 5
		return
	match tut:
		0:
			if ship.pos.distance_to(tut_rock.pos) < 280: _tut_next()
		1:
			if locked == tut_rock: _tut_next()
		2:
			if tut_rock.scanned: _tut_next()
		3:
			if tut_rock.prog > 15: _tut_next()
		5:
			if chunks.is_empty() or cargo_used() >= 8: _tut_next()

func skip_tutorial() -> void:
	tut = -1
	S.d["tut_done"] = true
	S.persist()
	core("Tutorial skipped. You can replay it from the Hold.")


## Continuous sound follows the game state every frame.
var danger = 0.0

func _sound(dt: float) -> void:
	var flying = not docked or tow != null
	# Music: the tense layer rises with stress, heat, unstable pockets and low hull.
	var dg = 0.0
	if flying and tow == null:
		if laser_on and target != null:
			var bb = band_r(target)
			dg = maxf(dg, 0.3 + 0.5 * clampf((target.S - bb.x) / maxf(1.0, bb.y - bb.x), 0.0, 1.0))
			if target.S > bb.y or target.get("warn", 0.0) > 0.0:
				dg = 1.0
		if sal_on:
			dg = maxf(dg, 0.3 + 0.7 * clampf((s_heat - 50.0) / 40.0, 0.0, 1.0))
		if hull / S.max_hull() < 0.35:
			dg = maxf(dg, 0.75)
	danger = move_toward(danger, dg, dt * (0.8 if dg > danger else 0.12))
	A.music(0.42 * (1.0 - 0.35 * danger), 0.5 * danger, dt)
	A.loop("ambient_loop", 0.32)
	for b in A.BEDS:
		A.loop("bed_" + b, 0.3 if flying and biome == b else 0.0)
	var spf = clampf(ship.vel.length() / 140.0, 0, 1.2) if flying else 0.0
	A.loop("engine_loop", 0.45 * spf, 0.75 + 0.4 * spf)
	var stress = 0.0
	var overload = false
	if laser_on and target != null:
		stress = clampf(target.S / 100.0, 0, 1)
		var b = band_r(target)
		overload = target.S > (b.y if target.scanned else 85.0) or target.get("warn", 0.0) > 0.0
	A.loop("laser_loop", 0.35 * (0.45 + 0.55 * P) if laser_on else 0.0, 0.75 + 0.35 * P + 0.35 * stress)
	A.loop("scrape_loop", 0.4 * (0.5 + 0.5 * P) if sal_on else 0.0, 0.85 + 0.3 * P)
	if sal_on and s_heat > 85:
		overload = true
	A.loop("warn_loop", 0.3 if overload and flying else 0.0)
	var scanning: bool = flying and ((target != null and not target.scanned and target.sc > 0 and P == 0.0) or (locked_w != null and not locked_w.scanned and locked_w.sc > 0 and P == 0.0))
	if scanning:
		_scan_tick -= dt
		if _scan_tick <= 0:
			_scan_tick = 0.22
			A.play("scan_tick", -8.0, 1.0 + randf() * 0.1)

func update(dt: float) -> void:
	if tow != null:
		upd_tow(dt)
		return
	var hold_frac = float(cargo_used()) / S.cap() * (0.3 if S.spec("slDrive") else 1.0)
	var thr = S.up("thrust")
	var cold = 0.85 if hz == "cold" else 1.0
	var acc = 3.0 * (1 + 0.2 * thr) * (1 - 0.45 * hold_frac) * cold
	var ms = 140.0 * (1 + 0.2 * thr) * (1.15 if S.spec("slDrive") else 1.0) * (1 - 0.2 * hold_frac) * cold
	var inp = Vector2.ZERO
	if stick != null:
		inp = stick.v / 55.0
	inp.x += (1.0 if (keys.get(KEY_D, false) or keys.get(KEY_RIGHT, false)) else 0.0) - (1.0 if (keys.get(KEY_A, false) or keys.get(KEY_LEFT, false)) else 0.0)
	inp.y += (1.0 if (keys.get(KEY_S, false) or keys.get(KEY_DOWN, false)) else 0.0) - (1.0 if (keys.get(KEY_W, false) or keys.get(KEY_UP, false)) else 0.0)
	if inp.length() > 1:
		inp = inp.normalized()
	ship.vel += (inp * ms - ship.vel) * minf(1.0, dt * acc)
	ship.pos += ship.vel * dt
	if ship.pos.length() > 2400:
		ship.pos = ship.pos.normalized() * 2400
		if toast_t <= 0:
			core("Edge of the charted sector. Nothing but void beyond.")

	# rocks drift and collide
	for r in rocks:
		var T: Dictionary = D.RT[r.t]
		r.vel += (Vector2(randf() - 0.5, randf() - 0.5) * 40 + (r.home - r.pos) * 0.25) * dt
		if r.vel.length() > T.sp:
			r.vel = r.vel.normalized() * T.sp
		r.pos += r.vel * dt
		r.ang += r.spin * dt
		if r != target:
			r.S += -r.S * 0.5 * dt
		var dv: Vector2 = ship.pos - r.pos
		var d = dv.length()
		var md: float = r.r * 0.95 + 9
		if d < md and d > 0:
			var nrm = dv / d
			var vn: float = ship.vel.dot(nrm)
			ship.pos = r.pos + nrm * md
			if vn < 0:
				ship.vel -= 1.5 * vn * nrm
				if -vn > 45:
					var dmg = roundi(-vn * 0.08)
					hull -= dmg
					cause = "Collisions with rock wrecked your hull."
					flash = 0.4
					fx.burst(ship.pos - nrm * 8, D.INK, 10, 60, 0.6, 2.0)
					buzz(30)
					A.play("collision")
					core("Collision. Hull −%d.%s" % [dmg, " A full hold makes her sluggish." if hold_frac > 0.6 else ""])

	# target, scanning
	if locked != null and not rocks.has(locked):
		locked = null
	target = locked
	var lv = S.up("scan")
	if target != null and not target.scanned and P == 0.0 and target.pos.distance_to(ship.pos) - target.r < scan_range():
		target.sc += dt / scan_time()
		if target.sc >= 1.0:
			target.scanned = true
			fx.scan_pulse(target.pos, target.r)
			buzz(12)
			A.play("scan_done")
			ev("scan")
			var cls = {"vg": " Voidglass-class: an overcharge will detonate it.", "co": " Corundite-class: expect stress spikes.", "fe": " Ferrite-class: forgiving.",
				"lu": " Lumenite-class: cut it cold. Above the band the crystal crazes and sheds ore.",
				"th": " Thrumstone-class: the safe band breathes. Ride it with your power.",
				"ri": " Rimefrost-class: soft and easy, but it sublimates in a warm hold. Get it home fast."}[target.t]
			core("Scan complete: %s. %d units.%s" % [comp_txt(target), target["yield"], cls])
	if lv >= 3:
		for r in rocks:
			if not r.scanned and r.pos.distance_to(ship.pos) < 260:
				r.sc += dt / 1.5
				if r.sc >= 1:
					r.scanned = true
					ev("scan")
	var in_range: bool = target != null and target.pos.distance_to(ship.pos) - target.r < D.RANGE
	var full = cargo_used() >= S.cap()
	if full and not warn_full:
		core("Hold is full. Haul it home, or to Emberdeep Smelter.")
		warn_full = true
	if not full:
		warn_full = false
	var on = in_range and P > 0 and not full
	laser_on = false

	if target != null:
		_mine(target, on, dt)

	_salvage(dt, full)
	if not on and not sal_on and ship.vel.length() > 8 and beam == null:
		ship.a = ship.vel.angle()

	_hazards(dt)
	_track_tick(dt)
	story.update(dt)
	_chunks(dt)
	_sublimate(dt)
	_tutorial(dt)
	if _stations(dt):
		return
	for j in S.d.jobs:
		if not j.get("nt", false) and job_left(j) <= 0:
			j["nt"] = true
			S.persist()
			core("Emberdeep: your %s is done. Ingots ready to collect." % D.meth(j.m).n.to_lower())
	min_h = minf(min_h, maxf(0.0, hull) / S.max_hull())
	if hull <= 0 and S.spec("slWard") and not ward_used:
		hull = 1
		ward_used = true
		flash = 1.0
		core("Ancestor's ward flares! The killing blow is turned. 1 hull left. Get home.")
	if hull <= 0 and tow == null:
		start_tow()

func _mine(r: Dictionary, on: bool, dt: float) -> void:
	var T: Dictionary = D.RT[r.t]
	var d: float = r.pos.distance_to(ship.pos) - r.r
	var eff = exp(-pow((d - T.c) / T.w, 2))
	var close: float = (T.c - d) / T.c * 1.5 if d < T.c else 0.0
	var b = band_r(r)
	if on:
		ship.a = (r.pos - ship.pos).angle()
		r.S += (P * T.k * (1 + close) - r.S * 0.5) * dt * T.get("resp", 1.0)
		# Spikes are telegraphed: the rock shudders for 0.6 s, then the pocket blows. A cooldown stops them stacking.
		r["scd"] = maxf(0.0, r.get("scd", 0.0) - dt)
		if r.get("warn", 0.0) > 0.0:
			r.warn -= dt
			if r.warn <= 0.0:
				r.S += (12 + randf() * 8) * (0.5 if S.spec("prSteady") else 1.0)
				r.scd = 1.8
				flash = 0.4
				buzz(25)
				A.play("spike")
		elif r.scd <= 0.0 and randf() < T.spike * dt:
			r["warn"] = 0.6
			buzz(10)
		laser_on = true
		laser_eff = eff
		laser_hit = r.pos + (ship.pos - r.pos).normalized() * r.r * 0.9
		laser_col = Color("e8d9b5") if not r.scanned else (D.AMBER if r.S > b.y else (D.MINT if r.S >= b.x else Color("a99c84")))
	else:
		r.S += -r.S * 0.5 * dt * T.get("resp", 1.0)
	if on and T.has("craze") and r.S > b.y:
		r.cz += dt
		if r.cz >= T.craze:
			r.cz = 0.0
			lose_unit(r)
			fx.burst(r.pos + Vector2.from_angle(randf() * TAU) * r.r * 0.8, D.ORE.lu.col, 10, 80, 0.5, 1.6)
			A.play("craze", -2.0, randf_range(0.9, 1.15))
			buzz(15)
			if r["yield"] <= 0:
				fx.burst(r.pos, D.ORE.lu.col, 50, 120, 1.2, 2.0)
				A.play("shatter", -4.0)
				rocks.erase(r)
				locked = null
				target = null
				laser_on = false
				P = 0.0
				pwr_id = -1
				core("The crystal crazed to dust. Nothing left to cut.")
				return
			if r.get("cz_told", false) == false:
				r["cz_told"] = true
				core("The crystal is crazing! Every second over the band sheds ore. Ease off.")
	elif T.has("craze"):
		r.cz = maxf(0.0, r.cz - dt)
	if on and r.S >= b.x and r.S <= b.y:
		var heat_bonus: float = 0.7 + 0.6 * clampf((r.S - b.x) / (b.y - b.x), 0.0, 1.0)
		var dp: float = T.rate * eff * (0.5 + P) * heat_bonus * (1 + 0.25 * S.up("laser")) * (1.1 if S.spec("prMaster") else 1.0) * dt
		var mid = (b.x + b.y) / 2.0
		var half = (b.y - b.x) / 2.0
		r.prog += dp
		r.qs += (1 - 0.6 * pow(minf(1.0, absf(r.S - mid) / half), 1.5)) * (0.75 + 0.25 * eff) * dp
	if r.S >= 100 and r.t == "vg":
		var dmg = roundi(T.fd * maxf(T.ff, minf(1.0, 1 - d / 150.0)))
		hull -= dmg
		fx.detonate(r.pos)
		hitstop(0.18, 0.05)
		buzz(250)
		A.play("detonation")
		flash = 1.0
		shake = 1.2
		boom = 1.6
		r.prog = 0.0
		rocks.erase(r)
		locked = null
		target = null
		laser_on = false
		cause = "A Voidglass vein detonated under your laser and tore the ship apart."
		core("Voidglass detonation! Hull −%d. The plating held. Barely." % dmg if hull > 0 else "Voidglass detonation!")
		return
	elif r.S >= 100 and r.t == "lu":
		_shatter(r, roundi(T.fd * maxf(T.ff, minf(1.0, 1 - d / 150.0))))
		return
	elif r.S >= 100:
		var dmg = roundi(T.fd * maxf(T.ff, minf(1.0, 1 - d / 150.0)))
		hull -= dmg
		cause = "A rock fractured and the debris breached your hull."
		r.S = 25.0
		r.prog = maxf(0.0, r.prog - 30)
		lose_unit(r)
		r.fr += 1
		fx.fracture(r.pos, r.r)
		hitstop(0.07)
		buzz(80)
		A.play("fracture")
		flash = 0.8
		shake = 0.6
		boom = 1.0
		core("Fracture! Debris struck the hull for %d. Some ore was lost." % dmg)
	if r.prog >= 100:
		_break_rock(r)

## Lumenite overcharged: the crystal bursts. A little ore survives, flung far; the rest is dust.
func _shatter(r: Dictionary, dmg: int) -> void:
	hull -= dmg
	cause = "A Lumenite crystal shattered and shredded your hull."
	for k in D.OREK:
		var left = floori(r.units[k] * 0.35)
		while left > 0:
			var u = mini(2, left)
			left -= u
			var a = randf() * TAU
			chunks.append({"t": k, "n": u, "pos": r.pos + Vector2.from_angle(a) * r.r * 0.5,
				"vel": Vector2.from_angle(a) * randf_range(160, 240) + r.vel, "ang": randf() * 6.0, "spin": randf_range(-5, 5)})
	fx.burst(r.pos, D.ORE.lu.col, 60, 260, 0.9, 2.2)
	fx.fracture(r.pos, r.r)
	A.play("shatter")
	hitstop(0.09)
	buzz(90)
	flash = 0.6
	shake = 0.7
	boom = 1.0
	rocks.erase(r)
	locked = null
	target = null
	laser_on = false
	P = 0.0
	pwr_id = -1
	core("Shattered! Most of the Lumenite turned to glittering dust. Hull −%d." % dmg)

func _break_rock(r: Dictionary) -> void:
	var q = clampf(r.qs / r.prog * (1 - 0.25 * r.fr) + (0.1 if S.spec("prMaster") else 0.0), 0.0, 1.0)
	var base = 12 + 160 * pow(1 - q, 1.4)
	for k in D.OREK:
		var left: int = r.units[k]
		while left > 0:
			var u = mini(2, left)
			left -= u
			var a = randf() * TAU
			var v = base * randf_range(0.6, 1.2)
			chunks.append({"t": k, "n": u, "pos": r.pos + Vector2.from_angle(a) * r.r * 0.5,
				"vel": Vector2.from_angle(a) * v + r.vel, "ang": randf() * 6.0, "spin": randf_range(-3, 3)})
	fx.break_fx(r.pos, D.ORE[r.t].col, q, r.r)
	if q > 0.8:
		hitstop(0.06, 0.3)
		buzz(20)
		A.play("clean_break")
	elif q >= 0.5:
		A.play("clean_break", -4.0, 0.8)
	if q < 0.5:
		shake = 0.5
		buzz(60)
		A.play("rough_break")
	rocks.erase(r)
	target = null
	locked = null
	laser_on = false
	P = 0.0
	pwr_id = -1
	var pq = roundi(q * 100)
	if q > 0.8:
		core("Clean break, %d%%. The ore barely stirs. Fly over it to collect." % pq)
	elif q > 0.5:
		core("Decent break, %d%%. Gather the ore before it drifts." % pq)
	else:
		core("Rough break, %d%%. Ore scattered. Chase it down." % pq)
	ev("break", {"r": r, "q": q, "dist": r.pos.length()})

func _salvage(dt: float, full: bool) -> void:
	sal_on = false
	sal_info = null
	var lvs = S.up("scrape")
	if locked_w != null and not wrecks.has(locked_w):
		locked_w = null
	for w in wrecks:
		w.ang += w.spin * dt
		if w.pos.distance_to(ship.pos) > w.R + 40:
			continue
		var lp = w_local(w, ship.pos)
		for p in w.plates:
			if p.hp <= 0:
				continue
			var dd: float = lp.distance_to(p.lp)
			if dd < 20 and dd > 0:
				var pw = w_world(w, p.lp)
				var nrm: Vector2 = (ship.pos - pw).normalized()
				var vn: float = ship.vel.dot(nrm)
				ship.pos = pw + nrm * 20
				if vn < 0:
					ship.vel -= 1.5 * vn * nrm
					if -vn > 45:
						var dmg = roundi(-vn * 0.08)
						hull -= dmg
						cause = "Collisions with a wreck wrecked your own hull."
						flash = 0.4
						core("Hit the wreck. Hull −%d." % dmg)
						buzz(30)
						A.play("collision")
	if locked_w != null:
		var w: Dictionary = locked_w
		var p = near_plate(w)
		if p == null:
			locked_w = null
			core("%s stripped bare. Nothing left worth the cutting." % w.name)
		else:
			var pw = w_world(w, p.lp)
			var d = maxf(0.0, pw.distance_to(ship.pos) - 9)
			var eff = exp(-pow((d - 45) / 25.0, 2))
			sal_info = {"w": w, "p": p, "pw": pw, "d": d, "eff": eff}
			if not w.scanned and P == 0.0 and w.pos.distance_to(ship.pos) - w.R < scan_range():
				w.sc += dt / (scan_time() * 1.5)
				if w.sc >= 1:
					w.scanned = true
					fx.scan_pulse(w.pos, w.R)
					ev("scan")
					var nc: int = w.plates.filter(func(q): return q.comp).size()
					var nf: int = w.plates.filter(func(q): return q.fuel).size()
					core("Scan complete: %d component%s buried in the hull%s." % [nc, "" if nc == 1 else "s", (", %d live fuel cell%s. Keep the scraper below 60%% heat on those" % [nf, "s" if nf > 1 else ""]) if nf > 0 else ""])
			sal_on = d < 150 and P > 0 and not full and s_lock <= 0
			if sal_on:
				ship.a = (pw - ship.pos).angle()
				var close = (45 - d) / 45.0 if d < 45 else 0.0
				s_heat = maxf(0.0, s_heat + (P * 46 * (1 + close) - 16 * (1 + 0.3 * lvs)) * dt)
				var dh = minf(p.hp, 0.75 * eff * P * (1 + 0.3 * lvs) * dt)
				p.hp -= dh
				w.acc += dh * 2
				while w.acc >= 1 and cargo_used() < S.cap():
					w.acc -= 1
					cargo.sc += 1
					floats.append({"pos": pw + Vector2(0, -8), "t": "+1 Salvage scrap", "l": 0.8})
				if p.fuel and s_heat > 60:
					var dmg = roundi(70 * maxf(0.6, minf(1.0, 1 - d / 150.0)))
					hull -= dmg
					p.hp = 0.0
					for q in w.plates:
						if q.lp.distance_to(p.lp) < D.CELL * 1.6:
							q.hp = maxf(0.0, q.hp - 0.6)
					fx.fuel_blast(pw)
					hitstop(0.12)
					buzz(150)
					A.play("fuel_blast")
					flash = 1.0
					shake = 1.0
					boom = 1.3
					cause = "A fuel cell in a wreck ignited under your scraper."
					core("Fuel cell ignited! Hull −%d. Scan wrecks and keep the heat down near fuel." % dmg if hull > 0 else "Fuel cell ignited!")
				elif s_heat >= 100:
					s_heat = 100
					s_lock = 3
					p.hp = 0.0
					hull -= 8
					cause = "Your scraper overheated one time too many."
					fx.burst(pw, D.glow(D.RED, 2.0), 30, 120, 0.7, 3.0)
					buzz(60)
					A.play("overheat")
					flash = 0.6
					core("Scraper overheated! The plate burned through and the head is locked while it cools.")
				if p.hp <= 0 and p.comp and not p.got:
					p.got = true
					var a = randf() * TAU
					var relic: bool = w.get("relic", false) and randf() < 0.55
					var dcore: bool = not relic and story.wants_datacore()
					var kind = "dc" if dcore else ("rl" if relic else "cp")
					chunks.append({"t": kind, "n": 1, "pos": pw, "vel": Vector2.from_angle(a) * 25, "ang": 0.0, "spin": randf_range(-2, 2)})
					fx.burst(pw, D.glow(D.MAT[kind].col, 2.5), 24, 60, 1.0, 2.5)
					core("A data-core, intact. Grab it." if dcore else ("An Ancestor relic, still warm. Grab it." if relic else "A component broke loose. Grab it."))
	if not sal_on:
		s_heat = maxf(0.0, s_heat - 30 * (1 + 0.3 * lvs) * dt * (0.5 if hz == "cold" else 1.0))
	s_lock = maxf(0.0, s_lock - dt)

# ------------------------------------------------------------------ resource tracker
## Up to three goals the player pins: an upgrade's next level ("up:<id>") or the drill's current stage ("drill").
const TRACK_MAX := 3
var track_raw = {}       # raw ore keys that feed something still short, for markers on scanned asteroids
var track_ready = {}     # goals already announced as ready this session
var track_t = 0.0

func is_tracked(key: String) -> bool:
	return key in S.d.track

func toggle_track(key: String) -> String:
	if key in S.d.track:
		S.d.track.erase(key)
		return "Stopped tracking."
	if S.d.track.size() >= TRACK_MAX:
		return "You can track up to %d goals. Untrack one first." % TRACK_MAX
	S.d.track.append(key)
	return "Tracking. Its needs show in flight, and asteroids carrying what you need are marked once scanned."

## What you can spend of a material now: stores plus hold.
func have_mat(k: String) -> int:
	return int(S.d.stores.get(k, 0)) + int(cargo.get(k, 0))

## Ingots still cooking at Emberdeep: coming, but not spendable until collected.
func smelting_mat(k: String) -> int:
	var n = 0
	for j in S.d.jobs:
		n += int(j.out.get(k, 0))
	return n

## Live goals with what each still needs. Finished or maxed goals drop off the list.
func track_goals() -> Array:
	var out = []
	var keep = []
	for key in S.d.track:
		var name = ""
		var cost = {}
		if key == "drill":
			var st: int = int(S.d.drill)
			if st >= D.DRILL.size():
				continue
			name = "Drill · %s" % D.DRILL[st].n
			for k in D.DRILL[st].c:
				cost[k] = maxi(0, int(D.DRILL[st].c[k]) - int(S.d.drill_paid.get(k, 0)))
		else:
			var id = key.substr(3)
			var u = null
			for uu in D.UPS:
				if uu.id == id:
					u = uu
			if u == null or S.up(id) >= u.c.size():
				continue
			name = "%s · level %d" % [u.n, S.up(id) + 1]
			cost = u.c[S.up(id)]
		keep.append(key)
		var lines = []
		var ready = true
		for k in cost:
			var need: int = int(cost[k])
			if need <= 0:
				continue
			var have: int = int(S.d.credits) if k == "cr" else have_mat(k)
			lines.append({"k": k, "need": need, "have": have, "smelt": 0 if k == "cr" else smelting_mat(k)})
			if have < need:
				ready = false
		out.append({"key": key, "name": name, "lines": lines, "ready": ready})
	if keep.size() != S.d.track.size():
		S.d.track = keep
	return out

func _track_tick(dt: float) -> void:
	track_t -= dt
	if track_t > 0:
		return
	track_t = 0.5
	track_raw = {}
	for gl in track_goals():
		if gl.ready:
			if not track_ready.has(gl.key) and not docked:
				track_ready[gl.key] = true
				core("Tracked goal ready: %s. You have everything; build it at the Hold." % gl.name)
				A.play("scan_done", -4.0, 1.2)
			continue
		track_ready.erase(gl.key)
		for ln in gl.lines:
			if ln.k == "cr" or ln.have + ln.smelt >= ln.need:
				continue
			if ln.k in D.OREK:
				track_raw[ln.k] = true
			for raw in D.REFOF:
				if D.REFOF[raw] == ln.k and raw in D.OREK:
					track_raw[raw] = true

# ------------------------------------------------------------------ biomes and hazards
var biome = "hearth"
var hz = ""
var waves = []
var wave_t = 20.0
var wave_told = false
var well = null
var pylons = []
var beam_told = false

func biome_open(b: String) -> bool:
	return D.BIOMES.has(b) and int(S.d.drill) >= int(D.BIOMES[b].stage)

func scan_range() -> float:
	return D.SCR[S.up("scan")] * (0.5 if hz == "glare" else 1.0)

func scan_time() -> float:
	return D.SCT[S.up("scan")] * (1.6 if hz == "glare" else 1.0)

func _gen_hazards() -> void:
	waves.clear()
	wave_t = randf_range(14, 20)
	wave_told = false
	well = null
	pylons.clear()
	beam_told = false
	if hz == "well":
		for i in 30:
			var p = Vector2.from_angle(randf() * TAU) * randf_range(1200, 1700)
			if p.distance_to(D.STA[1].pos) > 900:
				well = {"pos": p, "R": 1000.0}
				break
		if well != null:
			rocks = rocks.filter(func(r): return r.home.distance_to(well.pos) > 260)
			wrecks = wrecks.filter(func(w): return w.pos.distance_to(well.pos) > 360)
	if hz == "warden":
		for w in wrecks:
			if pylons.size() >= 5:
				break
			var p = w.pos + Vector2.from_angle(randf() * TAU) * (w.R + 140)
			if p.length() < 500:
				continue
			pylons.append({"pos": p, "a": randf() * TAU, "spd": randf_range(0.35, 0.6) * (1 if randf() < 0.5 else -1), "len": 300.0})

func _hazards(dt: float) -> void:
	match hz:
		"wave":
			wave_t -= dt
			if wave_t < 4.0 and not wave_told:
				wave_told = true
				core("Resonance wave building! It will jolt every rock it crosses. Ease off your laser.")
				buzz(20)
			if wave_t <= 0:
				wave_t = randf_range(24, 34)
				wave_told = false
				var o = ship.pos + Vector2.from_angle(randf() * TAU) * 1400
				waves.append({"o": o, "r": 0.0, "hit": {}})
				A.play("spike", -2.0, 0.5)
			for wv in waves:
				var r0 = wv.r
				wv.r += 320.0 * dt
				for rk in rocks:
					var dd = rk.pos.distance_to(wv.o)
					if dd >= r0 and dd < wv.r:
						rk.S += 18.0
						rk["warn"] = 0.0
						fx.burst(rk.pos, D.glow(D.ORE.th.col, 2.0), 12, 70, 0.6, 1.8)
				var sd = ship.pos.distance_to(wv.o)
				if sd >= r0 and sd < wv.r:
					shake = 0.35
					flash = 0.2
					buzz(40)
			waves = waves.filter(func(wv): return wv.r < 3200.0)
		"well":
			if well == null:
				return
			var dv: Vector2 = well.pos - ship.pos
			var d = dv.length()
			if d < well.R and d > 1:
				var k = pow(1.0 - d / well.R, 1.4)
				ship.vel += dv / d * 220.0 * k * dt
				if d < 70:
					hull -= 40.0 * dt
					cause = "The Voidmaw's heart tore the ship apart."
					shake = 0.4
					if toast_t <= 0:
						core("You are inside the well's heart! Full thrust outward!")
			for c in chunks:
				var cv: Vector2 = well.pos - c.pos
				var cd = cv.length()
				if cd < well.R and cd > 1:
					c.vel += cv / cd * 110.0 * pow(1.0 - cd / well.R, 1.6) * dt
					if cd < 40:
						c.n = 0
			chunks = chunks.filter(func(c): return c.n > 0)
		"warden":
			for py in pylons:
				py.a += py.spd * dt
				var dir = Vector2.from_angle(py.a)
				var rel: Vector2 = ship.pos - py.pos
				var along = rel.dot(dir)
				var perp = absf(rel.cross(dir))
				if along > 0 and along < py.len and perp < 12:
					hull -= 32.0 * dt
					cause = "A warden pylon's beam cut through the hull."
					flash = 0.25
					if not beam_told:
						beam_told = true
						core("Warden beam! The old pylons still guard the dead. Time your crossing.")
					buzz(15)
				# pylons are solid
				if rel.length() < 26 and rel.length() > 0:
					ship.pos = py.pos + rel.normalized() * 26
					ship.vel *= -0.3

var subl_t = 0.0
var wisp_t = 0.0
var subl_told = false

## Rimefrost boils off out of a warm hold, a unit at a time, unless the hold has cryo lining.
func _sublimate(dt: float) -> void:
	if cargo.ri <= 0:
		subl_t = 0.0
		return
	wisp_t -= dt
	if wisp_t <= 0:
		wisp_t = 0.25
		fx.burst(ship.pos + Vector2(randf_range(-8, 8), randf_range(-8, 8)), D.ORE.ri.col, 2, 18, 1.2, 2.5, 0.8, 180.0, Vector2.RIGHT, false)
	var per: float = D.SUBL[S.up("cryo")] * (2.0 if hz == "cold" else 1.0)
	if per <= 0:
		return
	if not subl_told:
		subl_told = true
		core("Rimefrost aboard. It sublimates in a warm hold: one unit every %ds. Get it home, or fit Cryo lining." % int(per))
	subl_t += dt
	if subl_t >= per:
		subl_t = 0.0
		cargo.ri -= 1
		floats.append({"pos": ship.pos + Vector2(0, -18), "t": "−1 Rimefrost (sublimated)", "l": 1.0})
		fx.burst(ship.pos, D.ORE.ri.col, 10, 40, 1.0, 2.5, 0.8, 180.0, Vector2.RIGHT, false)

func _chunks(dt: float) -> void:
	var mag: float = D.VAC[S.up("vac")]
	var fl = cargo_used() >= S.cap()
	var i = chunks.size() - 1
	while i >= 0:
		var c: Dictionary = chunks[i]
		var dv: Vector2 = ship.pos - c.pos
		var d = dv.length()
		if not fl and d < mag and d > 1:
			c.vel += dv / d * 260 * (1 - d / mag * 0.5) * dt
		c.vel *= exp(-0.3 * dt)
		c.pos += c.vel * dt
		c.ang += c.spin * dt
		if d < 22 and c.t == "dc":
			story.pick_datacore()
			fx.pickup(c.pos, D.MAT.dc.col)
			chunks.remove_at(i)
			i -= 1
			continue
		if d < 22:
			if fl:
				if not warn_full:
					core("Hold is full. Bring it home to Hearthvein Hold.")
					warn_full = true
			else:
				var gcount = mini(S.cap() - cargo_used(), c.n)
				cargo[c.t] += gcount
				c.n -= gcount
				floats.append({"pos": c.pos + Vector2(0, -10), "t": "+%d %s%s" % [gcount, D.MAT[c.t].n, "  · tracked" if track_raw.has(c.t) else ""], "l": 1.0})
				fx.pickup(c.pos, D.MAT[c.t].col)
				buzz(8)
				A.play("pickup", -6.0, {"fe": 0.8, "co": 1.0, "vg": 1.26, "lu": 1.4, "th": 1.12, "ri": 1.5, "sc": 0.7, "cp": 1.12}.get(c.t, 1.0) * randf_range(0.97, 1.03))
				if c.t == "cp":
					ev("comp")
				story.on_pickup(c.t)
				if c.n <= 0:
					chunks.remove_at(i)
		i -= 1

## Station collisions and docking. Returns true if we docked this frame.
func _stations(dt: float) -> bool:
	var best = null
	for st in D.STA:
		var rv: Vector2 = ship.pos - st.pos
		var sd = rv.length()
		if sd < 66 and sd > 0:
			var nrm = rv / sd
			var vn: float = ship.vel.dot(nrm)
			ship.pos = st.pos + nrm * 66
			if vn < 0:
				ship.vel -= 1.6 * vn * nrm
				if -vn > 45:
					var dmg = roundi(-vn * 0.1)
					hull -= dmg
					cause = "You hit a station too hard."
					flash = 0.4
					core("Scraped the station hull for %d. Use a docking port." % dmg)
					buzz(30)
					A.play("collision")
		if sd < 420:
			for i in 3:
				var d: float = port_pos(st, i).distance_to(ship.pos)
				if best == null or d < best.d:
					best = {"s": st, "i": i, "d": d}
	dock_info = null
	_tractor(best, dt)
	if best != null:
		var sp: float = ship.vel.length()
		var al = ang_diff(ship.a, port_ang(best.i) + PI)
		dock_info = best
		dock_info["sp"] = sp
		dock_info["al"] = al
		dock_info["ok"] = best.d < 24 and sp < 35 and al < 0.6
		if dock_info.ok:
			clamp_t += dt
			if clamp_t >= 1:
				clamp_t = 0
				var st: Dictionary = dock_info.s
				dock_info = null
				dock(st)
				return true
		else:
			clamp_t = 0
	else:
		clamp_t = 0
	return false

## Tractor beam: line up in a port's approach lane, not too fast, and the port takes over: it slows you,
## centres you on the rails and draws you nose-first into the clamps. Push away to break free.
var beam = null
var beam_k = 0.0
var beam_grace = 0.0

func _tractor(best, dt: float) -> void:
	var lock = false
	var pp = Vector2.ZERO
	var axis = Vector2.RIGHT
	if best != null and tow == null:
		var pa: float = port_ang(best.i)
		pp = port_pos(best.s, best.i)
		axis = Vector2.from_angle(pa)
		var rel: Vector2 = ship.pos - pp
		var along = rel.dot(axis)
		var lat = rel.dot(axis.orthogonal())
		var sp: float = ship.vel.length()
		# only when you are actually coming in: never grab a ship drifting idle in a lane, e.g. just after launch
		var heading_in = ship.vel.dot(-axis) > 8.0 or (beam != null and ship.vel.dot(-axis) > -10.0)
		var escaping = stick != null and stick.v.length() > 25 and stick.v.normalized().dot(axis) > 0.4
		if t_now > beam_grace and along > -4 and along < 200 and absf(lat) < 34 + along * 0.25 and sp < 95 and heading_in and not escaping:
			lock = true
			var want = -axis * clampf(along * 0.7, 24.0, 60.0) - axis.orthogonal() * lat * 2.2
			ship.vel = ship.vel.lerp(want, minf(1.0, dt * 6.0 * maxf(beam_k, 0.3)))
			ship.a = lerp_angle(ship.a, pa + PI, minf(1.0, dt * 8.0 * maxf(beam_k, 0.3)))
	if lock:
		if beam == null:
			A.play("scan_done", -3.0, 0.55)
			buzz(25)
		beam_k = minf(1.0, beam_k + dt * 2.5)
		beam = {"pp": pp, "axis": axis, "k": beam_k}
	else:
		beam_k = maxf(0.0, beam_k - dt * 4.0)
		if beam != null:
			beam.k = beam_k
			if beam_k <= 0:
				beam = null

# ------------------------------------------------------------------ docking, launch, tow
func dock(st: Dictionary) -> void:
	buzz(40)
	var tut_msg = ""
	if tut >= 0:
		tut = -1
		S.d["tut_done"] = true
		A.play("contract")
		tut_msg = "Tutorial complete. Sell ore in the Market tab or keep it: upgrades in the Ship tab need material as well as coin. Emberdeep Smelter turns ore into ingots worth far more, and the guilds post contracts here. "
	A.play("clunk")
	docked = true
	stick = null
	pwr_id = -1
	P = 0.0
	laser_on = false
	S.d.hull = hull
	if st.id == "smelt":
		at_smelter = true
		var cm = ev("dockSmelt")
		save_ship()
		S.persist()
		var rw = raw_in()
		run_log = tut_msg + ("Docked at Emberdeep. %d raw units in your hold, ready for the furnaces." % rw if rw > 0 else "Docked at Emberdeep. Your hold has no raw material to smelt.") + (" " + cm if cm != "" else "")
		ui.open_station()
		return
	at_smelter = false
	var cm = ev("dockHold")
	min_h = 1.0
	var got = cargo.duplicate()
	for k in D.ALL:
		S.d.stores[k] += cargo[k]
		if k in D.RAW:
			S.d.mined += cargo[k]
		cargo[k] = 0
	var notes = story.on_dock_hold()
	save_ship()
	S.persist()
	var parts = []
	for k in D.ALL:
		if got[k] > 0:
			parts.append("%d %s" % [got[k], D.MAT[k].n])
	run_log = tut_msg + ("Unloaded %s into guild stores." % ", ".join(parts) if parts.size() > 0 else "Docked with an empty hold.") + (" " + cm if cm != "" else "") + ("" if notes.is_empty() else " " + " ".join(notes))
	ui.open_station()

## The ship's hold and the station it sits at, into the save. Called at every station and after every menu action,
## so a reload (the web build reloads often) comes back to the same hold at the same station.
func save_ship() -> void:
	S.d["cargo"] = cargo.duplicate()
	S.d["at"] = "smelt" if at_smelter else "hold"

func undock() -> void:
	ui.close_station()
	docked = false
	at_smelter = false
	var st: Dictionary = D.STA[1]
	var a = port_ang(0)
	ship = {"pos": st.pos + Vector2.from_angle(a) * 160, "vel": Vector2.from_angle(a) * 40, "a": a}
	clamp_t = 0
	beam_grace = t_now + 2.5
	S.persist()
	core("Undocked from Emberdeep. The sector is as you left it.")

func launch() -> void:
	A.play("clunk", -3.0, 0.8)
	ui.close_station()
	docked = false
	at_smelter = false
	locked = null
	locked_w = null
	cause = ""
	ward_used = false
	subl_told = false
	min_h = 1.0
	biome = str(S.d.get("biome", "hearth"))
	if not biome_open(biome) or not S.d.get("tut_done", false):
		biome = "hearth"
	hz = D.BIOMES[biome].hz
	drawer.reseed(S.d.runs + 1)
	drawer.set_biome(biome)
	fx.dust.color = D.BIOMES[biome].dust
	gen_sector()
	gen_wrecks()
	s_heat = 0
	s_lock = 0
	var a = port_ang(0)
	ship = {"pos": Vector2.from_angle(a) * 160, "vel": Vector2.from_angle(a) * 40, "a": a}
	beam = null
	beam_k = 0.0
	beam_grace = t_now + 2.5
	chunks.clear()
	floats.clear()
	clamp_t = 0
	hull = float(S.d.hull)
	S.d.runs += 1
	S.persist()
	fx.reset()
	var lines = ["Fresh sector charted. Richer rock lies farther out.", "The Ancestors favour the patient miner.", "Mind the stress band, prospector.", "Sector mapped. Voidglass reads strongest at the fringe."]
	core("Systems online. Tap an asteroid to mine it or a wreck to salvage it, slide power to cut. Line up with a docking port and its tractor beam pulls you in." if int(S.d.runs) == 1 else lines[int(S.d.runs) % 4])
	_gen_hazards()
	story.on_launch(biome)
	if biome != "hearth":
		core("%s. %s" % [D.BIOMES[biome].n, D.BIOMES[biome].d])
	if not S.d.get("tut_done", false):
		start_tutorial()

func towed() -> void:
	at_smelter = false
	var fee = mini(S.d.credits, 50 + roundi(S.d.credits * 0.1))
	S.d.credits -= fee
	for k in D.ALL:
		cargo[k] = 0
	hull = roundf(S.max_hull() * 0.3)
	S.d.hull = hull
	save_ship()
	S.persist()
	docked = true
	stick = null
	pwr_id = -1
	P = 0.0
	run_log = "%s The guild towed you home for %d credits and your cargo was lost. Patch the hull before you launch again." % [cause if cause != "" else "Hull breached.", fee]
	ui.open_station()

func start_tow() -> void:
	hull = 0
	P = 0.0
	locked = null
	target = null
	locked_w = null
	stick = null
	pwr_id = -1
	laser_on = false
	fx.burst(ship.pos, D.glow(D.AMBER, 2.0), 40, 120, 0.9, 3.0)
	A.play("spike", 0.0, 0.6)
	var pp = port_pos(D.STA[0], 0)
	var d: float = ship.pos.distance_to(pp)
	tow = {"ph": 0, "pos": pp * 1.35, "a": 0.0, "s1": maxf(280.0, d / 2.5), "s2": maxf(170.0, d / 4.0)}
	core("Hull breached. Distress beacon lit. A guild tug is on its way. Tap to skip.")

func finish_tow() -> void:
	tow = null
	towed()

func upd_tow(dt: float) -> void:
	var dm = exp(-0.6 * dt)
	ship.vel *= dm
	if tow.ph == 0:
		ship.pos += ship.vel * dt
		ship.a += 0.7 * dt
		var dv: Vector2 = ship.pos - tow.pos
		var d = dv.length()
		tow.a = dv.angle()
		tow.pos += dv / d * minf(d - 40, tow.s1 * dt)
		if d < 46:
			tow.ph = 1
			core("Tow line secured. Hauling you home.")
	else:
		var tp = port_pos(D.STA[0], 0) * 1.3
		var dv: Vector2 = tp - tow.pos
		var d = dv.length()
		tow.a = dv.angle()
		tow.pos += dv / maxf(d, 0.001) * minf(d, tow.s2 * dt)
		var l: Vector2 = ship.pos - tow.pos
		ship.pos = tow.pos + l.normalized() * 46
		ship.a = lerp_angle(ship.a, (-l).angle(), minf(1.0, dt * 2))
		if d < 8:
			finish_tow()

# ------------------------------------------------------------------ smelting
func yld(m: Dictionary) -> float:
	return minf(0.99, m.y + (0.05 if S.spec("fwCrucible") else 0.0))

func mt(m: Dictionary) -> float:
	return m.t * (0.5 if S.spec("fwBanked") else 1.0)

func job_left(j: Dictionary) -> float:
	return j.start + j.dur - S.now()

func can_buy(c: Dictionary) -> bool:
	if S.d.credits < c.get("cr", 0):
		return false
	for k in D.ALL:
		if c.has(k) and S.d.stores[k] < c[k]:
			return false
	return true

# ------------------------------------------------------------------ contracts
func tier_of(g: String) -> int:
	var t = 0
	for i in D.TIERS.size():
		if S.d.rep[g] >= D.TIERS[i]:
			t = i
	return t

func gen_offer(g: String) -> Dictionary:
	var t = tier_of(g)
	var c = {}
	if g == "pr":
		var ty: String = ["deliver", "clean", "volatile" if t >= 1 else "deliver"].pick_random()
		if ty == "deliver":
			var opts = ["fe"]
			if t >= 1: opts.append("co")
			if t >= 1: opts.append("lu")
			if t >= 2: opts.append_array(["vg", "th"])
			var k: String = opts.pick_random()
			var n: int = {"fe": 20 + 10 * t, "co": 10 + 5 * t, "vg": 4 + 2 * t, "lu": 8 + 3 * t, "th": 8 + 3 * t}[k]
			c = {"ty": ty, "k": k, "n": n, "txt": "Deliver %d raw %s to Hearthvein Hold" % [n, D.MAT[k].n], "cr": roundi(n * D.MAT[k].price * 1.6)}
		elif ty == "clean":
			c = {"ty": ty, "n": 2 + t, "txt": "Break %d rocks at 80%%+ break quality" % (2 + t), "cr": 120 + 60 * t}
		else:
			var n = 1 + t / 2
			c = {"ty": ty, "n": n, "txt": "Break %d Voidglass-class rock%s" % [n, "s" if n > 1 else ""], "cr": 250 + 100 * t}
	elif g == "fw":
		var ty: String = ["ingot", "slow", "refine"].pick_random()
		if ty == "ingot":
			var opts = ["fi"]
			if t >= 1: opts.append("ci")
			if t >= 2: opts.append_array(["vi", "li", "ti"])
			var k: String = opts.pick_random()
			var n: int = {"fi": 10 + 5 * t, "ci": 6 + 3 * t, "vi": 3 + t, "li": 3 + t, "ti": 3 + t}[k]
			c = {"ty": ty, "k": k, "n": n, "txt": "Deliver %d %s to Emberdeep Smelter" % [n, D.MAT[k].n], "cr": roundi(n * D.MAT[k].price * 1.5)}
		elif ty == "slow":
			c = {"ty": ty, "n": 15 + 5 * t, "txt": "Start an Ancestral slow-fire of %d+ units" % (15 + 5 * t), "cr": 150 + 60 * t}
		else:
			c = {"ty": ty, "n": 30 + 15 * t, "txt": "Refine %d units at Guild standard or slower" % (30 + 15 * t), "cr": 180 + 70 * t}
	else:
		var ty: String = ["scan", "full", "fringe", "salvage", "rime"].pick_random()
		if ty == "rime":
			var n = 10 + 4 * t
			c = {"ty": "deliver", "k": "ri", "n": n, "txt": "Deliver %d Rimefrost to Hearthvein Hold before it boils off" % n, "cr": roundi(n * D.ORE.ri.price * 2.0)}
		elif ty == "scan":
			c = {"ty": ty, "n": 5 + 3 * t, "txt": "Scan %d rocks or wrecks" % (5 + 3 * t), "cr": 100 + 50 * t}
		elif ty == "full":
			var h = mini(95, 60 + 8 * t)
			c = {"ty": ty, "n": 1, "h": h, "txt": "Bring a full hold home without dropping below %d%% hull" % h, "cr": 200 + 80 * t}
		elif ty == "fringe":
			c = {"ty": ty, "n": 2 + t, "txt": "Break %d rocks more than 1500 m from the Hold" % (2 + t), "cr": 150 + 70 * t}
		else:
			c = {"ty": ty, "n": 2 + t, "txt": "Recover %d salvaged components from wrecks" % (2 + t), "cr": 220 + 90 * t}
	c["g"] = g
	c["prog"] = 0
	c["rep"] = 8 + 2 * t + (3 if c.cr > 300 else 0)
	c["id"] = str(randi())
	return c

func complete_c(c: Dictionary) -> String:
	var gd: Dictionary = D.GUILDS[c.g]
	var t0 = tier_of(c.g)
	S.d.credits += int(c.cr)
	S.d.rep[c.g] += int(c.rep)
	S.d.done += 1
	S.d.active.erase(c)
	var t1 = tier_of(c.g)
	var m = "Contract complete for the %s: +%d cr, +%d standing." % [gd.n, c.cr, c.rep]
	fx.contract_done(gd.col)
	A.play("contract")
	if t1 > t0:
		var un = []
		for src in [D.LIV, D.TRL]:
			for id in src:
				var o: Dictionary = src[id]
				if o.get("g", "") == c.g and o.get("t", -1) == t1:
					un.append(o.n)
		for x in D.SPECS:
			if x.g == c.g and x.t == t1:
				un.append(x.n)
		m += " You are now %s with the %s.%s" % [D.TNAME[t1], gd.n, (" Unlocked: %s." % ", ".join(un)) if un.size() > 0 else ""]
	return m

func ev(type: String, dd: Dictionary = {}) -> String:
	var msgs = []
	for c in S.d.active.duplicate():
		match type:
			"break":
				if c.ty == "clean" and dd.q >= 0.8: c.prog += 1
				if c.ty == "volatile" and dd.r.t == "vg": c.prog += 1
				if c.ty == "fringe" and dd.dist > 1500: c.prog += 1
			"scan":
				if c.ty == "scan": c.prog += 1
			"comp":
				if c.ty == "salvage": c.prog += 1
			"dockHold":
				if c.ty == "deliver":
					var q = mini(cargo[c.k], int(c.n - c.prog))
					cargo[c.k] -= q
					c.prog += q
				if c.ty == "full" and cargo_used() >= S.cap() * 0.95 and min_h * 100 >= c.h:
					c.prog = 1
			"dockSmelt":
				if c.ty == "ingot":
					var q = mini(cargo[c.k], int(c.n - c.prog))
					cargo[c.k] -= q
					c.prog += q
			"smelt":
				if c.ty == "slow" and dd.m == "anc" and dd.units >= c.n: c.prog = c.n
				if c.ty == "refine" and dd.m != "quick": c.prog = mini(int(c.n), int(c.prog + dd.units))
		if c.prog >= c.n:
			msgs.append(complete_c(c))
	if msgs.size() > 0:
		S.persist()
		if not docked:
			core(" ".join(msgs))
	return " ".join(msgs)

# ------------------------------------------------------------------ input
func pwr_rect() -> Rect2:
	return Rect2(W - 50, 110, 36, H - 230)

## The bottom few percent of the bar count as zero: zero power is what starts a scan, and a thumb lifted a
## few pixels above the bottom (which the readout shows as 0%) would otherwise fire the laser instead.
const PWR_SNAP := 0.04

func set_power(y: float) -> void:
	var r = pwr_rect()
	P = clampf((r.end.y - y) / r.size.y, 0.0, 1.0)
	if P < PWR_SNAP:
		P = 0.0

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey:
		keys[e.keycode] = e.pressed
		if e.pressed and not e.echo:
			if e.keycode == KEY_Q: P = 0.0 if P - 0.1 < PWR_SNAP else P - 0.1
			if e.keycode == KEY_E: P = minf(1.0, P + 0.1)
		return
	if docked:
		return
	if e is InputEventScreenTouch:
		if e.pressed:
			_press(e.index, e.position)
		else:
			if e.index == pwr_id:
				pwr_id = -1
			if stick != null and stick.id == e.index:
				stick = null
			if tap_pend != null and tap_pend.id == e.index:
				var tp = tap_pend
				tap_pend = null
				if e.position.distance_to(tp.pos) < TAP_SLOP and t_now - tp.t < TAP_TIME:
					_tap_lock(tp)
	elif e is InputEventScreenDrag:
		if tap_pend != null and tap_pend.id == e.index and e.position.distance_to(tap_pend.pos) >= TAP_SLOP:
			tap_pend = null
		if e.index == pwr_id:
			set_power(e.position.y)
		elif stick != null and stick.id == e.index:
			var v: Vector2 = e.position - stick.o
			if v.length() > 55:
				v = v.normalized() * 55
			stick.v = v

## A touch that lands on a rock or wreck: it locks on when the finger lifts without having moved, so
## "drag anywhere to fly" still works when the drag starts on top of a rock.
const TAP_SLOP := 16.0
const TAP_TIME := 0.45
var tap_pend = null

func _tap_lock(tp: Dictionary) -> void:
	var w = tp.w
	if w != null:
		if not wrecks.has(w):
			return
		locked_w = null if locked_w == w else w
		locked = null
		if locked_w != null:
			core("%s locked. %s" % [w.name, "Scrape it plate by plate." if w.scanned else "Cut power to zero to scan for components and fuel cells."])
		return
	var hit = tp.r
	if hit == null or not rocks.has(hit):
		return
	locked_w = null
	locked = null if locked == hit else hit
	if locked != null:
		if not hit.scanned:
			core("Unscanned rock locked. Cut laser power to zero to scan it, or mine it blind.")
		elif hit.t == "vg":
			core("Voidglass-class rock locked. Narrow band, unstable pockets, and an overcharge will detonate it.")
		else:
			core("Rock locked. %d units: %s." % [hit["yield"], comp_txt(hit)])

func _press(idx: int, pos: Vector2) -> void:
	if tut >= 0 and tut_skip_rect.has_point(pos):
		skip_tutorial()
		return
	if tow != null:
		finish_tow()
		return
	var pr = pwr_rect()
	if pos.x >= pr.position.x - 16 and pos.y > pr.position.y - 30 and pos.y < pr.end.y + 30:
		pwr_id = idx
		set_power(pos.y)
		return
	var wp: Vector2 = drawer.get_canvas_transform().affine_inverse() * pos
	var hit = null
	var hd = 1e9
	for r in rocks:
		var d: float = r.pos.distance_to(wp)
		if d < r.r + 18 and d < hd:
			hd = d
			hit = r
	var hit_w = null
	if hit == null:
		for w in wrecks:
			var lp = w_local(w, wp)
			for p in w.plates:
				if p.hp > 0 and absf(p.lp.x - lp.x) < D.CELL and absf(p.lp.y - lp.y) < D.CELL:
					hit_w = w
					break
			if hit_w != null:
				break
	# A touch on a rock or wreck is a tap (lock on) only if it lifts without moving; if it drags, it flies.
	if hit != null or hit_w != null:
		tap_pend = {"id": idx, "pos": pos, "t": t_now, "r": hit, "w": hit_w}
	if stick == null:
		stick = {"id": idx, "o": pos, "v": Vector2.ZERO}
