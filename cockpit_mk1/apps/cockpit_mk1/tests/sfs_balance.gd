extends "res://tests/sfs_jump.gd"

func trial(angle: float, speed: float, spin: float) -> void:
	ship=Heavy.new()
	root.add_child(ship)
	ship.rotation.x=deg_to_rad(angle)
	ship.position.y=ship.stance_m+1.6
	ship.linear_velocity=Vector3(0,-4,speed)
	ship.angular_velocity=Vector3(spin,0,0)
	var peak_pitch:=absf(angle)
	var hit:=false
	for i in 300:
		await physics_frame
		peak_pitch=maxf(peak_pitch,absf(ship.rotation_degrees.x))
		hit=hit or ship.hull_contact
	var details: Array=[angle,speed,spin,peak_pitch,ship.rotation_degrees.x,ship.foot_count,hit]
	check(ship.ground and ship.foot_count==4 and not hit and absf(ship.rotation_degrees.x)<1 and ship.plant.drive_w==0,"passive recovery",details)
	ship.queue_free()
	await physics_frame

func run() -> void:
	pad()
	ship.queue_free()
	await physics_frame
	for sign_x in [-1,1]:
		await trial(sign_x*16,0,0)
		await trial(sign_x*9,sign_x*2,sign_x*0.18)
		await trial(0,sign_x*6,0)
	finish()
