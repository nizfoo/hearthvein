"""Hearthvein art tools for Blender.

A side panel (3D View > Sidebar > Hearthvein) that sets up a top-down scene for each kind of game asset,
adds the game's palette as materials, builds a starter ship to learn from, and renders straight into the
game's art folder: the main image and a separate glow image (only the emissive parts).

Scale: 1 Blender unit = 1 game unit. The camera looks straight down; +X is the game's "right" (ships point
there), +Y is up on screen. Anything that glows needs an Emission shader, an emissive Principled BSDF, or a
material whose name starts with "Glow". Station rings that should spin go in a collection named "Ring".
"""

bl_info = {
    "name": "Hearthvein art tools",
    "author": "Hearthvein",
    "version": (1, 0, 0),
    "blender": (4, 2, 0),
    "location": "3D View > Sidebar > Hearthvein",
    "description": "Top-down scene presets, game palette, and one-click renders of sprites and glow layers into the game's art folder",
    "category": "Render",
}

import os
import math
import bpy
from mathutils import Vector

DEFAULT_ART_DIR = r"C:\Users\info\Documents\Hearthvein\art"

# name, render size (px), area covered (game units), output path inside art/, has a spinning ring layer
PRESETS = {
    "SHIP": ("Ship hull", (256, 192), (64.0, 48.0), "ship/hull", False),
    "HOLD": ("Hearthvein Hold", (1024, 1024), (300.0, 300.0), "stations/hold", True),
    "SMELTER": ("Emberdeep Smelter", (1024, 1024), (300.0, 300.0), "stations/smelter", True),
    "RUIN": ("Ruin silhouette", (1024, 1024), (400.0, 400.0), "bg/ruin_{n}", False),
}

# the game's palette (sRGB hex); "glow" entries become emission materials
PALETTE = [
    ("Basalt", "17140f", dict(roughness=0.9)),
    ("Steel", "262a30", dict(metallic=0.6, roughness=0.45)),
    ("Old brass", "3b2f1d", dict(metallic=0.8, roughness=0.5)),
    ("Brass", "c99b4a", dict(metallic=1.0, roughness=0.35)),
    ("Glow Hearth amber", "ffab2e", dict(glow=2.5)),
    ("Glow Rune mint", "4dffb5", dict(glow=2.0)),
    ("Glow Ember red", "ff3d2e", dict(glow=2.5)),
    ("Glow Scan cyan", "38e1ff", dict(glow=2.0)),
    ("Glow Void violet", "a46bff", dict(glow=2.0)),
]


def srgb_to_linear(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def hex_rgba(h):
    return tuple(srgb_to_linear(int(h[i:i + 2], 16) / 255.0) for i in (0, 2, 4)) + (1.0,)


def _set_input(node, names, value):
    for n in names:
        if n in node.inputs:
            node.inputs[n].default_value = value
            return True
    return False


def _eevee_engine():
    items = [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items]
    for e in ("BLENDER_EEVEE_NEXT", "BLENDER_EEVEE"):
        if e in items:
            return e
    return items[0]


def _collection(scene, name):
    col = bpy.data.collections.get(name)
    if col is None:
        col = bpy.data.collections.new(name)
    if col.name not in [c.name for c in scene.collection.children]:
        scene.collection.children.link(col)
    return col


def _link(obj, col):
    for c in list(obj.users_collection):
        c.objects.unlink(obj)
    col.objects.link(obj)


# ---------------------------------------------------------------- scene setup
def setup_scene(scene, key):
    name, res, span, out, ring = PRESETS[key]
    r = scene.render
    r.engine = _eevee_engine()
    r.resolution_x, r.resolution_y = res
    r.resolution_percentage = 100
    r.film_transparent = True
    r.image_settings.file_format = "PNG"
    r.image_settings.color_mode = "RGBA"
    try:
        scene.view_settings.view_transform = "Standard"
        scene.view_settings.look = "None"
    except Exception:
        pass
    world = scene.world or bpy.data.worlds.new("Hearthvein void")
    scene.world = world
    try:
        bg = world.node_tree.nodes.get("Background") if world.node_tree else None
        if bg:
            bg.inputs[0].default_value = (0, 0, 0, 1)
            bg.inputs[1].default_value = 0.0
    except Exception:
        world.color = (0, 0, 0)

    rig = _collection(scene, "Hearthvein rig")
    cam = bpy.data.objects.get("HV Camera")
    if cam is None:
        cam = bpy.data.objects.new("HV Camera", bpy.data.cameras.new("HV Camera"))
    _link(cam, rig)
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = max(span)
    cam.data.clip_start = 0.1
    cam.data.clip_end = 1000.0
    cam.location = (0.0, 0.0, 300.0)
    cam.rotation_euler = (0.0, 0.0, 0.0)
    scene.camera = cam

    def sun(nm, direction, energy, color):
        ob = bpy.data.objects.get(nm)
        if ob is None:
            ob = bpy.data.objects.new(nm, bpy.data.lights.new(nm, "SUN"))
        _link(ob, rig)
        ob.data.energy = energy
        ob.data.color = color
        ob.rotation_euler = Vector(direction).normalized().to_track_quat("-Z", "Y").to_euler()
        return ob

    # key light from the upper left of the image, cool rim fill from the lower right: the game's lighting rule
    sun("HV Key light", (1.0, -1.0, -1.3), 4.0, (1.0, 0.96, 0.9))
    sun("HV Fill light", (-1.0, 1.0, -0.8), 0.7, (0.55, 0.68, 1.0))

    # a wire frame showing exactly what the camera captures (never rendered)
    frame = bpy.data.objects.get("HV Frame")
    w, h = span
    if frame is not None:
        bpy.data.objects.remove(frame, do_unlink=True)
    me = bpy.data.meshes.new("HV Frame")
    me.from_pydata([(-w / 2, -h / 2, 0), (w / 2, -h / 2, 0), (w / 2, h / 2, 0), (-w / 2, h / 2, 0)], [(0, 1), (1, 2), (2, 3), (3, 0)], [])
    frame = bpy.data.objects.new("HV Frame", me)
    frame.hide_render = True
    frame.display_type = "WIRE"
    _link(frame, rig)

    _collection(scene, "Hearthvein asset")
    if ring:
        _collection(scene, "Ring")
    scene["hv_preset"] = key


def add_palette():
    made = []
    for nm, hx, opts in PALETTE:
        mat = bpy.data.materials.get(nm) or bpy.data.materials.new(nm)
        try:
            mat.use_nodes = True
        except Exception:
            pass
        nt = mat.node_tree
        bsdf = next((n for n in nt.nodes if n.type == "BSDF_PRINCIPLED"), None)
        if bsdf is None:
            bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
        col = hex_rgba(hx)
        if "glow" in opts:
            _set_input(bsdf, ["Base Color"], (0.02, 0.02, 0.02, 1))
            _set_input(bsdf, ["Emission Color", "Emission"], col)
            _set_input(bsdf, ["Emission Strength"], opts["glow"])
            mat["hv_glow"] = True
        else:
            _set_input(bsdf, ["Base Color"], col)
            _set_input(bsdf, ["Metallic"], opts.get("metallic", 0.0))
            _set_input(bsdf, ["Roughness"], opts.get("roughness", 0.6))
        mat.diffuse_color = col
        made.append(mat)
    return made


# ---------------------------------------------------------------- a starter ship, to learn from
def _box(name, size, loc, mat, bevel=0.6, col=None):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc)
    ob = bpy.context.active_object
    ob.name = name
    ob.scale = size
    bpy.ops.object.transform_apply(scale=True)
    if bevel > 0:
        m = ob.modifiers.new("Bevel", "BEVEL")
        m.width = bevel
        m.segments = 2
    ob.data.materials.append(mat)
    if col:
        _link(ob, col)
    return ob


def _cyl(name, r, depth, loc, rot, mat, col=None, verts=16):
    bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=r, depth=depth, location=loc, rotation=rot)
    ob = bpy.context.active_object
    ob.name = name
    ob.data.materials.append(mat)
    if col:
        _link(ob, col)
    return ob


def starter_ship(scene):
    m = {mm.name: mm for mm in add_palette()}
    col = _collection(scene, "Hearthvein asset")
    _box("Hull", (40, 20, 8), (0, 0, 0), m["Steel"], 1.2, col)
    _box("Prow armour", (12, 14, 7), (22, 0, 0.5), m["Old brass"], 1.5, col)
    _box("Laser emitter", (5, 3, 3), (27.5, 0, 2), m["Brass"], 0.4, col)
    _box("Laser lens", (1.2, 2.2, 2.2), (30.4, 0, 2), m["Glow Scan cyan"], 0.2, col)
    for s in (-1, 1):
        _cyl("Cargo pod", 4.0, 22, (-2, 13.5 * s, -1), (0, math.pi / 2, 0), m["Basalt"], col)
        _box("Pod strut", (3, 4, 2), (-2, 10 * s, 0), m["Old brass"], 0.3, col)
        _cyl("Engine bell", 3.6, 6, (-23, 6 * s, 0), (0, math.pi / 2, 0), m["Old brass"], col)
        _cyl("Engine fire", 2.6, 0.8, (-26.2, 6 * s, 0), (0, math.pi / 2, 0), m["Glow Hearth amber"], col)
    _box("Rune stripe", (24, 1.6, 0.6), (-2, 0, 4.4), m["Glow Rune mint"], 0.1, col)
    _box("Cockpit", (7, 8, 3), (10, 0, 4), m["Basalt"], 1.0, col)
    _box("Visor", (2, 6, 0.6), (13.2, 0, 5.6), m["Glow Hearth amber"], 0.2, col)
    for ob in col.objects:
        ob.select_set(False)


# ---------------------------------------------------------------- rendering
def _is_glow(mat):
    if mat is None:
        return False
    if mat.get("hv_glow") or mat.name.lower().startswith("glow"):
        return True
    nt = getattr(mat, "node_tree", None)
    if nt is None:
        return False
    for n in nt.nodes:
        if n.type == "EMISSION" and any(l.from_node == n for l in nt.links):
            return True
        if n.type == "BSDF_PRINCIPLED":
            st = n.inputs.get("Emission Strength")
            ec = n.inputs.get("Emission Color") or n.inputs.get("Emission")
            if st is not None and ec is not None and st.default_value > 0 and sum(ec.default_value[:3]) > 0.01:
                return True
    return False


def _holdout():
    mat = bpy.data.materials.get("HV Holdout")
    if mat is None:
        mat = bpy.data.materials.new("HV Holdout")
        try:
            mat.use_nodes = True
        except Exception:
            pass
        nt = mat.node_tree
        for n in list(nt.nodes):
            nt.nodes.remove(n)
        out = nt.nodes.new("ShaderNodeOutputMaterial")
        hold = nt.nodes.new("ShaderNodeHoldout")
        nt.links.new(hold.outputs[0], out.inputs["Surface"])
    return mat


def _render(scene, path):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    return path


def render_to_game(scene, art_dir, ruin_index=1):
    key = scene.get("hv_preset", "SHIP")
    name, res, span, out, ring = PRESETS[key]
    out = out.format(n=ruin_index)
    base = os.path.join(art_dir, *out.split("/"))
    ring_col = bpy.data.collections.get("Ring")
    saved = []
    hidden = []

    def hide_coll(col, state):
        col.hide_render = state

    # 1) main image (spinning ring left out)
    if ring and ring_col:
        hide_coll(ring_col, True)
    saved.append(_render(scene, base + ".png"))

    # 2) glow image: everything that does not glow becomes a holdout, so glow stays masked by what is in front of it
    hold = _holdout()
    swaps = []
    added = []
    for ob in scene.objects:
        if ob.type not in {"MESH", "CURVE", "SURFACE", "META", "FONT"} or ob.hide_render:
            continue
        if len(ob.material_slots) == 0:
            ob.data.materials.append(hold)
            added.append(ob)
            continue
        for slot in ob.material_slots:
            if not _is_glow(slot.material):
                swaps.append((slot, slot.material))
                slot.material = hold
    lights = [ob for ob in scene.objects if ob.type == "LIGHT" and not ob.hide_render]
    for ob in lights:
        ob.hide_render = True
    try:
        saved.append(_render(scene, base + "_glow.png"))
    finally:
        for slot, mat in swaps:
            slot.material = mat
        for ob in added:
            ob.data.materials.pop()
        for ob in lights:
            ob.hide_render = False

    # 3) the ring on its own
    if ring and ring_col and len(ring_col.all_objects) > 0:
        hide_coll(ring_col, False)
        for col in scene.collection.children:
            if col != ring_col and col.name != "Hearthvein rig":
                hidden.append((col, col.hide_render))
                col.hide_render = True
        try:
            saved.append(_render(scene, base + "_ring.png"))
        finally:
            for col, st in hidden:
                col.hide_render = st
    elif ring_col:
        hide_coll(ring_col, False)
    return saved


# ---------------------------------------------------------------- UI
class HV_OT_setup(bpy.types.Operator):
    bl_idname = "hearthvein.setup"
    bl_label = "Set up scene"
    bl_description = "Top-down orthographic camera, game lighting, transparent background and render size for this asset"

    def execute(self, context):
        setup_scene(context.scene, context.scene.hv_preset)
        self.report({"INFO"}, "Scene set up for %s" % PRESETS[context.scene.hv_preset][0])
        return {"FINISHED"}


class HV_OT_palette(bpy.types.Operator):
    bl_idname = "hearthvein.palette"
    bl_label = "Add game palette materials"
    bl_description = "Basalt, steel, brass and the glow colours, matching the game"

    def execute(self, context):
        add_palette()
        self.report({"INFO"}, "Palette materials added")
        return {"FINISHED"}


class HV_OT_starter(bpy.types.Operator):
    bl_idname = "hearthvein.starter_ship"
    bl_label = "Add starter ship"
    bl_description = "A simple kitbashed mining ship at game scale, to pull apart and learn from"

    def execute(self, context):
        context.scene.hv_preset = "SHIP"
        setup_scene(context.scene, "SHIP")
        starter_ship(context.scene)
        return {"FINISHED"}


class HV_OT_render(bpy.types.Operator):
    bl_idname = "hearthvein.render"
    bl_label = "Render to game"
    bl_description = "Render the main image and the glow image into the game's art folder"

    def execute(self, context):
        sc = context.scene
        if "hv_preset" not in sc:
            setup_scene(sc, sc.hv_preset)
        files = render_to_game(sc, bpy.path.abspath(sc.hv_art_dir), sc.hv_ruin_index)
        self.report({"INFO"}, "Saved: " + ", ".join(os.path.basename(f) for f in files))
        return {"FINISHED"}


class HV_PT_panel(bpy.types.Panel):
    bl_label = "Hearthvein"
    bl_idname = "HV_PT_panel"
    bl_space_type = "VIEW_3D"
    bl_region_type = "UI"
    bl_category = "Hearthvein"

    def draw(self, context):
        sc = context.scene
        col = self.layout.column(align=True)
        col.prop(sc, "hv_preset", text="Asset")
        if sc.hv_preset == "RUIN":
            col.prop(sc, "hv_ruin_index", text="Ruin number")
        col.operator("hearthvein.setup", icon="CAMERA_DATA")
        col.separator()
        col.operator("hearthvein.palette", icon="MATERIAL")
        col.operator("hearthvein.starter_ship", icon="MESH_CUBE")
        col.separator()
        col.prop(sc, "hv_art_dir", text="")
        col.operator("hearthvein.render", icon="RENDER_STILL")
        box = self.layout.box()
        name, res, span, out, ring = PRESETS[sc.hv_preset]
        box.label(text="%d x %d px, %d x %d game units" % (res[0], res[1], span[0], span[1]))
        box.label(text="Saves art/%s.png + _glow.png" % out.format(n=sc.hv_ruin_index))
        if ring:
            box.label(text="Spinning parts go in the Ring collection")


CLASSES = (HV_OT_setup, HV_OT_palette, HV_OT_starter, HV_OT_render, HV_PT_panel)


def register():
    bpy.types.Scene.hv_preset = bpy.props.EnumProperty(
        name="Asset", items=[(k, v[0], "") for k, v in PRESETS.items()], default="SHIP")
    bpy.types.Scene.hv_art_dir = bpy.props.StringProperty(name="Art folder", subtype="DIR_PATH", default=DEFAULT_ART_DIR)
    bpy.types.Scene.hv_ruin_index = bpy.props.IntProperty(name="Ruin number", min=1, max=4, default=1)
    for c in CLASSES:
        bpy.utils.register_class(c)


def unregister():
    for c in reversed(CLASSES):
        bpy.utils.unregister_class(c)
    del bpy.types.Scene.hv_preset
    del bpy.types.Scene.hv_art_dir
    del bpy.types.Scene.hv_ruin_index


if __name__ == "__main__":
    register()
