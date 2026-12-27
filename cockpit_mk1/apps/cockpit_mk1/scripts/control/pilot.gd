extends RefCounted

var throttle_axis := 0.0
var move := Vector3.ZERO
var turn := Vector3.ZERO
var target_alt := 0.0
var target_att := Vector3.ZERO
var mode := "MANUAL ASSIST"
var airborne_request := false

func clear_input() -> void:
	throttle_axis = 0.0
	move = Vector3.ZERO
	turn = Vector3.ZERO

func assist(which: String, body) -> String:
	if which == mode or which == "MANUAL ASSIST":
		mode = "MANUAL ASSIST"
		return ""
	if not body.online() or not body.sensor_ok():
		return "計器と推進を確認"
	if body.contact or body.height() < 0.5:
		return "離陸後に操作"
	mode = which
	target_alt = body.height()
	target_att = body.global_rotation
	return ""

func calculate(body, dt: float) -> float:
	var frame: Basis = body.global_basis
	var velocity: Vector3 = body.linear_velocity
	if not body.online() or not body.sensor_ok() or body.contact:
		mode = "MANUAL ASSIST"
	if not body.online() or (body.contact and move.y <= 0.0):
		airborne_request = false
		return body.drive.request(Vector3.ZERO, Vector3.ZERO, dt)
	if (mode == "ALT HOLD" and absf(move.y) > 0.04) or (mode == "ATT HOLD" and turn.length() > 0.04):
		mode = "MANUAL ASSIST"
	airborne_request = true
	var heading := Basis(Vector3.UP, body.global_rotation.y)
	var desired := heading * Vector3(move.x * 20.0, 0, move.z * 30.0)
	desired.y = move.y * (4.5 if move.y > 0.0 else 2.6)
	if mode == "ALT HOLD":
		desired.y = clampf((target_alt - body.height()) * 1.6, -2.0, 2.0)
	elif body.sensor_ok() and body.height() < 2.5 and desired.y < 0.0:
		desired.y = maxf(desired.y, -0.78 - 0.7 * maxf(0.0, body.height()))
	var accel := (desired - velocity) * Vector3(2.1, 2.7, 2.1)
	accel.y += body.cfg.gravity
	var force: Vector3 = (frame.inverse() * accel) * body.mass
	var goal := Vector3(turn.x * 0.21, body.global_rotation.y, turn.z * 0.21)
	if mode == "ATT HOLD":
		goal = target_att
	var relative := frame.inverse() * Basis.from_euler(goal)
	var error := relative.get_rotation_quaternion()
	var rot := Vector3(error.x, error.y, error.z) * (2.0 if error.w >= 0.0 else -2.0)
	var angular := frame.inverse() * (body.angular_velocity as Vector3)
	var alpha := rot * 18.0 - angular * 9.5
	if mode != "ATT HOLD":
		alpha.y = (turn.y * 1.12 - angular.y) * 8.0
	return body.drive.request(force, body.inertia * alpha, dt)
