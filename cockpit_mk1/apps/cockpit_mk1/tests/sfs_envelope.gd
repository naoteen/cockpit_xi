extends "res://tests/sfs_jump.gd"

func run() -> void:
	pad_heavy()
	await advance(1.0)
	for key in ["BATTERY","GEN","BUS","COOL","ARM"]:
		op(key)
		await advance(2.85 if key=="GEN" else 0.15)
	var rest: Transform3D=ship.global_transform
	ship.pilot.move=Vector3(1,0,-1)
	ship.pilot.turn=Vector3.ONE
	await advance(3.0)
	var dx:=rest.origin.distance_to(ship.position)
	var da:=rest.basis.get_rotation_quaternion().angle_to(ship.quaternion)
	check(ship.ready_to_jump() and dx<0.002 and da<0.002 and ship.plant.drive_w==0 and ship.drive.last.torque.is_zero_approx(),"ground lock drift m/rad/W",[dx,da,ship.plant.drive_w])
	ship.pilot.clear_input()
	ship.pilot.move.y=1
	await advance(3.4)
	check(not ship.launching and ship.linear_velocity.y>10 and ship.drive.lift<1,"held launch cuts off",[ship.height(),ship.linear_velocity.y])
	ship.pilot.clear_input()
	await advance(0.2)
	ship.pilot.move.y=1
	await advance(0.5)
	check(not ship.launching and ship.drive.lift<1,"second press ascending")
	var falling:=false
	var reboost:=false
	var peak_m:=0.0
	var braking:=false
	var min_sink:=INF
	var sink_ticks:=0
	for i in 2100:
		await physics_frame
		peak_m=maxf(peak_m,ship.height())
		if ship.foot_count>0 or ship.legs.phase=="ABSORB": break
		if ship.linear_velocity.y< -1.0:
			falling=true
			sink_ticks+=1
			if sink_ticks==60: ship.pilot.move.y=0
			if sink_ticks==90: ship.pilot.move.y=1
			if sink_ticks>120: min_sink=minf(min_sink,-ship.linear_velocity.y)
		if falling and (ship.linear_velocity.y>=-0.5 or ship.launching): reboost=true
		if ship.drive.lift>ship.mass*ship.cfg.gravity: braking=true
	await advance(4)
	check(falling and braking and not reboost and min_sink>2.9 and min_sink<4 and ship.ground and ship.drive.lift==0 and not ship.launching,"held descent, re-press, no bounce launch",[peak_m,min_sink,sink_ticks,ship.mode(),ship.block_reason])
	ship.pilot.clear_input()
	await advance(0.3)
	ship.pilot.move.y=1
	await advance(0.05)
	ship.pilot.clear_input()
	await advance(0.6)
	check(not ship.contact and ship.linear_velocity.y>0 and not ship.launching,"short tap after release",ship.height())
	# Independent load calculation for banked forward thrust plus leg jets.
	var up:=Vector3(0.42,0.65,-0.64).normalized()
	var d=ship.drive
	d.local_up=up
	d.upward_limit_n=31000
	var force: Vector3
	for i in 70:
		var port: Dictionary=d.step(1.0/60,Vector3.ZERO,Vector3.ZERO,Vector3(1,1,-1),Vector3.ZERO,false)
		force=port.force
	check(force.dot(up)<=31001 and force.dot(up)>30000,"tilted jets share world-up limit",force.dot(up))
	finish()
