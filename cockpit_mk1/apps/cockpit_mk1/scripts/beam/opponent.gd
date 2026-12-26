extends Node3D

# Four firing positions around the airfield, with a short hover at each stop.
const POSTS := [Vector3(-31,24,-85),Vector3(39,33,-116),Vector3(27,16,-57),Vector3(-35,39,-131)]
const Effects = preload("res://scripts/beam/effects.gd")
const WARNING := 2.0
const FLIGHT_SYSTEMS := ["CORE","DRIVE_L","DRIVE_R","ROLL_L","ROLL_R"]
var fx := Effects.new()
var action := "MOVE"
var post := 0
var moving := true
var move_time := 0.0
var duration := 0.0
var travel := Vector3.ZERO
var beam_turn := false
var aim := Vector3.ZERO
var locked := false
var fired := false
var departure := 0.0
var shots := 0
var beam_hits := 0
var gun_hits := {}
var exercise

func begin(host) -> void:
	exercise = host
	add_child(fx)
	fx.hostile = true
	fx.beam.set_shader_parameter("hostile",true)
	next_post()

func set_action(value: String) -> void:
	if action!=value:
		action = value
		exercise.revision += 1

func next_post() -> void:
	var drone = exercise.beam.drone
	var destination: Vector3 = POSTS[post]
	post = (post+1)%POSTS.size()
	travel = destination-drone.position
	duration = clampf(travel.length()/22.0,1.5,4.5)
	move_time = 0.0
	moving = true
	fired = false
	locked = false
	set_action("MOVE")

func available(drone, key: String) -> bool:
	return not drone.disabled.get(key,false) and not drone.released.has(key)

func face_player(drone, ship, dt: float) -> void:
	var offset: Vector3 = ship.global_position-drone.global_position
	var local: Vector3 = drone.rest_basis.transposed()*offset
	var yaw := clampf(atan2(local.x,local.z),-dt*1.6,dt*1.6)
	drone.rest_basis = drone.rest_basis.rotated(Vector3.UP,yaw)
	drone.basis = drone.basis.rotated(Vector3.UP,yaw).orthonormalized()

func tick(dt: float, ship: RigidBody3D) -> void:
	fx.step(dt,ship.get_rid())
	var drone = exercise.beam.drone
	if drone.exploded or drone.landed or FLIGHT_SYSTEMS.any(func(key): return not available(drone,key)):
		set_action("DOWN")
		exercise.lock_sources.clear()
		if exercise.active_targets()==0:
			exercise.set_phase("WAIT")
		return
	face_player(drone,ship,dt)
	if moving:
		var previous := smoothstep(0.0,duration,move_time)
		move_time += dt
		drone.position += travel*(smoothstep(0.0,duration,move_time)-previous)
		if move_time<duration:
			return
		moving = false
		set_action("HOVER")
		exercise.next_launch = maxf(exercise.next_launch,exercise.time+WARNING+0.75)
	if fired:
		if exercise.time>=departure:
			next_post()
		return
	if exercise.time < exercise.next_launch-WARNING or exercise.active_targets()>0:
		return
	if not available(drone,"OPTICS") or (not available(drone,"ARM_R") and not available(drone,"ARM_L")):
		set_action("DISABLED")
		exercise.set_phase("WAIT")
		return
	if not available(drone,"ARM_R"):
		beam_turn = false
	elif not available(drone,"ARM_L"):
		beam_turn = true
	var arm: Node3D = drone.pieces["ARM_R" if beam_turn else "ARM_L"]
	var muzzle := arm.to_global(Vector3(0,-1.45,1.37))
	var lock_label := "BEAM LOCK" if beam_turn else "MSL LOCK"
	if not locked or action!=lock_label:
		locked = true
		exercise.next_launch = maxf(exercise.time+WARNING,exercise.next_launch)
		set_action(lock_label)
		exercise.set_phase("LOCK")
		exercise.lock_sources.assign([muzzle])
		aim = ship.global_position
	exercise.lock_sources[0] = muzzle
	if exercise.next_launch-exercise.time>0.55:
		aim = ship.global_position
	if exercise.time<exercise.next_launch:
		return
	fired = true
	departure = exercise.time+0.85
	exercise.next_launch = exercise.time+exercise.interval
	exercise.set_phase("WAIT")
	if muzzle.distance_to(ship.global_position)>525.0 or muzzle.distance_to(aim)<0.1:
		set_action("OUT OF RANGE")
		return
	if beam_turn:
		fire_beam(muzzle,ship)
	else:
		exercise.air_launch(muzzle,ship.global_position)
		set_action("MISSILE")
	shots += 1
	beam_turn = not beam_turn

func fire_beam(muzzle: Vector3, ship: RigidBody3D) -> void:
	var axis := muzzle.direction_to(aim)
	var end := muzzle+axis*525.0
	var ray := PhysicsRayQueryParameters3D.create(muzzle,end,1)
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	end = hit.get("position",end)
	fx.fire(muzzle,end)
	set_action("BEAM")
	exercise.beam.world.notices.commit("beam_pulse","D-07",0)
	if not hit.is_empty():
		if hit.collider==ship:
			fx.glow(end,0.72,0.23,fx.FIRE,0.65)
			beam_hits += 1
			if not ship.freeze:
				ship.apply_impulse(axis*1800.0,end-ship.global_position)
			exercise.beam.world.notices.commit("impact","D-07",0)
		else:
			fx.impact(end,axis)

func gun_contact(a: Vector3, b: Vector3) -> bool:
	var drill = exercise.beam
	var drone = drill.drone
	if drone.exploded or a.is_equal_approx(b) or Geometry3D.get_closest_point_to_segment(drone.position,a,b).distance_to(drone.position)>7.0:
		return false
	var hits: Dictionary = drone.trace(a,b,0.08)
	if hits.is_empty():
		return false
	var key: String = hits.find_key(hits.values().min())
	var point: Vector3 = a+a.direction_to(b)*hits[key]
	drill.fx.sparks(point,14,5.0,0.25)
	gun_hits[key] = gun_hits.get(key,0)+1
	if gun_hits[key] >= (14 if key=="CORE" else 6):
		if key=="CORE":
			drill.explode()
		elif key in ["OPTICS","PLATE"]:
			drone.disable(key)
		else:
			drill.separate(key,false)
	return true
