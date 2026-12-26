extends "res://tests/mk2_suite.gd"
const Ship=preload("res://scripts/physics/mk2.gd")

func run() -> void:
	var ship=Ship.new()
	root.add_child(ship)
	ship.position.y=60
	var p=ship.plant
	p.battery=true
	p.generator="ONLINE"
	p.bus=true
	p.cooling="AUTO"
	p.instruments=true
	p.arm=true
	p.energy=p.cfg.battery_j
	var trace:=FileAccess.open(OS.get_environment("MK2_REPORT")+"/hover.csv",FileAccess.WRITE)
	trace.store_line("seconds,altitude_m,vertical_m_s,stored_j,gen_w,load_w,lift_n,hottest_jet_k")
	var max_t:=0.0
	var peak:=0.0
	var seconds:=0.0
	var base_y:=0.0
	for n in 21000:
		await physics_frame
		if n==120: base_y=ship.position.y
		if n<1: continue
		max_t=maxf(max_t,p.temperature)
		peak=maxf(peak,p.discharge)
		if n%60==0:
			trace.store_csv_line([n/60.0,ship.position.y,ship.linear_velocity.y,p.energy,p.generated,p.load_w,ship.drive.lift,p.temperature])
		if n==15000:
			check(absf(ship.position.y-base_y)<0.1 and p.energy<p.cfg.battery_j*0.2,"250s hold",ship.position.y-base_y)
		if n>120 and ship.linear_velocity.y< -0.2:
			seconds=n/60.0
			break
	trace.close()
	check(seconds>250 and p.energy<p.cfg.battery_j*0.01 and max_t<375 and peak<=p.cfg.max_discharge_w,"hover to sag [s,J,K,W]",[seconds,p.energy,max_t,peak])
	for n in 300: await physics_frame
	check(ship.linear_velocity.y< -2 and p.energy==0,"generator alone descends",[ship.linear_velocity,p.energy])
	ship.queue_free()
	await physics_frame
	ship=Ship.new()
	root.add_child(ship)
	ship.position.y=90
	p=ship.plant
	p.battery=true
	p.generator="ONLINE"
	p.bus=true
	p.cooling="AUTO"
	p.instruments=true
	p.arm=true
	for n in 90: await physics_frame
	ship.pilot.move=Vector3.RIGHT
	for n in 120: await physics_frame
	var lateral: float=ship.linear_velocity.x
	check(lateral>0.4 and lateral<0.9 and ship.drive.last.fcs_n.x>4000 and p.delivered.attitude>100000,"lateral trim [m/s,N,W]",[lateral,ship.drive.last.fcs_n,p.delivered.attitude])
	ship.pilot.move=Vector3.FORWARD
	for n in 120: await physics_frame
	check(-ship.linear_velocity.z>10*lateral and ship.drive.last.fcs_n.x<=0,"forward vs lateral",ship.linear_velocity)
	ship.pilot.clear_input()
	ship.pilot.turn.y=0.5
	for n in 30: await physics_frame
	check(ship.angular_velocity.y>0.1 and p.delivered.attitude>0,"attitude under braking",ship.angular_velocity)
	ship.queue_free()
	finish()
