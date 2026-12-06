extends TextureButton
class_name PhotoSlot

signal slot_selected(slot: PhotoSlot)

@export var frame_sheet: Texture2D
@export var photo_rect: TextureRect

var file_path: String = ""
var photo_texture: Texture2D
var _normal_atlas: AtlasTexture
var _selected_atlas: AtlasTexture
var _is_selected: bool = false


func _ready() -> void:
	_setup_atlases()
	pressed.connect(_on_pressed)
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)
	_refresh_frame()


func _setup_atlases() -> void:
	if frame_sheet == null:
		return

	var total_w: int = frame_sheet.get_width()
	var total_h: int = frame_sheet.get_height()
	var half_w: int = int(total_w / 2.0)

	# Kiri: bingkai polaroid normal
	_normal_atlas = AtlasTexture.new()
	_normal_atlas.atlas = frame_sheet
	_normal_atlas.region = Rect2(0, 0, half_w, total_h)

	# Kanan: bingkai polaroid dengan sudut merah (selected/hover)
	_selected_atlas = AtlasTexture.new()
	_selected_atlas.atlas = frame_sheet
	_selected_atlas.region = Rect2(half_w, 0, total_w - half_w, total_h)


func setup(path: String, tex: Texture2D) -> void:
	file_path = path
	photo_texture = tex
	if photo_rect != null:
		photo_rect.texture = tex


func set_selected(selected: bool) -> void:
	_is_selected = selected
	_refresh_frame()


func _refresh_frame() -> void:
	if _normal_atlas == null or _selected_atlas == null:
		return
	texture_normal = _selected_atlas if _is_selected else _normal_atlas


func _on_pressed() -> void:
	slot_selected.emit(self)


func _on_mouse_entered() -> void:
	if _selected_atlas != null:
		texture_normal = _selected_atlas


func _on_mouse_exited() -> void:
	_refresh_frame()
