extends Node
## Same as title_tut, but with a real touch down/up on the button, the way a phone delivers it.
var m
var t := 0.0
var step := 0
var bpos := Vector2.ZERO
func _ready() -> void:
	S.PATH = "user://title_touch.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(S.PATH))
	S.load_save()
	S.d.runs = 6
	S.d["tut_done"] = true
	m = load("res://scenes/main.tscn").instantiate()
	add_child(m)
func _touch(p: Vector2, down: bool) -> void:
	var e = InputEventScreenTouch.new()
	e.index = 0
	e.position = p
	e.pressed = down
	Input.parse_input_event(e)
func _process(dt: float) -> void:
	t += dt
	if t > 0.5 and step == 0:
		step = 1
		for b in m.title.btns.get_children():
			if b.text == "Learn to fly again":
				bpos = b.get_global_rect().get_center()
		print("button at ", bpos)
		_touch(bpos, true)
	elif t > 0.6 and step == 1:
		step = 2
		_touch(bpos, false)
	elif step >= 2 and step < 40:
		step += 1
		if step in [3, 4, 6, 10, 20, 39]:
			print("frame %d: docked %s tut %d tut_done %s title %s" % [step, m.docked, m.tut, S.d.tut_done, m.title.visible])
	elif step == 40:
		get_tree().quit()
