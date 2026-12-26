extends SceneTree

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var monitor = load("res://scenes/audio_preview.tscn").instantiate()
	root.add_child(monitor)
	var audio = monitor.audio
	var capture := AudioEffectCapture.new()
	capture.buffer_length = 2.0
	AudioServer.add_bus_effect(0,capture)
	var ok := true
	for key in audio.players:
		monitor.solo(key)
		ok = ok and audio.players[key].playing
	var before: int = audio.played.get("shot",0)
	monitor.action("BURST")
	for frame in 80:
		monitor._process(1.0/60.0)
	ok = ok and audio.played.shot-before==15 and monitor.mode=="IDLE"
	monitor.action("STOP")
	for voice in audio.shots:
		ok = ok and not voice.playing
	monitor.action("SEQUENCE")
	var phases := []
	for frame in 166:
		monitor._process(0.1)
		if phases.is_empty() or phases[-1]!=monitor.last:
			phases.append(monitor.last)
	print("Scenario ",phases)
	ok = ok and phases==["PAD B","CONTACT","GEAR JAM","SIM  /  LAUNCH","GEAR JAM","","RESTORED"]
	monitor.action("STOP")
	monitor.action("COMPETE")
	monitor.set_process(false)
	audio.mix(1.0,1.0,1.0,1.0)
	monitor.obs.indications.gear = "RET"
	monitor._process(1.0)
	audio.play_once("generator_start")
	audio.play_once("impact")
	# Force UI and INFO on top of ALERT to stress the mix beyond the normal scheduler.
	audio.play_once("ui_accept")
	audio.play_once("info_popup")
	audio.measure()
	capture.clear_buffer()
	var peak := 0.0
	var frames := 0
	var shots := 0
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec()-start<2500:
		await process_frame
		if shots<15 and (Time.get_ticks_msec()-start)*15>=shots*1000:
			audio.play_once("shot")
			shots += 1
		monitor._process(0.033)
		for sample in capture.get_buffer(capture.get_frames_available()):
			peak = maxf(peak,maxf(absf(sample.x),absf(sample.y)))
			frames += 1
	print("Mix rate ",AudioServer.get_mix_rate()," frames ",frames," dropped ",capture.get_discarded_frames(),
		" shots ",shots," voices ",audio.high_water," peak dBFS ",linear_to_db(peak))
	ok = ok and frames>0 and peak>0.01 and linear_to_db(peak)<=-1.0 and shots==15 and audio.high_water>=10 and capture.get_discarded_frames()==0
	AudioServer.remove_bus_effect(0,AudioServer.get_bus_effect_count(0)-1)
	monitor.action("STOP")
	await create_timer(0.3).timeout
	print("AUDIO CHECK ", "PASS" if ok else "FAIL")
	quit(0 if ok else 1)
