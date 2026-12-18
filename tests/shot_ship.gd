extends Node
## Visual check of the painted ship: flies it near a rock at upgrade levels 0..3 (firing on the last frame of each),
## then shows the Ship tab preview. Writes /tmp/hv_ship_L<n>.png and /tmp/hv_ship_tab.png.
var m
var t := 0.0
var lvl := 0
var phase := 0

func _ready() -> void:
	S.PATH = "user://shot_ship.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(S.PATH))
	S.load_save()
	S.d["tut_done"] = true
	S.d.intro = true
	seed(4)
	m = load("res://scenes/main.tscn").instantiate()
	add_child(m)

func _set_level(l: int) -> void:
	for k in S.d.up:
		S.d.up[k] = mini(l, 2 if k in ["thrust", "tune"] else 3)
	S.d.cos.liv = ["base", "base", "pr", "fw"][l]

func _process(dt: float) -> void:
	t += dt
	if t < 0.4:
		return
	if m.docked:
		m.title.visible = false
		m.launch()
		m.wrecks.clear()
		m.rocks.clear()
		var r = m.make_rock("co", Vector2(600, 300), {"fe": 0.4, "co": 0.4}, 0.2, 12)
		r.scanned = true
		m.rocks.append(r)
		_set_level(0)
		t = 0.0
		return
	if phase == 0:
		var r = m.rocks[0]
		m.ship.pos = r.pos + Vector2(-150, 60)
		m.ship.a = (r.pos - m.ship.pos).angle() - 0.4
		m.ship.vel = Vector2.from_angle(m.ship.a) * 90.0
		if t > 1.2:
			get_viewport().get_texture().get_image().save_png("/tmp/hv_ship_L%d.png" % lvl)
			print("saved level ", lvl)
			lvl += 1
			t = 0.0
			if lvl > 3:
				phase = 1
				m.ship.vel = Vector2.ZERO
				S.d["inbox"] = []
				m.dock(D.STA[0])
				S.d["inbox"] = []
			else:
				_set_level(lvl)
	elif phase == 1:
		if t > 0.3 and not m.ui.visible:
			S.d["inbox"] = []
			m.ui.open_station()
		if t > 0.8:
			S.d["inbox"] = []
			m.ui.tab = "ship"
			m.ui.render()
			phase = 2
			t = 0.0
	elif t > 0.8:
		get_viewport().get_texture().get_image().save_png("/tmp/hv_ship_tab.png")
		print("saved tab")
		get_tree().quit()
