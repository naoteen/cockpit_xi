extends "res://tests/mk2_suite.gd"

func run() -> void:
	var a := Machine.new()
	var b := Machine.new()
	a.load_frame()
	b.load_frame()
	print("Mk.II ",a.properties())
	a.failure("KNEE_L","fixture","JAMMED",1,1)
	a.failure("KNEE_L","fixture","OK",2,2)
	check(a.factor("KNEE_L")==0 and a.factor("KNEE_R")==1 and b.factor("KNEE_L")==1,"independent, jam persists")
	a.failure("THR_R","test","DEGRADED",2,3)
	a.failure("THR_L","test","UNPOWERED",2,4)
	var obs := a.observe(2,true)
	check(obs.THR_R.event_id==3 and a.factor("THR_R")==0.5 and a.factor("THR_L")==0,"power and derating",obs.THR_R)
	check(not a.observe(2,false).THR_R.valid,"missing telemetry")
	var notices := preload("res://scripts/ui/annunciator.gd").new()
	var messages := []
	notices.issued.connect(func(e): messages.append(e))
	var snap := {"sim_time_s":3.0,"indications":{"live":true,"gen":"OFF","contact":true,"gear":"DOWN"},"alarms":[],"switches":{"bus":false}}
	b.inject("gear",3.0)
	b.publish(snap)
	notices.observe(snap,[],"OFF")
	check(messages.back().part_event==notices.rows[0].part_event and messages.back().part_event==b.events[0].event_id and snap.parts.KNEE_L.status=="JAMMED","MFD / audio / record event")
	notices.observe(snap,snap.alarms,"OFF")
	check(notices.selected.is_empty() and b.factor("KNEE_L")==0,"ACK only silences")
	var before := a.properties()
	a.failure("ARM_R","fixture","DETACHED",3,5)
	check(not a.states.ARM_R.attached and a.properties().mass<before.mass and a.factor("ARM_L")==1,"asymmetric release")
	var pair := Machine.new()
	for side in [-1,1]:
		pair.add_part(str(side),"",Vector3(side,0,0),2,Vector3.ONE)
	var props := pair.properties()
	check(props.mass==4 and props.com.is_zero_approx() and props.diag.is_equal_approx(Vector3(2,14,14)/3),"parallel axes",props)
	var w := Vector3(0,0,2)
	var v := Vector3(1,2,0)
	var momentum := Vector3.ZERO
	var spin := Vector3.ZERO
	var energy := 0.0
	var bodies := []
	for side in [-1,1]:
		var body := RigidBody3D.new()
		root.add_child(body)
		body.gravity_scale=0
		body.linear_damp_mode=RigidBody3D.DAMP_MODE_REPLACE
		body.angular_damp_mode=RigidBody3D.DAMP_MODE_REPLACE
		pair.init_piece(body,str(side),Transform3D.IDENTITY,props.com,v,w)
		bodies.append(body)
	for n in 3:
		await physics_frame
	for body in bodies:
		var p: Vector3 = body.linear_velocity*body.mass
		momentum+=p
		spin+=body.position.cross(p)+body.inertia*body.angular_velocity
		energy+=0.5*(p.dot(body.linear_velocity)+body.angular_velocity.dot(body.angular_velocity*body.inertia))
	var de := energy-0.5*(4*v.length_squared()+w.dot(props.diag*w))
	print("Jolt dP ",momentum-v*4," dL ",spin-props.diag*w," dE J ",de)
	check(momentum.distance_to(v*4)<0.001 and spin.distance_to(props.diag*w)<0.001 and absf(de)<0.001,"free separation")
	finish()
