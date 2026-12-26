"""Segmented TERN Mk.II. Dimensions in body metres. Export one rigid mesh per visible machine ID."""
import json
from pathlib import Path
import math
import bpy
from mathutils import Vector

project = Path(__file__).resolve().parents[1] / "apps/cockpit_mk1"
spec = json.loads((project / "config/airframes/tern_mk2.json").read_text("utf8"))
bpy.ops.wm.read_factory_settings(use_empty=True)
white, slate, dark, black = "cbd6db", "425874", "243040", "101620"
trim, bronze, glow, metal = "f79735", "aa6743", "6fe7ee", "7b8c9c"
origins = { "": Vector() }


def pos(v):
    return v[0], -v[2], v[1]


def finish(o, color, edge):
    mat = bpy.data.materials.get(color)
    if not mat:
        mat = bpy.data.materials.new(color)
        mat.use_nodes = True
        bs = mat.node_tree.nodes.get("Principled BSDF")
        rgb = (*[(n/255)**2.2 for n in bytes.fromhex(color)], 1)
        bs.inputs['Base Color'].default_value = rgb
        bs.inputs['Metallic'].default_value = .55 if color in [dark, metal, bronze] else .19
        bs.inputs['Roughness'].default_value = .47
        if color == glow:
            bs.inputs['Emission Color'].default_value = rgb
            bs.inputs['Emission Strength'].default_value = 1.4
    o.data.materials.append(mat)
    if edge:
        modifier = o.modifiers.new("Bevel", "BEVEL")
        modifier.width, modifier.segments = edge, 2
        modifier.harden_normals = True
        bpy.ops.object.modifier_apply(modifier=modifier.name)
    pieces.append(o)


def panel(x,y,z,w,h,d,c,bevel=.04,roll=0,pitch=0):
    bpy.ops.mesh.primitive_cube_add(size=1,location=pos((x,y,z)))
    o = bpy.context.object
    o.dimensions = w,d,h
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    o.rotation_euler = (pitch,-roll,0)
    finish(o,c,min(bevel,min(w,d,h)*.38))


def drum(x,y,z,r,h,c,axis="y"):
    rot = {"x":(0,math.pi/2,0),"y":(0,0,0),"z":(math.pi/2,0,0)}
    bpy.ops.mesh.primitive_cylinder_add(vertices=16,radius=r,depth=h,location=pos((x,y,z)),rotation=rot[axis])
    finish(bpy.context.object,c,min(.035,h*.2))


for row in spec["parts"]:
    name,kind = row["id"],row["kind"]
    pivot = origins[name] = origins[row["parent"]] + Vector(row["pos"])
    if kind=="internal":
        continue
    pieces = []
    s = -1 if name.endswith("_L") else 1
    if name=="CORE":
        panel(0,0,0,2.7,2.68,2.05,dark,.32)
        panel(0,.64,-.22,2.84,1.25,2.06,slate,.27)
        panel(0,.36,-1.13,.86,1.02,.38,white,.15,pitch=-.16)
        panel(0,.47,-1.35,.48,.25,.05,black)
        panel(0,.49,-1.38,.33,.09,.03,glow)
        for i in [-1,1]:
            panel(i*.87,.79,-1.03,1.05,.79,.48,white,.14,roll=i*.18)
            panel(i*.91,.19,-1.09,.71,.47,.18,black,.07)
            for j in range(3):
                panel(i*.91,.04+j*.14,-1.2,.59,.064,.08,bronze)
            panel(i*1.07,-.73,-.58,.58,1.12,.97,slate,.13,roll=i*.11)
        for j in range(3):
            panel(0,-.4-j*.35,-.92,1.47-j*.08,.29,.33,metal,.07)
    elif name=="PELVIS":
        panel(0,0,0,2.49,1.0,1.64,dark,.19)
        for i in [-1,1]:
            panel(i*.83,-.18,-.71,.94,1.22,.54,white,.12,roll=i*.12,pitch=.21)
            panel(i*.83,-.39,-1.05,.65,.13,.05,slate)
            panel(i*1.32,-.23,0,.44,1.11,1.54,slate,.1,roll=i*.24)
        panel(0,0,-.86,.55,.72,.37,slate,.06)
        panel(0,.18,-1.06,.37,.12,.04,trim)
    elif kind=="sensor":
        drum(0,-.54,0,.47,.42,black)
        panel(0,0,0,1.42,1.05,1.39,white,.25)
        panel(0,.03,-.49,1.53,.52,.69,slate,.11)
        panel(0,0,-.8,1.33,.33,.19,black,.08)
        panel(0,0,-.91,1.01,.09,.05,glow)
        for i in [-1,1]:
            drum(.74*i,-.04,.08,.33,.17,dark,"x")
            panel(i*.68,.48,.37,.1,.91 if i>0 else .59,.15,slate)
        panel(0,.18,.69,.66,.08,.06,glow)
    elif kind=="shoulder":
        drum(0,0,0,.6,1.37,dark,"x")
        panel(0,.23,0,1.46,1.02,1.88,white,.19,roll=-s*.14)
        panel(.51*s,-.3,.02,.43,.82,1.62,slate,.12,roll=.21*s)
        panel(.14*s,.28,-.92,.82,.29,.08,dark)
        for n in range(3):
            panel((n*.19-.06)*s,.28,-.969,.11,.18,.025,trim,roll=-s*.18)
        panel(.32*s,.04,.93,.56,.17,.08,trim)
    elif kind=="arm":
        panel(0,-.58,0,.72,1.21,.88,metal,.13)
        drum(0,-1.25,-.12,.38,.89,black,"x")
        drum(.46*s,-1.25,-.12,.24,.08,bronze,"x")
        panel(0,-1.96,-.28,.97,1.23,1.09,slate,.13,pitch=.2)
        panel(.29*s,-1.88,-.45,.51,1.19,1.12,white,.12,pitch=.2)
        panel(0,-2.72,-.48,.74,.6,.85,dark,.12)
        for n in range(3):
            panel(.1*s,-2.52-.16*n,-.88,.47,.12,.18,metal)
    elif kind=="thrust":
        panel(0,.31,0,.96,2.13,1.16,slate,.15)
        panel(0,.78,.39,.82,1.31,.52,white,.12)
        for j in range(5):
            panel(0,.53+.135*j,.65,.56,.082,.06,dark)
        for y,r,h,c in [(-.65,.59,.45,dark),(-.82,.6,.11,trim),(-1,.46,.28,metal),(-1.29,.55,.38,dark),(-1.49,.43,.04,black)]:
            drum(0,y,0,r,h,c)
    elif kind=="brake":
        panel(.11*s,-.9,0,.24,2,.99,dark,.08)
        panel(.23*s,-.86,-.06,.09,1.8,.71,metal)
        panel(.11*s,-1.61,.5,.21,.39,.055,trim)
    elif kind=="cooler":
        panel(0,0,0,2,2,.6,dark,.12)
        for i in range(8):
            panel(0,-.83+i*.23,.32,1.68,.11,.16,slate,pitch=.3)
        panel(0,1,.2,1.46,.23,.49,white)
    elif kind in ["thigh","shin"]:
        drum(0,0,0,.46,1.03,dark,"x")
        drum(.53*s,0,0,.31,.09,metal,"x")
        drum(.59*s,0,0,.17,.05,black,"x")
        if kind=="thigh":
            panel(0,-1,-.13,.91,1.72,1.04,white,.16,pitch=.135)
            panel(0,-1.42,-.19,.96,.28,1.07,slate,.06,pitch=.135)
            panel(0,-1,.43,.55,1.43,.21,dark,pitch=.135)
        else:
            panel(0,-.85,.11,1.1,1.61,1.32,slate,.15,pitch=-.135)
            panel(0,-.24,-.51,.91,1.16,.63,white,.14,pitch=-.18)
            panel(0,-1.15,-.46,.68,1.09,.37,white,.12,pitch=-.12)
            panel(0,-.21,-.86,.43,.12,.06,trim)
            panel(0,-1.01,.8,.84,1,.32,white,.1)
            for j in range(3):
                panel(0,-.89+.18*j,.98,.59,.1,.07,dark)
            # Bell skirt and paired, recessed jet ports on all four faces.
            panel(0,-1.2,.19,1.56,.92,1.7,slate,.18,pitch=-.12)
            panel(0,-1.68,.25,1.89,.7,2.01,white,.17,pitch=-.12)
            panel(0,-1.93,.29,1.93,.19,2.04,dark,.05,pitch=-.12)
            for i in [-1,1]:
                for j in [-1,1]:
                    for off,r,c in [(0,.19,metal),(.05,.15,black),(.07,.095,bronze)]:
                        drum(i*(.94+off),-1.62,.24+j*.37,r,.1,c,"x")
                        drum(j*.38,-1.63,.24+i*(1+off),r,.1,c,"z")
    elif kind=="ankle":
        drum(0,0,0,.365,1.75,dark,"x")
    elif kind=="sole":
        w,_,d=row["size"]
        panel(0,.105,0,w,.21,d,black,.062)
        panel(0,.29,-.46,w-.1,.29,2.37,slate,.09)
        panel(0,.34,-.96,w-.32,.31,1.37,white,.09)
        panel(0,.28,1.12,w-.14,.38,1.06,metal,.08)
        panel(0,.32,1.66,1.2,.12,.05,trim)
    assert pieces, name
    bpy.ops.object.select_all(action="DESELECT")
    for obj in pieces:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = pieces[0]
    bpy.ops.object.join()
    bpy.context.scene.cursor.location=(0,0,0)
    bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
    obj=bpy.context.object
    bpy.ops.object.transform_apply(location=False,rotation=True,scale=True)
    obj.name=obj.data.name=name
    obj.location=pos(pivot)

bpy.ops.export_scene.gltf(filepath=str(project/"assets/tern_mk2.glb"),export_format="GLB",export_yup=True)
