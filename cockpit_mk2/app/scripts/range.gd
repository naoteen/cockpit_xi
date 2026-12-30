extends Node3D

const Art = preload("res://scripts/range_art.gd")
const Keys = preload("res://scripts/control/bindings.gd")
const Sound = preload("res://scripts/ui/sound.gd")
const Display = preload("res://scripts/ui/panel.gd")
const Recorder = preload("res://scripts/systems/recorder.gd")
const Prefs = preload("res://scripts/ui/preferences.gd")
const Exterior = preload("res://assets/tern.glb")
const Cockpit = preload("res://scripts/ui/cockpit.gd")
const Layout = preload("res://scenes/cockpit.tscn")
const Preview = preload("res://scripts/ui/preview_data.gd")
const VisualMeasure = preload("res://scripts/ui/visual_measure.gd")
const Data = preload("res://scripts/ui/display_data.gd")
const Training = preload("res://scripts/training_range.gd")
const INFRARED = preload("res://scripts/ui/cockpit_ir.gdshader")
const SCENIC := {
	"coast":[Vector3(-135,146,97),Vector3(62,0,-122)],
	"headland":[Vector3(222,58,116),Vector3(185,0,-161)],
	"ridge":[Vector3(362,168,33),Vector3(-110,18,-129)],
	"offshore":[Vector3(126,28,-152),Vector3(498,0,-311)]
}
var scenic_view := false
var mk2:=false
var sfs:=false
var link
var partner: RigidBody3D
var trial
var xr_rig

var eye_point := Vector3(0,0.42,-0.62)
const RIGHT_HOLD_US := 280_000
const EXTERIOR_LAYER := 2
@export var preview_scene := false
@onready var ship = $Tern
@onready var camera: Camera3D = $Tern/Camera
var art := Art.new()
var keys := Keys.new()
var audio := Sound.new()
var notices = preload("res://scripts/ui/annunciator.gd").new()
var preview_sound := false
var preview_off := false
var preview_acks := []
var preview_dark := {}
var last_snapshot := ""
var last_phase := ""
var previous_acks := []
var panel := Display.new()
var book := Recorder.new()
var menu := Prefs.new()
var shell := Node3D.new()
var cockpit := Cockpit.new()
var struts: Array[Node3D] = []
var plumes: Array[MeshInstance3D] = []
var chasing := false
var aim := Vector2.ZERO
var looking := false
var console_pointer := false
var right_started_usec := -1
var check_console := false
var active := true
var test := false
var read_controls := true
var destination := 160.0
var arrived := false
var legs_flown := 0
var data_dir := "user://"
var reported := -1
var preview := ""
var preview_obs := {}
var preview_night := false
var nav_goal := -1.0
var nav_time := -1.0
var visual_measure := VisualMeasure.new()
var training := Training.new()
var beam := preload("res://scripts/beam/drill.gd").new()
var fire_requested := false
var locked_target: Node3D
var lock_point := Vector3.ZERO
var auto_lock := false
var pad_aim := false
var next_enemy_sample:=0.0
var sampled_enemy: Node3D
var fire_mouse_held := false
var fire_key_held := false
var fire_pad_held := false
var trigger_down := {}
var training_version := -1
var ir_selected := false
var infrared_screen := MeshInstance3D.new()
var pointer_pixel := Vector2.ZERO

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	test = "--test" in args
	if get_tree().has_meta("trial"):
		trial = preload("res://trials/session.gd").new()
		trial.configure(self,get_tree().get_meta("trial"))
		get_tree().set_meta("tern_start","hot" if trial.options.hot else "cold")
	sfs=ship.has_method("classify")
	if sfs: ship.adaptive_descent = trial.options.get("descent",true) if trial else not test
	mk2=ship.has_method("build_shell")
	if mk2:
		eye_point=ship.machine.vec(ship.machine.spec.eye)
		cockpit.position=eye_point-Vector3(0,0.42,-0.62)
	art.industrial = "--art=legacy" not in args
	if preview_scene:
		visual_measure.configure(args)
	read_controls = not (test or preview_scene)
	if preview_scene:
		prepare_preview(args)
	else:
		for arg in args:
			if arg.begins_with("--fixture="):
				ship.plant.fixture = arg.get_slice("=",1)
		if not test and not trial:
			book.open(ship.cfg,data_dir.path_join("sfs" if sfs else "mk2") if mk2 else data_dir)
			book.write("fixture",ship.plant.fixture,0)
	add_child(art)
	if art.field:
		art.field.configure_ground($Ground/Floor)
		ship.terrain_height = art.field.surface
	refresh_scenic_readings()
	art.set_night(preview_night)
	ship.add_child(shell)
	ship.add_child(cockpit)
	if mk2:
		ship.build_shell(shell)
	else:
		shell.add_child(Exterior.instantiate())
		for p in ship.FEET:
			var leg := Node3D.new()
			leg.position = p
			struts.append(leg)
			shell.add_child(leg)
			art.box(leg,Vector3(0,0.46,0),Vector3(0.14,0.98,0),"657784")
			art.box(leg,Vector3.ZERO,Vector3(0.42,0.2,0.62),"192934")
			art.box(leg,Vector3(0,0.24,0),Vector3(0.17,0.12,0.17),"ffa438")
		for k in 4:
			var nozzle: Vector3 = ship.drive.jets[k].pos
			var glow := art.box(shell,nozzle+Vector3.DOWN*0.8,Vector3(0.28,1.0,0.28),art.AQUA)
			glow.visible = false
			plumes.append(glow)
		art.box(shell,Vector3(0,-0.65,-1.45),Vector3(0.28,0.22,0.48),"253140")
		art.box(shell,Vector3(0,-0.66,-1.79),Vector3(0.09,0.09,0.40),"4b5d71")
	for mesh in shell.find_children("*","GeometryInstance3D",true,false):
		mesh.layers = EXTERIOR_LAYER
	if not trial and mk2 and not preview_scene and "--dock" not in args and "--loaded" not in args and (not test or "--pair" in args) and (sfs or ship.get("flare")!=null):
		spawn_partner()
	if sfs and "--dock" in args:
		link=preload("res://scripts/sfs/coupler.gd").new()
		link.stage(ship)
		link.ms.mount.visible=true
	var layout := Layout.instantiate()
	cockpit.add_child(layout)
	cockpit.build(art,layout)
	cockpit.switch_pressed.connect(operate)
	if preview=="fault":
		cockpit.displays[2].page.tab = 2
	if art.field and DisplayServer.get_name()!="headless":
		get_viewport().msaa_3d = Viewport.MSAA_4X
	camera.far = 3800 if art.field else 1400
	camera.near = 0.14 if art.field else 0.045
	configure_infrared()
	add_child(audio)
	add_child(training)
	add_child(beam)
	notices.issued.connect(route)
	audio.rated_power = ship.cfg.generator_w
	for mfd in cockpit.displays:
		mfd.page.rated_lift = ship.drive.rated_lift
		mfd.page.ambient = ship.cfg.ambient_k
		mfd.page.selection.connect(func(label): notices.commit("ui_click",label))
	var canvas := CanvasLayer.new()
	add_child(canvas)
	canvas.add_child(panel)
	panel.camera = camera
	panel.cockpit = cockpit
	panel.training = training
	panel.beam = beam
	panel.preview = preview
	panel.fixture = ship.plant.fixture
	canvas.add_child(menu)
	menu.configure(self, data_dir, test or preview_scene, "--hd" in args)
	set_view("--chase" in args)
	pointer_pixel = get_viewport().get_visible_rect().size/2
	var start_mode: String = get_tree().get_meta("tern_start","cold")
	get_tree().remove_meta("tern_start")
	if start_mode=="hot" and not preview_scene and not link:
		hot_start(ship)
		if partner: hot_start(partner)
	if preview_scene:
		preview_sound = "--sound" in args
		preview_dark = ship.panel.current.duplicate(true)
		preview_dark.observation_id = "preview-dark"
		preview_off = preview=="off"
		if preview=="ack":
			preview_acks = ["GEAR JAM"]
		if preview in ["dusk","night"]:
			menu.values.world = 1 if preview=="dusk" else 2
			menu.values.style = menu.values.world
		ir_selected = preview=="ir" or "--ir" in args
		if "--dusk" in args:
			menu.values.world = 1
			menu.values.style = 1
		if preview in ["down","systems","jam","ack","display","train","land","off"]:
			cockpit.displays[1].page.tab = {"systems":1,"jam":1,"ack":1,"display":4,"train":3,"land":2}.get(preview,0)
			if preview in ["systems","jam","land","ack"]:
				cockpit.displays[2].page.tab = 2 if preview=="ack" else 1
				cockpit.displays[0].page.tab = 1
			preset_view(true)
		if preview=="tower":
			aim.x = -0.89
		if preview == "left":
			aim.x = PI/2.0
		if preview == "rear":
			aim.x = PI
		if preview == "up":
			aim.y = deg_to_rad(70.0)
		if preview in ["landing","facility"]:
			panel.mode = 1
		apply_preferences()
	if mk2:
		ir_selected="--ir" in args
		if "--dusk" in args:
			menu.values.world=1
			menu.values.style=1
		apply_preferences()
	if preview=="beam":
		panel.world_grid = false
		panel.mode = 0
		beam.start(self,true)
	elif trial:
		Input.joy_connection_changed.connect(joy_connection_changed)
		if get_tree().get_meta("vr_ready",false):
			xr_rig = preload("res://trials/vr_seat.gd").new()
			xr_rig.attach(self)
		add_child(trial)
	elif not preview_scene and (not sfs or partner):
		beam.start(self,false)
		training.beam = beam
		Input.joy_connection_changed.connect(joy_connection_changed)
	var obs := display_observation()
	sync_notices(obs)
	panel.show_obs(obs)
	cockpit.set_obs(obs,0.0,destination)
	print("TERN ready / 60 Hz / ", ProjectSettings.get_setting("physics/3d/physics_engine")," / ", DisplayServer.get_name())

func spawn_partner() -> void:
	var script = preload("res://scripts/physics/heavy.gd") if sfs else preload("res://scripts/sfs/aircraft.gd")
	partner=script.new()
	add_child(partner)
	partner.terrain_height=ship.terrain_height
	partner.position.x=ship.position.x+(32.0 if sfs else -32.0)
	partner.position.z=ship.position.z
	partner.position.y+=ship.position.y-ship.stance_m
	var model:=Node3D.new()
	partner.add_child(model)
	partner.build_shell(model)

func hot_start(body) -> void:
	var plant = body.plant
	plant.battery=true
	plant.generator="ONLINE"
	plant.bus=true
	plant.cooling="AUTO"
	if mk2:
		plant.allocate(1.0/60.0,{"lift":0.0} if body.has_method("classify") else {})
	else:
		plant.tick(1.0/60.0,0.0,false,false,false)
	body.command("ARM")
	if body.get("flare")!=null:
		body.flare=true
	if body.has_method("classify"):
		body.hover=true

func refresh_scenic_readings() -> void:
	if preview=="beam":
		for key in ["speed","forward","lateral","climb"]:
			preview_obs.sensors[key].value = 0.0
	if SCENIC.has(preview) or preview=="beam":
		var values := {"altitude_agl":ship.height(),"east":ship.position.x,"north":-ship.position.z,
			"pitch":ship.rotation_degrees.x,"heading":fposmod(-ship.rotation_degrees.y,360.0)}
		for key in values:
			preview_obs.sensors[key].value = values[key]

func prepare_preview(args: PackedStringArray) -> void:
	preview = "day"
	for arg in args:
		if arg.begins_with("--preset=") and (arg.get_slice("=",1) in SCENIC or arg.get_slice("=",1) in ["day","night","down","left","landing","fault","facility","rear","up","bank","dusk","ground","ir","jam","ack","off","systems","train","display","land","tower","loft","beam"]):
			preview = arg.get_slice("=",1)
	preview_night = preview=="night"
	preview_obs = Preview.sample(ship.panel.current,"landing" if preview=="land" else preview)
	ship.freeze = true
	ship.set_physics_process(false)
	ship.position = Vector3(0,15,-80) if preview in ["landing","land"] else Vector3(0,22,-34)
	if preview in ["ground","off","loft"]:
		ship.position = Vector3.UP*ship.STANCE
	if preview=="beam":
		ship.position = Vector3(248,98,-326)
	if preview=="bank":
		ship.rotation_degrees = Vector3(5,0,23)
	if preview=="facility":
		ship.position = Vector3(13,9.9,-133)
		ship.rotation_degrees = Vector3(-8,24,0)
	if SCENIC.has(preview):
		var view: Array = SCENIC[preview]
		ship.transform = Transform3D(Basis.IDENTITY,view[0]).looking_at(view[1])
		scenic_view = true
	# The stage uses the real cockpit and terrain with a fixed local observation.
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(data_dir))

func configure_infrared() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(2,2)
	var material := ShaderMaterial.new()
	material.shader = INFRARED
	material.render_priority = 10
	infrared_screen.mesh = quad
	infrared_screen.material_override = material
	infrared_screen.extra_cull_margin = 3200.0
	infrared_screen.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	infrared_screen.hide()
	camera.add_child(infrared_screen)

func update_infrared(live: bool) -> void:
	var active_ir := ir_selected and live
	if infrared_screen.visible != active_ir:
		infrared_screen.visible = active_ir
		training.set_infrared(active_ir)
	panel.infrared_active = active_ir

func display_observation() -> Dictionary:
	if preview_scene:
		return preview_dark if preview_off else preview_obs
	return ship.panel.current

func route(event: Dictionary) -> void:
	panel.present(event)
	if mk2: book.write("committed",event,ship.sim_time)
	if not preview_scene or preview_sound:
		audio.present(event)

func sync_notices(obs: Dictionary) -> void:
	var acks: Array = preview_acks if preview_scene else ship.plant.acknowledged
	if last_snapshot==obs.observation_id and last_phase==training.phase and acks==previous_acks:
		return
	last_snapshot = obs.observation_id
	last_phase = training.phase
	previous_acks = acks.duplicate()
	notices.observe(obs,acks,training.phase)
	audio.drill_phase = notices.phase
	panel.alert_text = notices.title
	panel.alert_level = notices.level
	var status = cockpit.displays[2].page
	if status.confirmed!=notices.rows:
		status.confirmed = notices.rows
		status.repaint()
	if not obs.indications.live:
		panel.popup_time = 0
		panel.feedback_t = 0
		for display in cockpit.displays:
			display.page.result = ""

func install_controls() -> void:
	keys.install(menu.values.deadzone,{},sfs,ship.get("flare")!=null)

func apply_preferences() -> void:
	install_controls()
	panel.brightness = menu.values.hud_brightness
	panel.light = menu.values.world
	panel.style = menu.values.style
	panel.night = panel.style==2
	preview_night = menu.values.world==2
	if art.industrial or menu.values.world==1:
		art.set_light(menu.values.world)
	else:
		art.set_night(preview_night)
	panel.guides = menu.values.guides
	panel.coordinates = menu.values.coordinates
	cockpit.displays[1].page.coordinates = panel.coordinates
	cockpit.displays[1].page.set_display_options(panel.world_grid,ir_selected)
	for display in cockpit.displays:
		display.material.albedo_color = Color(Color.WHITE*menu.values.mfd_brightness,1)
	cockpit.apply_visibility(not chasing and not scenic_view,menu.values.seams)
	panel.visible = not scenic_view
	audio.mix(menu.values.master,menu.values.volume,menu.values.ui,menu.values.warning)
	if not test:
		Engine.max_fps = 60 if menu.values.hd else 30
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if menu.values.fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)
		if not menu.values.fullscreen:
			DisplayServer.window_set_size(Vector2i(1920,1080) if menu.values.hd else Vector2i(1280,720))
		if visual_measure.active():
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
			Engine.max_fps = 60 if "--cap60" in OS.get_cmdline_user_args() else 0
	pose_camera()
	if xr_rig: Engine.max_fps = 0

func set_view(value: bool) -> void:
	if xr_rig: return
	chasing = value
	shell.visible = chasing
	if link and link.mounted: link.ms.mount.visible=chasing
	camera.set_cull_mask_value(EXTERIOR_LAYER,chasing)
	cockpit.apply_visibility(not chasing and not scenic_view,menu.values.seams)
	panel.visible = not scenic_view
	panel.chase = chasing
	preset_view(false,false)

func preset_view(down: bool, first_person := true) -> void:
	if first_person and chasing:
		set_view(false)
	if right_started_usec<0:
		look(false)
	else:
		clear_fire()
	check_console = down
	aim = Vector2(0,-deg_to_rad(46.0) if down else 0.0)
	pose_camera()

func waist_enabled() -> bool:
	return trial!=null and not sfs and ship.rig!=null and ship.rig.enabled.get("waist",false)

func pose_camera() -> void:
	camera.fov = menu.values.fov
	if check_console and not chasing:
		camera.fov = 47.0
	elif chasing or SCENIC.has(preview):
		camera.fov = 63.0
	camera.rotation = Vector3(aim.y - (0.23 if chasing else 0.0),aim.x,0)
	camera.position = Vector3.UP*0.56 + camera.basis.z * (float(ship.machine.spec.chase_m) if mk2 else 9.2) if chasing else eye_point
	if waist_enabled() and not chasing:
		camera.transform = Transform3D(Basis(Vector3.UP,ship.rig.yaw),Vector3.ZERO)*camera.transform
	panel.console = check_console or aim.y < -0.37
	panel.looking = looking and not console_pointer
	refresh_cursor()
	if xr_rig:
		for mfd in cockpit.displays: mfd.set_rendering(true)
	else: cockpit.update_screen_visibility(camera)

func clear_fire() -> void:
	fire_requested = false
	fire_mouse_held = false
	fire_key_held = false
	fire_pad_held = false

func look(value: bool) -> void:
	looking = value
	console_pointer = false
	right_started_usec = -1
	cockpit.cancel_input()
	clear_fire()
	sync_mouse_mode()

func sync_mouse_mode() -> void:
	panel.looking = looking and not console_pointer
	refresh_cursor()
	if test or DisplayServer.get_name()=="headless":
		return
	var old_mode := Input.mouse_mode
	if menu.visible or console_pointer or not active or (chasing and not looking):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif looking:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	else:
		Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	if old_mode==Input.MOUSE_MODE_CAPTURED and Input.mouse_mode!=old_mode:
		pointer_pixel = get_viewport().get_visible_rect().size/2.0
		get_viewport().warp_mouse(pointer_pixel)
	elif Input.mouse_mode==Input.MOUSE_MODE_VISIBLE:
		pointer_pixel = get_viewport().get_mouse_position()

func update_right_hold(now: int) -> void:
	if right_started_usec>=0 and not console_pointer and now-right_started_usec>=RIGHT_HOLD_US:
		console_pointer = true
		clear_fire()
		sync_mouse_mode()

func right_button(pressed: bool, now: int) -> void:
	if pressed:
		right_started_usec = now
		clear_fire()
	elif right_started_usec>=0:
		update_right_hold(now)
		if console_pointer:
			console_pointer = false
			right_started_usec = -1
			cockpit.cancel_input()
			sync_mouse_mode()
		else:
			look(not looking)

func switch_label(index: int) -> String:
	if index<0:
		return "MANUAL ASSIST"
	if sfs and ship.has_method("classify"):
		if index>=30: return ["HOVER","IDLE","REVERSE","TRIM-","TRIM+"][index-30]
		if index in [5,6,7]: return ["GEAR","BRAKE","ASSIST"][index-5]
	if index==35: return "FLARE"
	if mk2 and index in [5,6,7]:
		return ["CROUCH","BRAKE","ASSIST"][index-5]
	return keys.PANEL[index]

func operate(index: int) -> void:
	if trial and index in [20,21,22,23,24,29]: return
	if index in [25,26,27]:
		var live: bool = display_observation().indications.live
		if live:
			if index==25:
				panel.world_grid = not panel.world_grid
			elif index==27:
				panel.coordinates = not panel.coordinates
				menu.values.coordinates = panel.coordinates
				cockpit.displays[1].page.coordinates = panel.coordinates
				menu.save_settings()
			else:
				ir_selected = not ir_selected
			cockpit.displays[1].page.set_display_options(panel.world_grid,ir_selected)
			update_infrared(live)
			notices.commit("mode_change",["GRID","IR","COORD"][index-25])
		return
	if index in [20,21,22,23,24,29]:
		if sfs: return
		if not preview_scene and ship.plant.instruments:
			if index in [20,29]:
				clear_fire()
			var before := training.revision
			training.command(index)
			if before!=training.revision:
				notices.commit("ui_accept","TRAIN")
			sync_notices(display_observation())
		return
	if preview_scene and index==8:
		preview_acks = preview_obs.alarms.duplicate()
		preview_obs.indications.audible = 0
		sync_notices(display_observation())
		return
	var key := switch_label(index)
	var why: String = "プレビュー専用" if preview_scene else ship.command(key)
	panel.notice(key,why)
	if index >= 0:
		var station := 1
		if index in [0,1,2,4]: station = 0
		if index in [3,5,8]: station = 2
		cockpit.displays[station].page.notice(key,why)
	if not preview_scene:
		notices.commit("ui_accept" if why.is_empty() else "ui_reject",key)
		if index==8:
			sync_notices(display_observation())
		book.write("switch",{"key":key,"accepted":why=="","reason":why,
			"observation_id":ship.panel.current.observation_id},ship.sim_time)

func switch_weapon() -> void:
	if trial or sfs: return
	if not preview_scene and ship.plant.instruments:
		clear_fire()
		beam.select_weapon(not beam.enabled)
		notices.commit("mode_change","BEAM" if beam.enabled else "GUN")

func joy_connection_changed(device: int, connected: bool) -> void:
	if not connected:
		trigger_down.erase(device)
		fire_pad_held = false

func read_trigger(event: InputEventJoypadMotion) -> void:
	if event.axis not in [JOY_AXIS_TRIGGER_LEFT,JOY_AXIS_TRIGGER_RIGHT]:
		return
	var held: Dictionary = trigger_down.get_or_add(event.device,{})
	if event.axis_value >= 0.55 and not held.has(event.axis):
		held[event.axis] = true
		if not ship.plant.instruments or chasing or right_started_usec>=0 or console_pointer:
			return
		var wants_beam := event.axis==JOY_AXIS_TRIGGER_RIGHT
		if beam.enabled!=wants_beam:
			switch_weapon()
		fire_pad_held = not wants_beam
		fire_requested = true

func _input(event: InputEvent) -> void:
	if event is InputEventJoypadMotion and event.axis in [JOY_AXIS_TRIGGER_LEFT,JOY_AXIS_TRIGGER_RIGHT] and event.axis_value<=0.25:
		if event.axis==JOY_AXIS_TRIGGER_LEFT: fire_pad_held=false
		if trigger_down.has(event.device): trigger_down[event.device].erase(event.axis)
		return
	if mk2 and event.is_action_released("mk_level"):
		ship.flight_control.release_level()
	if not is_node_ready() or menu.visible or not active or (trial and trial.final):
		return
	if xr_rig and event is InputEventKey and event.pressed and event.physical_keycode==KEY_HOME:
		xr_rig.recenter()
		return
	if event is InputEventJoypadButton and event.pressed:
		pad_aim=true
		refresh_cursor()
	elif event is InputEventJoypadMotion and absf(event.axis_value)>menu.values.deadzone:
		pad_aim=true
		refresh_cursor()
	if event.is_action_pressed("mk_center"):
		right_started_usec=-1
		console_pointer=false
		preset_view(false)
		return
	# Translate the button edge into a request before filtering manual commands.
	if event.is_action_pressed("mk_level") and mk2 and not preview_scene:
		if not ship.leveling: clear_fire()
		ship.flight_control.request_level(ship)
		return
	if trial and trial.encounter and (event.is_action_pressed("mk_station") or (event is InputEventKey and event.pressed and not event.echo and event.physical_keycode==KEY_X)):
		trial.encounter.request(trial)
		return
	if mk2 and ship.leveling and not event.is_action_pressed("mk_menu"):
		return
	if waist_enabled() and (event.is_action_pressed("mk_station") or (event is InputEventKey and event.pressed and not event.echo and event.physical_keycode==KEY_TAB)):
		ship.rig.waist_mode = not ship.rig.waist_mode
		return
	if event.is_action_pressed("mk_station") and link:
		dock_control(KEY_TAB)
		return
	if event.is_action_pressed("mk_station") and partner:
		switch_station()
		return
	if event is InputEventJoypadMotion and not preview_scene:
		if trial or sfs: return # SFS triggers are continuous axes, sampled at the physics rate.
		read_trigger(event)
		return
	if event.is_action_pressed("mk_menu"):
		menu.open_menu()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if link and event.physical_keycode in [KEY_N,KEY_TAB,KEY_U]:
			dock_control(event.physical_keycode)
			return
		if sfs and ship.has_method("classify"):
			if event.physical_keycode==KEY_P:
				ship.command("SPEED")
				return
			var commands: Array=[KEY_V,KEY_Z,KEY_R,KEY_BRACKETLEFT,KEY_BRACKETRIGHT]
			if event.physical_keycode in commands:
				operate(30+commands.find(event.physical_keycode))
				return
			if event.physical_keycode==KEY_J:
				ship.cycle_fault()
				return
		if ship.has_method("configure_frame") and ship.get("flare")!=null and event.physical_keycode==KEY_V:
			operate(35)
			return
		if event.physical_keycode==KEY_F5 and not preview_scene:
			operate(29)
			return
		if event.physical_keycode==KEY_L and not preview_scene:
			auto_lock=not auto_lock
			locked_target=null
			refresh_cursor()
			return
		if event.physical_keycode==KEY_B and not preview_scene:
			switch_weapon()
			return
		if beam.enabled and beam.handle(event.physical_keycode):
			return
	var now := Time.get_ticks_usec()
	update_right_hold(now)
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		right_button(event.pressed,now)
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouse:
		pointer_pixel = event.position
		if event is InputEventMouseMotion and not console_pointer and not looking and not event.relative.is_zero_approx():
			pad_aim=false
		refresh_cursor()
	if event is InputEventMouseMotion and looking and right_started_usec<0:
		aim.x = wrapf(aim.x-event.relative.x*0.004,-PI,PI)
		aim.y = clampf(aim.y-event.relative.y*0.004,-1.49,1.49)
		check_console = false
		pose_camera()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouse and console_pointer and not chasing and not scenic_view:
		if cockpit.pointer(camera,event):
			get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not chasing:
		if right_started_usec<0:
			fire_mouse_held = event.pressed and (training.enabled or beam.enabled)
			if fire_mouse_held:
				fire_requested = true
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.physical_keycode==KEY_F and not event.echo:
		if right_started_usec<0:
			fire_key_held = event.pressed and (training.enabled or beam.enabled)
			if fire_key_held:
				fire_requested = true
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_F1: preset_view(false)
			KEY_F2: preset_view(true)
			KEY_F4:
				panel.mode = (panel.mode+1)%panel.MODES.size()
				notices.commit("mode_change",panel.MODES[panel.mode])
			KEY_F6:
				if preview_scene:
					scenic_view = not scenic_view
					apply_preferences()
			KEY_V:
				if preview_scene:
					menu.values.world = (menu.values.world+2)%3
					apply_preferences()
			KEY_B:
				if preview_scene:
					menu.values.style = (menu.values.style+1)%3
					apply_preferences()
			KEY_P:
				if preview_scene:
					preview_off = not preview_off
					panel.show_obs(display_observation())
					sync_notices(display_observation())
			KEY_J:
				if preview_scene and not preview_off:
					preview_acks = []
					preview_obs = preview_obs.duplicate(true)
					if preview_obs.alarms.is_empty():
						preview_obs.alarms = ["GEAR JAM"]
						preview_obs.indications.merge({"gear":"JAM","alert":2,"audible":2},true)
						preview_obs.observation_id = "preview-injected-jam"
					else:
						preview_obs = Preview.sample(ship.panel.current,"landing" if preview=="land" else preview)
						if not preview_obs.alarms.is_empty():
							preview_obs = Preview.sample(ship.panel.current,"day")
					refresh_scenic_readings()
					panel.show_obs(preview_obs)
					sync_notices(preview_obs)
	if event.is_action_pressed("mk_view"):
		set_view(not chasing)
	if event.is_action_pressed("mk_capture") and not test and DisplayServer.get_name() != "headless":
		capture()
	if event.is_action_pressed("mk_cancel"):
		if event is InputEventJoypadButton and not preview_scene:
			auto_lock=not auto_lock
			locked_target=null
			refresh_cursor()
		else:
			operate(-1)
	if event.is_action_pressed("mk_activate") and panel.cursor>=0:
		operate(panel.cursor)
	for k in keys.PANEL.size():
		if event.is_action_pressed("mk_"+keys.PANEL[k]):
			operate(k)

func capture() -> void:
	await RenderingServer.frame_post_draw
	var basename := "preview-"+preview if preview_scene else "flight"
	var path := data_dir.path_join("%s-%d.png" % [basename,Time.get_ticks_msec()])
	var frame := get_viewport().get_texture().get_image()
	var status := frame.save_png(path)
	if preview_scene and status==OK:
		var info := FileAccess.open(path.get_basename()+".json",FileAccess.WRITE)
		if info:
			info.store_string(JSON.stringify({"preset":preview,"eye":str(camera.global_transform),
				"pose":str(ship.global_transform),"snapshot":display_observation(),"size":str(frame.get_size()),
				"world":panel.V.STYLE[panel.light],"style":panel.V.STYLE[panel.style],"ir":ir_selected,
				"renderer":RenderingServer.get_current_rendering_method(),"engine":Engine.get_version_info().string,
				"revision":OS.get_environment("TERN_REVISION")},"  "))
			info.close()
	panel.notice("PNG SAVED","" if status==OK else "保存失敗")

func _notification(what: int) -> void:
	if trial and trial.final: return
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_node_ready() and not visual_measure.active() and not (test and mk2):
		active = false
		if mk2: ship.flight_control.release_level()
		look(false)
		ship.pilot.clear_input()
		if not test and not menu.visible:
			menu.open_menu()
	if what == NOTIFICATION_APPLICATION_FOCUS_IN:
		active = true

func update_target_lock(eye: Vector3) -> void:
	locked_target=null
	if not auto_lock or not ship.plant.instruments or menu.visible:
		return
	var samples: Dictionary = training.presented_targets.duplicate() if training.enabled else {}
	if panel.enemy_clear and is_instance_valid(beam.drone) and not beam.drone.exploded and not beam.drone.landed:
		samples[beam.drone]=panel.enemy_position
	var inverse: Basis=ship.global_basis.inverse()
	var nearest:=INF
	for target in samples:
		if not is_instance_valid(target) or not target.visible: continue
		var point: Vector3=samples[target]
		var ray:=inverse*(point-eye)
		if ray.z>=0 or Vector2(ray.x,ray.y).length()>-ray.z*panel.sphere.RING: continue
		var distance:=eye.distance_squared_to(point)
		if distance>=nearest or not training.occlusion(eye,point,ship.get_rid()).is_empty(): continue
		nearest=distance
		locked_target=target
		lock_point=point

func spread_point(point: Vector3) -> Vector3:
	var offset:=Vector2.from_angle(randf()*TAU)*sqrt(randf())*panel.CURSOR_RADIUS
	var depth: float=-(ship.global_basis.inverse()*(point-ship.to_global(eye_point))).z
	var scale:=2.0*depth*tan(deg_to_rad(float(menu.values.fov)*0.5))/get_viewport().get_visible_rect().size.y
	return point+ship.global_basis*Vector3(offset.x,-offset.y,0)*scale

func refresh_cursor() -> void:
	panel.has_cursor = preview!="beam" and active and not menu.visible and not chasing and not console_pointer
	panel.auto_lock=auto_lock
	panel.tracking=is_instance_valid(locked_target) and locked_target.visible
	panel.console_pointer = console_pointer
	if panel.has_cursor:
		panel.aim_world = -ship.global_basis.z if auto_lock else camera.project_ray_normal(aiming_pixel())
		if is_instance_valid(locked_target) and locked_target.visible:
			panel.aim_world=camera.global_position.direction_to(lock_point)

func aiming_pixel() -> Vector2:
	return get_viewport().get_visible_rect().size/2.0 if (auto_lock or looking or pad_aim) and not console_pointer else pointer_pixel

func _physics_process(_dt: float) -> void:
	if link:
		link.step(_dt)
		if link.released and ship!=link.ms: bind_station()
	if read_controls and active:
		# Sample manual axes before the controller checks completion. A landing
		# that completes here must not replay a suppressed command this tick.
		if not mk2 or not ship.leveling:
			var sensitivity:float=trial.options.gain if trial and trial.options.has("gain") and not sfs else menu.values.gain
			keys.read(ship.pilot,sensitivity)
			if trial and not sfs and ship.rig and ship.rig.stage>=6:
				keys.jump_direction(ship.pilot,sensitivity)
		if waist_enabled():
			ship.rig.yaw_input = 0.0
			if ship.rig.waist_mode and not ship.leveling:
				# Split left/right stick yaw only while upper-body mode is selected.
				var gain: float = trial.options.gain
				ship.pilot.turn.y = keys.axis("base_right","base_left",gain)
				ship.rig.yaw_input = keys.axis("top_right","top_left",gain)
		if not menu.visible and not console_pointer and right_started_usec<0:
			var stick:=Vector2(keys.axis("look_l","look_r",1.0),keys.axis("look_up","look_down",1.0))
			if not stick.is_zero_approx():
				aim.x=wrapf(aim.x-stick.x*2.0*_dt,-PI,PI)
				aim.y=clampf(aim.y-stick.y*2.0*_dt,-1.49,1.49)
				check_console=false
				pose_camera()
		if sfs and ship.has_method("classify"):
			ship.pilot.throttle_axis=keys.axis("throttle_down","throttle_up",1.0)
	if mk2: ship.flight_control.finish_input(ship)
	panel.leveling=mk2 and ship.leveling
	panel.enemy_clear = false
	if ship.plant.instruments and is_instance_valid(beam.drone) and not beam.drone.exploded and not beam.drone.landed:
		var target: Vector3 = beam.drone.global_position
		var sensor: Vector3 = ship.to_global(eye_point)
		panel.enemy_clear = training.occlusion(sensor,target,ship.get_rid()).is_empty()
		if panel.enemy_clear and (sampled_enemy!=beam.drone or training.time>=next_enemy_sample-0.0001):
			panel.enemy_position=target
			sampled_enemy=beam.drone
			next_enemy_sample=training.time+training.TRACK_STEP
	if not panel.enemy_clear: sampled_enemy=null
	if preview=="beam":
		if not preview_off:
			beam.tick(_dt)
	elif preview=="loft":
		# Isolated demonstration. The preview ship is frozen and has no pilot input.
		var live: bool = display_observation().indications.live
		if live and not training.enabled:
			training.interval = 6.0
			training.command(20)
		training.tick(_dt,ship,ship.to_global(eye_point),live)
		sync_notices(display_observation())
	elif not preview_scene and sfs and partner:
		var ms_eye: Vector3=partner.to_global(partner.machine.vec(partner.machine.spec.eye))
		training.tick(_dt,partner,ms_eye,partner.plant.instruments)
		beam.request=false
		beam.tick(_dt)
		update_target_lock(ship.to_global(eye_point))
	elif not trial and not preview_scene and not sfs:
		var eye: Vector3 = ship.to_global(eye_point)
		training.tick(_dt,ship,eye,ship.plant.instruments)
		if beam.enabled and not ship.plant.instruments:
			beam.select_weapon(false)
			clear_fire()
		update_target_lock(eye)
		beam.request = beam.enabled and fire_requested and active
		beam.tick(_dt)
		if not beam.enabled and ship.plant.instruments and active and not chasing and right_started_usec<0 and (fire_requested or fire_mouse_held or fire_key_held or fire_pad_held):
			var pixel := aiming_pixel()
			if auto_lock or (get_viewport().get_visible_rect().has_point(pixel) and not cockpit.screen_covered(camera,pixel,5)):
				var muzzle: Vector3 = ship.to_global(Vector3(0,-0.66,-2.00))
				if ship.has_method("muzzle"): muzzle=ship.muzzle("GUN")
				var direction: Vector3=-ship.global_basis.z if auto_lock else camera.project_ray_normal(pixel)
				var distance:=0.0
				if is_instance_valid(locked_target):
					var point: Vector3=spread_point(lock_point)
					var index: int=-1 if locked_target==beam.drone else training.targets.find(locked_target)
					if index>=0:
						var velocity: Vector3=training.velocities[index]
						var flight_time:=muzzle.distance_to(point)/260.0
						for iteration in 3:
							flight_time=muzzle.distance_to(point+velocity*flight_time)/260.0
						point+=velocity*flight_time
					distance=muzzle.distance_to(point)
					direction=muzzle.direction_to(point)
				if training.fire(camera.project_ray_origin(pixel),direction,muzzle,auto_lock,distance):
					notices.commit("shot","TRAIN",0)
		fire_requested = false
	var obs := display_observation()
	# Physics occlusion is cached per navigation fix. HUD projection still follows every frame.
	if not trial and (obs.sim_time_s != nav_time or destination != nav_goal):
		nav_time = obs.sim_time_s
		nav_goal = destination
		panel.beacon_clear = false
		var fix := Data.navigation_fix(obs,destination,0.0 if preview_scene else ship.sim_time)
		if not fix.is_empty():
			if nav_time-panel.nav_scan_time>=0.50:
				panel.nav_scan_time = nav_time
			var ray := PhysicsRayQueryParameters3D.create(ship.to_global(eye_point),fix.position,1,[ship.get_rid()])
			panel.beacon_clear = get_world_3d().direct_space_state.intersect_ray(ray).is_empty()

func _process(delta: float) -> void:
	if waist_enabled():
		var swivel := Basis(Vector3.UP,ship.rig.yaw)
		cockpit.transform = Transform3D(swivel,swivel*(eye_point-Vector3(0,0.42,-0.62)))
		pose_camera()
	update_right_hold(Time.get_ticks_usec())
	for k in struts.size():
		struts[k].position.y = ship.feet[k].position.y
	if chasing:
		for k in plumes.size():
			var intensity: float = ship.drive.jets[k].actual / ship.cfg.lift_n
			plumes[k].visible = intensity > 0.01
			plumes[k].scale.y = maxf(0.01, intensity * 0.55)
			plumes[k].position.y = -0.77 - plumes[k].scale.y / 2
	if is_instance_valid(beam.drone):
		beam.sync_view()
	if training.duel:
		training.opponent.fx.draw_view(camera,not chasing)
	var obs := display_observation()
	panel.clock = 0.0 if preview_scene else ship.sim_time
	if not preview_scene and reported != ship.panel.sequence:
		reported = ship.panel.sequence
		if not trial and obs.indications.live:
			var distance := Vector2(obs.sensors.east.value,obs.sensors.north.value-destination).length()
			if obs.indications.ground and distance < 11 and obs.sensors.speed.value < 0.6 and not arrived:
				arrived = true
				legs_flown += 1
				notices.commit("info_popup","PAD ARRIVAL",2)
				book.write("pad_landed",{"north":destination,"count":legs_flown},obs.sim_time_s)
			if arrived and not obs.indications.contact and obs.sensors.altitude_agl.valid and obs.sensors.altitude_agl.value > 1:
				arrived = false
				destination = 0.0 if destination > 0 else 160.0
				notices.commit("info_popup",Data.PADS[destination].label,2)
		panel.arrived = arrived
		panel.goal = destination
		panel.legs = legs_flown
		panel.show_obs(obs)
	cockpit.set_obs(obs,panel.clock,destination)
	update_infrared(obs.indications.live)
	refresh_cursor()
	if training_version != training.revision:
		training_version = training.revision
		var exercise := training.summary()
		cockpit.displays[1].page.set_drill(exercise)
		cockpit.displays[2].page.set_drill(exercise)
	if not preview_scene:
		sync_notices(obs)
		audio.update(obs,delta)
		if not trial: book.frame(obs,delta)
	elif preview_sound:
		audio.update(obs,delta)
	if visual_measure.active():
		var measured := visual_measure.update(get_viewport(),"industrial" if art.industrial else "legacy",preview)
		if measured != 0:
			visual_measure.target = ""
			preview_sound = false
			print("Audio high water: ",audio.high_water," / peak dB ",audio.mix_peak)
			audio.stop_all()
			await get_tree().create_timer(0.22).timeout
			get_tree().quit(0 if measured > 0 else 1)

func _exit_tree() -> void:
	if book.file and is_instance_valid(ship):
		book.write("end",ship.panel.current,ship.sim_time)
		book.file.flush()

func dock_control(key: int) -> void:
	var why: String
	match key:
		KEY_N: why=link.clamp_on()
		KEY_TAB: why=link.select()
		KEY_U: why=link.release()
	if why=="":
		bind_station()
	else:
		panel.notice("DECK",why)
		notices.commit("ui_reject",why)

func switch_station() -> void:
	clear_fire()
	ship.pilot.clear_input()
	ship.flight_control.reset()
	if sfs:
		ship.throttle=0
		if ship.online() and ship.sensor_ok(): ship.hover=true
	shell.visible=true
	for mesh in shell.find_children("*","GeometryInstance3D",true,false):
		mesh.layers=1
	var old=ship
	ship=partner
	partner=old
	sfs=ship.has_method("classify")
	install_controls()
	locked_target=null
	sampled_enemy=null
	panel.enemy_clear=false
	trigger_down.clear()
	bind_station()
	for mesh in shell.find_children("*","GeometryInstance3D",true,false):
		mesh.layers=EXTERIOR_LAYER
	shell.visible=chasing
	preset_view(false)
	panel.notice("SFS" if sfs else "MS","")

func bind_station() -> void:
	if link: ship=link.ms if link.remote else link.carrier
	shell=ship.mount
	if camera.get_parent()!=ship:
		camera.reparent(ship,false)
		cockpit.reparent(ship,false)
	if link and link.released:
		link.carrier.mount.visible=true
		for mesh in link.carrier.mount.find_children("*","GeometryInstance3D",true,false):
			mesh.layers=1
	elif link and link.mounted:
		link.carrier.mount.visible=chasing
		link.ms.mount.visible=chasing
	eye_point=ship.machine.vec(ship.machine.spec.eye)
	if link and link.mounted and not link.remote:
		eye_point=link.ms.transform*link.ms.machine.vec(link.ms.machine.spec.eye)
	cockpit.position=eye_point-Vector3(0,0.42,-0.62)
	audio.rated_power=ship.cfg.generator_w
	for display in cockpit.displays:
		display.page.tab=0
		display.page.rated_lift=ship.drive.rated_lift
		display.page.obs={}
	book.previous_machine=-1
	reported=-1
	last_snapshot=""
	pose_camera()
	if not link:
		var obs:=display_observation()
		panel.show_obs(obs)
		cockpit.set_obs(obs,ship.sim_time,destination)
		return
	var key: String="MS" if link.remote else "SFS"
	panel.notice(key,"")
	notices.commit("mode_change",key+"  /  "+link.carrier.cargo)
	book.write("coupling",link.events.back(),ship.sim_time)
