extends CanvasLayer
## Интерфейс: кнопки справа, счётчики, подсказки, зум.

signal spawn_character_pressed
signal spawn_object_pressed(kind: String)
signal delete_mode_changed(enabled: bool)
signal stand_pressed
signal clear_pressed
signal slowmo_changed(enabled: bool)
signal zoom_hold(direction: float)

const PhysicsObjectScript := preload("res://scripts/objects/physics_object.gd")

var _blockers: Array = []
var _count_label: Label
var _toast: Label
var _stand_button: Button
var _object_panel: PanelContainer
var _toast_tween: Tween


func _ready() -> void:
	layer = 10
	var root := Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_counter(root)
	_build_toast(root)
	_build_side_menu(root)
	_build_object_panel(root)
	_build_zoom(root)
	set_selection(null)


func get_blockers() -> Array:
	return _blockers


func _button(text: String, w: float = 200.0, h: float = 58.0) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(w, h)
	b.add_theme_font_size_override("font_size", 22)
	b.focus_mode = Control.FOCUS_NONE
	return b


func _build_counter(root: Control) -> void:
	_count_label = Label.new()
	_count_label.add_theme_font_size_override("font_size", 22)
	_count_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_count_label.add_theme_constant_override("outline_size", 6)
	_count_label.text = " "
	root.add_child(_count_label)
	_count_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT, Control.PRESET_MODE_MINSIZE, 14)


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


func _build_side_menu(root: Control) -> void:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)

	var b_char := _button("Персонаж")
	b_char.pressed.connect(func(): spawn_character_pressed.emit())
	col.add_child(b_char)

	var b_obj := _button("Предметы")
	b_obj.pressed.connect(func(): _object_panel.visible = not _object_panel.visible)
	col.add_child(b_obj)

	var b_del := _button("Удаление")
	b_del.toggle_mode = true
	b_del.toggled.connect(func(on: bool): delete_mode_changed.emit(on))
	col.add_child(b_del)

	_stand_button = _button("Поставить")
	_stand_button.pressed.connect(func(): stand_pressed.emit())
	col.add_child(_stand_button)

	var b_slow := _button("Замедление")
	b_slow.toggle_mode = true
	b_slow.toggled.connect(func(on: bool): slowmo_changed.emit(on))
	col.add_child(b_slow)

	var b_clear := _button("Очистить")
	b_clear.pressed.connect(func(): clear_pressed.emit())
	col.add_child(b_clear)

	root.add_child(col)
	col.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	col.grow_vertical = Control.GROW_DIRECTION_BOTH
	col.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT, Control.PRESET_MODE_MINSIZE, 12)
	_blockers.append(col)


func _build_object_panel(root: Control) -> void:
	_object_panel = PanelContainer.new()
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	for kind in PhysicsObjectScript.DEFS.keys():
		var label: String = PhysicsObjectScript.DEFS[kind]["label"]
		var b := _button(label, 150.0, 58.0)
		b.pressed.connect(func():
			spawn_object_pressed.emit(kind)
			_object_panel.visible = false)
		grid.add_child(b)
	_object_panel.add_child(grid)
	_object_panel.visible = false
	root.add_child(_object_panel)
	_object_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_object_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_object_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT, Control.PRESET_MODE_MINSIZE, 12)
	_object_panel.offset_left -= 220.0
	_object_panel.offset_right -= 220.0
	_blockers.append(_object_panel)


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


func set_counts(rd: int, rd_max: int, ob: int, ob_max: int) -> void:
	_count_label.text = "Персонажи: %d/%d   Предметы: %d/%d" % [rd, rd_max, ob, ob_max]


func set_selection(r) -> void:
	if r == null or not is_instance_valid(r):
		_stand_button.disabled = true
		_stand_button.text = "Поставить"
	else:
		_stand_button.disabled = false
		_stand_button.text = "Обмякнуть" if r.standing else "Поставить"


func show_toast(text: String) -> void:
	_toast.text = text
	_toast.modulate.a = 1.0
	if _toast_tween != null:
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.tween_interval(1.5)
	_toast_tween.tween_property(_toast, "modulate:a", 0.0, 0.6)
