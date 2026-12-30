extends "res://tests/trial_pilot.gd"

func run() -> void:
	change_scene_to_file("res://trials/desk.tscn")
	await scene_changed
	current_scene.detail.button_pressed=true
	current_scene.choices[3].pressed.emit()
	await scene_changed
	bind()
	await fly(1.5)
	check(body.rig.stage==6 and trial.course.spec.id=="TRIAL-04","menu and fixed configuration")
	await fly(2.35,Vector3(0,1,-1))
	await fly(0.35)
	check(trial.course.index==1,"observed ECHO")
	await fly(0.55)
	check(trial.encounter.phase=="PULSE","first active window")
	var previous:float=body.plant.energy
	body.plant.energy=10000
	trial.encounter.request(trial)
	check(not trial.encounter.accepted and trial.logbook.journal.back().value.reason=="LOW BATT","insufficient battery")
	body.plant.energy=previous
	var spare:float=body.plant.spare_w
	body.plant.spare_w=0
	trial.encounter.request(trial)
	check(not trial.encounter.accepted and trial.logbook.journal.back().value.reason=="LOW POWER","insufficient supply")
	body.plant.spare_w=spare
	body.machine.inject("sensor",body.sim_time)
	await fly(0.2)
	check(not body.panel.current.encounter.valid and not world.notices.active.has("ECHO  /  X ISOLATE"),"signal loss clears alert")
	trial.encounter.request(trial)
	check(not trial.encounter.accepted,"sensor loss rejects request")
	trial.abort()
	var original:String=trial.logbook.session
	check(trial.logbook.result.outcome=="ABORTED","abort")
	check(trial.logbook.journal.back().kind=="outcome" and trial.logbook.journal[-2].value.result=="CANCELLED","close active event")
	trial.view.retry.pressed.emit()
	await scene_changed
	bind()
	await fly(1.5)
	check(trial.logbook.session!=original and trial.course.index==0 and trial.encounter.phase=="SEARCH","clean retry")
	await fly(2.9,Vector3(0,1,-1))
	await fly(0.35)
	check(trial.encounter.phase=="PULSE","pulse started")
	await fly(0.35)
	check(world.notices.active.has("ECHO  /  X ISOLATE"),"confirmed alert")
	if "--capture" in OS.get_cmdline_user_args(): await capture("warning")
	var event:=InputEventJoypadButton.new()
	event.button_index=JOY_BUTTON_X
	event.pressed=true
	world._input(event)
	check(trial.encounter.accepted,"Xbox X accepted")
	world._input(event)
	var max_error:=0.0
	for n in 30:
		await physics_frame
		max_error=max(max_error,absf(body.plant.bus_error),absf(body.plant.heat_error),absf(body.drive.last.residual))
	check(max_error<0.01,"isolation balance W",max_error)
	check(body.machine.states.AIRBRAKE_L.condition=="UNPOWERED","isolated panel")
	if "--capture" in OS.get_cmdline_user_args(): await capture("isolation")
	check(absf(trial.encounter.delivered_j-240000)<1,"electrical work")
	check(absf(body.plant.bus_error)<0.01 and absf(body.plant.heat_error)<0.01,"power and heat balance",[body.plant.bus_error,body.plant.heat_error,body.drive.last.residual])
	body.flight_control.request_level(body)
	body.flight_control.release_level()
	for n in 900:
		if trial.final or body.ground: break
		await physics_frame
	await fly(0.8)
	print("M5 FIRST ",body.position," ",trial.course.index)
	if not trial.final:
		await fly(1.7,Vector3(0,1,-1))
		await fly(0.35)
		body.flight_control.request_level(body)
		body.flight_control.release_level()
		await fly(11)
	print("M5 FINAL ",body.position," ",trial.course.index," ",trial.course.reason)
	var ends:Array=trial.logbook.journal.filter(func(e): return e.kind=="pulse_end")
	check(ends.size()==2 and ends[0].value.result=="ISOLATED" and ends[1].value.result=="MISSED","finite events and results")
	check(not world.notices.active.has("ECHO  /  X ISOLATE"),"alert cleared")
	check(body.machine.states.AIRBRAKE_L.condition=="DEGRADED","missed second pulse")
	check(world.audio.played.get("system_warning",0)>0,"warning audio triggered")
	check(trial.logbook.journal.filter(func(e):return e.kind=="isolate_accepted").size()==1,"duplicate input rejected")
	check(trial.course.outcome=="SUCCESS","TRIAL-04 completed")
	if not trial.final: trial.abort()
	print("REPORT ",trial.logbook.directory)
	trial.view.retry.pressed.emit()
	await scene_changed
	bind()
	await fly(1.5)
	await fly(2.9,Vector3(0,1,-1))
	await fly(0.7)
	body.flight_control.request_level(body)
	body.flight_control.release_level()
	await fly(8.0)
	check(body.machine.states.AIRBRAKE_L.condition=="FAILED","two missed windows")
	check(body.machine.factor("AIRBRAKE_L")==0,"lost panel authority")
	check(body.drive.opening<=0.5001,"single panel limit")
	check(world.audio.played.get("system_warning",0)>=2,"two warning cues")
	check(trial.logbook.journal.filter(func(e):return e.kind=="pulse_end").size()==2,"no extra pulses")
	if not trial.final: trial.abort()
	print("REPORT LOSS ",trial.logbook.directory)
	if "--both" in OS.get_cmdline_user_args():
		trial.view.retry.pressed.emit()
		await scene_changed
		bind()
		await fly(1.5)
		await fly(2.9,Vector3(0,1,-1))
		await fly(0.7)
		var key:=InputEventKey.new()
		key.physical_keycode=KEY_X
		key.pressed=true
		world._input(key)
		await fly(0.5)
		body.flight_control.request_level(body)
		body.flight_control.release_level()
		await fly(2.6)
		check(body.leveling and trial.encounter.pulse==2,"second window during LEVEL")
		world._input(key)
		await fly(3.0)
		check(trial.encounter.protected and body.machine.states.AIRBRAKE_L.condition=="OK","both isolated")
		check(trial.logbook.journal.filter(func(e):return e.kind=="isolation_result").size()==2,"two independent results")
		if not trial.final: trial.abort()
		print("REPORT BOTH ",trial.logbook.directory)
	trial.view.back.pressed.emit()
	await scene_changed
	await process_frame
	finish()

func capture(name:String) -> void:
	var display=world.cockpit.displays[1]
	display.page.tab=3
	display.page.update_controls()
	display.set_rendering(true)
	await process_frame
	await RenderingServer.frame_post_draw
	var path:=OS.get_environment("SFS_REPORT")+"/"
	root.get_texture().get_image().save_png(path+name+".png")
	display.target.get_texture().get_image().save_png(path+name+"-mfd.png")

func bind() -> void:
	world=current_scene
	body=world.ship
	trial=world.trial
