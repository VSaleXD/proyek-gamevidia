extends Control
class_name PhotoGallery

signal gallery_closed

@export_group("Storage & Assets")
@export var save_directory: String = "user://photo_memory"
@export var slot_scene: PackedScene
@export var frame_sheet: Texture2D
@export var items_per_page: int = 4

@export_group("UI References")
@export var left_page_grid: GridContainer
@export var preview_frame: TextureRect
@export var preview_photo: TextureRect
@export var info_label: Label
@export var prev_button: BaseButton
@export var next_button: BaseButton
@export var delete_button: BaseButton
@export var close_button: BaseButton

@export_group("Detail View")
@export var zoom_button: BaseButton
@export var detail_view: Control
@export var detail_photo: TextureRect

var _photo_paths: Array[String] = []
var _current_page: int = 0
var _selected_path: String = ""
var _slots: Array[PhotoSlot] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if prev_button != null:
		prev_button.pressed.connect(_on_prev_pressed)
	if next_button != null:
		next_button.pressed.connect(_on_next_pressed)
	if delete_button != null:
		delete_button.pressed.connect(_on_delete_pressed)
	if close_button != null:
		close_button.pressed.connect(close_gallery)
	if zoom_button != null:
		zoom_button.pressed.connect(open_detail)
	if preview_frame != null:
		preview_frame.gui_input.connect(_on_preview_gui_input)
	if detail_view != null:
		detail_view.visible = false
		detail_view.gui_input.connect(_on_detail_gui_input)

	_setup_preview_frame_atlas()
	if visible:
		open_gallery()


func open_gallery() -> void:
	close_detail()
	visible = true
	_scan_photos()
	_current_page = 0
	_render_page()


func close_gallery() -> void:
	close_detail()
	visible = false
	gallery_closed.emit()


# Dipanggil saat Esc: tutup tampilan detail dulu, baru galeri.
func request_close() -> void:
	if detail_view != null and detail_view.visible:
		close_detail()
	else:
		close_gallery()


func open_detail() -> void:
	if detail_view == null or detail_photo == null:
		return
	if _selected_path == "" or preview_photo == null or preview_photo.texture == null:
		return
	detail_photo.texture = preview_photo.texture
	detail_view.visible = true


func close_detail() -> void:
	if detail_view != null:
		detail_view.visible = false


func _on_preview_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			open_detail()


func _on_detail_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed:
			close_detail()


func _setup_preview_frame_atlas() -> void:
	if preview_frame == null or frame_sheet == null:
		return
	var half_w: int = int(frame_sheet.get_width() / 2.0)
	var atlas := AtlasTexture.new()
	atlas.atlas = frame_sheet
	atlas.region = Rect2(0, 0, half_w, frame_sheet.get_height())
	preview_frame.texture = atlas


func _scan_photos() -> void:
	_photo_paths.clear()
	if not DirAccess.dir_exists_absolute(save_directory):
		return

	var dir := DirAccess.open(save_directory)
	if dir == null:
		return

	dir.list_dir_begin()
	var file_name: String = dir.get_next()
	while file_name != "":
		if not dir.current_is_dir() and file_name.to_lower().ends_with(".png"):
			_photo_paths.append("%s/%s" % [save_directory, file_name])
		file_name = dir.get_next()
	dir.list_dir_end()

	# Urutkan terbaru di paling atas
	_photo_paths.sort()
	_photo_paths.reverse()


func _render_page() -> void:
	if left_page_grid == null:
		return

	for child in left_page_grid.get_children():
		child.queue_free()
	_slots.clear()

	var total_photos: int = _photo_paths.size()
	var total_pages: int = maxi(1, ceili(float(total_photos) / float(items_per_page)))
	_current_page = clampi(_current_page, 0, total_pages - 1)

	if prev_button != null:
		prev_button.disabled = (_current_page <= 0)
	if next_button != null:
		next_button.disabled = (_current_page >= total_pages - 1)

	if total_photos == 0:
		_clear_preview("Belum ada foto tersimpan")
		return

	var start_idx: int = _current_page * items_per_page
	var end_idx: int = mini(start_idx + items_per_page, total_photos)

	for i in range(start_idx, end_idx):
		var path: String = _photo_paths[i]
		var tex: Texture2D = _load_texture_from_disk(path)
		if tex == null or slot_scene == null:
			continue

		var slot := slot_scene.instantiate() as PhotoSlot
		slot.frame_sheet = frame_sheet
		left_page_grid.add_child(slot)
		slot.setup(path, tex)
		slot.slot_selected.connect(_on_slot_selected)
		_slots.append(slot)

	if _slots.size() > 0:
		_on_slot_selected(_slots[0])


func _load_texture_from_disk(path: String) -> Texture2D:
	var img := Image.new()
	var err: Error = img.load(path)
	if err != OK:
		return null
	return ImageTexture.create_from_image(img)


func _on_slot_selected(selected_slot: PhotoSlot) -> void:
	_selected_path = selected_slot.file_path
	for s in _slots:
		s.set_selected(s == selected_slot)

	if preview_photo != null:
		preview_photo.texture = selected_slot.photo_texture
	if delete_button != null:
		delete_button.disabled = false
	if zoom_button != null:
		zoom_button.disabled = false
	if info_label != null:
		var idx: int = _photo_paths.find(_selected_path)
		info_label.text = "Memori #%d\n%s" % [idx + 1, _selected_path.get_file()]


func _clear_preview(message: String) -> void:
	_selected_path = ""
	if preview_photo != null:
		preview_photo.texture = null
	if delete_button != null:
		delete_button.disabled = true
	if zoom_button != null:
		zoom_button.disabled = true
	if info_label != null:
		info_label.text = message


func _on_prev_pressed() -> void:
	if _current_page > 0:
		_current_page -= 1
		_render_page()


func _on_next_pressed() -> void:
	_current_page += 1
	_render_page()


func _on_delete_pressed() -> void:
	if _selected_path == "":
		return
	if FileAccess.file_exists(_selected_path):
		DirAccess.remove_absolute(_selected_path)
	_scan_photos()
	_render_page()
