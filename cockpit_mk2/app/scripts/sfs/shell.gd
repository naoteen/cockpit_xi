extends RefCounted
var meshes:={}
var wheels:=[]
var lamps:=[]
var materials:=[]
func _init(root: Node3D,body) -> void:
	var model: Node3D=preload("res://assets/sfs.glb").instantiate()
	root.add_child(model)
	for child in model.get_children():
		meshes[String(child.name)]=child
		assert(child.position.distance_to(body.machine.definitions[child.name].pose.origin)<0.001)
	for id in body.gear_ids:
		for z in [-0.54,0.54]:
			var wheel:=MeshInstance3D.new()
			var tire:=CylinderMesh.new()
			tire.height=0.84
			tire.top_radius=0.24
			tire.bottom_radius=0.24
			var rubber:=StandardMaterial3D.new()
			rubber.albedo_color=Color("141c23")
			tire.material=rubber
			wheel.mesh=tire
			meshes[id].add_child(wheel)
			wheel.position.z=z
			wheel.rotation.z=PI/2
			wheels.append(wheel)
	for id in ["THR_L","THR_R","CRUISE"]:
		var mat:=StandardMaterial3D.new()
		mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		materials.append(mat)
		for side in [-1,1]:
			var mesh:=MeshInstance3D.new()
			var light:=CylinderMesh.new()
			light.height=.07
			light.top_radius=.31 if id=="CRUISE" else 1.15
			light.bottom_radius=light.top_radius
			light.material=mat
			mesh.mesh=light
			meshes[id].add_child(mesh)
			if id=="CRUISE":
				mesh.position=Vector3(side*.7,-.07,2.26)
				mesh.rotation.x=PI/2
			else: mesh.position=Vector3(0,-.97,side*3.12)
			lamps.append(mesh)

func update(body) -> void:
	for wheel in wheels:
		wheel.rotate_object_local(Vector3.UP,body.wheel_speed/(0.24*Engine.physics_ticks_per_second))
	for id in body.gear_ids: meshes[id].position=body.shapes[id].position
	for i in 3:
		var value: float=[body.drive.left,body.drive.right,absf(body.drive.forward)*2][i]
		materials[i].albedo_color=Color("111827").lerp(Color("76fff5"),clampf(value/86000,0,1))
		if i<2:
			var id: String=["AIRBRAKE_L","AIRBRAKE_R"][i]
			var pivot: Vector3=body.machine.definitions[id].pose.origin-Vector3.BACK*.825
			meshes[id].rotation.x=-body.machine.states[id].angle
			meshes[id].position=pivot+meshes[id].basis.z*.825
