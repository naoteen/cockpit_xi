extends "res://tests/mk2_suite.gd"
const SFS=preload("res://scripts/sfs/aircraft.gd")
var ship
func wait_frames(n: int) -> void:
	for i in n: await physics_frame

func run() -> void:
	var floor_body:=StaticBody3D.new()
	var col:=CollisionShape3D.new()
	col.shape=BoxShape3D.new()
	col.shape.size=Vector3(4000,1,4000)
	col.position.y=-0.5
	floor_body.add_child(col)
	root.add_child(floor_body)
	ship=SFS.new()
	root.add_child(ship)
	ship.position.y+=0.65
	print(ship.machine.properties())
	check(ship.command("ARM")!="" and ship.command("GEAR")!="","cold interlocks")
	await wait_frames(12)
	check(ship.linear_velocity.y< -1 and ship.drive.lift==0,"C05 free fall",ship.linear_velocity)
	await wait_frames(80)
	check(ship.foot_count==3 and ship.ground and ship.drive.lift==0 and ship.command("GEAR")!="","ground reaction",ship.position)
	var drive=ship.drive
	var a=drive.air(Vector3.ZERO,0)
	var v=Vector3(1,-2,-44)
	check(a.wing.is_zero_approx() and a.body.is_zero_approx() and absf(drive.air(v,0).wing.dot(v))<1,"S01 wind")
	var b=SFS.new()
	root.add_child(b)
	b.position.x=70
	b.inject("thrust")
	check(ship.machine.factor("THR_L")==1 and b.machine.factor("THR_L")==0,"C01 independent bank")
	b.queue_free()
	for key in ["BATTERY","GEN","BUS","COOL","ARM"]:
		check(ship.command(key)=="","S03 "+key)
		await wait_frames(165 if key=="GEN" else 6)
	check(ship.plant.available() and ship.plant.arm and ship.command("BUS")!="","interlock")
	ship.pilot.move.y=1
	await wait_frames(42)
	check(drive.lift>10000 and drive.fan_w>0 and absf(drive.last.residual)<1 and absf(ship.plant.bus_error)<1,"C04 stationary lift",drive.last)
	finish()
