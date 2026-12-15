extends Node
## Regression: a save written to disk and read back (numbers come back as floats from JSON) must launch fully,
## with biome hazards and the tutorial set up. The web build hits this on every reload.
var m
var t := 0.0
var fails := 0
func _ready() -> void:
	S.PATH = "user://reload_test.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(S.PATH))
	S.load_save()
	S.d.runs = 5
	S.d.drill = 6
	S.d["tut_done"] = true
	S.d.biome = "maw"
	S.persist()
	S.load_save()
	print("runs type after reload: ", type_string(typeof(S.d.runs)))
	m = load("res://scenes/main.tscn").instantiate()
	add_child(m)
func _check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok: fails += 1
func _process(dt: float) -> void:
	t += dt
	if t < 0.3: return
	m.title.visible = false
	m.launch()
	_check(m.well != null, "Voidmaw launch after reload sets up the gravity well")
	m.docked = true
	S.d["tut_done"] = false
	S.persist()
	S.load_save()
	m.launch()
	_check(m.tut == 0, "relaunch with the tutorial pending starts it")
	print("RELOAD TEST %s" % ("PASSED" if fails == 0 else "FAILED"))
	get_tree().quit(fails)
	set_process(false)
