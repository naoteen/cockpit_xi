extends Control
var demo
const MAIN:=Color("ffbd58")
const FCS:=Color("49ebff")

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter=Control.MOUSE_FILTER_IGNORE

func _draw() -> void:
	var body=demo.body
	if not is_instance_valid(body): return
	var camera: Camera3D=demo.world.camera
	var bank=body.drive.bank
	if bank.cone and demo.guides and bank.cone.axes.size()==bank.cone.neutral.size():
		for i in bank.cone.axes.size(): draw_cone(body,camera,bank,i)
	var force:=Vector3.ZERO
	var main:=Vector3.ZERO
	for i in bank.ports.size():
		var port: Dictionary=bank.ports[i]
		var f: Vector3=port.direction*bank.actual[i]
		if port.bus=="thrust": main+=f
		else: force+=f
		if f.length()<100: continue
		var pose:Transform3D=body.get_global_transform_interpolated()
		var p: Vector3=pose*(body.center_of_mass+port.arm_m)
		var color:=MAIN if port.bus=="thrust" else FCS
		var length:float=f.length()/port.max_n*(5.2 if port.bus=="thrust" else 3.6)
		var a:=camera.unproject_position(p)
		var b:=camera.unproject_position(p+pose.basis*f.normalized()*length)
		if bank.cone and port.bus=="attitude":
			b=camera.unproject_position(p+pose.basis*f.normalized()*(0.6+length))
		if a.distance_to(b)<4: continue
		var delta:=a.direction_to(b)
		draw_line(a,b,Color("07111c"),6,true)
		draw_line(a,b,color,3,true)
		draw_colored_polygon(PackedVector2Array([b,b-delta.rotated(0.42)*12,b-delta.rotated(-0.42)*12]),color)
	var font:=ThemeDB.fallback_font
	draw_rect(Rect2(16,16,445,155),Color("07111cdd"))
	var name: String=body.mode()
	draw_string(font,Vector2(30,45),"BULWARK    /    "+name+"    /    "+("0.25x" if Engine.time_scale<1 else "1x"),0,-1,21)
	var angle:float=rad_to_deg((body.global_basis*main).angle_to(Vector3.UP)) if main.length()>100 else 0.0
	draw_string(font,Vector2(30,76),"MAIN   %6.1f kN     %s" % [main.length()/1000,"%.1f°" % angle if main.length()>100 else "--"],0,-1,20,MAIN)
	draw_string(font,Vector2(30,104),"FCS     %6.1f kN     %6.1f Nm" % [force.length()/1000,body.drive.last.get("fcs_nm",Vector3.ZERO).length()],0,-1,18,FCS)
	var s:Vector4=body.legs.stroke
	draw_string(font,Vector2(30,132),"PITCH   %+.1f°     FL %+.2f   RL %+.2f m" % [body.rotation_degrees.x,s.x,s.z],0,-1,18)
	draw_string(font,Vector2(30,157),"AGL %.1f m    FWD %+.1f    SIDE %+.1f m/s" % [body.height(),-body.linear_velocity.z,body.linear_velocity.x],0,-1,17)
	if bank.cone and not bank.cone.telemetry.is_empty():
		var c=bank.cone
		var x:=size.x-354
		draw_rect(Rect2(x,16,338,154),Color("07111ce6"))
		draw_string(font,Vector2(x+14,44),c.label(),0,-1,17,FCS)
		draw_string(font,Vector2(x+14,71),"LEG   %s     Σ %.1f kN"%[c.reason,c.telemetry.sum_n/1000],0,-1,17)
		draw_string(font,Vector2(x+14,98),"MISS   %.1f kN    %.1f kNm"%[c.telemetry.error_n.length()/1000,c.telemetry.error_nm.length()/1000],0,-1,17)
		draw_string(font,Vector2(x+14,126),"FORCE    /    CONE",0,-1,16,FCS)
		draw_string(font,Vector2(x+14,151),"REQUEST",0,-1,15,Color("f5a7ff"))
		draw_string(font,Vector2(x+116,151),"EXHAUST",0,-1,15,Color("ff9059"))
	draw_rect(Rect2(16,size.y-78,583,62),Color("07111cdd"))
	draw_string(font,Vector2(28,size.y-53),"5 FORWARD    6 SIDE JUMP    7 DIAGONAL   8 YAW   /   "+["FORWARD","SIDE","DIAGONAL","YAW"][demo.direction],0,-1,16,MAIN)
	draw_string(font,Vector2(28,size.y-29),"1 SIDE   2 REAR   3 SLOW   4 REAL TIME   R REPLAY   ESC EXIT",0,-1,16)
	if bank.cone and bank.cone.phase>=2:
		var q:Vector4=bank.cone.controller.sampled[0]
		draw_rect(Rect2(16,174,445,55),Color("07111ce6"))
		draw_string(font,Vector2(28,196),"FL HIP  P %+.1f°   Y %+.1f°   R %+.1f°"%[rad_to_deg(q.x),rad_to_deg(q.y),rad_to_deg(q.z)],0,-1,16)
		draw_string(font,Vector2(28,218),"KNEE  %+.1f°    /    %s AXIS"%[rad_to_deg(q.w),"THIGH" if bank.cone.thigh else "SHIN"],0,-1,16,Color("93ffad"))
	draw_rect(Rect2(size.x-495,size.y-103,479,87),Color("07111cdd"))
	draw_string(font,Vector2(size.x-484,size.y-79),"M4.8    F5  SHIN    /    F6  THIGH      30°",0,-1,17,Color("93ffad"))
	draw_string(font,Vector2(size.x-484,size.y-53),"F1  M4.6      F2  0°      F3  15°      F4  30°",0,-1,16,FCS)
	draw_string(font,Vector2(size.x-484,size.y-29),"J  AUTO / RULE      G  A0 – A3      V  GUIDES",0,-1,16)

func draw_cone(body,camera:Camera3D,bank,i:int) -> void:
	var c=bank.cone
	var pose:Transform3D=body.get_global_transform_interpolated()
	var port:Dictionary=bank.ports[i+2]
	var pivot:Vector3=pose*(body.center_of_mass+port.arm_m)
	var axis:Vector3=pose.basis*c.axes[i]
	var u:=axis.cross(pose.basis.x).normalized()
	var v:=axis.cross(u)
	var p:=camera.unproject_position(pivot)
	if c.phase>=2:
		var h:=camera.unproject_position(pose*c.joints[i].hip)
		var f:=camera.unproject_position(pose*body.legs.sole[i])
		draw_polyline(PackedVector2Array([h,p,f]),Color("121825ce"),5,true)
		draw_line(h,p,Color("93ffad") if c.thigh else Color("d1deea90"),2.5,true)
		draw_line(p,f,Color("d1deea90") if c.thigh else Color("93ffad"),2.5,true)
		draw_circle(p,5,Color("93ffad"))
	var wire:=Color("56dce590")
	draw_circle(p,3,wire)
	draw_dashed_line(p,camera.unproject_position(pivot+axis*2.45),wire,1.5,4)
	if c.degrees>0:
		var rim:=PackedVector2Array()
		for j in 25:
			var a:=TAU*j/24
			var ray:Vector3=axis*c.cosine+(u*cos(a)+v*sin(a))*c.sine
			var q:=camera.unproject_position(pivot+ray*2.45)
			if j%6==0: draw_line(p,q,wire,1,true)
			rim.append(q)
		draw_polyline(rim,wire,1.4,true)
	# Unconstrained local gradient at zero output, for direction only.
	var aim:Vector3=c.target+c.torque.cross(port.arm_m)/(c.LEVER_M*c.LEVER_M)
	if aim.length()>100:
		draw_dashed_line(p,camera.unproject_position(pivot+pose.basis*aim.normalized()*2.7),Color("f5a7ff"),2,5)
	var ratio:float=bank.actual[i+2]/port.max_n
	if ratio>0.005:
		var end:=camera.unproject_position(pivot-pose.basis*port.direction*(1.3+ratio*3))
		draw_line(p,end,Color("18121c"),5,true)
		draw_line(p,end,Color("ff9059"),2.5,true)
		draw_circle(end,3,Color("ff9059"))
