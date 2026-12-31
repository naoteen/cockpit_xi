extends RefCounted
# Servo coordinates are sampled once before contact planning. The same pose
# feeds contact, render and allocation. Newly paid steps apply next tick.
var chains:Array
var knees:=[]
var feet:=[]
var goals:=[]
var sampled:=[]
var predicted_n:=0.0
var cooldown:=0
var reason:="HOLD"

func _init(links:Array) -> void:
	chains=links
	for link in chains:
		goals.append(Vector4.ZERO)
		knees.append(Vector3.ZERO)
		feet.append(Vector3.ZERO)
		sampled.append(Vector4.ZERO)

func sample() -> void:
	for i in chains.size():
		var j=chains[i]
		sampled[i]=j.q
		var pose:Dictionary=j.evaluate(j.q)
		knees[i]=pose.knee-(j.hip+j.upper)
		feet[i]=pose.foot-(j.hip+j.upper+j.lower)

func deliver(ratio:float,dt:float) -> void:
	for j in chains: j.deliver(ratio,dt)

func choose(body,c,rig,dt:float) -> void:
	predicted_n=c.error_n
	var landing:bool=body.contact or body.drive.ground_lock or not body.legs.active or body.firing or rig.landing_time<1.8 or (not body.launching and body.height()<5)
	# Give the slowest paid joint time to reach neutral before the foot sweep.
	if c.phase>=5 and rig.landing_time<2.15: landing=true
	if landing or not body.online():
		c.reason="SUPPORT" if body.contact else "LAND"
		goals.fill(Vector4.ZERO)
		cooldown=0
	else:
		# Rule comparison. Use launch lean or the commanded braking tilt.
		var pitch:float=rig.target_pitch if body.launching else -rig.brake_pitch*0.32
		var roll:float=-rig.launch_side if body.launching else rig.brake_roll*0.32
		for i in chains.size():
			goals[i]=Vector4(-pitch*0.45,0,roll*0.6,-pitch*chains[i].flex_sign*0.65)
		c.reason="RULE"
		if c.phase>=4 and c.adaptive:
			if c.error_n<850 or c.mask==0 or c.capacity<1:
				cooldown=0
				reason="HOLD"
				best=sampled.duplicate()
			elif cooldown<=0:
				search(body,c)
				cooldown=5
			else: cooldown-=1
			goals=best.duplicate()
			c.reason=reason
		# Retract the old foot sweep; the contact planner owns it on approach.
		for i in chains.size():
			var before:=Vector2(rig.lateral_delta[i],rig.swing_delta[i]).length()
			var rate:float=body.machine.factor("KNEE_"+body.legs.SIDES[i])*4
			var step:=Vector2(-rig.lateral[i],-rig.swing[i]).limit_length(rate*dt)
			rig.lateral_delta[i]=step.x
			rig.swing_delta[i]=step.y
			rig.requested_w=maxf(0,rig.requested_w+(step.length()-before)*9000/dt)
	for i in chains.size():
		var side:String=body.legs.SIDES[i]
		if body.online():
			rig.requested_w+=chains[i].plan(goals[i],body.machine.factor("HIP_"+side),body.machine.factor("KNEE_"+side),dt)

var best:=[]
# Local sensitivity proposes joint-space directions. Each full candidate is
# judged by reallocating all jets, including the change in moment arms.
func search(body,c) -> void:
	best=sampled.duplicate()
	reason="HOLD"
	var gradients:=[]
	for i in chains.size():
		var j=chains[i]
		var g:=Vector4.ZERO
		for a in 4:
			if a==3 and c.thigh: continue # A knee hinge cannot steer its parent.
			var delta:=Vector4.ZERO
			delta[a]=0.04
			g[a]=merit(body,c,j.evaluate(j.q+delta))-merit(body,c,j.evaluate(j.q-delta))
		var side:String=body.legs.SIDES[i]
		var hip:float=body.machine.factor("HIP_"+side)
		g*=Vector4(hip,hip,hip,body.machine.factor("KNEE_"+side))
		gradients.append(g.normalized())
	var score:float=c.error_n-100
	for mode in ["HIP","KNEE","BOTH","RETURN"]:
		if c.thigh and mode in ["KNEE","BOTH"]: continue
		var points:=[]
		var axes:=[]
		var candidate:=[]
		var cost:=0.0
		for i in chains.size():
			var j=chains[i]
			var d:Vector4=gradients[i]
			if mode=="HIP": d.w=0
			if mode=="KNEE": d=Vector4(0,0,0,signf(d.w))
			if mode=="RETURN": d=-j.q.normalized()
			var q:Vector4=(j.q+d.normalized()*minf(0.15,j.q.length() if mode=="RETURN" else 0.15)).clamp(-j.LIMIT,j.LIMIT)
			var pose:Dictionary=j.evaluate(q)
			# Keep the sole on its own side and out of the cabin.
			var rest:Vector3=body.legs.rest[i]
			if pose.foot.x*signf(rest.x)<1.25 or pose.foot.z*signf(rest.z)<1.2 or pose.knee.y>j.hip.y-0.15:
				q=j.q
				pose=j.evaluate(q)
			candidate.append(q)
			cost+=q.distance_to(j.q)*180+60*(q.length()-j.q.length())
			points.append(pose.knee-body.center_of_mass if c.mask&1 else c.neutral[i])
			axes.append((pose.thigh if c.thigh else pose.shin) if c.mask&2 else Vector3.UP)
		var fit:Dictionary=c.solve(points,axes)
		if fit.error+cost<score:
			score=fit.error+cost
			best=candidate
			reason=mode
			predicted_n=fit.error

func merit(body,c,pose:Dictionary) -> float:
	var arm:Vector3=pose.knee-body.center_of_mass
	var aim:Vector3=c.target+c.torque.cross(arm)/(c.LEVER_M*c.LEVER_M)
	return c.project(aim,pose.thigh if c.thigh else pose.shin).length()
