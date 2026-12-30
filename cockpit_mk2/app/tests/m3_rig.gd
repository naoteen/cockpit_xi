extends "res://tests/mk2_suite.gd"
const Rig = preload("res://scripts/physics/articulation.gd")
const Landing = preload("res://scripts/control/ms_landing.gd")

func run() -> void:
	var roof := StaticBody3D.new()
	var tile := CollisionShape3D.new()
	tile.shape = BoxShape3D.new()
	tile.shape.size = Vector3(54,14,18)
	roof.position.y = 7.0
	roof.add_child(tile)
	roof.add_to_group("landing_surface")
	root.add_child(roof)
	var b = preload("res://scripts/physics/heavy.gd").new()
	root.add_child(b)
	Rig.install(b,{"surface":true})
	b.position.y = b.stance_m+35
	await physics_frame
	b.linear_velocity = Vector3.DOWN*17
	var agl: float = b.rig.approach(b)
	check(absf(agl-21)<0.1 and Landing.flare_due(b.cfg,17,agl) and not Landing.flare_due(b.cfg,17,b.height()),"roof enters braking horizon",agl)
	b.linear_velocity.z = -30
	check(b.rig.approach(b)==b.height(),"overflight preserves terrain FLARE")
	b.linear_velocity.z = 0
	b.plant.battery = true
	b.plant.generator = "ONLINE"
	b.plant.bus = true
	b.plant.cooling = "AUTO"
	b.plant.allocate(1.0/60,{})
	b.command("ARM")
	b.flare = true
	for n in 230: await physics_frame
	check(b.ground and not b.damage and b.foot_count==4,"stand on roof",b.position)
	# Powered stand. The sensor, visual and collision transform must agree.
	Rig.install(b,{"waist":true,"ankle":true,"vector":true})
	var rig = b.rig
	rig.waist_mode = true
	rig.yaw_input = 1
	for n in 100:
		await physics_frame
		if absf(rig.yaw)>PI/3+0.00001 or absf(rig.yaw_rate)>PI/2+0.00001: check(false,"waist limits")
	check(absf(rig.yaw-PI/3)<0.001 and absf(b.rotation.y)<0.01 and rig.servo_j>0,"independent turret at stop",rig.yaw)
	check(b.poses.SENSOR_HEAD.basis.is_equal_approx(b.shapes.SENSOR_HEAD.basis) and b.poses.GUN.basis.is_equal_approx(b.poses.SENSOR_HEAD.basis),"sensor and upper geometry")
	rig.waist_mode = false
	for n in 130: await physics_frame
	check(absf(rig.yaw)<0.001,"waist returns to neutral",rig.yaw)
	b.drive.spool = Vector3(0,210000,-98000)
	var dt := 1.0/60
	for n in 20:
		rig.plan(b,dt)
		rig.ankle_request(0,Vector3.RIGHT,dt,1.0)
		if n==0:
			rig.deliver(0,dt)
			check(rig.bend==Vector2.ZERO and rig.ankles[0]==Vector3.ZERO,"no power no travel")
		else:
			rig.deliver(1,dt)
			if n==1:
				check(absf(rad_to_deg(rig.bend.x)+1)<0.001 and absf(rad_to_deg(rig.ankles[0].length())-3.5)<0.001,"slew limits")
	check(absf(rad_to_deg(rig.bend.x)+12)<0.001 and absf(rad_to_deg(rig.ankles[0].length())-24)<0.001,"mechanical stops")
	var d = b.drive
	d.ground_lock = false
	d.upward_limit_n = INF
	var out: Dictionary = d.step(dt,Vector3.ZERO,Vector3.ZERO,Vector3(0,1,-1),Vector3.ZERO,false,Vector4.ZERO)
	var measured := Vector3.ZERO
	var torque := Vector3.ZERO
	for i in d.bank.ports.size():
		var port: Dictionary = d.bank.ports[i]
		var f: Vector3 = port.direction*d.bank.actual[i]
		measured += f
		torque += port.arm_m.cross(f)
	check(d.bank.ports[2].direction.z< -0.2 and measured.distance_to(out.force)<0.1 and torque.distance_to(out.torque)<0.1,"gimbal wrench reconstructed",measured)
	check(absf(out.residual)<5 and absf(b.plant.bus_error)<5,"energy closure",out.residual)
	finish()
