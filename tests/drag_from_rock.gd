extends Node
## Touch on rocks: a drag that starts on top of a rock flies the ship and leaves the lock alone; a tap on a rock
## (lift without moving) locks it, and a second tap releases it. Uses real touch events, the way a phone sends them.
var m
var t := 0.0
var step := 0
var f := 0
var rock
var p0 := Vector2.ZERO
var fails := 0
func _ready() -> void:
	S.PATH = "user://drag_from_rock.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(S.PATH))
	S.load_save()
	S.d["tut_done"] = true
	S.d.runs = 3
	m = load("res://scenes/main.tscn").instantiate()
	add_child(m)
func _check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok: fails += 1
func _ev(i: int, p: Vector2, kind: String) -> void:
	var w: Vector2 = get_viewport().get_final_transform() * p
	if kind == "drag":
		var e = InputEventScreenDrag.new()
		e.index = i
		e.position = w
		Input.parse_input_event(e)
	else:
		var e = InputEventScreenTouch.new()
		e.index = i
		e.position = w
		e.pressed = kind == "down"
		Input.parse_input_event(e)
func _hold() -> void:
	# keep the rock and the ship still so the rock stays under the finger
	rock.pos = m.ship.pos + Vector2(0, -150)
	rock.vel = Vector2.ZERO
	rock.home = rock.pos
	m.ship.vel = Vector2.ZERO
func _process(dt: float) -> void:
	t += dt
	f += 1
	if step >= 1:
		_hold()
	match step:
		0:
			if t > 0.3:
				m.title.visible = false
				m.launch()
				rock = m.rocks[0]
				m.locked = null
				step = 1
				f = 0
		1:
			if f == 3:
				p0 = m.drawer.get_canvas_transform() * rock.pos
				_ev(0, p0, "down")
			elif f == 5:
				_ev(0, p0 + Vector2(30, 0), "drag")
			elif f == 6:
				_ev(0, p0 + Vector2(60, 0), "drag")
			elif f == 8:
				_check(m.stick != null and m.stick.v.length() > 20, "a drag starting on a rock moves the stick")
				_check(m.locked == null, "a drag starting on a rock doesn't lock it")
				_ev(0, p0 + Vector2(60, 0), "up")
			elif f == 10:
				_check(m.locked == null, "lifting after the drag doesn't lock the rock")
				step = 2
				f = 0
		2:
			if f == 3:
				p0 = m.drawer.get_canvas_transform() * rock.pos
				_ev(0, p0, "down")
			elif f == 5:
				_ev(0, p0, "up")
			elif f == 7:
				_check(m.locked == rock, "a tap on a rock locks it")
				_ev(0, p0, "down")
			elif f == 9:
				_ev(0, p0, "up")
			elif f == 11:
				_check(m.locked == null, "a second tap releases it")
				print("DRAG FROM ROCK TEST %s" % ("PASSED" if fails == 0 else "FAILED"))
				get_tree().quit(fails)
				set_process(false)
