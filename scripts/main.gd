extends Node3D
## Главная сцена: собирает мир, системы и интерфейс.

const Palette := preload("res://scripts/core/palette.gd")
const CameraScript := preload("res://scripts/camera/player_camera.gd")
const MobileScript := preload("res://scripts/controls/mobile_controls.gd")
const SpawnScript := preload("res://scripts/systems/spawn_system.gd")
const InteractionScript := preload("res://scripts/systems/interaction_system.gd")
const SaveScript := preload("res://scripts/systems/save_system.gd")
const SettingsScript := preload("res://scripts/systems/settings_system.gd")
const UIScript := preload("res://scripts/ui/game_ui.gd")

var cam_rig
var spawn
var interaction
var ui
var mobile
var saver
var settings
var sun: DirectionalLight3D
var controlled = null
var _zoom_dir := 0.0


func _ready() -> void:
	_build_environment()
	_build_level()
	_build_systems()
	if "--selftest" in OS.get_cmdline_user_args():
		_selftest()


func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Palette.SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Palette.AMBIENT
	env.ambient_light_energy = 0.8
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55.0, -35.0, 0.0)
	sun.light_energy = 1.0
	sun.light_color = Palette.SUN
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 30.0
	add_child(sun)


func _build_level() -> void:
	# Пол с мягкой сеткой.
	var img := Image.create(64, 64, true, Image.FORMAT_RGBA8)
	img.fill(Palette.GRASS)
	for i in 64:
		for k in 2:
			img.set_pixel(i, k, Palette.GRASS_LINE)
			img.set_pixel(k, i, Palette.GRASS_LINE)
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

	# Стены высотой 6 м, чтобы предметы не перелетали за карту.
	_add_static_box(Vector3(0, 3, -30.5), Vector3(62, 6, 1), Palette.WALL)
	_add_static_box(Vector3(0, 3, 30.5), Vector3(62, 6, 1), Palette.WALL)
	_add_static_box(Vector3(-30.5, 3, 0), Vector3(1, 6, 62), Palette.WALL)
	_add_static_box(Vector3(30.5, 3, 0), Vector3(1, 6, 62), Palette.WALL)
	# Платформа, пандус и ступень.
	_add_static_box(Vector3(6, 0.5, -6), Vector3(6, 1, 6), Palette.PLATFORM)
	_add_static_box(Vector3(6, 0.35, -0.5), Vector3(6, 0.3, 5.1), Palette.RAMP, Vector3(11.3, 0, 0))
	_add_static_box(Vector3(-6, 0.25, -4), Vector3(4, 0.5, 2), Palette.STEP)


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
	mi.material_override = Palette.flat(color)
	body.add_child(mi)
	add_child(body)


func _build_systems() -> void:
	settings = SettingsScript.new()
	add_child(settings)

	cam_rig = CameraScript.new()
	add_child(cam_rig)

	spawn = SpawnScript.new()
	spawn.world_root = self
	add_child(spawn)

	interaction = InteractionScript.new()
	interaction.camera = cam_rig.camera
	interaction.spawn_system = spawn
	add_child(interaction)

	saver = SaveScript.new()
	saver.spawn = spawn
	add_child(saver)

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
	mobile.joystick.connect(_on_joystick)

	ui.zoom_hold.connect(func(d: float): _zoom_dir = d)
	ui.spawn_character_pressed.connect(_on_spawn_character)
	ui.spawn_object_pressed.connect(_on_spawn_object)
	ui.spawn_vehicle_pressed.connect(_on_spawn_vehicle)
	ui.tool_selected.connect(interaction.set_tool)
	ui.pause_changed.connect(func(on: bool): PhysicsServer3D.set_active(not on))
	ui.shadows_changed.connect(func(on: bool): sun.shadow_enabled = on)
	ui.slowmo_changed.connect(func(on: bool): Engine.time_scale = 0.3 if on else 1.0)
	ui.stand_pressed.connect(_on_stand_pressed)
	ui.control_pressed.connect(_on_control_pressed)
	ui.jump_pressed.connect(_on_jump_pressed)
	ui.clear_pressed.connect(_on_clear)
	ui.save_pressed.connect(func(): saver.save_game())
	ui.load_pressed.connect(func(): saver.load_game())
	ui.fps_pressed.connect(func(): ui.set_fps_text(settings.cycle_fps()))
	ui.scale_pressed.connect(func(): ui.set_scale_text(settings.cycle_scale()))
	ui.msaa_pressed.connect(func(): ui.set_msaa_text(settings.toggle_msaa()))
	ui.set_setting_texts(settings.fps_text(), settings.scale_text(), settings.msaa_text())

	interaction.message.connect(ui.show_toast)
	interaction.selection_changed.connect(ui.set_selection)
	saver.message.connect(ui.show_toast)
	spawn.counts_changed.connect(_refresh_counts)
	spawn.message.connect(ui.show_toast)
	spawn.ragdoll_removed.connect(_on_ragdoll_removed)
	spawn.ragdoll_removed.connect(interaction.on_ragdoll_removed)
	_refresh_counts()


func _process(delta: float) -> void:
	if _zoom_dir != 0.0:
		cam_rig.zoom(-_zoom_dir * 6.0 * delta)
	if controlled != null and is_instance_valid(controlled):
		var c: Vector3 = controlled.get_center()
		var goal := Vector3(c.x, c.y * 0.5 + 0.5, c.z)
		cam_rig.target = cam_rig.target.lerp(goal, 1.0 - exp(-8.0 * delta))


func _physics_process(_delta: float) -> void:
	if controlled == null:
		return
	if not is_instance_valid(controlled):
		controlled = null
		ui.set_control_state(false)
		return
	var j: Vector2 = mobile.get_joy()
	var yaw: float = cam_rig.yaw
	var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var right := Vector3(cos(yaw), 0.0, -sin(yaw))
	controlled.move_input = right * j.x + fwd * -j.y


func _on_joystick(dir: Vector2, delta: float) -> void:
	# Пока персонаж управляется, левый джойстик ведёт его, а камера крутится перетаскиванием.
	if controlled == null:
		cam_rig.joystick(dir, delta)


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


func _on_spawn_vehicle() -> void:
	spawn.spawn_vehicle(_spawn_point(1.0))


func _set_controlled(r) -> void:
	if controlled != null and is_instance_valid(controlled):
		controlled.set_controlled(false)
	controlled = r
	if r != null:
		r.set_controlled(true)
	ui.set_control_state(r != null)


func _on_control_pressed() -> void:
	if controlled != null:
		_set_controlled(null)
		return
	var r = interaction.selected
	if r == null or not is_instance_valid(r):
		ui.show_toast("Сначала выберите персонажа касанием")
		return
	_set_controlled(r)
	ui.set_selection(r)


func _on_jump_pressed() -> void:
	if controlled != null and is_instance_valid(controlled):
		controlled.jump()


func _on_ragdoll_removed(r) -> void:
	if r == controlled:
		controlled = null
		ui.set_control_state(false)


func _on_stand_pressed() -> void:
	var r = interaction.selected
	if r == null or not is_instance_valid(r):
		return
	if r == controlled:
		_set_controlled(null)
		r.set_standing(false)
	else:
		r.toggle_standing()
	ui.set_selection(r)


func _on_clear() -> void:
	spawn.clear_all()
	interaction.select(null)


func _selftest() -> void:
	spawn.spawn_ragdoll(Vector3(0, 1.2, 0))
	spawn.spawn_object("box", Vector3(2, 2, 0))
	var car = spawn.spawn_vehicle(Vector3(-4, 1.0, 0))
	await get_tree().create_timer(5.0).timeout
	var p: Vector3 = spawn.ragdolls[0].get_center()
	var ok := p.is_finite() and p.y > -0.5 and p.y < 1.5
	print("SELFTEST ", "PASS" if ok else "FAIL", " pelvis=", p)

	var r = spawn.ragdolls[0]
	r.set_controlled(true)
	r.move_input = Vector3(0, 0, -1)
	await get_tree().create_timer(3.0).timeout
	var p2: Vector3 = r.get_center()
	var walked := Vector2(p2.x - p.x, p2.z - p.z).length()
	var up_dot: float = r.parts["torso"].global_transform.basis.y.dot(Vector3.UP)
	var walk_ok := walked > 2.0 and up_dot > 0.7
	print("WALKTEST ", "PASS" if walk_ok else "FAIL", " dist=", walked, " up_dot=", up_dot, " y=", p2.y)
	r.set_controlled(false)

	# Выброс за карту: предмет на 55 м должен вернуться в пределы 40 м.
	var box = spawn.objects[0]
	box.global_position = Vector3(55, 5, 0)
	await get_tree().create_timer(0.3).timeout
	var bp: Vector3 = box.global_position
	print("OOBTEST ", "PASS" if Vector2(bp.x, bp.z).length() < 40.0 else "FAIL", " pos=", bp)

	var c0: Vector3 = car.get_center()
	print("CARMOTOR ", car.cycle_motor())
	await get_tree().create_timer(2.0).timeout
	print("CARTEST dist=", car.get_center().distance_to(c0))

	var saved: bool = saver.save_game()
	var loaded: bool = saver.load_game()
	var count_ok: bool = spawn.ragdolls.size() == 1 and spawn.objects.size() == 2
	print("SAVETEST ", "PASS" if saved and loaded and count_ok else "FAIL")
