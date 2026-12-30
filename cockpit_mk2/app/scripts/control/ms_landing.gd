extends RefCounted

# Use the same late trigger for manual FLARE and assisted landing.
# Distance to slow to impact speed + spool delay + clearance in metres.
static func flare_due(cfg: Dictionary,sink: float,height: float) -> bool:
	if sink<=cfg.impact_mps: return false
	var g: float=cfg.gravity
	var stop: float=(sink*sink-cfg.impact_mps*cfg.impact_mps)/(2*cfg.landing_g*g)
	return height<stop+sink*cfg.thrust_tau_s*1.75+1.2

# Reserve the vertical component first. Brake in the world horizontal plane,
# then express the request in body axes. Never assign a velocity directly.
static func recovery(inv: Basis,velocity: Vector3,mass: float,lift: float,rated: float,cap: float) -> Vector3:
	var horizontal:=Vector3(velocity.x,0,velocity.z)
	var available:=sqrt(maxf(0,rated**2-lift**2))
	var braking:=(-horizontal*mass*3.0).limit_length(minf(available,cap))
	return inv*(Vector3.UP*lift+braking)
