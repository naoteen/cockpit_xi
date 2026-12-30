extends RefCounted
# Impact travel is passive. Powered extension returns the legs to trim.
const STROKE:=0.66
const DAMPING:=89000.0
const FORCE_LIMIT:=350000.0
const SIDES:=["L","R"]
var rest: Array[Vector3]=[]
var sole: Array[Vector3]=[]
var contacts:=[false,false]
var normals:=[Vector3.ZERO,Vector3.ZERO]
var phase:="IDLE"
var crouch:=false
var request:=Vector2.ZERO
var delta_pos: Array[Vector3]=[Vector3.ZERO,Vector3.ZERO]
var stable:=false
var absorbed_j:=0.0
var lateral_j:=0.0
var shock_n:=Vector3.ZERO
var stroke:=Vector2.ZERO

func setup(body) -> void:
	body.physics_material_override=PhysicsMaterial.new()
	body.physics_material_override.friction=0.26
	for side in SIDES:
		var at: Vector3=body.machine.definitions["FOOT_"+side].pose.origin
		rest.append(at)
		sole.append(at)
	pose(body)

func footprint(body,n: int) -> PackedVector2Array:
	var result:=PackedVector2Array()
	var foot: Dictionary=body.machine.definitions["FOOT_"+SIDES[n]]
	for x in [-1,1]:
		for z in [-1,1]:
			var p: Vector3=body.to_global(sole[n]+Vector3(x*(foot.box.x/2-0.025),0,foot.com.z+z*(foot.box.z/2-0.025)))
			result.append(Vector2(p.x,p.z))
	return result

func contains(body, points: PackedVector2Array) -> bool:
	var p: Vector3=body.to_global(body.center_of_mass)
	return not points.is_empty() and Geometry2D.is_point_in_polygon(Vector2(p.x,p.z),Geometry2D.convex_hull(points))

func observe(body,state: PhysicsDirectBodyState3D) -> void:
	contacts=[false,false]
	normals=[Vector3.ZERO,Vector3.ZERO]
	body.hull_contact=false
	for n in state.get_contact_count():
		var index:=state.get_contact_local_shape(n)
		var collider=body.shape_owner_get_owner(body.shape_find_owner(index))
		var k: int=body.feet.find(collider)
		var normal:=state.get_contact_local_normal(n)
		if k<0:
			body.hull_contact=true
		elif normal.y>0.8:
			contacts[k]=true
			normals[k]=normal
	var area:=PackedVector2Array()
	body.foot_count=0
	for n in 2:
		if contacts[n]:
			area.append_array(footprint(body,n))
			body.foot_count+=1
	body.contact=state.get_contact_count()>0
	var projected:=contains(body,area)
	stable=projected and not body.hull_contact and body.global_basis.y.y>0.985
	body.ground=stable and absf(state.linear_velocity.y)<0.38 and state.angular_velocity.length()<0.25 and not body.jammed
	var total:=maxf(0,body.mass*body.cfg.gravity-body.drive.lift*body.global_basis.y.y)
	var split:=clampf((body.center_of_mass.x-sole[0].x)/(sole[1].x-sole[0].x),0,1)
	for n in 2:
		var fraction:=1.0 if body.foot_count==1 else (split if n==1 else 1-split)
		body.support[SIDES[n]]={"sole":sole[n],"normal":normals[n],"estimated":true,"valid":true,
			"load":total*fraction if contacts[n] else 0.0,"contact":contacts[n]}
	body.support.merge({"inside":projected,"phase":phase,"stroke":stroke,"shock_n":shock_n,"absorbed_j":absorbed_j,"assist":body.drive.lift/(body.mass*body.cfg.gravity)},true)

# Predict the crossing of each sole during this physics tick. A velocity
# damper consumes the incoming normal and tangential kinetic energy. Jolt
# catches bottom-out and supplies the remaining static contact reaction.
func absorb(body,dt: float) -> void:
	shock_n=Vector3.ZERO
	var v: Vector3=body.linear_velocity
	var changed:=false
	if body.global_basis.y.y>0.65 and v.y< -1.05:
		for n in 2:
			var side: String=SIDES[n]
			var authority: float=minf(body.machine.factor("KNEE_"+side),body.machine.factor("FOOT_"+side))
			# The ankle pivot may sit ahead of the contact patch centre.
			var foot: Dictionary=body.machine.definitions["FOOT_"+side]
			var origin: Vector3=body.to_global(sole[n]+Vector3.BACK*foot.com.z)
			var q:=PhysicsRayQueryParameters3D.create(origin+Vector3.UP,origin+Vector3.DOWN*(0.08+absf(v.y)*dt),body.collision_mask,[body.get_rid()])
			var hit: Dictionary=body.get_world_3d().direct_space_state.intersect_ray(q)
			if hit.is_empty() or authority<=0: continue
			var normal: Vector3=hit.normal
			if normal.y<0.65: continue
			var speed:=maxf(0,-v.dot(normal))
			var depth: float=speed*dt-(origin-hit.position).dot(normal)
			if depth<=0.0 or speed<0.25: continue
			var travel:=minf(STROKE-stroke[n],depth/maxf(0.5,body.global_basis.y.dot(normal)))
			if travel<=0: continue
			stroke[n]+=travel
			sole[n].y=rest[n].y+stroke[n]
			changed=true
			var load_n:=minf(minf(DAMPING*speed,FORCE_LIMIT)*authority,0.5*body.mass*speed/dt)
			var tangent:=v.slide(normal)
			var skid:=(-tangent*minf(32000,0.5*body.mass/dt)).limit_length(load_n*0.46)
			shock_n+=normal*load_n+skid
			lateral_j-=skid.dot(tangent)*dt
	phase="ABSORB" if changed else "IDLE"
	if changed:
		pose(body,dt)
		body.apply_central_force(shock_n)
		absorbed_j+=maxf(0,-shock_n.dot(v))*dt

func plan(body,dt: float) -> Vector2:
	request=Vector2.ZERO
	delta_pos=[Vector3.ZERO,Vector3.ZERO]
	absorb(body,dt)
	if phase=="ABSORB" or body.hull_contact or not body.plant.available():
		return request
	for n in 2:
		var side: String=SIDES[n]
		var authority:=1.0
		for joint in ["KNEE_","HIP_","ANKLE_","FOOT_"]:
			authority=minf(authority,body.machine.factor(joint+side))
		var desired:=0.36 if crouch and body.contact else 0.0
		var rate:=0.24*authority
		var rod: Vector3=body.machine.definitions["KNEE_"+side].mount.origin
		var angular: float=body.machine.definitions["KNEE_"+side].joint[2]
		rate=minf(rate,angular*authority*sqrt(maxf(0,rod.length_squared()-pow(absf(rod.y)-stroke[n]*0.5,2))))
		delta_pos[n].y=move_toward(stroke[n],desired,dt*rate)-stroke[n]
		request[n]=absf(delta_pos[n].y)*body.mass*body.cfg.gravity/(0.70*dt)
	return request

func deliver(body,dt: float) -> void:
	var fraction: float=body.plant.ratio("legs")
	if fraction<=0: return
	for n in 2:
		stroke[n]+=delta_pos[n].y*fraction
		sole[n].y=rest[n].y+stroke[n]
	pose(body,dt)

func pose(body,dt:=0.0) -> void:
	for n in 2:
		var suffix: String="_"+SIDES[n]
		var defs: Dictionary=body.machine.definitions
		var hip: Vector3=defs["HIP"+suffix].pose.origin
		var ankle: Vector3=sole[n]-defs["FOOT"+suffix].mount.origin
		var link: Vector3=defs["KNEE"+suffix].mount.origin
		var line:=ankle-hip
		var bend:=acos(clampf(line.length()/(2*link.length()),0,1))
		var tilt:=atan2(-line.z,-line.y)
		var change:=bend-atan2(-link.z,-link.y)
		var knee:=hip+link.rotated(Vector3.RIGHT,tilt+change)
		for k in 4:
			var id: String=["HIP","KNEE","ANKLE","FOOT"][k]+suffix
			var angle: float=[tilt+change,-2*change,change-tilt,0][k]
			var state: Dictionary=body.machine.states[id]
			state.rate=(angle-state.angle)/dt if dt>0 else 0
			state.angle=angle
			var pivot: Vector3=[hip,knee,ankle,sole[n]][k]
			var rotation: float=[tilt+change,tilt-change,0,0][k]
			body.set_pose(id,Transform3D(Basis(Vector3.RIGHT,rotation),pivot))
	body.leg=clampf(1-(sole[0].y+sole[1].y-2*rest[0].y)/0.72,0,1)
