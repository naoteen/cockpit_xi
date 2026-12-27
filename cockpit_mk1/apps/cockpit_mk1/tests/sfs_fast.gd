extends "res://tests/sfs_view.gd"

var run_name:="sea-pass"

func pass_segment() -> void:
	await hold("full",6.8)
	check(ship.mode()=="CRUISE" and ship.throttle==1 and ship.linear_velocity.x>140 and not ship.damage,"sea pass",ship.linear_velocity)
	await shot(run_name)

# A short, full-throttle pass over the sea. The pilot drives the normal axes.
func run() -> void:
	world=preload("res://scenes/sfs.tscn").instantiate()
	root.add_child(world)
	ship=world.ship
	if report!="": log_start(run_name)
	await start()
	world.set_view(true)
	world.aim=Vector2(-0.6,-0.22)
	world.pose_camera()
	ship.pilot.move.y=1
	await hold("climb",3)
	op("GEAR")
	ship.pilot.turn.y=-1
	await hold("turn east",3.74)
	ship.pilot.turn.y=0
	await hold("clearance",3)
	ship.pilot.clear_input()
	await hold("hover",3)
	check(ship.mode()=="HOVER" and ship.height()>50 and ship.leg==0,"east hover")
	world.set_view(false)
	world.preset_view(false)
	ship.pilot.throttle_axis=1
	await hold("RT",2.3)
	ship.pilot.clear_input()
	await pass_segment()
	ship.pilot.throttle_axis=-1
	await hold("LT",2.3)
	ship.pilot.clear_input()
	op("BRAKE")
	await hold("emergency",9)
	op("BRAKE")
	await hold("recover",5)
	check(ship.mode()=="HOVER" and ship.linear_velocity.length()<0.1 and ship.position.x<1700 and not ship.damage and ship.plant.thermal==0,"recover in bounds",[ship.position,ship.plant.energy])
	if trace: trace.close()
	world.audio.stop_all()
	world.queue_free()
	await process_frame
	OS.delay_msec(350)
	await process_frame
	finish()
