extends RefCounted

const RADIUS := 3.1
const WORLD_STEP := 25
const TRAVEL_STEP := 10.0
const TRAVEL_GAP := 12.0
const LATITUDES := [-82,-70,-55,-40,-25,-15,0,15,25,40,55,70,82]
var grid: Array[Dictionary] = []
var reference_ring: Array[Vector3] = []

func _init() -> void:
	for latitude in LATITUDES:
		for azimuth in range(0,360,8):
			# The small gaps distinguish elevation from the continuous horizon.
			grid.append({"from": direction(azimuth,latitude),
				"to": direction(azimuth+(7.6 if latitude==0 else 5.8),latitude),
				"horizon": latitude==0})
	for azimuth in range(0,360,30):
		for latitude in [-83,-63,-43,-23,-3,17,37,57,77]:
			grid.append({"from":direction(azimuth,latitude),
				"to":direction(azimuth,latitude+5),"horizon":false})
	for start in [18,108,198,288]:
		for n in range(start,start+56,4):
			reference_ring.append(ring_point(n))
			reference_ring.append(ring_point(n+4))

static func direction(azimuth: float, elevation: float) -> Vector3:
	var yaw := deg_to_rad(azimuth)
	var pitch := deg_to_rad(elevation)
	return Vector3(sin(yaw)*cos(pitch),sin(pitch),-cos(yaw)*cos(pitch))

func ring_point(angle: float) -> Vector3:
	var radial := Vector2.from_angle(deg_to_rad(angle))*0.315
	return Vector3(radial.x,radial.y,-1).normalized()

func point(eye: Vector3, ray: Vector3) -> Vector3:
	return eye+ray.normalized()*RADIUS

func project(hud, direction_world: Vector3) -> Vector2:
	return hud.project(point(hud.camera.global_position,direction_world))

func line(hud, from: Vector3, to: Vector3, forward: Vector3, rect: Rect2) -> PackedVector2Array:
	if (from+to).dot(forward)<0.94:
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

func draw(hud) -> void:
	var horizon := PackedVector2Array()
	var ring := PackedVector2Array()
	var divisions := PackedVector2Array()
	var forward: Vector3 = -hud.camera.global_basis.z
	var rect := Rect2(Vector2.ZERO,hud.size).grow(8)
	for part in grid:
		var segment := line(hud,part.from,part.to,forward,rect)
		if part.horizon:
			horizon.append_array(segment)
		else:
			divisions.append_array(segment)
	for n in range(0,reference_ring.size(),2):
		ring.append_array(line(hud,hud.observed_basis*reference_ring[n],
			hud.observed_basis*reference_ring[n+1],forward,rect))
	for angle in range(20,360,5):
		if angle%90<20 or angle%90>70:
			continue
		var ray := ring_point(angle)
		var end := Vector3(ray.x,ray.y,ray.z*(0.943 if angle%15==0 else 0.97)).normalized()
		ring.append_array(line(hud,hud.observed_basis*ray,hud.observed_basis*end,forward,rect))
	hud.strokes(divisions,hud.BLUE,hud.V.GUIDE_WIDTH,0.42)
	hud.strokes(ring,hud.WHITE,hud.V.ARC_WIDTH,0.79)
	hud.strokes(horizon,hud.WHITE,1.3,0.73)
	for azimuth in range(0,360,30):
		for elevation in [-70,-40,-15,0,15,40,70]:
			var ray := direction(azimuth,elevation)
			if ray.dot(forward)<0.64:
				continue
			var p := project(hud,ray)+Vector2(4,-5)
			if hud.visible_point(p,12) and absf(p.x-hud.size.x/2)>72:
				var label := "%+d°" % elevation if elevation!=0 else "%03d" % azimuth
				hud.txt(p,label,13,hud.BLUE,0)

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
		if distance_sq < 18*18 or distance_sq > 106*106 or delta.dot(forward) < sqrt(distance_sq)*0.65:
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
