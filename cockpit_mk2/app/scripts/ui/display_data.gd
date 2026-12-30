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

static func valid(obs: Dictionary, key: String, clock: float) -> bool:
	var sensor: Dictionary = obs.get("sensors",{}).get(key,{})
	return sensor.get("valid",false) and clock-float(sensor.sample_time_s) <= MAX_AGE
