extends Node
## Создание и удаление персонажей, предметов и машин с жёсткими лимитами.

signal counts_changed
signal message(text: String)
signal ragdoll_removed(ragdoll)
signal ragdoll_damaged(ragdoll, amount: float)
signal ragdoll_died(ragdoll, had_gun: bool)

const MAX_RAGDOLLS := 6
const MAX_OBJECTS := 40
const MAX_VEHICLES := 3
const MAX_LINKS := 30
const KILL_Y := -20.0
const MAX_RADIUS := 40.0
const MAX_HEIGHT := 40.0
const RagdollScript := preload("res://scripts/ragdoll/ragdoll.gd")
const PhysicsObjectScript := preload("res://scripts/objects/physics_object.gd")
const VehicleScript := preload("res://scripts/objects/vehicle.gd")

var world_root: Node3D
var ragdolls: Array = []
var objects: Array = []
var links: Array = []


## opts (необязательно): shirt, pants, skin — цвета в формате HTML.
func spawn_ragdoll(pos: Vector3, opts: Dictionary = {}):
	if ragdolls.size() >= MAX_RAGDOLLS:
		message.emit("Лимит персонажей: %d" % MAX_RAGDOLLS)
		return null
	var r = RagdollScript.new()
	r.position = pos
	if opts.has("shirt"):
		r.shirt_color = Color.html(str(opts["shirt"]))
	if opts.has("pants"):
		r.pants_color = Color.html(str(opts["pants"]))
	if opts.has("skin"):
		r.skin_color = Color.html(str(opts["skin"]))
	world_root.add_child(r)
	r.build()
	r.damaged.connect(func(amount: float, _part: String): ragdoll_damaged.emit(r, amount))
	r.died.connect(func(had_gun: bool): ragdoll_died.emit(r, had_gun))
	ragdolls.append(r)
	counts_changed.emit()
	return r


func spawn_object(kind: String, pos: Vector3):
	if objects.size() >= MAX_OBJECTS:
		message.emit("Лимит предметов: %d" % MAX_OBJECTS)
		return null
	var o = PhysicsObjectScript.new()
	o.kind = kind
	o.position = pos
	o.rotation = Vector3(randf() * 0.5, randf() * TAU, randf() * 0.5)
	world_root.add_child(o)
	objects.append(o)
	counts_changed.emit()
	return o


## opts (необязательно): color — цвет корпуса в формате HTML.
func spawn_vehicle(pos: Vector3, opts: Dictionary = {}):
	if objects.size() >= MAX_OBJECTS:
		message.emit("Лимит предметов: %d" % MAX_OBJECTS)
		return null
	var n := 0
	for o in objects:
		if o.is_in_group("vehicle"):
			n += 1
	if n >= MAX_VEHICLES:
		message.emit("Лимит машин: %d" % MAX_VEHICLES)
		return null
	var v = VehicleScript.new()
	v.position = pos
	if opts.has("color"):
		v.body_color = Color.html(str(opts["color"]))
	world_root.add_child(v)
	v.build()
	objects.append(v)
	counts_changed.emit()
	return v


func remove_ragdoll(r) -> void:
	if r == null or not is_instance_valid(r):
		return
	ragdolls.erase(r)
	ragdoll_removed.emit(r)
	r.queue_free()
	counts_changed.emit()


## Принимает предмет, машину или любое тело машины.
func remove_object(o) -> void:
	if o == null or not is_instance_valid(o):
		return
	var v = o.get_meta("vehicle", null)
	if v != null and is_instance_valid(v):
		o = v
	objects.erase(o)
	o.queue_free()
	counts_changed.emit()


func spawn_link(a: RigidBody3D, b: RigidBody3D, point: Vector3) -> bool:
	if links.size() >= MAX_LINKS:
		message.emit("Лимит соединений: %d" % MAX_LINKS)
		return false
	var j := PinJoint3D.new()
	j.position = point
	world_root.add_child(j)
	j.node_a = j.get_path_to(a)
	j.node_b = j.get_path_to(b)
	links.append(j)
	a.tree_exited.connect(_drop_link.bind(j))
	b.tree_exited.connect(_drop_link.bind(j))
	return true


func _drop_link(j) -> void:
	links.erase(j)
	if is_instance_valid(j):
		j.queue_free()


func clear_all() -> void:
	for r in ragdolls.duplicate():
		remove_ragdoll(r)
	for o in objects.duplicate():
		remove_object(o)


func _pos(o) -> Vector3:
	if o.has_method("get_center"):
		return o.get_center()
	return o.global_position


func _out_of_bounds(p: Vector3) -> bool:
	return not p.is_finite() or Vector2(p.x, p.z).length() > MAX_RADIUS or p.y > MAX_HEIGHT or p.y < KILL_Y


func _physics_process(_delta: float) -> void:
	for r in ragdolls.duplicate():
		if _out_of_bounds(r.get_center()):
			message.emit("Персонаж улетел за карту и удалён")
			remove_ragdoll(r)
	for o in objects.duplicate():
		if not is_instance_valid(o) or not _out_of_bounds(_pos(o)):
			continue
		if o is RigidBody3D:
			# Одиночный предмет возвращается на карту.
			o.linear_velocity = Vector3.ZERO
			o.angular_velocity = Vector3.ZERO
			o.global_position = Vector3(randf_range(-2.0, 2.0), 3.0, randf_range(-2.0, 2.0))
		else:
			message.emit("Машина улетела за карту и удалена")
			remove_object(o)
