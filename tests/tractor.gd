extends Node
## Tractor beam: drifts in on its own, catches a fast off-centre approach, and lets go when you push away.
var m
var t := 0.0
var ci := -1
var cases = [
	{"n": "idle right after launch", "idle": true},
	{"n": "slow drift in the lane", "along": 150.0, "lat": 15.0, "vin": 10.0, "push": false},
	{"n": "fast, off-centre", "along": 170.0, "lat": 40.0, "vin": 75.0, "push": false},
	{"n": "pushing away", "along": 120.0, "lat": 0.0, "vin": 5.0, "push": true},
]
var shot := false
func _ready() -> void:
	S.PATH = "user://tractor.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(S.PATH))
	S.load_save()
	S.d["tut_done"] = true
	m = load("res://scenes/main.tscn").instantiate()
	add_child(m)
func _start() -> void:
	ci += 1
	if ci >= cases.size():
		print("TRACTOR DONE")
		get_tree().quit()
		return
	m.title.visible = false
	if not m.docked:
		m.docked = true
	m.launch()
	t = 0.0
	var c = cases[ci]
	if c.get("idle", false):
		m.stick = null
		return
	var pa = m.port_ang(1)
	var ax = Vector2.from_angle(pa)
	m.beam_grace = 0.0
	m.ship.pos = m.port_pos(D.STA[0], 1) + ax * c.along + ax.orthogonal() * c.lat
	m.ship.vel = -ax * c.vin
	m.ship.a = pa + PI
	m.stick = {"o": Vector2(200, 600), "v": ax * 50} if c.push else null
func _process(dt: float) -> void:
	t += dt
	if ci == -1:
		if t > 0.3: _start()
		return
	var c = cases[ci]
	if c.get("idle", false):
		if m.docked:
			print("FAIL: idle ship was pulled back in after %.1f s" % t)
			_start()
		elif t > 12.0:
			print("%-24s stayed undocked for 12 s (good)" % c.n)
			_start()
		return
	if c.push:
		m.stick = {"o": Vector2(200, 600), "v": Vector2.from_angle(m.port_ang(1)) * 50}
	if ci == 0 and t > 1.5 and not shot and DisplayServer.get_name() != "headless":
		shot = true
		get_viewport().get_texture().get_image().save_png("/tmp/tractor.png")
	if m.docked:
		print("%-24s docked after %.1f s" % [c.n, t])
		_start()
	elif t > 10.0:
		print("%-24s not docked after 10 s (beam %s)" % [c.n, m.beam != null])
		_start()
