extends Node2D
class_name SceneryScroller

@export var base_speed: float = 120.0
@export var is_moving: bool = true

@export_group("Parallax Speed Multipliers")
@export var sky_speed_scale: float = 0.15
@export var mountain_speed_scale: float = 0.35
@export var city_speed_scale: float = 0.75
@export var track_speed_scale: float = 1.25

@export_group("Optional Layer Nodes")
@export var sky_layer: Parallax2D
@export var mountain_layer: Parallax2D
@export var city_layer: Parallax2D
@export var track_layer: Parallax2D
@export var landmarks_container: Node2D


func _process(delta: float) -> void:
	if not is_moving:
		return

	var move_step: float = base_speed * delta

	# Parallax2D di Godot 4: menggeser scroll_offset ke kiri (-X)
	if sky_layer != null:
		sky_layer.scroll_offset.x -= move_step * sky_speed_scale
	if mountain_layer != null:
		mountain_layer.scroll_offset.x -= move_step * mountain_speed_scale
	if city_layer != null:
		city_layer.scroll_offset.x -= move_step * city_speed_scale
	if track_layer != null:
		track_layer.scroll_offset.x -= move_step * track_speed_scale

	# Jika ada node landmark/objek di dalam Landmarks, gerakkan juga ke kiri (-X)
	if landmarks_container != null:
		for child in landmarks_container.get_children():
			if child is Node2D:
				child.position.x -= move_step * city_speed_scale
