extends Node
## Пистолет: баллистические пули (скорость, падение, попадания с импульсом),
## отдача, магазин и перезарядка. Пуля летит из дула к точке под прицелом.

signal ammo_changed(ammo: int, mag: int, reloading: bool)
signal hit_confirmed(killed: bool)

const MAG_SIZE := 12
const FIRE_INTERVAL := 0.16
const RELOAD_TIME := 1.3
const BULLET_SPEED := 90.0
const BULLET_GRAVITY := 3.0   # облегчённое падение пули, м/с^2
const BULLET_LIFE := 2.0
const MAX_BULLETS := 24
const SPREAD := 0.012         # разброс, рад
const DAMAGE := 25.0
const HIT_IMPULSE := 7.0      # импульс пули, Н*с
const RAY_MASK := 1 | 2 | 4
const AIM_RANGE := 120.0
const MAX_HOLES := 24
const KICK := 0.03            # подброс камеры при выстреле, рад

var camera: Camera3D
var cam_rig = null
var world_root: Node3D
var shooter = null
var aim_point := Vector3.ZERO
var ammo := MAG_SIZE

var _exclude: Array[RID] = []
var _holding := false
var _cooldown := 0.0
var _reload_left := 0.0
var _bullets: Array = []
var _holes: Array = []
var _tracer_mesh: BoxMesh
var _puff_mesh: BoxMesh
var _hole_mesh: BoxMesh
var _mat_tracer: StandardMaterial3D
var _mat_spark: StandardMaterial3D
var _mat_blood: StandardMaterial3D
var _mat_hole: StandardMaterial3D


func _ready() -> void:
	_tracer_mesh = BoxMesh.new()
	_tracer_mesh.size = Vector3(0.03, 0.03, 1.4)
	_puff_mesh = BoxMesh.new()
	_puff_mesh.size = Vector3(0.14, 0.14, 0.14)
	_hole_mesh = BoxMesh.new()
	_hole_mesh.size = Vector3(0.09, 0.09, 0.02)
	_mat_tracer = _unshaded(Color(1.0, 0.88, 0.45))
	_mat_spark = _unshaded(Color(1.0, 0.78, 0.35))
	_mat_blood = _unshaded(Color(0.78, 0.12, 0.12))
	_mat_hole = _unshaded(Color(0.10, 0.10, 0.12))


func _unshaded(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	return m


## null — оружие убрано. Иначе стреляет указанный персонаж.
func set_shooter(r) -> void:
	shooter = r
	_holding = false
	_cooldown = 0.0
	_reload_left = 0.0
	var ex: Array[RID] = []
	if r != null:
		ex = r.get_part_rids()
		ammo = MAG_SIZE
	_exclude = ex
	if r != null:
		_update_aim()
	_emit_ammo()


func fire_down() -> void:
	_holding = true


func fire_up() -> void:
	_holding = false


func reload() -> void:
	if not _shooter_ok() or _reload_left > 0.0 or ammo >= MAG_SIZE:
		return
	_reload_left = RELOAD_TIME
	_emit_ammo()


func _emit_ammo() -> void:
	ammo_changed.emit(ammo, MAG_SIZE, _reload_left > 0.0)


func _shooter_ok() -> bool:
	return shooter != null and is_instance_valid(shooter) and shooter.armed and not shooter.dead


func _physics_process(delta: float) -> void:
	if _cooldown > 0.0:
		_cooldown -= delta
	if _reload_left > 0.0:
		_reload_left -= delta
		if _reload_left <= 0.0:
			_reload_left = 0.0
			ammo = MAG_SIZE
			_emit_ammo()
	if _shooter_ok():
		_update_aim()
		if _holding and _cooldown <= 0.0 and _reload_left <= 0.0:
			_fire()
	elif shooter != null:
		_holding = false
	_step_bullets(delta)


func _update_aim() -> void:
	# Точка под перекрестием в центре экрана.
	var center := camera.get_viewport().get_visible_rect().size * 0.5
	var origin := camera.project_ray_origin(center)
	var dir := camera.project_ray_normal(center)
	var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * AIM_RANGE, RAY_MASK)
	q.exclude = _exclude
	var hit := camera.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		aim_point = origin + dir * AIM_RANGE
	else:
		aim_point = hit["position"]


func _fire() -> void:
	if ammo <= 0:
		reload()
		return
	var muzzle: Vector3 = shooter.get_muzzle()
	var to_target := aim_point - muzzle
	var dir: Vector3
	if to_target.length() < 1.0:
		dir = -camera.global_transform.basis.z
	else:
		dir = to_target.normalized()
	spawn_bullet(muzzle, dir)
	ammo -= 1
	_cooldown = FIRE_INTERVAL
	shooter.recoil()
	if cam_rig != null:
		cam_rig.kick(KICK)
	_emit_ammo()
	if ammo <= 0:
		reload()


func spawn_bullet(origin: Vector3, dir: Vector3, spread: float = SPREAD) -> void:
	if _bullets.size() >= MAX_BULLETS:
		_remove_bullet(0)
	var d := (dir + Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * spread).normalized()
	var node := MeshInstance3D.new()
	node.mesh = _tracer_mesh
	node.material_override = _mat_tracer
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world_root.add_child(node)
	_bullets.append({"pos": origin, "vel": d * BULLET_SPEED, "life": BULLET_LIFE, "node": node})
	_place_tracer(node, origin, d)


func _place_tracer(node: MeshInstance3D, pos: Vector3, dir: Vector3) -> void:
	var d := dir.normalized()
	var up := Vector3.UP if absf(d.y) < 0.98 else Vector3.RIGHT
	node.global_transform = Transform3D(Basis.looking_at(d, up), pos - d * 0.6)


func _remove_bullet(i: int) -> void:
	var b: Dictionary = _bullets[i]
	var node = b["node"]
	if is_instance_valid(node):
		node.queue_free()
	_bullets.remove_at(i)


func _step_bullets(delta: float) -> void:
	if _bullets.is_empty():
		return
	var space := camera.get_world_3d().direct_space_state
	var i := _bullets.size() - 1
	while i >= 0:
		var b: Dictionary = _bullets[i]
		var pos: Vector3 = b["pos"]
		var vel: Vector3 = b["vel"]
		vel.y -= BULLET_GRAVITY * delta
		var end := pos + vel * delta
		var q := PhysicsRayQueryParameters3D.create(pos, end, RAY_MASK)
		q.exclude = _exclude
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			_on_hit(hit, vel.normalized())
			_remove_bullet(i)
		else:
			b["pos"] = end
			b["vel"] = vel
			b["life"] = float(b["life"]) - delta
			_place_tracer(b["node"], end, vel)
			if float(b["life"]) <= 0.0 or Vector2(end.x, end.z).length() > 150.0 or end.y < -5.0:
				_remove_bullet(i)
		i -= 1


func _on_hit(hit: Dictionary, dir: Vector3) -> void:
	var point: Vector3 = hit["position"]
	var normal: Vector3 = hit["normal"]
	var col = hit["collider"]
	if col is RigidBody3D:
		var body: RigidBody3D = col
		if not body.freeze:
			body.sleeping = false
			body.apply_impulse(dir * HIT_IMPULSE, point - body.global_position)
		var rd = body.get_meta("ragdoll", null)
		if rd != null and is_instance_valid(rd):
			var killed: bool = rd.take_hit(String(body.name), DAMAGE, dir)
			hit_confirmed.emit(killed)
			_puff(point, _mat_blood)
		else:
			_puff(point, _mat_spark)
	else:
		_puff(point, _mat_spark)
		_add_hole(point, normal)


func _puff(point: Vector3, mat: StandardMaterial3D) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = _puff_mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world_root.add_child(mi)
	mi.global_position = point
	var tw := mi.create_tween()
	tw.tween_property(mi, "scale", Vector3.ZERO, 0.18)
	tw.tween_callback(mi.queue_free)


func _add_hole(point: Vector3, normal: Vector3) -> void:
	var mi: MeshInstance3D = null
	if _holes.size() >= MAX_HOLES:
		mi = _holes.pop_front()
		if not is_instance_valid(mi):
			mi = null
	if mi == null:
		mi = MeshInstance3D.new()
		mi.mesh = _hole_mesh
		mi.material_override = _mat_hole
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		world_root.add_child(mi)
	_holes.append(mi)
	var up := Vector3.UP if absf(normal.y) < 0.98 else Vector3.RIGHT
	mi.global_transform = Transform3D(Basis.looking_at(normal, up), point + normal * 0.012)
