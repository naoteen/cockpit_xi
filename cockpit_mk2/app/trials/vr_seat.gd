extends XROrigin3D

# VR0 only. Keep the flight camera and head transform independent.
# Menu and debrief are desktop screens. No renderer or physics changes.
func attach(world) -> void:
	world.ship.add_child(self)
	position = world.eye_point
	var head := XRCamera3D.new()
	add_child(head)
	head.near = 0.05
	head.far = world.camera.far
	head.cull_mask = world.camera.cull_mask
	head.make_current()
	get_viewport().use_xr = true
	Engine.max_fps = 0
	recenter.call_deferred()

func recenter() -> void:
	XRServer.center_on_hmd(XRServer.RESET_BUT_KEEP_TILT,false)

func desktop() -> void:
	get_viewport().use_xr = false
	Engine.max_fps = 30

func _exit_tree() -> void:
	desktop()
