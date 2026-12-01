extends CanvasLayer
## Интерфейс: меню справа, панели предметов, инструментов и системы, счётчики, зум.

signal spawn_character_pressed
signal spawn_vehicle_pressed
signal spawn_object_pressed(kind: String)
signal tool_selected(tool_id: String)
signal stand_pressed
signal control_pressed
signal jump_pressed
signal clear_pressed
signal save_pressed
signal load_pressed
signal fps_pressed
signal scale_pressed
signal msaa_pressed
signal slowmo_changed(enabled: bool)
signal pause_changed(enabled: bool)
signal shadows_changed(enabled: bool)
signal zoom_hold(direction: float)
signal fire_down
signal fire_up
signal reload_pressed
signal weapon_toggle_pressed
signal view_toggle_pressed

const PhysicsObjectScript := preload("res://scripts/objects/physics_object.gd")
const TOOLS := [
	["grab", "Хват"],
	["delete", "Удаление"],
	["freeze", "Заморозка"],
	["explode", "Взрыв"],
	["shoot", "Выстрел"],
	["link", "Соединение"],
	["motor", "Мотор"],
]

var _blockers: Array = []
var _count_label: Label
var _fps_label: Label
var _toast: Label
var _stand_button: Button
var _control_button: Button
var _jump_button: Button
var _tool_button: Button
var _fps_button: Button
var _scale_button: Button
var _msaa_button: Button
var _object_panel: PanelContainer
var _tool_panel: PanelContainer
var _system_panel: PanelContainer
var _toast_tween: Tween
var _fps_timer := 0.0
var _combat_top: HBoxContainer
var _weapon_button: Button
var _view_button: Button
var _fire_box: HBoxContainer
var _fire_button: Button
var _reload_button: Button
var _crosshair: Control
var _health_bar: ProgressBar
var _vignette: TextureRect
var _vignette_tween: Tween
var _hit_alpha := 0.0
var _hit_killed := false


func _ready() -> void:
	layer = 10
	var root := Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_counter(root)
	_build_toast(root)
	_build_side_menu(root)
	_object_panel = _build_panel(root, 2)
	_tool_panel = _build_panel(root, 1)
	_system_panel = _build_panel(root, 2)
	_fill_object_panel()
	_fill_tool_panel()
	_fill_system_panel()
	_place_right(_object_panel, 220.0)
	_place_right(_tool_panel, 220.0)
	_place_right(_system_panel, 220.0)
	_build_zoom(root)
	_build_jump(root)
	_build_combat(root)
	set_selection(null)
	set_control_state(false)


func _process(delta: float) -> void:
	if _hit_alpha > 0.0:
		_hit_alpha = maxf(_hit_alpha - delta * 4.0, 0.0)
		_crosshair.queue_redraw()
	_fps_timer += delta
	if _fps_timer >= 0.5:
		_fps_timer = 0.0
		_fps_label.text = "FPS: %d" % Engine.get_frames_per_second()


func get_blockers() -> Array:
	return _blockers


func _button(text: String, w: float = 200.0, h: float = 54.0) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(w, h)
	b.add_theme_font_size_override("font_size", 21)
	b.focus_mode = Control.FOCUS_NONE
	return b


func _place_right(c: Control, shift: float) -> void:
	c.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	c.grow_vertical = Control.GROW_DIRECTION_BOTH
	c.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT, Control.PRESET_MODE_MINSIZE, 12)
	c.offset_left -= shift
	c.offset_right -= shift


func _build_counter(root: Control) -> void:
	_count_label = Label.new()
	_count_label.add_theme_font_size_override("font_size", 22)
	_count_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_count_label.add_theme_constant_override("outline_size", 6)
	_count_label.text = " "
	root.add_child(_count_label)
	_count_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT, Control.PRESET_MODE_MINSIZE, 14)

	_fps_label = Label.new()
	_fps_label.custom_minimum_size = Vector2(120, 0)
	_fps_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_fps_label.add_theme_font_size_override("font_size", 20)
	_fps_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_fps_label.add_theme_constant_override("outline_size", 6)
	_fps_label.text = "FPS: --"
	_fps_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_fps_label)
	_fps_label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_fps_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 14)


func _build_toast(root: Control) -> void:
	_toast = Label.new()
	_toast.custom_minimum_size = Vector2(600, 0)
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.add_theme_font_size_override("font_size", 24)
	_toast.add_theme_color_override("font_outline_color", Color.BLACK)
	_toast.add_theme_constant_override("outline_size", 8)
	_toast.modulate.a = 0.0
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_toast)
	_toast.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 20)


func _toggle_panel(panel: PanelContainer) -> void:
	var want := not panel.visible
	_object_panel.visible = false
	_tool_panel.visible = false
	_system_panel.visible = false
	panel.visible = want


func _build_side_menu(root: Control) -> void:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)

	var b_char := _button("Персонаж")
	b_char.pressed.connect(func(): spawn_character_pressed.emit())
	col.add_child(b_char)

	var b_obj := _button("Предметы")
	b_obj.pressed.connect(func(): _toggle_panel(_object_panel))
	col.add_child(b_obj)

	_tool_button = _button("Инстр.: Хват")
	_tool_button.pressed.connect(func(): _toggle_panel(_tool_panel))
	col.add_child(_tool_button)

	_stand_button = _button("Поставить")
	_stand_button.pressed.connect(func(): stand_pressed.emit())
	col.add_child(_stand_button)

	_control_button = _button("Управлять")
	_control_button.pressed.connect(func(): control_pressed.emit())
	col.add_child(_control_button)

	var b_menu := _button("Меню")
	b_menu.pressed.connect(func(): _toggle_panel(_system_panel))
	col.add_child(b_menu)

	root.add_child(col)
	_place_right(col, 0.0)
	_blockers.append(col)


func _build_panel(root: Control, columns: int) -> PanelContainer:
	var panel := PanelContainer.new()
	var grid := GridContainer.new()
	grid.name = "Grid"
	grid.columns = columns
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	panel.add_child(grid)
	panel.visible = false
	root.add_child(panel)
	_blockers.append(panel)
	return panel


func _fill_object_panel() -> void:
	var grid: GridContainer = _object_panel.get_node("Grid")
	for kind in PhysicsObjectScript.DEFS.keys():
		var def: Dictionary = PhysicsObjectScript.DEFS[kind]
		if def.get("hidden", false):
			continue
		var b := _button(def["label"], 150.0, 54.0)
		b.pressed.connect(func():
			spawn_object_pressed.emit(kind)
			_object_panel.visible = false)
		grid.add_child(b)
	var car := _button("Машина", 150.0, 54.0)
	car.pressed.connect(func():
		spawn_vehicle_pressed.emit()
		_object_panel.visible = false)
	grid.add_child(car)


func _fill_tool_panel() -> void:
	var grid: GridContainer = _tool_panel.get_node("Grid")
	for t in TOOLS:
		var id: String = t[0]
		var label: String = t[1]
		var b := _button(label, 190.0, 54.0)
		b.pressed.connect(func():
			tool_selected.emit(id)
			_tool_button.text = "Инстр.: " + label
			_tool_panel.visible = false)
		grid.add_child(b)


func _fill_system_panel() -> void:
	var grid: GridContainer = _system_panel.get_node("Grid")

	var b_pause := _button("Пауза", 190.0, 54.0)
	b_pause.toggle_mode = true
	b_pause.toggled.connect(func(on: bool): pause_changed.emit(on))
	grid.add_child(b_pause)

	var b_slow := _button("Замедление", 190.0, 54.0)
	b_slow.toggle_mode = true
	b_slow.toggled.connect(func(on: bool): slowmo_changed.emit(on))
	grid.add_child(b_slow)

	var b_shadow := _button("Тени", 190.0, 54.0)
	b_shadow.toggle_mode = true
	b_shadow.button_pressed = true
	b_shadow.toggled.connect(func(on: bool): shadows_changed.emit(on))
	grid.add_child(b_shadow)

	var b_clear := _button("Очистить", 190.0, 54.0)
	b_clear.pressed.connect(func(): clear_pressed.emit())
	grid.add_child(b_clear)

	var b_save := _button("Сохранить", 190.0, 54.0)
	b_save.pressed.connect(func(): save_pressed.emit())
	grid.add_child(b_save)

	var b_load := _button("Загрузить", 190.0, 54.0)
	b_load.pressed.connect(func(): load_pressed.emit())
	grid.add_child(b_load)

	_fps_button = _button("FPS: 60", 190.0, 54.0)
	_fps_button.pressed.connect(func(): fps_pressed.emit())
	grid.add_child(_fps_button)

	_scale_button = _button("Разреш.: 100%", 190.0, 54.0)
	_scale_button.pressed.connect(func(): scale_pressed.emit())
	grid.add_child(_scale_button)

	_msaa_button = _button("Сглаж.: выкл", 190.0, 54.0)
	_msaa_button.pressed.connect(func(): msaa_pressed.emit())
	grid.add_child(_msaa_button)


func _build_zoom(root: Control) -> void:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	var minus := _button("−", 84.0, 64.0)
	minus.button_down.connect(func(): zoom_hold.emit(-1.0))
	minus.button_up.connect(func(): zoom_hold.emit(0.0))
	var plus := _button("+", 84.0, 64.0)
	plus.button_down.connect(func(): zoom_hold.emit(1.0))
	plus.button_up.connect(func(): zoom_hold.emit(0.0))
	box.add_child(minus)
	box.add_child(plus)
	root.add_child(box)
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 16)
	_blockers.append(box)


func _build_jump(root: Control) -> void:
	_jump_button = _button("Прыжок", 170.0, 90.0)
	_jump_button.pressed.connect(func(): jump_pressed.emit())
	root.add_child(_jump_button)
	_jump_button.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_jump_button.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_jump_button.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 16)
	_blockers.append(_jump_button)


func _build_combat(root: Control) -> void:
	# Верхний левый угол: оружие и вид (только при управлении персонажем).
	_combat_top = HBoxContainer.new()
	_combat_top.add_theme_constant_override("separation", 8)
	_weapon_button = _button("Оружие: выкл", 200.0, 50.0)
	_weapon_button.pressed.connect(func(): weapon_toggle_pressed.emit())
	_combat_top.add_child(_weapon_button)
	_view_button = _button("Вид: 3-е лицо", 200.0, 50.0)
	_view_button.pressed.connect(func(): view_toggle_pressed.emit())
	_combat_top.add_child(_view_button)
	root.add_child(_combat_top)
	_combat_top.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT, Control.PRESET_MODE_MINSIZE, 14)
	_combat_top.offset_top += 46.0
	_combat_top.offset_bottom += 46.0
	_blockers.append(_combat_top)

	# Нижний правый угол, левее меню: перезарядка и огонь.
	_fire_box = HBoxContainer.new()
	_fire_box.add_theme_constant_override("separation", 10)
	_reload_button = _button("Перезар.", 130.0, 100.0)
	_reload_button.pressed.connect(func(): reload_pressed.emit())
	_fire_box.add_child(_reload_button)
	_fire_button = _button("ОГОНЬ", 190.0, 100.0)
	_fire_button.button_down.connect(func(): fire_down.emit())
	_fire_button.button_up.connect(func(): fire_up.emit())
	_fire_box.add_child(_fire_button)
	root.add_child(_fire_box)
	_fire_box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_fire_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_fire_box.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 16)
	_fire_box.offset_left -= 200.0
	_fire_box.offset_right -= 200.0
	_blockers.append(_fire_box)

	# Прицел и отметка попадания.
	_crosshair = Control.new()
	_crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_crosshair)
	_crosshair.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_crosshair.draw.connect(_draw_crosshair)

	# Полоска здоровья.
	_health_bar = ProgressBar.new()
	_health_bar.custom_minimum_size = Vector2(280, 22)
	_health_bar.max_value = 100.0
	_health_bar.value = 100.0
	_health_bar.show_percentage = false
	_health_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_health_bar)
	_health_bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 64)

	# Красная виньетка при уроне.
	var grad := Gradient.new()
	grad.set_color(0, Color(0.85, 0.05, 0.05, 0.0))
	grad.set_color(1, Color(0.85, 0.05, 0.05, 0.85))
	grad.add_point(0.55, Color(0.85, 0.05, 0.05, 0.0))
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 128
	tex.height = 128
	_vignette = TextureRect.new()
	_vignette.texture = tex
	_vignette.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_vignette.stretch_mode = TextureRect.STRETCH_SCALE
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vignette.modulate.a = 0.0
	root.add_child(_vignette)
	_vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _draw_crosshair() -> void:
	var c := Color(1, 1, 1, 0.9)
	var o := Color(0, 0, 0, 0.6)
	for d in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
		_crosshair.draw_line(d * 7.0, d * 17.0, o, 5.0)
		_crosshair.draw_line(d * 7.0, d * 17.0, c, 2.5)
	_crosshair.draw_circle(Vector2.ZERO, 2.5, c)
	if _hit_alpha > 0.0:
		var hc := Color(1.0, 0.25, 0.25, _hit_alpha) if _hit_killed else Color(1.0, 1.0, 1.0, _hit_alpha)
		for d in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			_crosshair.draw_line(d * 10.0, d * 22.0, hc, 3.5)


func set_armed_state(on: bool) -> void:
	_weapon_button.text = "Оружие: вкл" if on else "Оружие: выкл"
	_fire_box.visible = on
	_crosshair.visible = on


func set_view_text(first_person: bool) -> void:
	_view_button.text = "Вид: 1-е лицо" if first_person else "Вид: 3-е лицо"


func set_ammo(ammo: int, mag: int, reloading: bool) -> void:
	_fire_button.text = "Перезаряд…" if reloading else "ОГОНЬ %d/%d" % [ammo, mag]


func set_health(hp: float, max_hp: float) -> void:
	_health_bar.max_value = max_hp
	_health_bar.value = hp


func flash_damage(amount: float) -> void:
	_vignette.modulate.a = clampf(0.45 + amount / 60.0, 0.0, 1.0)
	if _vignette_tween != null:
		_vignette_tween.kill()
	_vignette_tween = create_tween()
	_vignette_tween.tween_property(_vignette, "modulate:a", 0.0, 0.7)


func show_hit_marker(killed: bool) -> void:
	_hit_alpha = 1.0
	_hit_killed = killed
	_crosshair.queue_redraw()


func get_fire_button() -> Button:
	return _fire_button


func get_tap_buttons() -> Array:
	return [_reload_button, _jump_button]


func set_counts(rd: int, rd_max: int, ob: int, ob_max: int) -> void:
	_count_label.text = "Персонажи: %d/%d   Предметы: %d/%d" % [rd, rd_max, ob, ob_max]


func set_selection(r) -> void:
	if r == null or not is_instance_valid(r):
		_stand_button.disabled = true
		_stand_button.text = "Поставить"
	elif r.dead:
		_stand_button.disabled = true
		_stand_button.text = "Погиб"
	else:
		_stand_button.disabled = false
		_stand_button.text = "Обмякнуть" if r.standing else "Поставить"


func set_control_state(on: bool) -> void:
	_control_button.text = "Отпустить" if on else "Управлять"
	_jump_button.visible = on
	_combat_top.visible = on
	_health_bar.visible = on
	if not on:
		set_armed_state(false)
		set_view_text(false)


func set_setting_texts(fps: String, scale: String, msaa: String) -> void:
	_fps_button.text = fps
	_scale_button.text = scale
	_msaa_button.text = msaa


func set_fps_text(t: String) -> void:
	_fps_button.text = t


func set_scale_text(t: String) -> void:
	_scale_button.text = t


func set_msaa_text(t: String) -> void:
	_msaa_button.text = t


func show_toast(text: String) -> void:
	_toast.text = text
	_toast.modulate.a = 1.0
	if _toast_tween != null:
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.tween_interval(1.5)
	_toast_tween.tween_property(_toast, "modulate:a", 0.0, 0.6)
