extends SceneTree

var failures := 0
var root_path := OS.get_environment("TERN_CAPTURE")
var world
var drill

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
	print("PASS " if ok else "FAIL ",label)

func _initialize() -> void:
	run.call_deferred()

func capture(label: String) -> void:
	if root_path.is_empty() or DisplayServer.get_name()=="headless":
		return
	drill.sync_view()
	await process_frame
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var err := root.get_texture().get_image().save_png(root_path+"-"+label+".png")
	check(err==OK,"capture "+label)

# A hidden GPU capture can lose desktop focus between frames. Simulate the
# pilot returning to this test window before injecting the next input.
func focus_capture() -> void:
	if not root_path.is_empty() and not world.active:
		print("Restoring simulated input focus for capture")
		world.notification(MainLoop.NOTIFICATION_APPLICATION_FOCUS_IN)

func key(code: int) -> void:
	focus_capture()
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.pressed = true
	world._input(e)

func seek(t: int) -> void:
	while drill.frame<t:
		var previous: int = drill.frame
		drill.step(drill.DT)
		if drill.frame<=previous:
			check(false,"replay stopped before frame %d" % t)
			break
	drill.sync_view()

func run() -> void:
	world = load("res://scenes/hud_preview.tscn").instantiate()
	root.add_child(world)
	drill = world.beam
	await physics_frame
	key(KEY_SPACE)
	var frozen: Transform3D = world.ship.global_transform
	check(drill.enabled and drill.paused and not world.chasing,"beam preview ready")
	seek(51)
	print("struck ",drill.drone.disabled," point ",drill.impact_at)
	check(drill.fx.shaft.visible and drill.contact_key=="CORE" and not drill.drone.disabled.CORE,"core pulse")
	var moment: Vector3 = drill.impact_at
	for i in 10:
		drill.tick(1.0/60.0)
	check(drill.impact_at==moment and drill.frame==51,"pause holds the shot")
	key(KEY_S)
	check(drill.speed_index==2,"0.1 time scale")
	key(KEY_SPACE)
	for i in 10:
		drill.tick(1.0/60.0)
	key(KEY_SPACE)
	check(drill.frame==52,"one tenth stepping")
	key(KEY_PERIOD)
	drill.tick(1.0/60.0)
	check(drill.frame==53 and drill.paused,"single frame advance")
	key(KEY_S)
	check(drill.speed_index==0,"normal speed")
	key(KEY_S)
	check(drill.speed_index==1,"quarter speed")
	moment = drill.impact_at
	await capture("cockpit")
	key(KEY_F3)
	check(world.chasing and drill.frame==53 and drill.fx.shaft.visible,"external same instant")
	await capture("beam")
	key(KEY_F1)
	check(not world.chasing and drill.frame==53 and drill.paused and drill.impact_at==moment,"return to cockpit holds point of impact")
	key(KEY_F3)
	seek(63)
	print("state ",drill.status)
	check(drill.drone.disabled.CORE and not drill.fx.shaft.visible,"disabled after white heat")
	key(KEY_Z)
	await capture("melt")
	seek(86)
	await capture("breach")
	key(KEY_Z)
	seek(118)
	check(not drill.drone.exploded,"detonation delayed")
	seek(125)
	check(drill.drone.exploded and drill.fx.armatures.size()>36,"separate major sections and fragments")
	await capture("blast")
	seek(137)
	await capture("cloud")
	seek(180)
	await capture("debris")
	if world.preview_sound:
		for sound in ["pulse","cut","vent","break","blast"]:
			check(world.audio.played.get("beam_"+sound,0)==1,"single beam cue "+sound)
	check(world.ship.global_transform==frozen and not world.ship.plant.instruments and world.book.file==null,"preview does not touch flight")
	for k in range(1,7):
		key(KEY_1+k)
		key(KEY_SPACE)
		seek(52)
		var target: String = drill.POINTS[k]
		print("Section ",target," ",drill.drone.disabled)
		check(drill.contact_key==target,target+" local hit")
		if k==1:
			check(drill.wounds.size()>1 and is_equal_approx(drill.drone.velocity.length(),4.5*exp(-2.0*4.0/60.0)),"one impulse across multiple parts")
		seek(92)
		print("Disabled sections ",drill.drone.disabled)
		check(drill.drone.disabled.get(target,false) and drill.drone.disabled.values().count(true)==1,target+" offline only")
		if k==1:
			check(drill.fx.jets[drill.drone.pieces.DRIVE_L].visible and drill.fx.jets[drill.drone.pieces.DRIVE_R].visible,"arm loss keeps both engines running")
			check(drill.drone.position.z < world.ship.global_position.z-32.5,"arm hit pushes the target back")
		if k in [1,2,4,6]:
			check(drill.drone.released.has(target),target+" detached")
		if k==1:
			await capture("arm")
		seek(155)
		check(not drill.drone.exploded,target+" nonfatal")
		if k==2:
			seek(378)
			check(drill.drone.landed,"drive loss causes a crash")
		if k==5:
			seek(232)
			check(drill.drone.burns[0].get_shader_parameter("age")>=3,"armour cools with visible scar")
	check(drill.paused,"replay paused")
	world.audio.stop_all()
	world.queue_free()
	await process_frame
	OS.delay_msec(285)
	await process_frame
	check_momentum()
	await live_check()
	print("BEAM FAILURES ",failures)
	quit(1 if failures else 0)

func check_momentum() -> void:
	var speeds := []
	var spins := []
	var distances := []
	for mass in [6000.0,12000.0]:
		var target = preload("res://scripts/beam/sentinel.gd").new()
		root.add_child(target)
		target.mass_kg = mass
		target.apply_hit_impulse(Vector3.FORWARD*27000.0,Vector3.RIGHT*2.0)
		speeds.append(target.velocity.length())
		spins.append(target.angular_velocity.y)
		for n in 60:
			target.integrate_motion(1.0/60.0,true)
		distances.append(-target.position.z)
		print("Impact kg ",mass," speed ",speeds.back()," spin ",spins.back()," distance after 1s ",distances.back())
		target.free()
	check(is_equal_approx(speeds[0],4.5) and is_equal_approx(speeds[1],2.25),"fixed impulse scales with inverse mass")
	check(spins[0]>0 and is_equal_approx(spins[0],2.0*spins[1]),"off-center impact rotates by inverse inertia")
	check(is_equal_approx(distances[0],2.0*distances[1]) and distances[0]>1.90,"hover response retains displacement")

func live_check() -> void:
	world = load("res://scenes/range.tscn").instantiate()
	root.add_child(world)
	drill = world.beam
	await physics_frame
	var stage_target = drill.drone
	check(stage_target != null and stage_target.position.is_equal_approx(Vector3(0,11,-62)),"one stage enemy before weapon selection")
	key(KEY_B)
	check(not drill.enabled,"cold range interlock")
	world.ship.command("BATTERY")
	for n in 12:
		await physics_frame
	key(KEY_B)
	await physics_frame
	check(drill.enabled and not drill.replay,"powered manual beam")
	check(stage_target==drill.drone,"weapon selection keeps the stage enemy")
	var hud = world.panel
	var front: Vector2 = hud.enemy_marker()
	check(front.distance_to(world.camera.unproject_position(stage_target.position))<0.5,"enemy acquisition before TRAIN")
	check(world.camera.fov==80.0,"panoramic cockpit FOV")
	var main = world.cockpit.displays[1]
	var upper: Vector2 = world.camera.unproject_position(main.world_pixel(Vector2(512,0)))
	check(upper.y>hud.size.y*0.9,"MFD leaves the forward panorama clear")
	world.aim.x = 0.40
	world.pose_camera()
	var off_axis: Vector2 = hud.enemy_marker()
	check(off_axis.distance_to(front)>100 and off_axis.distance_to(world.camera.unproject_position(stage_target.position))<0.5,"enemy marker follows gaze projection")
	world.aim.x = PI
	world.pose_camera()
	check(hud.enemy_marker()==hud.OUTSIDE,"no enemy marker behind eye")
	key(KEY_F1)
	await capture("stage")
	world.pointer_pixel = Vector2(50,60)
	var missile = world.training.targets[0]
	world.training.enabled=true
	missile.global_position=Vector3(0,9,-32)
	missile.show()
	var eye: Vector3=world.ship.to_global(world.eye_point)
	world.update_target_lock(eye)
	check(world.locked_target==null and not world.auto_lock,"manual by default")
	var button:=InputEventJoypadButton.new()
	button.button_index=JOY_BUTTON_B
	button.pressed=true
	world._input(button)
	world.training.presented_targets[missile]=missile.global_position
	world.update_target_lock(eye)
	check(world.locked_target==missile,"closer missile takes priority")
	missile.global_position=Vector3(0,11,-90)
	world.training.presented_targets[missile]=missile.global_position
	world.update_target_lock(eye)
	check(world.locked_target==drill.drone,"closer aircraft takes priority")
	missile.hide()
	world.training.enabled=false
	world.update_target_lock(eye)
	check(world.locked_target==drill.drone,"aircraft reacquired")
	var center: Vector2=world.get_viewport().get_visible_rect().size/2.0
	world.aim.y=0.28
	world.pose_camera()
	var far_point: Vector3=world.camera.project_position(center,900)
	hud.enemy_position=far_point
	world.update_target_lock(eye)
	check(world.locked_target==drill.drone,"beyond 525m")
	world.aim=Vector2(PI,0)
	world.pose_camera()
	world.update_target_lock(eye)
	check(world.locked_target==drill.drone,"rear view retains forward lock")
	hud.enemy_position=world.camera.project_position(center,90)
	world.update_target_lock(eye)
	check(world.locked_target==null,"rear target excluded")
	var original_basis: Basis=world.ship.global_basis
	world.ship.global_basis=Basis.from_euler(Vector3(0.45,0.6,0.25))
	eye=world.ship.to_global(world.eye_point)
	for slope in [0.53,0.55]:
		hud.enemy_position=eye+world.ship.global_basis*Vector3(slope,0,-1)*90.0
		world.update_target_lock(eye)
		check((world.locked_target==drill.drone)==(slope<0.54),"rotated hull ring "+str(slope))
	world.ship.global_basis=original_basis
	eye=world.ship.to_global(world.eye_point)
	world.aim=Vector2(0,0.28)
	world.pose_camera()
	var varied:=false
	for n in 64:
		var sample: Vector3=world.spread_point(far_point)
		var offset: float=world.camera.unproject_position(sample).distance_to(center)
		check(offset<=31.01,"inside cursor")
		varied=varied or offset>20
	check(varied,"nonzero dispersion")
	hud.enemy_position=world.camera.project_position(center+Vector2(480,0),90)
	world.update_target_lock(eye)
	check(world.locked_target==null and world.aiming_pixel()==center,"outside ring returns center")
	world.aim.y=0.0
	world.pose_camera()
	hud.enemy_position=drill.drone.global_position
	world._input(button)
	check(not world.auto_lock and world.aiming_pixel()==center and hud.aim_world.is_equal_approx(-world.camera.global_basis.z),"B manual uses gaze with offset mouse")
	world.camera.look_at(drill.drone.global_position)
	key(KEY_F)
	for n in 3:
		await physics_frame
	check(drill.contact_key=="CORE" and drill.cooldown>3.8 and drill.hits==1,"live aim from pilot camera")
	check(not drill.fire(drill.drone.position),"charging interlock")
	key(KEY_B)
	key(KEY_B)
	check(drill.cooldown>3.75,"weapon change preserves recharge")
	check(stage_target==drill.drone and drill.wounds.size()>0,"weapon change preserves hit state")
	for n in 245:
		await physics_frame
	check(stage_target.exploded,"detonation continues across weapon changes")
	check(hud.enemy_marker()==hud.OUTSIDE,"destroyed enemy loses marker")
	key(KEY_R)
	check(drill.drone!=stage_target and not drill.drone.exploded,"explicit reset restores stage enemy")
	var wall := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(10,20,2)
	collider.shape = box
	wall.add_child(collider)
	wall.position = Vector3(0,6,-18)
	root.add_child(wall)
	await physics_frame
	await physics_frame
	check(hud.enemy_marker()==hud.OUTSIDE,"enemy hidden by solid cover")
	drill.fire(drill.drone.position)
	check(drill.wounds.is_empty() and drill.fx.end.z>-19 and drill.drone.velocity.is_zero_approx(),"solid cover blocks beam and impulse")
	wall.queue_free()
	for i in 20:
		await physics_frame
	check(hud.enemy_marker()!=hud.OUTSIDE,"enemy reacquired when cover clears")
	await combat_check()
	world.ship.command("BATTERY")
	await physics_frame
	await physics_frame
	check(not world.training.enabled and not world.training.duel,"blackout stops air combat")
	check(not drill.enabled and is_instance_valid(drill.drone),"power off disarms beam and keeps stage enemy")
	world.audio.stop_all()
	world.queue_free()
	await process_frame
	OS.delay_msec(250)
	await process_frame

func trigger(axis: JoyAxis, value: float) -> void:
	focus_capture()
	var event := InputEventJoypadMotion.new()
	event.axis = axis
	event.axis_value = value
	world._input(event)

func combat_check() -> void:
	var train = world.training
	train.interval = 4.0
	key(KEY_F2)
	var page = world.cockpit.displays[1].page
	page.tab = 3
	page.update_controls()
	var rect: Rect2 = page.controls["29"]
	var mfd = world.cockpit.displays[1]
	world.console_pointer = true
	for down in [true,false]:
		var click := InputEventMouseButton.new()
		click.position = world.camera.unproject_position(mfd.world_pixel(rect.get_center()))
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		world._input(click)
	world.console_pointer = false
	await physics_frame
	check(train.duel and train.enabled and not train.launchers[0].visible,"TRAIN starts D-07 exercise")
	await capture("combat-console")
	key(KEY_F1)
	trigger(JOY_AXIS_TRIGGER_LEFT,0.6)
	trigger(JOY_AXIS_TRIGGER_LEFT,1.0)
	check(not drill.enabled,"LT selects gun once until released")
	world.pointer_pixel = Vector2(450,140)
	for i in 12:
		await physics_frame
	check(train.rounds.filter(func(r): return r.mesh.visible).size()>=3,"LT held fires repeated rounds")
	trigger(JOY_AXIS_TRIGGER_LEFT,0.0)
	check(not world.fire_pad_held,"LT release ends burst")
	var seen_lock := false
	var seen_missile := false
	var seen_beam := false
	var first := Vector3.ZERO
	for i in 920:
		await physics_frame
		if not seen_lock and train.phase=="LOCK":
			seen_lock = true
			first = drill.drone.position
			check(world.panel.enemy_marker().distance_to(world.camera.unproject_position(first))<0.5,"marker follows D-07 to new post")
			check(first.x < -29 and train.lock_sources.size()==1,"enemy hovers and locks at first post")
			await capture("combat-lock")
		if not seen_missile and train.active_targets()>0:
			seen_missile = true
			check(train.targets[0].position.distance_to(drill.drone.position)<7 and train.targets[0].scale.x<0.5,"small missile from hovering D-07")
			for n in 20:
				await physics_frame
			await capture("combat-missile")
		if train.opponent.fx.shaft.visible:
			seen_beam = true
			check(first.distance_to(drill.drone.position)>50 and train.opponent.shots==2,"enemy changes post before beam")
			await capture("combat-beam")
			break
	check(seen_lock and seen_missile and seen_beam,"alternating airborne weapons")
	check(train.opponent.beam_hits==1,"enemy beam intersects player hull")
	key(KEY_F5)
	check(not train.enabled and train.active_targets()==0 and train.warning_sources().is_empty(),"F5 stops combat and clears threats")
	trigger(JOY_AXIS_TRIGGER_LEFT,1.0)
	trigger(JOY_AXIS_TRIGGER_LEFT,0.0)
	world.camera.look_at(drill.drone.global_position)
	trigger(JOY_AXIS_TRIGGER_RIGHT,0.9)
	await physics_frame
	await physics_frame
	check(drill.enabled and drill.cooldown>3.8 and drill.contact_key=="CORE","RT selects beam and fires")
	trigger(JOY_AXIS_TRIGGER_RIGHT,0.97)
	check(not world.fire_requested,"RT does not repeat beam while held")
	trigger(JOY_AXIS_TRIGGER_RIGHT,0.0)
	key(KEY_F5)
	check(train.duel,"F5 restarts D-07")
	var enemy = train.opponent
	drill.separate("ARM_L",false)
	for i in 320:
		await physics_frame
		if train.phase=="LOCK":
			break
	check(enemy.action=="BEAM LOCK" and train.lock_sources.size()==1,"surviving weapon takes over when missile arm is lost")
	drill.drone.disable("OPTICS")
	for i in 125:
		await physics_frame
	check(train.lock_sources.is_empty() and enemy.action=="DISABLED" and enemy.shots==0,"sensor loss cancels pending attack")
	var target = drill.drone
	var forward: Vector3 = target.global_basis.z
	for i in 14:
		enemy.gun_contact(target.position+forward*3.0,target.position)
	check(target.exploded,"repeated gun hits destroy the core")
