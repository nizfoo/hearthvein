"""Comic-book concept frame for Hearthvein, rendered top-down in Blender (Eevee).

Look: ink outlines (inverted hull), cel shading in three hard bands (Shader to RGB + constant ramp),
surface grit from noise, hot emissive seams. Run headless:
  blender -b --factory-startup --python tools/blender/concept_comic.py -- <out.png>
"""
import sys, os, math, importlib.util, random
import bpy
from mathutils import Vector

out = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else os.path.join(os.environ.get("TEMP", "/tmp"), "hv_concept.png")
spec = importlib.util.spec_from_file_location("hvb", os.path.join(os.path.dirname(__file__), "hearthvein_blender.py"))
hv = importlib.util.module_from_spec(spec)
spec.loader.exec_module(hv)
random.seed(7)

for ob in list(bpy.data.objects):
    bpy.data.objects.remove(ob, do_unlink=True)
sc = bpy.context.scene
col = bpy.data.collections.new("Concept")
sc.collection.children.link(col)

# ---------------------------------------------------------------- render setup: a phone-shaped frame, 390 x 690 game units
W, H = 250.0, 442.0
r = sc.render
r.engine = hv._eevee_engine()
r.resolution_x, r.resolution_y = 1080, 1910
r.film_transparent = True
sc.view_settings.view_transform = "Standard"
cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
col.objects.link(cam)
cam.data.type = "ORTHO"
cam.data.ortho_scale = H
cam.location = (20, 40, 400)
cam.data.clip_end = 2000
sc.camera = cam


def sun(nm, d, e, c):
    ob = bpy.data.objects.new(nm, bpy.data.lights.new(nm, "SUN"))
    col.objects.link(ob)
    ob.data.energy = e
    ob.data.color = c
    ob.rotation_euler = Vector(d).normalized().to_track_quat("-Z", "Y").to_euler()


sun("Key", (1.0, -1.0, -1.1), 3.2, (1.0, 0.95, 0.88))
sun("Rim", (-1.2, 1.0, -0.5), 0.8, (0.45, 0.6, 1.0))


# ---------------------------------------------------------------- materials
def toon(name, hexcol, grit=0.3, bands=(0.32, 0.72, 1.18), glow=0.0):
    """Cel-shaded material: lighting quantised into hard bands, multiplied by colour and a grit noise."""
    mat = bpy.data.materials.new(name)
    try:
        mat.use_nodes = True
    except Exception:
        pass
    nt = mat.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    o = nt.nodes.new("ShaderNodeOutputMaterial")
    base = hv.hex_rgba(hexcol)
    if glow > 0:
        em = nt.nodes.new("ShaderNodeEmission")
        em.inputs[0].default_value = base
        em.inputs[1].default_value = glow
        nt.links.new(em.outputs[0], o.inputs["Surface"])
        mat["hv_glow"] = True
        return mat
    diff = nt.nodes.new("ShaderNodeBsdfDiffuse")
    s2r = nt.nodes.new("ShaderNodeShaderToRGB")
    nt.links.new(diff.outputs[0], s2r.inputs[0])
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.interpolation = "CONSTANT"
    els = ramp.color_ramp.elements
    els[0].position = 0.0
    els[0].color = (bands[0], bands[0], bands[0], 1)
    els[1].position = 0.12
    els[1].color = (bands[1], bands[1], bands[1], 1)
    e3 = els.new(0.45)
    e3.color = (bands[2], bands[2], bands[2], 1)
    nt.links.new(s2r.outputs[0], ramp.inputs[0])
    # grit: two noise scales, pushed toward dark speckle
    tc = nt.nodes.new("ShaderNodeTexCoord")
    nz = nt.nodes.new("ShaderNodeTexNoise")
    nz.inputs["Scale"].default_value = 0.35
    nz.inputs["Detail"].default_value = 8.0
    nt.links.new(tc.outputs["Object"], nz.inputs["Vector"])
    gr = nt.nodes.new("ShaderNodeValToRGB")
    gr.color_ramp.elements[0].position = 0.35
    gr.color_ramp.elements[0].color = (1 - grit, 1 - grit, 1 - grit, 1)
    gr.color_ramp.elements[1].position = 0.65
    gr.color_ramp.elements[1].color = (1, 1, 1, 1)
    nt.links.new(nz.outputs["Fac"], gr.inputs[0])
    m1 = nt.nodes.new("ShaderNodeMix")
    m1.data_type = "RGBA"
    m1.blend_type = "MULTIPLY"
    m1.inputs[0].default_value = 1.0
    nt.links.new(ramp.outputs[0], m1.inputs[6])
    m1.inputs[7].default_value = base
    m2 = nt.nodes.new("ShaderNodeMix")
    m2.data_type = "RGBA"
    m2.blend_type = "MULTIPLY"
    m2.inputs[0].default_value = 1.0
    nt.links.new(m1.outputs[2], m2.inputs[6])
    nt.links.new(gr.outputs[0], m2.inputs[7])
    em = nt.nodes.new("ShaderNodeEmission")
    nt.links.new(m2.outputs[2], em.inputs[0])
    nt.links.new(em.outputs[0], o.inputs["Surface"])
    return mat


INK = bpy.data.materials.new("Ink")
try:
    INK.use_nodes = True
except Exception:
    pass
for n in list(INK.node_tree.nodes):
    INK.node_tree.nodes.remove(n)
_o = INK.node_tree.nodes.new("ShaderNodeOutputMaterial")
_e = INK.node_tree.nodes.new("ShaderNodeEmission")
_e.inputs[0].default_value = (0.008, 0.007, 0.012, 1)
INK.node_tree.links.new(_e.outputs[0], _o.inputs["Surface"])
INK.use_backface_culling = True

M = {
    "steel": toon("Steel", "7c8796"),
    "brass": toon("Brass", "e8b45a", grit=0.2, bands=(0.4, 0.8, 1.3)),
    "oldbrass": toon("Old brass", "a07c46"),
    "basalt": toon("Basalt", "5e554b", grit=0.4),
    "rock": toon("Rock", "8c7863", grit=0.45, bands=(0.25, 0.62, 1.12)),
    "rock2": toon("Rock dark", "675a4d", grit=0.45, bands=(0.25, 0.62, 1.12)),
    "amber": toon("Glow amber", "ffab2e", glow=4.0),
    "mint": toon("Glow mint", "4dffb5", glow=3.0),
    "ore": toon("Glow ore", "ff8a3d", glow=5.0),
    "cyan": toon("Glow cyan", "38e1ff", glow=4.0),
    "core": toon("Glow core", "fff1cf", glow=6.0),
}


def ink(ob, w=1.4):
    """Inverted-hull outline: a slightly fatter, flipped copy shown only from behind, in ink."""
    ob.data.materials.append(INK)
    s = ob.modifiers.new("Ink", "SOLIDIFY")
    s.thickness = w
    s.offset = 1.0
    s.use_flip_normals = True
    s.material_offset = len(ob.data.materials) - 1
    s.use_rim = False


def place(ob, mat, outline=1.4):
    for c in list(ob.users_collection):
        c.objects.unlink(ob)
    col.objects.link(ob)
    ob.data.materials.clear()
    ob.data.materials.append(mat)
    if outline > 0:
        ink(ob, outline)
    return ob


def box(size, loc, mat, bevel=0.8, rot=(0, 0, 0), outline=1.4):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc, rotation=rot)
    ob = bpy.context.active_object
    ob.scale = size
    bpy.ops.object.transform_apply(scale=True)
    if bevel:
        b = ob.modifiers.new("Bevel", "BEVEL")
        b.width = bevel
        b.segments = 2
    return place(ob, mat, outline)


def cyl(rad, depth, loc, rot, mat, verts=24, outline=1.4):
    bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=rad, depth=depth, location=loc, rotation=rot)
    return place(bpy.context.active_object, mat, outline)


def rock(rad, loc, mat, seams=0, seed=1):
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=4, radius=rad, location=loc)
    ob = bpy.context.active_object
    ob.scale = (1.0, random.uniform(0.75, 1.0), 0.6)
    tex = bpy.data.textures.new("rk%d" % seed, "CLOUDS")
    tex.noise_scale = rad * 0.35
    d = ob.modifiers.new("Lumps", "DISPLACE")
    d.texture = tex
    d.strength = rad * 0.35
    d.mid_level = 0.5
    ob.rotation_euler = (random.uniform(0, 0.4), random.uniform(0, 0.4), random.uniform(0, 6.28))
    bpy.ops.object.shade_flat()
    place(ob, mat, 2.2)
    # glowing ore seams: thin jagged ribbons across the top
    for i in range(seams):
        a = random.uniform(0, 6.28)
        pts = []
        p = Vector((loc[0], loc[1], loc[2] + rad * 0.55))
        for j in range(5):
            pts.append(p.copy())
            p += Vector((math.cos(a), math.sin(a), 0)) * rad * 0.22
            a += random.uniform(-0.9, 0.9)
        for j in range(len(pts) - 1):
            mid = (pts[j] + pts[j + 1]) / 2
            ln = (pts[j + 1] - pts[j]).length
            ang = math.atan2(pts[j + 1].y - pts[j].y, pts[j + 1].x - pts[j].x)
            box((ln, 1.6, 1.2), mid, M["ore"], 0, (0, 0, ang), outline=0)
    return ob


# ---------------------------------------------------------------- the scene
# corner of Hearthvein Hold, bottom left: hall wall, a docking arm, the core's light
hall = cyl(150, 40, (-180, -300, -30), (0, 0, math.radians(30)), M["basalt"], verts=6, outline=3.0)
cyl(132, 44, (-180, -300, -28), (0, 0, math.radians(30)), M["steel"], verts=6, outline=2.0)
for k in range(12):
    a = math.radians(30 + k * 30)
    box((8, 5, 3), (-180 + math.cos(a) * 141, -300 + math.sin(a) * 141, -8), M["mint"], 0, (0, 0, a), outline=0)
box((70, 20, 14), (-60, -190, -20), M["oldbrass"], 2.0, (0, 0, math.radians(45)), outline=2.0)
box((14, 4, 2), (-35, -165, -10), M["amber"], 0, (0, 0, math.radians(45)), outline=0)
cyl(40, 10, (-180, -300, -4), (0, 0, 0), M["core"], outline=0)

# the ship, mining, nose toward the asteroid (up and a little right)
ship_rot = math.radians(68)
def S(x, y):
    c, s = math.cos(ship_rot), math.sin(ship_rot)
    return (20 + x * c - y * s, -40 + x * s + y * c)
for kind, args in [("box", ((40, 20, 8), (0, 0, 0), M["steel"], 1.2)), ("box", ((12, 14, 7), (22, 0, 0.5), M["oldbrass"], 1.5)),
                   ("box", ((5, 3, 3), (27.5, 0, 2), M["brass"], 0.4)), ("box", ((7, 8, 3), (10, 0, 4), M["basalt"], 1.0)),
                   ("box", ((2, 6, 0.8), (13.2, 0, 5.6), M["amber"], 0.2)), ("box", ((24, 1.6, 0.8), (-2, 0, 4.4), M["mint"], 0.1))]:
    size, loc, mat, bev = args
    p = S(loc[0], loc[1])
    box(size, (p[0], p[1], loc[2] + 20), mat, bev, (0, 0, ship_rot), outline=0 if mat in (M["amber"], M["mint"]) else 1.2)
for s in (-1, 1):
    p = S(-2, 13.5 * s)
    cyl(4.0, 22, (p[0], p[1], 19), (0, math.pi / 2, ship_rot), M["basalt"], outline=1.2)
    p = S(-24, 6 * s)
    cyl(3.6, 5, (p[0], p[1], 20), (0, math.pi / 2, 0), M["oldbrass"], outline=1.0).rotation_euler = (math.pi / 2, 0, ship_rot + math.pi / 2)
    p = S(-29, 6 * s)
    box((6, 4.5, 4.5), (p[0], p[1], 20), M["amber"], 0, (0, 0, ship_rot), outline=0)

# the asteroid being cut, with glowing seams and the laser on it
target = rock(62, (75, 120, 0), M["rock"], seams=4, seed=2)
lp = S(31, 0)
tip = Vector((lp[0], lp[1], 22))
hit = Vector((60, 75, 22))
mid = (tip + hit) / 2
ln = (hit - tip).length
ang = math.atan2(hit.y - tip.y, hit.x - tip.x)
box((ln, 2.2, 1.0), mid, M["cyan"], 0, (0, 0, ang), outline=0)
box((ln, 7.0, 0.6), mid - Vector((0, 0, 0.5)), M["cyan"], 0, (0, 0, ang), outline=0)
cyl(9, 2, (hit.x, hit.y, 24), (0, 0, 0), M["core"], outline=0)

# more of the field
for (x, y, rr, m, sm) in [(-120, 220, 34, "rock2", 1), (150, 280, 26, "rock", 0), (-60, 30, 18, "rock2", 0), (165, -60, 22, "rock", 1),
                          (-150, 90, 14, "rock", 0), (110, -220, 16, "rock2", 0), (-40, 300, 20, "rock", 0)]:
    rock(rr, (x, y, -10), M[m], seams=sm, seed=x + y)
# loose ore chunks drifting from the cut
for i in range(9):
    a = random.uniform(-1.6, 0.2)
    d = random.uniform(70, 120)
    p = Vector((75, 120, 10)) + Vector((math.cos(a), math.sin(a), 0)) * d
    box((4, 3, 3), (p.x, p.y, 12), M["ore"], 0.4, (random.random(), random.random(), random.random()), outline=0.8)

bpy.ops.object.select_all(action="DESELECT")
os.makedirs(os.path.dirname(out), exist_ok=True)
r.filepath = out
bpy.ops.render.render(write_still=True)
print("HV concept saved", out)
