extends Node
## Renders the ship at upgrade levels 0..3 for a visual check.
var m
var t := 0.0
var lvl := 0
func _ready() -> void:
	S.PATH = "user://ships_save.json"
	S.load_save()
	S.d.intro = true
	m = load("res://scenes/main.tscn").instantiate()
	add_child(m)
func _process(dt: float) -> void:
	t += dt
	if t > 0.6:
		t = 0
		get_viewport().get_texture().get_image().save_png("/tmp/ship_L%d.png" % lvl)
		lvl += 1
		if lvl > 3:
			get_tree().quit()
			return
		for k in S.d.up:
			S.d.up[k] = mini(lvl, 2 if k in ["thrust", "tune"] else 3)
		if lvl == 3:
			for x in D.SPECS: S.d.spec[x.id] = true
			S.d.cos.liv = "fw"
			S.d.cos.trl = "sl"
	if t < dt * 1.5:
		m.ui.tab = "ship"
		m.ui.render()
