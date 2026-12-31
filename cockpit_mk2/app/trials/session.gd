extends Node
const Course = preload("res://trials/course.gd")
const Log = preload("res://trials/flight_log.gd")
const View = preload("res://trials/view.gd")
var course: Course
var logbook := Log.new()
var view := View.new()
var world
var options: Dictionary
var final := false
var encounter
const Encounter = preload("res://trials/encounter.gd")

func configure(host, settings: Dictionary) -> void:
	world = host
	options = settings
	options.get("features",{}).erase("waist")
	if options.get("features",{}).has("legs"): options.features.erase("vector")
	course = Course.new(settings.spec)
	if settings.spec.id=="TRIAL-04":
		encounter=Encounter.new()
		course.awaiting_signal=true
	if settings.spec.scene=="heavy" and settings.get("experimental",false):
		preload("res://scripts/physics/nozzle_bank.gd").install(host.ship)
		if not settings.get("features",{}).is_empty():
			preload("res://scripts/physics/articulation.gd").install(host.ship,settings.features)
	# Use the same recorder for switch/annunciator events and physics samples.
	host.book = logbook

func _ready() -> void:
	# Run after the body has delivered thrust and updated support this tick.
	process_physics_priority = 10
	world.add_child(view)
	view.attach(self)
	logbook.begin(world,options)
	view.mark(course.goal())
	if encounter: encounter.begin(self)

func _physics_process(dt: float) -> void:
	if final: return
	var body = world.ship
	if encounter: encounter.step(self,dt)
	logbook.sample(body,world.sfs,course.goal())
	var previous := course.index
	course.step(body,dt)
	if course.index != previous:
		if encounter and course.index==1: encounter.start(self)
		logbook.event("objective",course.completed.back(),body)
		if course.outcome=="": view.mark(course.goal())
	if course.outcome!="": conclude()

func _process(_dt: float) -> void:
	if not final: view.refresh()

func abort() -> void:
	course.finish("ABORTED","PILOT")
	conclude()

func conclude() -> void:
	if final: return
	final = true
	if encounter: encounter.close(self)
	if world.xr_rig: world.xr_rig.desktop()
	world.menu.hide()
	world.active = false
	world.ship.pilot.clear_input()
	world.audio.stop_all()
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	logbook.finish(course,world.ship)
	view.debrief()

# Only reconfigure after scoring. Keep all other settings and the parent ID.
func compare_part(key: String) -> void:
	if not final or not options.experimental or encounter: return
	if key in ["vector","legs"]:
		for id in ["cone_deg","ablation","adaptive","m48","thigh"]: options.features.erase(id)
	if key=="vector": options.features.erase("legs")
	if options.features.has(key): options.features.erase(key)
	else: options.features[key] = true
	options.previous_session = logbook.session
	leave(true)

func compare() -> void:
	if not final or world.sfs or encounter: return
	# Same scenario and initial power state. The new scene owns a fresh body.
	options.experimental = not options.experimental
	options.previous_session = logbook.session
	leave(true)

func leave(retry: bool) -> void:
	# Always replace the entire scene, including physics, alarms, input latches and timer.
	if not final:
		course.finish("ABORTED","RETRY")
		conclude()
	view.save_notes()
	for action in InputMap.get_actions():
		if action.begins_with("mk_"): Input.action_release(action)
	get_tree().paused = false
	if retry:
		get_tree().reload_current_scene()
	else:
		get_tree().remove_meta("trial")
		get_tree().change_scene_to_file("res://trials/desk.tscn")

func _exit_tree() -> void:
	if not final and is_instance_valid(world.ship):
		course.finish("ABORTED","WINDOW CLOSED")
		if encounter: encounter.close(self)
		logbook.finish(course,world.ship)
	elif final and is_instance_valid(view):
		view.save_notes()
