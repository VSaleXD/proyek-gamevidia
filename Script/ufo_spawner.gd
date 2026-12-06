extends Node2D
class_name UfoSpawner

## Memunculkan UFO secara acak (posisi, ukuran, warna). UFO terbang lurus melintasi
## layar dari sisi mana saja (kanan, kiri, atas, bawah) menuju area jendela, sambil
## melayang naik-turun, lalu dihapus setelah keluar layar atau saat terfoto.
##
## Pasang sebagai anak dari node "Pemandagan" (posisi 0,0) supaya UFO berada di dunia 2D
## dan ikut zoom/geser Camera2D saat mode viewfinder. Semua koordinat export di bawah
## adalah koordinat dunia (= koordinat layar 1280x720 saat zoom 1).

signal ufo_spawned(ufo: Ufo)
## was_photographed = true jika UFO hilang karena difoto, false jika sudah lewat.
signal ufo_removed(ufo: Ufo, was_photographed: bool)

const SIZE_SMALL: String = "small"
const SIZE_MEDIUM: String = "medium"
const SIZE_LARGE: String = "large"

const EDGE_RIGHT: int = 0
const EDGE_LEFT: int = 1
const EDGE_TOP: int = 2
const EDGE_BOTTOM: int = 3

@export_group("References")
## Dipakai agar UFO ikut terbawa scroll pemandangan. Boleh kosong.
@export var scenery_scroller: SceneryScroller
## Isi dengan ufo.png. Tambahkan ball.png jika ingin variasi bentuk.
@export var ufo_textures: Array[Texture2D] = []
## Isi dengan Shader/ufo_tint.gdshader. Kosong = warna lewat modulate biasa.
@export var tint_shader: Shader

@export_group("Flight Path")
## Seluruh area layar. UFO muncul di luar batas ini lalu terbang masuk.
@export var screen_rect: Rect2 = Rect2(0.0, 0.0, 1280.0, 720.0)
## Seberapa jauh di luar layar UFO muncul/dihapus (piksel).
@export var offscreen_margin: float = 140.0
## Area (bagian langit di jendela) yang akan dilewati UFO. Tiap UFO menargetkan satu titik acak di sini.
@export var fly_area: Rect2 = Rect2(300.0, 130.0, 700.0, 300.0)
@export var from_right: bool = true
@export var from_left: bool = true
@export var from_top: bool = true
@export var from_bottom: bool = true
## Kecepatan terbang sendiri (piksel/detik).
@export var speed_range: Vector2 = Vector2(90.0, 190.0)
## Seberapa kuat UFO terbawa scroll pemandangan ke kiri (0 = tidak, 1 = sama dengan kota).
@export_range(0.0, 1.5, 0.05) var scroll_follow_factor: float = 0.3
## Batas umur agar UFO yang tersangkut tidak menumpuk.
@export var max_lifetime: float = 45.0
@export var fade_in_time: float = 0.4
## Jarak bebas minimal ke UFO lain saat memilih titik muncul (piksel).
@export var min_spawn_clearance: float = 60.0

@export_group("Floating (melayang)")
@export var bob_amplitude_range: Vector2 = Vector2(5.0, 14.0)
## Hz (siklus naik-turun per detik).
@export var bob_frequency_range: Vector2 = Vector2(0.25, 0.6)

@export_group("Population")
@export_range(0, 12) var min_active_ufos: int = 2
@export_range(1, 12) var max_active_ufos: int = 4
## Selang acak antar spawn (detik) saat populasi sudah cukup.
@export var spawn_interval_range: Vector2 = Vector2(2.0, 4.5)
## Jeda spawn pengganti saat jumlah UFO di bawah minimum.
@export var respawn_delay: float = 0.8
## UFO awal langsung berada di tengah perjalanan agar layar tidak kosong saat mulai.
@export var prewarm_on_ready: bool = true

@export_group("Random Size")
@export var size_scale_range: Vector2 = Vector2(0.65, 1.6)
## Diameter UFO pada skala 1.0 (piksel dunia). ufo.png 450px -> 100px = 2px per piksel seni.
@export var base_diameter: float = 100.0

@export_group("Hit Radius")
## Persentase radius visual yang dihitung sebagai area bidik.
@export_range(0.5, 1.2, 0.05) var hit_radius_factor: float = 0.9
## Tambahan radius untuk UFO terkecil (0.35 = +35%). UFO terbesar tanpa bonus.
@export_range(0.0, 1.0, 0.05) var small_hit_bonus: float = 0.35
@export var min_hit_radius: float = 34.0

@export_group("Random Color")
## Kosongkan kedua array agar memakai palet bawaan (pastel/neon retro).
## Jika diisi, nama dan warna harus sama panjang.
@export var palette_names: PackedStringArray = PackedStringArray()
@export var palette_colors: PackedColorArray = PackedColorArray()

@export_group("Objective-Aware Spawn")
## Peluang memilih warna/ukuran yang sedang dibutuhkan objective.
@export_range(0.0, 1.0, 0.05) var wanted_bias: float = 0.4

@export_group("Debug")
## 0 = acak tiap kali main. Isi angka lain untuk hasil yang bisa diulang.
@export var random_seed: int = 0

var _rng := RandomNumberGenerator.new()
var _ufos: Array[Ufo] = []
var _spawn_cooldown: float = 0.0
var _wanted_colors: PackedStringArray = PackedStringArray()
var _wanted_sizes: PackedStringArray = PackedStringArray()
var _warned_no_texture: bool = false


func _ready() -> void:
	if random_seed != 0:
		_rng.seed = random_seed
	else:
		_rng.randomize()

	_ensure_palette()
	max_active_ufos = maxi(max_active_ufos, 1)
	min_active_ufos = mini(min_active_ufos, max_active_ufos)

	if prewarm_on_ready:
		for i in min_active_ufos:
			_spawn_ufo(true)
	_spawn_cooldown = _next_cooldown()


func _process(delta: float) -> void:
	_update_ufos(delta)
	_update_spawning(delta)


# ----------------------------------------------------------------------------------------
# API publik
# ----------------------------------------------------------------------------------------

func get_active_count() -> int:
	return _ufos.size()


## Dipanggil PhotoObjectiveManager: warna/ukuran yang masih dibutuhkan objective.
## Spawner akan lebih sering memilih nilai ini (sesuai wanted_bias).
func set_wanted(colors: PackedStringArray, sizes: PackedStringArray) -> void:
	_wanted_colors = colors
	_wanted_sizes = sizes


## Paksa munculkan satu UFO sekarang (mis. untuk uji coba).
func spawn_now() -> Ufo:
	return _spawn_ufo(false)


func clear_all() -> void:
	for ufo in _ufos:
		if is_instance_valid(ufo):
			ufo.queue_free()
	_ufos.clear()


# ----------------------------------------------------------------------------------------
# Spawn
# ----------------------------------------------------------------------------------------

func _update_spawning(delta: float) -> void:
	_spawn_cooldown -= delta
	if _spawn_cooldown > 0.0:
		return

	if _ufos.size() < max_active_ufos:
		_spawn_ufo(false)
	_spawn_cooldown = _next_cooldown()


func _next_cooldown() -> float:
	if _ufos.size() < min_active_ufos:
		return respawn_delay
	return _rng.randf_range(spawn_interval_range.x, maxf(spawn_interval_range.y, spawn_interval_range.x))


func _spawn_ufo(prewarm: bool) -> Ufo:
	if ufo_textures.is_empty():
		if not _warned_no_texture:
			push_warning("UfoSpawner '%s': ufo_textures kosong. Isi dengan ufo.png di Inspector." % name)
			_warned_no_texture = true
		return null

	var texture: Texture2D = ufo_textures[_rng.randi_range(0, ufo_textures.size() - 1)]
	if texture == null:
		return null

	# --- Ukuran acak ---
	var s: float = _pick_scale()
	var size_id: String = _size_id_for(s)
	var diameter: float = base_diameter * s

	# --- Warna acak ---
	var color_idx: int = _pick_color_index()
	var color_id: String = palette_names[color_idx]
	var tint: Color = palette_colors[color_idx]

	# --- Radius bidik: UFO kecil mendapat bonus agar tetap adil ---
	var size_t: float = inverse_lerp(size_scale_range.x, size_scale_range.y, s)
	var bonus: float = lerpf(small_hit_bonus, 0.0, clampf(size_t, 0.0, 1.0))
	var radius: float = maxf(diameter * 0.5 * hit_radius_factor * (1.0 + bonus), min_hit_radius)

	# --- Jalur terbang: dari sisi acak menuju titik acak di area jendela ---
	var start: Vector2 = _pick_start_point(radius)
	var target := Vector2(
		_rng.randf_range(fly_area.position.x, fly_area.end.x),
		_rng.randf_range(fly_area.position.y, fly_area.end.y)
	)
	var dir: Vector2 = target - start
	dir = dir.normalized() if dir.length() > 1.0 else Vector2.LEFT

	var start_pos: Vector2 = start
	if prewarm:
		# Mulai di tengah perjalanan, sudah dekat/di dalam area jendela.
		start_pos = start.lerp(target, _rng.randf_range(0.6, 1.0))

	var ufo := Ufo.new()
	ufo.name = "Ufo"
	ufo.setup(texture, diameter, tint, tint_shader)
	ufo.color_id = color_id
	ufo.color_label = color_id.capitalize()
	ufo.size_id = size_id
	ufo.size_scale = s
	ufo.hit_radius = radius
	ufo.tags = PackedStringArray([String(Ufo.GROUP_NAME), size_id, color_id])
	ufo.path_pos = start_pos
	ufo.direction = dir
	ufo.speed = _rng.randf_range(speed_range.x, speed_range.y)
	ufo.bob_amplitude = _rng.randf_range(bob_amplitude_range.x, bob_amplitude_range.y)
	ufo.bob_frequency = _rng.randf_range(bob_frequency_range.x, bob_frequency_range.y)
	ufo.bob_phase = _rng.randf_range(0.0, TAU)
	if prewarm:
		ufo.age = fade_in_time
		ufo.modulate.a = 1.0
	else:
		ufo.modulate.a = 0.0 if fade_in_time > 0.0 else 1.0

	add_child(ufo)
	ufo.global_position = start_pos

	ufo.photographed.connect(_on_ufo_photographed)
	_ufos.append(ufo)
	ufo_spawned.emit(ufo)
	return ufo


## Titik muncul di luar layar pada salah satu sisi yang diizinkan (mencoba beberapa kali
## agar tidak menumpuk UFO lain).
func _pick_start_point(radius: float) -> Vector2:
	var edges: PackedInt32Array = PackedInt32Array()
	if from_right:
		edges.append(EDGE_RIGHT)
	if from_left:
		edges.append(EDGE_LEFT)
	if from_top:
		edges.append(EDGE_TOP)
	if from_bottom:
		edges.append(EDGE_BOTTOM)
	if edges.is_empty():
		edges.append(EDGE_RIGHT)

	var best: Vector2 = _point_on_edge(edges[_rng.randi_range(0, edges.size() - 1)])
	var best_clear: float = -INF
	for _attempt in 6:
		var p: Vector2 = _point_on_edge(edges[_rng.randi_range(0, edges.size() - 1)])
		var clear: float = _clearance(p, radius)
		if clear > best_clear:
			best_clear = clear
			best = p
		if clear >= min_spawn_clearance:
			break
	return best


func _point_on_edge(edge: int) -> Vector2:
	var r: Rect2 = screen_rect
	match edge:
		EDGE_LEFT:
			return Vector2(r.position.x - offscreen_margin, _rng.randf_range(r.position.y, r.end.y))
		EDGE_TOP:
			return Vector2(_rng.randf_range(r.position.x, r.end.x), r.position.y - offscreen_margin)
		EDGE_BOTTOM:
			return Vector2(_rng.randf_range(r.position.x, r.end.x), r.end.y + offscreen_margin)
		_:
			return Vector2(r.end.x + offscreen_margin, _rng.randf_range(r.position.y, r.end.y))


func _clearance(pos: Vector2, radius: float) -> float:
	var best: float = INF
	for other in _ufos:
		if not is_instance_valid(other):
			continue
		var d: float = pos.distance_to(other.path_pos) - radius - other.hit_radius
		best = minf(best, d)
	return best


func _pick_scale() -> float:
	var lo: float = minf(size_scale_range.x, size_scale_range.y)
	var hi: float = maxf(size_scale_range.x, size_scale_range.y)

	if not _wanted_sizes.is_empty() and _rng.randf() < wanted_bias:
		var wanted: String = _wanted_sizes[_rng.randi_range(0, _wanted_sizes.size() - 1)]
		var band: Vector2 = _size_band(wanted, lo, hi)
		return _rng.randf_range(band.x, band.y)

	return _rng.randf_range(lo, hi)


## Rentang skala untuk tiap kelas ukuran (rentang total dibagi tiga).
func _size_band(size_id: String, lo: float, hi: float) -> Vector2:
	var third: float = (hi - lo) / 3.0
	match size_id:
		SIZE_SMALL:
			return Vector2(lo, lo + third)
		SIZE_LARGE:
			return Vector2(hi - third, hi)
		_:
			return Vector2(lo + third, hi - third)


func _size_id_for(s: float) -> String:
	var lo: float = minf(size_scale_range.x, size_scale_range.y)
	var hi: float = maxf(size_scale_range.x, size_scale_range.y)
	var third: float = (hi - lo) / 3.0
	if s < lo + third:
		return SIZE_SMALL
	if s > hi - third:
		return SIZE_LARGE
	return SIZE_MEDIUM


func _pick_color_index() -> int:
	if not _wanted_colors.is_empty() and _rng.randf() < wanted_bias:
		var wanted: String = _wanted_colors[_rng.randi_range(0, _wanted_colors.size() - 1)]
		var idx: int = palette_names.find(wanted)
		if idx >= 0:
			return idx
	return _rng.randi_range(0, palette_names.size() - 1)


func _ensure_palette() -> void:
	if palette_names.size() > 0 and palette_names.size() == palette_colors.size():
		return
	if palette_names.size() > 0:
		push_warning("UfoSpawner '%s': palette_names dan palette_colors tidak sama panjang. Memakai palet bawaan." % name)

	# Pastel/neon retro: cukup terang agar tidak gelap, tidak menyilaukan, mudah dibedakan.
	var defaults: Array[Array] = [
		["merah", "#ff6b6b"],
		["oranye", "#ffa94d"],
		["kuning", "#ffe066"],
		["hijau", "#69db7c"],
		["tosca", "#38d9a9"],
		["biru", "#6c8cff"],
		["ungu", "#b197fc"],
		["pink", "#ff8fd0"],
	]
	palette_names = PackedStringArray()
	palette_colors = PackedColorArray()
	for entry in defaults:
		palette_names.append(String(entry[0]))
		palette_colors.append(Color.html(String(entry[1])))


# ----------------------------------------------------------------------------------------
# Gerak & pembersihan
# ----------------------------------------------------------------------------------------

func _get_scroll_speed() -> float:
	if scenery_scroller == null or not scenery_scroller.is_moving:
		return 0.0
	return scenery_scroller.base_speed * scenery_scroller.city_speed_scale * scroll_follow_factor


func _update_ufos(delta: float) -> void:
	var scroll_velocity := Vector2(-_get_scroll_speed(), 0.0)
	var bounds: Rect2 = screen_rect.grow(offscreen_margin + 60.0)

	var i: int = _ufos.size() - 1
	while i >= 0:
		var ufo: Ufo = _ufos[i]
		if not is_instance_valid(ufo):
			_ufos.remove_at(i)
			i -= 1
			continue

		ufo.age += delta
		ufo.path_pos += (ufo.direction * ufo.speed + scroll_velocity) * delta

		# Goyangan melayang tegak lurus arah terbang.
		var perp := Vector2(-ufo.direction.y, ufo.direction.x)
		var bob: float = sin(ufo.age * TAU * ufo.bob_frequency + ufo.bob_phase) * ufo.bob_amplitude
		ufo.global_position = ufo.path_pos + perp * bob

		if fade_in_time > 0.0:
			ufo.modulate.a = clampf(ufo.age / fade_in_time, 0.0, 1.0)

		if not bounds.has_point(ufo.path_pos) or ufo.age > max_lifetime:
			_ufos.remove_at(i)
			ufo_removed.emit(ufo, false)
			ufo.queue_free()
		i -= 1


func _on_ufo_photographed(ufo: Ufo) -> void:
	# UFO yang terfoto berhenti di tempat sambil memudar (efek ditangani Ufo),
	# tapi langsung dihapus dari daftar aktif agar penggantinya cepat muncul.
	var idx: int = _ufos.find(ufo)
	if idx >= 0:
		_ufos.remove_at(idx)
	ufo_removed.emit(ufo, true)
	if _ufos.size() < min_active_ufos:
		_spawn_cooldown = minf(_spawn_cooldown, respawn_delay)
