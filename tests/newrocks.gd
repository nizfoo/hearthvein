extends Node
## Exercises the newer rock classes with simple bots and prints time, quality and value per rock.
## Run: godot --headless --path . res://tests/newrocks.tscn --fixed-fps 60

var m
var cases := []
var ci := -1
var r = null
var t := 0.0
var log := []
var lat_p := 0.0
var react := 0.0

func _ready() -> void:
	S.PATH = "user://newrocks_save.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(S.PATH))
	S.load_save()
	S.d["tut_done"] = true
	seed(42)
	m = load("res://scenes/main.tscn").instantiate()
	add_child(m)
	# class, bot: "track" follows the live band with a 0.35 s reaction lag, "fixed" holds power for the band's resting middle,
	# "hot" holds power 25% over the band. 3 rocks each.
	for c in [["fe", "track"], ["co", "track"], ["lu", "track"], ["lu", "hot"], ["th", "track"], ["th", "fixed"], ["ri", "track"]]:
		for i in 3:
			cases.append(c)

func _next() -> void:
	ci += 1
	if ci >= cases.size():
		_ice()
		for l in log: print(l)
		get_tree().quit()
		return
	var k: String = cases[ci][0]
	m.rocks.clear()
	m.chunks.clear()
	m.hull = S.max_hull()
	var comp = {k: 0.75, "fe": 0.1} if k != "fe" else {"fe": 0.85}
	r = m.make_rock(k, m.ship.pos + Vector2(0, -(D.RT[k].r + D.RT[k].c + 30)), comp, 0.15, 12)
	r.r = D.RT[k].r
	r.scanned = true
	m.rocks.append(r)
	m.locked = r
	t = 0.0
	lat_p = 0.0

func _process(dt: float) -> void:
	if ci == -1:
		if m.docked:
			m.launch()
		_next()
		return
	t += dt
	var k: String = cases[ci][0]
	var bot: String = cases[ci][1]
	if not m.rocks.has(r):
		var y0 = 0
		for kk in D.OREK: y0 += r.units[kk]
		var val = 0
		for c in m.chunks:
			val += c.n * D.MAT[c.t].price
		log.append("%s/%-5s  %5.1fs  quality %3d%%  ore left %2d  value %4d cr  (%.1f cr/s)  hull %d" % [k, bot, t, roundi(_q() * 100), y0, val, val / t, roundi(m.hull)])
		_next()
		return
	if t > 120:
		log.append("%s/%s TIMEOUT prog %d" % [k, bot, roundi(r.prog)])
		m.rocks.erase(r)
		return
	# keep the ship at the sweet distance
	var T: Dictionary = D.RT[k]
	m.ship.pos = r.pos + (m.ship.pos - r.pos).normalized() * (r.r + T.c)
	m.ship.vel = Vector2.ZERO
	m.locked = r
	var b: Vector2 = m.band_r(r) if bot == "track" else m.band(T)
	var want_s: float = (b.x + b.y) / 2.0 + (b.y - b.x) * 0.15
	if bot == "hot":
		want_s = b.y * 1.25
	# equilibrium stress = 2 * P * k at the sweet spot
	var want_p = clampf(want_s / (2.0 * T.k), 0.0, 1.0)
	react -= dt
	if react <= 0:
		react = 0.35
		lat_p = want_p
	m.P = lat_p if t > 0.2 else 0.0

func _q() -> float:
	return r.qs / maxf(r.prog, 0.001)

func _ice() -> void:
	for lvl in [0, 1, 2, 3]:
		S.d.up.cryo = lvl
		m.cargo.ri = 20
		m.subl_t = 0.0
		var steps = 60 * 90
		for i in steps:
			m._sublimate(1.0 / 60.0)
		log.append("ice: cryo L%d, 20 Rimefrost after 90 s flight -> %d" % [lvl, m.cargo.ri])
		m.cargo.ri = 0
