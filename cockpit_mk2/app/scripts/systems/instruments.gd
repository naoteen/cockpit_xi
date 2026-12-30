extends RefCounted

var sequence := 0
var current: Dictionary = {}
var identity := ""
const BODY_KEYS := ["lateral","forward","lift","requested_lift"]
const WORLD_KEYS := ["altitude_agl","altitude_ref","climb","speed","heading","pitch","roll","east","north","airspeed","velocity_world","position_world"]

func reading(source: String, value, unit: String, valid: bool, frame: String) -> Dictionary:
	return {"machine_id":identity,"source_id":source,"sequence":sequence,
		"sample_time_s":current.sim_time_s,"frame":frame,"unit":unit,
		"valid":valid,"value":value if valid else null}

func _read(name: String, value, unit: String, valid: bool) -> void:
	var frame := "machine"
	if name in BODY_KEYS: frame="body"
	elif name in WORLD_KEYS: frame="world"
	current.sensors[name]=reading(name,value,unit,valid,frame)

func sample(ship) -> Dictionary:
	sequence += 1
	var p = ship.plant
	var live: bool = p.instruments
	var velocity: Vector3 = ship.linear_velocity
	var body_v: Vector3 = ship.global_basis.inverse() * velocity
	var rot: Vector3 = ship.global_rotation
	if identity.is_empty(): identity=str(ship.get_instance_id())
	current = {"machine_id":identity,"sequence":sequence,"observation_id": "obs-%d" % sequence, "sim_time_s": ship.sim_time,
		"frame":"godot_y_up_body_minus_z_forward", "sensors": {},
		"switches":{"battery":p.battery,"bus":p.bus,"cooling":p.cooling,"arm":p.arm,"gear_down":ship.target == 1},
		"indications":{"live": live, "gen": p.generator if live else "--", "mode": ship.mode() if live else "--",
			"limit":p.limit if live else "--", "gear":ship.gear_label() if live else "--",
			"support":ship.foot_count if live else 0, "contact": live and ship.contact,
			"ground":live and ship.ground,"alert":p.severity() if live else 0,
			"audible":p.severity(true) if live else 0},
		"alarms":p.alarms.duplicate() if live else []}
	_read("velocity_world",velocity,"m/s",live)
	_read("position_world",ship.global_position,"m",live)
	if p.has_method("free_energy"):
		_read("spare_w",p.spare_w,"W",live)
		_read("free_energy",p.free_energy(),"J",live)
	_read("battery_soc",p.energy/ship.cfg.battery_j,"1",live)
	_read("generator",p.generated,"W",live)
	_read("generator_rating",p.capacity,"W",live)
	_read("load",p.load_w,"W",live)
	_read("charge",p.charge-p.discharge,"W",live)
	_read("startup",minf(1.0,p.startup/p.START_S),"1",live)
	_read("pump",p.flow,"1",live)
	_read("drive_temperature",p.temperature,"K",live)
	_read("drive",p.drive_w,"W",live)
	_read("lift",ship.drive.lift,"N",live)
	_read("requested_lift",ship.drive.requested_lift,"N",live)
	_read("gear_extension",ship.leg,"1",live)
	_read("altitude_agl",maxf(0.0,ship.height()),"m",ship.sensor_ok())
	_read("altitude_ref",ship.pilot.target_alt,"m",ship.sensor_ok() and ship.pilot.mode == "ALT HOLD")
	_read("climb",velocity.y,"m/s",live)
	_read("speed",Vector2(velocity.x,velocity.z).length(),"m/s",live)
	_read("lateral",body_v.x,"m/s",live)
	_read("forward",-body_v.z,"m/s",live)
	_read("heading",fposmod(-rad_to_deg(rot.y),360.0),"deg",live)
	_read("pitch",rad_to_deg(rot.x),"deg",live)
	_read("roll",rad_to_deg(rot.z),"deg",live)
	_read("east",ship.position.x,"m",live)
	_read("north",-ship.position.z,"m",live)
	return current
