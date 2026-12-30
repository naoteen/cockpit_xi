extends RefCounted
const Heavy=preload("res://scripts/physics/heavy.gd")
var carrier
var ms
var mounted:=false
var released:=false
var remote:=false
var offset:=Vector3.ZERO
var shapes: Array=[]
var events: Array=[]
var separation:={}
var overload:=0.0

func stage(aircraft,visuals:=true) -> void:
	carrier=aircraft
	ms=Heavy.new()
	carrier.get_parent().add_child(ms)
	ms.terrain_height=carrier.terrain_height
	var deck: Vector3=carrier.machine.vec(carrier.machine.spec.mounts[0])
	var foot: Vector3=ms.machine.definitions.FOOT_L.pose.origin
	ms.global_transform=carrier.global_transform.translated_local(deck-foot+Vector3.UP*0.04)
	if visuals:
		var model:=Node3D.new()
		ms.add_child(model)
		ms.build_shell(model)
	carrier.cargo="STAGED"

func record(cause: String) -> void:
	events.append({"event_id":events.size()+1,"sim_time":carrier.sim_time,"part_id":"DECK","cause":cause,"transition":carrier.cargo})

func clamp_on() -> String:
	if released or mounted: return "DOCK STATE"
	if not carrier.ground or not ms.ground or ms.foot_count!=4: return "NO SUPPORT"
	if carrier.plant.arm or ms.plant.arm: return "DISARM BOTH"
	if carrier.linear_velocity.length()>0.1 or ms.linear_velocity.length()>0.1 or ms.angular_velocity.length()>0.05: return "MOVING"
	for n in 4:
		var pad: Vector3=carrier.to_global(carrier.machine.vec(carrier.machine.spec.mounts[n]))
		if ms.to_global(ms.legs.sole[n]).distance_to(pad)>0.1: return "ALIGN FEET"
	if carrier.global_basis.get_rotation_quaternion().angle_to(ms.global_basis.get_rotation_quaternion())>0.01: return "ALIGN AXES"
	if ms.mass*carrier.cfg.gravity>4*carrier.machine.spec.limit_n: return "OVERLOAD"
	var local: Transform3D=carrier.global_transform.affine_inverse()*ms.global_transform
	offset=local.origin
	var props: Dictionary=carrier.composite(ms.machine,offset,local.basis)
	var momentum: Vector3=carrier.mass*carrier.linear_velocity+ms.mass*ms.linear_velocity
	var ke: float=0.5*(carrier.mass*carrier.linear_velocity.length_squared()+ms.mass*ms.linear_velocity.length_squared())
	ms.freeze=true
	ms.collision_layer=0
	ms.collision_mask=0
	ms.reparent(carrier,true)
	ms.docked=true
	ms.pilot.clear_input()
	carrier.pilot.clear_input()
	for orig in ms.shapes.values():
		var col:=CollisionShape3D.new()
		col.shape=orig.shape
		col.transform=local*orig.transform
		carrier.add_child(col)
		shapes.append(col)
	carrier.assign_load(props)
	carrier.linear_velocity=momentum/props.mass
	carrier.cargo="MS LOCK"
	mounted=true
	record("GROUND CLAMP")
	events.back().capture_loss_j=ke-0.5*props.mass*carrier.linear_velocity.length_squared()
	return ""

func select() -> String:
	if not mounted: return "CLAMP FIRST"
	ms.pilot.clear_input()
	carrier.pilot.clear_input()
	if not remote: carrier.throttle=0
	remote=not remote
	record("MS CONTROL" if remote else "SFS CONTROL")
	return ""

func step(dt: float) -> void:
	if not mounted: return
	overload=overload+dt if carrier.mount_alert else 0.0
	ms.deck_power={"bus":carrier.plant.bus,"fan":carrier.drive.lift,"load":carrier.mount_n}
	if overload>0.15: release(true)

func release(emergency:=false) -> String:
	if not mounted: return "NO CLAMP"
	if not emergency and (carrier.contact or carrier.height()<8 or not ms.plant.arm): return "MS ARM + AGL 8"
	var origin: Vector3=carrier.to_global(carrier.center_of_mass)
	var v: Vector3=carrier.linear_velocity
	var w: Vector3=carrier.angular_velocity
	var p: Vector3=v*carrier.mass
	var spin: Vector3=carrier.global_basis*(carrier.inertia*(carrier.global_basis.inverse()*w))
	var ke: float=0.5*(v.dot(p)+w.dot(spin))
	for col in shapes:
		carrier.remove_child(col)
		col.queue_free()
	shapes.clear()
	ms.reparent(carrier.get_parent(),true)
	ms.docked=false
	ms.legs.active=false
	ms.legs.first_touch=false
	ms.legs.landing_s=0
	ms.foot_count=0
	ms.ground=false
	ms.contact=false
	ms.previous.clear()
	ms.freeze=false
	ms.collision_layer=1
	ms.collision_mask=1
	carrier.assign_load(carrier.machine.properties())
	for body in [ms,carrier]:
		var r: Vector3=body.to_global(body.center_of_mass)-origin
		body.linear_velocity=v+w.cross(r)
		body.angular_velocity=w
		body.previous_speed=body.linear_velocity
		body.pilot.clear_input()
		var impulse: Vector3=body.mass*body.linear_velocity
		var ang: Vector3=body.global_basis*(body.inertia*(body.global_basis.inverse()*w))
		p-=impulse
		spin-=ang+r.cross(impulse)
		ke-=0.5*(body.linear_velocity.dot(impulse)+w.dot(ang))
	separation={"dp":p.length(),"dl":spin.length(),"de":ke,"speed":v,"rate":w}
	carrier.cargo="RELEASED"
	carrier.throttle=0
	carrier.hover=false
	carrier.collective=0
	carrier.plant.arm=false
	ms.flare=false
	remote=true
	mounted=false
	released=true
	record("OVERLOAD" if emergency else "SEPARATE")
	events.back().error=separation
	return ""
