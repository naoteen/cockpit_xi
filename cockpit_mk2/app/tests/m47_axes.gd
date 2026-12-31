extends "res://tests/m4_compare.gd"
var options:={}

func configuration(stage:int) -> Dictionary:
	var settings:=super.configuration(stage)
	settings.merge(options)
	return settings

func run() -> void:
	var floor_body:=StaticBody3D.new()
	var col:=CollisionShape3D.new()
	col.shape=BoxShape3D.new()
	col.shape.size=Vector3(2000,1,2000)
	col.position.y=-0.5
	floor_body.add_child(col)
	root.add_child(floor_body)
	await physics_frame
	var results:={}
	for degrees in [-1,0,15,30]:
		for adaptive in [false,true]:
			if degrees==-1 and adaptive: continue
			options={} if degrees==-1 else {"cone_deg":degrees,"adaptive":adaptive}
			var name:="M46" if degrees<0 else str(degrees)+("+" if adaptive else "")
			var rows:={}
			for axis in 3:
				var response:=await rotate(axis)
				check(response.stand>=0,"axis recovery "+name)
				rows[["pitch","yaw","roll"][axis]]=response
			print(name," ",rows.yaw)
			if adaptive or degrees==-1: rows.repeat=await repeat_jump(6)
			results[name]=rows
	check(absf(results["0"].yaw.coast_dps)<0.1 and results["0+"].yaw.coast_dps>1,"articulation unlocks yaw on axial FCS")
	check(results["0+"].yaw.best_gain_n>500,"same request, improved pose")
	for fault in ["failed","power","hot"]:
		results[fault]=await rotate(1,fault)
		print(fault," ",results[fault])
	var file:=FileAccess.open(OS.get_environment("SFS_REPORT")+"/m472.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(results,"  "))
	file.close()
	finish()

func rotate(axis:int,fault:="") -> Dictionary:
	var b:=Heavy.new()
	root.add_child(b)
	Rig.install(b,configuration(6))
	power_up(b)
	for i in 60: await physics_frame
	var bank=b.drive.bank
	var c=bank.cone
	b.pilot.move=Vector3.UP
	for i in 90: await physics_frame
	b.pilot.clear_input()
	for i in 6: await physics_frame
	# Apply a single body-axis command in ballistic flight, before LEVEL.
	var initial:Vector3=b.position
	var speed:Vector3=b.linear_velocity
	var result:={"best_gain_n":0.0,"max_offset_m":0.0,"coast_dps":0.0,"cross_dps":0.0,"max_sum_n":0.0,
		"max_lift_n":0.0,"stand":-1,"min_ratio":1.0,"main_max_n":0.0,"joint_j":0.0,"fcs_j":0.0}
	if fault=="failed": c.failed=0
	if fault=="hot":
		b.machine.states.ATT_ACT.kelvin=380
		b.machine.states.ATT_ACT.thermal=0.55
	if fault=="power":
		b.machine.states.GEN.integrity=0.10
		b.plant.energy=0
	var input:=Vector3.ZERO
	input[axis]=0.72
	b.pilot.turn=input
	var healthy:=true
	for i in 48:
		await physics_frame
		var omega:Vector3=b.global_basis.inverse()*b.angular_velocity
		result.coast_dps=maxf(result.coast_dps,rad_to_deg(omega[axis]))
		omega[axis]=0
		result.cross_dps=maxf(result.cross_dps,rad_to_deg(omega.length()))
		result.max_lift_n=maxf(result.max_lift_n,b.drive.last.fcs_n.y)
		result.main_max_n=maxf(result.main_max_n,b.drive.left+b.drive.right)
		result.joint_j+=b.rig.delivered_w/60
		result.fcs_j+=b.drive.last.fcs_w/60
		if b.plant.requested.attitude>1: result.min_ratio=minf(result.min_ratio,b.plant.ratio("attitude"))
		if not c:
			var sum_n:=0.0
			for leg in 4:
				var force:=Vector3.ZERO
				for nozzle in 6:
					var k:=2+leg*6+nozzle
					force+=bank.ports[k].direction*bank.actual[k]
				sum_n+=force.length()
			result.max_sum_n=maxf(result.max_sum_n,sum_n)
		if c:
			# Evaluate the identical instantaneous request with the neutral geometry.
			var reference:=[Vector3.UP,Vector3.UP,Vector3.UP,Vector3.UP]
			if c.thigh: reference=c.joints.map(func(j): return -j.upper.normalized())
			var frozen:Dictionary=c.solve(c.neutral,reference)
			result.best_gain_n=maxf(result.best_gain_n,frozen.error-c.error_n)
			result.max_sum_n=maxf(result.max_sum_n,c.telemetry.sum_n)
			result.max_offset_m=maxf(result.max_offset_m,Vector2(b.rig.lateral.x,b.rig.swing.x).length())
			if fault=="failed": healthy=healthy and bank.actual[2]==0
			if fault=="hot": healthy=healthy and c.telemetry.sum_n<=12650.5
			if fault=="power" and b.plant.ratio("joints")==0: healthy=healthy and b.rig.swing_velocity[0].is_zero_approx()
	var drift:Vector3=b.position-initial
	result.horizontal_m=Vector2(drift.x,drift.z).length()
	result.delta_vy=b.linear_velocity.y-speed.y
	result.y_m=drift.y
	check(healthy and result.main_max_n<1 and b.position.is_finite(),"coast / "+str(axis)+fault)
	if fault=="power": check(result.max_sum_n>10 and result.min_ratio<0.99,"power limits delivered FCS")
	if fault=="hot": check(result.max_sum_n>1000,"thermal derating under load")
	b.pilot.clear_input()
	level(b)
	for i in 600:
		b.flight_control.finish_input(b)
		await physics_frame
		if b.mode()=="STAND":
			result.stand=i
			break
	b.free()
	await physics_frame
	return result
