extends Node
## Visual check of the world art: the Hold, the Smelter, the drill at stage 6, a field of rocks and a wreck.
## Writes /tmp/hv_w_<name>.png.
var m
var t := 0.0
var step := 0
var shots = ["hold", "smelter", "drill", "field"]
func _ready() -> void:
	S.PATH = "user://shot_world.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(S.PATH))
	S.load_save()
	S.d["tut_done"] = true
	S.d.intro = true
	S.d.drill = 6
	seed(7)
	m = load("res://scenes/main.tscn").instantiate()
	add_child(m)
func _process(dt: float) -> void:
	t += dt
	if t < 0.4:
		return
	if m.docked:
		m.title.visible = false
		m.launch()
		t = 0.0
		return
	var name: String = shots[step]
	var p := Vector2.ZERO
	match name:
		"hold": p = D.STA[0].pos + Vector2(150, 60)
		"smelter": p = D.STA[1].pos + Vector2(150, 60)
		"drill": p = D.DRILL_POS + Vector2(140, 60)
		"field":
			if t < 0.1 + dt:
				m.rocks.clear()
				var c = Vector2(900, -600)
				var ks = ["fe", "co", "vg", "lu", "th", "ri"]
				for i in ks.size():
					var r = m.make_rock(ks[i], c + Vector2((i % 3) * 110 - 110, (i / 3) * 120 - 60), {"fe": 0.5, ks[i]: 0.3}, 0.2, 12)
					r.scanned = i % 2 == 0
					m.rocks.append(r)
				if m.wrecks.size() > 0:
					m.wrecks[0].pos = c + Vector2(120, 200)
			p = Vector2(900, -600) + Vector2(160, 40)
	m.ship.pos = p
	if name == "field" and m.wrecks.size() > 0:
		m.wrecks[0].pos = m.ship.pos + Vector2(40, 190)
	m.ship.vel = Vector2.ZERO
	m.ship.a = -PI / 2
	if t > 1.0:
		get_viewport().get_texture().get_image().save_png("/tmp/hv_w_%s.png" % name)
		print("saved ", name)
		step += 1
		t = 0.0
		if step >= shots.size():
			get_tree().quit()
