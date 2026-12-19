extends Node
## Regression: the web build reloads often. Ingots collected into the hold at Emberdeep, or ore loaded at the Hold
## for the smelter, must still be in the hold after a reload, at the same station.
var m
var t := 0.0
var step := 0
var fails := 0
func _ready() -> void:
	S.PATH = "user://reload_cargo.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(S.PATH))
	S.load_save()
	S.d["tut_done"] = true
	S.d.runs = 4
	S.persist()
	m = load("res://scenes/main.tscn").instantiate()
	add_child(m)
func _check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok: fails += 1
func _reload() -> void:
	m.queue_free()
	S.load_save()
	m = load("res://scenes/main.tscn").instantiate()
	add_child(m)
func _process(dt: float) -> void:
	t += dt
	match step:
		0:
			if t > 0.3:
				m.title.visible = false
				m.launch()
				m.cargo.fi = 7
				m.cargo.ci = 3
				m.dock(D.STA[1])
				_check(m.at_smelter and m.ui.visible, "docked at Emberdeep with ingots in the hold")
				_reload()
				step = 1
				t = 0.0
		1:
			if t > 0.3:
				_check(m.cargo.fi == 7 and m.cargo.ci == 3, "ingots still in the hold after a reload (fi=%s ci=%s)" % [m.cargo.fi, m.cargo.ci])
				_check(m.at_smelter, "still at Emberdeep after a reload")
				m.title_done(false)
				_check(m.ui.visible and m.ui.go_btn.text == "Undock", "Continue opens the Emberdeep menu (button: '%s')" % m.ui.go_btn.text)
				m.undock()
				m.dock(D.STA[0])
				_check(m.cargo_used() == 0 and S.d.stores.fi >= 7, "unloading at the Hold moves them to stores")
				S.d.stores.fe = 20
				m.ui._load("fe")
				_reload()
				step = 2
				t = 0.0
		2:
			if t > 0.3:
				_check(m.cargo.fe == 20 and not m.at_smelter, "ore loaded for the smelter is still aboard at the Hold after a reload (fe=%s)" % m.cargo.fe)
				print("RELOAD CARGO TEST %s" % ("PASSED" if fails == 0 else "FAILED"))
				get_tree().quit(fails)
				set_process(false)
