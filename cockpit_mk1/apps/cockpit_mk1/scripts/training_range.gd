extends Node3D

signal phase_changed(phase: String)
const TRACK_STEP := 0.1
const DISPLAY_STEP := TRACK_STEP
const LOCK_SECONDS := 2.0
const SHOT_STEP := 0.054
const TARGET_SIZE := 2.1
const TARGET_MASS := 45.0
const BLAST_IMPULSE_MULTIPLIER := 10.0

class TrainingRound:
	var mesh: MeshInstance3D
	var velocity := Vector3.ZERO
	var expires := 0.0

var enabled := false
var interval := 10.0
var follow_speed := 24.0
var phase := "OFF"
var time := 0.0
var next_launch := 0.0
var next_scan := 0.0
var last_scan := -1.0
var next_shot := 0.0
var hits := 0
var misses := 0
var revision := 0
var observed_positions: Array[Vector3] = []
var presented_positions: Array[Vector3] = []
var next_display := 0.0
var last_display := -1.0
var ir_material: StandardMaterial3D
var lock_sources: Array[Vector3] = []
var targets: Array[MeshInstance3D] = []
var velocities: Array[Vector3] = [Vector3.ZERO,Vector3.ZERO]
var accelerations: Array[Vector3] = [Vector3.ZERO,Vector3.ZERO]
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
		20:
			enabled = not enabled
			observed_positions.clear()
			presented_positions.clear()
			lock_sources.clear()
			for target in targets:
				target.hide()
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
				set_phase("LOCK")
			else:
				set_phase("OFF")
		21: interval = maxf(4,interval-1)
		22: interval = minf(30,interval+1)
		23: follow_speed = maxf(8,follow_speed-4)
		24: follow_speed = minf(60,follow_speed+4)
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
		"active":active_targets(),"hits":hits,"misses":misses,"version":revision}

func tick(dt: float, ship: RigidBody3D, eye: Vector3, powered: bool) -> void:
	time += dt
	if not enabled:
		return
	if not powered:
		command(20)
		return
	var ship_position := ship.global_position
	if active_targets() < targets.size() and time>=next_launch-LOCK_SECONDS:
		if active_targets()==0:
			set_phase("LOCK")
			if lock_sources.is_empty():
				for idx in targets.size():
					lock_sources.append(launch_origin(ship_position,idx))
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
		presented_positions.assign(observed_positions)

func update_targets(ship: RigidBody3D, dt: float) -> void:
	var ship_position := ship.global_position
	for idx in targets.size():
		var target := targets[idx]
		if not target.visible:
			continue
		var offset := ship_position-target.global_position
		# Arcade motion uses finite acceleration. The velocity carries
		# between frames so a change of direction produces a visible arc.
		var requested := offset.normalized()*follow_speed
		var acceleration := ((requested-velocities[idx])*2.4).limit_length(11.0)
		accelerations[idx] = acceleration
		velocities[idx] += acceleration*dt
		var up := velocities[idx].normalized()
		var next := target.global_position+velocities[idx]*dt
		# Sweep the missile nose and body against actual scene collision shapes.
		var query := PhysicsRayQueryParameters3D.create(target.global_position-up*1.05,next+up*1.95,1)
		query.hit_from_inside = true
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if not hit.is_empty():
			if hit.collider is RigidBody3D:
				var body: RigidBody3D = hit.collider
				var contact_offset: Vector3 = hit.position-body.global_position
				var relative := velocities[idx]-body.linear_velocity-body.angular_velocity.cross(contact_offset)
				var normal: Vector3 = hit.normal if not hit.normal.is_zero_approx() else -up
				var closing := maxf(0.0,-relative.dot(normal))
				var impulse := -normal*closing*(TARGET_MASS*body.mass/(TARGET_MASS+body.mass))*BLAST_IMPULSE_MULTIPLIER
				body.apply_impulse(impulse,contact_offset)
			target.hide()
			misses += 1
			revision += 1
			continue
		target.global_position = next
		orient_target(target,up)
		var sideways := acceleration-up*acceleration.dot(up)
		animate_exhaust(idx,target.global_basis.inverse()*sideways,acceleration.dot(up))

func orient_target(target: Node3D, up: Vector3) -> void:
	if up.is_zero_approx():
		return
	var reference := Vector3.RIGHT if absf(up.y)>0.985 else Vector3.UP
	var right := up.cross(reference).normalized()
	target.global_basis = Basis(right,up,right.cross(up))

func animate_exhaust(idx: int, correction: Vector3, forward_thrust: float) -> void:
	var stretch := 1.02+0.27*sin(time*41.0+idx*1.9)+0.055*maxf(0,forward_thrust)
	exhausts[idx].scale = Vector3(1,stretch,1)
	exhausts[idx].position.y = -0.85*stretch
	var plume := correction_plumes[idx]
	plume.visible = correction.length_squared()>0.45
	if plume.visible:
		var up := correction.normalized()
		var reference := Vector3.UP if absf(up.y)<0.985 else Vector3.RIGHT
		var right := up.cross(reference).normalized()
		plume.basis = Basis(right,up,right.cross(up)).scaled_local(Vector3(1,0.55+correction.length()*0.17,1))
		plume.position = Vector3.DOWN*0.38-up*(0.43+correction.length()*0.065)

func launch_origin(ship_position: Vector3, slot: int) -> Vector3:
	var axis_z := -100.0 if ship_position.z > -105.0 else -258.0
	return Vector3(-17.0 if slot==0 else 17.0,maxf(11.0,ship_position.y+6.0),axis_z-slot*18.0)

func launch(ship_position: Vector3) -> void:
	for idx in targets.size():
		var target := targets[idx]
		if not target.visible:
			target.global_position = lock_sources[idx] if lock_sources.size()==targets.size() else launch_origin(ship_position,idx)
			var heading := (ship_position-target.global_position).normalized()
			var direction := heading.rotated(Vector3.UP,-0.28 if idx==0 else 0.28)
			velocities[idx] = direction * follow_speed * 0.45
			accelerations[idx] = Vector3.ZERO
			orient_target(target,direction)
			target.show()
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
	for target in targets:
		target.material_override = finish
		for part in target.find_children("*","MeshInstance3D",true,false):
			part.material_override = finish

func observe(eye: Vector3, self_rid: RID) -> void:
	last_scan = time
	observed_positions.clear()
	for target in targets:
		var position := target.global_position
		if target.visible and eye.distance_to(position)<=525.0 and occlusion(eye,position,self_rid).is_empty():
			observed_positions.append(position)

func fire(origin: Vector3, direction: Vector3, muzzle: Vector3) -> bool:
	if not enabled or time < next_shot-0.0001:
		return false
	for round in rounds:
		if round.mesh.visible:
			continue
		next_shot = time+SHOT_STEP
		var ray := (origin+direction.normalized()*105.0-muzzle).normalized()
		round.velocity = ray*260.0
		round.expires = time+1.28
		round.mesh.global_position = muzzle
		round.mesh.look_at(muzzle+ray,Vector3.UP if absf(ray.y)<0.985 else Vector3.RIGHT)
		round.mesh.show()
		muzzle_flash.global_position = muzzle+ray*0.34
		muzzle_flash.show()
		flash_until = time+0.027
		return true
	return false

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
			if distance<nearest_distance and point.distance_squared_to(center)<TARGET_SIZE*TARGET_SIZE:
				nearest = idx
				nearest_distance = distance
		if nearest>=0:
			targets[nearest].hide()
			round.mesh.hide()
			hits += 1
			revision += 1
		elif not obstacle.is_empty():
			round.mesh.hide()
		else:
			round.mesh.global_position = to
