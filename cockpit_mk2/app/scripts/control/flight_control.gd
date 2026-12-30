extends RefCounted

# One controller per Mk.II body. A request may arrive between physics ticks.
# Keep the press edge separate from the held state: release does not cancel a landing.
var leveling:=false
var held:=false

func request_level(body) -> void:
	if leveling and body.can_cancel_level():
		reset()
		return
	if not body.online() or not body.sensor_ok(): return
	held=true
	leveling=true
	body.pilot.clear_input()
	body.assist=true
	body.prepare_level()

# Losing focus or releasing a button ends the hold, not the assisted manoeuvre.
func release_level() -> void:
	held=false

func reset() -> void:
	held=false
	leveling=false

# Called at the original input sampling point. Do not defer this to the next tick.
func finish_input(body) -> void:
	if not leveling: return
	body.pilot.clear_input()
	if not held and body.level_complete(): leveling=false

# Rotation taking the local up vector toward world up, expressed in body axes.
# At exactly 180 degrees the cross product vanishes, so choose a fixed pitch axis.
func level_error(inv: Basis) -> Vector3:
	var up:=inv*Vector3.UP
	var axis:=Vector3.UP.cross(up)
	if axis.length_squared()<0.000001:
		return Vector3.RIGHT*PI if up.y<0 else Vector3.ZERO
	return axis.normalized()*acos(clampf(up.y,-1,1))

func attitude(input: Vector3,inv: Basis,omega: Vector3,assist: bool,available: bool) -> Vector3:
	var turn:=input
	if leveling and available:
		turn=level_error(inv)*3.2-omega*1.65
	elif assist and available:
		var up:=inv*Vector3.UP
		turn+=Vector3.UP.cross(up)*1.6-omega*0.85
	return turn


# Banked turns use the current airspeed and the forward-flow blend separately.
# A trim command is an angular demand, not a direct rotation of the body.
func sfs_torque(cfg: Dictionary,inv: Basis,w: Vector3,relative: Vector3,axial: float,blend: float,
		input: Vector3,trim_pitch: float,assist: bool,contact: bool,mass: float,inertia: Vector3) -> Vector3:
	var desired:=Vector3(trim_pitch+input.x*0.32,input.y*0.42,input.z*0.50)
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
		var bank:=clampf(desired.z+input.y*moving*0.32,-0.76,0.76)
		var heading_rate:=blend*w.y/maxf(0.55,up.y)
		accel=(error+Vector3(desired.x,0,bank))*5.0-(w-up*heading_rate)*3.6
		accel.y=(desired.y*(1.0-0.42*blend)+up.y*rate-w.y)*2.8
	if leveling: accel=level_error(inv)*6.0-w*4.0
	var limit:=Vector3(cfg.torque_nm[0],cfg.torque_nm[1],cfg.torque_nm[2])
	return (accel*inertia).clamp(-limit,limit)
