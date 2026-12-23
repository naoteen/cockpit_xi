extends Control

signal switch_pressed(index: int)
signal changed

const Data = preload("res://scripts/ui/display_data.gd")
const PAGES := [["ELEC","PROP"],["FLIGHT","SYSTEMS","LAND","TRAIN","DISPLAY"],["THERMAL","GEAR","ALERT"]]
const TITLES := ["POWER","MAIN","STATUS"]
const LABELS := {0:"BATT",1:"GEN",2:"MAIN BUS",3:"COOL",4:"ARM",5:"GEAR",6:"ALT HOLD",7:"ATT HOLD",8:"ACK",20:"START / STOP",21:"INTERVAL −",22:"INTERVAL +",23:"SPEED −",24:"SPEED +",25:"GRID",26:"IR"}
const ACTIONS := [[[0,1,2],[4]],[[6,7],[],[5,6],[20,21,22,23,24],[25,26]],[[3],[5],[8]]]
const PAPER := Color("e4edf9")
const MUTED := Color("a4b8d7")
const CYAN := Color("78ebfa")
const AMBER := Color("ffb76b")
const RED := Color("ff775f")
const EDGE := Color("344765")
const BG := Color("101929")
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
	var actions: Array = ACTIONS[station][tab]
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
	if old.is_empty() or old.indications.live != obs.indications.live:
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
					tab = int(over.get_slice("_",1))
					update_controls()
				elif not stale():
					switch_pressed.emit(int(over))
		repaint()
		accept_event()

func notice(key: String, why: String) -> void:
	result = key + ("  /  受付" if why.is_empty() else "  /  "+why)
	rejected = not why.is_empty()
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
		draw_rect(Rect2(Vector2.ZERO,size),Color("080d17"))
		return
	draw_rect(Rect2(0,0,size.x,6),CYAN)
	text_at(28,48,TITLES[station],33)
	text_at(size.x-28,46,"STALE" if stale() else obs.indications.mode,23,AMBER if stale() else MUTED,true)
	for key in controls:
		var rect: Rect2 = controls[key]
		var is_tab: bool = key.begins_with("tab_")
		var selected: bool = is_tab and int(key.get_slice("_",1)) == tab
		var title: String = PAGES[station][int(key.get_slice("_",1))] if is_tab else LABELS[int(key)]
		draw_rect(rect,Color("263b58") if hover == key or selected else Color("19263b"))
		draw_rect(rect,CYAN if pressed == key or selected else EDGE,false,2)
		if key=="20" and not drill.is_empty():
			title = "STOP" if drill.enabled else "START"
		text_at(rect.position.x+12,rect.position.y+rect.size.y*0.65,title,20 if station==1 and tab==3 else 22,CYAN if selected else PAPER)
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

func power() -> void:
	var sw: Dictionary = obs.switches
	if tab == 0:
		metric(176,"GEN",obs.indications.gen + ("  %d%%" % roundi(obs.sensors.startup.value*100) if obs.indications.gen=="STARTING" else ""))
		metric(225,"MAIN BUS","CONNECTED" if sw.bus else "OPEN")
		metric(274,"BATTERY",value("battery_soc",100," %"))
		metric(323,"LOAD",value("load",0.001," kW"))
		metric(365,"GEN OUTPUT",value("generator",0.001," kW"))
	else:
		metric(176,"THRUST", "ARMED" if sw.arm else "SAFE")
		metric(225,"LIMIT",obs.indications.limit,AMBER if obs.indications.limit in ["POWER","THERMAL"] else PAPER)
		metric(274,"LIFT ACTUAL",value("lift",0.001," kN"))
		metric(323,"REQUEST",value("requested_lift",0.001," kN"))
		metric(365,"DRAW",value("drive",0.001," kW"))

func main() -> void:
	if tab==3:
		training_page()
		return
	if tab==4:
		display_page()
		return
	var i: Dictionary = obs.indications
	if tab == 1:
		metric(176,"ELECTRICAL",i.gen + (" / BUS ON" if obs.switches.bus else " / BUS OPEN"))
		metric(225,"PROPULSION",i.limit)
		metric(274,"COOLING",obs.switches.cooling+" / "+value("pump",100," %"))
		metric(323,"LANDING GEAR",i.gear)
		metric(372,"ACTIVE ALERTS",str(obs.alarms.size()),AMBER if i.alert else PAPER)
	else:
		metric(176,"AGL",value("altitude_agl",1," m"))
		metric(225,"GROUND SPEED",value("speed",1," m/s"))
		metric(274,"VERTICAL SPEED",value("climb",1," m/s"))
		metric(323,"LANDING GEAR","%s / %d SUPPORTS" % [i.gear,i.support])
		var fix := Data.navigation_fix(obs,goal,clock)
		metric(372,fix.get("label","NAV"),"---" if fix.is_empty() else "%.1f m" % fix.distance,CYAN)
		if tab == 0:
			metric(421,"HOLD REF",value("altitude_ref",1," m"))
	var center := Vector2(size.x/2,537)
	var outline := PackedVector2Array([Vector2(-45,-31),Vector2(0,-57),Vector2(45,-31),Vector2(55,37),Vector2(0,53),Vector2(-55,37),Vector2(-45,-31)])
	draw_set_transform(center)
	draw_polyline(outline,CYAN if obs.switches.arm else MUTED,3,true)
	for side in [-1,1]:
		draw_rect(Rect2(side*92-22,-27,44,70),AMBER if i.limit in ["POWER","THERMAL"] else MUTED,false,3)
		draw_line(Vector2(side*48,10),Vector2(side*70,10),EDGE,3,true)
	for k in [Vector2(0,-33),Vector2(-38,35),Vector2(38,35)]:
		draw_circle(k,5,CYAN if i.gear=="DOWN" else EDGE)
	var ratio := float(obs.sensors.lift.value)/18000.0 if Data.valid(obs,"lift",clock) else 0.0
	draw_arc(Vector2.ZERO,130,2.55,3.73,26,EDGE,3,true)
	if ratio > 0:
		draw_arc(Vector2.ZERO,130,2.55,2.55+1.18*clampf(ratio,0,1),26,CYAN,4,true)
	draw_set_transform(Vector2.ZERO)

func display_page() -> void:
	metric(190,"WORLD GRID", "ON" if show_grid else "OFF",CYAN if show_grid else MUTED)
	metric(260,"PANORAMA", "WHITE HOT" if ir_selected else "VISIBLE",AMBER if ir_selected else PAPER)
	metric(330,"TRAVEL RULERS", "E / N / Y")
	text_at(30,423,"GRID   FIXED COORDINATE TICKS",26,MUTED)
	text_at(30,477,"IR   MONOCHROME EXTERIOR",26,MUTED)
	text_at(30,524,"TRAINING OBJECTS SHOWN IN WHITE",22,MUTED)

func training_page() -> void:
	if drill.is_empty():
		return
	var state: String = drill.phase
	var tone := RED if state=="LAUNCH" else (AMBER if state=="LOCK" else CYAN)
	metric(184,"RANGE EXERCISE",state,tone)
	metric(252,"LAUNCH INTERVAL","%.0f s" % drill.interval)
	metric(318,"FOLLOW SPEED","%.0f m/s" % drill.speed)
	metric(384,"ACTIVE TARGETS","%d / 2" % drill.active)
	metric(450,"INTERCEPTED  /  REACHED","%d  /  %d" % [drill.hits,drill.misses])
	text_at(31,527,"LEFT / F   FIRE     ·     HOLD RIGHT   MFD",25,MUTED)
	text_at(31,567,"F1  FORWARD     ·     F2  CONSOLE",23,MUTED)

func warning_banner() -> void:
	var alerts: Array = obs.alarms
	var phase: String = drill.get("phase","OFF")
	var message := ""
	var tone := AMBER
	if phase=="LOCK":
		message = "SIM  /  INCOMING LOCK"
	elif phase=="LAUNCH":
		message = "SIM  /  LAUNCH"
		tone = RED
	if not alerts.is_empty():
		if message == "":
			message = String(alerts[0])+"   ·   ALERT"
			tone = RED if obs.indications.alert>1 else AMBER
		else:
			message += "   ·   SYS ALERT"
	if message != "":
		draw_rect(Rect2(26,132,size.x-52,29),Color("442f29"))
		text_at(35,154,message,21,tone)

func status() -> void:
	var i: Dictionary = obs.indications
	if tab == 0:
		metric(182,"COOLING",obs.switches.cooling)
		metric(240,"CORE",value("drive_temperature",1," °C",-273.15),AMBER if "HOT" in obs.alarms else PAPER)
		metric(298,"FLOW",value("pump",100," %"))
	elif tab == 1:
		metric(182,"GEAR",i.gear)
		metric(240,"TRAVEL",value("gear_extension",100," %"))
		metric(298,"SUPPORT","%d / 3" % i.support)
		metric(352,"GROUND","CONTACT" if i.contact else "CLEAR")
	else:
		text_at(30,188,"ACKNOWLEDGED" if i.alert and not i.audible else ("ACTIVE" if i.alert else "NO ACTIVE ALERT"),25,AMBER if i.alert else MUTED)
		for n in mini(obs.alarms.size(),6):
			text_at(30,216+n*28,obs.alarms[n],24,RED if i.alert==2 else AMBER)
		if obs.alarms.size()>6:
			text_at(30,389,"+%d" % (obs.alarms.size()-6),20,AMBER)
