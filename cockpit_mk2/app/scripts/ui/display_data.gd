extends RefCounted

const MAX_AGE := 0.35
const PADS := {0.0: {"label":"PAD A","position":Vector3(0,0.22,0)},
	160.0: {"label":"PAD B","position":Vector3(0,0.22,-160)}}

static func navigation_fix(obs: Dictionary, goal: float, clock: float) -> Dictionary:
	if not PADS.has(goal) or not valid(obs,"east",clock) or not valid(obs,"north",clock):
		return {}
	var pad: Dictionary = PADS[goal]
	return {"position":pad.position,"label":pad.label,
		"distance":Vector2(obs.sensors.east.value,obs.sensors.north.value-goal).length()}

static func landing(obs:Dictionary,clock:float) -> Dictionary:
	var reading:Dictionary=obs.get("landing",{})
	if not fresh(obs,reading,clock): return {}
	for source in ["altitude_agl","velocity_world","position_world","pitch","roll","heading"]:
		if not valid(obs,source,clock): return {}
	return reading.value

static func valid(obs: Dictionary, key: String, clock: float) -> bool:
	var sensor: Dictionary = obs.get("sensors",{}).get(key,{})
	return fresh(obs,sensor,clock)

static func fresh(obs: Dictionary, sensor: Dictionary, clock: float) -> bool:
	if not sensor.get("valid",false) or sensor.get("value")==null: return false
	var age:=clock-float(sensor.sample_time_s)
	return age>=-0.00001 and age<=MAX_AGE and sensor.get("machine_id")==obs.get("machine_id") and sensor.get("sequence")==obs.get("sequence")
