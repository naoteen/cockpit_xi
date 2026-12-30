extends RefCounted

# Definitions use SI units and body-local frames. State is private to each assembly.
var spec := {}
var definitions := {}
var states := {}
var events := []
var serial := 0

static func vec(a: Array) -> Vector3:
	return Vector3(a[0],a[1],a[2])

func load_frame(path := "res://config/airframes/tern_mk2.json") -> void:
	spec = JSON.parse_string(FileAccess.get_file_as_string(path))
	for row in spec.parts:
		add_part(row.id,row.parent,vec(row.pos),row.kg,vec(row.size),row.kind,vec(row.com),row.get("joint",[]))
	definitions.make_read_only()

func add_part(id: String, parent: String, offset: Vector3, kg: float, dims: Vector3, kind := "section", centroid := Vector3.ZERO, joint := [], axes := Basis.IDENTITY) -> void:
	assert(not definitions.has(id) and (parent=="" or definitions.has(parent)))
	var mount := Transform3D(axes,offset)
	var pose: Transform3D = mount if parent=="" else definitions[parent].pose*mount
	var sq := dims*dims
	var diag := (Vector3.ONE*(sq.x+sq.y+sq.z)-sq)*kg/12
	var limits: Array = joint.duplicate()
	limits.make_read_only()
	var def := {"part_id":id,"parent_id":parent,"kind":kind,"mount":mount,"pose":pose,
		"mass_kg":kg,"com":centroid,"diag":diag,"mesh":id,"box":dims,"support":kind=="sole",
		"port":"AUX" if kind=="sensor" or id=="SENSOR_BODY" else "MAIN",
		"axis":Vector3.BACK if kind=="brake" else Vector3.RIGHT,"joint":limits,
		"capacity":maxf(1000,kg*150),"coupling":maxf(5,kg*2),"max_k":410.0}
	def.make_read_only()
	definitions[id]=def
	states[id]={"attached":true,"enabled":true,"powered":true,"integrity":1.0,"kelvin":295.0,
		"condition":"OK","cause":"","event_id":0,"angle":0.0,"rate":0.0,"thermal":1.0}

func factor(id: String) -> float:
	var s: Dictionary = states[id]
	if not s.attached or not s.enabled or not s.powered:
		return 0
	return s.integrity*s.thermal

func failure(id: String, cause: String, change: String, time: float, event_id := 0) -> void:
	var s: Dictionary = states[id]
	if not s.attached or s.condition==change or (s.condition in ["JAMMED","FAILED"] and change!="DETACHED"):
		return
	assert(change in ["OK","UNPOWERED","DEGRADED","JAMMED","FAILED","DETACHED"])
	serial=maxi(serial+1,event_id)
	s.condition=change
	s.cause=cause
	s.event_id=serial
	s.attached=change!="DETACHED"
	s.enabled=change in ["OK","UNPOWERED","DEGRADED"]
	s.powered=change!="UNPOWERED"
	s.integrity=0.5 if change=="DEGRADED" else (0.0 if change=="FAILED" else 1.0)
	events.append({"part":id,"cause":cause,"state":change,"time":time,"event_id":serial})
	if events.size()>128:
		events.pop_front()
	if not s.attached:
		for child in definitions:
			if definitions[child].parent_id==id:
				failure(child,cause,change,time)

func observe(time: float, live: bool) -> Dictionary:
	var result := {}
	for id in states:
		var s: Dictionary = states[id]
		var valid: bool = live and (id=="SENSOR_BODY" or not states.has("SENSOR_BODY") or factor("SENSOR_BODY")>0)
		var row := {"sensor_id":id,"valid":valid,"sample_time_s":time}
		if valid:
			row.merge({"status":s.condition,"event_id":s.event_id,"available":factor(id),"K":s.kelvin,"angle":s.angle})
		result[id]=row
	return result

# Only attached parts contribute to the composite mass. First find the
# common COM, then rotate each local tensor and shift it to that COM.
# Keep the full tensor for diagnostics and the diagonal for the solver.
func properties() -> Dictionary:
	var mass := 0.0
	var com := Vector3.ZERO
	for id in states:
		if states[id].attached:
			var d: Dictionary = definitions[id]
			mass+=d.mass_kg
			com+=(d.pose*d.com)*d.mass_kg
	assert(mass>0)
	com/=mass
	var tensor := Basis(Vector3.ZERO,Vector3.ZERO,Vector3.ZERO)
	for id in states:
		if not states[id].attached:
			continue
		var d: Dictionary = definitions[id]
		var r: Vector3 = d.pose*d.com-com
		var rot: Basis = d.pose.basis
		var own := rot*Basis.from_scale(d.diag)*rot.transposed()
		for n in 3:
			tensor[n]+=own[n]+(Basis.IDENTITY[n]*r.length_squared()-r*r[n])*d.mass_kg
	var diag := Vector3(tensor.x.x,tensor.y.y,tensor.z.z)
	var cross := Vector3(tensor.x.y,tensor.x.z,tensor.y.z)
	return {"mass":mass,"com":com,"tensor":tensor,"diag":diag,"off_diag":cross,
		"error_ratio":sqrt(2*cross.length_squared()/(diag.length_squared()+2*cross.length_squared()))}

func init_piece(body: RigidBody3D, id: String, frame: Transform3D, old_com: Vector3, v: Vector3, omega: Vector3) -> void:
	var d: Dictionary = definitions[id]
	body.mass=d.mass_kg
	body.inertia=d.diag
	body.center_of_mass_mode=RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	body.center_of_mass=d.com
	body.global_transform=frame*d.pose
	body.linear_velocity=v+omega.cross(frame.basis*(d.pose*d.com-old_com))
	body.angular_velocity=omega

func inject(fixture: String, time: float) -> void:
	var faults := {"pump":["COOL_PUMP","FAILED"],"supply":["GEN","DEGRADED"],
		"sensor":["SENSOR_HEAD","FAILED"],"gear":["KNEE_L","JAMMED"],
		"right":["KNEE_R","JAMMED"],"thrust":["THR_L","FAILED"],
		"detach":["ARM_R","DETACHED"],"blind":["SENSOR_BODY","FAILED"]}
	if faults.has(fixture):
		var row: Array=faults[fixture]
		failure(row[0],"fixture",row[1],time)

func publish(frame: Dictionary) -> void:
	frame.parts=observe(frame.sim_time_s,frame.indications.live)
	frame.part_events={}
	for id in frame.parts:
		var p: Dictionary=frame.parts[id]
		if p.valid and p.status!="OK":
			var label: String=id+" "+p.status
			if label not in frame.alarms:
				frame.alarms.append(label)
			frame.part_events[label]=p.event_id
