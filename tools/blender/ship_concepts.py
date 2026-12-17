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

sc = bpy.context.scene
for ob in list(bpy.data.objects):
    bpy.data.objects.remove(ob, do_unlink=True)
SHIP = bpy.data.collections.new("Ship")
sc.collection.children.link(SHIP)
RIG = bpy.data.collections.new("Rig")
sc.collection.children.link(RIG)
vl = bpy.context.view_layer
vl.active_layer_collection = vl.layer_collection.children["Ship"]


def srgb(h):
    h = h.lstrip("#")
    c = [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return tuple((x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4) for x in c) + (1.0,)


# ======================================================================= materials
def _nt(name):
    m = bpy.data.materials.new(name)
    try:
        m.use_nodes = True
    except Exception:
        pass
    for n in list(m.node_tree.nodes):
        m.node_tree.nodes.remove(n)
    return m, m.node_tree


def _ramp(nt, inp, a, b, ca=(0, 0, 0, 1), cb=(1, 1, 1, 1), const=False):
    r = nt.nodes.new("ShaderNodeValToRGB")
    if const:
        r.color_ramp.interpolation = "CONSTANT"
    e = r.color_ramp.elements
    e[0].position, e[0].color = a, ca
    e[1].position, e[1].color = b, cb
    nt.links.new(inp, r.inputs[0])
    return r.outputs[0]


def _math(nt, op, a, b=None, clamp=True):
    m = nt.nodes.new("ShaderNodeMath")
    m.operation = op
    m.use_clamp = clamp
    for i, v in enumerate((a, b)):
        if v is None:
            continue
        if isinstance(v, (int, float)):
            m.inputs[i].default_value = v
        else:
            nt.links.new(v, m.inputs[i])
    return m.outputs[0]


def _mix(nt, fac, a, b, blend="MIX"):
    m = nt.nodes.new("ShaderNodeMix")
    m.data_type = "RGBA"
    m.blend_type = blend
    for sock, v in ((m.inputs[0], fac), (m.inputs[6], a), (m.inputs[7], b)):
        if isinstance(v, (int, float)) or (isinstance(v, tuple)):
            sock.default_value = v
        else:
            nt.links.new(v, sock)
    return m.outputs[2]


def _noise(nt, vec, scale, detail=8.0, rough=0.6, stretch=None):
    n = nt.nodes.new("ShaderNodeTexNoise")
    n.inputs["Scale"].default_value = scale
    n.inputs["Detail"].default_value = detail
    n.inputs["Roughness"].default_value = rough
    if stretch:
        mp = nt.nodes.new("ShaderNodeMapping")
        mp.inputs["Scale"].default_value = stretch
        nt.links.new(vec, mp.inputs[0])
        vec = mp.outputs[0]
    nt.links.new(vec, n.inputs["Vector"])
    return n.outputs["Fac"]


def worn(name, base, metal=0.0, rough=0.55, wear="9aa3ad", edge=1.0, chips=0.5, grime=0.75, soot=0.35,
         panels=False, stripes=None, emit=None, emit_str=0.0):
    """Painted (or bare) metal that has been used hard: chipped edges, grime in the crevices, soot, seams."""
    m, nt = _nt(name)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bs = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(bs.outputs[0], out.inputs["Surface"])
    tc = nt.nodes.new("ShaderNodeTexCoord")
    obj = tc.outputs["Object"]
    # --- edge mask from the bevel trick: where the rounded normal leaves the true one, we're on an edge
    bev = nt.nodes.new("ShaderNodeBevel")
    bev.samples = 8
    bev.inputs["Radius"].default_value = 0.22
    geo = nt.nodes.new("ShaderNodeNewGeometry")
    dot = nt.nodes.new("ShaderNodeVectorMath")
    dot.operation = "DOT_PRODUCT"
    nt.links.new(bev.outputs[0], dot.inputs[0])
    nt.links.new(geo.outputs["Normal"], dot.inputs[1])
    mr = nt.nodes.new("ShaderNodeMapRange")
    mr.inputs[1].default_value, mr.inputs[2].default_value = 0.80, 0.985
    mr.inputs[3].default_value, mr.inputs[4].default_value = 1.0, 0.0
    nt.links.new(dot.outputs["Value"], mr.inputs[0])
    brk = _ramp(nt, _noise(nt, obj, 1.1, 12, 0.7), 0.40, 0.56)
    edge_m = _math(nt, "MULTIPLY", _math(nt, "MULTIPLY", mr.outputs[0], brk), edge)
    chip = _math(nt, "MULTIPLY", _ramp(nt, _noise(nt, obj, 0.45, 10, 0.75), 0.63, 0.645), chips)
    scr = _math(nt, "MULTIPLY", _ramp(nt, _noise(nt, obj, 2.5, 4, 0.5, stretch=(6.0, 0.25, 0.25)), 0.68, 0.70), 0.6 * chips)
    wear_m = _math(nt, "MAXIMUM", _math(nt, "MAXIMUM", edge_m, chip), scr)
    # --- paint colour, with slow tonal variation
    col = srgb(base)
    var = _ramp(nt, _noise(nt, obj, 0.18, 4, 0.5), 0.3, 0.7, tuple(c * 0.78 for c in col[:3]) + (1,), tuple(min(1, c * 1.08) for c in col[:3]) + (1,))
    paint = var
    if stripes:
        wave = nt.nodes.new("ShaderNodeTexWave")
        wave.wave_type = "BANDS"
        wave.bands_direction = "DIAGONAL"
        wave.wave_profile = "SAW"
        wave.inputs["Scale"].default_value = 0.22
        wave.inputs["Distortion"].default_value = 0.0
        nt.links.new(obj, wave.inputs["Vector"])
        st = _ramp(nt, wave.outputs["Fac"], 0.0, 0.5, srgb(stripes[0]), srgb(stripes[1]), const=True)
        paint = st
    c = _mix(nt, wear_m, paint, srgb(wear))
    # --- seams
    if panels:
        br = nt.nodes.new("ShaderNodeTexBrick")
        br.inputs["Scale"].default_value = 0.11
        br.inputs["Mortar Size"].default_value = 0.012
        br.inputs["Brick Width"].default_value = 0.6
        br.inputs["Row Height"].default_value = 0.42
        br.inputs["Mortar Smooth"].default_value = 0.2
        br.offset = 0.0
        br.squash = 1.0
        nt.links.new(obj, br.inputs["Vector"])
        seam = br.outputs["Fac"]
        c = _mix(nt, _math(nt, "MULTIPLY", seam, 0.75), c, (0.02, 0.018, 0.015, 1))
    # --- grime in crevices (ambient occlusion) and soot streaks running aft
    ao = nt.nodes.new("ShaderNodeAmbientOcclusion")
    ao.samples = 8
    ao.inputs["Distance"].default_value = 1.6
    occ = _math(nt, "SUBTRACT", 1.0, ao.outputs["AO"])
    gr = _math(nt, "MULTIPLY", _math(nt, "POWER", occ, 0.7), grime)
    c = _mix(nt, gr, c, (0.035, 0.026, 0.018, 1))
    so = _ramp(nt, _noise(nt, obj, 1.0, 6, 0.55, stretch=(0.05, 1.6, 1.6)), 0.42, 0.75)
    c = _mix(nt, _math(nt, "MULTIPLY", _math(nt, "SUBTRACT", 1.0, so), soot), c, (0.05, 0.04, 0.035, 1))
    nt.links.new(c, bs.inputs["Base Color"])
    # --- metal / roughness follow the wear
    mm = nt.nodes.new("ShaderNodeMix")
    mm.data_type = "FLOAT"
    nt.links.new(wear_m, mm.inputs[0])
    mm.inputs[2].default_value, mm.inputs[3].default_value = metal, 1.0
    nt.links.new(mm.outputs[0], bs.inputs["Metallic"])
    rm = nt.nodes.new("ShaderNodeMix")
    rm.data_type = "FLOAT"
    nt.links.new(wear_m, rm.inputs[0])
    rm.inputs[2].default_value, rm.inputs[3].default_value = rough, 0.32
    nt.links.new(_math(nt, "ADD", rm.outputs[0], _math(nt, "MULTIPLY", gr, 0.3)), bs.inputs["Roughness"])
    # --- bump: fine grain plus recessed seams
    h = _math(nt, "MULTIPLY", _noise(nt, obj, 6.0, 6, 0.6), 0.25)
    if panels:
        h = _math(nt, "SUBTRACT", h, seam, clamp=False)
    bump = nt.nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.35
    bump.inputs["Distance"].default_value = 0.08
    nt.links.new(h, bump.inputs["Height"])
    nt.links.new(bump.outputs[0], bs.inputs["Normal"])
    if emit:
        bs.inputs["Emission Color"].default_value = srgb(emit)
        bs.inputs["Emission Strength"].default_value = emit_str
    return m


def glow(name, hexc, strength=6.0):
    m, nt = _nt(name)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    em = nt.nodes.new("ShaderNodeEmission")
    em.inputs[0].default_value = srgb(hexc)
    em.inputs[1].default_value = strength
    nt.links.new(em.outputs[0], out.inputs["Surface"])
    m["hv_glow"] = True
    return m


def glass(name, tint, emit, es):
    m, nt = _nt(name)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bs = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bs.inputs["Base Color"].default_value = srgb(tint)
    bs.inputs["Roughness"].default_value = 0.08
    bs.inputs["Coat Weight"].default_value = 1.0
    tc = nt.nodes.new("ShaderNodeTexCoord")
    fr = _ramp(nt, _noise(nt, tc.outputs["Object"], 1.4, 8, 0.7), 0.35, 0.7, (0.4, 0.4, 0.4, 1), (1.0, 1.0, 1.0, 1))
    bs.inputs["Emission Color"].default_value = srgb(emit)
    em = nt.nodes.new("ShaderNodeMath")
    em.operation = "MULTIPLY"
    em.inputs[1].default_value = es
    nt.links.new(fr, em.inputs[0])
    nt.links.new(em.outputs[0], bs.inputs["Emission Strength"])
    nt.links.new(bs.outputs[0], out.inputs["Surface"])
    return m


def make_mats(tier):
    lodge = tier >= 3
    return {
        "frame": worn("Frame", "3b4148", metal=0.55, rough=0.5, chips=0.4, soot=0.4),
        "dark": worn("Dark metal", "1f2226", metal=0.8, rough=0.45, wear="7d858e", chips=0.2, grime=0.6),
        "paint": worn("Guild paint", "7c2a1d" if lodge else "c07a2a", rough=0.6, chips=0.35 if lodge else 0.75,
                      edge=0.7 if lodge else 1.0, soot=0.25 if lodge else 0.45, panels=True),
        "paint2": worn("Guild paint plain", "7c2a1d" if lodge else "c07a2a", rough=0.6, chips=0.35 if lodge else 0.75,
                       edge=0.7 if lodge else 1.0, soot=0.25 if lodge else 0.45),
        "primer": worn("Primer", "6b7262", rough=0.7, chips=0.9, soot=0.5),
        "hazard": worn("Hazard", "d9a520", rough=0.6, chips=0.8, stripes=("e0ab22", "17140f")),
        "brass": worn("Brass", "c8913f", metal=1.0, rough=0.32, wear="f3d08a", chips=0.0, grime=0.85, soot=0.2),
        "rubber": worn("Rubber", "17181a", rough=0.85, wear="2c2e31", chips=0.0, grime=0.3, soot=0.0),
        "stencil": worn("Stencil", "e4dcc8", rough=0.6, chips=0.9, soot=0.3),
        "glass": glass("Canopy", "1d3a48", "ffb060", 0.12),
        "cryo": glass("Cryo", "0e2a33", "5fe6ff", 1.6),
        "amber": glow("Glow amber", "ffab2e", 7.0),
        "fire": glow("Glow fire", "ffc46a", 9.0),
        "cyan": glow("Glow cyan", "38e1ff", 8.0),
        "mint": glow("Glow mint", "4dffb5", 5.0),
        "violet": glow("Glow violet", "a46bff", 6.0),
        "red": glow("Glow red", "ff3d2e", 6.0),
        "green": glow("Glow green", "3dff7a", 6.0),
    }


# ======================================================================= geometry helpers
def _obj(name, me, mat, loc, rot):
    ob = bpy.data.objects.new(name, me)
    SHIP.objects.link(ob)
    ob.location = loc
    ob.rotation_euler = rot
    if mat is not None and len(me.materials) == 0:
        me.materials.append(mat)
    return ob


def box(name, size, loc, mat, bevel=0.3, rot=(0, 0, 0), taper=(1.0, 1.0), shift=(0.0, 0.0)):
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co.x *= size[0]
        v.co.y *= size[1]
        v.co.z *= size[2]
        if v.co.z > 0:
            v.co.x = v.co.x * taper[0] + shift[0]
            v.co.y = v.co.y * taper[1] + shift[1]
    bm.to_mesh(me)
    bm.free()
    ob = _obj(name, me, mat, loc, rot)
    if bevel > 0:
        b = ob.modifiers.new("Bevel", "BEVEL")
        b.width = bevel
        b.segments = 2
        b.limit_method = "ANGLE"
    return ob


def cone(name, r1, r2, depth, loc, rot, mat, seg=20, bevel=0.0):
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=seg, radius1=r1, radius2=r2, depth=depth)
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = len(p.vertices) == 4
    ob = _obj(name, me, mat, loc, rot)
    if bevel > 0:
        b = ob.modifiers.new("Bevel", "BEVEL")
        b.width = bevel
        b.segments = 2
        b.limit_method = "ANGLE"
    return ob


AX = (0, math.pi / 2, 0)      # cylinder axis along +X
AXB = (0, -math.pi / 2, 0)    # along -X (radius1 at the +X end)
AY = (math.pi / 2, 0, 0)      # along Y


def cyl(name, r, depth, loc, rot, mat, seg=20, bevel=0.15):
    return cone(name, r, r, depth, loc, rot, mat, seg, bevel)


def torus(name, R, r, loc, rot, mat):
    bpy.ops.mesh.primitive_torus_add(major_radius=R, minor_radius=r, major_segments=32, minor_segments=10, location=loc, rotation=rot)
    ob = bpy.context.active_object
    ob.name = name
    ob.data.materials.append(mat)
    for p in ob.data.polygons:
        p.use_smooth = True
    return ob


def sphere(name, r, loc, mat):
    bpy.ops.mesh.primitive_uv_sphere_add(radius=r, segments=24, ring_count=12, location=loc)
    ob = bpy.context.active_object
    ob.name = name
    ob.data.materials.append(mat)
    for p in ob.data.polygons:
        p.use_smooth = True
    return ob


_RIV = {}


def rivets(a, b, n, mat, top=True, z_axis=(0, 0, 0)):
    key = mat.name
    if key not in _RIV:
        me = bpy.data.meshes.new("Rivet " + key)
        bm = bmesh.new()
        bmesh.ops.create_cone(bm, cap_ends=True, segments=8, radius1=0.32, radius2=0.22, depth=0.3)
        bm.to_mesh(me)
        bm.free()
        me.materials.append(mat)
        _RIV[key] = me
    a, b = Vector(a), Vector(b)
    for i in range(n):
        p = a.lerp(b, i / max(1, n - 1))
        _obj("Rivet", _RIV[key], None, p, z_axis)


def pipe(name, pts, r, mat):
    cu = bpy.data.curves.new(name, "CURVE")
    cu.dimensions = "3D"
    cu.bevel_depth = r
    cu.bevel_resolution = 3
    cu.use_fill_caps = True
    sp = cu.splines.new("BEZIER")
    sp.bezier_points.add(len(pts) - 1)
    for bp, p in zip(sp.bezier_points, pts):
        bp.co = p
        bp.handle_left_type = bp.handle_right_type = "AUTO"
    cu.materials.append(mat)
    ob = bpy.data.objects.new(name, cu)
    SHIP.objects.link(ob)
    return ob


def grille(c, w, l, n, M, z, rot=0.0):
    """A recessed vent: dark well with angled slats across it."""
    box("Vent well", (l, w, 0.6), (c[0], c[1], z), M["dark"], 0.15, rot=(0, 0, rot))
    for i in range(n):
        t = (i + 0.5) / n - 0.5
        dx, dy = math.cos(rot) * t * l, math.sin(rot) * t * l
        box("Vent slat", (l / n * 0.55, w * 0.92, 0.25), (c[0] + dx, c[1] + dy, z + 0.35), M["frame"], 0.05,
            rot=(0, 0.5, rot))
    box("Vent rim", (l + 0.8, w + 0.8, 0.35), (c[0], c[1], z - 0.05), M["frame"], 0.12, rot=(0, 0, rot))


def greebles(x0, x1, y0, y1, z, n, mats, seed):
    rnd = random.Random(seed)
    for _ in range(n):
        sx, sy, sz = rnd.uniform(0.8, 2.6), rnd.uniform(0.8, 2.2), rnd.uniform(0.3, 1.1)
        box("Greeble", (sx, sy, sz), (rnd.uniform(x0, x1), rnd.uniform(y0, y1), z + sz / 2), rnd.choice(mats), 0.12)


def thruster(x, y, z, s, M, bell="dark"):
    cyl("Thruster housing", 2.3 * s, 5 * s, (x, y, z), AX, M["frame"], bevel=0.25)
    for k in (-1.4, 0.4):
        cyl("Housing band", 2.55 * s, 0.6 * s, (x + k * s, y, z), AX, M["dark"], bevel=0.1)
    cone("Bell", 3.3 * s, 2.2 * s, 3.4 * s, (x - 4.0 * s, y, z), AX, M[bell], seg=24, bevel=0.15)
    cyl("Burn", 2.75 * s, 0.25, (x - 5.6 * s, y, z), AX, M["fire"])


def rcs(x, y, z, M, out_y):
    box("RCS block", (2.0, 1.6, 1.4), (x, y, z), M["frame"], 0.15)
    for dx in (-0.45, 0.45):
        cone("RCS nozzle", 0.45, 0.25, 0.9, (x + dx, y + 1.1 * out_y, z), (out_y * -math.pi / 2, 0, 0), M["dark"], seg=10)


def text(body, size, loc, rot, mat):
    cu = bpy.data.curves.new("Stencil", "FONT")
    cu.body = body
    cu.size = size
    cu.extrude = 0.06
    cu.align_x = "CENTER"
    cu.align_y = "CENTER"
    cu.materials.append(mat)
    ob = bpy.data.objects.new("Stencil", cu)
    SHIP.objects.link(ob)
    ob.location = loc
    ob.rotation_euler = rot
    return ob


def seg_box(name, a, b, w, h, mat, bevel=0.2):
    a, b = Vector(a), Vector(b)
    d = b - a
    ob = box(name, (d.length, w, h), (a + b) / 2, mat, bevel)
    ob.rotation_euler = (0, -math.atan2(d.z, d.xy.length), math.atan2(d.y, d.x))
    return ob


# ======================================================================= the ship, tier by tier
def prism(name, half, z0, z1, mat, inset=0.8, bevel=0.25, mirror=True, rot=(0, 0, 0), loc=(0, 0, 0)):
    """A faceted slab: a plan-view outline extruded from z0 to z1, its top face pulled in by `inset` (a chamfer).
    `half` lists (x, y) points of one side, front to back; mirror=True reflects them across the centreline."""
    pts = list(half) + ([(x, -y) for (x, y) in reversed(half)] if mirror else [])
    cx = sum(p[0] for p in pts) / len(pts)
    cy = sum(p[1] for p in pts) / len(pts)
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    bot = [bm.verts.new((x, y, z0)) for (x, y) in pts]
    top = []
    for (x, y) in pts:
        dx, dy = x - cx, y - cy
        L = math.hypot(dx, dy) or 1.0
        k = max(0.0, (L - inset) / L)
        top.append(bm.verts.new((cx + dx * k, cy + dy * k, z1)))
    n = len(pts)
    bm.faces.new(top)
    bm.faces.new(list(reversed(bot)))
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((bot[i], bot[j], top[j], top[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    ob = _obj(name, me, mat, loc, rot)
    if bevel > 0:
        b = ob.modifiers.new("Bevel", "BEVEL")
        b.width = bevel
        b.segments = 2
        b.limit_method = "ANGLE"
    return ob


HULL = [(21, 2.6), (9, 8.6), (-6, 8.6), (-12.5, 10.0), (-24.5, 8.4)]


def hull_hw(x):
    for (x0, y0), (x1, y1) in zip(HULL, HULL[1:]):
        if x1 <= x <= x0:
            return y0 + (y1 - y0) * (x0 - x) / (x0 - x1)
    return HULL[-1][1]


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


def clear_ship():
    for ob in list(SHIP.objects):
        bpy.data.objects.remove(ob, do_unlink=True)
    for coll in (bpy.data.meshes, bpy.data.curves, bpy.data.materials):
        for d in list(coll):
            if d.users == 0:
                coll.remove(d)


# ======================================================================= lights, cameras, passes
w = bpy.data.worlds.new("Void")
sc.world = w
try:
    w.use_nodes = True
except Exception:
    pass
bg = w.node_tree.nodes.get("Background")
bg.inputs[0].default_value = (0.012, 0.016, 0.026, 1)
bg.inputs[1].default_value = 1.0


def sun(nm, d, e, c, ang=0.03):
    ob = bpy.data.objects.new(nm, bpy.data.lights.new(nm, "SUN"))
    RIG.objects.link(ob)
    ob.data.energy = e
    ob.data.color = c
    ob.data.angle = ang
    ob.rotation_euler = Vector(d).normalized().to_track_quat("-Z", "Y").to_euler()


sun("Key", (-0.55, -0.75, -0.9), 5.0, (1.0, 0.9, 0.78))
sun("Rim", (0.9, 0.6, -0.25), 3.0, (0.42, 0.68, 1.0))
sun("Under", (0.2, -0.3, 1.0), 0.5, (1.0, 0.55, 0.3), ang=0.4)

cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
RIG.objects.link(cam)
cam.data.type = "ORTHO"
cam.data.clip_end = 1000
sc.camera = cam
r = sc.render
r.film_transparent = True
r.image_settings.file_format = "PNG"
r.image_settings.color_mode = "RGBA"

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


def _emit_mat(name):
    m, nt = _nt(name)
    m.use_fake_user = True
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    em = nt.nodes.new("ShaderNodeEmission")
    nt.links.new(em.outputs[0], out.inputs["Surface"])
    return m, nt, em


def pass_mats():
    mn, nt, em = _emit_mat("Pass normal")
    g = nt.nodes.new("ShaderNodeNewGeometry")
    a = nt.nodes.new("ShaderNodeVectorMath")
    a.operation = "MULTIPLY_ADD"
    nt.links.new(g.outputs["Normal"], a.inputs[0])
    a.inputs[1].default_value = (0.5, 0.5, 0.5)
    a.inputs[2].default_value = (0.5, 0.5, 0.5)
    nt.links.new(a.outputs[0], em.inputs[0])
    mi, nt, em = _emit_mat("Pass id")
    oi = nt.nodes.new("ShaderNodeObjectInfo")
    cc = nt.nodes.new("ShaderNodeCombineColor")
    cc.mode = "HSV"
    nt.links.new(oi.outputs["Random"], cc.inputs[0])
    cc.inputs[1].default_value = 1.0
    v = _math(nt, "FRACT", _math(nt, "MULTIPLY", oi.outputs["Random"], 13.0, clamp=False), None, clamp=False)
    nt.links.new(_math(nt, "ADD", _math(nt, "MULTIPLY", v, 0.6), 0.4), cc.inputs[2])
    nt.links.new(cc.outputs[0], em.inputs[0])
    md, nt, em = _emit_mat("Pass depth")
    cd = nt.nodes.new("ShaderNodeCameraData")
    mr = nt.nodes.new("ShaderNodeMapRange")
    nt.links.new(cd.outputs["View Z Depth"], mr.inputs[0])
    mr.inputs[3].default_value, mr.inputs[4].default_value = 1.0, 0.0
    nt.links.new(mr.outputs[0], em.inputs[0])
    return mn, mi, md, mr


EEVEE = "BLENDER_EEVEE_NEXT" if "BLENDER_EEVEE_NEXT" in [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items] else "BLENDER_EEVEE"


def setup_cycles():
    r.engine = "CYCLES"
    dev = "CPU"
    if "cpu" in argv:
        print("Cycles device -> CPU (asked)")
        sc.cycles.samples = 24 if QUICK else 64
        sc.cycles.use_denoising = True
        sc.cycles.use_adaptive_sampling = True
        sc.cycles.max_bounces = 6
        return
    try:
        prefs = bpy.context.preferences.addons["cycles"].preferences
        for kind in ("HIP", "OPTIX", "CUDA", "ONEAPI", "METAL"):
            try:
                prefs.compute_device_type = kind
            except Exception:
                continue
            prefs.get_devices()
            gpus = [d for d in prefs.devices if d.type == kind]
            if gpus:
                for d in prefs.devices:
                    d.use = d.type == kind
                sc.cycles.device = "GPU"
                dev = kind + ": " + ", ".join(d.name for d in gpus)
                break
    except Exception as e:
        print("GPU setup failed:", e)
    print("Cycles device ->", dev)
    sc.cycles.samples = 24 if QUICK else 96
    sc.cycles.use_denoising = True
    sc.cycles.use_adaptive_sampling = True
    sc.cycles.max_bounces = 6


def beauty_look():
    r.engine = "CYCLES"
    sc.view_settings.view_transform = "AgX"
    for look in ("AgX - Punchy", "Punchy", "None"):
        try:
            sc.view_settings.look = look
            break
        except Exception:
            continue
    sc.view_settings.exposure = 1.0


def pass_look():
    r.engine = EEVEE
    sc.view_settings.view_transform = "Standard"
    sc.view_settings.look = "None"
    sc.view_settings.exposure = 0.0
    try:
        sc.eevee.taa_render_samples = 4
    except Exception:
        pass


setup_cycles()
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
