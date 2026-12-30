extends "res://tests/sfs_jump.gd"

func trial(pitch: float, roll: float, slope: float, repeat: bool) -> void:
	var floor_body:=StaticBody3D.new()
	var col:=CollisionShape3D.new()
	col.shape=BoxShape3D.new()
	col.shape.size=Vector3(100,1,100)
	col.position.y=-0.5
	floor_body.add_child(col)
	floor_body.rotation.z=deg_to_rad(slope)
	root.add_child(floor_body)
	ship=Heavy.new()
	root.add_child(ship)
	ship.position.y=ship.stance_m+2.7
	ship.rotation_degrees=Vector3(pitch,0,roll)
	ship.linear_velocity=Vector3(0,-3.5,0)
	ship.plant.battery=true
	ship.plant.instruments=true
	ship.plant.arm=true
	ship.plant.bus=true
	ship.plant.generator="ONLINE"
	ship.plant.cooling="AUTO"
	ship.assist=false
	if repeat: ship.pilot.move.y=1
	var touch:=-1.0
	var ready:=-1.0
	var lift:=-1.0
	var stand:=-1.0
	var sink:=0.0
	var peak:=0.0
	var energy:=0.0
	var hull:=false
	var aligned:=true
	var stand_angle:=0.0
	for i in 180:
		await physics_frame
		if ship.tick<2: continue
		var angle: float=rad_to_deg(acos(clampf(ship.global_basis.y.y,-1,1)))
		hull=hull or ship.hull_contact
		if ship.foot_count>0 and touch<0:
			touch=ship.sim_time
			sink=-ship.linear_velocity.y
			if repeat: ship.pilot.move.y=0
			for side in ship.legs.SIDES:
				var normal: Vector3=ship.global_basis*ship.poses["FOOT_"+side].basis.y
				aligned=aligned and normal.dot(floor_body.global_basis.y)>0.999
		if touch<0: continue
		var age: float=ship.sim_time-touch
		if repeat and age>0.0: ship.pilot.move.y=1
		energy+=ship.plant.delivered.legs/60
		peak=maxf(peak,ship.legs.shock_n.y)
		if ship.ground and stand<0:
			stand=age
			stand_angle=angle
		if ship.ready_to_jump() and ready<0: ready=age
		if ship.launching and not ship.contact and ship.linear_velocity.y>0:
			lift=age
			break
		if trace: trace.store_csv_line([pitch,roll,slope,age,ship.mode(),angle,ship.foot_count,ship.legs.stroke.x,ship.legs.stroke.y,ship.legs.stroke.z,ship.legs.stroke.w,ship.legs.load_n.x,ship.legs.load_n.y,ship.legs.load_n.z,ship.legs.load_n.w,ship.plant.delivered.legs,ship.linear_velocity.y])
	var ok: bool=aligned and not hull and stand>=0 and stand_angle<3.5 and energy>0 and (lift>=0.3 and lift<=0.5 if repeat else ship.ground and absf(ship.rotation_degrees.x)<0.5 and absf(ship.rotation_degrees.z)<0.5)
	check(ok,"STAND and relaunch" if repeat else "STAND settle",[pitch,roll,slope,stand,stand_angle,ready,lift,sink,peak,energy,ship.rotation_degrees,ship.foot_count,aligned])
	ship.queue_free()
	floor_body.queue_free()
	await physics_frame

func run() -> void:
	trace=FileAccess.open(report+"/stand.csv",FileAccess.WRITE)
	trace.store_line("pitch,roll,slope,t_s,phase,tilt_deg,feet,fl_m,fr_m,rl_m,rr_m,fl_N,fr_N,rl_N,rr_N,leg_W,vy")
	for angles in [[0,0,0],[8,0,0],[-8,0,0],[0,8,0],[0,-8,0],[6,4,0],[0,0,5],[5,0,4]]:
		await trial(angles[0],angles[1],angles[2],true)
	for angles in [[16,0,0],[-16,0,0],[0,16,0],[0,-16,0],[10,8,0],[12,0,0],[-12,0,0],[0,0,5],[6,4,0]]:
		await trial(angles[0],angles[1],angles[2],false)
	trace.close()
	finish()
