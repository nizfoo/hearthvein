extends Node
## Playtest bot. Plays the real game the way a phone player does: a finger on the stick, a finger on the power
## bar, taps on rocks and wrecks, and real taps on the station menus. Every frame it checks the game for
## broken states (impossible numbers, softlocks, buttons that don't answer a tap, menus wider than the screen).
##
## Run: godot --headless --path . res://tests/playbot.tscn --fixed-fps 60 -- seed=1 minutes=6 style=player profile=fresh
##   style:   player (plays sensibly), monkey (random touches, keys and buttons), mixed (switches every 90 s)
##   profile: fresh (new save), mid (two biomes open), late (everything open, rich)
##   shots:   a folder for screenshots of key moments (needs a display, e.g. xvfb-run)
## Prints "BOT FAIL ..." for broken invariants, "BOT WARN ..." for quality problems, and a "BOT REPORT" block.
## Exits 1 if anything failed.

const SHOT_MAX := 48
const DOCK_GIVEUP := 150.0

var m
var seed_n := 1
var minutes := 6.0
var style := "player"
var profile := "fresh"
var cur_style := "player"
var shot_dir := ""

var gt := 0.0
var mode := ""
var st := "pick"
var st_t := 0.0
var tgt = null
var scan_first := true
var lock_tries := 0
var lock_wait := 0.0
var p_timer := 0.0
var p_aim := 0.0
var pos_jit := 0.0
var sortie_t := 0.0
var go_smelter := false
var dock_phase := 0
var dock_port := 0

var fails := {}
var warns := {}
var stats := {"sorties": 0, "dock_hold": 0, "dock_smelt": 0, "tows": 0, "rocks": 0, "wrecks_worked": 0, "taps": 0,
	"ui_taps": 0, "dead_taps": 0, "upgrades": 0, "specs": 0, "drill_stages": 0, "contracts_done": 0, "smelts": 0}
var biomes_seen := {}
var deaths := {}
var shots := 0

var fingers := {}
var release_q := []
var stick_o := Vector2.ZERO
var stick_down_f := 0
var frame := 0

var bt = null
var tap_id := 0
var dk_phase := 0
var dk_wait := 0.0
var dk_actions := 0
var go_t := -1.0
var layout_done := {}

var menu_gone_t := 0.0
var tow_t := 0.0
var still_t := 0.0
var still_pos := Vector2.ZERO
var tut_step := -2
var tut_step_t := 0.0
var monkey_t := 0.0
var credits0 := 0
var done0 := 0
var drill0 := 0
var next_beat := 60.0
var swipe_t := -10.0
var goal := ""


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		if kv.size() < 2:
			continue
		match kv[0]:
			"seed": seed_n = int(kv[1])
			"minutes": minutes = float(kv[1])
			"style": style = kv[1]
			"profile": profile = kv[1]
			"shots": shot_dir = kv[1]
	cur_style = "player" if style == "mixed" else style
	S.PATH = "user://playbot_%s_%s_%d.json" % [style, profile, seed_n]
	DirAccess.remove_absolute(ProjectSettings.globalize_path(S.PATH))
	S.load_save()
	_apply_profile()
	S.persist()
	m = load("res://scenes/main.tscn").instantiate()
	add_child(m)
	# main.gd randomizes and caps the frame rate in _ready; take both back so a seed replays the same run.
	seed(seed_n * 7919 + 13)
	Engine.max_fps = 0
	if DisplayServer.get_name() == "headless":
		shot_dir = ""
	elif shot_dir != "":
		DirAccess.make_dir_recursive_absolute(shot_dir)
	credits0 = int(S.d.credits)
	done0 = int(S.d.done)
	drill0 = int(S.d.drill)
	print("BOT start seed=%d style=%s profile=%s minutes=%.1f screen=%s" % [seed_n, style, profile, minutes, get_viewport().get_visible_rect().size])


func _apply_profile() -> void:
	if profile == "mid" or profile == "late":
		S.d.intro = true
		S.d["tut_done"] = true
		for k in S.d.stores:
			S.d.stores[k] = 20 if profile == "mid" else 60
	match profile:
		"mid":
			S.d.credits = 3000
			S.d.runs = 8
			S.d.drill = 2
			for id in ["laser", "hold", "scan", "vac"]:
				S.d.up[id] = 1
			S.d.rep = {"pr": 30, "fw": 25, "sl": 22}
		"late":
			S.d.credits = 30000
			S.d.runs = 30
			S.d.drill = 6
			for u in D.UPS:
				S.d.up[u.id] = u.c.size() - 1
			S.d.rep = {"pr": 120, "fw": 110, "sl": 100}
	S.d.hull = S.max_hull()


# ---------------------------------------------------------------- main loop
func _process(dt: float) -> void:
	gt += dt
	st_t += dt
	frame += 1
	_flush_releases()
	if style == "mixed":
		var want = "player" if int(gt / 90.0) % 2 == 0 else "monkey"
		if want != cur_style:
			cur_style = want
			_release_all()
	var md = _mode()
	if md != mode:
		_enter(md, mode)
		mode = md
	_check(dt)
	if gt >= next_beat:
		next_beat += 60.0
		print("BOT t=%dm %s" % [roundi(gt / 60.0), _ctx()])
	if gt >= minutes * 60.0:
		_finish()
		return
	if bt != null:
		_service_tap()
		return
	match mode:
		"title": _on_title()
		"docked": _on_docked(dt)
		"tow": _on_tow()
		"flight":
			sortie_t += dt
			# a monkey sortie ends like a bored player's: it heads home after a while
			if cur_style == "monkey" and sortie_t > 100.0 and st != "home":
				go_smelter = false
				dock_phase = 0
				_set_st("home")
			if cur_style == "monkey" and st != "home":
				_monkey_flight(dt)
			else:
				_player_flight(dt)


func _mode() -> String:
	if m.title.visible:
		return "title"
	if m.tow != null:
		return "tow"
	if m.docked:
		return "docked"
	return "flight"


func _enter(md: String, from: String) -> void:
	st_t = 0.0
	_release_all()
	bt = null
	match md:
		"flight":
			stats.sorties += 1
			sortie_t = 0.0
			biomes_seen[m.biome] = biomes_seen.get(m.biome, 0) + 1
			_set_st("pick")
			_shot("launch_" + str(m.biome))
		"docked":
			dk_phase = 0
			dk_wait = 0.0
			go_t = -1.0
			if from == "flight":
				if m.at_smelter:
					stats.dock_smelt += 1
				else:
					stats.dock_hold += 1
					if m.cargo_used() != 0:
						_fail("Docked at the Hold but %d units stayed in the ship's hold" % m.cargo_used())
			elif from == "tow":
				if m.cargo_used() != 0:
					_fail("Towed home but the hold still has cargo")
			_shot("dock_" + ("smelter" if m.at_smelter else "hold"))
		"tow":
			stats.tows += 1
			tow_t = 0.0
			var c = str(m.cause) if str(m.cause) != "" else "unknown"
			deaths[c] = deaths.get(c, 0) + 1
			_shot("tow")


# ---------------------------------------------------------------- invariants
func _check(dt: float) -> void:
	if not _fin(m.ship.pos) or not _fin(m.ship.vel) or not is_finite(float(m.ship.a)):
		_fail("Ship position, velocity or heading is not a number")
	if not is_finite(float(m.hull)):
		_fail("Hull is not a number")
	elif float(m.hull) > S.max_hull() + 0.5:
		_fail("Hull %.1f is above its maximum %.1f" % [m.hull, S.max_hull()])
	if typeof(S.d.credits) != TYPE_INT:
		_warn("Credits stored as %s instead of a whole number" % type_string(typeof(S.d.credits)))
	if S.d.credits < 0:
		_fail("Credits went negative (%s)" % S.d.credits)
	for k in S.d.stores:
		if S.d.stores[k] < 0:
			_fail("Stores of %s went negative" % k)
	for k in m.cargo:
		if m.cargo[k] < 0:
			_fail("Cargo of %s went negative" % k)
	if m.cargo_used() > S.cap():
		_warn("Hold holds more than its capacity")
	if m.P < 0.0 or m.P > 1.0 or not is_finite(float(m.P)):
		_fail("Laser power outside 0..1 (%s)" % m.P)
	for r in m.rocks:
		if not _fin(r.pos) or not is_finite(float(r.S)):
			_fail("A rock's position or stress is not a number")
			break
	for c in m.chunks:
		if not _fin(c.pos):
			_fail("A loose ore chunk's position is not a number")
			break
	if mode == "docked" and not m.ui.visible:
		menu_gone_t += dt
		if menu_gone_t > 1.5:
			_fail("Docked with no station menu showing: the player is stuck")
			menu_gone_t = -1e9
	else:
		menu_gone_t = 0.0
	if mode == "flight" and m.ui.visible:
		_warn("The station menu is open while flying")
	if mode == "tow":
		tow_t += dt
		if tow_t > 90.0:
			_fail("The guild tug never brought the ship home (90 s)")
			tow_t = -1e9
	if mode == "flight" and cur_style == "player" and not m.laser_on and not m.sal_on and m.beam == null:
		if m.ship.pos.distance_to(still_pos) > 6.0:
			still_pos = m.ship.pos
			still_t = 0.0
		else:
			still_t += dt
			if still_t > 25.0:
				_warn("Ship sat still for 25 s while the bot was trying to fly (state %s)" % st)
				still_t = -1e9
	else:
		still_t = 0.0
		still_pos = m.ship.pos
	if mode == "flight" and m.tut >= 0:
		if m.tut != tut_step:
			tut_step = m.tut
			tut_step_t = 0.0
		else:
			tut_step_t += dt
			if tut_step_t > 150.0 and cur_style == "player":
				_warn("Tutorial step %d didn't advance in 150 s of play" % m.tut)
				tut_step_t = -1e9


func _fin(v: Vector2) -> bool:
	return is_finite(v.x) and is_finite(v.y)


# ---------------------------------------------------------------- title
func _on_title() -> void:
	if st_t < 0.6 or m.title.fading >= 0.0:
		return
	var bs = []
	for b in m.title.btns.get_children():
		if b is BaseButton and b.is_visible_in_tree() and not b.is_queued_for_deletion():
			bs.append(b)
	if bs.is_empty():
		if st_t > 4.0:
			_fail("Title screen shows no buttons")
			st_t = -1e9
		return
	var pick = bs[0]
	if bs.size() > 1 and (cur_style == "monkey" or randf() < 0.12):
		pick = bs[randi() % bs.size()]
	_tap_button(pick)


# ---------------------------------------------------------------- station menus
func _top() -> Control:
	if m.ui.settings != null and is_instance_valid(m.ui.settings):
		return m.ui.settings
	if m.ui.tx_card != null and is_instance_valid(m.ui.tx_card) and not m.ui.tx_card.is_queued_for_deletion():
		return m.ui.tx_card
	return null


func _buttons(root: Node, out: Array) -> void:
	for c in root.get_children():
		if c.is_queued_for_deletion():
			continue
		if c is BaseButton and c.is_visible_in_tree() and not c.disabled:
			out.append(c)
		if root == m.ui and (c == m.ui.settings or c == m.ui.tx_card):
			continue
		_buttons(c, out)


func _btn_text(b) -> String:
	if b is Button and b.text != "":
		return b.text
	return b.get_class() if b.get_script() == null else "menu"


func _on_docked(dt: float) -> void:
	dk_wait -= dt
	if dk_wait > 0.0:
		return
	dk_wait = 0.3 if cur_style == "player" else 0.12
	var top = _top()
	if top != null and (cur_style == "player" or dk_phase >= 3 or randf() < 0.5):
		var bs = []
		_buttons(top, bs)
		var pick = null
		for b in bs:
			if _btn_text(b) in ["Continue", "Close"]:
				pick = b
		if cur_style == "monkey" and not bs.is_empty() and randf() < 0.5:
			pick = bs[randi() % bs.size()]
		if pick == null and not bs.is_empty():
			pick = bs[bs.size() - 1]
		if pick != null:
			_tap_button(pick)
			return
	match dk_phase:
		0:
			if st_t > 0.4:
				dk_phase = 1
		1:
			if cur_style == "player":
				if m.at_smelter:
					_economy_smelter()
				else:
					_economy_hold()
			dk_actions = randi_range(2, 6) if cur_style == "player" else randi_range(4, 14)
			dk_phase = 2
		2:
			_layout_check()
			if dk_actions <= 0:
				dk_phase = 3
				return
			dk_actions -= 1
			if cur_style == "monkey" and randf() < 0.25:
				_monkey_swipe()
				return
			var bs = []
			_buttons(_top() if _top() != null else m.ui, bs)
			bs = bs.filter(func(b): return b != m.ui.go_btn and (cur_style == "monkey" or randf() < 0.03 or not _btn_text(b) in ["Back to title", "Replay the tutorial"]))
			if not bs.is_empty():
				_tap_button(bs[randi() % bs.size()])
		3:
			if cur_style == "player" and randf() < 0.15:
				_reload()
				return
			_shot("menu_" + str(m.ui.tab))
			go_t = st_t
			dk_phase = 4
			_tap_button(m.ui.go_btn)
		4:
			if st_t - go_t > 2.0:
				if _top() == null:
					_fail("Tapped '%s' but the ship didn't leave the station" % m.ui.go_btn.text)
				dk_phase = 3


## A browser reload while docked: save, throw the game away, load it again from the save, and check nothing
## the player owns changed on the way.
func _reload() -> void:
	stats.reloads = int(stats.get("reloads", 0)) + 1
	S.persist()
	var before = {"credits": S.d.credits, "stores": S.d.stores.duplicate(), "up": S.d.up.duplicate(), "jobs": S.d.jobs.size(),
		"drill": S.d.drill, "active": S.d.active.size(), "cargo": m.cargo_used()}
	_release_all()
	bt = null
	m.queue_free()
	S.load_save()
	m = load("res://scenes/main.tscn").instantiate()
	add_child(m)
	Engine.max_fps = 0
	var after = {"credits": S.d.credits, "stores": S.d.stores.duplicate(), "up": S.d.up.duplicate(), "jobs": S.d.jobs.size(),
		"drill": S.d.drill, "active": S.d.active.size(), "cargo": m.cargo_used()}
	for k in before:
		if str(before[k]) != str(after[k]):
			_fail("A reload changed %s (%s -> %s)" % [k, str(before[k]), str(after[k])])
	mode = ""


## Economy decisions a sensible player makes. They go through the station's own handlers; the menu taps
## around them exercise the buttons themselves.
func _economy_hold() -> void:
	if m.hull < S.max_hull() and S.d.credits > 0:
		m.ui._repair()
	var ups = D.UPS.duplicate()
	ups.shuffle()
	for u in ups:
		var l = S.up(u.id)
		if l < u.c.size() and m.can_buy(u.c[l]):
			m.ui._buy(u.id)
			stats.upgrades += 1
	for x in D.SPECS:
		if not S.spec(x.id) and m.tier_of(x.g) >= x.t and m.can_buy(x.c):
			m.ui._spec(x.id)
			stats.specs += 1
	if m.ui._can_contribute():
		var before = int(S.d.drill)
		m.ui._contribute()
		stats.drill_stages += int(S.d.drill) - before
	# Keep material for one chosen upgrade and the next drill stage, like a player tracking a goal; sell the rest.
	if goal == "" or S.up(goal) >= _up_def(goal).c.size():
		var left = D.UPS.filter(func(u): return S.up(u.id) < u.c.size())
		goal = "" if left.is_empty() else left[randi() % left.size()].id
	var reserve = {}
	if goal != "":
		var c: Dictionary = _up_def(goal).c[S.up(goal)]
		for k in c:
			reserve[k] = int(c[k])
	if int(S.d.drill) < D.DRILL.size():
		for k in D.DRILL[int(S.d.drill)].c:
			reserve[k] = maxi(int(reserve.get(k, 0)), int(D.DRILL[int(S.d.drill)].c[k]))
	for k in ["fe", "co", "vg", "lu", "th", "ri", "sc", "cp"]:
		var extra = int(S.d.stores[k]) - int(reserve.get(k, 0))
		if extra > 0 and randf() < 0.8:
			m.ui._sell(k, extra)
	for gk in D.GUILDS:
		if S.d.active.size() < 3 and randf() < 0.6:
			m.ui._accept(gk)
	var open = D.BIOME_ORDER.filter(func(b): return m.biome_open(b))
	S.d.biome = open[randi() % open.size()] if randf() < 0.7 else open[open.size() - 1]
	if randf() < 0.25:
		for k in ["fe", "co", "sc"]:
			if S.d.stores[k] > 10:
				m.ui._load(k)
				break
	m.ui.render()


func _up_def(id: String) -> Dictionary:
	for u in D.UPS:
		if u.id == id:
			return u
	return {}


func _economy_smelter() -> void:
	for i in range(S.d.jobs.size() - 1, -1, -1):
		if m.job_left(S.d.jobs[i]) <= 0:
			m.ui._collect(i)
	if m.raw_in() > 0 and S.d.jobs.size() < 4:
		var meths = D.METH.filter(func(x): return S.d.credits >= x.fee * m.raw_in())
		if not meths.is_empty():
			var before = S.d.jobs.size()
			m.ui._smelt(meths[randi() % meths.size()].id)
			if S.d.jobs.size() > before:
				stats.smelts += 1
	m.ui.render()


## Small-screen checks on whatever the menu shows now: anything pushed past the right edge, tap targets
## smaller than a fingertip.
func _layout_check() -> void:
	var key = "%s/%s" % [("smelter" if m.at_smelter else m.ui.tab), _top() != null]
	if layout_done.has(key):
		return
	layout_done[key] = true
	var w = m.ui.get_global_rect().end.x
	var bad = []
	_walk_wide(m.ui, w, bad)
	for b in bad:
		_warn("At %dpx wide, '%s' runs past the right edge of the menu (%s)" % [int(m.ui.size.x), b, key])
	var bs = []
	_buttons(m.ui if _top() == null else _top(), bs)
	for b in bs:
		if b.size.y < 36.0 or b.size.x < 36.0:
			_warn("Small tap target '%s' (%dx%d px)" % [_btn_text(b), int(b.size.x), int(b.size.y)])


func _walk_wide(n: Node, w: float, bad: Array) -> void:
	for c in n.get_children():
		if c is Control and c.is_visible_in_tree():
			var r: Rect2 = c.get_global_rect()
			if (c is Label or c is Button) and r.end.x > w + 1.5 and r.size.x > 0:
				var txt: String = c.text if "text" in c else c.name
				bad.append(txt.substr(0, 40))
				continue
		_walk_wide(c, w, bad)


# ---------------------------------------------------------------- taps on menus
func _tap_button(b: BaseButton) -> void:
	if m.ui.scroll.is_ancestor_of(b):
		m.ui.scroll.ensure_control_visible(b)
	tap_id += 1
	bt = {"b": b, "f": 0, "hit": false, "id": tap_id, "text": _btn_text(b), "pos": Vector2.ZERO}
	b.pressed.connect(_on_pressed.bind(tap_id), CONNECT_ONE_SHOT)


func _on_pressed(id: int) -> void:
	if bt != null and bt.id == id:
		bt.hit = true


func _service_tap() -> void:
	bt.f += 1
	if bt.f == 2:
		if not is_instance_valid(bt.b) or not bt.b.is_visible_in_tree():
			bt = null
			return
		var r: Rect2 = bt.b.get_global_rect()
		var p = r.get_center()
		if not get_viewport().get_visible_rect().has_point(p):
			_warn("Button '%s' sits off screen" % bt.text)
			bt = null
			return
		bt.pos = p
		stats.ui_taps += 1
		_down(0, p)
	elif bt.f == 3:
		_up(0)
	elif bt.f >= 6:
		if not bt.hit and gt - swipe_t > 1.5:
			stats.dead_taps += 1
			_warn("A tap on '%s' didn't press it" % bt.text)
		bt = null


# ---------------------------------------------------------------- flight: player
func _set_st(s: String) -> void:
	st = s
	st_t = 0.0
	lock_tries = 0
	lock_wait = 0.0


func _player_flight(dt: float) -> void:
	var full = m.cargo_used() >= S.cap() * 0.92
	var hurt = m.hull < S.max_hull() * 0.35
	var done_here = sortie_t > 240.0 or (m.rocks.is_empty() and m.chunks.is_empty())
	if st != "home" and m.tut < 0 and (full or hurt or done_here):
		go_smelter = m.raw_in() > 10 and randf() < 0.35 and S.d.jobs.size() < 4 and not hurt
		dock_phase = 0
		_set_st("home")
	elif st != "home" and m.tut == 6:
		go_smelter = false
		dock_phase = 0
		_set_st("home")
	match st:
		"pick":
			_power(0.0)
			_up(1)
			if m.tut >= 0 and m.tut_rock != null and m.rocks.has(m.tut_rock):
				tgt = m.tut_rock
			else:
				var w = _pick_wreck() if randf() < 0.15 and m.tut < 0 else null
				if w != null:
					tgt = w
					_set_st("wreck")
					stats.wrecks_worked += 1
					return
				tgt = _pick_rock()
			if tgt == null:
				go_smelter = false
				dock_phase = 0
				_set_st("home")
				return
			scan_first = randf() < 0.85 or m.tut >= 0
			pos_jit = 0.0
			_set_st("approach")
		"approach":
			if not m.rocks.has(tgt):
				_set_st("collect")
				return
			var T = D.RT[tgt.t]
			var want = tgt.pos + (m.ship.pos - tgt.pos).normalized() * (tgt.r + T.c)
			var d = _fly_to(want, tgt.vel)
			if m.locked != tgt:
				_lock_rock(tgt, dt)
			elif d < 35.0:
				_set_st("mine")
			if st_t > 60.0:
				_warn("Couldn't reach and lock a rock within 60 s")
				_set_st("pick")
		"mine":
			if not m.rocks.has(tgt):
				if tgt.prog >= 100:
					stats.rocks += 1
				_power(0.0)
				_set_st("collect")
				return
			if m.locked != tgt:
				_power(0.0)
				_lock_rock(tgt, dt)
				return
			var T = D.RT[tgt.t]
			pos_jit = clampf(pos_jit + randf_range(-30, 30) * dt, -12, 12)
			var want = tgt.pos + (m.ship.pos - tgt.pos).normalized() * (tgt.r + T.c + pos_jit)
			_fly_to(want, tgt.vel)
			if scan_first and not tgt.scanned:
				_power(0.0)
				if st_t > 20.0:
					_warn("Scan didn't finish in 20 s at mining distance (%s, biome %s)" % [tgt.t, m.biome])
					scan_first = false
				return
			p_timer -= dt
			if p_timer <= 0:
				p_timer = 0.25
				var b = m.band_r(tgt)
				var aim = (b.x + b.y) / 2.0 if tgt.scanned else 50.0
				p_aim = clampf(m.P + (aim - tgt.S) * 0.012 + randf_range(-0.04, 0.04), 0.05, 1.0)
				var wn = float(tgt.get("warn", 0.0))
				if wn > 0.0 and wn < 0.35:
					p_aim = 0.05
			_power(p_aim)
			if st_t > 150.0:
				_warn("A %s rock took over 150 s to mine (prog %d%%)" % [tgt.t, int(tgt.prog)])
				_set_st("pick")
		"collect":
			_up(1)
			var near = null
			for c in m.chunks:
				if c.pos.distance_to(m.ship.pos) < 900 and not _near_well(c.pos) and (near == null or c.pos.distance_to(m.ship.pos) < near.pos.distance_to(m.ship.pos)):
					near = c
			if near == null or m.cargo_used() >= S.cap() or st_t > 25.0:
				_set_st("pick")
				return
			_fly_to(near.pos, Vector2.ZERO, 2.0)
		"wreck":
			if not m.wrecks.has(tgt) or st_t > 40.0 or m.cargo_used() >= S.cap():
				_power(0.0)
				_set_st("pick")
				return
			var p = m.near_plate(tgt)
			if p == null:
				_power(0.0)
				_set_st("pick")
				return
			var pw: Vector2 = m.w_world(tgt, p.lp)
			var dirv = (m.ship.pos - pw).normalized()
			if dirv == Vector2.ZERO:
				dirv = Vector2.DOWN
			_fly_to(pw + dirv * 54.0, Vector2.ZERO)
			if m.locked_w != tgt:
				_power(0.0)
				lock_wait -= dt
				if lock_wait <= 0.0:
					lock_wait = 0.5
					var sp = _scr(pw)
					if _tappable(sp):
						lock_tries += 1
						_tap(sp)
					if lock_tries > 6:
						_warn("Tapping a wreck plate on screen didn't lock the wreck")
						m.locked_w = tgt
			elif not tgt.scanned:
				_power(0.0)
			else:
				_power(0.0 if m.s_heat > 75 else 0.35)
		"home":
			_power(0.0)
			_up(1)
			_go_home(dt)


func _go_home(dt: float) -> void:
	var sta: Dictionary = D.STA[1] if go_smelter else D.STA[0]
	if dock_phase == 0:
		var best = 0
		var bd = -2.0
		var dir = (m.ship.pos - sta.pos).normalized()
		for i in 3:
			var dd = dir.dot(Vector2.from_angle(m.port_ang(i)))
			if dd > bd:
				bd = dd
				best = i
		dock_port = best
	var pp: Vector2 = m.port_pos(sta, dock_port)
	var axis = Vector2.from_angle(m.port_ang(dock_port))
	if m.beam != null:
		_stick(-axis * 0.12)
	elif dock_phase == 0:
		var stage = pp + axis * 170.0
		if _fly_to(stage, Vector2.ZERO, 1.0) < 45.0:
			dock_phase = 1
	else:
		var rel: Vector2 = m.ship.pos - pp
		var lat = rel.dot(axis.orthogonal())
		var v = -axis * 42.0 - axis.orthogonal() * lat * 1.5
		_stick(v / _ms())
		if rel.dot(axis) < -30.0 or absf(lat) > 120.0:
			dock_phase = 0
	if st_t > DOCK_GIVEUP:
		_warn("Couldn't dock at %s within %d s; docking directly to keep playing" % [sta.n, int(DOCK_GIVEUP)])
		_release_all()
		m.dock(sta)


func _pick_rock():
	var best = null
	var bs = -1.0
	var careful_vg = S.up("hull") < 2 and S.up("stab") < 1
	for r in m.rocks:
		if careful_vg and r.scanned and r.t == "vg":
			continue
		if _near_well(r.pos):
			continue
		var val = 0.0
		for k in D.OREK:
			val += float(r.units.get(k, 0)) * D.ORE[k].price
		var sc = (val + 1.0) / (r.pos.distance_to(m.ship.pos) + 250.0)
		if sc > bs:
			bs = sc
			best = r
	return best


func _pick_wreck():
	var best = null
	var bd = 1e9
	for w in m.wrecks:
		var p = m.near_plate(w)
		if p == null:
			continue
		var d = m.w_world(w, p.lp).distance_to(m.ship.pos)
		if d < 900 and d < bd:
			bd = d
			best = w
	return best


func _near_well(p: Vector2) -> bool:
	return m.well != null and typeof(m.well) == TYPE_DICTIONARY and m.well.has("pos") and p.distance_to(m.well.pos) < 320.0


func _lock_rock(r: Dictionary, dt: float) -> void:
	lock_wait -= dt
	if lock_wait > 0.0:
		return
	lock_wait = 0.5
	var sp = _scr(r.pos)
	if not _tappable(sp):
		return
	lock_tries += 1
	_tap(sp)
	if lock_tries > 6:
		_warn("Tapping a rock on screen didn't lock it")
		m.locked = r
		m.locked_w = null


# ---------------------------------------------------------------- flight: monkey
func _monkey_flight(dt: float) -> void:
	monkey_t -= dt
	if monkey_t > 0.0:
		return
	monkey_t = randf_range(0.05, 0.7)
	var vs = get_viewport().get_visible_rect().size
	var roll = randf()
	if roll < 0.3:
		_stick(Vector2.from_angle(randf() * TAU) * randf())
	elif roll < 0.45:
		_up(0)
	elif roll < 0.6:
		_power(randf())
	elif roll < 0.68:
		_up(1)
	elif roll < 0.85:
		if not m.rocks.is_empty() and randf() < 0.6:
			var r = m.rocks[randi() % m.rocks.size()]
			var sp = _scr(r.pos)
			if get_viewport().get_visible_rect().has_point(sp):
				_tap(sp)
				return
		_tap(Vector2(randf() * vs.x, randf() * vs.y))
	else:
		var keys = [KEY_W, KEY_A, KEY_S, KEY_D, KEY_Q, KEY_E, KEY_UP, KEY_LEFT]
		var k = keys[randi() % keys.size()]
		_key(k, true)
		release_q.append({"key": k, "f": randi_range(2, 60)})


func _monkey_swipe() -> void:
	swipe_t = gt
	var vs = get_viewport().get_visible_rect().size
	var a = Vector2(randf_range(40, vs.x - 40), randf_range(120, vs.y - 160))
	_down(0, a)
	_move(0, a + Vector2(0, randf_range(-260, 260)))
	release_q.append({"i": 0, "f": 2})


func _on_tow() -> void:
	if cur_style == "monkey" and st_t > 1.0 and randf() < 0.05:
		_tap(get_viewport().get_visible_rect().size / 2)


# ---------------------------------------------------------------- fingers
func _win(p: Vector2) -> Vector2:
	return get_viewport().get_final_transform() * p


func _scr(wp: Vector2) -> Vector2:
	return m.drawer.get_canvas_transform() * wp


func _tappable(sp: Vector2) -> bool:
	var vs = get_viewport().get_visible_rect().size
	return Rect2(12, 80, vs.x - 100, vs.y - 170).has_point(sp) and not m.tut_skip_rect.has_point(sp)


func _down(i: int, p: Vector2) -> void:
	if fingers.has(i):
		_up(i)
	var e = InputEventScreenTouch.new()
	e.index = i
	e.position = _win(p)
	e.pressed = true
	Input.parse_input_event(e)
	fingers[i] = p
	if i == 0:
		stick_down_f = frame


func _move(i: int, p: Vector2) -> void:
	if not fingers.has(i):
		_down(i, p)
		return
	var e = InputEventScreenDrag.new()
	e.index = i
	e.position = _win(p)
	e.relative = _win(p) - _win(fingers[i])
	Input.parse_input_event(e)
	fingers[i] = p


func _up(i: int) -> void:
	if not fingers.has(i):
		return
	var e = InputEventScreenTouch.new()
	e.index = i
	e.position = _win(fingers[i])
	e.pressed = false
	Input.parse_input_event(e)
	fingers.erase(i)


func _key(k: int, down: bool) -> void:
	var e = InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = down
	Input.parse_input_event(e)


func _release_all() -> void:
	for i in fingers.keys():
		_up(i)
	for q in release_q:
		if q.has("key"):
			_key(q.key, false)
	release_q.clear()


func _flush_releases() -> void:
	var keep = []
	for q in release_q:
		q.f -= 1
		if q.f > 0:
			keep.append(q)
		elif q.has("key"):
			_key(q.key, false)
		else:
			_up(q.i)
	release_q = keep


func _tap(sp: Vector2) -> void:
	if fingers.has(2):
		return
	stats.taps += 1
	_down(2, sp)
	release_q.append({"i": 2, "f": 2})


func _stick(inp: Vector2) -> void:
	if fingers.has(0):
		if m.stick == null and frame - stick_down_f >= 3:
			# the press landed on something (a rock, the power bar) instead of starting the stick
			_up(0)
			return
		_move(0, stick_o + inp.limit_length(1.0) * 55.0)
		return
	var o = _stick_origin()
	if o == null:
		return
	stick_o = o
	_down(0, o)


func _stick_origin():
	var vs = get_viewport().get_visible_rect().size
	var cands = [Vector2(95, vs.y - 230), Vector2(vs.x * 0.45, vs.y - 170), Vector2(95, vs.y * 0.55), Vector2(vs.x * 0.4, vs.y * 0.4)]
	var z: float = m.cam.zoom.x
	for c in cands:
		var clear = not m.tut_skip_rect.has_point(c)
		for r in m.rocks:
			if _scr(r.pos).distance_to(c) < (r.r + 20.0) * z:
				clear = false
				break
		if clear:
			return c
	_warn("Every spot the bot tried for the drag-to-fly finger was covered by a rock (a drag starting on a rock locks it instead of flying)")
	return null


func _power(p: float) -> void:
	var r: Rect2 = m.pwr_rect()
	# zero means a thumb pulled past the bottom of the bar, the way a player cuts power
	var y = r.end.y + 12.0 if p <= 0.0 else r.end.y - clampf(p, 0.0, 1.0) * r.size.y
	var pt = Vector2(r.get_center().x, y)
	if fingers.has(1):
		if fingers[1].distance_to(pt) > 0.5:
			_move(1, pt)
	elif absf(m.P - p) > 0.02 or (p <= 0.0 and m.P != 0.0):
		_down(1, pt)


func _ms() -> float:
	return 140.0 * (1.0 + 0.2 * S.up("thrust"))


func _fly_to(p: Vector2, vref: Vector2, gain := 1.2) -> float:
	var d: Vector2 = p - m.ship.pos
	_stick((vref + d * gain) / _ms())
	return d.length()


# ---------------------------------------------------------------- reporting
func _ctx() -> String:
	return "mode=%s st=%s biome=%s hull=%d/%d cargo=%d/%d credits=%d tut=%d style=%s" % [mode, st, m.biome, int(m.hull), int(S.max_hull()),
		m.cargo_used(), S.cap(), int(S.d.credits), m.tut, cur_style]


func _fail(msg: String) -> void:
	if not fails.has(msg):
		print("BOT FAIL %s | t=%.1f %s" % [msg, gt, _ctx()])
		_shot("FAIL")
	fails[msg] = fails.get(msg, 0) + 1


func _warn(msg: String) -> void:
	if not warns.has(msg):
		print("BOT WARN %s | t=%.1f %s" % [msg, gt, _ctx()])
	warns[msg] = warns.get(msg, 0) + 1


func _shot(tag: String) -> void:
	if shot_dir == "" or shots >= SHOT_MAX:
		return
	shots += 1
	var n = shots
	await RenderingServer.frame_post_draw
	var img = get_viewport().get_texture().get_image()
	if img != null:
		img.save_png("%s/%s_%s_s%d_%02d_%s.png" % [shot_dir, style, profile, seed_n, n, tag])


func _finish() -> void:
	set_process(false)
	_release_all()
	stats.contracts_done = int(S.d.done) - done0
	print("BOT REPORT seed=%d style=%s profile=%s minutes=%.1f" % [seed_n, style, profile, gt / 60.0])
	print("BOT REPORT stats %s" % JSON.stringify(stats))
	print("BOT REPORT biomes %s deaths %s" % [JSON.stringify(biomes_seen), JSON.stringify(deaths)])
	print("BOT REPORT economy credits %d -> %d, drill %d -> %d, upgrades %s" % [credits0, int(S.d.credits), drill0, int(S.d.drill), JSON.stringify(S.d.up)])
	for k in warns:
		print("BOT REPORT warn x%d %s" % [warns[k], k])
	for k in fails:
		print("BOT REPORT fail x%d %s" % [fails[k], k])
	print("BOT RESULT %s" % ("FAILED" if fails.size() > 0 else "PASSED"))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(S.PATH))
	get_tree().quit(1 if fails.size() > 0 else 0)
