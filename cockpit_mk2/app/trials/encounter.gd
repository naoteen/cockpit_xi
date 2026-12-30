extends RefCounted
# ECHO is a stationary training drone. Its observation is independent of
# the free-look camera and the ground marker used for scoring.
const Course=preload("res://trials/course.gd")
const Data=preload("res://scripts/ui/display_data.gd")
var drone:=MeshInstance3D.new()
var source:Vector3
var phase:="SEARCH"
var last_sample:=-1
var sequence:=0

func begin(session) -> void:
	# The radiator consumes the accumulated transfer. In this scenario
	# process it after the brake panels and knees that supply that heat.
	var cfg:Dictionary=session.world.ship.cfg
	var nodes:Array=cfg.heat_nodes.duplicate()
	nodes.erase("RADIATOR")
	nodes.append("RADIATOR")
	cfg.heat_nodes=nodes
	source=Course.beacon(session.course.goal())
	var mesh:=BoxMesh.new()
	mesh.size=Vector3(4,1,2)
	var material:=StandardMaterial3D.new()
	material.albedo_color=Color("5d788e")
	material.emission_enabled=true
	material.emission=Color("378d91")
	mesh.material=material
	drone.mesh=mesh
	session.world.add_child(drone)
	drone.position=source
	drone.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for side in [-1,1]:
		var pod:=MeshInstance3D.new()
		var shell:=BoxMesh.new()
		shell.size=Vector3(0.8,0.7,2.6)
		shell.material=material
		pod.mesh=shell
		drone.add_child(pod)
		pod.position=Vector3(side*2.4,0,0)
		var lamp:=MeshInstance3D.new()
		var lens:=SphereMesh.new()
		lens.radius=0.25
		lens.height=0.5
		var light:=StandardMaterial3D.new()
		light.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		light.albedo_color=Color("8ffff5")
		lens.material=light
		lamp.mesh=lens
		pod.add_child(lamp)
		lamp.position=Vector3(0,0,1.3)

func emit_event(session,kind:String,details:Dictionary={}) -> void:
	sequence+=1
	var record:=details.duplicate()
	record.merge({"id":sequence,"source":"ECHO","phase":phase})
	session.logbook.event(kind,record,session.world.ship)

# A finite game event. The animated pulse is a visual indicator on the
# test range. The receiver reports the event independently of its rendering.
const WINDOW:=3.0
const GAP:=1.0
const COUNT:=2
var remaining:=COUNT
var timer:=0.0
var pulse:=0
var accepted:=false
var marker:=MeshInstance3D.new()
var last_result:=""
var observed:=false
const LOAD_W:=600000.0
const ENERGY_J:=240000.0
const RESET_S:=0.8
var delivered_j:=0.0
var recovery:=0.0
var pending:=false
var protected:=false
var restore:=""

func start(session) -> void:
	phase="WAIT"
	timer=0.35
	emit_event(session,"echo_observed")
	var mesh:=SphereMesh.new()
	mesh.radius=0.7
	mesh.height=1.4
	var mat:=StandardMaterial3D.new()
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color=Color("ffba67")
	mesh.material=mat
	marker.mesh=mesh
	session.world.add_child(marker)
	marker.hide()

func request(session) -> void:
	var body=session.world.ship
	var obs:Dictionary=body.panel.current
	var reason:=""
	if phase!="PULSE": reason="NO WINDOW"
	elif accepted: reason="ALREADY"
	elif not body.sensor_ok() or not Data.fresh(obs,obs.get("encounter",{}),body.sim_time): reason="NO DATA"
	elif not body.online(): reason="OFFLINE"
	elif recovery>0 or body.machine.factor("AIRBRAKE_L")<=0: reason="UNAVAILABLE"
	elif body.plant.free_energy()<ENERGY_J: reason="LOW BATT"
	elif body.plant.spare_w<LOAD_W: reason="LOW POWER"
	elif timer<ENERGY_J/LOAD_W: reason="LATE"
	emit_event(session,"isolate_request",{"pulse":pulse,"reason":reason})
	if reason!="":
		if reason!="ALREADY": session.world.panel.notice("ISO",reason)
		return
	accepted=true
	emit_event(session,"isolate_accepted",{"pulse":pulse})
	pending=true
	delivered_j=0.0
	body.plant.isolation_w=LOAD_W
	last_result="PENDING"

func service(session,dt:float) -> void:
	var body=session.world.ship
	if recovery>0:
		recovery-=dt
		if recovery<=0:
			body.machine.failure("AIRBRAKE_L","ECHO",restore,body.sim_time)
			emit_event(session,"panel_restored",{"state":restore})
	if not pending: return
	var watts:float=body.plant.delivered.get("isolation",0.0)
	delivered_j+=watts*dt
	if watts<LOAD_W-0.01 or delivered_j>=ENERGY_J-0.01:
		pending=false
		body.plant.isolation_w=0.0
		protected=delivered_j>=ENERGY_J-0.01
		last_result="ISOLATED" if protected else "POWER LOST"
		emit_event(session,"isolation_result",{"pulse":pulse,"result":last_result,"joules":delivered_j})
		if protected:
			restore=body.machine.states.AIRBRAKE_L.condition
			body.machine.failure("AIRBRAKE_L","ECHO","UNPOWERED",body.sim_time)
			recovery=RESET_S

func resolve(session) -> void:
	marker.hide()
	var body=session.world.ship
	if not protected:
		last_result="POWER LOST" if accepted else "MISSED"
		var damage:="DEGRADED" if body.machine.states.AIRBRAKE_L.condition=="OK" else "FAILED"
		body.machine.failure("AIRBRAKE_L","ECHO",damage,body.sim_time)
	pending=false
	body.plant.isolation_w=0.0
	emit_event(session,"pulse_end",{"pulse":pulse,"result":last_result})
	phase="WAIT" if remaining else "DONE"
	timer=GAP
	session.course.awaiting_signal=remaining>0

func step(session,dt:float) -> void:
	var body=session.world.ship
	var obs:Dictionary=body.panel.current
	service(session,dt)
	if phase in ["WAIT","PULSE"]:
		timer-=dt
		if timer<=0.00001:
			if phase=="PULSE": resolve(session)
			else:
				phase="PULSE"
				timer=WINDOW
				remaining-=1
				pulse+=1
				accepted=false
				protected=false
				delivered_j=0.0
				emit_event(session,"pulse_start",{"pulse":pulse,"remaining":remaining})
				marker.show()
		if phase=="PULSE":
			marker.position=source.lerp(Vector3(0,2,-80),1.0-timer/WINDOW)
	if obs.sequence==last_sample: return
	last_sample=obs.sequence
	var valid:bool=body.sensor_ok() and obs.indications.live
	var eye:Vector3=(body.global_transform*body.poses.SENSOR_HEAD).origin
	if valid:
		var ray:=PhysicsRayQueryParameters3D.create(eye,source,body.collision_mask,[body.get_rid()])
		valid=eye.distance_to(source)<250 and body.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()
	if observed!=valid:
		observed=valid
		emit_event(session,"echo_visibility",{"valid":valid})
	var reading:Dictionary={"position":source,"phase":phase,"pulse":pulse,"remaining":remaining,
		"load_w":body.plant.delivered.get("isolation",0.0),"joules":delivered_j,
		"seconds":maxf(0,timer) if phase=="PULSE" else 0.0,"accepted":accepted,"result":last_result}
	obs.encounter=body.panel.reading("ECHO",reading,"m",valid,"world")
	if valid and phase=="PULSE" and not accepted:
		obs.alarms.append("ECHO  /  X ISOLATE")
		obs.indications.alert=maxi(2,obs.indications.alert)

func hint(obs:Dictionary,clock:float) -> String:
	if not Data.fresh(obs,obs.get("encounter",{}),clock): return "ECHO ---"
	var d:Dictionary=obs.encounter.value
	if d.phase=="PULSE":
		return "ECHO %d   %s   %.1f s" % [d.pulse,d.result if d.accepted else "X 隔離",d.seconds]
	return "ECHO   "+d.result

func close(session) -> void:
	session.world.ship.plant.isolation_w=0.0
	if phase=="PULSE": emit_event(session,"pulse_end",{"pulse":pulse,"result":"CANCELLED"})
	phase="CLOSED"
	if is_instance_valid(marker): marker.hide()
	drone.hide()
