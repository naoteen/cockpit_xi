extends RefCounted

const MAX_BYTES := 8 * 1024 * 1024
var file: FileAccess
var session: String
var directory := "user://"
var previous_machine := -1
var previous_mode := ""
var last_alerts := []
var history: Array[float] = []
var started: int
var last_report: int
var sample_idx := 0

func open(cfg: Dictionary, dir: String) -> void:
	directory = dir
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	session = "%d-%d" % [int(Time.get_unix_time_from_system()),Time.get_ticks_msec()]
	var names: Array[String] = []
	for name in DirAccess.get_files_at(dir):
		if name.begins_with("sortie-") and name.ends_with(".jsonl") and name.get_slice("-",1).is_valid_int() and name.get_basename().get_slice("-",2).is_valid_int() and name.count("-") == 2:
			names.append(name)
	names.sort()
	while names.size() >= 6:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(dir.path_join(names.pop_front())))
	file = FileAccess.open(dir.path_join("sortie-"+session+".jsonl"),FileAccess.WRITE)
	started = Time.get_ticks_msec()
	last_report = started
	write("configuration",cfg,0)

func write(kind: String, data, time_s: float) -> void:
	if file == null or file.get_position() >= MAX_BYTES:
		return
	file.store_line(JSON.stringify({"session":session,"utc":Time.get_datetime_string_from_system(true),
		"event":kind,"data":data,"sim_time_s":time_s}))

func frame(obs: Dictionary, delta: float) -> void:
	if file == null:
		return
	var now := Time.get_ticks_msec()
	history.append(1000.0*delta)
	if obs.has("mk2") or obs.has("sfs"):
		var signature: String=obs.indications.mode
		if obs.has("mk2"): signature+="/"+obs.mk2.motion+"/"+obs.mk2.support.get("phase","")
		else: signature+="/"+obs.sfs.cargo
		if previous_mode!=signature:
			write("motion",signature,obs.sim_time_s)
			previous_mode=signature
		for label in obs.part_events:
			var serial: int=obs.part_events[label]
			if serial>previous_machine:
				write("part",{"label":label,"id":serial},obs.sim_time_s)
		for serial in obs.part_events.values():
			previous_machine=maxi(serial,previous_machine)
	if obs.alarms != last_alerts:
		write("alarm",obs.alarms,obs.sim_time_s)
		last_alerts = obs.alarms.duplicate()
	if int(obs.sim_time_s*2) > sample_idx:
		sample_idx = int(obs.sim_time_s*2)
		write("panel",obs,obs.sim_time_s)
	if now-last_report > 5000:
		history.sort()
		var n := history.size()-1
		write("frame_ms",{"p50":history[int(n*0.50)],"p95":history[int(n*0.95)],
			"p99":history[int(n*0.99)],"wall_s":(now-started)/1000.0},obs.sim_time_s)
		last_report = now
		history.clear()
		file.flush()
