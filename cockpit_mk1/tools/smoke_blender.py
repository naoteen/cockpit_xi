from pathlib import Path
import bpy

out = Path(__file__).resolve().parents[1] / 'runs' / 'setup' / 'smoke.glb'
out.parent.mkdir(parents=True, exist_ok=True)
bpy.ops.object.select_all(action='SELECT')
bpy.ops.object.delete(use_global=False)
bpy.ops.mesh.primitive_cube_add(size=2)
bpy.context.object.name = 'SetupSmokeCube'
bpy.ops.export_scene.gltf(filepath=str(out), export_format='GLB')
if not out.is_file() or out.stat().st_size == 0:
    raise RuntimeError('GLB was not created')
print('SMOKE GLB:', out)
