"""Rebuild the disposable TERN exterior. Blender 4.2, scene units in metres."""
import math
from pathlib import Path
import bpy
from mathutils import Vector

OUT = Path(__file__).resolve().parents[1] / "apps/cockpit_mk1/assets"
OUT.mkdir(exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)


def finish(obj, name, color):
    obj.name = name
    mat = bpy.data.materials.get(color)
    if not mat:
        mat = bpy.data.materials.new(color)
        rgb = bytes.fromhex(color)
        mat.diffuse_color = (*[(v/255)**2.2 for v in rgb], 1)
        mat.roughness = 0.38
        mat.metallic = 0.25
    obj.data.materials.append(mat)
    return obj


# Author in the simulator's X right, Y up, -Z forward coordinates.
def loc(x, y, z):
    return x, -z, y


def plate(name, pos, size, color, radius=0):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc(*pos))
    obj = finish(bpy.context.object, name, color)
    obj.dimensions = Vector((size[0], size[2], size[1]))
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    if radius:
        bevel = obj.modifiers.new("Chamfer", "BEVEL")
        bevel.width = radius
        bevel.segments = 1
    return obj


def vent(x, z):
    for y, r, mat in [(-0.54, 0.46, INK), (-0.67, 0.35, METAL), (-0.7, 0.27, TEAL)]:
        bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=r, depth=0.15, location=loc(x, y, z))
        finish(bpy.context.object, "Lift", mat)


SALT, INK, METAL, AMBER, TEAL = "d2d4c7", "172733", "475865", "ff7927", "4fdacb"
plate("Keel", (0, -0.12, 0), (2.32, 1.7, 3.1), SALT, 0.48)
plate("Canopy", (0, 0.33, -0.54), (1.90, 1.35, 2.5), "13394a", 0.47)
plate("Dorsal", (0, 0.88, 0.31), (1.55, 0.38, 1.92), METAL, 0.18)
plate("Stripe", (-0.38, 1.079, 0.36), (0.22, 0.022, 1.42), AMBER)
plate("Coupling", (0, 0.16, 1.52), (1.3, 0.75, 0.19), INK, 0.08)
plate("Spine", (0, -0.04, 0.16), (4.05, 0.48, 1.45), METAL, 0.14)
for s in [-1, 1]:
    x = s * 1.91
    plate("Pod", (x, 0, 0), (0.91, 1.24, 2.62), INK, 0.23)
    plate("Cowl", (x, 0.34, -0.18), (0.98, 0.75, 2.3), SALT, 0.17)
    plate("Band", (x, 0.35, -0.56), (1.0, 0.77, 0.28), AMBER, 0.12)
    plate("Exhaust", (x, -0.05, 1.31), (0.60, 0.69, 0.15), METAL, 0.055)
    plate("Jet", (x, -0.05, 1.39), (0.42, 0.43, 0.025), INK)
    plate("Tail light", (x, 0.44, 1.23), (0.50, 0.065, 0.12), AMBER)
    plate("Fin", (x+s*0.24, 0.76, 0.87), (0.13, 1.04, 0.83), METAL, 0.06)
    plate("Tip", (x+s*0.24, 1.26, 0.87), (0.14, 0.13, 0.82), AMBER)
    for k in range(7):
        plate("Baffle", (x, 0.73, k*0.115-0.14), (0.54, 0.035, 0.06), INK)
    for z in [-1.0, 1.0]:
        vent(s*1.45, z)
    plate("Tail rail", (s*0.82, 0.16, 1.38), (0.12, 0.72, 0.13), AMBER)
for k in range(4):
    plate("Rear vent", (0, 0.38-k*0.15, 1.63), (1.04, 0.065, 0.045), METAL)

bpy.ops.object.select_all(action="SELECT")
bpy.ops.object.convert(target="MESH")
bpy.ops.object.join()
bpy.context.object.name = "TERN_shell"
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
print("Exterior faces", len(bpy.context.object.data.polygons))
result = bpy.ops.export_scene.gltf(filepath=str(OUT / "tern.glb"), export_format="GLB",
                                   export_yup=True, export_cameras=False, export_animations=False)
if "FINISHED" not in result:
    raise RuntimeError(result)
