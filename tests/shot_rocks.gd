extends Node
## Screenshot of the newer rock classes side by side, one being mined.
var m
var t := 0.0
var done := false
func _ready() -> void:
	S.PATH = "user://shot_rocks.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(S.PATH))
	S.load_save()
	S.d["tut_done"] = true
	S.d.up.tune = 1
	m = load("res://scenes/main.tscn").instantiate()
	add_child(m)
func _process(dt: float) -> void:
	t += dt
	if t < 0.3:
		return
	if m.docked:
		m.launch()
		m.rocks.clear()
		m.wrecks.clear()
		var c = m.ship.pos
		var defs = [["lu", Vector2(-110, -260), {"lu": 0.8}], ["th", Vector2(0, -150), {"th": 0.7, "fe": 0.1}], ["ri", Vector2(120, -330), {"ri": 0.9}], ["lu", Vector2(130, -90), {"lu": 0.6, "fe": 0.2}]]
		for d in defs:
			var r = m.make_rock(d[0], c + d[1], d[2], 0.15, 12)
			r.scanned = d[0] != "ri"
			m.rocks.append(r)
		m.locked = m.rocks[1]
		return
	var r = m.rocks[1]
	m.ship.vel = Vector2.ZERO
	m.ship.pos = r.pos + Vector2(0, r.r + 75)
	var b = m.band_r(r)
	m.P = clampf(((b.x + b.y) / 2) / (2.0 * D.RT.th.k), 0, 1)
	if t > 4.5 and not done:
		done = true
		get_viewport().get_texture().get_image().save_png("/tmp/rocks.png")
		get_tree().quit()
