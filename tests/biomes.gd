extends Node
## Visits every biome: counts what it generated, drives the ship into its hazard, screenshots it.
## Run with a display (xvfb) for screenshots: godot --path . res://tests/biomes.tscn --resolution 390x844
var m
var bi := -1
var t := 0.0
var hull0 := 0.0
var shots := true
func _ready() -> void:
	S.PATH = "user://biomes_test.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(S.PATH))
	S.load_save()
	S.d["tut_done"] = true
	S.d.drill = 6
	S.d.up.hull = 3
	seed(77)
	m = load("res://scenes/main.tscn").instantiate()
	add_child(m)
	shots = DisplayServer.get_name() != "headless"
func _next() -> void:
	bi += 1
	if bi >= D.BIOME_ORDER.size():
		print("BIOMES DONE")
		get_tree().quit()
		return
	S.d.biome = D.BIOME_ORDER[bi]
	S.d.hull = S.max_hull()
	if not m.docked:
		m.docked = true
	m.launch()
	t = 0.0
	var counts = {}
	for r in m.rocks:
		counts[r.t] = counts.get(r.t, 0) + 1
	var relics = m.wrecks.filter(func(w): return w.get("relic", false)).size()
	print("%-7s hz=%-6s rocks %s  wrecks %d (relic %d)  well %s  pylons %d" % [m.biome, m.hz, counts, m.wrecks.size(), relics, m.well != null, m.pylons.size()])
	hull0 = m.hull
func _process(dt: float) -> void:
	if bi == -1:
		if t > 0.3: _next()
		t += dt
		return
	t += dt
	# put the ship somewhere interesting for this biome
	match m.hz:
		"well":
			if t < 0.1: m.ship.pos = m.well.pos + Vector2(380, 0)
			m.stick = null
		"warden":
			if t < 0.1 and m.pylons.size() > 0:
				var py = m.pylons[0]
				m.ship.pos = py.pos + Vector2.from_angle(py.a + 0.4) * 150
			m.ship.vel = Vector2.ZERO
		"wave":
			m.wave_t = minf(m.wave_t, 1.0) if t < 1.5 else m.wave_t
			m.ship.vel = Vector2.ZERO
		_:
			m.ship.vel = Vector2.ZERO
			if t < 0.1:
				var best = null
				for r in m.rocks:
					if r.t == D.BIOMES[m.biome].flav.keys()[0] if D.BIOMES[m.biome].flav.size() > 0 else true:
						best = r
						break
				if best != null:
					m.ship.pos = best.pos + Vector2(0, 160)
					best.scanned = true
	if t > 5.0:
		var extra = ""
		match m.hz:
			"well": extra = "ship moved %d toward well (from 380 to %d)" % [380 - m.ship.pos.distance_to(m.well.pos), m.ship.pos.distance_to(m.well.pos)]
			"warden": extra = "hull %d -> %d" % [hull0, m.hull]
			"wave": extra = "waves %d, max radius %d" % [m.waves.size(), m.waves[0].r if m.waves.size() > 0 else 0]
		print("   after 5 s: ", extra)
		if shots:
			get_viewport().get_texture().get_image().save_png("/tmp/biome_%s.png" % m.biome)
		_next()
