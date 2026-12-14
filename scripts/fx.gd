extends Node2D
## Particle effects. One-shot bursts plus a handful of persistent emitters driven from main.gd state.

var g  # main.gd

var _shrink: Curve
var _dot: Texture2D
var _add: CanvasItemMaterial
var laser_sparks: CPUParticles2D
var scrape_drips: CPUParticles2D
var engine: CPUParticles2D
var embers: CPUParticles2D
var dust: CPUParticles2D
var smoke = []

func _ready() -> void:
	_dot = preload("res://scripts/glow_draw.gd").make_dot(16)
	_add = CanvasItemMaterial.new()
	_add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_shrink = Curve.new()
	_shrink.add_point(Vector2(0, 1))
	_shrink.add_point(Vector2(1, 0))

	laser_sparks = _emitter(70, 0.45)
	laser_sparks.spread = 70
	laser_sparks.initial_velocity_min = 60
	laser_sparks.initial_velocity_max = 240
	laser_sparks.damping_min = 120
	laser_sparks.damping_max = 260
	laser_sparks.scale_amount_min = 0.35
	laser_sparks.scale_amount_max = 0.85

	scrape_drips = _emitter(50, 1.3)
	scrape_drips.spread = 180
	scrape_drips.initial_velocity_min = 15
	scrape_drips.initial_velocity_max = 90
	scrape_drips.damping_min = 30
	scrape_drips.damping_max = 70
	scrape_drips.scale_amount_min = 0.4
	scrape_drips.scale_amount_max = 0.95
	scrape_drips.color = Color.WHITE
	scrape_drips.color_ramp = _ramp([D.glow(Color("ffe2a0"), 3.0), D.glow(Color("ff6a1e"), 2.0), Color(0.35, 0.35, 0.37, 0.8), Color(0.3, 0.3, 0.32, 0.0)])

	engine = _emitter(60, 0.5)
	engine.spread = 10
	engine.initial_velocity_min = 60
	engine.initial_velocity_max = 130
	engine.scale_amount_min = 0.5
	engine.scale_amount_max = 1.1

	embers = _emitter(30, 1.1)
	embers.spread = 35
	embers.initial_velocity_min = 40
	embers.initial_velocity_max = 110
	embers.damping_min = 20
	embers.damping_max = 50
	embers.scale_amount_min = 0.3
	embers.scale_amount_max = 0.7
	embers.color = D.glow(Color("ff7a3c"), 2.6)

	dust = _emitter(45, 9.0, false)
	dust.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	dust.emission_rect_extents = Vector2(260, 480)
	dust.spread = 180
	dust.initial_velocity_min = 2
	dust.initial_velocity_max = 9
	dust.scale_amount_min = 0.8
	dust.scale_amount_max = 2.0
	dust.color = Color(0.94, 0.9, 0.83, 0.22)
	dust.color_ramp = _ramp([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	dust.preprocess = 9.0
	dust.emitting = true

	for i in 3:
		var s = _emitter(18, 3.5, false)
		s.spread = 180
		s.initial_velocity_min = 8
		s.initial_velocity_max = 22
		s.scale_amount_min = 3.0
		s.scale_amount_max = 7.0
		s.color = Color(0.32, 0.3, 0.3, 0.35)
		s.color_ramp = _ramp([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
		s.scale_amount_curve = null
		s.preprocess = 3.5
		s.emitting = true
		smoke.append(s)

func _emitter(amount: int, life: float, lit := true) -> CPUParticles2D:
	var p = CPUParticles2D.new()
	if lit:
		p.texture = _dot
		p.material = _add
	p.amount = amount
	p.lifetime = life
	p.local_coords = false
	p.gravity = Vector2.ZERO
	p.emitting = false
	p.color_ramp = _ramp([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	p.scale_amount_curve = _shrink
	add_child(p)
	return p

func _ramp(cols: Array) -> Gradient:
	var gr = Gradient.new()
	var offs = PackedFloat32Array()
	var cs = PackedColorArray()
	for i in cols.size():
		offs.append(float(i) / (cols.size() - 1))
		cs.append(cols[i])
	gr.offsets = offs
	gr.colors = cs
	return gr

func reset() -> void:
	for c in get_children():
		if c is CPUParticles2D and c.one_shot:
			c.queue_free()

## Persistent emitters follow the game state every frame.
func tick(_dt: float) -> void:
	var ship: Dictionary = g.ship
	var flying: bool = not g.docked or g.tow != null
	# laser contact
	laser_sparks.emitting = g.laser_on
	if g.laser_on:
		laser_sparks.position = g.laser_hit
		laser_sparks.direction = (ship.pos - g.laser_hit).normalized()
		laser_sparks.initial_velocity_max = 120 + 200 * g.P
		var stress_col: Color = g.laser_col
		if g.target != null and g.target.S > 80:
			stress_col = D.RED
		laser_sparks.color = D.glow(stress_col.lerp(D.WHITE_HOT, 0.35), 2.6)
	# scraper
	scrape_drips.emitting = g.sal_on and g.sal_info != null
	if scrape_drips.emitting:
		scrape_drips.position = g.sal_info.pw
	# engine
	var sp: float = ship.vel.length()
	var back: Vector2 = ship.pos - Vector2.from_angle(ship.a) * 22
	engine.emitting = flying and sp > 20
	engine.position = ship.pos
	engine.rotation = ship.a
	engine.direction = Vector2.LEFT
	var pts = PackedVector2Array()
	for n in preload("res://scripts/ship_art.gd").nozzles(S.up("thrust")):
		pts.append((n + Vector2(-7, 0)) * g.SHIP_SCALE)
	engine.emission_shape = CPUParticles2D.EMISSION_SHAPE_POINTS
	engine.emission_points = pts
	engine.color = D.glow(D.TRL[S.d.cos.trl].col, 2.2)
	embers.emitting = engine.emitting and S.d.cos.trl == "fw"
	embers.position = back
	embers.direction = -Vector2.from_angle(ship.a)
	# ambient dust follows the camera
	dust.position = g.cam.get_screen_center_position()
	# smelter stacks
	var st: Dictionary = D.STA[1]
	for i in 3:
		var a: float = i * 2.094 + 1.05 + g.t_now * D.SPIN
		smoke[i].position = st.pos + Vector2.from_angle(a) * 38

# ---------------------------------------------------------------- one-shot effects
func burst(pos: Vector2, col: Color, amount: int, speed: float, life: float, size: float, damp := 0.6, spread := 180.0, dir := Vector2.RIGHT, lit := true) -> void:
	var p = CPUParticles2D.new()
	if lit:
		p.texture = _dot
		p.material = _add
		size *= 0.32
	p.amount = amount
	p.lifetime = life
	p.one_shot = true
	p.explosiveness = 1.0
	p.local_coords = false
	p.gravity = Vector2.ZERO
	p.position = pos
	p.direction = dir
	p.spread = spread
	p.initial_velocity_min = speed * 0.35
	p.initial_velocity_max = speed
	p.damping_min = speed * damp * 0.5
	p.damping_max = speed * damp
	p.scale_amount_min = size * 0.5
	p.scale_amount_max = size
	p.color = col
	p.color_ramp = _ramp([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	p.scale_amount_curve = _shrink
	add_child(p)
	p.emitting = true
	get_tree().create_timer(life + 0.4).timeout.connect(p.queue_free)

func ring(pos: Vector2, r0: float, v: float, col: Color, life: float) -> void:
	g.rings.append({"pos": pos, "r": r0, "v": v, "col": col, "life": life, "l": 1.0})

## The payoff moment. Clean breaks bloom slowly; rough ones explode.
func break_fx(pos: Vector2, col: Color, q: float, r: float) -> void:
	if q > 0.8:
		burst(pos, D.glow(col, 2.6), 80, 45, 2.6, 2.4, 0.25)
		burst(pos, D.glow(D.WHITE_HOT, 2.4), 24, 30, 1.6, 1.4, 0.2)
		ring(pos, r, 70, D.glow(D.MINT, 2.0), 1.3)
	elif q > 0.5:
		burst(pos, D.glow(col, 2.2), 55, 110, 1.5, 2.6)
		ring(pos, r, 140, D.glow(col, 1.8), 0.8)
	else:
		burst(pos, Color("5a5148"), 40, 270, 1.1, 4.5, 0.5, 180.0, Vector2.RIGHT, false)
		burst(pos, D.glow(D.AMBER, 2.6), 50, 320, 0.6, 2.0)
		ring(pos, r, 260, D.glow(D.RED, 1.8), 0.5)

func fracture(pos: Vector2, r: float) -> void:
	burst(pos, Color("6d6358"), 35, 230, 0.9, 4.0, 0.5, 180.0, Vector2.RIGHT, false)
	burst(pos, D.glow(Color("ff9a6b"), 2.6), 45, 280, 0.55, 2.0)
	ring(pos, r, 240, D.glow(D.RED, 1.6), 0.45)

func detonate(pos: Vector2) -> void:
	ring(pos, 10, 520, D.glow(D.VIOLET, 2.6), 0.75)
	ring(pos, 10, 300, D.glow(D.WHITE_HOT, 2.8), 0.4)
	burst(pos, D.glow(D.VIOLET, 3.0), 90, 380, 1.5, 3.2, 0.4)
	burst(pos, D.glow(D.WHITE_HOT, 3.0), 30, 200, 0.5, 3.0)

func fuel_blast(pos: Vector2) -> void:
	ring(pos, 6, 360, D.glow(Color("ff7a3c"), 2.6), 0.6)
	burst(pos, D.glow(Color("ff7a3c"), 2.8), 70, 300, 0.9, 2.6)
	burst(pos, Color(0.3, 0.3, 0.32, 0.6), 30, 80, 2.0, 6.0, 0.3, 180.0, Vector2.RIGHT, false)

func scan_pulse(pos: Vector2, r: float) -> void:
	ring(pos, r, 220, D.glow(D.CYAN, 2.0), 0.6)

func pickup(pos: Vector2, col: Color) -> void:
	burst(pos, D.glow(col, 2.4), 10, 50, 0.4, 1.8)

func contract_done(col: Color) -> void:
	ring(g.ship.pos, 20, 300, D.glow(col, 2.2), 0.9)
