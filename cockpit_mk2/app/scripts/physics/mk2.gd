extends "res://scripts/physics/ship.gd"

const Machine=preload("res://scripts/machines/assembly.gd")
const EnginePlant=preload("res://scripts/systems/mk2_power.gd")
const WorldDynamics=preload("res://scripts/physics/world_dynamics.gd")
const Motion=preload("res://scripts/physics/thrust.gd")
var machine:=Machine.new()
var airbrake:=false
var assist:=true
# The controller owns the mode. Expose it read-only for instruments and tests.
var flight_control:=preload("res://scripts/control/flight_control.gd").new()
var leveling: bool:
	get: return flight_control.leveling

var applied_fixture:="none"
var support: Dictionary={}
var ledger: Dictionary={}
var previous: Dictionary={}
var mount: Node3D
var exhaust:=[]
var verniers: Array[MeshInstance3D]=[]
var legs=preload("res://scripts/physics/support_legs.gd").new()
var shapes: Dictionary={}
var poses: Dictionary={}
var visuals: Dictionary={}
var stance_m:=0.0
var airborne:=false

# Aircraft hooks describe the available assistance, independently of the input device.
func can_cancel_level() -> bool:
	return false

func prepare_level() -> void:
	pass

func level_complete() -> bool:
	return ground or not online() or not sensor_ok() or (global_basis.y.y>0.999 and angular_velocity.length()<0.06)

func configure_frame() -> void:
	machine.load_frame()
	cfg=Motion.settings()

func airframe_mesh() -> Node3D:
	return preload("res://assets/tern_mk2.glb").instantiate()

func _ready() -> void:
	configure_frame()
	plant=EnginePlant.new(cfg)
	plant.machine=machine
	drive=Motion.new(plant)
	set_properties()
	cfg.mass_kg=mass
	cfg.inertia_kg_m2=[inertia.x,inertia.y,inertia.z]
	WorldDynamics.configure(self,cfg.gravity,48)
	stance_m=-machine.definitions.FOOT_L.pose.origin.y
	position.y=stance_m+0.03
	setup_shapes()
	snapshot()

# The structure owns mass and inertia. Recompute after a part detaches;
# the solver uses the diagonal approximation in the airframe axes.
func set_properties() -> void:
	var props:=machine.properties()
	mass=props.mass
	inertia=props.diag
	center_of_mass_mode=CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass=props.com

func setup_shapes() -> void:
	for id in machine.definitions:
		var d: Dictionary=machine.definitions[id]
		if d.kind=="internal": continue
		if d.kind not in ["brake","ankle"]:
			shapes[id]=_box(Vector3.ZERO,d.box)
			if d.support:
				feet.append(shapes[id])
		set_pose(id,d.pose)
	legs.setup(self)

func set_pose(id: String, pose: Transform3D) -> void:
	poses[id]=pose
	if shapes.has(id):
		shapes[id].transform=pose.translated_local(machine.definitions[id].com)
	if visuals.has(id):
		visuals[id].transform=pose

func detach(id: String) -> void:
	var d: Dictionary=machine.definitions[id]
	var fragment:=RigidBody3D.new()
	get_parent().add_child(fragment)
	fragment.add_collision_exception_with(self)
	machine.init_piece(fragment,id,global_transform,center_of_mass,linear_velocity,angular_velocity)
	fragment.global_transform=global_transform*poses[id]
	fragment.linear_velocity=linear_velocity+angular_velocity.cross(fragment.to_global(d.com)-to_global(center_of_mass))
	if shapes.has(id):
		var col: CollisionShape3D=shapes[id]
		col.reparent(fragment,false)
		col.transform=Transform3D(Basis.IDENTITY,d.com)
		shapes.erase(id)
	if visuals.has(id):
		var mesh: Node3D=visuals[id]
		mesh.reparent(fragment,false)
		mesh.transform=Transform3D.IDENTITY
		visuals.erase(id)
	var old:=center_of_mass
	set_properties()
	linear_velocity+=angular_velocity.cross(global_basis*(center_of_mass-old))
	for n in 2:
		drive.arms[n].x=machine.definitions[["THR_L","THR_R"][n]].pose.origin.x-center_of_mass.x
	previous.clear()

func build_shell(root: Node3D) -> void:
	mount=root
	var model:=airframe_mesh()
	mount.add_child(model)
	for id in poses:
		var node:=model.get_node_or_null(NodePath(id)) as MeshInstance3D
		assert(node!=null and node.position.distance_to(machine.definitions[id].pose.origin)<0.001,"pivot "+id)
		node.transform=poses[id]
		visuals[id]=node
	var light:=StandardMaterial3D.new()
	light.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	light.albedo_color=Color("9bfff8")
	for side in ["L","R"]:
		var glow:=MeshInstance3D.new()
		var cone:=CylinderMesh.new()
		cone.top_radius=0.36
		cone.bottom_radius=0.09
		cone.height=1
		cone.material=light
		glow.mesh=cone
		glow.visible=false
		visuals["THR_"+side].add_child(glow)
		exhaust.append(glow)
		for face in [Vector3.LEFT,Vector3.RIGHT,Vector3.FORWARD,Vector3.BACK]:
			for offset in [-0.38,0.38]:
				var nozzle:=Node3D.new()
				visuals["KNEE_"+side].add_child(nozzle)
				nozzle.position=Vector3(0,-1.63,0.24)+face*(1.06 if face.x else 1.12)+face.cross(Vector3.UP)*offset
				if cfg.has("stroke_m"): nozzle.position=Vector3.DOWN*1.3+face*0.46+face.cross(Vector3.UP)*offset*0.57
				nozzle.basis=Basis(Quaternion(Vector3.DOWN,face))
				var flame:=MeshInstance3D.new()
				nozzle.add_child(flame)
				flame.mesh=cone
				flame.visible=false
				verniers.append(flame)

func steer_plumes() -> void:
	# Visualize the equivalent jet wrench on the paired outlets.
	var thrust: Vector3=drive.last.fcs_n
	var couple: Vector3=drive.last.fcs_nm
	for i in verniers.size():
		var flame:=verniers[i]
		var nozzle:=flame.get_parent() as Node3D
		var basis_local: Basis=poses["KNEE_L" if i<8 else "KNEE_R"].basis*nozzle.basis
		var arm:=Vector3(-1.26 if i<8 else 1.26,-4,0)
		var axis:=basis_local.inverse()*(-thrust-couple.cross(arm)/arm.length_squared())
		var opening:=clampf(-axis.y/9000,0,1)
		flame.visible=opening>0.03
		if flame.visible:
			var plume: Vector3=Vector3(axis.x*0.4,axis.y,axis.z*0.4).normalized()
			var length:=0.15+opening*0.74
			flame.basis=Basis(Quaternion(Vector3.DOWN,plume)).scaled_local(Vector3(0.26,length,0.26))
			flame.position=plume*length*0.5

func sync_shell() -> void:
	if not mount:
		return
	steer_plumes()
	for n in 2:
		var side: String=["L","R"][n]
		var id: String="AIRBRAKE_"+side
		var pose: Transform3D=machine.definitions[id].pose
		var sign_x:=1 if n else -1
		pose.basis=Basis(Vector3.BACK,sign_x*machine.states[id].angle)
		set_pose(id,pose)
		var output: float=[drive.left,drive.right][n]
		exhaust[n].visible=output>250
		var length:=maxf(0.01,output/55000.0)
		var plume: Vector3=Vector3.DOWN if output<=250 else -drive.spool.normalized()
		exhaust[n].basis=Basis(Quaternion(Vector3.DOWN,plume))
		exhaust[n].scale.y=length
		exhaust[n].position=Vector3.DOWN*1.49+plume*length*0.5
		var arm_id: String="ARM_"+side
		if visuals.has(arm_id):
			var arm: Dictionary=machine.states[arm_id]
			var target_angle: float=0.16*drive.opening-0.14*(1.0-leg)
			if not plant.available(): target_angle=arm.angle
			arm.angle=move_toward(arm.angle,target_angle,0.01*machine.factor(arm_id))
			var arm_pose: Transform3D=machine.definitions[arm_id].pose
			arm_pose.basis=Basis(Vector3.RIGHT,arm.angle)
			set_pose(arm_id,arm_pose)

func sensor_ok() -> bool:
	return plant.instruments and machine.factor("SENSOR_HEAD")>0

func height() -> float:
	return clearance(global_position)-stance_m

func mode() -> String:
	if foot_count>0:
		return "LOAD TRANSFER" if drive.lift>0.01*mass*cfg.gravity else "GROUND SUPPORT"
	return "THRUST FLIGHT" if drive.left+drive.right>5 else "BALLISTIC"

func gear_label() -> String:
	return "JAM" if jammed else ("LOW" if legs.crouch else "STAND")

func command(key: String) -> String:
	if key=="CROUCH": key="GEAR"
	if key in ["BRAKE","ASSIST","GEAR","ALT HOLD","ATT HOLD","MANUAL ASSIST"]:
		if not plant.available():
			return "MAIN BUS"
		if key in ["BRAKE","ALT HOLD"]:
			airbrake=not airbrake
		elif key=="GEAR":
			if not contact or legs.phase!="IDLE": return "SUPPORT"
			legs.crouch=not legs.crouch
		else:
			assist=not assist if key!="MANUAL ASSIST" else true
		return ""
	return plant.toggle(key,ground and linear_velocity.length()<0.7)

func snapshot() -> void:
	var obs:=panel.sample(self)
	machine.publish(obs)
	if not plant.instruments:
		return
	obs.mk2={"power":plant.delivered.duplicate(),"demand":plant.requested.duplicate(),
		"drive":drive.last.duplicate(),"energy":drive.ledger.duplicate(),"ledger":ledger.duplicate(),
		"brake":airbrake,"assist":assist,"reason":plant.starved,"support":support.duplicate(true),
		"u_j":plant.last_u,"battery_j":plant.energy,"buffer_j":plant.buffer_j,"ambient_w":plant.ambient_w,
		"motion":("MOVE" if pilot.move.length()>0.02 else "HOVER") if airborne else ("REST" if contact else "FALL")}
	plant.alarms.assign(obs.alarms)
	obs.indications.alert=plant.severity()
	obs.indications.audible=plant.severity(true)

# Close the preceding tick's work balance before sampling new commands.
# This preserves the timing of the motor and battery energy ledgers.
func settle(dt: float, v: Vector3, omega: Vector3) -> void:
	var ke:=0.5*(mass*v.length_squared()+omega.dot(inertia*omega))
	var pe: float=mass*cfg.gravity*to_global(center_of_mass).y
	var stored: float=plant.energy+plant.buffer_j+plant.last_u
	var delta:=0.0
	var actual:=0.0
	if not previous.is_empty():
		actual=(previous.v+v).dot(drive.last.force)*0.5*dt+(previous.w+omega).dot(drive.last.torque)*0.5*dt
		delta=ke+pe+stored-previous.total-(plant.generated-drive.last.env-plant.ambient_w+drive.last.wind_w)*dt
	ledger={"kinetic":ke,"potential":pe,"midpoint_work":actual,"work_difference":actual-drive.last.get("work",0)*dt,
		"unresolved_j":delta,"contact_estimated":contact,"storage":stored}
	previous={"v":v,"w":omega,"total":ke+pe+stored}

func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	legs.observe(self,state)

# Input specifies a heading-relative velocity. Convert the error into a
# requested wrench only. Jolt integrates the actual, power-limited forces.
func flight_input(inv: Basis) -> Vector3:
	var input:=pilot.move
	if not plant.arm or not plant.available() or (foot_count>0 and input.y<=0):
		airborne=false
	elif input.y>0 or (not contact and height()>0.15):
		airborne=true
	if not airborne:
		return Vector3.ZERO
	var target_v:=Basis(Vector3.UP,global_rotation.y)*Vector3(input.x*1.6,
		input.y*(4.5 if input.y>0 else 2.6),input.z*(30 if input.z<0 else 5))
	var error:=target_v-linear_velocity
	var demand: Vector3=inv*(error*Vector3(1.8,2.8,1.8)+Vector3.UP*cfg.gravity)*mass
	var limits:=Machine.vec(cfg.force_n)
	if demand.y<0: limits.y=cfg.down_n
	if demand.z>0: limits.z=cfg.reverse_n
	return (demand/limits).clamp(-Vector3.ONE,Vector3.ONE)

func _physics_process(dt: float) -> void:
	sim_time+=dt
	var inv:=global_basis.inverse()
	var v:=inv*linear_velocity
	var omega:=inv*angular_velocity
	settle(dt,v,omega)
	if applied_fixture!=plant.fixture:
		applied_fixture=plant.fixture
		machine.inject(applied_fixture,sim_time)
		if applied_fixture=="detach" and shapes.has("ARM_R"):
			detach("ARM_R")
	jammed=machine.factor("KNEE_L")==0 or machine.factor("KNEE_R")==0
	if cfg.has("stroke_m"):
		jammed=jammed or machine.factor("KNEE_RL")==0 or machine.factor("KNEE_RR")==0
	var move:=flight_input(inv)
	# Same physics tick: command, leg demand, power allocation, force application.
	var turn:=flight_control.attitude(pilot.turn,inv,omega,assist,sensor_ok() and not ground)
	if drive.bank and drive.bank.rig and drive.bank.rig.stage>=3:
		var commands: Array=drive.bank.rig.flight_command(self,move,turn,omega)
		move=commands[0]
		turn=commands[1]
	var leg_w=legs.plan(self,dt)
	var braking: bool=airbrake or (drive.bank and drive.bank.rig and drive.bank.rig.drag_brake)
	var port: Dictionary=drive.step(dt,v,omega,move,turn.clamp(-Vector3.ONE,Vector3.ONE),braking,leg_w,inv*wind)
	legs.deliver(self,dt)
	sync_shell()
	previous_speed=linear_velocity
	WorldDynamics.apply(self,port)
	if sensor_ok() and absf(port.negative)>500:
		port.negative_active=true
	tick+=1
	if tick%6==0:
		var ack:=plant.acknowledged.duplicate()
		plant._alerts(false,damage)
		if not sensor_ok() and "ALT FAIL" not in plant.alarms:
			plant.alarms.append("ALT FAIL")
		snapshot()
		for code in ack:
			if code in plant.alarms and code not in plant.acknowledged:
				plant.acknowledged.append(code)
		panel.current.indications.audible=plant.severity(true) if plant.instruments else 0
