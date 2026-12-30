extends RefCounted
# All distances in metres. X = east, Y of the map = north (-world Z).
# Gates are cylinders, so a test pilot can choose a safe climb profile.
const FLIGHT := {
	"id":"TRIAL-01", "name":"FLIGHT", "machine":"KESTREL", "scene":"sfs", "version":1,
	"brief":"北へ離陸 → 右旋回して東の巡航ゲート → 減速して B パッドに着陸",
	"limit":420, "stop":0.65, "hold":1.0, "feet":2,
	"goals":[
		{"name":"NORTH", "at":Vector2(0,250), "r":105, "agl":12},
		{"name":"EAST", "at":Vector2(270,400), "r":175, "agl":12, "mode":"CRUISE"},
		{"name":"PAD B", "at":Vector2(0,160), "r":15}
	]
}
const MOBILITY := {
	"id":"TRIAL-02", "name":"MOBILITY", "machine":"BULWARK", "scene":"heavy", "version":1,
	"brief":"北へ反復跳躍 → 誘導路・B パッドで四脚支持 → 格納庫の先の斜面で停止",
	"limit":300, "stop":0.8, "hold":0.5, "feet":4,
	"goals":[
		{"name":"APRON", "at":Vector2(0,80), "r":20},
		{"name":"PAD B", "at":Vector2(0,160), "r":16},
		{"name":"RIDGE", "at":Vector2(0,298), "r":22}
	]
}
# Measure sensor azimuth, independently from the pilot's free-look camera.
const ALIGNMENT := {
	"id":"TRIAL-03","name":"ALIGNMENT","machine":"BULWARK","scene":"heavy","version":1,
	"brief":"跳躍中に右標識を観測 → APRON に着地 → 左標識を観測 → PAD B に着地",
	"limit":300,"stop":0.8,"hold":0.5,"feet":4,
	"goals":[
		{"name":"OBS R","at":Vector2(50,130),"r":3,"observe":true},
		{"name":"APRON","at":Vector2(0,80),"r":20},
		{"name":"OBS L","at":Vector2(-50,210),"r":3,"observe":true},
		{"name":"PAD B","at":Vector2(0,160),"r":16}
	]
}
const ENCOUNTER := {
	"id":"TRIAL-04","name":"ENCOUNTER","machine":"BULWARK","scene":"heavy","version":1,
	"brief":"北の試験機を観測 → 模擬信号に X で隔離を要求 → APRON に着地",
	"limit":180,"stop":0.8,"hold":0.5,"feet":4,
	"goals":[{"name":"ECHO","at":Vector2(0,130),"r":3,"observe":true},
		{"name":"APRON","at":Vector2(0,80),"r":20}]
}
var awaiting_signal:=false
const DWELL := 0.35
const CONE := 9.0
var bearing_error := 0.0
var visible_target := false
var observing_s := 0.0

static func beacon(g: Dictionary) -> Vector3:
	return Vector3(g.at.x,30,-g.at.y)

func observe(body, g: Dictionary, dt: float) -> bool:
	var sensor: Transform3D = body.global_transform*body.poses.SENSOR_HEAD
	var sight := beacon(g)-sensor.origin
	var forward := -sensor.basis.z
	bearing_error = rad_to_deg(Vector2(forward.x,-forward.z).angle_to(Vector2(sight.x,-sight.z)))
	visible_target = false
	if body.sensor_ok() and sight.length()<250 and sight.length()>0.01:
		var query := PhysicsRayQueryParameters3D.create(sensor.origin,beacon(g),body.collision_mask,[body.get_rid()])
		visible_target = body.get_world_3d().direct_space_state.intersect_ray(query).is_empty()
	var valid: bool = visible_target and not body.contact and body.height()>=3 and absf(bearing_error)<=CONE
	stable = stable+dt if valid else 0.0
	observing_s += dt
	return stable+1e-6>=DWELL

const BOUNDARY := 1850.0
var spec: Dictionary
var index := 0
var stable := 0.0
var airborne := false
var completed := []
var outcome := ""
var reason := ""

func _init(definition: Dictionary) -> void:
	spec = definition

func goal() -> Dictionary:
	return spec.goals[mini(index,spec.goals.size()-1)]

func finish(result: String, why: String) -> void:
	if outcome.is_empty():
		outcome = result
		reason = why

# Observe the existing contact solver. Never reset a body or issue flight commands.
func step(body, dt: float) -> void:
	if outcome != "": return
	var pos := Vector2(body.position.x,-body.position.z)
	if not pos.is_finite() or not body.linear_velocity.is_finite():
		finish("FAILED","INVALID STATE")
	elif body.sim_time >= spec.limit:
		finish("FAILED","TIME LIMIT")
	elif maxf(absf(pos.x),absf(pos.y)) > BOUNDARY:
		finish("FAILED","OUT OF RANGE")
	elif body.hull_contact or body.damage:
		finish("FAILED","HULL / HARD LANDING")
	if outcome != "": return
	var g := goal()
	var flying: bool = not body.contact and body.height()>1.0
	airborne = airborne or flying
	var inside: bool = pos.distance_to(g.at) <= g.r
	if g.get("observe",false):
		if not observe(body,g,dt): return
	elif g.has("agl"):
		if not (inside and flying and body.height()>=g.agl): return
		if g.has("mode") and body.mode()!=g.mode: return
	else:
		if awaiting_signal: return
		var supported: bool = body.ground and body.foot_count>=spec.feet and body.linear_velocity.length()<=spec.stop
		if spec.scene=="heavy": supported = supported and body.mode()=="STAND"
		stable = stable+dt if airborne and inside and supported else 0.0
		if stable+1e-6 < spec.hold: return
		airborne = false # Each landing zone requires a fresh departure.
	var result := {"name":g.name,"s":body.sim_time,"tick":body.tick}
	if g.get("observe",false):
		result.merge({"error_deg":bearing_error,"observation_s":observing_s,"heading_deg":rad_to_deg(body.rotation.y)})
		observing_s = 0.0
	completed.append(result)
	index += 1
	stable = 0
	if index == spec.goals.size(): finish("SUCCESS","")
