extends "res://tests/mk2_suite.gd"

const Bank = preload("res://scripts/physics/nozzle_bank.gd")
var b
var d
var bank
var plant
var max_error := 0.0

func reset_body() -> void:
	if is_instance_valid(b): b.free()
	b = preload("res://scripts/physics/heavy.gd").new()
	root.add_child(b)
	Bank.install(b)
	d = b.drive
	bank = d.bank
	plant = b.plant
	plant.battery = true
	plant.generator = "ONLINE"
	plant.bus = true
	plant.cooling = "AUTO"
	plant.allocate(1.0/60,{})
	b.command("ARM")

# Independently sum the actual nozzle forces, after power and health limits.
func step(move: Vector3, turn:=Vector3.ZERO, v:=Vector3.ZERO, dt:=1.0/60) -> void:
	var output: Dictionary = d.step(dt,v,Vector3.ZERO,move,turn,false,Vector4.ZERO)
	var force := Vector3.ZERO
	var torque := Vector3.ZERO
	for i in bank.ports.size():
		var port: Dictionary = bank.ports[i]
		var f: Vector3 = port.direction*bank.actual[i]
		force += f
		torque += port.arm_m.cross(f)
		if bank.actual[i]<0 or bank.actual[i]>port.max_n+0.01:
			check(false,"nozzle bounds",port.id)
	max_error = maxf(max_error,maxf(force.distance_to(d.delivered_wrench.force_n),torque.distance_to(output.torque)))
	max_error = maxf(max_error,output.force.distance_to(force-b.cfg.drag*v.length()*v))
	if absf(output.residual)>5: check(false,"drive balance W",output.residual)

func run() -> void:
	reset_body()
	var ids := {}
	for port in bank.ports: ids[port.id] = true
	check(ids.size()==24,"unique fixed outlets")
	for n in 70: step(Vector3.UP)
	var reference: Vector3 = d.last.force
	check(reference.y>259900 and d.last.torque.length()<0.01,"balanced main pair",reference)
	for i in 6: bank.ports[i].arm_m.x -= 0.5
	step(Vector3.UP)
	check(absf(d.last.torque.z+0.5*d.left)<1 and d.last.force.y>259900,"offset changes moment only",d.last.torque)
	reset_body()
	for i in 70: step(Vector3.ZERO,Vector3(0.6,-0.5,0.3))
	check(d.last.force.length()<0.1 and d.last.torque.distance_to(Vector3(48000,-36000,24000))<20,"pure couple")
	for i in 80: step(Vector3(1,0,1),Vector3.ONE)
	check(bank.limits.has("FCS") and d.last.fcs_n.length()+d.last.fcs_nm.length()/4<=23000.1,"shared FCS saturation")
	reset_body()
	b.machine.failure("THR_L","test","FAILED",0.0)
	for i in 60: step(Vector3.UP)
	check(d.left==0 and d.right>129900 and d.last.torque.z>210000,"single bank failure",d.last.torque)
	reset_body()
	b.machine.failure("KNEE_L","test","FAILED",0.0)
	for i in 50: step(Vector3.RIGHT)
	check(d.last.force.x<3600 and d.last.torque.y>8000,"local FCS failure",d.last.force)
	reset_body()
	b.machine.states.THR_L.kelvin = 380
	for n in 3: step(Vector3.UP)
	check(plant.thermal==2 and absf(d.left/d.right-0.55)<0.001 and bank.limits.has("THR_L_Y+/THERMAL"),"hot bank derates",d.left/d.right)
	reset_body()
	b.machine.states.ATT_ACT.kelvin = 380
	for n in 3: step(Vector3.ZERO,Vector3.ONE)
	check(bank.limits.has("ATT_ACT/THERMAL"),"hot attitude supply",bank.limits)
	reset_body()
	for i in 32: step(Vector3.UP,Vector3.ZERO,Vector3.UP*70)
	check(plant.starved=="thrust" and d.lift<200000 and d.lift>0 and bank.limits.has("POWER/thrust"),"power clipping",d.lift)
	plant.bus = false
	step(Vector3.UP,Vector3.ONE)
	check(bank.actual.max()==0 and d.last.force==Vector3.ZERO and d.last.torque==Vector3.ZERO,"bus lost")
	reset_body()
	d.recovery_force = Vector3(0,225000,125000)
	for i in 80: step(Vector3.ZERO)
	check(absf(d.last.force.z-125000)<12 and absf(d.last.force.y-225000)<20,"simultaneous recovery",d.last.force)
	d.local_up = Vector3(0.42,0.65,-0.64).normalized()
	d.upward_limit_n = 31000
	d.recovery_force = Vector3.ZERO
	for i in 80: step(Vector3(1,1,-1),Vector3.ONE)
	check(d.last.force.dot(d.local_up)<=31001,"world vertical cap",d.last.force.dot(d.local_up))
	var timed := []
	for hz in [60,120]:
		reset_body()
		for i in hz: step(Vector3(0,1,-1),Vector3(0.3,0.1,0.1),Vector3.ZERO,1.0/hz)
		timed.append(d.last.force)
	check(timed[0].distance_to(timed[1])<1,"60/120 Hz one second thrust",timed)
	check(max_error<0.2,"no double application / max N or Nm error",max_error)
	finish()
