extends RefCounted
const WorldDynamics=preload("res://scripts/physics/world_dynamics.gd")
const SIDES:=["L","R","RL","RR"]
var sole: Array[Vector3]=[]
var rest: Array[Vector3]=[]
var stroke:=Vector4.ZERO
var phase:="IDLE"
var crouch:=false
var absorbed_j:=0.0
var shock_n:=Vector3.ZERO
var request:=Vector4.ZERO
var load_n:=Vector4.ZERO
var damper:=Vector4.ZERO
var desired:=Vector4.ZERO
var bottom_stop:=Vector4.ZERO
var normals: Array[Vector3]=[]
var hits: Array[Vector3]=[]
var touching: Array[bool]=[]
var physical: Array[bool]=[]
var active:=false
var landing_s:=0.0
var first_touch:=false
var stable:=false
var tilt:=0.0

func setup(body) -> void:
	body.physics_material_override=PhysicsMaterial.new()
	for side in SIDES:
		var point: Vector3=body.machine.definitions["FOOT_"+side].pose.origin
		rest.append(point)
		sole.append(point)
		normals.append(Vector3.UP)
		hits.append(Vector3.ZERO)
		touching.append(false)
		physical.append(false)

func observe(body,state: PhysicsDirectBodyState3D) -> void:
	physical.fill(false)
	body.hull_contact=false
	for n in state.get_contact_count():
		var index:=state.get_contact_local_shape(n)
		var shape=body.shape_owner_get_owner(body.shape_find_owner(index))
		var foot: int=body.feet.find(shape)
		if foot>=4: foot-=4
		if foot<0:
			body.hull_contact=true
		elif state.get_contact_local_normal(n).y>0.6:
			physical[foot]=true
	if not active:
		touching.assign(physical)
		body.foot_count=physical.count(true)
		body.contact=state.get_contact_count()>0
		body.ground=body.foot_count==4 and not body.hull_contact and absf(state.linear_velocity.y)<0.38 and body.global_basis.y.y>0.985
		for i in 4:
			load_n[i]=body.mass*body.cfg.gravity/maxi(1,body.foot_count) if physical[i] else 0.0
		publish(body)

func publish(body) -> void:
	var points:=PackedVector2Array()
	for i in 4:
		if touching[i]:
			var point: Vector3=body.to_global(sole[i])
			points.append(Vector2(point.x,point.z))
		body.support[SIDES[i]]={"sole":sole[i],"contact":touching[i],"normal":normals[i],"load":load_n[i],"estimated":not active,"valid":true}
	var com: Vector3=body.to_global(body.center_of_mass)
	stable=points.size()>=3 and Geometry2D.is_point_in_polygon(Vector2(com.x,com.z),Geometry2D.convex_hull(points))
	body.support.merge({"inside":stable,"phase":phase,"stroke":stroke,"shock_n":shock_n,"absorbed_j":absorbed_j,"landing_s":landing_s},true)

func swing_offset(body,i:int) -> Vector3:
	if not body.rig or body.rig.stage<1: return Vector3.ZERO
	var shift:=Vector3(body.rig.lateral[i],0,body.rig.swing[i])
	if body.rig.linkage: shift+=body.rig.linkage.feet[i]
	return shift

func passive(body,dt: float) -> void:
	if body.linear_velocity.y> -1.05 or body.global_basis.y.y<0.65: return
	var space: PhysicsDirectSpaceState3D=body.get_world_3d().direct_space_state
	for i in 4:
		var point: Vector3=body.to_global(sole[i])
		var speed: float=-body.linear_velocity.y
		var ray:=PhysicsRayQueryParameters3D.create(point+Vector3.UP,point-Vector3.UP*(speed*dt+0.03),body.collision_mask,[body.get_rid()])
		var hit:=space.intersect_ray(ray)
		if hit.is_empty() or hit.normal.y<0.65 or hit.collider is RigidBody3D: continue
		# A passive cross-link limits differential compression when the pump is off.
		var limit: float=body.cfg.stroke_m
		if absf(body.global_basis.z.y)>0.012 or absf(body.linear_velocity.z)>3.0:
			limit=minf(limit,minf(minf(stroke.x,stroke.y),minf(stroke.z,stroke.w))+0.078)
		var travel:=minf(limit-stroke[i],speed*dt-(point.y-hit.position.y))
		if travel<=0: continue
		phase="ABSORB"
		stroke[i]+=travel
		sole[i]=rest[i]+Vector3.UP*stroke[i]+swing_offset(body,i)
		body.set_pose("FOOT_"+SIDES[i],Transform3D(Basis.IDENTITY,sole[i]))
		var knee: Vector3=body.machine.definitions["KNEE_"+SIDES[i]].pose.origin
		body.set_pose("KNEE_"+SIDES[i],Transform3D(Basis.IDENTITY,knee+Vector3.UP*stroke[i]*0.5))
		var force:=minf(body.cfg.foot_limit_n,speed*body.cfg.damper_ns_m)
		var impulse:=Vector3.UP*force
		WorldDynamics.at_point(body,impulse,point)
		shock_n+=impulse
		absorbed_j+=force*speed*dt

func plan(body,dt: float) -> Vector4:
	request=Vector4.ZERO
	shock_n=Vector3.ZERO
	damper=Vector4.ZERO
	desired=Vector4.ZERO
	bottom_stop=Vector4.ZERO
	active=body.plant.available() and not body.hull_contact and body.global_basis.y.y>0.72
	if not active:
		phase="IDLE"
		first_touch=false
		landing_s=0.0
		passive(body,dt)
		return request
	var cfg: Dictionary=body.cfg
	var space: PhysicsDirectSpaceState3D=body.get_world_3d().direct_space_state
	var center: Vector3=body.to_global(body.center_of_mass)
	var heights:=Vector4.ZERO
	var gaps:=Vector4.ZERO
	var count:=0
	var mean:=0.0
	var low:=INF
	var up: Vector3=body.global_basis.y
	tilt=acos(clampf(up.y,-1,1))
	for i in 4:
		var point: Vector3=body.to_global(rest[i]+swing_offset(body,i))
		var ray:=PhysicsRayQueryParameters3D.create(point+Vector3.UP*1.4,point+Vector3.DOWN*5,body.collision_mask,[body.get_rid()])
		var hit:=space.intersect_ray(ray)
		gaps[i]=10.0
		if hit.is_empty() or hit.normal.y<0.65 or hit.collider is RigidBody3D: continue
		hits[i]=hit.position
		normals[i]=hit.normal
		heights[i]=hit.position.y
		mean+=heights[i]
		count+=1
		gaps[i]=point.y-heights[i]
		low=minf(low,gaps[i])
	if count>0: mean/=count
	var near: bool=low<4.5 and not body.launching
	var was_contact:=first_touch
	first_touch=false

	for i in 4:
		var side: String=SIDES[i]
		var factor: float=minf(body.machine.factor("KNEE_"+side),body.machine.factor("FOOT_"+side))
		var offset: Vector3=body.global_basis*(rest[i]+swing_offset(body,i))
		var level: float=heights[i]-mean
		var pre: float=clampf(level-(offset.y-rest[i].y),-cfg.extension_m,cfg.stroke_m-0.15)
		var target:=pre if near and gaps[i]<9.0 else 0.0
		var closing: Vector3=body.linear_velocity+body.angular_velocity.cross(hits[i]-center)
		var gap:=gaps[i]+stroke[i]*up.y
		var contact:=gaps[i]<9.0 and gap<=0.025+maxf(0,-closing.y*dt)
		# Predict the remaining stroke and apply the passive hard-stop
		# reaction before a fast foot crosses the terrain in one tick.
		if gaps[i]<9.0 and closing.y<0:
			var remaining: float=maxf(0.0,gaps[i]+cfg.stroke_m*up.y)
			var required: float=maxf(0.0,(-closing.y-remaining/dt)*body.mass/(4.0*dt))
			bottom_stop[i]=required
		if was_contact and gaps[i]<9.0 and gaps[i]+pre<=0.09 and not body.launching: contact=true
		touching[i]=contact or (physical[i] and gaps[i]<9.0)
		if touching[i]:
			first_touch=true
			var compression:=clampf(-gaps[i]/up.y,-cfg.extension_m,cfg.stroke_m)
			target=clampf(maxf(compression,compression-closing.y*dt),-cfg.extension_m,cfg.stroke_m)
			var error:=compression-level-(0.32 if crouch else 0.0)
			if body.rig and body.rig.preload_s>0: error-=body.rig.support_bias(rest[i])
			var com: Vector3=body.center_of_mass
			var weight: float=body.mass*cfg.gravity*0.25*(1.0+com.x/rest[i].x)*(1.0+com.z/rest[i].z)
			var damping: float=-closing.y*cfg.damper_ns_m
			damper[i]=clampf(damping,0,cfg.foot_limit_n)*factor
			var center_speed: float=body.linear_velocity.y
			var height_error: float=mean+body.stance_m-body.global_position.y-(0.32 if crouch else 0.0)
			var base: float
			if center_speed< -1.0: base=weight-center_speed*51000
			else:
				var recovery_speed:=clampf(height_error*4.5,-0.35,0.35)
				base=weight+(recovery_speed-center_speed)*cfg.damper_ns_m
			var balance: float=(error-height_error)*cfg.spring_n_m-(closing.y-center_speed)*cfg.balance_damping
			if tilt>0.15:
				balance-=(closing.y-center_speed)*35000.0
			var spring: float=base+balance
			if center_speed>0 and not body.launching: spring=clampf(spring,0.0,weight*2.0)
			if body.launching: spring=maxf(0,weight*(1-body.drive.lift/(body.mass*cfg.gravity)))
			desired[i]=clampf(spring,0,cfg.foot_limit_n)*factor
			if body.launching and spring<=0 and body.linear_velocity.y>0:
				touching[i]=false
				target=move_toward(stroke[i],0.0,dt*cfg.stand_rate)
			var work: float=desired[i]*maxf(0,closing.y)
			request[i]=work/0.70+absf(target-stroke[i])*weight*0.12/dt
		else:
			request[i]=absf(target-stroke[i])*6000/dt
		var rate: float=cfg.stand_rate if touching[i] else 4.5
		stroke[i]=move_toward(stroke[i],target,dt*rate*factor) if not touching[i] else target
		sole[i]=rest[i]+Vector3.UP*stroke[i]+swing_offset(body,i)
		# The rigid sole is the mechanical stop. Leave clearance for the
		# compliant contact until the cylinder runs out of travel.
		var foot: Vector3=sole[i]
		if touching[i] and stroke[i]<cfg.stroke_m: foot.y+=0.035
		var local_normal: Vector3=body.global_basis.inverse()*normals[i]
		var sole_basis:=Basis(Quaternion(Vector3.UP,local_normal)) if near and gaps[i]<9.0 else Basis.IDENTITY
		if body.rig and body.rig.enabled.get("ankle",false):
			sole_basis = body.rig.ankle_request(i,sole_basis.y,dt,factor if body.online() else 0.0)
		body.set_pose("FOOT_"+side,Transform3D(sole_basis,sole[i]))
		body.shapes["FOOT_"+side].position+=Vector3.UP*(foot.y-sole[i].y)
		var knee: Vector3=body.machine.definitions["KNEE_"+side].pose.origin
		if body.rig and body.rig.stage>=1:
			body.rig.pose_leg(body,i,knee+Vector3((sole[i].x-rest[i].x)*0.55,stroke[i]*0.5,(sole[i].z-rest[i].z)*0.55))
		else:
			body.set_pose("KNEE_"+side,Transform3D(Basis.IDENTITY,knee+Vector3.UP*stroke[i]*0.5))
		var joint: Dictionary=body.machine.states["KNEE_"+side]
		joint.rate=(stroke[i]-joint.angle)/dt
		joint.angle=stroke[i]
	body.foot_count=touching.count(true)
	first_touch=body.foot_count>0
	body.contact=first_touch or body.hull_contact
	landing_s=landing_s+dt if first_touch else 0.0
	phase="PRE-LAND" if near else "IDLE"
	if first_touch:
		phase="ABSORB" if landing_s<0.12 else "BRACE"
	body.leg=clampf(1-(stroke.x+stroke.y+stroke.z+stroke.w)/1.28,0,1)
	return request

func deliver(body,dt: float) -> void:
	if not active: return
	var ratio: float=body.plant.ratio("legs")
	var center: Vector3=body.to_global(body.center_of_mass)
	load_n=Vector4.ZERO
	for i in 4:
		if not touching[i]: continue
		var arm: Vector3=hits[i]-center
		var speed: Vector3=body.linear_velocity+body.angular_velocity.cross(arm)
		if body.rig and body.rig.stage>=4 and landing_s<=dt:
			# The displacement consumed by this tick was delivered on the
			# preceding tick. Use its rate only while the sole is moving.
			speed+=body.global_basis*body.rig.contact_velocity[i]
			body.rig.touch_speed=Vector2(speed.x,speed.z).length()
		var force: float=maxf(bottom_stop[i],lerpf(damper[i],desired[i],ratio))
		var shear:=(-Vector3(speed.x,0,speed.z)*46000).limit_length(force*0.85)
		var applied:=Vector3.UP*force+shear
		WorldDynamics.at_point(body,applied,hits[i])
		load_n[i]=force
		shock_n+=applied
		absorbed_j+=maxf(0,-applied.dot(speed))*dt
	publish(body)
	body.ground=stable and body.foot_count==4 and not body.hull_contact and tilt<0.06 and absf(body.linear_velocity.y)<0.48 and body.angular_velocity.length()<0.42
	if body.ground and landing_s>=0.12: phase="STAND"
