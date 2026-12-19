extends Node
## Persistent progress. One JSON file in the user data folder.

var PATH = "user://hearthvein_save.json"
var d = {}

func defaults() -> Dictionary:
	return {
		"credits": 0,
		"stores": {"fe": 0, "co": 0, "vg": 0, "lu": 0, "th": 0, "ri": 0, "sc": 0, "cp": 0, "rl": 0, "fi": 0, "ci": 0, "vi": 0, "li": 0, "ti": 0},
		"up": {"laser": 0, "stab": 0, "hold": 0, "hull": 0, "thrust": 0, "scan": 0, "scrape": 0, "vac": 0, "cryo": 0, "tune": 0},
		"hull": 100.0,
		"runs": 0, "mined": 0, "done": 0, "intro": false,
		"jobs": [],
		"rep": {"pr": 0, "fw": 0, "sl": 0},
		"offers": {},
		"active": [],
		"cos": {"liv": "base", "trl": "base"},
		"spec": {},
		"drill": 0, "drill_paid": {}, "biome": "hearth",
		"track": [],
		"codex": [], "told": [], "inbox": [], "quest": {}, "quest_done": [], "dc_pending": [],
		"cargo": {}, "at": "hold",
	}

func _ready() -> void:
	load_save()

func load_save() -> void:
	d = defaults()
	if not FileAccess.file_exists(PATH):
		return
	var f = FileAccess.open(PATH, FileAccess.READ)
	if f == null:
		return
	var j = JSON.parse_string(f.get_as_text())
	if typeof(j) != TYPE_DICTIONARY:
		return
	for k in j:
		if d.has(k) and typeof(d[k]) == TYPE_DICTIONARY and typeof(j[k]) == TYPE_DICTIONARY and k != "offers" and k != "spec":
			for kk in j[k]:
				d[k][kk] = j[k][kk]
		else:
			d[k] = j[k]
	# JSON brings numbers back as floats; every field the defaults hold as an int comes back as an int.
	var base = defaults()
	for k in base:
		if typeof(base[k]) == TYPE_INT and typeof(d.get(k)) == TYPE_FLOAT:
			d[k] = int(d[k])
	for kk in d.drill_paid:
		d.drill_paid[kk] = int(d.drill_paid[kk])
	d.drill = int(d.drill)
	for grp in ["stores", "up", "rep"]:
		for kk in d[grp]:
			d[grp][kk] = int(d[grp][kk])
	d.credits = int(d.credits)

func persist() -> void:
	var f = FileAccess.open(PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(d))

func up(id: String) -> int:
	return int(d.up.get(id, 0))

func spec(id: String) -> bool:
	return bool(d.spec.get(id, false))

func cap() -> int:
	return 40 + 15 * up("hold")

func max_hull() -> float:
	return 100.0 + 25.0 * up("hull")

func now() -> float:
	return Time.get_unix_time_from_system()
