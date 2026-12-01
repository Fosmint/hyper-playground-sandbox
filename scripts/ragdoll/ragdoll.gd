extends Node3D
## Физический ragdoll из RigidBody3D-частей, соединённых суставами с ограничениями.
## Персонаж смотрит в -Z. Начало координат — на уровне ступней.
## standing: активные моменты удерживают части вертикально + опорная сила на таз.
## controlled: поверх standing добавляются ход, поворот, прыжок (силы, без анимаций).

signal damaged(amount: float, part: String)
signal died(had_gun: bool)

const Palette := preload("res://scripts/core/palette.gd")

const WORLD_LAYER := 1
const PART_LAYER := 2
const OBJECT_LAYER := 4
const STAND_HEIGHT := 0.93
const GRAVITY := 9.8

# Настройки ходьбы: можно подбирать на устройстве.
const WALK_SPEED := 2.2
const WALK_ACCEL := 6.0
const WALK_MAX_ACC := 7.0
const WALK_RAMP_TIME := 0.5      # плавный набор скорости, с
const WALK_TILT_FREE := 0.15     # наклон торса (рад), до которого ход идёт на полную
const WALK_TILT_LIMIT := 0.5     # при таком наклоне движущая сила падает до нуля
const FOOT_FRICTION := 0.9
const FOOT_FRICTION_WALK := 0.3  # скользкие ступни при ходьбе, чтобы тело не опрокидывалось вперёд
const SWING_TORQUE := 70.0
const ARM_SWING_TORQUE := 12.0
const MAX_LIN_SPEED := 18.0      # защита от выбросов за карту
const MAX_ANG_SPEED := 20.0
const STEP_FREQ := 1.8
const TURN_GAIN := 60.0
const TURN_DAMP := 10.0
const JUMP_SPEED := 4.2
const LIMP_TIME := 2.0
const LIMP_TILT := 0.35
const GRACE_TIME := 1.5

# Бой.
const MAX_HEALTH := 100.0
const HIT_STAGGER := 0.8          # сколько обмякает при сильном попадании, с
const HIT_STAGGER_MIN := 15.0     # минимальный урон для обмякания
const HIT_BODY_IMPULSE := 2.0     # доп. толчок тазу от попадания, Н*с
const ARM_AIM_GAIN := 20.0        # жёсткость руки с пистолетом
const GUN_MUZZLE := Vector3(0, -0.36, 0)  # дуло в системе нижней части правой руки

var standing := false
var controlled := false
var move_input := Vector3.ZERO
var shirt_color: Color = Palette.random_shirt()
var pants_color: Color = Palette.random_pants()
var skin_color: Color = Palette.random_skin()
var parts: Dictionary = {}
var total_mass := 0.0
var health := MAX_HEALTH
var dead := false
var armed := false
var first_person := false
var aim_dir := Vector3(0, 0, -1)   # куда целится персонаж (задаёт main)

var _shirt: StandardMaterial3D
var _pants: StandardMaterial3D
var _skin: StandardMaterial3D
var _shoe: StandardMaterial3D
var _rids: Array[RID] = []
var _phase := 0.0
var _limp := 0.0
var _grace := 0.0
var _jump_cd := 0.0
var _grounded := false
var _walk_ramp := 0.0
var _feet_slick := false
var _gun: Node3D
var _flash: MeshInstance3D


func build() -> void:
	_shirt = Palette.flat(shirt_color)
	_pants = Palette.flat(pants_color)
	_skin = Palette.flat(skin_color)
	_shoe = Palette.flat(Palette.SHOE)
	_add_parts()
	_add_face()
	_build_gun()
	_add_joints()
	_disable_self_collision()
	set_standing(false)


func _add_parts() -> void:
	_part("pelvis", "box", Vector3(0.30, 0.16, 0.18), Vector3(0, 0.90, 0), 8.0, 14.0, _pants)
	_part("torso", "box", Vector3(0.34, 0.42, 0.20), Vector3(0, 1.20, 0), 14.0, 14.0, _shirt)
	_part("head", "sphere", Vector3(0.12, 0, 0), Vector3(0, 1.58, 0), 4.0, 10.0, _skin)
	for side in [-1.0, 1.0]:
		var s := "l" if side < 0.0 else "r"
		_part("arm_up_" + s, "capsule", Vector3(0.045, 0.30, 0), Vector3(0.24 * side, 1.21, 0), 2.0, 6.0, _shirt)
		_part("arm_low_" + s, "capsule", Vector3(0.04, 0.28, 0), Vector3(0.24 * side, 0.92, 0), 1.5, 6.0, _skin)
		_part("thigh_" + s, "capsule", Vector3(0.065, 0.42, 0), Vector3(0.09 * side, 0.61, 0), 6.0, 12.0, _pants)
		_part("shin_" + s, "capsule", Vector3(0.055, 0.34, 0), Vector3(0.09 * side, 0.23, 0), 4.0, 10.0, _pants)
		_part("foot_" + s, "box", Vector3(0.10, 0.06, 0.24), Vector3(0.09 * side, 0.03, -0.04), 1.5, 8.0, _shoe)


func _part(pname: String, kind: String, size: Vector3, pos: Vector3, mass_kg: float, gain: float, mat: Material) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.name = pname
	body.position = pos
	body.mass = mass_kg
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
			m.radial_segments = 12
			m.rings = 6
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
			m.radial_segments = 8
			m.rings = 3
			mi.mesh = m
			longest = size.y
	mi.material_override = mat
	body.add_child(cs)
	body.add_child(mi)
	body.add_to_group("grabbable")
	body.set_meta("ragdoll", self)
	body.set_meta("gain", gain)
	body.set_meta("inertia", mass_kg * longest * longest / 12.0)
	add_child(body)
	parts[pname] = body
	total_mass += mass_kg
	_rids.append(body.get_rid())
	return body


func _add_face() -> void:
	var head: RigidBody3D = parts["head"]
	var eye_mat := Palette.flat(Palette.DARK)
	for sx in [-0.045, 0.045]:
		var eye := MeshInstance3D.new()
		var m := BoxMesh.new()
		m.size = Vector3(0.03, 0.045, 0.02)
		eye.mesh = m
		eye.material_override = eye_mat
		eye.position = Vector3(sx, 0.02, -0.11)
		eye.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		head.add_child(eye)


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
	if on and dead:
		return
	standing = on
	_limp = 0.0
	_grace = GRACE_TIME if on else 0.0
	for p in parts.values():
		p.can_sleep = not (on or controlled)
		p.sleeping = false


func toggle_standing() -> void:
	set_standing(not standing)


func set_controlled(on: bool) -> void:
	if on and dead:
		return
	controlled = on
	if on:
		set_standing(true)
	else:
		move_input = Vector3.ZERO
		_release_walk()
		set_armed(false)
		set_first_person(false)
		for p in parts.values():
			p.can_sleep = not standing


func get_center() -> Vector3:
	return parts["pelvis"].global_position


func jump() -> void:
	if not _grounded or _jump_cd > 0.0 or _limp > 0.0:
		return
	_jump_cd = 0.6
	for p in parts.values():
		p.apply_central_impulse(Vector3.UP * p.mass * JUMP_SPEED)


func _physics_process(delta: float) -> void:
	if parts.is_empty():
		return
	_clamp_velocities()
	if not (standing or controlled):
		return
	if _jump_cd > 0.0:
		_jump_cd -= delta
	if _limp > 0.0:
		_limp -= delta
		_release_walk()
		if _limp <= 0.0:
			_grace = GRACE_TIME
		return
	if _grace > 0.0:
		_grace -= delta
	else:
		var torso: RigidBody3D = parts["torso"]
		if torso.global_transform.basis.y.dot(Vector3.UP) < LIMP_TILT:
			_limp = LIMP_TIME
			_release_walk()
			return
	var pelvis: RigidBody3D = parts["pelvis"]
	_balance()
	_support(pelvis)
	if controlled:
		_walk(delta)
	else:
		_release_walk()


func _balance() -> void:
	# Моменты, возвращающие каждую часть в вертикальное положение (PD-регулятор).
	var right := aim_dir.cross(Vector3.UP)
	right = right.normalized() if right.length() > 0.1 else Vector3.RIGHT
	for n in parts:
		var body: RigidBody3D = parts[n]
		var w: float = body.get_meta("gain")
		var inertia: float = body.get_meta("inertia")
		var target := Vector3.UP
		var aiming_arm: bool = armed and (n == "arm_up_r" or n == "arm_low_r")
		if aiming_arm:
			# Ось руки (вверх -> плечо, вниз -> кисть) направляется так, чтобы кисть смотрела в цель.
			w = ARM_AIM_GAIN
			target = -aim_dir
			body.apply_central_force(Vector3.UP * body.mass * GRAVITY)
		var err := body.global_transform.basis.y.cross(target)
		var torque := (err * w * w - body.angular_velocity * 1.6 * w) * inertia
		if aiming_arm:
			# Крен: пистолет не должен лежать на боку.
			torque += body.global_transform.basis.x.cross(right) * w * w * 0.5 * inertia
		body.apply_torque(torque)


func _support(pelvis: RigidBody3D) -> void:
	# Опорная сила на таз, если под ним земля.
	_grounded = false
	var from := pelvis.global_position
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 1.6, WORLD_LAYER | OBJECT_LAYER)
	q.exclude = _rids
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return
	var dist: float = from.distance_to(hit["position"])
	_grounded = dist < STAND_HEIGHT + 0.25
	var weight := total_mass * GRAVITY
	var f := weight * 0.5 + (STAND_HEIGHT - dist) * weight * 6.0 - pelvis.linear_velocity.y * weight * 0.6
	pelvis.apply_central_force(Vector3.UP * clampf(f, 0.0, weight * 1.4))


func _walk(delta: float) -> void:
	var dir := Vector3(move_input.x, 0.0, move_input.z)
	if dir.length() > 1.0:
		dir = dir.normalized()
	if dir.length() < 0.08:
		if armed:
			_turn_toward(_aim_flat())
		_release_walk()
		return
	_set_feet_slick(true)
	_walk_ramp = minf(_walk_ramp + delta / WALK_RAMP_TIME, 1.0)
	var pelvis: RigidBody3D = parts["pelvis"]
	var torso: RigidBody3D = parts["torso"]
	# Коррекция по наклону торса: чем сильнее крен, тем слабее движущая сила.
	var tilt := acos(clampf(torso.global_transform.basis.y.dot(Vector3.UP), -1.0, 1.0))
	var tilt_k := clampf(1.0 - (tilt - WALK_TILT_FREE) / (WALK_TILT_LIMIT - WALK_TILT_FREE), 0.0, 1.0)
	if _grounded:
		var hv := Vector3(pelvis.linear_velocity.x, 0.0, pelvis.linear_velocity.z)
		var acc := (dir * WALK_SPEED * _walk_ramp - hv) * WALK_ACCEL
		var max_acc := WALK_MAX_ACC * tilt_k
		if acc.length() > max_acc:
			acc = acc.normalized() * max_acc
		# Сила на всё тело кроме ступней: ступни цепляются за землю и опрокидывали бы тело.
		for n in parts:
			if n.begins_with("foot_"):
				continue
			var b: RigidBody3D = parts[n]
			b.apply_central_force(acc * b.mass)
	_turn_toward(_aim_flat() if armed else dir)
	_swing_legs(delta, dir)


func _turn_toward(dir: Vector3) -> void:
	var pelvis: RigidBody3D = parts["pelvis"]
	var fwd := -pelvis.global_transform.basis.z
	fwd.y = 0.0
	if fwd.length() < 0.01:
		return
	var angle := clampf(fwd.normalized().signed_angle_to(dir.normalized(), Vector3.UP), -1.2, 1.2)
	for n in ["pelvis", "torso", "head"]:
		var b: RigidBody3D = parts[n]
		var inertia: float = b.get_meta("inertia")
		var tq := (angle * TURN_GAIN - b.angular_velocity.y * TURN_DAMP) * inertia * 3.0
		b.apply_torque(Vector3.UP * tq)


func _swing_legs(delta: float, dir: Vector3) -> void:
	_phase += delta * TAU * STEP_FREQ
	var axis := Vector3.DOWN.cross(dir)
	var wave := sin(_phase)
	for side in [-1.0, 1.0]:
		var s := "l" if side < 0.0 else "r"
		var thigh: RigidBody3D = parts["thigh_" + s]
		var t_inertia: float = thigh.get_meta("inertia")
		thigh.apply_torque(axis * (wave * side * t_inertia * SWING_TORQUE))
		var arm: RigidBody3D = parts["arm_up_" + s]
		var a_inertia: float = arm.get_meta("inertia")
		arm.apply_torque(axis * (-wave * side * a_inertia * ARM_SWING_TORQUE))


func _aim_flat() -> Vector3:
	var f := Vector3(aim_dir.x, 0.0, aim_dir.z)
	if f.length() < 0.05:
		return Vector3(0, 0, -1)
	return f.normalized()


func get_part_rids() -> Array[RID]:
	return _rids


# ---------- Оружие и бой ----------

func _gun_box(size: Vector3, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var m := BoxMesh.new()
	m.size = size
	mi.mesh = m
	mi.material_override = mat
	mi.position = pos
	_gun.add_child(mi)


func _build_gun() -> void:
	# Пистолет закреплён на нижней части правой руки: ствол вдоль -Y руки, рукоять вниз (+Z).
	var arm: RigidBody3D = parts["arm_low_r"]
	_gun = Node3D.new()
	_gun.visible = false
	arm.add_child(_gun)
	_gun_box(Vector3(0.035, 0.20, 0.045), Vector3(0, -0.24, 0), Palette.flat(Color(0.20, 0.20, 0.24)))
	_gun_box(Vector3(0.03, 0.045, 0.08), Vector3(0, -0.17, 0.055), Palette.flat(Color(0.42, 0.30, 0.22)))
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.albedo_color = Color(1.0, 0.85, 0.35)
	_flash = MeshInstance3D.new()
	var m := BoxMesh.new()
	m.size = Vector3(0.07, 0.10, 0.07)
	_flash.mesh = m
	_flash.material_override = fm
	_flash.position = Vector3(0, -0.40, 0)
	_flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flash.visible = false
	_gun.add_child(_flash)


func set_armed(on: bool) -> void:
	armed = on and not dead
	if _gun != null:
		_gun.visible = armed
	if not armed and _flash != null:
		_flash.visible = false


func set_first_person(on: bool) -> void:
	first_person = on
	if parts.has("head"):
		var head: RigidBody3D = parts["head"]
		head.visible = not on


func get_muzzle() -> Vector3:
	var arm: RigidBody3D = parts["arm_low_r"]
	return arm.global_transform * GUN_MUZZLE


func get_gun_position() -> Vector3:
	var arm: RigidBody3D = parts["arm_low_r"]
	return arm.global_transform * Vector3(0, -0.24, 0)


## Отдача: вспышка, подброс руки, лёгкий толчок корпуса назад.
func recoil() -> void:
	if _flash != null:
		_flash.visible = true
		get_tree().create_timer(0.04).timeout.connect(_hide_flash)
	var hand: RigidBody3D = parts["arm_low_r"]
	hand.apply_impulse(Vector3.UP * 0.35, hand.global_transform.basis * GUN_MUZZLE)
	var torso: RigidBody3D = parts["torso"]
	torso.apply_central_impulse(-aim_dir * 0.8)


func _hide_flash() -> void:
	if _flash != null and is_instance_valid(_flash):
		_flash.visible = false


func _damage_mult(pname: String) -> float:
	if pname == "head":
		return 3.0
	if pname == "torso" or pname == "pelvis":
		return 1.0
	if pname.begins_with("foot_"):
		return 0.4
	return 0.5


## Попадание пули. Возвращает true, если персонаж убит этим попаданием.
func take_hit(part_name: String, damage: float, dir: Vector3) -> bool:
	if dead:
		return false
	var amount := damage * _damage_mult(part_name)
	health = maxf(health - amount, 0.0)
	damaged.emit(amount, part_name)
	if health <= 0.0:
		_die()
		return true
	if amount >= HIT_STAGGER_MIN and (standing or controlled):
		_limp = HIT_STAGGER
		_release_walk()
	var pelvis: RigidBody3D = parts["pelvis"]
	pelvis.apply_central_impulse(dir * HIT_BODY_IMPULSE)
	return false


func _die() -> void:
	dead = true
	var had_gun := armed
	set_armed(false)
	controlled = false
	move_input = Vector3.ZERO
	set_first_person(false)
	set_standing(false)
	_release_walk()
	died.emit(had_gun)


func _release_walk() -> void:
	_walk_ramp = 0.0
	_set_feet_slick(false)


func _set_feet_slick(on: bool) -> void:
	if on == _feet_slick:
		return
	_feet_slick = on
	for s in ["l", "r"]:
		var foot: RigidBody3D = parts["foot_" + s]
		foot.physics_material_override.friction = FOOT_FRICTION_WALK if on else FOOT_FRICTION


func _clamp_velocities() -> void:
	# Ограничение скоростей: защита от физических выбросов.
	for p in parts.values():
		var b: RigidBody3D = p
		if not b.linear_velocity.is_finite() or not b.angular_velocity.is_finite():
			b.linear_velocity = Vector3.ZERO
			b.angular_velocity = Vector3.ZERO
			continue
		if b.linear_velocity.length_squared() > MAX_LIN_SPEED * MAX_LIN_SPEED:
			b.linear_velocity = b.linear_velocity.limit_length(MAX_LIN_SPEED)
		if b.angular_velocity.length_squared() > MAX_ANG_SPEED * MAX_ANG_SPEED:
			b.angular_velocity = b.angular_velocity.limit_length(MAX_ANG_SPEED)
