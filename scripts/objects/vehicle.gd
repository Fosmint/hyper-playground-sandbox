extends Node3D
## Простая машина: корпус и 4 колеса на шарнирах с мотором. Едет по -Z.

const Palette := preload("res://scripts/core/palette.gd")
const OBJECT_LAYER := 4
const WORLD_LAYER := 1
const PART_LAYER := 2
const DRIVE_SPEED := 14.0
const MOTOR_IMPULSE := 2.0

var parts: Dictionary = {}
var chassis: RigidBody3D
var motor_state := 0
var body_color: Color = Palette.random_shirt()

var _motors: Array = []


func build() -> void:
	add_to_group("vehicle")
	chassis = _make_body("chassis", Vector3.ZERO, 40.0, 0.4)
	_add_box(chassis, Vector3(0.9, 0.3, 1.8), Vector3.ZERO, body_color)
	_add_box(chassis, Vector3(0.8, 0.28, 0.8), Vector3(0.0, 0.27, 0.25), Palette.CABIN)
	_add_box(chassis, Vector3(0.7, 0.1, 0.04), Vector3(0.0, 0.02, -0.9), Palette.LIGHT, false)
	chassis.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	chassis.center_of_mass = Vector3(0.0, -0.12, 0.0)
	var idx := 0
	for x in [-0.55, 0.55]:
		for z in [-0.65, 0.65]:
			_add_wheel("wheel_%d" % idx, Vector3(x, -0.05, z))
			idx += 1


func get_center() -> Vector3:
	return chassis.global_position


func _make_body(pname: String, pos: Vector3, mass_kg: float, ang_damp: float) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.name = pname
	body.position = pos
	body.mass = mass_kg
	body.linear_damp = 0.05
	body.angular_damp = ang_damp
	body.collision_layer = OBJECT_LAYER
	body.collision_mask = WORLD_LAYER | PART_LAYER | OBJECT_LAYER
	var pm := PhysicsMaterial.new()
	pm.friction = 0.8
	body.physics_material_override = pm
	body.add_to_group("grabbable")
	body.set_meta("vehicle", self)
	add_child(body)
	parts[pname] = body
	return body


func _add_box(body: RigidBody3D, size: Vector3, pos: Vector3, color: Color, collide: bool = true) -> void:
	if collide:
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = size
		cs.shape = sh
		cs.position = pos
		body.add_child(cs)
	var mi := MeshInstance3D.new()
	var m := BoxMesh.new()
	m.size = size
	mi.mesh = m
	mi.position = pos
	mi.material_override = Palette.flat(color)
	body.add_child(mi)


func _add_wheel(pname: String, pos: Vector3) -> void:
	var w := _make_body(pname, pos, 4.0, 0.5)
	w.physics_material_override.friction = 1.3
	w.continuous_cd = true
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = 0.3
	sh.height = 0.2
	cs.shape = sh
	cs.rotation.z = PI * 0.5
	w.add_child(cs)
	var mi := MeshInstance3D.new()
	var m := CylinderMesh.new()
	m.top_radius = 0.3
	m.bottom_radius = 0.3
	m.height = 0.2
	m.radial_segments = 14
	m.rings = 1
	mi.mesh = m
	mi.rotation.z = PI * 0.5
	mi.material_override = Palette.flat(Palette.TIRE)
	w.add_child(mi)
	chassis.add_collision_exception_with(w)
	var j := HingeJoint3D.new()
	j.transform = Transform3D(Basis(Vector3.UP, PI * 0.5), pos)
	add_child(j)
	j.node_a = j.get_path_to(chassis)
	j.node_b = j.get_path_to(w)
	j.set_param(HingeJoint3D.PARAM_MOTOR_MAX_IMPULSE, MOTOR_IMPULSE)
	_motors.append(j)


## Переключает мотор: выкл -> вперёд -> назад -> выкл. Возвращает подпись.
func cycle_motor() -> String:
	motor_state = (motor_state + 1) % 3
	var v := 0.0
	var label := "Мотор: выкл"
	if motor_state == 1:
		v = -DRIVE_SPEED
		label = "Мотор: вперёд"
	elif motor_state == 2:
		v = DRIVE_SPEED
		label = "Мотор: назад"
	for j in _motors:
		j.set_flag(HingeJoint3D.FLAG_ENABLE_MOTOR, motor_state != 0)
		j.set_param(HingeJoint3D.PARAM_MOTOR_TARGET_VELOCITY, v)
	for p in parts.values():
		p.sleeping = false
	return label
