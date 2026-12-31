extends RefCounted

# R1 changes only the propulsion model, never the mass or contact solver.
const REVISION := "M2.4"
var rig
var cone
var ports := []
var limits := []
var fcs_spare_n:=0.0
var actual := []
var request := []

static func install(body) -> void:
	body.drive.bank = new()
	body.drive.bank.configure(body)

const CONFIG := "res://config/systems/bulwark_r1.json"
const AXES := [Vector3.RIGHT,Vector3.UP,Vector3.BACK]
var layout: Dictionary
var machine
var headroom := INF
var cutoff_test := false
var plumes := []

func configure(body) -> void:
	layout = JSON.parse_string(FileAccess.get_file_as_string(CONFIG))
	machine = body.machine
	for row in layout.main:
		var arm := Vector3(row.arm_m[0],row.arm_m[1],row.arm_m[2])
		for axis in 3:
			add_pair(row.part,row.part,arm,axis,layout.main_axis_n[axis],"thrust")

	# Three symmetric pairs. Equal outputs translate, a differential rotates.
	for row in layout.fcs_pairs:
		var lever := Vector3(row.lever[0],row.lever[1],row.lever[2])
		for side in 2:
			add_pair("FCS"+str(side),row.parts[side],lever*(2*side-1),row.axis,layout.fcs_axis_n,"attitude")

# Opposed, fixed, one-way outlets. A bank shares its supply and response time.
# Arms are specified relative to the fixed R1 centre of mass, in body axes.
func add_pair(tag: String, part: String, arm: Vector3, axis: int, rating: float, bus: String) -> void:
	for sign_axis in [1,-1]:
		ports.append({"id":tag+"_"+["X","Y","Z"][axis]+("+" if sign_axis>0 else "-"),
			"part_id":part,"arm_m":arm,"direction":AXES[axis]*sign_axis,"max_n":rating,"bus":bus})
		request.append(0.0)
		actual.append(0.0)

func begin() -> void:
	limits.clear()
	actual.fill(0.0)
	request.fill(0.0)

func feed(index: int, desired: float) -> Vector3:
	var port: Dictionary = ports[index]
	request[index] = maxf(0,desired)
	if request[index]==0: return Vector3.ZERO
	# The common ATT_ACT supply was already limited before allocation.
	var state: Dictionary = machine.states[port.part_id]
	var factor: float = machine.factor(port.part_id) if port.part_id!="ATT_ACT" else 1.0
	actual[index] = minf(request[index],port.max_n)*factor
	if request[index]>port.max_n: limits.append(port.id+"/MAX")
	if factor<1: limits.append(port.id+("/THERMAL" if state.thermal<1 else "/"+state.condition))
	return port.direction*actual[index]

# M4 uses two single-axis main engines. Each knee carries six opposed
# outlets. The R1 reference arms are measured from the fixed COM.
func install_leg_ports(body) -> void:
	ports.clear()
	actual.clear()
	request.clear()
	for row in layout.main:
		var arm:=Vector3(row.arm_m[0],row.arm_m[1],row.arm_m[2])
		ports.append({"id":row.part+"_Y+","part_id":row.part,"arm_m":arm,
			"direction":Vector3.UP,"max_n":layout.main_axis_n[1],"bus":"thrust"})
		actual.append(0.0)
		request.append(0.0)
	for side in body.legs.SIDES:
		var part: String="KNEE_"+side
		for axis in 3:
			add_pair(part,part,body.poses[part].origin-body.center_of_mass,axis,layout.fcs_axis_n,"attitude")

func leg_ports(drive, vector:Vector3, couple:Vector3, v:Vector3, omega:Vector3) -> Dictionary:
	var body=rig.body_ref.get_ref()
	var center:=Vector3.ZERO
	var arms: Array[Vector3]=[]
	for side in body.legs.SIDES:
		var pose: Transform3D=body.poses["KNEE_"+side]
		var arm: Vector3=pose.origin-body.center_of_mass
		arms.append(arm)
		center+=arm*0.25
		for axis in 3:
			var k:=2+(arms.size()-1)*6+axis*2
			ports[k].arm_m=arm
			ports[k+1].arm_m=arm
			ports[k].direction=pose.basis*AXES[axis]
			ports[k+1].direction=-ports[k].direction
	# Use the actual lever lengths. Opposite forces cancel translation
	# for a pure rotation, including when all four legs swing together.
	var diag:=Vector3.ZERO
	for arm in arms:
		var r:=arm-center
		diag+=Vector3.ONE*r.length_squared()-r*r
	var spin:=(couple-center.cross(vector))/diag
	var demands: Array[Vector3]=[]
	var total:=0.0
	for arm in arms:
		var force:=vector*0.25+spin.cross(arm-center)
		demands.append(force)
		total+=force.length()
	var capacity:float=drive.cfg.fcs_n*machine.factor("ATT_ACT")
	var scale:=minf(1.0,capacity/maxf(1,total))
	fcs_spare_n=maxf(0,capacity-total)
	if scale<1: limits.append("FCS")
	var f:=Vector3.ZERO
	var torque:=Vector3.ZERO
	for i in 4:
		for axis in 3:
			var k:=2+i*6+axis*2
			var n: float=demands[i].dot(ports[k].direction)*scale
			var actual_force:=feed(k,n)+feed(k+1,-n)
			f+=actual_force
			torque+=arms[i].cross(actual_force)
	var guard_scale:=guard(2,24,f,drive.local_up)
	return drive.jet(f*guard_scale,Vector3.ZERO,v,omega,torque*guard_scale)

# The reference bank has six directions through each common hub.
func main_port(drive, side: int, demand: Vector3, v: Vector3, omega: Vector3) -> Dictionary:
	if rig and rig.stage>=2:
		if side==0:
			headroom=drive.upward_limit_n
			if cone: headroom=maxf(headroom,cone.capacity)
		var thrust:=feed(side,demand.y)
		return drive.jet(thrust*guard(side,1,thrust,drive.local_up),ports[side].arm_m,v,omega)
	var first := side*6
	if rig and rig.enabled.get("vector",false):
		var swivel := Basis(Vector3.RIGHT,rig.applied[side])
		for axis in 3:
			var k := first+2*axis
			ports[k].direction = swivel*AXES[axis]
			ports[k+1].direction = -ports[k].direction
	var force := Vector3.ZERO
	for i in range(first,first+6):
		force += feed(i,demand.dot(ports[i].direction))
	# A failed opposing outlet must not break the world-up ceiling.
	if side==0: headroom = drive.upward_limit_n
	var scale := guard(first,6,force,drive.local_up)
	return drive.jet(force*scale,ports[first].arm_m,v,omega)

func guard(first: int, count: int, force: Vector3, up: Vector3) -> float:
	var vertical := maxf(force.dot(up),0.0)
	if vertical<=headroom+0.01:
		headroom = maxf(0.0,headroom-vertical)
		return 1.0
	var scale := headroom/vertical
	headroom = 0.0
	for i in range(first,first+count): actual[i] *= scale
	if not limits.has("UP_LIMIT"): limits.append("UP_LIMIT")
	return scale

# Lexicographic allocation: preserve the torque share first, then translate
# with the remaining common FCS capacity. No residual is added to the hull.
func attitude_port(drive, vector: Vector3, couple: Vector3, v: Vector3, omega: Vector3) -> Dictionary:
	if cone: return cone.deliver(self,drive,v,omega)
	if rig and rig.stage>=2: return leg_ports(drive,vector,couple,v,omega)
	var f := Vector3.ZERO
	var torque := Vector3.ZERO
	for axis in 3:
		var start := 12+4*axis
		var direction: Vector3 = ports[start].direction
		var lever: Vector3 = ports[start+2].arm_m.cross(direction)
		var differential := couple.dot(lever)/lever.length_squared()
		for side in 2:
			var index := start+2*side
			var desired := (vector.dot(direction)+(2*side-1)*differential)*0.5
			var force := feed(index,desired)+feed(index+1,-desired)
			f += force
			torque += ports[index].arm_m.cross(force)
	# Common attitude supply is metered at the resultant work rate.
	var scale := guard(12,12,f,drive.local_up)
	return drive.jet(f*scale,Vector3.ZERO,v,omega,torque*scale)

func supply(plant) -> void:
	if plant.starved!="": limits.append("POWER/"+plant.starved)
	for i in ports.size():
		actual[i] *= plant.ratio(ports[i].bus)

# The exhaust is opposite to the applied force. Axial offset along the line
# of action only moves the mouth to the skin, without changing its moment.
func show_plumes(mount: Node3D, com: Vector3) -> void:
	if not mount.visible: return
	if plumes.is_empty():
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color("9bfff8")
		var mesh := CylinderMesh.new()
		mesh.top_radius = 0.28
		mesh.bottom_radius = 0.05
		mesh.height = 1
		mesh.material = mat
		for port in ports:
			var node := MeshInstance3D.new()
			node.mesh = mesh
			node.layers = 2
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mount.add_child(node)
			plumes.append(node)
	for i in ports.size():
		var node: MeshInstance3D = plumes[i]
		var port: Dictionary = ports[i]
		var power: float = actual[i]/port.max_n
		node.visible = power>0.005
		if not node.visible: continue
		var dir: Vector3 = -port.direction
		var main: bool = port.bus=="thrust"
		var radius := 1.0 if main else 0.48
		var length := 0.12+power*(2.5 if main else 1.1)
		node.basis = Basis(Quaternion(Vector3.DOWN,dir)).scaled_local(Vector3(radius,length,radius))
		node.position = com+port.arm_m+dir*((1.8 if main else 0.7)+length*0.5)

