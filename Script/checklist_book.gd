extends TextureRect
class_name ChecklistBook

## Buku daftar target foto di pojok kiri atas.
## Disembunyikan saat mode bidik aktif supaya tidak menutupi pemandangan.

@export var analog_camera: AnalogCamera


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if analog_camera != null:
		analog_camera.aim_state_changed.connect(_on_aim_state_changed)


func _on_aim_state_changed(is_aiming: bool, _current_zoom: float) -> void:
	visible = not is_aiming
