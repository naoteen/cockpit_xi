extends "res://tests/sfs_5b.gd"

func run() -> void:
	pad()
	log_start("transition")
	await start()
	ship.pilot.move.y=1
	await hold("lift",4)
	ship.pilot.clear_input()
	op("GEAR")
	await hold("hover",3)
	ship.pilot.throttle_axis=1
	await hold("set",0.58)
	ship.pilot.clear_input()
	await hold("approach",6)
	check(absf(ship.linear_velocity.length()-ship.speed_set)<1,"low speed held",ship.speed_set)
	ship.pilot.turn.y=1
	var peak_beta:=0.0
	for i in 180:
		await physics_frame
		step_log()
		peak_beta=maxf(peak_beta,absf(rad_to_deg(ship.drive.aero.beta)))
	ship.pilot.clear_input()
	await hold("level",3)
	check(peak_beta<25 and absf(rad_to_deg(ship.drive.aero.beta))<2 and ship.linear_velocity.x< -4,"low speed turn",peak_beta)
	ship.pilot.throttle_axis=-1
	await hold("LT",0.65)
	ship.pilot.clear_input()
	await hold("stop",10)
	check(ship.linear_velocity.length()<0.1 and ship.mode()=="HOVER" and not ship.airbrake,"LT only",ship.linear_velocity)
	op("SPEED")
	check(not ship.speed_mode,"manual")
	op("SPEED")
	check(ship.speed_mode,"speed control")
	var slow: Dictionary=ship.drive.air(Vector3(0,-10,-20),0)
	var level: Dictionary=ship.drive.air(Vector3(0,0,-20),0)
	check(slow.stall<0.25 and slow.wing.length()<level.wing.length() and slow.body.length()>level.body.length(),"stall",slow.stall)
	trace.close()
	finish()
