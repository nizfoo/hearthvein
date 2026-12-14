extends Node
## Balance bot: plays many sorties with a human-ish skill model and reports economy numbers.
## Run: godot --headless --path . res://tests/balance.tscn --fixed-fps 60 -- profile=careful runs=20

var m
var prof := "careful"
var runs_target := 20
var st := "launch"
var tgt = null
var game_t := 0.0
var sortie_t := 0.0
var p_timer := 0.0
var pos_err := 0.0
var report := []
var cur := {}
var deaths := 0
var timeline := []
var total_credits_earned := 0
var lag_target_p := 0.0

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		if kv[0] == "profile": prof = kv[1]
		if kv[0] == "runs": runs_target = int(kv[1])
	S.PATH = "user://balance_save.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(S.PATH))
	S.load_save()
	seed(1234 if prof == "careful" else 999)
	m = load("res://scenes/main.tscn").instantiate()
	add_child(m)

func _new_sortie() -> void:
	cur = {"t": 0.0, "rocks": 0, "q": [], "fract": 0, "det": 0, "units": 0, "value": 0, "died": false, "travel": 0.0, "mine": 0.0, "collect": 0.0}

func _process(dt: float) -> void:
	game_t += dt
	match st:
		"launch":
			if game_t > 0.2:
				m.launch()
				_new_sortie()
				st = "pick"
		"pick":
			cur.t += dt
			tgt = _pick()
			if tgt == null or m.cargo_used() >= S.cap() or cur.t > 600:
				st = "home"
			else:
				m.locked = tgt
				m.P = 0.0
				pos_err = 0.0
				st = "fly"
		"fly":
			cur.t += dt
			cur.travel += dt
			if not m.rocks.has(tgt):
				st = "pick"
				return
			var T = D.RT[tgt.t]
			var want = tgt.pos + (m.ship.pos - tgt.pos).normalized() * (tgt.r + T.c)
			if _steer(want, 25.0):
				st = "mine"
		"mine":
			cur.t += dt
			cur.mine += dt
			if m.tow != null:
				_died()
				return
			if not m.rocks.has(tgt):
				if tgt.prog >= 100:
					cur.rocks += 1
					cur.q.append(clampf(tgt.qs / tgt.prog * (1 - 0.25 * tgt.fr), 0, 1))
				else:
					cur.det += 1
				cur.fract += tgt.fr
				st = "collect"
				return
			var T = D.RT[tgt.t]
			# human-ish station keeping: wanders ±12 px around the sweet spot
			pos_err = clampf(pos_err + randf_range(-30, 30) * dt, -12, 12)
			var dirv = (m.ship.pos - tgt.pos).normalized()
			m.ship.pos = tgt.pos + dirv * (tgt.r + T.c + pos_err)
			m.ship.vel = tgt.vel
			m.stick = null
			var scan_first = prof != "blind"
			if scan_first and not tgt.scanned:
				m.P = 0.0
				return
			# reaction-limited power control, every 0.25 s
			p_timer -= dt
			if p_timer <= 0:
				p_timer = 0.25
				var b = m.band_r(tgt)
				var aim = (b.x + b.y) / 2.0
				if prof == "greedy": aim = b.y - 3.0
				if prof == "skilled": aim = b.x + (b.y - b.x) * 0.7
				if not tgt.scanned:
					aim = 55.0
				lag_target_p = clampf(m.P + (aim - tgt.S) * 0.012 + randf_range(-0.04, 0.04), 0.05, 1.0)
			m.P = lag_target_p
			if tgt.get("warn", 0.0) > 0.0 and tgt.get("warn", 0.0) < 0.35:
				m.P = 0.05
				lag_target_p = 0.05
		"collect":
			cur.t += dt
			cur.collect += dt
			if m.chunks.is_empty() or m.cargo_used() >= S.cap():
				st = "pick"
				return
			var near = m.chunks[0]
			for c in m.chunks:
				if c.pos.distance_to(m.ship.pos) < near.pos.distance_to(m.ship.pos):
					near = c
			if near.pos.distance_to(m.ship.pos) > 1600:
				m.chunks.erase(near)
				return
			_steer(near.pos, 8.0)
		"home":
			cur.t += dt
			cur.travel += dt
			m.locked = null
			m.P = 0.0
			if m.tow != null:
				_died()
				return
			var pp = m.port_pos(D.STA[0], 0)
			var out = pp + (pp - D.STA[0].pos).normalized() * 60
			if _steer(out, 30.0):
				cur.t += 4.0  # a human docking approach
				_dock_and_shop()
		"towing":
			if m.docked:
				_shop()
				_finish_sortie()

func _pick():
	var best = null
	var bs = -1.0
	var careful_vg = (prof == "careful" or prof == "skilled") and S.up("hull") < 2 and S.up("stab") < 1
	for r in m.rocks:
		if careful_vg and r.scanned and r.t == "vg":
			continue
		var val = 0.0
		for k in D.OREK:
			val += r.units[k] * D.ORE[k].price
		var d = r.pos.distance_to(m.ship.pos)
		var sc = val / (d + 250.0)
		if sc > bs:
			bs = sc
			best = r
	return best

func _steer(p: Vector2, tol: float) -> bool:
	var d = p - m.ship.pos
	if d.length() < tol:
		m.stick = null
		m.ship.vel *= 0.5
		return true
	var k = clampf(d.length() / 120.0, 0.25, 1.0)
	m.stick = {"id": -9, "o": Vector2.ZERO, "v": d.normalized() * 55.0 * k}
	return false

func _died() -> void:
	print("  death: ", m.cause, " | state ", st, " | hull dmg source")
	cur.died = true
	deaths += 1
	m.stick = null
	st = "towing"

func _dock_and_shop() -> void:
	m.stick = null
	var held = m.cargo.duplicate()
	for k in D.OREK:
		cur.units += held[k]
		cur.value += held[k] * D.MAT[k].price
	m.dock(D.STA[0])
	_shop()
	_finish_sortie()

func _shop() -> void:
	# sell everything not reserved for the next upgrade in priority order, buy what we can
	var order = ["hold", "laser", "stab", "hull", "scan", "vac", "thrust", "scrape"]
	for id in order:
		for u in D.UPS:
			if u.id == id and S.up(id) < u.c.size():
				var c = u.c[S.up(id)]
				if m.can_buy(c) and not c.has("fi") and not c.has("ci") and not c.has("vi"):
					m.ui._buy(id)
					timeline.append("%.1f min  %s L%d" % [game_t / 60.0, u.n, S.up(id)])
	var reserve = {"fe": 0, "co": 0, "vg": 0}
	for id in order:
		for u in D.UPS:
			if u.id == id and S.up(id) < u.c.size():
				var c = u.c[S.up(id)]
				for k in reserve:
					reserve[k] = maxi(reserve[k], int(c.get(k, 0)))
	for k in ["fe", "co", "vg"]:
		var sell = S.d.stores[k] - reserve[k]
		if sell > 0:
			total_credits_earned += sell * D.MAT[k].price
			S.d.stores[k] -= sell
			S.d.credits += sell * D.MAT[k].price
	if m.hull < S.max_hull():
		m.ui._repair()

func _finish_sortie() -> void:
	report.append(cur.duplicate())
	if report.size() >= runs_target:
		_print_report()
		get_tree().quit()
		return
	st = "launch"
	game_t += 0.0

func _process_break_hook() -> void:
	pass

func _print_report() -> void:
	var tot_t = 0.0
	var tot_v = 0
	var tot_u = 0
	var died = 0
	for r in report:
		tot_t += r.t
		tot_v += r.value
		tot_u += r.units
		if r.died: died += 1
	print("PROFILE ", prof, "  sorties ", report.size())
	print("avg sortie %.1f min | avg haul %d units worth %d cr | %.0f cr/min raw value" % [tot_t / report.size() / 60.0, tot_u / report.size(), tot_v / report.size(), tot_v / (tot_t / 60.0)])
	var tr = 0.0
	var mi = 0.0
	var co = 0.0
	for r in report:
		tr += r.travel
		mi += r.mine
		co += r.collect
	print("time split: travel %d%% mine %d%% collect %d%%" % [roundi(tr / tot_t * 100), roundi(mi / tot_t * 100), roundi(co / tot_t * 100)])
	print("deaths ", died, " / ", report.size())
	var qs = []
	var fr = 0
	var det = 0
	var rk = 0
	for r in report:
		qs.append_array(r.q)
		fr += r.fract
		det += r.det
		rk += r.rocks
	var qsum = 0.0
	var clean = 0
	var rough = 0
	for q in qs:
		qsum += q
		if q > 0.8: clean += 1
		if q < 0.5: rough += 1
	print("rocks broken %d (%.1f per sortie) | avg break quality %d%% | clean %d rough %d | fractures %d | detonations %d" % [rk, float(rk) / report.size(), roundi(qsum / maxf(1, qs.size()) * 100), clean, rough, fr, det])
	print("avg time per rock (mining only) %.1f s" % (report.reduce(func(a, r): return a + r.mine, 0.0) / maxf(1, rk)))
	print("upgrades over %.1f min of play:" % (game_t / 60.0))
	for l in timeline:
		print("  ", l)
	print("credits now ", S.d.credits, " stores ", S.d.stores)
