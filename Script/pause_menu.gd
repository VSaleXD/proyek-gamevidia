extends Control
class_name PauseMenu

signal resume_requested

@export_file("*.tscn") var main_menu_scene_path: String = "res://Scene/main_menu.tscn"

@export_group("Node References")
@export var continue_button: BaseButton
@export var exit_button: BaseButton


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	if continue_button != null:
		continue_button.pressed.connect(_on_continue_pressed)
	if exit_button != null:
		exit_button.pressed.connect(_on_exit_pressed)


func open_menu() -> void:
	visible = true


func close_menu() -> void:
	visible = false


func _on_continue_pressed() -> void:
	resume_requested.emit()


func _on_exit_pressed() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file(main_menu_scene_path)
