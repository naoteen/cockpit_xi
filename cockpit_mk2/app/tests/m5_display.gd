extends "res://tests/trial_pilot.gd"

func run() -> void:
	if DisplayServer.get_name()=="headless":
		print("M5 display requires a renderer")
		finish()
		return
	change_scene_to_file("res://trials/desk.tscn")
	await scene_changed
	current_scene.experimental.button_pressed=true
	current_scene.switches.legs.button_pressed=true
	current_scene.choices[1].pressed.emit()
	await scene_changed
	world=current_scene
	body=world.ship
	trial=world.trial
	await fly(1.5)
	await fly(2.1,Vector3(0,1,-1))
	await fly(1.9)
	body.flight_control.request_level(body)
	body.flight_control.release_level()
	await fly(1.85)
	var displays:Array=world.cockpit.displays
	for i in 3:
		displays[i].page.tab=[0,2,1][i]
		displays[i].page.update_controls()
		displays[i].set_rendering(true)
	await process_frame
	await RenderingServer.frame_post_draw
	var path:=OS.get_environment("SFS_REPORT")+"/"
	for i in 3:
		var screen:SubViewport=displays[i].target
		check(screen.get_texture().get_image().save_png(path+["power","land","leg"][i]+".png")==OK,"MFD "+str(i))
	check(root.get_texture().get_image().save_png(path+"hud.png")==OK,"HUD")
	print("M5 DISPLAY ",body.panel.current.landing)
	trial.abort()
	trial.view.back.pressed.emit()
	await scene_changed
	await process_frame
	finish()
