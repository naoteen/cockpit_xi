extends Node3D

# PAD A at (0,0,0), north is -Z. One lossless set of samples drives the GPU,
# the Jolt height field, the undercarriage and the AGL sensor.
const SURVEY = preload("res://assets/field/survey.png")
const WEATHER = preload("res://assets/field/weather.png")
const N := 1025
const CELL := 4.0
const SEA := -6.0
const TILE := 64
const SPAN := TILE*CELL
static var heights := PackedFloat32Array()
static var pixels := PackedByteArray()
static var ground_shape: HeightMapShape3D
static var stands := {}
var lamps := ShaderMaterial.new()
var water := ShaderMaterial.new()
var atmosphere := ShaderMaterial.new()
var trees := 0

static func read_samples() -> void:
	if ground_shape:
		return
	var image := SURVEY.get_image()
	assert(image.get_format()==Image.FORMAT_RGBA8 and image.get_width()==N)
	pixels = image.get_data()
	heights.resize(N*N)
	var scaled := PackedFloat32Array()
	scaled.resize(N*N)
	for k in N*N:
		heights[k] = (pixels[k*4]*256+pixels[k*4+1])/128.0-32.0
		scaled[k] = heights[k]/CELL
	ground_shape = HeightMapShape3D.new()
	ground_shape.map_width = N
	ground_shape.map_depth = N
	ground_shape.map_data = scaled

static func bed(x: float, z: float) -> float:
	var u := x/CELL+512.0
	var v := z/CELL+512.0
	if u<0 or v<0 or u>=N-1 or v>=N-1:
		return -28.0
	var k := int(v)*N+int(u)
	u -= int(u)
	v -= int(v)
	# Sample the same triangle diagonal as the collision mesh.
	if u+v<=1.0:
		return heights[k]*(1.0-u-v)+heights[k+1]*u+heights[k+N]*v
	return heights[k+N+1]*(u+v-1.0)+heights[k+1]*(1.0-v)+heights[k+N]*(1.0-u)

func surface(point: Vector3) -> float:
	return maxf(SEA,bed(point.x,point.z))

func configure_ground(floor_box: CollisionShape3D) -> void:
	# The original continuous contact plane now sits at mean sea level.
	floor_box.position.y = SEA-0.5
	var terrain := CollisionShape3D.new()
	terrain.name = "Island"
	terrain.shape = ground_shape
	terrain.scale = Vector3.ONE*CELL
	floor_box.get_parent().add_child(terrain)

func paint_sky(style: int, sun: DirectionalLight3D) -> void:
	var horizon := Color(["b2c8d4","ebb698","536383"][style])
	var tint := Color(["fff4d3","ffa362","819ecc"][style])
	var light: float = [1.0,0.68,0.23][style]
	for m in [atmosphere,water]:
		m.set_shader_parameter("sunlight",sun.basis.z)
		m.set_shader_parameter("sun_tint",Vector3(tint.r,tint.g,tint.b)*[1.0,1.0,0.22][style])
		m.set_shader_parameter("horizon",Vector3(horizon.r,horizon.g,horizon.b))
	water.set_shader_parameter("intensity",light)
	lamps.set_shader_parameter("power",[0.12,1.1,1.32][style])
	for key in ["zenith","cloud_dark","cloud_light"]:
		var tones := {"zenith":["26547f","243357","0a1329"],"cloud_dark":["697f93","503f55","26334a"],
			"cloud_light":["fffdef","f0b18a","657799"]}
		var color := Color(tones[key][style])
		atmosphere.set_shader_parameter(key,Vector3(color.r,color.g,color.b))

func _ready() -> void:
	read_samples()
	name = "Coast"
	lamps.shader = preload("res://scripts/field/beacon.gdshader")
	atmosphere.shader = preload("res://scripts/field/sky.gdshader")
	atmosphere.set_shader_parameter("weather",WEATHER)
	var land := ShaderMaterial.new()
	land.shader = preload("res://scripts/field/land.gdshader")
	water.shader = preload("res://scripts/field/water.gdshader")
	for m in [land,water]:
		m.set_shader_parameter("survey",SURVEY)
		m.set_shader_parameter("weather",WEATHER)
	var ocean := MeshInstance3D.new()
	ocean.name = "Sea"
	var plane := PlaneMesh.new()
	plane.size = Vector2(12000,12000)
	plane.material = water
	ocean.mesh = plane
	ocean.position.y = SEA
	ocean.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ocean)
	# All terrain patches share one vertex grid. Displacement is sampled in the vertex shader.
	var patch := PlaneMesh.new()
	patch.size = Vector2(SPAN,SPAN)
	patch.subdivide_width = TILE-1
	patch.subdivide_depth = TILE-1
	patch.material = land
	var pine := fir_mesh()
	var rock := SphereMesh.new()
	rock.radial_segments = 7
	rock.rings = 3
	rock.radius = 1.0
	rock.height = 2.0
	var basalt := StandardMaterial3D.new()
	basalt.vertex_color_use_as_albedo = true
	basalt.roughness = 0.91
	rock.material = basalt
	for j in range(-8,8):
		for i in range(-8,8):
			var tile := Vector2i(i,j)
			if not stands.has(tile):
				stands[tile] = populate(tile)
			var sector: Dictionary = stands[tile]
			if sector.top<SEA:
				continue
			var ground := MeshInstance3D.new()
			ground.mesh = patch
			ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			ground.position = Vector3(i+0.5,0,j+0.5)*SPAN
			ground.custom_aabb = AABB(Vector3(-SPAN/2,-33,-SPAN/2),Vector3(SPAN,sector.top+35,SPAN))
			add_child(ground)
			batch(pine,sector.forest,1020)
			batch(rock,sector.rocks,640)
			trees += sector.forest.size() >> 1
	print("Coast / trees ",trees," / grid ",N," / sea ",SEA)

func fir_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://scripts/field/fir.gdshader")
	mat.set_shader_parameter("foliage",preload("res://assets/field/fir.png"))
	st.set_material(mat)
	for side in 3:
		var rot := Basis(Vector3.UP,side*PI/3.0)
		for corner in [Vector2(0,0),Vector2(1,0),Vector2(1,1),Vector2(0,0),Vector2(1,1),Vector2(0,1)]:
			st.set_uv(corner)
			st.set_normal(rot.z)
			st.add_vertex(rot*Vector3(corner.x-0.5,0.95-corner.y,0.10*corner.y))
	return st.commit()

static func populate(tile: Vector2i) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = 853713+tile.x+tile.y*256
	var forest := []
	var rocks := []
	var top := -32.0
	for j in TILE+1:
		var start := ((tile.y+8)*TILE+j)*N+(tile.x+8)*TILE
		for k in range(start,start+TILE+1):
			var y := heights[k]
			top = maxf(top,y)
			if k==start+TILE or j==TILE or y<SEA-1.7:
				continue
			var depth := pixels[4*k+3]/255.0
			var fir := depth>0.02 and rng.randf()<depth*0.81
			if not fir and (y>-2.5 or rng.randf()>0.14):
				continue
			var x := ((k%N)-512+rng.randf_range(-0.46,0.46))*CELL
			var z := (floori(float(k)/N)-512+rng.randf_range(-0.46,0.46))*CELL
			var point := Vector3(x,bed(x,z),z)
			var turn := Basis(Vector3.UP,rng.randf_range(0,TAU))
			if fir:
				var h := rng.randf_range(7.0,16.8)*(0.70+0.32*depth)
				var w := h*rng.randf_range(0.49,0.86)
				forest.append(Transform3D(turn.scaled_local(Vector3(w,h,w)),point))
				forest.append(Color("1c302c").lerp(Color("576536"),rng.randf()*0.94))
			else:
				var size := rng.randf_range(0.31,1.84)
				var scale3 := Vector3(size,size*rng.randf_range(0.39,0.92),size*rng.randf_range(0.7,1.5))
				rocks.append(Transform3D(turn.rotated(Vector3.RIGHT,rng.randf_range(-0.47,0.47)).scaled_local(scale3),point))
				rocks.append(Color("414343").lerp(Color("908676"),rng.randf()))
	return {"forest":forest,"rocks":rocks,"top":top}

func add_lamps(elements: Array) -> void:
	var quad := QuadMesh.new()
	quad.material = lamps
	batch(quad,elements,1060)

func batch(mesh: Mesh, elements: Array, distance: float) -> void:
	if elements.is_empty():
		return
	var instances := MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_3D
	instances.use_colors = true
	instances.mesh = mesh
	instances.instance_count = elements.size() >> 1
	for n in instances.instance_count:
		instances.set_instance_transform(n,elements[n*2])
		instances.set_instance_color(n,elements[n*2+1])
	var group := MultiMeshInstance3D.new()
	group.multimesh = instances
	if mesh is QuadMesh:
		group.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	group.visibility_range_end = distance
	group.visibility_range_end_margin = 45
	add_child(group)
