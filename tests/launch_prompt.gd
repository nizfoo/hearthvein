extends Node
## Regression: launching or undocking starts the ship beside a port, moving away. No docking hint ("Too fast…")
## may show then. Coming back in slowly toward a port must still show one.
var m
var t := 0.0
var step := 0
var fails := 0
func _ready() -> void:
	S.PATH = "user://launch_prompt.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(S.PATH))
	S.load_save()
	S.d["tut_done"] = true
	S.d.runs = 3
	m = load("res://scenes/main.tscn").instantiate()
	add_child(m)
func _check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok: fails += 1
func _process(dt: float) -> void:
	t += dt
	match step:
		0:
			if t > 0.3:
				m.title.visible = false
				m.launch()
				step = 1
				t = 0.0
		1:
			if m.hud.dock_prompt() != "":
				_check(false, "no docking hint while leaving the Hold (got '%s' at %.2f s)" % [m.hud.dock_prompt(), t])
				step = 2
				t = 0.0
			elif t > 4.0:
				_check(true, "no docking hint while leaving the Hold")
				step = 2
				t = 0.0
		2:
			# come straight back in, slowly, down port 0's lane
			var axis = Vector2.from_angle(m.port_ang(0))
			m.ship.pos = m.port_pos(D.STA[0], 0) + axis * 120
			m.ship.vel = -axis * 30
			m.ship.a = axis.angle() + PI
			if t > 0.2:
				_check(m.hud.dock_prompt() != "", "a docking hint shows while coming in (got '%s')" % m.hud.dock_prompt())
				step = 3
		3:
			print("LAUNCH PROMPT TEST %s" % ("PASSED" if fails == 0 else "FAILED"))
			get_tree().quit(fails)
			set_process(false)
