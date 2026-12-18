extends Node
## Visual check of the transmission card: three queued messages, portraits, one scroll. Writes /tmp/hv_tx.png.
var m
var t := 0.0
func _ready() -> void:
	S.PATH = "user://shot_tx.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(S.PATH))
	S.load_save()
	S.d["tut_done"] = true
	m = load("res://scenes/main.tscn").instantiate()
	add_child(m)
func _process(dt: float) -> void:
	t += dt
	if t > 0.5 and t - dt <= 0.5:
		m.title.visible = false
		S.d.inbox = ["intro", "intro_brann", "act1_oskar", "act2", "act5_choir"]
		m.ui.open_station()
	if t > 1.5:
		get_viewport().get_texture().get_image().save_png("/tmp/hv_tx.png")
		print("saved tx")
		get_tree().quit()
