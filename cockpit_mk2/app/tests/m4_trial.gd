extends "res://tests/trial_pilot.gd"

# Pilot input only. No position resets, direct leg commands or goal changes.
func run() -> void:
	change_scene_to_file("res://trials/desk.tscn")
	await scene_changed
	current_scene.experimental.button_pressed=true
	current_scene.switches.legs.button_pressed=true
	current_scene.switches.ankle.button_pressed=true
	current_scene.switches.surface.button_pressed=true
	var cone:="--cone" in OS.get_cmdline_user_args()
	if cone: current_scene.cone.button_pressed=true
	if "--m48" in OS.get_cmdline_user_args():
		current_scene.mount_axis.select(2 if "--thigh" in OS.get_cmdline_user_args() else 1)
	current_scene.detail.button_pressed=true
	current_scene.choices[1].pressed.emit()
	await scene_changed
	world=current_scene
	body=world.ship
	trial=world.trial
	await fly(1.5)
	check(body.rig.stage==6 and body.ready_to_jump(),"M4.6 from trial menu")
	if "--m48" in OS.get_cmdline_user_args():
		check(body.drive.bank.cone.phase==5 and body.drive.bank.cone.thigh==("--thigh" in OS.get_cmdline_user_args()),"M4.8 menu")
	elif cone: check(body.drive.bank.cone!=null and body.drive.bank.cone.adaptive and body.drive.bank.cone.degrees==30,"M4.7-C from trial menu")
	for hop in 9:
		if trial.final: break
		var remaining:float=trial.course.goal().at.y+body.position.z
		# Respect the thermal hysteresis. Wait on the ground with the pump
		# running until both main engines recover, then select the next hop.
		var wait_ticks:=0
		while body.machine.factor("THR_L")<0.99 or body.machine.factor("THR_R")<0.99:
			if wait_ticks>=2400: break
			await physics_frame
			wait_ticks+=1
		if wait_ticks>0: print("M4 COOL ",wait_ticks/60.0," s")
		if trial.final: break
		var hold:=2.9 if remaining>60 else (2.35 if remaining>35 else 1.7)
		# Avoid the uneven lip at 265 m where preload loses a foot.
		if cone and trial.course.index==2 and remaining>70 and remaining<100: hold=2.35
		# The thigh axis lands short of the roof if the fourth hop is only 1.7 s.
		if "--thigh" in OS.get_cmdline_user_args() and hop==3: hold=2.35
		if cone and body.plant.energy<30000000: await fly(9.0)
		await fly(hold,Vector3(0,1,-1))
		await fly(0.35)
		body.flight_control.request_level(body)
		body.flight_control.release_level()
		for tick in 1050:
			if trial.final or body.ground: break
			await physics_frame
		await fly(0.7)
		print("M4 TRIAL ",hop," ",body.position," ",body.mode()," ",trial.course.index," ",trial.course.reason)
		if not body.ground: break
	check(trial.course.outcome=="SUCCESS","M4 mobility route")
	if not trial.final: trial.abort()
	print("REPORT ",trial.logbook.directory)
	trial.view.back.pressed.emit()
	await scene_changed
	OS.delay_msec(300)
	await process_frame
	finish()
