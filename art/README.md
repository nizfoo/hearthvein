# Painted art

Drop PNGs here and the game uses them in place of its coded drawing. Anything missing keeps the coded look.
Full guide (sizes, glow layers, prompts): the "Hearthvein art direction and asset guide" doc.

| Path | Size (px) | What |
| --- | --- | --- |
| bg/nebula_1.png .. _3 | 1024 x 2048 | Background plate, mostly black |
| bg/ruin_1.png .. _4 | 1024 x 1024 | Distant mythic silhouettes |
| rocks/<fe,co,vg,lu,th,ri>.png | 512 x 512 tileable | Rock surface (`tools/textures/rock_textures.py`) |
| rocks/<class>_glow.png | 512 x 512 tileable | Ore veins, shown after a scan |
| stations/hold.png, hold_glow.png, hold_ring.png | 1024 x 1024 | Hearthvein Hold (ring rotates; rune band and Brann stay live). `tools/blender/world_assets.py` + `world_post.py` |
| stations/smelter.png, smelter_glow.png, smelter_ring.png | 1024 x 1024 | Emberdeep Smelter |
| bg/biome_<hearth,rime,thrum,glass,grave,maw>.png | about 710 x 1296 | Painted backdrop per biome (Gemini concepts, trimmed and dimmed). Drawn 1.45x the screen, sliding with parallax; replaces the coded nebula and ruins in that biome. Imported lossy to keep the web build small. |
| drill/stage_1.png .. stage_6.png | 450 x 450 (220 units) | Deep-void drill, one layer per finished stage, stacked. `tools/blender/world_assets.py` |
| props/echo_stone.png | 64 x 144 (32 x 72 units) | Forebear echo-stone; the game draws its runes on top |
| wrecks/plate_outer_0..3.png, plate_inner_0..3.png | 64 x 64 | Wreck hull plates: one outer paint scheme per wreck, inner framing per plate. `tools/textures/wreck_plates.py` |
| portraits/<who>.png | 192 x 192 | Cast portraits beside transmissions (hilde, oskar, sela, brann, choir). `tools/portraits/portraits.py` |
| ship/<part>_<level>_paint.png, _metal.png | 380 x 220 (disc 40 x 40) | The player's ship, one sprite pair per upgrade level. Rendered by `tools/blender/ship_parts.py`, finished by `ship_parts_post.py` (which also writes `scripts/ship_meta.gd`). Paint layers are pale: the game tints them with the livery. |
| ship/hull.png, hull_glow.png | 256 x 192 | Older single-image hull for the coded ship (used only when the part sprites are absent) |

Rules: PNG with transparency, straight top-down, light from the upper left, `_glow` files hold only the glowing parts.
