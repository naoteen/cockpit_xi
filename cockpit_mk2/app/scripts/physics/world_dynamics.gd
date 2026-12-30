extends RefCounted

# Boundary to Godot's rigid body solver. The world integrates velocity, spin
# and contact impulses. It has no dependency on aircraft or pilot controls.
# Force in N, torque in N m, distances in m. The solver applies gravity once.
static func configure(body: RigidBody3D,gravity: float,contacts: int) -> void:
	body.gravity_scale=gravity/ProjectSettings.get_setting("physics/3d/default_gravity")
	# Aerodynamic drag is explicitly modelled by each aircraft.
	body.linear_damp_mode=RigidBody3D.DAMP_MODE_REPLACE
	body.angular_damp_mode=RigidBody3D.DAMP_MODE_REPLACE
	body.can_sleep=false
	body.max_contacts_reported=contacts

# The propulsion and aerodynamic result is already summed about the COM.
# Transform the two vectors once, without translating either by the origin.
static func apply(body: RigidBody3D,port: Dictionary) -> void:
	body.apply_central_force(body.global_basis*port.force)
	body.apply_torque(body.global_basis*port.torque)

# A contact load is in world coordinates. Godot expects the offset from
# the body origin, not the COM. Applying each foot separately preserves roll.
static func at_point(body: RigidBody3D,force: Vector3,point: Vector3) -> void:
	body.apply_force(force,point-body.global_position)
