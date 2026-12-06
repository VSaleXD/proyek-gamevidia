extends Node
class_name PhotoObjectiveManager

signal objective_updated(target_id: String, current_count: int, required_count: int)
signal all_objectives_completed

@export_group("References")
@export var analog_camera: AnalogCamera
@export var checklist_label: Label

@export_group("Detection")
@export var capture_radius: float = 150.0
@export var allow_refotograph_same_node: bool = false

# Format setiap entry di Inspector:
# "nama_group|Label Tampilan|Jumlah Target"
# Contoh: "monas|Monas|1" -> akan mendeteksi semua node yang punya Group "monas"
@export var objective_entries: PackedStringArray = [
	"monas|Monas|1",
	"ipb|Gerbang IPB|1",
	"itb|Tugu ITB|1"
]

var _objectives: Array[Dictionary] = []
var _photographed_instance_ids: Dictionary = {}
var _all_done_emitted: bool = false


func _ready() -> void:
	_build_objectives()

	if analog_camera != null and not analog_camera.photo_captured.is_connected(_on_photo_captured):
		analog_camera.photo_captured.connect(_on_photo_captured)

	_refresh_checklist_ui()


func _build_objectives() -> void:
	_objectives.clear()
	_photographed_instance_ids.clear()
	_all_done_emitted = false

	for entry in objective_entries:
		var parts: PackedStringArray = entry.split("|")
		if parts.size() < 3:
			continue

		var group_tag: String = parts[0].strip_edges()
		var obj_label: String = parts[1].strip_edges()
		var req_count: int = maxi(int(parts[2].strip_edges()), 1)

		if group_tag == "":
			continue

		_objectives.append({
			"id": group_tag,
			"label": obj_label if obj_label != "" else group_tag,
			"current": 0,
			"required": req_count,
			"completed": false
		})


func _on_photo_captured(_captured_image: Image, _file_path: String) -> void:
	if analog_camera == null:
		return

	var world_aim_pos: Vector2 = _get_world_aim_position()
	var effective_radius: float = capture_radius / maxf(analog_camera.get_current_zoom(), 0.5)

	for obj in _objectives:
		if bool(obj["completed"]):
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
			obj["current"] = mini(int(obj["current"]) + 1, int(obj["required"]))
			if int(obj["current"]) >= int(obj["required"]):
				obj["completed"] = true

			objective_updated.emit(group_tag, int(obj["current"]), int(obj["required"]))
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


func _check_all_completed() -> void:
	if _all_done_emitted or _objectives.is_empty():
		return

	for obj in _objectives:
		if not bool(obj["completed"]):
			return

	_all_done_emitted = true
	all_objectives_completed.emit()


func _refresh_checklist_ui() -> void:
	if checklist_label == null:
		return

	var lines: PackedStringArray = ["PHOTO CHECKLIST"]
	for obj in _objectives:
		var mark: String = "[x]" if bool(obj["completed"]) else "[ ]"
		lines.append("%s %s: %d/%d" % [mark, obj["label"], int(obj["current"]), int(obj["required"])])

	checklist_label.text = "\n".join(lines)
