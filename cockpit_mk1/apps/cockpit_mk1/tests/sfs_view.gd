extends "res://tests/sfs_5b.gd"
var world
var loaded: bool="--loaded" in OS.get_cmdline_user_args()
var gpu:=DisplayServer.get_name()!="headless"
var bench:="--benchmark" in OS.get_cmdline_user_args()
var frame_ms:=[]
var cpu:=[]
var last_us:=0
var segment:="cold"
var stats:={}

func sample_frame() -> void:
	var now:=Time.get_ticks_usec()
	if last_us>0:
		frame_ms.append((now-last_us)*.001)
		cpu.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)*1000)
	last_us=now

func mark(name: String) -> void:
	if bench and frame_ms.size()>20:
		var n:=frame_ms.size()-1
		frame_ms.sort()
		cpu.sort()
		stats[segment]={"n":n+1,"p50":frame_ms[int(n*.5)],"p95":frame_ms[int(n*.95)],"p99":frame_ms[int(n*.99)],"cpu95":cpu[int(n*.95)],"mem_mib":OS.get_static_memory_usage()/1048576.0}
		frame_ms.clear()
		cpu.clear()
	segment=name

func shot(name: String) -> void:
	if not gpu or bench: return
	for i in 3: await RenderingServer.frame_post_draw
	if report!="":
		check(root.get_texture().get_image().save_png(report+"/"+("loaded-" if loaded else "")+name+".png")==OK,name)
	else:
		paused=true
		await create_timer(1.6,true).timeout
		paused=false

func run() -> void:
	world=preload("res://scenes/sfs.tscn").instantiate()
	root.add_child(world)
	ship=world.ship
	if bench: RenderingServer.frame_post_draw.connect(sample_frame)
	await start()
	check(ship.sfs and ship.plant.available() and ship.foot_count==3 and ship.hover,"S03 coastal pad")
	world.preset_view(true)
	var panels=world.cockpit.displays
	for n in 3:
		panels[n].page.tab=[1,3,1][n]
		panels[n].page.update_controls()
	await hold("panels",0.4)
	await shot("systems")
	world.set_view(true)
	world.aim=Vector2(2.54,-.31)
	world.pose_camera()
	await shot("deck")
	mark("exterior")
	ship.pilot.move.y=1
	await hold("lift",13 if loaded else 9)
	ship.pilot.clear_input()
	world.operate(5)
	world.aim=Vector2(-.59,-.23)
	world.pose_camera()
	await hold("hover",3)
	check(not ship.contact and ship.leg==0,"retraction")
	await shot("hover")
	world.set_view(false)
	world.preset_view(false)
	mark("cockpit")
	op("IDLE")
	ship.pilot.throttle_axis=1
	await hold("accelerate",1.47)
	ship.pilot.clear_input()
	await hold("speed",15.0 if loaded else 8.6)
	await shot("cruise")
	if loaded:
		check(ship.mode()=="TRANSITION" and ship.mount_n>0,"coastal loaded",ship.linear_velocity)
	else: check(ship.mode()=="CRUISE","coastal cruise",ship.linear_velocity)
	world.operate(31)
	world.operate(6)
	world.operate(5)
	await hold("brake",2.5)
	world.preset_view(true)
	panels[1].page.tab=5
	panels[1].page.update_controls()
	await hold("energy",0.3)
	await shot("energy")
	ship.inject("sensor")
	await hold("fault",0.4)
	check(not ship.damage and not ship.contact,"clear of terrain",ship.height())
	check(not ship.panel.current.sensors.altitude_agl.valid and world.notices.rows.size()>0,"S03 alert",world.notices.rows.size())
	panels[2].page.tab=2
	panels[2].page.update_controls()
	await shot("fault")
	mark("end")
	if bench:
		RenderingServer.frame_post_draw.disconnect(sample_frame)
		FileAccess.open(report+("/perf-loaded.json" if loaded else "/perf.json"),FileAccess.WRITE).store_string(JSON.stringify(stats,"  "))
	world.audio.stop_all()
	world.queue_free()
	await process_frame
	OS.delay_msec(300)
	await process_frame
	finish()
