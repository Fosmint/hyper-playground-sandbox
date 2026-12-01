extends Node3D
## Орбитальная камера вокруг точки target. В режиме первого лица стоит в точке fp_origin.

const MIN_DIST := 2.5
const MAX_DIST := 28.0
const MIN_PITCH := 0.05
const MAX_PITCH := 1.45
const FP_PITCH := 1.25

var camera: Camera3D
var yaw := 0.7
var pitch := 0.5
var distance := 8.0
var target := Vector3(0.0, 1.0, 0.0)
var first_person := false
var fp_origin := Vector3(0.0, 1.5, 0.0)
var min_pitch := MIN_PITCH
var max_pitch := MAX_PITCH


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
	pitch = clampf(pitch + delta_px.y * 0.006, min_pitch, max_pitch)


func joystick(direction: Vector2, delta: float) -> void:
	yaw -= direction.x * 1.8 * delta
	pitch = clampf(pitch - direction.y * 1.2 * delta, min_pitch, max_pitch)


func zoom(amount: float) -> void:
	if first_person:
		return
	distance = clampf(distance + amount, MIN_DIST, MAX_DIST)


func set_first_person(on: bool) -> void:
	first_person = on
	min_pitch = -FP_PITCH if on else MIN_PITCH
	max_pitch = FP_PITCH if on else MAX_PITCH
	pitch = clampf(pitch, min_pitch, max_pitch)


## Подброс камеры от отдачи (взгляд уходит вверх).
func kick(amount: float) -> void:
	var k := amount if first_person else amount * 0.4
	pitch = clampf(pitch - k, min_pitch, max_pitch)


func _process(_delta: float) -> void:
	_update_camera()


func _update_camera() -> void:
	var unit := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))
	if first_person:
		camera.global_position = fp_origin
		camera.look_at(fp_origin - unit, Vector3.UP)
		return
	# Камера не должна уезжать за карту, даже если цель выброшена.
	if not target.is_finite():
		target = Vector3(0.0, 1.0, 0.0)
	target = Vector3(clampf(target.x, -45.0, 45.0), clampf(target.y, -2.0, 30.0), clampf(target.z, -45.0, 45.0))
	camera.global_position = target + unit * distance
	camera.look_at(target, Vector3.UP)
