extends Node
## Returning player taps "Learn to fly again" on the title: the guided flight must start.
var m
var t := 0.0
var pressed := false
func _ready() -> void:
	S.PATH = "user://title_tut.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(S.PATH))
	S.load_save()
	S.d.runs = 6
	S.d["tut_done"] = true
	m = load("res://scenes/main.tscn").instantiate()
	add_child(m)
func _process(dt: float) -> void:
	t += dt
	if t > 0.5 and not pressed:
		pressed = true
		for b in m.title.btns.get_children():
			print("title button: ", b.text)
			if b.text == "Learn to fly again":
				b.pressed.emit()
	if t > 2.0:
		print("docked %s  tut step %d  tut_done %s  title visible %s  hud visible %s" % [m.docked, m.tut, S.d.tut_done, m.title.visible, m.hud.visible])
		get_tree().quit()
