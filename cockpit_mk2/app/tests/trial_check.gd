extends "res://tests/mk2_suite.gd"
const Course = preload("res://trials/course.gd")
var renders := DisplayServer.get_name()!="headless"

# Scripted observations isolate mission rules from the aircraft integration tests.
class Sample:
	var position := Vector3.ZERO
	var linear_velocity := Vector3.ZERO
	var ground := false
	var contact := false
	var damage := false
	var hull_contact := false
	var foot_count := 0
	var sim_time := 0.0
	var tick := 0
	var motion := "HOVER"
	func height(): return position.y
	func mode(): return motion

func rules(spec: Dictionary) -> void:
	var c := Course.new(spec)
	var b := Sample.new()
	for g in spec.goals:
		var i := c.index
		b.position = Vector3(g.at.x,30,-g.at.y)
		b.contact = false
		b.ground = false
		b.motion = "HOVER"
		c.step(b,1.0/60)
		if g.has("mode"):
			check(i==c.index,"hover cannot pass cruise")
			b.motion = "CRUISE"
			c.step(b,1.0/60)
		if not g.has("agl"):
			b.position.y = 0
			b.contact = true
			b.ground = true
			b.foot_count = spec.feet
			b.motion = "STAND"
			c.step(b,spec.hold*0.8)
			b.linear_velocity = Vector3.RIGHT
			c.step(b,spec.hold)
			check(c.stable==0 and i==c.index,"motion cancels hold")
			b.linear_velocity = Vector3.ZERO
			c.step(b,spec.hold)
		check(c.index==i+1,g.name)
	check(c.outcome=="SUCCESS","all gates "+spec.id)
	c = Course.new(spec)
	b.sim_time = spec.limit
	c.step(b,0.01)
	check(c.outcome=="FAILED" and c.reason=="TIME LIMIT","timeout")

func shot(name: String) -> void:
	if not renders: return
	for n in 6: await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OS.get_environment("SFS_REPORT")+"/"+name+".png")

func run() -> void:
	for spec in [Course.FLIGHT,Course.MOBILITY]: rules(spec)
	change_scene_to_file("res://trials/desk.tscn")
	await scene_changed
	await shot("desk")
	current_scene.hot.button_pressed = false
	current_scene.choices[0].pressed.emit()
	await scene_changed
	for n in 15: await physics_frame
	check(not current_scene.ship.online() and not current_scene.trial.final,"solo COLD start")
	current_scene.trial.abort()
	current_scene.trial.view.back.pressed.emit()
	await scene_changed
	for i in 2:
		current_scene.detail.button_pressed = i==1
		current_scene.choices[i].pressed.emit()
		await scene_changed
		var world = current_scene
		var t = world.trial
		for n in 70: await physics_frame
		check(world.partner==null and not world.beam.enabled and world.ship.ground and world.ship.online(),"solo HOT start")
		check(world.cockpit.displays.size()==3 and not t.final and t.course.index==0,"cockpit and progress")
		var page = world.cockpit.displays[1].page
		check(page.navigation().label==t.course.goal().name,"MFD tracks current objective")
		await shot("trial"+str(i))
		if i==1:
			page.tab = 3
			page.update_controls()
			world.preset_view(true)
			await shot("trial_mfd")
		world.menu.open_menu()
		var tick: int = world.ship.tick
		for n in 4: await physics_frame
		check(world.ship.tick==tick,"paused time")
		await shot("pause"+str(i))
		world.menu.reset.pressed.emit()
		check(paused and t.logbook.result.outcome=="ABORTED","abort distinct")
		t.view.notes.text = "notes test"
		t.view.save_notes()
		var path: String = t.logbook.directory
		var result = JSON.parse_string(FileAccess.get_file_as_string(path+"/result.json"))
		var samples := 0
		var file := FileAccess.open(path+"/"+DirAccess.get_files_at(path)[-1],FileAccess.READ)
		while file.get_position()<file.get_length():
			var row = JSON.parse_string(file.get_line())
			if row.event=="sample" and row.session_id==result.session_id and row.data.position is Array:
				samples += 1
		file.close()
		check(samples==(tick if i==1 else 1+int(tick/30)),"telemetry cadence "+str(samples))
		check(result.user_notes=="notes test" and result.events.size()>0 and result.machine_id==t.course.spec.machine+"-01","debrief saved")
		await shot("debrief"+str(i))
		world.ship.plant.alarms.append("STALE")
		world.ship.pilot.move = Vector3.UP
		t.view.retry.pressed.emit()
		await scene_changed
		world = current_scene
		t = world.trial
		check(not paused and world.ship.tick<3 and world.ship.pilot.move==Vector3.ZERO and "STALE" not in world.ship.plant.alarms,"clean retry")
		check(t.logbook.directory!=path and t.course.index==0 and not world.training.enabled and not t.final,"new log and fresh state")
		t.logbook.max_size = 1
		world.ship.sim_time = t.course.spec.limit
		for n in 3: await physics_frame
		check(t.final and t.logbook.result.outcome=="FAILED" and t.logbook.result.truncated,"failure after log cap")
		t.view.back.pressed.emit()
		await scene_changed
		check(not has_meta("trial") and not paused,"back to selector")
	current_scene.experimental.button_pressed = true
	current_scene.choices[1].pressed.emit()
	await scene_changed
	for n in 65: await physics_frame
	var t_exp = current_scene.trial
	var original: String = t_exp.logbook.session
	check(t_exp.logbook.context.active_features.profile=="experimental" and current_scene.ship.drive.bank.ports.size()==24,"select EXP")
	current_scene.set_view(true)
	current_scene.ship.pilot.move = Vector3.UP
	for n in 50: await physics_frame
	await shot("m2_plumes")
	check(current_scene.ship.drive.bank.plumes.size()==24,"per-outlet plume mapping")
	t_exp.abort()
	t_exp.view.other.pressed.emit()
	await scene_changed
	for n in 5: await physics_frame
	check(current_scene.ship.drive.bank==null and current_scene.trial.logbook.context.compared_to==original,"compare with REF")
	current_scene.trial.abort()
	current_scene.trial.view.other.pressed.emit()
	await scene_changed
	check(current_scene.ship.drive.bank!=null and current_scene.ship.online(),"compare back to EXP")
	current_scene.trial.abort()
	current_scene.trial.view.back.pressed.emit()
	await scene_changed
	current_scene.gain.value = 1.3
	current_scene.experimental.button_pressed = true
	for button in current_scene.switches.values(): button.button_pressed = true
	current_scene.switches.legs.button_pressed=true
	current_scene.choices[2].pressed.emit()
	await scene_changed
	var pilot = current_scene
	for n in 32: await physics_frame
	check(not pilot.waist_enabled() and pilot.trial.course.spec.id=="TRIAL-03","alignment with all mechanisms")
	var press := InputEventKey.new()
	press.pressed = true
	press.physical_keycode = KEY_TAB
	pilot._input(press)
	check(not pilot.ship.rig.waist_mode,"Tab keeps hull")
	pilot.read_controls = true
	var axis := InputEventJoypadMotion.new()
	axis.axis = JOY_AXIS_RIGHT_X
	axis.axis_value = 0.45
	Input.parse_input_event(axis)
	Input.flush_buffered_events()
	for n in 24: await physics_frame
	check(is_zero_approx(pilot.ship.rig.yaw) and not is_zero_approx(pilot.ship.pilot.turn.y),"right stick controls hull")
	var jump_input:=preload("res://scripts/control/pilot.gd").new()
	jump_input.move=Vector3.UP
	pilot.keys.jump_direction(jump_input,1.0)
	check(jump_input.move.x>0.1 and is_zero_approx(jump_input.turn.y),"RB changes right X to lateral jump")
	axis = axis.duplicate()
	axis.axis_value = 0
	Input.parse_input_event(axis)
	Input.flush_buffered_events()
	for n in 4: await physics_frame
	await shot("alignment")
	var status = pilot.cockpit.displays[2]
	status.page.tab = 1
	status.page.update_controls()
	var state: Dictionary = status.page.obs.mk2
	check(not state.waist_control and state.waist_deg==0 and state.ankle_enabled,"MFD upper-body angle and ankle state")
	check(state.legs_m4.phase=="REST" and state.legs_m4.main_kn==0,"M4.6 LEG telemetry")
	for side in ["L","R","RL","RR"]:
		check(state.support[side].contact and state.support[side].load>0 and state.support[side].has("tilt_deg"),"MFD support "+side)
	if renders:
		status.set_rendering(true)
		status.refresh()
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		status.target.get_texture().get_image().save_png(OS.get_environment("SFS_REPORT")+"/leg.png")
	check(pilot.ship.visuals.SENSOR_HEAD.transform==pilot.ship.poses.SENSOR_HEAD,"visible sensor tracks pivot")
	var pad := InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_X
	pad.pressed = true
	Input.parse_input_event(pad)
	Input.flush_buffered_events()
	pad = pad.duplicate()
	pad.pressed = false
	Input.parse_input_event(pad)
	Input.flush_buffered_events()
	check(not pilot.ship.rig.waist_mode,"Xbox X returns to hull")
	pilot.read_controls = false
	pilot.ship.pilot.move = Vector3(0.6,1,-0.8)
	for n in 85: await physics_frame
	check(status.page.obs.mk2.legs_m4.main_kn>0 and status.page.obs.mk2.legs_m4.speed.x>0,"MFD diagonal ascent")
	for side in ["L","R","RL","RR"]:
		check(not status.page.obs.mk2.support[side].contact,"MFD airborne "+side)
	if renders:
		status.set_rendering(true)
		status.refresh()
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		status.target.get_texture().get_image().save_png(OS.get_environment("SFS_REPORT")+"/air.png")
	pilot.trial.abort()
	await shot("compare_parts")
	pilot.trial.view.part_buttons.legs.pressed.emit()
	await scene_changed
	for n in 5: await physics_frame
	check(not current_scene.waist_enabled() and current_scene.ship.rig.enabled.size()==2 and is_equal_approx(current_scene.trial.options.gain,1.3),"one change with same gain")
	current_scene.trial.abort()
	current_scene.trial.view.back.pressed.emit()
	await scene_changed
	print("TRIAL CHECK COMPLETE")
	finish()
