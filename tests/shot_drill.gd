extends Node
## Screenshot of the Hold menu on the Drill tab, mid-stage, with two biomes open.
var m
var t := 0.0
var done := false
func _ready() -> void:
	S.PATH = "user://shot_drill.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(S.PATH))
	S.load_save()
	S.d["tut_done"] = true
	S.d.drill = 1
	S.d.drill_paid = {"cr": 1200, "fi": 12}
	S.d.credits = 900
	S.d.stores.fi = 9
	S.d.stores.ri = 14
	S.d.biome = "rime"
	m = load("res://scenes/main.tscn").instantiate()
	add_child(m)
func _process(dt: float) -> void:
	t += dt
	if t > 0.5 and t < 0.6:
		m.ui.tab = "drill"
		m.ui.render()
	if t > 1.2 and not done:
		done = true
		get_viewport().get_texture().get_image().save_png("/tmp/drill_ui.png")
		m.ui._contribute()
	if t > 1.4:
		print("after contribute: drill ", S.d.drill, " paid ", S.d.drill_paid, " log: ", m.run_log)
		get_tree().quit()
