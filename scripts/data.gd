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
	"lu": {"n": "Lumenite", "col": Color("5ee6ff"), "price": 30},
	"th": {"n": "Thrumstone", "col": Color("ff4fa3"), "price": 30},
	"ri": {"n": "Rimefrost", "col": Color("dff3ff"), "price": 16},
}
## Ore keys a rock can contain, rarest last.
const OREK := ["fe", "co", "ri", "th", "lu", "vg"]
const XTRA := {
	"sc": {"n": "Salvage scrap", "col": Color("8f969f"), "price": 8},
	"cp": {"n": "Salvaged component", "col": Color("4dffb5"), "price": 90},
	"rl": {"n": "Ancestor relic", "col": Color("f2dc8c"), "price": 160},
	"dc": {"n": "Data-core", "col": Color("9fe8ff"), "price": 0},
}
const ING := {
	"fi": {"n": "Ferrite ingot", "col": Color("e4dfd2"), "price": 14},
	"ci": {"n": "Corundite ingot", "col": Color("f6b25a"), "price": 40},
	"vi": {"n": "Voidglass crystal", "col": Color("c4b9ff"), "price": 120},
	"li": {"n": "Lumen lens", "col": Color("a8f4ff"), "price": 90},
	"ti": {"n": "Thrum core", "col": Color("ff8cc4"), "price": 80},
}
## Smeltable material. Rimefrost is not: it sublimates in a warm hold and is sold or delivered as is.
const RAW := ["fe", "co", "vg", "lu", "th", "sc"]
const REF := ["fi", "ci", "vi", "li", "ti"]
const ALL := ["fe", "co", "vg", "lu", "th", "ri", "sc", "cp", "rl", "fi", "ci", "vi", "li", "ti"]
const REFOF := {"fe": "fi", "co": "ci", "vg": "vi", "lu": "li", "th": "ti", "sc": "fi"}
var MAT = {}

# Rock classes: sweet spot c±w from the surface, stress band lo..hi, stress gain k, spikes/s, fracture damage.
const RT := {
	"fe": {"r": 34.0, "c": 80.0, "w": 30.0, "k": 50.0, "lo": 35.0, "hi": 72.0, "rate": 9.0, "spike": 0.0, "sp": 10.0, "fd": 25.0, "ff": 0.2},
	"co": {"r": 30.0, "c": 65.0, "w": 22.0, "k": 60.0, "lo": 42.0, "hi": 66.0, "rate": 7.5, "spike": 0.18, "sp": 14.0, "fd": 50.0, "ff": 0.3},
	"vg": {"r": 26.0, "c": 55.0, "w": 15.0, "k": 70.0, "lo": 50.0, "hi": 64.0, "rate": 6.5, "spike": 0.25, "sp": 18.0, "fd": 140.0, "ff": 0.8},
	# Lumenite: cut cold. Low, narrow band and slow stress build. Above the band the crystal crazes and sheds ore; at 100 it shatters.
	"lu": {"r": 28.0, "c": 70.0, "w": 22.0, "k": 30.0, "lo": 14.0, "hi": 30.0, "rate": 7.0, "spike": 0.0, "sp": 8.0, "fd": 18.0, "ff": 0.2, "craze": 1.3},
	# Thrumstone: the safe band breathes up and down (pa = amplitude, pp = period). Stress answers the laser fast (resp), so you can ride it.
	"th": {"r": 32.0, "c": 75.0, "w": 26.0, "k": 50.0, "lo": 42.0, "hi": 62.0, "rate": 8.5, "spike": 0.0, "sp": 10.0, "fd": 40.0, "ff": 0.3, "pa": 22.0, "pp": 8.0, "resp": 2.5},
	# Rimefrost: big, soft and forgiving, but it sublimates out of a warm hold.
	"ri": {"r": 36.0, "c": 85.0, "w": 32.0, "k": 45.0, "lo": 30.0, "hi": 76.0, "rate": 9.0, "spike": 0.0, "sp": 6.0, "fd": 15.0, "ff": 0.15},
}
## Seconds per unit of Rimefrost lost from the hold, by Cryo lining level (0 = never).
const SUBL := [18.0, 40.0, 110.0, 0.0]
const RANGE := 260.0
const SCT := [1.6, 1.1, 0.75, 0.75]
const SCR := [300.0, 400.0, 500.0, 500.0]
const VAC := [0.0, 70.0, 120.0, 180.0]

const UPS := [
	{"id": "laser", "n": "Mining laser", "c": [{"cr": 150, "fe": 20}, {"cr": 400, "fi": 10, "co": 8}, {"cr": 1000, "ci": 10, "li": 6}]},
	{"id": "stab", "n": "Core stabiliser", "c": [{"cr": 200, "fe": 15, "co": 5}, {"cr": 500, "ci": 10}, {"cr": 1200, "vi": 6, "ti": 6}]},
	{"id": "hold", "n": "Cargo hold", "c": [{"cr": 120, "fe": 25}, {"cr": 350, "fi": 15}, {"cr": 900, "ci": 10, "vi": 4}]},
	{"id": "hull", "n": "Hull plating", "c": [{"cr": 100, "fe": 30}, {"cr": 300, "fi": 20}, {"cr": 800, "ci": 12, "vi": 5}]},
	{"id": "thrust", "n": "Thrusters", "c": [{"cr": 180, "fe": 15, "co": 5}, {"cr": 600, "ci": 10, "vi": 3}]},
	{"id": "scan", "n": "Survey scanner", "c": [{"cr": 120, "fe": 15}, {"cr": 400, "co": 12}, {"cr": 900, "ci": 8, "li": 4}]},
	{"id": "scrape", "n": "Salvage scraper", "c": [{"cr": 150, "fe": 15}, {"cr": 450, "fi": 10}, {"cr": 1000, "ci": 8, "vi": 4}]},
	{"id": "vac", "n": "Ore vacuum", "c": [{"cr": 150, "fe": 15}, {"cr": 450, "fi": 12}, {"cr": 1000, "ci": 8, "vi": 5}]},
	{"id": "cryo", "n": "Cryo lining", "c": [{"cr": 200, "fi": 10, "ri": 10}, {"cr": 500, "ci": 6, "ri": 20}, {"cr": 1100, "li": 5, "ti": 5}]},
	{"id": "tune", "n": "Phase tuner", "c": [{"cr": 250, "th": 12}, {"cr": 650, "ti": 6, "ci": 4}]},
]

func up_desc(id: String, l: int) -> String:
	match id:
		"laser": return "Extraction speed +25%% (now +%d%%)" % (l * 25)
		"stab": return "Widens the safe stress band (now +%d each side)" % (l * 3)
		"hold": return "+15 units of hold space (now %d)" % (40 + l * 15)
		"hull": return "+25 max hull (now %d)" % (100 + l * 25)
		"thrust": return "+20%% top speed and handling (now +%d%%)" % (l * 20)
		"scan": return "Scans take %ss at up to %d m.%s" % [str(SCT[l]), int(SCR[l]), " Passive survey: nearby rocks scan themselves." if l >= 3 else " Level 3 adds a passive survey."]
		"scrape": return "Scrapes %d%% faster and sheds heat %d%% faster" % [l * 30, l * 30]
		"vac": return "Pulls loose ore toward your ship (reach now %d m)" % int(VAC[l])
		"cryo": return "Keeps Rimefrost frozen in your hold (%s)" % ("loses 1 unit every %ds" % int(SUBL[l]) if SUBL[l] > 0 else "no loss at all")
		"tune": return "Calms Thrumstone's breathing band (swing −%d%%) and shows where it is heading next" % (l * 35)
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
	"vb": {"n": "Voidbreaker", "col": Color("7a5cff"), "drill": 6},
}
const TRL := {
	"base": {"n": "Standard burn", "col": Color("ffab2e")},
	"pr": {"n": "Hearthfire gold", "col": Color("ffdc78"), "g": "pr", "t": 3},
	"fw": {"n": "Forge sparks", "col": Color("ff603c"), "g": "fw", "t": 3},
	"sl": {"n": "Starlight", "col": Color("8cc3ff"), "g": "sl", "t": 3},
	"choir": {"n": "Choir-touched", "col": Color("4dffb5"), "echoes": 20},
}
const SPECS := [
	{"id": "prSteady", "g": "pr", "t": 2, "n": "Steady lens", "d": "Stress spikes hit half as hard.", "c": {"cr": 500, "ci": 6}},
	{"id": "prMaster", "g": "pr", "t": 4, "n": "Master prospector's lens", "d": "+10% extraction speed and cleaner breaks.", "c": {"cr": 1400, "ci": 10, "vi": 6}},
	{"id": "fwCrucible", "g": "fw", "t": 2, "n": "Warden's crucible", "d": "+5% yield on every smelt.", "c": {"cr": 500, "fi": 12}},
	{"id": "fwBanked", "g": "fw", "t": 4, "n": "Banked fires", "d": "Every smelt finishes in half the time.", "c": {"cr": 1400, "ci": 10, "vi": 6}},
	{"id": "slWard", "g": "sl", "t": 2, "n": "Ancestor's ward", "d": "Once per sortie, a killing blow leaves you on 1 hull.", "c": {"cr": 600, "ci": 6}},
	{"id": "slDrive", "g": "sl", "t": 4, "n": "Lodge drive", "d": "+15% top speed, and a full hold barely slows you.", "c": {"cr": 1400, "ci": 10, "vi": 6}},
]
# ---- Biomes. Each drill stage finished unlocks the next one. flav = share of rock clusters given over to a class.
const BIOME_ORDER := ["hearth", "rime", "thrum", "glass", "grave", "maw"]
const BIOMES := {
	"hearth": {"n": "The Hearthward", "col": Color("ffab2e"), "stage": 0, "hz": "", "flav": {}, "vg": 1.0, "rocks": 1.0, "wrecks": 1.0,
		"neb": [Color("1b6f86"), Color("5a2a9e"), Color("7a2414")], "ruins": [0, 1, 2], "dust": Color(0.94, 0.9, 0.83, 0.22),
		"d": "Home space in the Hold's warm haze. Ferrite and Corundite, with Voidglass at the fringe. No hazards."},
	"rime": {"n": "Rimeveil", "col": Color("dff3ff"), "stage": 1, "hz": "cold", "flav": {"ri": 0.85}, "vg": 0.6, "rocks": 1.0, "wrecks": 0.7,
		"neb": [Color("6f9fc4"), Color("26476e"), Color("b8d3ea")], "ruins": [2, 1], "dust": Color(0.9, 0.96, 1.0, 0.45),
		"d": "Pale fog and drifting ice, rich in Rimefrost. The cold slows your engines and your scraper's cooling, but keeps Rimefrost frozen twice as long."},
	"thrum": {"n": "Thrumfield", "col": Color("ff4fa3"), "stage": 2, "hz": "wave", "flav": {"th": 0.75}, "vg": 0.8, "rocks": 1.0, "wrecks": 0.8,
		"neb": [Color("8a1f5c"), Color("3b1a6b"), Color("c23c7a")], "ruins": [0, 1], "dust": Color(1.0, 0.7, 0.85, 0.25),
		"d": "Thrumstone country. Resonance waves sweep the field every half minute and jolt every rock they cross. Ease off when one is coming."},
	"glass": {"n": "Glasswaste", "col": Color("5ee6ff"), "stage": 3, "hz": "glare", "flav": {"lu": 0.75}, "vg": 1.0, "rocks": 1.0, "wrecks": 0.8,
		"neb": [Color("1a8a9e"), Color("1f3f8a"), Color("6fd6e8")], "ruins": [1, 2], "dust": Color(0.7, 0.95, 1.0, 0.3),
		"d": "Lumenite spires refract the starlight. The glare halves your scanner's reach and slows every scan."},
	"grave": {"n": "The Ancestor Grave", "col": Color("4dffb5"), "stage": 4, "hz": "warden", "flav": {}, "vg": 1.0, "rocks": 0.5, "wrecks": 2.6,
		"neb": [Color("1c5a46"), Color("2a2a52"), Color("4a3a1c")], "ruins": [0, 1, 2], "dust": Color(0.75, 1.0, 0.85, 0.25),
		"d": "A graveyard of ancestral ships, full of salvage and Ancestor relics. Warden pylons still sweep it with killing beams. Learn their rhythm."},
	"maw": {"n": "Voidmaw", "col": Color("a46bff"), "stage": 5, "hz": "well", "flav": {"th": 0.2, "lu": 0.2}, "vg": 3.0, "rocks": 1.1, "wrecks": 0.8,
		"neb": [Color("3a1470"), Color("12082e"), Color("6a2aa0")], "ruins": [0, 2], "dust": Color(0.8, 0.65, 1.0, 0.25),
		"d": "Bent starlight around a gravity well. Voidglass everywhere. The well drags your ship and loose ore toward its heart, and its heart kills."},
}

# ---- The deep-void drill, raised beside the Hold one stage at a time.
const DRILL_POS := Vector2(-380, 300)
const DRILL := [
	{"n": "Foundation", "d": "Anchor a platform to the Hold's bedrock.", "c": {"cr": 600, "fi": 20, "sc": 30}},
	{"n": "Lattice frame", "d": "Raise the frame that will carry the bit.", "c": {"cr": 1200, "fi": 30, "ci": 10, "ri": 20}},
	{"n": "Resonator crown", "d": "Thrum cores tune the bit to the void's frequency.", "c": {"cr": 2000, "ci": 15, "ti": 8}},
	{"n": "Lens array", "d": "Lumen lenses focus the cutting light.", "c": {"cr": 3000, "li": 10, "vi": 6}},
	{"n": "Rune-core", "d": "Ancestor relics wake the old runes. The drill remembers what it is for.", "c": {"cr": 4500, "rl": 6, "ci": 20, "li": 8, "ti": 8}},
	{"n": "Ignition", "d": "Feed it Voidglass and relics, and fire the drill into the deep.", "c": {"cr": 8000, "vi": 15, "rl": 10}},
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
