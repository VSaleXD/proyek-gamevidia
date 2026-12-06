extends Parallax2D
class_name ParallaxLoop

## Membuat satu layer parallax berulang tanpa putus (looping).
## Pasang di node Parallax2D (Langit, Gunung, Kota, Track) yang punya satu child Sprite2D.

## Aktifkan untuk gambar yang sisi kiri dan kanannya TIDAK menyambung (Kota, Track).
## Setiap tile kedua dicerminkan, sehingga sambungannya selalu mulus.
@export var mirror_alternate: bool = false

## Jumlah salinan di kiri dan kanan. Naikkan jika terlihat celah kosong di tepi layar.
@export_range(1, 6) var extra_tiles: int = 3

## Kosongkan agar otomatis memakai Sprite2D pertama di dalam node ini.
@export var sprite: Sprite2D


func _ready() -> void:
	if sprite == null:
		for child in get_children():
			if child is Sprite2D:
				sprite = child as Sprite2D
				break

	if sprite == null or sprite.texture == null:
		push_warning("ParallaxLoop '%s': tidak ada Sprite2D bertekstur." % name)
		return

	var tile_width: float = sprite.texture.get_width() * absf(sprite.scale.x)

	if mirror_alternate:
		var twin := sprite.duplicate() as Sprite2D
		twin.name = "SpriteMirror"
		twin.flip_h = not sprite.flip_h
		twin.position.x = sprite.position.x + tile_width
		add_child(twin)
		repeat_size = Vector2(tile_width * 2.0, 0.0)
	else:
		repeat_size = Vector2(tile_width, 0.0)

	repeat_times = extra_tiles
