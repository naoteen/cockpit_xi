extends RefCounted

const PANEL := ["BATTERY","GEN","BUS","COOL","ARM","GEAR","ALT HOLD","ATT HOLD","ACK"]
const SHORT := ["1","2","3","4","5","G","H","T","M"]
const SWITCHES := [KEY_1,KEY_2,KEY_3,KEY_4,KEY_5,KEY_G,KEY_H,KEY_T,KEY_M]
const AXES := {
	"left":[KEY_A,-1,0], "right":[KEY_D,-1,0],
	"forward":[KEY_W,JOY_AXIS_LEFT_Y,-1], "back":[KEY_S,JOY_AXIS_LEFT_Y,1],
	"yaw_l":[KEY_Q,JOY_AXIS_LEFT_X,-1], "yaw_r":[KEY_E,JOY_AXIS_LEFT_X,1],
	"pitch_up":[KEY_DOWN,JOY_AXIS_RIGHT_Y,1], "pitch_down":[KEY_UP,JOY_AXIS_RIGHT_Y,-1],
	"bank_l":[KEY_LEFT,JOY_AXIS_RIGHT_X,-1], "bank_r":[KEY_RIGHT,JOY_AXIS_RIGHT_X,1],
	"rise":[KEY_SPACE,-1,0],"sink":[KEY_C,-1,0]}
const SFS_LEVER := {
	"throttle_up":[KEY_I,JOY_AXIS_TRIGGER_RIGHT,1],
	"throttle_down":[KEY_K,JOY_AXIS_TRIGGER_LEFT,1]}
const BUTTONS := {
	"rise":JOY_BUTTON_RIGHT_SHOULDER,"sink":JOY_BUTTON_LEFT_SHOULDER,
	"menu":JOY_BUTTON_START,"view":JOY_BUTTON_Y,"activate":JOY_BUTTON_A,
	"cancel":JOY_BUTTON_B,"station":JOY_BUTTON_X,
	"level":JOY_BUTTON_LEFT_STICK,"center":JOY_BUTTON_RIGHT_STICK,
	"look_l":JOY_BUTTON_DPAD_LEFT,"look_r":JOY_BUTTON_DPAD_RIGHT,
	"look_up":JOY_BUTTON_DPAD_UP,"look_down":JOY_BUTTON_DPAD_DOWN}
const UTILITY := {"view":KEY_F3,"menu":KEY_ESCAPE,"capture":KEY_F12,"cancel":KEY_X}

func add_key(action: String, key: int) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	InputMap.action_add_event("mk_"+action,event)

func install(deadzone: float, overrides: Dictionary={}, sfs:=false, ms:=false) -> void:
	var axes:=AXES.duplicate()
	if sfs: axes.merge(SFS_LEVER)
	if ms:
		axes["base_right"]=[KEY_E,JOY_AXIS_LEFT_X,1]
		axes["base_left"]=[KEY_Q,JOY_AXIS_LEFT_X,-1]
		axes["top_left"]=[KEY_COMMA,JOY_AXIS_RIGHT_X,-1]
		axes["top_right"]=[KEY_PERIOD,JOY_AXIS_RIGHT_X,1]
		axes["yaw_l"]=[KEY_Q,JOY_AXIS_LEFT_X,-1]
		axes["yaw_r"]=[KEY_E,JOY_AXIS_LEFT_X,1]
		axes["bank_l"]=[KEY_LEFT,-1,0]
		axes["bank_r"]=[KEY_RIGHT,-1,0]
	for action in PANEL+axes.keys()+SFS_LEVER.keys()+BUTTONS.keys()+UTILITY.keys():
		if not InputMap.has_action("mk_"+action):
			InputMap.add_action("mk_"+action,deadzone)
		else:
			InputMap.action_erase_events("mk_"+action)
		InputMap.action_set_deadzone("mk_"+action,deadzone)
	for i in PANEL.size():
		add_key(PANEL[i], SWITCHES[i])
	for action in UTILITY:
		add_key(action, UTILITY[action])
	for action in axes:
		var spec: Array = axes[action]
		if action in ["rise","sink"] and overrides.has(action):
			var assignment=overrides[action]
			if assignment is Array and assignment.size()==2 and assignment[0] in [-1,0,1,2,3] and assignment[1] in [-1,1]:
				spec=[spec[0],int(assignment[0]),int(assignment[1])]
		if spec[0]!=0: add_key(action,spec[0])
		if spec[1] >= 0:
			var axis := InputEventJoypadMotion.new()
			axis.axis = spec[1]
			axis.axis_value = spec[2]
			InputMap.action_add_event("mk_"+action,axis)
	if ms:
		for direction in [-1,1]:
			var axis := InputEventJoypadMotion.new()
			axis.axis=JOY_AXIS_RIGHT_X
			axis.axis_value=direction
			InputMap.action_add_event("mk_yaw_l" if direction<0 else "mk_yaw_r",axis)
	for action in BUTTONS:
		var btn := InputEventJoypadButton.new()
		btn.button_index = BUTTONS[action]
		InputMap.action_add_event("mk_"+action,btn)

func axis(a: String, b: String, sensitivity: float) -> float:
	return clampf(Input.get_axis("mk_"+a,"mk_"+b)*sensitivity,-1.0,1.0)

# RB selects the jump direction on the right stick. Left X remains yaw
# through the entire jump. The existing mappings still apply in free flight.
func jump_direction(pilot, sensitivity:float) -> void:
	if pilot.move.y<=0.25: return
	var lateral:=axis("top_left","top_right",sensitivity)
	if absf(lateral)>0.01: pilot.move.x=lateral
	pilot.turn.y=axis("base_right","base_left",sensitivity)

func read(pilot, sensitivity: float) -> void:
	pilot.move = Vector3(axis("left","right",sensitivity),axis("sink","rise",sensitivity),axis("forward","back",sensitivity))
	pilot.turn = Vector3(axis("pitch_down","pitch_up",sensitivity),axis("yaw_r","yaw_l",sensitivity),axis("bank_r","bank_l",sensitivity))
