extends Node
## Walks the whole story arc and checks every hook fires. With a display it also saves screenshots to /tmp/story_*.png.
var m
var fails := 0
var shots := false

func _ready() -> void:
	S.PATH = "user://story_test.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(S.PATH))
	S.load_save()
	S.d["tut_done"] = true
	S.d.runs = 2
	S.d.up.hull = 3
	shots = DisplayServer.get_name() != "headless"
	m = load("res://scenes/main.tscn").instantiate()
	add_child(m)
	m.title.visible = false
	await get_tree().create_timer(0.3).timeout
	await _run()
	print("STORY TEST %s" % ("PASSED" if fails == 0 else "FAILED (%d)" % fails))
	get_tree().quit(fails)

func _check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok: fails += 1

func _shot(n: String) -> void:
	if shots:
		await get_tree().process_frame
		await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png("/tmp/story_%s.png" % n)

func _sim(secs: float) -> void:
	var n = int(secs * 30)
	for i in n:
		m.story.update(1.0 / 30.0)

func _dock_hold() -> void:
	if not m.docked:
		m.dock(D.STA[0])
	else:
		m.ui.open_station()

func _launch(b: String) -> void:
	m.ui.close_station()
	S.d.biome = b
	m.docked = true
	m.launch()

func _finish_stage() -> void:
	var st: int = int(S.d.drill)
	for k in D.DRILL[st].c:
		if k == "cr":
			S.d.credits += D.DRILL[st].c[k]
		else:
			S.d.stores[k] += D.DRILL[st].c[k]
	m.ui._contribute()

func _run() -> void:
	# prologue
	m.launch()
	_dock_hold()
	_check("intro" in S.d.told and S.d.inbox.size() == 2, "first dock queues Hilde's intro and Brann's whisper")
	await _shot("tx")
	S.d.inbox.clear()
	m.ui._show_inbox()
	# act I
	_finish_stage()
	_check(S.d.drill == 1 and "act1" in S.d.told and "act1_oskar" in S.d.told, "Foundation built: act I transmissions queued")
	_check(m.story.active_quests().size() == 1 and m.story.active_quests()[0].n == "Echoes in the ice", "story contract 'Echoes in the ice' is offered")
	S.d.inbox.clear()
	m.ui._show_inbox()
	m.ui.tab = "contracts"
	m.ui.render()
	await _shot("jobs")
	_launch("rime")
	_check(m.story.echoes.size() == 2 and "w_rime" in S.d.codex, "Rimeveil: two echo-stones placed, place entry unlocked")
	var e0 = m.story.echoes[0]
	m.ship.pos = e0.pos + Vector2(0, 80)
	m.ship.vel = Vector2.ZERO
	_sim(1.0)
	await _shot("echo")
	_sim(2.0)
	_check(e0.heard and e0.id in S.d.codex and "first_echo" in S.d.told, "holding still beside a stone hears its echo")
	var e1 = m.story.echoes[1]
	m.ship.pos = e1.pos + Vector2(0, 80)
	_sim(3.0)
	_check("q1" in S.d.quest_done and "q1_done" in S.d.told, "second echo completes 'Echoes in the ice'")
	# act II: data-core in Thrumfield
	m.docked = true
	_finish_stage()
	_launch("thrum")
	_check(m.story.wants_datacore(), "Thrumfield: the story contract guarantees a data-core drop")
	m.story.pick_datacore()
	_check("q2" in S.d.quest_done and S.d.dc_pending.size() == 1, "recovering it completes 'The lost crew'; decoding waits for the Hold")
	_dock_hold()
	_check("d_1" in S.d.codex and "first_dc" in S.d.told, "docking decodes the data-core into the Log")
	# act III and IV: hand-overs
	_finish_stage()
	S.d.stores.li += 6
	m.ui.close_station()
	m.docked = false
	_dock_hold()
	_check("q3" in S.d.quest_done, "six Lumen lenses handed over complete 'Light-writing'")
	_finish_stage()
	S.d.stores.rl += 3
	m.ui.close_station()
	m.docked = false
	_dock_hold()
	_check("q4" in S.d.quest_done, "three relics handed over complete 'What the dead carry'")
	# act V: the heart
	_finish_stage()
	_check("act5" in S.d.told and "w_deepfire" in S.d.codex, "Rune-core built: Oskar's confession and the Deepfire entry")
	_launch("maw")
	m.ship.pos = m.well.pos + Vector2(200, 0)
	m.ship.vel = Vector2.ZERO
	_sim(4.5)
	_check("q5" in S.d.quest_done, "holding near the Voidmaw's heart completes the final story contract")
	m.docked = true
	_finish_stage()
	_check(S.d.drill == 6 and "finale" in S.d.told and "finale_brann" in S.d.told, "Ignition: the finale plays")
	_check(is_equal_approx(m.story.brann_light(), 1.0), "Old Brann at full light")
	m.ui.close_station()
	m.docked = false
	_dock_hold()
	await _shot("finale")
	S.d.inbox.clear()
	m.ui._show_inbox()
	m.ui.tab = "log"
	m.ui.render()
	await _shot("log")
	print("Log: %d of %d entries, %d transmissions heard" % [S.d.codex.size(), m.story.L.CODEX.size(), S.d.told.size()])
