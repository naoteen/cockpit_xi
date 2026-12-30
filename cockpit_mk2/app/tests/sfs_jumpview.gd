extends "res://tests/sfs_view.gd"
func run() -> void:
	world=preload("res://scenes/heavy.tscn").instantiate()
	root.add_child(world)
	ship=world.ship
	if bench: RenderingServer.frame_post_draw.connect(sample_frame)
	await wait_frames(55)
	for index in 5:
		world.operate(index)
		await wait_frames(170 if index==1 else 10)
	world.operate(35)
	world.set_view(true)
	for view in [["front",168],["side",90],["rear",0]]:
		world.aim=Vector2(deg_to_rad(view[1]),0.1)
		world.pose_camera()
		await wait_frames(5)
		await shot("heavy-"+view[0])
	mark("jump")
	ship.pilot.move=Vector3.UP
	await wait_frames(100)
	await shot("heavy-lift")
	await wait_frames(82)
	ship.pilot.clear_input()
	world.set_view(false)
	await wait_frames(148)
	await shot("heavy-coast")
	check(ship.height()>45 and ship.drive.lift<10,"M02 coast",ship.height())
	world.set_view(true)
	world.aim=Vector2(-.65,0.07)
	world.pose_camera()
	var slow: bool="--slow" in OS.get_cmdline_user_args()
	for i in 520:
		await physics_frame
		if ship.height()<10:
			mark("contact")
			if slow: Engine.time_scale=0.25
			break
	var jumps:=0
	var first_impact:=0.0
	for cycle in 3:
		for i in 600:
			await physics_frame
			if ship.foot_count>0:
				first_impact=ship.sim_time
				print("landing ",cycle," attitude ",ship.rotation_degrees," sink ",ship.linear_velocity.y)
				break
		if cycle==0: await shot("heavy-touchdown")
		if cycle==1:
			check(absf(ship.rotation_degrees.x)>4,"tilted landing",ship.rotation_degrees.x)
			await shot("heavy-brace")
		if cycle==1: ship.assist=true
		if slow:
			await wait_frames(70)
			Engine.time_scale=1.0
			await wait_frames(40)
		if cycle==2:
			await wait_frames(80)
			check(ship.ground and ship.foot_count==4 and ship.legs.absorbed_j>0,"M03 ready",ship.legs.absorbed_j)
			await shot("heavy-stand")
			break
		ship.pilot.move=Vector3.UP
		for i in 90:
			await physics_frame
			if ship.launching and not ship.contact and ship.linear_velocity.y>0:
				jumps+=1
				print("contact to lift ",ship.sim_time-first_impact)
				check(ship.sim_time-first_impact<=0.5,"rapid relaunch",ship.sim_time-first_impact)
				break
		await wait_frames(10)
		if cycle==0: await shot("heavy-rejump")
		await wait_frames(55)
		ship.pilot.clear_input()
		await wait_frames(95)
		# The second landing uses a tilted approach with the leg controller alone.
		if cycle==0:
			ship.assist=false
			ship.pilot.turn.x=0.36
			await wait_frames(14)
			ship.pilot.clear_input()
		for i in 260:
			await physics_frame
			if ship.linear_velocity.y<0 and ship.height()<5: break
		if cycle==0: await shot("heavy-approach")
	check(jumps==2,"two consecutive relaunches",jumps)
	mark("end")
	if bench:
		RenderingServer.frame_post_draw.disconnect(sample_frame)
		FileAccess.open(report+"/perf-jump.json",FileAccess.WRITE).store_string(JSON.stringify(stats,"  "))
	world.audio.stop_all()
	world.queue_free()
	await process_frame
	OS.delay_msec(300)
	await process_frame
	finish()
