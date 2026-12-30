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
	draw_rect(Rect2(16,size.y-78,550,62),Color("07111cdd"))
	draw_string(font,Vector2(28,size.y-53),"5 FORWARD    6 SIDE JUMP    7 DIAGONAL    /    "+["FORWARD","SIDE","DIAGONAL"][demo.direction],0,-1,16,MAIN)
	draw_string(font,Vector2(28,size.y-29),"1 SIDE   2 REAR   3 SLOW   4 REAL TIME   R REPLAY   ESC EXIT",0,-1,16)
