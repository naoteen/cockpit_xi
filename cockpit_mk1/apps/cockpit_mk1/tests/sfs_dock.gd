extends "res://tests/sfs_view.gd"
func run() -> void:
	world=preload("res://scenes/sfs.tscn").instantiate()
	root.add_child(world)
	var link=world.link
	ship=world.ship
	var carrier=ship
	var ms=link.ms
	var total: float=ms.mass+carrier.mass
	await hold("stage",2)
	world.set_view(true)
	world.aim=Vector2(2.52,-0.12)
	world.pose_camera()
	print("feet ",ms.foot_count," ground ",ms.ground," at ",ms.global_position," v ",ms.linear_velocity)
	world.dock_control(KEY_N)
	check(link.mounted and ms.foot_count==4 and carrier.mass==total and ms.freeze,"D01 mount",[carrier.mass,carrier.center_of_mass,carrier.inertia])
	if not link.mounted:
		print(link.clamp_on())
		finish()
		return
	await shot("mounted")
	world.dock_control(KEY_TAB)
	check(world.ship==ms,"D01 MS selected")
	for index in 5:
		world.operate(index)
		await wait_frames(170 if index==1 else 9)
	check(ms.online() and not carrier.online() and ms.drive.lift==0,"D01 independent bus")
	world.dock_control(KEY_TAB)
	check(world.ship==carrier and link.release()!="","D01 SFS selected")
	await start()
	ship.pilot.move.y=1
	await hold("carried",5)
	ship.pilot.clear_input()
	await hold("stabilize",3)
	check(link.mounted and carrier.height()>12 and ms.drive.lift==0 and ms.online(),"D01 carried",[carrier.height(),ms.global_position,carrier.mount_n])
	if not link.mounted:
		finish()
		return
	await shot("carried")
	ship.pilot.turn.y=0.18
	await hold("rotate",0.7)
	ship.pilot.clear_input()
	var prior: Vector3=ms.global_position
	var old_vel: Vector3=carrier.linear_velocity
	world.dock_control(KEY_U)
	check(link.released and world.ship==ms and ms.mass+carrier.mass==total and not ms.freeze and prior.distance_to(ms.global_position)<0.005 and link.separation.dp<0.1 and link.separation.dl<2 and absf(link.separation.de)<1,"D02 release",link.separation)
	ship=ms
	ship.pilot.move.y=1
	await wait_frames(90)
	ship.pilot.clear_input()
	check(not ms.launching and ms.linear_velocity.y< -1 and ms.linear_velocity.y>carrier.linear_velocity.y+4 and ms.global_position.y>carrier.global_position.y+10 and ms.drive.lift>0 and carrier.linear_velocity.y<old_vel.y-2,"D02 independent bodies",[ms.position,carrier.position,ms.linear_velocity,carrier.linear_velocity])
	await shot("released")
	check(carrier.mount_n>0 and carrier.mount_n<50000,"four point load",carrier.mount_n)
	if report!="": FileAccess.open(report+"/coupling.json",FileAccess.WRITE).store_string(JSON.stringify(link.events,"  "))
	world.audio.stop_all()
	world.queue_free()
	await process_frame
	OS.delay_msec(350)
	await process_frame
	finish()
