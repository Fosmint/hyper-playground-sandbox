extends Node
## Сохранение и загрузка сцены в user://scene.json.
## Сохраняются: персонажи (все части), предметы, машины, заморозка. Соединения не сохраняются.

signal message(text: String)

const SAVE_PATH := "user://scene.json"
const VERSION := 1
const PhysicsObjectScript := preload("res://scripts/objects/physics_object.gd")

var spawn = null


static func _tf(t: Transform3D) -> Array:
	var b := t.basis
	return [b.x.x, b.x.y, b.x.z, b.y.x, b.y.y, b.y.z, b.z.x, b.z.y, b.z.z, t.origin.x, t.origin.y, t.origin.z]


static func _untf(a) -> Transform3D:
	if not (a is Array) or a.size() < 12:
		return Transform3D.IDENTITY
	var bs := Basis(Vector3(a[0], a[1], a[2]), Vector3(a[3], a[4], a[5]), Vector3(a[6], a[7], a[8]))
	return Transform3D(bs, Vector3(a[9], a[10], a[11]))


static func _v3(v: Vector3) -> Array:
	return [v.x, v.y, v.z]


static func _unv3(a) -> Vector3:
	if not (a is Array) or a.size() < 3:
		return Vector3.ZERO
	return Vector3(a[0], a[1], a[2])


func _body(b: RigidBody3D) -> Dictionary:
	return {
		"t": _tf(b.global_transform),
		"lv": _v3(b.linear_velocity),
		"av": _v3(b.angular_velocity),
		"fr": b.freeze,
	}


func _restore(b: RigidBody3D, d: Dictionary) -> void:
	b.freeze = false
	b.global_transform = _untf(d.get("t"))
	b.linear_velocity = _unv3(d.get("lv"))
	b.angular_velocity = _unv3(d.get("av"))
	b.sleeping = false
	if d.get("fr", false):
		b.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
		b.freeze = true


func _bodies(parts: Dictionary) -> Dictionary:
	var out := {}
	for k in parts.keys():
		out[k] = _body(parts[k])
	return out


func _restore_bodies(parts: Dictionary, data) -> void:
	if typeof(data) != TYPE_DICTIONARY:
		return
	for k in data.keys():
		if parts.has(k) and typeof(data[k]) == TYPE_DICTIONARY:
			_restore(parts[k], data[k])


func save_game() -> bool:
	var data := {"version": VERSION, "ragdolls": [], "objects": [], "vehicles": []}
	for r in spawn.ragdolls:
		data["ragdolls"].append({
			"shirt": r.shirt_color.to_html(false),
			"pants": r.pants_color.to_html(false),
			"skin": r.skin_color.to_html(false),
			"standing": r.standing,
			"parts": _bodies(r.parts),
		})
	for o in spawn.objects:
		if o.is_in_group("vehicle"):
			data["vehicles"].append({
				"color": o.body_color.to_html(false),
				"parts": _bodies(o.parts),
			})
		elif o.kind != "cannon":
			var d := _body(o)
			d["kind"] = o.kind
			data["objects"].append(d)
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f == null:
		message.emit("Не удалось сохранить")
		return false
	f.store_string(JSON.stringify(data))
	f.close()
	message.emit("Сохранено")
	return true


func load_game() -> bool:
	if not FileAccess.file_exists(SAVE_PATH):
		message.emit("Сохранения нет")
		return false
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		message.emit("Не удалось прочитать файл")
		return false
	var data = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(data) != TYPE_DICTIONARY or int(data.get("version", 0)) != VERSION:
		message.emit("Файл сохранения повреждён")
		return false
	spawn.clear_all()
	for e in data.get("ragdolls", []):
		if typeof(e) != TYPE_DICTIONARY:
			continue
		var r = spawn.spawn_ragdoll(Vector3(0, 3, 0), e)
		if r == null:
			continue
		_restore_bodies(r.parts, e.get("parts"))
		r.set_standing(bool(e.get("standing", false)))
	for e in data.get("objects", []):
		if typeof(e) != TYPE_DICTIONARY or not PhysicsObjectScript.DEFS.has(e.get("kind", "")):
			continue
		var o = spawn.spawn_object(str(e["kind"]), Vector3(0, 3, 0))
		if o != null:
			_restore(o, e)
	for e in data.get("vehicles", []):
		if typeof(e) != TYPE_DICTIONARY:
			continue
		var v = spawn.spawn_vehicle(Vector3(0, 3, 0), e)
		if v != null:
			_restore_bodies(v.parts, e.get("parts"))
	message.emit("Загружено")
	return true
