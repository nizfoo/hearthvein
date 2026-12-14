extends Node
## Renders a few key moments to PNG for a visual check (not part of the game).

var m
var step := 0
var t := 0.0
var rock
var wreck

func _ready() -> void:
	S.PATH = "user://test_save.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(S.PATH))
	S.load_save()
	m = load("res://scenes/main.tscn").instantiate()
	add_child(m)

func snap(name: String) -> void:
	var img := get_viewport().get_texture().get_image()
	img.save_png("/tmp/hv_%s.png" % name)
	print("saved ", name)

func _process(dt: float) -> void:
	t += dt
	match step:
		0:
			if t > 0.5:
				snap("station")
				for k in S.d.up: S.d.up[k] = 2
				m.launch()
				for r in m.rocks:
					if r.t != "fe":
						rock = r
						break
				if rock == null: rock = m.rocks[0]
				rock.scanned = true
				m.locked = rock
				m.P = 0.55
				step = 1; t = 0
		1:
			m.ship.pos = rock.pos + Vector2(0, rock.r + D.RT[rock.t].c)
			m.ship.vel = Vector2.ZERO
			var b = m.band(D.RT[rock.t])
			m.P = 0.35 if rock.S > (b.x + b.y) / 2 + 3 else 0.65
			if t > 2.5 and rock.prog < 80:
				rock.prog = 80.0
			if t > 3.0 and t - dt <= 3.0:
				snap("mining")
			if not m.rocks.has(rock):
				step = 2; t = 0
		2:
			if t > 0.35:
				snap("break")
				wreck = m.wrecks[0]
				wreck.scanned = true
				m.locked_w = wreck
				m.P = 0.6
				step = 3; t = 0
		3:
			var p = m.near_plate(wreck)
			if p != null:
				var pw = m.w_world(wreck, p.lp)
				m.ship.pos = pw + Vector2(0, 1).rotated(wreck.ang) * 52
				m.ship.vel = Vector2.ZERO
			m.s_heat = minf(m.s_heat, 75)
			if t > 2.0:
				snap("salvage")
				m.locked_w = null
				m.P = 0
				step = 4; t = 0
		4:
			var a = m.port_ang(1)
			m.ship.pos = m.port_pos(D.STA[0], 1) + Vector2.from_angle(a) * 40
			m.ship.vel = -Vector2.from_angle(a) * 20
			m.ship.a = a + PI
			if t > 0.4:
				snap("dock")
				get_tree().quit()
