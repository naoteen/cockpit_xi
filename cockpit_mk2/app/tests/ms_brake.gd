extends SceneTree

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var world=load("res://scenes/heavy.tscn").instantiate()
	set_meta("tern_start","hot")
	root.add_child(world)
	var ship=world.ship
	for n in 60:
		await physics_frame
	ship.pilot.move=Vector3.UP
	var peak:=0.0
	var limited:=0
	for n in 186:
		await physics_frame
		peak=maxf(peak,ship.plant.requested.values().reduce(func(a,b): return a+b,0.0))
		if ship.plant.starved!="": limited+=1
	print("jump peak W ",peak," limited frames ",limited," height ",ship.height())
	ship.position.y=ship.stance_m+24
	ship.rotation=Vector3(0.15,0.2,-0.22)
	ship.linear_velocity=Vector3(7,-13,-12)
	ship.pilot.clear_input()
	var event:=InputEventJoypadButton.new()
	event.button_index=JOY_BUTTON_LEFT_STICK
	event.pressed=true
	world._input(event)
	event.pressed=false
	world._input(event)
	var trace:=FileAccess.open(OS.get_environment("SFS_REPORT")+"/ms.csv",FileAccess.WRITE) if OS.has_environment("SFS_REPORT") else null
	var brake_limited:=0
	var saw_coast:=false
	var saw_flare:=false
	var landed:=false
	var speed:=0.0
	var sink:=0.0
	var rise:=false
	for n in 420:
		await physics_frame
		if trace:
			var v: Vector3=ship.linear_velocity
			var r: Vector3=ship.rotation
			trace.store_csv_line([n,ship.height(),v.x,v.y,v.z,r.x,r.y,r.z,ship.firing,ship.contact,ship.drive.lift,ship.plant.load_w,ship.plant.energy])
		if ship.plant.starved!="": brake_limited+=1
		if n>12 and not ship.firing and ship.drive.recovery_force.dot(ship.drive.local_up)<1.0: saw_coast=true
		if ship.firing and ship.drive.recovery_force.dot(ship.drive.local_up)>1000: saw_flare=true
		if n%30==0: print("t ",n," h ",ship.height()," v ",ship.linear_velocity," roll ",ship.rotation.z," limit ",ship.plant.starved)
		if ship.linear_velocity.y>0.1 and not ship.contact: rise=true
		if not landed and ship.contact:
			landed=true
			print("contact ",speed," sink ",sink)
			break
		speed=Vector2(ship.linear_velocity.x,ship.linear_velocity.z).length()
		sink=-ship.linear_velocity.y
	for n in 100:
		await physics_frame
	print("brake limited frames ",brake_limited," coast before flare ",saw_coast," flare fired ",saw_flare)
	print("end ",ship.mode()," feet ",ship.foot_count," tilt ",ship.global_basis.y.y)
	var ok: bool=landed and not rise and speed<1 and sink<6.5 and saw_coast and saw_flare and ship.ground and ship.foot_count==4
	if trace: trace.close()
	world.audio.stop_all()
	world.queue_free()
	await process_frame
	OS.delay_msec(350)
	await process_frame
	quit(0 if ok else 1)
