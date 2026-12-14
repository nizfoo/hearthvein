extends Node
## Static game data: materials, rock classes, upgrades, guilds. Everything tunable lives here.

# --- Palette (see the style frames) ---
const VOID := Color("06070a")
const BASALT := Color("17140f")
const STEEL := Color("262a30")
const OLD_BRASS := Color("3b2f1d")
const BRASS := Color("c99b4a")
const INK := Color("efe6d4")
const DIM := Color("a99c84")
const AMBER := Color("ffab2e")
const VIOLET := Color("a46bff")
const MINT := Color("4dffb5")
const CYAN := Color("38e1ff")
const RED := Color("ff3d2e")
const WHITE_HOT := Color("fff4e4")

## HDR version of a colour, so the glow pass picks it up.
func glow(c: Color, k: float = 2.0, a: float = -1.0) -> Color:
	return Color(c.r * k, c.g * k, c.b * k, c.a if a < 0.0 else a)

const ORE := {
	"fe": {"n": "Ferrite", "col": Color("a8a396"), "price": 6},
	"co": {"n": "Corundite", "col": Color("e0902e"), "price": 18},
	"vg": {"n": "Voidglass", "col": Color("a46bff"), "price": 55},
}
const XTRA := {
	"sc": {"n": "Salvage scrap", "col": Color("8f969f"), "price": 8},
	"cp": {"n": "Salvaged component", "col": Color("4dffb5"), "price": 90},
}
const ING := {
	"fi": {"n": "Ferrite ingot", "col": Color("e4dfd2"), "price": 14},
	"ci": {"n": "Corundite ingot", "col": Color("f6b25a"), "price": 40},
	"vi": {"n": "Voidglass crystal", "col": Color("c4b9ff"), "price": 120},
}
const RAW := ["fe", "co", "vg", "sc"]
const REF := ["fi", "ci", "vi"]
const ALL := ["fe", "co", "vg", "sc", "cp", "fi", "ci", "vi"]
const REFOF := {"fe": "fi", "co": "ci", "vg": "vi", "sc": "fi"}
var MAT := {}

# Rock classes: sweet spot c±w from the surface, stress band lo..hi, stress gain k, spikes/s, fracture damage.
const RT := {
	"fe": {"r": 34.0, "c": 80.0, "w": 30.0, "k": 50.0, "lo": 35.0, "hi": 72.0, "rate": 9.0, "spike": 0.0, "sp": 10.0, "fd": 25.0, "ff": 0.2},
	"co": {"r": 30.0, "c": 65.0, "w": 22.0, "k": 60.0, "lo": 42.0, "hi": 66.0, "rate": 7.5, "spike": 0.18, "sp": 14.0, "fd": 50.0, "ff": 0.3},
	"vg": {"r": 26.0, "c": 55.0, "w": 15.0, "k": 70.0, "lo": 50.0, "hi": 64.0, "rate": 6.5, "spike": 0.35, "sp": 18.0, "fd": 140.0, "ff": 0.8},
}
const RANGE := 260.0
const SCT := [1.6, 1.1, 0.75, 0.75]
const SCR := [300.0, 400.0, 500.0, 500.0]
const VAC := [0.0, 70.0, 120.0, 180.0]

const UPS := [
	{"id": "laser", "n": "Mining laser", "c": [{"cr": 150, "fe": 20}, {"cr": 400, "fi": 10, "co": 8}, {"cr": 1000, "ci": 10, "vi": 6}]},
	{"id": "stab", "n": "Core stabiliser", "c": [{"cr": 200, "fe": 15, "co": 5}, {"cr": 500, "ci": 10}, {"cr": 1200, "ci": 8, "vi": 8}]},
	{"id": "hold", "n": "Cargo hold", "c": [{"cr": 120, "fe": 25}, {"cr": 350, "fi": 15}, {"cr": 900, "ci": 10, "vi": 4}]},
	{"id": "hull", "n": "Hull plating", "c": [{"cr": 100, "fe": 30}, {"cr": 300, "fi": 20}, {"cr": 800, "ci": 12, "vi": 5}]},
	{"id": "thrust", "n": "Thrusters", "c": [{"cr": 180, "fe": 15, "co": 5}, {"cr": 600, "ci": 10, "vi": 3}]},
	{"id": "scan", "n": "Survey scanner", "c": [{"cr": 120, "fe": 15}, {"cr": 400, "co": 12}, {"cr": 900, "ci": 8, "vi": 4}]},
	{"id": "scrape", "n": "Salvage scraper", "c": [{"cr": 150, "fe": 15}, {"cr": 450, "fi": 10}, {"cr": 1000, "ci": 8, "vi": 4}]},
	{"id": "vac", "n": "Ore vacuum", "c": [{"cr": 150, "fe": 15}, {"cr": 450, "fi": 12}, {"cr": 1000, "ci": 8, "vi": 5}]},
]

func up_desc(id: String, l: int) -> String:
	match id:
		"laser": return "Extraction speed +25%% (now +%d%%)" % (l * 25)
		"stab": return "Widens the safe stress band (now +%d each side)" % (l * 3)
		"hold": return "+15 units of hold space (now %d)" % (30 + l * 15)
		"hull": return "+25 max hull (now %d)" % (100 + l * 25)
		"thrust": return "+20%% top speed and handling (now +%d%%)" % (l * 20)
		"scan": return "Scans take %ss at up to %d m.%s" % [str(SCT[l]), int(SCR[l]), " Passive survey: nearby rocks scan themselves." if l >= 3 else " Level 3 adds a passive survey."]
		"scrape": return "Scrapes %d%% faster and sheds heat %d%% faster" % [l * 30, l * 30]
		"vac": return "Pulls loose ore toward your ship (reach now %d m)" % int(VAC[l])
	return ""

const METH := [
	{"id": "quick", "n": "Quick burn", "y": 0.6, "t": 45.0, "fee": 0, "d": "Hot and wasteful. Done before you are back from the field."},
	{"id": "std", "n": "Guild standard", "y": 0.8, "t": 180.0, "fee": 1, "d": "The honest middle road."},
	{"id": "anc", "n": "Ancestral slow-fire", "y": 0.95, "t": 600.0, "fee": 2, "d": "Banked coals and patience. Almost nothing lost."},
]
func meth(id: String) -> Dictionary:
	for m in METH:
		if m.id == id: return m
	return METH[0]

const STA := [
	{"id": "hold", "pos": Vector2(0, 0), "n": "Hearthvein Hold", "col": Color("ffab2e")},
	{"id": "smelt", "pos": Vector2(1250, -850), "n": "Emberdeep Smelter", "col": Color("ff5a3c")},
]
const PORT_R := 114.0
const SPIN := 0.05

const GUILDS := {
	"pr": {"n": "Prospectors' Guild", "col": Color("ffab2e"), "d": "Miners. They pay for ore and for clean, brave extraction."},
	"fw": {"n": "Furnace Wardens", "col": Color("ff5a3c"), "d": "Keepers of the Emberdeep furnaces. They pay for ingots and patient smelting."},
	"sl": {"n": "Starfarers' Lodge", "col": Color("7fb2e5"), "d": "Surveyors and fringe-runners. They pay for scans, salvage and risky runs."},
}
const TIERS := [0, 20, 50, 100, 180]
const TNAME := ["Outsider", "Associate", "Trusted", "Oathsworn", "Honoured"]
const LIV := {
	"base": {"n": "Prospector tan", "col": Color("cdb68a")},
	"pr": {"n": "Guild brass", "col": Color("e8b84e"), "g": "pr", "t": 1},
	"fw": {"n": "Ember red", "col": Color("c9583a"), "g": "fw", "t": 1},
	"sl": {"n": "Void slate", "col": Color("93a9bf"), "g": "sl", "t": 1},
}
const TRL := {
	"base": {"n": "Standard burn", "col": Color("ffab2e")},
	"pr": {"n": "Hearthfire gold", "col": Color("ffdc78"), "g": "pr", "t": 3},
	"fw": {"n": "Forge sparks", "col": Color("ff603c"), "g": "fw", "t": 3},
	"sl": {"n": "Starlight", "col": Color("8cc3ff"), "g": "sl", "t": 3},
}
const SPECS := [
	{"id": "prSteady", "g": "pr", "t": 2, "n": "Steady lens", "d": "Stress spikes hit half as hard.", "c": {"cr": 500, "ci": 6}},
	{"id": "prMaster", "g": "pr", "t": 4, "n": "Master prospector's lens", "d": "+10% extraction speed and cleaner breaks.", "c": {"cr": 1400, "ci": 10, "vi": 6}},
	{"id": "fwCrucible", "g": "fw", "t": 2, "n": "Warden's crucible", "d": "+5% yield on every smelt.", "c": {"cr": 500, "fi": 12}},
	{"id": "fwBanked", "g": "fw", "t": 4, "n": "Banked fires", "d": "Every smelt finishes in half the time.", "c": {"cr": 1400, "ci": 10, "vi": 6}},
	{"id": "slWard", "g": "sl", "t": 2, "n": "Ancestor's ward", "d": "Once per sortie, a killing blow leaves you on 1 hull.", "c": {"cr": 600, "ci": 6}},
	{"id": "slDrive", "g": "sl", "t": 4, "n": "Lodge drive", "d": "+15% top speed, and a full hold barely slows you.", "c": {"cr": 1400, "ci": 10, "vi": 6}},
]
const WNAMES := ["Derelict hauler", "Gutted prospector", "Lost survey skiff", "Broken ore barge", "Burnt-out tug"]
const CELL := 18.0

var font_body: Font
var font_head: Font

func _ready() -> void:
	for k in ORE: MAT[k] = ORE[k]
	for k in XTRA: MAT[k] = XTRA[k]
	for k in ING: MAT[k] = ING[k]
	font_body = load("res://fonts/ChakraPetch-SemiBold.ttf")
	font_head = load("res://fonts/SairaCondensed-Bold.ttf")
	if font_body == null: font_body = ThemeDB.fallback_font
	if font_head == null: font_head = font_body
