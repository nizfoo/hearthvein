extends Control
## Large live render of the player's ship for the Ship tab. Shows every installed module.

const SHIP = preload("res://scripts/ship_art.gd")
var soft: Texture2D
var t = 0.0
var flash = 0.0

func _ready() -> void:
	custom_minimum_size = Vector2(0, 230)
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_PASS
	soft = preload("res://scripts/glow_draw.gd").make_dot(128)

func _process(dt: float) -> void:
	t += dt
	flash = maxf(0.0, flash - dt)
	queue_redraw()

func _draw() -> void:
	var c = size / 2 + Vector2(0, 14)
	draw_rect(Rect2(Vector2.ZERO, size), Color("0b0c10"))
	draw_texture_rect(soft, Rect2(c - Vector2(170, 120), Vector2(340, 240)), false, Color(1.0, 0.62, 0.2, 0.10))
	for i in 24:
		var p = Vector2(fposmod(i * 97.3 - t * (8 + i % 3 * 5), size.x), fposmod(i * 53.1, size.y))
		draw_rect(Rect2(p, Vector2(1.2, 1.2)), Color(0.94, 0.9, 0.83, 0.35))
	var st = {"t": t, "speed": 0.35 + 0.1 * sin(t * 1.3), "trail": D.TRL[S.d.cos.trl].col, "firing": false,
		"scanning": fmod(t, 6.0) < 2.0, "vac": fmod(t, 6.0) > 3.0 and S.up("vac") > 0, "cargo": 0.6, "cargo_col": D.ORE.co.col, "heat_col": D.MINT}
	var specs = []
	for x in D.SPECS:
		if S.spec(x.id):
			specs.append(D.GUILDS[x.g].col)
	st["specs"] = specs
	var sc = minf(size.x / 92.0, size.y / 62.0) if SHIP.sprites() else minf(size.x / 140.0, size.y / 110.0)
	var a = -PI / 2 + 0.08 * sin(t * 0.7)
	for e in SHIP.emitters(S.d.up, st):
		var wp: Vector2 = c + (e[0] as Vector2).rotated(a) * sc
		var r: float = e[1] * sc * 1.3
		draw_texture_rect(soft, Rect2(wp - Vector2(r, r), Vector2(r * 2, r * 2)), false, Color(e[2].r, e[2].g, e[2].b, e[3] * 0.6))
	var xf = Transform2D(a, Vector2(sc, sc), 0.0, c)
	draw_set_transform_matrix(xf)
	st["xf"] = xf
	SHIP.draw(self, S.d.up, D.LIV[S.d.cos.liv].col, st)
	draw_set_transform(Vector2.ZERO, 0)
	if flash > 0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(1, 0.8, 0.4, flash * 0.35))
	draw_rect(Rect2(Vector2.ZERO, size), Color("2c261d"), false, 1.0)
