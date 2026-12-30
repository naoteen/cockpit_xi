extends Control

const Data = preload("res://scripts/ui/display_data.gd")
const Sphere = preload("res://scripts/ui/spherical_hud.gd")
const V = preload("res://scripts/ui/visual_profile.gd")
const WHITE := V.PRIMARY
const BLUE := V.SECONDARY
const CYAN := V.NAV
const AMBER := V.CAUTION
const RED := V.WARNING
var light := 0
var style := 0
var coordinates := false
var guides := true
var last_event := {}
var alert_text := ""
var alert_level := 0
var pulse := 0.0
var popup := ""
var popup_time := 0.0
const MODES := ["FLIGHT","LANDING","MINIMAL"]
const OUTSIDE := Vector2(-10000,-10000)
var camera: Camera3D
var cockpit
var training
var sphere := Sphere.new()
var aim_world := Vector3.ZERO
const CURSOR_RADIUS := 31.0
var auto_lock := false
var leveling := false
var tracking := false
var has_cursor := false
var console_pointer := false
var world_grid := true
var infrared_active := false
var font := SystemFont.new()
var obs := {}
var i := {}
var sw := {}
var cursor := 0
var cursor_label := ""
var feedback := ""
var feedback_t := 0.0
var rejected := false
var beam
var chase := false
var console := false
var looking := false
var fixture := "none"
var goal := 160.0
var trial_marker:Node3D
var legs := 0
var arrived := false
var preview := ""
var mode := 0
var brightness := 1.0
var night := false
var clock := 0.0
var nav_scan_time := -1.0
var beacon_clear := false
var enemy_clear := false
var enemy_position:=Vector3.ZERO
var observed_basis := Basis.IDENTITY
var velocity := Vector3.ZERO

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	font.font_names = PackedStringArray(["Bahnschrift","Yu Gothic UI","Meiryo","Noto Sans CJK JP"])
	font.font_weight = 500

func show_obs(snapshot: Dictionary) -> void:
	obs = snapshot
	i = obs.indications
	sw = obs.switches
	if valid("heading") and valid("pitch") and valid("roll"):
		observed_basis = Basis.from_euler(Vector3(deg_to_rad(v("pitch")),-deg_to_rad(v("heading")),deg_to_rad(v("roll"))))
	if valid("velocity_world"):
		velocity=obs.sensors.velocity_world.value
	elif not obs.sensors.has("velocity_world") and valid("lateral") and valid("forward") and valid("climb"):
		var horizontal := observed_basis * Vector3(v("lateral"),0,-v("forward"))
		# Recover the local vertical component from the sampled world climb.
		velocity = horizontal + observed_basis.y * ((v("climb")-horizontal.y)/observed_basis.y.y) if absf(observed_basis.y.y)>0.15 else Vector3.ZERO
	else:
		velocity = Vector3.ZERO

func notice(key: String, why: String) -> void:
	rejected = not why.is_empty()
	feedback = key+"  /  "+("受付" if why.is_empty() else why)
	feedback_t = 2.8

func _process(delta: float) -> void:
	pulse = maxf(0,pulse-delta)
	popup_time = maxf(0,popup_time-delta)
	feedback_t = maxf(0,feedback_t-delta)
	if feedback_t == 0:
		cursor_label = ""
	queue_redraw()

func valid(key: String) -> bool:
	return Data.valid(obs,key,clock)

func v(key: String) -> float:
	return obs.sensors[key].value if valid(key) else 0.0

func present(event: Dictionary) -> void:
	last_event = event
	if event.kind in ["info_popup","contact_acquired","mode_change"]:
		popup = event.label
		popup_time = 1.6
	if event.kind in ["system_warning","urgent_notice","caution"]:
		pulse = V.TRANSITION

func scaled(ink: Color) -> Color:
	var level := maxf(0.82 if ink in [RED,AMBER] else 0.0,brightness*V.LIGHT[style])
	return Color(ink*minf(level,1.14),ink.a)

func edge() -> Color:
	return Color(V.CONTRAST,maxf(0.75 if infrared_active or light==0 else 0.0,V.EDGE[style]))

func txt(p: Vector2,label: String,px: int,ink := WHITE,align := 1) -> void:
	p.x -= font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x*align/2.0
	if px>=13 or infrared_active:
		draw_string_outline(font,p,label,HORIZONTAL_ALIGNMENT_LEFT,-1,px,1,edge())
	draw_string(font,p,label,HORIZONTAL_ALIGNMENT_LEFT,-1,px,scaled(ink))

func stroke(a: Vector2,b: Vector2,ink := WHITE,thick := 1.25) -> void:
	if ink != BLUE or infrared_active:
		if style>0:
			draw_line(a,b,Color(scaled(ink),V.HALO[style]),thick+4.0,true)
		draw_line(a,b,edge(),thick+1.25,true)
	draw_line(a,b,scaled(ink),thick,true)

func arc(center: Vector2,r: float,a: float,b: float,ink: Color) -> void:
	draw_arc(center,r,a,b,32,edge(),2.5,true)
	draw_arc(center,r,a,b,32,scaled(ink),V.ARC_WIDTH,true)

func strokes(points: PackedVector2Array, ink: Color, width: float, alpha: float) -> void:
	if points.is_empty():
		return
	var core := scaled(ink)
	if alpha>=0.8:
		if style>0:
			draw_multiline(points,Color(core,V.HALO[style]),width+4,true)
		draw_multiline(points,edge(),width+1.15,true)
	draw_multiline(points,Color(core,core.a*alpha),maxf(1,width),true)

func project(point: Vector3) -> Vector2:
	if camera.is_position_behind(point):
		return OUTSIDE
	return camera.unproject_position(point)

func visible_point(point: Vector2, radius := 0.0) -> bool:
	return Rect2(Vector2.ZERO,size).grow(-radius).has_point(point) and not cockpit.screen_covered(camera,point,radius)

func bearing_marker() -> Vector2:
	var fix := Data.navigation_fix(obs,goal,clock)
	if chase or not beacon_clear or fix.is_empty():
		return OUTSIDE
	var xy := project(fix.position)
	return xy if visible_point(xy,size.y*0.051) else OUTSIDE

func nose_marker() -> Vector2:
	if not valid("heading") or not valid("pitch"):
		return OUTSIDE
	var xy := sphere.project(self,-observed_basis.z)
	return xy if visible_point(xy,23.0) else OUTSIDE

func pitch_line(deg: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for azimuth in [-19.0,-4.0,4.0,19.0]:
		pts.append(sphere.project(self,sphere.direction(azimuth,deg)))
	return pts

func landing_symbols() -> void:
	if not obs.has("landing") or console or mode==2: return
	var legs:Dictionary=obs.mk2.legs_m4
	if legs.main_active and valid("pitch") and valid("roll") and valid("heading"):
		var tip:=sphere.project(self,observed_basis.y)
		if not visible_point(tip,18):
			# The axial engine normally points above the forward field of view.
			# Show its horizontal component in the heading frame.
			var base:=Vector2(size.x*0.71,size.y*0.18)
			if visible_point(base,60):
				var axis:Vector2=legs.axis
				var end:=base+axis*34.0
				arc(base,13,0,TAU,BLUE)
				stroke(base,end,AMBER,2)
				arc(end,3,0,TAU,AMBER)
				txt(base+Vector2(0,39),"MAIN %.0f°" % legs.tilt,14,AMBER)
		else:
			for side in [-1,1]:
				stroke(tip+Vector2(0,-8),tip+Vector2(side*8,6),AMBER,2)
			stroke(tip+Vector2(-8,6),tip+Vector2(8,6),AMBER,2)
	var prediction:=Data.landing(obs,clock)
	if prediction.is_empty(): return
	var point:Vector3=prediction.point
	var center:=project(point)
	if not visible_point(center,20) or center.y>size.y*0.80:
		# The ground point is often below the panel during retro thrust.
		# Show its bearing at the edge, without pretending it is on screen.
		var local:Vector3=camera.global_basis.inverse()*(point-camera.global_position)
		var direction:=Vector2(local.x,-local.y).normalized()
		if direction.is_zero_approx(): direction=Vector2.DOWN
		var edge_point:Vector2=size*0.5+direction*minf(size.x*0.39,size.y*0.30)
		if visible_point(edge_point,40):
			for side in [-1,1]:
				stroke(edge_point,edge_point-direction.rotated(side*0.7)*12,AMBER,2)
			var label:=edge_point-direction*20
			if is_instance_valid(trial_marker) and trial_marker.visible:
				var anchor:=project(trial_marker.global_position)
				if anchor.distance_to(label)<65: label.x+=96
			txt(label,"LVL %.0f m" % prediction.distance_m,15,AMBER)
		return
	var radius:=clampf(prediction.spread_m*size.y/maxf(1,point.distance_to(camera.global_position)),15,64)
	var ink:=AMBER if prediction.horizontal_short or prediction.vertical_short else CYAN
	for n in 8:
		arc(center,radius,n*PI/4,n*PI/4+0.32,ink)
	for side in [-1,1]:
		stroke(center+Vector2(side*8,0),center+Vector2(0,6),ink,2)
		stroke(center+Vector2(side*8,0),center-Vector2(0,6),ink,2)
	var label:=center+Vector2(0,-20)
	if is_instance_valid(trial_marker) and trial_marker.visible and project(trial_marker.global_position).distance_to(label)<80:
		label.x+=110
	if visible_point(label,55):
		txt(label,"LVL %.0f ±%.0f m" % [prediction.distance_m,prediction.spread_m],15,ink)

func projected_symbols() -> void:
	var nose := nose_marker()
	if nose != OUTSIDE:
		for side in [-1,1]:
			stroke(nose+Vector2(side*23,0),nose+Vector2(side*9,0),WHITE,2)
			stroke(nose+Vector2(side*9,0),nose+Vector2(side*3,6),WHITE,2)
	var vector := OUTSIDE
	if velocity.length()>0.75 and mode != 2 and (not obs.sensors.has("velocity_world") or valid("velocity_world")):
		vector = sphere.project(self,velocity.normalized())
		if visible_point(vector,18.0):
			arc(vector,9,0,TAU,CYAN)
			for side in [-1,1]:
				stroke(vector+Vector2(side*9,0),vector+Vector2(side*16,0),CYAN)
			stroke(vector+Vector2(0,-9),vector+Vector2(0,-15),CYAN)
	var marker := bearing_marker()
	if marker != OUTSIDE:
		var w := size.y*(0.045 if mode==1 else 0.032)
		for side in [-1,1]:
			stroke(marker+Vector2(side*w,w*0.29),marker+Vector2(side*w*0.40,-w*0.43),CYAN,2)
			stroke(marker+Vector2(side*w,w*0.29),marker+Vector2(side*w*0.55,w*0.29),CYAN,2)
		var fix := Data.navigation_fix(obs,goal,clock)
		var label := marker+Vector2(0,-w*0.68)
		if vector.distance_to(label)<40:
			label.y -= 24
		if visible_point(label,45.0) and label.distance_to(nose)>44 and (absf(label.y-size.y*0.43)>40 or absf(absf(label.x-size.x/2)-size.x*0.33)>90):
			txt(label,"%s  %.0f m" % [fix.label,fix.distance],17,CYAN)

func tape(x: float, y: float, key: String,label: String, sign: float, signed := false) -> void:
	var ok := valid(key)
	var at := Vector2(x,y)
	var ink := PackedVector2Array()
	var stops := PackedVector2Array()
	for side in [-1,1]:
		var a := at+Vector2(-sign*41,side*17)
		var b := at+Vector2(sign*28,side*17)
		var c := at+Vector2(sign*49,side*6)
		stops.append_array(PackedVector2Array([a+Vector2(0,-side*6),a,a,b,b,c]))
		var cap := at+Vector2(sign*31,side*136)
		stops.append_array(PackedVector2Array([cap,cap+Vector2(sign*23,0)]))
		for n in 16:
			var h := 26.0+6.8*n
			var p := at+Vector2(sign*(45.0-h*h*0.00078),side*h)
			ink.append_array(PackedVector2Array([p,p+Vector2(sign*4,0)]))
	txt(at+Vector2(0,-33),label,V.LABEL,WHITE)
	txt(at+Vector2(-sign*4,8),"%.1f" % v(key) if ok else "---",V.READOUT,WHITE)
	strokes(stops,WHITE,1.3,0.82)
	if ok:
		var reading := v(key)
		for step in range(-13,14):
			var base := floori(reading/2.0)*2+step*2
			var dy := (reading-base)*5.5
			if (signed or base>=0) and absf(dy)<132 and absf(dy)>22:
				var p := at+Vector2(sign*(54.0-dy*dy*0.00078),dy)
				ink.append_array(PackedVector2Array([p,p+Vector2(sign*(21 if base%10==0 else 11),0)]))
	strokes(ink,WHITE,1.25,0.72)

func enemy_marker() -> Vector2:
	if not enemy_clear or chase or not i.get("live",false) or beam==null or not is_instance_valid(beam.drone):
		return OUTSIDE
	if beam.drone.exploded or beam.drone.landed:
		return OUTSIDE
	var at := project(enemy_position)
	return at if visible_point(at,14.0) else OUTSIDE

func draw_enemy() -> void:
	var at := enemy_marker()
	if at==OUTSIDE:
		return
	var a:=at+Vector2(-29,-19)
	var b:=at+Vector2(29,-19)
	var c:=at+Vector2(0,31)
	strokes(PackedVector2Array([a,b,b,c,c,a]),BLUE,1.85,0.86)

func projected_tracks() -> void:
	if training == null or not training.enabled:
		return
	for sample in training.presented_positions:
		var pos := project(sample)
		if visible_point(pos,16):
			var a := pos+Vector2(-12,-12)
			var b := pos+Vector2(12,-12)
			var c := pos+Vector2(12,12)
			var d := pos+Vector2(-12,12)
			strokes(PackedVector2Array([a,b,b,c,c,d,d,a]),BLUE,1.45,0.86)

func horizontal_position_tape(center: Vector2, key: String, label: String, sign: float) -> void:
	var ok := valid(key)
	txt(center+Vector2(0,-20),label,V.LABEL,WHITE)
	txt(center+Vector2(0,4),"%.1f" % v(key) if ok else "---",19,WHITE)
	if not ok:
		return
	var marks := PackedVector2Array()
	var reading := v(key)
	for step in range(-12,13):
		var base := floori(reading/2.0)*2+step*2
		var dx := (base-reading)*5.5*sign
		if absf(dx)<120.0 and absf(dx)>42.0:
			var p := center+Vector2(dx,-4)
			marks.append_array(PackedVector2Array([p,p+Vector2(0,14 if base%10==0 else 6)]))
	strokes(marks,WHITE,1.2,0.70)
	stroke(center+Vector2(0,11),center+Vector2(0,23),AMBER,1.7)

func lock_anchors() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for azimuth in [-90.0,90.0]:
		var ray: Vector3 = observed_basis*sphere.direction(azimuth,0.0)
		result.append({"at":sphere.project(self,ray),"ray":ray})
	return result

func lock_indicator(anchor: Dictionary, source: Vector3) -> Dictionary:
	var ray: Vector3 = anchor.ray
	var target := (source-camera.global_position).normalized()
	# Follow the great circle toward the source, even when it is behind the eye.
	var tangent := target-ray*target.dot(ray)
	if tangent.length_squared()<0.000001:
		var reference := observed_basis.y if absf(ray.dot(observed_basis.y))<0.9 else observed_basis.x
		tangent = reference-ray*reference.dot(ray)
	var ahead := sphere.project(self,(ray+tangent.normalized()*0.04).normalized())
	return {"at":anchor.at,"heading":(ahead-Vector2(anchor.at)).normalized(),"tangent":tangent.normalized()}

func warning_lines(center: Vector2, dir: Vector2) -> PackedVector2Array:
	var wing := dir.orthogonal()*size.y*0.075
	var lines := PackedVector2Array()
	for offset: float in [-0.025,0.025]:
		var tip := center+dir*(offset+0.035)*size.y
		var rear := tip-dir*size.y*0.07
		lines.append_array(PackedVector2Array([rear+wing,tip,tip,rear-wing]))
	return lines

func projected_lock() -> void:
	if training == null or not training.enabled:
		return
	var sources: Array[Vector3] = training.warning_sources()
	if sources.is_empty():
		return
	var anchors := lock_anchors()
	if sources.size()==2 and anchors.size()==2:
		var first := (sources[0]-camera.global_position).normalized()
		var second := (sources[1]-camera.global_position).normalized()
		# Assign one source to each side, minimizing their angular separations.
		if first.dot(anchors[0].ray)+second.dot(anchors[1].ray)<second.dot(anchors[0].ray)+first.dot(anchors[1].ray):
			sources.reverse()
	for index in anchors.size():
		var indicator := lock_indicator(anchors[index],sources[mini(index,sources.size()-1)])
		var ray: Vector3 = anchors[index].ray
		var tangent: Vector3 = indicator.tangent
		var perpendicular := ray.cross(tangent).normalized()
		var points := PackedVector2Array()
		var forward: Vector3 = -camera.global_basis.z
		var bounds := Rect2(Vector2.ZERO,size).grow(8)
		# A hollow spear with swept shoulders, drawn directly on the HUD sphere.
		var tip := (ray+tangent*0.16).normalized()
		var tail := (ray-tangent*0.09).normalized()
		for side: float in [-1.0,1.0]:
			var shoulder := (ray-tangent*0.04+perpendicular*0.12*side).normalized()
			points.append_array(sphere.line(self,tip,shoulder,forward,bounds))
			points.append_array(sphere.line(self,shoulder,tail,forward,bounds))
		points.append_array(sphere.line(self,tail, (ray-tangent*0.18).normalized(),forward,bounds))
		strokes(points,RED,V.WARNING_WIDTH,1.0)

func sensor_mark() -> void:
	var age := clock-nav_scan_time
	if training != null and training.enabled and training.last_scan>=0:
		age = training.time-training.last_scan
	elif nav_scan_time<0.0 or preview != "":
		return
	if age>0.12:
		return
	var at := sphere.anchor(self,0,34)
	if visible_point(at,38):
		var ink := Color(BLUE,1.0-age/0.12)
		strokes(PackedVector2Array([at+Vector2(-36,0),at+Vector2(-16,0),at+Vector2(16,0),at+Vector2(36,0)]),ink,1.0,ink.a)
		txt(at+Vector2(0,4),"SCAN",12,BLUE)

func reticle_lines(center: Vector2) -> PackedVector2Array:
	var lines := PackedVector2Array()
	for angle in [90.0,210.0,330.0]:
		var radial := Vector2.from_angle(deg_to_rad(angle))
		lines.append_array(PackedVector2Array([center,center+radial*CURSOR_RADIUS]))
	return lines

func projected_cursor() -> void:
	if not has_cursor or aim_world.length_squared()<0.1:
		return
	var p := sphere.project(self,aim_world)
	if not visible_point(p,36):
		return
	var tint := AMBER if training != null and training.enabled else WHITE
	if auto_lock:
		tint=AMBER if tracking else WHITE
		arc(p,CURSOR_RADIUS,0,TAU,tint)
	strokes(reticle_lines(p),tint,2.0,1.0)
	if preview=="" and i.get("live",false) and beam!=null and is_instance_valid(beam.drone):
		txt(p+Vector2(0,49),("LOCK" if tracking else "AUTO") if auto_lock else "MAN",13,tint)

func startup_hint() -> String:
	if arrived:
		if sw.arm: return "5  推進を解除"
		if sw.bus: return "3  主母線を切断"
		if i.gen == "ONLINE": return "2  発電機を停止"
		if sw.battery: return "1  バッテリーを切る"
		return ""
	if not i.live or sw.arm or i.alert > 1:
		return ""
	if i.gen == "STARTING": return "発電機始動中"
	if i.gen == "OFF": return "2  発電機を始動"
	if not sw.bus: return "3  主母線を接続"
	if sw.cooling == "OFF": return "4  冷却を AUTO に"
	if valid("pump") and v("pump") > 0: return "5  推進を ARM"
	return ""

func _draw() -> void:
	if obs.is_empty() or camera == null:
		return
	var mid := size.x/2.0
	var stale:bool = clock-float(obs.sim_time_s)>Data.MAX_AGE or clock+0.00001<obs.sim_time_s
	if i.live and not stale and not chase:
		# Keep instrument spacing readable across panoramic fields of view.
		var spread := maxf(1.0,tan(deg_to_rad(camera.fov*0.5))/tan(deg_to_rad(30.0)))
		var heading_height := rad_to_deg(atan(tan(deg_to_rad(21.0))*spread))
		if mode != 2 and valid("pitch") and valid("roll"):
			sphere.draw(self)
			if world_grid:
				sphere.draw_world_ticks(self)
			for sector in [0.0,90.0,180.0,270.0]:
				var east: bool = sector==0.0 or sector==180.0
				var position_tape := sphere.anchor(self,sector,rad_to_deg(atan(tan(deg_to_rad(14.0))*spread)))
				if visible_point(position_tape,112):
					horizontal_position_tape(position_tape,"east" if east else "north","X  m / E" if east else "Y  m / N",1.0 if sector==0.0 or sector==270.0 else -1.0)
		if mode != 2 and not console:
			for side in [-1,1]:
				var tape_pos := sphere.anchor(self,side*rad_to_deg(atan(tan(deg_to_rad(34.0))*spread)),4)
				if visible_point(tape_pos,87):
					tape(tape_pos.x,tape_pos.y,("airspeed" if obs.has("sfs") else "speed") if side<0 else "altitude_agl",("TAS  m/s" if obs.has("sfs") else "SPD  m/s") if side<0 else "AGL  m",-side)
			var readout_az := rad_to_deg(atan(tan(deg_to_rad(25.5))*spread))
			var left := sphere.anchor(self,-readout_az,-19)
			var right := sphere.anchor(self,readout_az,-19)
			if visible_point(left,37):
				txt(left,"V/S %+.1f m/s  ·  LIFT %.1f kN" % [v("climb"),v("lift")/1000.0],14,WHITE)
			if visible_point(right,37):
				if obs.has("mk2"):
					txt(right,"LEG %d/%d  ·  BRAKE %d%%" % [i.support,obs.mk2.get("leg_count",2),obs.mk2.drive.brake*100],14,WHITE)
				else:
					txt(right,"GEAR %s  ·  %d/3" % [i.gear,i.support],14,WHITE)
		projected_symbols()
		landing_symbols()
		if Data.fresh(obs,obs.get("encounter",{}),clock) and not console:
			var echo:Dictionary=obs.encounter.value
			var center:=project(echo.position)
			if visible_point(center,36):
				var tint:=AMBER if echo.phase=="PULSE" and not echo.accepted else CYAN
				for side in [-1,1]:
					stroke(center+Vector2(side*17,-10),center+Vector2(side*17,10),tint)
					stroke(center+Vector2(side*17,-10),center+Vector2(side*9,-10),tint)
				txt(center+Vector2(0,-20),"ECHO  %.1f s" % echo.seconds if echo.phase=="PULSE" else "ECHO",16,tint)
		draw_enemy()
		projected_tracks()
		projected_lock()
		sensor_mark()
		if not console and (absf(camera.rotation.y)>0.53 or absf(camera.rotation.x)>0.38):
			txt(Vector2(28,81),"SPD   %.1f m/s" % v("speed") if valid("speed") else "SPD   ---",15,WHITE,0)
			txt(Vector2(size.x-28,81),"AGL   %.1f m" % v("altitude_agl") if valid("altitude_agl") else "AGL   ---",15,WHITE,2)
		if alert_text!="":
			var tint := RED if alert_level>=2 else AMBER
			txt(Vector2(mid,58),alert_text,18,tint)
			if pulse>0:
				stroke(Vector2(mid-125,65),Vector2(mid+125,65),tint,1+pulse*7)
		elif popup_time>0:
			var appear := clampf((1.6-popup_time)/V.TRANSITION,0,1)
			txt(Vector2(mid,55),popup,15,Color(CYAN,0.5+appear*0.5))
			stroke(Vector2(mid-64*appear,62),Vector2(mid+64*appear,62),CYAN)
		var badge: String="HUD  "+MODES[mode]
		if obs.has("mk2"):
			badge="MK II    "+obs.mk2.motion+("   /   NEG WORK" if obs.mk2.drive.get("negative_active",false) else "")
			if obs.mk2.has("flare"):
				badge+="   /   FLARE "+("ARM" if obs.mk2.flare else "OFF")
				if obs.mk2.launching: badge+="   %.1f s" % obs.mk2.launch_s
				elif obs.mk2.queued: badge+="   JUMP QUEUED"
				elif obs.mk2.launch_ready: badge+="   JUMP READY"
				elif obs.mk2.reason in ["RELEASE JUMP","LEG RECOVERY"]: badge+="   "+obs.mk2.reason
		if obs.has("sfs"):
			var f: Dictionary=obs.sfs
			badge="SFS   /   "+i.mode+"    "+("V/S AUTO" if f.hover else "LIFT MAN")+"   THR %+.0f%%   FAN %.0f%%   WING %.0f%%   BRK %.0f%%" % [100*f.throttle,100*f.fan_n/f.weight_n,100*f.wing_n/f.weight_n,100*f.opening]
			if f.speed_mode:
				badge=badge.replace("THR %+.0f%%" % (100*f.throttle),"SPD SET %.0f" % f.speed_set)
			if f.maneuver: badge+="   /   SLEW"
			elif f.tas>=25:
				badge+="   SLIP %+.1f°" % rad_to_deg(f.drive.beta)
			if not console and f.body_velocity_mps.length()>1.5:
				# Flight path uses all three components in the same frame.
				var path: Vector3=f.body_velocity_mps.normalized()
				var p:=project(camera.get_parent().to_global(path*150))
				if visible_point(p,36) and not camera.is_position_behind(camera.get_parent().to_global(path*150)):
					draw_arc(p,8,0,TAU,24,CYAN,1.6,true)
					for axis in [Vector2.RIGHT,Vector2.LEFT,Vector2.UP]: stroke(p+axis*8,p+axis*18,CYAN)
		if obs.has("landing"):
			var prediction:=Data.landing(obs,clock)
			if not prediction.is_empty():
				if prediction.horizontal_short: badge+="   /   H BRAKE"
				if prediction.vertical_short: badge+="   /   V BRAKE"
			if obs.mk2.legs_m4.saturated: badge+="   /   FCS SAT"
		if leveling: badge+="   /   LEVEL"
		txt(Vector2(mid,27),badge+("  /  IR" if infrared_active else ""),14,BLUE)
		var heading := "%03d°" % posmod(roundi(v("heading")),360) if valid("heading") else "---"
		for tag in [Vector2(0,heading_height),Vector2(90,heading_height),Vector2(180,heading_height),Vector2(270,heading_height),Vector2(0,60),Vector2(0,-58)]:
			var label := sphere.anchor(self,tag.x,tag.y)
			if visible_point(label,85) and label.y>82:
				txt(label,"HDG "+heading+"  /  "+i.mode,16)
				var attitude := "R %+.1f°   P %+.1f°   Y %+.1f°" % [v("roll"),v("pitch"),wrapf(v("heading"),-180,180)]
				txt(label+Vector2(0,20),attitude if valid("roll") and valid("pitch") and valid("heading") else "R ---   P ---   Y ---",14,BLUE)
	elif not chase:
		txt(Vector2(mid,45),"STALE" if stale else ("計器電源 OFF  /  P で復帰" if preview!="" else "計器電源 OFF  /  1 または BATT"),21,BLUE)
	projected_cursor()
	if training!=null and training.duel and i.live and not console:
		var combat: String = "D-07   /   "+training.opponent.action
		plaque(Vector2(size.x-248,89),Vector2(232,33 if beam.enabled else 55))
		txt(Vector2(size.x-26,113),combat,17,AMBER if training.phase=="LOCK" else CYAN,2)
		if not beam.enabled:
			txt(Vector2(size.x-26,135),"GUN   /   B · LT  ビーム",14,WHITE,2)
	if beam!=null and beam.enabled and i.live:
		draw_beam()
	if preview=="beam":
		return
	if preview != "":
		txt(Vector2(25,40),"PREVIEW  /  "+preview.to_upper()+"    LIGHT "+V.STYLE[light]+"    HUD "+V.STYLE[style],15,CYAN,0)
		txt(Vector2(size.x-25,40),"F2 MFD    V 照明    B HUD    P 電源    J 故障    M ACK    F12 撮影",14,WHITE,2)
	else:
		if fixture != "none":
			txt(Vector2(25,40),"TEST  /  "+fixture.to_upper(),17,AMBER,0)
		var hint := startup_hint()
		if guides and hint != "" and not stale:
			txt(Vector2(size.x-25,40),hint,17,AMBER,2)
	if feedback_t > 0:
		txt(Vector2(mid,size.y-66),feedback,19,RED if rejected else CYAN)
	if cursor_label != "":
		txt(Vector2(mid,size.y-44),cursor_label,19,CYAN)
	elif arrived:
		txt(Vector2(mid,size.y-44),"PAD ARRIVAL   ·   %02d" % legs,18,CYAN)
	if preview=="" and guides:
		if console_pointer:
			txt(Vector2(mid,size.y-19),"MFD 操作中    右ボタンを離すと照準に戻る",15,WHITE)
		elif not i.live or looking:
			txt(Vector2(mid,size.y-19),"右短押し  見回し切替    右長押し  MFD    F1  正面    F2  手元    F3  機外    F4  HUD",15,BLUE)


func plaque(pos: Vector2, span: Vector2) -> void:
	var points := PackedVector2Array([pos+Vector2(9,0),pos+Vector2(span.x,0),
		pos+span-Vector2(0,11),pos+span-Vector2(11,0),pos+Vector2(0,span.y),pos+Vector2(0,9)])
	draw_colored_polygon(points,Color("100f23bf"))
	points.append(points[0])
	draw_polyline(points,Color(scaled(BLUE),0.62),1,true)

func draw_beam() -> void:
	var mid := size.x*0.5
	var battery_mode: bool = not beam.replay and beam.world.get("mk2")==true
	var ready: bool = beam.world.ship.plant.beam_ready() if battery_mode else beam.cooldown<0.0001
	var charge: float = 1.0-beam.cooldown/beam.CHARGE
	var accent := CYAN if ready else AMBER
	var badge := "READY" if ready else "%.1f s" % beam.cooldown
	if battery_mode:
		var supply = beam.world.ship.plant
		charge = supply.free_energy()/supply.cfg.battery_j
		badge = "BATT %d%%" % roundi(100*charge) if ready else "BATT LOW"
	elif beam.status=="CHARGING":
		badge = "CHARGING"
	var pos := Vector2(22,21)
	if not beam.replay:
		pos.y = 83
	plaque(pos,Vector2(218,43))
	txt(pos+Vector2(14,20),"BEAM   /   "+badge,15,accent,0)
	for n in 24:
		var tick := pos+Vector2(15+n*8,32)
		draw_line(tick,tick+Vector2(6,0),scaled(accent) if n<charge*24 else V.GRID,4 if n%6==0 else 2,true)
	if not beam.replay:
		txt(pos+Vector2(0,63),"B / LT  機銃" if training.duel else "B / LT  機銃    R  標的再配置",14,WHITE,0)
		if beam.contact_key!="":
			txt(pos+Vector2(0,87),beam.contact_key+"   /   "+beam.status,14,AMBER,0)
		return
	var rate := "PAUSE" if beam.paused else "%.2f ×" % beam.RATE[beam.speed_index]
	var nameplate := "EXTERNAL" if chase else "COCKPIT"
	var target: String = beam.POINTS[beam.scenario]
	var state: String = beam.status
	var x := size.x-286.0
	plaque(Vector2(x,21),Vector2(264,43))
	txt(Vector2(x+12,40),nameplate+"    /    "+rate,15,CYAN,0)
	txt(Vector2(x+12,57),"D-07    "+target+"    "+state,13,AMBER,0)
	var bottom := size.y-65
	draw_rect(Rect2(0,bottom,size.x,65),Color("100f23df"))
	stroke(Vector2(23,bottom),Vector2(size.x-23,bottom),BLUE,2)
	stroke(Vector2(23,bottom),Vector2(23+(size.x-46)*beam.frame/beam.duration_frames(),bottom),CYAN,3)
	for time in [0.8,1.04,1.29,2.0]:
		var mark: float = 23.0+(size.x-46)*time*60.0/beam.duration_frames()
		stroke(Vector2(mark,bottom-4),Vector2(mark,bottom+4),AMBER,2)
	txt(Vector2(mid,bottom+24),"F3  視点切替     Z  機外拡大     ← →  回り込み     S  速度     SPACE  停止     .  コマ送り     R  再生     F6  表示",15,WHITE)
	txt(Vector2(mid,bottom+49),"1  コア     2  腕     3  推進器     4  センサー     5  脚     6  装甲     7  姿勢制御     /     T %+.2f s" % ((beam.frame-beam.FIRE_FRAME)/60.0),14,CYAN)
