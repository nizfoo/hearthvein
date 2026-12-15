extends Control
## Title screen over the live station. First run: Begin goes straight into the guided first flight.

const ART = preload("res://scripts/art.gd")
var g  # main.gd
var t = 0.0
var glyphs = []
var fading = -1.0
var btns: VBoxContainer
var title_lbl: Label
var sub_lbl: Label

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_fit()
	get_viewport().size_changed.connect(_fit)
	glyphs = ART.glyphs(14, 101)
	title_lbl = Label.new()
	title_lbl.text = "HEARTHVEIN"
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_lbl.add_theme_font_override("font", D.font_head)
	title_lbl.add_theme_font_size_override("font_size", 58)
	title_lbl.add_theme_color_override("font_color", Color("f0c674"))
	title_lbl.add_theme_color_override("font_outline_color", Color(0.18, 0.1, 0.02, 0.9))
	title_lbl.add_theme_constant_override("outline_size", 6)
	add_child(title_lbl)
	sub_lbl = Label.new()
	sub_lbl.text = "Mine the void.  Raise the drill.\nWake what sleeps below."
	sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub_lbl.add_theme_font_override("font", D.font_body)
	sub_lbl.add_theme_font_size_override("font_size", 15)
	sub_lbl.add_theme_color_override("font_color", Color(0.94, 0.9, 0.83, 0.75))
	add_child(sub_lbl)
	btns = VBoxContainer.new()
	btns.add_theme_constant_override("separation", 12)
	add_child(btns)
	_layout()

func _fit() -> void:
	position = Vector2.ZERO
	size = get_viewport().get_visible_rect().size
	_layout()

func _layout() -> void:
	if title_lbl == null:
		return
	var W = size.x
	var H = size.y
	title_lbl.position = Vector2(0, H * 0.16)
	title_lbl.size = Vector2(W, 70)
	sub_lbl.position = Vector2(0, H * 0.16 + 92)
	sub_lbl.size = Vector2(W, 50)
	btns.position = Vector2(W * 0.14, H - 220)
	btns.size = Vector2(W * 0.72, 150)

## Build the buttons for this player: a first-timer gets one clear choice.
func show_title() -> void:
	visible = true
	modulate.a = 1.0
	fading = -1.0
	for c in btns.get_children():
		c.queue_free()
	var first = not S.d.get("tut_done", false) and int(S.d.runs) == 0
	if first:
		_btn("Begin", _begin, false)
	else:
		_btn("Continue", _continue, false)
		_btn("Learn to fly again", _begin, true)

func _btn(text: String, cb: Callable, ghost: bool) -> void:
	var b = Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 54 if not ghost else 44)
	b.add_theme_font_override("font", D.font_head if not ghost else D.font_body)
	b.add_theme_font_size_override("font_size", 22 if not ghost else 15)
	var sb = StyleBoxFlat.new()
	sb.bg_color = D.AMBER if not ghost else Color(0, 0, 0, 0.35)
	sb.border_color = D.AMBER if not ghost else Color(0.79, 0.61, 0.29, 0.7)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	for st in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(st, sb)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(c, D.VOID if not ghost else D.BRASS)
	b.pressed.connect(func(): A.play("click", -2.0); cb.call())
	btns.add_child(b)

func _begin() -> void:
	S.d["tut_done"] = false
	fading = 0.0
	g.title_done(true)

func _continue() -> void:
	fading = 0.0
	g.title_done(false)

func _process(dt: float) -> void:
	if not visible:
		return
	t += dt
	if fading >= 0.0:
		fading += dt
		modulate.a = maxf(0.0, 1.0 - fading / 0.5)
		if fading >= 0.5:
			visible = false
	queue_redraw()

func _draw() -> void:
	var W = size.x
	var H = size.y
	# darken the top and bottom so the title and buttons sit on calm ground
	draw_rect(Rect2(0, 0, W, H * 0.42), Color(0.02, 0.02, 0.03, 0.72))
	draw_rect(Rect2(0, H - 280, W, 280), Color(0.02, 0.02, 0.03, 0.78))
	for i in 24:
		var a = 0.72 * (1.0 - i / 24.0)
		draw_rect(Rect2(0, H * 0.42 + i * 4, W, 4), Color(0.02, 0.02, 0.03, a))
		draw_rect(Rect2(0, H - 280 - (i + 1) * 4, W, 4), Color(0.02, 0.02, 0.03, 0.78 * (1.0 - i / 24.0)))
	# brass rule with a diamond, and a line of runes under it
	var y = H * 0.16 + 80
	var c = W / 2
	draw_line(Vector2(W * 0.12, y), Vector2(c - 12, y), D.BRASS, 1.5)
	draw_line(Vector2(c + 12, y), Vector2(W * 0.88, y), D.BRASS, 1.5)
	draw_colored_polygon(PackedVector2Array([Vector2(c, y - 6), Vector2(c + 6, y), Vector2(c, y + 6), Vector2(c - 6, y)]), D.AMBER)
	var ry = H * 0.16 - 14
	var n = glyphs.size()
	for i in n:
		var x = W / 2 + (i - (n - 1) / 2.0) * 20
		var k = 0.5 + 0.5 * sin(t * 1.4 - i * 0.45)
		var col = Color(0.3, 1.0, 0.71, 0.25 + 0.55 * k)
		var segs: PackedVector2Array = glyphs[i]
		var pts = PackedVector2Array()
		for p in segs:
			pts.append(Vector2(x, ry) + Vector2(p.x * 3.5, p.y * 6))
		draw_multiline(pts, col, 1.3)
	draw_string(D.font_body, Vector2(0, H - 24), "A prospector's tale", HORIZONTAL_ALIGNMENT_CENTER, W, 11, Color(0.94, 0.9, 0.83, 0.35))
