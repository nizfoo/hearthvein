extends Node
## Plays the first-run tutorial start to finish and checks every step advances.
var m
var t := 0.0
var seen := []
func _ready() -> void:
	S.PATH = "user://tut_save.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(S.PATH))
	S.load_save()
	m = load("res://scenes/main.tscn").instantiate()
	add_child(m)
func _process(dt: float) -> void:
	t += dt
	if t < 0.3:
		return
	if m.docked and seen.is_empty():
		m.launch()
		print("tutorial active: ", m.tut == 0)
		if m.tut != 0:
			get_tree().quit(1)
		return
	if not seen.has(m.tut):
		seen.append(m.tut)
		print("step ", m.tut)
		if m.tut == 2 or m.tut == 3:
			get_viewport().get_texture().get_image().save_png("/tmp/tut_%d.png" % m.tut)
	var r = m.tut_rock
	match m.tut:
		0, 1, 2, 3, 4:
			if m.rocks.has(r):
				m.ship.pos = r.pos + Vector2(0, r.r + 80)
				m.ship.vel = Vector2.ZERO
				if m.tut >= 1: m.locked = r
				m.P = 0.0 if m.tut <= 2 else (0.3 if r.S > 50 else 0.6)
		5:
			if not m.chunks.is_empty():
				m.ship.pos = m.chunks[0].pos
		6:
			var a = m.port_ang(0)
			m.ship.pos = m.port_pos(D.STA[0], 0)
			m.ship.vel = Vector2.ZERO
			m.ship.a = a + PI
		-1:
			print("tutorial finished, saved done: ", S.d.get("tut_done", false), " docked: ", m.docked)
			print("log: ", m.run_log.substr(0, 60))
			get_tree().quit()
	if t > 90:
		print("FAIL timeout at step ", m.tut)
		get_tree().quit(1)
