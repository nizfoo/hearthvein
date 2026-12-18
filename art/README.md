# Painted art

Drop PNGs here and the game uses them in place of its coded drawing. Anything missing keeps the coded look.
Full guide (sizes, glow layers, prompts): the "Hearthvein art direction and asset guide" doc.

| Path | Size (px) | What |
| --- | --- | --- |
| bg/nebula_1.png .. _3 | 1024 x 2048 | Background plate, mostly black |
| bg/ruin_1.png .. _4 | 1024 x 1024 | Distant mythic silhouettes |
| rocks/<fe,co,vg,lu,th,ri>.png | 512 x 512 tileable | Rock surface |
| rocks/<class>_glow.png | 512 x 512 tileable | Ore veins, shown after a scan |
| stations/hold.png, hold_glow.png, hold_ring.png | 1024 x 1024 | Hearthvein Hold (ring rotates) |
| stations/smelter.png, smelter_glow.png, smelter_ring.png | 1024 x 1024 | Emberdeep Smelter |
| ship/<part>_<level>_paint.png, _metal.png | 380 x 220 (disc 40 x 40) | The player's ship, one sprite pair per upgrade level. Rendered by `tools/blender/ship_parts.py`, finished by `ship_parts_post.py` (which also writes `scripts/ship_meta.gd`). Paint layers are pale: the game tints them with the livery. |
| ship/hull.png, hull_glow.png | 256 x 192 | Older single-image hull for the coded ship (used only when the part sprites are absent) |

Rules: PNG with transparency, straight top-down, light from the upper left, `_glow` files hold only the glowing parts.
