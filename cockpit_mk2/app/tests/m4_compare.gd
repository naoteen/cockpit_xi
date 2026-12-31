extends "res://tests/m2_compare.gd"

func run() -> void:
	var floor_body := StaticBody3D.new()
	var col := CollisionShape3D.new()
	col.shape = BoxShape3D.new()
	col.shape.size = Vector3(2000,1,2000)
	col.position.y = -0.5
	floor_body.add_child(col)
	root.add_child(floor_body)
	await physics_frame
	var stage := int(OS.get_cmdline_user_args()[-1])
	var results := {}
	if stage>=1: await cancel_preload(stage)
	var cases:=["forward","vertical","brake30"]
	if stage>=4: cases+=["approach","side","diagonal"]
	if stage>=5: cases+=["side_jump","diagonal_jump","crosswind"]
	for test in cases:
		var ref := await measure(test,false)
		var exp := await measure(test,true)
		if stage>=4: results[test]={"m43":await measure(test,true,true)}
		results.get_or_add(test,{}).merge({"ref":ref,"exp":exp})
		print("M4 ",test," ",exp.peak," ",exp.travel," ",exp.horizontal," ",exp.flare," ",exp.contact," ",exp.stand)
		check(exp.lift_tick>=0 and exp.peak>1,test+" flight")
		if stage==0 or test=="vertical":
			check(absf(ref.peak-exp.peak)<0.01 and absf(ref.travel-exp.travel)<0.01,test+" reference")
			check(ref.flare==exp.flare and ref.contact==exp.contact and ref.stand==exp.stand,test+" reference timing")
		if test=="forward" and stage>=1:
			check(exp.pitch>3 and exp.stroke>0.2 and exp.foot_shift<0.15,"planted preload")
		if stage>=2:
			check(exp.wrench_error<1.0,"delivered wrench")
			if test=="forward": check(exp.knee_swing>0.1 and exp.axis_change>0.01,"leg-mounted nozzles follow joints")
		if stage>=3 and test in ["forward","vertical","brake30"]:
			check(exp.stand>exp.contact and exp.contact>exp.flare and exp.horizontal<0.5,test+" landing")
		if stage>=4 and test=="approach": check(exp.sweep>0.1 and exp.stand>exp.contact,"foot sweep and stand")
		if stage>=5 and test in ["side_jump","diagonal_jump"]:
			check(exp.side_swing>0.1 and exp.lateral_speed>1 and exp.stand>exp.contact,test+" takeoff")
		if stage>=5 and test in ["side","diagonal","crosswind"]:
			check(exp.stand>exp.contact and exp.horizontal<1.0 and exp.side_swing>0.1,test+" lateral braking")
		if test=="forward" and stage>=3:
			check(exp.forward>1 and exp.main_angle>3 and exp.coast<1,"inclined launch and cutoff")
	if stage>=4:
		results["repeat"]={"ref":await repeat_jump(0),"m43":await repeat_jump(3),"exp":await repeat_jump(stage)}
	var file := FileAccess.open(OS.get_environment("SFS_REPORT")+"/m4-"+str(stage)+".json",FileAccess.WRITE)
	file.store_string(JSON.stringify(results,"  "))
	file.close()
	finish()

func configuration(stage:int) -> Dictionary:
	return {"surface":true,"ankle":true,"stage":stage}

func repeat_jump(stage:int) -> Dictionary:
	var b:=Heavy.new()
	root.add_child(b)
	if stage>0: Rig.install(b,configuration(stage))
	power_up(b)
	for i in 60: await physics_frame
	var start:float=b.plant.energy
	var gaps: Array[float]=[]
	var contact:=-1
	var launches:=0
	var battery_low:=start
	var hottest:=0.0
	for n in 1600:
		if n==0: b.pilot.move=Vector3.UP
		if b.foot_count==0 and b.launching and b.linear_velocity.y>0 and (launches==0 or contact>=0):
			launches+=1
			if contact>=0: gaps.append((n-contact)/60.0)
			contact=-1
			if launches==3: break
		if b.launching and b.launch_time>0.8: b.pilot.clear_input()
		if b.foot_count>0 and not b.launching and launches>0 and contact<0:
			contact=n
			b.pilot.move=Vector3.UP
		await physics_frame
		battery_low=minf(battery_low,b.plant.energy)
		hottest=maxf(hottest,b.plant.temperature)
	check(gaps.size()==2 and gaps.all(func(s):return s>=0.3 and s<=0.5),"relaunch after contact",gaps)
	var result:={"gaps_s":gaps,"peak_k":hottest,"battery_min_j":battery_low,"battery_end_j":b.plant.energy,"servo_j":b.rig.servo_j if b.rig else 0.0}
	b.free()
	await physics_frame
	return result

func cancel_preload(stage:int) -> void:
	var b:=Heavy.new()
	root.add_child(b)
	Rig.install(b,{"stage":stage,"ankle":true})
	power_up(b)
	for i in 60: await physics_frame
	b.pilot.move=Vector3(0,1,-1)
	for i in 15: await physics_frame
	check(b.rig.preload_s>0 and b.foot_count==4,"preload engaged")
	b.pilot.clear_input()
	for i in 90: await physics_frame
	check(b.ground and b.rig.preload_s==0 and not b.launching and not b.queued,"release cancels preload")
	b.free()
	await physics_frame

func power_up(b) -> void:
	b.plant.battery = true
	b.plant.generator = "ONLINE"
	b.plant.bus = true
	b.plant.cooling = "AUTO"
	b.plant.allocate(1.0/60,{})
	b.command("ARM")
	b.flare = true

func sample_cone(_b,_r,_n) -> void:
	pass

func measure(test: String, experimental: bool, frozen:=false) -> Dictionary:
	var b := Heavy.new()
	root.add_child(b)
	if experimental:
		Rig.install(b,configuration(3 if frozen else int(OS.get_cmdline_user_args()[-1])))
	power_up(b)
	for i in 60: await physics_frame
	var start: Vector3 = b.position
	var feet: Array[Vector3]=[]
	for foot in b.legs.sole: feet.append(b.to_global(foot))
	var r := {"lift_tick":-1,"peak":0.0,"travel":0.0,"forward":0.0,"pitch":0.0,"stroke":0.0,"foot_shift":0.0,"main_angle":0.0,"coast":0.0,"side_travel":0.0,"lateral_speed":0.0,"side_swing":0.0,"sweep":0.0,"foot_speed":0.0,"knee_swing":0.0,"axis_change":0.0,"wrench_error":0.0,"flare":-1,"contact":-1,"stand":-1}
	if test in ["brake30","approach","side","diagonal","crosswind"]:
		b.pilot.move = Vector3.UP
		for i in 186: await physics_frame
		b.pilot.clear_input()
		b.position.y = b.stance_m+(30 if test=="approach" else 75)
		b.linear_velocity = {"approach":Vector3(0,-9,-12),"brake30":Vector3(0,-2,-30),
			"side":Vector3(20,-2,0),"diagonal":Vector3(14,-2,-14),"crosswind":Vector3(-14,-2,-14)}[test]
		if test=="crosswind": b.rotation.y=deg_to_rad(75)
		level(b)
		r.lift_tick=0
	else:
		b.pilot.move = Vector3(1 if test in ["side_jump","diagonal_jump"] else 0,1,-1 if test in ["forward","diagonal_jump"] else 0)
	for n in 900 if b.drive.bank and b.drive.bank.cone else 650:
		if n==100: b.pilot.clear_input()
		if n==140 and test in ["forward","vertical","side_jump","diagonal_jump"]: level(b)
		b.flight_control.finish_input(b)
		await physics_frame
		if experimental: sample_cone(b,r,n)
		if r.lift_tick<0:
			if b.foot_count==0: r.lift_tick=n
			else:
				r.pitch=maxf(r.pitch,-b.rotation_degrees.x)
				r.stroke=maxf(r.stroke,b.legs.stroke.x-b.legs.stroke.z)
				for i in 4:
					r.foot_shift=maxf(r.foot_shift,absf(b.to_global(b.legs.sole[i]).z-feet[i].z))
		if b.firing and r.flare<0: r.flare=n
		if r.lift_tick>=0 and b.contact and r.contact<0: r.contact=n
		if r.contact<0:
			r.peak=maxf(r.peak,b.height())
			r.travel=start.z-b.position.z
			r.side_travel=b.position.x-start.x
			r.forward=maxf(r.forward,-b.linear_velocity.z)
			r.lateral_speed=maxf(r.lateral_speed,b.linear_velocity.x)
			r.sink=-b.linear_velocity.y
			r.horizontal=Vector2(b.linear_velocity.x,b.linear_velocity.z).length()
		elif b.mode()=="STAND":
			r.stand=n
			break
		if n==135 and test in ["forward","vertical"]: r.coast=b.drive.left+b.drive.right
		if experimental:
			var force:=Vector3.ZERO
			var torque:=Vector3.ZERO
			var main:=Vector3.ZERO
			var bank=b.drive.bank
			if b.rig.stage>=4:
				r.sweep=maxf(r.sweep,b.rig.sweep_speed)
				r.side_swing=maxf(r.side_swing,absf(b.rig.lateral.x))
				if r.contact==n: r.foot_speed=b.rig.touch_speed
			if b.rig.stage>=2:
				r.knee_swing=maxf(r.knee_swing,absf(bank.ports[2].arm_m.z+2.55+b.center_of_mass.z))
				r.axis_change=maxf(r.axis_change,absf(bank.ports[4].direction.z))
			for i in bank.ports.size():
				var port: Dictionary=bank.ports[i]
				var f: Vector3=port.direction*bank.actual[i]
				force+=f
				torque+=port.arm_m.cross(f)
				if port.bus=="thrust": main+=f
			var wrench: Dictionary=b.drive.delivered_wrench
			r.wrench_error=max(r.wrench_error,force.distance_to(wrench.force_n),torque.distance_to(wrench.torque_nm))
			if b.launching and main.length()>1000: r.main_angle=maxf(r.main_angle,rad_to_deg((b.global_basis*main).angle_to(Vector3.UP)))
	r.battery_j=b.plant.energy
	r.temperature_k=b.plant.temperature
	b.free()
	await physics_frame
	return r
