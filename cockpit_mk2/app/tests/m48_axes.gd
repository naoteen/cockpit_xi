extends "res://tests/m47_axes.gd"
const Chain=preload("res://scripts/physics/leg_chain.gd")

func run() -> void:
	var floor_body:=StaticBody3D.new()
	var col:=CollisionShape3D.new()
	col.shape=BoxShape3D.new()
	col.shape.size=Vector3(2000,1,2000)
	col.position.y=-0.5
	floor_body.add_child(col)
	root.add_child(floor_body)
	await physics_frame
	bench()
	var results:={}
	for name in ["C+","shin","thigh"]:
		options={"cone_deg":30,"adaptive":true}
		if name!="C+": options.merge({"m48":5,"thigh":name=="thigh"})
		var rows:={}
		for axis in 3:
			var item:=await rotate(axis)
			print(name," ",axis," ",item.coast_dps," ",item.stand)
			check(item.stand>=0,"rotation recovery "+name)
			rows[["pitch","yaw","roll"][axis]]=item
		rows.repeat=await repeat_jump(6)
		if name!="C+":
			for fault in ["failed","hot","power"]: rows[fault]=await rotate(1,fault)
		results[name]=rows
	var file:=FileAccess.open(OS.get_environment("SFS_REPORT")+"/axes.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(results,"  "))
	file.close()
	finish()

func bench() -> void:
	var j=Chain.new(Vector3.ZERO,Vector3(0,-2,0),Vector3(0,-4,0))
	var a:Dictionary=j.evaluate(Vector4.ZERO)
	var b:Dictionary=j.evaluate(Vector4(0,0,0,0.3))
	var d:Dictionary=j.evaluate(Vector4(0.2,0,0,-0.2))
	check(a.knee==b.knee and a.thigh==b.thigh and a.foot.distance_to(b.foot)>0.4,"only knee bends")
	check(d.knee.distance_to(a.knee)>0.3 and d.shin.distance_to(a.shin)<0.001,"hip rotates, knee counter-rotates")
	j.plan(Vector4.ONE,1,1,1.0/60)
	j.deliver(0,1.0/60)
	check(j.q==Vector4.ZERO,"no free servo movement")
	j.plan(Vector4.ONE,0,1,1.0/60)
	j.deliver(1,1.0/60)
	check(j.q.x==0 and j.q.w>0,"hip fault independent of knee")
	var ship:=Heavy.new()
	root.add_child(ship)
	Rig.install(ship,{"legs":true,"cone_deg":30,"m48":5})
	var c=ship.drive.bank.cone
	c.capacity=23000
	c.target=Vector3.UP*10000
	for count in [2,4,6]:
		var points:=[]
		var directions:=[]
		c.caps.resize(count)
		c.caps.fill(20000)
		for i in count:
			points.append(Vector3.RIGHT*(1 if i%2==0 else -1))
			directions.append(Vector3.UP)
		var fit:Dictionary=c.solve(points,directions)
		check(fit.forces.size()==count and fit.error<1,"allocation count "+str(count))
	ship.free()
