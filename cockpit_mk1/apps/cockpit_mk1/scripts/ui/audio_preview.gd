extends ColorRect

const Sound = preload("res://scripts/ui/sound.gd")
const Events = preload("res://scripts/ui/annunciator.gd")
const V = preload("res://scripts/ui/visual_profile.gd")
var audio := Sound.new()
var events := Events.new()
var power := false
var prop := 0.0
var flow := 0.0
var elapsed := 0.0
var stage := -1
var mode := "IDLE"
var phase := "OFF"
var acks := []
var obs := {"indications":{"live":false,"gen":"OFF","gear":"UP","contact":false},
	"switches":{"bus":false},"sensors":{"drive":{"value":0.0},"pump":{"value":0.0},"generator":{"value":0.0}},
	"alarms":[],"sim_time_s":0.0}
var readout := Label.new()
var notice := Label.new()
var last := "READY"
var last_id := 0

func add_button(parent: Control,title: String,action: Callable) -> void:
	var b := Button.new()
	b.text = title
	b.custom_minimum_size = Vector2(140,34)
	b.pressed.connect(action)
	parent.add_child(b)

func _ready() -> void:
	add_child(audio)
	events.issued.connect(receive)
	var box := VBoxContainer.new()
	box.position = Vector2(44,32)
	box.custom_minimum_size.x = 1192
	box.add_theme_constant_override("separation",8)
	add_child(box)
	var heading := Label.new()
	heading.text = "TERN     /     AUDIO MONITOR                                   48 kHz    ·    PREVIEW"
	heading.add_theme_font_size_override("font_size",28)
	heading.modulate = V.ACTIVE
	box.add_child(heading)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation",8)
	box.add_child(grid)
	for key in audio.profile.cues:
		var title: String = audio.profile.cues[key].bus.to_upper()+"   /   "+key
		add_button(grid,title,solo.bind(key))
		grid.get_child(-1).custom_minimum_size.x = 291
	var controls := HBoxContainer.new()
	box.add_child(controls)
	add_button(controls,"POWER",toggle)
	for k in [0,50,100]:
		add_button(controls,"PROP    %d%%" % k,set_mix.bind(true,k))
	for k in [0,50,100]:
		add_button(controls,"FAN    %d%%" % k,set_mix.bind(false,k))
	var actions := HBoxContainer.new()
	box.add_child(actions)
	for label in ["SEQUENCE","SUSTAIN","COMPETE","BURST","ACK","STOP"]:
		add_button(actions,label,action.bind(label))
	box.add_child(readout)
	readout.add_theme_font_size_override("font_size",20)
	box.add_child(notice)
	notice.add_theme_font_size_override("font_size",22)
	var help := Label.new()
	help.text = "BURST で機銃の連射。単音は上の一覧から選択。POWER で給電切替、PROP と FAN で混合。STOP で停止。\nSEQUENCE  通知 → 認識 → 機器警報 → 緊急 → ACK → 復帰     SUSTAIN  継続     COMPETE  競合\nACK は機器警報のみ消音。緊急通知はシナリオ終了まで継続。"
	help.modulate = V.DIAGRAM
	box.add_child(help)

func receive(item: Dictionary) -> void:
	last = item.label
	last_id = item.id
	audio.present(item)

func clear() -> void:
	audio.stop_all()
	events = Events.new()
	events.issued.connect(receive)
	phase = "OFF"
	obs.alarms = []
	acks = []
	stage = -1
	mode = "IDLE"
	last = "READY"
	last_id = 0
	elapsed = 0
	prop = 0
	flow = 0
	power = false
	audio.mix_peak = -200
	audio.high_water = 0

func solo(key: String) -> void:
	clear()
	mode = "SOLO"
	last = key
	audio.play_once(key)

func toggle() -> void:
	if mode!="MIX":
		clear()
	mode = "MIX"
	power = not power

func set_mix(drive: bool,percent: int) -> void:
	if mode!="MIX":
		clear()
	mode = "MIX"
	power = true
	if drive:
		prop = percent/100.0
	else:
		flow = percent/100.0

func action(label: String) -> void:
	if label=="ACK":
		acks = obs.alarms.duplicate()
		return
	clear()
	if label=="BURST":
		mode = "BURST"
		return
	if label=="STOP":
		return
	mode = label
	power = true
	prop = 1.0
	flow = 1.0
	if mode in ["SUSTAIN","COMPETE"]:
		obs.alarms = ["GEAR JAM","LOW FLOW"]
		if mode=="COMPETE":
			phase = "LAUNCH"

func _process(delta: float) -> void:
	elapsed += delta
	if mode=="BURST":
		var pulse := int(elapsed*15)
		if pulse!=stage and pulse<15:
			stage = pulse
			last = "SHOT   %02d / 15" % (pulse+1)
			audio.play_once("shot")
		audio.measure()
		if elapsed>=1.25:
			mode = "IDLE"
		update_readout()
		return
	if mode not in ["IDLE","SOLO"]:
		obs.sim_time_s = elapsed
		obs.indications.live = power
		obs.indications.gen = "ONLINE" if power else "OFF"
		obs.switches.bus = power
		obs.sensors.generator.value = prop*audio.rated_power
		obs.sensors.drive.value = prop*audio.rated_power
		obs.sensors.pump.value = flow
		if mode=="SEQUENCE":
			var step := mini(6,int(elapsed/2.5))
			if step!=stage:
				stage = step
				match stage:
					2: obs.alarms = ["GEAR JAM"]
					3: phase = "LAUNCH"
					4: phase = "OFF"
					5: acks = obs.alarms.duplicate()
					6:
						obs.alarms = []
						last = "RESTORED"
		events.observe(obs,acks,phase)
		if stage==0 and last_id==0:
			events.commit("info_popup","PAD B",2)
		if stage==1 and last=="PAD B":
			events.commit("contact_acquired","CONTACT",2)
		audio.update(obs,delta)
	else:
		audio.measure()
	update_readout()

func update_readout() -> void:
	readout.text = "%s    /    %.1f s     POWER %s     PROP %d%%     FAN %d%%     VOICES MAX %d     MASTER PEAK %s" % [mode,elapsed,"ON" if power else "OFF",roundi(prop*100),roundi(flow*100),audio.high_water,("%.1f dB" % audio.mix_peak) if audio.mix_peak>-100 else "—"]
	notice.text = "%03d    %s" % [last_id,events.title if events.title!="" else last]
	notice.modulate = V.WARNING if events.level>=2 else V.ACTIVE
