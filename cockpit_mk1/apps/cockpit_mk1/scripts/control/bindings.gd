extends RefCounted

const PANEL := ["BATTERY","GEN","BUS","COOL","ARM","GEAR","ALT HOLD","ATT HOLD","ACK"]
const SHORT := ["1","2","3","4","5","G","H","T","M"]
const SWITCHES := [KEY_1,KEY_2,KEY_3,KEY_4,KEY_5,KEY_G,KEY_H,KEY_T,KEY_M]
const AXES := {
	"left":[KEY_A,JOY_AXIS_LEFT_X,-1], "right":[KEY_D,JOY_AXIS_LEFT_X,1],
	"forward":[KEY_W,JOY_AXIS_LEFT_Y,-1], "back":[KEY_S,JOY_AXIS_LEFT_Y,1],
	"yaw_l":[KEY_Q,JOY_AXIS_RIGHT_X,-1], "yaw_r":[KEY_E,JOY_AXIS_RIGHT_X,1],
	"pitch_up":[KEY_DOWN,JOY_AXIS_RIGHT_Y,1], "pitch_down":[KEY_UP,JOY_AXIS_RIGHT_Y,-1],
	"bank_l":[KEY_LEFT,-1,0], "bank_r":[KEY_RIGHT,-1,0],
	"rise":[KEY_SPACE,-1,0],"sink":[KEY_C,-1,0]}
const BUTTONS := {
	"rise":JOY_BUTTON_RIGHT_SHOULDER,"sink":JOY_BUTTON_LEFT_SHOULDER,
	"menu":JOY_BUTTON_START,"view":JOY_BUTTON_Y,"prev":JOY_BUTTON_DPAD_LEFT,
	"next":JOY_BUTTON_DPAD_RIGHT,"activate":JOY_BUTTON_A,
	"cancel":JOY_BUTTON_B,"GEAR":JOY_BUTTON_X,
	"bank_l":JOY_BUTTON_DPAD_UP,"bank_r":JOY_BUTTON_DPAD_DOWN}
const UTILITY := {"view":KEY_F3,"menu":KEY_ESCAPE,"capture":KEY_F12,"cancel":KEY_X}

func add_key(action: String, key: int) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	InputMap.action_add_event("mk_"+action,event)

func install(deadzone: float) -> void:
	for action in PANEL+AXES.keys()+BUTTONS.keys()+UTILITY.keys():
		if not InputMap.has_action("mk_"+action):
			InputMap.add_action("mk_"+action,deadzone)
		else:
			InputMap.action_erase_events("mk_"+action)
		InputMap.action_set_deadzone("mk_"+action,deadzone)
	for i in PANEL.size():
		add_key(PANEL[i], SWITCHES[i])
	for action in UTILITY:
		add_key(action, UTILITY[action])
	for action in AXES:
		var spec: Array = AXES[action]
		add_key(action,spec[0])
		if spec[1] >= 0:
			var axis := InputEventJoypadMotion.new()
			axis.axis = spec[1]
			axis.axis_value = spec[2]
			InputMap.action_add_event("mk_"+action,axis)
	for action in BUTTONS:
		var btn := InputEventJoypadButton.new()
		btn.button_index = BUTTONS[action]
		InputMap.action_add_event("mk_"+action,btn)

func axis(a: String, b: String, sensitivity: float) -> float:
	return clampf(Input.get_axis("mk_"+a,"mk_"+b)*sensitivity,-1.0,1.0)

func read(pilot, sensitivity: float) -> void:
	pilot.move = Vector3(axis("left","right",sensitivity),axis("sink","rise",sensitivity),axis("forward","back",sensitivity))
	pilot.turn = Vector3(axis("pitch_down","pitch_up",sensitivity),axis("yaw_r","yaw_l",sensitivity),axis("bank_r","bank_l",sensitivity))
