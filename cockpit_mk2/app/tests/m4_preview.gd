extends SceneTree
# Live playback uses the same scene, power plant, joints and forces as TRIAL-02.
# The camera follows the hull position in world axes, so pitch stays visible.
const Rig=preload("res://scripts/physics/articulation.gd")
const Scene=preload("res://scenes/heavy.tscn")
var world
var body
var overlay
var side:=true
var direction:=0
var joint_mode:=0
var degrees:=-1
var adaptive:=true
var mask:=3
var guides:=true
var held_key:=0
var replay_held:=false
var slow:=true
var check_only:=false
var slow_check:=false
var peak:=0.0
var saw_lean:=false
var saw_thrust:=false
var saw_coast:=false

func _initialize() -> void:
	if "--cone" in OS.get_cmdline_user_args(): degrees=30
	if "--yaw" in OS.get_cmdline_user_args():
		direction=3
		degrees=0
	if "--m48" in OS.get_cmdline_user_args():
		joint_mode=2 if "--thigh" in OS.get_cmdline_user_args() else 1
		degrees=30
	check_only="--check" in OS.get_cmdline_user_args()
	slow_check="--slow" in OS.get_cmdline_user_args()
	if "--side" in OS.get_cmdline_user_args(): direction=1
	if "--diagonal" in OS.get_cmdline_user_args(): direction=2
	side=direction==0
	physics_interpolation=true
	start.call_deferred()

func start() -> void:
	world=Scene.instantiate()
	root.add_child(world)
	body=world.ship
	var config:={"legs":true,"ankle":true,"surface":true}
	if degrees>=0: config.merge({"cone_deg":degrees,"adaptive":adaptive,"ablation":mask})
	if joint_mode: config.merge({"m48":5,"thigh":joint_mode==2})
	Rig.install(body,config)
	world.hot_start(body)
	world.read_controls=false
	world.set_view(true)
	world.panel.visible=false
	world.camera.top_level=true
	world.camera.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
	world.camera.fov=44
	overlay=preload("res://scripts/ui/jump_overlay.gd").new()
	overlay.demo=self
	world.add_child(overlay)
	peak=0
	saw_lean=false
	saw_thrust=false
	saw_coast=false
	set_speed()

# Scale both clocks so the solver still integrates exactly 1/60 s per tick.
# Interpolate between simulated poses instead of changing the flight model.
func set_speed() -> void:
	var use_slow:=slow and (not check_only or slow_check)
	var rate:=15 if use_slow else 60
	if Engine.physics_ticks_per_second!=rate:
		Engine.physics_ticks_per_second=rate
	Engine.time_scale=0.25 if use_slow else 1.0

func _process(_dt:float) -> bool:
	if not is_instance_valid(body): return false
	var offset:=Vector3(19,1.2,0) if side else Vector3(13,5,14)
	var center:Vector3=body.get_global_transform_interpolated().origin
	world.camera.look_at_from_position(center+offset,center+Vector3.DOWN*0.4,Vector3.UP)
	overlay.queue_redraw()
	if Input.is_key_pressed(KEY_ESCAPE): close_demo(0)
	if not is_instance_valid(body): return false
	if Input.is_key_pressed(KEY_1): side=true
	if Input.is_key_pressed(KEY_2): side=false
	if Input.is_key_pressed(KEY_3): slow=true
	if Input.is_key_pressed(KEY_4): slow=false
	var pressed:=0
	for key in [KEY_F1,KEY_F2,KEY_F3,KEY_F4,KEY_F5,KEY_F6,KEY_J,KEY_G,KEY_V]:
		if Input.is_key_pressed(key): pressed=key
	if pressed!=held_key:
		held_key=pressed
		if pressed==KEY_V: guides=not guides
		elif pressed!=0:
			if pressed==KEY_J: adaptive=not adaptive
			elif pressed==KEY_G: mask=(mask+1)%4
			elif pressed in [KEY_F5,KEY_F6]:
				joint_mode=1 if pressed==KEY_F5 else 2
				degrees=30
			else:
				joint_mode=0
				degrees=[-1,0,15,30][pressed-KEY_F1]
			restart()
			return false
	for n in 4:
		if Input.is_key_pressed(KEY_5+n) and direction!=n:
			direction=n
			side=n==0
			restart()
			return false
	var replay:=Input.is_key_pressed(KEY_R)
	if replay and not replay_held: restart()
	replay_held=replay
	set_speed()
	return false

func restart() -> void:
	world.audio.stop_all()
	world.queue_free()
	body=null
	start.call_deferred()

func _physics_process(_dt:float) -> bool:
	if not is_instance_valid(body): return false
	var t:int=body.tick
	if t==60: body.pilot.move=[Vector3(0,1,-1),Vector3(1,1,0),Vector3(1,1,-1),Vector3.UP][direction]
	if t==160: body.pilot.clear_input()
	if direction==3 and t==166: body.pilot.turn=Vector3.UP*0.72
	if t==200:
		body.flight_control.request_level(body)
		body.flight_control.release_level()
	peak=maxf(peak,body.height())
	saw_lean=saw_lean or (body.foot_count==4 and body.global_basis.y.angle_to(Vector3.UP)>deg_to_rad(6.0))
	saw_thrust=saw_thrust or (body.launching and body.drive.lift>10000 and body.global_basis.y.angle_to(Vector3.UP)>deg_to_rad(6.0))
	saw_coast=saw_coast or (t>160 and body.mode()=="COAST" and body.drive.lift<1)
	if t in [82,96,130,191,265,300,322]:
		print("M4 PREVIEW ",t," ",body.mode()," ",body.rotation_degrees.x," ",body.drive.lift)
		if "--capture" in OS.get_cmdline_user_args() and (not joint_mode or t in [130,265]): capture(t)
	if t>=(510 if direction==3 else 450):
		var ok:bool=(direction==3 or (saw_lean and saw_thrust)) and saw_coast and peak>1 and body.ground
		print("M4 PREVIEW ",ok," peak ",peak," ",body.mode())
		if check_only:
			close_demo(int(not ok))
		else: restart()
	return false

func close_demo(code:int) -> void:
	world.audio.stop_all()
	world.queue_free()
	body=null
	await process_frame
	OS.delay_msec(300)
	await process_frame
	quit(code)

func capture(t:int) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OS.get_environment("SFS_REPORT")+["/jump-","/shin-","/thigh-"][joint_mode]+str(t)+".png")
