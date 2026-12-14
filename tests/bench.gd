extends Node
## Frame-time benchmark at phone resolution. Args after --: opts=noglow,nohdr,nonebula,nograin  secs=6
var m
var t := 0.0
var frames := []
var opts := []
var secs := 6.0
var r = null
var proc_acc := 0.0
func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv = a.split("=")
		if kv[0] == "opts" and kv.size() > 1: opts = kv[1].split(",")
		if kv[0] == "secs": secs = float(kv[1])
	S.PATH = "user://bench.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(S.PATH))
	S.load_save()
	S.d["tut_done"] = true
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	seed(5)
	m = load("res://scenes/main.tscn").instantiate()
	add_child(m)
func _process(dt: float) -> void:
	t += dt
	if t < 0.3:
		return
	if m.docked:
		m.launch()
		if "noglow" in opts:
			for c in m.get_children():
				if c is WorldEnvironment: c.queue_free()
		if "nohdr" in opts: get_viewport().use_hdr_2d = false
		if "nograin" in opts:
			for c in m.get_children():
				if c is CanvasLayer and c.layer == 20: c.visible = false
		if "nonebula" in opts: m.drawer.nebulae = []
		var c0 = m.ship.pos
		r = m.make_rock("th", c0 + Vector2(0, -130), {"th": 0.7}, 0.15, 12)
		r.scanned = true
		m.rocks.append(r)
		for i in 8:
			m.rocks.append(m.make_rock(["lu", "ri", "fe", "co"][i % 4], c0 + Vector2.from_angle(i * 0.8) * 260, {["lu", "ri", "fe", "co"][i % 4]: 0.7}, 0.2, 10))
		m.locked = r
		return
	if m.rocks.has(r):
		m.ship.pos = r.pos + Vector2(0, r.r + 75)
		m.ship.vel = Vector2(0, -30)
		m.P = 0.5
		r.prog = minf(r.prog, 50)
	if t > 1.5:
		frames.append(dt)
		proc_acc += Performance.get_monitor(Performance.TIME_PROCESS)
	if t > 1.5 + secs:
		var s = 0.0
		for f in frames: s += f
		frames.sort()
		print("BENCH %-28s avg %.2f ms  p95 %.2f ms  draw calls %d  prims %d" % [",".join(opts) if opts.size() else "baseline", s / frames.size() * 1000, frames[int(frames.size() * 0.95)] * 1000,
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])
		print("BENCH   process (game logic) avg %.2f ms  nodes %d  fx children %d" % [proc_acc / frames.size() * 1000, Performance.get_monitor(Performance.OBJECT_NODE_COUNT), m.fx.get_child_count()])
		get_tree().quit()
