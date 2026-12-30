extends Node3D

signal switch_pressed(index: int)

const Pages = preload("res://scripts/ui/mfd_pages.gd")
@export_enum("POWER", "MAIN", "STATUS") var station := 0
@export var dimensions := Vector2(0.52, 0.52)
@export var pixels := Vector2i(512, 512)
var target := SubViewport.new()
var page := Pages.new()
var screen: MeshInstance3D
var material := StandardMaterial3D.new()
var rendering := true
const SURFACE := 0.022

func _ready() -> void:
	target.size = pixels
	target.disable_3d = true
	target.gui_disable_input = false
	target.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(target)
	page.station = station
	target.add_child(page)
	page.changed.connect(refresh)
	page.switch_pressed.connect(func(index): switch_pressed.emit(index))
	
	material.disable_fog = true
	material.albedo_texture = target.get_texture()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	var quad := QuadMesh.new()
	quad.size = dimensions
	quad.material = material
	screen = MeshInstance3D.new()
	screen.position.z = SURFACE
	screen.mesh = quad
	add_child(screen)
	refresh()

func refresh() -> void:
	if rendering:
		target.render_target_update_mode = SubViewport.UPDATE_ONCE

func set_rendering(value: bool) -> void:
	if rendering == value:
		return
	rendering = value
	if value:
		refresh()
	else:
		target.render_target_update_mode = SubViewport.UPDATE_DISABLED

func hit(origin: Vector3, direction: Vector3) -> Dictionary:
	var local_origin := to_local(origin)
	var local_direction := global_basis.inverse() * direction
	if local_origin.z <= SURFACE or local_direction.z >= -0.0001:
		return {}
	var distance := (SURFACE-local_origin.z)/local_direction.z
	var position_on_screen := local_origin + local_direction * distance
	var uv := Vector2(position_on_screen.x/dimensions.x+0.5, 0.5-position_on_screen.y/dimensions.y)
	if not Rect2(0,0,1,1).has_point(uv):
		return {}
	return {"distance":distance, "pixel":uv * Vector2(pixels)}

func world_pixel(pixel: Vector2) -> Vector3:
	var uv := pixel / Vector2(pixels)
	return to_global(Vector3((uv.x-0.5)*dimensions.x, (0.5-uv.y)*dimensions.y, SURFACE))

func forward_event(event: InputEvent, pixel: Vector2) -> void:
	var forwarded := event.duplicate() as InputEventMouse
	forwarded.position = pixel
	forwarded.global_position = pixel
	target.push_input(forwarded,true)

func set_obs(obs: Dictionary, clock: float, pad: float) -> void:
	page.set_obs(obs,clock,pad)
