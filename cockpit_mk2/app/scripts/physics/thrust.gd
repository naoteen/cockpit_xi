extends "res://scripts/physics/propulsion.gd"

var bank # null for the frozen equivalent-thrust model
var requested_wrench := {}
var delivered_wrench := {}
var spool:=Vector3.ZERO
var arms: Array[Vector3]=[]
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
	super(plant)
	for id in ["THR_L","THR_R"]:
		# Equivalent resultant of a ducted bank, at its lateral station in the COM plane.
		arms.append(Vector3(power.machine.definitions[id].pose.origin.x,0,0))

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
	if bank and bank.rig and bank.rig.stage>=2:
		trim+=Vector3(command.x,0,command.z)
		command=Vector3.UP*maxf(0,command.y)
		spool=Vector3.UP*spool.y
	if ground_lock:
		# Shut the lateral valves immediately, including residual spool on touchdown.
		steering=Vector3.ZERO
		moment=Vector3.ZERO
		turn=Vector3.ZERO
		spool=Vector3.UP*spool.y if command.y>0 else Vector3.ZERO
	requested_wrench = {"force_n":command+trim,"torque_nm":turn*Machine.vec(cfg.torque_nm)}
	var tau: float=cfg.get("launch_tau_s",cfg.thrust_tau_s) if ground_lock and command.y>0 else cfg.thrust_tau_s
	var response:=1.0-exp(-dt/tau)
	steering=steering.lerp(trim,response)
	spool=spool.lerp(command,response)
	moment=moment.lerp(turn*Machine.vec(cfg.torque_nm),response)
	# Limit before computing power and heat. Neither tilt nor residual
	# spool may bypass the common world-up budget of both propulsion banks.
	spool=limit_up(spool,upward_limit_n)
	requested_lift=command.y
	if bank:
		bank.begin()
		if not power.arm or not power.available(): bank.limits.append("OFF")
		elif ground_lock: bank.limits.append("GROUND")
		if spool.dot(local_up)>=upward_limit_n-0.01: bank.limits.append("UP_LIMIT")
	var main_command:=spool
	if bank and bank.cone:
		main_command.y=bank.cone.prepare(bank,self,dt)
	var ports: Array=[]
	var thrust_w:=0.0
	var move_plate:=Vector2.ZERO
	for n in 2:
		var side: String=["L","R"][n]
		var demand: Vector3 = main_command*0.5
		if not bank: demand *= a.factor("THR_"+side)
		var port: Dictionary = bank.main_port(self,n,demand,v,omega) if bank else jet(demand,arms[n],v,omega)
		ports.append(port)
		thrust_w+=port.w
		var plate: String="AIRBRAKE_"+side
		var rate: float=a.definitions[plate].joint[2]/1.35*a.factor(plate)
		move_plate[n]=move_toward(brake_angles[n],float(brake),dt*rate)-brake_angles[n]
	# Equivalent wrench of opposing gimballed ports. Attitude uses
	# the common flow first, at an effective four metre moment arm.
	var authority: float=a.factor("ATT_ACT")
	if own_aero and not bank:
		authority*=0.5*(a.factor("KNEE_L")+a.factor("KNEE_R"))
		if cfg.has("stroke_m"): authority=0.5*authority+0.25*a.factor("ATT_ACT")*(a.factor("KNEE_RL")+a.factor("KNEE_RR"))
	var capacity: float=cfg.fcs_n*authority
	var couple:=moment.limit_length(4.0*capacity)
	var vector:=steering.limit_length(maxf(0,capacity-couple.length()/4.0))
	vector=limit_up(vector,maxf(0,upward_limit_n-maxf(0,spool.dot(local_up))))
	if bank:
		if not couple.is_equal_approx(moment) or not vector.is_equal_approx(steering):
			bank.limits.append("FCS")
		if authority<1:
			var state: Dictionary = a.states.ATT_ACT
			bank.limits.append("ATT_ACT/"+("THERMAL" if state.thermal<1 else state.condition))
	var attitude: Dictionary = bank.attitude_port(self,vector,couple,v,omega) if bank else jet(vector,Vector3.ZERO,v,omega,couple)
	var loads := {"thrust":thrust_w,"attitude":attitude.w,"brake":move_plate.abs().dot(Vector2.ONE)*3400/dt,"legs":leg_total}
	if bank and bank.rig: loads.joints = bank.rig.requested_w
	power.allocate(dt,loads)
	if bank and bank.rig: bank.rig.deliver(power.ratio("joints"),dt)
	if bank: bank.supply(power)
	if bank and bank.cone: bank.cone.record(bank,self,dt)
	var ratio: float=power.ratio("thrust")
	left=ports[0].force.length()*ratio
	right=ports[1].force.length()*ratio
	lift=(ports[0].force.y+ports[1].force.y)*ratio
	var delivered: Dictionary=power.delivered
	var heat:={"GEN":delivered.starter+delivered.avionics,"BAT":power.battery_heat,"RADIATOR":delivered.pump}
	if delivered.has("isolation"):
		heat.AIRBRAKE_L=delivered.isolation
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
	delivered_wrench = {"force_n":f,"torque_nm":torque}
	# Non-regenerative servo losses return to the common actuator heat node.
	if bank and bank.rig: heat.ATT_ACT+=delivered.joints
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
		# A damaged test panel loses effective area even when stuck open.
		var effect:float=a.factor(plate) if a.states[plate].cause=="ECHO" else 1.0
		opening+=brake_angles[n]*0.5*effect
		heat[plate]=heat.get(plate,0.0)+absf(delta)*3400/dt
		# 70% nominal leg actuator work, unresolved contact goes to the contact ledger.
		heat["KNEE_"+side]=legs[n]*power.ratio("legs")*0.30
	if legs is Vector4:
		heat.KNEE_RL=legs.z*power.ratio("legs")*0.30
		heat.KNEE_RR=legs.w*power.ratio("legs")*0.30
	# MS has no lifting surfaces. The body and brake plates oppose the
	# full relative wind, including sideways motion during a jump.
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
		"beam_w":power.beam_w,"fcs_n":attitude.force*power.ratio("attitude"),"fcs_w":delivered.attitude,
		"fcs_nm":attitude.torque*power.ratio("attitude"),"request_n":command.length()+trim.length(),"leg_work_est":delivered.legs*0.70}
	for key in ["work","heat","env","negative","air_w","beam_w","residual","leg_work_est"]:
		ledger[key]=ledger.get(key,0.0)+last[key]*dt
	for key in ["source","ambient","consumed"]:
		ledger[key]=ledger.get(key,0.0)+dt*(power.generated if key=="source" else (power.ambient_w if key=="ambient" else power.load_w))
	return last
