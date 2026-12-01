extends Node
## Выбор, перетаскивание и удаление физических тел касанием.

signal selection_changed(ragdoll)

const RESULT_NONE := 0
const RESULT_GRAB := 1
const RESULT_CONSUMED := 2
const PICK_MASK := 2 | 4
const FOLLOW_SPEED := 12.0
const MAX_SPEED := 14.0

var camera: Camera3D
var spawn_system = null
var delete_mode := false
var selected = null

var _grabbed: RigidBody3D = null
var _grab_dist := 0.0
var _grab_local := Vector3.ZERO
var _pointer := Vector2.ZERO
var _hit_pos := Vector3.ZERO


func select(r) -> void:
	selected = r
	selection_changed.emit(r)


func on_ragdoll_removed(r) -> void:
	if selected == r:
		select(null)


func _pick(pos: Vector2) -> RigidBody3D:
	var origin := camera.project_ray_origin(pos)
	var dir := camera.project_ray_normal(pos)
	var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * 100.0, PICK_MASK)
	var hit := camera.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return null
	var c = hit["collider"]
	if c is RigidBody3D and c.is_in_group("grabbable"):
		_hit_pos = hit["position"]
		return c
	return null


func try_begin(pos: Vector2) -> int:
	if _grabbed != null and is_instance_valid(_grabbed):
		return RESULT_NONE
	var body := _pick(pos)
	if body == null:
		return RESULT_NONE
	var rd = body.get_meta("ragdoll", null)
	if delete_mode:
		if rd != null:
			spawn_system.remove_ragdoll(rd)
		else:
			spawn_system.remove_object(body)
		return RESULT_CONSUMED
	if rd != null:
		select(rd)
		for p in rd.parts.values():
			p.sleeping = false
	body.sleeping = false
	_grabbed = body
	_grab_dist = camera.project_ray_origin(pos).distance_to(_hit_pos)
	_grab_local = body.to_local(_hit_pos)
	_pointer = pos
	return RESULT_GRAB


func set_pointer(pos: Vector2) -> void:
	_pointer = pos


func release() -> void:
	_grabbed = null


func _physics_process(_delta: float) -> void:
	if _grabbed == null:
		return
	if not is_instance_valid(_grabbed):
		_grabbed = null
		return
	var anchor := _grabbed.to_global(_grab_local)
	var goal := camera.project_ray_origin(_pointer) + camera.project_ray_normal(_pointer) * _grab_dist
	var desired := (goal - anchor) * FOLLOW_SPEED
	if desired.length() > MAX_SPEED:
		desired = desired.normalized() * MAX_SPEED
	# Подгоняем скорость к желаемой (доля < 1 за шаг — устойчиво).
	_grabbed.apply_central_impulse((desired - _grabbed.linear_velocity) * _grabbed.mass * 0.5)
