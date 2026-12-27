extends SceneTree

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	if "--audio-preview" in OS.get_cmdline_user_args():
		var monitor = load("res://scenes/audio_preview.tscn").instantiate()
		root.add_child(monitor)
		for n in 12:
			await RenderingServer.frame_post_draw
		quit(root.get_texture().get_image().save_png(OS.get_environment("TERN_CAPTURE")+".png"))
		return
	var world = load("res://scenes/hud_preview.tscn").instantiate()
	root.add_child(world)
	var path := OS.get_environment("TERN_CAPTURE")
	if "--menu" in OS.get_cmdline_user_args():
		world.menu.open_menu()
	world.ir_selected = "--ir" in OS.get_cmdline_user_args()
	for n in 14:
		await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	var status := frame.save_png(path+".png")
	var metadata := FileAccess.open(path+".json",FileAccess.WRITE)
	metadata.store_string(JSON.stringify({"revision":OS.get_environment("TERN_REVISION"),"preset":world.preview,
		"eye":str(world.camera.global_transform),"airframe":str(world.ship.global_transform),
		"snapshot":world.display_observation(),"ir":world.ir_selected,"size":str(frame.get_size()),
		"renderer":RenderingServer.get_current_rendering_method(),"gpu":RenderingServer.get_video_adapter_name(),
		"settings":world.menu.values,"engine":Engine.get_version_info().string},"  "))
	metadata.close()
	quit(status)
