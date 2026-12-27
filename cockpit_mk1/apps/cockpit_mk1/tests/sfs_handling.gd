extends "res://tests/sfs_5b.gd"

var keys:=preload("res://scripts/control/bindings.gd").new()

func set_trigger(axis: JoyAxis, value: float) -> float:
	var event:=InputEventJoypadMotion.new()
	event.axis=axis
	event.axis_value=value
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	return keys.axis("throttle_down","throttle_up",1.0)

func run() -> void:
	pad()
	keys.install(0.15,{},true)
	log_start("handling")
	await start()
	ship.pilot.move.y=1
	await hold("rise",5)
	ship.pilot.clear_input()
	op("GEAR")
	await hold("level",5)
	var altitude: float=ship.height()
	for direction in [Vector3.FORWARD,Vector3.BACK,Vector3.LEFT,Vector3.RIGHT,Vector3(1,0,-1).normalized()]:
		ship.pilot.move=direction
		await hold("translate",4)
		var v: Vector3=ship.linear_velocity
		check(v.dot(direction)>3.3 and v.length()<3.6 and absf(ship.rotation.z)<0.002 and ship.throttle==0 and ship.drive.forward==0 and ship.drive.ports[3].watts>0,"slow vector",v)
		ship.pilot.clear_input()
		await hold("damp",3)
		check(ship.linear_velocity.length()<0.05 and absf(ship.height()-altitude)<0.25,"settle to hover",ship.linear_velocity)
	var half:=set_trigger(JOY_AXIS_TRIGGER_RIGHT,0.58)
	check(half>0.35 and half<0.65,"partial RT",half)
	ship.pilot.throttle_axis=set_trigger(JOY_AXIS_TRIGGER_RIGHT,1.0)
	await hold("RT",2.3)
	ship.pilot.throttle_axis=set_trigger(JOY_AXIS_TRIGGER_RIGHT,0.0)
	check(ship.throttle==1 and ship.pilot.throttle_axis==0,"full and latch",ship.throttle)
	var initial: float=-ship.linear_velocity.z
	await hold("acceleration",5)
	var accel: float=(-ship.linear_velocity.z-initial)/5
	check(accel>14.0 and not ship.maneuvering,"full forward acceleration m/s^2",accel)
	var minimum: float=ship.plant.energy
	var error:=0.0
	var peak_discharge:=0.0
	var max_drift:=0.0
	label="sustain"
	for i in 60*60:
		await physics_frame
		step_log()
		minimum=minf(minimum,ship.plant.energy)
		peak_discharge=maxf(peak_discharge,ship.plant.discharge)
		error=maxf(error,absf(ship.drive.last.residual))
		max_drift=maxf(max_drift,absf(ship.height()-altitude))
	print("cruise ",[ship.linear_velocity,ship.height(),ship.mode(),ship.plant.load_w,ship.plant.temperature,ship.wing_up,ship.drive.forward])
	check(ship.mode()=="CRUISE" and -ship.linear_velocity.z>195 and max_drift<2.0 and absf(ship.linear_velocity.y)<0.2,"sustained cruise drift m",max_drift)
	check(minimum>0.99*ship.cfg.battery_j and peak_discharge<1 and ship.plant.thermal==0 and peak<375 and error<20,"BATT J, discharge W, peak K, error W",[minimum,peak_discharge,peak,error])
	ship.pilot.throttle_axis=set_trigger(JOY_AXIS_TRIGGER_LEFT,1.0)
	await hold("LT",2.3)
	ship.pilot.throttle_axis=set_trigger(JOY_AXIS_TRIGGER_LEFT,0.0)
	check(ship.throttle==0 and ship.pilot.throttle_axis==0,"LT stops at idle")
	op("BRAKE")
	await hold("spoilers",7)
	check(-ship.linear_velocity.z<35 and absf(ship.linear_velocity.y)<1 and ship.machine.factor("AIRBRAKE_L")==1.0,"return from cruise",ship.linear_velocity)
	trace.close()
	finish()
