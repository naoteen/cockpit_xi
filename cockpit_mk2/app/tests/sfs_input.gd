extends "res://tests/sfs_view.gd"

func axis(axis_id: JoyAxis,value: float) -> void:
	var event:=InputEventJoypadMotion.new()
	event.axis=axis_id
	event.axis_value=value
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func press(key: Key,down: bool) -> void:
	var event:=InputEventKey.new()
	event.physical_keycode=key
	event.pressed=down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func run() -> void:
	world=preload("res://scenes/sfs.tscn").instantiate()
	root.add_child(world)
	ship=world.ship
	await start()
	world.read_controls=true
	press(KEY_SPACE,true)
	await wait_frames(130)
	press(KEY_SPACE,false)
	await wait_frames(170)
	axis(JOY_AXIS_LEFT_Y,1)
	await wait_frames(140)
	axis(JOY_AXIS_LEFT_Y,0)
	check(ship.linear_velocity.z>2 and ship.throttle==0 and absf(ship.rotation.z)<0.01,"stick reverse",ship.linear_velocity)
	await wait_frames(90)
	axis(JOY_AXIS_LEFT_X,1)
	axis(JOY_AXIS_RIGHT_X,1)
	axis(JOY_AXIS_RIGHT_Y,-1)
	await wait_frames(2)
	check(ship.pilot.turn==Vector3(-1,-1,-1) and ship.pilot.move==Vector3.ZERO,"yaw + pitch + roll",ship.pilot.turn)
	axis(JOY_AXIS_LEFT_X,0)
	axis(JOY_AXIS_RIGHT_X,0)
	axis(JOY_AXIS_RIGHT_Y,0)
	var pad:=InputEventJoypadButton.new()
	pad.button_index=JOY_BUTTON_DPAD_RIGHT
	pad.pressed=true
	Input.parse_input_event(pad)
	Input.flush_buffered_events()
	await wait_frames(4)
	pad.pressed=false
	Input.parse_input_event(pad)
	Input.flush_buffered_events()
	check(world.aim.x<0 and ship.pilot.turn==Vector3.ZERO and ship.pilot.move==Vector3.ZERO,"dpad gaze only",world.aim)
	press(KEY_W,true)
	await wait_frames(140)
	press(KEY_W,false)
	check(ship.linear_velocity.z< -2 and ship.throttle==0,"W forward translation",ship.linear_velocity)
	axis(JOY_AXIS_TRIGGER_RIGHT,0.7)
	await wait_frames(60)
	axis(JOY_AXIS_TRIGGER_RIGHT,0)
	await wait_frames(2)
	var lever: float=ship.throttle
	await wait_frames(30)
	check(lever>0.2 and lever<0.4 and ship.throttle==lever and ship.hover,"RT partial, latch, no mode toggle",lever)
	axis(JOY_AXIS_TRIGGER_LEFT,1)
	await wait_frames(65)
	axis(JOY_AXIS_TRIGGER_LEFT,0)
	check(ship.throttle==0 and ship.hover,"LT decreases, idle floor")
	press(KEY_I,true)
	await wait_frames(30)
	press(KEY_I,false)
	check(ship.throttle>0.19 and ship.throttle<0.26,"I throttle up",ship.throttle)
	press(KEY_K,true)
	await wait_frames(40)
	press(KEY_K,false)
	check(ship.throttle==0,"K throttle down")
	var b:=InputEventJoypadButton.new()
	b.button_index=JOY_BUTTON_B
	b.pressed=true
	Input.parse_input_event(b)
	Input.flush_buffered_events()
	await wait_frames(2)
	check(world.auto_lock and ship.hover and ship.online(),"B toggles lock")
	world.audio.stop_all()
	world.queue_free()
	await process_frame
	OS.delay_msec(350)
	await process_frame
	finish()
