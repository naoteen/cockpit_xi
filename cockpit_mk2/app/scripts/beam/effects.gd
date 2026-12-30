extends Node3D

# All effects are driven by local simulation time. No wall-clock tween, timer or
# shader TIME is involved in the destruction sequence.
const FIRE := Vector3(1.0,0.41,0.045)
const GREEN := Vector3(0.09,1.0,0.68)
const WEATHER = preload("res://assets/field/weather.png")
var random := RandomNumberGenerator.new()
var particles := []
var armatures := []
var shaft := MeshInstance3D.new()
var beam := ShaderMaterial.new()
var hostile := false
var shot_time := -1.0
var origin := Vector3.ZERO
var end := Vector3.ZERO
var light := OmniLight3D.new()
var energy := 0.0
var quad := QuadMesh.new()
var jets := {}

func _ready() -> void:
	random.seed = 72531
	beam.shader = preload("res://scripts/beam/pulse.gdshader")
	shaft.mesh = quad
	shaft.material_override = beam
	shaft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shaft)
	shaft.hide()
	light.hide()
	add_child(light)

func flash(at: Vector3, color: Color, strength: float, reach: float) -> void:
	light.position = at
	light.light_color = color
	energy = strength
	light.omni_range = reach
	light.show()

func fire(a: Vector3,b: Vector3) -> void:
	origin = a
	end = b
	shot_time = 0.0
	beam.set_shader_parameter("shoot_distance",a.distance_to(b))
	shaft.show()
	glow(a,3.9,0.22,FIRE if hostile else GREEN,1.2)
	flash(a,Color("ff5129") if hostile else Color("29ffc3"),4.0,8)

func draw_view(camera: Camera3D,inside: bool) -> void:
	if not shaft.visible:
		return
	var y := origin.direction_to(end)
	var x := y.cross(camera.global_position-origin)
	if x.length_squared()<0.00001:
		x = y.cross(Vector3.UP if absf(y.y)<0.95 else Vector3.RIGHT)
	x = x.normalized()
	# White core is 1.8 m across in the outer view. Suppress near-field glare in the canopy.
	var width := 1.8 if inside else 9.2
	if hostile:
		width = 0.38 if inside else 2.6
	shaft.global_transform = Transform3D(Basis(x*width,y*origin.distance_to(end),x.cross(y)),(origin+end)*0.5)
	beam.set_shader_parameter("progress",shot_time/0.18)
	beam.set_shader_parameter("inside",inside)

func sprite(at: Vector3, size: float, mat: ShaderMaterial, life: float, kind: String, motion := Vector3.ZERO) -> Dictionary:
	var obj := MeshInstance3D.new()
	obj.mesh = quad
	obj.material_override = mat
	obj.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	obj.extra_cull_margin = 6
	add_child(obj)
	obj.position = at
	obj.scale = Vector3.ONE*size
	var item := {"node":obj,"mat":mat,"age":0.0,"life":life,"size":size,"kind":kind,"v":motion}
	particles.append(item)
	return item

func glow(at: Vector3, size: float, life: float, color: Vector3, power: float, ring := false) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://scripts/beam/flare.gdshader")
	mat.set_shader_parameter("tint",color)
	mat.set_shader_parameter("power",power)
	mat.set_shader_parameter("ring",float(ring))
	var item := sprite(at,size,mat,life,"ring" if ring else "glow")
	item.gain = power
	if ring:
		item.node.scale = Vector3.ONE*0.01

func cloud(at: Vector3, size: float, life: float, speed: Vector3, heat: float) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://scripts/beam/smoke.gdshader")
	mat.set_shader_parameter("noise_map",WEATHER)
	mat.set_shader_parameter("seed",random.randf())
	mat.set_shader_parameter("heat",heat)
	var puff := sprite(at,size,mat,life,"cloud",speed)
	puff.node.scale = Vector3.ONE*0.12

func unit() -> Vector3:
	var v := Vector3(random.randfn(),random.randfn(),random.randfn())
	return v.normalized()

func sparks(at: Vector3, count: int, speed: float, life: float, direction := Vector3.ZERO) -> void:
	var fountain := MultiMeshInstance3D.new()
	var bundle := MultiMesh.new()
	bundle.transform_format = MultiMesh.TRANSFORM_3D
	bundle.use_custom_data = true
	bundle.instance_count = count
	bundle.mesh = quad
	for i in count:
		var v := (unit()+direction)*random.randf_range(0.12,speed)
		bundle.set_instance_transform(i,Transform3D.IDENTITY)
		bundle.set_instance_custom_data(i,Color(v.x,v.y,v.z,random.randf_range(life*0.27,life)))
	fountain.multimesh = bundle
	fountain.extra_cull_margin = 54
	fountain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := ShaderMaterial.new()
	material.shader = preload("res://scripts/beam/droplets.gdshader")
	fountain.material_override = material
	add_child(fountain)
	fountain.position = at
	particles.append({"node":fountain,"mat":material,"kind":"sparks","life":life,"age":0.0})

func impact(at: Vector3, axis: Vector3) -> void:
	glow(at,5.4,0.39,FIRE,1.75)
	sparks(at,123,12.8,0.83,-axis*0.42)
	sparks(at,47,6.2,1.11,Vector3.DOWN*0.44)
	flash(at,Color("ffb225"),6.0,8.5)
	for i in 4:
		cloud(at+unit()*0.48,1.4,1.07,unit()+Vector3.UP*1.7,0.74)

func burst(at: Vector3, major: bool) -> void:
	var power := 1.0 if major else 0.34
	flash(at,Color("ff9134"),16*power,38*power)
	glow(at,22*power,0.48,FIRE,2.0)
	glow(at,14*power,0.22,Vector3(1,0.92,0.68),3.8)
	glow(at,33*power,0.47,Vector3(1,0.7,0.39),0.54,true)
	sparks(at,296 if major else 76,32*power,1.1)
	for i in (28 if major else 8):
		var d := unit()
		cloud(at+d*power,random.randf_range(4.6,10.5)*power,random.randf_range(1.0,2.44),
			d*random.randf_range(2.1,9.2)*power+Vector3.UP*2.1,random.randf_range(0.77,1.6))

# Integrate in the same clock as the target. Terrain and buildings can stop
# tumbling wreckage even while stepping a paused replay one frame at a time.
func detach(part: Node3D,v: Vector3,spin: Vector3) -> void:
	part.reparent(self,true)
	armatures.append({"node":part,"v":v,"w":spin,"age":0.0,"sleep":false})

func break_up(at: Vector3) -> void:
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color("39404a")
	metal.metallic = 0.67
	var shape := BoxMesh.new()
	shape.material = metal
	for n in 36:
		var fleck := MeshInstance3D.new()
		fleck.mesh = shape
		add_child(fleck)
		fleck.position = at+unit()
		var s := random.randf_range(0.13,0.56)
		fleck.scale = Vector3(s,0.18*s,s*random.randf_range(0.44,2.2))
		armatures.append({"node":fleck,"v":unit()*random.randf_range(6,23),"w":unit()*7.1,"age":0.0,"sleep":false})

func step(dt: float, exclude: RID) -> void:
	if shot_time>=0.0:
		shot_time += dt
		if shot_time>=0.18:
			shaft.hide()
			shot_time = -1
	energy *= exp(-dt*9.0)
	light.light_energy = energy
	light.visible = energy>0.025
	for k in range(particles.size()-1,-1,-1):
		var part: Dictionary = particles[k]
		part.age += dt
		var t: float = part.age/part.life
		if t>=1.0:
			part.node.queue_free()
			particles.remove_at(k)
			continue
		match part.kind:
			"cloud":
				part.node.position += (part.v*exp(-part.age*1.6)+Vector3.UP*part.age)*dt
				part.node.scale = Vector3.ONE*(0.15+part.size*(1.0-exp(-t*3.8)))
				part.mat.set_shader_parameter("age",t)
			"glow","ring":
				part.mat.set_shader_parameter("power",part.gain*(1.0-t)*(1.0-t))
				if part.kind=="ring":
					part.node.scale = Vector3.ONE*part.size*sqrt(t)
			"sparks":
				part.mat.set_shader_parameter("elapsed",part.age)
	for piece in armatures:
		if piece.sleep:
			continue
		var body: Node3D = piece.node
		piece.age += dt
		piece.v.y -= 9.81*dt
		var next: Vector3 = body.global_position+piece.v*dt
		var ray := PhysicsRayQueryParameters3D.create(body.global_position,next,1,[exclude])
		var hit := get_world_3d().direct_space_state.intersect_ray(ray)
		if not hit.is_empty():
			piece.v = piece.v.bounce(hit.normal)*0.32
			piece.w *= 0.45
			next = hit.position+hit.normal*0.12
			piece.sleep = piece.v.length()<1.0
		body.global_position = next
		body.rotate(piece.w.normalized(),piece.w.length()*dt)
		if piece.age>7.5:
			body.hide()
			piece.sleep = true

func nozzle(jet: Node3D, active: bool, time: float) -> void:
	if not jets.has(jet):
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://scripts/beam/flare.gdshader")
		mat.set_shader_parameter("tint",Vector3(0.08,0.65,0.96))
		var obj := MeshInstance3D.new()
		obj.mesh = quad
		obj.material_override = mat
		obj.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(obj)
		obj.scale = Vector3(1.52,2.16,1.0)
		jets[jet] = obj
	var light_cone: MeshInstance3D = jets[jet]
	light_cone.visible = active
	if active:
		light_cone.position = jet.to_global(Vector3.DOWN*1.68)
		light_cone.material_override.set_shader_parameter("power",1.35+0.16*sin(time*62.0))
