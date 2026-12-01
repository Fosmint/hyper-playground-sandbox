extends Node
## Настройки качества: лимит FPS, масштаб 3D, сглаживание.

const FPS_OPTIONS := [60, 30]
const SCALES := [1.0, 0.75, 0.5]

var _fps_i := 0
var _scale_i := 0
var _msaa := false


func _ready() -> void:
	Engine.max_fps = FPS_OPTIONS[_fps_i]


func fps_text() -> String:
	return "FPS: %d" % FPS_OPTIONS[_fps_i]


func scale_text() -> String:
	return "Разреш.: %d%%" % int(SCALES[_scale_i] * 100.0)


func msaa_text() -> String:
	return "Сглаж.: " + ("вкл" if _msaa else "выкл")


func cycle_fps() -> String:
	_fps_i = (_fps_i + 1) % FPS_OPTIONS.size()
	Engine.max_fps = FPS_OPTIONS[_fps_i]
	return fps_text()


func cycle_scale() -> String:
	_scale_i = (_scale_i + 1) % SCALES.size()
	get_viewport().scaling_3d_scale = SCALES[_scale_i]
	return scale_text()


func toggle_msaa() -> String:
	_msaa = not _msaa
	get_viewport().msaa_3d = Viewport.MSAA_2X if _msaa else Viewport.MSAA_DISABLED
	return msaa_text()
