extends SceneTree

# Run with --fixed-fps 60 --script res://tests/loft_check.gd -- --test --preset=loft --sound
func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var world = load("res://scenes/hud_preview.tscn").instantiate()
	root.add_child(world)
	var drill = world.training
	var original: Transform3D = world.ship.global_transform
	var peak := 0.0
	var fastest := 0.0
	var phases := []
	var path := OS.get_environment("TERN_CAPTURE")
	var samples := {75:"rail",162:"rise",200:"crest",235:"descent"}
	for n in 390:
		await physics_frame
		if phases.is_empty() or phases[-1]!=drill.phase:
			phases.append(drill.phase)
		if drill.targets[0].visible:
			peak = maxf(peak,drill.targets[0].global_position.y)
			fastest = maxf(fastest,drill.velocities[0].length())
		if n in samples:
			var on_rail: bool = drill.phase=="LOCK" and not drill.lock_sources.is_empty()
			var pos: Vector3 = drill.lock_sources[0] if on_rail else drill.targets[0].global_position
			print(samples[n]," at ",drill.time," position ",pos," velocity ",Vector3.ZERO if on_rail else drill.velocities[0])
			if not path.is_empty() and DisplayServer.get_name()!="headless":
				await RenderingServer.frame_post_draw
				var result := root.get_texture().get_image().save_png(path+"-"+samples[n]+".png")
				assert(result==OK)
	var ok: bool = phases==["OFF","LOCK","LAUNCH","WAIT","LOCK"] or phases==["LOCK","LAUNCH","WAIT","LOCK"]
	ok = ok and fastest>51 and peak>15 and drill.misses==2 and world.ship.global_transform==original
	ok = ok and not world.ship.plant.instruments and world.book.file==null
	if world.preview_sound:
		ok = ok and world.audio.played.get("contact_acquired",0)==2 and world.audio.played.get("urgent_notice",0)>=1
	print("LOFT ",phases," peak ",peak," speed ",fastest," reached ",drill.misses," PASS ",ok)
	world.preview_sound = false
	world.audio.stop_all()
	world.queue_free()
	await process_frame
	OS.delay_msec(220)
	await process_frame
	quit(0 if ok else 1)
