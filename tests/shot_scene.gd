extends Node
## Beauty shots. Args after --: scene=hold|field|smelter  seed=N
var m
var t := 0.0
var scene := "field"
var sd := 3
var drill_lv := -1
func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv = a.split("=")
		if kv[0] == "scene": scene = kv[1]
		if kv[0] == "seed": sd = int(kv[1])
		if kv[0] == "drill": drill_lv = int(kv[1])
	S.PATH = "user://shot_scene.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(S.PATH))
	S.load_save()
	S.d["tut_done"] = true
	S.d.runs = sd
	if drill_lv >= 0: S.d.drill = drill_lv
	if scene == "well": S.d.drill = 6; S.d.biome = "maw"
	if scene == "pylon": S.d.drill = 6; S.d.biome = "grave"
	seed(sd)
	m = load("res://scenes/main.tscn").instantiate()
	add_child(m)
func _process(dt: float) -> void:
	t += dt
	if t < 0.3:
		return
	if m.docked:
		m.launch()
		m.wrecks.clear()
		if scene == "field":
			m.rocks.clear()
			var c = Vector2(700, 300)
			var ks = ["fe", "co", "fe", "vg", "co", "fe", "co"]
			for i in ks.size():
				var k = ks[i]
				var comp = {"fe": 0.6, "co": 0.25} if k != "vg" else {"fe": 0.3, "co": 0.2, "vg": 0.3}
				var r = m.make_rock(k, c + Vector2.from_angle(i * 0.9) * (90 + 60 * (i % 3)), comp, 0.2, 12)
				r.scanned = i % 2 == 0
				m.rocks.append(r)
			m.ship.pos = c + Vector2(0, 230)
			m.locked = m.rocks[0]
		elif scene == "drill":
			m.ship.pos = D.DRILL_POS + Vector2(60, 200)
		elif scene == "well":
			m.ship.pos = m.well.pos + Vector2(0, 260)
		elif scene == "pylon":
			m.ship.pos = m.pylons[0].pos + Vector2(0, 220)
		elif scene == "smelter":
			m.ship.pos = D.STA[1].pos + Vector2(0, 250)
		else:
			m.ship.pos = Vector2(0, 190)
		m.ship.vel = Vector2(0, -10)
		m.ship.a = -PI / 2
		return
	m.ship.vel = Vector2(0, -10)
	if scene in ["well", "pylon", "drill"]:
		m.ship.vel = Vector2.ZERO
		m.ship.pos = (m.well.pos + Vector2(120, 40)) if scene == "well" else ((m.pylons[0].pos + Vector2(110, 40)) if scene == "pylon" else D.DRILL_POS + Vector2(60, 200))
	if scene == "field" and m.rocks.size() > 0:
		m.P = 0.45
	if t > 3.0:
		get_viewport().get_texture().get_image().save_png("/tmp/scene_%s%s.png" % [scene, str(drill_lv) if drill_lv >= 0 else ""])
		get_tree().quit()
