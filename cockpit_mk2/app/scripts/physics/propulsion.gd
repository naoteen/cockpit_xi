extends RefCounted
const Machine=preload("res://scripts/machines/assembly.gd")
var power
var cfg: Dictionary
var steering:=Vector3.ZERO
var moment:=Vector3.ZERO
var opening:=0.0
var left:=0.0
var right:=0.0
var lift:=0.0
var requested_lift:=0.0
var rated_lift: float
var last: Dictionary={}
var brake_angles:=[0.0,0.0]
var ledger:={}

# Shared actuator accounting. The airframe defines its own nozzle layout,
# flight envelope and power priorities. Both models use the same work law.
func _init(plant) -> void:
	power=plant
	cfg=power.cfg
	rated_lift=cfg.lift_n if cfg.has("lift_n") else cfg.force_n[1]

# Compute power at the nozzle, including angular velocity at the lever arm.
# Negative work is dissipated. It does not recharge the battery.
func jet(force: Vector3, lever: Vector3, v: Vector3, omega: Vector3, torque:=Vector3.ZERO) -> Dictionary:
	var work:=force.dot(v+omega.cross(lever))+torque.dot(omega)
	var fixed: float=cfg.overhead*force.length()+torque.length()*cfg.overhead/4.0
	var watts: float=fixed+maxf(0,work)/cfg.conversion
	var heat:=0.28*fixed+0.42*(watts-fixed-maxf(0,work))+0.16*maxf(0,-work)
	return {"force":force,"torque":lever.cross(force)+torque,"w":watts,"work":work,"heat":heat,"env":watts-work-heat}

