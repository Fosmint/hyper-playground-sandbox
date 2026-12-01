extends Node3D
## Главная сцена: собирает мир, системы и интерфейс.

const CameraScript := preload("res://scripts/camera/player_camera.gd")
const MobileScript := preload("res://scripts/controls/mobile_controls.gd")
const SpawnScript := preload("res://scripts/systems/spawn_system.gd")
const InteractionScript := preload("res://scripts/systems/interaction_system.gd")
const UIScript := preload("res://scripts/ui/game_ui.gd")

var cam_rig
var spawn
var interaction
var ui
var mobile
var _zoom_dir := 0.0


func _ready() -> void:
	Engine.max_fps = 60
	_build_environment()
	_build_level()
	_build_systems()
	if "--selftest" in OS.get_cmdline_user_args():
		_selftest()


func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.72, 0.78, 0.84)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.78, 0.80, 0.84)
	env.ambient_light_energy = 0.8
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55.0, -35.0, 0.0)
	sun.light_energy = 1.0
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 30.0
	add_child(sun)


func _build_level() -> void:
	# Пол с сеткой.
	var img := Image.create(64, 64, true, Image.FORMAT_RGBA8)
	img.fill(Color(0.80, 0.82, 0.84))
	for i in 64:
		for k in 2:
			img.set_pixel(i, k, Color(0.62, 0.65, 0.69))
			img.set_pixel(k, i, Color(0.62, 0.65, 0.69))
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_texture = tex
	floor_mat.uv1_scale = Vector3(30, 30, 1)
	floor_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	floor_mat.roughness = 1.0

	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = 1
	floor_body.collision_mask = 0
	var fpm := PhysicsMaterial.new()
	fpm.friction = 0.9
	floor_body.physics_material_override = fpm
	var fshape := CollisionShape3D.new()
	var fbox := BoxShape3D.new()
	fbox.size = Vector3(60, 2, 60)
	fshape.shape = fbox
	fshape.position = Vector3(0, -1, 0)
	floor_body.add_child(fshape)
	var fmesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(60, 60)
	fmesh.mesh = plane
	fmesh.material_override = floor_mat
	floor_body.add_child(fmesh)
	add_child(floor_body)

	var wall_color := Color(0.55, 0.60, 0.66)
	_add_static_box(Vector3(0, 0.5, -30.5), Vector3(62, 1, 1), wall_color)
	_add_static_box(Vector3(0, 0.5, 30.5), Vector3(62, 1, 1), wall_color)
	_add_static_box(Vector3(-30.5, 0.5, 0), Vector3(1, 1, 62), wall_color)
	_add_static_box(Vector3(30.5, 0.5, 0), Vector3(1, 1, 62), wall_color)
	# Платформа и пандус.
	_add_static_box(Vector3(6, 0.5, -6), Vector3(6, 1, 6), Color(0.72, 0.62, 0.52))
	_add_static_box(Vector3(6, 0.35, -0.5), Vector3(6, 0.3, 5.1), Color(0.66, 0.58, 0.5), Vector3(11.3, 0, 0))
	_add_static_box(Vector3(-6, 0.25, -4), Vector3(4, 0.5, 2), Color(0.6, 0.66, 0.72))


func _add_static_box(pos: Vector3, size: Vector3, color: Color, rot_deg: Vector3 = Vector3.ZERO) -> void:
	var body := StaticBody3D.new()
	body.position = pos
	body.rotation_degrees = rot_deg
	body.collision_layer = 1
	body.collision_mask = 0
	var pm := PhysicsMaterial.new()
	pm.friction = 0.9
	body.physics_material_override = pm
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	body.add_child(cs)
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.9
	mi.material_override = mat
	body.add_child(mi)
	add_child(body)


func _build_systems() -> void:
	cam_rig = CameraScript.new()
	add_child(cam_rig)

	spawn = SpawnScript.new()
	spawn.world_root = self
	add_child(spawn)

	interaction = InteractionScript.new()
	interaction.camera = cam_rig.camera
	interaction.spawn_system = spawn
	add_child(interaction)

	ui = UIScript.new()
	add_child(ui)

	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	mobile = MobileScript.new()
	mobile.interaction = interaction
	mobile.blockers = ui.get_blockers()
	layer.add_child(mobile)

	mobile.orbit.connect(cam_rig.orbit)
	mobile.zoom.connect(cam_rig.zoom)
	mobile.joystick.connect(cam_rig.joystick)

	ui.zoom_hold.connect(func(d: float): _zoom_dir = d)
	ui.spawn_character_pressed.connect(_on_spawn_character)
	ui.spawn_object_pressed.connect(_on_spawn_object)
	ui.delete_mode_changed.connect(func(on: bool): interaction.delete_mode = on)
	ui.stand_pressed.connect(_on_stand_pressed)
	ui.clear_pressed.connect(_on_clear)
	ui.slowmo_changed.connect(func(on: bool): Engine.time_scale = 0.3 if on else 1.0)

	spawn.counts_changed.connect(_refresh_counts)
	spawn.message.connect(ui.show_toast)
	spawn.ragdoll_removed.connect(interaction.on_ragdoll_removed)
	interaction.selection_changed.connect(ui.set_selection)
	_refresh_counts()


func _process(delta: float) -> void:
	if _zoom_dir != 0.0:
		cam_rig.zoom(-_zoom_dir * 6.0 * delta)


func _refresh_counts() -> void:
	ui.set_counts(spawn.ragdolls.size(), spawn.MAX_RAGDOLLS, spawn.objects.size(), spawn.MAX_OBJECTS)


func _spawn_point(height: float) -> Vector3:
	var t: Vector3 = cam_rig.target
	return Vector3(t.x + randf_range(-1.5, 1.5), height, t.z + randf_range(-1.5, 1.5))


func _on_spawn_character() -> void:
	var r = spawn.spawn_ragdoll(_spawn_point(1.2))
	if r != null:
		interaction.select(r)


func _on_spawn_object(kind: String) -> void:
	spawn.spawn_object(kind, _spawn_point(2.5))


func _on_stand_pressed() -> void:
	var r = interaction.selected
	if r != null and is_instance_valid(r):
		r.toggle_standing()
		ui.set_selection(r)


func _on_clear() -> void:
	spawn.clear_all()
	interaction.select(null)


func _selftest() -> void:
	spawn.spawn_ragdoll(Vector3(0, 1.2, 0))
	spawn.spawn_object("box", Vector3(2, 2, 0))
	await get_tree().create_timer(5.0).timeout
	var p: Vector3 = spawn.ragdolls[0].get_center()
	var ok := p.is_finite() and p.y > -0.5 and p.y < 1.5
	print("SELFTEST ", "PASS" if ok else "FAIL", " pelvis=", p)
