"""Hearthvein in-game ship sprites: the mining tug split into one part per upgrade level.

Every part is rendered straight down, nose pointing right (+x), on a fixed canvas so all parts stack exactly.
For each part it writes, into <outdir>/raw/:
  <part>_<lvl>_paint.png   only the guild-paint panels (rendered pale, the game tints them with the livery)
  <part>_<lvl>_metal.png   everything else (frame, brass, glass, hazard stripes, lights)
  <part>_<lvl>_norm/id/depth.png   flat passes for the ink step
The base hull is present as a holdout while parts render, so whatever tucks under the hull is cut away.
It also writes <outdir>/ship_meta.json: the anchors the game animates (nozzles, laser tip, dish, cutter, ...),
in game units (x forward, y down = Blender -Y).

  blender -b --factory-startup --python tools/blender/ship_parts.py -- <outdir> [cpu] [quick] [only=<part>]
Then: python3 tools/blender/ship_parts_post.py <outdir> <game art/ship folder> <scripts/ship_meta.gd>
"""
import sys, os, json, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from hv_kit import *  # noqa: F401,F403

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = argv[0] if argv else os.path.join(os.environ.get("TEMP", "/tmp"), "hv_parts")
CPU = "cpu" in argv
QUICK = "quick" in argv
ONLY = next((a[5:] for a in argv if a.startswith("only=")), None)
RAW = os.path.join(OUT, "raw")
os.makedirs(RAW, exist_ok=True)

# canvas in Blender units: x -38..38, y -22..22 at 10 px per unit (the post step halves it)
CANVAS = (76.0, 44.0)
PPU = 5 if QUICK else 10
DISC_BOX = 8.0

BASE = bpy.data.collections.new("Base")
sc.collection.children.link(BASE)

# light from the upper left of the sprite (nose right): the art guide's rule for every game asset
for ob in RIG.objects:
    if ob.type == "LIGHT":
        d = {"Key": (0.55, -0.75, -0.9), "Rim": (-0.9, 0.6, -0.25), "Under": (0.2, -0.3, 1.0)}[ob.name]
        ob.rotation_euler = Vector(d).normalized().to_track_quat("-Z", "Y").to_euler()

M = make_mats(1, paint_hex="d8d2c6")
PAINT = {M["paint"].name, M["paint2"].name}
META = {"canvas": [-CANVAS[0] / 2, -CANVAS[1] / 2, CANVAS[0], CANVAS[1]], "nozzles": {}, "tip": {}, "dish": {},
        "disc": {}, "vac": {}, "core": {}, "tune": {}, "specs": [], "glints": {}}


def G(x, y):
    """Blender (x, y) -> game local [x, y] (y points down in Godot)."""
    return [round(x, 2), round(-y, 2)]


def into(coll):
    import hv_kit
    vl.active_layer_collection = vl.layer_collection.children[coll.name]
    hv_kit.SHIP = coll   # the kit's helpers link new objects into hv_kit.SHIP


# ====================================================================== parts
def part_base():
    prism("Hull", HULL, -3.0, 2.8, M["frame"], inset=1.6, bevel=0.35)
    prism("Keel", [(x - 0.5, y * 0.78) for (x, y) in HULL], -5.2, -2.8, M["dark"], inset=1.0, bevel=0.3)
    for x in (-9, -1, 7):
        box("Keel rib", (1.8, hull_hw(x) * 2 + 0.6, 2.2), (x, 0, -3.6), M["frame"], 0.25)
    pipe("Spine main", [(5, 0.7, 3.0), (-4, 0.7, 3.1), (-12, 0.7, 3.0)], 0.5, M["brass"])
    pipe("Spine aux", [(5, -0.6, 2.9), (-4, -0.7, 3.0), (-12, -0.6, 2.9)], 0.35, M["rubber"])
    greebles(-11, 3, -0.4, 0.4, 2.8, 3, [M["dark"], M["frame"]], seed=31)
    prism("Wheelhouse", [(16.5, 2.0), (12.5, 4.6), (5, 4.6), (3, 3.0)], 2.4, 7.0, M["paint"], inset=1.3, bevel=0.3)
    prism("Canopy", [(14.4, 1.4), (12.2, 3.0), (8.6, 3.0), (7.6, 2.0)], 6.5, 7.5, M["glass"], inset=0.45, bevel=0.15)
    for x in (9.6, 11.6, 13.4):
        box("Canopy bar", (0.5, 6.4 if x < 13 else 3.6, 0.6), (x, 0, 7.55), M["frame"], 0.1)
    box("Brow", (0.9, 6.0, 0.9), (15.3, 0, 6.1), M["frame"], 0.15, rot=(0, 0.5, 0))
    rivets((5.2, -3.3, 7.05), (5.2, 3.3, 7.05), 6, M["brass"])
    prism("Drive housing", [(-12.0, 7.4), (-13.4, 9.0), (-23.0, 9.0), (-24.6, 7.4)], -2.4, 4.6, M["paint"], inset=1.0, bevel=0.35)
    box("Drive collar", (1.2, 18.6, 1.4), (-12.6, 0, 3.9), M["dark"], 0.15)
    for s in (-1, 1):
        grille((-18.6, 4.6 * s), 3.4, 6.4, 7, M, 4.55)
        rivets((-23.4, 7.6 * s, 4.6), (-13.8, 7.6 * s, 4.6), 6, M["brass"])
        greebles(-23, -14, 9.4 * s, 9.4 * s, -1.6, 3, [M["dark"], M["frame"]], seed=9 + s)
        pipe("Fuel line", [(-13, 7.6 * s, 3.2), (-8, 8.2 * s, 2.4), (0, 8.3 * s, 2.0), (7, 7.6 * s, 2.0)], 0.4, M["rubber"])
        rcs(12, (hull_hw(12) + 0.4) * s, 0.6, M, s)
        sphere("Nav", 0.45, (-24.6, 8.6 * s, 3.0), M["red"] if s > 0 else M["green"])
    text("07", 1.6, (-22.6, 0, 4.65), (0, 0, -math.pi / 2), M["stencil"])
    META["specs"] = [G(-21.0 - (i % 3) * 1.4, 7.0 + (i // 3) * -14.0) for i in range(6)]


def part_thrust(l):
    def one(y, s, z, bell):
        x = -24.6 - 2.5 * s
        thruster(x, y, z, s, M, bell)
        return G(x - 5.6 * s, y)
    noz = []
    if l == 0:
        noz = [one(4.2 * sg, 0.8, 0.6, "dark") for sg in (-1, 1)]
    elif l == 1:
        noz = [one(4.4 * sg, 1.0, 0.6, "dark") for sg in (-1, 1)]
    else:
        for sg in (-1, 1):
            noz.append(one(3.4 * sg, 1.05, 0.6, "brass"))
            prism("Outrigger", [(-14, 2.0), (-16, 2.6), (-25, 2.6), (-26, 2.0)], -2.0, 3.0, M["paint"], inset=0.6, bevel=0.25,
                  loc=(0, 11.6 * sg, 0))
            box("Outrigger strut", (5, 3.4, 1.6), (-19.5, 9.4 * sg, 0.6), M["dark"], 0.2)
            noz.append(one(11.6 * sg, 0.85, 0.4, "brass"))
    META["nozzles"][l] = noz


def part_laser(l):
    if l == 0:
        box("Laser arm", (6, 2.6, 2.2), (21, 0, 0.6), M["frame"], 0.3)
        cyl("Emitter", 1.1, 5, (25.8, 0, 0.6), AX, M["brass"])
        cyl("Lens", 0.75, 0.5, (28.5, 0, 0.6), AX, M["cyan"])
        pipe("Laser feed", [(15, 1.8, 2.8), (19, 2.2, 2.2), (23, 1.4, 1.6)], 0.3, M["rubber"])
        tip = 28.8
    elif l == 1:
        box("Laser arm", (6, 3.0, 2.6), (21, 0, 0.7), M["frame"], 0.3)
        prism("Laser shroud", [(26, 1.4), (24.5, 2.2), (20.5, 2.2), (19.5, 1.6)], -1.0, 2.8, M["paint2"], inset=0.5, bevel=0.2)
        cyl("Emitter", 1.3, 5.6, (27.6, 0, 0.8), AX, M["brass"])
        cyl("Lens", 0.9, 0.5, (30.6, 0, 0.8), AX, M["cyan"])
        tip = 30.9
    else:
        box("Laser arm", (7, 3.4, 3.0), (21.5, 0, 0.8), M["frame"], 0.35)
        ln = 6.4 if l == 2 else 8.0
        cyl("Emitter", 1.5 if l == 2 else 1.7, ln, (25.2 + ln / 2, 0, 0.8), AX, M["brass"])
        for i in range(5 if l == 2 else 7):
            box("Heat fin", (0.32, 4.4 if l == 2 else 4.8, 4.4 if l == 2 else 4.8), (26.2 + i * 0.75, 0, 0.8), M["dark"], 0.06)
        end = 25.2 + ln
        if l == 3:
            cone("Muzzle", 1.7, 2.3, 1.4, (end + 0.6, 0, 0.8), AX, M["frame"], bevel=0.1)
            end += 1.4
        cyl("Lens", 1.0 if l == 2 else 1.2, 0.5, (end, 0, 0.8), AX, M["cyan"])
        tip = end + 0.3
    META["tip"][l] = round(tip, 2)


def part_hold(l):
    if l == 0:
        for s in (-1, 1):
            for yy in (9.6, 13.4):
                box("Rack rail", (12, 0.6, 0.6), (-3, yy * s, -0.8), M["frame"], 0.08)
            for x in (-8, -3, 2):
                box("Rack brace", (0.6, 4.4, 0.6), (x, 11.5 * s, -0.8), M["frame"], 0.08)
        return
    for s in (-1, 1):
        if l <= 2:
            ln = 10.0 if l == 1 else 16.0
            cx = -2.5 if l == 2 else -3.0
            y = 11.6 * s
            cyl("Cargo pod", 3.0, ln, (cx, y, -0.2), AX, M["paint2"], seg=28, bevel=0.2)
            cone("Pod cap", 3.0, 1.8, 1.5, (cx + ln / 2 + 0.75, y, -0.2), AX, M["frame"], seg=28)
            cone("Pod cap", 3.0, 1.8, 1.5, (cx - ln / 2 - 0.75, y, -0.2), AXB, M["frame"], seg=28)
            ribs = (-6, -1, 2.5) if l == 1 else (-8, -3, 2, 5.4)
            for x in ribs:
                cyl("Pod rib", 3.3, 0.7, (x, y, -0.2), AX, M["frame"], seg=28, bevel=0.1)
            for x in ((-6, 1) if l == 1 else (-7, 2.5)):
                box("Pod strut", (2.4, 2.6, 1.6), (x, 9.4 * s, 0.0), M["dark"], 0.2)
            box("Pod hatch", (2.6, 2.0, 0.35), (cx - 2.5, y, 2.95), M["stencil"], 0.08)
        else:
            for i, x in enumerate((-6.8, 1.6)):
                y = 12.4 * s
                prism("Container", [(x + 4.0, 2.6), (x + 3.4, 3.1), (x - 3.4, 3.1), (x - 4.0, 2.6)], -2.6, 2.8,
                      M["paint"] if i else M["paint2"], inset=0.4, bevel=0.25, loc=(0, y, 0))
                for dx in (-2.4, 0, 2.4):
                    box("Container rib", (0.5, 6.4, 5.6), (x + dx, y, 0.1), M["frame"], 0.1)
                box("Container hatch", (2.0, 3.2, 0.3), (x + 1.2, y, 2.75), M["hazard"] if i == 0 else M["stencil"], 0.08)
            box("Container rail", (17, 0.9, 1.0), (-2.6, 9.2 * s, 2.0), M["frame"], 0.15)


def part_hull(l):
    for s in (-1, 1):
        for (x0, x1) in ((2.8, -4.2), (-5.0, -11.8)):
            pts = ([(x0, 1.5), (x0, 8.0), (x1, hull_hw(x1) - 0.6), (x1, 1.5)] if s > 0 else
                   [(x0, -1.5), (x1, -1.5), (x1, -(hull_hw(x1) - 0.6)), (x0, -8.0)])
            prism("Armour plate", pts, 2.6, 3.9, M["paint"], inset=0.45, bevel=0.2, mirror=False)
            rv = M["brass"] if l >= 2 else M["frame"]
            rivets((x0 - 0.6, 7.2 * s, 3.92), (x1 + 0.6, 7.4 * s, 3.92), 5, rv)
            rivets((x0 - 0.6, 2.2 * s, 3.92), (x1 + 0.6, 2.2 * s, 3.92), 5, rv)
            if l >= 3:
                box("Brass trim", (abs(x0 - x1), 0.45, 0.3), ((x0 + x1) / 2, 8.1 * s, 3.85), M["brass"], 0.06)
                xm = (x0 + x1) / 2
                box("Rune groove", (0.4, 4.0, 0.16), (xm, 4.9 * s, 3.95), M["mint"], 0.0)
                box("Rune notch", (1.6, 0.36, 0.16), (xm + 0.9, 3.4 * s, 3.95), M["mint"], 0.0)
        if l >= 2:
            prism("Shoulder plate", [(14.5, 4.9 * s), (9.2, 8.2 * s), (4.0, 8.2 * s), (4.0, 4.9 * s)], 2.6, 3.8,
                  M["hazard"], inset=0.5, bevel=0.2, mirror=False)
        if l >= 3:
            box("Prow breaker", (9, 2.0, 4.6), (20.0, 3.4 * s, 0.2), M["frame"], 0.35, rot=(0, 0, -0.55 * s), taper=(0.8, 0.7))
            box("Breaker edge", (8, 0.6, 3.6), (20.7, 4.5 * s, 0.2), M["brass"], 0.15, rot=(0, 0, -0.55 * s))


def part_scan(l):
    if l == 0:
        cyl("Antenna", 0.2, 6, (-15.0, 6.2, 7.4), (0, 0, 0), M["frame"], seg=8, bevel=0)
        sphere("Antenna tip", 0.35, (-15.0, 6.2, 10.4), M["red"])
        META["dish"][l] = [G(-15.0, 6.2), 0.8]
        return
    r = 2.0 if l == 1 else 2.7
    spots = [(-14.8, -6.4)] if l < 3 else [(-14.8, -6.4), (-14.8, 6.4)]
    for (x, y) in spots:
        cyl("Dish mast", 0.45, 3.0, (x, y, 6.0), (0, 0, 0), M["frame"], seg=10)
        cone("Dish", 0.5, r, 1.1, (x, y, 7.8), (0.3, 0.3, 0), M["stencil"] if l < 3 else M["brass"], seg=28)
        cyl("Dish feed", 0.2, 2.2, (x - 0.2, y - 0.3, 8.8), (0.3, 0.3, 0), M["dark"], seg=8, bevel=0)
    META["dish"][l] = [G(*spots[0]), r]


SCR_SH, SCR_EL, SCR_WR = (7, -8.6, 2.4), (13.5, -13.8, 1.8), (19.4, -14.4, 1.6)


def part_scrape(l):
    cyl("Arm shoulder", 1.4, 2.0, SCR_SH, (0, 0, 0), M["brass"], seg=16)
    seg_box("Arm upper", SCR_SH, SCR_EL, 1.7, 1.7, M["paint"])
    cyl("Arm elbow", 1.2, 2.2, SCR_EL, (0, 0, 0), M["brass"], seg=16)
    seg_box("Arm fore", SCR_EL, SCR_WR, 1.4, 1.4, M["paint2"])
    pipe("Arm hydraulic", [(7.8, -7.8, 3.6), (10.6, -11.2, 3.2), (13.0, -13.0, 2.8)], 0.3, M["brass"] if l >= 2 else M["rubber"])
    if l >= 3:
        pipe("Arm hydraulic 2", [(7.6, -9.8, 1.2), (10.4, -12.6, 1.0), (13.4, -14.8, 1.0)], 0.28, M["brass"])


def disc_center():
    return (SCR_WR[0] + 0.8, SCR_WR[1], SCR_WR[2])


def part_disc(l):
    r = [0, 2.0, 2.4, 2.8][l]
    c = disc_center()
    cyl("Cutter", r, 0.7, c, (0, 0, 0), M["hazard"], seg=32, bevel=0.08)
    cyl("Cutter hub", 0.8, 1.4, c, (0, 0, 0), M["dark"], seg=12)
    n = 14 + 2 * l
    for i in range(n):
        a = i / n * math.tau
        box("Tooth", (0.7, 0.45, 0.55), (c[0] + math.cos(a) * (r + 0.25), c[1] + math.sin(a) * (r + 0.25), c[2]),
            M["frame"], 0.05, rot=(0, 0, a + 0.5))
    META["disc"][l] = [G(c[0], c[1]), r + 0.6]


def part_vac(l):
    r = [0, 1.2, 1.55, 1.9][l]
    mouths = []
    for s in (-1, 1):
        y = 6.6 * s
        cone("Vac scoop", r * 0.55, r, 3.6, (15.5, y, 1.0), AX, M["frame"], seg=20, bevel=0.1)
        cyl("Vac throat", r * 0.85, 0.25, (17.35, y, 1.0), AX, M["dark"], seg=20, bevel=0)
        if l >= 2:
            torus("Vac ring", r, 0.22, (17.3, y, 1.0), AX, M["brass"])
        box("Vac duct", (4, 1.2, 1.0), (12.0, y * 0.95, 1.6), M["dark"], 0.1)
        mouths.append(G(17.6, y))
    META["vac"][l] = mouths


def part_cryo(l):
    sides = [1] if l == 1 else [-1, 1]
    for s in sides:
        cyl("Cryo tank", 1.3, 9.0, (-4.6, 4.6 * s, 5.2), AX, M["cryo"], seg=24, bevel=0.2)
        for x in (-9.1, -0.1):
            cyl("Tank cap", 1.45, 0.8, (x, 4.6 * s, 5.2), AX, M["brass"], seg=24, bevel=0.1)
        cyl("Tank band", 1.42, 0.5, (-4.6, 4.6 * s, 5.2), AX, M["brass"], seg=24, bevel=0.05)
        for x in (-7.5, -1.7):
            box("Tank cradle", (0.8, 2.6, 1.6), (x, 4.6 * s, 4.2), M["dark"], 0.1)
        if l >= 3:
            for x in (-7.0, -5.4, -3.8, -2.2):
                torus("Frost ring", 1.38, 0.12, (x, 4.6 * s, 5.2), AX, M["stencil"])
            pipe("Coolant", [(-0.1, 4.6 * s, 6.3), (2.0, 3.0 * s, 5.0), (3.0, 1.2 * s, 4.2)], 0.25, M["brass"])
    META["glints"]["cryo"] = [G(-4.6, 4.6 * s) for s in sides]


def part_tune(l):
    x = -10.4
    cyl("Tuner base", 1.2, 0.8, (x, 0, 4.0), (0, 0, 0), M["brass"], seg=16)
    cyl("Tuner post", 0.3, 4.0, (x, 0, 6.0), (0, 0, 0), M["frame"], seg=8, bevel=0)
    for i in range(l):
        torus("Phase ring", 1.5 + 0.5 * i, 0.22, (x, 0, 6.8 + 0.9 * i), (0, 0, 0), M["violet"])
    sphere("Tuner node", 0.55, (x, 0, 8.3), M["violet"])
    META["tune"][l] = G(x, 0)


def part_stab(l):
    x = -18.6
    if l == 0:
        cyl("Core cap", 1.2, 0.8, (x, 0, 5.0), (0, 0, 0), M["brass"], seg=20)
        sphere("Core", 0.7, (x, 0, 5.6), M["amber"])
    else:
        R = [0, 1.3, 1.6, 1.9][l]
        cyl("Lantern base", R + 0.3, 0.9, (x, 0, 5.0), (0, 0, 0), M["brass"], seg=24)
        sphere("Hearth core", R * 0.65, (x, 0, 6.6), M["amber"])
        for i in range(4 + l):
            a = i / (4 + l) * math.tau
            cyl("Cage bar", 0.16, 3.4, (x + math.cos(a) * R * 0.9, math.sin(a) * R * 0.9, 6.8), (0, 0, 0), M["brass"], seg=8, bevel=0)
        cone("Lantern cap", R + 0.2, 0.5, 0.9, (x, 0, 8.9), (0, 0, 0), M["brass"], seg=24)
        if l >= 3:
            torus("Lantern ring", R + 0.6, 0.2, (x, 0, 5.6), (0, 0, 0), M["brass"])
    META["core"][l] = G(x, 0)


PARTS = [("base", [0], lambda l: part_base()), ("thrust", [0, 1, 2], part_thrust), ("laser", [0, 1, 2, 3], part_laser),
         ("hold", [0, 1, 2, 3], part_hold), ("hull", [1, 2, 3], part_hull), ("scan", [0, 1, 2, 3], part_scan),
         ("scrape", [1, 2, 3], part_scrape), ("disc", [1, 2, 3], part_disc), ("vac", [1, 2, 3], part_vac),
         ("cryo", [1, 2, 3], part_cryo), ("tune", [1, 2], part_tune), ("stab", [0, 1, 2, 3], part_stab)]


# ====================================================================== rendering
PART = bpy.data.collections.new("Part")
sc.collection.children.link(PART)


def clear(coll):
    for ob in list(coll.objects):
        bpy.data.objects.remove(ob, do_unlink=True)


def is_paint(ob):
    mats = ob.data.materials if ob.data and hasattr(ob.data, "materials") else []
    return len(mats) > 0 and mats[0] is not None and mats[0].name in PAINT


def frame(center, size):
    cam.location = (center[0], center[1], 200)
    cam.rotation_euler = (0, 0, 0)
    cam.data.ortho_scale = max(size)
    r.resolution_x, r.resolution_y = int(size[0] * PPU), int(size[1] * PPU)
    DEPTH_MR.inputs[1].default_value, DEPTH_MR.inputs[2].default_value = 185, 215


def render_set(name, objs, base_holdout):
    # beauty: paint only, then everything but paint
    beauty_look()
    vl.material_override = None
    for ob in BASE.objects:
        ob.hide_render = not base_holdout
        ob.is_holdout = True
    for which in ("paint", "metal"):
        for ob in objs:
            ob.is_holdout = is_paint(ob) != (which == "paint")
        r.filepath = os.path.join(RAW, f"{name}_{which}.png")
        bpy.ops.render.render(write_still=True)
    for ob in objs:
        ob.is_holdout = False
    # flat passes: the part alone
    for ob in BASE.objects:
        ob.hide_render = True
    pass_look()
    for pn, pm in (("norm", MN), ("id", MI), ("depth", MD)):
        vl.material_override = pm
        r.filepath = os.path.join(RAW, f"{name}_{pn}.png")
        bpy.ops.render.render(write_still=True)
    vl.material_override = None


def main():
    into(BASE)
    part_base()
    frame((0, 0), CANVAS)
    if not ONLY or ONLY == "base":
        render_base()
    for pid, levels, fn in PARTS[1:]:
        for l in levels:
            clear(PART)
            into(PART)
            fn(l)                       # always built, so the anchors in META are complete
            if ONLY and pid != ONLY:
                continue
            if pid == "disc":
                c = disc_center()
                frame((c[0], c[1]), (DISC_BOX, DISC_BOX))
            else:
                frame((0, 0), CANVAS)
            render_set(f"{pid}_{l}", list(PART.objects), base_holdout=True)
            print("rendered", pid, l, flush=True)
    clear(PART)
    META["disc_box"] = DISC_BOX
    META["ppu"] = PPU
    with open(os.path.join(OUT, "ship_meta.json"), "w") as f:
        json.dump(META, f, indent=1)
    print("done")


def render_base():
    """The base hull: paint/metal split on its own objects, no holdout around it."""
    objs = list(BASE.objects)
    beauty_look()
    vl.material_override = None
    for which in ("paint", "metal"):
        for ob in objs:
            ob.hide_render = False
            ob.is_holdout = is_paint(ob) != (which == "paint")
        r.filepath = os.path.join(RAW, f"base_0_{which}.png")
        bpy.ops.render.render(write_still=True)
    for ob in objs:
        ob.is_holdout = False
    pass_look()
    for pn, pm in (("norm", MN), ("id", MI), ("depth", MD)):
        vl.material_override = pm
        r.filepath = os.path.join(RAW, f"base_0_{pn}.png")
        bpy.ops.render.render(write_still=True)
    vl.material_override = None
    print("rendered base_0", flush=True)


setup_cycles(16 if QUICK else 48, cpu=CPU)
MN, MI, MD, DEPTH_MR = pass_mats()
import traceback
try:
    main()
except Exception:
    with open(os.path.join(OUT, "error.txt"), "w") as f:
        f.write(traceback.format_exc())
    raise
