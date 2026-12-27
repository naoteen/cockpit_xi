"""Segmented TERN Mk.II. Dimensions in body metres. Export one rigid mesh per visible machine ID."""
import sys
import json
from pathlib import Path
import math
import bpy
from mathutils import Vector

project = Path(__file__).resolve().parents[1] / "apps/cockpit_mk1"
profile = "sfs" if "--sfs" in sys.argv else ("heavy" if "--heavy" in sys.argv else "tern_mk2")
spec = json.loads((project / f"config/airframes/{profile}.json").read_text("utf8"))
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
    if profile=="sfs":
        w,h,d=row["size"]
        if kind=="deck":
            panel(0,-.14,0,w,1.04,d,dark,.26)
            panel(0,.46,0,7,.22,12.7,black)
            for i in [-1,1]:
                for j in range(8):
                    panel(i*1.61,.595,(j-3.5)*1.56,3.17,.13,1.51,slate,.025)
                panel(i*3.47,.545,0,.34,.23,12.42,metal)
                panel(i*3.19,.665,0,.084,.02,11.8,white)
                for j in range(12):
                    panel(i*3.49,.672,(j-5.5)*1.02,.13,.04,.44,glow)
                for j in [-1,1]:
                    panel(i*1.26,.671,j*1.84,2.4,.02,.105,trim)
                    panel(i*2.57,.675,.22,.11,.03,3.25,trim)
                    panel(i*3.06,-.43,j*3.4,1.8,.65,4.85,metal,.14)
                    panel(i*1.26,.68,j*1.36,1.7,.03,.37,dark)
                    for n in range(3):
                        panel(i*1.26,.704,j*1.36+(n-1)*.1,1.51,.03,.038,metal)
            for j in range(6):
                panel(0,.68,j*1.84-4.6,.09,.035,.81,white)
            for i in [-1,1]:
                panel(i*2,-.12,-6.42,1.76,1.05,2.06,slate,.21,pitch=.18)
                panel(i*2,.38,-6.44,1.39,.12,1.4,white,.04,pitch=.18)
        elif kind=="sensor":
            panel(0,-.08,0,w,h,d,metal,.32,pitch=.14)
            panel(0,.35,-.32,2.54,.72,1.87,black,.24,pitch=.21)
            panel(0,.26,-1.18,2.1,.16,.18,glow,.03)
            panel(0,.74,.15,1.83,.11,1.04,slate)
        elif kind=="drive":
            panel(0,.02,-.14,w,h,d,dark,.21)
            for i in [-1,1]:
                for off,r,c in [(1.89,.67,metal),(2.02,.54,black),(2.11,.32,bronze)]:
                    drum(i*.7,-.07,off,r,.28,c,"z")
        elif kind=="lift":
            panel(0,0,0,w,1.38,d,slate,.4)
            panel(0,0,0,w+.06,1.29,2.3,dark,.22)
            for z in [-3.12,3.12]:
                for y,r,c in [(.64,1.77,white),(.76,1.59,metal),(.81,1.47,black),(.85,.52,slate),(.9,.32,metal)]:
                    drum(0,y,z,r,.18,c)
                for n in range(14):
                    a=n*math.pi/7
                    panel(math.sin(a)*.94,.917,z+math.cos(a)*.94,.12,.05,.98,dark,.01)
                    pieces[-1].rotation_euler.z=a+.38
                drum(0,-.72,z,1.52,.29,dark)
                drum(0,-.87,z,1.28,.14,black)
            for n in range(5):
                panel(0,.7,(n-2)*.345,2.82,.18,.23,metal,pitch=.34)
            for z in [-5.18,5.18]:
                panel(0,.45,z,2.8,.32,.22,trim)
                panel(s*1.46,0,z,.33,.19,.34,glow)
        elif kind=="wing":
            for n in range(4):
                panel((n-1.5)*s,0,(n-1.5)*.55,1.06,.44,5.92-n*.73,slate,.14)
            panel(s*1.81,.75,1.62,.21,2.13,1.82,metal,.09,roll=s*.27,pitch=-.36)
            panel(s*2.06,1.58,1.97,.24,.23,1.68,trim,.06,roll=s*.27,pitch=-.36)
            panel(s*1.21,.224,.9,.19,.025,3.68,white)
            panel(s*.9,.224,.9,.11,.025,3.68,trim)
        elif kind=="brake":
            panel(0,0,0,w,h,d,metal)
            for i in range(4):
                panel(0,.075,(i-1.5)*.33,1.8,.03,.14,dark)
        elif kind=="gear":
            panel(0,0,0,w,h,d,black,.13)
            panel(0,.23,0,.68,.24,1.52,metal)
            for z in [-.47,.47]:
                drum(0,.77,z,.19,1.07,metal)
                drum(0,1.11,z,.25,.48,dark)
                drum(0,.84,z,.24,.13,trim)
    elif profile=="heavy":
        w,h,d=row["size"]
        if name=="CORE":
            panel(0,0,0,3.54,1.85,3.12,dark,.29)
            panel(0,.49,-.23,3.46,.86,2.7,slate,.21)
            panel(0,.3,-1.48,1.45,.72,.3,black,.12)
            panel(0,.36,-1.647,1.21,.13,.05,glow)
            for i in [-1,1]:
                panel(i*1.40,.18,-1.21,.62,1.28,.81,white,.14,roll=i*.12)
                panel(i*1.57,-.53,-.4,.44,.45,2.12,metal,.08)
                for j in range(4):
                    panel(i*.98,-.59,-1.54+j*.11,.62,.17,.07,bronze)
        elif name=="PELVIS":
            panel(0,0,0,w,h,d,slate,.23)
            panel(0,-.37,0,3.14,.48,3.12,black,.14)
            for i in [-1,1]:
                panel(i*1.65,.04,0,.49,.78,2.49,metal,.12)
                panel(0,.05,i*1.6,2.3,.58,.36,dark,.09)
        elif kind=="sensor":
            panel(0,0,0,w,h,d,slate,.16)
            panel(0,.05,-.56,1.27,.38,.18,black,.07)
            for i in [-1,0,1]:
                drum(i*.37,.04,-.67,.134,.13,glow,"z")
            panel(.48,.42,.25,.09,.8,.11,metal)
        elif kind in ("beam","gun"):
            panel(0,0,.32,.84,.8,2.26,slate,.16)
            panel(0,.34,.27,.68,.22,1.81,white,.06)
            panel(0,-.36,.31,.59,.23,1.64,dark)
            if kind=="beam":
                drum(0,0,-1.36,.35,1.74,metal,"z")
                for j in range(5):
                    drum(0,0,-.71-j*.25,.405,.11,dark,"z")
                drum(0,0,-2.19,.41,.36,black,"z")
                drum(0,0,-2.38,.27,.04,glow,"z")
            else:
                for j in range(6):
                    a=j*math.pi/3
                    drum(.21*math.cos(a),.21*math.sin(a),-1.29,.086,1.94,metal,"z")
                for z in [-.7,-1.6,-2.17]: drum(0,0,z,.38,.13,dark,"z")
                drum(0,0,-2.25,.30,.04,black,"z")
            panel(0,.44,-.42,.51,.05,.19,trim)
        elif kind=="outrigger":
            x,y,z=row["com"]
            drum(0,0,0,.52,1.06,dark)
            vec=Vector((x*2,y*2,z*2))
            for off,width,color in [(0,.95,slate),(.27,.78,white)]:
                panel(x,y+off,z,width,.43,vec.length,color,.09)
                pieces[-1].rotation_euler=Vector(pos(vec)).to_track_quat("Y","Z").to_euler()
            drum(x*2,y*2,z*2,.54,.84,metal)
            drum(x*2,y*2+.47,z*2,.41,.13,trim)
        elif kind=="strut":
            drum(0,-.95,0,.36,2.05,metal)
            drum(0,-1.76,0,.31,1.18,black)
            panel(0,-.53,0,.99,1.46,1.02,slate,.17)
            panel(0,-.42,0,1.08,.78,1.13,white,.15)
            for j in range(3):
                drum(0,-1.31-j*.16,0,.4,.074,bronze)
            for i in [-1,1]:
                drum(.46*i,-1.25,0,.23,.23,black,"x")
                drum(0,-1.25,.46*i,.23,.23,black,"z")
        elif kind=="sole":
            panel(0,.1,0,w,.2,d,black,.065)
            panel(0,.27,0,w-.06,.31,d-.05,slate,.1)
            drum(0,.48,0,.43,.31,metal)
            for i in [-1,1]:
                panel(0,.37,i*.59,1.08,.17,.32,white,.065)
                panel(0,.32,i*.785,.65,.11,.06,trim)
        elif kind=="thrust":
            panel(0,.13,0,1.36,2.21,1.65,slate,.21)
            panel(0,.57,.46,1.18,1.05,.93,white,.16)
            drum(0,-1.01,0,.58,.72,dark)
            drum(0,-1.38,0,.43,.12,black)
            for j in range(3): panel(0,.5-j*.24,.915,.9,.11,.08,black)
        elif kind=="cooler":
            panel(0,0,0,w,h,d,dark,.1)
            for j in range(6): panel(0,.72-j*.26,.33,1.55,.12,.12,metal)
        elif kind=="brake":
            panel(0,-.76,0,.22,1.63,.89,metal,.06)
    elif name=="CORE":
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
        heel=row["com"][2]
        panel(0,.105,heel,w,.21,d,black,.062)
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

bpy.ops.export_scene.gltf(filepath=str(project/f"assets/{profile}.glb"),export_format="GLB",export_yup=True)
