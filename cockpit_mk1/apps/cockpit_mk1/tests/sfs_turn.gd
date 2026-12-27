extends "res://tests/sfs_fast.gd"

func run() -> void:
	run_name="sea-turn"
	await super.run()

func pass_segment() -> void:
	await hold("accelerate",3.1)
	var initial: float=ship.position.y
	ship.pilot.turn=Vector3(0,-0.6,-0.65)
	await hold("bank",3.5)
	var beta:=rad_to_deg(ship.drive.aero.beta)
	check(ship.linear_velocity.z>15 and ship.rotation_degrees.z< -23 and absf(beta)<5 and ship.mode()=="CRUISE","banked turn",beta)
	await shot(run_name)
	ship.pilot.clear_input()
	await hold("level",1.8)
	var angle:=rad_to_deg((-ship.global_basis.z).angle_to(ship.linear_velocity))
	check(angle<2 and absf(ship.position.y-initial)<5,"aligned after turn",[angle,ship.position.y-initial])
