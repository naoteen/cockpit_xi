extends Node3D

const Sentinel = preload("res://scripts/beam/sentinel.gd")
const Effects = preload("res://scripts/beam/effects.gd")
const POINTS := ["CORE","ARM_R","DRIVE_L","OPTICS","LEG_L","PLATE","ROLL_R"]
const RATE := [1.0,0.25,0.1]
const FIRE_FRAME := 48
const END_FRAME := 295
const DT := 1.0/60.0
const WIDTH := 0.9
const CHARGE := 4.0
# Equivalent momentum transferred by a single heavy-particle pulse (N s).
const HIT_IMPULSE := 27000.0
const STAGE_POSITION := Vector3(0,11,-62)
var world
var drone: Sentinel
var fx: Effects
var replay := false
var enabled := false
var paused := false
var advance := false
var speed_index := 1
var scenario := 0
var frame := 0
var fraction := 0.0
var cooldown := 0.0
var status := "READY"
var contact_key := ""
var wounds := []
var shock_time := -1.0
var center := Vector3.ZERO
var impact_at := Vector3.ZERO
var hits := 0
var gun_hits := {}
var zoom := 1.0
var angle := 0.0
var auto_again := false
var request := false
var delay_sound := -1.0

func start(host, demo: bool) -> void:
	world = host
	replay = demo
	reset()
	enabled = demo

func select_weapon(selected: bool) -> void:
	enabled = selected
	request = false

func stop() -> void:
	enabled = false
	request = false
	world.audio.stop_beam()
	if is_instance_valid(drone):
		drone.hide()
		drone.queue_free()
	if is_instance_valid(fx):
		fx.hide()
		fx.queue_free()
	wounds.clear()
	drone = null
	fx = null

func reset() -> void:
	gun_hits.clear()
	stop()
	enabled = true
	frame = 0
	fraction = 0
	cooldown = 0
	advance = false
	shock_time = -1
	delay_sound = -1
	auto_again = false
	contact_key = ""
	status = "READY"
	fx = Effects.new()
	add_child(fx)
	drone = Sentinel.new()
	add_child(drone)
	var ship = world.ship
	var forward := Basis(Vector3.UP,ship.rotation.y) if replay else Basis.IDENTITY
	var origin: Vector3 = ship.global_position+forward*Vector3(0,1.42,-32) if replay else STAGE_POSITION
	if not replay:
		origin.y = maxf(origin.y,origin.y-ship.clearance(origin)+8)
	drone.position = origin
	drone.basis = forward
	drone.rest_basis = forward
	center = origin
	impact_at = origin
	sync_view()

func duration_frames() -> int:
	return END_FRAME+100 if scenario==2 else END_FRAME

func cycle_speed() -> void:
	speed_index = (speed_index+1)%RATE.size()
	transport()

func transport() -> void:
	world.audio.beam_transport(paused if replay else false,RATE[speed_index] if replay else 1.0,world.chasing)

func cue(key: String) -> void:
	world.notices.commit("beam_"+key,"BEAM",0)
	transport()

func handle(key: int) -> bool:
	if not replay:
		if key==KEY_R and enabled and cooldown<0.0001 and not world.training.duel:
			reset()
			return true
		return false
	match key:
		KEY_F3, KEY_F1:
			world.set_view(not world.chasing if key==KEY_F3 else false)
		KEY_SPACE:
			paused = not paused
		KEY_PERIOD:
			paused = true
			advance = true
		KEY_S:
			cycle_speed()
		KEY_R:
			paused = false
			reset()
		KEY_Z:
			zoom = 0.57 if zoom==1.0 else 1.0
		KEY_LEFT,KEY_RIGHT:
			angle += 0.22 if key==KEY_RIGHT else -0.22
		_:
			if key>=KEY_1 and key<KEY_1+POINTS.size():
				scenario = key-KEY_1
				paused = false
				reset()
			else:
				return false
	transport()
	sync_view()
	return true

func sync_view() -> void:
	if not is_instance_valid(drone):
		return
	var camera: Camera3D = world.camera
	if replay and world.chasing:
		var at := center
		if not drone.exploded:
			# Lag slightly behind the initial hit, then follow a falling target.
			at = drone.position-(drone.position-center).limit_length(2.0)*0.55
			if zoom<1.0:
				at = at.lerp(impact_at if not contact_key.is_empty() else drone.pieces[POINTS[scenario]].global_position,0.65)
		var dist := zoom*(13.0 if not drone.exploded else 13.0+7.0*smoothstep(0.0,0.66,shock_time))
		var side := Vector3(sin(0.89+angle),0.19,cos(0.89+angle))
		camera.global_position = at+side*dist
		camera.look_at(at,Vector3.UP)
	fx.draw_view(camera,not world.chasing)

func tick(dt: float) -> void:
	if not is_instance_valid(drone):
		return
	if replay:
		if not paused:
			fraction += dt*RATE[speed_index]
		if advance:
			step(DT)
			advance = false
		while fraction>=DT-0.000001:
			fraction -= DT
			step(DT)
	else:
		step(dt)
	sync_view()

func step(dt: float) -> void:
	if replay and frame>=duration_frames():
		reset()
	frame += 1
	fx.step(dt,world.ship.get_rid())
	if not drone.exploded:
		drone.animate(frame*DT,dt)
		for suffix in ["L","R"]:
			var jet: Node3D = drone.pieces["DRIVE_"+suffix]
			var on: bool = not drone.disabled.get("CORE",false) and not drone.disabled.get(jet.name,false)
			fx.nozzle(jet,on,frame*DT)
	if cooldown>0:
		var old := cooldown
		cooldown = maxf(0.0,cooldown-dt)
		if old>3.74 and cooldown<=3.74:
			cue("vent")
		if old>0.66 and cooldown<=0.66:
			cue("charge")
	if replay and frame==1:
		status = "CHARGING"
		cue("charge")
	if replay and frame==FIRE_FRAME:
		fire(drone.pieces[POINTS[scenario]].global_position)
	if request and enabled:
		request = false
		var pixel: Vector2 = world.aiming_pixel()
		if not world.chasing and world.right_started_usec<0 and is_instance_valid(world.locked_target):
			fire(world.spread_point(world.lock_point),true)
		elif not world.chasing and world.right_started_usec<0 and world.auto_lock:
			fire(world.ship.to_global(world.eye_point)-world.ship.global_basis.z*525.0)
		elif not world.chasing and world.right_started_usec<0 and world.get_viewport().get_visible_rect().has_point(pixel) and not world.cockpit.screen_covered(world.camera,pixel,5):
			var eye: Vector3 = world.camera.project_ray_origin(pixel)
			var ray: Vector3 = world.camera.project_ray_normal(pixel)
			var distance := 525.0
			for t in drone.trace(eye,eye+ray*distance,0.0).values():
				distance = minf(distance,t)
			for missile in world.training.targets:
				if missile.visible:
					var offset: Vector3 = missile.global_position-eye
					if offset.dot(ray)>0 and offset.cross(ray).length()<world.training.target_size():
						distance = minf(distance,offset.dot(ray))
			fire(eye+ray*distance)
	update_damage(dt)
	if not drone.exploded and not drone.landed and drone.velocity.y<0:
		var foot: Vector3 = drone.position-Vector3.UP*4.55
		if world.ship.clearance(foot)<0:
			drone.landed = true
			status = "CRASH"
			fx.burst(foot,false)
			cue("break")
	if shock_time>=0:
		shock_time += dt
		if shock_time>=0.37 and not auto_again:
			auto_again = true
			fx.burst(center+Vector3(2,-1.2,-0.2),false)
	if delay_sound>=0:
		delay_sound -= dt
		if delay_sound<0:
			cue("blast")

func fire(point: Vector3, locked:=false) -> bool:
	if not enabled or cooldown>0.0001:
		return false
	var muzzle: Vector3 = world.ship.to_global(Vector3(1.77,-0.71,-2.29))
	if world.ship.has_method("muzzle"): muzzle=world.ship.muzzle("BEAM")
	var axis := muzzle.direction_to(point)
	if axis.length_squared()<0.5:
		return false
	var end := muzzle+axis*(maxf(525.0,muzzle.distance_to(point)+20.0) if locked else 525.0)
	var wall: Dictionary = world.training.occlusion(muzzle,end,world.ship.get_rid())
	end = wall.get("position",end)
	if muzzle.distance_to(end)<0.1:
		return false
	var battery_mode: bool = not replay and world.get("mk2")==true
	if battery_mode and not world.ship.plant.fire_beam():
		return false
	var result := drone.trace(muzzle,end,WIDTH)
	var direct := drone.trace(muzzle,end,WIDTH*0.18)
	fx.fire(muzzle,end)
	cooldown = 0.0 if battery_mode else CHARGE
	contact_key = ""
	cue("pulse")
	status = "DISCHARGE"
	var missile_count: int = world.training.intercept_beam(muzzle,end,WIDTH)
	if missile_count>0:
		status = "INTERCEPT"
	if result.is_empty():
		if not wall.is_empty():
			fx.impact(end,axis)
		return true
	var best := INF
	for key in result:
		var part: Node3D = drone.pieces[key]
		var relative := part.global_position-muzzle
		var center_distance := relative.cross(axis).length()
		if center_distance<best:
			best = center_distance
			contact_key = key
			impact_at = muzzle+axis*(result[key]+0.82)
		var first := drone.burns.size()
		drone.bore(key,muzzle,axis,WIDTH)
		# A graze across peripheral armour does not count as a core penetration.
		var failed: bool = direct.has(key) and (key!="CORE" or center_distance<1.08)
		var fatal: bool = key=="CORE" and failed
		wounds.append({"key":key,"materials":drone.burns.slice(first),"age":0.0,
			"fatal":fatal,"failed":failed,"at":part.to_local(muzzle+axis*(result[key]+0.82))})
	# A pulse can overlap several sections, but transfers momentum only once.
	drone.apply_hit_impulse(axis*HIT_IMPULSE,impact_at)
	hits += 1
	status = "MELT"
	cue("cut")
	fx.impact(impact_at,axis)
	return true

func gun_contact(a: Vector3, b: Vector3) -> bool:
	if drone.exploded or a.is_equal_approx(b) or Geometry3D.get_closest_point_to_segment(drone.position,a,b).distance_to(drone.position)>7.0:
		return false
	var hits: Dictionary = drone.trace(a,b,0.08)
	if hits.is_empty():
		return false
	var key: String = hits.find_key(hits.values().min())
	var point: Vector3 = a+a.direction_to(b)*hits[key]
	fx.sparks(point,14,5.0,0.25)
	gun_hits[key] = gun_hits.get(key,0)+1
	if gun_hits[key] >= (14 if key=="CORE" else 6):
		if key=="CORE":
			explode()
		elif key in ["OPTICS","PLATE"]:
			drone.disable(key)
		else:
			separate(key,false)
	return true

func update_damage(dt: float) -> void:
	for wound in wounds:
		var age: float = wound.age
		wound.age += dt
		var t: float = wound.age
		if age>=3.0:
			continue
		for m in wound.materials:
			m.set_shader_parameter("age",t)
		if drone.exploded:
			continue
		var key: String = wound.key
		var part: Node3D = drone.pieces[key]
		var spot := part.to_global(wound.at)
		if key==contact_key:
			impact_at = spot
		if age<0.24 and t>=0.24:
			if wound.failed:
				drone.disable(key)
			if key==contact_key:
				status = "OFFLINE" if wound.failed else "SCAR"
			fx.sparks(spot,46,7,0.68)
		if age<0.49 and t>=0.49:
			if wound.fatal:
				fx.burst(spot,false)
				cue("break")
				status = "BREACH"
			elif wound.failed and key not in ["CORE","OPTICS","PLATE"]:
				separate(key,false)
				fx.sparks(spot,58,9,0.71)
				cue("break")
				if key==contact_key:
					status = "SEPARATED"
		if wound.fatal and age<0.81 and t>=0.81:
			status = "CRITICAL"
			fx.glow(spot,7.9,0.49,fx.FIRE,2.4)
			fx.sparks(spot,75,10,0.64)
		if wound.fatal and age<1.20 and t>=1.20:
			explode()
		if t<1.6 and frame%7==0:
			fx.cloud(spot,1.25,1.52,Vector3(0.49,2.2,0),0.11)

func separate(key: String, major: bool) -> void:
	if drone.released.has(key):
		return
	var p: Node3D = drone.pieces[key]
	var out := (p.global_position-drone.global_position+fx.unit()*0.72).normalized()
	drone.released[key] = true
	drone.disable(key)
	fx.detach(p,drone.velocity+out*(fx.random.randf_range(7,17) if major else 3.3),fx.unit()*(4.7 if major else 2.7))

func explode() -> void:
	center = drone.global_position
	drone.exploded = true
	shock_time = 0.0
	status = "DESTROYED"
	fx.burst(center,true)
	fx.break_up(center)
	for key in drone.pieces:
		separate(key,true)
	var to_ship: Vector3 = world.ship.global_position-center
	delay_sound = to_ship.length()/343.0
	if not replay and not world.ship.freeze and to_ship.length()<38.0:
		var j: Vector3 = to_ship.normalized()*(1.0-to_ship.length()/38.0)*world.ship.mass*5.5
		world.ship.apply_impulse(j,world.ship.global_basis.x*0.64)
