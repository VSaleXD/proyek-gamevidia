extends Control
class_name MainMenu

@export_file("*.tscn") var game_scene_path: String = "res://Scene/game.tscn"

@export_group("Node References")
@export var play_button: BaseButton
@export var continue_button: BaseButton
@export var gallery_button: BaseButton
@export var exit_button: BaseButton
@export var gallery: PhotoGallery


func _ready() -> void:
	get_tree().paused = false
	if play_button != null:
		play_button.pressed.connect(_on_start_pressed)
	if continue_button != null:
		continue_button.pressed.connect(_on_start_pressed)
	if gallery_button != null:
		gallery_button.pressed.connect(_on_gallery_pressed)
	if exit_button != null:
		exit_button.pressed.connect(_on_exit_pressed)


func _input(event: InputEvent) -> void:
	# Esc menutup tampilan detail dulu, lalu galeri.
	if event.is_action_pressed("ui_cancel") and gallery != null and gallery.visible:
		gallery.request_close()
		get_viewport().set_input_as_handled()


func _on_start_pressed() -> void:
	get_tree().change_scene_to_file(game_scene_path)


func _on_gallery_pressed() -> void:
	if gallery != null:
		gallery.open_gallery()


func _on_exit_pressed() -> void:
	get_tree().quit()
