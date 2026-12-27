extends "res://tests/mk2_suite.gd"
const Power=preload("res://scripts/systems/mk2_power.gd")
const Motion=preload("res://scripts/physics/thrust.gd")
const Rig=preload("res://scripts/machines/sfs_bench.gd")
var folder := OS.get_environment("MK2_REPORT")

func bench():
	var a := Machine.new()
	a.load_frame()
	var p := Power.new(Motion.settings())
	p.machine=a
	p.battery=true
	p.generator="ONLINE"
	p.instruments=true
	p.bus=true
	p.cooling="HIGH"
	p.arm=true
	return Motion.new(p)

func run() -> void:
	var drive=bench()
	var p=drive.power
	p.energy=p.cfg.battery_j
	p.allocate(0.1,{})
	check(p.charge==0 and p.discharge==0 and p.energy==p.cfg.battery_j,"E01 full")
	p.energy=0
	p.generator="OFF"
	p.allocate(0.1,{})
	check(not p.instruments and p.discharge==0 and p.energy==0,"E01 empty")
	var supply=bench()
	var cell=supply.power
	cell.energy=0
	var idle:=Vector3.ZERO
	supply.step(1.0/60,idle,idle,idle,idle,false)
	check(cell.charge==2350000 and cell.generated<=cell.cfg.generator_w and absf(cell.bus_error)<0.01,"onboard recovery [W]",[cell.charge,cell.generated])
	cell.energy=cell.cfg.shot_j*2
	check(cell.fire_beam() and cell.fire_beam() and not cell.fire_beam() and cell.free_energy()==0,"two shots, third rejected")
	var error:=0.0
	var peak_w:=0.0
	for tick in 45:
		var pulse=supply.step(1.0/60,idle,idle,Vector3.UP,idle,false)
		peak_w=maxf(peak_w,cell.discharge)
		error=maxf(error,maxf(absf(cell.bus_error),absf(pulse.residual)))
	check(error<0.01 and peak_w<=cell.cfg.max_discharge_w and cell.energy==0 and cell.reserved_j==0,"pulse and propulsion share output [W]",[peak_w,error,cell.energy])
	for speed in [0,20,-20]:
		var port=drive.jet(Vector3.RIGHT*1500,Vector3.ZERO,Vector3.RIGHT*speed,Vector3.ZERO)
		check(absf(port.w-port.heat-port.env-port.work)<0.001 and port.w>0,"E02 jet",port)
	check(drive.jet(Vector3.ZERO,Vector3.ZERO,Vector3.ZERO,Vector3.ZERO).w==0,"E02 off")
	drive=bench()
	var rest=drive.step(0.1,Vector3.ZERO,Vector3.ZERO,Vector3.ZERO,Vector3.ZERO,true)
	check(rest.force.is_zero_approx() and drive.opening>0 and drive.opening<1,"E04 stationary opening")
	var drag=drive.step(0.1,Vector3.RIGHT*20,Vector3.ZERO,Vector3.ZERO,Vector3.ZERO,true)
	check(drag.force.x<0 and absf(drag.residual)<0.01,"E04 negative drag",drag.residual)
	var fall60: float=await fall(60)
	var fall120: float=await fall(120)
	check(fall60<0.01 and fall120<fall60,"E03 E11 gravity convergence",[fall60,fall120])
	var rows: Array=[]
	for mode in ["COAST","BRAKE","REVERSE"]:
		rows.append(compare(mode))
	check(rows[0].time>rows[1].time and rows[1].actuator_j<rows[2].actuator_j,"E05 E06 coast / brake / reverse")
	FileAccess.open(folder+"/energy.json",FileAccess.WRITE).store_string(JSON.stringify(rows,"  "))
	var full=bench()
	var poor=bench()
	poor.power.machine.inject("supply",0)
	poor.power.energy=0
	var hot=bench()
	hot.power.machine.states.THR_L.kelvin=430
	var busy=bench()
	busy.power.dummy_w=2700000
	for d in [full,poor,hot,busy]:
		for n in 30:
			d.step(1.0/60,Vector3.ZERO,Vector3.ZERO,Vector3.UP,Vector3.ZERO,false)
	check(poor.lift<full.lift and hot.left==0 and hot.right>0,"E07 supply and trip",[poor.lift,full.lift,hot.left])
	check(busy.lift<full.lift and busy.power.buffer_j>0,"E12 competing load",busy.lift)
	for n in 120:
		full.step(1.0/60,Vector3.FORWARD*10,Vector3.ZERO,Vector3.ZERO,Vector3.ZERO,false)
	check(full.lift<0.1 and full.last.force.z>0,"E05 E13 no hidden lift")
	# Static bench only. No artificial altitude constraint on the flight body.
	var endurance=bench()
	var weight: float=endurance.power.machine.properties().mass*endurance.power.cfg.gravity
	var above:=0
	var max_bus_error:=0.0
	for n in 6500:
		endurance.step(1.0/60,Vector3.ZERO,Vector3.ZERO,Vector3.UP,Vector3.ZERO,false)
		if endurance.lift>=weight:
			above+=1
		max_bus_error=maxf(max_bus_error,absf(endurance.power.bus_error))
	check(above>0 and endurance.lift<weight and max_bus_error<0.01 and endurance.power.energy==0.0,
		"E01 E07 finite static thrust [seconds above weight, final N, battery J, max bus error W]",
		[above/60.0,endurance.lift,endurance.power.energy,max_bus_error])
	var off=bench()
	var cool=bench()
	off.power.machine.inject("pump",0)
	for d in [off,cool]:
		d.power.machine.states.THR_L.kelvin=400
		for n in 420:
			d.step(1.0/60,Vector3.ZERO,Vector3.ZERO,Vector3.ZERO,Vector3.ZERO,false)
	check(cool.power.temperature<off.power.temperature and absf(cool.power.heat_error)<0.01,"E08 pump and heat",[cool.power.temperature,off.power.temperature,cool.power.heat_error])
	for n in 4200:
		cool.step(1.0/60,Vector3.ZERO,Vector3.ZERO,Vector3.ZERO,Vector3.ZERO,false)
	check(cool.power.machine.factor("THR_L")==1,"E08 recovery below hysteresis",cool.power.temperature)
	var rig:=Rig.new()
	rig.setup()
	var v:=Vector3.FORWARD*45
	var air:=rig.air(v,0)
	check(rig.air(Vector3.ZERO,0).lift.is_zero_approx() and air.lift.y>0 and air.lift.dot(v)==0 and rig.air(v+Vector3.DOWN*4,0).lift.y!=air.lift.y and rig.air(v,1).drag.length()>air.drag.length(),"E09 SFS aero",air)
	check(rig.ports.size()==2 and rig.authority=="TEST_ONLY","E10 reserved mounts",rig.ports)
	check(rig.air(Vector3.FORWARD*10,0).lift.length()<air.lift.length(),"E09 lift decreases at lower speed")
	var unbraked:=v
	var deployed:=v
	for i in 300:
		unbraked+=rig.air(unbraked,0).drag/(60*rig.combined.mass)
		deployed+=rig.air(deployed,1).drag/(60*rig.combined.mass)
	check(rig.air(deployed,1).lift.y<rig.air(unbraked,0).lift.y,"E09 brake reduces subsequent lift",[deployed,unbraked])
	await test_rig(rig)
	await flight()
	finish()

func fall(hz: int) -> float:
	Engine.physics_ticks_per_second=hz
	var body:=RigidBody3D.new()
	body.linear_damp_mode=RigidBody3D.DAMP_MODE_REPLACE
	body.mass=10782
	body.position.y=50
	root.add_child(body)
	var g: float=ProjectSettings.get_setting("physics/3d/default_gravity")
	for n in 2*hz:
		await physics_frame
	var delta: float=body.mass*(0.5*body.linear_velocity.length_squared()+g*(body.position.y-50))
	print("free fall ",hz," Hz dE J ",delta)
	body.queue_free()
	Engine.physics_ticks_per_second=60
	return absf(delta)/(body.mass*g*(50-body.position.y))

func compare(mode: String) -> Dictionary:
	var d=bench()
	var dt:=1.0/60
	var speed:=20.0
	var result:={"mode":mode,"time":0.0,"distance":0.0,"actuator_j":0.0,"heat_j":0.0,"env_j":0.0,"peak_k":295.0,"potential_j":0,"source_j":0.0,"residual_j":0.0}
	var trace:=FileAccess.open(folder+"/"+mode+".csv",FileAccess.WRITE)
	trace.store_line("t_s,speed_m_s,range_m,actuator_j,heat_j,env_j,storage_j,peak_k")
	while speed>10 and result.time<150:
		var r=d.step(dt,Vector3.FORWARD*speed,Vector3.ZERO,Vector3.BACK if mode=="REVERSE" else Vector3.ZERO,Vector3.ZERO,mode=="BRAKE")
		var dv: float=r.force.z*dt/10782
		var frac:=minf(1,(speed-10)/maxf(dv,1e-8))
		result.distance+=(speed-dv*frac*0.5)*dt*frac
		speed-=dv*frac
		result.time+=dt*frac
		result.actuator_j+=(d.power.drive_w+d.power.delivered.brake)*dt*frac
		result.heat_j+=r.heat*dt*frac
		result.env_j+=r.env*dt*frac
		result.source_j+=d.power.generated*dt*frac
		result.residual_j+=r.residual*dt*frac
		result.peak_k=maxf(result.peak_k,d.power.temperature)
		if int(result.time*60)%6==0 or speed<=10:
			trace.store_csv_line([result.time,speed,result.distance,result.actuator_j,result.heat_j,result.env_j,d.power.energy,result.peak_k])
	check(speed<10.001 and absf(result.residual_j)<1,"E06 20 to 10",result)
	return result

func test_rig(rig) -> void:
	var body:=RigidBody3D.new()
	root.add_child(body)
	rig.install(body)
	await physics_frame
	var initial:=body.linear_velocity
	rig.step(body,1.0/60,0.0,false)
	await physics_frame
	await physics_frame
	check(body.linear_velocity.y<initial.y and body.mass==rig.single.mass+rig.platform.mass and body.inertia.is_equal_approx(rig.combined.diag),"E10 fixed no aero",rig.combined)
	for n in 90:
		rig.step(body,1.0/60,1.0,true)
		await physics_frame
	check(body.linear_velocity.z<0 and rig.drive.power.generated>0 and rig.air_work>0,"E10 Jolt acceleration and drag",body.linear_velocity)
	body.queue_free()

func flight() -> void:
	var ship=preload("res://scripts/physics/mk2.gd").new()
	root.add_child(ship)
	ship.position.y=140
	ship.plant.battery=true
	ship.plant.generator="ONLINE"
	ship.plant.bus=true
	ship.plant.cooling="AUTO"
	ship.plant.instruments=true
	ship.plant.arm=true
	ship.pilot.move=Vector3(0,0.88,-0.5)
	var trace:=FileAccess.open(folder+"/flight.csv",FileAccess.WRITE)
	trace.store_line("tick,h,vz,lift_n,ke,pe,storage,midpoint_j,work_difference_j,unresolved_j,gen_w")
	var sum:=0.0
	var source:=0.0
	for i in 180:
		if i==90:
			ship.pilot.move=Vector3.ZERO
			ship.plant.arm=false
		await physics_frame
		if ship.tick<2: continue
		var row: Dictionary=ship.ledger
		sum+=row.unresolved_j
		source+=ship.plant.generated/60
		trace.store_csv_line([i,ship.position.y,ship.linear_velocity.z,ship.drive.lift,row.kinetic,row.potential,row.storage,row.midpoint_work,row.work_difference,row.unresolved_j,ship.plant.generated])
	print("flight Hz ",Engine.physics_ticks_per_second," position ",ship.position," velocity ",ship.linear_velocity," error J ",sum," fraction ",sum/source)
	check(absf(sum/source)<0.01 and ship.linear_velocity.z < -1 and ship.linear_velocity.y<0 and ship.drive.lift<5,"E05 E11 unpowered coast and free descent")
	ship.queue_free()
