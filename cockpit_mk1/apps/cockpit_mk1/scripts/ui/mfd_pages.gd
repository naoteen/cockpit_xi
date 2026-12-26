extends Control

signal switch_pressed(index: int)
signal changed

const Data = preload("res://scripts/ui/display_data.gd")
const PAGES := [["ELEC","PROP"],["FLIGHT","SYSTEMS","LAND","TRAIN","DISPLAY"],["THERMAL","GEAR","ALERT"]]
const TITLES := ["POWER","MAIN","STATUS"]
const LABELS := {0:"BATT",1:"GEN",2:"MAIN BUS",3:"COOL",4:"ARM",5:"GEAR",6:"ALT HOLD",7:"ATT HOLD",8:"ACK",20:"START / STOP",21:"INTERVAL −",22:"INTERVAL +",23:"SPEED −",24:"SPEED +",25:"GRID",26:"IR",27:"COORD",28:"NEXT",29:"D-07"}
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
	font.font_weight = 600
	resized.connect(update_controls)
	update_controls()

func update_controls() -> void:
	controls.clear()
	if obs.is_empty() or not obs.indications.live:
		repaint()
		return
	var pages: Array = PAGES[station]
	for i in pages.size():
		controls["tab_%d" % i] = Rect2(26+i*(size.x-52)/pages.size(),68,(size.x-52)/pages.size()-4,56)
	if station==1 and tab==3:
		controls["29"] = Rect2(26,485,size.x-52,68)
	var actions: Array = ACTIONS[station][tab]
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
	return not obs.is_empty() and clock-float(obs.sim_time_s) > Data.MAX_AGE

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
						selection.emit(PAGES[station][tab])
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
	draw_line(Vector2(26,60),Vector2(size.x-26,60),EDGE,2)
	draw_rect(Rect2(26,58,52,4),CYAN)
	text_at(28,48,TITLES[station],33)
	text_at(size.x-28,46,"STALE" if stale() else obs.indications.mode,23,AMBER if stale() else MUTED,true)
	for key in controls:
		var rect: Rect2 = controls[key]
		var is_tab: bool = key.begins_with("tab_")
		var selected: bool = is_tab and int(key.get_slice("_",1)) == tab
		var title: String = PAGES[station][int(key.get_slice("_",1))] if is_tab else LABELS[int(key)]
		draw_rect(rect,EDGE if hover==key else (V.PANEL if selected or not is_tab else BG))
		if is_tab:
			draw_rect(Rect2(rect.position.x,119,rect.size.x,4 if selected else 1),CYAN if selected else EDGE)
		else:
			draw_rect(rect,CYAN if pressed==key else EDGE,false,2)
		if key=="20" and not drill.is_empty():
			title = "STOP" if drill.enabled else "START"
		if key=="29":
			title = "D-07    /    STOP AIR COMBAT      [F5]" if drill.get("duel",false) else "D-07    /    AIR COMBAT      [F5]"
			draw_rect(rect,AMBER if drill.get("duel",false) else CYAN,false,3)
		text_at(rect.position.x+12,rect.position.y+rect.size.y*0.65,title,26 if key=="29" else (20 if station==1 and tab==3 else 22),CYAN if selected else (MUTED if is_tab else PAPER))
	if stale():
		return
	if station == 0:
		power()
	elif station == 1:
		main()
	else:
		status()
		warning_banner()
	if result != "":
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

func gauge(center: Vector2,radius: float,ratio: float,tint: Color) -> void:
	draw_arc(center,radius,2.32,7.11,72,EDGE,9,true)
	if ratio>0:
		draw_arc(center,radius,2.32,2.32+4.79*minf(1,ratio),72,tint,8,true)
	for n in 21:
		var axis := Vector2.from_angle(2.32+4.79*n/20)
		draw_line(center+axis*(radius-10),center+axis*(radius-(20 if n%5==0 else 15)),MUTED,2,true)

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
			draw_circle(pin,10,tint,i.gear=="DOWN",3,true)
	draw_set_transform(Vector2.ZERO)

func power() -> void:
	var sw: Dictionary = obs.switches
	var i: Dictionary = obs.indications
	if tab==0:
		var online: bool = i.gen=="ONLINE"
		var connected: bool = sw.bus and online
		datum(31,155,"BATTERY",value("battery_soc",100," %"))
		datum(288,155,"GEN  /  "+i.gen,value("generator",0.001," kW"),RED if i.gen=="FAULT" else PAPER)
		bar(31,200,164,obs.sensors.battery_soc.value)
		if i.gen=="STARTING":
			bar(288,200,164,obs.sensors.startup.value)
			text_at(460,234,value("startup",100," %"),18,CYAN,true)
		elif online and obs.sensors.generator_rating.value>0:
			bar(288,200,164,obs.sensors.generator.value/obs.sensors.generator_rating.value)
		var a := CYAN if sw.battery else MUTED
		var b := CYAN if connected else MUTED
		draw_polyline(PackedVector2Array([Vector2(88,215),Vector2(88,254),Vector2(194,254)]),a,3,true)
		draw_polyline(PackedVector2Array([Vector2(352,215),Vector2(352,254),Vector2(290,254)]),CYAN if online else EDGE,3,true)
		draw_line(Vector2(194,254),Vector2(290,254),CYAN if online else EDGE,3,true)
		draw_line(Vector2(352,254),Vector2(352,276),b,3,true)
		draw_line(Vector2(352,276),Vector2(352 if sw.bus else 320,301),b,4,true)
		for pos in [Vector2(88,254),Vector2(352,254),Vector2(352,276),Vector2(352,301)]:
			draw_circle(pos,5,PAPER)
		text_at(31,286,"AUX   /   INSTR",18,a)
		draw_line(Vector2(284,307),Vector2(460,307),b,5,true)
		datum(31,334,"TOTAL LOAD",value("load",0.001," kW"))
		datum(265,334,"MAIN BUS","CONNECTED" if connected else ("NO POWER" if sw.bus else "OPEN"),b,25)
	else:
		airframe(Vector2(134,246),0.91,false)
		datum(262,156,"THRUST  /  "+("ARM" if sw.arm else "SAFE"),i.limit,AMBER if i.limit in ["POWER","THERMAL"] else PAPER)
		datum(262,225,"LIFT  /  ACTUAL",value("lift",0.001," kN"))
		if rated_lift>0:
			bar(262,267,218,obs.sensors.lift.value/rated_lift)
		datum(262,320,"REQUEST",value("requested_lift",0.001," kN"))
		text_at(32,365,"DRAW   "+value("drive",0.001," kW"),22)

func main() -> void:
	if tab==3:
		training_page()
		return
	if tab==4:
		display_page()
		return
	var i: Dictionary = obs.indications
	var center := Vector2(270,379)
	if tab==0:
		for side in [-1,1]:
			var angle := 0.0 if side==1 else PI
			draw_arc(center,188,angle-1.17,angle+1.17,60,MUTED,4,true)
			for n in range(-12,13):
				var ray := Vector2.from_angle(angle+n*PI/36)
				draw_line(center+ray*181,center+ray*(163 if n%3==0 else 172),MUTED,3,true)
		if Data.valid(obs,"pitch",clock) and Data.valid(obs,"roll",clock):
			draw_set_transform(center,-deg_to_rad(obs.sensors.roll.value))
			for n in range(-90,91,10):
				var y := (float(obs.sensors.pitch.value)-n)*4
				if absf(y)>117: continue
				var span := 94 if n==0 else 48
				for d in [-1,1]:
					draw_line(Vector2(18*d,y),Vector2(span*d,y),CYAN if n==0 else EDGE,4,true)
				text_at(56,y-5,str(n),17,MUTED)
			draw_set_transform(Vector2.ZERO)
			draw_polyline(PackedVector2Array([center+Vector2(-85,0),center+Vector2(-29,0),center+Vector2(0,18),center+Vector2(29,0),center+Vector2(85,0)]),PAPER,6,true)
		text_at(200,202,"HDG   "+value("heading",1,"°"),25,CYAN)
		text_at(176,581,"HOLD   "+value("altitude_ref",1," m"),26)
	else:
		airframe(center,1.62,true)
		if Data.valid(obs,"gear_extension",clock):
			gauge(center,204,obs.sensors.gear_extension.value,RED if i.gear=="JAM" else CYAN)
			text_at(176,585,"GEAR   "+value("gear_extension",100," %"),25)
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
		datum(574,461,"GEAR  /  "+("CONTACT" if i.contact else "CLEAR"),"%s    %d / 3 SUPPORTS" % [i.gear,i.support],RED if i.gear=="JAM" else PAPER)
		var fix := Data.navigation_fix(obs,goal,clock)
		datum(574,551,fix.get("label","NAV"),"---" if fix.is_empty() else "%.1f m" % fix.distance,CYAN)

func display_page() -> void:
	metric(190,"WORLD GRID","ON" if show_grid else "OFF")
	metric(260,"PANORAMA","WHITE HOT" if ir_selected else "VISIBLE")
	metric(330,"COORDINATES  /  E N Y","ON" if coordinates else "OFF")
	text_at(30,431,"ESC    HUD STYLE   /   LIGHTING   /   BRIGHTNESS",26,MUTED)
	text_at(30,497,"IR    MONOCHROME EXTERIOR",23,MUTED)
	text_at(30,538,"TRAINING OBJECTS SHOWN IN WHITE",22,MUTED)

func training_page() -> void:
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
		var pump := AMBER if "LOW FLOW" in obs.alarms else (CYAN if flow>0 else MUTED)
		var center := Vector2(132,265)
		gauge(center,94,flow,pump)
		text_at(98,251,"FLOW",20,MUTED)
		text_at(78,284,value("pump",100," %"),28,pump)
		draw_polyline(PackedVector2Array([Vector2(222,230),Vector2(240,230),Vector2(240,308),Vector2(222,308)]),pump,3,true)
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
