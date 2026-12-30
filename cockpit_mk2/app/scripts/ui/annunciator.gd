extends RefCounted

# A presentation-only reducer. Never writes to the plant or its observations.
const Plant = preload("res://scripts/systems/plant.gd")
signal issued(event: Dictionary)
var sequence := 0
var time := 0.0
var active := {}
var rows := []
var selected := {}
var phase := "OFF"
var live := false
var title := ""
var level := 0
var last_gen := "--"
var bus := false
var touching := true
var moving := false
var mechanisms: Dictionary={}

func event(kind: String,label: String,priority := 1) -> Dictionary:
	sequence += 1
	return {"id":sequence,"kind":kind,"label":label,"priority":priority,"sim_time":time}

func commit(kind: String,label: String,priority := 1) -> void:
	if live or priority==0:
		issued.emit(event(kind,label,priority))

func observe(obs: Dictionary,acks: Array,training: String) -> void:
	time = obs.sim_time_s
	var i: Dictionary = obs.indications
	var powered := live
	live = i.live
	var next := {}
	rows = []
	if live:
		for code in obs.alarms:
			var major: bool = code in Plant.WARNINGS or code=="ECHO  /  X ISOLATE"
			var item: Dictionary = active.get(code,{})
			if item.is_empty():
				item = event("system_warning" if major else "caution",code,3 if major else 2)
				if code=="ECHO  /  X ISOLATE":
					item.machine_id=obs.machine_id
					item.pulse=obs.encounter.value.pulse
				if obs.get("part_events",{}).has(code):
					item.part_event=obs.part_events[code]
				if code=="IMPACT":
					commit("impact",code,0)
			next[code] = item
			rows.append({"label":code,"level":item.priority-1,"ack":code in acks,"id":item.id})
			if item.has("part_event"):
				rows.back().part_event=item.part_event
		# Preserve plant order for ties and prefer unacknowledged entries.
		var ordered := []
		for severity in [2,1]:
			for ack in [false,true]:
				for row in rows:
					if row.level==severity and row.ack==ack:
						ordered.append(row)
		rows = ordered
		if training=="LAUNCH":
			next.LAUNCH = active.LAUNCH if active.has("LAUNCH") else event("urgent_notice","SIM  /  LAUNCH",4)
		if training=="LOCK" and phase!="LOCK":
			commit("contact_acquired","SIM  /  INCOMING LOCK",2)
		if i.gen=="STARTING" and last_gen!="STARTING":
			commit("generator_start","GEN START",0)
		if powered and ((i.gen=="ONLINE" and last_gen!="ONLINE") or (obs.switches.bus and not bus)):
			commit("system_transition","GEN ONLINE" if not obs.switches.bus else "MAIN BUS")
		if powered and i.contact and not touching and time>0.75:
			commit("contact","CONTACT",0)
		if obs.has("sfs"):
			var actual: Dictionary=obs.sfs
			var units:={"fan":actual.drive.left+actual.drive.right>250,"cruise":absf(actual.fwd_n)>250,"spoiler":actual.opening>0.01}
			for id in units:
				if units[id]!=mechanisms.get(id,false):
					commit("system_transition",id.to_upper()+(" ON" if units[id] else " OFF"),0)
			mechanisms=units
		if obs.has("mk2"):
			var current:={"leg":obs.mk2.power.legs>0,"plate":obs.mk2.power.brake>0,
				"jet":obs.mk2.drive.left+obs.mk2.drive.right>250}
			for id in current:
				if current[id]!=mechanisms.get(id,false):
					commit("system_transition" if current[id] else "gear_stop",id.to_upper()+(" ON" if current[id] else " OFF"),0)
			mechanisms=current
		if moving and i.gear not in ["EXT","RET"]:
			commit("gear_stop",i.gear,0)
	phase = training if live else "OFF"
	last_gen = i.gen
	bus = live and obs.switches.bus
	touching = not live or i.contact
	moving = live and i.gear in ["EXT","RET"]
	var top := {}
	for code in next:
		if code!="LAUNCH" and code in acks:
			continue
		var item: Dictionary = next[code]
		if top.is_empty() or item.priority>top.priority or (item.priority==top.priority and code=="ECHO  /  X ISOLATE"):
			top = item
	active = next
	title = ""
	level = 0
	if phase=="LAUNCH":
		title = next.LAUNCH.label
		level = 3
	elif not rows.is_empty():
		var primary: Dictionary = rows[0]
		if (primary.ack and not top.is_empty()) or top.has("pulse"):
			for row in rows:
				if row.id==top.id:
					primary = row
					break
		title = primary.label+("   ACK" if primary.ack else "")
		level = primary.level
	elif phase=="LOCK":
		title = "SIM  /  INCOMING LOCK"
		level = 1
	var remaining := rows.size() if phase=="LAUNCH" else rows.size()-1
	if remaining>0:
		title += "   +%d" % remaining
	if top.get("id",0)!=selected.get("id",0):
		selected = top
		if top.is_empty():
			issued.emit(event("clear","",0))
		else:
			issued.emit(top)
