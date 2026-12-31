extends "res://tests/mk2_suite.gd"

func run() -> void:
	change_scene_to_file("res://trials/desk.tscn")
	await scene_changed
	var desk=current_scene
	check(not desk.experimental.button_pressed and desk.cone.disabled and not desk.cone.button_pressed,"opt in only")
	desk.experimental.button_pressed=true
	desk.switches.legs.button_pressed=true
	check(not desk.cone.disabled and not desk.cone.button_pressed,"M4.6 retained")
	desk.cone.button_pressed=true
	desk.switches.vector.button_pressed=true
	check(desk.cone.disabled and not desk.angle.editable,"main gimbal excludes cone")
	desk.switches.legs.button_pressed=true
	desk.switches.ankle.button_pressed=true
	desk.switches.surface.button_pressed=true
	check(desk.angle.editable and desk.angle.value==30 and desk.geometry.selected==3 and desk.adaptive.button_pressed,"C A3 AUTO")
	for i in 6: await process_frame
	check(desk.choices[0].global_position.y>0 and desk.angle.global_position.y<desk.size.y-40,"menu bounds",[desk.size,desk.choices[0].global_position,desk.angle.global_position])
	if "--capture" in OS.get_cmdline_user_args():
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(OS.get_environment("SFS_REPORT")+"/menu.png")
	finish()
