extends "res://scripts/physics/mk2.gd"
const Estimate=preload("res://scripts/systems/landing_estimate.gd")
const Landing=preload("res://scripts/control/ms_landing.gd")
var rig # Optional M3 hardware, owned by this body only.
var flare:=false
var firing:=false
var docked:=false
var deck_power: Dictionary={}
var block_reason:=""
var launch_time:=0.0
var launching:=false
var departed:=false
var held:=false
var queued:=false
var supported_s:=0.0

func _ready() -> void:
	legs=preload("res://scripts/physics/quad_legs.gd").new()
	super._ready()
	physics_material_override.friction=1.0
	physics_material_override.rough=true
	# Fixed mechanical stops remain attached to the hull when the damper
	# reaches its travel limit. They prevent tunnelling during bottom-out.
	for side in legs.SIDES:
		var definition: Dictionary=machine.definitions["FOOT_"+side]
		var stop: CollisionShape3D=_box(definition.pose.origin+Vector3.UP*(cfg.stroke_m+definition.box.y*0.5),definition.box)
		feet.append(stop)
	continuous_cd=true

func sync_shell() -> void:
	super.sync_shell()
	if mount and drive.bank:
		for glow in exhaust: glow.visible = false
		drive.bank.show_plumes(mount,center_of_mass)

func steer_plumes() -> void:
	if not drive.bank: super.steer_plumes()

func muzzle(id: String) -> Vector3:
	var offset:=Vector3.FORWARD*(2.42 if id=="BEAM" else 2.29)
	return to_global(poses[id]*offset)

func gear_label() -> String:
	if jammed: return "JAM"
	if legs.crouch: return "LOW"
	return legs.phase if legs.phase!="IDLE" else "EXT"

func configure_frame() -> void:
	machine.load_frame("res://config/airframes/heavy.json")
	cfg=JSON.parse_string(FileAccess.get_file_as_string("res://config/systems/heavy.json"))

func airframe_mesh() -> Node3D:
	return preload("res://assets/heavy.glb").instantiate()

func mode() -> String:
	if docked: return "CLAMPED"
	if rig and rig.preload_s>0 and foot_count>0: return "PRELOAD"
	if legs.phase in ["ABSORB","BRACE","PRE-LAND"] and not launching: return legs.phase
	if foot_count>0:
		if launching: return "PUSH"
		return "STAND" if ground else "CONTACT"
	if launching: return "JUMP"
	if firing: return "FLARE"
	if linear_velocity.y<0 and drive.lift>mass*cfg.gravity*0.2: return "SINK BRAKE"
	if drive.lift>mass*cfg.gravity: return "ASCENT" if linear_velocity.y>0 else "RETRO"
	return "COAST" if linear_velocity.y>0 else "DESCENT"

func command(key: String) -> String:
	if docked and key in ["GEAR","CROUCH","BRAKE","FLARE"]: return "CLAMPED"
	if key=="FLARE":
		if not sensor_ok() or not plant.arm: return "ARM / ALT"
		flare=not flare
		return ""
	return super.command(key)

func snapshot() -> void:
	super.snapshot()
	if not plant.instruments: return
	var data: Dictionary=panel.current.mk2
	data.motion=mode()
	data.flare=flare
	data.queued=queued
	data.leg_count=4
	# Capture the delivered joint pose and the support solver's contact state
	# together. Use the actual sole pose even with the optional ankle disabled.
	data.leg_drive = rig!=null and rig.stage>=1
	if data.leg_drive:
		var movement: Vector3=Basis(Vector3.UP,global_rotation.y).inverse()*linear_velocity
		var axis: Vector3=Basis(Vector3.UP,global_rotation.y).inverse()*global_basis.y
		data.legs_m4={"phase":rig.foot_phase,"level":leveling,"firing":firing,
			"speed":Vector2(movement.x,movement.z),"axis":Vector2(axis.x,axis.z),
			"tilt":rad_to_deg(global_basis.y.angle_to(Vector3.UP)),"main_kn":(drive.left+drive.right)/1000,
			"fcs_kn":drive.last.get("fcs_n",Vector3.ZERO).length()/1000,"stop_m":rig.travel_hint,
			"thermal":minf(machine.states.THR_L.thermal,machine.states.THR_R.thermal),
			"main_k":maxf(machine.states.THR_L.kelvin,machine.states.THR_R.kelvin)}
		if rig.stage>=6:
			var estimate:=Estimate.estimate(self,panel.current)
			panel.current.landing=panel.reading("level_estimate",estimate,"m",not estimate.is_empty(),"world")
			var d:Dictionary=data.legs_m4
			d.fcs_spare_kn=0.0 if drive.ground_lock or "FCS" in drive.bank.limits or not online() else drive.bank.fcs_spare_n/1000.0
			d.saturated="FCS" in drive.bank.limits
			d.main_active=d.main_kn>1.0
			d.heat_margin=375.0-d.main_k if d.thermal>=1 else 358.0-d.main_k
			d.stop_m=estimate.get("distance_m",-1.0)
		for i in 4:
			var offset:Vector3=legs.sole[i]-legs.rest[i]
			data.legs_m4[legs.SIDES[i]]=Vector2(offset.x,offset.z)
	data.waist_enabled = rig != null and rig.enabled.get("waist",false)
	data.ankle_enabled = rig != null and rig.enabled.get("ankle",false)
	data.waist_control = data.waist_enabled and rig.waist_mode
	data.waist_deg = -rad_to_deg(rig.yaw) if data.waist_enabled else 0.0
	for side in legs.SIDES:
		if data.support.has(side):
			var sole_up: Vector3 = poses["FOOT_"+side].basis.y
			data.support[side].tilt_deg = rad_to_deg(sole_up.angle_to(Vector3.UP))
	data.launch_ready=ready_to_jump() and not held
	data.launching=launching
	data.launch_s=maxf(0,cfg.launch_max_s-launch_time) if launching else 0.0
	data.docked=docked
	data.deck=deck_power
	if block_reason!="": data.reason=block_reason

func ready_to_jump() -> bool:
	return online() and not docked and not launching and not jammed and not legs.crouch and ground and supported_s>=cfg.support_s and legs.landing_s>=0.25

func can_cancel_level() -> bool:
	return true

func prepare_level() -> void:
	queued=false
	launching=false
	flare=true
	drive.spool=Vector3.ZERO

func level_complete() -> bool:
	return ground or not online() or not sensor_ok()

# The jump state machine owns ignition and burnout. A grounded body
# cannot use a lateral command to slide or rotate against the feet.
func flight_input(inv: Basis) -> Vector3:
	drive.recovery_force=Vector3.ZERO
	firing=false
	block_reason=""
	drive.local_up=inv*Vector3.UP
	drive.ground_lock=foot_count>0 or hull_contact or legs.phase=="ABSORB"
	var rising:=pilot.move.y>0.25
	var pressed:=rising and not held
	held=rising
	if not online() or docked:
		queued=false
		launching=false
		flare=false
		return Vector3.ZERO
	if pressed and not launching and (foot_count>0 or (linear_velocity.y<0 and height()<1.5)):
		queued=true
	if not rising or jammed or docked or legs.crouch or hull_contact: queued=false
	var preloading: bool=rig!=null and rig.preload_s>0
	if preloading and rig.preload_s>0.6:
		queued=false
		rig.preload_s=0
		block_reason="PRELOAD LIMIT"
		return Vector3.ZERO
	if (pressed or queued) and (rig.ready(self) if preloading else ready_to_jump()):
		if preloading: rig.preload_s=0
		queued=false
		launching=true
		departed=false
		launch_time=0
		supported_s=0
	if launching:
		if not drive.ground_lock: departed=true
		var end_burn: bool=departed and (drive.ground_lock or linear_velocity.y<=0.0)
		end_burn=end_burn or (not rising and launch_time>=cfg.launch_min_s) or launch_time+1e-6>=cfg.launch_max_s
		if end_burn or jammed or legs.crouch:
			launching=false
			drive.spool.y=0 # Cut lift at burnout without closing the forward nozzle.
	if drive.ground_lock:
		drive.upward_limit_n=INF if launching else 0.0
		if rising and not launching and not preloading:
			block_reason="RELEASE JUMP" if ready_to_jump() else "LEG RECOVERY"
		return Vector3.UP if launching else Vector3.ZERO
	var input:=pilot.move
	var sink:=-linear_velocity.y
	if launching:
		drive.upward_limit_n=INF
		input.y=1.0
		return input
	# The descent limiter targets a *negative* vertical speed. Braking
	# can exceed weight only while the craft is already falling fast.
	var g: float=cfg.gravity
	var up_accel:=clampf(g+(maxf(0,sink)-cfg.descent_mps)*cfg.descent_gain,0,(1+cfg.landing_g)*g)
	var air:=linear_velocity-wind
	var drag_up: float=-(cfg.drag+drive.opening*cfg.brake)*air.length()*air.y
	drive.upward_limit_n=maxf(0.0,mass*up_accel-maxf(0,drag_up))
	# The controller requests forces. The drive still limits and meters them.
	# Evaluate the same trigger before either the automatic or manual
	# branch. Holding LEVEL early only requests horizontal braking.
	firing=Landing.flare_due(cfg,sink,rig.approach(self) if rig else height()) if flare and sensor_ok() else false
	if leveling and sensor_ok():
		var lift:=minf(drive.upward_limit_n,drive.rated_lift) if firing else 0.0
		drive.recovery_force=Landing.recovery(inv,linear_velocity,mass,lift,drive.rated_lift,cfg.recovery_n)
		return Vector3.ZERO
	# Isolated long-hold experiment, never enabled in either flight profile.
	if drive.bank and drive.bank.cutoff_test and sink<=0 and input.y>0: input.y=0
	if firing or (rising and sink>0):
		input.y=clampf(drive.upward_limit_n/(cfg.force_n[1]*maxf(0.35,global_basis.y.y)),0,1)
	return input

func _physics_process(dt: float) -> void:
	if launching: launch_time+=dt
	if ground and foot_count==4 and not docked and not launching:
		supported_s+=dt
	else:
		supported_s=0
	if not docked:
		if rig: rig.plan(self,dt)
		super._physics_process(dt)
		if rig: rig.sync(self)
		return
	sim_time+=dt
	tick+=1
	pilot.clear_input()
	ground=true
	contact=true
	foot_count=4
	drive.step(dt,Vector3.ZERO,Vector3.ZERO,Vector3.ZERO,Vector3.ZERO,false)
	if tick%6==0:
		plant._alerts(jammed,damage)
		snapshot()
