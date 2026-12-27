extends "res://tests/sfs_5b.gd"
func run() -> void:
	var results:=[]
	for loaded in [false,true]:
		pad()
		if loaded: ship.install_load()
		states.clear()
		peak=0
		source=0
		loss=0
		sum_power=0
		log_start("loaded" if loaded else "empty")
		await start()
		ship.pilot.move.y=1
		await hold("lift",4)
		ship.pilot.clear_input()
		op("GEAR")
		await hold("hover",10)
		var row:={"kg":ship.mass,"com":ship.center_of_mass,"inertia":ship.inertia,"height":ship.height(),"hover_w":ship.drive.fan_w,"mount_n":ship.mount_n}
		op("IDLE")
		ship.pilot.throttle_axis=1
		await hold("lever",1.6)
		ship.pilot.clear_input()
		await hold("forward",16)
		row.merge({"speed":ship.linear_velocity.length(),"temperature":peak,"load_j":sum_power,"residual":loss,"source":source})
		results.append(row)
		check(absf(loss/source)<0.01 and row.height>12,"S05 energy and hover",row)
		trace.close()
		ship.queue_free()
		await physics_frame
	var a: Dictionary=results[0]
	var b: Dictionary=results[1]
	check(b.kg-a.kg==12000 and b.com.y>a.com.y and b.inertia.x>a.inertia.x and b.hover_w>a.hover_w and b.speed<a.speed and absf(b.mount_n-58860)<100,"S05 payload",results)
	FileAccess.open(report+"/loads.json",FileAccess.WRITE).store_string(JSON.stringify(results,"  "))
	finish()
