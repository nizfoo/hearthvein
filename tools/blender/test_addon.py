"""Headless check of the Blender add-on: blender -b --factory-startup --python tools/blender/test_addon.py -- <out_dir>"""
import sys, os, importlib.util
import bpy
out = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else os.path.join(os.environ.get("TEMP", "/tmp"), "hv_blender_test")
spec = importlib.util.spec_from_file_location("hearthvein_blender", os.path.join(os.path.dirname(__file__), "hearthvein_blender.py"))
hv = importlib.util.module_from_spec(spec)
spec.loader.exec_module(hv)
hv.register()
sc = bpy.context.scene
for ob in list(bpy.data.objects):
    bpy.data.objects.remove(ob, do_unlink=True)
sc.hv_art_dir = out
bpy.ops.hearthvein.starter_ship()
print("HV engine", sc.render.engine, "view", sc.view_settings.view_transform)
bpy.ops.hearthvein.render()
# station with a ring
sc.hv_preset = "HOLD"
bpy.ops.hearthvein.setup()
for ob in list(bpy.data.collections["Hearthvein asset"].objects):
    bpy.data.objects.remove(ob, do_unlink=True)
m = {mm.name: mm for mm in hv.add_palette()}
hv._cyl("Hall", 70, 20, (0, 0, 0), (0, 0, 0), m["Basalt"], bpy.data.collections["Hearthvein asset"], verts=6)
hv._cyl("Core", 18, 24, (0, 0, 2), (0, 0, 0), m["Glow Hearth amber"], bpy.data.collections["Hearthvein asset"])
bpy.ops.mesh.primitive_torus_add(major_radius=95, minor_radius=4, location=(0, 0, 0))
ring = bpy.context.active_object
ring.data.materials.append(m["Brass"])
hv._link(ring, bpy.data.collections["Ring"])
bpy.ops.hearthvein.render()
for root, dirs, files in os.walk(out):
    for f in sorted(files):
        p = os.path.join(root, f)
        img = bpy.data.images.load(p)
        px = list(img.pixels)
        alpha_cover = sum(1 for i in range(3, len(px), 4) if px[i] > 0.05) / (len(px) / 4)
        print("HV file %-28s %4dx%-4d  covered %.0f%%" % (os.path.relpath(p, out), img.size[0], img.size[1], alpha_cover * 100))
print("HV TEST DONE")
