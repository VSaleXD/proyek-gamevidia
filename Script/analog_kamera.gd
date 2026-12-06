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

@export_group("Reticle & Cursor")
## Ukuran reticle di layar (1.0 = ukuran asli gambar).
@export var reticle_scale: float = 1.0
## Urutan layer reticle. Harus di atas ViewLayer (2) dan di bawah menu pause (10).
@export var reticle_layer_index: int = 6
## true: kursor sistem disembunyikan sepanjang permainan (reticle jadi kursor).
## false: kursor hanya disembunyikan saat mode bidik (klik kiri ditahan).
@export var hide_cursor_always: bool = true

@export_group("Flash Effect")
@export var flash_peak_alpha: float = 0.85
@export var flash_duration: float = 0.18
@export_range(0.0, 2.0, 0.05, "suffix:s") var capture_delay: float = 0.3

@export_group("Storage")
@export var save_directory: String = "user://photo_memory"
@export var filename_prefix: String = "click_photo"

@export_group("Node References")
@export var reticle_node: Node2D
@export var flash_rect: ColorRect
@export var camera_2d: Camera2D
@export var window_layer: CanvasLayer
@export var viewfinder_layer: CanvasLayer

## Node HUD yang disembunyikan sesaat saat memotret agar tidak ikut tersimpan di foto
## (misalnya buku daftar target).
@export var capture_hidden_nodes: Array[CanvasItem] = []

var _is_aiming: bool = false
var _current_zoom: float = 1.0
var _mouse_pos: Vector2 = Vector2.ZERO
var _is_capturing: bool = false
var _flash_tween: Tween
var _input_active: bool = true
var _reticle_layer: CanvasLayer

# Area foto terakhir dalam koordinat layar (viewport), dipakai PhotoObjectiveManager
# untuk menentukan UFO mana yang benar-benar masuk foto.
var _last_capture_rect: Rect2 = Rect2()
var _last_capture_was_aiming: bool = false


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

	_setup_reticle_layer()
	_update_layer_visibility(false)
	_apply_zoom_visual()
	_ensure_save_dir()
	_update_cursor()


func _exit_tree() -> void:
	# Kembalikan kursor saat keluar dari game (misalnya kembali ke main menu).
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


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
		# Reticle berada di CanvasLayer (koordinat layar), jadi selalu tepat di posisi mouse
		# tanpa terpengaruh zoom atau pergeseran Camera2D.
		reticle_node.position = _mouse_pos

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
	_update_cursor()
	aim_state_changed.emit(_is_aiming, aim_zoom if _is_aiming else normal_zoom)


func _update_layer_visibility(in_viewfinder: bool) -> void:
	if window_layer != null:
		window_layer.visible = not in_viewfinder
	if viewfinder_layer != null:
		viewfinder_layer.visible = in_viewfinder


func cancel_aim() -> void:
	_set_aiming(false)


func get_current_zoom() -> float:
	return _current_zoom


func is_aiming() -> bool:
	return _is_aiming


## Area foto terakhir (koordinat layar/viewport), valid setelah sinyal photo_captured.
## Ini persis area yang dipotong menjadi file .png, sehingga deteksi UFO selalu cocok
## dengan isi foto, baik saat zoom maupun tidak.
func get_last_capture_rect() -> Rect2:
	return _last_capture_rect


## true jika foto terakhir diambil dalam mode viewfinder (layer interior tersembunyi).
func was_last_capture_aiming() -> bool:
	return _last_capture_was_aiming


func _apply_zoom_visual() -> void:
	if reticle_node != null:
		reticle_node.scale = Vector2(reticle_scale, reticle_scale)


func _setup_reticle_layer() -> void:
	if reticle_node == null:
		return

	_reticle_layer = CanvasLayer.new()
	_reticle_layer.name = "ReticleLayer"
	_reticle_layer.layer = reticle_layer_index
	add_child(_reticle_layer)
	reticle_node.reparent(_reticle_layer, false)
	reticle_node.position = _mouse_pos

	# Pastikan gambar crosshair tepat di tengah titik reticle.
	for child in reticle_node.get_children():
		if child is Sprite2D:
			var sprite := child as Sprite2D
			sprite.centered = true
			sprite.position = Vector2.ZERO


## Dipanggil GameController: false saat pause, true saat bermain.
func set_input_active(active: bool) -> void:
	_input_active = active
	if reticle_node != null:
		reticle_node.visible = active
	_update_cursor()


func _update_cursor() -> void:
	var hide_cursor: bool = _input_active and (hide_cursor_always or _is_aiming)
	Input.mouse_mode = Input.MOUSE_MODE_CONFINED_HIDDEN if hide_cursor else Input.MOUSE_MODE_VISIBLE


func take_photo() -> void:
	if _is_capturing:
		return

	_is_capturing = true
	shutter_pressed.emit()
	_play_flash()

	# Foto disimpan setelah flash selesai memudar, supaya cahaya flash tidak ikut masuk ke foto.
	# process_always = false: kalau game di-pause saat menunggu, pengambilan foto ikut menunggu.
	await get_tree().create_timer(capture_delay, false).timeout

	# Sembunyikan overlay viewfinder dan reticle satu frame supaya tidak ikut tersimpan.
	if viewfinder_layer != null:
		viewfinder_layer.visible = false
	if reticle_node != null:
		reticle_node.visible = false

	var previous_states: Dictionary = {}
	for node in capture_hidden_nodes:
		if node != null:
			previous_states[node] = node.visible
			node.visible = false

	await RenderingServer.frame_post_draw

	for node in previous_states:
		if is_instance_valid(node):
			(node as CanvasItem).visible = previous_states[node]

	if viewfinder_layer != null:
		viewfinder_layer.visible = _is_aiming
	if reticle_node != null:
		reticle_node.visible = _input_active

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


## Area foto dalam koordinat layar (viewport). Aturan pemotongan sama seperti sebelumnya:
## mode viewfinder = tengah layar, selain itu = di sekitar kursor, dipotong di tepi layar.
func _compute_capture_rect(vp_size: Vector2) -> Rect2:
	var center: Vector2 = vp_size * 0.5 if _is_aiming else _mouse_pos

	var left: float = clampf(center.x - base_capture_size.x * 0.5, 0.0, maxf(vp_size.x - 1.0, 0.0))
	var top: float = clampf(center.y - base_capture_size.y * 0.5, 0.0, maxf(vp_size.y - 1.0, 0.0))
	var width: float = clampf(base_capture_size.x, 1.0, maxf(vp_size.x - left, 1.0))
	var height: float = clampf(base_capture_size.y, 1.0, maxf(vp_size.y - top, 1.0))

	return Rect2(left, top, width, height)


func _crop_viewfinder_image(source_img: Image) -> Image:
	var vp_size: Vector2 = get_viewport_rect().size

	# Simpan area foto agar PhotoObjectiveManager memakai area yang sama persis.
	var rect: Rect2 = _compute_capture_rect(vp_size)
	_last_capture_rect = rect
	_last_capture_was_aiming = _is_aiming

	var ratio_x: float = float(source_img.get_width()) / maxf(vp_size.x, 1.0)
	var ratio_y: float = float(source_img.get_height()) / maxf(vp_size.y, 1.0)

	var left: int = clampi(int(round(rect.position.x * ratio_x)), 0, source_img.get_width() - 1)
	var top: int = clampi(int(round(rect.position.y * ratio_y)), 0, source_img.get_height() - 1)
	var width: int = clampi(int(round(rect.size.x * ratio_x)), 1, source_img.get_width() - left)
	var height: int = clampi(int(round(rect.size.y * ratio_y)), 1, source_img.get_height() - top)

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
