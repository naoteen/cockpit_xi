extends RefCounted
# All mechanisms are opt-in. The M2.4 bank and R1 inertial properties stay intact.
const REVISION := "M4.6"
const LABELS := {"surface":"屋根検出","legs":"M4 脚推進","ankle":"足首・足裏","vector":"主推力偏向"}
var enabled := {}
var linkage # Airborne joint controller. Null on the reference vehicle.
var stage := 0
var brake_pitch := 0.0
var lateral:=Vector4.ZERO
var lateral_delta:=Vector4.ZERO
var sweep_speed:=0.0
var touch_speed:=0.0
var swing_velocity: Array[Vector3]=[Vector3.ZERO,Vector3.ZERO,Vector3.ZERO,Vector3.ZERO]
var contact_velocity: Array[Vector3]=swing_velocity.duplicate()
var brake_roll:=0.0
var brake_direction:=Vector3.ZERO
var travel_hint:=0.0
var foot_phase:="REST"
var launch_side:=0.0
var landing_time:=INF

# Use heading axes for the horizontal velocity, independent of body pitch.
# The main thrust is axial. The legs extend into the motion, then retract
# just before contact to reduce the relative velocity at the sole.
func landing_command(body, turn:Vector3, omega:Vector3) -> Vector3:
	var heading:=Basis(Vector3.UP,body.global_rotation.y)
	var v: Vector3=heading.inverse()*body.linear_velocity
	var horizontal:=Vector3(v.x,0,v.z)
	if stage==4: horizontal.x=0
	var speed:=horizontal.length()
	var sink: float=maxf(1,-v.y)
	var room: float=body.height()/sink
	var available: float=body.drive.upward_limit_n
	var tilt:=minf(speed*0.059,0.84)*smoothstep(0.48,1.42,room)
	# An inward thigh axis has little authority to unwind a deep counter-tilt.
	# Return to level sooner and yield the last trim budget to attitude.
	var thigh_landing:bool=linkage!=null and body.drive.bank.cone.phase>=5 and body.drive.bank.cone.thigh
	if thigh_landing: tilt*=smoothstep(1.25,2.65,room)
	brake_direction=horizontal.normalized()
	brake_pitch=-brake_direction.z*tilt
	brake_roll=brake_direction.x*tilt
	drag_brake=speed>0.8
	var up: Vector3=body.global_basis.inverse()*Vector3.UP
	var correction:=Vector3.UP.cross(up)
	turn.x=(brake_pitch+correction.x)*3.9-omega.x*2.8
	turn.z=(brake_roll+correction.z)*3.9-omega.z*2.8
	var lift: float=available if body.firing else minf(available,body.mass*body.cfg.gravity*0.88)
	var opposed: float=-(heading*horizontal).dot(body.global_basis.y)
	if speed<0.8 or opposed<=0: lift=available if body.firing else 0.0
	var main:=minf(float(body.drive.rated_lift),lift/maxf(0.3,body.global_basis.y.y))
	var demand: Vector3=(Vector3(-body.linear_velocity.x,0,-body.linear_velocity.z)*body.mass*3.0).limit_length(body.cfg.recovery_n)
	var trim: Vector3=body.global_basis.inverse()*(demand-body.global_basis.y*main)
	if thigh_landing: trim*=smoothstep(0.38,1.6,room)
	body.drive.recovery_force=Vector3(trim.x,main,trim.z)
	return turn

var drag_brake := false

# The pilot selects the launch inclination with forward input. Release
# returns to ballistic flight. LEVEL can use pitch for longitudinal braking
# while the descent limiter retains final authority over vertical thrust.
func flight_command(body, move:Vector3, turn:Vector3, omega:Vector3) -> Array:
	brake_pitch=0.0
	brake_roll=0.0
	brake_direction=Vector3.ZERO
	drag_brake=false
	if body.drive.ground_lock or not body.online(): return [move,turn]
	var pitch: float=atan2(body.global_basis.y.z,body.global_basis.y.y)
	if body.launching:
		var goal:= -target_pitch
		var stick:=Vector2(body.pilot.move.x,minf(0.0,body.pilot.move.z))
		if stage>=6: stick=stick.limit_length(1.0)
		if stage>=5 and absf(body.pilot.turn.z)<0.05:
			var roll_goal:float=-deg_to_rad(18.0)*stick.x
			turn.z=(roll_goal+Vector3.UP.cross(body.global_basis.inverse()*Vector3.UP).z)*5.0-omega.z*2.6
			move.x=0
		if body.pilot.move.z< -0.05:
			goal=deg_to_rad(18.0)*stick.y
		if stage>=6 and absf(stick.y)<0.05: goal=0.0
		if absf(body.pilot.turn.x)<0.05:
			turn.x=(goal-pitch)*5.0-omega.x*2.6
		move.z=0
	elif body.leveling and stage>=4 and body.sensor_ok():
		turn=landing_command(body,turn,omega)
	elif body.leveling and stage==3:
		var speed: float=-(body.global_basis.inverse()*body.linear_velocity).z
		var room: float=body.height()/maxf(1.0,-body.linear_velocity.y)
		drag_brake=absf(speed)>1.0
		brake_pitch=clampf(speed*0.055,-0.84,0.84)*smoothstep(0.55,1.5,room)
		turn.x=(brake_pitch-pitch)*3.4-omega.x*2.9
		var lift: float=body.drive.upward_limit_n if body.firing else minf(body.drive.upward_limit_n,body.mass*body.cfg.gravity*0.92)
		if absf(speed)<0.8 or speed*pitch<=0:
			lift=body.drive.upward_limit_n if body.firing else 0.0
		var main:=minf(float(body.drive.rated_lift),lift/maxf(0.3,body.global_basis.y.y))
		body.drive.recovery_force=Vector3.UP*main
		var horizontal:=Vector3(-body.linear_velocity.x,0,-body.linear_velocity.z)
		var demand: Vector3=(horizontal*body.mass*3.0).limit_length(body.cfg.recovery_n)
		var remaining: Vector3=body.global_basis.inverse()*(demand-body.global_basis.y*main)
		body.drive.recovery_force+=Vector3(remaining.x,0,remaining.z)
	return [move,turn]

var body_ref: WeakRef
var preload_s := 0.0
var target_pitch := 0.0
var anchors: Array[Vector3] = []
var swing := Vector4.ZERO
var swing_delta := Vector4.ZERO

# The launch latch is entered from STAND. The subsequent intentional tilt
# must not invalidate the original readiness check.
func prepare(body, dt: float) -> void:
	if stage<1: return
	sweep_speed=0.0
	if stage>=6:
		var speed:=Vector2(body.linear_velocity.x,body.linear_velocity.z).length()
		# Approximate distance from the measured 20 and 30 m/s LEVEL cases.
		# The pilot sees the estimate before engaging LEVEL.
		travel_hint=speed*0.72+speed*speed/24.5
		foot_phase="REST" if body.contact else "COAST"
	var approach:=Vector3.ZERO
	if stage>=4 and not body.launching and not body.contact and body.linear_velocity.y<0 and body.sensor_ok():
		var v: Vector3=Basis(Vector3.UP,body.global_rotation.y).inverse()*body.linear_velocity
		v.y=0
		if stage==4: v.x=0
		landing_time=maxf(0.0,body.height())/maxf(1.0,-body.linear_velocity.y)
		var reach:=clampf(landing_time/0.24,0,1)*(1.0-smoothstep(0.55,1.8,landing_time))
		approach=v.limit_length(3.0)*0.20*reach
	else: landing_time=INF
	if preload_s>0:
		if body.jammed or body.hull_contact or body.leveling or body.pilot.move.y<=0.25 or body.foot_count!=4 or not body.legs.stable:
			preload_s=0
			body.queued=false
		else:
			preload_s+=dt
	elif body.ready_to_jump() and (not body.held or body.queued) and body.pilot.move.y>0.25 and (body.pilot.move.z< -0.05 or (stage>=5 and absf(body.pilot.move.x)>0.05)):
		var input:=Vector2(body.pilot.move.x if stage>=5 else 0.0,maxf(0,-body.pilot.move.z)).limit_length(1.0)
		target_pitch=deg_to_rad(10.0)*input.y
		launch_side=deg_to_rad(10.0)*input.x
		preload_s=dt
		anchors.clear()
		for foot in body.legs.sole: anchors.append(body.to_global(foot))
	elif not body.launching:
		target_pitch=0
		launch_side=0
	if stage>=6:
		if preload_s>0: foot_phase="PRELOAD"
		elif body.launching: foot_phase="PUSH"
		elif not body.contact and landing_time<0.24: foot_phase="SWEEP"
		elif not body.contact and landing_time<1.8: foot_phase="REACH"
		elif body.leveling and not body.contact: foot_phase="BRAKE"
		elif body.contact and not body.ground: foot_phase="ABSORB"
	for i in 4:
		var goal:=0.0
		if preload_s>0:
			var delta: Vector3=body.to_local(anchors[i])-body.legs.rest[i]
			goal=clampf(delta.z,-0.95,0.95)
		elif body.launching and not body.contact:
			goal=0.32*target_pitch/deg_to_rad(10.0)
		elif not body.contact and stage>=3:
			goal=-0.58*brake_pitch
			if stage>=4 and landing_time<1.8: goal=approach.z
		var rate: float=body.machine.factor("KNEE_"+body.legs.SIDES[i])*4.0
		swing_delta[i]=clampf(goal-swing[i],-rate*dt,rate*dt)
		var side_goal:=approach.x if stage>=5 else 0.0
		if stage>=5 and preload_s>0:
			side_goal=clampf((body.to_local(anchors[i])-body.legs.rest[i]).x,-0.95,0.95)
		elif stage>=5 and body.launching and not body.contact:
			side_goal=-0.32*launch_side/deg_to_rad(10.0)
		if stage>=5 and not body.launching and not body.contact and landing_time>=1.8: side_goal=0.58*brake_roll
		lateral_delta[i]=clampf(side_goal-lateral[i],-rate*dt,rate*dt)
		var step:=Vector2(lateral_delta[i],swing_delta[i]).limit_length(rate*dt)
		lateral_delta[i]=step.x
		swing_delta[i]=step.y
		requested_w+=Vector2(swing_delta[i],lateral_delta[i]).length()*9000.0/dt

func ready(body) -> bool:
	var up:Vector3=body.global_basis.inverse()*Vector3.UP
	var tilt:=Vector2(-up.x,up.z)
	var target:=Vector2(launch_side,target_pitch)
	return preload_s>=0.22 and tilt.dot(target)>=target.length_squared()*0.87 and body.angular_velocity.length()<0.45

func support_bias(point: Vector3) -> float:
	# A differential spring setpoint creates a pitch moment through the ground.
	return (point.x*sin(launch_side)-point.z*sin(target_pitch))*smoothstep(0,0.22,preload_s)

func pose_leg(body,i:int,knee:Vector3) -> void:
	var side: String=body.legs.SIDES[i]
	var hip: Vector3=body.machine.definitions["HIP_"+side].pose.origin
	var foot: Vector3=body.legs.sole[i]
	if linkage:
		# Remove the old 55% interpolation for the independent linkage only.
		var shift:Vector3=linkage.feet[i]
		knee+=linkage.knees[i]-Vector3(shift.x,0,shift.z)*0.55
	var base: Vector3=body.legs.rest[i]
	var neutral: Vector3=body.machine.definitions["KNEE_"+side].pose.origin
	var upper:=atan2(knee.z-hip.z,hip.y-knee.y)-atan2(neutral.z-hip.z,hip.y-neutral.y)
	var lower:=atan2(foot.z-knee.z,knee.y-foot.y)
	var hip_basis:=Basis(Vector3.RIGHT,upper)
	var knee_basis:=Basis(Vector3.RIGHT,lower)
	if stage>=5:
		hip_basis=Basis(Quaternion((neutral-hip).normalized(),(knee-hip).normalized()))
		knee_basis=Basis(Quaternion(Vector3.DOWN,(foot-knee).normalized()))
	body.set_pose("HIP_"+side,Transform3D(hip_basis,hip))
	body.set_pose("KNEE_"+side,Transform3D(knee_basis,knee))
	body.feet[4+i].position=Vector3(foot.x,base.y+(linkage.feet[i].y if linkage else 0.0)+body.cfg.stroke_m+body.machine.definitions["FOOT_"+side].box.y*0.5,foot.z)

var surface_id := "TERRAIN"
var surface_y := 0.0
var flare_agl := 0.0

static func install(body, features: Dictionary) -> void:
	if not body.drive.bank: preload("res://scripts/physics/nozzle_bank.gd").install(body)
	body.rig = new()
	body.rig.enabled = features.duplicate()
	body.rig.stage = features.get("stage",6 if features.get("legs",false) else 0)
	body.drive.bank.rig = body.rig
	if body.rig.stage>=2:
		body.rig.enabled.erase("vector")
		body.rig.body_ref=weakref(body)
		body.drive.bank.install_leg_ports(body)
		if body.rig.stage==6 and features.has("cone_deg"):
			body.drive.bank.cone=preload("res://scripts/physics/cone_fcs.gd").new(body,body.drive.bank,features)

static func test_features() -> Dictionary:
	var flags := {}
	for key in ["surface","waist","ankle","vector"]:
		if "--"+key in OS.get_cmdline_user_args(): flags[key] = true
	return flags

# A wide, static support under the hull may be higher than the height map.
# Reject a roof the vehicle will cross before touchdown. Never feed the roof
# estimate back into the terrain altimeter, mission scoring or contact solver.
func approach(body) -> float:
	flare_agl = body.height()
	surface_y = body.position.y-body.stance_m-flare_agl
	surface_id = "TERRAIN"
	if not enabled.get("surface",false) or flare_agl<=0: return flare_agl
	var v: Vector3 = body.linear_velocity
	var origin: Vector3 = body.global_position
	var space: PhysicsDirectSpaceState3D = body.get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.create(origin,Vector3(origin.x,surface_y,origin.z),body.collision_mask,[body.get_rid()])
	var hit := space.intersect_ray(ray)
	if hit.is_empty() or hit.normal.y<0.95 or not hit.collider.is_in_group("landing_surface"): return flare_agl
	var gap: float = origin.y-body.stance_m-hit.position.y
	var horizontal := Vector3(v.x,0,v.z)
	var t := maxf(0,gap)/maxf(1,-v.y)
	var travel := horizontal*t
	if body.leveling:
		travel = travel.limit_length(horizontal.length()*body.cfg.thrust_tau_s+horizontal.length_squared()*body.mass/(2*body.cfg.recovery_n))
	if travel.length_squared()>0.01:
		ray.from = origin+travel
		ray.to += travel
		if space.intersect_ray(ray).get("collider")!=hit.collider: return flare_agl
	surface_y = hit.position.y
	surface_id = "ROOF"
	flare_agl = gap
	return gap

# Turret and sensor share a single pivot at the core. Fixed R1 inertia:
# internal counter-rotation is not injected as a free hull torque.
const TOP := ["CORE","SENSOR_HEAD","BEAM","GUN"]
const MAX_YAW := PI/3.0
const MAX_RATE := PI/2.0
const ACCEL := 4.0*PI/3.0
var waist_mode := false
var yaw_input := 0.0
var yaw := 0.0
var yaw_rate := 0.0
var yaw_step := 0.0
var requested_w := 0.0
var delivered_w := 0.0
var servo_j := 0.0
# Actual cradle angles and angles used in the current force calculation.
# Mirrored banks slew independently. Re-projecting onto their *actual*
# orthonormal bases preserves requested braking authority when healthy.
var bend := Vector2.ZERO
var applied := Vector2.ZERO
var bend_step := Vector2.ZERO
const DEFLECT := 12.0
const SLEW := 60.0
# Two-axis swing vectors in the hull XZ plane. No twist about the sole normal.
const SWING := 24.0
const ANKLE_DPS := 210.0
var ankles := [Vector3.ZERO,Vector3.ZERO,Vector3.ZERO,Vector3.ZERO]
var shifts := [Vector3.ZERO,Vector3.ZERO,Vector3.ZERO,Vector3.ZERO]

func foot_basis(i: int) -> Basis:
	var a: Vector3 = ankles[i]
	return Basis(a.normalized(),a.length()) if a.length()>0.000001 else Basis.IDENTITY

func ankle_request(i: int, normal: Vector3, dt: float, authority: float) -> Basis:
	var axis := Vector3.UP.cross(normal)
	var target := axis.normalized()*minf(deg_to_rad(SWING),Vector3.UP.angle_to(normal))
	shifts[i] = (target-ankles[i]).limit_length(deg_to_rad(ANKLE_DPS)*dt*authority)
	requested_w += shifts[i].length()*650.0/dt
	return foot_basis(i)

func plan(body, dt: float) -> void:
	requested_w = 0
	yaw_step = 0
	shifts.fill(Vector3.ZERO)
	bend_step = Vector2.ZERO
	applied = bend
	if linkage: linkage.sample()
	if not body.online():
		preload_s=0
		swing_delta=Vector4.ZERO
		lateral_delta=Vector4.ZERO
		return
	prepare(body,dt)
	if enabled.get("vector",false) and stage<2:
		var f: Vector3 = body.drive.spool
		var aim := clampf(atan2(f.z,f.y),-deg_to_rad(DEFLECT),deg_to_rad(DEFLECT)) if f.y>1000 else 0.0
		for side in 2:
			var limit: float = deg_to_rad(SLEW)*dt*body.machine.factor("THR_L" if side==0 else "THR_R")
			bend_step[side] = clampf(aim-bend[side],-limit,limit)
			requested_w += absf(bend_step[side])*1400.0/dt
	if enabled.get("waist",false):
		var desired := clampf(yaw_input,-1,1)*MAX_RATE if waist_mode else clampf(-yaw*5,-MAX_RATE,MAX_RATE)
		if body.leveling: desired = 0.0
		var room := maxf(0,MAX_YAW-signf(desired)*yaw)
		desired = signf(desired)*minf(absf(desired),sqrt(2*ACCEL*room))
		var speed := move_toward(yaw_rate,desired,ACCEL*dt)
		yaw_step = (clampf(yaw+speed*dt,-MAX_YAW,MAX_YAW)-yaw)*body.machine.factor("ATT_ACT")
		requested_w += absf(yaw_step)*3200.0/dt

# Servos consume only the residual budget after flight and support loads.
func deliver(ratio: float, dt: float) -> void:
	if linkage: linkage.deliver(ratio,dt)
	delivered_w = requested_w*ratio
	servo_j += delivered_w*dt
	bend += bend_step*ratio
	swing+=swing_delta*ratio
	lateral+=lateral_delta*ratio
	for i in 4:
		contact_velocity[i]=swing_velocity[i]
		swing_velocity[i]=Vector3(lateral_delta[i],0,swing_delta[i])*ratio/dt
		if landing_time<0.24: sweep_speed=maxf(sweep_speed,swing_velocity[i].length())
	for i in 4: ankles[i] += shifts[i]*ratio
	yaw_rate = yaw_step*ratio/dt
	yaw += yaw_step*ratio

func sync(body) -> void:
	if enabled.get("ankle",false) and body.legs.active:
		for i in 4:
			var id: String = "FOOT_"+body.legs.SIDES[i]
			body.set_pose(id,Transform3D(foot_basis(i),body.legs.sole[i]))
			if body.legs.touching[i] and body.legs.stroke[i]<body.cfg.stroke_m:
				body.shapes[id].position.y += 0.035
	if enabled.get("waist",false):
		var pivot := Transform3D(Basis(Vector3.UP,yaw),Vector3.ZERO)
		for id in TOP: body.set_pose(id,pivot*body.machine.definitions[id].pose)

func telemetry() -> Dictionary:
	return {"phase":foot_phase,"braking_m":travel_hint,"lateral_m":lateral,"sweep_mps":sweep_speed,"brake_roll_deg":rad_to_deg(brake_roll),"swing_m":swing,"brake_pitch_deg":rad_to_deg(brake_pitch),"preload_s":preload_s,"target_pitch_deg":rad_to_deg(target_pitch),"waist_mode":waist_mode,"yaw_deg":rad_to_deg(yaw),"yaw_cmd":yaw_input,"yaw_dps":rad_to_deg(yaw_rate),
		"nozzle_rad":applied,"next_nozzle_rad":bend,"servo_w":delivered_w,"servo_j":servo_j,"ankle_rad":ankles,"surface":surface_id,"surface_y_m":surface_y,"flare_agl_m":flare_agl}
