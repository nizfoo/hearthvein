extends Node
## Regression: a thumb resting a few pixels above the bottom of the power bar reads "0%" and must really be zero,
## so the scan runs instead of a trickle of laser.
var m
var t := 0.0
var fails := 0
func _ready() -> void:
	S.PATH = "user://power_zero.json"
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
	if t < 0.3:
		return
	m.title.visible = false
	m.launch()
	var r: Rect2 = m.pwr_rect()
	m.set_power(r.end.y - 3.0)
	_check(m.P == 0.0, "3 px above the bottom of the bar is zero power (P=%s)" % m.P)
	m.set_power(r.end.y - r.size.y * 0.5)
	_check(absf(m.P - 0.5) < 0.01, "the middle of the bar is half power (P=%s)" % m.P)
	m.set_power(r.end.y + 20.0)
	_check(m.P == 0.0, "below the bar is zero power")
	print("POWER ZERO TEST %s" % ("PASSED" if fails == 0 else "FAILED"))
	get_tree().quit(fails)
	set_process(false)
