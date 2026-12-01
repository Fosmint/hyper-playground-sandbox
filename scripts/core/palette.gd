extends RefCounted
## Палитра в стиле low-poly (по референсу HyperBox) и кэш плоских материалов.

const GRASS := Color(0.56, 0.63, 0.34)
const GRASS_LINE := Color(0.48, 0.55, 0.29)
const WALL := Color(0.63, 0.33, 0.31)
const PLATFORM := Color(0.80, 0.62, 0.42)
const RAMP := Color(0.72, 0.54, 0.38)
const STEP := Color(0.36, 0.40, 0.62)
const SKY := Color(0.80, 0.78, 0.80)
const SUN := Color(1.0, 0.94, 0.84)
const AMBIENT := Color(0.82, 0.80, 0.82)
const SHOE := Color(0.22, 0.22, 0.26)
const DARK := Color(0.12, 0.12, 0.14)
const TIRE := Color(0.18, 0.18, 0.20)
const CABIN := Color(0.78, 0.84, 0.90)
const LIGHT := Color(0.95, 0.90, 0.70)

const SKINS := [Color(0.93, 0.78, 0.65), Color(0.80, 0.60, 0.46), Color(0.55, 0.38, 0.28)]
const SHIRTS := [
	Color(0.36, 0.45, 0.78), Color(0.78, 0.36, 0.34), Color(0.88, 0.70, 0.30),
	Color(0.38, 0.65, 0.48), Color(0.62, 0.42, 0.72), Color(0.85, 0.85, 0.82),
]
const PANTS := [
	Color(0.24, 0.26, 0.48), Color(0.30, 0.30, 0.34), Color(0.50, 0.40, 0.30),
	Color(0.36, 0.22, 0.46),
]

static var _cache := {}


static func flat(c: Color) -> StandardMaterial3D:
	var key := c.to_html(true)
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 1.0
	m.metallic = 0.0
	_cache[key] = m
	return m


static func random_skin() -> Color:
	return SKINS[randi() % SKINS.size()]


static func random_shirt() -> Color:
	return SHIRTS[randi() % SHIRTS.size()]


static func random_pants() -> Color:
	return PANTS[randi() % PANTS.size()]
