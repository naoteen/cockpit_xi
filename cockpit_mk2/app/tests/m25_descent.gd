extends "res://tests/mk2_suite.gd"

func run() -> void:
	var pad := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(500,1,500)
	shape.position.y = -0.5
	pad.add_child(shape)
	root.add_child(pad)
	await physics_frame
	var ref := await drop(false)
	var exp := await drop(true)
	check(exp<ref*0.5,"300 m descent time s",[ref,exp])
	finish()

func drop(adaptive: bool) -> float:
	var b = preload("res://scripts/sfs/aircraft.gd").new()
	root.add_child(b)
	b.adaptive_descent = adaptive
	b.plant.battery = true
	b.plant.generator = "ONLINE"
	b.plant.bus = true
	b.plant.cooling = "AUTO"
	b.plant.allocate(1.0/60,{"lift":0.0})
	b.command("ARM")
	b.hover = true
	b.position.y = b.stance_m+300
	for i in 200: await physics_frame
	check(absf(b.linear_velocity.y)<0.1 and b.hover,"stable hover",b.linear_velocity)
	b.pilot.move = Vector3.DOWN
	var sink := 0.0
	for i in 10000:
		await physics_frame
		if i==600: check(absf(sink-(6.0 if adaptive else 2.1))<0.1,"high altitude sink m/s",sink)
		if b.contact:
			check(not b.damage and sink<2.2 and sink>1.2,"touchdown sink m/s",sink)
			b.free()
			await physics_frame
			return i/60.0
		sink = -b.linear_velocity.y
	check(false,"no touchdown")
	b.free()
	return INF
