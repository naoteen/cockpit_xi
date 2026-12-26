extends SceneTree

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var world = load("res://scenes/range.tscn").instantiate()
	root.add_child(world)
	var field = world.art.field
	var ship = world.ship
	await physics_frame
	await physics_frame
	var space = world.get_world_3d().direct_space_state
	var worst := 0.0
	var checked := 0
	var ok: bool = field.trees>50000 and is_equal_approx(field.surface(Vector3.ZERO),0.0)
	var random := RandomNumberGenerator.new()
	random.seed = 508
	for n in 540:
		var at := Vector3(random.randf_range(-1230,1190),0,random.randf_range(-1150,1170))
		if absf(at.x)<95 and at.z<30 and at.z>-270:
			continue
		var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(at+Vector3.UP*512,at+Vector3.DOWN*80))
		if hit.is_empty():
			ok = false
			continue
		var delta := absf(hit.position.y-field.surface(at))
		if delta>worst and delta>0.075:
			print("at ",at," geometry ",hit.position.y," sensor ",field.surface(at))
		worst = maxf(worst,delta)
		checked += 1
	# Every new large fixture must stop a vehicle and occlude a line of sight.
	for spot in [Vector2(-58,-249),Vector2(-70,-208),Vector2(67,-23),Vector2(48,-29),Vector2(84,1)]:
		var ray := PhysicsRayQueryParameters3D.create(Vector3(spot.x,45,spot.y),Vector3(spot.x,0.1,spot.y))
		var impact: Dictionary = space.intersect_ray(ray)
		if impact.is_empty() or impact.collider.name!="StationServices":
			print("Station collision missing at ",spot)
			ok = false
	ship.freeze = true
	ship.command("BATTERY")
	await physics_frame
	for point in [Vector3.ZERO,Vector3(0,0,-160),Vector3(-400,0,-220),Vector3(401,0,42)]:
		var h: float = field.surface(point)
		ship.position = point+Vector3.UP*(h+10+ship.STANCE)
		var altitude: Dictionary = ship.panel.sample(ship).sensors.altitude_agl
		print("Surface ",point," = ",h," AGL ",altitude.value)
		ok = ok and altitude.valid and absf(altitude.value-10.0)<0.001
		ok = ok and absf(ship.clearance(point+Vector3.UP*(h+10))-10)<0.001
		if point.x==0:
			ok = ok and absf(h)<0.001
		elif point.x<0:
			ok = ok and h>100.0
		else:
			ok = ok and is_equal_approx(h,-6.0)
	ok = ok and checked>=500 and worst<0.075
	world.queue_free()
	await process_frame
	var stage = load("res://scenes/hud_preview.tscn").instantiate()
	root.add_child(stage)
	await physics_frame
	var origin: Transform3D = stage.ship.global_transform
	var snapshot: Dictionary = stage.preview_obs.sensors.duplicate(true)
	ok = ok and stage.preview=="coast" and not stage.cockpit.visible and not stage.panel.visible
	for key in [KEY_F6,KEY_V,KEY_J,KEY_J]:
		tap(stage,key)
		await physics_frame
	ok = ok and stage.cockpit.visible and stage.panel.visible and stage.menu.values.world==2
	ok = ok and snapshot==stage.preview_obs.sensors and stage.ship.global_transform==origin
	tap(stage,KEY_F6)
	ok = ok and not stage.panel.visible and not stage.cockpit.visible and not stage.ship.plant.instruments
	print("Scenic preview ",stage.preview," / restored readings ",snapshot==stage.preview_obs.sensors)
	stage.queue_free()
	await process_frame
	print("Coast samples ",checked," maximum error ",worst," PASS ",ok)
	quit(0 if ok else 1)

func tap(stage: Node, code: int) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	stage._input(event)
