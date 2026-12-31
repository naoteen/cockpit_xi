extends "res://scripts/systems/recorder.gd"

# Each run gets an independent directory. Keep the outcome outside the sample budget.
var context := {}
var serial := 0
var last := {}
var part_id := 0
var limited := false
var journal := []
var landings := []
var level_s := -1.0
var flare_s := -1.0
var previous_v := Vector3.ZERO
var airborne := false
var inputs := {}
var frames := []
var physics := []
var last_us := 0
var battery := []
var peak_k := 0.0
var peak_speed := 0.0
var peak_agl := 0.0
var result := {}
var error := ""
var detail := false
var tick := 0
var max_size := MAX_BYTES
var frame_target := 60.0
var gpu_ms := []
var cpu_ms := []
var video_peak := 0.0

func begin(world, options: Dictionary) -> void:
	var spec: Dictionary = options.spec
	detail = options.detail
	if detail: max_size = 64*1024*1024
	session = "%d-%d-%d" % [int(Time.get_unix_time_from_system()),OS.get_process_id(),Time.get_ticks_usec()]
	directory = "user://trials/"+session
	var body = world.ship
	var xr: bool = world.get_viewport().use_xr
	frame_target = Engine.max_fps
	if xr:
		var rate: float = XRServer.primary_interface.get_display_refresh_rate()
		if rate > 0: frame_target = rate
	var experimental: bool = not world.sfs and body.drive.bank!=null
	var profile := "experimental" if experimental else "baseline"
	var revision: String = body.drive.bank.REVISION if experimental else "7bf9141"
	var features: Dictionary = options.get("features",{}).duplicate() if experimental else {}
	if experimental and body.rig:
		var ids := features.keys()
		ids.sort()
		revision = body.rig.REVISION+"-"+"+".join(ids)
	if experimental and body.drive.bank.cone:
		revision=body.drive.bank.cone.label()+"-"+("roof" if features.has("surface") else "terrain")+("-ankle" if features.has("ankle") else "")
	if world.sfs and body.adaptive_descent: revision = "M2.5"
	if spec.id=="TRIAL-04": revision+="-echo"
	context = {"session_id":session,"mission_id":spec.id,"mission_version":spec.version,
		"machine_id":spec.machine+"-01","machine_profile":spec.machine,"control_authority":"pilot",
		"configuration_id":spec.scene+"-"+revision+"-"+("hot" if options.hot else "cold"),
		"compared_to":options.get("previous_session",""),"build_id":"M5.5","physics_rate":Engine.physics_ticks_per_second,"engine":Engine.get_version_info().string,
		"active_features":{"detail":detail,"hot":options.hot,"xr":xr,"map":"coast","profile":profile,"fixed_nozzles":experimental and not features.get("vector",false) and not features.get("legs",false),"mechanisms":features,"adaptive_descent":world.sfs and body.adaptive_descent}}
	# Use the original JSONL writer and folder setup, with no cross-session pruning.
	open(body.cfg,directory)
	session = context.session_id
	if not file: error = "ログを作成できません"
	if experimental: write("nozzle_rest" if features.get("vector",false) or features.get("legs",false) else "fixed_nozzles",body.drive.bank.ports,0)
	var settings: Dictionary = world.menu.values.duplicate()
	if not world.sfs: settings.gain = options.get("gain",settings.gain)
	body.panel.identity=context.machine_id
	context.active_features.gain = settings.gain
	write("start",{"settings":settings,"route":spec,"initial_j":body.plant.energy},0)
	battery.append(body.plant.energy)
	if DisplayServer.get_name()!="headless":
		RenderingServer.viewport_set_measure_render_time(world.get_viewport().get_viewport_rid(),true)

# The base writer stringifies vectors. Emit numeric arrays here for analysis.
static func numeric(value):
	match typeof(value):
		TYPE_VECTOR3: return [value.x,value.y,value.z]
		TYPE_QUATERNION,TYPE_VECTOR4: return [value.x,value.y,value.z,value.w]
		TYPE_VECTOR2: return [value.x,value.y]
		TYPE_PACKED_FLOAT32_ARRAY: return Array(value)
		TYPE_ARRAY: return value.map(numeric)
		TYPE_DICTIONARY:
			var out := {}
			for key in value: out[key] = numeric(value[key])
			return out
	return value

func write(kind: String, data, time_s: float) -> void:
	if not file or limited: return
	if file.get_position()>=max_size:
		limited = true
		file.store_line(JSON.stringify({"event":"LOG_LIMIT","session_id":context.session_id,"sim_tick":tick,"sim_time_s":time_s}))
		return
	serial += 1
	file.store_line(JSON.stringify({"session_id":context.session_id,"machine_id":context.machine_id,"seq":serial,
		"sim_tick":roundi(time_s*context.physics_rate),"sim_time_s":time_s,"event":kind,"data":numeric(data)}))
	if serial%120==0: file.flush()

func event(kind: String, value, body) -> void:
	var entry := {"s":body.sim_time,"tick":body.tick,"kind":kind,"value":value}
	entry.value = numeric(value)
	journal.append(entry)
	write(kind,value,body.sim_time)

# State edges always use the physics clock, even when telemetry runs at 2 Hz.
func sample(body, sfs: bool, goal: Dictionary) -> void:
	tick = body.tick
	var plant = body.plant
	var mode: String = body.mode()
	var flags := {"motion":mode,"contact":body.contact,"ground":body.ground,"level":body.leveling,
		"limit":plant.starved,"thermal":plant.thermal,"alarms":str(plant.alarms),
		"power":[plant.battery,plant.generator,plant.bus,plant.cooling,plant.arm],
		"assist":body.assist,"brake":body.airbrake}
	if sfs:
		flags.merge({"speed_mode":body.speed_mode,"hover":body.hover})
	else:
		track_landing(body)
		if body.leveling and not last.get("level",false):
			var v := Vector2(body.linear_velocity.x,body.linear_velocity.z).length()
			var stop: float = v*body.cfg.thrust_tau_s+v*v*body.mass/(2*body.cfg.recovery_n)
			if body.rig and body.rig.stage>=6:
				var estimate:=preload("res://scripts/ui/display_data.gd").landing(body.panel.current,body.sim_time)
				event("level_advisory",body.panel.current.get("landing",{}),body)
				stop=estimate.get("distance_m",0.0)
			var delta: Vector2 = goal.at-Vector2(body.position.x,-body.position.z)
			var along := delta.dot(Vector2(body.linear_velocity.x,-body.linear_velocity.z).normalized())
			event("level_entry",{"horizontal_mps":v,"nominal_braking_m":stop,"position":numeric(body.position),
				"goal":goal.name,"margin_to_center_m":along-stop if v>0.1 and stop>0 and not goal.get("observe",false) else null},body)
		if body.firing and not last.get("flare",false):
			event("flare_reference",body.rig.telemetry() if body.rig else {"surface":"TERRAIN","flare_agl_m":body.height()},body)
		if body.rig and body.rig.stage>=6: flags["legs"]=body.rig.foot_phase
		if body.rig and body.rig.enabled.has("waist"): flags["upper_control"] = body.rig.waist_mode
		if body.drive.bank: flags["restrictions"] = body.drive.bank.limits.duplicate()
		flags.merge({"flare":body.firing,"jump":body.launching,"flare_armed":body.flare})
	for key in flags:
		if last.get(key)!=flags[key]: event(key,flags[key],body)
	last = flags
	for change in body.machine.events:
		if change.event_id>part_id:
			event("part",change,body)
			part_id = change.event_id
	peak_agl = maxf(peak_agl,body.height())
	peak_speed = maxf(peak_speed,body.linear_velocity.length())
	peak_k = maxf(peak_k,plant.temperature)
	var pilot = body.pilot
	for key in ["move","turn","throttle_axis"]:
		var used: bool = absf(pilot[key])>0.01 if key=="throttle_axis" else pilot[key].length()>0.01
		if used: inputs[key] = inputs.get(key,0)+1
	if tick%Engine.physics_ticks_per_second==0: battery.append(plant.energy)
	if limited or (not detail and tick>1 and tick%maxi(1,Engine.physics_ticks_per_second/2)!=0): return
	var drive = body.drive
	var state := {"input":[pilot.move,pilot.turn,pilot.throttle_axis],"controller_mode":flags,
		"position":body.position,"quaternion":body.quaternion,"velocity":body.linear_velocity,
		"angular_velocity":body.angular_velocity,"support":[body.foot_count,body.ground,body.hull_contact],
		"requested":{"lift_n":drive.requested_lift,"power_w":plant.requested},
		"delivered":{"force_body_n":drive.last.get("force"),"torque_body_nm":drive.last.get("torque"),
			"power_w":plant.delivered,"load_w":plant.load_w},
		"battery_j":plant.energy,"peak_k":plant.temperature,"agl":body.height(),"gear":body.leg}
	if sfs:
		state.requested.vs_target_mps = body.vs_target if body.hover else null
		state.requested.merge({"thrust_n":body.thrust_request,"torque_nm":body.turn_request,"speed":body.speed_set})
	else:
		if body.rig: state.mechanisms = body.rig.telemetry()
		if context.mission_id=="TRIAL-03":
			state.sensor_forward = -(body.global_transform*body.poses.SENSOR_HEAD).basis.z
		state.requested_wrench = drive.requested_wrench
		state.delivered_wrench = drive.delivered_wrench
		if drive.bank:
			if drive.bank.cone: state.cone=drive.bank.cone.telemetry
			state.nozzle_request_n = drive.bank.request
			state.nozzle_actual_n = drive.bank.actual
			if body.rig and body.rig.stage>=2:
				state.nozzle_axes = drive.bank.ports.map(func(port): return port.direction)
				state.nozzle_arms_m = drive.bank.ports.map(func(port): return port.arm_m)
		state.requested.total_n = drive.last.get("request_n")
		state.stroke_m = body.legs.stroke
		state.foot_load_n = body.legs.load_n
	if detail:
		var observation: Dictionary=body.panel.current
		state.observation={"sequence":observation.sequence,"sample_time_s":observation.sim_time_s,
			"valid":observation.indications.live,"agl_valid":observation.sensors.altitude_agl.valid}
		if observation.has("encounter"):
			state.observation.encounter=observation.encounter
			state.delivered.isolation_w=plant.delivered.get("isolation",0.0)
			state.requested.isolation_w=plant.requested.get("isolation",0.0)
			state.delivered.brake_fraction=drive.opening
			state.delivered.brake_panels=drive.brake_angles.duplicate()
			state.delivered.brake_authority=body.machine.factor("AIRBRAKE_L")
		if observation.has("landing"): state.observation.landing=observation.landing
		if observation.sensors.has("spare_w"): state.observation.spare_w=observation.sensors.spare_w.value
		var temperatures := {}
		for id in body.cfg.heat_nodes: temperatures[id] = body.machine.states[id].kelvin
		state.temperatures_k = temperatures
	write("sample",state,body.sim_time)

# Count a new approach only after genuine departure, not a contact bounce.
func track_landing(body) -> void:
	if not body.contact and body.height()>1: airborne = true
	if body.leveling and not last.get("level",false): level_s = body.sim_time
	if not body.leveling: level_s = -1
	if body.firing and not last.get("flare",false): flare_s = body.sim_time
	if airborne and body.contact:
		airborne = false
		landings.append({"contact_s":body.sim_time,"level_lead_s":body.sim_time-level_s if level_s>=0 else null,
			"flare_lead_s":body.sim_time-flare_s if flare_s>=0 else null,
			"horizontal_mps":Vector2(previous_v.x,previous_v.z).length(),"sink_mps":-previous_v.y,
			"tilt_deg":rad_to_deg(body.global_basis.y.angle_to(Vector3.UP)),"feet":body.foot_count,"stand_s":null})
		level_s = -1
		flare_s = -1
	if body.mode()=="STAND" and not landings.is_empty() and landings.back().stand_s==null:
		landings.back().stand_s = body.sim_time-landings.back().contact_s
	previous_v = body.linear_velocity

func render(view: Viewport) -> void:
	if DisplayServer.get_name()=="headless": return
	var now := Time.get_ticks_usec()
	if last_us>0:
		frames.append((now-last_us)*0.001)
		physics.append(1000*Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS))
		var rid := view.get_viewport_rid()
		var gpu := RenderingServer.viewport_get_measured_render_time_gpu(rid)
		var cpu := RenderingServer.viewport_get_measured_render_time_cpu(rid)
		if gpu>0: gpu_ms.append(gpu)
		if cpu>0: cpu_ms.append(cpu)
		video_peak = maxf(video_peak,Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED))
	last_us = now

func stats(values: Array) -> Dictionary:
	if values.is_empty(): return {}
	values.sort()
	var n := values.size()-1
	return {"n":n+1,"p50":values[int(n*0.5)],"p95":values[int(n*0.95)],"p99":values[int(n*0.99)]}

func finish(course, body) -> void:
	if not result.is_empty(): return
	tick = body.tick
	event("outcome",[course.outcome,course.reason],body)
	if file:
		file.close()
		file = null
	battery.append(body.plant.energy)
	var late := 0
	for ms in frames:
		if frame_target>0 and ms>1500.0/frame_target: late+=1
	result = context.merged({"outcome":course.outcome,"failure_reason":course.reason,"elapsed_s":body.sim_time,
		"sim_tick":tick,"objectives":course.completed,"next":"" if course.outcome=="SUCCESS" else course.goal().name,
		"release_event":null,"landings":landings,"events":journal,"input_ticks":inputs,"peak_agl":peak_agl,"peak_speed":peak_speed,
		"battery_j":battery,"peak_k":peak_k,"truncated":limited,"user_notes":"",
		"frame_time_summary":{"interval_ms":stats(frames),"physics_ms":stats(physics),"cpu_render_ms":stats(cpu_ms),
			"gpu_render_ms":stats(gpu_ms),"video_bytes":video_peak,"target_hz":frame_target,"late_intervals":late}})
	save_result("")

func save_result(notes: String) -> void:
	result.user_notes = notes
	var summary := FileAccess.open(directory.path_join("result.json"),FileAccess.WRITE)
	if summary:
		summary.store_string(JSON.stringify(result,"  "))
		summary.close()
	else: error = "結果の保存に失敗しました"
