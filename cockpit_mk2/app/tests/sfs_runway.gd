extends "res://tests/sfs_view.gd"

func run() -> void:
	world=preload("res://scenes/sfs.tscn").instantiate()
	root.add_child(world)
	ship=world.ship
	if report!="": log_start("runway")
	await start()
	world.set_view(true)
	world.aim=Vector2(-0.62,-0.16)
	world.pose_camera()
	ship.pilot.throttle_axis=1
	await hold("roll",1.02)
	ship.pilot.clear_input()
	await hold("run",0.95)
	check(ship.foot_count>=2 and ship.linear_velocity.z< -25 and ship.drive.lift<1,"roll on wheels",ship.linear_velocity)
	await shot("runway-roll")
	ship.pilot.turn.x=1.0
	await hold("rotate",2.25)
	check(not ship.contact and ship.height()>1 and ship.drive.lift<1 and ship.wing_up>ship.mass*9.81,"wing takeoff",ship.height())
	await shot("runway-lift")
	ship.pilot.move.y=1
	if ship.height()>0.6: op("GEAR")
	await hold("climb",1.45)
	world.set_view(false)
	world.preset_view(false)
	ship.pilot.turn=Vector3(0.55,-1,-0.65)
	await hold("climbing turn",1.8)
	ship.pilot.move.y=0
	ship.pilot.turn.x=0
	await hold("turn",2.4)
	ship.pilot.clear_input()
	await hold("cruise",4.5)
	check(ship.mode()=="CRUISE" and ship.leg==0 and not ship.damage and ship.linear_velocity.x>20,"cruise and turn",ship.linear_velocity)
	await shot("runway-turn")
	ship.pilot.throttle_axis=-1
	await hold("LT",1.3)
	ship.pilot.clear_input()
	await hold("stop",21)
	check(ship.mode()=="HOVER" and ship.linear_velocity.length()<0.1 and not ship.damage,"hover stop",ship.position)
	await shot("runway-stop")
	if trace: trace.close()
	world.audio.stop_all()
	world.queue_free()
	await process_frame
	OS.delay_msec(350)
	await process_frame
	finish()
