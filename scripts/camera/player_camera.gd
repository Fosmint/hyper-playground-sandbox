extends Node3D
## Орбитальная камера вокруг точки target.

const MIN_DIST := 2.5
const MAX_DIST := 28.0
const MIN_PITCH := 0.05
const MAX_PITCH := 1.45

var camera: Camera3D
var yaw := 0.7
var pitch := 0.5
var distance := 8.0
var target := Vector3(0.0, 1.0, 0.0)


func _ready() -> void:
	camera = Camera3D.new()
	camera.fov = 65.0
	camera.near = 0.1
	camera.far = 150.0
	add_child(camera)
	camera.current = true
	_update_camera()


func orbit(delta_px: Vector2) -> void:
	yaw -= delta_px.x * 0.006
	pitch = clampf(pitch + delta_px.y * 0.006, MIN_PITCH, MAX_PITCH)


func joystick(direction: Vector2, delta: float) -> void:
	yaw -= direction.x * 1.8 * delta
	pitch = clampf(pitch - direction.y * 1.2 * delta, MIN_PITCH, MAX_PITCH)


func zoom(amount: float) -> void:
	distance = clampf(distance + amount, MIN_DIST, MAX_DIST)


func _process(_delta: float) -> void:
	_update_camera()


func _update_camera() -> void:
	# Камера не должна уезжать за карту, даже если цель выброшена.
	if not target.is_finite():
		target = Vector3(0.0, 1.0, 0.0)
	target = Vector3(clampf(target.x, -45.0, 45.0), clampf(target.y, -2.0, 30.0), clampf(target.z, -45.0, 45.0))
	var offset := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * distance
	camera.global_position = target + offset
	camera.look_at(target, Vector3.UP)
