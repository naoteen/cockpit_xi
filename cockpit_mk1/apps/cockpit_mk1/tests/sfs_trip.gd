extends "res://tests/sfs_view.gd"
# Independent of flight controls. This preview acts as the pilot.
func run() -> void:
	world=preload("res://scenes/sfs.tscn").instantiate()
	root.add_child(world)
	ship=world.ship
	if report!="": log_start("pad-trip")
	await hold("park",0.5)
	for i in [0,1,2,3,4,30]:
		world.operate(i)
		await hold("start"+str(i),2.9 if i==1 else 0.24)
	ship.pilot.move.y=1
	await hold("rise",2.2)
	ship.pilot.clear_input()
	await hold("hold",3)
	check(ship.mode()=="HOVER","S02 coastal hover")
	ship.pilot.throttle_axis=1
	await hold("advance",0.54)
	ship.pilot.clear_input()
	label="forward"
	for i in 1300:
		await physics_frame
		step_log()
		if ship.position.z< -113: break
	await hold("gate",0.02)
	world.operate(6)
	world.operate(32)
	label="brake"
	for i in 600:
		await physics_frame
		step_log()
		if -ship.linear_velocity.z<1.06: break
	world.operate(31)
	world.operate(6)
	await hold("final",2.6)
	# Close the remaining distance to the pad using the same low-speed axes as the pilot.
	label="position"
	for i in 240:
		ship.pilot.move.z=clampf((-160.0-ship.position.z)*0.25,-1,1)
		await physics_frame
		step_log()
	ship.pilot.clear_input()
	await hold("center",2)
	ship.pilot.move.y=-1
	await hold("sink",9)
	ship.pilot.clear_input()
	await hold("touchdown",2)
	check(ship.ground and ship.foot_count==3 and absf(ship.position.z+160)<10 and not ship.damage,"S02 pad B",[ship.position,ship.foot_count,ship.damage,ship.hull_contact])
	for i in [4,2,1,0]:
		world.operate(i)
		await wait_frames(10)
	check(not ship.plant.instruments and ship.plant.generator=="OFF","S03 coastal stop")
	if trace: trace.close()
	world.audio.stop_all()
	world.queue_free()
	await process_frame
	OS.delay_msec(300)
	await process_frame
	finish()
