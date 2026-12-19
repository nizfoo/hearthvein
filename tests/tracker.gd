extends Node
## Resource tracker: needs maths, raw-ore markers, ready alert, auto-drop after install, screenshots.
var m
var t := 0.0
var step := 0
var fails := 0
func _ready() -> void:
	S.PATH = "user://tracker.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(S.PATH))
	S.load_save()
	S.d["tut_done"] = true
	S.d.runs = 4
	S.d.credits = 500
	S.d.up.laser = 1
	S.d.stores.fi = 6
	S.d.stores.co = 3
	S.d.jobs = [{"m": "std", "in": {}, "out": {"fi": 2}, "start": S.now(), "dur": 600.0}]
	m = load("res://scenes/main.tscn").instantiate()
	add_child(m)
func _buttons(n: Node) -> Array:
	var out = []
	for c in n.get_children():
		if c.is_queued_for_deletion():
			continue
		if c is Button:
			out.append(c)
		out.append_array(_buttons(c))
	return out
func _check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok: fails += 1
func _shot(n: String) -> void:
	if DisplayServer.get_name() != "headless":
		get_viewport().get_texture().get_image().save_png("/tmp/track_%s.png" % n)
func _process(dt: float) -> void:
	t += dt
	if t > 0.4 and step == 0:
		step = 1
		m.title.visible = false
		print(m.toggle_track("up:laser"))
		print(m.toggle_track("drill"))
		var gls = m.track_goals()
		_check(gls.size() == 2, "two goals tracked")
		var laser = gls[0]
		var fi_line = laser.lines.filter(func(l): return l.k == "fi")[0]
		_check(fi_line.have == 6 and fi_line.smelt == 2 and fi_line.need == 10, "Ferrite ingots: 6 spendable + 2 smelting, of 10 (got %d +%d / %d)" % [fi_line.have, fi_line.smelt, fi_line.need])
		m.ui.open_station()
		m.ui.tab = "ship"
		m.ui.render()
		var btns = _buttons(m.ui).filter(func(b): return b.text == "Install level 2")
		_check(btns.size() == 2, "laser's Install button shows on its tracking card and in the upgrade list (%d)" % btns.size())
		_check(btns.size() > 0 and btns[0].disabled, "tracking card's Install button is off while the laser goal is short")
	elif t > 1.0 and step == 1:
		step = 2
		_shot("ship")
		m.ui.close_station()
		m.launch()
	elif t > 1.6 and step == 2:
		step = 3
		m._track_tick(1.0)
		_check(m.track_raw.has("fe") and m.track_raw.has("co"), "raw Ferrite and Corundite are marked as wanted (%s)" % [m.track_raw.keys()])
		for r in m.rocks:
			if r.units.get("co", 0) > 0 or r.units.get("fe", 0) > 0:
				r.scanned = true
		_shot("flight")
		m.cargo.fi = 4
		m.cargo.co = 5
		m._track_tick(1.0)
		_check(m.track_ready.has("up:laser"), "laser goal announced as ready once the hold covers it")
		m.docked = true
		S.d.stores.fi += 4
		S.d.stores.co += 5
		m.cargo.fi = 0
		m.cargo.co = 0
		m.ui._buy("laser")
		_check(S.up("laser") == 2 and m.track_goals()[0].name == "Mining laser · level 3", "after installing level 2, the laser goal moves on to level 3")
		print("goals now: ", m.track_goals().map(func(x): return x.name))
		print("TRACKER TEST %s" % ("PASSED" if fails == 0 else "FAILED"))
		get_tree().quit(fails)
