extends "res://tests/mk2_suite.gd"

# End-to-end reachability check. Only ordinary pilot commands are used.
var world
var body
var trial

func fly(seconds: float, move:=Vector3.ZERO, turn:=Vector3.ZERO, throttle:=0.0) -> void:
	body.pilot.move = move
	body.pilot.turn = turn
	body.pilot.throttle_axis = throttle
	for i in roundi(seconds*60):
		if trial.final: return
		await physics_frame

func run() -> void:
	var ms := "--ms" in OS.get_cmdline_user_args()
	change_scene_to_file("res://trials/desk.tscn")
	await scene_changed
	current_scene.experimental.button_pressed = "--experimental" in OS.get_cmdline_user_args()
	current_scene.detail.button_pressed = true
	current_scene.choices[1 if ms else 0].pressed.emit()
	await scene_changed
	world = current_scene
	body = world.ship
	trial = world.trial
	if ms: check((body.drive.bank!=null)==("--experimental" in OS.get_cmdline_user_args()),"selected profile")
	await fly(1.5)
	if ms: await jump()
	else: await circuit()
	print("ROUTE ",trial.course.completed," final ",trial.course.outcome," ",trial.course.reason," ",body.position)
	check(trial.course.outcome=="SUCCESS","full route under physics")
	if not trial.final: trial.abort()
	print("REPORT ",trial.logbook.directory)
	trial.view.back.pressed.emit()
	await scene_changed
	OS.delay_msec(400)
	await process_frame
	finish()

func jump() -> void:
	for leg in 3:
		if trial.final: return
		var target: float = trial.course.goal().at.y
		var braking := false
		for i in 1000:
			if trial.final: return
			var v: float = -body.linear_velocity.z
			var dx: float = target+body.position.z
			if not braking and dx<0.05*v*v+1.5:
				body.flight_control.request_level(body)
				body.flight_control.release_level()
				braking = true
			var move := Vector3.ZERO
			if not braking:
				if i<158: move.y = 1
				if v<21: move.z = -1
			await fly(1.0/60,move)
			if i%90==0: print(leg," ",i," ",body.position," ",body.mode()," ",body.linear_velocity)
			if trial.course.index>leg: break
		if trial.course.index<=leg: return
		await fly(0.25)

func circuit() -> void:
	await fly(1.02,Vector3.ZERO,Vector3.ZERO,1)
	await fly(0.95)
	await fly(2.25,Vector3.ZERO,Vector3.RIGHT)
	body.command("GEAR")
	await fly(1.45,Vector3.UP,Vector3.RIGHT)
	await fly(1.8,Vector3.UP,Vector3(0.55,-1,-0.65))
	await fly(2.4,Vector3.ZERO,Vector3(0,-1,-0.65))
	await fly(4.5)
	await fly(1.3,Vector3.ZERO,Vector3.ZERO,-1)
	await fly(21)
	if trial.final: return
	print("outbound ",trial.course.completed," ",body.position)
	# Align at hover, cruise back, then use the low-speed translation jets.
	var pad := Vector3(0,0,-160)
	for i in 600:
		var local: Vector3 = body.global_basis.inverse()*(pad-body.position).slide(Vector3.UP)
		var angle := atan2(-local.x,-local.z)
		if absf(angle)<0.01 and absf(body.angular_velocity.y)<0.01: break
		await fly(1.0/60,Vector3.ZERO,Vector3(0,clampf(angle*2,-1,1),0))
	await fly(0.8,Vector3.ZERO,Vector3.ZERO,1)
	for i in 1500:
		if (body.position-pad).slide(Vector3.UP).length()<235 or trial.final: break
		await fly(1.0/60)
	await fly(1,Vector3.ZERO,Vector3.ZERO,-1)
	await fly(17)
	body.command("GEAR")
	print("approach ",body.position," ",body.mode())
	for i in 6000:
		if trial.final: return
		var local: Vector3 = body.global_basis.inverse()*(pad-body.position).slide(Vector3.UP)
		var move := local.limit_length(1.0) if local.length()>2 else Vector3.DOWN
		await fly(1.0/60,move)
