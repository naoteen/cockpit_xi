extends RefCounted
const Machine=preload("res://scripts/machines/assembly.gd")
const Power=preload("res://scripts/systems/mk2_power.gd")
const WorldDynamics=preload("res://scripts/physics/world_dynamics.gd")
const Motion=preload("res://scripts/physics/thrust.gd")
var cfg: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://config/systems/sfs_test.json"))
var ports: Dictionary={}
var authority: String
var single: Dictionary
var platform: Dictionary
var combined: Dictionary
var drive
var center: Vector3
var air_work:=0.0
var estimated_per_foot_n:=0.0

func setup() -> void:
	var ms:=Machine.new()
	ms.load_frame()
	authority=ms.spec.dock.authority
	for id in ms.spec.dock.feet:
		var anchor: Vector3=ms.definitions[id].pose.origin
		assert(absf(anchor.y-cfg.deck_y)<0.001)
		ports[id]={"mount":anchor,"valid":true,"limit_n":ms.spec.dock.max_n_each,"event":"FIXED_SETUP","estimated_n":0.0}
	single=ms.properties()
	var deck:=Machine.new()
	center=Vector3.UP*(cfg.deck_y-cfg.size[1]/2)
	deck.add_part("SFS","",center,cfg.platform_kg,Machine.vec(cfg.size))
	platform=deck.properties()
	var group:=Machine.new()
	group.add_part("SFS","",center,cfg.platform_kg,Machine.vec(cfg.size))
	for row in ms.spec.parts:
		group.add_part(row.id,row.parent,Machine.vec(row.pos),row.kg,Machine.vec(row.size),row.kind,Machine.vec(row.com))
	combined=group.properties()
	var settings:=Motion.settings()
	settings.merge({"generator_w":cfg.generator_w,"force_n":[0,0,cfg.thrust_n],"drag":cfg.drag_k,"brake":cfg.brake_k},true)
	var p:=Power.new(settings)
	# Dedicated test plant. Same functional ports, no power connection to the payload.
	p.machine=Machine.new()
	p.machine.load_frame()
	p.battery=true
	p.instruments=true
	p.generator="ONLINE"
	p.bus=true
	p.cooling="HIGH"
	p.arm=true
	drive=Motion.new(p)

func air(relative: Vector3, opening: float) -> Dictionary:
	var forward:=maxf(-relative.z,0)
	var axis:=relative.normalized()
	var lift_dir:=Vector3.UP.slide(axis).normalized() if axis.length_squared()>0.5 else Vector3.ZERO
	var coefficient:=clampf(1.0-3*axis.y,0,1.7)
	var lift: Vector3=lift_dir*minf(cfg.lift_cap_n,cfg.lift_k*forward*forward*coefficient)
	var drag: Vector3=-relative.length()*relative*(cfg.drag_k+cfg.brake_k*opening)-axis*lift.length()*0.085
	return {"lift":lift,"drag":drag}

func install(body: RigidBody3D) -> void:
	body.mass=combined.mass
	body.inertia=combined.diag
	body.center_of_mass_mode=RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	body.center_of_mass=combined.com
	body.linear_damp_mode=RigidBody3D.DAMP_MODE_REPLACE
	body.angular_damp_mode=RigidBody3D.DAMP_MODE_REPLACE

func step(body: RigidBody3D,dt: float,throttle: float,aero: bool,brake:=false) -> void:
	var basis:=body.global_basis.inverse()
	var v:=basis*body.linear_velocity
	var w:=basis*body.angular_velocity
	var offset: Vector3=center-combined.com
	var arm:=offset+Vector3.BACK*float(cfg.thrust_z)
	drive.step(dt,v+w.cross(arm),w,Vector3.FORWARD*throttle,Vector3.ZERO,brake,Vector2.ZERO,Vector3.ZERO,false)
	var thrust: Vector3=Vector3.FORWARD*(drive.left+drive.right)
	var local:=offset+Machine.vec(cfg.lift_center)
	var speed:=v+w.cross(local)
	var model:=air(speed,drive.opening)
	var lift: Vector3=model.lift if aero else Vector3.ZERO
	var drag: Vector3=model.drag if aero else Vector3.ZERO
	air_work-=drag.dot(speed)*dt
	var force: Vector3=thrust+drag+lift
	estimated_per_foot_n=force.y*single.mass/combined.mass*0.5
	for foot in ports.values():
		foot.estimated_n=estimated_per_foot_n
		foot.valid=absf(estimated_per_foot_n)<=foot.limit_n
	WorldDynamics.apply(body,{"force":force,"torque":arm.cross(thrust)+local.cross(lift+drag)})
