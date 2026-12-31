extends RefCounted
# Coordinates in radians: hip pitch, yaw, roll, then local knee flexion.
# Contact stroke and sole alignment remain separate compliant mechanisms.
const LIMIT:=Vector4(0.34,0.34,0.30,0.56)
const RATE:=Vector4(1.35,1.35,1.35,2.1)
var hip:Vector3
var upper:Vector3
var lower:Vector3
var q:=Vector4.ZERO
var step:=Vector4.ZERO
var velocity:=Vector4.ZERO
var flex_sign:float

func _init(h:Vector3,k:Vector3,f:Vector3) -> void:
	hip=h
	upper=k-h
	lower=f-k
	flex_sign=-signf(upper.z) if absf(upper.z)>0.001 else 1.0

func evaluate(a:Vector4) -> Dictionary:
	var pelvis:=Basis.from_euler(Vector3(a.x,a.y,a.z))
	var shin:=pelvis*Basis(Vector3.RIGHT,a.w*flex_sign)
	var knee:=hip+pelvis*upper
	return {"knee":knee,"foot":knee+shin*lower,"thigh":-(pelvis*upper).normalized(),"shin":-(shin*lower).normalized()}

func plan(goal:Vector4,hip_health:float,knee_health:float,dt:float) -> float:
	var rate:=RATE*Vector4(hip_health,hip_health,hip_health,knee_health)
	step=(goal.clamp(-LIMIT,LIMIT)-q).clamp(-rate*dt,rate*dt)
	return step.abs().dot(Vector4(9000,7000,9000,6500))/dt

func deliver(ratio:float,dt:float) -> void:
	velocity=step*ratio/dt
	q+=step*ratio
	step=Vector4.ZERO
