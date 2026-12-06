extends Node
class_name PhotoObjectiveManager

## Mengelola objective foto. Mendukung dua jenis target:
##  1) UFO acak dari UfoSpawner (jumlah / warna / ukuran / kombinasi).
##  2) Landmark statis berbasis Group (cara lama, tetap berfungsi).
##
## Format setiap entry di objective_entries: "filter|Label Tampilan|Jumlah Target"
##   UFO apa saja ........ "ufo|Foto UFO|5"
##   UFO warna tertentu .. "ufo:merah|UFO Merah|2"
##   UFO ukuran tertentu . "ufo:small|UFO Kecil|2"      (small / medium / large)
##   Kombinasi (pakai +) . "ufo:biru+large|UFO Biru Besar|1"
##   Landmark (cara lama)  "monas|Monas|1"                (nama Group node)
## Nama warna harus sama dengan palette_names di UfoSpawner.

signal objective_updated(target_id: String, current_count: int, required_count: int)
signal all_objectives_completed
## Dipancarkan setiap foto selesai dinilai. ufo_hit_count = jumlah UFO yang masuk foto.
signal photo_evaluated(ufo_hit_count: int)

const UFO_PREFIX: String = "ufo"
const SIZE_IDS: Array[String] = ["small", "medium", "large"]

@export_group("References")
@export var analog_camera: AnalogCamera
@export var checklist_label: Label
## Opsional. Dipakai agar spawner lebih sering memunculkan warna/ukuran yang masih dibutuhkan.
@export var ufo_spawner: UfoSpawner

@export_group("UFO Detection")
## Seberapa besar bagian UFO (0-1) yang harus berada di dalam bingkai foto agar dihitung.
@export_range(0.1, 1.0, 0.05) var min_visible_ratio: float = 0.6
## Area jendela kereta di layar (zoom 1). Saat TIDAK membidik, interior menutupi sisanya,
## jadi hanya UFO di dalam area ini yang dianggap terlihat. Nilai default = lubang jendela
## pada "Kereta Indonesia.png". Isi Rect2(0,0,0,0) untuk menonaktifkannya.
@export var window_screen_rect: Rect2 = Rect2(270.0, 100.0, 770.0, 410.0)
## true: reticle (kursor) juga harus menempel pada UFO, tidak cukup hanya masuk bingkai.
@export var require_reticle_on_target: bool = false
## Toleransi tambahan (piksel layar) di sekitar UFO bila require_reticle_on_target aktif.
@export var reticle_tolerance: float = 24.0

@export_group("Landmark Detection (cara lama)")
@export var capture_radius: float = 150.0
@export var allow_refotograph_same_node: bool = false

@export_group("Objectives")
@export var objective_entries: PackedStringArray = [
	"monas|Monas|1",
	"ipb|Gerbang IPB|1",
	"itb|Tugu ITB|1",
	"ufo|Foto UFO|3",
	"ufo:large|UFO Besar|1"
]

var _objectives: Array[Dictionary] = []
var _photographed_instance_ids: Dictionary = {}
var _all_done_emitted: bool = false


func _ready() -> void:
	_build_objectives()

	if analog_camera != null and not analog_camera.photo_captured.is_connected(_on_photo_captured):
		analog_camera.photo_captured.connect(_on_photo_captured)

	_refresh_checklist_ui()
	_push_wanted_to_spawner()


## Mengulang semua objective dari awal (mis. untuk tombol restart).
func reset_objectives() -> void:
	_build_objectives()
	_refresh_checklist_ui()
	_push_wanted_to_spawner()


func _build_objectives() -> void:
	_objectives.clear()
	_photographed_instance_ids.clear()
	_all_done_emitted = false

	for entry in objective_entries:
		var parts: PackedStringArray = entry.split("|")
		if parts.size() < 3:
			continue

		var filter: String = parts[0].strip_edges().to_lower()
		var obj_label: String = parts[1].strip_edges()
		var req_count: int = maxi(int(parts[2].strip_edges()), 1)

		if filter == "":
			continue

		var is_ufo: bool = filter == UFO_PREFIX or filter.begins_with(UFO_PREFIX + ":")
		var tags: PackedStringArray = PackedStringArray()
		if is_ufo:
			tags.append(UFO_PREFIX)
			if filter.begins_with(UFO_PREFIX + ":"):
				for tag in filter.substr(UFO_PREFIX.length() + 1).split("+", false):
					var clean: String = tag.strip_edges()
					if clean != "" and not tags.has(clean):
						tags.append(clean)

		_objectives.append({
			"id": filter,
			"label": obj_label if obj_label != "" else filter,
			"current": 0,
			"required": req_count,
			"completed": false,
			"is_ufo": is_ufo,
			"tags": tags
		})


# ----------------------------------------------------------------------------------------
# Penilaian foto
# ----------------------------------------------------------------------------------------

func _on_photo_captured(_captured_image: Image, _file_path: String) -> void:
	if analog_camera == null:
		return

	var ufo_hits: int = _evaluate_ufos()
	_evaluate_landmarks()
	photo_evaluated.emit(ufo_hits)


func _evaluate_ufos() -> int:
	var frame: Rect2 = _get_visible_frame()
	var canvas_xf: Transform2D = get_viewport().get_canvas_transform()
	var aim_screen: Vector2 = get_viewport().get_mouse_position()

	# Kumpulkan dulu, baru proses, karena mark_photographed() mengubah isi group.
	var hits: Array[Ufo] = []
	for node in get_tree().get_nodes_in_group(Ufo.GROUP_NAME):
		var ufo := node as Ufo
		if ufo == null or not ufo.is_capturable():
			continue
		if _is_ufo_in_photo(ufo, frame, canvas_xf, aim_screen):
			hits.append(ufo)

	for ufo in hits:
		_credit_ufo(ufo)
		ufo.mark_photographed()

	if not hits.is_empty():
		_refresh_checklist_ui()
		_push_wanted_to_spawner()
		_check_all_completed()
	return hits.size()


## Bingkai foto di koordinat layar. Saat tidak membidik, dibatasi lubang jendela
## karena bagian lain tertutup interior kereta.
func _get_visible_frame() -> Rect2:
	var frame: Rect2 = analog_camera.get_last_capture_rect()
	if not analog_camera.was_last_capture_aiming() and window_screen_rect.has_area():
		frame = frame.intersection(window_screen_rect)
	return frame


func _is_ufo_in_photo(ufo: Ufo, frame: Rect2, canvas_xf: Transform2D, aim_screen: Vector2) -> bool:
	if not frame.has_area():
		return false

	# Dunia -> layar. Memakai canvas transform Camera2D, jadi akurat saat zoom/geser.
	var center: Vector2 = canvas_xf * ufo.global_position
	var radius: float = ufo.hit_radius * canvas_xf.get_scale().x
	if radius <= 0.0:
		return false

	if not frame.has_point(center):
		return false

	var box := Rect2(center - Vector2(radius, radius), Vector2(radius, radius) * 2.0)
	var overlap: Rect2 = box.intersection(frame)
	if overlap.get_area() / box.get_area() < min_visible_ratio:
		return false

	if require_reticle_on_target:
		if center.distance_to(aim_screen) > radius + reticle_tolerance:
			return false

	return true


## Menambah progres semua objective UFO yang cocok dengan tag UFO ini.
func _credit_ufo(ufo: Ufo) -> void:
	for obj in _objectives:
		if not bool(obj["is_ufo"]) or bool(obj["completed"]):
			continue

		var required_tags: PackedStringArray = obj["tags"]
		if not ufo.has_all_tags(required_tags):
			continue

		_advance(obj)


func _advance(obj: Dictionary) -> void:
	obj["current"] = mini(int(obj["current"]) + 1, int(obj["required"]))
	if int(obj["current"]) >= int(obj["required"]):
		obj["completed"] = true
	objective_updated.emit(String(obj["id"]), int(obj["current"]), int(obj["required"]))


# ----------------------------------------------------------------------------------------
# Landmark statis (cara lama)
# ----------------------------------------------------------------------------------------

func _evaluate_landmarks() -> void:
	var has_landmark_objective: bool = false
	for obj in _objectives:
		if not bool(obj["is_ufo"]) and not bool(obj["completed"]):
			has_landmark_objective = true
			break
	if not has_landmark_objective:
		return

	var world_aim_pos: Vector2 = _get_world_aim_position()
	var effective_radius: float = capture_radius / maxf(analog_camera.get_current_zoom(), 0.5)

	for obj in _objectives:
		if bool(obj["is_ufo"]) or bool(obj["completed"]):
			continue

		var group_tag: String = obj["id"]
		var candidates: Array[Node] = get_tree().get_nodes_in_group(group_tag)

		var closest_target: Node2D = null
		var closest_dist: float = effective_radius

		for node in candidates:
			if not (node is Node2D):
				continue

			var target_2d := node as Node2D
			if not _is_node_visible_in_tree(target_2d):
				continue

			if not allow_refotograph_same_node and _photographed_instance_ids.has(target_2d.get_instance_id()):
				continue

			var dist: float = target_2d.global_position.distance_to(world_aim_pos)
			if dist <= closest_dist:
				closest_dist = dist
				closest_target = target_2d

		if closest_target != null:
			_photographed_instance_ids[closest_target.get_instance_id()] = true
			_advance(obj)
			_refresh_checklist_ui()
			_check_all_completed()
			break


func _get_world_aim_position() -> Vector2:
	# Konversi posisi mouse/reticle di layar ke koordinat dunia 2D (aman saat Camera2D zoom/geser)
	var viewport: Viewport = get_viewport()
	if viewport != null:
		return viewport.get_canvas_transform().affine_inverse() * viewport.get_mouse_position()

	if analog_camera.reticle_node != null:
		return analog_camera.reticle_node.global_position
	return analog_camera.global_position


func _is_node_visible_in_tree(node: CanvasItem) -> bool:
	var current: Node = node
	while current != null:
		if current is CanvasItem and not (current as CanvasItem).visible:
			return false
		current = current.get_parent()
	return true


# ----------------------------------------------------------------------------------------
# Status, UI, dan hubungan dengan spawner
# ----------------------------------------------------------------------------------------

func _check_all_completed() -> void:
	if _all_done_emitted or _objectives.is_empty():
		return

	for obj in _objectives:
		if not bool(obj["completed"]):
			return

	_all_done_emitted = true
	all_objectives_completed.emit()


## Memberi tahu spawner warna/ukuran apa saja yang masih dibutuhkan objective.
func _push_wanted_to_spawner() -> void:
	if ufo_spawner == null:
		return

	var colors: PackedStringArray = PackedStringArray()
	var sizes: PackedStringArray = PackedStringArray()
	for obj in _objectives:
		if not bool(obj["is_ufo"]) or bool(obj["completed"]):
			continue
		var tags: PackedStringArray = obj["tags"]
		for tag in tags:
			if tag == UFO_PREFIX:
				continue
			if SIZE_IDS.has(tag):
				if not sizes.has(tag):
					sizes.append(tag)
			elif not colors.has(tag):
				colors.append(tag)

	ufo_spawner.set_wanted(colors, sizes)


func _refresh_checklist_ui() -> void:
	if checklist_label == null:
		return

	var lines: PackedStringArray = ["TARGET FOTO", ""]
	for obj in _objectives:
		var mark: String = "[x]" if bool(obj["completed"]) else "[ ]"
		lines.append("%s %s %d/%d" % [mark, obj["label"], int(obj["current"]), int(obj["required"])])

	checklist_label.text = "\n".join(lines)
