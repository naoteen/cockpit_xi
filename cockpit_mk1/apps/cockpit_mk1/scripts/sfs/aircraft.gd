extends "res://scripts/physics/mk2.gd"
const Propulsion=preload("res://scripts/sfs/drive.gd")
var throttle:=0.0
var speed_mode:=true
var speed_set:=0.0
var thrust_request:=0.0
var wheel_force:=Vector3.ZERO
var wheel_speed:=0.0
var stopping:=false
var collective:=0.0
var hover:=false
var wing_target:=1.0
var trim_pitch:=0.0
var translation_request:=Vector3.ZERO
var maneuvering:=false
var turn_request:=Vector3.ZERO
var side_up:=0.0
var wing_up:=0.0
var fan_up:=0.0
var regime:="LOW SPEED"
var fault_name:=""
var contact_load:=0.0
var cargo:="EMPTY"
var gear_ids:=["GEAR_L","GEAR_R","GEAR_N"]
var skin
var sfs:=true
var airborne_hold:=false

func _ready() -> void:
	machine.load_frame("res://config/airframes/sfs.json")
	cfg=JSON.parse_string(FileAccess.get_file_as_string("res://config/systems/sfs_drive.json"))
	plant=EnginePlant.new(cfg)
	plant.machine=machine
	drive=Propulsion.new(plant)
	set_properties()
	if "--loaded" in OS.get_cmdline_user_args(): install_load()
	cfg.mass_kg=mass
	cfg.inertia_kg_m2=[inertia.x,inertia.y,inertia.z]
	gravity_scale=cfg.gravity/ProjectSettings.get_setting("physics/3d/default_gravity")
	linear_damp_mode=DAMP_MODE_REPLACE
	angular_damp_mode=DAMP_MODE_REPLACE
	can_sleep=false
	max_contacts_reported=32
	physics_material_override=PhysicsMaterial.new()
	physics_material_override.friction=0.0
	stance_m=machine.spec.stance_m
	position.y=stance_m+0.04
	for id in machine.definitions:
		var d: Dictionary=machine.definitions[id]
		if d.kind in ["internal","brake"]: continue
		shapes[id]=_box(d.pose.origin,d.box)
		if d.kind=="gear": feet.append(shapes[id])
	snapshot()

func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	var touched: Dictionary={}
	hull_contact=false
	for i in state.get_contact_count():
		var col=shape_owner_get_owner(shape_find_owner(state.get_contact_local_shape(i)))
		if col in feet and state.get_contact_local_normal(i).y>0.6:
			touched[col]=true
		elif col not in feet and not (col==shapes.DECK and cargo=="STAGED"):
			hull_contact=true
	contact=state.get_contact_count()>0
	foot_count=touched.size()
	ground=foot_count>=2 and leg>0.98 and absf(state.linear_velocity.y)<0.55
	if hull_contact or (contact and previous_speed.y< -6): damage=true

func mode() -> String:
	if hull_contact: return "CONTACT"
	if ground: return "GROUND"
	if plant.thermal>=2 or machine.factor("THR_L")<0.99 or plant.starved!="": return "DEGRADED"
	return regime

func command(key: String) -> String:
	match key:
		"GEAR","CROUCH": return gear(1.0-target)
		"ALT HOLD","BRAKE","ATT HOLD","ASSIST","MANUAL ASSIST","HOVER","SPEED","IDLE","TRIM+","TRIM-","REVERSE":
			if not plant.available(): return "MAIN BUS"
			match key:
				"ALT HOLD","BRAKE":
					airbrake=not airbrake
					if airbrake and speed_mode:
						throttle=0
						stopping=true
				"SPEED":
					speed_mode=not speed_mode
					if speed_mode:
						throttle=pow(clampf((linear_velocity-wind).length()/cfg.speed_max_mps,0,1),1.0/1.8)
					else:
						throttle=drive.manual_lever(drive.forward)
					stopping=false
				"ATT HOLD","ASSIST": assist=not assist
				"MANUAL ASSIST":
					assist=true
					trim_pitch=0
				"HOVER":
					if not plant.arm: return "ARM"
					if not sensor_ok(): return "ALT FAIL"
					hover=not hover
					stopping=false
				"IDLE":
					throttle=0
					speed_mode=false
				"REVERSE":
					if not plant.arm: return "ARM"
					speed_mode=false
					throttle=0 if throttle<0 else -1
				"TRIM+": trim_pitch=minf(0.15,trim_pitch+0.01)
				"TRIM-": trim_pitch=maxf(-0.15,trim_pitch-0.01)
			return ""
	return plant.toggle(key,ground and linear_velocity.length()<0.7)

func speed_control(relative: Vector3) -> void:
	speed_set=cfg.speed_max_mps*pow(maxf(0,throttle),1.8)
	if not speed_mode:
		thrust_request=drive.main_request(throttle)
		return
	var speed: float=relative.length()
	var drag: float=(cfg.drag+leg*cfg.gear_drag)*speed*speed+cfg.induced*absf(wing_up)
	var demand: float=drag+mass*cfg.speed_gain*(speed_set-speed)
	if airbrake: demand=-cfg.reverse_n
	if speed_set==0:
		# Stop on the ground reference, even with wind. Blend out
		# reverse thrust before the translation jets take over.
		var axial: float=-(global_basis.inverse()*linear_velocity).z
		demand=-cfg.reverse_n*smoothstep(4.0,12.0,axial)
		if stopping and not contact and sensor_ok() and not hover:
			hover=true
			airborne_hold=true
		if not contact: stopping=false
	thrust_request=clampf(demand,-cfg.reverse_n,cfg.forward_n)

func roll_on_ground(dt: float) -> void:
	wheel_force=Vector3.ZERO
	wheel_speed=0.0
	if foot_count==0 or hull_contact: return
	var forward:=(-global_basis.z).slide(Vector3.UP).normalized()
	var lateral:=forward.cross(Vector3.UP)
	wheel_speed=linear_velocity.dot(forward)
	var side_speed:=linear_velocity.dot(lateral)
	var load:=contact_load
	if not ground and foot_count<2: load*=0.5
	var rolling: float=cfg.wheel_brake if airbrake else cfg.roll_resistance
	var drag:=clampf(-wheel_speed*mass/dt,-load*rolling,load*rolling)
	var grip:=clampf(-side_speed*mass/dt,-load*cfg.wheel_grip,load*cfg.wheel_grip)
	wheel_force=forward*drag+lateral*grip
	apply_central_force(wheel_force)
	drive.last.wheel_n=wheel_force
	drive.last.wheel_loss_w=-wheel_force.dot(linear_velocity)

func translate_request() -> void:
	translation_request=Vector3.ZERO
	var horizontal:=Vector3(linear_velocity.x,0,linear_velocity.z)
	var stick:=Vector3(pilot.move.x,0,pilot.move.z).limit_length(1)
	maneuvering=online() and not contact and is_zero_approx(throttle) and horizontal.length()<cfg.translation_mps*2.0 and (hover or not stick.is_zero_approx())
	if not maneuvering:
		if not contact and (horizontal.length()>3.5 or (speed_mode and speed_set==0)):
			var local: Vector3=global_basis.inverse()*horizontal
			if speed_mode and speed_set==0:
				translation_request.z=clampf(-local.z*mass*1.6,-cfg.translation_n,cfg.translation_n)*(1.0-smoothstep(5.0,12.0,horizontal.length()))
			var cross: float=local.x
			var blend: float=drive.aero_blend(horizontal.length())
			translation_request.x=clampf(-cross*mass*2.8,-cfg.translation_n,cfg.translation_n)*(1-blend)
			translation_request=translation_request.limit_length(cfg.translation_n)
		return
	# Command a heading-relative groundspeed, keeping inertia and the
	# load-dependent acceleration limit. The nozzles stay in the body plane.
	var target_v: Vector3=Basis(Vector3.UP,global_rotation.y)*stick*cfg.translation_mps
	var request: Vector3=global_basis.inverse()*(target_v-horizontal)*cfg.translation_gain*mass
	request.y=0
	translation_request=request.limit_length(cfg.translation_n)

func begin_level() -> void:
	super.begin_level()
	if leveling:
		throttle=0
		trim_pitch=0
		hover=true
		stopping=true

func controls(dt: float,inv: Basis,v: Vector3,w: Vector3) -> void:
	if not online():
		stopping=false
		thrust_request=0
		speed_set=0
		translation_request=Vector3.ZERO
		maneuvering=false
		throttle=0
		collective=0
		hover=false
		turn_request=Vector3.ZERO
		airborne_hold=false
		return
	if not sensor_ok(): hover=false
	if not is_zero_approx(pilot.throttle_axis) and not airbrake:
		stopping=speed_mode and pilot.throttle_axis<0
		throttle=clampf(maxf(0,throttle)+pilot.throttle_axis*dt*cfg.throttle_rate,0,1)
	var relative:=v-inv*wind
	speed_control(relative)
	translate_request()
	var axial:=maxf(0,-relative.z)
	var blend: float=drive.aero_blend(axial)
	var desired:=Vector3(trim_pitch+pilot.turn.x*0.32,pilot.turn.y*0.42,pilot.turn.z*0.50)
	var speed:=relative.length()
	var moving:=smoothstep(3.5,10.0,speed)
	var yaw_limit: float=(cfg.translation_n/mass+cfg.gravity*0.16+blend*20.0)/maxf(1,speed)
	yaw_limit*=lerpf(0.62,1.0,smoothstep(22.0,42.0,speed))
	desired.y=clampf(desired.y,-lerpf(0.42,yaw_limit,moving),lerpf(0.42,yaw_limit,moving))
	var accel:=desired*2.0-w*1.6
	if not assist and moving>0 and not contact:
		accel.y=(desired.y-w.y)*2.8
	if assist:
		var up:=inv*Vector3.UP
		var error:=Vector3.UP.cross(up)
		# In a bank the lift itself turns the velocity vector. Track that
		# turn about world vertical, preserving pitch and roll control.
		var rate: float=blend*cfg.gravity*up.x/(maxf(25,axial)*maxf(0.55,up.y))
		var bank:=clampf(desired.z+pilot.turn.y*moving*0.32,-0.76,0.76)
		var heading_rate:=blend*w.y/maxf(0.55,up.y)
		accel=(error+Vector3(desired.x,0,bank))*5.0-(w-up*heading_rate)*3.6
		accel.y=(desired.y*(1.0-0.42*blend)+up.y*rate-w.y)*2.8
	if leveling: accel=level_error(inv)*6.0-w*4.0
	var limit:=Machine.vec(cfg.torque_nm)
	turn_request=(accel*inertia).clamp(-limit,limit)
	var weight: float=mass*cfg.gravity
	# Schedule incidence against dynamic pressure. Physical travel uses bus power.
	var trim: float=lerpf(0.91,0.78,smoothstep(65.0,140.0,axial))*weight/(cfg.wing_k*maxf(1,axial*axial))
	wing_target=clampf(trim,0.0,0.86)
	if contact and not airborne_hold:
		wing_target=0.32
		if pilot.turn.x>0.0:
			wing_target+=0.85*pilot.turn.x
	if hover:
		if pilot.move.y>0 or not contact: airborne_hold=true
		if contact and pilot.move.y<=0: airborne_hold=false
		var rate:=pilot.move.y*(6.0 if pilot.move.y>0 else 2.1)
		var required:=weight+mass*(rate-linear_velocity.y)*1.65-wing_up-side_up
		collective=clampf(required/(cfg.lift_n*maxf(0.35,global_basis.y.y)),0,1) if airborne_hold else 0.0
	else:
		collective=clampf(collective+pilot.move.y*dt*0.36,0,1)

func classify() -> void:
	wing_up=global_basis.y.dot(Vector3.UP)*drive.aero.wing.y+global_basis.z.y*drive.aero.wing.z+global_basis.x.y*drive.aero.wing.x
	side_up=(global_basis*drive.aero.side).y
	fan_up=global_basis.y.y*drive.lift
	contact_load=maxf(0,mass*cfg.gravity-fan_up-wing_up-side_up) if contact else 0.0
	var fraction: float=wing_up/(mass*cfg.gravity)
	var limits: Array=cfg.thresholds
	if fraction>limits[3] or (regime=="CRUISE" and fraction>limits[2]):
		regime="CRUISE" if drive.forward>500 else "GLIDE"
	elif fraction>limits[1] or (regime=="TRANSITION" and fraction>limits[0]):
		regime="TRANSITION"
	else:
		regime="HOVER" if fan_up>mass*cfg.gravity*0.75 and drive.aero.speed<5 else "LOW SPEED"

func build_shell(root: Node3D) -> void:
	mount=root
	if cargo=="BALLAST": ballast_mesh()
	skin=preload("res://scripts/sfs/shell.gd").new(root,self)

func snapshot() -> void:
	var obs:=panel.sample(self)
	panel._read("airspeed",(linear_velocity-wind).length(),"m/s",plant.instruments)
	machine.publish(obs)
	if not plant.instruments: return
	obs.sfs={"cargo":cargo,"mount_n":mount_n,"throttle":throttle,"collective":collective,"power":plant.delivered.duplicate(),
		"request":plant.requested.duplicate(),"drive":drive.last.duplicate(),"energy":drive.ledger.duplicate(),
		"assist":assist,"hover":hover,"trim":trim_pitch,"wing_n":wing_up,"side_up_n":side_up,"fan_n":fan_up,"ground_n":contact_load,
		"body_velocity_mps":global_basis.inverse()*linear_velocity,"maneuver":maneuvering,"vector_n":drive.last.vector_n,"speed_mode":speed_mode,"speed_set":speed_set,"thrust_set":thrust_request,"weight_n":mass*cfg.gravity,"fwd_n":drive.forward,"tas":(linear_velocity-wind).length(),
		"brake":airbrake,"opening":drive.opening,"reason":plant.starved,"torque":turn_request,"max_nm":Machine.vec(cfg.torque_nm)}
	plant.alarms.assign(obs.alarms)
	obs.indications.alert=plant.severity()
	obs.indications.audible=plant.severity(true)

func inject(name: String) -> void:
	if name=="brake":
		machine.failure("AIRBRAKE_L","fixture","JAMMED",sim_time)
	elif name=="gear":
		machine.failure("GEAR_L","fixture","JAMMED",sim_time)
	elif name in ["pump","supply","sensor","thrust"]:
		machine.inject(name,sim_time)
		if name=="supply" and machine.states.GEN.condition=="DEGRADED":
			machine.states.GEN.integrity=cfg.emergency_w/cfg.generator_w

func _physics_process(dt: float) -> void:
	sim_time+=dt
	var inv:=global_basis.inverse()
	var v:=inv*linear_velocity
	var w:=inv*angular_velocity
	settle(dt,v,w)
	if applied_fixture!=plant.fixture:
		applied_fixture=plant.fixture
		inject(applied_fixture)
	jammed=machine.factor("GEAR_L")==0
	controls(dt,inv,v,w)
	drive.advance(self,dt,v,w,inv*wind)
	var port: Dictionary=drive.last
	for id in gear_ids:
		shapes[id].position.y=machine.definitions[id].pose.origin.y+(1-leg)*machine.spec.gear_m
	classify()
	roll_on_ground(dt)
	monitor_mount(dt)
	if skin: skin.update(self)
	previous_speed=linear_velocity
	Motion.apply(self,port)
	tick+=1
	if tick%6==0:
		var ack:=plant.acknowledged.duplicate()
		plant.gear_warning=sensor_ok() and leg<0.99 and height()<9 and linear_velocity.y< -0.15
		plant._alerts(jammed,damage)
		if mount_alert: plant.alarms.append("CLAMP LOAD")
		if maxf(absf(position.x),absf(position.z))>1700: plant.alarms.append("RANGE EDGE")
		if not sensor_ok() and "ALT FAIL" not in plant.alarms: plant.alarms.append("ALT FAIL")
		snapshot()
		for code in ack:
			if code in plant.alarms and code not in plant.acknowledged: plant.acknowledged.append(code)
		panel.current.indications.audible=plant.severity(true) if plant.instruments else 0

func cycle_fault() -> void:
	var faults:=["supply","pump","brake","sensor","thrust","gear"]
	var index:=faults.find(fault_name)
	fault_name=faults[(index+1)%faults.size()]
	inject(fault_name)

func gear_label() -> String:
	if jammed: return "JAM"
	if leg==target: return "DOWN" if leg==1 else "UP"
	if not plant.gear_power: return "STOP"
	return "EXT" if target>leg else "RET"

var mount_n:=0.0
var payload_mass:=0.0
var mount_alert:=false
func composite(other,offset: Vector3,axes:=Basis.IDENTITY) -> Dictionary:
	var assembly=Machine.new()
	for src in [machine,other]:
		for id in src.definitions:
			if not src.states[id].attached: continue
			var part: Dictionary=src.definitions[id]
			var basis: Basis=axes if src==other else Basis.IDENTITY
			var pos: Vector3=basis*part.pose.origin+(offset if src==other else Vector3.ZERO)
			assembly.add_part(("LOAD_" if src==other else "")+id,"",pos,part.mass_kg,part.box,part.kind,part.com,[],basis*part.pose.basis)
	return assembly.properties()

func assign_load(props: Dictionary) -> void:
	payload_mass=props.mass-machine.properties().mass
	mass=props.mass
	inertia=props.diag
	center_of_mass=props.com
	cfg.mass_kg=mass
	cfg.inertia_kg_m2=[inertia.x,inertia.y,inertia.z]
	previous.clear()

func install_load() -> void:
	var weight:=Machine.new()
	var dims:=Machine.vec(machine.spec.payload_size)
	var at: Vector3=Vector3.UP*(machine.spec.deck_y+dims.y/2)
	weight.add_part("TEST","",Vector3.ZERO,machine.spec.payload_kg,dims)
	assign_load(composite(weight,at))
	shapes["TEST"]=_box(at,dims)
	cargo="BALLAST"

func monitor_mount(dt: float) -> void:
	if payload_mass==0: return
	mount_n=payload_mass*((linear_velocity-previous_speed)/dt+Vector3.UP*cfg.gravity).length()/(4 if cargo=="MS LOCK" else 2)
	mount_alert=mount_n>machine.spec.limit_n

func ballast_mesh() -> void:
	var dims:=Machine.vec(machine.spec.payload_size)
	for n in 3:
		var mesh:=MeshInstance3D.new()
		var section:=BoxMesh.new()
		section.size=dims*Vector3(1,0.324,1)
		var mat:=StandardMaterial3D.new()
		mat.albedo_color=Color("bf8131" if n==1 else "364657")
		section.material=mat
		mesh.mesh=section
		mount.add_child(mesh)
		mesh.position=shapes.TEST.position+Vector3.UP*(n-1)*dims.y/3
