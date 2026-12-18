"""Hearthvein world sprites in the ship's style: stations, deep-void drill stages, echo-stone.

Each sprite renders straight down with light from the upper left, plus the flat passes the ink step needs:
  raw/<name>_beauty.png, _norm.png, _id.png, _depth.png
Then: python3 tools/blender/world_post.py <outdir> <game art folder>

  blender -b --factory-startup --python tools/blender/world_assets.py -- <outdir> [cpu] [quick] [only=<name>]

Sprites (game units; the code draws them centred on the object):
  stations/hold, stations/hold_ring           300 x 300  (ring = the six arms, turned by the game)
  stations/smelter, stations/smelter_ring     300 x 300
  drill/stage_1 .. stage_6                    220 x 220  (each stage stacks on the ones before)
  props/echo_stone                            32 x 72
The game keeps drawing what moves or glows: Brann's light, rune bands, port lights, the drill bit and crown.
"""
import sys, os, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from hv_kit import *  # noqa: F401,F403
import hv_kit

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = argv[0] if argv else os.path.join(os.environ.get("TEMP", "/tmp"), "hv_world")
CPU = "cpu" in argv
QUICK = "quick" in argv
ONLY = next((a[5:] for a in argv if a.startswith("only=")), None)
RAW = os.path.join(OUT, "raw")
os.makedirs(RAW, exist_ok=True)

for ob in RIG.objects:
    if ob.type == "LIGHT":
        d = {"Key": (0.55, -0.75, -0.9), "Rim": (-0.9, 0.6, -0.25), "Under": (0.2, -0.3, 1.0)}[ob.name]
        ob.rotation_euler = Vector(d).normalized().to_track_quat("-Z", "Y").to_euler()

M = make_mats(1, paint_hex="7a3a24")
M["basalt"] = worn("Basalt", "201e1b", rough=0.85, wear="5d5850", chips=0.35, grime=0.8, soot=0.3, panels=True)
M["basalt2"] = worn("Basalt plain", "282521", rough=0.85, wear="6a645a", chips=0.3, grime=0.8, soot=0.2)
M["oxblood"] = worn("Oxblood", "3e1510", rough=0.6, chips=0.5, panels=True)
M["stone"] = worn("Forebear stone", "3a3833", rough=0.9, wear="77736a", chips=0.25, grime=0.9, soot=0.0)
M["pink"] = glow("Glow pink", "ff4fa3", 4.0)


def ring_of(n, r, fn, off=0.0):
    for i in range(n):
        a = off + i * math.tau / n
        fn(i, a, math.cos(a) * r, math.sin(a) * r)


def hexagon(r, off=0.52, n=6):
    return [(math.cos(off + i * math.tau / n) * r, math.sin(off + i * math.tau / n) * r) for i in range(n)]


def poly_prism(name, pts, z0, z1, mat, inset=1.0, bevel=0.3, loc=(0, 0, 0)):
    return prism(name, pts, z0, z1, mat, inset=inset, bevel=bevel, mirror=False, loc=loc)


def annulus(name, r0, r1, z0, z1, mat, seg=72, off=0.0):
    """A flat ring (washer); with a small seg it is a polygon rim (seg=6 a hexagonal one, rotated by off)."""
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    rings = []
    for r, z in ((r1, z0), (r1, z1), (r0, z1), (r0, z0)):
        rings.append([bm.verts.new((math.cos(off + i * math.tau / seg) * r, math.sin(off + i * math.tau / seg) * r, z)) for i in range(seg)])
    for k in range(4):
        a, b = rings[k], rings[(k + 1) % 4]
        for i in range(seg):
            j = (i + 1) % seg
            bm.faces.new((a[i], a[j], b[j], b[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = seg > 12
    ob = hv_kit._obj(name, me, mat, (0, 0, 0), (0, 0, 0))
    b = ob.modifiers.new("Bevel", "BEVEL")
    b.width = 0.4
    b.segments = 2
    b.limit_method = "ANGLE"
    return ob


# ====================================================================== Hearthvein Hold
def hold_static():
    # outer hall: a squat hexagon of basalt with brass-capped walls (matches the game's 6-gon at r 96)
    poly_prism("Outer hall", hexagon(94), -8, 8, M["basalt"], inset=3.0, bevel=0.8)
    annulus("Outer rim", 89, 95, 8, 10.4, M["brass"], seg=6, off=0.52)
    # rune channel: a dark trough the game's turning rune band sits in
    annulus("Rune trough", 71, 87, 9.0, 10.8, M["dark"])
    annulus("Trough lip", 86.5, 88.5, 10.5, 11.6, M["brass"])
    annulus("Trough lip in", 69.5, 71.5, 10.5, 11.6, M["brass"])
    # bastion towers at the hex corners, amber slit windows
    for (x, y) in hexagon(94):
        a = math.atan2(y, x)
        poly_prism("Bastion", [(x + math.cos(a + k * math.tau / 6 + 0.52) * 11, y + math.sin(a + k * math.tau / 6 + 0.52) * 11) for k in range(6)],
                   -6, 16, M["oxblood"], inset=2.0, bevel=0.4)
        cyl("Bastion cap", 5.0, 2.0, (x, y, 17), (0, 0, 0), M["brass"], seg=6, bevel=0.2)
        sphere("Beacon", 1.4, (x, y, 18.6), M["amber"])
    # inner hall: raised hexagon with roof ribs
    poly_prism("Inner hall", hexagon(64), 6, 20, M["oxblood"], inset=4.0, bevel=0.6)
    annulus("Inner rim", 60, 65, 19.5, 21.6, M["brass"], seg=6, off=0.52)
    for i in range(12):
        a = 0.26 + i * math.tau / 12
        seg_box("Roof rib", (math.cos(a) * 34, math.sin(a) * 34, 21.5), (math.cos(a) * 58, math.sin(a) * 58, 20.6), 2.2, 1.4, M["brass"], 0.2)
    # hall windows: 12 amber lights at r 76 (the game's window ring), set into the trough walls
    ring_of(12, 76, lambda i, a, x, y: box("Window", (5, 3, 1), (x, y, 10.9), M["amber"], 0.1, rot=(0, 0, a)), off=0.26)
    # core well: dark pit, brass cage collar (Brann's light is drawn by the game)
    annulus("Core collar", 26, 34, 20, 24, M["brass"])
    cyl("Core pit", 27, 0.6, (0, 0, 21.4), (0, 0, 0), M["dark"], seg=48, bevel=0)
    annulus("Core pit wall", 20, 27, 20.8, 23, M["dark"])
    ring_of(8, 30, lambda i, a, x, y: box("Collar stud", (2.4, 2.4, 1.4), (x, y, 24.4), M["dark"], 0.2, rot=(0, 0, a)))
    # roof clutter: vents, pipes, masts
    for k in range(6):
        a = k * math.tau / 6
        c, s_ = math.cos(a), math.sin(a)
        grille((c * 46, s_ * 46), 6, 9, 5, M, 21.0, rot=a + math.pi / 2)
        pipe("Roof pipe", [(c * 36 + s_ * 6, s_ * 36 - c * 6, 21.4), (c * 50 + s_ * 7, s_ * 50 - c * 7, 21.4), (c * 58 + s_ * 4, s_ * 58 - c * 4, 20.8)], 0.8, M["brass"])
    for k in range(6):
        a = 0.52 + k * math.tau / 6 + 0.5
        for j in range(3):
            rr = 81 + (j - 1) * 3
            box("Wall greeble", (2.6, 1.8, 1.2), (math.cos(a + j * 0.07) * 90, math.sin(a + j * 0.07) * 90, 10.4), M["dark"], 0.1, rot=(0, 0, a))


def hold_ring():
    for k in range(6):
        a = k * math.tau / 6
        c, s_ = math.cos(a), math.sin(a)
        seg_box("Arm girder", (c * 84, s_ * 84, 12), (c * 116, s_ * 116, 12), 9.0, 6.0, M["frame"], 0.6)
        seg_box("Arm girder top", (c * 86, s_ * 86, 15.4), (c * 114, s_ * 114, 15.4), 3.0, 1.2, M["brass"], 0.2)
        box("Arm claw", (8, 22, 8), (c * 119, s_ * 119, 12), M["oxblood"], 0.8, rot=(0, 0, a))
        sphere("Claw light", 1.6, (c * 122, s_ * 122, 16.6), M["amber"])


# ====================================================================== Emberdeep Smelter
def smelter_static():
    poly_prism("Furnace", hexagon(66, 0.39, 8), -8, 14, M["oxblood"], inset=4.0, bevel=0.8)
    annulus("Furnace rim", 62, 67, 13.5, 15.6, M["brass"], seg=8, off=0.39)
    for i in range(8):
        a = 0.39 + i * math.tau / 8 + math.tau / 16
        box("Buttress", (26, 9, 12), (math.cos(a) * 72, math.sin(a) * 72, 0), M["basalt"], 0.6, rot=(0, 0, a), taper=(0.7, 0.8))
        box("Buttress cap", (8, 10, 2), (math.cos(a) * 82, math.sin(a) * 82, 6.4), M["brass"], 0.3, rot=(0, 0, a))
    annulus("Crucible rim", 22, 30, 14, 19, M["brass"])
    annulus("Crucible wall", 16, 23, 14, 17, M["dark"])
    cyl("Crucible", 17, 0.6, (0, 0, 15.2), (0, 0, 0), M["fire"], seg=48, bevel=0)
    for i in range(8):
        a = i * math.tau / 8
        box("Grate", (16, 1.2, 1.2), (math.cos(a) * 8, math.sin(a) * 8, 16.2), M["dark"], 0.05, rot=(0, 0, a))
    for i in range(8):
        a = i * math.tau / 8
        grille((math.cos(a) * 50, math.sin(a) * 50), 5, 8, 4, M, 15.2, rot=a + math.pi / 2)
        pipe("Feed", [(math.cos(a) * 30, math.sin(a) * 30, 18), (math.cos(a + 0.2) * 40, math.sin(a + 0.2) * 40, 16), (math.cos(a + 0.3) * 58, math.sin(a + 0.3) * 58, 15.4)], 0.9, M["brass"])


def smelter_ring():
    for k in range(6):
        a = k * math.tau / 6
        c, s_ = math.cos(a), math.sin(a)
        seg_box("Arm girder", (c * 66, s_ * 66, 8), (c * 108, s_ * 108, 8), 9.0, 6.0, M["frame"], 0.6)
        seg_box("Arm girder top", (c * 70, s_ * 70, 11.4), (c * 106, s_ * 106, 11.4), 3.0, 1.2, M["brass"], 0.2)
        box("Arm claw", (8, 20, 8), (c * 111, s_ * 111, 8), M["basalt"], 0.8, rot=(0, 0, a))
        sphere("Claw light", 1.6, (c * 114, s_ * 114, 12.6), M["red"])
    for k in range(3):
        a = k * math.tau / 3 + 1.05
        x, y = math.cos(a) * 38, math.sin(a) * 38
        box("Stack", (14, 14, 26), (x, y, 14), M["basalt"], 0.6, rot=(0, 0, a))
        box("Stack mouth", (10, 10, 2), (x, y, 27.4), M["dark"], 0.2, rot=(0, 0, a))
        box("Stack band", (15, 15, 2), (x, y, 22), M["brass"], 0.3, rot=(0, 0, a))


# ====================================================================== the deep-void drill, six stages
def drill_stage(n):
    if n == 1:  # foundation: octagonal slab with amber lights
        poly_prism("Foundation", hexagon(90, 0.39, 8), -6, 4, M["basalt"], inset=3.0, bevel=0.8)
        annulus("Foundation rim", 85, 91, 3.5, 5.6, M["brass"], seg=8, off=0.39)
        cyl("Bore", 26, 2, (0, 0, 5), (0, 0, 0), M["dark"], seg=48, bevel=0)
        for i in range(8):
            a = i * math.tau / 8
            box("Anchor", (12, 8, 4), (math.cos(a) * 80, math.sin(a) * 80, 6), M["frame"], 0.4, rot=(0, 0, a))
            box("Anchor light", (2, 2, 1), (math.cos(a) * 80, math.sin(a) * 80, 8.4), M["amber"], 0.1)
            rivets((math.cos(a) * 60, math.sin(a) * 60, 5.2), (math.cos(a + 0.25) * 60, math.sin(a + 0.25) * 60, 5.2), 4, M["brass"])
    elif n == 2:  # lattice frame: two square trusses with bracing
        for k in (56.0, 40.0):
            pts = hexagon(k, math.pi / 4, 4)
            for i in range(4):
                a, b = pts[i], pts[(i + 1) % 4]
                seg_box("Truss", (a[0], a[1], 14), (b[0], b[1], 14), 3.0, 3.0, M["frame"], 0.25)
                seg_box("Truss cap", (a[0], a[1], 15.8), (b[0], b[1], 15.8), 1.2, 0.8, M["brass"], 0.1)
        o, i_ = hexagon(56, math.pi / 4, 4), hexagon(40, math.pi / 4, 4)
        for k in range(4):
            seg_box("Strut", (o[k][0], o[k][1], 14), (i_[k][0], i_[k][1], 14), 2.4, 2.4, M["brass"], 0.2)
            seg_box("Brace", (i_[k][0], i_[k][1], 13), (o[(k + 1) % 4][0], o[(k + 1) % 4][1], 13), 1.4, 1.4, M["frame"], 0.1)
            cyl("Truss post", 3.0, 18, (o[k][0], o[k][1], 6), (0, 0, 0), M["frame"], seg=8)
    elif n == 3:  # resonator crown: brass ring on posts, pink crystals
        annulus("Crown", 28, 37, 20, 24, M["brass"])
        for i in range(6):
            a = i * math.tau / 6
            cone("Crown crystal", 2.4, 0.4, 7, (math.cos(a) * 32, math.sin(a) * 32, 27), (0, 0, 0), M["pink"], seg=6)
    elif n == 4:  # lens array: crystal mounts at the frame corners
        for k in range(4):
            a = math.pi / 4 + k * math.pi / 2
            x, y = math.cos(a) * 66, math.sin(a) * 66
            cyl("Lens mount", 7, 4, (x, y, 16), (0, 0, 0), M["brass"], seg=12)
            cone("Lens cradle", 6, 3, 5, (x, y, 20), (0, 0, 0), M["frame"], seg=12)
    elif n == 5:  # rune-core housing: a dark drum the game's turning runes ride on
        annulus("Rune drum", 42, 50, 16, 22, M["dark"])
        annulus("Drum lip", 49, 52, 21, 23, M["brass"])
        annulus("Drum lip in", 40, 43, 21, 23, M["brass"])
    elif n == 6:  # firing cradle: the bit housing, braced and blackened
        annulus("Cradle", 12, 22, 22, 30, M["frame"])
        for i in range(3):
            a = i * math.tau / 3 + 0.5
            seg_box("Cradle brace", (math.cos(a) * 20, math.sin(a) * 20, 28), (math.cos(a) * 36, math.sin(a) * 36, 22), 3.0, 3.0, M["brass"], 0.2)


# ====================================================================== Forebear echo-stone
def echo_stone():
    pts = [(-9, -30), (9, -30), (13, -22), (13, 24), (7, 32), (-7, 32), (-13, 24), (-13, -22)]
    poly_prism("Slab", pts, -6, 10, M["stone"], inset=3.5, bevel=0.6)
    box("Rune seam", (2.0, 50, 1.2), (0, 0, 10.2), M["dark"], 0.2)
    for i in range(5):
        box("Carving", (9, 3, 0.8), (0, -20 + i * 10, 9.8), M["dark"], 0.2, rot=(0, 0, 0.3 * (1 if i % 2 else -1)))


SPRITES = [
    ("stations/hold", 300, hold_static), ("stations/hold_ring", 300, hold_ring),
    ("stations/smelter", 300, smelter_static), ("stations/smelter_ring", 300, smelter_ring),
] + [(f"drill/stage_{n}", 220, (lambda n=n: drill_stage(n))) for n in range(1, 7)] + [
    ("props/echo_stone", (32, 72), echo_stone),
]


def clear():
    for ob in list(hv_kit.SHIP.objects):
        bpy.data.objects.remove(ob, do_unlink=True)


def main():
    import json
    meta = {}
    for name, size, fn in SPRITES:
        if ONLY and ONLY not in name:
            continue
        clear()
        fn()
        w, h = (size, size) if isinstance(size, (int, float)) else size
        # rendered at twice the final size; world_post.py halves it
        ppu = 2 * (1024 / 300 if w >= 300 else (900 / 220 if w >= 220 else 8)) * (0.5 if QUICK else 1)
        cam.location = (0, 0, 200)
        cam.rotation_euler = (0, 0, 0)
        cam.data.ortho_scale = max(w, h)
        r.resolution_x, r.resolution_y = int(w * ppu), int(h * ppu)
        DEPTH_MR.inputs[1].default_value, DEPTH_MR.inputs[2].default_value = 165, 215
        key = name.replace("/", "__")
        beauty_look()
        vl.material_override = None
        r.filepath = os.path.join(RAW, key + "_beauty.png")
        bpy.ops.render.render(write_still=True)
        pass_look()
        for pn, pm in (("norm", MN), ("id", MI), ("depth", MD)):
            vl.material_override = pm
            r.filepath = os.path.join(RAW, f"{key}_{pn}.png")
            bpy.ops.render.render(write_still=True)
        vl.material_override = None
        meta[name] = {"w": w, "h": h, "ppu": ppu}
        print("rendered", name, flush=True)
    with open(os.path.join(OUT, "world_meta.json"), "w") as f:
        json.dump(meta, f, indent=1)
    print("done")


setup_cycles(16 if QUICK else 48, cpu=CPU)
MN, MI, MD, DEPTH_MR = pass_mats()
import traceback
try:
    main()
except Exception:
    with open(os.path.join(OUT, "error.txt"), "w") as f:
        f.write(traceback.format_exc())
    raise
