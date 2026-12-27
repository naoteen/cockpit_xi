extends "res://scripts/physics/mk2.gd"
const Landing=preload("res://scripts/control/ms_landing.gd")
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
	if (pressed or queued) and ready_to_jump():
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
		if rising and not launching:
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
	firing=Landing.flare_due(cfg,sink,height()) if flare and sensor_ok() else false
	if leveling and sensor_ok():
		var lift:=minf(drive.upward_limit_n,drive.rated_lift) if firing else 0.0
		drive.recovery_force=Landing.recovery(inv,linear_velocity,mass,lift,drive.rated_lift,cfg.recovery_n)
		return Vector3.ZERO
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
		super._physics_process(dt)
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
