extends "res://tests/sfs_5b.gd"

func trial(tag: String, stick: Vector3, vs: bool, sideslip:=0.0) -> void:
	ship=SFS.new()
	root.add_child(ship)
	ship.position.y=600
	ship.linear_velocity=Vector3.FORWARD.rotated(Vector3.UP,deg_to_rad(sideslip))*180
	ship.leg=0
	ship.target=0
	var p=ship.plant
	p.battery=true
	p.instruments=true
	p.arm=true
	p.bus=true
	p.generator="ONLINE"
	p.cooling="AUTO"
	ship.throttle=1
	ship.speed_mode=false
	ship.collective=0.09*ship.mass*ship.cfg.gravity/ship.cfg.lift_n
	ship.drive.lift_spool=ship.collective*ship.cfg.lift_n
	ship.drive.cruise_spool=ship.cfg.forward_n
	ship.drive.incidence=0.91*ship.mass*ship.cfg.gravity/(ship.cfg.wing_k*180*180)
	if vs: op("HOVER")
	var peak_slip:=0.0
	var max_error:=0.0
	var last_error:=0.0
	var heading:=0.0
	var path:=0.0
	var climb:=0.0
	var max_res:=0.0
	var max_roll:=0.0
	ship.pilot.turn=stick
	for i in 480:
		await physics_frame
		if ship.tick<2: continue
		var v: Vector3=ship.linear_velocity-ship.wind
		var local: Vector3=ship.global_basis.inverse()*v
		var beta:=rad_to_deg(asin(clampf(local.normalized().x,-1,1)))
		last_error=rad_to_deg(Vector3.FORWARD.angle_to(local))
		max_res=maxf(max_res,absf(ship.drive.last.residual))
		peak_slip=maxf(peak_slip,absf(beta))
		max_roll=maxf(max_roll,absf(ship.rotation_degrees.z))
		max_error=maxf(max_error,last_error)
		if i==239:
			heading=ship.rotation_degrees.y
			path=rad_to_deg(atan2(-v.x,-v.z))
			climb=v.y
			ship.pilot.clear_input()
		if trace and i%6==0:
			trace.store_csv_line([tag,vs,i/60.0,v.length(),v.y,ship.rotation_degrees.z,ship.rotation_degrees.x,ship.rotation_degrees.y,rad_to_deg(atan2(-v.x,-v.z)),beta,last_error,ship.drive.last.residual])
	var ok: bool=last_error<2 and max_res<20
	if sideslip==0: ok=ok and peak_slip<6 and max_error<9
	if stick.y!=0:
		ok=ok and path*signf(stick.y)>8
		if vs: ok=ok and absf(climb)<1.0
	if stick.z!=0: ok=ok and path*signf(stick.z)>3 and max_roll>16
	if stick.x!=0: ok=ok and climb*signf(stick.x)>12
	check(ok,tag+" vs="+str(vs),[heading,path,climb,peak_slip,max_error,last_error,max_res,max_roll])
	ship.queue_free()
	await physics_frame

func run() -> void:
	print("deg heading, course, vy m/s at 4s / peak beta, peak error, error at 8s, residual W, peak roll")
	trace=FileAccess.open(report+"/alignment.csv",FileAccess.WRITE)
	trace.store_line("trial,vs,s,tas,vy,roll,pitch,heading,course,beta,error_deg,residual_w")
	for vs in [true,false]:
		await trial("yaw",Vector3.UP,vs)
		await trial("bank",Vector3.BACK,vs)
		await trial("pitch",Vector3.RIGHT*0.65,vs)
		await trial("dive",Vector3.LEFT*0.65,vs)
	await trial("skid",Vector3.ZERO,true,35)
	await trial("right",Vector3.DOWN,true)
	var rig=SFS.new()
	root.add_child(rig)
	for x in [-120.0,0.0,120.0]:
		for turn in [-0.4,0.0,0.4]:
			var wind_body:=Vector3(x,18,-130)
			var w:=Vector3(turn,turn,0)
			var air: Dictionary=rig.drive.air(wind_body,0,w)
			var watts: float=air.side.dot(wind_body)+air.tail_moment.dot(w)
			check(watts<=0 and air.side.x*x<=0,"passive transverse power",watts)
	check(rig.drive.air(Vector3(2,0,-3),0).side.is_zero_approx(),"low speed fins inactive")
	rig.queue_free()
	trace.close()
	finish()
