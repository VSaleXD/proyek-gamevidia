extends Node
class_name SoundManager

@export_group("References")
@export var analog_camera: AnalogCamera
@export var objective_manager: PhotoObjectiveManager

@export_group("Streams")
@export var shutter_sfx: AudioStream
@export var film_advance_sfx: AudioStream
@export var objective_completed_sfx: AudioStream
@export var ambient_stream: AudioStream

@export_group("Mix")
@export_range(-40.0, 6.0, 0.5) var sfx_volume_db: float = 0.0
@export_range(-40.0, 6.0, 0.5) var ambient_volume_db: float = -8.0
@export_range(0.0, 0.3, 0.01) var shutter_pitch_variation: float = 0.06
@export var film_advance_delay: float = 0.35

var _shutter_player: AudioStreamPlayer
var _film_player: AudioStreamPlayer
var _objective_player: AudioStreamPlayer
var _ambient_player: AudioStreamPlayer


func _ready() -> void:
	_shutter_player = _make_player(shutter_sfx, sfx_volume_db)
	_film_player = _make_player(film_advance_sfx, sfx_volume_db)
	_objective_player = _make_player(objective_completed_sfx, sfx_volume_db)
	_ambient_player = _make_player(ambient_stream, ambient_volume_db)

	_enable_loop(ambient_stream)
	if ambient_stream != null:
		_ambient_player.play()

	if analog_camera != null:
		analog_camera.shutter_pressed.connect(_on_shutter_pressed)
	if objective_manager != null:
		objective_manager.objective_updated.connect(_on_objective_updated)


func _make_player(stream: AudioStream, volume_db: float) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.volume_db = volume_db
	add_child(player)
	return player


func _enable_loop(stream: AudioStream) -> void:
	if stream is AudioStreamMP3:
		(stream as AudioStreamMP3).loop = true
	elif stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = true


func _on_shutter_pressed() -> void:
	if shutter_sfx != null:
		_shutter_player.pitch_scale = 1.0 + randf_range(-shutter_pitch_variation, shutter_pitch_variation)
		_shutter_player.play()

	if film_advance_sfx != null:
		await get_tree().create_timer(film_advance_delay).timeout
		_film_player.play()


func _on_objective_updated(_target_id: String, current_count: int, required_count: int) -> void:
	if current_count >= required_count and objective_completed_sfx != null:
		_objective_player.play()
