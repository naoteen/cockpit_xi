extends "res://tests/mk2_suite.gd"
var world
var ship
var folder:=OS.get_environment("MK2_REPORT")
var perf: bool="--benchmark" in OS.get_cmdline_user_args()
var gpu: bool=DisplayServer.get_name()!="headless"
var metrics:={}
var frames:=[]
var last_time:=0
var physics_cost:=[]
var scenario:="warmup"

func sample() -> void:
	var now:=Time.get_ticks_usec()
	if last_time>0 and scenario!="warmup":
		frames.append((now-last_time)*0.001)
		physics_cost.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)*1000)
	last_time=now

func segment(name: String) -> void:
	if not frames.is_empty():
		frames.sort()
		physics_cost.sort()
		var n:=frames.size()-1
		var info:={"n":n+1,"p50":frames[int(n*.5)],"p95":frames[int(n*.95)],"p99":frames[int(n*.99)],"max":frames[n],
			"physics_p50_ms":physics_cost[int(n*.5)],"physics_p95_ms":physics_cost[int(n*.95)],
			"bodies":world.find_children("*","RigidBody3D",true,false).size(),
			"draws":Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)}
		print(scenario," ",info)
		metrics[scenario]=info
	frames.clear()
	physics_cost.clear()
	scenario=name

func shot(label: String) -> void:
	if gpu and not perf:
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		if folder!="":
			var image:=root.get_texture().get_image()
			check(image.save_png(folder+"/"+label+".png")==OK,"capture "+label)
		else:
			await hold_view()

func hold_view() -> void:
	paused=true
	await create_timer(1.5,true).timeout
	paused=false

func wait_ticks(count: int) -> void:
	for i in count: await physics_frame

func exterior(degrees: float) -> void:
	world.set_view(true)
	world.aim=Vector2(deg_to_rad(degrees),0.08)
	world.pose_camera()
	world.camera.position-=Vector3.UP*2.3

func run() -> void:
	world=preload("res://scenes/mk2.tscn").instantiate()
	root.add_child(world)
	ship=world.ship
	if gpu:
		root.size=Vector2i(1920,1080)
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps=60
		if perf: RenderingServer.frame_post_draw.connect(sample)
	await wait_ticks(32)
	check(ship.foot_count==2,"coast two feet",ship.position)
	world.operate(0)
	await wait_ticks(12)
	world.operate(1)
	await wait_ticks(170)
	world.operate(2)
	world.operate(3)
	await wait_ticks(12)
	check(ship.plant.available() and ship.plant.flow>0,"cold start and bus")
	segment("forward")
	await wait_ticks(205 if perf else 8)
	segment("instruments")
	await shot("front")
	if not perf:
		world.menu.values.world=1
		world.apply_preferences()
		await shot("dusk")
		world.menu.values.world=0
		world.apply_preferences()
		world.operate(26)
		await shot("ir")
		world.operate(26)
	world.preset_view(true)
	await shot("desk")
	var panels=world.cockpit.displays
	for n in 3:
		panels[n].page.tab=[1,5,1][n]
		panels[n].page.update_controls()
	world.operate(6)
	await wait_ticks(34)
	check(ship.drive.opening>0 and ship.panel.current.mk2.brake,"airbrake MFD")
	await shot("energy")
	world.operate(6)
	await wait_ticks(85 if perf else 5)
	exterior(0)
	segment("stand")
	await wait_ticks(100 if perf else 5)
	await shot("rear")
	exterior(90)
	await shot("side")
	exterior(180)
	await shot("standing")
	exterior(147)
	world.operate(5)
	await wait_ticks(110)
	check(ship.leg<0.1 and ship.ground,"crouch")
	await shot("crouch")
	world.operate(5)
	await wait_ticks(132)
	world.switch_weapon()
	var target: Vector3=ship.global_position+Vector3(0,100,-100)
	var stored: float=ship.plant.energy
	check(world.beam.fire(target) and world.beam.fire(target) and world.beam.cooldown==0 and is_equal_approx(ship.plant.free_energy(),stored-2*ship.cfg.shot_j),"two battery shots")
	await wait_ticks(26)
	check(ship.plant.energy<stored-1.5*ship.cfg.shot_j and ship.plant.discharge<=ship.cfg.max_discharge_w,"beam battery drain",stored-ship.plant.energy)
	world.switch_weapon()
	segment("burn")
	world.operate(4)
	ship.pilot.move=Vector3.UP
	await wait_ticks(38)
	ship.pilot.clear_input()
	check(not ship.contact,"airborne",ship.height())
	await shot("airborne")
	await wait_ticks(100)
	check(absf(ship.linear_velocity.y)<0.12 and not ship.contact,"hover",ship.height())
	segment("trim")
	ship.pilot.move=Vector3.RIGHT
	await wait_ticks(56)
	check(ship.verniers.any(func(node): return node.visible) and ship.drive.last.fcs_n.x>0,"leg FCS")
	await shot("trim")
	ship.pilot.clear_input()
	await wait_ticks(80)
	ship.pilot.move=Vector3.DOWN
	await wait_ticks(130)
	ship.pilot.clear_input()
	await wait_ticks(155)
	check(ship.ground,"landed",ship.position)
	segment("separate")
	ship.plant.fixture="detach"
	await wait_ticks(25)
	check(not ship.visuals.has("ARM_R") and ship.mass==10357,"detached shell")
	await shot("release")
	await wait_ticks(80)
	segment("warmup")
	ship.plant.fixture="gear"
	await wait_ticks(15)
	world.preset_view(true)
	panels[1].page.tab=1
	panels[1].page.update_controls()
	await shot("fault")
	check(ship.panel.current.parts.KNEE_L.status=="JAMMED" and world.notices.rows.size()>=2,"fault annunciation")
	if perf:
		RenderingServer.frame_post_draw.disconnect(sample)
		FileAccess.open(folder+"/performance.json",FileAccess.WRITE).store_string(JSON.stringify(metrics,"  "))
	world.audio.stop_all()
	world.queue_free()
	await process_frame
	# Allow the mixer to release its playback references before exit.
	OS.delay_msec(300)
	await process_frame
	finish()
