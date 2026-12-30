extends Node3D

signal switch_pressed(index: int)
const V = preload("res://scripts/ui/visual_profile.gd")
const MFD = preload("res://scripts/ui/mfd.gd")
const Data = preload("res://scripts/ui/display_data.gd")
var displays: Array[MFD] = []
var enclosure: AABB
var blockers: Array[Dictionary] = []
var dividers: Array[Node3D] = []
var panel_lamp: MeshInstance3D
var battery_button: MeshInstance3D
var battery_light: MeshInstance3D
var hover: MFD
var captured: MFD
var battery_held := false
var last_pixel := Vector2.ZERO

func build(art, layout: Node3D) -> void:
	for mfd: MFD in layout.get_children():
		displays.append(mfd)
		mfd.switch_pressed.connect(func(index): switch_pressed.emit(index))
		var d := mfd.dimensions
		block(art,mfd,Vector3(0,0,-0.049),Vector3(d.x+0.065,d.y+0.059,0.126),V.BEZEL)
		block(art,mfd,Vector3(0,0,-0.15),Vector3(d.x*0.8,d.y*0.68,0.125),"283645")
		block(art,mfd,Vector3(0,-d.y*0.5-0.072,-0.25),Vector3(d.x*0.35,0.1,0.57),"253140")
		block(art,mfd,Vector3(0,-d.y*0.5-0.072,-0.18),Vector3(d.x*0.25,0.04,0.38),"4c5d70")
		build_frame(art,mfd,d)
	battery_button = block(art,self,Vector3(-0.409,-0.704,-1.178),Vector3(0.147,0.095,0.13),"283645")
	art.box(self,Vector3(-0.409,-0.651,-1.178),Vector3(0.116,0.014,0.103),"161923")
	art.box(self,Vector3(-0.409,-0.639,-1.178),Vector3(0.096,0.013,0.074),"694738")
	battery_light = block(art,self,Vector3(-0.409,-0.629,-1.167),Vector3(0.062,0.008,0.013),"ffaf61")
	var caption := Label3D.new()
	caption.text = "BATT   [1]"
	caption.font_size = 32
	caption.pixel_size = 0.00077
	caption.outline_size = 3
	caption.position = Vector3(-0.409,-0.7,-1.11)
	add_child(caption)
	for side in [-1,1]:
		var x: float = side*0.94
		block(art,self,Vector3(x,-0.81,-1.29),Vector3(0.24,0.13,0.31),"283646")
		var grip := block(art,self,Vector3(x,-0.65,-1.29),Vector3(0.084,0.28,0.10),"131b27")
		grip.rotation_degrees.z = side*12.0
		block(art,self,Vector3(x-side*0.029,-0.502,-1.306),Vector3(0.092,0.075,0.09),"4b5d71")
		block(art,self,Vector3(x,-0.81,0.0),Vector3(0.24,0.2,1.85),"253444")
	block(art,self,Vector3(0,-0.89,0.12),Vector3(1.16,0.23,1.31),"162230")
	block(art,self,Vector3(0,-0.48,0.65),Vector3(0.72,0.75,0.19),"172230")
	# Sparse seams in the panoramic surround are fixed to the hull.
	for side in [-1,1]:
		var a := Vector3(side*1.13,-0.53,-1.75)
		var b := Vector3(side*1.64,0.58,-1.09)
		var c := Vector3(side*1.24,1.19,0.08)
		dividers.append(art.beam(self,a,b,0.009,"4b6279"))
		dividers.append(art.beam(self,b,c,0.009,"4b6279"))
		dividers.append(art.beam(self,c,Vector3(side*1.3,0.84,1.11),0.009,"4b6279"))
	# Convert each box to cockpit coordinates after all rotations are set.
	for entry in blockers:
		var mesh: MeshInstance3D = entry.mesh
		entry.inverse = (global_transform.affine_inverse()*mesh.global_transform).affine_inverse()
		entry.bounds = mesh.get_aabb()
		var local_box: AABB = entry.inverse.affine_inverse()*entry.bounds
		enclosure = enclosure.merge(local_box) if enclosure.has_volume() else local_box

func build_frame(art, mfd: MFD, d: Vector2) -> void:
	# Surface trim sits outside the active quad, on its existing hit box.
	for side in [-1,1]:
		var x: float = side*(d.x*0.5+0.016)
		var y: float = side*(d.y*0.5+0.014)
		art.box(mfd,Vector3(x,0,0.016),Vector3(0.018,d.y+0.024,0.007),"454655")
		art.box(mfd,Vector3(0,y,0.016),Vector3(d.x+0.023,0.016,0.007),"555360")
		art.box(mfd,Vector3(0,y,0.02),Vector3(d.x*0.40,0.02,0.009),"1a1c26")
		for end in [-1,1]:
			var at := Vector3(x,absf(y)*end,0.021)
			art.box(mfd,at,Vector3(0.023,0.022,0.007),"363743")
			art.box(mfd,at+Vector3(0,0,0.004),Vector3(0.009,0.009,0.002),"111420")
		var base := Vector3(side*d.x*0.118,-d.y*0.5-0.072,0.037)
		art.box(mfd,base,Vector3(0.018,0.092,0.012),"363945")
		art.box(mfd,base+Vector3(0,0,0.008),Vector3(0.007,0.056,0.005),"141723")
	if mfd.station==1:
		panel_lamp = art.box(mfd,Vector3(0,-d.y*0.5-0.014,0.026),Vector3(0.16,0.007,0.004),"e35a63")
		var strip := StandardMaterial3D.new()
		strip.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		strip.albedo_color = Color("e35a63")
		panel_lamp.material_override = strip
		panel_lamp.visible = false

func block(art, parent: Node3D, pos: Vector3, size: Vector3, code: String) -> MeshInstance3D:
	var mesh: MeshInstance3D = art.box(parent,pos,size,code)
	blockers.append({"mesh":mesh})
	return mesh

func cancel_input() -> void:
	if captured != null:
		captured.page.clear_pointer()
		captured = null
	if hover != null:
		hover.page.clear_pointer()
		hover.target.notify_mouse_exited()
		hover = null
	battery_held = false

func apply_visibility(value: bool, seams: bool) -> void:
	visible = value
	for divider in dividers:
		divider.visible = seams
	for mfd in displays:
		mfd.set_rendering(value)
	if not value:
		cancel_input()

func update_screen_visibility(camera: Camera3D) -> void:
	var bounds := camera.get_viewport().get_visible_rect().grow(180)
	for mfd in displays:
		var center := mfd.screen.global_position
		mfd.set_rendering(visible and not camera.is_position_behind(center) and bounds.has_point(camera.unproject_position(center)))

func set_obs(obs: Dictionary, clock: float, goal: float) -> void:
	battery_light.visible = obs.switches.battery
	panel_lamp.visible = obs.indications.live
	for mfd in displays:
		mfd.set_obs(obs,clock,goal)

func screen_covered(camera: Camera3D, point: Vector2, radius: float) -> bool:
	if not visible:
		return false
	if _box_hit(camera.project_ray_origin(point),camera.project_ray_normal(point)).distance<INF:
		return true
	if radius > 0:
		for offset in [Vector2.LEFT,Vector2.RIGHT,Vector2.UP,Vector2.DOWN,Vector2(-0.72,0.72),Vector2(0.72,0.72)]:
			var part: Vector2 = point+offset*radius
			if _box_hit(camera.project_ray_origin(part),camera.project_ray_normal(part)).distance<INF:
				return true
	return false

func _box_hit(origin: Vector3, direction: Vector3) -> Dictionary:
	var local_origin := to_local(origin)
	var local_direction := global_basis.inverse()*direction
	# Most HUD rays pass above the console. Reject only guaranteed misses.
	if enclosure.intersects_ray(local_origin,local_direction)==null:
		return {"distance":INF,"mesh":null}
	var nearest := INF
	var item: MeshInstance3D
	for entry in blockers:
		var inverse: Transform3D = entry.inverse
		var bounds: AABB = entry.bounds
		var ray_origin := inverse*local_origin
		var ray_direction := inverse.basis*local_direction
		var point: Variant = bounds.intersects_ray(ray_origin,ray_direction)
		if point != null:
			var t: float = (point-ray_origin).dot(ray_direction)/ray_direction.length_squared()
			if t < nearest:
				nearest = t
				item = entry.mesh
	return {"distance":nearest,"mesh":item}

func pointer(camera: Camera3D, event: InputEventMouse) -> bool:
	var origin := camera.project_ray_origin(event.position)
	var direction := camera.project_ray_normal(event.position)
	var box := _box_hit(origin,direction)
	var distance: float = box.distance
	var found: MFD
	var pixel := Vector2(-30,-30)
	for mfd in displays:
		var hit := mfd.hit(origin,direction)
		if not hit.is_empty() and hit.distance <= distance:
			found = mfd
			pixel = hit.pixel
			distance = hit.distance
	var on_battery: bool = found == null and box.mesh in [battery_button,battery_light]
	if found != hover:
		if hover != null:
			hover.target.notify_mouse_exited()
			if hover != captured:
				hover.page.clear_pointer()
		hover = found
		if hover != null:
			hover.target.notify_mouse_entered()
			last_pixel = pixel
	var receiver := captured if captured != null else found
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			battery_held = on_battery
			captured = found
		else:
			if on_battery and battery_held:
				switch_pressed.emit(0)
			battery_held = false
			captured = null
	if receiver != null:
		var local_pixel := pixel if receiver == found else Vector2(-30,-30)
		if event is InputEventMouseMotion:
			var movement := event.duplicate() as InputEventMouseMotion
			movement.relative = local_pixel-last_pixel
			movement.screen_relative = movement.relative
			receiver.forward_event(movement,local_pixel)
		else:
			receiver.forward_event(event,local_pixel)
			if receiver != found:
				receiver.page.clear_pointer()
		last_pixel = local_pixel
	return receiver != null or on_battery
