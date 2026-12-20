extends Node
## Visual check of the biome backgrounds: flies a few seconds in each biome. Writes /tmp/hv_bg_<biome>.png.
var m
var t := 0.0
var i := 0
var ids = ["hearth", "rime", "thrum", "glass", "grave", "maw"]
func _ready() -> void:
	S.PATH = "user://shot_bg.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(S.PATH))
	S.load_save()
	S.d["tut_done"] = true
	S.d.intro = true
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
	if m.drawer.biome != ids[i]:
		m.drawer.set_biome(ids[i])
	m.ship.pos = Vector2(-600, -2600)
	m.ship.vel = Vector2.ZERO
	m.ship.a = -PI / 2
	if t > 0.8:
		get_viewport().get_texture().get_image().save_png("/tmp/hv_bg_%s.png" % ids[i])
		print("saved ", ids[i], " drawer biome ", m.drawer.biome, " plate ", m.drawer.biome_plate())
		i += 1
		t = 0.0
		if i >= ids.size():
			get_tree().quit()
