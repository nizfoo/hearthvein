extends Node
## Title screen: fresh save (Begin) or returning (Continue). Arg: returning=1
var m
var t := 0.0
var returning := false
func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a == "returning=1": returning = true
	S.PATH = "user://shot_title.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(S.PATH))
	S.load_save()
	if returning:
		S.d.runs = 5
		S.d["tut_done"] = true
	m = load("res://scenes/main.tscn").instantiate()
	add_child(m)
func _process(dt: float) -> void:
	t += dt
	if t > 2.0:
		get_viewport().get_texture().get_image().save_png("/tmp/title_%s.png" % ("ret" if returning else "new"))
		get_tree().quit()
