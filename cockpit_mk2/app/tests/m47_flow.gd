extends "res://tests/m4_compare.gd"
# Static bench only. Never apply the shadow cap to the M4.6 rigid body.
func run() -> void:
	var outputs:={}
	for angle in [-1,0,15,30]:
		var b:=Heavy.new()
		root.add_child(b)
		var features:={"legs":true}
		if angle>=0: features.cone_deg=angle
		Rig.install(b,features)
		power_up(b)
		var bank=b.drive.bank
		var rows:={}
		# Pure yaw plus a diagonal command exercising the difference between bank and scalar flow.
		for test in ["yaw","diagonal"]:
			var moment:=Vector3.UP*50000 if test=="yaw" else Vector3.ZERO
			var force:=Vector3.ZERO if test=="yaw" else Vector3(15000,0,-15000)
			for n in 90:
				b.drive.moment=moment
				b.drive.steering=force
				bank.begin()
				bank.headroom=INF
				if bank.cone: bank.cone.prepare(bank,b.drive,1.0/60)
				else: bank.leg_ports(b.drive,force,moment,Vector3.ZERO,Vector3.ZERO)
			var total:=0.0
			var f:=Vector3.ZERO
			var m:=Vector3.ZERO
			for i in range(2,bank.ports.size()):
				var port:Dictionary=bank.ports[i]
				var thrust:Vector3=port.direction*bank.actual[i]
				total+=bank.actual[i]
				f+=thrust
				m+=port.arm_m.cross(thrust)
			var scale:=minf(1,b.cfg.fcs_n/maxf(0.001,total))
			var df:=f*scale-force
			var dm:=m*scale-moment
			rows[test]={"port_sum_n":total,"scale":scale,"capped_sum_n":scale*total,"capped_yaw_nm":m.y*scale,
				"capped_lift_n":f.y*scale,"capped_residual_n":sqrt(df.length_squared()+dm.length_squared()/(1.65*1.65))}
			check(total*scale<=23000.1 and (angle<0 or scale>0.9999),"matched scalar flow "+str(angle)+test)
		outputs[str(angle)]=rows
		b.free()
		await physics_frame
	check(outputs["-1"].diagonal.scale<1,"diagnostic scalar cap exercised")
	var file:=FileAccess.open(OS.get_environment("SFS_REPORT")+"/flow.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(outputs,"  "))
	file.close()
	finish()
