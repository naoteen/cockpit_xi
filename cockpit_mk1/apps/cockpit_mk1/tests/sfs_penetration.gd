extends "res://tests/sfs_view.gd"

func run() -> void:
	for powered in [false,true]:
		world=preload("res://scenes/heavy.tscn").instantiate()
		root.add_child(world)
		ship=world.ship
		if powered:
			await wait_frames(55)
			for i in 5:
				world.operate(i)
				await wait_frames(170 if i==1 else 10)
		else:
			await wait_frames(55)
		ship.position.y+=16
		ship.linear_velocity=Vector3(0,-25,0)
		var minimum:=0.0
		var bottom:=false
		var stopped:=false
		for i in 240:
			await physics_frame
			for side in ship.legs.SIDES:
				var foot: Vector3=ship.to_global(ship.legs.sole[ship.legs.SIDES.find(side)])
				var terrain: float=world.art.field.surface(foot)
				minimum=minf(minimum,foot.y-terrain)
			bottom=bottom or ship.legs.stroke.max_axis_index()>=0 and ship.legs.stroke[ship.legs.stroke.max_axis_index()]>0.80
			if ship.ground and absf(ship.linear_velocity.y)<0.45:
				stopped=true
				break
		check(stopped and bottom and minimum> -0.12 and not ship.hull_contact,"terrain bottom stop powered="+str(powered),[minimum,ship.height(),ship.legs.stroke,ship.linear_velocity])
		world.audio.stop_all()
		world.queue_free()
		await process_frame
		await process_frame
	OS.delay_msec(350)
	await process_frame
	finish()
