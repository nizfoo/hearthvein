"""Shared Blender kit for Hearthvein ship art: worn-metal materials, kit-bash geometry helpers,
the light rig, an orthographic camera and the flat passes the ink step needs.
Imported by ship_concepts.py (concept renders) and ship_parts.py (in-game part sprites)."""
import sys, os, math, random
import bpy, bmesh
from mathutils import Vector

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


def make_mats(tier, paint_hex=None):
    """paint_hex overrides the guild paint colour (the game renders it pale so livery can tint it)."""
    lodge = tier >= 3
    return {
        "frame": worn("Frame", "3b4148", metal=0.55, rough=0.5, chips=0.4, soot=0.4),
        "dark": worn("Dark metal", "1f2226", metal=0.8, rough=0.45, wear="7d858e", chips=0.2, grime=0.6),
        "paint": worn("Guild paint", paint_hex or ("7c2a1d" if lodge else "c07a2a"), rough=0.6, chips=0.35 if lodge else 0.75,
                      edge=0.7 if lodge else 1.0, soot=0.25 if lodge else 0.45, panels=True),
        "paint2": worn("Guild paint plain", paint_hex or ("7c2a1d" if lodge else "c07a2a"), rough=0.6, chips=0.35 if lodge else 0.75,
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


def setup_cycles(samples=96, cpu=False):
    r.engine = "CYCLES"
    dev = "CPU"
    if cpu:
        print("Cycles device -> CPU (asked)")
        sc.cycles.samples = samples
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
    sc.cycles.samples = samples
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



__all__ = [n for n in dir() if not n.startswith("__")]
