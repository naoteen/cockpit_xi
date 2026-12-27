extends SceneTree

const RangeScene = preload("res://scenes/range.tscn")
const PreviewScene = preload("res://scenes/hud_preview.tscn")
var count := 0
var failed := 0
var ship

func check(ok: bool, label: String) -> void:
	count += 1
	if not ok:
		failed += 1
	print("PASS " if ok else "FAIL ", label)

func ticks(n: int) -> void:
	for i in n:
		await physics_frame

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var world = RangeScene.instantiate()
	root.add_child(world)
	ship = world.get_node("Tern")
	await ticks(90)
	var start: Vector3 = ship.position
	await ticks(120)
	check(ship.ground and ship.position.distance_to(start) < 0.1 and ship.linear_velocity.length() < 0.1, "F05 stable tripod %s feet=%d" % [ship.position,ship.foot_count])
	check(ship.gear(0.0) != "" and ship.target == 1.0, "F05 gear lock")
	var p = ship.plant
	check(not p.instruments and p.energy > 0 and ship.panel.current.sensors.battery_soc.value == null, "F01 cold and dark")
	check(ship.command("ARM") != "" and ship.command("GEN") != "", "F02 invalid order")
	ship.command("BATTERY")
	await ticks(8)
	ship.command("GEN")
	await ticks(120)
	check(p.generator == "STARTING" and ship.command("BUS") != "", "F01 starter delay")
	await ticks(50)
	ship.pilot.move = Vector3.UP
	await ticks(15)
	check(p.generator == "ONLINE" and not p.bus and ship.drive.lift == 0.0, "F02 no main bus")
	ship.command("BUS")
	check(ship.command("ARM") != "", "F02 pump off")
	ship.command("COOL")
	await ticks(8)
	check(ship.command("ARM") == "" and ship.online(), "F01 ready")
	await ticks(135)
	check(ship.height() > 3.0 and not ship.contact, "F03 lift %.2fm" % ship.height())
	check(ship.gear(0.0) == "", "F05 retract command")
	ship.pilot.move = Vector3.FORWARD
	await ticks(120)
	check(ship.position.z < -5.0 and ship.leg == 0.0, "F03 forward %s, gear up" % ship.position)
	ship.pilot.clear_input()
	ship.pilot.turn = Vector3.DOWN
	await ticks(60)
	check(absf(ship.rotation.y) > deg_to_rad(10.0), "F03 yaw %.2f deg" % rad_to_deg(ship.rotation.y))
	ship.pilot.clear_input()
	ship.gear(1.0)
	await ticks(150)
	check(ship.command("ALT HOLD") == "", "F09 ALT HOLD available")
	var level: float = ship.height()
	await ticks(180)
	check(absf(ship.height()-level) < 0.75 and ship.mode() == "ALT HOLD", "F09 hover %.2fm" % ship.height())
	ship.pilot.move = Vector3.DOWN
	await ticks(540)
	ship.pilot.clear_input()
	await ticks(120)
	check(ship.ground and ship.linear_velocity.length() < 0.1, "F03 touchdown %s feet=%d" % [ship.position,ship.foot_count])
	check(ship.pilot.mode == "MANUAL ASSIST" and ship.command("ARM") == "" and not ship.online(),"F09 manual and disarm")
	await ticks(30)
	ship.command("ARM")
	ship.pilot.move = Vector3.UP
	await ticks(100)
	check(ship.height() > 1.0, "F03 take off again %.2fm" % ship.height())
	check(ship.command("ARM") != "" and ship.command("BUS") != "", "F02 airborne interlock")
	check(ship.drive.lift <= ship.drive.rated_lift and absf(ship.drive.draw_w-p.drive_w) < 0.01, "F04 rated lift and charged watts")
	var v: Vector3 = ship.linear_velocity
	var b: Basis = ship.global_basis
	check((b * (b.inverse() * v)).distance_to(v) < 0.001, "F09 coordinate roundtrip")
	ship.pilot.clear_input()
	ship.command("ATT HOLD")
	await ticks(12)
	check(ship.mode() == "ATT HOLD", "F09 attitude hold")
	ship.pilot.turn.x = 0.5
	await ticks(12)
	check(ship.mode() == "MANUAL ASSIST" and ship.rotation.x > 0.005, "F09 pitch overrides hold")
	ship.pilot.clear_input()
	await ticks(130)
	ship.command("ALT HOLD")
	p.fixture = "sensor"
	await ticks(12)
	var alt: Dictionary = ship.panel.current.sensors.altitude_agl
	check(not alt.valid and alt.value == null and ship.mode() == "MANUAL ASSIST" and ship.command("ALT HOLD") != "", "F08 invalid AGL")
	p.fixture = "gear"
	await ticks(12)
	check(ship.gear(0.0) != "" and "GEAR JAM" in p.alarms, "F08 gear jam")
	p.fixture = "none"
	await ticks(12)
	var vy: float = ship.linear_velocity.y
	var lift: float = ship.drive.lift
	p.fixture = "supply"
	await ticks(36)
	check(p.limit == "POWER" and ship.drive.lift < lift and ship.linear_velocity.y < vy-0.4, "F04/F08 supply derate %.1f N, vy=%.2f" % [ship.drive.lift,ship.linear_velocity.y])
	ship.command("ACK")
	check(p.severity() == 2 and p.severity(true) == 0, "F08 ACK does not repair")
	p.fixture = "none"
	ship.gear(0.0)
	await ticks(150)
	ship.pilot.move = Vector3.DOWN
	var saw_warning := false
	for k in 480:
		await physics_frame
		if "GEAR LOW" in p.alarms:
			saw_warning = true
	check(saw_warning,"F05 low gear warning before impact")
	check(not ship.ground and ship.damage and ship.hull_contact and "IMPACT" in p.alarms, "F05 belly contact is damage")
	ship.command("ARM")
	ship.command("BUS")
	ship.command("GEN")
	ship.command("BATTERY")
	await ticks(12)
	check(not p.instruments and not p.arm and not p.bus and p.generator == "OFF" and ship.drive.lift == 0, "F01 shutdown")
	bench()
	world.queue_free()
	await process_frame
	await cockpit()
	await hud_preview()
	await facility_art()
	await training_drill()
	await av_checks()
	print("TESTS PASSED: " if failed == 0 else "TESTS FAILED: ",count-failed,"/",count)
	quit(1 if failed else 0)

func key(code: int, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func tap(code: int) -> void:
	key(code, true)
	key(code, false)

func click_at(pos: Vector2) -> void:
	for down in [true,false]:
		var click := InputEventMouseButton.new()
		click.position = pos
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		root.push_input(click,true)

func screen_for(world, station: int, name: String) -> Vector2:
	var mfd = world.cockpit.displays[station]
	return world.camera.unproject_position(mfd.world_pixel(mfd.page.controls[name].get_center()))

func pointer(pos: Vector2, button: int, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = pos
	event.button_index = button as MouseButton
	event.pressed = down
	root.push_input(event,true)

func hold_console(world) -> void:
	var center := root.get_visible_rect().size/2
	pointer(center,MOUSE_BUTTON_RIGHT,true)
	world.update_right_hold(world.right_started_usec+world.RIGHT_HOLD_US)

func release_console() -> void:
	pointer(root.get_visible_rect().size/2,MOUSE_BUTTON_RIGHT,false)

func cockpit() -> void:
	var world = RangeScene.instantiate()
	root.add_child(world)
	world.read_controls = true
	var craft = world.ship
	await ticks(30)
	check(world.audio.players.size()==26 and world.audio.players.has("beam_blast") and world.cockpit.visible and not world.shell.visible, "MK3 cockpit and audio")
	tap(KEY_F3)
	check(world.shell.visible and world.struts.size() == 3 and world.plumes.size() == 4, "MK3 chase camera and GLB")
	tap(KEY_F3)
	check(world.camera.get_cull_mask_value(2)==false and world.cockpit.displays.size()==3, "HUD shell cull and three displays")
	check(world.cockpit.displays.all(func(mfd): return mfd.target.disable_3d and mfd.target.get_camera_3d()==null), "HUD MFD targets are 2D only")
	tap(KEY_F2)
	var batt: Vector2 = world.camera.unproject_position(world.cockpit.battery_button.global_position)
	check(world.panel.has_cursor and not world.console_pointer,"INPUT reticle active on cold entry")
	click_at(batt)
	check(not craft.plant.battery, "INPUT aim click does not operate console")
	hold_console(world)
	check(world.console_pointer and not world.panel.has_cursor,"INPUT right hold exposes ordinary pointer")
	click_at(batt)
	await ticks(12)
	check(craft.plant.instruments and world.panel.obs.observation_id == craft.panel.current.observation_id, "MK3 panel click / snapshot")
	click_at(screen_for(world,0,"1"))
	await ticks(12)
	check(craft.plant.generator=="STARTING" and world.audio.last_gen=="STARTING", "MK3 key and generator sound state")
	await ticks(158)
	var first := screen_for(world,0,"2")
	var second := screen_for(world,2,"3")
	pointer(first,MOUSE_BUTTON_LEFT,true)
	pointer(second,MOUSE_BUTTON_LEFT,false)
	check(not craft.plant.bus and craft.plant.cooling=="OFF","HUD cross-screen release does not operate either switch")
	click_at(first)
	await ticks(12)
	click_at(second)
	await ticks(12)
	check(craft.plant.bus and craft.plant.cooling=="AUTO","HUD POWER and STATUS clicks")
	click_at(screen_for(world,0,"tab_1"))
	click_at(screen_for(world,0,"4"))
	check(craft.online(), "HUD cold start through separate battery switch and MFDs")
	var main = world.cockpit.displays[1]
	click_at(screen_for(world,1,"tab_2"))
	check(main.page.tab==2 and world.cockpit.displays[0].page.tab==1,"HUD MAIN page is independent")
	click_at(screen_for(world,1,"6"))
	check(world.panel.rejected and craft.pilot.mode=="MANUAL ASSIST","HUD existing hold interlock rejects at ground")
	click_at(screen_for(world,1,"tab_4"))
	click_at(screen_for(world,1,"25"))
	check(main.page.tab==4 and not world.panel.world_grid and not main.page.show_grid,"HUD console toggles only the fixed coordinate grid")
	click_at(screen_for(world,1,"26"))
	check(world.infrared_screen.visible and world.panel.infrared_active and main.page.ir_selected
		and world.training.targets[0].material_override==world.training.ir_material,"HUD console enables IR and white-hot training objects")
	click_at(screen_for(world,1,"26"))
	click_at(screen_for(world,1,"25"))
	check(not world.infrared_screen.visible and world.panel.world_grid and world.training.targets[0].material_override==null,
		"HUD console restores visible imagery and toggleable coordinate ticks")
	release_console()
	check(world.panel.has_cursor and not world.looking,"INPUT releasing hold restores aim without toggling")
	tap(KEY_F1)
	var initial: Vector2 = world.panel.nose_marker()
	var from := Vector2(640,360)
	pointer(from,MOUSE_BUTTON_RIGHT,true)
	pointer(from,MOUSE_BUTTON_RIGHT,false)
	check(world.looking,"INPUT right click toggles view on")
	var mouse := InputEventMouseMotion.new()
	mouse.position = from
	mouse.relative = Vector2(-785,0)
	root.push_input(mouse,true)
	hold_console(world)
	var rear_aim: Vector2 = world.aim
	root.push_input(mouse,true)
	release_console()
	check(world.looking and world.aim==rear_aim,"INPUT hold restores captured view, ignoring console motion")
	pointer(from,MOUSE_BUTTON_RIGHT,true)
	pointer(from,MOUSE_BUTTON_RIGHT,false)
	check(not world.looking,"INPUT second right click toggles view off")
	check(initial != world.panel.OUTSIDE and world.panel.nose_marker()==world.panel.OUTSIDE and absf(world.aim.x)>3.0,"HUD rear view separates camera and nose")
	check(craft.pilot.move==Vector3.ZERO and craft.pilot.turn==Vector3.ZERO,"HUD camera input leaves flight controls untouched")
	tap(KEY_F1)
	tap(KEY_ESCAPE)
	var paused_at: float = craft.sim_time
	for n in 10:
		await process_frame
	check(paused and world.menu.visible and craft.sim_time == paused_at,"MK3 pause suspends physics")
	tap(KEY_ESCAPE)
	if paused:
		world.menu.close_menu()
	check(not paused and not world.menu.visible, "MK3 resume")
	check(craft.command("ALT HOLD") != "" and craft.command("ATT HOLD") != "", "F09 reject holds on ground")
	var axis := InputEventJoypadMotion.new()
	axis.axis = JOY_AXIS_LEFT_X
	axis.axis_value = 0.8
	var pad:=InputEventJoypadButton.new()
	pad.button_index=JOY_BUTTON_DPAD_RIGHT
	var bound := InputMap.event_is_action(axis,"mk_yaw_r") and InputMap.event_is_action(pad,"mk_look_r")
	axis.axis_value = 0.0
	check(bound and InputMap.has_action("mk_activate"),"MK3 joypad binding")
	key(KEY_SPACE,true)
	await ticks(135)
	key(KEY_SPACE,false)
	await ticks(100)
	check(craft.height()>3 and craft.pilot.move==Vector3.ZERO, "MK3 input release and hover")
	tap(KEY_H)
	tap(KEY_G)
	await ticks(48)
	check(craft.leg > 0.1 and craft.leg < 0.9 and craft.plant.gear_power and craft.feet[0].position.y > -1.5,"F05 powered moving collider")
	await ticks(70)
	tap(KEY_G)
	key(KEY_W,true)
	for k in 1000:
		await physics_frame
		if craft.position.z < -117.0:
			break
	key(KEY_W,false)
	await ticks(220)
	check(absf(craft.position.z+160.0)<11 and craft.mode()=="ALT HOLD", "MK3 approach B %s" % craft.position)
	key(KEY_C,true)
	await ticks(510)
	key(KEY_C,false)
	await ticks(90)
	check(world.arrived and world.legs_flown==1 and craft.ground,"MK3 B pad confirmed using contact")
	check(world.panel.i.ground and world.panel.sw.gear_down and world.panel.i.support == 3,"MK3 panel confirms landing gear")
	for k in [KEY_5,KEY_3,KEY_2,KEY_1]:
		tap(k)
		await ticks(8)
	check(not craft.plant.instruments and craft.plant.generator=="OFF" and not craft.plant.arm, "MK3 keyboard shutdown")
	check(main.page.controls.is_empty() and not world.panel.i.live,"HUD screens off after shutdown")
	tap(KEY_F2)
	hold_console(world)
	click_at(world.camera.unproject_position(world.cockpit.battery_button.global_position))
	release_console()
	await ticks(12)
	check(craft.plant.instruments and not main.page.controls.is_empty(),"HUD physical battery restores screens")
	# The dummy audio driver mixes in real time even with --fixed-fps.
	var deadline := Time.get_ticks_msec() + 800
	while world.audio.players.ui_accept.playing and Time.get_ticks_msec() < deadline:
		await process_frame
	check(not world.audio.players.ui_accept.playing, "MK3 last switch cue finished")
	world.queue_free()
	await process_frame

func hud_preview() -> void:
	var world = PreviewScene.instantiate()
	root.add_child(world)
	await ticks(12)
	var hud = world.panel
	var mark: Vector2 = hud.bearing_marker()
	check(world.preview_scene and world.ship.freeze and world.display_observation().observation_id=="preview-day","HUD isolated preview data")
	check(mark != hud.OUTSIDE,"HUD registered pad projected in front")
	var world_tick := Vector3(0,25,-75)
	var initial_eye: Vector3 = world.camera.global_position
	var before := hud.project(world_tick) as Vector2
	var horizon_before := hud.sphere.project(hud,Vector3.FORWARD) as Vector2
	world.ship.position.x += 9.0
	world.pose_camera()
	var after := hud.project(world_tick) as Vector2
	check(hud.sphere.world_ticks(initial_eye).has(world_tick)
		and hud.sphere.world_ticks(world.camera.global_position).has(world_tick)
		and before.distance_to(after)>80.0,"HUD world ticks visibly translate at fixed map coordinates")
	check(horizon_before.distance_to(hud.sphere.project(hud,Vector3.FORWARD))<0.2,
		"HUD parallel movement preserves angular attitude reference")
	world.ship.position.x -= 9.0
	world.pose_camera()
	var lines: PackedVector2Array = hud.reticle_lines(Vector2.ZERO)
	check(lines.size()==6 and lines[0]==Vector2.ZERO and lines[2]==Vector2.ZERO and lines[4]==Vector2.ZERO
		and lines[1].y>0.0 and lines[3].y<0.0 and lines[5].y<0.0,"HUD reticle has three joined Y arms")
	var ruler_before: float = hud.sphere.travel_tick_angle(0.0,4)
	var ruler_after: float = hud.sphere.travel_tick_angle(4.0,4)
	var ruler_wrapped: float = hud.sphere.travel_tick_angle(10.0,4)
	check(ruler_after<ruler_before and absf(ruler_before-ruler_wrapped)<0.001,
		"HUD repeated ruler notches scroll and wrap with world travel")
	world.aim.x = PI/2.0
	world.pose_camera()
	check(hud.bearing_marker()==hud.OUTSIDE, "HUD pad outside field of view")
	world.aim.x = PI
	world.pose_camera()
	var rear_horizon: Vector2 = hud.sphere.project(hud,hud.sphere.direction(180,0))
	check(rear_horizon.distance_to(root.get_visible_rect().size/2.0)<0.3,"AR rear hemisphere has fixed horizon geometry")
	check(hud.bearing_marker()==hud.OUTSIDE and world.cockpit.displays.all(func(mfd): return not mfd.rendering), "HUD rear view hides pad and stops updating MFD targets")
	world.preset_view(false)
	var horizon: PackedVector2Array = hud.pitch_line(0.0)
	world.preset_view(true)
	var down_horizon: PackedVector2Array = hud.pitch_line(0.0)
	check(horizon[0].distance_to(down_horizon[0])>100 and hud.v("pitch")==0,"HUD horizon moves with gaze independently of measured pitch")
	var screen := screen_for(world,1,"tab_1")
	check(world.cockpit.screen_covered(world.camera,screen,0),"HUD console occlusion")
	world.preset_view(false)
	var barrier := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(7,14,1)
	collider.shape = box
	barrier.add_child(collider)
	barrier.position = Vector3(0,12,-70)
	world.add_child(barrier)
	await ticks(4)
	world.nav_time = -1
	await ticks(4)
	check(not hud.beacon_clear and hud.bearing_marker()==hud.OUTSIDE,"HUD hides a pad behind range collision geometry")
	barrier.queue_free()
	await ticks(4)
	world.nav_time = -1
	await ticks(4)
	check(hud.beacon_clear and hud.bearing_marker()!=hud.OUTSIDE,"HUD restores pad after obstruction is removed")
	hud.goal = 37.0
	check(hud.bearing_marker()==hud.OUTSIDE,"HUD projects only registered pads")
	hud.goal = world.destination
	hud.beacon_clear = true
	hud.clock = 0.5
	check(hud.bearing_marker()==hud.OUTSIDE and not hud.valid("heading"),"HUD expired observation hidden")
	tap(KEY_V)
	check(world.preview_night and not hud.night and not world.ship.plant.instruments,"HUD night preset is presentation only")
	world.queue_free()
	await process_frame

func training_drill() -> void:
	var world = RangeScene.instantiate()
	root.add_child(world)
	await ticks(30)
	check(not world.training.enabled and world.training.active_targets()==0,"TRAIN disabled on entry")
	world.operate(0)
	await ticks(12)
	tap(KEY_F2)
	hold_console(world)
	click_at(screen_for(world,1,"tab_3"))
	check(world.cockpit.displays[1].page.tab==3,"TRAIN centre console page")
	click_at(screen_for(world,1,"22"))
	click_at(screen_for(world,1,"23"))
	check(world.training.interval==11 and world.training.follow_speed==48,"TRAIN interval and speed console controls")
	click_at(screen_for(world,1,"20"))
	release_console()
	check(world.training.enabled and world.training.phase=="LOCK" and world.audio.drill_phase=="LOCK",
		"TRAIN initial locked phase and cue")
	await ticks(2)
	var lock_points: Array = world.training.lock_sources.duplicate()
	check(world.training.mounted[0].is_visible_in_tree() and lock_points[0].is_equal_approx(world.training.mounted[0].global_position)
		and is_equal_approx(lock_points[0].y,2.65),"TRAIN lock is on loaded ground rail")
	check(world.training.launchers.size()==4 and is_equal_approx(world.training.launchers[2].position.y,0.0),
		"TRAIN both launcher pairs fixed on ground")
	var original_rotation: Vector3 = world.camera.rotation
	var all_views_have_warnings := true
	var all_headings_correct := true
	for yaw in [0.0,0.7,PI/2,PI,-PI/2]:
		for pitch in [-1.48,-0.55,0.0,0.55,1.48]:
			world.camera.rotation = Vector3(pitch,yaw,0)
			var anchors: Array = world.panel.lock_anchors()
			if anchors.size()!=2:
				all_views_have_warnings = false
				continue
			for idx in anchors.size():
				var anchor: Dictionary = anchors[idx]
				var ray: Vector3 = anchor.ray
				var expected: Vector3 = world.panel.observed_basis*world.panel.sphere.direction(-90.0 if idx==0 else 90.0,0)
				all_views_have_warnings = all_views_have_warnings and ray.is_equal_approx(expected)
				var target: Vector3 = world.camera.to_global(Vector3(35,50,100))
				var indicator: Dictionary = world.panel.lock_indicator(anchor,target)
				var target_ray: Vector3 = (target-world.camera.global_position).normalized()
				var tangent := (target_ray-ray*target_ray.dot(ray)).normalized()
				all_headings_correct = all_headings_correct and Vector3(indicator.tangent).dot(tangent)>0.98
	world.camera.rotation = original_rotation
	var side_arrows: PackedVector2Array = world.panel.warning_lines(Vector2.ZERO,Vector2.RIGHT)
	check(lock_points.size()==2 and all_views_have_warnings and absf(side_arrows[0].y-side_arrows[3].y)>world.panel.size.y*0.14,
		"TRAIN warning anchors stay fixed on aircraft HUD in all views")
	check(all_headings_correct,"TRAIN warnings point along the sphere toward offscreen missiles")
	await ticks(122)
	check(world.training.phase=="LAUNCH" and world.audio.drill_phase=="LAUNCH" and world.training.active_targets()==2,
		"TRAIN two targets launch after lock")
	var launched_points: Array = world.training.warning_sources()
	check(world.training.trails[0].emitting and world.training.lock_sources.is_empty() and lock_points.size()==2 and launched_points.size()==2
		and launched_points[0].distance_to(lock_points[0])<1.0,
		"TRAIN lock warning continues on the launched missiles")
	check(absf(world.training.next_launch-world.training.time-11.0)<0.2,"TRAIN interval schedules next wave")
	check(world.audio.players.contact_acquired.stream.data != world.audio.players.urgent_notice.stream.data,
		"TRAIN lock and launch tones differ")
	var ship_position: Vector3 = world.ship.global_position
	var initial_distance: float = world.training.targets[0].position.distance_to(ship_position)
	var initial_velocity: Vector3 = world.training.velocities[0]
	check(world.training.accelerations[0].length()>0.1 and initial_velocity.length()<world.training.follow_speed,
		"TRAIN targets begin with gradual exhaust acceleration")
	await ticks(42)
	var velocity_now: Vector3 = world.training.velocities[0]
	check(world.training.targets[0].position.distance_to(ship_position)<initial_distance-3.0
		and velocity_now.length()>initial_velocity.length() and initial_velocity.angle_to(velocity_now)>0.02,
		"TRAIN momentum and thrust produce a curved approach")
	check(velocity_now.y>12 and world.training.targets[0].position.y>lock_points[0].y+6 and not world.training.mounted[0].visible,
		"TRAIN rises from launcher under thrust")
	await ticks(45)
	check(world.training.velocities[0].y<0 and world.training.velocities[0].length()>43,
		"TRAIN loft transitions to fast descent")
	var previous_scan: float = world.training.last_scan
	for frame in 15:
		await physics_frame
		if world.training.last_scan>previous_scan:
			break
	check(world.training.observed_positions.size()==2 and absf(world.training.last_scan-previous_scan-0.1)<0.025,
		"TRAIN radar samples every 0.1 seconds")
	var previous_display: float = world.training.last_display
	for frame in 15:
		await physics_frame
		if world.training.last_display>previous_display:
			break
	var shown: Array = world.training.presented_positions.duplicate()
	var refreshed: float = world.training.last_display
	check(shown.size()==2 and shown==world.training.observed_positions
		and absf(refreshed-previous_display-0.1)<0.025,"TRAIN display uses a fresh sensor sample every 0.1 seconds")
	await ticks(3)
	check(world.training.last_display==refreshed
		and world.training.presented_positions==shown,
		"TRAIN square holds the same world position between samples")
	for frame in 9:
		await physics_frame
		if world.training.last_display>refreshed:
			break
	check(world.training.presented_positions.size()==2 and world.training.presented_positions!=shown
		and absf(world.training.last_display-refreshed-0.1)<0.025,"TRAIN marker jumps at the next display interval")
	tap(KEY_F1)
	var first: Vector2 = world.camera.unproject_position(world.training.targets[0].global_position)
	var move := InputEventMouseMotion.new()
	move.position = first
	root.push_input(move,true)
	await process_frame
	var physical_cursor: Vector2 = world.panel.sphere.project(world.panel,world.panel.aim_world)
	check(physical_cursor.distance_to(first)<0.2 and world.panel.has_cursor,
		"TRAIN aiming cursor follows sight ray offset=%.3f px" % physical_cursor.distance_to(first))
	var signal_strength: float = world.audio.players.urgent_notice.volume_db
	check(signal_strength>world.audio.players.contact_acquired.volume_db+3.0
		and world.audio.players.urgent_notice.stream.get_length()>0.7,"TRAIN launch alert intensifies")
	tap(KEY_F)
	await ticks(2)
	check(world.training.hits==0 and world.training.rounds.any(func(round): return round.mesh.visible),
		"TRAIN discrete round travels before impact")
	await ticks(29)
	check(world.training.active_targets()==1 and world.training.hits==1 and world.training.warning_sources().size()==1,"TRAIN single warning remains after one intercept")
	await ticks(12)
	var second: Vector2 = world.camera.unproject_position(world.training.targets[1].global_position)
	move.position = second
	root.push_input(move,true)
	pointer(second,MOUSE_BUTTON_LEFT,true)
	await ticks(13)
	check(world.training.rounds.filter(func(round): return round.mesh.visible).size()>=2,"TRAIN held trigger fires several visible rounds")
	pointer(second,MOUSE_BUTTON_LEFT,false)
	await ticks(28)
	check(world.training.active_targets()==0 and world.training.hits==2 and world.training.warning_sources().is_empty(),"TRAIN warnings clear after both targets are intercepted")
	check(world.ship.plant.energy<world.ship.cfg.battery_j and not world.ship.online(),
		"TRAIN no propulsion arming or power mutation")
	tap(KEY_F2)
	hold_console(world)
	click_at(screen_for(world,1,"20"))
	release_console()
	check(not world.training.enabled and world.training.active_targets()==0 and world.audio.drill_phase=="OFF"
		and world.training.presented_positions.is_empty() and world.training.trails.all(func(m): return not m.visible and not m.emitting),
		"TRAIN stop clears simulated targets and warnings")
	world.ship.position.y += 15.0
	world.ship.linear_velocity = Vector3.ZERO
	await ticks(3)
	world.training.command(20)
	world.training.next_launch = world.training.time+100.0
	world.training.targets[0].global_position = world.ship.global_position+Vector3(4.0,0.35,0)
	world.training.targets[0].show()
	world.training.velocities[0] = Vector3.LEFT*30.0
	await ticks(5)
	check(world.training.misses==1 and not world.training.targets[0].visible and world.ship.linear_velocity.x < -8.0
		and world.ship.angular_velocity.length()>0.8,
		"TRAIN missile blast strongly displaces and rotates ship")
	world.training.command(20)
	var deadline := Time.get_ticks_msec()+900
	while Time.get_ticks_msec()<deadline and (world.audio.players.ui_accept.playing or world.audio.players.shot.playing):
		await process_frame
	world.audio.stop_all()
	world.queue_free()
	await process_frame

func facility_art() -> void:
	var art_script = preload("res://scripts/range_art.gd")
	var before = art_script.new()
	var after = art_script.new()
	before.industrial = false
	root.add_child(before)
	root.add_child(after)
	await process_frame
	var legacy_shapes := static_range_shapes(before)
	var new_shapes := static_range_shapes(after)
	check(legacy_shapes.size()>10 and legacy_shapes==new_shapes,
		"ART both facility designs use the same collision positions and sizes")
	var normal_ready := false
	var ao_ready := false
	for item in after.get_children():
		if item is MeshInstance3D and String(item.name).begins_with("FacilitySurface"):
			var mat: StandardMaterial3D = item.mesh.surface_get_material(0)
			if mat != null:
				normal_ready = normal_ready or (mat.normal_enabled and mat.normal_texture != null)
				ao_ready = ao_ready or (mat.ao_enabled and mat.ao_texture != null and mat.roughness_texture != null)
	check(normal_ready and ao_ready and after.daylight.shadow_enabled and not before.daylight.shadow_enabled,
		"ART facility uses normal and baked AO maps and one shadow-casting light")
	before.queue_free()
	after.queue_free()
	await process_frame

func static_range_shapes(art: Node3D) -> Array:
	var result := []
	for item in art.get_children():
		if item is StaticBody3D:
			var collider: CollisionShape3D = item.get_child(0)
			result.append([item.transform,collider.transform,collider.shape.size])
	return result

func bench() -> void:
	var normal = ship.Plant.new(ship.cfg)
	var faulty = ship.Plant.new(ship.cfg)
	var dt := 1.0/60.0
	var worst := 0.0
	var residual := 0.0
	var bounds := true
	var derate := false
	var trip := false
	var warning := false
	var difference := 0.0
	var latched := false
	for p in [normal, faulty]:
		p.toggle("BATTERY",true)
		p.tick(dt,0.0,false,false,false)
		var expected: float = p.energy
		p.toggle("GEN",true)
		if p == faulty:
			p.fixture = "pump"
		for i in 8100:
			if i == 180:
				p.toggle("BUS",true)
				p.toggle("COOL",true)
			if i == 190:
				p.toggle("ARM",true)
			p.tick(dt,165000.0,i >= 300 and i < 390,false,false)
			expected += (p.charge - p.discharge)*dt
			worst = maxf(worst,absf(p.generated + p.discharge - p.load_w - p.charge))
			bounds = bounds and p.energy >= 0 and p.energy <= p.cfg.battery_j and p.generated <= p.capacity + 0.01 and p.discharge <= p.cfg.max_discharge_w and p.charge*p.discharge == 0
			if i == 2400:
				difference = p.temperature - difference
			if p == faulty:
				warning = warning or "HOT" in p.alarms
				derate = derate or ("DERATE" in p.alarms and p.drive_w < 165000 and p.arm)
				trip = trip or ("HEAT TRIP" in p.alarms and not p.arm and p.drive_w == 0.0)
				latched = latched or (trip and p.thermal == 3 and p.temperature < 384.0)
		residual = maxf(residual,absf(p.energy-expected))
	check(worst <= 0.1 and residual <= 1.0 and bounds, "F07 balance %.6f W / %.6f J" % [worst,residual])
	check(normal.thermal == 0 and difference > 5.0 and faulty.flow < normal.flow and "LOW FLOW" in faulty.alarms,"F06/F08 pump delta at 40s %.2f K" % difference)
	check(warning and derate and trip and latched,"F06 hot / derate / trip / hysteresis")
	faulty.fixture = "none"
	for i in 5400:
		faulty.tick(dt,0,false,false,false)
	check(faulty.thermal == 0 and not faulty.arm,"F06 cooled, remains disarmed")
	var empty = ship.Plant.new(ship.cfg)
	empty.energy = 0.0
	empty.toggle("BATTERY",true)
	empty.tick(dt,12000,true,false,false)
	check(not empty.instruments and empty.drive_w == 0 and empty.discharge == 0, "F07 depleted battery")
	var jet = ship.Drive.new(ship.cfg)
	jet.jets[0].fault = true
	jet.request(Vector3.UP*1.0e6, Vector3.ZERO, dt)
	check(jet.jets[0].spool == 0.0 and jet.jets[1].spool > 0 and jet.jets[1].spool < jet.jets[1].target and jet.requested_lift <= jet.rated_lift, "F04 finite spool, nozzle fault")


func av_checks() -> void:
	var world = PreviewScene.instantiate()
	root.add_child(world)
	await ticks(2)
	world.preview_sound = true
	var sound = world.audio
	var hud = world.panel
	var flags = world.notices
	var valid := true
	for key in sound.players:
		var player: AudioStreamPlayer = sound.players[key]
		var stream: AudioStreamWAV = player.stream
		var spec: Dictionary = sound.profile.cues[key]
		valid = valid and player.bus=="Cockpit"+spec.bus and AudioServer.get_bus_index(player.bus)>0
		valid = valid and stream.mix_rate==48000 and not stream.stereo and stream.format==AudioStreamWAV.FORMAT_16_BITS
		valid = valid and (stream.loop_mode==AudioStreamWAV.LOOP_FORWARD)==spec.get("loop",false)
		if spec.get("loop",false):
			valid = valid and stream.loop_end==stream.data.size()/2
	check(valid,"AV 26 PCM streams, loop samples and six routed buses")
	check(not hud.coordinates and hud.world_grid,"AV debug coordinates independent from grid")
	var pose: Transform3D = world.ship.transform
	tap(KEY_B)
	check(hud.style==1 and world.menu.values.world==0,"AV HUD DUSK independent of DAY")
	tap(KEY_V)
	tap(KEY_V)
	check(world.menu.values.world==1 and world.ship.transform==pose,"AV DUSK keeps fixed pose")
	world.operate(27)
	check(hud.coordinates and hud.world_grid,"AV coordinates selectable")
	tap(KEY_J)
	var onset: int = hud.last_event.id
	check(sound.last_event.id==onset and onset==flags.rows[0].id and sound.selected=="system_warning" and hud.alert_text=="GEAR JAM","AV same event ID on HUD, MFD and sound")
	var frame = world.preview_obs
	sound.present(hud.last_event)
	check(sound.played.system_warning==1,"AV duplicate event ID ignored")
	for n in 100:
		flags.observe(frame,[],"OFF")
		sound.update(frame,0.01)
	check(sound.played.system_warning==1,"AV repeated observations do not replay")
	sound.update(frame,1.01)
	check(sound.played.system_warning==2,"AV warning repeats on scheduler only")
	flags.observe(frame,[],"LAUNCH")
	check(sound.selected=="urgent_notice" and not sound.players.system_warning.playing and sound.played.urgent_notice==1,"AV urgent preempts equipment")
	flags.observe(frame,[],"OFF")
	check(sound.selected=="system_warning" and sound.played.system_warning==3,"AV unacknowledged equipment returns")
	world.operate(8)
	check(sound.selected=="" and not sound.playing("Alert") and hud.alert_text.contains("ACK") and frame.alarms==["GEAR JAM"],"AV ACK silences but keeps fault")
	flags.observe(frame,["GEAR JAM"],"OFF")
	check(sound.played.system_warning==3,"AV no repeat after ACK")
	frame.alarms.append("DERATE")
	flags.observe(frame,["GEAR JAM"],"OFF")
	check(sound.played.system_warning==4 and flags.title.begins_with("DERATE"),"AV new warning after ACK")
	frame.alarms.clear()
	flags.observe(frame,[],"OFF")
	frame.alarms = ["GEAR JAM"]
	flags.observe(frame,[],"OFF")
	check(sound.played.system_warning==5 and sound.last_event.id!=onset,"AV recurrence gets fresh ID")
	flags.observe(frame,["GEAR JAM"],"LAUNCH")
	check(sound.selected=="urgent_notice","AV ACK does not mute training")
	tap(KEY_P)
	await ticks(4)
	check(not hud.i.live and world.cockpit.displays[1].page.controls.is_empty() and sound.players.values().all(func(p): return not p.playing),"AV blackout silences and clears controls")
	tap(KEY_P)
	await ticks(3)
	check(hud.i.live and not world.ship.plant.instruments and sound.played.system_warning==5,"AV restored preview isolated from plant and ACK retained")
	frame.indications.gen = "STARTING"
	frame.indications.gear = "EXT"
	flags.observe(frame,[],"OFF")
	sound.update(frame,0.1)
	check(sound.playing("generator_start") and sound.playing("gear_move"),"AV starter and gear active")
	frame.indications.gen = "FAULT"
	frame.indications.gear = "STOP"
	frame.sensors.pump.value = 0
	flags.observe(frame,[],"OFF")
	for n in 24:
		sound.update(frame,0.1)
	check(not sound.playing("generator_start") and not sound.playing("gear_move") and not sound.players.cabin_fan_loop.playing,"AV failed start, gear stop and cooling stop")
	sound.mix(1,1,1,0)
	check(AudioServer.is_bus_mute(AudioServer.get_bus_index("CockpitAlert")) and flags.title!="","AV bus mute preserves warning")
	world.preview_sound = false
	sound.stop_all()
	world.queue_free()
	await process_frame
	# Let the dummy mixer release streams on its wall clock even under --fixed-fps.
	OS.delay_msec(240)
	await process_frame
