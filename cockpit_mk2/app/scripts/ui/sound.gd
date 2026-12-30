extends Node

const DATA := "res://config/audio_profile.json"
var profile: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DATA))
var players := {}
var channels := {}
var shots: Array[AudioStreamPlayer] = []
var shot_index := 0
const SHOT_PITCH := [1.0,0.972,1.025,0.949,1.012,0.987,1.036]
var played := {}
var last_event := {}
var last_alert_id := -1
var selected := ""
var remaining := 0.0
var info_delay := 0.0
var duck_db := 0.0
var last_gen := "--"
var drill_phase := "OFF"
var rated_power := 255000.0
var high_water := 0
var mix_peak := -200.0

func _ready() -> void:
	for group in profile.bus_db:
		var bus_name: String = "Cockpit"+group
		if AudioServer.get_bus_index(bus_name)<0:
			AudioServer.add_bus()
			var index := AudioServer.bus_count-1
			AudioServer.set_bus_name(index,bus_name)
			AudioServer.set_bus_send(index,"Master")
	mix(1,0.68,0.68,0.68)
	for key in profile.cues:
		var cue: Dictionary = profile.cues[key]
		var stream: AudioStreamWAV = load("res://assets/audio/%s.wav" % key)
		if cue.get("loop",false):
			stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
			stream.loop_end = stream.data.size()/2
		var output := AudioStreamPlayer.new()
		output.stream = stream
		output.bus = "Cockpit"+cue.bus
		players[key] = output
		add_child(output)

	# The tail lasts just under three firing intervals. Keep each pitch independent.
	shots.append(players.shot)
	for n in 2:
		var voice := AudioStreamPlayer.new()
		voice.stream = players.shot.stream
		voice.bus = players.shot.bus
		add_child(voice)
		shots.append(voice)

func mix(master: float,machine: float,ui: float,alert: float) -> void:
	for group in profile.bus_db:
		var index := AudioServer.get_bus_index("Cockpit"+group)
		var gain := master*(alert if group=="Alert" else ui if group in ["UI","Info"] else machine)
		AudioServer.set_bus_mute(index,gain<=0)
		AudioServer.set_bus_volume_db(index,profile.bus_db[group]+linear_to_db(maxf(gain,0.0001)))

func silence(channel: String) -> void:
	if channels.has(channel):
		players[channels[channel]].stop()
		channels.erase(channel)

func play_once(key: String,gain := 0.65) -> void:
	if key=="shot":
		var voice := shots[shot_index%shots.size()]
		voice.pitch_scale = SHOT_PITCH[shot_index%SHOT_PITCH.size()]
		voice.volume_db = linear_to_db(gain)
		voice.play()
		shot_index += 1
		played.shot = played.get("shot",0)+1
		return
	var channel: String = profile.cues[key].bus
	if key.begins_with("beam_") or key in ["gear_move","generator_start"]:
		channel = key
	silence(channel)
	channels[channel] = key
	var out: AudioStreamPlayer = players[key]
	out.volume_db = linear_to_db(gain)
	out.play()
	played[key] = played.get(key,0)+1

func present(event: Dictionary) -> void:
	if event.kind in ["system_warning","urgent_notice","caution"]:
		if last_alert_id==event.id:
			return
		last_alert_id = event.id
	last_event = event
	var cue: String = event.kind
	if cue=="clear":
		selected = ""
		last_alert_id = -1
		silence("Alert")
		return
	match profile.cues[cue].bus:
		"Alert":
			silence("Info")
			silence("UI")
			selected = cue
			remaining = profile.repeat.get(cue,INF)
			play_once(cue,0.86)
		"Info":
			if not playing("Alert") and selected not in ["urgent_notice","system_warning"] and info_delay<=0 and not playing("Info"):
				play_once(cue,0.47)
				info_delay = 0.5
		"UI":
			if not playing("Alert") and selected not in ["urgent_notice","system_warning"] and not playing("Info"):
				play_once(cue)
		_:
			play_once(cue)

func playing(channel: String) -> bool:
	return channels.has(channel) and players[channels[channel]].playing

func stop_all() -> void:
	for player in players.values():
		player.stop()
	for voice in shots:
		voice.stop()
	shot_index = 0
	channels.clear()
	last_alert_id = -1
	selected = ""
	duck_db = 0
	info_delay = 0

func continuous(key: String,gain: float,pitch: float,dt: float) -> void:
	var out: AudioStreamPlayer = players[key]
	var smoothing := 1.0-exp(-dt/0.12)
	var amp := lerpf(db_to_linear(out.volume_db) if out.playing else 0.0,gain*db_to_linear(duck_db),smoothing)
	if amp<0.0001:
		out.stop()
		return
	out.volume_db = linear_to_db(amp)
	out.pitch_scale = lerpf(out.pitch_scale,pitch,smoothing)
	if not out.playing:
		out.play()

func update(obs: Dictionary,delta: float) -> void:
	var i: Dictionary = obs.indications
	last_gen = i.gen
	if not i.live:
		stop_all()
		return
	if i.gen!="STARTING":
		silence("generator_start")
	if i.gear in ["EXT","RET"] or (obs.has("sfs") and obs.sfs.power.brake>3000) or (obs.has("mk2") and (obs.mk2.power.legs>0 or obs.mk2.power.brake>0)):
		if not playing("gear_move"):
			play_once("gear_move",0.48)
	else:
		silence("gear_move")
	info_delay -= delta
	if selected!="":
		remaining -= delta
		if remaining<=0:
			play_once(selected,0.86)
			remaining = profile.repeat[selected]
	var duck := playing("Alert") or selected in ["urgent_notice","system_warning"]
	duck_db = move_toward(duck_db,-4.5 if duck else 0.0,delta*(90 if duck else 18))
	var s: Dictionary = obs.sensors
	var thrust := clampf(s.drive.value/rated_power,0,1)
	var gen := clampf(s.generator.value/rated_power,0,1)
	continuous("cabin_electric_loop",0.41,1,delta)
	var slip:=clampf(obs.sfs.tas/85.0,0,1) if obs.has("sfs") else 0.0
	continuous("cabin_fan_loop",0.48*s.pump.value+0.32*slip,0.90+0.16*s.pump.value+0.38*slip,delta)
	if obs.has("sfs"):
		thrust=clampf(0.55*thrust+0.45*(s.lift.value/180000.0+absf(obs.sfs.fwd_n)/60000.0),0,1)
	continuous("generator_loop",0.42+gen*0.26 if i.gen=="ONLINE" else 0.0,0.93+gen*0.17,delta)
	continuous("propulsion_loop",0.86*pow(thrust,0.6),0.85+0.33*thrust,delta)
	measure()

func measure() -> void:
	var count := 0
	for output in players.values():
		if output.playing:
			count += 1
	for n in range(1,shots.size()):
		if shots[n].playing:
			count += 1
	high_water = maxi(high_water,count)
	mix_peak = maxf(mix_peak,maxf(AudioServer.get_bus_peak_volume_left_db(0,0),AudioServer.get_bus_peak_volume_right_db(0,0)))

func beam_transport(paused: bool, speed: float, outside: bool) -> void:
	for key in players:
		if key.begins_with("beam_"):
			var voice: AudioStreamPlayer = players[key]
			voice.stream_paused = paused
			voice.pitch_scale = speed
			voice.volume_db = -2.8 if outside else (-4.2 if key in ["beam_pulse","beam_charge"] else -8.2)

func stop_beam() -> void:
	for key in players:
		if key.begins_with("beam_"):
			silence(key)
			players[key].stream_paused = false
			players[key].pitch_scale = 1.0
