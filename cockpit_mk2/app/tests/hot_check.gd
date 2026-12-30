extends SceneTree

var failed:=false

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ",label)
	failed=failed or not ok

func button(world, id: JoyButton, down:=true) -> void:
	var event:=InputEventJoypadButton.new()
	event.button_index=id
	event.pressed=down
	world._input(event)

func run() -> void:
	for scene in ["heavy","sfs"]:
		var world=load("res://scenes/"+scene+".tscn").instantiate()
		root.add_child(world)
		current_scene=world
		await physics_frame
		check(not world.ship.online() and not world.partner.online(),scene+" cold pair")
		world.menu.open_menu()
		world.menu.hot.pressed.emit()
		check(paused and current_scene==world,"confirm restart")
		world.menu.hot.pressed.emit()
		await scene_changed
		world=current_scene
		for n in 60:
			await physics_frame
		var ship=world.ship
		var other=world.partner
		check(ship.online() and other.online() and ship.ground and other.ground,scene+" hot pair on ground")
		ship.pilot.move=Vector3.RIGHT
		button(world,JOY_BUTTON_X)
		check(world.ship==other and world.camera.get_parent()==other and ship.pilot.move==Vector3.ZERO,"switch station")
		button(world,JOY_BUTTON_X)
		check(world.ship==ship and world.camera.get_parent()==ship,"return station")
		world.aim=Vector2(1,0.4)
		button(world,JOY_BUTTON_RIGHT_STICK)
		check(world.aim==Vector2.ZERO,"center")
		if scene=="heavy":
			var stick:=InputEventJoypadMotion.new()
			stick.axis=JOY_AXIS_RIGHT_X
			stick.axis_value=1.0
			check(InputMap.event_is_action(stick,"mk_yaw_r") and not InputMap.event_is_action(stick,"mk_bank_r"),"MS right yaw")
			stick.axis=JOY_AXIS_LEFT_X
			check(InputMap.event_is_action(stick,"mk_yaw_r") and not InputMap.event_is_action(stick,"mk_right"),"MS left yaw")
			world.camera.look_at(world.beam.drone.global_position)
			stick.axis=JOY_AXIS_TRIGGER_LEFT
			world._input(stick)
			for n in 23:
				await physics_frame
			stick.axis_value=0
			world._input(stick)
			check(not world.training.enabled and not world.fire_pad_held and not world.beam.gun_hits.is_empty(),"LT stage gun hits "+str(world.beam.gun_hits))
			world.preset_view(false)
		ship.pilot.move=Vector3.UP
		for n in 100:
			await physics_frame
		check(ship.height()>1.0,scene+" lift "+str(ship.height()))
		ship.rotation.z=0.25
		ship.pilot.turn=Vector3.ONE
		button(world,JOY_BUTTON_LEFT_STICK)
		check(ship.leveling and ship.pilot.turn==Vector3.ZERO and ship.pilot.move==Vector3.ZERO,"level priority")
		button(world,JOY_BUTTON_X)
		check(world.ship==ship,"level priority over station switch")
		button(world,JOY_BUTTON_LEFT_STICK,false)
		if scene=="heavy":
			button(world,JOY_BUTTON_LEFT_STICK)
			check(not ship.leveling and not ship.ground,"level canceled in flight")
			world.read_controls=true
			Input.action_press("mk_yaw_l")
			await physics_frame
			await physics_frame
			check(ship.pilot.turn.y>0 and not ship.leveling,"control available after cancel")
			Input.action_release("mk_yaw_l")
			world.read_controls=false
			button(world,JOY_BUTTON_LEFT_STICK,false)
			button(world,JOY_BUTTON_LEFT_STICK)
			button(world,JOY_BUTTON_LEFT_STICK,false)
		for n in 80:
			await physics_frame
		check(absf(ship.rotation.z)<0.12,scene+" roll "+str(ship.rotation.z))
		world.menu.open_menu()
		world.menu.reset.pressed.emit()
		world.menu.reset.pressed.emit()
		await scene_changed
		world=current_scene
		check(not world.ship.online() and not world.partner.online(),"cold again")
		world.queue_free()
		await physics_frame
	await process_frame
	quit(1 if failed else 0)
