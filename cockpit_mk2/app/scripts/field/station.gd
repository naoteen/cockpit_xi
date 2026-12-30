extends RefCounted

# Compact service areas stay outside the two pad approaches and the training strip.
const WHITE := "d8d3bc"
const SAFETY := "d99338"
const OLIVE := "485144"
const SLATE := "364349"
const RED := "ae4631"
const ZINC := "777e7b"
const GLASS := "3f6378"
var art
var lights := []
var obstacles := StaticBody3D.new()

func build(parent: Node3D) -> void:
	art = parent
	obstacles.name = "StationServices"
	art.field.add_child(obstacles)
	add_paving()
	fuel_farm()
	radome(Vector3(-58,0,-249))
	storeyard()
	control_tower()
	for sign_x in [-1,1]:
		for j in 26:
			var z := 20.0-8*j
			var at := Vector3(sign_x*29.4,0.10,z)
			block(at,Vector3(0.46,0.2,0.4),SLATE)
			block(at+Vector3.UP*0.16,Vector3(0.33,0.16,0.22),art.AQUA)
			lamp(at+Vector3.UP*0.27,"55c6ff")
		for j in 6:
			var x: float = sign_x*(3.4+j*3.8)
			for z in [21,-181]:
				block(Vector3(x,0.023,z),Vector3(1.32,0.016,4.5),WHITE)
	# Short runs of precast barriers at the perimeter, with clear service entrances.
	for lane in [-84,84]:
		for n in 46:
			if n%13<2:
				continue
			var at := Vector3(lane,0.51,13-n*6.0)
			block(at,Vector3(0.46,1.02,5.8),ZINC)
			block(at+Vector3.UP*0.31,Vector3(0.48,0.24,5.6),RED if n%2 else WHITE)
			if n%4==2:
				block(at+Vector3.UP*0.66,Vector3(0.24,0.32,0.24),"ffb02d")
			solid(at,Vector3(0.46,1.02,5.8))

	for side in [-1,1]:
		for z in [16,-16,-144,-176]:
			lamp(Vector3(side*18,4.15,z),"ffc36a")
		for i in 5:
			lamp(Vector3(side*23,10.15,-32-i*24),"ffbf60")
	lamp(Vector3(47,34.21,-72),"ff380b")
	lamp(Vector3(-58,25.6,-249),"ff380b")
	for p in [Vector3(-63,8,-35),Vector3(-63,9.5,-74),Vector3(-63,11,-113),
			Vector3(-63,12.5,-152),Vector3(58,13,-183),Vector3(14,14,-250)]:
		for n in [-10,0,10]:
			lamp(p+Vector3(n,-1,9.62),"ffdfaf")
	art.field.add_lamps(lights)

func lamp(at: Vector3, paint: String) -> void:
	lights.append(Transform3D(Basis.IDENTITY,at))
	lights.append(Color(paint))

func block(at: Vector3, size: Vector3, paint: String, yaw := 0.0) -> void:
	art._block(at,size,paint,yaw)

func solid(at: Vector3, size: Vector3) -> void:
	var body := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	body.position = at
	body.shape = box
	obstacles.add_child(body)

func round_part(at: Vector3, r: float, h: float, paint: String, cap := false) -> void:
	var piece := MeshInstance3D.new()
	if cap:
		var dome := SphereMesh.new()
		dome.radius = r
		dome.height = h
		dome.radial_segments = 20
		dome.rings = 12
		piece.mesh = dome
	else:
		var cylinder := CylinderMesh.new()
		cylinder.top_radius = r
		cylinder.bottom_radius = r
		cylinder.height = h
		cylinder.radial_segments = 24
		piece.mesh = cylinder
	piece.material_override = art.mat(paint)
	piece.position = at
	art.add_child(piece)

func pavement(x: float, z: float, width: float, length: float, road := false) -> void:
	art.facility.add(art,"Service",Vector3(x,-0.049,z),Vector3(width,0.08,length),
		"asphalt" if road else "concrete","acaeac" if road else "898c89",0,5.5)

func add_paving() -> void:
	pavement(0,-193,42,14.8)
	pavement(-52,-226,69,81)
	pavement(-59,-181.5,9,9.5,true)
	pavement(62,-10,39,56)
	pavement(58,-96,8,116,true)
	pavement(49,-70,11,6,true)
	pavement(40,-12,6,12,true)
	pavement(46,-213,8,39,true)
	pavement(53.5,-216,7,24,true)
	for n in 22:
		block(Vector3(58,0.012,-41-n*5.1),Vector3(0.15,0.012,2.4),WHITE)
	for x in [54.5,61.5]:
		block(Vector3(x,0.01,-96),Vector3(0.14,0.012,116),WHITE)
	for x in [-33.0,33.0]:
		block(Vector3(x,0.018,-80),Vector3(0.19,0.01,210),SAFETY)
		for j in 52:
			block(Vector3(x+signf(x)*1.83,0.016,22-j*4),Vector3(2.9,0.015,0.32),SAFETY,signf(x)*0.63)
	for z in [-17,-56,-95,-134,-162]:
		var side := 1 if z==-162 else -1
		block(Vector3(53*side,0.015,z),Vector3(44,0.012,0.32),SAFETY)
		for x in [44,63,72]:
			block(Vector3(x*side,0.015,z),Vector3(0.23,0.012,8),SAFETY)
	for i in 7:
		block(Vector3(0,0.015,-186-2*i),Vector3(0.24,0.01,1.2),SAFETY)
	for x in [-34,-25,-16,-7,2,11,20,29,38]:
		block(Vector3(x,0.012,-226),Vector3(0.20,0.01,13),WHITE)

func fuel_farm() -> void:
	for i in 3:
		var at := Vector3(-70+15*i,0,-208)
		round_part(at+Vector3.UP*0.41,6.3,0.82,SLATE)
		round_part(at+Vector3.UP*4.15,5.8,6.9,"aeaea1")
		round_part(at+Vector3.UP*7.68,6.0,0.31,ZINC)
		round_part(at+Vector3.UP*6.7,5.85,0.72,RED)
		round_part(at+Vector3.UP*8.05,0.9,0.49,SLATE)
		for angle in 14:
			var theta := TAU*angle/14.0
			var pos: Vector3 = at+Vector3(sin(theta)*5.4,8.38,cos(theta)*5.4)
			block(pos,Vector3(0.09,1.14,0.09),SLATE)
			block(pos+Vector3.UP*0.49,Vector3(2.59,0.1,0.10),SAFETY,theta)
		for x in [-0.54,0.54]:
			block(at+Vector3(x,4.13,5.95),Vector3(0.13,8.25,0.14),SLATE)
		for rung in 17:
			block(at+Vector3(0,rung*0.47+0.14,5.98),Vector3(1.12,0.07,0.09),ZINC)
		var collision := CollisionShape3D.new()
		var tank := CylinderShape3D.new()
		tank.height = 8
		tank.radius = 5.9
		collision.shape = tank
		collision.position = at+Vector3.UP*4
		obstacles.add_child(collision)
	for z in [-198,-218]:
		block(Vector3(-55,0.57,z),Vector3(47,1.14,0.72),ZINC)
		solid(Vector3(-55,0.57,z),Vector3(47,1.14,0.72))
		block(Vector3(-55,1.16,z),Vector3(47,0.09,0.78),SAFETY)

func radome(at: Vector3) -> void:
	round_part(at+Vector3.UP*6,5.9,12,"646e69")
	round_part(at+Vector3.UP*12,7.1,1.1,SLATE)
	round_part(at+Vector3.UP*13,5.3,1.0,SAFETY)
	round_part(at+Vector3.UP*18,7.2,14.4,"929d9b",true)
	var collider := CollisionShape3D.new()
	var tower := CylinderShape3D.new()
	tower.radius = 5.9
	tower.height = 12.5
	collider.shape = tower
	collider.position = at+Vector3.UP*6.25
	obstacles.add_child(collider)
	var bubble := CollisionShape3D.new()
	var ball := SphereShape3D.new()
	ball.radius = 7.2
	bubble.shape = ball
	bubble.position = at+Vector3.UP*18
	obstacles.add_child(bubble)
	for i in 12:
		var a := TAU*i/12.0
		block(at+Vector3(sin(a)*5.9,5.8,cos(a)*5.9),Vector3(0.48,11.6,0.45),OLIVE,a)
		block(at+Vector3(sin(a)*6.65,13.2,cos(a)*6.65),Vector3(0.11,1.5,0.11),SLATE)
		block(at+Vector3(sin(a)*6.65,13.81,cos(a)*6.65),Vector3(3.58,0.11,0.11),SLATE,a)
	block(at+Vector3.UP*25.31,Vector3(0.45,0.44,0.45),"ffb02d")

func storeyard() -> void:
	for at in [Vector3(67,0,-23),Vector3(66,0,5),Vector3(-35,0,-245)]:
		var span := Vector3(16,5.6,14)
		art.facility.add(art,"Workshop",at+Vector3.UP*2.8,span,"concrete","868c7c",0.14,5)
		solid(at+Vector3.UP*2.8,span)
		block(at+Vector3.UP*5.65,Vector3(16.8,0.32,14.7),OLIVE)
		for n in 4:
			block(at+Vector3(n*3.8-5.7,3.55,7.1),Vector3(3.2,1.8,0.26),GLASS)
			block(at+Vector3(n*3.8-5.7,6.1,1.4),Vector3(2.3,0.8,2.1),ZINC)
	for row in 3:
		for n in 4:
			var at := Vector3(48+row*3.45,1.37,-29+n*9)
			var paint: String = [OLIVE,"7c503c","74775d","445862"][(row+n*2)%4]
			block(at,Vector3(2.7,2.74,7.6),paint)
			solid(at,Vector3(2.7,2.74,7.6))
			for rib in 12:
				block(at+Vector3(0,0,rib*0.63-3.5),Vector3(2.79,2.82,0.12),SLATE)
			block(at+Vector3(0,0,3.82),Vector3(0.15,2.67,0.07),ZINC)

func control_tower() -> void:
	var at := Vector3(47,22,-72)
	for side in [-1,1]:
		for n in range(-2,3):
			block(at+Vector3(n*2.3,0.42,side*5.58),Vector3(2.09,2.54,0.1),GLASS)
			block(at+Vector3(side*6.07,0.42,n*2.08),Vector3(0.1,2.54,1.88),GLASS)
			block(at+Vector3(n*2.63,-1.82,side*6.2),Vector3(0.11,1.54,0.11),WHITE)
			block(at+Vector3(side*6.73,-1.82,n*2.63),Vector3(0.11,1.54,0.11),WHITE)
		for h in [-1.14,-1.82]:
			block(at+Vector3(0,h,side*6.22),Vector3(13.57,0.11,0.11),WHITE)
			block(at+Vector3(side*6.74,h,0),Vector3(0.11,0.11,12.43),WHITE)
		block(at+Vector3(side*4.8,5.78,2.9),Vector3(0.17,5.6,0.17),SLATE)
		block(at+Vector3(side*4.8,8.6,2.9),Vector3(0.38,0.32,0.38),"ffb02d")
	block(at-Vector3.UP*2.73,Vector3(13.9,0.46,12.85),SLATE)
	block(at+Vector3(-2.8,4.11,-1),Vector3(1.8,1.4,2.8),ZINC)
