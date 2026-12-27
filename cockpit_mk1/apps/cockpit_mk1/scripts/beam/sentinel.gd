extends Node3D

# Kestrel D-7, a sectional range dummy. Every moving assembly owns its shell,
# actuators and indicators. A burn lives in mesh coordinates, including after separation.
const Parts = preload("res://scripts/facility_art.gd")
const Slag = preload("res://scripts/beam/slag.gdshader")
const FRAME := "202a37"
const EDGE := "5e7381"
const SHELL := "829196"
const BONE := "ccd2ca"
const MARK := "e48139"
const JOINT := "101923"
const EYE := "ff5639"
const CYAN := "48f3fe"
var factory := Parts.new()
var pieces := {}
var machine := preload("res://scripts/machines/assembly.gd").new()
var mats := {}
var burns := []
var disabled := {}
var released := {}
# D-07 mass and principal moments per kilogram (m²), in local axes.
@export var mass_kg := 6000.0
const INERTIA_PER_KG := Vector3(5.0,4.5,7.0)
const HOVER_DRAG := 2.0
var velocity := Vector3.ZERO
var angular_velocity := Vector3.ZERO
var rest_basis := Basis.IDENTITY
var bob_height := 0.0
var landed := false
var exploded := false
var scan := 0.0
var elapsed := 0.0

func apply_hit_impulse(impulse: Vector3, point: Vector3) -> void:
	if landed or exploded or mass_kg <= 0.0:
		return
	velocity += impulse / mass_kg
	var axes := global_basis.orthonormalized()
	var torque := (point-global_position).cross(impulse)
	var local_spin := (axes.transposed()*torque) / (INERTIA_PER_KG*mass_kg)
	angular_velocity += axes*local_spin

func integrate_motion(dt: float, stabilizing: bool) -> void:
	if stabilizing:
		var drag := exp(-HOVER_DRAG*dt)
		position += velocity*((1.0-drag)/HOVER_DRAG)
		velocity *= drag
		# The flight controller corrects attitude without snapping back to the spawn point.
		var error := (rest_basis*basis.transposed()).get_rotation_quaternion()
		if error.w < 0.0:
			error = -error
		var correction := Vector3(error.x,error.y,error.z)*2.0
		angular_velocity += (correction*12.0-angular_velocity*6.0)*dt
	else:
		position += velocity*dt
	if angular_velocity.length_squared()>0.00000001:
		basis = basis.rotated(angular_velocity.normalized(),angular_velocity.length()*dt).orthonormalized()

func section(key: String, at: Vector3) -> Node3D:
	var p := Node3D.new()
	p.name = key
	add_child(p)
	p.position = at
	pieces[key] = p
	# D-07 keeps its calibrated rigid proxy. No per-section mass is inferred.
	machine.add_part(key,"",at,0,Vector3.ZERO)
	return p

func plate(p: Node3D, at: Vector3, size: Vector3, code: String, roll := 0.0, bevel := 0.065) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	item.mesh = factory.beveled_box(size,bevel,1.0)
	if not mats.has(code):
		var m := factory.surface("alloy",Color(code)) if code not in [EYE,CYAN] else StandardMaterial3D.new()
		m.albedo_color = Color(code)
		m.roughness = 0.52
		m.metallic = 0.32
		if code in [EYE,CYAN]:
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.emission_enabled = true
			m.emission = Color(code)
		mats[code] = m
	item.material_override = mats[code]
	item.position = at
	item.rotation.z = roll
	if code in [EYE,CYAN]:
		item.add_to_group("instrument_lens")
	p.add_child(item)
	return item

func drum(p: Node3D, at: Vector3, w: float, h: float, code: String, horizontal := false) -> void:
	var item := plate(p,at,Vector3.ONE,code)
	var mesh := CylinderMesh.new()
	mesh.radial_segments = 14
	mesh.rings = 1
	mesh.height = h
	mesh.top_radius = w*0.95
	mesh.bottom_radius = w
	item.mesh = mesh
	if horizontal:
		item.rotation.x = PI*0.5

func _ready() -> void:
	var core := section("CORE",Vector3.ZERO)
	plate(core,Vector3.ZERO,Vector3(2.52,2.27,2.04),FRAME,0,0.28)
	plate(core,Vector3(0,0.09,1.02),Vector3(2.28,1.87,0.46),SHELL,0,0.19)
	drum(core,Vector3(0,0,1.28),0.87,0.34,EDGE,true)
	drum(core,Vector3(0,0,1.45),0.69,0.17,JOINT,true)
	drum(core,Vector3(0,0,1.56),0.46,0.1,MARK,true)
	drum(core,Vector3(0,0,1.64),0.23,0.09,EYE,true)
	for i in 8:
		var a := TAU*i/8
		plate(core,Vector3(sin(a)*0.585,cos(a)*0.585,1.56),Vector3(0.09,0.13,0.045),BONE,-a)
	plate(core,Vector3(0,-1.23,0),Vector3(2.05,0.43,1.26),JOINT)
	var head := section("OPTICS",Vector3(0,1.98,0.41))
	drum(head,Vector3(0,-0.55,0),0.39,0.70,JOINT)
	plate(head,Vector3.ZERO,Vector3(1.69,0.98,1.26),BONE,0,0.19)
	plate(head,Vector3(0,0,0.54),Vector3(1.76,0.47,0.37),FRAME)
	plate(head,Vector3(0,0,0.74),Vector3(1.31,0.13,0.075),EYE)
	plate(head,Vector3(-0.6,0.71,-0.23),Vector3(0.065,1.41,0.09),EDGE,0.12)
	var shield := section("PLATE",Vector3(0,-1.89,0.35))
	plate(shield,Vector3.ZERO,Vector3(2.0,1.04,1.19),EDGE,0,0.18)
	plate(shield,Vector3(0,0,0.57),Vector3(1.55,0.83,0.22),BONE)
	for n in 3:
		plate(shield,Vector3(0,0.19-n*0.18,0.69),Vector3(0.97,0.085,0.06),FRAME)
	for side in [-1.0,1.0]:
		var suffix := "L" if side<0 else "R"
		var s: float = side
		plate(core,Vector3(s*1.14,0.37,0.97),Vector3(0.44,1.58,0.35),BONE,-s*0.21)
		plate(core,Vector3(s*1.56,0.72,0),Vector3(1.1,0.55,0.82),JOINT)
		var arm := section("ARM_"+suffix,Vector3(2.39*s,-0.52,0.42))
		drum(arm,Vector3(-0.32*s,1.18,-0.32),0.64,1.15,EDGE,true)
		plate(arm,Vector3(-0.20*s,1.42,0),Vector3(1.74,0.92,1.69),SHELL,-s*0.12,0.17)
		plate(arm,Vector3(-0.24*s,1.48,0.82),Vector3(1.38,0.19,0.12),MARK,-s*0.12)
		plate(arm,Vector3(0,0.52,0),Vector3(0.76,1.52,0.92),JOINT,s*0.25)
		plate(arm,Vector3(0,-0.36,0.29),Vector3(1.08,1.68,1.37),FRAME,-s*0.14,0.16)
		plate(arm,Vector3(0,-0.21,0.93),Vector3(0.9,1.41,0.28),BONE,-s*0.14)
		for n in 3:
			plate(arm,Vector3(s*0.29,0.14-n*0.22,1.08),Vector3(0.38,0.09,0.05),EDGE)
		for x in [-0.2,0.2]:
			drum(arm,Vector3(x,-1.46,0.28),0.175,1.26,JOINT)
			drum(arm,Vector3(x,-2.06,0.28),0.205,0.22,EDGE)
		plate(arm,Vector3(0,-0.88,1),Vector3(0.58,0.09,0.18),CYAN)
		# Service panel, recessed hinges and retention bands on the outer arm.
		plate(arm,Vector3(0.552*s,-0.35,0.34),Vector3(0.08,1.12,0.95),EDGE,-s*0.14,0.024)
		plate(arm,Vector3(0.584*s,-0.31,0.36),Vector3(0.09,0.77,0.69),SHELL,-s*0.14,0.032)
		for n in 4:
			plate(arm,Vector3(0.635*s,-0.30,0.15+n*0.12),Vector3(0.018,0.39,0.039),JOINT,-s*0.14,0)
		for n in 3:
			plate(arm,Vector3(0.68*s,1.36,-0.4+n*0.33),Vector3(0.12,0.49,0.118),FRAME,-s*0.12,0.014)
		plate(arm,Vector3(-0.2*s,1.88,0.06),Vector3(1.22,0.09,1.14),EDGE,-s*0.12)
		plate(arm,Vector3(-0.2*s,1.93,0.06),Vector3(0.81,0.05,0.74),FRAME,-s*0.12)
		var jet := section("DRIVE_"+suffix,Vector3(3.78*s,1.07,-0.89))
		plate(jet,Vector3(-1.25*s,0,-0.39),Vector3(2.91,0.72,0.89),FRAME,s*0.26)
		drum(jet,Vector3.ZERO,0.76,2.49,FRAME)
		drum(jet,Vector3(0,0.93,0),0.81,0.24,MARK)
		drum(jet,Vector3(0,-0.89,0),0.92,0.51,EDGE)
		drum(jet,Vector3(0,-1.27,0),0.78,0.31,JOINT)
		drum(jet,Vector3(0,-1.48,0),0.65,0.14,CYAN)
		plate(jet,Vector3(0,0.13,0.52),Vector3(1.19,1.83,0.61),SHELL,0,0.21)
		for i in 5:
			plate(jet,Vector3(0,0.51-i*0.19,0.84),Vector3(0.87,0.092,0.11),JOINT)
		drum(jet,Vector3(0,1.28,0),0.64,0.11,JOINT)
		drum(jet,Vector3(0,1.34,0),0.26,0.12,EDGE)
		for k in 9:
			var a := k*TAU/9.0
			var rib := plate(jet,Vector3(sin(a)*0.90,-0.92,cos(a)*0.90),Vector3(0.16,0.47,0.095),FRAME)
			rib.rotation.y = a
		for k in 3:
			plate(jet,Vector3(0.74*s,-0.19+k*0.32,0),Vector3(0.1,0.09,0.72),EDGE)
		var fin := section("ROLL_"+suffix,Vector3(2.10*s,2.48,-1.26))
		plate(fin,Vector3.ZERO,Vector3(0.84,2.75,0.83),EDGE,-s*0.42)
		plate(fin,Vector3(s*0.22,0.47,0.3),Vector3(0.72,1.7,0.41),BONE,-s*0.42)
		plate(fin,Vector3(s*0.49,1.09,0.47),Vector3(0.72,0.21,0.15),MARK,-s*0.42)
		var leg := section("LEG_"+suffix,Vector3(1.09*s,-3.07,-0.16))
		plate(leg,Vector3(-0.3*s,0.53,0),Vector3(0.66,1.89,0.81),FRAME,s*0.31)
		drum(leg,Vector3(0,-0.12,0.27),0.45,0.78,JOINT,true)
		plate(leg,Vector3(0,-0.58,0.34),Vector3(0.79,1.56,0.82),SHELL,s*0.14)
		plate(leg,Vector3(0,-0.24,0.82),Vector3(0.44,0.54,0.17),MARK)
		plate(leg,Vector3(0,-1.36,0.52),Vector3(0.86,0.45,1.26),FRAME)

# Intersect the full beam width with individual oriented pieces, clipped by the field.
# Test the rounded corners too, so a near miss on a box corner cannot sever an assembly.
func trace(a: Vector3, b: Vector3, width: float) -> Dictionary:
	var hits := {}
	var length := a.distance_to(b)
	if length<0.001 or exploded:
		return hits
	var direction := (b-a)/length
	for key in pieces:
		if released.has(key) or disabled.get(key,false):
			continue
		for mesh in pieces[key].get_children():
			var inv: Transform3D = mesh.global_transform.affine_inverse()
			var start := inv*a
			var end := inv*b
			var box: AABB = mesh.mesh.get_aabb()
			var entry = box.grow(width).intersects_segment(start,end)
			if entry==null:
				continue
			var point: Vector3 = entry
			var near := start.distance_to(point)
			var local_dir := inv.basis*direction
			for i in 12:
				var gap := point.distance_to(point.clamp(box.position,box.end))-width
				if gap<0.001:
					break
				near += gap
				point = start+local_dir*near
			if near<=length and point.distance_to(point.clamp(box.position,box.end))<=width+0.005 and near<hits.get(key,INF):
				hits[key] = near
	return hits

func bore(key: String, start: Vector3, axis: Vector3, radius: float) -> void:
	for mesh in pieces[key].get_children():
		var inv: Transform3D = mesh.global_transform.affine_inverse()
		if (inv*start).cross(inv.basis*axis).length()>radius+mesh.mesh.get_aabb().size.length()*0.5+0.45:
			continue
		var mat := ShaderMaterial.new()
		mat.shader = Slag
		mat.set_shader_parameter("start",inv*start)
		mat.set_shader_parameter("axis",inv.basis*axis)
		mat.set_shader_parameter("radius",radius)
		var old: Material = mesh.material_override
		if old is ShaderMaterial:
			mat.set_shader_parameter("paint",old.get_shader_parameter("paint"))
			mat.set_shader_parameter("previous",old.get_shader_parameter("start"))
			mat.set_shader_parameter("previous_axis",old.get_shader_parameter("axis"))
		else:
			mat.set_shader_parameter("paint",old.albedo_color)
		liner(mesh,inv*start,inv.basis*axis,radius)
		mesh.material_override = mat
		burns.append(mat)
	disabled[key] = false

func animate(t: float, dt: float) -> void:
	elapsed=t
	if disabled.get("CORE",false):
		scan = 0.0
	elif not disabled.get("OPTICS",false):
		scan = 0.34*sin(t*2.3)
		pieces.OPTICS.rotation.y = scan
	for side in ([] if disabled.get("CORE",false) else ["L","R"]):
		var arm: Node3D = pieces["ARM_"+side]
		if not disabled.get("ARM_"+side,false):
			arm.rotation.x = 0.08+0.15*sin(t*2.3)
		var leg: Node3D = pieces["LEG_"+side]
		if not disabled.get("LEG_"+side,false):
			leg.rotation.x = 0.17*sin(t*1.3)
		var fin: Node3D = pieces["ROLL_"+side]
		if not disabled.get("ROLL_"+side,false):
			fin.rotation.y = 0.22*sin(t*2.3)
	if landed:
		return
	var lost := int(disabled.get("DRIVE_L",false))-int(disabled.get("DRIVE_R",false))
	var roll := int(disabled.get("ROLL_L",false))-int(disabled.get("ROLL_R",false))
	var unpowered: bool = disabled.get("CORE",false) or disabled.get("DRIVE_L",false) or disabled.get("DRIVE_R",false)
	if unpowered or disabled.get("ROLL_L",false) or disabled.get("ROLL_R",false):
		velocity.y -= (9.81 if unpowered else 3.2)*dt
		velocity.x += (lost+roll)*dt*2.9
		integrate_motion(dt,false)
		rotate_z((0.78 if disabled.get("CORE",false) else (lost+roll)*1.15)*dt)
		rotate_x(0.36*dt)
	else:
		integrate_motion(dt,true)
		var next_bob := sin(t*1.65)*0.16
		position.y += next_bob-bob_height
		bob_height = next_bob

func disable(key: String) -> void:
	machine.failure(key,"range","DETACHED" if released.has(key) else "FAILED",elapsed)
	disabled[key] = machine.factor(key)==0
	for element in (pieces.keys() if key=="CORE" else [key]):
		for item in pieces[element].get_children():
			if item.is_in_group("instrument_lens"):
				item.hide()

# Clip a rough interior surface to the plate volume. The open bore stays dark
# inside as the outer lip cools. No triangle remeshing during a frame.
func liner(mesh: MeshInstance3D, start: Vector3, axis: Vector3, radius: float) -> void:
	var size := mesh.mesh.get_aabb().size
	if mesh.mesh is CylinderMesh or size.length()<1.1 or start.cross(axis).length()>radius+size.length()*0.5:
		return
	var tube := CylinderMesh.new()
	tube.height = 1
	tube.top_radius = 1
	tube.bottom_radius = 1
	tube.radial_segments = 48
	tube.rings = 10
	tube.cap_top = false
	tube.cap_bottom = false
	var item := MeshInstance3D.new()
	item.mesh = tube
	item.extra_cull_margin = 2.0
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://scripts/beam/liner.gdshader")
	mat.set_shader_parameter("dir",axis)
	mat.set_shader_parameter("side",axis.cross(Vector3.UP if absf(axis.y)<0.96 else Vector3.RIGHT).normalized())
	mat.set_shader_parameter("origin",start-axis*start.dot(axis))
	mat.set_shader_parameter("size",size)
	mat.set_shader_parameter("radius",radius)
	item.material_override = mat
	mesh.add_child(item)
	burns.append(mat)
