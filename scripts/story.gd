extends RefCounted
## Story systems: the Log, transmissions, echo-stones, data-cores and story contracts.
## All text lives in lore.gd; this file only decides when it reaches the player.

const L = preload("res://scripts/lore.gd")
const BIOME_ENTRY := {"rime": "w_rime", "thrum": "w_thrumfield", "glass": "w_glass", "grave": "w_grave", "maw": "w_maw"}

var g  # main.gd
var echoes = []        # echo-stones in this sector: {id, pos, ang, sc, heard}
var dc_dropped = false # at most one data-core per sector
var heart_sc = 0.0     # progress of the Voidmaw heart scan

# ---------------------------------------------------------------- the Log and transmissions
func has(id: String) -> bool:
	return id in S.d.codex

## Adds an entry to the Log. Returns true if it was new.
func unlock(id: String) -> bool:
	if id in S.d.codex or not L.CODEX.has(id):
		return false
	S.d.codex.append(id)
	return true

## Queues a transmission (once ever) and unlocks the Log entries it carries. Shown at the next dock.
func tell(id: String) -> void:
	if id in S.d.told or not L.TX.has(id):
		return
	S.d.told.append(id)
	S.d.inbox.append(id)
	for c in L.TX[id].get("codex", []):
		unlock(c)

func brann_light() -> float:
	return 0.35 + 0.65 * clampf(float(S.d.drill) / 6.0, 0.0, 1.0)

func echoes_heard(b := "") -> int:
	var n = 0
	for id in S.d.codex:
		if L.CODEX[id].cat == "echo" and (b == "" or L.CODEX[id].get("b", "") == b):
			n += 1
	return n

# ---------------------------------------------------------------- hooks from the game
func on_launch(biome: String) -> void:
	echoes.clear()
	dc_dropped = false
	heart_sc = 0.0
	if BIOME_ENTRY.has(biome):
		unlock(BIOME_ENTRY[biome])
	if not biome in L.ECHO_BIOMES:
		return
	var unheard = L.echoes_of(biome).filter(func(id): return not has(id))
	var n = mini(2, unheard.size())
	unheard.shuffle()
	for i in n:
		_place_echo(unheard[i])

func _place_echo(id: String) -> void:
	for tries in 40:
		var p = Vector2.from_angle(randf() * TAU) * randf_range(650, 1800)
		var ok = p.distance_to(D.STA[1].pos) > 400 and p.distance_to(D.DRILL_POS) > 250
		for r in g.rocks:
			if r.home.distance_to(p) < r.r + 90:
				ok = false
				break
		if g.well != null and p.distance_to(g.well.pos) < 450:
			ok = false
		if ok:
			echoes.append({"id": id, "pos": p, "ang": randf() * TAU, "sc": 0.0, "heard": false})
			return

func on_dock_hold() -> Array:
	var notes = []
	if not "intro" in S.d.told and S.d.get("tut_done", false):
		tell("intro")
		tell("intro_brann")
	for id in S.d.dc_pending:
		if unlock(id):
			notes.append("Data-core decoded: \"%s\". It's in your Log." % L.CODEX[id].n)
	S.d.dc_pending = []
	if notes.size() > 0:
		tell("first_dc")
	for q in active_quests():
		if q.kind == "give" and int(S.d.stores.get(q.k, 0)) >= q.need:
			S.d.stores[q.k] -= q.need
			notes.append(complete_quest(q))
	return notes

func on_drill_stage(stage: int) -> void:
	for id in L.STAGE_TX.get(stage, []):
		tell(id)

func on_pickup(t: String) -> void:
	if t == "rl":
		tell("first_relic")

## Called when a wreck's component plate breaks loose. Returns true if a data-core drops instead.
func wants_datacore() -> bool:
	if dc_dropped:
		return false
	var left = L.DATACORES.filter(func(id): return not has(id) and not id in S.d.dc_pending)
	if left.is_empty():
		return false
	var needed = false
	for q in active_quests():
		if q.kind == "dc" and q.b == g.biome:
			needed = true
	if needed or randf() < 0.35:
		dc_dropped = true
		return true
	return false

func pick_datacore() -> void:
	var left = L.DATACORES.filter(func(id): return not has(id) and not id in S.d.dc_pending)
	if left.is_empty():
		return
	S.d.dc_pending.append(left[0])
	g.core("Data-core recovered. It will be decoded when you dock at the Hold.")
	A.play("scan_done", -2.0, 0.8)
	quest_event("dc", g.biome)

# ---------------------------------------------------------------- per-frame: echo-stones and the heart scan
func update(dt: float) -> void:
	var sp: float = g.ship.vel.length()
	for e in echoes:
		if e.heard:
			continue
		var d: float = g.ship.pos.distance_to(e.pos)
		if d < 120 and sp < 45:
			e.sc += dt / 2.5
			if e.sc >= 1.0:
				_hear(e)
		else:
			e.sc = maxf(0.0, e.sc - dt * 0.5)
	if g.hz == "well" and g.well != null and quest_active("heart"):
		var d = g.ship.pos.distance_to(g.well.pos)
		if d < 240 and sp < 60:
			heart_sc += dt / 4.0
			if heart_sc >= 1.0:
				heart_sc = 0.0
				quest_event("heart", "maw")
		else:
			heart_sc = maxf(0.0, heart_sc - dt * 0.4)

func _hear(e: Dictionary) -> void:
	e.heard = true
	var first = echoes_heard() == 0
	unlock(e.id)
	var b: String = L.CODEX[e.id].b
	S.d.credits += 60
	S.d.rep.sl += 2
	A.play("scan_done", -1.0, 0.6)
	g.fx.ring(e.pos, 20.0, 160.0, D.MINT, 0.9)
	g.buzz(30)
	g.floats.append({"pos": e.pos + Vector2(0, -40), "t": "Echo heard · +60 cr", "l": 1.5})
	g.core("\"%s\"" % L.CODEX[e.id].t)
	if first:
		tell("first_echo")
	quest_event("echo", b)
	if echoes_heard(b) == L.echoes_of(b).size():
		S.d.rep.sl += 6
		tell("set_done")
	if echoes_heard() == 20:
		tell("all_echoes")
	S.persist()

# ---------------------------------------------------------------- story contracts
func quest_id(q: Dictionary) -> String:
	return "q%d" % q.act

func active_quests() -> Array:
	return L.QUESTS.filter(func(q): return int(S.d.drill) >= q.act and not quest_id(q) in S.d.quest_done)

func quest_active(kind: String) -> bool:
	for q in active_quests():
		if q.kind == kind:
			return true
	return false

func quest_prog(q: Dictionary) -> int:
	if q.kind == "give":
		return mini(q.need, int(S.d.stores.get(q.k, 0)) + int(g.cargo.get(q.k, 0)))
	return int(S.d.quest.get(quest_id(q), 0))

func quest_event(kind: String, b: String) -> void:
	for q in active_quests():
		if q.kind != kind or q.get("b", "") != b:
			continue
		var id = quest_id(q)
		S.d.quest[id] = int(S.d.quest.get(id, 0)) + 1
		if S.d.quest[id] >= q.need:
			g.core(complete_quest(q))
		else:
			g.core("Story: %s, %d of %d." % [q.n, S.d.quest[id], q.need])
	S.persist()

func complete_quest(q: Dictionary) -> String:
	S.d.quest_done.append(quest_id(q))
	S.d.credits += q.cr
	S.d.rep[q.rep[0]] += q.rep[1]
	tell(q.tx)
	A.play("contract")
	return "Story contract complete: %s. +%d cr. %s has more to say at the Hold." % [q.n, q.cr, L.WHO[q.who].n.split(" ")[-1]]
