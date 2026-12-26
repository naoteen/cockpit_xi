extends RigidBody3D

const Pilot = preload("res://scripts/control/pilot.gd")
const Drive = preload("res://scripts/physics/drive.gd")
const STANCE := 1.65
const FEET := [Vector3(0, 0, -1.55), Vector3(-1.45, 0, 1.1), Vector3(1.45, 0, 1.1)]
var cfg: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://config/tern.json"))
const Plant = preload("res://scripts/systems/plant.gd")
const Instruments = preload("res://scripts/systems/instruments.gd")
var plant := Plant.new(cfg)
var panel := Instruments.new()
var tick := 0
var jammed := false
var pilot := Pilot.new()
var drive := Drive.new(cfg)
var feet: Array[CollisionShape3D] = []
var terrain_height: Callable
var ground := false
var contact := false
var foot_count := 0
var hull_contact := false
var previous_speed := Vector3.ZERO
var wind: Vector3
var sim_time := 0.0
var damage := false
var leg := 1.0
var target := 1.0

func _ready() -> void:
	mass = cfg.mass_kg
	var i: Array = cfg.inertia_kg_m2
	inertia = Vector3(i[0], i[1], i[2])
	center_of_mass_mode = CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3.ZERO
	gravity_scale = cfg.gravity / ProjectSettings.get_setting("physics/3d/default_gravity")
	linear_damp_mode = DAMP_MODE_REPLACE
	angular_damp_mode = DAMP_MODE_REPLACE
	can_sleep = false
	max_contacts_reported = 32
	var w: Array = cfg.wind_mps
	wind = Vector3(w[0], w[1], w[2])
	_box(Vector3.ZERO, Vector3(2.1, 1.85, 2.9))
	for x in [-1.93, 1.93]:
		_box(Vector3(x, 0, 0), Vector3(0.78, 1.25, 2.45))
	panel.sample(self)
	for p in FEET:
		feet.append(_box(p + Vector3.DOWN * (STANCE-0.1), Vector3(0.42, 0.2, 0.62)))

func _box(pos: Vector3, size: Vector3) -> CollisionShape3D:
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	collider.shape = box
	collider.position = pos
	add_child(collider)
	return collider

func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	var support := {}
	var was_touching := contact
	hull_contact = false
	for n in state.get_contact_count():
		var shape_id := state.get_contact_local_shape(n)
		var node := shape_owner_get_owner(shape_find_owner(shape_id))
		if node in feet:
			if state.get_contact_local_normal(n).y > 0.45:
				support[shape_id] = true
		else:
			hull_contact = true
	contact = state.get_contact_count() > 0
	foot_count = support.size()
	if not was_touching and contact:
		if previous_speed.y < -3.6 or Vector2(previous_speed.x, previous_speed.z).length() > 6.0 or global_basis.y.y < 0.95 or leg < 1.0:
			damage = true
	if hull_contact:
		damage = true
	ground = foot_count == 3 and not hull_contact and leg == 1.0 and not damage
	previous_speed = state.linear_velocity

func clearance(point: Vector3) -> float:
	var level: float = terrain_height.call(point) if terrain_height.is_valid() else 0.0
	return point.y - level

func height() -> float:
	return clearance(global_position) - STANCE

func online() -> bool:
	return plant.arm and plant.available()

func sensor_ok() -> bool:
	return plant.instruments and plant.fixture != "sensor"

func mode() -> String:
	if ground:
		return "GROUND"
	return "CONTACT" if contact else pilot.mode

func gear_label() -> String:
	if jammed:
		return "JAM"
	if leg == target:
		return "DOWN" if leg == 1.0 else "UP"
	if not plant.gear_power:
		return "STOP"
	return "EXT" if target > leg else "RET"

func command(key: String) -> String:
	match key:
		"GEAR":
			return gear(1.0-target)
		"ALT HOLD", "ATT HOLD", "MANUAL ASSIST":
			return pilot.assist(key, self)
		"ARM":
			if not plant.arm and damage:
				return "損傷あり・試験をリセット"
	return plant.toggle(key, contact and linear_velocity.length() < 0.7)

func gear(value: float) -> String:
	if contact:
		return "荷重あり"
	if jammed:
		return "脚が固着"
	if not plant.available():
		return "主母線を接続"
	if height() < 0.6:
		return "脚の可動域を確保"
	if value not in [0.0,1.0]:
		return "脚指令が範囲外"
	target = value
	return ""

func _physics_process(dt: float) -> void:
	sim_time += dt
	var relative := linear_velocity - wind
	apply_central_force(-relative * relative.length() * float(cfg.drag))
	var watts := pilot.calculate(self, dt)
	jammed = damage or plant.fixture == "gear"
	plant.gear_warning = sensor_ok() and leg < 1.0 and height() < 3.0 and linear_velocity.y < -0.2
	plant.tick(dt, watts, leg != target and not contact, jammed, damage)
	drive.deliver(self, plant.drive_w)
	if plant.gear_power:
		var next := move_toward(leg, target, dt/cfg.gear_travel_s)
		# Do not insert a foot below the surface while extending.
		for foot in feet:
			if next > leg and clearance(to_global(Vector3(foot.position.x, -0.8 - 0.85 * next, foot.position.z))) < 0.02:
				next = leg
		leg = next
		for foot in feet:
			foot.position.y = -0.70 - 0.85 * leg
	tick += 1
	if tick % 6 == 0:
		panel.sample(self)
