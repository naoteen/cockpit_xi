extends RefCounted

const ROOT := "res://assets/facility/"
const STEEL := "alloy"
var materials := {}
var meshes := {}
var groups := {}
var shadow_groups := {}

func surface(family: String, tint := Color.WHITE) -> StandardMaterial3D:
	var key := family + tint.to_html()
	if not materials.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = tint
		m.albedo_texture = load(ROOT+family+"_color.png")
		m.normal_enabled = true
		m.normal_texture = load(ROOT+family+"_normal.png")
		m.normal_scale = 0.36 if family == STEEL else 0.47
		var orm: Texture2D = load(ROOT+family+"_orm.png")
		m.ao_enabled = true
		m.ao_texture = orm
		m.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		m.roughness_texture = orm
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
		m.roughness = 1
		m.metallic_texture = orm
		m.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
		m.metallic = 1
		m.metallic_specular = 0.37
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		materials[key] = m
	return materials[key]

func add(_parent: Node3D, _label: String, pos: Vector3, dims: Vector3, family: String, tint: String,
		bevel: float, repeat: float) -> void:
	var key := "%s/%f/%f" % [dims,bevel,repeat]
	if not meshes.has(key):
		meshes[key] = beveled_box(dims,bevel,repeat)
	var casts_shadow := dims.y > 0.12
	var batch_key := "%s/%s/%d/%s" % [family,tint,floori(pos.z/96.0),casts_shadow]
	if not groups.has(batch_key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_material(surface(family,Color(tint)))
		groups[batch_key] = st
		shadow_groups[batch_key] = casts_shadow
	groups[batch_key].append_from(meshes[key],0,Transform3D(Basis.IDENTITY,pos))

func finish(parent: Node3D) -> void:
	for key in groups:
		var batch: SurfaceTool = groups[key]
		var item := MeshInstance3D.new()
		item.name = "FacilitySurface"
		item.mesh = batch.commit()
		if not shadow_groups[key]:
			item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(item)
	groups.clear()
	shadow_groups.clear()
	meshes.clear()

func beveled_box(dims: Vector3, bevel: float, repeat: float) -> ArrayMesh:
	# Six main surfaces, twelve edge bevels and eight clipped corners.
	var h := dims/2.0
	var r := minf(bevel,minf(h.x,minf(h.y,h.z))*0.85)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for axis in 3:
		var u := (axis+1)%3
		var v := (axis+2)%3
		for side in [-1.0,1.0]:
			var normal := Vector3.ZERO
			normal[axis] = side
			var face := PackedVector3Array()
			for point in [Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,1)]:
				var p := normal*h
				p[u] = point.x*(h[u]-r)
				p[v] = point.y*(h[v]-r)
				face.append(p)
			emit_face(st,face,normal,repeat)
	if r > 0.0:
		for edge in 3:
			var a := (edge+1)%3
			var b := (edge+2)%3
			for s in [-1.0,1.0]:
				for t in [-1.0,1.0]:
					var p := Vector3.ZERO
					p[a] = h[a]*s
					p[b] = (h[b]-r)*t
					p[edge] = -h[edge]+r
					var q := p
					q[a] -= r*s
					q[b] += r*t
					var along := Vector3.ZERO
					along[edge] = 2*(h[edge]-r)
					var n := Vector3.ZERO
					n[a] = s
					n[b] = t
					emit_face(st,PackedVector3Array([p,q,q+along,p+along]),n.normalized(),repeat)
		for x in [-1.0,1.0]:
			for y in [-1.0,1.0]:
				for z in [-1.0,1.0]:
					var sign_v := Vector3(x,y,z)
					var inner := (h-Vector3.ONE*r)*sign_v
					emit_face(st,PackedVector3Array([inner+Vector3(x*r,0,0),inner+Vector3(0,y*r,0),
						inner+Vector3(0,0,z*r)]),sign_v.normalized(),repeat)
	st.generate_tangents()
	return st.commit()

func emit_face(st: SurfaceTool, polygon: PackedVector3Array, normal: Vector3, repeat: float) -> void:
	var tangent := (Vector3.RIGHT if absf(normal.dot(Vector3.RIGHT))<0.8 else Vector3.FORWARD)
	tangent = (tangent-normal*normal.dot(tangent)).normalized()
	var vertical := normal.cross(tangent)
	for i in range(1,polygon.size()-1):
		var a := polygon[0]
		var b := polygon[i]
		var c := polygon[i+1]
		if (b-a).cross(c-a).dot(normal)>0:
			var swap := b
			b = c
			c = swap
		for p in [a,b,c]:
			st.set_normal(normal)
			st.set_uv(Vector2(p.dot(tangent),-p.dot(vertical))/repeat)
			st.add_vertex(p)

func pad(parent: Node3D, z: float, code: String) -> void:
	var origin := Vector3(0,0,z)
	add(parent,"WearingCourse",origin+Vector3.DOWN*0.021,Vector3(34,0.066,34),"asphalt","9fadb4",0.018,6.4)
	for side in [-1,1]:
		for i in 8:
			add(parent,"EdgeSlab",origin+Vector3(side*16.3,0.006,4.05*(i-3.5)),
				Vector3(1.12,0.052,3.98),"concrete","c1c3be",0.025,3)
		for i in 4:
			add(parent,"DrainCover",origin+Vector3(side*14.2,0.024,7.4*(i-1.5)),
				Vector3(0.33,0.021,0.99),"alloy","3d474c",0.008,1)
		for sign_z in [-1,1]:
			add(parent,"MastApron",origin+Vector3(side*18,0.017,sign_z*16),
				Vector3(2.9,0.034,2.9),"concrete","888d88",0.014,3)
	var marking := Label3D.new()
	marking.text = "A 01" if z==0 else "B 02"
	marking.font_size = 124
	marking.pixel_size = 0.013
	marking.outline_size = 0
	marking.modulate = Color(code)
	marking.position = origin + Vector3(0,0.037,7.0)
	marking.rotation_degrees.x = -90
	parent.add_child(marking)

func mast(parent: Node3D, at: Vector3, height: int, orange: bool) -> void:
	add(parent,"MastFoot",at+Vector3.UP*0.47,Vector3(1.16,0.94,1.16),"concrete","969b9c",0.09,2.6)
	add(parent,"MastColumn",at+Vector3.UP*(height*0.48),Vector3(0.4,height*0.90,0.4),
		"alloy","d5dcdc",0.062,2.5)
	for i in range(1,height,2):
		add(parent,"VisibilityBand",at+Vector3.UP*(i+0.42),Vector3(0.413,0.78,0.413),
			"alloy","b97d50" if orange else "576a70",0.038,2)
	add(parent,"BeaconHousing",at+Vector3.UP*(height-0.19),Vector3(0.59,0.38,0.59),
		"alloy","5b6468",0.048,1)

func hangar(parent: Node3D, pos: Vector3, height: float, width: float, number: int) -> void:
	add(parent,"HangarShell",pos+Vector3.UP*height/2,Vector3(width,height,18),"concrete","9ea5a3",0.38,5.5)
	add(parent,"RoofCap",pos+Vector3.UP*height,Vector3(width+0.7,0.59,18.7),"alloy","879196",0.20,5)
	add(parent,"DoorCavity",pos+Vector3(0,height*0.41,9.045),Vector3(width*0.79,height*0.82,0.15),
		"alloy","354148",0.065,5)
	for j in 6:
		add(parent,"DoorLeaf",pos+Vector3((j-2.5)*width*0.128,height*0.365,9.16),
			Vector3(width*0.121,height*0.682,0.13),"alloy","747e82",0.056,3.5)
	for j in 3:
		add(parent,"DoorRib",pos+Vector3(0,height*(0.22+j*0.17),9.254),
			Vector3(width*0.767,0.11,0.07),"alloy","acb3ae",0.025,4)
	for sign_side in [-1,1]:
		add(parent,"ConcreteJamb",pos+Vector3(sign_side*width*0.43,height*0.44,9.07),
			Vector3(1.33,height*0.88,0.56),"concrete","acafac",0.13,3.5)
		add(parent,"VentCasing",pos+Vector3(sign_side*(width/2-0.41),height*0.24,9.16),
			Vector3(0.57,height*0.37,0.31),"alloy","576268",0.048,1.5)
		add(parent,"SidePanel",pos+Vector3(sign_side*(width/2+0.02),height*0.38,0),
			Vector3(0.22,height*0.74,17.75),"alloy","838e91",0.08,3.3)
		for j in range(-4,5):
			add(parent,"WallStiffener",pos+Vector3(sign_side*(width/2+0.13),height*0.4,j*1.95),
				Vector3(0.22,height*0.80,0.24),"alloy","b1b8b5",0.038,3.5)
	add(parent,"Lintel",pos+Vector3(0,height*0.89,9.18),
		Vector3(width*0.98,0.54,0.34),"alloy","a28565",0.068,5)
	var stencil := Label3D.new()
	stencil.text = "H A N G A R   %02d" % number
	stencil.font_size = 98
	stencil.pixel_size = 0.019
	stencil.modulate = Color("c9cdc4")
	stencil.outline_size = 0
	stencil.position = pos+Vector3(0,height*0.81,9.28)
	parent.add_child(stencil)
