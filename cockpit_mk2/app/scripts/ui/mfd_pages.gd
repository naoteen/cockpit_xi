extends "res://scripts/ui/instrument_face.gd"

signal switch_pressed(index: int)
signal changed

const Data = preload("res://scripts/ui/display_data.gd")
const PAGES := [["ELEC","PROP"],["FLIGHT","SYSTEMS","LAND","TRAIN","DISPLAY"],["THERMAL","GEAR","ALERT"]]
const TITLES := ["POWER","MAIN","STATUS"]
const LABELS := {0:"BATT",1:"GEN",2:"MAIN BUS",3:"COOL",4:"ARM",5:"GEAR",6:"ALT HOLD",7:"ATT HOLD",8:"ACK",20:"START / STOP",21:"INTERVAL −",22:"INTERVAL +",23:"SPEED −",24:"SPEED +",25:"GRID",26:"IR",27:"COORD",35:"FLARE",30:"V/S ASSIST",31:"IDLE",32:"REVERSE",33:"TRIM −",34:"TRIM +",28:"NEXT",29:"D-07"}
const ACTIONS := [[[0,1,2],[4]],[[6,7],[],[5,6],[20,21,22,23,24],[25,26,27]],[[3],[5],[8]]]
const V = preload("res://scripts/ui/visual_profile.gd")
const PAPER := V.TEXT
const MUTED := V.DIAGRAM
const CYAN := V.ACTIVE
const AMBER := V.CAUTION
const RED := V.WARNING
const EDGE := V.GRID
const BG := V.BG
signal selection(title: String)
var confirmed := []
var page_offset := 0
var rated_lift := 0.0
var ambient := 0.0
var result_time := 0.0
var station := 0
var tab := 0
var obs := {}
var clock := 0.0
var goal := 160.0
var waypoint := {}
var controls := {}
var hover := ""
var pressed := ""
var result := ""
var rejected := false
var coordinates := false
var show_grid := true
var ir_selected := false
var drill := {}
var font := SystemFont.new()

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	font.font_names = PackedStringArray(["Bahnschrift","Yu Gothic UI","Meiryo"])
	font.font_weight = 550
	resized.connect(update_controls)
	update_controls()

func pages_for_station() -> Array:
	if obs.has("sfs") and station==1: return ["FLIGHT","SYSTEMS","LAND","LIFT","DISPLAY","ENERGY"]
	if obs.has("mk2"):
		if station==1 and not waypoint.is_empty(): return ["FLIGHT","SYSTEMS","LAND","TRIAL","DISPLAY","ENERGY"]
		if station==1: return PAGES[1]+["ENERGY"]
		if station==2: return ["THERMAL","LEG","ALERT"]
	return PAGES[station]

func update_controls() -> void:
	controls.clear()
	if obs.is_empty() or not obs.indications.live:
		repaint()
		return
	var pages:=pages_for_station()
	for i in pages.size():
		controls["tab_%d" % i] = Rect2(26+i*(size.x-52)/pages.size(),68,(size.x-52)/pages.size()-4,56)
	if station==1 and tab==3 and not obs.has("sfs") and waypoint.is_empty():
		controls["29"] = Rect2(26,485,size.x-52,68)
	var actions: Array = [] if tab==5 else ACTIONS[station][tab]
	if not waypoint.is_empty() and station==1 and tab==3: actions=[]
	if obs.has("mk2") and obs.mk2.has("flare") and station==1 and tab==2: actions=[5,6,35]
	if obs.has("sfs") and station==1:
		if tab==0: actions=[30,6,7,31,32]
		if tab==3: actions=[30,33,34,31,32]
	if station==2 and tab==2 and obs.alarms.size()>5:
		actions = [8,28]
	for i in actions.size():
		controls[str(actions[i])] = Rect2(26+i*(size.x-52)/actions.size(),size.y-91,(size.x-52)/actions.size()-5,62)
	repaint()

func set_obs(snapshot: Dictionary, time: float, pad: float) -> void:
	var old := obs
	var prev_stale := stale()
	var prev_goal := goal
	obs = snapshot
	clock = time
	goal = pad
	if not old.is_empty() and old.alarms != obs.alarms:
		page_offset = 0
		update_controls()
	elif old.is_empty() or old.indications.live != obs.indications.live:
		update_controls()
	elif obs.indications.live and (prev_stale != stale() or old.observation_id != obs.observation_id or goal != prev_goal):
		repaint()

func set_drill(snapshot: Dictionary) -> void:
	if not drill.is_empty() and snapshot.version == drill.version:
		return
	drill = snapshot
	if (station==1 and tab==3) or station==2:
		repaint()

func set_display_options(grid: bool, infrared: bool) -> void:
	show_grid = grid
	ir_selected = infrared
	if station==1 and tab==4:
		repaint()

func stale() -> bool:
	return not obs.is_empty() and (clock-float(obs.sim_time_s) > Data.MAX_AGE or clock+0.00001<obs.sim_time_s)

func repaint() -> void:
	queue_redraw()
	changed.emit()

func clear_pointer() -> void:
	if hover != "" or pressed != "":
		hover = ""
		pressed = ""
		repaint()

func _gui_input(event: InputEvent) -> void:
	if not event is InputEventMouse:
		return
	var over := ""
	for key in controls:
		if controls[key].has_point(event.position):
			over = key
			break
	if over != hover:
		hover = over
		repaint()
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			pressed = over
		else:
			var selected := pressed
			pressed = ""
			if selected != "" and selected == over:
				if over.begins_with("tab_"):
					var next := int(over.get_slice("_",1))
					if next!=tab:
						tab = next
						selection.emit(pages_for_station()[tab])
					update_controls()
				elif over=="28":
					page_offset = page_offset+5 if page_offset+5<obs.alarms.size() else 0
					selection.emit("ALERT")
				elif not stale():
					switch_pressed.emit(int(over))
		repaint()
		accept_event()

func notice(key: String, why: String) -> void:
	result_time = 2.8
	result = key + ("  /  受付" if why.is_empty() else "  /  "+why)
	rejected = not why.is_empty()
	repaint()

func _process(delta: float) -> void:
	if result_time>0:
		result_time -= delta
		if result_time<=0:
			result = ""
			repaint()

func text_at(x: float, y: float, label: String, px: int, col := PAPER, right := false) -> void:
	if right:
		x -= font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
	draw_string(font,Vector2(x,y),label,HORIZONTAL_ALIGNMENT_LEFT,-1,px,col)

func value(key: String, scale := 1.0, unit := "", offset := 0.0) -> String:
	return "%.1f%s" % [float(obs.sensors[key].value)*scale+offset,unit] if Data.valid(obs,key,clock) else "---"

func metric(y: float, label: String, reading: String, ink := PAPER) -> void:
	draw_line(Vector2(28,y+14),Vector2(size.x-28,y+14),EDGE,1,true)
	text_at(30,y,label,24,MUTED)
	text_at(size.x-30,y,reading,31,ink,true)

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),BG)
	if obs.is_empty() or not obs.indications.live:
		draw_rect(Rect2(Vector2.ZERO,size),Color.BLACK)
		return
	faceplate()
	for n in 3:
		draw_line(Vector2(33+n*9,46),Vector2(43+n*9,26),ROSE if n==0 else VIOLET,4,true)
	text_at(73,48,TITLES[station],31)
	text_at(size.x-33,46,"STALE" if stale() else obs.indications.mode,22,AMBER if stale() else LILAC,true)
	for key in controls:
		var rect: Rect2 = controls[key]
		var is_tab: bool = key.begins_with("tab_")
		var selected: bool = is_tab and int(key.get_slice("_",1))==tab
		var title: String = pages_for_station()[int(key.get_slice("_",1))] if is_tab else LABELS[int(key)]
		if obs.has("mk2") and key in ["5","6","7"]:
			title={"5":"CROUCH","6":"AIRBRAKE","7":"ATT ASSIST"}[key]
		if obs.has("sfs") and key in ["6","7"]: title="AIRBRAKE" if key=="6" else "ATT ASSIST"
		if key=="35": title="FLARE"
		if key=="20" and not drill.is_empty():
			title = "STOP" if drill.enabled else "START"
		if key=="29":
			title = "D-07    /    STOP AIR COMBAT    [F5]" if drill.get("duel",false) else "D-07    /    AIR COMBAT    [F5]"
		var active: bool = selected or hover==key
		var rim := ROSE if selected or pressed==key else (LILAC if active else EDGE)
		facet(rect.grow(-2),12,Color("403958") if active else (V.PANEL if not is_tab else DARK),rim,3 if active else 2)
		var px := 25 if key=="29" else (20 if station==1 and tab==3 else 22)
		center_text(rect.get_center()+Vector2(0,px*0.35),title,px,PAPER if active or not is_tab else MUTED)
		if selected:
			draw_line(rect.position+Vector2(18,rect.size.y-4),rect.end-Vector2(18,4),ROSE,4,true)
	if stale():
		return
	if obs.has("sfs") and sfs_page():
		pass
	elif obs.has("mk2") and mk2_page():
		if station==2: warning_banner()
	elif station == 0:
		power()
	elif station == 1:
		main()
	else:
		status()
		warning_banner()
	if result != "" and not (obs.has("sfs") and station==0 and tab==1) and not (obs.has("mk2") and station==2 and tab<2):
		draw_rect(Rect2(26,size.y-133,size.x-52,33),BG)
		text_at(28,size.y-108,result,20,RED if rejected else CYAN)

func bar(x: float,y: float,w: float,ratio: float,ink := CYAN) -> void:
	draw_rect(Rect2(x,y,w,9),EDGE)
	draw_rect(Rect2(x,y,w*clampf(ratio,0,1),9),ink)
	for k in range(1,10):
		draw_rect(Rect2(x+k*w/10,y,2,9),BG)

func datum(x: float,y: float,label: String,reading: String,ink := PAPER,px := 28) -> void:
	text_at(x,y,label,19,MUTED)
	text_at(x,y+32,reading,px,ink)

func center_text(pos: Vector2, label: String, px: int, ink := PAPER) -> void:
	var width := font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
	text_at(pos.x-width*0.5,pos.y,label,px,ink)

func dial(at: Vector2, r: float, fraction: float, label: String, reading: String, ink: Color) -> void:
	iris(at,r,fraction,ink)
	center_text(at+Vector2(0,-9),label,18,MUTED)
	center_text(at+Vector2(0,23),reading,26,PAPER)

func airframe(center: Vector2,scale_factor: float,feet: bool) -> void:
	var i: Dictionary = obs.indications
	var lift_color := AMBER if i.limit in ["POWER","THERMAL"] else (CYAN if obs.switches.arm else MUTED)
	draw_set_transform(center,0,Vector2.ONE*scale_factor)
	for side in [-1,1]:
		draw_polyline(PackedVector2Array([Vector2(0,-107),Vector2(side*34,-88),Vector2(side*45,-45),Vector2(side*45,56),Vector2(side*28,94),Vector2(0,94)]),MUTED,3,true)
		draw_line(Vector2(side*21,-57),Vector2(side*21,45),EDGE,3,true)
		for z in [-52,52]:
			draw_line(Vector2(side*45,z),Vector2(side*76,z),MUTED,7,true)
			draw_rect(Rect2(side*85-22,z-32,44,64),MUTED,false,2,true)
			draw_circle(Vector2(side*85,z),16,lift_color,false,4,true)
	draw_rect(Rect2(-12,-79,24,38),CYAN if i.gen=="ONLINE" else EDGE,false,3)
	draw_circle(Vector2.ZERO,16,AMBER if i.limit=="THERMAL" or "LOW FLOW" in obs.alarms else MUTED,false,3,true)
	if feet:
		var tint := RED if i.gear=="JAM" else (CYAN if i.gear=="DOWN" else AMBER if i.gear!="UP" else MUTED)
		for pin in [Vector2(0,-93),Vector2(-85,67),Vector2(85,67)]:
			draw_circle(pin,11,BG)
			draw_circle(pin,10,tint,i.gear=="DOWN",-1 if i.gear=="DOWN" else 3,true)
	draw_set_transform(Vector2.ZERO)

func power() -> void:
	var sw: Dictionary = obs.switches
	var i: Dictionary = obs.indications
	if tab==0:
		var online: bool = i.gen=="ONLINE"
		var connected: bool = sw.bus and online
		var bus_ink := CYAN if connected else MUTED
		dial(Vector2(135,264),94,obs.sensors.battery_soc.value,"BATT",value("battery_soc",100," %"),ROSE)
		datum(267,178,"GEN  /  "+i.gen,value("generator",0.001," kW"),RED if i.gen=="FAULT" else PAPER)
		if i.gen=="STARTING":
			bar(267,222,206,obs.sensors.startup.value)
			text_at(470,256,value("startup",100," %"),18,CYAN,true)
		elif online and obs.sensors.generator_rating.value>0:
			bar(267,222,206,obs.sensors.generator.value/obs.sensors.generator_rating.value)
		if Data.valid(obs,"spare_w",clock):
			text_at(32,402,"SPARE  "+value("spare_w",0.001," kW"),17,CYAN)
			text_at(480,402,"FREE  "+value("free_energy",0.000001," MJ"),17,PAPER,true)
		datum(267,281,"TOTAL LOAD",value("load",0.001," kW"))
		datum(267,344,"MAIN BUS","CONNECTED" if connected else ("NO POWER" if sw.bus else "OPEN"),bus_ink,23)
		var contact := Vector2(219,371)
		draw_polyline(PackedVector2Array([Vector2(135,368),Vector2(145,380),Vector2(196,380),contact]),CYAN if sw.battery else MUTED,3,true)
		draw_line(contact,Vector2(249,371 if sw.bus else 352),bus_ink,4,true)
		draw_circle(contact,5,PAPER)
		draw_circle(Vector2(249,371),5,PAPER)
	else:
		airframe(Vector2(134,246),0.91,false)
		datum(262,156,"THRUST  /  "+("ARM" if sw.arm else "SAFE"),i.limit,AMBER if i.limit in ["POWER","THERMAL"] else PAPER)
		datum(262,225,"LIFT  /  ACTUAL",value("lift",0.001," kN"))
		if rated_lift>0:
			bar(262,267,218,obs.sensors.lift.value/rated_lift)
		datum(262,320,"REQUEST",value("requested_lift",0.001," kN"))
		text_at(32,365,"DRAW   "+value("drive",0.001," kW"),22)

func navigation() -> Dictionary:
	if waypoint.is_empty(): return Data.navigation_fix(obs,goal,clock)
	if not Data.valid(obs,"east",clock) or not Data.valid(obs,"north",clock): return {}
	var here := Vector2(obs.sensors.east.value,obs.sensors.north.value)
	return {"label":waypoint.name,"distance":here.distance_to(waypoint.at)}

func flight_page() -> void:
	var i: Dictionary = obs.indications
	var valid := Data.valid(obs,"pitch",clock) and Data.valid(obs,"roll",clock)
	var center := Vector2(512,378)
	for side in [-1,1]:
		draw_set_transform(center,0,Vector2(side,1))
		for offset in [0,11]:
			draw_polyline(PackedVector2Array([Vector2(26,-181-offset),Vector2(107,-181-offset),Vector2(162,-126-offset),Vector2(223,-126-offset),Vector2(266,-169-offset),Vector2(461,-169-offset)]),VIOLET if offset==0 else EDGE,3,true)
			draw_polyline(PackedVector2Array([Vector2(16,213+offset),Vector2(149,213+offset),Vector2(229,133+offset),Vector2(267,133+offset)]),EDGE if offset else VIOLET,3,true)
		draw_set_transform(Vector2.ZERO)
		var x: float = center.x+side*351
		facet(Rect2(x-126,221,252,113),28,DARK,VIOLET,3)
		center_text(Vector2(x,260),"GROUND SPEED" if side<0 else "AGL",22,MUTED)
		center_text(Vector2(x,308),value("speed",1," m/s") if side<0 else value("altitude_agl",1," m"),40)
		facet(Rect2(x-128,349,256,222),52,Color("1d1b39"),EDGE,3)
	gyro(center,160,obs.sensors.pitch.value,deg_to_rad(obs.sensors.roll.value),valid)
	center_text(Vector2(512,175),"HDG   "+value("heading",1,"°"),26,CYAN)
	if obs.has("mk2"):
		text_at(58,176,obs.mk2.motion+"    /    BRAKE %d%%" % (obs.mk2.drive.brake*100),23,CYAN)
		text_at(961,176,"ATT ASSIST    "+("ON" if obs.mk2.assist else "OFF"),23,CYAN,true)
	if obs.has("sfs"):
		var f: Dictionary=obs.sfs
		text_at(48,176,"TAS  %.1f m/s    %s" % [f.tas,"V/S" if f.hover else "MAN"],22,CYAN)
		text_at(972,176,"WING %d%%    FAN %d%%" % [100*f.wing_n/f.weight_n,100*f.fan_n/f.weight_n],22,CYAN,true)
		var setting: String="SPD SET %.0f m/s" % f.speed_set if f.speed_mode else "THR %+.0f%%" % (f.throttle*100)
		center_text(Vector2(512,610),setting+"    BRK %.0f%%" % (f.opening*100),19,ROSE)
	center_text(Vector2(512,580),"V/S   "+value("climb",1," m/s"),23)
	dial(Vector2(161,460),94,obs.sensors.lift.value/maxf(1,rated_lift),"LIFT",value("lift",0.001," kN"),ROSE)
	dial(Vector2(863,460),94,obs.sensors.gear_extension.value,"LEG" if obs.has("mk2") else "GEAR",i.gear,RED if i.gear=="JAM" else ROSE)
	center_text(Vector2(161,611),i.mode if obs.has("mk2") or obs.has("sfs") else "HOLD   "+value("altitude_ref",1," m"),22)
	center_text(Vector2(863,611),"%s    %d / %d" % ["CONTACT" if i.contact else "CLEAR",i.support,obs.mk2.get("leg_count",2) if obs.has("mk2") else 3],23)
	var fix := navigation()
	center_text(Vector2(512,642),fix.get("label","NAV")+"    "+("---" if fix.is_empty() else "%.1f m" % fix.distance),25,CYAN)

func main() -> void:
	match tab:
		0:
			flight_page()
			return
		3:
			training_page()
			return
		4:
			display_page()
			return
	var i: Dictionary = obs.indications
	var center := Vector2(270,379)
	if Data.valid(obs,"gear_extension",clock):
		iris(center,204,obs.sensors.gear_extension.value,RED if i.gear=="JAM" else ROSE)
		center_text(Vector2(center.x,625),"GEAR   "+value("gear_extension",100," %"),25)
	airframe(center,0.98,true)
	draw_line(Vector2(526,169),Vector2(526,586),EDGE,2)
	if tab==1:
		datum(574,191,"ELECTRICAL",i.gen+("  /  BUS ON" if obs.switches.bus else "  /  BUS OPEN"),RED if i.gen=="FAULT" else PAPER)
		datum(574,281,"PROPULSION",i.limit,AMBER if i.limit in ["POWER","THERMAL"] else PAPER)
		datum(574,371,"COOLING",obs.switches.cooling+"  /  "+value("pump",100," %"),AMBER if "LOW FLOW" in obs.alarms or "COOL OFF" in obs.alarms else PAPER)
		datum(574,461,"LANDING GEAR",i.gear,RED if i.gear=="JAM" else PAPER)
		datum(574,551,"ACTIVE ALERTS",str(obs.alarms.size()),RED if i.alert==2 else AMBER if i.alert else PAPER)
	else:
		datum(574,191,"GROUND SPEED",value("speed",1," m/s"),PAPER,38)
		datum(574,281,"AGL",value("altitude_agl",1," m"),PAPER,38)
		datum(574,371,"VERTICAL SPEED",value("climb",1," m/s"))
		datum(574,461,"GEAR  /  "+("CONTACT" if i.contact else "CLEAR"),"%s    %d / %d SUPPORTS" % [i.gear,i.support,4 if obs.has("mk2") and not waypoint.is_empty() else 3],RED if i.gear=="JAM" else PAPER)
		var fix := navigation()
		datum(574,551,fix.get("label","NAV"),"---" if fix.is_empty() else "%.1f m" % fix.distance,CYAN)

func display_page() -> void:
	metric(190,"WORLD GRID","ON" if show_grid else "OFF")
	metric(260,"PANORAMA","WHITE HOT" if ir_selected else "VISIBLE")
	metric(330,"COORDINATES  /  E N Y","ON" if coordinates else "OFF")
	text_at(30,431,"ESC    HUD STYLE   /   LIGHTING   /   BRIGHTNESS",26,MUTED)
	text_at(30,497,"IR    MONOCHROME EXTERIOR",23,MUTED)
	text_at(30,538,"TRAINING OBJECTS SHOWN IN WHITE",22,MUTED)

func training_page() -> void:
	if obs.has("encounter"):
		metric(184,"TRIAL  /  ENCOUNTER",waypoint.get("name","ECHO"))
		if not Data.fresh(obs,obs.encounter,clock):
			metric(252,"ECHO","NO DATA",AMBER)
			return
		var d:Dictionary=obs.encounter.value
		metric(252,"ECHO  /  SIGNAL",d.phase,AMBER if d.phase=="PULSE" and not d.accepted else CYAN)
		metric(320,"STOCK  /  REMAINING","%d / 2" % d.remaining)
		metric(388,"WINDOW",("%.1f s" % d.seconds) if d.phase=="PULSE" else "---")
		metric(456,"ISOLATION",(d.result if d.accepted else "X  /  REQUEST") if d.phase=="PULSE" else d.result)
		var state:String=obs.parts.AIRBRAKE_L.get("status","---")
		metric(524,"AIRBRAKE L",state,CYAN if state=="OK" else AMBER)
		metric(592,"ISO  /  BATT","%.0f kW   /   " % (d.load_w/1000)+value("free_energy",0.000001," MJ"))
		return
	if not waypoint.is_empty():
		var fix := navigation()
		metric(184,"TRIAL   /   MOBILITY",waypoint.name)
		metric(252,"RANGE","---" if fix.is_empty() else "%.1f m" % fix.distance)
		metric(318,"RADIUS","%d m" % waypoint.r)
		metric(384,"SUPPORT","%d / 4" % obs.indications.support)
		metric(450,"GROUND SPEED",value("speed",1," m/s"))
		return
	if drill.is_empty():
		return
	var state: String = drill.phase
	var tone := RED if state=="LAUNCH" else (AMBER if state=="LOCK" else CYAN)
	metric(184,"D-07   /   "+drill.attack if drill.get("duel",false) else "GROUND LAUNCHERS",state,tone)
	metric(252,"LAUNCH INTERVAL","%.0f s" % drill.interval)
	metric(318,"FOLLOW SPEED","%.0f m/s" % drill.speed)
	metric(384,"INBOUND MISSILES","%d / %d" % [drill.active,1 if drill.get("duel",false) else 2])
	metric(450,"INTERCEPTED  /  REACHED","%d  /  %d" % [drill.hits,drill.misses])
	text_at(31,598,"F / RT   FIRE      B / LT   WEAPON      F1   FORWARD",23,MUTED)

func warning_banner() -> void:
	var phase: String = drill.get("phase","OFF")
	var message := ""
	var tone := AMBER
	if phase=="LOCK":
		message = "SIM  /  INCOMING LOCK"
	elif phase=="LAUNCH":
		message = "SIM  /  LAUNCH"
		tone = RED
	if not confirmed.is_empty():
		if message == "":
			message = String(confirmed[0].label)+"   ·   ALERT"
			tone = RED if obs.indications.alert>1 else AMBER
		else:
			message += "   ·   SYS ALERT"
	if message != "":
		draw_rect(Rect2(26,132,size.x-52,29),Color("442f29"))
		text_at(35,154,message,21,tone)

func status() -> void:
	var i: Dictionary = obs.indications
	if tab==0:
		var flow: float = obs.sensors.pump.value
		var temp: float = obs.sensors.drive_temperature.value
		var hot := RED if "HEAT TRIP" in obs.alarms or "DERATE" in obs.alarms else (AMBER if "HOT" in obs.alarms else PAPER)
		var pump := AMBER if "LOW FLOW" in obs.alarms else ROSE
		dial(Vector2(135,265),94,flow,"FLOW",value("pump",100," %"),pump)
		datum(273,188,"COOLING",obs.switches.cooling)
		datum(273,263,"CORE",value("drive_temperature",1," °C",-273.15),hot)
		bar(273,314,202,inverse_lerp(ambient,385,temp),hot)
		for limit in [350,365,385]:
			var x := 273+202*inverse_lerp(ambient,385,limit)
			draw_line(Vector2(x,309),Vector2(x,329),AMBER if limit==350 else RED,3)
		text_at(272,358,"TRIP    111.9 °C",19,MUTED)
	elif tab==1:
		airframe(Vector2(133,268),0.91,true)
		datum(265,183,"GEAR  /  "+i.gear,value("gear_extension",100," %"),RED if i.gear=="JAM" else PAPER)
		bar(265,232,207,obs.sensors.gear_extension.value)
		datum(265,275,"SUPPORT","%d / 3" % i.support)
		text_at(265,357,"CONTACT" if i.contact else "CLEAR",23)
	else:
		text_at(30,190,"ACKNOWLEDGED" if i.alert and confirmed.all(func(row): return row.ack) else ("ACTIVE" if i.alert else "NO ACTIVE ALERT"),22,AMBER if i.alert else MUTED)
		for n in range(page_offset,mini(page_offset+5,confirmed.size())):
			var alert: Dictionary = confirmed[n]
			var y := 225+(n-page_offset)*34
			var ink := RED if alert.level==2 else AMBER
			text_at(30,y,"WARN" if alert.level==2 else "CAUT",19,ink)
			text_at(129,y,alert.label,24,PAPER)
			text_at(482,y,"ACK" if alert.ack else "NEW",20,MUTED if alert.ack else ink,true)

func leg_drive_status(m: Dictionary) -> void:
	var d:Dictionary=m.legs_m4
	var pivot:=Vector2(256,203)
	var speed:Vector2=d.speed
	var axis:Vector2=d.axis
	var mode:String=d.phase
	if d.firing: mode="FLARE"
	elif d.level and mode=="COAST": mode="LEVEL"
	text_at(32,166,"LEG  /  M5.2",17,MUTED)
	text_at(32,194,mode,22,AMBER if d.firing else CYAN)
	text_at(32,218,"V  %.1f m/s" % speed.length(),18,PAPER)
	var pred:=Data.landing(obs,clock)
	text_at(32,244,"LVL  %.0f ±%.0f m" % [pred.distance_m,pred.spread_m] if not pred.is_empty() else "LVL  ---",17,MUTED)
	text_at(330,166,"MAIN  /  kN",17,MUTED)
	text_at(330,194,"%.1f" % d.main_kn,22,AMBER)
	var spare:float=d.get("fcs_spare_kn",0)
	text_at(330,218,"FCS  %.1f  +%.1f kN" % [d.fcs_kn,spare],16,AMBER if d.get("saturated",false) else CYAN)
	if d.thermal<1:
		text_at(330,244,"HOT  %.0f%%  %.0f K" % [100*d.thermal,d.main_k],17,RED)
	else:
		text_at(330,244,"TILT %.0f°   Δ %.0f K" % [d.tilt,d.get("heat_margin",375.0-d.main_k)],16,PAPER)
	# Top view in heading axes. The short links show actual sole offsets.
	draw_line(pivot+Vector2(0,-44),pivot+Vector2(0,44),EDGE,1)
	draw_line(pivot+Vector2(-48,0),pivot+Vector2(48,0),EDGE,1)
	draw_rect(Rect2(pivot-Vector2(18,19),Vector2(36,38)),DARK)
	for i in 4:
		var side:String=["L","R","RL","RR"][i]
		var base:=pivot+Vector2(-29 if i%2==0 else 29,-28 if i<2 else 28)
		var foot:Vector2=base+d[side]*16.0
		draw_line(base,foot,PAPER,3,true)
		draw_circle(foot,5,CYAN if m.support.get(side,{}).get("contact",false) else MUTED)
	draw_circle(pivot,4,PAPER)
	if speed.length()>0.1:
		var tip:=pivot+speed.limit_length(20)*2.2
		draw_line(pivot,tip,CYAN,4,true)
		draw_circle(tip,5,CYAN)
	if d.main_kn>1.0 and axis.length()>0.01:
		var tip:=pivot+axis*57
		draw_line(pivot,tip,AMBER,2,true)
		draw_arc(tip,5,0,TAU,20,AMBER,2,true)

func quad_status(m: Dictionary) -> void:
	if m.has("legs_m4"):
		leg_drive_status(m)
	else:
		hull_status(m)

	for i in 4:
		var key: String = ["L","R","RL","RR"][i]
		var label: String = ["FL","FR","RL","RR"][i]
		var foot: Dictionary = m.support.get(key,{})
		var part: Dictionary = obs.parts["KNEE_"+key]
		var valid: bool = part.valid and foot.get("valid",false)
		var contact: bool = valid and foot.contact
		var ink := CYAN if contact else MUTED
		var rect := Rect2(28+232*(i%2),264+68*floori(i/2.0),224,62)
		draw_rect(rect,Color("153437") if contact else DARK)
		draw_rect(rect,ink,false,2)
		var x := rect.position.x
		var y := rect.position.y
		text_at(x+10,y+25,label,22,PAPER)
		var reading := "----"
		if valid:
			reading = "%.1f kN" % (foot.load/1000.0) if contact else "AIR"
			if contact and foot.estimated: reading = "~"+reading
			if part.status!="OK":
				ink = AMBER
				text_at(x+48,y+25,"!",21,ink)
			var stroke := 0.0 if absf(part.angle)<0.005 else float(part.angle)
			text_at(x+10,y+51,"%+.2f m" % stroke,19,PAPER)
			text_at(x+212,y+51,"TILT %.0f°" % foot.get("tilt_deg",0.0),18,MUTED,true)
		text_at(x+212,y+25,reading,21,ink,true)

func hull_status(m: Dictionary) -> void:
	# Top view: hull forward is always up. Positive bearing is clockwise.
	var angle: float = m.get("waist_deg",0.0)
	var pivot := Vector2(256,225)
	var upper := Vector2.UP.rotated(deg_to_rad(angle))
	draw_arc(pivot,50,-5*PI/6,-PI/6,32,EDGE,3,true)
	draw_line(pivot,pivot+Vector2.UP*54,PAPER,6,true)
	draw_line(pivot,pivot+upper*45,CYAN,4,true)
	draw_circle(pivot+upper*45,6,CYAN)
	draw_circle(pivot,5,PAPER)
	var mode := "FIXED"
	if m.get("waist_enabled",false):
		mode = "UPPER" if m.waist_control else "HULL"
	var highlight := CYAN if m.get("waist_control",false) else PAPER
	var heading := "---"
	if Data.valid(obs,"heading",clock):
		heading = "%.1f°" % fposmod(snappedf(obs.sensors.heading.value,0.1),360.0)
	datum(32,185,"HULL  /  HDG",heading,PAPER,25)
	text_at(32,246,"CTRL   "+mode,20,highlight)
	var side := "R" if angle>0 else "L"
	var offset := "%s %.1f°" % [side,absf(angle)] if absf(angle)>=0.05 else "0.0°"
	datum(330,185,"HULL  /  REL",offset,CYAN,25)
	text_at(330,246,"ANKLE  "+("ON" if m.get("ankle_enabled",false) else "OFF"),18,MUTED)

func mk2_page() -> bool:
	var m: Dictionary=obs.mk2
	var d: Dictionary=m.drive
	if station==1 and tab==5:
		metric(187,"GEN  /  LOAD    kW","%.1f    /    %.1f" % [obs.sensors.generator.value/1000,obs.sensors.load.value/1000])
		metric(254,"KINETIC  /  POTENTIAL    kJ","%.1f    /    %.1f" % [m.ledger.kinetic/1000,m.ledger.potential/1000])
		metric(322,"BATTERY  /  CONSUMED    MJ","%.2f    /    %.2f" % [m.battery_j/1e6,m.energy.consumed/1e6])
		metric(390,"DRIVE  /  NEGATIVE WORK    kW","%.1f    /    %.1f" % [obs.sensors.drive.value/1000,d.negative/1000])
		metric(458,"HEAT  /  EXHAUST + AIR    kW","%.1f    /    %.1f" % [d.heat/1000,d.env/1000])
		metric(526,"LEG  /  BRAKE    kW","%.1f    /    %.1f" % [m.power.legs/1000,m.power.brake/1000])
		metric(594,"UNRESOLVED    J / TICK","%.2f" % m.ledger.unresolved_j)
	elif station==1 and tab==1 and m.has("leg_count"):
		for n in 4:
			var side: String=["L","R","RL","RR"][n]
			var label: String=["FRONT L","FRONT R","REAR L","REAR R"][n]
			var x:=50+(n%2)*490
			var y:=325+(n/2)*128
			text_at(x,y,label,23,CYAN)
			for j in 3:
				var id: String=["HIP_","KNEE_","FOOT_"][j]+side
				var part: Dictionary=obs.parts[id]
				text_at(x,y+30+j*27,id+"    "+part.get("status","---"),18,PAPER if part.get("available",0)==1 else AMBER)
		for j in 5:
			var id: String=["BEAM","SENSOR_HEAD","GUN","THR_L","THR_R"][j]
			var part: Dictionary=obs.parts[id]
			text_at(50+(j%3)*330,190+(j/3)*48,id+"   "+part.get("status","---"),19,CYAN)
	elif station==1 and tab==1:
		for side in [-1,1]:
			var suffix: String="_L" if side<0 else "_R"
			for n in 7:
				var key: String=["THR","SHOULDER","ARM","HIP","KNEE","ANKLE","FOOT"][n]+suffix
				var part: Dictionary=obs.parts[key]
				var state: String=part.get("status","---")
				var x: float=512+side*[160,210,252,110,110,110,110][n]
				var y: float=186+n*68
				var ink: Color={"OK":CYAN,"DEGRADED":AMBER,"JAMMED":AMBER,"---":MUTED}.get(state,RED)
				draw_line(Vector2(x,y-11),Vector2(512,y-11),EDGE,3)
				facet(Rect2(x-28,y-34,56,48),11,DARK,ink,3)
				center_text(Vector2(x,y),key.left(2),20,ink)
				text_at(x+side*42,y,key+"   "+state,18,ink,side<0)
		draw_line(Vector2(512,175),Vector2(512,583),VIOLET,4)
		facet(Rect2(452,210,120,162),28,LENS,LILAC)
		center_text(Vector2(512,300),"CORE",24)
	elif station==1 and tab==2 and obs.has("landing"):
		var pred:=Data.landing(obs,clock)
		metric(184,"AGL  /  V/S",value("altitude_agl",1," m")+"   /   "+value("climb",1," m/s"))
		metric(251,"GROUND SPEED  /  SUPPORT",value("speed",1," m/s")+"   /   %d of 4" % obs.indications.support)
		var point_text:="---"
		var target_text:="---"
		var caution:="---"
		if not pred.is_empty():
			var point:Vector3=pred.point
			point_text="E %+d   N %+d   ±%.0f m" % [roundi(point.x),roundi(-point.z),pred.spread_m]
			if not waypoint.is_empty() and not waypoint.get("observe",false):
				var delta:Vector2=Vector2(point.x,-point.z)-waypoint.at
				target_text="%.1f m   /   R %.0f m" % [delta.length(),waypoint.r]
			caution="H "+("SHORT" if pred.horizontal_short else "NOM")+"   /   V "+("SHORT" if pred.vertical_short else "NOM")
		metric(318,"LEVEL  /  TOUCHDOWN",point_text,CYAN)
		metric(385,"TO TARGET  /  RADIUS",target_text)
		metric(452,"BRAKING  /  HORIZONTAL & VERTICAL",caution,AMBER if "SHORT" in caution else CYAN)
		metric(519,"FLARE  /  THRUST",("ARM" if m.flare else "OFF")+"   /   "+value("lift",0.001," kN"))
		var stroke:Vector4=m.support.get("stroke",Vector4.ZERO)
		metric(586,"FL   FR   RL   RR   /   m","%+.2f  %+.2f  %+.2f  %+.2f" % [stroke.x,stroke.y,stroke.z,stroke.w])
	elif station==1 and tab==2:
		metric(190,"AGL",value("altitude_agl",1," m"))
		metric(275,"DESCENT  /  CLIMB",value("climb",1," m/s"))
		metric(360,"SUPPORT",obs.indications.mode)
		metric(445,"CONTACT","%d / %d" % [obs.indications.support,m.get("leg_count",2)])
		metric(530,"ASSIST   /   THRUST",value("lift",0.001," kN"))
		if m.has("flare"):
			var stroke: Vector4=m.support.get("stroke",Vector4.ZERO)
			metric(594,"FLARE    /    FL FR RL RR    m","%s    %+.2f  %+.2f  %+.2f  %+.2f" % ["ARM" if m.flare else "OFF",stroke.x,stroke.y,stroke.z,stroke.w])
	elif station==0 and tab==1:
		metric(180,"CMD / BANK","%.1f kN" % (d.request_n/2000))
		for n in 2:
			var key: String=["THR_L","THR_R"][n]
			var part: Dictionary=obs.parts[key]
			text_at(32,238+n*55,key+"   "+part.get("status","---"),18,MUTED)
			text_at(480,238+n*55,"%.1fkN   %.0fK" % [[d.left,d.right][n]/1000,part.K] if part.valid else "---",21,PAPER,true)
		if Data.valid(obs,"spare_w",clock):
			text_at(32,314,"SPARE  "+value("spare_w",0.001," kW"),18,CYAN)
			text_at(480,314,"FREE  "+value("free_energy",0.000001," MJ"),18,PAPER,true)
		metric(365,m.reason.to_upper() if m.reason!="" else obs.indications.limit,value("drive",0.001," kW"))
	elif station==2 and tab==0:
		for n in 4:
			var pair: Array=[["THR_L","THR_R"],["GEN","BAT"],["ATT_ACT","RADIATOR"],["KNEE_L","KNEE_R"]][n]
			for j in 2:
				var key: String=pair[j]
				var p: Dictionary=obs.parts[key]
				text_at(31+230*j,194+n*47,key,18,MUTED)
				text_at(245+230*j,194+n*47,"%.0f K" % p.K if p.valid else "---",21,AMBER if p.get("available",0)<1 else CYAN,true)
		text_at(32,382,"PUMP   "+value("pump",100," %")+"     "+obs.switches.cooling,22)
	elif station==2 and tab==1 and m.has("leg_count"):
		quad_status(m)
	elif station==2 and tab==1:
		for n in 2:
			var side: String=["L","R"][n]
			var p: Dictionary=obs.parts["KNEE_"+side]
			text_at(32,192+n*70,side+"    "+p.get("status","---"),21)
			if p.valid and m.support.has(side):
				var foot: Dictionary=m.support[side]
				text_at(480,192+n*70,"%d°  /  %.1f kN EST" % [roundi(rad_to_deg(p.angle)),foot.load/1000],20,CYAN,true)
				text_at(32,222+n*70,"CONTACT" if foot.contact else "CLEAR",18,MUTED)
		text_at(32,343,obs.indications.mode+"    "+value("lift",0.001," kN"),20)
		var vector: Vector3=d.get("fcs_n",Vector3.ZERO)*0.001
		text_at(32,373,"FCS  %+.1f  %+.1f  %+.1f kN   /   %.0f kW" % [vector.x,vector.y,vector.z,d.get("fcs_w",0)/1000],18,CYAN)
	else:
		return false
	return true

func sfs_page() -> bool:
	var f: Dictionary=obs.sfs
	if station==2 and tab==0:
		for i in 4:
			var pair: Array=[["THR_L","THR_R"],["CRUISE","ATT_ACT"],["BAT","GEN"],["RADIATOR","GEAR_N"]][i]
			for j in 2:
				var key: String=pair[j]
				var part: Dictionary=obs.parts[key]
				text_at(31+230*j,180+i*47,key,18,MUTED)
				text_at(246+230*j,180+i*47,"%.0f K" % part.K if part.valid else "---",20,CYAN if part.get("available",0)==1 else AMBER,true)
		text_at(32,381,"PUMP   "+value("pump",100," %")+"     "+obs.switches.cooling,22)
		warning_banner()
		return true
	if station==0 and tab==1:
		text_at(30,155,"KESTREL    /    COMMAND → OUTPUT",17,CYAN)
		for n in 2:
			var y:=182+n*71
			var a: float=obs.sensors.requested_lift.value if n==0 else f.thrust_set
			var b: float=obs.sensors.lift.value if n==0 else f.fwd_n
			datum(32,y,"DUCTS    /    kN" if n==0 else "CRUISE    /    kN","%+.1f     →     %+.1f" % [a/1000,b/1000],PAPER,26)
			bar(32,y+49,438,absf(b)/maxf(1,absf(a)),ROSE if n else CYAN)
		datum(32,328,"LIFT   /   CRUISE    kW","%.0f    /    %.0f" % [f.power.lift/1000,f.power.thrust/1000])
		text_at(32,386,"GEN MARGIN  %+.0f kW   %s" % [(obs.sensors.generator_rating.value-obs.sensors.load.value)/1000,f.reason.to_upper()],20,AMBER if f.reason!="" else CYAN)
	elif station==1 and tab==3:
		var weight: float=f.weight_n
		text_at(36,177,"SUPPORT    /    "+f.cargo+("    %.1f kN EST" % (f.mount_n/1000) if f.mount_n else ""),24,CYAN)
		text_at(980,177,"WEIGHT  %.1f kN" % (weight/1000),24,PAPER,true)
		for n in 3:
			var load_n: float=[f.fan_n,f.wing_n,f.ground_n][n]
			var y:=234+n*72
			text_at(36,y,["POWERED LIFT","WING","GROUND EST"][n],24)
			bar(285,y-13,402,load_n/weight,ROSE if n==1 else CYAN)
			text_at(976,y,"%+.1f kN    %d%%" % [load_n/1000,100*load_n/weight],26,PAPER,true)
		if f.maneuver:
			metric(462,"SLEW    /    FWD   RGT    kN","%+.1f    %+.1f" % [-f.vector_n.z/1000,f.vector_n.x/1000])
		else:
			metric(462,"PITCH TRIM    /    ATTITUDE","%+.2f°     %s" % [rad_to_deg(f.trim),"SAS" if f.assist else "RATE"])
		metric(526,"FCS DEMAND   /   kN m","%.1f    %.1f    %.1f" % [f.torque.x/1000,f.torque.y/1000,f.torque.z/1000])
		var ratio: Vector3=(f.torque/f.max_nm).abs()
		var limited: bool=ratio[ratio.max_axis_index()]>0.995 or f.power.attitude+1<f.request.attitude
		metric(590,"ACTUAL FCS  /  kW","%.1f   %s" % [f.power.attitude/1000,"SAT" if limited else "NORMAL"],AMBER if limited else CYAN)
	elif station==1 and tab==5:
		metric(192,"DEMAND    /    GEN     kW","%.1f   /   %.1f" % [obs.sensors.load.value/1000,obs.sensors.generator.value/1000])
		metric(268,"GEN ENERGY   /   BUS   MJ","%.2f   /   %.2f" % [f.energy.source/1e6,f.energy.consumed/1e6])
		metric(344,"HEAT   /   EXHAUST   MJ","%.2f   /   %.2f" % [f.energy.heat/1e6,f.energy.env/1e6])
		metric(420,"NEGATIVE WORK   kW","%.1f" % (f.drive.negative/1000))
		metric(496,"AIRBRAKE   /   BODY   kN","%.1f   /   %.1f" % [f.drive.spoiler.length()/1000,f.drive.drag.length()/1000])
		metric(572,"PORT ERROR    W","%.5f" % f.drive.residual)
	else: return false
	return true
