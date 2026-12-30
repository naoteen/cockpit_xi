extends Node3D

# Repeated ground markings and range buildings share mesh batches.
const SNOW := "ebe6cd"
const PAINT := "ff912e"
const SLATE := "354656"
const ROCK := "b37359"
const STEEL := "687680"
const AQUA := "56e0db"
const FacilityArt = preload("res://scripts/facility_art.gd")
var industrial := true
var facility := FacilityArt.new()
var hangar_number := 0
var batches := {}
var mats := {}
var environment := Environment.new()
const Coast = preload("res://scripts/field/coastal_field.gd")
var field: Coast
var daylight := DirectionalLight3D.new()

func set_night(night: bool) -> void:
	if field:
		set_light(2 if night else 0)
		return
	var sky: ProceduralSkyMaterial = environment.sky.sky_material
	sky.sky_top_color = Color("14213e") if night else Color("256f9f")
	sky.sky_horizon_color = Color("536381") if night else Color("f4dbba")
	environment.ambient_light_color = Color("829acf") if night else Color("edeee8")
	environment.ambient_light_energy = 0.34 if night else 0.69
	environment.fog_light_color = Color("536381") if night else Color("ecd9c8")
	daylight.light_color = Color("a3b7f4") if night else Color("ffe4c9")
	daylight.light_energy = 0.29 if night else 1.18
	daylight.rotation_degrees = Vector3(-26,-151,0) if night else Vector3(-36,-49,0)

func set_light(style: int) -> void:
	if field:
		daylight.rotation_degrees = [Vector3(-37,121,0),Vector3(-7.5,117,0),Vector3(-21,143,0)][style]
		field.paint_sky(style,daylight)
	else:
		var sky: ProceduralSkyMaterial = environment.sky.sky_material
		sky.sky_top_color = Color(["315575","23345c","101c37"][style])
		sky.sky_horizon_color = Color(["dad7c5","fba379","67769a"][style])
		sky.sky_curve = [0.33,0.24,0.39][style]
		sky.ground_horizon_color = sky.sky_horizon_color
		sky.ground_bottom_color = Color(["65665f","514354","272d40"][style])
		daylight.rotation_degrees = [Vector3(-33,-58,0),Vector3(-9,-125,0),Vector3(-19,-133,0)][style]
	environment.ambient_light_color = Color(["b8cbe2","93a4ca","849bcf"][style])
	environment.ambient_light_energy = [0.50,0.42,0.24][style]
	environment.fog_light_color = Color(["92afc7","a67e86","566587"][style])
	environment.fog_density = [0.00071,0.00078,0.0012][style]
	environment.fog_sky_affect = 0.025
	daylight.light_color = Color(["ffefd6","ffac67","b1c2eb"][style])
	daylight.light_specular = 0.36
	daylight.light_energy = [1.0,0.94,0.24][style]

func tower() -> void:
	facility.add(self,"Shaft",Vector3(47,11,-72),Vector3(6,22,6),"concrete","969e9f",0.24,4)
	facility.add(self,"Foot",Vector3(47,1,-72),Vector3(6.1,2,6.1),"alloy","4e5660",0.1,2)
	facility.add(self,"Gallery",Vector3(47,22,-72),Vector3(12,5,11),"alloy","384c5a",0.29,4)
	facility.add(self,"Cap",Vector3(47,25,-72),Vector3(13,1,12),"alloy",PAINT,0.14,3)
	for h in [5,11,17]:
		facility.add(self,"Joint",Vector3(47,h,-72),Vector3(6.05,0.16,6.05),"alloy","535f6b",0.02,2)
	for side in [-1,1]:
		for j in range(-2,3):
			facility.add(self,"Frame",Vector3(47+j*2.3,22,-72+side*5.49),Vector3(0.17,4.9,0.2),"alloy","8b9498",0.04,2)
			facility.add(self,"Frame",Vector3(47+side*6,22,-72+j*2.1),Vector3(0.17,4.9,0.2),"alloy","8b9498",0.04,2)

func mat(code: String) -> StandardMaterial3D:
	if not mats.has(code):
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(code)
		m.roughness = 0.86
		if code in [AQUA, "ffb02d"]:
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mats[code] = m
	return mats[code]

func _block(pos: Vector3, size: Vector3, color: String, yaw := 0.0) -> void:
	if not batches.has(color):
		batches[color] = []
	batches[color].append(Transform3D(Basis(Vector3.UP, yaw).scaled_local(size), pos))

func _bake() -> void:
	for code in batches:
		var group := MultiMeshInstance3D.new()
		var box := BoxMesh.new()
		box.material = mat(code)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = box
		mm.instance_count = batches[code].size()
		for i in mm.instance_count:
			mm.set_instance_transform(i, batches[code][i])
		group.multimesh = mm
		if industrial:
			group.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(group)
	batches.clear()

func _solid(pos: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	var hit := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	hit.shape = box
	body.position = pos
	if size.x>=9 and size.z>=9: body.add_to_group("landing_surface")
	body.add_child(hit)
	add_child(body)

func _pad(z: float, color: String) -> void:
	var origin := Vector3(0,0,z)
	if industrial:
		facility.pad(self,z,"d6ae73" if z==0 else "b4d5ce")
	else:
		_block(origin, Vector3(34,0.028,34), SLATE)
	for k in 64:
		var angle := TAU*k/64
		var radial := Vector3(sin(angle),0,cos(angle))
		_block(origin+radial*11.0+Vector3.UP*0.025, Vector3(1.12,0.015,0.35), SNOW, angle)
		if k % 2 == 0:
			_block(origin+radial*12.0+Vector3.UP*0.025, Vector3(0.38,0.02,0.8 if k%8 == 0 else 0.3), color, angle)
		if k % 8 == 0:
			_block(origin+radial*14.7+Vector3.UP*0.035, Vector3(1.25,0.05,0.23), AQUA, angle)
	for x in [-2.6,2.6]:
		_block(origin + Vector3(x,0.025,0), Vector3(0.6,0.015,8), SNOW)
	_block(origin+Vector3.UP*0.03,Vector3(5,0.015,0.62), SNOW)
	for s in [-1,1]:
		_block(origin+Vector3(s*16,0.025,0),Vector3(0.22,0.02,32),color)
		for t in [-1,1]:
			_mast(origin + Vector3(s*18,0,t*16), 4, color)

func _mast(at: Vector3, height: int, code: String) -> void:
	if industrial:
		facility.mast(self,at,height,code==PAINT)
	else:
		_block(at+Vector3.UP*0.55, Vector3(1.15,1.1,1.15), SLATE)
		for i in range(1,height):
			_block(at+Vector3.UP*(i+0.5),Vector3(0.46,1,0.46), code if i%2 else SNOW)
	_block(at+Vector3.UP*height,Vector3(0.62,0.27,0.62),"ffb02d")
	_solid(at+Vector3.UP*height/2, Vector3(0.86,height,0.86))

func _hangar(pos: Vector3, height: float, width: float) -> void:
	if industrial:
		hangar_number += 1
		facility.hangar(self,pos,height,width,hangar_number)
		for rib in range(1,17):
			_block(pos+Vector3(width*(rib/17.0-0.5),height+0.306,0),Vector3(0.095,0.083,18.52),"657276")
		for x in [-0.37,0.37]:
			var vent := pos+Vector3(width*x,height+0.56,-3.5)
			_block(vent,Vector3(2.6,0.5,7.7),"525955")
			_block(vent+Vector3.UP*0.27,Vector3(2.24,0.12,7.41),"939791")
			for i in 6:
				_block(vent+Vector3(0,0.36,i*1.18-2.91),Vector3(1.84,0.065,0.81),"354048")
		for x in [-0.47,0.47]:
			_block(pos+Vector3(width*x,height+0.53,8.8),Vector3(0.42,0.55,0.42),"ffb02d")
	else:
		_block(pos+Vector3.UP*height/2,Vector3(width,height,18),STEEL)
		_block(pos+Vector3.UP*height,Vector3(width+1,0.55,19),SNOW)
		_block(pos+Vector3(0,height*0.41,9.06),Vector3(width*0.79,height*0.82,0.15),SLATE)
		_block(pos+Vector3(0,height*0.89,9.1),Vector3(width,0.55,0.23),PAINT)
	for i in 9:
		_block(pos+Vector3((i-4)*width*0.09,height*0.68,9.18),Vector3(width*0.065,0.46,0.07),AQUA)
	_solid(pos+Vector3.UP*height/2,Vector3(width,height,18))

func _ready() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color("23639a")
	sky_mat.sky_horizon_color = Color("f6d6b5")
	sky_mat.sky_curve = 0.28
	sky_mat.sun_angle_max = 5.0
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := environment
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("edeee8")
	env.ambient_light_energy = 0.65
	env.fog_enabled = true
	env.fog_light_color = Color("edd6c0")
	env.fog_density = 0.00068
	env.fog_sky_affect = 0.12
	var background := WorldEnvironment.new()
	background.environment = env
	add_child(background)
	var sun := daylight
	sun.rotation_degrees = Vector3(-32, -32, 0)
	sun.light_color = Color("ffe4c9")
	sun.light_energy = 1.1
	sun.shadow_enabled = industrial
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 350.0
	sun.shadow_bias = 0.09
	sun.shadow_normal_bias = 0.85
	add_child(sun)
	if industrial:
		field = Coast.new()
		add_child(field)
		sky.sky_material = field.atmosphere
	set_night(false)
	if industrial:
		facility.add(self,"WestApron",Vector3(-57,-0.034,-90),Vector3(41,0.061,174),"concrete","a5a39c",0,8)
		facility.add(self,"EastApron",Vector3(58,-0.034,-174),Vector3(42,0.061,40),"concrete","a5a39c",0,8)
		facility.add(self,"HangarApron",Vector3(14,-0.034,-230),Vector3(62,0.061,59),"concrete","a5a39c",0,8)
		facility.add(self,"TowerAccess",Vector3(46,-0.034,-71),Vector3(18,0.061,22),"concrete","a5a39c",0,8)
		facility.add(self,"Taxiway",Vector3(0,-0.051,-80),Vector3(62,0.1,212),"concrete","979fa3",0.014,7.4)
		for side in [-1,1]:
			facility.add(self,"TaxiShoulder",Vector3(side*34.1,-0.045,-80),Vector3(6,0.083,212),
				"asphalt","c0c5c5",0.01,4.1)
	else:
		_block(Vector3(0,-0.11,0),Vector3(12000,0.2,12000),"c09070")
		_block(Vector3(0,-0.052,-80), Vector3(62,0.1,212),"778187")
	for j in range(-10,11):
		_block(Vector3(0,0,-80+j*10),Vector3(61,0.003,0.065),STEEL)
	for x in [-28,-24,-10,10,24,28]:
		_block(Vector3(x,0.002,-80),Vector3(0.13,0.005,211), SNOW if abs(x)>20 else SLATE)
	for j in range(20,145,8):
		_block(Vector3(0,0.007,-j),Vector3(0.35,0.01,4.8),SNOW)
		for side in [-1,1]:
			_block(Vector3(side*13,0.011,-j),Vector3(0.3,0.04,1.3),AQUA)
	_pad(0,PAINT)
	_pad(-160,AQUA)
	for i in 5:
		_mast(Vector3(23,0,-32-i*24),10,PAINT)
		_mast(Vector3(-23,0,-32-i*24),10,PAINT)
	for i in 4:
		_hangar(Vector3(-63,0,-35-i*39),8+i*1.5,32)
	_hangar(Vector3(58,0,-183),13,38)
	_hangar(Vector3(14,0,-250),14,54)
	if industrial:
		tower()
		preload("res://scripts/field/station.gd").new().build(self)
	else:
		_block(Vector3(47,11,-72),Vector3(6,22,6),SNOW)
		_block(Vector3(47,22,-72),Vector3(12,5,11),SLATE)
		_block(Vector3(47,25,-72),Vector3(13,1,12),PAINT)
	_solid(Vector3(47,11,-72),Vector3(6,22,6))
	_solid(Vector3(47,22,-72),Vector3(12,6,11))
	_mast(Vector3(47,25,-72),9,SNOW)
	var rng := RandomNumberGenerator.new()
	rng.seed = 41
	for i in (0 if industrial else 72):
		var a := TAU*i/72
		var r := rng.randf_range(450,850)
		var h := rng.randf_range(42,185)
		var center := Vector3(sin(a)*r,0,cos(a)*r-70)
		var peak := MeshInstance3D.new()
		var mesa := CylinderMesh.new()
		mesa.radial_segments = 7
		mesa.rings = 0
		mesa.top_radius = rng.randf_range(10,78)
		mesa.bottom_radius = 161
		mesa.height = h
		mesa.material = mat((ROCK if i%3 else "956b5c"))
		peak.mesh = mesa
		peak.position = center + Vector3.UP*(h/2-5)
		add_child(peak)
	_bake()
	if industrial:
		facility.finish(self)

func box(parent: Node3D, pos: Vector3, size: Vector3, code: String) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat(code)
	item.mesh = mesh
	if industrial and code in ["252c34","283645","253140","4c5d70","253444","162230","172230","131b27","283646","4b5d71"]:
		item.mesh = facility.beveled_box(size,0.009,0.27)
		item.material_override = facility.surface("alloy",Color(code).lerp(Color("505964"),0.25))
	item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	item.position = pos
	parent.add_child(item)
	return item

func beam(parent: Node3D, a: Vector3, b: Vector3, thick: float, code: String) -> MeshInstance3D:
	var rod := box(parent,(a+b)/2,Vector3(thick,thick,(a-b).length()),code)
	rod.basis = Basis.looking_at(b-a,Vector3.BACK)
	return rod
