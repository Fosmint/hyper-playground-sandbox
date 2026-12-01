extends Node
## Создание и удаление персонажей и предметов с жёсткими лимитами.

signal counts_changed
signal message(text: String)
signal ragdoll_removed(ragdoll)

const MAX_RAGDOLLS := 6
const MAX_OBJECTS := 40
const KILL_Y := -20.0
const RagdollScript := preload("res://scripts/ragdoll/ragdoll.gd")
const PhysicsObjectScript := preload("res://scripts/objects/physics_object.gd")

var world_root: Node3D
var ragdolls: Array = []
var objects: Array = []


func spawn_ragdoll(pos: Vector3):
	if ragdolls.size() >= MAX_RAGDOLLS:
		message.emit("Лимит персонажей: %d" % MAX_RAGDOLLS)
		return null
	var r = RagdollScript.new()
	r.position = pos
	world_root.add_child(r)
	r.build()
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


func remove_ragdoll(r) -> void:
	if r == null or not is_instance_valid(r):
		return
	ragdolls.erase(r)
	ragdoll_removed.emit(r)
	r.queue_free()
	counts_changed.emit()


func remove_object(o) -> void:
	if o == null or not is_instance_valid(o):
		return
	objects.erase(o)
	o.queue_free()
	counts_changed.emit()


func clear_all() -> void:
	for r in ragdolls.duplicate():
		remove_ragdoll(r)
	for o in objects.duplicate():
		remove_object(o)


func _physics_process(_delta: float) -> void:
	for r in ragdolls.duplicate():
		if r.get_center().y < KILL_Y:
			remove_ragdoll(r)
	for o in objects.duplicate():
		if o.global_position.y < KILL_Y:
			remove_object(o)
