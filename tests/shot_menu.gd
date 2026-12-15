extends Node
## Hold menu screenshots: main view, biome picker open, settings open.
var m
var t := 0.0
var step := 0
func _ready() -> void:
	S.PATH = "user://shot_menu.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(S.PATH))
	S.load_save()
	S.d["tut_done"] = true
	S.d.runs = 4
	S.d.drill = 2
	S.d.credits = 1840
	m = load("res://scenes/main.tscn").instantiate()
	add_child(m)
func _process(dt: float) -> void:
	t += dt
	if t > 0.5 and step == 0:
		step = 1
		m.title.visible = false
		m.ui.open_station()
	elif t > 1.2 and step == 1:
		step = 2
		get_viewport().get_texture().get_image().save_png("/tmp/menu_a.png")
		m.ui.dest_open = true
		m.ui.render()
	elif t > 1.8 and step == 2:
		step = 3
		get_viewport().get_texture().get_image().save_png("/tmp/menu_b.png")
		m.ui._open_settings()
	elif t > 2.5 and step == 3:
		get_viewport().get_texture().get_image().save_png("/tmp/menu_c.png")
		get_tree().quit()
