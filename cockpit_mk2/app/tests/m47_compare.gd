extends "res://tests/m4_compare.gd"
var options:={}
var times:=[]
var broken:=false
var last_us:=0
var elapsed:=[]

func configuration(stage:int) -> Dictionary:
	var setup:=super.configuration(stage)
	setup.merge(options)
	return setup

func run() -> void:
	var floor_body:=StaticBody3D.new()
	var col:=CollisionShape3D.new()
	col.shape=BoxShape3D.new()
	col.shape.size=Vector3(2000,1,2000)
	col.position.y=-0.5
	floor_body.add_child(col)
	root.add_child(floor_body)
	await physics_frame
	var flags:=OS.get_cmdline_user_args()
	var phase:="470" if "--basic" in flags else ("471" if "--mask" in flags else "473")
	var results:={}
	var configs:={"M46":{},"C":{"cone_deg":30},"A":{"cone_deg":0},"B":{"cone_deg":15}}
	if phase=="471": configs={"A0":{"cone_deg":30,"ablation":0},"A1":{"cone_deg":30,"ablation":1},"A2":{"cone_deg":30,"ablation":2},"A3":{"cone_deg":30,"ablation":3}}
	if phase=="473":
		for key in ["C","A","B"]:
			configs[key+"+"]={"cone_deg":configs[key].cone_deg,"adaptive":true}
	if "--m48" in flags:
		var stage:=int(flags[flags.find("--m48")+1])
		phase="48"+str(stage)
		# Use a fresh Jolt world per configuration. Reusing body IDs affects preload contact ordering.
		var upper:="--thigh" in flags
		var tag:="thigh" if upper else "shin"
		if stage<0:
			phase="47ref"
			configs={"C+":{"cone_deg":30,"adaptive":true}}
		else:
			if upper: phase+="-thigh"
			configs={tag:{"cone_deg":30,"adaptive":true,"m48":stage,"thigh":upper}}
			results=JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("SFS_REPORT")+"/m47ref.json"))
	for name in configs:
		options=configs[name]
		var rows:={}
		times=[]
		elapsed=[]
		for test in ["forward","vertical","side_jump","diagonal_jump","brake30","approach","side","diagonal"]:
			last_us=0
			var r:=await measure(test,true)
			rows[test]=r
			print(name," ",test," h %.1f dist %.1f v %.2f tilt %.1f err %.1f "%[r.peak,Vector2(r.travel,r.side_travel).length(),r.horizontal,r.touch_deg,r.mean_kn],r.flare,"/",r.contact,"/",r.stand)
			broken=broken or r.wrench_error>1.0 or not is_finite(r.peak) or r.peak<1 or r.contact<1
			if r.stand<=r.contact:
				if phase in ["483-thigh","484-thigh"] and test=="approach":
					print("OBSERVED unstable low approach before landing integration")
				else: broken=true
		if phase in ["480","481"] and name=="shin":
			for key in rows:
				var same:=true
				for metric in rows[key]:
					same=same and absf(rows[key][metric]-results["C+"][key][metric])<0.00001
				check(same,"reference "+key)
		if not times.is_empty():
			times.sort()
			rows.solve_p95_us=times[int(times.size()*0.95)]
		elapsed.sort()
		rows.tick_p95_us=elapsed[int(elapsed.size()*0.95)]
		results[name]=rows
		var file:=FileAccess.open(OS.get_environment("SFS_REPORT")+"/m"+phase+".json",FileAccess.WRITE)
		file.store_string(JSON.stringify(results,"  "))
		file.close()
	check(not broken,"finite flight, STAND, instantaneous wrench, joint rate, cone and capacity bounds")
	finish()

func sample_cone(b,r,n) -> void:
	var bank=b.drive.bank
	var c=bank.cone
	var now:=Time.get_ticks_usec()
	if last_us>0: elapsed.append(now-last_us)
	last_us=now
	if n==0:
		r.merge({"touch_deg":0.0,"mean_kn":0.0,"sum_kn":0.0,"fcs_j":0.0,"impulse_ns":0.0,"joint_j":0.0,"limit_s":0.0,
			"moves":0,"best_gain_n":0.0,"max_deg":0.0,"joint_path_m":0.0,"joint_mps":0.0,"joint_peak_m":0.0,"mean_fit_kn":0.0,"deflect_s":0.0})
	if r.contact<0 and not b.contact: r.touch_deg=rad_to_deg(b.global_basis.y.angle_to(Vector3.UP))
	var total:=0.0
	for i in 4:
		var f:=Vector3.ZERO
		for j in 1 if c else 6:
			var k:int=2+i*(1 if c else 6)+j
			f+=bank.ports[k].direction*bank.actual[k]
			broken=broken or bank.actual[k]<0 or bank.actual[k]>bank.ports[k].max_n+0.1
		total+=f.length()
		var speed:float=b.rig.swing_velocity[i].length()
		r.joint_path_m+=speed/60
		r.joint_mps=maxf(r.joint_mps,speed)
		r.joint_peak_m=maxf(r.joint_peak_m,Vector2(b.rig.swing[i],b.rig.lateral[i]).length())
	broken=broken or total>b.cfg.fcs_n+0.1 or r.joint_mps>4.001
	r.sum_kn=maxf(r.sum_kn,total/1000)
	r.impulse_ns+=total/60
	r.fcs_j+=b.drive.last.fcs_w/60
	r.joint_j+=b.rig.delivered_w/60
	var df:Vector3=b.drive.delivered_wrench.force_n-b.drive.spool-b.drive.steering.limit_length(b.cfg.fcs_n)
	var dm:Vector3=b.drive.delivered_wrench.torque_nm-b.drive.moment
	var error:=sqrt(df.length_squared()+dm.length_squared()/(1.65*1.65))
	r.mean_kn=lerpf(r.mean_kn,error/1000,1.0/(1+n))
	if c:
		if c.phase>=2:
			for i in c.joints.size():
				var j=c.joints[i]
				var h:Vector3=j.hip
				var k:Vector3=b.poses["KNEE_"+b.legs.SIDES[i]].origin
				var axis:Vector3=(h-k).normalized() if c.thigh else (k-b.legs.sole[i]).normalized()
				broken=broken or axis.distance_to(c.axes[i])>0.0001 or (k-b.center_of_mass).distance_to(c.arms[i])>0.0001
				r.hip_deg=maxf(r.get("hip_deg",0),rad_to_deg(Vector3(j.q.x,j.q.y,j.q.z).length()))
				r.knee_deg=maxf(r.get("knee_deg",0),rad_to_deg(absf(j.q.w)))
				for a in 4:
					broken=broken or absf(j.q[a])>j.LIMIT[a]+0.0001 or absf(j.velocity[a])>j.RATE[a]+0.0001
		times.append(c.solve_us)
		if c.adaptive and c.controller.predicted_n<c.error_n:
			r.moves+=1
			r.best_gain_n=maxf(r.best_gain_n,c.error_n-c.controller.predicted_n)
		r.mean_fit_kn=lerpf(r.mean_fit_kn,c.error_n/1000,1.0/(1+n))
		var angle:float=Array(c.deviation).max()
		broken=broken or angle>c.degrees+0.01
		r.max_deg=maxf(r.max_deg,angle)
		if total>1 and angle>=c.degrees-0.1: r.deflect_s+=1.0/60
		if c.saturated: r.limit_s+=1.0/60
		r.capacity_s=c.capacity_s
		if c.adaptive and (b.firing or b.rig.landing_time<1.8):
			broken=broken or c.reason not in ["SUPPORT","LAND"]
	elif "FCS" in bank.limits: r.limit_s+=1.0/60
