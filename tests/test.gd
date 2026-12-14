extends Node
## Headless smoke test: drives a full loop through every system and prints results.

var m
var step := 0
var t := 0.0
var rock
var wreck
var log := []

func _ready() -> void:
	S.PATH = "user://test_save.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(S.PATH))
	S.load_save()
	m = load("res://scenes/main.tscn").instantiate()
	add_child(m)

func ok(name: String, cond: bool) -> void:
	print(("PASS " if cond else "FAIL ") + name)

func _process(dt: float) -> void:
	t += dt
	match step:
		0:
			if t > 0.2:
				m.launch()
				ok("launched", not m.docked and m.rocks.size() > 10 and m.wrecks.size() >= 2)
				rock = m.rocks[0]
				for r in m.rocks:
					if r.t == "fe":
						rock = r
						break
				m.locked = rock
				m.P = 0.0
				_next()
		1:
			_hold_at(rock, D.RT[rock.t].c)
			if rock.scanned:
				ok("rock scanned", true)
				m.P = 0.5
				_next()
			elif t > 4: _fail("scan timeout")
		2:
			_hold_at(rock, D.RT[rock.t].c)
			# keep stress mid-band like a player would
			var b = m.band(D.RT[rock.t])
			m.P = 0.3 if rock.S > (b.x + b.y) / 2 + 4 else 0.6
			if not m.rocks.has(rock):
				ok("rock broken, chunks spawned", m.chunks.size() > 0)
				print("  chunks ", m.chunks.size(), " P after break ", m.P)
				_next()
			elif t > 40: _fail("mining timeout prog=%s S=%s" % [rock.prog, rock.S])
		3:
			if m.chunks.size() > 0:
				m.ship.pos = m.chunks[0].pos
				m.ship.vel = Vector2.ZERO
			if m.chunks.is_empty() or t > 10:
				ok("ore collected", m.cargo_used() > 0)
				print("  cargo ", m.cargo_used())
				wreck = m.wrecks[0]
				m.locked = null
				m.locked_w = wreck
				m.P = 0.0
				_next()
		4:
			var p = m.near_plate(wreck)
			if p != null:
				var pw = m.w_world(wreck, p.lp)
				var dirv = (m.ship.pos - pw).normalized()
				if dirv == Vector2.ZERO: dirv = Vector2.DOWN
				m.ship.pos = pw + dirv * 54
				m.ship.vel = Vector2.ZERO
			if wreck.scanned and m.P == 0.0:
				m.P = 0.3
			if t > 10:
				ok("wreck scanned and scraped", wreck.scanned and m.cargo.sc > 0)
				print("  scrap ", m.cargo.sc, " heat ", m.s_heat)
				m.locked_w = null
				m.P = 0.0
				_next()
		5:
			_park_at_port(D.STA[1])
			if m.docked:
				ok("docked at smelter", m.at_smelter)
				m.ui._smelt("quick")
				ok("smelt job started", S.d.jobs.size() == 1 and m.raw_in() == 0)
				S.d.jobs[0].start -= 100
				m.ui.tick()
				m.ui._collect(0)
				ok("ingots collected", m.cargo.fi > 0 or m.cargo.ci > 0)
				m.undock()
				_next()
			elif t > 4: _fail("smelter dock timeout")
		6:
			_park_at_port(D.STA[0])
			if m.docked:
				ok("docked at hold, cargo unloaded", not m.at_smelter and m.cargo_used() == 0 and (S.d.stores.fi + S.d.stores.ci) > 0)
				m.ui._accept("sl")
				ok("contract accepted", S.d.active.size() == 1)
				S.d.credits = 5000
				S.d.stores.fe = 50
				m.ui._buy("laser")
				ok("upgrade bought", S.up("laser") == 1)
				m.launch()
				_next()
			elif t > 4: _fail("hold dock timeout")
		7:
			if t > 0.3 and m.tow == null and not m.docked:
				var vg = null
				for r in m.rocks:
					if r.t == "vg":
						vg = r
				if vg == null:
					vg = m.rocks[0]
					vg.t = "vg"
				m.locked = vg
				vg.scanned = true
				vg.S = 120.0
				m.P = 0.5
				_hold_at(vg, 55)
			if m.tow != null:
				ok("voidglass detonation killed base hull, tug launched", true)
				_next()
			elif t > 3: _fail("no detonation/tow")
		8:
			if m.docked:
				ok("towed home", m.hull > 0 and m.cargo_used() == 0)
				print("  log: ", m.run_log)
				_next()
			elif t > 30: _fail("tow timeout")
		9:
			print("SMOKE TEST DONE")
			get_tree().quit()

func _next() -> void:
	step += 1
	t = 0.0

func _fail(msg: String) -> void:
	print("FAIL ", msg)
	get_tree().quit(1)

func _hold_at(r, dist: float) -> void:
	m.ship.pos = r.pos + Vector2(0, r.r + dist)
	m.ship.vel = Vector2.ZERO

func _park_at_port(st) -> void:
	var a = m.port_ang(0)
	m.ship.pos = m.port_pos(st, 0)
	m.ship.vel = Vector2.ZERO
	m.ship.a = a + PI
