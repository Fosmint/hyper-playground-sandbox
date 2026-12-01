extends Node
## Инструменты взаимодействия: хват, удаление, заморозка, взрыв, выстрел, соединение.

signal selection_changed(ragdoll)
signal message(text: String)

const RESULT_NONE := 0
const RESULT_GRAB := 1
const RESULT_CONSUMED := 2
const PICK_MASK := 2 | 4
const WORLD_PICK_MASK := 1 | 2 | 4
const FOLLOW_SPEED := 12.0
const MAX_SPEED := 14.0
const EXPLOSION_RADIUS := 6.0
const EXPLOSION_SPEED := 14.0
const SHOT_SPEED := 26.0

var camera: Camera3D
var spawn_system = null
var current_tool := "grab"
var selected = null

var _grabbed: RigidBody3D = null
var _grab_dist := 0.0
var _grab_local := Vector3.ZERO
var _pointer := Vector2.ZERO
var _hit_pos := Vector3.ZERO
var _link_first: RigidBody3D = null


func set_tool(t: String) -> void:
	current_tool = t
	_link_first = null


func select(r) -> void:
	selected = r
	selection_changed.emit(r)


func on_ragdoll_removed(r) -> void:
	if selected == r:
		select(null)


func _raycast(pos: Vector2, mask: int) -> Dictionary:
	var origin := camera.project_ray_origin(pos)
	var dir := camera.project_ray_normal(pos)
	var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * 100.0, mask)
	return camera.get_world_3d().direct_space_state.intersect_ray(q)


func _pick(pos: Vector2) -> RigidBody3D:
	var hit := _raycast(pos, PICK_MASK)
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
	if current_tool == "shoot":
		_shoot(pos)
		return RESULT_CONSUMED
	if current_tool == "explode":
		return _explode(pos)
	var body := _pick(pos)
	if body == null:
		if current_tool == "link" and _link_first != null:
			_link_first = null
			message.emit("Соединение отменено")
		return RESULT_NONE
	if current_tool == "delete":
		var rd = body.get_meta("ragdoll", null)
		if rd != null:
			spawn_system.remove_ragdoll(rd)
		else:
			spawn_system.remove_object(body)
		return RESULT_CONSUMED
	if current_tool == "freeze":
		_toggle_freeze(body)
		return RESULT_CONSUMED
	if current_tool == "motor":
		var vh = body.get_meta("vehicle", null)
		if vh != null:
			message.emit(vh.cycle_motor())
		else:
			message.emit("Нажмите на машину")
		return RESULT_CONSUMED
	if current_tool == "link":
		_link(body)
		return RESULT_CONSUMED
	return _begin_grab(body, pos)


func _begin_grab(body: RigidBody3D, pos: Vector2) -> int:
	var rd = body.get_meta("ragdoll", null)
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


func _toggle_freeze(body: RigidBody3D) -> void:
	var rd = body.get_meta("ragdoll", null)
	var vh = body.get_meta("vehicle", null)
	var group: Array = []
	if rd != null:
		group = rd.parts.values()
	elif vh != null:
		group = vh.parts.values()
	else:
		group = [body]
	var first: RigidBody3D = group[0]
	var on: bool = not first.freeze
	for b in group:
		b.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
		b.freeze = on
	message.emit("Заморожено" if on else "Разморожено")


func _link(body: RigidBody3D) -> void:
	if _link_first == null or not is_instance_valid(_link_first):
		_link_first = body
		message.emit("Выберите второе тело")
		return
	if body == _link_first:
		return
	if spawn_system.spawn_link(_link_first, body, _hit_pos):
		message.emit("Соединено")
	_link_first = null


func _explode(pos: Vector2) -> int:
	var hit := _raycast(pos, WORLD_PICK_MASK)
	if hit.is_empty():
		return RESULT_NONE
	var point: Vector3 = hit["position"]
	for n in get_tree().get_nodes_in_group("grabbable"):
		var b := n as RigidBody3D
		if b == null or b.freeze:
			continue
		var d := b.global_position - point
		var dist := d.length()
		if dist >= EXPLOSION_RADIUS:
			continue
		var dir := Vector3.UP
		if dist > 0.01:
			dir = (d.normalized() + Vector3.UP * 0.4).normalized()
		var k := 1.0 - dist / EXPLOSION_RADIUS
		b.sleeping = false
		b.apply_central_impulse(dir * EXPLOSION_SPEED * k * b.mass)
	_flash(point)
	return RESULT_CONSUMED


func _flash(point: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var m := SphereMesh.new()
	m.radius = 0.5
	m.height = 1.0
	m.radial_segments = 16
	m.rings = 8
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.0, 0.65, 0.25, 0.6)
	mi.mesh = m
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = point
	spawn_system.world_root.add_child(mi)
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3.ONE * EXPLOSION_RADIUS * 1.4, 0.35)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.35)
	tw.chain().tween_callback(mi.queue_free)


func _shoot(pos: Vector2) -> void:
	var origin := camera.project_ray_origin(pos)
	var dir := camera.project_ray_normal(pos)
	var o = spawn_system.spawn_object("cannon", origin + dir * 1.0)
	if o == null:
		return
	o.linear_velocity = dir * SHOT_SPEED
	get_tree().create_timer(12.0).timeout.connect(func(): spawn_system.remove_object(o))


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
	_grabbed.apply_central_impulse((desired - _grabbed.linear_velocity) * _grabbed.mass * 0.5)
