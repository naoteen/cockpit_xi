extends "res://tests/mk2_suite.gd"
const Ship=preload("res://scripts/physics/mk2.gd")
var ship
var floor_body
var trace
var scenario: String
var peak:=0.0
var min_support:=2
var leg_j:=0.0
var shared_load:=false

func init(name: String, slope:=0.0,startup:=true) -> void:
	if ship:
		ship.queue_free()
		floor_body.queue_free()
		await physics_frame
	scenario=name
	floor_body=StaticBody3D.new()
	var col:=CollisionShape3D.new()
	col.shape=BoxShape3D.new()
	col.shape.size=Vector3(200,1,200)
	col.position.y=-0.5
	floor_body.add_child(col)
	floor_body.rotation.x=deg_to_rad(slope)
	root.add_child(floor_body)
	ship=Ship.new()
	root.add_child(ship)
	ship.rotation.x=deg_to_rad(slope)
	if not startup:
		await advance(10)
		return
	await advance(90)
	ship.command("BATTERY")
	await advance(2)
	ship.command("GEN")
	await advance(165)
	ship.command("BUS")
	ship.command("COOL")
	await advance(3)
	peak=0
	leg_j=0
	min_support=2

func advance(count: int) -> void:
	for i in count:
		await physics_frame
		if ship.tick==0 or not ship.support.has("L"):
			continue
		var l=ship.support.L
		var r=ship.support.R
		var z=ship.legs
		leg_j+=ship.plant.delivered.legs/60.0
		peak=maxf(peak,ship.height())
		min_support=mini(min_support,ship.foot_count)
		if scenario=="flight" and peak>0.35 and l.contact and r.contact and ship.drive.lift>1000 and l.load+r.load>1000:
			shared_load=true
		if i%3==0:
			trace.store_csv_line([scenario,ship.tick,ship.position.y,ship.linear_velocity.y,ship.mode(),z.phase,ship.ground,l.contact,r.contact,l.load,r.load,z.absorbed_j,z.stroke.x,z.stroke.y,ship.drive.lift,ship.plant.delivered.legs,leg_j,ship.plant.load_w,ship.global_basis.y.y,ship.ledger.unresolved_j])

func run() -> void:
	trace=FileAccess.open(OS.get_environment("MK2_REPORT")+"/support.csv",FileAccess.WRITE)
	trace.store_line("case,tick,y,vy,mode,phase,stable,left,right,left_est_n,right_est_n,absorbed_j,stroke_l_m,stroke_r_m,thrust_n,legs_w,legs_j,total_w,up_dot,unresolved_j")
	await init("flat")
	check(ship.ground and ship.foot_count==2 and absf(ship.height())<0.05 and ship.drive.lift==0,"L0 passive",ship.support)
	var start: float=ship.position.y
	ship.command("GEAR")
	await advance(135)
	check(ship.position.y<start-0.23 and ship.ground and leg_j>0,"L1 crouch",[ship.position.y,leg_j])
	ship.command("GEAR")
	await advance(160)
	check(absf(ship.position.y-start)<0.045 and leg_j>ship.mass*9.81*0.3,"L1 extension",ship.position)
	for n in 8:
		await init("drop"+str(n),float(n%2),false)
		var vector:=Vector3.FORWARD.rotated(Vector3.UP,n*PI/4)
		ship.position.y+=0.6
		ship.linear_velocity=vector*3.5+Vector3.DOWN*4.5
		await advance(168)
		check(ship.ground and ship.foot_count==2 and ship.linear_velocity.length()<0.12 and ship.legs.absorbed_j>50000 and ship.legs.lateral_j>5000 and not ship.plant.battery,
			"L3 passive drop "+str(n),[ship.legs.stroke,ship.legs.absorbed_j,ship.legs.lateral_j,ship.linear_velocity,ship.global_basis.y.y])
	await init("jam")
	ship.plant.fixture="gear"
	await advance(10)
	ship.command("GEAR")
	await advance(48)
	check(ship.machine.states.KNEE_L.angle!=ship.machine.states.KNEE_R.angle and ship.panel.current.parts.KNEE_L.status=="JAMMED" and not ship.ground,"L1 isolated jam",[ship.support,ship.plant.alarms])
	await init("flight")
	ship.command("ARM")
	ship.pilot.move.y=1
	await advance(38)
	ship.pilot.clear_input()
	await advance(96)
	var level: float=ship.height()
	var initial: float=ship.plant.energy
	await advance(60)
	check(ship.foot_count==0 and ship.support.L.load==0 and absf(ship.height()-level)<0.03 and initial>ship.plant.energy,"L2 hover [AGL, speed, drain W]",[ship.height(),ship.linear_velocity,initial-ship.plant.energy])
	ship.pilot.move.y=-1
	await advance(130)
	ship.pilot.clear_input()
	await advance(175)
	check(ship.ground and ship.foot_count==2 and peak>0.35 and ship.drive.lift<1,"L2 landing",[peak,ship.position,ship.support])
	check(shared_load,"L2 landing shares load with residual thrust")
	ship.pilot.move.y=1
	await advance(40)
	check(not ship.contact and ship.height()>0.1,"L2 repeat",ship.position)
	await init("supply")
	ship.plant.fixture="supply"
	ship.plant.energy=0
	ship.command("ARM")
	ship.pilot.move.y=1
	await advance(60)
	check(ship.ground and ship.drive.lift>0 and ship.drive.lift<ship.mass*9.81,"L2 insufficient supply",ship.drive.lift)
	var old_mass: float=ship.mass
	ship.plant.fixture="detach"
	await advance(12)
	check(old_mass-ship.mass==425 and not ship.machine.states.ARM_R.attached and not ship.shapes.has("ARM_R"),"detach",[ship.mass,ship.center_of_mass])
	await init("thruster")
	ship.command("ARM")
	ship.plant.fixture="thrust"
	ship.pilot.move.y=1
	await advance(30)
	check(ship.drive.left==0 and ship.drive.right>0 and ship.drive.lift<ship.mass*9.81 and ship.contact,"asymmetric thrust failure",[ship.drive.left,ship.drive.right,ship.global_rotation])
	trace.close()
	finish()
