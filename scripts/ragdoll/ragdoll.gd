extends Node3D
## Физический ragdoll из RigidBody3D-частей, соединённых суставами с ограничениями.
## Персонаж смотрит в -Z. Начало координат — на уровне ступней.
## Режим standing: активные моменты удерживают части вертикально + опорная сила на таз.

const WORLD_LAYER := 1
const PART_LAYER := 2
const OBJECT_LAYER := 4
const STAND_HEIGHT := 0.93
const GRAVITY := 9.8

var standing := false
var parts: Dictionary = {}
var total_mass := 0.0

var _material: StandardMaterial3D
var _skin: StandardMaterial3D
var _rids: Array[RID] = []


func build() -> void:
	_material = StandardMaterial3D.new()
	_material.albedo_color = Color.from_hsv(randf(), 0.30, 0.82)
	_material.roughness = 0.9
	_skin = StandardMaterial3D.new()
	_skin.albedo_color = Color(0.93, 0.85, 0.78)
	_skin.roughness = 0.9
	_add_parts()
	_add_joints()
	_disable_self_collision()
	set_standing(false)


func _add_parts() -> void:
	_part("pelvis", "box", Vector3(0.30, 0.16, 0.18), Vector3(0, 0.90, 0), 8.0, 14.0)
	_part("torso", "box", Vector3(0.34, 0.42, 0.20), Vector3(0, 1.20, 0), 14.0, 14.0)
	_part("head", "sphere", Vector3(0.12, 0, 0), Vector3(0, 1.58, 0), 4.0, 10.0, _skin)
	for side in [-1.0, 1.0]:
		var s := "l" if side < 0.0 else "r"
		_part("arm_up_" + s, "capsule", Vector3(0.045, 0.30, 0), Vector3(0.24 * side, 1.21, 0), 2.0, 6.0)
		_part("arm_low_" + s, "capsule", Vector3(0.04, 0.28, 0), Vector3(0.24 * side, 0.92, 0), 1.5, 6.0, _skin)
		_part("thigh_" + s, "capsule", Vector3(0.065, 0.42, 0), Vector3(0.09 * side, 0.61, 0), 6.0, 12.0)
		_part("shin_" + s, "capsule", Vector3(0.055, 0.34, 0), Vector3(0.09 * side, 0.23, 0), 4.0, 10.0)
		_part("foot_" + s, "box", Vector3(0.10, 0.06, 0.24), Vector3(0.09 * side, 0.03, -0.04), 1.5, 8.0)


func _part(pname: String, kind: String, size: Vector3, pos: Vector3, mass: float, gain: float, mat: Material = null) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.name = pname
	body.position = pos
	body.mass = mass
	body.linear_damp = 0.1
	body.angular_damp = 2.0
	body.collision_layer = PART_LAYER
	body.collision_mask = WORLD_LAYER | PART_LAYER | OBJECT_LAYER
	var pm := PhysicsMaterial.new()
	pm.friction = 0.9
	pm.bounce = 0.0
	body.physics_material_override = pm

	var cs := CollisionShape3D.new()
	var mi := MeshInstance3D.new()
	var longest := 0.1
	match kind:
		"box":
			var sh := BoxShape3D.new()
			sh.size = size
			cs.shape = sh
			var m := BoxMesh.new()
			m.size = size
			mi.mesh = m
			longest = maxf(size.x, maxf(size.y, size.z))
		"sphere":
			var sh := SphereShape3D.new()
			sh.radius = size.x
			cs.shape = sh
			var m := SphereMesh.new()
			m.radius = size.x
			m.height = size.x * 2.0
			m.radial_segments = 16
			m.rings = 8
			mi.mesh = m
			longest = size.x * 2.0
		"capsule":
			var sh := CapsuleShape3D.new()
			sh.radius = size.x
			sh.height = size.y
			cs.shape = sh
			var m := CapsuleMesh.new()
			m.radius = size.x
			m.height = size.y
			m.radial_segments = 12
			m.rings = 4
			mi.mesh = m
			longest = size.y
	if mat != null:
		mi.material_override = mat
	else:
		mi.material_override = _material
	body.add_child(cs)
	body.add_child(mi)
	body.add_to_group("grabbable")
	body.set_meta("ragdoll", self)
	body.set_meta("gain", gain)
	body.set_meta("inertia", mass * longest * longest / 12.0)
	add_child(body)
	parts[pname] = body
	total_mass += mass
	_rids.append(body.get_rid())
	return body


func _add_joints() -> void:
	var up := Basis(Vector3.BACK, PI * 0.5)     # ось скручивания X -> вверх
	var down := Basis(Vector3.BACK, -PI * 0.5)  # ось скручивания X -> вниз
	var hinge := Basis(Vector3.UP, PI * 0.5)    # ось шарнира Z -> мировая X
	_cone("pelvis", "torso", Vector3(0, 0.99, 0), up, 25.0, 20.0)
	_cone("torso", "head", Vector3(0, 1.46, 0), up, 35.0, 40.0)
	for side in [-1.0, 1.0]:
		var s := "l" if side < 0.0 else "r"
		_cone("torso", "arm_up_" + s, Vector3(0.24 * side, 1.36, 0), down, 100.0, 40.0)
		_hinge("arm_up_" + s, "arm_low_" + s, Vector3(0.24 * side, 1.06, 0), hinge, -5.0, 140.0)
		_cone("pelvis", "thigh_" + s, Vector3(0.09 * side, 0.82, 0), down, 70.0, 25.0)
		_hinge("thigh_" + s, "shin_" + s, Vector3(0.09 * side, 0.40, 0), hinge, -140.0, 5.0)
		_cone("shin_" + s, "foot_" + s, Vector3(0.09 * side, 0.06, 0), down, 30.0, 10.0)


func _cone(a: String, b: String, anchor: Vector3, axes: Basis, swing_deg: float, twist_deg: float) -> void:
	var j := ConeTwistJoint3D.new()
	j.transform = Transform3D(axes, anchor)
	add_child(j)
	j.node_a = j.get_path_to(parts[a])
	j.node_b = j.get_path_to(parts[b])
	j.set_param(ConeTwistJoint3D.PARAM_SWING_SPAN, deg_to_rad(swing_deg))
	j.set_param(ConeTwistJoint3D.PARAM_TWIST_SPAN, deg_to_rad(twist_deg))


func _hinge(a: String, b: String, anchor: Vector3, axes: Basis, lower_deg: float, upper_deg: float) -> void:
	var j := HingeJoint3D.new()
	j.transform = Transform3D(axes, anchor)
	add_child(j)
	j.node_a = j.get_path_to(parts[a])
	j.node_b = j.get_path_to(parts[b])
	j.set_flag(HingeJoint3D.FLAG_USE_LIMIT, true)
	j.set_param(HingeJoint3D.PARAM_LIMIT_LOWER, deg_to_rad(lower_deg))
	j.set_param(HingeJoint3D.PARAM_LIMIT_UPPER, deg_to_rad(upper_deg))


func _disable_self_collision() -> void:
	# Части одного персонажа не сталкиваются друг с другом — это убирает дрожание.
	var list := parts.values()
	for i in list.size():
		for k in range(i + 1, list.size()):
			list[i].add_collision_exception_with(list[k])


func set_standing(on: bool) -> void:
	standing = on
	for p in parts.values():
		p.can_sleep = not on
		p.sleeping = false


func toggle_standing() -> void:
	set_standing(not standing)


func get_center() -> Vector3:
	return parts["pelvis"].global_position


func _physics_process(_delta: float) -> void:
	if not standing or parts.is_empty():
		return
	# Моменты, возвращающие каждую часть в вертикальное положение (PD-регулятор).
	for p in parts.values():
		var body: RigidBody3D = p
		var w: float = body.get_meta("gain")
		var inertia: float = body.get_meta("inertia")
		var err := body.global_transform.basis.y.cross(Vector3.UP)
		var torque := (err * w * w - body.angular_velocity * 1.6 * w) * inertia
		body.apply_torque(torque)
	# Опорная сила на таз, если под ним земля.
	var pelvis: RigidBody3D = parts["pelvis"]
	var from := pelvis.global_position
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 1.6, WORLD_LAYER | OBJECT_LAYER)
	q.exclude = _rids
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		var dist: float = from.distance_to(hit["position"])
		var weight := total_mass * GRAVITY
		var f := weight * 0.5 + (STAND_HEIGHT - dist) * weight * 6.0 - pelvis.linear_velocity.y * weight * 0.6
		pelvis.apply_central_force(Vector3.UP * clampf(f, 0.0, weight * 1.4))
