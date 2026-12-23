extends Control

const Data = preload("res://scripts/ui/display_data.gd")
const Sphere = preload("res://scripts/ui/spherical_hud.gd")
const WHITE := Color("e1e7ee")
const BLUE := Color("a7b6d0")
const CYAN := Color("8debf5")
const AMBER := Color("ffd08a")
const RED := Color("ff816d")
const LOCK_ORANGE := Color("ff963e")
const SHADOW := Color("071322bd")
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
var observed_basis := Basis.IDENTITY
var velocity := Vector3.ZERO

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	font.font_names = PackedStringArray(["Bahnschrift","Yu Gothic UI","Meiryo","Noto Sans CJK JP"])
	font.font_weight = 600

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
	feedback_t = maxf(0,feedback_t-delta)
	if feedback_t == 0:
		cursor_label = ""
	queue_redraw()

func valid(key: String) -> bool:
	return Data.valid(obs,key,clock)

func v(key: String) -> float:
	return obs.sensors[key].value if valid(key) else 0.0

func scaled(ink: Color) -> Color:
	return Color(ink,clampf(brightness * (0.69 if night else 1.0),0.2,1.0))

func txt(p: Vector2,label: String,px: int,ink := WHITE,align := 1) -> void:
	p.x -= font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x*align/2.0
	draw_string_outline(font,p,label,HORIZONTAL_ALIGNMENT_LEFT,-1,px,3,SHADOW)
	draw_string(font,p,label,HORIZONTAL_ALIGNMENT_LEFT,-1,px,scaled(ink))

func stroke(a: Vector2,b: Vector2,ink := WHITE,thick := 1.5) -> void:
	draw_line(a,b,SHADOW,thick+2.0,true)
	draw_line(a,b,scaled(ink),thick,true)

func arc(center: Vector2,r: float,a: float,b: float,ink: Color) -> void:
	draw_arc(center,r,a,b,27,SHADOW,3.5,true)
	draw_arc(center,r,a,b,27,scaled(ink),1.5,true)

func strokes(points: PackedVector2Array, ink: Color, width: float, alpha: float) -> void:
	if points.is_empty():
		return
	draw_multiline(points,Color(SHADOW,alpha*0.72),width+1.65,true)
	draw_multiline(points,Color(scaled(ink),scaled(ink).a*alpha),width,true)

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
		if visible_point(label,45.0):
			txt(label,"%s  %.0f m" % [fix.label,fix.distance],17,CYAN)

func tape(x: float, y: float, key: String,label: String, sign: float) -> void:
	var ok := valid(key)
	txt(Vector2(x,y-105),label,16,BLUE)
	txt(Vector2(x,y+10),"%.1f" % v(key) if ok else "---",33,WHITE)
	if not ok:
		return
	for step in range(-5,6):
		var base := floorf(v(key)/5.0)*5+step*5
		var top := y+(v(key)-base)*5.5
		if base >= 0 and absf(top-y)<87.0 and absf(top-y)>20.0:
			stroke(Vector2(x+sign*42,top),Vector2(x+sign*(56 if step%2==0 else 50),top),BLUE)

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

func lock_indicator(source: Vector3) -> Dictionary:
	var side := -1 if camera.to_local(source).x < 0 else 1
	var inset := maxf(70.0,size.x*0.087)
	var x := inset if side<0 else size.x-inset
	return {"at":Vector2(x,size.y*0.47),"heading":Vector2(side,0),"side":side}

func warning_lines(center: Vector2, side: int) -> PackedVector2Array:
	var dir := Vector2(side,0)
	var wing := Vector2(0,29)
	var lines := PackedVector2Array()
	for offset: float in [-12.5,12.5]:
		var tip := center+dir*offset
		var rear := tip-dir*25.0
		lines.append_array(PackedVector2Array([rear+wing,tip,tip,rear-wing]))
	return lines

func projected_lock() -> void:
	if training == null or not training.enabled:
		return
	var sides := {}
	for point in training.warning_sources():
		var indicator := lock_indicator(point)
		sides[indicator.side] = indicator.at
	for side in sides:
		strokes(warning_lines(sides[side],side),LOCK_ORANGE,5.5,1.0)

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
		if mode != 2 and valid("pitch") and valid("roll"):
			sphere.draw(self)
			sphere.draw_travel_rulers(self)
			if world_grid:
				sphere.draw_world_ticks(self)
		if mode != 2 and not console:
			for side in [-1,1]:
				var tape_pos := sphere.anchor(self,side*34,4)
				if visible_point(tape_pos,87):
					tape(tape_pos.x,tape_pos.y,"speed" if side<0 else "altitude_agl","SPD  m/s" if side<0 else "AGL  m",-side)
			var left := sphere.anchor(self,-24,-13)
			var right := sphere.anchor(self,24,-13)
			if visible_point(left,37):
				txt(left,"V/S %+.1f m/s  ·  LIFT %.1f kN" % [v("climb"),v("lift")/1000.0],16,WHITE)
			if visible_point(right,37):
				txt(right,"GEAR %s  ·  %d/3" % [i.gear,i.support],16,WHITE)
		projected_symbols()
		projected_tracks()
		projected_lock()
		sensor_mark()
		txt(Vector2(mid,27),"HUD  "+MODES[mode]+("  /  IR" if infrared_active else ""),14,BLUE)
		var heading := "%03d°" % posmod(roundi(v("heading")),360) if valid("heading") else "---"
		for tag in [Vector2(0,21),Vector2(90,21),Vector2(180,21),Vector2(270,21),Vector2(0,60),Vector2(0,-58)]:
			var label := sphere.anchor(self,tag.x,tag.y)
			if visible_point(label,85):
				txt(label,"HDG "+heading+"  /  "+i.mode,19)
				var attitude := "R %+.1f°   P %+.1f°   Y %+.1f°" % [v("roll"),v("pitch"),wrapf(v("heading"),-180,180)]
				txt(label+Vector2(0,20),attitude if valid("roll") and valid("pitch") and valid("heading") else "R ---   P ---   Y ---",14,BLUE)
	elif not chase:
		txt(Vector2(mid,45),"STALE" if stale else "計器電源 OFF  /  1 または BATT",21,BLUE)
	projected_cursor()
	if preview != "":
		txt(Vector2(25,40),"PREVIEW  /  "+preview.to_upper(),19,CYAN,0)
		txt(Vector2(size.x-25,40),"F1 正面   F2 MFD   V 昼夜",17,WHITE,2)
	else:
		if fixture != "none":
			txt(Vector2(25,40),"TEST  /  "+fixture.to_upper(),17,AMBER,0)
		var hint := startup_hint()
		if hint != "" and not stale:
			txt(Vector2(size.x-25,40),hint,17,AMBER,2)
	if feedback_t > 0:
		txt(Vector2(mid,size.y-66),feedback,19,RED if rejected else CYAN)
	if cursor_label != "":
		txt(Vector2(mid,size.y-44),cursor_label,19,CYAN)
	elif arrived:
		txt(Vector2(mid,size.y-44),"PAD ARRIVAL   ·   %02d" % legs,18,CYAN)
	if preview=="":
		if console_pointer:
			txt(Vector2(mid,size.y-19),"MFD 操作中    右ボタンを離すと照準に戻る",15,WHITE)
		elif not i.live or looking:
			txt(Vector2(mid,size.y-19),"右短押し  見回し切替    右長押し  MFD    F1  正面    F2  手元    F3  機外    F4  HUD",15,BLUE)

