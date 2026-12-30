extends "res://scripts/systems/plant.gd"

var machine
var requested := {}
var delivered := {}
var dummy_w := 0.0
var buffer_j := 0.0
var battery_heat := 0.0
var ambient_w := 0.0
var heat_error := 0.0
var last_u := 0.0
var bus_error := 0.0
var starved := ""
var spare_w:=0.0
var isolation_w:=0.0
const NODES := ["GEN","BAT","THR_L","THR_R","ATT_ACT","KNEE_L","KNEE_R","AIRBRAKE_L","AIRBRAKE_R","RADIATOR"]

# Accepted pulses reserve stored joules immediately. Their electrical
# load shares the same finite discharge port as propulsion.
var reserved_j:=0.0
var beam_w:=0.0

func free_energy() -> float:
	return maxf(0,energy-reserved_j)

func beam_ready() -> bool:
	return instruments and battery and machine.factor("BAT")>0 and free_energy()>=cfg.shot_j

func fire_beam() -> bool:
	if not beam_ready():
		return false
	reserved_j+=cfg.shot_j
	return true

func toggle(key: String, landed: bool) -> String:
	if key=="BATTERY" and battery and reserved_j>0:
		return "BEAM LOAD"
	return super.toggle(key,landed)

func available() -> bool:
	return super.available() and machine.factor("BUS_MAIN")>0

func allocate(dt: float, demands: Dictionary) -> void:
	var eff: float=cfg.eta
	var gen: float=machine.factor("GEN")*cfg.generator_w if generator=="ONLINE" else 0.0
	capacity=gen
	var bat: float=machine.factor("BAT") if battery else 0.0
	var ceiling: float=cfg.max_discharge_w*bat
	beam_w=minf(ceiling,reserved_j*eff/dt)
	var usable:=free_energy()
	var taper:=clampf(usable/(cfg.battery_j*0.05),0.025,1)
	var budget:=gen+minf(minf(ceiling-beam_w,ceiling*taper),usable*eff/dt)
	reserved_j=maxf(0,reserved_j-beam_w*dt/eff)
	if reserved_j<1e-6:
		reserved_j=0
	instruments=battery and budget>=INSTRUMENT_W and machine.factor("BUS_AUX")>0
	var main:=available()
	if not main:
		arm=false
	flow=0
	if main and cooling!="OFF":
		flow=machine.factor("COOL_PUMP")*(1.0 if cooling=="HIGH" else clampf(0.45+(temperature-320)/60,0.45,1.0))
	requested={"avionics":INSTRUMENT_W if instruments else 0.0,"starter":STARTER_W if instruments and generator=="STARTING" else 0.0,
		"pump":flow*12000,"dummy":minf(dummy_w,(cfg.buffer_j-buffer_j)/dt),"thrust":0.0,"attitude":0.0,"brake":0.0,"legs":0.0}
	requested.merge(demands,true)
	delivered={}
	starved=""
	load_w=0
	var priority: Array = cfg.priority
	if demands.has("joints"): priority = priority+["joints"]
	for name in priority:
		var demand: float=requested[name]
		var allowed: bool=main if name not in ["avionics","starter"] else instruments
		if name in ["thrust","attitude","lift"]:
			allowed=allowed and arm
		var actual:=minf(budget,demand) if allowed else 0.0
		if actual<demand-0.01 and starved=="":
			starved=name
		delivered[name]=actual
		budget-=actual
		load_w+=actual
	# The test circuit draws only the spare supply left by flight and servos.
	if isolation_w>0:
		requested.isolation=isolation_w
		delivered.isolation=minf(budget,isolation_w) if main and arm else 0.0
		load_w+=delivered.isolation
		budget-=delivered.isolation
	spare_w=budget if main and arm else 0.0
	if generator=="STARTING":
		if delivered.starter<STARTER_W:
			generator="FAULT"
		else:
			startup+=dt
			if startup>=START_S:
				generator="ONLINE"
	pump_w=delivered.pump
	flow=pump_w/12000.0
	drive_w=delivered.thrust+delivered.attitude+delivered.get("lift",0.0)
	buffer_j+=delivered.dummy*dt
	load_w+=beam_w
	discharge=maxf(0,load_w-beam_w-gen)+beam_w
	charge=minf(minf(cfg.max_charge_w*bat,(cfg.battery_j-energy)/(eff*dt)),maxf(0,gen-load_w)) if main and beam_w==0 else 0.0
	generated=load_w+charge-discharge
	var initial:=energy
	# The pre-step budget bounds both flows. Normalize only sub-microjoule
	# floating-point drift at the endpoints, keeping it visible in bus_error.
	energy+=(charge*eff-discharge/eff)*dt
	assert(energy>=-1e-6 and energy<=cfg.battery_j+1e-6)
	if absf(energy)<1e-6:
		energy=0.0
	elif absf(energy-cfg.battery_j)<1e-6:
		energy=cfg.battery_j
	battery_heat=discharge*(1/eff-1)+charge*(1-eff)
	bus_error=generated-load_w-battery_heat-(energy-initial)/dt
	limit="POWER" if starved!="" else ("NORMAL" if arm else "OFF")

func ratio(key: String) -> float:
	return delivered[key]/requested[key] if requested[key]>0 else 0.0

func exchange(heat: Dictionary, dt: float) -> void:
	var rad: Dictionary=machine.states.RADIATOR
	var transport:=0.0
	var input:=0.0
	var u:=0.0
	ambient_w=0
	temperature=0
	thermal=0
	for id in cfg.get("heat_nodes",NODES):
		var s: Dictionary=machine.states[id]
		if not s.attached:
			continue
		var d: Dictionary=machine.definitions[id]
		var q: float=heat.get(id,0.0)
		input+=q
		var coupling: float=cfg.jet_cooling_w_k if id in ["THR_L","THR_R","ATT_ACT","CRUISE"] else d.coupling
		if id=="CRUISE": coupling=cfg.get("cruise_cooling_w_k",coupling)
		if id.begins_with("AIRBRAKE"): coupling=cfg.get("brake_cooling_w_k",coupling)
		var transfer: float=(s.kelvin-rad.kelvin)*coupling*flow*machine.factor("RADIATOR")
		var loss: float=(s.kelvin-cfg.ambient_k)*(cfg.radiator_w_k*machine.factor(id) if id=="RADIATOR" else 42)
		ambient_w+=loss
		transport+=transfer
		s.kelvin+=dt*(q-loss-transfer+(transport if id=="RADIATOR" else 0.0))/d.capacity
		u+=d.capacity*(s.kelvin-cfg.ambient_k)
		if s.kelvin>=d.max_k:
			s.thermal=0.0
		elif s.kelvin<358:
			s.thermal=1.0
		elif s.kelvin>=375 and (s.thermal>0 or s.kelvin<390):
			s.thermal=0.55
		if id in ["THR_L","THR_R","ATT_ACT","CRUISE"]:
			temperature=maxf(temperature,s.kelvin)
			thermal=maxi(thermal,3 if s.thermal==0 else (2 if s.thermal<1 else (1 if s.kelvin>360 else 0)))
	heat_error=(u-last_u)/dt-input+ambient_w
	last_u=u
	if thermal>=2:
		limit="THERMAL"
