extends RefCounted

# These values are used only by the explicitly selected preview scene.
static func sample(seed: Dictionary, scenario: String) -> Dictionary:
	var frame := seed.duplicate(true)
	# Preview values replace the live flight samples, including the velocity.
	frame.sensors.erase("velocity_world")
	frame.sensors.erase("position_world")
	frame.sensors.erase("spare_w")
	frame.sensors.erase("free_energy")
	frame.erase("landing")
	frame.observation_id = "preview-"+scenario
	frame.sim_time_s = 0.0
	frame.switches.merge({"battery":true,"bus":true,"arm":true,"cooling":"AUTO"},true)
	frame.indications.merge({"live":true,"mode":"MANUAL ASSIST","gen":"ONLINE","limit":"NORMAL",
		"gear":"DOWN" if scenario=="landing" else "UP","contact":false,"ground":false,"support":0},true)
	var values := {"battery_soc":0.86,"generator":167600.0,"generator_rating":255000.0,"load":164100.0,
		"charge":3500.0,"startup":1.0,"pump":0.64,"drive":158500.0,"drive_temperature":331.45,
		"lift":12100.0,"requested_lift":12340.0,"gear_extension":1.0 if scenario=="landing" else 0.0,
		"altitude_agl":13.35 if scenario=="landing" else 20.35,"climb":-1.2 if scenario=="landing" else 0.1,
		"speed":8.3 if scenario=="landing" else 15.6,"forward":8.3 if scenario=="landing" else 15.6,
		"lateral":0.3,"heading":0.0,"pitch":0.0,"roll":0.0,"east":0.0,"north":80.0 if scenario=="landing" else 34.0}
	if scenario in ["ground","off","loft"]:
		frame.indications.merge({"mode":"GROUND","gear":"DOWN","ground":true,"contact":true,"support":3},true)
		frame.switches.arm = false
		frame.indications.limit = "OFF"
		values.merge({"gear_extension":1.0,"north":0.0,"altitude_agl":0.0,"speed":0.0,"forward":0.0,"climb":0.0,"lateral":0.0,"lift":0.0,"requested_lift":0.0,"drive":0.0,"generator":7670.0,"load":4170.0},true)
	if scenario=="bank":
		values.merge({"pitch":5.0,"roll":23.0},true)
	if scenario in ["jam","ack","systems"]:
		frame.indications.merge({"gear":"JAM","alert":2,"audible":0 if scenario=="ack" else 2},true)
		frame.alarms = ["GEAR JAM"]
		values.gear_extension = 0.42
	if scenario == "facility":
		values.merge({"north":133.0,"east":13.0,"altitude_agl":8.25,"heading":336.0,
			"pitch":-8.0,"speed":3.1,"forward":3.1,"climb":-0.6,"gear_extension":1.0},true)
		frame.indications.gear = "DOWN"
	if scenario == "fault":
		values.drive_temperature = 372.45
		values.pump = 0.08
		values.lift = 8920.0
		values.drive = 113600.0
		values.erase("altitude_agl")
		frame.indications.merge({"alert":2,"audible":2,"limit":"THERMAL"},true)
		frame.alarms = ["LOW FLOW","DERATE","ALT FAIL"]
	frame.switches.gear_down = frame.indications.gear in ["DOWN","JAM"]
	for key in values:
		frame.sensors[key].merge({"value":values[key],"valid":true,"sample_time_s":0.0},true)
	return frame
