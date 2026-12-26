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
	if valid("lateral") and valid("forward") and valid("climb"):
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

func projected_symbols() -> void:
	var nose := nose_marker()
	if nose != OUTSIDE:
		for side in [-1,1]:
			stroke(nose+Vector2(side*23,0),nose+Vector2(side*9,0),WHITE,2)
			stroke(nose+Vector2(side*9,0),nose+Vector2(side*3,6),WHITE,2)
	var vector := OUTSIDE
	if velocity.length()>0.75 and mode != 2:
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
	txt(Vector2(x,y-105),label,V.LABEL,WHITE)
	txt(Vector2(x,y+10),"%.1f" % v(key) if ok else "---",V.READOUT,WHITE)
	if not ok:
		return
	for step in range(-5,6):
		var base := floorf(v(key)/5.0)*5+step*5
		var top := y+(v(key)-base)*5.5
		if (signed or base >= 0) and absf(top-y)<87.0 and absf(top-y)>20.0:
			stroke(Vector2(x+sign*42,top),Vector2(x+sign*(56 if step%2==0 else 50),top),BLUE)

func enemy_marker() -> Vector2:
	if not enemy_clear or chase or not i.get("live",false) or beam==null or not is_instance_valid(beam.drone):
		return OUTSIDE
	if beam.drone.exploded or beam.drone.landed:
		return OUTSIDE
	var at := project(beam.drone.global_position)
	return at if visible_point(at,14.0) else OUTSIDE

func draw_enemy() -> void:
	var at := enemy_marker()
	if at==OUTSIDE:
		return
	# Fit the brackets to the D-07 silhouette and leave the centre clear for aiming.
	var target: Vector3 = beam.drone.global_position
	var distance := camera.global_position.distance_to(target)
	var right := project(target+camera.global_basis.x*5.3)
	var extent := clampf(at.distance_to(right)+5.0,18.0,size.y*0.18)
	var leg := clampf(extent*0.39,8.0,19.0)
	var marks := PackedVector2Array()
	for corner in [Vector2(-1,-1),Vector2(1,-1),Vector2(-1,1),Vector2(1,1)]:
		var p: Vector2 = at+corner*extent
		var a := p-Vector2(corner.x*leg,0)
		var b := p-Vector2(0,corner.y*leg)
		if visible_point(p) and visible_point(a) and visible_point(b):
			marks.append_array(PackedVector2Array([a,p,p,b]))
	strokes(marks,AMBER,2.1,1.0)
	var tip := at-Vector2(0,extent+2)
	if visible_point(tip,10):
		strokes(PackedVector2Array([tip+Vector2(-7,-6),tip,tip,tip+Vector2(7,-6)]),AMBER,2.25,1.0)
	var label := at+Vector2(extent+10,5)
	if label.x+100>size.x:
		label.x = at.x-extent-105
	if visible_point(label+Vector2(46,-5),15) and visible_point(label) and visible_point(label+Vector2(90,0)):
		txt(label,"D-07   %.0f m" % distance,15,AMBER,0)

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
	txt(center+Vector2(0,-34),label,V.LABEL,WHITE)
	txt(center+Vector2(0,4),"%.1f" % v(key) if ok else "---",22,WHITE)
	if not ok:
		return
	for step in range(-5,6):
		var base := floorf(v(key)/5.0)*5.0+step*5.0
		var x := center.x+(base-v(key))*5.5*sign
		if absf(x-center.x)<110.0 and absf(x-center.x)>53.0:
			stroke(Vector2(x,center.y+12),Vector2(x,center.y+(26 if step%2==0 else 21)),BLUE)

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
		lines.append_array(PackedVector2Array([center,center+radial*31.0]))
	return lines

func projected_cursor() -> void:
	if not has_cursor or aim_world.length_squared()<0.1:
		return
	var p := sphere.project(self,aim_world)
	if not visible_point(p,36):
		return
	var tint := AMBER if training != null and training.enabled else WHITE
	strokes(reticle_lines(p),tint,2.0,1.0)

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
	var stale := clock-float(obs.sim_time_s)>Data.MAX_AGE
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
					tape(tape_pos.x,tape_pos.y,"speed" if side<0 else "altitude_agl","SPD  m/s" if side<0 else "AGL  m",-side)
			var readout_az := rad_to_deg(atan(tan(deg_to_rad(24.0))*spread))
			var left := sphere.anchor(self,-readout_az,-17)
			var right := sphere.anchor(self,readout_az,-17)
			if visible_point(left,37):
				txt(left,"V/S %+.1f m/s  ·  LIFT %.1f kN" % [v("climb"),v("lift")/1000.0],16,WHITE)
			if visible_point(right,37):
				txt(right,"GEAR %s  ·  %d/3" % [i.gear,i.support],16,WHITE)
		projected_symbols()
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
		txt(Vector2(mid,27),"HUD  "+MODES[mode]+("  /  IR" if infrared_active else ""),14,BLUE)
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
		draw_rect(Rect2(size.x-248,89,232,33 if beam.enabled else 55),Color("081621df"))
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


func draw_beam() -> void:
	var mid := size.x*0.5
	var ready: bool = beam.cooldown<0.0001
	var accent := Color("67f3c9") if ready else AMBER
	var badge := "READY" if ready else "%.1f s" % beam.cooldown
	if beam.status=="CHARGING":
		badge = "CHARGING"
	var pos := Vector2(22,21)
	if not beam.replay:
		pos.y = 83
	draw_rect(Rect2(pos,Vector2(218,43)),Color("081621df"))
	draw_rect(Rect2(pos,Vector2(3,43)),accent)
	txt(pos+Vector2(14,20),"BEAM   /   "+badge,15,accent,0)
	stroke(pos+Vector2(15,32),pos+Vector2(201,32),BLUE,2)
	stroke(pos+Vector2(15,32),pos+Vector2(15+186*(1.0-beam.cooldown/beam.CHARGE),32),accent,3)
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
	draw_rect(Rect2(x,21,264,43),Color("081621df"))
	txt(Vector2(x+12,40),nameplate+"    /    "+rate,15,CYAN,0)
	txt(Vector2(x+12,57),"D-07    "+target+"    "+state,13,AMBER,0)
	var bottom := size.y-65
	draw_rect(Rect2(0,bottom,size.x,65),Color("06101be9"))
	stroke(Vector2(23,bottom),Vector2(size.x-23,bottom),BLUE,2)
	stroke(Vector2(23,bottom),Vector2(23+(size.x-46)*beam.frame/beam.duration_frames(),bottom),CYAN,3)
	for time in [0.8,1.04,1.29,2.0]:
		var mark: float = 23.0+(size.x-46)*time*60.0/beam.duration_frames()
		stroke(Vector2(mark,bottom-4),Vector2(mark,bottom+4),AMBER,2)
	txt(Vector2(mid,bottom+24),"F3  視点切替     Z  機外拡大     ← →  回り込み     S  速度     SPACE  停止     .  コマ送り     R  再生     F6  表示",15,WHITE)
	txt(Vector2(mid,bottom+49),"1  コア     2  腕     3  推進器     4  センサー     5  脚     6  装甲     7  姿勢制御     /     T %+.2f s" % ((beam.frame-beam.FIRE_FRAME)/60.0),14,CYAN)
