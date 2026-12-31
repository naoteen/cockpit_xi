extends RefCounted
# M4.7. Forces and r x F are expressed in the R1 body frame about the fixed COM.
# Geometry is sampled after contact planning. A0..A3 mask only propulsion.
const LEVER_M:=1.65
var phase:=-1
var joints:=[]
var thigh:=false
var degrees:float
var mask:int
var adaptive:bool
var sine:float
var cosine:float
var neutral:=[]
var arms:=[]
var axes:=[]
var caps:=PackedFloat32Array()
var capacity:=0.0
var failed:=-1
var target:=Vector3.ZERO
var torque:=Vector3.ZERO
var main:=0.0
var controller=preload("res://scripts/control/wrench_legs.gd").new()
var reason:="RULE"
var desired:=[]
var valves:=[]
var impulse:=0.0
var fcs_j:=0.0
var limited_s:=0.0
var capacity_s:=0.0
var edge_s:=PackedFloat32Array()
var telemetry:={}
var error_n:=0.0
var actual_error_n:=0.0
var saturated:=false
var deviation:=PackedFloat32Array()
var solve_us:=0

func _init(body,bank,options:Dictionary) -> void:
	phase=options.get("m48",-1)
	thigh=phase>=3 and options.get("thigh",false)
	degrees=clampf(options.cone_deg,0,89)
	mask=clampi(options.get("ablation",3),0,3)
	adaptive=options.get("adaptive",false)
	sine=sin(deg_to_rad(degrees))
	cosine=cos(deg_to_rad(degrees))
	bank.ports.resize(2)
	bank.actual.resize(2)
	bank.request.resize(2)
	for side in body.legs.SIDES:
		var id:String="KNEE_"+side
		var arm:Vector3=body.machine.definitions[id].pose.origin-body.center_of_mass
		neutral.append(arm)
		if phase>=1:
			var origin:Vector3=body.machine.definitions["HIP_"+side].pose.origin
			joints.append(preload("res://scripts/physics/leg_chain.gd").new(origin,body.machine.definitions[id].pose.origin,body.legs.rest[joints.size()]))
		valves.append(Vector3.ZERO)
		caps.append(0)
		deviation.append(0)
		edge_s.append(0)
		bank.ports.append({"id":id+"_CONE","part_id":id,"arm_m":arm,"direction":Vector3.UP,
			"max_n":bank.layout.fcs_axis_n,"bus":"attitude"})
		bank.actual.append(0.0)
		bank.request.append(0.0)

	if phase>=2:
		controller=preload("res://scripts/control/joint_control.gd").new(joints)
		bank.rig.linkage=controller

func label() -> String:
	if phase>=2: return "M4.8.%d %s %.0f° A%d %s"%[phase,"THIGH" if thigh else "SHIN",degrees,mask,"AUTO" if adaptive else "RULE"]
	return "M4.7 %.0f° A%d %s"%[degrees,mask,"AUTO" if adaptive else "RULE"]

# Euclidean projection onto the circular cone, including its apex and the 0° ray.
func project(f:Vector3,axis:Vector3) -> Vector3:
	var axial:=axis.dot(f)
	if sine==0: return axis*maxf(0,axial)
	var lateral:=f-axis*axial
	var radius:=lateral.length()
	if radius*cosine<=axial*sine: return f
	var length:=axial*cosine+radius*sine
	if length<=0 or radius<0.00001: return Vector3.ZERO
	return (axis*cosine+lateral*(sine/radius))*length

# Projected gradient descent on a 6D residual. The step is bounded by the
# trace bound for the N [I; cross(r)/L] blocks. All trials start at zero.
func solve(points:Array,directions:Array) -> Dictionary:
	var out:=[]
	out.resize(points.size())
	out.fill(Vector3.ZERO)
	var df:=-target
	var dm:=-torque
	var norm:=float(points.size())
	for p:Vector3 in points: norm+=p.length_squared()/(LEVER_M*LEVER_M)
	var step:=1.0/norm
	var total:=0.0
	for iteration in 14:
		var gradient:=dm/(LEVER_M*LEVER_M)
		total=0
		for i in points.size():
			var f:Vector3=out[i]-(df+gradient.cross(points[i]))*step
			out[i]=project(f,directions[i]).limit_length(caps[i])
			total+=out[i].length()
		# Net vector per knee, summed before cancellation, as in M4.6.
		var scale:=minf(1.0,capacity/maxf(total,0.001))
		df=-target
		dm=-torque
		for i in points.size():
			out[i]*=scale
			df+=out[i]
			dm+=points[i].cross(out[i])
		# Any upward force replacing throttled main thrust costs no Y error.
		df.y-=minf(main,maxf(0,df.y))
		if df.length_squared()+dm.length_squared()/(LEVER_M*LEVER_M)<1: break
	return {"forces":out,"error":sqrt(df.length_squared()+dm.length_squared()/(LEVER_M*LEVER_M))}

func prepare(bank,drive,dt:float) -> float:
	var start:=Time.get_ticks_usec()
	var body=bank.rig.body_ref.get_ref()
	var machine=body.machine
	arms.clear()
	axes.clear()
	capacity=drive.cfg.fcs_n*machine.factor("ATT_ACT")
	main=drive.spool.y
	target=drive.steering.limit_length(drive.cfg.fcs_n)
	torque=drive.moment
	var closed:bool=drive.ground_lock or not body.online()
	if closed:
		target=Vector3.ZERO
		torque=Vector3.ZERO
	for i in neutral.size():
		var port:Dictionary=bank.ports[i+2]
		var knee:Vector3=body.poses[port.part_id].origin
		arms.append(knee-body.center_of_mass if mask&1 else neutral[i])
		var direction:Vector3=(joints[i].hip-knee).normalized() if thigh else (knee-body.legs.sole[i]).normalized()
		axes.append(direction if mask&2 else Vector3.UP)
		caps[i]=port.max_n*machine.factor(port.part_id) if i!=failed else 0.0
		if caps[i]<port.max_n: bank.limits.append(port.id+"/LIMIT")
	var fit:=solve(arms,axes)
	error_n=fit.error
	desired=fit.forces
	if adaptive or phase>=2: controller.choose(body,self,bank.rig,dt)
	var sum:=Vector3.ZERO
	var total:=0.0
	var response:=1.0-exp(-dt/0.035)
	for i in neutral.size():
		# Slew magnitude, but reproject immediately after any geometry or limit change.
		var mag:float=lerpf(valves[i].length(),desired[i].length(),response)
		var direction:Vector3=desired[i].normalized() if desired[i].length()>0.01 else valves[i].normalized()
		valves[i]=Vector3.ZERO if closed else project(direction*mag,axes[i]).limit_length(caps[i])
		total+=valves[i].length()
		sum+=valves[i]
	var scale:=minf(1.0,capacity/maxf(total,0.001))
	sum*=scale
	saturated=total>=capacity-1 or error_n>500
	if saturated and not bank.limits.has("FCS"): bank.limits.append("FCS")
	bank.fcs_spare_n=maxf(0,capacity-total)
	for i in neutral.size():
		valves[i]*=scale
		var port:Dictionary=bank.ports[i+2]
		port.arm_m=arms[i]
		port.direction=valves[i].normalized() if valves[i].length()>0 else axes[i]
		bank.actual[i+2]=valves[i].length()
		bank.request[i+2]=desired[i].length()
	solve_us=Time.get_ticks_usec()-start
	return maxf(0,main-sum.y)

func deliver(bank,drive,v:Vector3,omega:Vector3) -> Dictionary:
	var f:=Vector3.ZERO
	var m:=Vector3.ZERO
	for i in neutral.size():
		f+=valves[i]
		m+=arms[i].cross(valves[i])
	# In coast, pure rotation is mechanically impossible without lift. Allow
	# only the incidental cone contribution, never a second main burn.
	var scale:float=bank.guard(2,neutral.size(),f,drive.local_up)
	return drive.jet(f*scale,Vector3.ZERO,v,omega,m*scale)

func record(bank,drive,dt:float) -> void:
	var total:=0.0
	var f:=Vector3.ZERO
	var m:=Vector3.ZERO
	for i in neutral.size():
		var port:Dictionary=bank.ports[i+2]
		var n:float=bank.actual[i+2]
		total+=n
		f+=port.direction*n
		m+=port.arm_m.cross(port.direction*n)
		deviation[i]=rad_to_deg(axes[i].angle_to(port.direction)) if n>0.01 else 0.0
	impulse+=total*dt
	fcs_j+=drive.power.delivered.attitude*dt
	if saturated: limited_s+=dt
	if capacity>0 and total>=capacity-1: capacity_s+=dt
	for i in neutral.size():
		if bank.actual[i+2]>1 and deviation[i]>=degrees-0.1: edge_s[i]+=dt
	var df:=f-target
	df.y+=bank.actual[0]+bank.actual[1]-main
	var dm:=m-torque
	for i in 2: dm+=bank.ports[i].arm_m.cross(Vector3.UP*bank.actual[i])
	actual_error_n=sqrt(df.length_squared()+dm.length_squared()/(LEVER_M*LEVER_M))
	telemetry={"axes":axes,"target_n":target,"target_nm":torque,"main_n":main,"error_n":df,"error_nm":dm,
		"fit_n":error_n,"predicted_n":controller.predicted_n if adaptive else error_n,"actual_n":actual_error_n,"deflection_deg":deviation,"limited":saturated,"reason":reason,
		"axis_limit_s":edge_s,"capacity_s":capacity_s,"limited_s":limited_s,"leg_velocity":bank.rig.swing_velocity,
		"raw_filtered_n":drive.steering,"fcs_j":fcs_j,"joint_j":bank.rig.servo_j,"allocation_us":solve_us,
		"sum_n":total,"impulse_ns":impulse,"fcs_w":drive.power.delivered.attitude,"joint_w":bank.rig.delivered_w}
	if phase>=2:
		telemetry.joints_rad=controller.sampled
		telemetry.rate_rad_s=joints.map(func(j): return j.velocity)
		telemetry.goals_rad=controller.goals
