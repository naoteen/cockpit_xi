extends "res://tests/sfs_5b.gd"
func run() -> void:
	pad()
	log_start("faults")
	await start()
	ship.pilot.move.y=1
	await hold("ascent",5)
	ship.pilot.clear_input()
	await hold("sustain",82)
	check(peak<375 and ship.plant.thermal==0 and ship.mode()=="HOVER" and ship.height()>24,"S04 cooling endurance",peak)
	ship.inject("sensor")
	await hold("sensor",0.2)
	check(not ship.hover and not ship.panel.current.sensors.altitude_agl.valid and "ALT FAIL" in ship.plant.alarms and ship.command("HOVER")!="","S03 invalid AGL")
	ship.inject("brake")
	op("BRAKE")
	await hold("jam",1.2)
	check(ship.drive.brake_angles[0]==0 and ship.drive.brake_angles[1]>0.98,"S04 asymmetric spoilers")
	op("ACK")
	await hold("ack",0.3)
	check(ship.plant.severity(true)==0 and ship.machine.factor("AIRBRAKE_L")==0 and "AIRBRAKE_L JAMMED" in ship.panel.current.alarms,"S03 ACK persists")
	ship.inject("pump")
	await hold("coolant loss",35)
	check(ship.plant.flow==0 and ship.plant.thermal>=2 and ship.drive.lift<ship.mass*9.81*0.65,"S04 thermal loss",[ship.drive.lift,ship.plant.thermal,peak])
	trace.close()
	ship.queue_free()
	await physics_frame
	ship=SFS.new()
	root.add_child(ship)
	trace=null
	await start()
	ship.inject("supply")
	ship.plant.energy=0
	ship.pilot.move.y=1
	await hold("derate",0.8)
	check(ship.plant.starved=="lift" and ship.drive.lift<ship.drive.requested_lift,"S04 limited supply")
	ship.inject("thrust")
	await hold("fan fail",0.5)
	check(ship.drive.left==0 and ship.drive.right>0 and absf(ship.angular_velocity.z)>0.1,"S04 roll response",ship.angular_velocity)
	finish()
