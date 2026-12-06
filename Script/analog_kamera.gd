extends Node2D
class_name AnalogCamera

signal photo_captured(captured_image: Image, file_path: String)
signal shutter_pressed
signal aim_state_changed(is_aiming: bool, current_zoom: float)

@export_group("Viewfinder Aim & Zoom")
@export var aim_follow_speed: float = 16.0
@export var normal_zoom: float = 1.0
@export var aim_zoom: float = 1.75
@export var zoom_interp_speed: float = 18.0
@export var pan_range: Vector2 = Vector2(220.0, 120.0)
@export var base_capture_size: Vector2 = Vector2(760, 480)
@export var toggle_aim_mode: bool = false

@export_group("Flash Effect")
@export var flash_peak_alpha: float = 0.85
@export var flash_duration: float = 0.18

@export_group("Storage")
@export var save_directory: String = "user://photo_memory"
@export var filename_prefix: String = "click_photo"

@export_group("Node References")
@export var reticle_node: Node2D
@export var flash_rect: ColorRect
@export var camera_2d: Camera2D
@export var window_layer: CanvasLayer
@export var viewfinder_layer: CanvasLayer

var _is_aiming: bool = false
var _current_zoom: float = 1.0
var _mouse_pos: Vector2 = Vector2.ZERO
var _is_capturing: bool = false
var _flash_tween: Tween


func _ready() -> void:
	var vp_size: Vector2 = get_viewport_rect().size
	_mouse_pos = vp_size * 0.5
	global_position = _mouse_pos
	_current_zoom = normal_zoom

	if flash_rect != null:
		flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var c: Color = flash_rect.color
		c.a = 0.0
		flash_rect.color = c

	_update_layer_visibility(false)
	_apply_zoom_visual()
	_ensure_save_dir()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if toggle_aim_mode:
				if event.pressed:
					_set_aiming(not _is_aiming)
			else:
				_set_aiming(event.pressed)
		elif event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			take_photo()


func _process(delta: float) -> void:
	var vp_size: Vector2 = get_viewport_rect().size
	var raw_mouse: Vector2 = get_viewport().get_mouse_position()
	_mouse_pos = Vector2(
		clampf(raw_mouse.x, 0.0, vp_size.x),
		clampf(raw_mouse.y, 0.0, vp_size.y)
	)

	var target_zoom: float = aim_zoom if _is_aiming else normal_zoom
	var zoom_weight: float = 1.0 - exp(-zoom_interp_speed * delta)
	_current_zoom = lerpf(_current_zoom, target_zoom, zoom_weight)
	_apply_zoom_visual()

	if reticle_node != null:
		reticle_node.global_position = _mouse_pos

	# Saat mode viewfinder aktif, geser kamera mengikuti arah mouse secara proporsional
	var screen_center: Vector2 = vp_size * 0.5
	var normalized_mouse: Vector2 = (_mouse_pos - screen_center) / Vector2(maxf(screen_center.x, 1.0), maxf(screen_center.y, 1.0))
	var aim_factor: float = clampf((_current_zoom - normal_zoom) / maxf(aim_zoom - normal_zoom, 0.01), 0.0, 1.0)
	var desired_camera_pos: Vector2 = screen_center + (normalized_mouse * pan_range * aim_factor)

	var pos_weight: float = 1.0 - exp(-aim_follow_speed * delta)
	global_position = global_position.lerp(desired_camera_pos, pos_weight)

	if camera_2d != null:
		camera_2d.global_position = global_position
		camera_2d.zoom = Vector2(_current_zoom, _current_zoom)


func _set_aiming(active: bool) -> void:
	if _is_aiming == active:
		return
	_is_aiming = active
	_update_layer_visibility(_is_aiming)
	aim_state_changed.emit(_is_aiming, aim_zoom if _is_aiming else normal_zoom)


func _update_layer_visibility(in_viewfinder: bool) -> void:
	if window_layer != null:
		window_layer.visible = not in_viewfinder
	if viewfinder_layer != null:
		viewfinder_layer.visible = in_viewfinder


func get_current_zoom() -> float:
	return _current_zoom


func _apply_zoom_visual() -> void:
	if reticle_node != null:
		var visual_scale: float = 1.0 / maxf(_current_zoom, 0.1)
		reticle_node.scale = Vector2(visual_scale, visual_scale)


func take_photo() -> void:
	if _is_capturing:
		return

	_is_capturing = true
	shutter_pressed.emit()
	_play_flash()

	await RenderingServer.frame_post_draw

	var vp_tex: ViewportTexture = get_viewport().get_texture()
	var full_img: Image = vp_tex.get_image()
	if full_img == null or full_img.is_empty():
		_is_capturing = false
		return

	var cropped_img: Image = _crop_viewfinder_image(full_img)
	var saved_path: String = _save_image_png(cropped_img)

	if saved_path != "":
		photo_captured.emit(cropped_img, saved_path)

	_is_capturing = false


func _crop_viewfinder_image(source_img: Image) -> Image:
	var vp_size: Vector2 = get_viewport_rect().size
	var img_size := Vector2(source_img.get_width(), source_img.get_height())

	var ratio_x: float = img_size.x / maxf(vp_size.x, 1.0)
	var ratio_y: float = img_size.y / maxf(vp_size.y, 1.0)

	# Jika sedang dalam mode viewfinder, potong area tengah layar sesuai ukuran viewfinder
	var capture_center: Vector2 = vp_size * 0.5 if _is_aiming else _mouse_pos
	var capture_w: float = base_capture_size.x * ratio_x
	var capture_h: float = base_capture_size.y * ratio_y

	var center_x: float = capture_center.x * ratio_x
	var center_y: float = capture_center.y * ratio_y

	var left: int = clampi(int(round(center_x - capture_w * 0.5)), 0, source_img.get_width() - 1)
	var top: int = clampi(int(round(center_y - capture_h * 0.5)), 0, source_img.get_height() - 1)
	var width: int = clampi(int(round(capture_w)), 1, source_img.get_width() - left)
	var height: int = clampi(int(round(capture_h)), 1, source_img.get_height() - top)

	return source_img.get_region(Rect2i(left, top, width, height))


func _play_flash() -> void:
	if flash_rect == null:
		return

	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()

	var color_peak: Color = flash_rect.color
	color_peak.a = flash_peak_alpha
	flash_rect.color = color_peak

	var color_end: Color = flash_rect.color
	color_end.a = 0.0

	_flash_tween = create_tween()
	_flash_tween.tween_property(flash_rect, "color", color_end, flash_duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _ensure_save_dir() -> void:
	if not DirAccess.dir_exists_absolute(save_directory):
		DirAccess.make_dir_recursive_absolute(save_directory)


func _save_image_png(img: Image) -> String:
	_ensure_save_dir()
	var ticks: int = Time.get_ticks_msec()
	var unix_time: int = int(Time.get_unix_time_from_system())
	var file_path: String = "%s/%s_%d_%d.png" % [save_directory, filename_prefix, unix_time, ticks]

	var err: Error = img.save_png(file_path)
	if err != OK:
		push_warning("Gagal menyimpan foto ke: %s (Error code: %d)" % [file_path, err])
		return ""

	return file_path
