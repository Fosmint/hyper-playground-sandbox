extends RigidBody3D
## Универсальный физический предмет. Тип задаётся полем kind до add_child.

const Palette := preload("res://scripts/core/palette.gd")

const DEFS := {
	"box": {"label": "Куб", "shape": "box", "size": Vector3(0.5, 0.5, 0.5), "mass": 4.0, "friction": 0.8, "bounce": 0.1, "color": Color(0.85, 0.58, 0.38)},
	"sphere": {"label": "Шар", "shape": "sphere", "size": Vector3(0.3, 0, 0), "mass": 3.0, "friction": 0.6, "bounce": 0.3, "color": Color(0.45, 0.65, 0.85)},
	"cylinder": {"label": "Цилиндр", "shape": "cylinder", "size": Vector3(0.25, 0.6, 0), "mass": 3.0, "friction": 0.7, "bounce": 0.1, "color": Color(0.6, 0.78, 0.55)},
	"plank": {"label": "Доска", "shape": "box", "size": Vector3(1.6, 0.12, 0.4), "mass": 3.0, "friction": 0.8, "bounce": 0.05, "color": Color(0.78, 0.7, 0.52)},
	"heavy": {"label": "Гиря", "shape": "sphere", "size": Vector3(0.35, 0, 0), "mass": 30.0, "friction": 0.7, "bounce": 0.0, "color": Color(0.3, 0.32, 0.36)},
	"barrel": {"label": "Бочка", "shape": "cylinder", "size": Vector3(0.3, 0.9, 0), "mass": 8.0, "friction": 0.7, "bounce": 0.05, "color": Color(0.7, 0.4, 0.3)},
	"domino": {"label": "Домино", "shape": "box", "size": Vector3(0.12, 0.6, 0.3), "mass": 1.0, "friction": 0.6, "bounce": 0.0, "color": Color(0.9, 0.9, 0.85)},
	"cannon": {"label": "Снаряд", "hidden": true, "shape": "sphere", "size": Vector3(0.25, 0, 0), "mass": 12.0, "friction": 0.5, "bounce": 0.1, "color": Color(0.7, 0.25, 0.25)},
	"pistol": {"label": "Пистолет", "hidden": true, "shape": "box", "size": Vector3(0.05, 0.22, 0.14), "mass": 0.9, "friction": 0.7, "bounce": 0.05, "color": Color(0.20, 0.20, 0.24)},
	"crate": {"label": "Ящик", "shape": "box", "size": Vector3(0.9, 0.9, 0.9), "mass": 14.0, "friction": 0.8, "bounce": 0.05, "color": Color(0.78, 0.58, 0.36)},
	"log": {"label": "Бревно", "shape": "cylinder", "size": Vector3(0.2, 1.4, 0), "mass": 10.0, "friction": 0.8, "bounce": 0.05, "lie": true, "color": Color(0.55, 0.40, 0.30)},
	"ball": {"label": "Мяч", "shape": "sphere", "size": Vector3(0.22, 0, 0), "mass": 0.6, "friction": 0.5, "bounce": 0.85, "color": Color(0.9, 0.45, 0.45)},
}

@export var kind := "box"


func _ready() -> void:
	var def: Dictionary = DEFS.get(kind, DEFS["box"])
	var size: Vector3 = def["size"]
	var cs := CollisionShape3D.new()
	var mi := MeshInstance3D.new()
	match def["shape"]:
		"box":
			var sh := BoxShape3D.new()
			sh.size = size
			cs.shape = sh
			var m := BoxMesh.new()
			m.size = size
			mi.mesh = m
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
			continuous_cd = true
		"cylinder":
			var sh := CylinderShape3D.new()
			sh.radius = size.x
			sh.height = size.y
			cs.shape = sh
			var m := CylinderMesh.new()
			m.top_radius = size.x
			m.bottom_radius = size.x
			m.height = size.y
			m.radial_segments = 12
			m.rings = 1
			mi.mesh = m
	mi.material_override = Palette.flat(def["color"])
	if def.get("lie", false):
		cs.rotation.z = PI * 0.5
		mi.rotation.z = PI * 0.5
	add_child(cs)
	add_child(mi)

	mass = def["mass"]
	var pm := PhysicsMaterial.new()
	pm.friction = def["friction"]
	pm.bounce = def["bounce"]
	physics_material_override = pm
	linear_damp = 0.05
	angular_damp = 0.5
	collision_layer = 4
	collision_mask = 1 | 2 | 4
	add_to_group("grabbable")
