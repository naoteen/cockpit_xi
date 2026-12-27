extends "res://tests/sfs_5b.gd"
func run() -> void:
	var result:=[]
	for method in ["coast","spoiler","reverse"]:
		pad()
		ship.position.y=80
		ship.linear_velocity=Vector3.FORWARD*40
		var p=ship.plant
		p.battery=true
		p.instruments=true
		p.arm=true
		p.bus=true
		p.generator="ONLINE"
		p.cooling="AUTO"
		ship.leg=0
		ship.target=0
		op("HOVER")
		op("IDLE")
		if method=="spoiler": op("BRAKE")
		if method=="reverse": op("REVERSE")
		sum_power=0
		sum_heat=0
		sum_external=0
		sum_extra=0
		log_start(method)
		label=method
		while -ship.linear_velocity.z>20 and ship.sim_time<100:
			await physics_frame
			step_log()
		var row:={"type":method,"seconds":ship.sim_time,"end_speed":-ship.linear_velocity.z,"m":-ship.position.z,"dh":ship.position.y-80,"bus_j":sum_power,"actuator_j":sum_extra,"heat_j":sum_heat,"env_j":sum_external}
		check(row.end_speed<=20 and row.end_speed>19.8 and not ship.contact,"C06 "+method,row)
		result.append(row)
		trace.close()
		ship.queue_free()
		await physics_frame
	FileAccess.open(report+"/braking.json",FileAccess.WRITE).store_string(JSON.stringify(result,"  "))
	check(result[0].seconds>result[1].seconds and result[2].actuator_j>result[1].actuator_j,"active cost")
	finish()
