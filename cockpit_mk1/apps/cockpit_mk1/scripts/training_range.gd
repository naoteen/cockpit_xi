extends Node3D

signal phase_changed(phase: String)
const TRACK_STEP := 0.1
const DISPLAY_STEP := TRACK_STEP
const LOCK_SECONDS := 2.0
const SHOT_STEP := 0.054
# Fixed visual fixtures for the AR range. Each pair faces back along the strip.
const STATIONS := [Vector3(-17,0,-100),Vector3(17,0,-118),Vector3(-20,0,-217),Vector3(20,0,-231)]
const RAIL_HEIGHT := 2.65
const RISE_TIME := 1.30
const TARGET_SIZE := 2.1
const TARGET_MASS := 45.0
const BLAST_IMPULSE_MULTIPLIER := 10.0

class TrainingRound:
	var mesh: MeshInstance3D
	var velocity := Vector3.ZERO
	var expires := 0.0

const Opponent = preload("res://scripts/beam/opponent.gd")
var opponent: Opponent
var beam
var duel := false
var enabled := false
var interval := 10.0
var follow_speed := 52.0
var phase := "OFF"
var time := 0.0
var next_launch := 0.0
var next_scan := 0.0
var last_scan := -1.0
var next_shot := 0.0
var hits := 0
var misses := 0
var revision := 0
var observed_positions: Dictionary = {}
var presented_targets: Dictionary = {}
var presented_positions: Array[Vector3] = []
var next_display := 0.0
var last_display := -1.0
var ir_material: StandardMaterial3D
var lock_sources: Array[Vector3] = []
var targets: Array[MeshInstance3D] = []
var velocities: Array[Vector3] = [Vector3.ZERO,Vector3.ZERO]
var accelerations: Array[Vector3] = [Vector3.ZERO,Vector3.ZERO]
var launchers: Array[Node3D] = []
var mounted: Array[MeshInstance3D] = []
var locked_slots: Array[int] = [-1,-1]
var trails: Array[CPUParticles3D] = []
var launch_axes: Array[Vector3] = [Vector3.UP,Vector3.UP]
var flight_age: Array[float] = [RISE_TIME,RISE_TIME]
var exhausts: Array[MeshInstance3D] = []
var correction_plumes: Array[MeshInstance3D] = []
var rounds: Array[TrainingRound] = []
var muzzle_flash: MeshInstance3D
var flash_until := 0.0

func material(color: Color, luminous := false) -> StandardMaterial3D:
	var result := StandardMaterial3D.new()
	result.albedo_color = color
	result.roughness = 0.44
	if luminous:
		result.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return result

func cylinder(top: float, bottom: float, height: float, surface: Material) -> CylinderMesh:
	var result := CylinderMesh.new()
	result.top_radius = top
	result.bottom_radius = bottom
	result.height = height
	result.radial_segments = 10
	result.rings = 1
	result.material = surface
	return result

func visual(parent: Node3D, mesh: Mesh, at := Vector3.ZERO) -> MeshInstance3D:
	var result := MeshInstance3D.new()
	result.mesh = mesh
	result.position = at
	result.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(result)
	return result

func block(parent: Node3D, at: Vector3, dimensions: Vector3, surface: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	mesh.material = surface
	visual(parent,mesh,at)

func build_launcher(site: Vector3, dark: Material, metal: Material, stripe: Material) -> void:
	var base := Node3D.new()
	add_child(base)
	base.position = site
	base.hide()
	launchers.append(base)
	block(base,Vector3.UP*0.2,Vector3(3.7,0.4,4.6),dark)
	block(base,Vector3.UP*0.47,Vector3(3.3,0.14,4.2),stripe)
	visual(base,cylinder(1.3,1.5,0.55,dark),Vector3.UP*0.8)
	var rail := Node3D.new()
	base.add_child(rail)
	rail.position.y = RAIL_HEIGHT
	orient_target(rail,Vector3(-signf(site.x)*0.13,0.86,0.5).normalized())
	for side in [-1,1]:
		block(base,Vector3(side*1.05,1.68,0),Vector3(0.42,1.4,1.04),metal)
		block(rail,Vector3(side*0.87,0,0),Vector3(0.22,4.16,0.38),dark)
		block(rail,Vector3(side*0.87,1.74,0),Vector3(0.24,0.26,0.40),stripe)
	# Show the round on its rail during LOCK, without making it a live target.
	var loaded := targets[0].duplicate() as MeshInstance3D
	rail.add_child(loaded)
	loaded.transform = Transform3D.IDENTITY
	loaded.get_node("Nozzle").hide()
	loaded.hide()
	mounted.append(loaded)

func make_trail() -> CPUParticles3D:
	var mist := CPUParticles3D.new()
	mist.emitting = false
	mist.local_coords = false
	mist.amount = 84
	mist.lifetime = 1.25
	mist.direction = Vector3.UP
	mist.spread = 48
	mist.initial_velocity_min = 0.25
	mist.initial_velocity_max = 0.75
	mist.gravity = Vector3(0.32,0.42,0)
	mist.scale_amount_min = 0.82
	mist.scale_amount_max = 1.18
	var sizes := Curve.new()
	sizes.add_point(Vector2(0,0.26))
	sizes.add_point(Vector2(1,1))
	mist.scale_amount_curve = sizes
	var falloff := Gradient.new()
	falloff.colors = PackedColorArray([Color(0.95,0.90,0.81,0.54),Color(0.69,0.76,0.84,0)])
	mist.color_ramp = falloff
	var puff := GradientTexture2D.new()
	puff.fill = GradientTexture2D.FILL_RADIAL
	puff.fill_from = Vector2(0.5,0.5)
	puff.fill_to = Vector2(1,0.5)
	puff.gradient = Gradient.new()
	puff.gradient.colors = PackedColorArray([Color.WHITE,Color(1,1,1,0)])
	var smoke := material(Color.WHITE,true)
	smoke.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smoke.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	smoke.vertex_color_use_as_albedo = true
	smoke.albedo_texture = puff
	var quad := QuadMesh.new()
	quad.size = Vector2(3.6,3.6)
	quad.material = smoke
	mist.mesh = quad
	mist.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mist)
	return mist

func _ready() -> void:
	var metal := material(Color("b7b3a4"))
	var dark := material(Color("475760"))
	var accent := material(Color("a35d35"))
	var amber := material(Color("ffc06b"),true)
	var white := material(Color("fff4c9"),true)
	ir_material = material(Color("ffffff"),true)
	var hull := cylinder(0.43,0.46,2.1,metal)
	for idx in 2:
		var item := visual(self,hull)
		visual(item,cylinder(0.04,0.43,0.92,dark),Vector3.UP*1.49)
		visual(item,cylinder(0.46,0.47,0.20,accent),Vector3.UP*0.48)
		visual(item,cylinder(0.46,0.33,0.40,dark),Vector3.DOWN*1.23)
		var vane := BoxMesh.new()
		vane.size = Vector3(0.31,0.58,0.08)
		vane.material = dark
		for angle in [0,PI/2,PI,3*PI/2]:
			var ring := Basis(Vector3.UP,angle)
			var fin := visual(item,vane,ring*Vector3(0.56,-0.79,0))
			fin.basis = ring
		var nozzle := Node3D.new()
		nozzle.name = "Nozzle"
		nozzle.position.y = -1.43
		item.add_child(nozzle)
		var tail := visual(nozzle,cylinder(0.29,0.0,1.7,amber),Vector3.DOWN*0.85)
		visual(tail,cylinder(0.15,0.0,0.93,white),Vector3.UP*0.40)
		exhausts.append(tail)
		var correction := visual(item,cylinder(0.16,0.0,0.76,amber))
		correction.hide()
		correction_plumes.append(correction)
		item.hide()
		targets.append(item)
		trails.append(make_trail())
	for site in STATIONS:
		build_launcher(site,dark,metal,accent)
	var slug := BoxMesh.new()
	slug.size = Vector3(0.16,0.16,1.15)
	slug.material = white
	for idx in 32:
		var round := TrainingRound.new()
		round.mesh = visual(self,slug)
		round.mesh.hide()
		rounds.append(round)
	var burst := SphereMesh.new()
	burst.radius = 0.29
	burst.height = 0.58
	burst.radial_segments = 8
	burst.rings = 3
	burst.material = amber
	muzzle_flash = visual(self,burst)
	muzzle_flash.hide()

func command(index: int) -> void:
	match index:
		20,29:
			if index==29 and beam==null:
				return
			var start_duel := index==29 and not duel
			enabled = not enabled or start_duel
			if duel:
				opponent.hide()
				opponent.queue_free()
				opponent = null
			duel = start_duel
			if duel:
				if beam.drone.exploded or beam.drone.landed or not beam.drone.disabled.is_empty():
					var selected: bool = beam.enabled
					var remaining: float = beam.cooldown
					beam.reset()
					beam.select_weapon(selected)
					beam.cooldown = remaining
				opponent = Opponent.new()
				add_child(opponent)
				opponent.begin(self)
			observed_positions.clear()
			presented_positions.clear()
			presented_targets.clear()
			lock_sources.clear()
			for k in launchers.size():
				launchers[k].visible = enabled and not duel
				mounted[k].hide()
			flight_age.fill(RISE_TIME)
			locked_slots.fill(-1)
			for mist in trails:
				mist.emitting = false
				mist.hide()
			for target in targets:
				target.hide()
				target.scale = Vector3.ONE
			for round in rounds:
				round.mesh.hide()
			muzzle_flash.hide()
			if enabled:
				hits = 0
				misses = 0
				next_launch = time+LOCK_SECONDS
				next_scan = time
				next_display = time
				last_scan = -1.0
				last_display = -1.0
				next_shot = time
				set_phase("WAIT" if duel else "LOCK")
			else:
				set_phase("OFF")
		21: interval = maxf(4,interval-1)
		22: interval = minf(30,interval+1)
		23: follow_speed = maxf(8,follow_speed-4)
		24: follow_speed = minf(96,follow_speed+4)
	revision += 1

func set_phase(value: String) -> void:
	if value!=phase:
		phase = value
		if phase!="LOCK":
			lock_sources.clear()
		revision += 1
		phase_changed.emit(phase)

func active_targets() -> int:
	return int(targets[0].visible)+int(targets[1].visible)

func summary() -> Dictionary:
	return {"enabled":enabled,"phase":phase,"interval":interval,"speed":follow_speed,
		"duel":duel,"attack":opponent.action if duel else "",
		"active":active_targets(),"hits":hits,"misses":misses,"version":revision}

func tick(dt: float, ship: RigidBody3D, eye: Vector3, powered: bool) -> void:
	time += dt
	if not enabled:
		if powered:
			update_rounds(dt,ship.get_rid())
		else:
			for round in rounds: round.mesh.hide()
		if time>=flash_until: muzzle_flash.hide()
		return
	if not powered:
		command(20)
		return
	var ship_position := ship.global_position
	if duel:
		opponent.tick(dt,ship)
	elif active_targets() < targets.size() and time>=next_launch-LOCK_SECONDS:
		if active_targets()==0:
			set_phase("LOCK")
			if lock_sources.is_empty():
				for idx in targets.size():
					var slot := station(ship_position,idx)
					locked_slots[idx] = slot
					mounted[slot].show()
					lock_sources.append(mounted[slot].global_position)
		if time>=next_launch:
			launch(ship_position)
			next_launch = time+interval
	update_targets(ship,dt)
	update_rounds(dt,ship.get_rid())
	if phase=="LAUNCH" and active_targets()==0:
		set_phase("WAIT")
	if muzzle_flash.visible and time>=flash_until:
		muzzle_flash.hide()
	if time>=next_scan-0.0001:
		next_scan += TRACK_STEP
		observe(eye,ship.get_rid())
	if time>=next_display-0.0001:
		next_display += DISPLAY_STEP
		last_display = time
		presented_targets=observed_positions.duplicate()
		presented_positions.assign(presented_targets.values())

func air_launch(muzzle: Vector3, destination: Vector3) -> void:
	var axis := muzzle.direction_to(destination)
	var missile := targets[0]
	missile.global_position = muzzle
	orient_target(missile,axis)
	missile.scale = Vector3.ONE*0.45
	launch_axes[0] = axis
	velocities[0] = axis*minf(16.0,follow_speed)
	flight_age[0] = RISE_TIME
	missile.show()
	var mist := trails[0]
	mist.global_position = muzzle
	mist.show()
	mist.restart()
	mist.emitting = true
	set_phase("LAUNCH")

func target_size() -> float:
	return TARGET_SIZE*(0.45 if duel else 1.0)

func update_targets(ship: RigidBody3D, dt: float) -> void:
	var ship_position := ship.global_position
	for idx in targets.size():
		var target := targets[idx]
		if not target.visible:
			continue
		var offset := ship_position-target.global_position
		# Arcade loft: the rail sets the initial thrust direction. Fade into
		# the regular pursuit motion while retaining velocity between ticks.
		var blend := smoothstep(0.22,RISE_TIME,flight_age[idx])
		var direction := launch_axes[idx].lerp(offset.normalized(),blend).normalized()
		var prior := velocities[idx]
		var thrust := lerpf(44.0,86.0,blend)
		velocities[idx] = prior.move_toward(direction*follow_speed,thrust*dt)
		var acceleration := (velocities[idx]-prior)/dt
		accelerations[idx] = acceleration
		flight_age[idx] += dt
		var up := velocities[idx].normalized()
		var next := target.global_position+velocities[idx]*dt
		# Sweep the missile nose and body against actual scene collision shapes.
		var scale_factor := 0.45 if duel else 1.0
		var query := PhysicsRayQueryParameters3D.create(target.global_position-up*1.05*scale_factor,next+up*1.95*scale_factor,1)
		query.hit_from_inside = true
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if not hit.is_empty():
			if hit.collider is RigidBody3D and not hit.collider.freeze:
				var body: RigidBody3D = hit.collider
				var contact_offset: Vector3 = hit.position-body.global_position
				var relative := velocities[idx]-body.linear_velocity-body.angular_velocity.cross(contact_offset)
				var normal: Vector3 = hit.normal if not hit.normal.is_zero_approx() else -up
				var closing := maxf(0.0,-relative.dot(normal))
				var impulse := -normal*closing*(TARGET_MASS*body.mass/(TARGET_MASS+body.mass))*BLAST_IMPULSE_MULTIPLIER
				body.apply_impulse(impulse*(0.14 if duel else 1.0),contact_offset)
			if duel:
				if hit.collider==ship:
					opponent.fx.glow(hit.position,1.25,0.29,opponent.fx.FIRE,0.8)
				else:
					opponent.fx.burst(hit.position,false)
				beam.world.notices.commit("impact","D-07",0)
			target.hide()
			trails[idx].emitting = false
			misses += 1
			revision += 1
			continue
		target.global_position = next
		orient_target(target,up)
		target.scale = Vector3.ONE*scale_factor
		trails[idx].global_position = next-up*1.55*scale_factor
		var sideways := acceleration-up*acceleration.dot(up)
		animate_exhaust(idx,target.global_basis.inverse()*sideways,acceleration.dot(up))

func orient_target(target: Node3D, up: Vector3) -> void:
	if up.is_zero_approx():
		return
	var reference := Vector3.RIGHT if absf(up.y)>0.985 else Vector3.UP
	var right := up.cross(reference).normalized()
	target.global_basis = Basis(right,up,right.cross(up))

func animate_exhaust(idx: int, correction: Vector3, forward_thrust: float) -> void:
	var stretch := 1.02+0.27*sin(time*41.0+idx*1.9)+0.032*clampf(forward_thrust,0,52)
	exhausts[idx].scale = Vector3(1,stretch,1)
	exhausts[idx].position.y = -0.85*stretch
	correction = correction.limit_length(11.0)
	var plume := correction_plumes[idx]
	plume.visible = correction.length_squared()>0.45
	if plume.visible:
		var up := correction.normalized()
		var reference := Vector3.UP if absf(up.y)<0.985 else Vector3.RIGHT
		var right := up.cross(reference).normalized()
		plume.basis = Basis(right,up,right.cross(up)).scaled_local(Vector3(1,0.55+correction.length()*0.17,1))
		plume.position = Vector3.DOWN*0.38-up*(0.43+correction.length()*0.065)

func station(ship_position: Vector3, slot: int) -> int:
	return slot if ship_position.z > -105.0 else slot+2

func launch(ship_position: Vector3) -> void:
	for idx in targets.size():
		var target := targets[idx]
		if target.visible:
			continue
		# Crossing the sector boundary during LOCK must not move the launcher.
		var slot := locked_slots[idx] if locked_slots[idx]>=0 else station(ship_position,idx)
		locked_slots[idx] = -1
		var loaded := mounted[slot]
		target.global_transform = loaded.global_transform
		loaded.hide()
		launch_axes[idx] = target.global_basis.y
		flight_age[idx] = 0.0
		velocities[idx] = Vector3.ZERO
		accelerations[idx] = Vector3.ZERO
		target.show()
		var mist := trails[idx]
		mist.global_position = target.global_position-launch_axes[idx]*1.55
		mist.show()
		mist.restart()
		mist.emitting = true
	set_phase("LAUNCH")

func occlusion(from: Vector3, to: Vector3, self_rid: RID) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from,to,1,[self_rid])
	return get_world_3d().direct_space_state.intersect_ray(query)

func warning_sources() -> Array[Vector3]:
	var sources: Array[Vector3] = []
	if enabled:
		for target in targets:
			if target.visible:
				sources.append(target.global_position)
		sources.append_array(lock_sources)
	return sources

func set_infrared(value: bool) -> void:
	var finish: StandardMaterial3D = ir_material if value else null
	for target in targets+mounted:
		target.material_override = finish
		for part in target.find_children("*","MeshInstance3D",true,false):
			part.material_override = finish

func observe(eye: Vector3, self_rid: RID) -> void:
	last_scan = time
	observed_positions.clear()
	for target in targets:
		var position := target.global_position
		if target.visible and occlusion(eye,position,self_rid).is_empty():
			observed_positions[target]=position

func fire(origin: Vector3, direction: Vector3, muzzle: Vector3, locked:=false, distance:=0.0) -> bool:
	if time < next_shot-0.0001:
		return false
	for round in rounds:
		if round.mesh.visible:
			continue
		next_shot = time+SHOT_STEP
		var ray := direction.normalized() if locked else (origin+direction.normalized()*105.0-muzzle).normalized()
		round.velocity = ray*260.0
		round.expires = time+maxf(1.28,distance/260.0+0.1)
		round.mesh.global_position = muzzle
		round.mesh.look_at(muzzle+ray,Vector3.UP if absf(ray.y)<0.985 else Vector3.RIGHT)
		round.mesh.show()
		muzzle_flash.global_position = muzzle+ray*0.34
		muzzle_flash.show()
		flash_until = time+0.027
		return true
	return false

func intercept_beam(a: Vector3, b: Vector3, width: float) -> int:
	var count := 0
	if enabled:
		for k in targets.size():
			var item := targets[k]
			if not item.visible:
				continue
			var p := Geometry3D.get_closest_point_to_segment(item.global_position,a,b)
			if p.distance_to(item.global_position)<width+target_size():
				item.hide()
				trails[k].emitting = false
				hits += 1
				count += 1
				revision += 1
		if count and active_targets()==0:
			set_phase("WAIT")
	return count

func update_rounds(dt: float, self_rid: RID) -> void:
	for round in rounds:
		if not round.mesh.visible:
			continue
		if time>=round.expires:
			round.mesh.hide()
			continue
		var from := round.mesh.global_position
		var to := from+round.velocity*dt
		var obstacle := occlusion(from,to,self_rid)
		var end: Vector3 = obstacle.get("position",to)
		var nearest := -1
		var nearest_distance := INF
		for idx in targets.size():
			if not targets[idx].visible:
				continue
			var center := targets[idx].global_position
			var point := Geometry3D.get_closest_point_to_segment(center,from,end)
			var distance := point.distance_squared_to(from)
			if distance<nearest_distance and point.distance_squared_to(center)<target_size()*target_size():
				nearest = idx
				nearest_distance = distance
		var limit := end
		if duel and nearest>=0:
			limit = from+from.direction_to(end)*sqrt(nearest_distance)
		if beam!=null and is_instance_valid(beam.drone) and beam.gun_contact(from,limit):
			round.mesh.hide()
		elif nearest>=0:
			targets[nearest].hide()
			trails[nearest].emitting = false
			round.mesh.hide()
			hits += 1
			revision += 1
		elif not obstacle.is_empty():
			round.mesh.hide()
		else:
			round.mesh.global_position = to
