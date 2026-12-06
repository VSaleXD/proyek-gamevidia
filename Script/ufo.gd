extends Node2D
class_name Ufo

## Satu UFO yang dibuat oleh UfoSpawner lewat kode (tidak butuh scene).
## Hanya menyimpan data (ukuran, warna, tag, radius bidik) dan efek visual.
## Pergerakan diatur oleh UfoSpawner.

## Dipancarkan satu kali saat UFO berhasil difoto.
signal photographed(ufo: Ufo)

const GROUP_NAME: StringName = &"ufo"
const MIN_CAPTURABLE_ALPHA: float = 0.6

# --- Data hasil acak (diisi spawner) ---
var color_id: String = ""
var color_label: String = ""
var size_id: String = "medium"
var size_scale: float = 1.0
var tint: Color = Color.WHITE
## Radius area bidik dalam piksel dunia (sudah memperhitungkan bonus UFO kecil).
var hit_radius: float = 40.0
## Contoh: ["ufo", "small", "merah"]
var tags: PackedStringArray = PackedStringArray()
var was_photographed: bool = false

# --- Data gerak (dipakai spawner) ---
## Posisi di jalur lurus (tanpa goyangan). global_position = path_pos + goyangan tegak lurus.
var path_pos: Vector2 = Vector2.ZERO
var direction: Vector2 = Vector2.LEFT
var speed: float = 100.0
var bob_amplitude: float = 8.0
var bob_frequency: float = 0.4
var bob_phase: float = 0.0
var age: float = 0.0

var _sprite: Sprite2D
var _caught_tween: Tween


## Membangun tampilan. Dipanggil spawner sebelum UFO dimasukkan ke scene tree.
func setup(texture: Texture2D, diameter_px: float, new_tint: Color, tint_shader: Shader) -> void:
	tint = new_tint

	_sprite = Sprite2D.new()
	_sprite.name = "Sprite"
	_sprite.texture = texture
	_sprite.centered = true
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	var tex_w: float = float(maxi(texture.get_width(), 1))
	var s: float = diameter_px / tex_w
	_sprite.scale = Vector2(s, s)

	if tint_shader != null:
		var mat := ShaderMaterial.new()
		mat.shader = tint_shader
		mat.set_shader_parameter("tint", tint)
		_sprite.material = mat
	else:
		# Tanpa shader: warnai seluruh sprite dengan modulate.
		_sprite.modulate = tint

	add_child(_sprite)
	add_to_group(GROUP_NAME)


func has_all_tags(required: PackedStringArray) -> bool:
	for tag in required:
		if not tags.has(tag):
			return false
	return true


## UFO baru yang masih transparan (fade-in/fade-out) belum boleh dihitung sebagai target.
func is_capturable() -> bool:
	return not was_photographed and is_inside_tree() and modulate.a >= MIN_CAPTURABLE_ALPHA


## Dipanggil PhotoObjectiveManager saat UFO ini masuk foto. Aman dipanggil berulang.
func mark_photographed() -> void:
	if was_photographed:
		return
	was_photographed = true
	remove_from_group(GROUP_NAME)
	photographed.emit(self)
	_play_caught_effect()


func _play_caught_effect() -> void:
	if _caught_tween != null and _caught_tween.is_valid():
		_caught_tween.kill()

	modulate.a = 1.0
	_caught_tween = create_tween()
	_caught_tween.set_parallel(true)
	_caught_tween.tween_property(_sprite, "scale", _sprite.scale * 1.4, 0.35) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_caught_tween.tween_property(self, "modulate:a", 0.0, 0.35) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_caught_tween.chain().tween_callback(queue_free)
