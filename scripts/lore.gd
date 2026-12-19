extends RefCounted
## Every line of story in the game. Edit freely: ids are what the code uses; text is what players read.
## Canon lives in the "Hearthvein story bible" doc; keep the two in step.

# ---------------------------------------------------------------- cast
const WHO := {
	"hilde": {"n": "Forewoman Hilde Brannock", "role": "Prospectors' Guild", "col": Color("ffab2e")},
	"oskar": {"n": "Smith-Warden Oskar Vell", "role": "Furnace Wardens", "col": Color("ff5a3c")},
	"sela": {"n": "Navigator Sela Wyn", "role": "Starfarers' Lodge", "col": Color("7fb2e5")},
	"brann": {"n": "Old Brann", "role": "The Hold's hearth-core", "col": Color("fff1cf")},
	"choir": {"n": "The Choir", "role": "Unknown", "col": Color("4dffb5")},
}

# ---------------------------------------------------------------- transmissions
## Shown when you dock after their trigger. "codex" ids unlock alongside.
const TX := {
	"intro": {"who": "hilde", "codex": ["p_hilde", "w_hold", "w_cores"],
		"t": "So you're the new prospector. Good hands, I hope, because we need them. Look at the core on your way in: Old Brann. Dimmer than when I was your age, and dimmer than when my mother was. For once the guilds agree on something. We are going to build a drill. Bring me material."},
	"intro_brann": {"who": "brann", "codex": ["p_brann"],
		"t": "...warm hands... a new one... welcome home..."},
	"act1": {"who": "hilde", "codex": ["w_rime"],
		"t": "Foundation's anchored. The drill stands, more or less. Rimeveil is open past the ice line; Sela's people say the Forebears left markers out there. Bring back whatever they're worth, and bring Rimefrost while you're at it. The frame needs it."},
	"act1_oskar": {"who": "oskar", "codex": ["p_oskar", "w_ember"],
		"t": "Forewoman Brannock calls it a drill. I call it a spade at a graveside. The fire we need was put somewhere on purpose, prospector. Go carefully, and tell me what the old stones say."},
	"act2": {"who": "sela", "codex": ["p_sela", "w_thrum", "w_thrumfield"],
		"t": "The frame is up and Thrumfield is open! Listen while you're out there: the hum in the Thrumstone isn't noise. It has structure. Grammar, almost. Bring me anything that remembers it. Data-cores especially; crews went missing out there."},
	"act3": {"who": "sela", "codex": ["w_glass"],
		"t": "Glasswaste. Lumenite holds light the way stone holds heat. If the Forebears wrote anything down, it's written in there. The crown is singing, by the way. Oskar won't go near it."},
	"act4": {"who": "hilde", "codex": ["w_grave", "w_wardens"],
		"t": "The lens array works. Sela's maps all point the same way, and the way runs through the Ancestor Grave. The wardens there will cut you in half. Don't let them. Relics are what the rune-core needs."},
	"act5": {"who": "oskar", "codex": ["w_maw", "w_deepfire"],
		"t": "Sit down, prospector. The Wardens have kept a thing for a long time. Hearth-cores are not fire. Brann is not a star. Brann is a spark of them, of the Forebears, cut from the Deepfire. The rune-core is lit and the Voidmaw is open. Now you know what you are drilling into."},
	"act5_choir": {"who": "choir", "codex": ["p_choir"],
		"t": "We kept the door."},
	"finale": {"who": "hilde",
		"t": "It fired. Brann is... look at it. Look at the Hold. Every hall is warm for the first time in my life. You did that. Drink with us tonight, and don't argue."},
	"finale_brann": {"who": "brann",
		"t": "...so many of us now... we remember you... and something below remembers the drill..."},
	"first_echo": {"who": "sela", "codex": ["w_forebears"],
		"t": "You heard one! An echo-stone! Every biome past the ice line should hold four. Bring me all of them and I'll make you an honorary Lodge member. Possibly. Probably."},
	"first_dc": {"who": "hilde",
		"t": "A data-core. Somebody's last words, most likely. We decode them here at the Hold; they're in your Log. Read them. We owe them that."},
	"first_relic": {"who": "sela",
		"t": "A relic! Don't sell it unless you must. It's Forebear work, it's warm, and it hums. The rune-core will need them."},
	"q1_done": {"who": "sela",
		"t": "Both stones say the same word in the old runes: door. Not a gate, not a hatch. A door, the kind you keep shut. I need more echoes before I'll guess what's behind it."},
	"q2_done": {"who": "hilde",
		"t": "We decoded the barge's core. They weren't attacked. They just stopped wanting to leave. Keep your comms on in Thrumfield, prospector, and come home when I call."},
	"q3_done": {"who": "sela",
		"t": "I lit the lenses and the light wrote itself across my workshop wall. Star maps. Thousands of them. Every one ends at the Voidmaw, and every one marks it with the same rune. Oskar went pale when he saw it. It's the rune for fire."},
	"q4_done": {"who": "oskar",
		"t": "Three relics, warm as hands. Put them on the anvil and they hum in harmony with Brann. I have heard that sound before, prospector, in the oldest rite we keep. I did not think it was literal."},
	"q5_done": {"who": "sela",
		"t": "Your scan of the heart came back as a single tone, held, for longer than the scanner could measure. Hilde wants to fire the drill now. I want to fire it too. I'm just no longer sure what we'll be lighting."},
	"set_done": {"who": "sela",
		"t": "That's every echo in that field. The Lodge is buying the round tonight and you're not allowed to refuse."},
	"all_echoes": {"who": "choir",
		"t": "You listened to all of us. Few do. Take this light with you; it was ours."},
}

## Which transmissions each drill stage releases, in order.
const STAGE_TX := {1: ["act1", "act1_oskar"], 2: ["act2"], 3: ["act3"], 4: ["act4"], 5: ["act5", "act5_choir"], 6: ["finale", "finale_brann"]}

# ---------------------------------------------------------------- story contracts
## One per act, offered once the drill reaches "act". kinds: echo (scan echo-stones in a biome), dc (recover a data-core in a biome),
## give (hand over stores at the Hold), heart (hold still near the Voidmaw's heart until the scan completes).
const QUESTS := [
	{"act": 1, "who": "sela", "n": "Echoes in the ice", "kind": "echo", "b": "rime", "need": 2, "cr": 400, "rep": ["sl", 6], "tx": "q1_done",
		"d": "Find and listen to two echo-stones in Rimeveil. Fly close and hold still beside one."},
	{"act": 2, "who": "hilde", "n": "The lost crew", "kind": "dc", "b": "thrum", "need": 1, "cr": 600, "rep": ["pr", 6], "tx": "q2_done",
		"d": "Recover a data-core from a wreck in Thrumfield. Cores drop when you strip a component plate."},
	{"act": 3, "who": "sela", "n": "Light-writing", "kind": "give", "k": "li", "need": 6, "cr": 900, "rep": ["sl", 8], "tx": "q3_done",
		"d": "Bring Sela six Lumen lenses. She wants to read what the light remembers."},
	{"act": 4, "who": "oskar", "n": "What the dead carry", "kind": "give", "k": "rl", "need": 3, "cr": 1200, "rep": ["fw", 8], "tx": "q4_done",
		"d": "Bring Oskar three Ancestor relics from the Grave. He wants to hear them on the anvil."},
	{"act": 5, "who": "sela", "n": "The heart of the Wound", "kind": "heart", "b": "maw", "need": 1, "cr": 1500, "rep": ["sl", 10], "tx": "q5_done",
		"d": "Scan the Voidmaw's heart: hold still within its pull, close to the core, until the scan completes. Mind the hull."},
]

# ---------------------------------------------------------------- the Log
## cat: people, places, world, echo, log. Echoes carry their biome in "b"; data-cores are in DATACORES order.
const CODEX := {
	# people
	"p_hilde": {"cat": "people", "n": "Hilde Brannock", "t": "Forewoman of the Prospectors' Guild and, in practice, of Hearthvein Hold. Third of her line to run the Hold, first to admit out loud that its core is failing."},
	"p_oskar": {"cat": "people", "n": "Oskar Vell", "t": "Smith-Warden of Emberdeep and keeper of Old Brann's rites. Knows more than he says, and says it slowly."},
	"p_sela": {"cat": "people", "n": "Sela Wyn", "t": "Navigator of the Starfarers' Lodge and its best reader of Forebear runes. Has never met a ruin she didn't want to open."},
	"p_brann": {"cat": "people", "n": "Old Brann", "t": "The hearth-core of Hearthvein Hold. It speaks rarely, in the voices of the dead. Lately, more often."},
	"p_choir": {"cat": "people", "n": "The Choir", "t": "What speaks through the Thrum, the relics and the echo-stones. Many voices, one note. It does not answer questions."},
	# places
	"w_hold": {"cat": "places", "n": "Hearthvein Hold", "t": "A clan station of the Delve built around a captured star-seed. Three docking arms, three guilds, one failing heart."},
	"w_ember": {"cat": "places", "n": "Emberdeep Smelter", "t": "The Furnace Wardens' foundry, fed by a sliver of Brann's own fire. Every ingot in the Hold was poured here."},
	"w_rime": {"cat": "places", "n": "Rimeveil", "t": "A field of drifting ice past the cold line. Forebear echo-stones stand frozen inside the larger floes, still lit."},
	"w_thrumfield": {"cat": "places", "n": "Thrumfield", "t": "Where the Thrum runs strongest. Waves of resonance roll through the dust and set every rock ringing."},
	"w_glass": {"cat": "places", "n": "Glasswaste", "t": "Spires of Lumenite refract the starlight into blinding glare. The Lodge believes the crystals were grown, not formed."},
	"w_grave": {"cat": "places", "n": "The Ancestor Grave", "t": "A dead Forebear fleet, parked in perfect order, guarded by warden pylons that still sweep the dark."},
	"w_maw": {"cat": "places", "n": "The Voidmaw", "t": "A gravity well with nothing at its centre that any instrument can name. The Wardens call it the Wound."},
	# world
	"w_cores": {"cat": "world", "n": "Hearth-cores", "t": "Captured star-seeds that power and warm a clan hold. They also remember: clans speak to their core, and on good days it answers."},
	"w_forebears": {"cat": "world", "n": "The Forebears", "t": "The builders of the rings, the monolith fleets and the forge-worlds, revered as ancestors. Where they went is the oldest question the clans ask."},
	"w_thrum": {"cat": "world", "n": "The Thrum", "t": "A resonance in Thrumstone and in the void itself. The Forebears tuned their machines to it. Those who listen too long hear singing."},
	"w_wardens": {"cat": "world", "n": "Warden pylons", "t": "Forebear guardians that still sweep killing beams across the Grave. They do not pursue. They only keep."},
	"w_deepfire": {"cat": "world", "n": "The Deepfire", "t": "The source every hearth-core was cut from, beneath the Voidmaw. Not fire. Not anymore, perhaps not ever."},
	# echoes: Forebear speech, four per biome past the Hearthward
	"e_r1": {"cat": "echo", "b": "rime", "n": "Echo of the ice, I", "t": "...we sealed it in the cold, so the cold would remember the shape of the door..."},
	"e_r2": {"cat": "echo", "b": "rime", "n": "Echo of the ice, II", "t": "Count the stars that never move. Those are ours. Those are the nails."},
	"e_r3": {"cat": "echo", "b": "rime", "n": "Echo of the ice, III", "t": "Do not grieve for the frozen. They volunteered for the long watch."},
	"e_r4": {"cat": "echo", "b": "rime", "n": "Echo of the ice, IV", "t": "The door is not a door. We had no better word. Neither will you."},
	"e_t1": {"cat": "echo", "b": "thrum", "n": "Echo of the note, I", "t": "Listen under the hum. That is not the hum. That is us, still holding the note."},
	"e_t2": {"cat": "echo", "b": "thrum", "n": "Echo of the note, II", "t": "Nine hundred thousand voices on one note. Do not add yours. Not yet."},
	"e_t3": {"cat": "echo", "b": "thrum", "n": "Echo of the note, III", "t": "The stone remembers every song sung to it. Sing gently, little delver."},
	"e_t4": {"cat": "echo", "b": "thrum", "n": "Echo of the note, IV", "t": "When the note falters, the door breathes. Keep the note."},
	"e_g1": {"cat": "echo", "b": "glass", "n": "Echo of the light, I", "t": "We wrote our road in light, so the dark could not read it."},
	"e_g2": {"cat": "echo", "b": "glass", "n": "Echo of the light, II", "t": "Every map ends at the Wound. Every road we built bends there. Forgive us."},
	"e_g3": {"cat": "echo", "b": "glass", "n": "Echo of the light, III", "t": "Look through the crystal, not at it. There we are."},
	"e_g4": {"cat": "echo", "b": "glass", "n": "Echo of the light, IV", "t": "We took the fire down with us. Whoever follows: bring it back only if you must."},
	"e_a1": {"cat": "echo", "b": "grave", "n": "Echo of the dead, I", "t": "Leave the ships. Leave the names. Take only the fire."},
	"e_a2": {"cat": "echo", "b": "grave", "n": "Echo of the dead, II", "t": "The wardens do not hate you. They were told to keep the door, and they are very tired."},
	"e_a3": {"cat": "echo", "b": "grave", "n": "Echo of the dead, III", "t": "We went down singing. It was not sad. It was the best work we ever did."},
	"e_a4": {"cat": "echo", "b": "grave", "n": "Echo of the dead, IV", "t": "If you can hear this, a hearth has gone cold. We are sorry. We knew this day would come."},
	"e_m1": {"cat": "echo", "b": "maw", "n": "Echo of the Wound, I", "t": "Here is the Wound. Here is where the outside pressed in. Here we stand."},
	"e_m2": {"cat": "echo", "b": "maw", "n": "Echo of the Wound, II", "t": "Every spark you carry home is one of us, stepping back from the door."},
	"e_m3": {"cat": "echo", "b": "maw", "n": "Echo of the Wound, III", "t": "We do not mind. Take what you need. But count us as you take us."},
	"e_m4": {"cat": "echo", "b": "maw", "n": "Echo of the Wound, IV", "t": "Something on the other side is patient. Be more patient."},
	# data-cores: the crews who came before
	"d_1": {"cat": "log", "n": "Survey skiff Tallow, log 12", "t": "Third week out. Fischer swears the scanner picked up a voice in the static. I told him it's the cold. It's always the cold."},
	"d_2": {"cat": "log", "n": "Hold records, three generations ago", "t": "Hearth-core output down two percent this year. The Smith-Wardens say it is a season. The Forewoman orders the figure left out of the public log."},
	"d_3": {"cat": "log", "n": "Ore-barge Kettle Black, final log", "t": "Hold's full, engines are fine, and nobody wants to go home. We keep sitting by the Thrumstone, listening. Captain says one more hour. She said that yesterday."},
	"d_4": {"cat": "log", "n": "Salvager Moss, voice note", "t": "Found a relic in a dead ship's chest. Held it to my ear like a shell. Don't laugh. It hummed my mother's name."},
	"d_5": {"cat": "log", "n": "Lodge cartographer, private notes", "t": "Aligned three Lumenite maps tonight. They overlap perfectly and they all point at the same place. I'm not telling the Lodge until I'm sure. I'm already sure."},
	"d_6": {"cat": "log", "n": "Warden pilgrim, prayer record", "t": "Carried an ember from Emberdeep to the Grave, as the old rite says. The warden-beam stopped for me. It stopped. Then it swept on, slower, as if it were thinking."},
	"d_7": {"cat": "log", "n": "Drill survey crew, first borehole", "t": "The probe touched something at depth and the whole rig rang like a bell. Every core reading on the Hold jumped at the same moment. Hilde says keep drilling."},
	"d_8": {"cat": "log", "n": "Forebear vessel, partial (translated by S. Wyn)", "t": "...last ship down... the note holds... seal the hearths and scatter them... let the children forget, and be warm..."},
}

const DATACORES := ["d_1", "d_2", "d_3", "d_4", "d_5", "d_6", "d_7", "d_8"]
const CATS := [["people", "People"], ["places", "Places"], ["world", "The world"], ["echo", "Echoes"], ["log", "Data-cores"]]
const ECHO_BIOMES := ["rime", "thrum", "glass", "grave", "maw"]

static func echoes_of(b: String) -> Array:
	var out = []
	for id in CODEX:
		if CODEX[id].cat == "echo" and CODEX[id].get("b", "") == b:
			out.append(id)
	return out
