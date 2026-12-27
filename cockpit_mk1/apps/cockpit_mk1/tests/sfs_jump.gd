extends "res://tests/sfs_5b.gd"
const Heavy=preload("res://scripts/physics/heavy.gd")
var max_height:=0.0
var coast:=false
var landings:=0
var previous_ground:=true
var max_stroke:=0.0
var peak_sink:=0.0
var free_j:=0.0
var contact_j:=0.0

func pad_heavy() -> void:
	pad()
	ship.queue_free()
	ship=Heavy.new()
	root.add_child(ship)

func advance(seconds: float) -> void:
	for i in roundi(seconds*60):
		await physics_frame
		if ship.tick<2: continue
		var d=ship.drive
		var p=ship.plant
		if not ship.contact and ship.legs.phase=="IDLE": free_j+=ship.ledger.unresolved_j
		else: contact_j+=ship.ledger.unresolved_j
		max_height=maxf(max_height,ship.height())
		if ship.height()>10 and d.lift<50 and ship.linear_velocity.y<0: coast=true
		if not previous_ground and ship.ground and ship.legs.landing_s>0.23:
			landings+=1
			previous_ground=true
		if ship.height()>1: previous_ground=false
		max_stroke=maxf(max_stroke,ship.legs.stroke.x)
		if ship.height()<0.55: peak_sink=maxf(peak_sink,-ship.linear_velocity.y)
		if trace and ship.tick%2==0:
			trace.store_csv_line([ship.sim_time,ship.mode(),ship.height(),ship.linear_velocity.y,ship.pilot.move.y,ship.flare,d.lift,ship.foot_count,ship.legs.stroke.x,ship.legs.stroke.y,ship.legs.stroke.z,ship.legs.stroke.w,ship.legs.shock_n.y,p.energy,p.load_w,p.temperature,ship.ledger.unresolved_j])

func run() -> void:
	pad_heavy()
	await advance(1.2)
	print("REV3 ",ship.machine.properties())
	check(ship.ground and ship.foot_count==4 and ship.drive.lift==0,"M01 four soles")
	for key in ["BATTERY","GEN","BUS","COOL","ARM","FLARE"]:
		op(key)
		await advance(2.85 if key=="GEN" else 0.15)
	trace=FileAccess.open(report+"/jump.csv",FileAccess.WRITE)
	trace.store_line("s,mode,agl,vy,input_y,flare,lift_n,feet,stroke_fl_m,stroke_fr_m,stroke_rl_m,stroke_rr_m,damper_n,batt_j,load_w,hottest_k,unresolved_j")
	landings=0
	previous_ground=true
	for n in 3:
		coast=false
		max_height=0
		max_stroke=0
		peak_sink=0
		ship.pilot.move=Vector3.UP
		await advance(3.1)
		ship.pilot.clear_input()
		await advance(11)
		check(max_height>26 and coast and ship.ground and ship.foot_count==4 and max_stroke>0.02 and peak_sink<10,"M02 arc "+str(n),[max_height,peak_sink,max_stroke,ship.plant.energy,ship.plant.temperature,ship.mode()])
	trace.close()
	trace=null
	check(landings==3 and ship.legs.absorbed_j>0,"M03 repeat",[landings,ship.legs.absorbed_j,free_j,contact_j])
	ship.plant.fixture="gear"
	await advance(0.5)
	ship.pilot.move=Vector3.UP
	await advance(0.4)
	check(ship.foot_count==4 and ship.drive.lift<5 and ship.block_reason!="","M03 jam lock")
	finish()
