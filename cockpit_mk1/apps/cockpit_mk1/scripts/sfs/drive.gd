extends "res://scripts/physics/thrust.gd"

var lift_spool:=0.0
var cruise_spool:=0.0
var fan_w:=0.0
var cruise_w:=0.0
var forward:=0.0
var incidence:=0.32
var surface:=Vector3.ZERO
var surface_nm:=Vector3.ZERO
var ports: Array=[]
var aero: Dictionary={}

func aero_blend(speed: float) -> float:
	return smoothstep(cfg.fin_start_mps,cfg.fin_full_mps,speed)

func air(relative: Vector3,gear: float,omega:=Vector3.ZERO) -> Dictionary:
	var speed:=relative.length()
	var axis:=relative.normalized()
	var angle:=atan2(-relative.y,maxf(0.01,-relative.z))
	var q:=pow(maxf(0,-relative.z),2)
	var stall: float=1.0/(1+pow(angle/cfg.stall_rad,4))
	var coefficient:=clampf(incidence+angle*3.0,-1.25,1.25)*stall
	var wing: Vector3=(Vector3.UP-axis*axis.y)*q*cfg.wing_k*coefficient
	var profile: float=q*cfg.wing_k*(0.09*coefficient*coefficient+0.15*(1.0-stall))
	var body: Vector3=-axis*((cfg.drag+gear*cfg.gear_drag)*speed*speed+cfg.induced*wing.length()+profile)
	var drag: Vector3=-axis*cfg.brake*opening*speed*speed
	# Side area at the COM and a passive empennage aft. Use the wind at
	# the tail, including body rates, so the force + moment dissipate energy.
	var tail_arm: Vector3=Vector3.BACK*cfg.tail_arm_m
	var flow:=relative+omega.cross(tail_arm)
	var response:=speed*aero_blend(speed)
	var cap:=maxf(0.01,speed*cfg.crossflow_limit)
	var side: Vector3=-Vector3.RIGHT*cfg.side_k*response*cap*tanh(relative.x/cap)
	var tail:=Vector3(-cfg.fin_yaw_k*tanh(flow.x/cap),-cfg.fin_pitch_k*tanh(flow.y/cap),0)*response*cap
	var tail_moment:=tail_arm.cross(tail)
	# Symmetric centre of pressure. Differential spoilers create a yaw moment.
	var lever: float=power.machine.definitions.AIRBRAKE_R.pose.origin.x
	var yaw: Vector3=Vector3.RIGHT.cross(-axis)*lever*(brake_angles[1]-brake_angles[0])*0.5*cfg.brake*speed*speed
	return {"wing":wing,"body":body,"brake":drag,"side":side+tail,"moment":yaw+tail_moment,"tail_moment":tail_moment,
		"stall":stall,"beta":asin(clampf(axis.x,-1,1)),"alpha":angle,"speed":speed}

func main_request(lever: float) -> float:
	if lever<0: return lever*cfg.reverse_n
	# Fine control for the approach, smooth transition to full cruise thrust.
	return lever*cfg.taxi_curve_n+(cfg.forward_n-cfg.taxi_curve_n)*smoothstep(cfg.high_thrust_at,1.0,lever)

func manual_lever(force_n: float) -> float:
	if force_n<0: return clampf(force_n/cfg.reverse_n,-1,0)
	var low:=0.0
	var high:=1.0
	for i in 16:
		var middle:=(low+high)*0.5
		if main_request(middle)<force_n: low=middle
		else: high=middle
	return low

func advance(body,dt: float,v: Vector3,w: Vector3,wind_local: Vector3) -> void:
	var m=power.machine
	var enabled: bool=power.arm and power.available()
	var demand: float=body.collective*rated_lift if enabled else 0.0
	requested_lift=demand
	var main: float=body.thrust_request if enabled else 0.0
	lift_spool=lerpf(lift_spool,demand,1-exp(-dt/cfg.tau_lift))
	cruise_spool=lerpf(cruise_spool,main,1-exp(-dt/cfg.tau_cruise))
	# Powered surfaces take over as dynamic pressure builds.
	var relative:=v-wind_local
	var q:=pow(maxf(0,-relative.z),2)
	var effectiveness: float=q/(1+pow(atan2(-relative.y,maxf(0.01,-relative.z))/cfg.stall_rad,4))
	var capacity:=Machine.vec(cfg.surface_nm_per_mps2)*effectiveness
	var share:=aero_blend(maxf(0,-relative.z))
	var command: Vector3=body.turn_request if enabled else Vector3.ZERO
	var deflection:=((command*share)/(capacity+Vector3.ONE)).clamp(-Vector3.ONE,Vector3.ONE)
	var travel_surface: Vector3= (deflection-surface)*(1-exp(-dt/cfg.surface_tau_s))*m.factor("ATT_ACT")
	var expected: Vector3=(surface+travel_surface)*capacity
	moment=moment.lerp(command-expected,1-exp(-dt/cfg.tau_att))
	var travel:=Vector2.ZERO
	var lift_w:=0.0
	ports.clear()
	for n in 2:
		var side: String=["L","R"][n]
		var id: String="THR_"+side
		# Fore and aft ducts on each rail trim the resultant along the COM plane.
		var lever: Vector3=Vector3.RIGHT*(m.definitions[id].pose.origin.x-body.center_of_mass.x)
		var fan:=jet(Vector3.UP*lift_spool*0.5*m.factor(id),lever,v,w)
		ports.append(fan)
		lift_w+=fan.w
		travel[n]=move_toward(brake_angles[n],float(body.airbrake),dt*m.factor("AIRBRAKE_"+side))-brake_angles[n]
	var engine:=jet(Vector3.FORWARD*cruise_spool*m.factor("CRUISE"),Vector3.ZERO,v,w)
	steering=steering.lerp(body.translation_request if enabled else Vector3.ZERO,1-exp(-dt/cfg.tau_att))
	var trim:=jet(steering*m.factor("ATT_ACT"),Vector3.ZERO,v,w,moment*m.factor("ATT_ACT"))
	ports.append_array([engine,trim])
	var stroke: float=move_toward(body.leg,body.target,dt/cfg.gear_travel_s)-body.leg if not body.contact and not body.jammed else 0
	var flap: float=move_toward(incidence,body.wing_target,dt*1.45)-incidence
	var brake_w: float=travel.abs().dot(Vector2.ONE)*6200/dt+travel_surface.length()*3200/dt
	var flap_w:=absf(flap)*4800/dt
	power.allocate(dt,{"lift":lift_w,"thrust":engine.w,"attitude":trim.w,"legs":absf(stroke)*42000/dt,"brake":brake_w+flap_w})
	fan_w=power.delivered.lift
	cruise_w=power.delivered.thrust
	var heat:={"GEN":power.delivered.starter+power.delivered.avionics,"BAT":power.battery_heat,"RADIATOR":power.delivered.pump}
	var force:=Vector3.ZERO
	var torque:=Vector3.ZERO
	var work:=0.0
	var env:=0.0
	var negative:=0.0
	for i in 4:
		var port: Dictionary=ports[i]
		var fraction: float=power.ratio(["lift","lift","thrust","attitude"][i])
		port.actual=port.force*fraction
		port.watts=port.w*fraction
		force+=port.actual
		torque+=port.torque*fraction
		work+=port.work*fraction
		negative+=maxf(0,-port.work)*fraction
		env+=port.env*fraction
		heat[["THR_L","THR_R","CRUISE","ATT_ACT"][i]]=port.heat*fraction
	left=ports[0].actual.y
	right=ports[1].actual.y
	lift=left+right
	forward=-ports[2].actual.z
	power.gear_power=power.ratio("legs")>0
	body.leg+=stroke*power.ratio("legs")
	for id in ["GEAR_L","GEAR_R","GEAR_N"]:
		heat[id]=power.delivered.legs/3
		m.states[id].angle=body.leg
	var b: float=power.ratio("brake")
	surface+=travel_surface*b
	surface_nm=surface*capacity
	heat.ATT_ACT+=travel_surface.length()*3200/dt*b
	incidence+=flap*b
	for i in 2:
		brake_angles[i]+=travel[i]*b
		var id: String=["AIRBRAKE_L","AIRBRAKE_R"][i]
		m.states[id].angle=brake_angles[i]*1.18
		heat[id]=(absf(travel[i])*6200/dt+flap_w*0.5)*b
	opening=(brake_angles[0]+brake_angles[1])*0.5
	aero=air(relative,body.leg,w)
	aero.moment+=surface_nm
	aero.body-=relative.normalized()*q*surface.length_squared()*0.35
	var air_force: Vector3=aero.body+aero.brake+aero.wing+aero.side
	var diss: float=-(aero.body+aero.brake+aero.side).dot(v-wind_local)
	var rot_w: float=aero.moment.dot(w)
	# Only spoiler drag heats the plates. The hull wake carries its own heat away.
	var soak: float=0.0025*maxf(0,-aero.brake.dot(v-wind_local))
	heat.AIRBRAKE_L+=soak*0.5
	heat.AIRBRAKE_R+=soak*0.5
	env+=diss-soak-rot_w
	power.exchange(heat,dt)
	var heat_w:=0.0
	for id in heat: heat_w+=heat[id]
	var residual: float=power.load_w+power.battery_heat-work+diss-rot_w-env-heat_w
	last={"force":force+air_force,"torque":torque+aero.moment,"work":work+air_force.dot(v)+rot_w,
		"heat":heat_w,"negative":negative,"env":env,"wind_w":air_force.dot(wind_local),"residual":residual,
		"brake":opening,"vector_n":ports[3].actual,"left":left,"right":right,"wing":aero.wing,"drag":aero.body,"spoiler":aero.brake,
		"surface_nm":surface_nm,"side_n":aero.side,"tail_nm":aero.tail_moment,"beta":aero.beta,"alpha":aero.alpha}
	for key in ["heat","work","negative","env","wind_w","residual"]:
		ledger[key]=ledger.get(key,0.0)+last[key]*dt
	for key in ["source","ambient","consumed"]:
		ledger[key]=ledger.get(key,0.0)+dt*(power.generated if key=="source" else (power.ambient_w if key=="ambient" else power.load_w))
