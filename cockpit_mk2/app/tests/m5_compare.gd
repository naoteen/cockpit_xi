extends "res://tests/m4_compare.gd"

# Reproduce the approach geometry of the hand-flown sessions with fixed
# initial conditions. Compare every tick, including the sign of velocity.
const CASES := {
	"counter":[52.4,Vector3(0,-21,-10.9),-20.0],
	"low":[30.0,Vector3(0,-9,-12),0.0],
	"side":[75.0,Vector3(20,-2,0),0.0],
	"early":[18.0,Vector3(-13,14,-5),-38.0],
	"forward":[0.0,Vector3.ZERO,0.0],
	"back":[0.0,Vector3.ZERO,0.0]
}

func run() -> void:
	var floor_body := StaticBody3D.new()
	var col := CollisionShape3D.new()
	col.shape = BoxShape3D.new()
	col.shape.size = Vector3(2000,1,2000)
	col.position.y = -0.5
	floor_body.add_child(col)
	root.add_child(floor_body)
	await physics_frame
	var results := {}
	for key in CASES:
		for exp in [false,true]:
			var name: String = key+("_legs" if exp else "_ref")
			results[name]=await trace(key,exp)
			print("M5 ",name," ",results[name])
	var path:=OS.get_environment("SFS_REPORT")+"/m5.json"
	var file:=FileAccess.open(path,FileAccess.WRITE)
	file.store_string(JSON.stringify(results,"  "))
	file.close()
	var golden:="res://tests/m46_flight.json"
	if not "--record" in OS.get_cmdline_user_args():
		check(FileAccess.file_exists(golden),"M4.6 reference")
		if FileAccess.file_exists(golden):
			var reference:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(golden))
			for key in results:
				check(reference[key].hash==results[key].hash and reference[key].stand==results[key].stand,key+" M4.6 trajectory")
	finish()

func trace(key:String, exp:bool) -> Dictionary:
	var b:=Heavy.new()
	root.add_child(b)
	if exp: Rig.install(b,{"legs":true})
	power_up(b)
	for i in 60: await physics_frame
	var initial:Array=CASES[key]
	var approach:bool=initial[0]>0
	if approach:
		b.pilot.move=Vector3.UP
		for i in 186: await physics_frame
		b.pilot.clear_input()
		b.position=Vector3.UP*(b.stance_m+initial[0])
		b.rotation=Vector3(deg_to_rad(initial[2]),0,0)
		b.linear_velocity=initial[1]
		b.angular_velocity=Vector3.ZERO
		level(b)
	else:
		b.pilot.move=Vector3(0,1,-1 if key=="forward" else 1)
	var r:={"flare":-1,"touch":-1,"stand":-1,"peak":0.0,"reverse":0.0,"opposed":0.0,"travel":0.0,"sink":0.0,"residual":0.0}
	var hash:=HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	var direction:Vector3=initial[1]
	direction.y=0
	direction=direction.normalized()
	for n in 800:
		if not approach and n==100: b.pilot.clear_input()
		if not approach and n==140: level(b)
		b.flight_control.finish_input(b)
		await physics_frame
		if n==60:
			var obs:Dictionary=b.panel.current
			var data=preload("res://scripts/ui/display_data.gd")
			check(data.valid(obs,"velocity_world",b.sim_time),"fresh velocity")
			check(not data.valid(obs,"velocity_world",b.sim_time+0.4),"stale velocity")
			check(not data.valid(obs,"velocity_world",obs.sim_time_s-0.1),"future velocity")
			var foreign:=obs.duplicate()
			foreign.machine_id="other"
			check(not data.valid(foreign,"velocity_world",b.sim_time),"foreign observation")
		if exp and approach and n==0:
			b.snapshot()
			var estimate:Dictionary=b.panel.current.landing.value
			check(not estimate.is_empty(),"estimate "+key)
			if not estimate.is_empty():
				print("M5 ESTIMATE ",key," ",estimate.distance_m," ± ",estimate.spread_m)
				var expected:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://tests/m46_flight.json"))[key+"_legs"]
				check(absf(estimate.distance_m-expected.travel)<=estimate.spread_m,"flat case within displayed spread")
				check(preload("res://scripts/ui/display_data.gd").landing(b.panel.current,b.sim_time+0.4).is_empty(),"stale estimate")
				check(estimate.point.is_finite() and estimate.spread_m>0,"finite landing")
			check(b.plant.spare_w>=0 and b.panel.current.mk2.legs_m4.fcs_spare_kn>=0,"reserve")
		hash.update(var_to_bytes([b.position,b.quaternion,b.linear_velocity,b.angular_velocity,b.drive.delivered_wrench,b.plant.energy,b.plant.temperature,b.foot_count,b.firing,b.mode()]))
		if b.firing and r.flare<0: r.flare=n
		if n>40 and b.contact and r.touch<0: r.touch=n
		if r.touch<0:
			var v:Vector3=b.linear_velocity
			r.peak=maxf(r.peak,b.height())
			r.reverse=maxf(r.reverse,-v.dot(direction))
			r.opposed=maxf(r.opposed,-b.global_basis.y.dot(direction))
			r.travel=Vector2(b.position.x,b.position.z).length()
			r.sink=-v.y
			r.residual=Vector2(v.x,v.z).length()
		elif b.mode()=="STAND":
			r.stand=n
			break
	if exp and key=="counter":
		b.machine.inject("sensor",b.sim_time)
		b.snapshot()
		check(not b.panel.current.landing.valid and b.panel.current.landing.value==null,"sensor loss")
		b.plant.instruments=false
		b.snapshot()
		check(not b.panel.current.has("landing") and not b.panel.current.sensors.velocity_world.valid,"power loss")
	r.hash=hash.finish().hex_encode()
	check(r.touch>r.flare and r.flare>=0 and r.stand>r.touch,key+" landing")
	if key=="counter" and exp: check(r.opposed>0.25 and r.reverse>0.1,"counter and reversal")
	b.free()
	await physics_frame
	return r
