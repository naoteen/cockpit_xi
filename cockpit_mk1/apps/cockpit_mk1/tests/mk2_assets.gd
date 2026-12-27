extends "res://tests/mk2_suite.gd"

func run() -> void:
	var ship=preload("res://scripts/physics/mk2.gd").new()
	root.add_child(ship)
	var mount:=Node3D.new()
	ship.add_child(mount)
	ship.build_shell(mount)
	print("shapes ",ship.shapes.size()," meshes ",ship.visuals.size()," body origin above soles ",ship.stance_m)
	for id in ship.poses:
		check(ship.visuals.has(id) and ship.visuals[id].position.distance_to(ship.poses[id].origin)<0.001,id)
	for side in ["L","R"]:
		var id: String="FOOT_"+side
		var bounds: AABB=ship.visuals[id].get_aabb()
		check(absf(bounds.position.y)<0.001 and absf(ship.shapes[id].position.y-0.26+ship.stance_m)<0.001,"sole pivot "+side,bounds)
	finish()
