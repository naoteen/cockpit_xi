extends "res://tests/mk2_suite.gd"
const Rig = preload("res://scripts/physics/articulation.gd")
const Heavy = preload("res://scripts/physics/heavy.gd")
const Bank = preload("res://scripts/physics/nozzle_bank.gd")

func run() -> void:
	var floor_body := StaticBody3D.new()
	var col := CollisionShape3D.new()
	col.shape = BoxShape3D.new()
	col.shape.size = Vector3(2000,1,2000)
	col.position.y = -0.5
	floor_body.add_child(col)
	root.add_child(floor_body)
	# Seed the first and subsequent bodies at the same physics-frame boundary.
	await physics_frame
	var results := {}
	for test in ["angled","brake30","lateral","jump","manual","cancel"]:
		var ref := await measure(test,false)
		var exp := await measure(test,true)
		var flags := Rig.test_features()
		print(test," REF ",ref," EXP ",exp)
		results[test] = {"baseline":ref,"experimental":exp}
		if not flags.is_empty():
			results[test].m24 = await measure(test,true,true)
			var base: Dictionary = results[test].m24
			check(base.flare==exp.flare and base.contact==exp.contact and base.stand==exp.stand and absf(base.distance-exp.distance)<0.01,test+" M2.4 timing and displacement")
		for r in [ref,exp]:
			check(r.flare>=0 and r.contact>r.flare and r.stand>=r.contact and r.feet==4,test+" FLARE / contact / STAND")
		check(absf(ref.distance-exp.distance)<0.01 and absf(ref.height-exp.height)<0.01,test+" position envelope")
		check(ref.flare==exp.flare and ref.contact==exp.contact and ref.stand==exp.stand,test+" timing")
		check(absf(ref.sink-exp.sink)<0.01 and absf(ref.horizontal-exp.horizontal)<0.01,test+" touchdown velocities")
		check(absf(ref.tilt-exp.tilt)<0.01 and absf(ref.spin-exp.spin)<0.001,test+" attitude response")
		check(absf(ref.battery_j-exp.battery_j)<100+exp.servo_j/0.96 and absf(ref.temperature_k-exp.temperature_k)<0.01,test+" energy / temperature")
	var file := FileAccess.open(OS.get_environment("SFS_REPORT")+"/compare.json",FileAccess.WRITE)
	file.store_string(JSON.stringify({"revision":Bank.REVISION if Rig.test_features().is_empty() else Rig.REVISION,"features":Rig.test_features(),"tests":results},"  "))
	file.close()
	finish()

func measure(test: String, experimental: bool, frozen:=false) -> Dictionary:
	var b := Heavy.new()
	root.add_child(b)
	if experimental: Bank.install(b)
	if experimental and not frozen and not Rig.test_features().is_empty(): Rig.install(b,Rig.test_features())
	b.plant.battery = true
	b.plant.generator = "ONLINE"
	b.plant.bus = true
	b.plant.cooling = "AUTO"
	b.plant.allocate(1.0/60,{})
	b.command("ARM")
	b.flare = true
	for i in 60: await physics_frame
	var jump := test in ["jump","manual","cancel"]
	if jump:
		b.pilot.move = Vector3.UP
	else:
		# Start from flight so LEVEL is not completed by the previous ground sample.
		b.pilot.move = Vector3.UP
		for i in 186: await physics_frame
		b.pilot.clear_input()
		b.position.y = b.stance_m+(24 if test=="angled" else 75)
		b.linear_velocity = Vector3(7,-13,-12) if test=="angled" else (Vector3(30,-2,0) if test=="lateral" else Vector3(0,-2,-30))
		if test=="angled": b.rotation = Vector3(0.15,0.2,-0.22)
		level(b)
	var start := Vector2(b.position.x,b.position.z)
	var r := {"flare":-1,"contact":-1,"stand":-1,"height":0.0,"distance":0.0,"sink":0.0,"horizontal":0.0,"tilt":0.0,"spin":0.0}
	var left := not jump
	for n in 950:
		if jump:
			if n==10: b.pilot.move.z = -0.64
			if n==60 and test!="jump": b.pilot.turn = Vector3(0.28,-0.36,0.17)
			if n==96: b.pilot.turn = Vector3.ZERO
			if n==145: b.pilot.clear_input()
			if n==164: level(b)
			if test=="cancel":
				if n==190:
					level(b)
					b.pilot.turn.y = 0.5
				if n==216: level(b)
		b.flight_control.finish_input(b)
		await physics_frame
		if not b.contact and b.height()>1: left = true
		if not left: continue
		if b.firing and r.flare<0: r.flare = n
		if b.contact and r.contact<0: r.contact = n
		if r.contact<0:
			r.height = maxf(r.height,b.height())
			r.distance = Vector2(b.position.x,b.position.z).distance_to(start)
			r.horizontal = Vector2(b.linear_velocity.x,b.linear_velocity.z).length()
			r.sink = -b.linear_velocity.y
			r.tilt = maxf(r.tilt,rad_to_deg(b.global_basis.y.angle_to(Vector3.UP)))
			r.spin = maxf(r.spin,b.angular_velocity.length())
		if r.contact>=0 and b.mode()=="STAND" and r.stand<0: r.stand = n
		if r.contact>=0 and n>=r.contact+90: break
	r.feet = b.foot_count
	r.servo_j = b.rig.servo_j if b.rig else 0.0
	r.battery_j = b.plant.energy
	r.temperature_k = b.plant.temperature
	b.free()
	await physics_frame
	return r

func level(b) -> void:
	b.flight_control.request_level(b)
	b.flight_control.release_level()
