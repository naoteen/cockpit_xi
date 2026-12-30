extends RefCounted

# Airframe coefficients live in sfs_drive.json. The blend is continuous at
# both thresholds and the stall curve attenuates lift independently.
static func blend(cfg: Dictionary,speed: float) -> float:
	return smoothstep(cfg.fin_start_mps,cfg.fin_full_mps,speed)

static func air(cfg: Dictionary,relative: Vector3,gear: float,omega: Vector3,incidence: float,opening: float,brake_angles: Array,lever: float) -> Dictionary:
	# Total airspeed drives side force and tail damping. Dynamic pressure
	# on the wing depends on forward flow, even when sideslip is large.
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
	var response:=speed*blend(cfg,speed)
	var cap:=maxf(0.01,speed*cfg.crossflow_limit)
	var side: Vector3=-Vector3.RIGHT*cfg.side_k*response*cap*tanh(relative.x/cap)
	var tail:=Vector3(-cfg.fin_yaw_k*tanh(flow.x/cap),-cfg.fin_pitch_k*tanh(flow.y/cap),0)*response*cap
	var tail_moment:=tail_arm.cross(tail)
	# Symmetric centre of pressure. Differential spoilers create a yaw moment.
	var yaw: Vector3=Vector3.RIGHT.cross(-axis)*lever*(brake_angles[1]-brake_angles[0])*0.5*cfg.brake*speed*speed
	return {"wing":wing,"body":body,"brake":drag,"side":side+tail,"moment":yaw+tail_moment,"tail_moment":tail_moment,
		"stall":stall,"beta":asin(clampf(axis.x,-1,1)),"alpha":angle,"speed":speed}

