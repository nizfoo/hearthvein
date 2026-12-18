"""Hearthvein ship concepts: a rugged mining tug in four upgrade tiers.

Builds each tier from kit-bashed parts (plates, rivets, grilles, pipes, thrusters), shades it in Cycles with
edge wear, crevice grime, soot streaks and panel seams, and renders two views per tier:
  top  - straight down, nose up (the game's view)
  q    - three-quarter hero view
Beside each beauty render it writes flat passes for the ink step (normals, part ids, depth) using Eevee.
Ink lines and glow are added afterwards by tools/blender/ink_ship.py.

  blender -b --factory-startup --python tools/blender/ship_concepts.py -- <outdir> [tiers=0123] [quick]
"""
import sys, os, math, random
import bpy, bmesh
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = argv[0] if argv else os.path.join(os.environ.get("TEMP", "/tmp"), "hv_ships")
TIERS = [int(c) for c in (argv[1] if len(argv) > 1 else "0123")]
QUICK = "quick" in argv
os.makedirs(OUT, exist_ok=True)

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from hv_kit import *  # noqa: F401,F403


def build(t):
    M = make_mats(t)
    _RIV.clear()
    random.seed(10 + t)
    skin = M["frame"] if t == 0 else M["paint"]
    # ---- the hull: a long armoured coffin, narrow at the prow, broad at the drive
    prism("Hull", HULL, -3.0, 2.8, M["frame"], inset=1.6, bevel=0.35)
    prism("Keel", [(x - 0.5, y * 0.78) for (x, y) in HULL], -5.2, -2.8, M["dark"], inset=1.0, bevel=0.3)
    for x in (-9, -1, 7):
        box("Keel rib", (1.8, hull_hw(x) * 2 + 0.6, 2.2), (x, 0, -3.6), M["frame"], 0.25)
    # spine channel down the middle: pipes and greebles live here
    pipe("Spine main", [(5, 0.7, 3.0), (-4, 0.7, 3.1), (-12, 0.7, 3.0)], 0.5, M["brass"] if t >= 2 else M["rubber"])
    pipe("Spine aux", [(5, -0.6, 2.9), (-4, -0.7, 3.0), (-12, -0.6, 2.9)], 0.35, M["rubber"])
    greebles(-11, 3, -0.4, 0.4, 2.8, 2 + t, [M["dark"], M["frame"]], seed=30 + t)
    # ---- cockpit wheelhouse and canopy
    prism("Wheelhouse", [(16.5, 2.0), (12.5, 4.6), (5, 4.6), (3, 3.0)], 2.4, 7.0, M["primer"] if t == 0 else skin, inset=1.3, bevel=0.3)
    prism("Canopy", [(14.4, 1.4), (12.2, 3.0), (8.6, 3.0), (7.6, 2.0)], 6.5, 7.5, M["glass"], inset=0.45, bevel=0.15)
    for x in (9.6, 11.6, 13.4):
        box("Canopy bar", (0.5, 6.4 if x < 13 else 3.6, 0.6), (x, 0, 7.55), M["frame"], 0.1)
    box("Brow", (0.9, 6.0, 0.9), (15.3, 0, 6.1), M["brass"] if t >= 2 else M["frame"], 0.15, rot=(0, 0.5, 0))
    rivets((5.2, -3.3, 7.05), (5.2, 3.3, 7.05), 6, M["brass"])
    # ---- drive housing
    prism("Drive housing", [(-12.0, 7.4), (-13.4, 9.0), (-23.0, 9.0), (-24.6, 7.4)], -2.4, 4.6, skin, inset=1.0, bevel=0.35)
    box("Drive collar", (1.2, 18.6, 1.4), (-12.6, 0, 3.9), M["dark"], 0.15)
    for s in (-1, 1):
        grille((-18.6, 4.6 * s), 3.4, 6.4, 7, M, 4.55)
        rivets((-23.4, 7.6 * s, 4.6), (-13.8, 7.6 * s, 4.6), 6, M["brass"])
        greebles(-23, -14, 9.4 * s, 9.4 * s, -1.6, 3, [M["dark"], M["frame"]], seed=t * 9 + s)
        pipe("Fuel line", [(-13, 7.6 * s, 3.2), (-8, 8.2 * s, 2.4), (0, 8.3 * s, 2.0), (7, 7.6 * s, 2.0)], 0.4, M["brass"] if t >= 2 else M["rubber"])
    # ---- thrusters
    def thr(y, s, z=0.6, bell="dark"):
        thruster(-24.6 - 2.5 * s, y, z, s, M, bell)
    if t == 0:
        for s in (-1, 1):
            thr(4.2 * s, 0.8)
    elif t == 1:
        for s in (-1, 1):
            thr(4.4 * s, 0.98)
    elif t == 2:
        thr(0, 1.12)
        for s in (-1, 1):
            thr(5.9 * s, 0.84, 0.4)
    else:
        for s in (-1, 1):
            thr(3.4 * s, 1.08, bell="brass")
            prism("Outrigger", [(-14, 2.0), (-16, 2.6), (-25, 2.6), (-26, 2.0)], -2.0, 3.0, M["paint"], inset=0.6, bevel=0.25,
                  loc=(0, 11.6 * s, 0))
            box("Outrigger strut", (5, 3.4, 1.6), (-19.5, 9.4 * s, 0.6), M["dark"], 0.2)
            thruster(-26.0 - 2.2, 11.6 * s, 0.4, 0.88, M, "brass")
    # ---- mining laser
    if t == 0:
        box("Laser arm", (6, 2.6, 2.2), (21, 0, 0.6), M["frame"], 0.3)
        cyl("Emitter", 1.1, 5, (25.8, 0, 0.6), AX, M["brass"])
        cyl("Lens", 0.75, 0.5, (28.5, 0, 0.6), AX, M["cyan"])
        pipe("Laser feed", [(15, 1.8, 2.8), (19, 2.2, 2.2), (23, 1.4, 1.6)], 0.3, M["rubber"])
    elif t == 1:
        box("Laser arm", (6, 3.0, 2.6), (21, 0, 0.7), M["frame"], 0.3)
        prism("Laser shroud", [(26, 1.4), (24.5, 2.2), (20.5, 2.2), (19.5, 1.6)], -1.0, 2.8, M["paint2"], inset=0.5, bevel=0.2)
        cyl("Emitter", 1.3, 5.6, (27.6, 0, 0.8), AX, M["brass"])
        cyl("Lens", 0.9, 0.5, (30.6, 0, 0.8), AX, M["cyan"])
    else:
        box("Laser arm", (7, 3.4, 3.0), (21.5, 0, 0.8), M["frame"], 0.35)
        cyl("Emitter", 1.7, 8.0, (29, 0, 0.8), AX, M["brass"])
        for i in range(7):
            box("Heat fin", (0.32, 4.8, 4.8), (26.2 + i * 0.75, 0, 0.8), M["dark"], 0.06)
        cone("Muzzle", 1.7, 2.3, 1.4, (33.6, 0, 0.8), AX, M["frame"], bevel=0.1)
        cyl("Lens", 1.2, 0.5, (34.4, 0, 0.8), AX, M["cyan"])
        if t >= 3:
            for x in (30.3, 31.4, 32.5):
                torus("Phase coil", 2.5, 0.32, (x, 0, 0.8), AX, M["violet"])
            pipe("Coil feed", [(18, 2.0, 3.2), (25, 3.2, 3.6), (30.3, 2.6, 2.4)], 0.3, M["brass"])
    # ---- cargo
    pods = [1] if t == 0 else ([1, -1] if t == 1 else [])
    for s in pods:
        y = 11.6 * s
        cyl("Cargo pod", 3.0, 16, (-2.5, y, -0.2), AX, M["paint2"], seg=28, bevel=0.2)
        cone("Pod cap", 3.0, 1.8, 1.5, (6.25, y, -0.2), AX, M["frame"], seg=28)
        cone("Pod cap", 3.0, 1.8, 1.5, (-11.25, y, -0.2), AXB, M["frame"], seg=28)
        for x in (-8, -3, 2, 5.4):
            cyl("Pod rib", 3.3, 0.7, (x, y, -0.2), AX, M["frame"], seg=28, bevel=0.1)
        for x in (-7, 2.5):
            box("Pod strut", (2.4, 2.6, 1.6), (x, 9.4 * s, 0.0), M["dark"], 0.2)
        box("Pod hatch", (2.6, 2.0, 0.35), (-5.5, y, 2.95), M["stencil"], 0.08)
    if t == 0:
        for yy in (-9.4, -14.0):
            box("Rack rail", (17, 0.7, 0.7), (-2.5, yy, -0.8), M["frame"], 0.1)
        for x in (-10, -4.5, 1, 5.5):
            box("Rack brace", (0.7, 5.3, 0.7), (x, -11.7, -0.8), M["frame"], 0.1)
        box("Crate", (5.6, 4.0, 3.4), (-2, -11.7, 1.1), M["primer"], 0.25)
        for x in (-3.7, -0.3):
            box("Strap", (0.55, 4.5, 3.7), (x, -11.7, 1.1), M["rubber"], 0.08)
        text("ORE", 1.3, (-2, -11.7, 2.85), (0, 0, -math.pi / 2), M["stencil"])
    if t >= 2:
        for s in (-1, 1):
            for i, x in enumerate((-6.8, 1.6)):
                y = 12.4 * s
                prism("Container", [(x + 4.0, 2.6), (x + 3.4, 3.1), (x - 3.4, 3.1), (x - 4.0, 2.6)], -2.6, 2.8,
                      M["paint"] if i else M["paint2"], inset=0.4, bevel=0.25, loc=(0, y, 0))
                for dx in (-2.4, 0, 2.4):
                    box("Container rib", (0.5, 6.4, 5.6), (x + dx, y, 0.1), M["frame"], 0.1)
                box("Container hatch", (2.0, 3.2, 0.3), (x + 1.2, y, 2.75), M["hazard"] if i == 0 else M["stencil"], 0.08)
            box("Container rail", (17, 0.9, 1.0), (-2.6, 9.2 * s, 2.0), M["frame"], 0.15)
            if t >= 3:
                prism("Pauldron", [(10, 2.8), (8.6, 3.6), (4.6, 3.6), (4.6, 2.8)], 0.5, 4.2, M["brass"], inset=0.8, bevel=0.3,
                      loc=(0, 12.4 * s, 0))
    # ---- armour plating (upgrade): faceted plates following the hull
    if t == 0:
        for (x, y, r) in ((-8, 4.4, 0.12), (-1, -4.6, -0.08), (2.5, 5.0, 0.2)):
            box("Patch plate", (4.0, 3.0, 0.4), (x, y, 2.9), M["primer"], 0.08, rot=(0, 0, r))
            for dy in (-1.1, 1.1):
                rivets((x - 1.6, y + dy, 3.16), (x + 1.6, y + dy, 3.16), 4, M["frame"], z_axis=(0, 0, r))
        text("07", 2.8, (-5, -4.6, 2.85), (0, 0, -math.pi / 2), M["stencil"])
    else:
        for s in (-1, 1):
            prism("Shoulder plate", [(14.5, 4.9 * s), (9.2, 8.2 * s), (4.0, 8.2 * s), (4.0, 4.9 * s)], 2.6, 3.8,
                  M["hazard"] if t >= 2 else M["paint"], inset=0.5, bevel=0.2, mirror=False)
            for (x0, x1) in ((2.8, -4.2), (-5.0, -11.8)):
                prism("Armour plate", [(x0, 1.5 * s), (x0, 8.0 * s), (x1, hull_hw(x1) - 0.6), (x1, 1.5 * s)] if s > 0 else
                      [(x0, -1.5), (x1, -1.5), (x1, -(hull_hw(x1) - 0.6)), (x0, -8.0)],
                      2.6, 3.9, M["paint"], inset=0.45, bevel=0.2, mirror=False)
                rv = M["brass"] if t >= 2 else M["frame"]
                rivets((x0 - 0.6, 7.2 * s, 3.92), (x1 + 0.6, 7.4 * s, 3.92), 5, rv)
                rivets((x0 - 0.6, 2.2 * s, 3.92), (x1 + 0.6, 2.2 * s, 3.92), 5, rv)
                if t >= 3:
                    box("Brass trim", (abs(x0 - x1), 0.45, 0.3), ((x0 + x1) / 2, 8.1 * s, 3.85), M["brass"], 0.06)
                    xm = (x0 + x1) / 2
                    box("Rune groove", (0.4, 4.0, 0.16), (xm, 4.9 * s, 3.95), M["mint"], 0.0)
                    box("Rune notch", (1.6, 0.36, 0.16), (xm + 0.9, 3.4 * s, 3.95), M["mint"], 0.0)
                    box("Rune notch", (1.0, 0.36, 0.16), (xm - 0.7, 6.4 * s, 3.95), M["mint"], 0.0)
        if t < 3:
            text("07", 2.6, (-1.0, -4.8, 3.95), (0, 0, -math.pi / 2), M["stencil"])
        else:
            text("07", 2.2, (-21.5, 0, 4.65), (0, 0, -math.pi / 2), M["stencil"])
    # ---- survey scanner (upgrade)
    if t == 0:
        cyl("Antenna", 0.2, 6, (-15.5, 6.0, 7.4), (0, 0, 0), M["frame"], seg=8, bevel=0)
        sphere("Antenna tip", 0.35, (-15.5, 6.0, 10.4), M["red"])
    dishes = [] if t == 0 else ([(-14.8, -6.4)] if t < 3 else [(-14.8, -6.4), (-14.8, 6.4)])
    for (x, y) in dishes:
        cyl("Dish mast", 0.45, 3.0, (x, y, 6.0), (0, 0, 0), M["frame"], seg=10)
        cone("Dish", 0.5, 2.7, 1.1, (x, y, 7.8), (0.45, -0.3, 0), M["stencil"] if t < 3 else M["brass"], seg=28)
        cyl("Dish feed", 0.2, 2.2, (x + 0.2, y - 0.3, 8.8), (0.45, -0.3, 0), M["dark"], seg=8, bevel=0)
    # ---- prow breaker and ore vacuum (tier 2+)
    if t >= 2:
        for s in (-1, 1):
            box("Prow breaker", (9, 2.0, 4.6), (20.5, 3.2 * s, 0.2), M["frame"], 0.35, rot=(0, 0, -0.55 * s), taper=(0.8, 0.7))
            box("Breaker edge", (8, 0.6, 3.6), (21.2, 4.3 * s, 0.2), M["brass"], 0.15, rot=(0, 0, -0.55 * s))
        cone("Vacuum funnel", 1.8, 4.0, 5.0, (22, 0, -4.6), AX, M["frame"], seg=28, bevel=0.15)
        cyl("Vacuum throat", 3.4, 0.3, (24.4, 0, -4.6), AX, M["dark"], seg=28)
        torus("Vacuum ring", 4.0, 0.35, (24.5, 0, -4.6), AX, M["brass"])
    # ---- salvage scraper arm (tier 2+)
    if t >= 2:
        sh, el, wr = (7, -8.6, 2.4), (13.5, -13.8, 1.8), (19.4, -14.4, 1.6)
        cyl("Arm shoulder", 1.4, 2.0, sh, (0, 0, 0), M["brass"], seg=16)
        seg_box("Arm upper", sh, el, 1.7, 1.7, M["paint"])
        cyl("Arm elbow", 1.2, 2.2, el, (0, 0, 0), M["brass"], seg=16)
        seg_box("Arm fore", el, wr, 1.4, 1.4, M["paint2"])
        pipe("Arm hydraulic", [(7.8, -7.8, 3.6), (10.6, -11.2, 3.2), (13.0, -13.0, 2.8)], 0.3, M["brass"])
        cyl("Cutter", 2.7, 0.7, (wr[0] + 0.8, wr[1], wr[2]), (0, 0, 0), M["hazard"], seg=32, bevel=0.08)
        cyl("Cutter hub", 0.9, 1.4, (wr[0] + 0.8, wr[1], wr[2]), (0, 0, 0), M["dark"], seg=12)
        for i in range(18):
            a = i / 18 * math.tau
            box("Tooth", (0.7, 0.45, 0.55), (wr[0] + 0.8 + math.cos(a) * 2.95, wr[1] + math.sin(a) * 2.95, wr[2]),
                M["frame"], 0.05, rot=(0, 0, a + 0.5))
    # ---- cryo tanks and the hearth lantern (tier 3)
    if t >= 3:
        for s in (-1, 1):
            cyl("Cryo tank", 1.3, 9.0, (-4.6, 4.6 * s, 5.2), AX, M["cryo"], seg=24, bevel=0.2)
            for x in (-9.1, -0.1):
                cyl("Tank cap", 1.45, 0.8, (x, 4.6 * s, 5.2), AX, M["brass"], seg=24, bevel=0.1)
            cyl("Tank band", 1.42, 0.5, (-4.6, 4.6 * s, 5.2), AX, M["brass"], seg=24, bevel=0.05)
            for x in (-7.5, -1.7):
                box("Tank cradle", (0.8, 2.6, 1.6), (x, 4.6 * s, 4.2), M["dark"], 0.1)
        cyl("Lantern base", 1.9, 0.9, (-18.6, 0, 5.0), (0, 0, 0), M["brass"], seg=24)
        sphere("Hearth core", 1.15, (-18.6, 0, 7.1), M["amber"])
        for i in range(6):
            a = i / 6 * math.tau
            cyl("Cage bar", 0.17, 4.0, (-18.6 + math.cos(a) * 1.55, math.sin(a) * 1.55, 7.3), (0, 0, 0), M["brass"], seg=8, bevel=0)
        cone("Lantern cap", 1.9, 0.6, 1.0, (-18.6, 0, 9.7), (0, 0, 0), M["brass"], seg=24)
    # ---- small life: RCS quads, nav lights, masts
    if t >= 1:
        for (x, s) in ((12, 1), (12, -1)):
            rcs(x, (hull_hw(x) + 0.4) * s, 0.6, M, s)
        if t < 3:
            for s in (-1, 1):
                rcs(-21, 9.6 * s, 1.0, M, s)
    tail = 8.6 if t < 3 else 13.6
    sphere("Nav port", 0.45, (-24.6, tail, 3.0), M["red"])
    sphere("Nav starboard", 0.45, (-24.6, -tail, 3.0), M["green"])
    if t >= 2:
        cyl("Mast", 0.25, 5.0, (-13.6, -6.4 if t < 3 else 0, 6.2 if t < 3 else 3.4), (0, 0, 0), M["frame"], seg=8, bevel=0)
        sphere("Mast light", 0.4, (-13.6, -6.4 if t < 3 else 0, 8.8 if t < 3 else 6.0), M["amber"])


VIEWS = {
    "top": dict(res=(1200, 1200), scale=86, loc=(1.0, 0, 200), rot=(0, 0, -math.pi / 2), depth=(185, 215)),
    "q": dict(res=(1600, 1200), scale=70, el=50, az=-42, dist=200, target=(3, -1, 0), depth=(165, 235)),
}


def place(v):
    if "rot" in v:
        cam.location = v["loc"]
        cam.rotation_euler = v["rot"]
    else:
        el, az = math.radians(v["el"]), math.radians(v["az"])
        d = Vector((math.cos(el) * math.cos(az), math.cos(el) * math.sin(az), math.sin(el)))
        tgt = Vector(v["target"])
        cam.location = tgt + d * v["dist"]
        cam.rotation_euler = (-d).to_track_quat("-Z", "Z").to_euler()
    cam.data.ortho_scale = v["scale"]
    s = 0.5 if QUICK else 1.0
    r.resolution_x, r.resolution_y = int(v["res"][0] * s), int(v["res"][1] * s)


setup_cycles(24 if QUICK else 96, cpu="cpu" in argv)
MN, MI, MD, DEPTH_MR = pass_mats()


def main():
  for t in TIERS:
      clear_ship()
      build(t)
      print("tier", t, "objects", len(SHIP.objects))
      for vn, v in VIEWS.items():
          place(v)
          beauty_look()
          vl.material_override = None
          r.filepath = os.path.join(OUT, f"t{t}_{vn}_beauty.png")
          bpy.ops.render.render(write_still=True)
          pass_look()
          DEPTH_MR.inputs[1].default_value, DEPTH_MR.inputs[2].default_value = v["depth"]
          for pn, pm in (("norm", MN), ("id", MI), ("depth", MD)):
              vl.material_override = pm
              r.filepath = os.path.join(OUT, f"t{t}_{vn}_{pn}.png")
              bpy.ops.render.render(write_still=True)
          vl.material_override = None
          print("rendered", t, vn, flush=True)
print("done")


import traceback
try:
    main()
except Exception:
    with open(os.path.join(OUT, "error.txt"), "w") as f:
        f.write(traceback.format_exc())
    raise
