extends Node
## A player whose tutorial is still marked pending can replay it from the Hold menu, and it starts at once.
var m
var t := 0.0
func _ready() -> void:
	S.PATH = "user://replay.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(S.PATH))
	S.load_save()
	S.d.runs = 3
	S.d["tut_done"] = false
	m = load("res://scenes/main.tscn").instantiate()
	add_child(m)
func _process(dt: float) -> void:
	t += dt
	if t > 0.4 and t < 0.5:
		m.title.visible = false
		m.ui.open_station()
		m.ui._open_settings()
	if t > 1.0:
		var found = null
		for b in m.ui.settings.find_children("*", "Button", true, false):
			if b.text == "Replay the tutorial":
				found = b
		print("replay button enabled: ", found != null and not found.disabled)
		found.pressed.emit()
		await get_tree().process_frame
		print("after press: docked %s, tutorial step %d, menu open %s" % [m.docked, m.tut, m.ui.visible])
		get_tree().quit(0 if (not m.docked and m.tut == 0) else 1)
		set_process(false)
