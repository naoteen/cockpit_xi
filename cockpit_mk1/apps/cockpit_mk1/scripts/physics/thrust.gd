extends RefCounted
const Machine=preload("res://scripts/machines/assembly.gd")
var power
var cfg: Dictionary
var spool:=Vector3.ZERO
var steering:=Vector3.ZERO
var moment:=Vector3.ZERO
var arms: Array[Vector3]=[]
var opening:=0.0
var left:=0.0
var right:=0.0
var lift:=0.0
var requested_lift:=0.0
var rated_lift: float
var last: Dictionary={}
var brake_angles:=[0.0,0.0]
var ledger:={}
# Heavy MS flight envelope, expressed in body coordinates. Unrestricted by default.
var ground_lock:=false
var recovery_force:=Vector3.ZERO
var local_up:=Vector3.UP
var upward_limit_n:=INF

func limit_up(force: Vector3, available_n: float) -> Vector3:
	var upward:=force.dot(local_up)
	return force*(available_n/upward) if upward>available_n else force

static func settings() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://config/systems/thruster_drive.json"))

func _init(plant) -> void:
	power=plant
	cfg=power.cfg
	rated_lift=cfg.lift_n if cfg.has("lift_n") else cfg.force_n[1]
	for id in ["THR_L","THR_R"]:
		# Equivalent resultant of a ducted bank, at its lateral station in the COM plane.
		arms.append(Vector3(power.machine.definitions[id].pose.origin.x,0,0))

func jet(force: Vector3, lever: Vector3, v: Vector3, omega: Vector3, torque:=Vector3.ZERO) -> Dictionary:
	var work:=force.dot(v+omega.cross(lever))+torque.dot(omega)
	var fixed: float=cfg.overhead*force.length()+torque.length()*cfg.overhead/4.0
	var watts: float=fixed+maxf(0,work)/cfg.conversion
	var heat:=0.28*fixed+0.42*(watts-fixed-maxf(0,work))+0.16*maxf(0,-work)
	return {"force":force,"torque":lever.cross(force)+torque,"w":watts,"work":work,"heat":heat,"env":watts-work-heat}

static func apply(body: RigidBody3D, port: Dictionary) -> void:
	body.apply_central_force(body.global_basis*port.force)
	body.apply_torque(body.global_basis*port.torque)

func step(dt: float,v: Vector3,omega: Vector3,move: Vector3,turn: Vector3,brake: bool,legs: Variant=Vector2.ZERO,wind:=Vector3.ZERO, own_aero:=true) -> Dictionary:
	var a=power.machine
	var leg_total: float=legs.x+legs.y
	if legs is Vector4: leg_total+=legs.z+legs.w
	var command: Vector3=move*Machine.vec(cfg.force_n)
	if move.y<0:
		command.y=move.y*cfg.down_n
	var trim:=Vector3.ZERO
	if own_aero:
		# Backpack nozzle plane is fixed in roll. Only leg jets can
		# strafe, push down or reverse. The separate SFS rig has its own axes.
		trim=Vector3(command.x,minf(0,command.y),maxf(0,move.z)*cfg.reverse_n)
		command=Vector3(0,maxf(0,command.y),minf(0,command.z)).limit_length(rated_lift)
	if not recovery_force.is_zero_approx():
		# Emergency braking uses the gimballed main bank, with lift taking priority.
		command=recovery_force
		trim=Vector3.ZERO
	if not power.arm or not power.available():
		command=Vector3.ZERO
		turn=Vector3.ZERO
		spool=Vector3.ZERO
		moment=Vector3.ZERO
		steering=Vector3.ZERO
		trim=Vector3.ZERO
	if ground_lock:
		# Shut the lateral valves immediately, including residual spool on touchdown.
		steering=Vector3.ZERO
		moment=Vector3.ZERO
		turn=Vector3.ZERO
		spool=Vector3.UP*spool.y if command.y>0 else Vector3.ZERO
	var tau: float=cfg.get("launch_tau_s",cfg.thrust_tau_s) if ground_lock and command.y>0 else cfg.thrust_tau_s
	var response:=1.0-exp(-dt/tau)
	steering=steering.lerp(trim,response)
	spool=spool.lerp(command,response)
	moment=moment.lerp(turn*Machine.vec(cfg.torque_nm),response)
	# Limit before computing power and heat. Neither tilt nor residual
	# spool may bypass the common world-up budget of both propulsion banks.
	spool=limit_up(spool,upward_limit_n)
	requested_lift=command.y
	var ports: Array=[]
	var thrust_w:=0.0
	var move_plate:=Vector2.ZERO
	for n in 2:
		var side: String=["L","R"][n]
		var port:=jet(spool*0.5*a.factor("THR_"+side),arms[n],v,omega)
		ports.append(port)
		thrust_w+=port.w
		var plate: String="AIRBRAKE_"+side
		var rate: float=a.definitions[plate].joint[2]/1.35*a.factor(plate)
		move_plate[n]=move_toward(brake_angles[n],float(brake),dt*rate)-brake_angles[n]
	# Equivalent wrench of opposing gimballed ports. Attitude uses
	# the common flow first, at an effective four metre moment arm.
	var authority: float=a.factor("ATT_ACT")
	if own_aero:
		authority*=0.5*(a.factor("KNEE_L")+a.factor("KNEE_R"))
		if cfg.has("stroke_m"): authority=0.5*authority+0.25*a.factor("ATT_ACT")*(a.factor("KNEE_RL")+a.factor("KNEE_RR"))
	var capacity: float=cfg.fcs_n*authority
	var couple:=moment.limit_length(4.0*capacity)
	var vector:=steering.limit_length(maxf(0,capacity-couple.length()/4.0))
	vector=limit_up(vector,maxf(0,upward_limit_n-maxf(0,spool.dot(local_up))))
	var attitude:=jet(vector,Vector3.ZERO,v,omega,couple)
	power.allocate(dt,{"thrust":thrust_w,"attitude":attitude.w,"brake":move_plate.abs().dot(Vector2.ONE)*3400/dt,"legs":leg_total})
	var ratio: float=power.ratio("thrust")
	left=ports[0].force.length()*ratio
	right=ports[1].force.length()*ratio
	lift=(ports[0].force.y+ports[1].force.y)*ratio
	var delivered: Dictionary=power.delivered
	var heat:={"GEN":delivered.starter+delivered.avionics,"BAT":power.battery_heat,"RADIATOR":delivered.pump}
	var work:=0.0
	var env: float=power.beam_w
	var neg:=0.0
	var f:=Vector3.ZERO
	var torque:=Vector3.ZERO
	ports.append(attitude)
	for n in 3:
		var port: Dictionary=ports[n]
		var scale: float=power.ratio("attitude") if n==2 else ratio
		f+=port.force*scale
		torque+=port.torque*scale
		work+=port.work*scale
		neg+=maxf(0,-port.work)*scale
		env+=port.env*scale
		heat[["THR_L","THR_R","ATT_ACT"][n]]=port.heat*scale
	var relative:=v-wind if own_aero else Vector3.ZERO
	var k: float=cfg.drag
	opening=0
	for n in 2:
		var side: String=["L","R"][n]
		var plate: String="AIRBRAKE_"+side
		var delta: float=move_plate[n]*power.ratio("brake")
		brake_angles[n]+=delta
		if not a.states[plate].attached:
			brake_angles[n]=0
		a.states[plate].angle=brake_angles[n]*1.35
		a.states[plate].rate=delta*1.35/dt
		opening+=brake_angles[n]*0.5
		heat[plate]=absf(delta)*3400/dt
		# 70% nominal leg actuator work, unresolved contact goes to the contact ledger.
		heat["KNEE_"+side]=legs[n]*power.ratio("legs")*0.30
	if legs is Vector4:
		heat.KNEE_RL=legs.z*power.ratio("legs")*0.30
		heat.KNEE_RR=legs.w*power.ratio("legs")*0.30
	var drag: Vector3=-(k+opening*cfg.brake)*relative.length()*relative
	var lost: float=(k+opening*cfg.brake)*pow(relative.length(),3)
	heat.RADIATOR+=lost*0.012
	env+=lost*0.988
	var total:=0.0
	for node in heat:
		total+=heat[node]
	power.exchange(heat,dt)
	var residual: float=power.generated+(power.discharge-power.charge)+power.battery_heat-delivered.dummy-total-env-work+lost-delivered.legs*0.70
	last={"force":f+drag,"torque":torque,"work":work+drag.dot(v),"negative":neg,"brake":opening,
		"air_w":lost,"body_drag_w":k*pow(relative.length(),3),"wind_w":drag.dot(wind),
		"heat":total,"env":env,"residual":residual,"left":left,"right":right,
		"beam_w":power.beam_w,"fcs_n":vector*power.ratio("attitude"),"fcs_w":delivered.attitude,
		"fcs_nm":couple*power.ratio("attitude"),"request_n":command.length()+trim.length(),"leg_work_est":delivered.legs*0.70}
	for key in ["work","heat","env","negative","air_w","beam_w","residual","leg_work_est"]:
		ledger[key]=ledger.get(key,0.0)+last[key]*dt
	for key in ["source","ambient","consumed"]:
		ledger[key]=ledger.get(key,0.0)+dt*(power.generated if key=="source" else (power.ambient_w if key=="ambient" else power.load_w))
	return last
