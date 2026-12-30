extends RefCounted

# Four lift nozzles and three pairs of opposing jets. +Y is up, -Z forward.
const X := 1.45
const Z := 1.0
var jets: Array[Dictionary] = []
var tau: float
var demand_w := 0.0
var draw_w := 0.0
var lift := 0.0
var requested_lift := 0.0
var rated_lift: float

func _init(cfg: Dictionary) -> void:
	tau = cfg.thrust_tau_s
	rated_lift = cfg.lift_n * 4.0
	for z in [-Z, Z]:
		for x in [-X, X]:
			_add(Vector3(x, 0, z), Vector3.UP, cfg.lift_n, 12.0)
	for z in [-Z, Z]:
		for axis in [Vector3.RIGHT, Vector3.LEFT]:
			_add(Vector3(0, 0, z), axis, cfg.lateral_n, 8.0)
	for axis in [Vector3.BACK, Vector3.FORWARD]:
		_add(Vector3.ZERO, axis, cfg.axial_n, 8.0)

func _add(pos: Vector3, axis: Vector3, rating: float, cost: float) -> void:
	jets.append({"pos": pos, "axis": axis, "max_n": rating, "w_per_n": cost,
		"fault": false, "target": 0.0, "spool": 0.0, "actual": 0.0})

func request(force: Vector3, moment: Vector3, dt: float) -> float:
	demand_w = 0.0
	requested_lift = 0.0
	for jet in jets:
		var p: Vector3 = jet.pos
		var axis: Vector3 = jet.axis
		var thrust := force.dot(axis)
		if axis.y != 0:
			thrust = (force.y - moment.x * p.z / (Z*Z) + moment.z * p.x / (X*X)) / 4.0
		elif axis.x != 0:
			thrust = (force.x + moment.y * p.z / (Z*Z)) * axis.x / 2.0
		jet.target = clampf(thrust, 0.0, jet.max_n)
		jet.spool = 0.0 if jet.fault else lerpf(jet.actual, jet.target, 1.0 - exp(-dt/tau))
		demand_w += jet.spool * jet.w_per_n
		requested_lift += jet.target * axis.y
	return demand_w

func deliver(body: RigidBody3D, supplied_w: float) -> void:
	var fraction := clampf(supplied_w / demand_w, 0.0, 1.0) if demand_w > 0 else 0.0
	var frame := body.global_basis
	lift = 0.0
	draw_w = 0.0
	for jet in jets:
		jet.actual = jet.spool * fraction
		lift += jet.actual * jet.axis.y
		draw_w += jet.actual * jet.w_per_n
		if jet.actual > 0:
			body.apply_force((frame * jet.axis) * jet.actual, frame * jet.pos)
