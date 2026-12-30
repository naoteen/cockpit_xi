extends RefCounted

# Advisory only. Estimate the first contact if LEVEL is engaged now.
# The horizontal model is fitted to M4.6 flat-ground trials. The spread
# is a display scale for uncertainty, not a statistical confidence bound.
static func estimate(ship, obs:Dictionary) -> Dictionary:
	var sensors:Dictionary=obs.sensors
	if ship.contact or not ship.online() or not sensors.altitude_agl.valid or ship.launching:
		return {}
	var v:Vector3=sensors.velocity_world.value
	var origin:Vector3=sensors.position_world.value
	var h:float=sensors.altitude_agl.value
	if h<0.2: return {}
	var horizontal:=Vector3(v.x,0,v.z)
	var speed:=horizontal.length()
	var direction:=horizontal.normalized()
	var cfg:Dictionary=ship.cfg
	var gravity:float=cfg.gravity
	var sink:float=maxf(0,-v.y)
	var base:=0.72*speed+speed*speed/24.5
	var lean:float=ship.global_basis.y.dot(direction)
	var delay:=clampf(lean*1.2,-0.55,0.9)
	var thrust:float=minf(ship.machine.factor("THR_L"),ship.machine.factor("THR_R"))
	var fcs:float=ship.machine.factor("ATT_ACT")
	var authority:=minf(thrust,fcs)
	if authority<0.5: return {}
	# A rising body has time to rotate before its main thrust opposes travel.
	var distance:=maxf(0,base+speed*delay)/authority
	var time:float=(v.y+sqrt(v.y*v.y+2*gravity*h))/gravity
	var vertical_need:float=maxf(0,sink*sink-cfg.impact_mps**2)/(2*gravity*cfg.landing_g*authority)+sink*cfg.thrust_tau_s
	var short:bool=vertical_need>h
	var limited:bool=speed>0.8 and time<distance/speed+0.35
	var spread:=2.0+0.18*distance+speed*(0.18+absf(lean)*0.45)+maxf(0,v.y)*0.25
	if short or limited or authority<1: spread+=speed*0.5
	# Near zero speed the attitude may still be carrying the craft through
	# the braking reversal. Include the direction of the remaining impulse.
	if ship.leveling and speed<4 and ship.global_basis.y.y<0.97:
		var axis:Vector3=ship.global_basis.y
		axis.y=0
		var drift:Vector3=horizontal*0.45+axis*(gravity*0.46)
		direction=drift.normalized()
		distance=drift.length()
		spread+=5
	var target:=origin+direction*distance
	target.y-=ship.clearance(target)
	# A discontinuity or a known roof invalidates the flat-ground estimate.
	if absf(target.y-(origin.y-ship.clearance(origin)))>2.0 or ship.rig.surface_id=="ROOF":
		return {}
	return {"point":target,"distance_m":distance,"spread_m":spread,"horizontal_short":limited,
		"vertical_short":short,"level":ship.leveling}
