extends RefCounted

const RADIUS := 6.2
const WORLD_STEP := 25
const TRAVEL_STEP := 10.0
const TRAVEL_GAP := 12.0
const LATITUDES := [-82,-70,-55,-40,-25,-15,0,15,25,40,55,70,82]
var grid: Array[Dictionary] = []
const RING := 0.54
var reference_ring := PackedVector3Array()
var index_marks := PackedVector3Array()
var wing_marks := PackedVector3Array()
var lower_rail := PackedVector3Array()

func _init() -> void:
	for latitude in LATITUDES:
		for azimuth in range(0,360,4):
			# The small gaps distinguish elevation from the continuous horizon.
			grid.append({"from": direction(azimuth,latitude),
				"to": direction(azimuth+(3.9 if latitude==0 else 3.2),latitude),
				"horizon": latitude==0})
	for azimuth in range(0,360,30):
		for latitude in [-83,-63,-43,-23,-3,17,37,57,77]:
			grid.append({"from":direction(azimuth,latitude),
				"to":direction(azimuth,latitude+5),"horizon":false})
	# A split instrument ring on the hull. Leave the heading and X tape clear.
	for quadrant in [0,90,180,270]:
		for n in range(4,86,2):
			var angle: int = quadrant+n
			var top := angle<180
			if top and absi(angle+1-90)<42:
				continue
			if absi(angle+1-270)<12:
				continue
			reference_ring.append(ring_point(angle))
			reference_ring.append(ring_point(angle+2))
			if not top or absi(angle+1-90)>55:
				reference_ring.append(ring_point(angle,RING-0.011))
				reference_ring.append(ring_point(angle+2,RING-0.011))
		for n in range(5,90,5):
			var angle: int = quadrant+n
			if n==45 or (angle<180 and absi(angle-90)<40):
				continue
			index_marks.append(ring_point(angle,RING-0.006))
			index_marks.append(ring_point(angle,RING+(0.026 if n%15==0 else 0.009)))
		for offset in [-0.8,0.8]:
			wing_marks.append(ring_point(quadrant+45+offset,RING-0.047))
			wing_marks.append(ring_point(quadrant+45+offset,RING+0.036))
	for angle in [0,180]:
		for offset in [-1.0,1.0]:
			wing_marks.append(ring_point(angle+offset,RING-0.054))
			wing_marks.append(ring_point(angle+offset,RING+0.033))

	# Low sight-line rails just above the physical console, mirrored about the nose.
	for side in [-1,1]:
		for offset in [0.0,0.012]:
			var rail := PackedVector2Array([Vector2(0.20,0.65),Vector2(0.27,0.65),
				Vector2(0.31,0.615),Vector2(0.47,0.615),Vector2(0.54,0.566),Vector2(0.78,0.566)])
			for n in range(1,rail.size()):
				for p in [rail[n-1],rail[n]]:
					lower_rail.append(Vector3(p.x*side,-p.y-offset,-1).normalized())
		for n in 7:
			var x: float = side*(0.33+n*0.02)
			lower_rail.append(Vector3(x,-0.60,-1).normalized())
			lower_rail.append(Vector3(x+side*0.012,-0.583,-1).normalized())
		for offset in [0.0,0.019]:
			var tip := Vector3(side*(0.075+offset),-0.65,-1).normalized()
			for y in [0.622,0.678]:
				index_marks.append(tip)
				index_marks.append(Vector3(side*(0.114+offset),-y,-1).normalized())

static func direction(azimuth: float, elevation: float) -> Vector3:
	var yaw := deg_to_rad(azimuth)
	var pitch := deg_to_rad(elevation)
	return Vector3(sin(yaw)*cos(pitch),sin(pitch),-cos(yaw)*cos(pitch))

func ring_point(angle: float, radius := RING) -> Vector3:
	var radial := Vector2.from_angle(deg_to_rad(angle))*radius
	return Vector3(radial.x,radial.y,-1).normalized()

func point(eye: Vector3, ray: Vector3) -> Vector3:
	return eye+ray.normalized()*RADIUS

func project(hud, direction_world: Vector3) -> Vector2:
	return hud.project(point(hud.camera.global_position,direction_world))

func line(hud, from: Vector3, to: Vector3, forward: Vector3, rect: Rect2) -> PackedVector2Array:
	if (from+to).dot(forward)<0.76:
		return PackedVector2Array()
	var a := project(hud,from)
	var b := project(hud,to)
	if not rect.has_point(a) or not rect.has_point(b):
		return PackedVector2Array()
	if not hud.visible_point((a+b)*0.5):
		return PackedVector2Array()
	if hud.console or maxf(a.y,b.y)>hud.size.y*0.55:
		if not hud.visible_point(a) or not hud.visible_point(b):
			return PackedVector2Array()
	return PackedVector2Array([a,b])

func project_band(hud, rays: PackedVector3Array, forward: Vector3, rect: Rect2) -> PackedVector2Array:
	var band := PackedVector2Array()
	var basis: Basis = hud.observed_basis
	for n in range(0,rays.size(),2):
		band.append_array(line(hud,basis*rays[n],basis*rays[n+1],forward,rect))
	return band

func draw(hud) -> void:
	var horizon := PackedVector2Array()
	var divisions := PackedVector2Array()
	var forward: Vector3 = -hud.camera.global_basis.z
	var rect := Rect2(Vector2.ZERO,hud.size).grow(8)
	for part in grid:
		var segment := line(hud,part.from,part.to,forward,rect)
		if part.horizon:
			horizon.append_array(segment)
		else:
			divisions.append_array(segment)
	hud.strokes(divisions,hud.BLUE,hud.V.GUIDE_WIDTH,0.22)
	hud.strokes(horizon,hud.WHITE,1.15,0.48)
	hud.strokes(project_band(hud,lower_rail,forward,rect),hud.BLUE,1.2,0.48)
	hud.strokes(project_band(hud,reference_ring,forward,rect),hud.BLUE,1.0,0.48)
	hud.strokes(project_band(hud,index_marks,forward,rect),hud.WHITE,1.4,0.7)
	hud.strokes(project_band(hud,wing_marks,forward,rect),Color(hud.AMBER,0.76),2.3,0.85)
	for azimuth in range(0,360,30):
		for elevation in [-70,-40,-15,0,15,40,70]:
			var ray := direction(azimuth,elevation)
			if ray.dot(forward)<0.4:
				continue
			var p := project(hud,ray)+Vector2(4,-15 if elevation==0 else -5)
			if hud.visible_point(p,12) and absf(p.x-hud.size.x/2)>72:
				var label := "%+d°" % elevation if elevation!=0 else "%03d" % azimuth
				hud.txt(p,label,13,Color(hud.BLUE,0.72),0)

func travel_tick_angle(meters: float, slot: int) -> float:
	return slot*TRAVEL_GAP-fposmod(meters,TRAVEL_STEP)*(TRAVEL_GAP/TRAVEL_STEP)

func draw_travel_rulers(hud) -> void:
	var forward: Vector3 = -hud.camera.global_basis.z
	var bounds := Rect2(Vector2.ZERO,hud.size).grow(8)
	var spec := [["east",-5.0,"E"],["north",-9.5,"N"],["altitude_agl",-14.0,"Y"]]
	for row in spec:
		if not hud.valid(row[0]):
			continue
		var degrees: float = row[1]
		var meters: float = hud.v(row[0])
		var points := PackedVector2Array()
		for slot in 30:
			var az := travel_tick_angle(meters,slot)
			points.append_array(line(hud,direction(az-5.4,degrees),direction(az+5.4,degrees),forward,bounds))
			points.append_array(line(hud,direction(az,degrees-0.78),direction(az,degrees+0.78),forward,bounds))
		hud.strokes(points,hud.CYAN,1.15,0.60)
		for bearing in [36,126,216,306]:
			var ray := direction(bearing,degrees+1.0)
			if ray.dot(forward)>0.76:
				var position := project(hud,ray)
				if hud.visible_point(position,28):
					hud.txt(position,"%s %+.0f" % [row[2],meters],12,hud.CYAN)

func world_ticks(eye: Vector3) -> PackedVector3Array:
	var indexes := Vector3i((eye/WORLD_STEP).floor())
	var ticks := PackedVector3Array()
	for y in range(maxi(indexes.y-1,0),indexes.y+3):
		for x in range(indexes.x-3,indexes.x+4):
			for z in range(indexes.z-3,indexes.z+4):
				ticks.append(Vector3(x,y,z)*WORLD_STEP)
	return ticks

func draw_world_ticks(hud) -> void:
	if not hud.valid("east") or not hud.valid("north") or not hud.valid("altitude_agl"):
		return
	var eye: Vector3 = hud.camera.global_position
	var forward: Vector3 = -hud.camera.global_basis.z
	var lines := PackedVector2Array()
	var labels: Array[Dictionary] = []
	for coordinate in world_ticks(eye):
		var delta := coordinate-eye
		var distance_sq := delta.length_squared()
		if distance_sq < 18*18 or distance_sq > 106*106 or delta.dot(forward) < sqrt(distance_sq)*0.4:
			continue
		var p: Vector2 = hud.project(coordinate)
		if not hud.visible_point(p,9.0):
			continue
		var major := posmod(roundi((coordinate.x+coordinate.z)/WORLD_STEP),2)==0
		var arm := 4.0 if major else 2.6
		lines.append_array(PackedVector2Array([p-Vector2(arm,0),p+Vector2(arm,0),p-Vector2(0,arm),p+Vector2(0,arm)]))
		if hud.coordinates and major and distance_sq < 82*82:
			labels.append({"position":p,"coordinate":coordinate,"distance":distance_sq})
	hud.strokes(lines,hud.CYAN,1.0,0.35)
	labels.sort_custom(func(a,b): return a.distance<b.distance)
	var used: Array[Rect2] = []
	for item in labels:
		var p: Vector2 = item.position + Vector2(8,-5)
		var position: Vector3 = item.coordinate
		var box := Rect2(p-Vector2(0,14),Vector2(104,20))
		if used.any(func(other: Rect2): return box.intersects(other)):
			continue
		if hud.visible_point(p+Vector2(55,0),32):
			hud.txt(p,"E%+d  N%+d  Y%d" % [position.x,-position.z,position.y],12,hud.CYAN,0)
			used.append(box)
			if used.size()==6:
				break

func anchor(hud, azimuth: float, elevation: float) -> Vector2:
	return project(hud,hud.observed_basis*direction(azimuth,elevation))
