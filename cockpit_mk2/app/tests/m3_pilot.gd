extends "res://tests/trial_pilot.gd"
const Rig = preload("res://scripts/physics/articulation.gd")

func run() -> void:
	var args := OS.get_cmdline_user_args()
	change_scene_to_file("res://trials/desk.tscn")
	await scene_changed
	current_scene.experimental.button_pressed = "--ref" not in args
	for key in Rig.test_features():
		if current_scene.switches.has(key): current_scene.switches[key].button_pressed = true
	current_scene.detail.button_pressed = true
	var align := "--align" in args
	current_scene.choices[2 if align else 1].pressed.emit()
	await scene_changed
	world = current_scene
	body = world.ship
	trial = world.trial
	await fly(1.5)
	if align: await survey()
	else: await jump()
	print("ROUTE ",trial.course.completed," final ",trial.course.outcome," ",trial.course.reason," ",body.position)
	check(trial.course.outcome=="SUCCESS","full route under physics")
	if not trial.final: trial.abort()
	print("REPORT ",trial.logbook.directory)
	trial.view.back.pressed.emit()
	await scene_changed
	await process_frame
	finish()

func survey() -> void:
	for leg in 2:
		var braking := false
		for i in 970:
			if trial.final: return
			var c = trial.course
			var observe: bool = c.goal().get("observe",false)
			var v: float = -body.linear_velocity.z
			var dx: float = 80*(leg+1)+body.position.z
			if not braking and dx<0.05*v*v+1.5:
				body.flight_control.request_level(body)
				body.flight_control.release_level()
				braking = true
			var move := Vector3.ZERO
			var turn := Vector3.ZERO
			if not braking:
				if i<158: move.y = 1
				if v<21: move.z = -1
				var error: float = deg_to_rad(c.bearing_error) if observe else -body.rotation.y
				if world.waist_enabled():
					body.rig.waist_mode = observe
					body.rig.yaw_input = clampf(error*2.0,-1,1) if observe else 0.0
				else:
					turn.y = clampf(error*3.2-body.angular_velocity.y*1.7,-1,1)
			await fly(1.0/60,move,turn)
			if i%90==0: print(i," ",c.goal().name," ",body.position," err ",c.bearing_error," yaw ",body.rotation.y)
			if c.index>=2*(leg+1): break
		if trial.course.index<2*(leg+1): return
		await fly(0.25)
