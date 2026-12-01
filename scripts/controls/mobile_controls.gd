extends Control
## Сенсорное управление: джойстик камеры, вращение перетаскиванием, щипок-зум,
## схватывание тел через InteractionSystem. Работает по InputEventScreenTouch/Drag.

signal orbit(delta_px: Vector2)
signal zoom(amount: float)
signal joystick(direction: Vector2, delta: float)
signal fire_changed(on: bool)

const JOY_RADIUS := 90.0
const JOY_MARGIN := 170.0
const PINCH_SENSITIVITY := 0.02
const WHEEL_STEP := 0.8

var interaction = null
var blockers: Array = []
# Кнопки, которые должны работать вторым пальцем (первый палец Godot превращает в «мышь»,
# остальные до кнопок не доходят): огонь с удержанием и одиночные нажатия.
var fire_button: Button = null
var tap_buttons: Array = []

var _touches := {}
var _joy_index := -1
var _joy_vec := Vector2.ZERO


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(queue_redraw)


func get_joy() -> Vector2:
	return _joy_vec


func _joy_center() -> Vector2:
	return Vector2(JOY_MARGIN, size.y - JOY_MARGIN)


func _draw() -> void:
	var c := _joy_center()
	draw_circle(c, JOY_RADIUS, Color(1, 1, 1, 0.10))
	draw_arc(c, JOY_RADIUS, 0.0, TAU, 48, Color(1, 1, 1, 0.35), 3.0)
	draw_circle(c + _joy_vec * JOY_RADIUS * 0.7, JOY_RADIUS * 0.38, Color(1, 1, 1, 0.45))


func _process(delta: float) -> void:
	if _joy_vec.length_squared() > 0.0004:
		joystick.emit(_joy_vec, delta)


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_press(event.index, event.position)
		else:
			_release(event.index)
	elif event is InputEventScreenDrag:
		_drag(event.index, event.position, event.relative)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom.emit(-WHEEL_STEP)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom.emit(WHEEL_STEP)


func _over_ui(pos: Vector2) -> bool:
	for b in blockers:
		var c: Control = b
		if is_instance_valid(c) and c.is_visible_in_tree() and c.get_global_rect().has_point(pos):
			return true
	return false


func _hit_button(b, pos: Vector2) -> bool:
	if b == null or not is_instance_valid(b):
		return false
	var c: Control = b
	return c.is_visible_in_tree() and c.get_global_rect().has_point(pos)


func _first_orbit_other(index: int) -> int:
	for k in _touches.keys():
		if k != index and _touches[k]["mode"] == "orbit":
			return k
	return -1


func _press(index: int, pos: Vector2) -> void:
	if _over_ui(pos):
		var mode := "ui"
		# Первый палец обработает эмулированная мышь, дальше — напрямую.
		if not _touches.is_empty():
			if _hit_button(fire_button, pos):
				mode = "fire"
				fire_changed.emit(true)
			else:
				for b in tap_buttons:
					if _hit_button(b, pos):
						mode = "tap"
						b.pressed.emit()
						break
		_touches[index] = {"mode": mode, "pos": pos}
		return
	if _joy_index == -1 and pos.distance_to(_joy_center()) <= JOY_RADIUS * 1.5:
		_joy_index = index
		_touches[index] = {"mode": "joy", "pos": pos}
		_update_joy(pos)
		return
	# Второй палец при активном вращении — это щипок, не схватывание.
	if _first_orbit_other(index) == -1 and interaction != null:
		var result: int = interaction.try_begin(pos)
		if result == 1:
			_touches[index] = {"mode": "grab", "pos": pos}
			return
		if result == 2:
			_touches[index] = {"mode": "none", "pos": pos}
			return
	_touches[index] = {"mode": "orbit", "pos": pos}


func _release(index: int) -> void:
	if not _touches.has(index):
		return
	var mode: String = _touches[index]["mode"]
	if mode == "joy":
		_joy_index = -1
		_joy_vec = Vector2.ZERO
		queue_redraw()
	elif mode == "fire":
		fire_changed.emit(false)
	elif mode == "grab" and interaction != null:
		interaction.release()
	_touches.erase(index)


func _drag(index: int, pos: Vector2, rel: Vector2) -> void:
	if not _touches.has(index):
		return
	var t: Dictionary = _touches[index]
	var prev: Vector2 = t["pos"]
	t["pos"] = pos
	match t["mode"]:
		"joy":
			_update_joy(pos)
		"grab":
			if interaction != null:
				interaction.set_pointer(pos)
		"orbit":
			var other := _first_orbit_other(index)
			if other == -1:
				orbit.emit(rel)
			else:
				var op: Vector2 = _touches[other]["pos"]
				zoom.emit(-(pos.distance_to(op) - prev.distance_to(op)) * PINCH_SENSITIVITY)


func _update_joy(pos: Vector2) -> void:
	var v := (pos - _joy_center()) / JOY_RADIUS
	if v.length() > 1.0:
		v = v.normalized()
	_joy_vec = v
	queue_redraw()
