extends Node
class_name GameController

## Mengatur Tab (galeri) dan Esc (tutup galeri / buka-tutup pause).
## Pause hanya diatur di sini, supaya tidak bentrok antar-node.

@export_group("Node References")
@export var analog_camera: AnalogCamera
@export var gallery: PhotoGallery
@export var pause_menu: PauseMenu
@export var gallery_button: BaseButton


func _ready() -> void:
	# Harus tetap memproses input saat tree di-pause.
	process_mode = Node.PROCESS_MODE_ALWAYS

	if gallery != null:
		gallery.gallery_closed.connect(_sync_pause_state)
	if pause_menu != null:
		pause_menu.resume_requested.connect(close_pause)
	if gallery_button != null:
		gallery_button.pressed.connect(toggle_gallery)

	_sync_pause_state()


func _input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key_event := event as InputEventKey
		if gallery != null and key_event.pressed and not key_event.echo and key_event.keycode == KEY_TAB:
			toggle_gallery()
			get_viewport().set_input_as_handled()
			return

	if event.is_action_pressed("ui_cancel"):
		if gallery != null and gallery.visible:
			gallery.request_close()
		elif pause_menu != null and pause_menu.visible:
			close_pause()
		else:
			open_pause()
		get_viewport().set_input_as_handled()


func toggle_gallery() -> void:
	if gallery == null:
		return
	if pause_menu != null and pause_menu.visible:
		return
	if gallery.visible:
		gallery.close_gallery()
	else:
		_cancel_aim()
		gallery.open_gallery()
		_sync_pause_state()


func open_pause() -> void:
	if pause_menu == null:
		return
	_cancel_aim()
	pause_menu.open_menu()
	_sync_pause_state()


func close_pause() -> void:
	if pause_menu == null:
		return
	pause_menu.close_menu()
	_sync_pause_state()


func _cancel_aim() -> void:
	if analog_camera != null:
		analog_camera.cancel_aim()


func _sync_pause_state() -> void:
	var gallery_open: bool = gallery != null and gallery.visible
	var pause_open: bool = pause_menu != null and pause_menu.visible
	var is_paused: bool = gallery_open or pause_open
	get_tree().paused = is_paused
	if analog_camera != null:
		analog_camera.set_input_active(not is_paused)
