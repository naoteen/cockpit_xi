extends Node

const CUES := ["switch","denied","start","idle","jet","servo","contact","caution","warning"]
var players := {}
var last_gen := "--"
var touching := true
var prior_level := 0
var drill_players := {}
var drill_phase := "OFF"
var drill_repeat := 0.0
var timer := 0.0
var machine := 0.68
var alerts := 0.68

func _ready() -> void:
	for cue in CUES:
		var player := AudioStreamPlayer.new()
		var wav: AudioStreamWAV = load("res://assets/%s.wav" % cue)
		if cue in ["idle","jet","servo"]:
			wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
			wav.loop_end = int(wav.get_length()*wav.mix_rate)
		player.stream = wav
		players[cue] = player
		add_child(player)
	for cue in ["LOCK","LAUNCH","SHOT"]:
		var player := AudioStreamPlayer.new()
		player.stream = drill_cue(cue)
		if cue=="SHOT":
			player.max_polyphony = 4
		drill_players[cue] = player
		add_child(player)

func drill_cue(cue: String) -> AudioStreamWAV:
	var sound := AudioStreamWAV.new()
	sound.format = AudioStreamWAV.FORMAT_16_BITS
	sound.mix_rate = 24000
	var duration := 0.96 if cue=="LAUNCH" else (0.20 if cue=="LOCK" else 0.085)
	var pcm := PackedByteArray()
	pcm.resize(roundi(sound.mix_rate*duration)*2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 517
	var phase := 0.0
	for sample in pcm.size()/2:
		var t := float(sample)/sound.mix_rate
		var amplitude := minf(minf(1,t*160.0),(duration-t)*43.0)
		var signal_value := sin(TAU*t*530.0)*0.47
		if cue=="LAUNCH":
			var alarm_pitch := 930.0+520.0*(0.5+0.5*sin(TAU*t*3.7))
			phase += TAU*alarm_pitch/sound.mix_rate
			var accents := 0.56+0.44*sin(TAU*t*9.0)**2
			signal_value = (0.76*sin(phase)+0.18*sin(2.0*phase)+0.09*sin(3.0*phase))*accents
		elif cue=="SHOT":
			var noise := rng.randf_range(-1,1)
			var attack := exp(-t*55.0)
			var thump := sin(TAU*(145.0*t+610.0*t*t))*exp(-t*40.0)
			signal_value = 0.69*noise*attack+0.53*thump
		pcm.encode_s16(sample*2,roundi(clampf(signal_value*amplitude,-1.0,1.0)*28000.0))
	sound.data = pcm
	return sound

func play_drill(cue: String) -> void:
	var output: AudioStreamPlayer = drill_players[cue]
	var gain := machine*0.59 if cue=="SHOT" else alerts*(0.90 if cue=="LAUNCH" else 0.50)
	output.volume_db = linear_to_db(maxf(0.0001,gain))
	output.play()

func set_drill_phase(phase: String) -> void:
	drill_phase = phase
	drill_players.LOCK.stop()
	drill_players.LAUNCH.stop()
	drill_repeat = 1.06 if phase=="LAUNCH" else 0.62
	if phase in ["LOCK","LAUNCH"]:
		play_drill(phase)

func update_drill(delta: float) -> void:
	if drill_phase in ["LOCK","LAUNCH"]:
		drill_repeat -= delta
		if drill_repeat<=0.0:
			play_drill(drill_phase)
			drill_repeat = 1.06 if drill_phase=="LAUNCH" else 0.62

func play(cue: String, volume := 0.5) -> void:
	var scale := alerts if cue in ["caution","warning"] else machine
	players[cue].volume_db = linear_to_db(maxf(0.0001,volume*scale))
	players[cue].play()

func motor(cue: String, on: bool, amplitude: float, pitch: float) -> void:
	var player: AudioStreamPlayer = players[cue]
	if not on:
		player.stop()
		return
	player.pitch_scale = pitch
	player.volume_db = linear_to_db(maxf(0.0001,amplitude*machine))
	if not player.playing:
		player.play()

func update(obs: Dictionary, delta: float) -> void:
	var i: Dictionary = obs.indications
	if i.gen == "STARTING" and last_gen != i.gen:
		play("start")
	elif i.gen != "STARTING" and players.start.playing:
		players.start.stop()
	last_gen = i.gen
	var power: float = obs.sensors.drive.value / 255000.0 if i.live else 0.0
	var load_ratio: float = obs.sensors.load.value / 255000.0 if i.live else 0.0
	motor("idle", i.gen=="ONLINE", 0.19+load_ratio*0.08, 0.93+load_ratio*0.3)
	motor("jet", power>0.001, 0.55*power, 0.74+power*0.82)
	motor("servo", i.gear in ["RET","EXT"],0.35,1.0 if i.gear=="EXT" else 0.8)
	if not touching and i.contact and obs.sim_time_s > 0.75:
		play("contact",0.7)
	touching = i.contact or not i.live
	timer -= delta
	if i.audible != prior_level:
		timer = 0
		players.warning.stop()
		players.caution.stop()
	if i.audible and timer <= 0:
		play("warning" if i.audible == 2 else "caution",0.42)
		timer = 1.2 if i.audible == 2 else 3.0
	prior_level = i.audible
