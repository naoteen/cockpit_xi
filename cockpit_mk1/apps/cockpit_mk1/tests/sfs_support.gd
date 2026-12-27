extends "res://tests/sfs_jump.gd"
func run() -> void:
	for kind in ["slope","step","bottom"]:
		var floor_body:=StaticBody3D.new()
		var col:=CollisionShape3D.new()
		col.shape=BoxShape3D.new()
		col.shape.size=Vector3(100,1,100)
		col.position.y=-0.5
		floor_body.add_child(col)
		if kind=="step":
			var bump:=CollisionShape3D.new()
			bump.shape=BoxShape3D.new()
			bump.shape.size=Vector3(5,0.08,20)
			bump.position=Vector3(2.5,0.04,0)
			floor_body.add_child(bump)
		if kind=="slope": floor_body.rotation.z=deg_to_rad(1)
		root.add_child(floor_body)
		ship=Heavy.new()
		root.add_child(ship)
		ship.position.y+=0.75
		ship.linear_velocity=Vector3(0,-18 if kind=="bottom" else -4,1)
		await advance(3)
		var stroke: Vector4=ship.legs.stroke
		var ok: bool=ship.foot_count==4 and ship.ground and not ship.hull_contact
		if kind=="bottom": ok=ok and stroke.x>0.65
		else: ok=ok and absf(stroke.x-stroke.y)>0.01
		check(ok,"M03 "+kind,[ship.foot_count,stroke,ship.global_rotation,ship.legs.absorbed_j,ship.hull_contact,ship.linear_velocity,ship.height()])
		ship.queue_free()
		floor_body.queue_free()
		await physics_frame
	finish()
