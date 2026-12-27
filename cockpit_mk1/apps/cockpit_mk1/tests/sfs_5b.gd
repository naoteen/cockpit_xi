extends "res://tests/sfs_5a.gd"
var trace
var hz:=60
var loss:=0.0
var source:=0.0
var peak:=0.0
var states:={}
var label:=""
var report:=OS.get_environment("SFS_REPORT")
var contact_error:=0.0
var sum_heat:=0.0
var sum_external:=0.0
var sum_power:=0.0
var sum_extra:=0.0

func pad() -> void:
	var ground:=StaticBody3D.new()
	var col:=CollisionShape3D.new()
	col.shape=BoxShape3D.new()
	col.shape.size=Vector3(10000,1,10000)
	col.position.y=-0.5
	ground.add_child(col)
	root.add_child(ground)
	ship=SFS.new()
	root.add_child(ship)

func log_start(id: String) -> void:
	trace=FileAccess.open(report+"/"+id+".csv",FileAccess.WRITE)
	trace.store_line("t_s,stage,mode,x,y,z,vx,vy,vz,pitch,yaw,bank,throttle,collective,wing_N,fan_N,thrust_N,drag_N,brake_N,gear,feet,ground_est_N,gen_W,load_W,fan_W,engine_W,stored_J,peak_K,heat_W,env_W,residual_J,limit,alarms,alpha_deg,beta_deg,side_x_N,tail_pitch_Nm,tail_yaw_Nm,set_mps,speed_mode,wheel_W,surface_Nm")

func step_log() -> void:
	var p=ship.plant
	var d=ship.drive
	if ship.tick<2: return
	if not ship.contact:
		loss+=ship.ledger.unresolved_j
		source+=p.generated/hz
	else: contact_error+=ship.ledger.unresolved_j
	peak=maxf(peak,p.temperature)
	sum_heat+=d.last.heat/hz
	sum_external+=d.last.env/hz
	sum_power+=p.load_w/hz
	sum_extra+=(p.delivered.brake+d.cruise_w)/hz
	if not states.has(ship.mode()): states[ship.mode()]=ship.sim_time
	if trace and ship.tick%(hz/10)==0:
		var r: Vector3=ship.global_rotation
		var x: Vector3=ship.position
		var v: Vector3=ship.linear_velocity
		trace.store_csv_line([ship.sim_time,label,ship.mode(),x.x,x.y,x.z,v.x,v.y,v.z,r.x,r.y,r.z,ship.throttle,ship.collective,ship.wing_up,ship.fan_up,d.forward,d.aero.body.length(),d.aero.brake.length(),ship.leg,ship.foot_count,ship.contact_load,p.generated,p.load_w,d.fan_w,d.cruise_w,p.energy,p.temperature,d.last.heat,d.last.env,ship.ledger.unresolved_j,p.limit,";".join(p.alarms),rad_to_deg(d.aero.alpha),rad_to_deg(d.aero.beta),d.aero.side.x,d.aero.tail_moment.x,d.aero.tail_moment.y,ship.speed_set,ship.speed_mode,d.last.get("wheel_loss_w",0),d.surface_nm.length()])

func hold(stage: String,seconds: float) -> void:
	label=stage
	for i in roundi(seconds*hz):
		await physics_frame
		step_log()
	print(stage," ",ship.mode()," xyz ",ship.position," v ",ship.linear_velocity," deg ",ship.rotation_degrees," fan ",roundi(ship.drive.lift)," wing ",roundi(ship.wing_up)," W ",roundi(ship.plant.load_w)," K ",snapped(peak,0.1))

func op(key: String) -> void:
	var why: String=ship.command(key)
	if why!="": check(false,key,why)

func start() -> void:
	await hold("cold",0.6)
	op("BATTERY")
	await hold("battery",0.2)
	op("GEN")
	await hold("start",2.9)
	op("BUS")
	op("COOL")
	await hold("idle",0.25)
	op("ARM")
	op("HOVER")

func circuit() -> void:
	await start()
	ship.pilot.move.y=1
	await hold("takeoff",4)
	ship.pilot.clear_input()
	op("GEAR")
	await hold("hover",8)
	var hover_w: float=ship.drive.fan_w
	check(absf(ship.linear_velocity.y)<0.07 and ship.mode()=="HOVER" and ship.height()>15 and hover_w>0 and ship.leg==0,"S02 paid hover",hover_w)
	ship.pilot.throttle_axis=1
	await hold("throttle",0.98)
	ship.pilot.clear_input()
	await hold("accelerate",26)
	check(ship.mode()=="CRUISE" and ship.drive.fan_w<hover_w*0.4 and ship.drive.cruise_w>0 and states.has("TRANSITION"),"S02 wing takeover",ship.drive.fan_w)
	ship.pilot.turn=Vector3(0,0.25,0.4)
	await hold("turn",2)
	ship.pilot.clear_input()
	check(absf(ship.rotation.y)>0.09 and absf(ship.rotation.z)>0.08,"S02 turn")
	op("IDLE")
	op("BRAKE")
	await hold("airbrake",5)
	op("REVERSE")
	for i in 25*hz:
		await physics_frame
		step_log()
		if -(ship.global_basis.inverse()*ship.linear_velocity).z<1.1: break
	op("IDLE")
	op("GEAR")
	op("BRAKE")
	await hold("approach",5)
	ship.pilot.move.y=-1
	await hold("land",20)
	ship.pilot.clear_input()
	await hold("settle",6)
	check(ship.ground and ship.foot_count==3 and not ship.damage,"S02 landed",[ship.position,ship.linear_velocity])
	for key in ["ARM","BUS","GEN","BATTERY"]: op(key)
	await hold("off",0.5)
	check(not ship.plant.instruments and ship.drive.lift<1,"shutdown")
	print("modes ",states," free residual J, source J, contact J, peak K ",[loss,source,contact_error,peak])
	check(absf(loss/source)<0.01,"C04 energy error",loss/source)

func run() -> void:
	if "--120" in OS.get_cmdline_user_args(): hz=120
	Engine.physics_ticks_per_second=hz
	pad()
	log_start("circuit"+str(hz))
	await circuit()
	trace.close()
	finish()
