extends Control

const DESIGN_SIZE := Vector2(1280.0, 720.0)
const DIRECTION_BUTTON_SIZE: float = 110.0
const DIRECTION_GAP: float = 8.0
const FACE_BUTTON_RADIUS: float = 65.0
const BLOCK_BUTTON_RADIUS: float = 72.0
const EDGE_MARGIN: float = 48.0
const FACE_BUTTON_GAP: float = 16.0
const DIRECTION_HIT_EXPANSION: float = 1.5
const MAX_DIRECTION_FINGERS: int = 2
const MAX_BUTTON_FINGERS: int = 3
const MIN_ACTION_PRESS_FRAMES: int = 2
const OWNER_DIRECTIONS: String = "directions"
const OWNER_BUTTON: String = "button"
const TRACKED_ACTIONS: Array[String] = [
	"p1_left", "p1_right", "p1_up", "p1_down",
	"p1_attack", "p1_medium", "p1_heavy", "p1_special", "p1_block"
]
const DIRECTION_BUTTONS: Array[Dictionary] = [
	{"id": "up", "action": "p1_up", "label": "↑"},
	{"id": "left", "action": "p1_left", "label": "←"},
	{"id": "right", "action": "p1_right", "label": "→"},
	{"id": "down", "action": "p1_down", "label": "↓"}
]
const DIAGONAL_BUTTONS: Array[Dictionary] = [
	{"id": "up_left", "vertical": "up", "horizontal": "left"},
	{"id": "up_right", "vertical": "up", "horizontal": "right"},
	{"id": "down_left", "vertical": "down", "horizontal": "left"},
	{"id": "down_right", "vertical": "down", "horizontal": "right"}
]
const FACE_BUTTONS: Array[Dictionary] = [
	{"id": "heavy", "action": "p1_heavy", "label": "H", "kind": "attack"},
	{"id": "special", "action": "p1_special", "label": "S", "kind": "special"},
	{"id": "medium", "action": "p1_medium", "label": "M", "kind": "attack"},
	{"id": "light", "action": "p1_attack", "label": "L", "kind": "attack"},
	{"id": "block", "action": "p1_block", "label": "B", "kind": "block"}
]

var _finger_owners: Dictionary = {}
var _direction_masks: Dictionary = {}
var _button_fingers: Dictionary = {}
var _action_touch_counts: Dictionary = {}
var _action_pressed_at: Dictionary = {}
var _pending_releases: Dictionary = {}
var _direction_centers: Dictionary = {}
var _diagonal_centers: Dictionary = {}
var _button_centers: Dictionary = {}
var _button_pressed_visuals: Dictionary = {}
var _direction_size: float = DIRECTION_BUTTON_SIZE
var _face_radius: float = FACE_BUTTON_RADIUS
var _block_radius: float = BLOCK_BUTTON_RADIUS
var _layout_scale: float = 1.0
var _touch_size: float = 1.0
var _touch_opacity: float = 0.6
var _safe_insets := Vector4.ZERO
var _direction_finger_count: int = 0
var _physics_frame: int = 0
var _initialized: bool = false
var _round_active: bool = false


## Initializes the touch overlay and loads its persisted layout preferences.
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_refresh_preferences()
	_initialized = true
	_update_safe_insets()
	_update_layout()
	_update_visibility()
	if not GameState.settings_changed.is_connected(_refresh_preferences):
		GameState.settings_changed.connect(_refresh_preferences)
	for button in FACE_BUTTONS:
		var action: String = button["action"]
		_button_pressed_visuals[action] = Input.is_action_pressed(action)


## Releases virtual inputs and disconnects settings when the overlay leaves the arena.
func _exit_tree() -> void:
	release_all()
	if GameState.settings_changed.is_connected(_refresh_preferences):
		GameState.settings_changed.disconnect(_refresh_preferences)


## Shows controls only while a round accepts fighter input.
func set_round_active(active: bool) -> void:
	_round_active = active
	if not active:
		release_all()
	_update_visibility()


## Immediately releases every action pressed by this overlay.
func release_all() -> void:
	for action in _action_touch_counts:
		Input.action_release(action)
	for action in _pending_releases:
		Input.action_release(action)
	_action_touch_counts.clear()
	_action_pressed_at.clear()
	_pending_releases.clear()
	_finger_owners.clear()
	_direction_masks.clear()
	_button_fingers.clear()
	_direction_finger_count = 0
	for button in FACE_BUTTONS:
		_button_pressed_visuals[button["action"]] = false
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		release_all()
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN and _initialized:
		_update_safe_insets()
		_update_layout()
	elif what == NOTIFICATION_RESIZED and _initialized:
		_update_safe_insets()
		_update_layout()


func _refresh_preferences() -> void:
	_touch_size = clampf(GameState.touch_size, 0.7, 1.3)
	_touch_opacity = clampf(GameState.touch_opacity, 0.3, 1.0)
	if _initialized:
		_update_safe_insets()
		_update_layout()
	_update_visibility()
	queue_redraw()


func _update_visibility() -> void:
	var touch_available := (
		DisplayServer.is_touchscreen_available()
		or GameState.touch_controls_enabled
		or bool(ProjectSettings.get_setting("input_devices/pointing/emulate_touch_from_mouse", false))
	)
	visible = touch_available and _round_active
	set_process_input(visible)
	set_process(visible)
	if not visible:
		release_all()


func _update_safe_insets() -> void:
	_safe_insets = Vector4.ZERO
	var safe_area: Rect2i = DisplayServer.get_display_safe_area()
	var window_size: Vector2i = DisplayServer.window_get_size()
	if safe_area.size.x <= 0 or safe_area.size.y <= 0 or window_size.x <= 0 or window_size.y <= 0:
		return
	var window_position: Vector2i = DisplayServer.window_get_position()
	var safe_end: Vector2i = safe_area.position + safe_area.size
	var window_end: Vector2i = window_position + window_size
	var scale_x: float = size.x / float(window_size.x)
	var scale_y: float = size.y / float(window_size.y)
	_safe_insets = Vector4(
		maxi(0, safe_area.position.x - window_position.x) * scale_x,
		maxi(0, safe_area.position.y - window_position.y) * scale_y,
		maxi(0, window_end.x - safe_end.x) * scale_x,
		maxi(0, window_end.y - safe_end.y) * scale_y
	)


func _update_layout() -> void:
	var viewport_scale: float = minf(size.x / DESIGN_SIZE.x, size.y / DESIGN_SIZE.y)
	_layout_scale = maxf(0.1, viewport_scale * _touch_size)
	_direction_size = DIRECTION_BUTTON_SIZE * _layout_scale
	_face_radius = FACE_BUTTON_RADIUS * _layout_scale
	_block_radius = BLOCK_BUTTON_RADIUS * _layout_scale
	var direction_spacing: float = (_direction_size + DIRECTION_GAP * _layout_scale)
	var left_margin: float = EDGE_MARGIN * _layout_scale + _safe_insets.x
	var right_margin: float = EDGE_MARGIN * _layout_scale + _safe_insets.z
	var bottom_margin: float = EDGE_MARGIN * _layout_scale + _safe_insets.w
	var right_handed_direction_center := Vector2(
		left_margin + direction_spacing * 1.5,
		size.y - bottom_margin - direction_spacing * 1.5
	)
	var left_handed_direction_center := Vector2(
		size.x - _safe_insets.z - EDGE_MARGIN * _layout_scale - direction_spacing * 1.5,
		size.y - bottom_margin - direction_spacing * 1.5
	)
	var button_left_margin: float = EDGE_MARGIN * _layout_scale + _safe_insets.x
	var button_right_margin: float = EDGE_MARGIN * _layout_scale + _safe_insets.z
	var button_right_edge: float = size.x - EDGE_MARGIN * _layout_scale - _safe_insets.z
	var button_bottom_edge: float = size.y - bottom_margin
	var left_column: float = button_right_edge - 3.0 * _face_radius - FACE_BUTTON_GAP * _layout_scale
	var right_column: float = button_right_edge - _face_radius
	var top_row: float = button_bottom_edge - 3.0 * _face_radius - FACE_BUTTON_GAP * _layout_scale
	var bottom_row: float = button_bottom_edge - _face_radius
	var block_position := Vector2(
		left_column - _face_radius - _block_radius - FACE_BUTTON_GAP * _layout_scale,
		button_bottom_edge - _block_radius
	)
	_direction_centers.clear()
	_diagonal_centers.clear()
	_button_centers.clear()
	var direction_center: Vector2 = right_handed_direction_center
	if GameState.touch_layout == "left-handed":
		direction_center = left_handed_direction_center
	_direction_centers["up"] = direction_center + Vector2(0.0, -direction_spacing)
	_direction_centers["left"] = direction_center + Vector2(-direction_spacing, 0.0)
	_direction_centers["right"] = direction_center + Vector2(direction_spacing, 0.0)
	_direction_centers["down"] = direction_center + Vector2(0.0, direction_spacing)
	var diagonal_offset := Vector2.ONE * direction_spacing * 0.5
	_diagonal_centers["up_left"] = direction_center + Vector2(-diagonal_offset.x, -diagonal_offset.y)
	_diagonal_centers["up_right"] = direction_center + Vector2(diagonal_offset.x, -diagonal_offset.y)
	_diagonal_centers["down_left"] = direction_center + Vector2(-diagonal_offset.x, diagonal_offset.y)
	_diagonal_centers["down_right"] = direction_center + Vector2(diagonal_offset.x, diagonal_offset.y)
	_button_centers["heavy"] = Vector2(left_column, top_row)
	_button_centers["special"] = Vector2(right_column, top_row)
	_button_centers["medium"] = Vector2(left_column, bottom_row)
	_button_centers["light"] = Vector2(right_column, bottom_row)
	_button_centers["block"] = block_position
	if GameState.touch_layout == "left-handed":
		for button_id in _button_centers:
			var button_position: Vector2 = _button_centers[button_id]
			button_position.x = size.x + button_left_margin - button_right_margin - button_position.x
			_button_centers[button_id] = button_position
	queue_redraw()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventScreenTouch:
		var touch_event := event as InputEventScreenTouch
		var position := _to_local_canvas_position(touch_event.position)
		if touch_event.canceled and _finger_owners.has(touch_event.index):
			_end_touch(touch_event.index)
			get_viewport().set_input_as_handled()
		elif touch_event.pressed:
			if _begin_touch(touch_event.index, position):
				get_viewport().set_input_as_handled()
		elif _finger_owners.has(touch_event.index):
			_end_touch(touch_event.index)
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		var drag_event := event as InputEventScreenDrag
		if _finger_owners.has(drag_event.index):
			_update_touch(drag_event.index, _to_local_canvas_position(drag_event.position))
			get_viewport().set_input_as_handled()


func _to_local_canvas_position(position: Vector2) -> Vector2:
	return get_global_transform_with_canvas().affine_inverse() * position


func _begin_touch(index: int, position: Vector2) -> bool:
	if _finger_owners.has(index):
		return false
	var direction_mask := _directions_at(position)
	if direction_mask != 0:
		if _direction_finger_count >= MAX_DIRECTION_FINGERS:
			return false
		_finger_owners[index] = OWNER_DIRECTIONS
		_direction_masks[index] = direction_mask
		_direction_finger_count += 1
		_apply_direction_mask(direction_mask)
		return true
	var button_id := _button_at(position)
	if button_id.is_empty() or _button_fingers.size() >= MAX_BUTTON_FINGERS:
		return false
	_finger_owners[index] = OWNER_BUTTON
	_button_fingers[index] = button_id
	_press_button(button_id)
	return true


func _end_touch(index: int) -> void:
	var owner_name: String = _finger_owners[index]
	if owner_name == OWNER_DIRECTIONS:
		var old_mask: int = int(_direction_masks.get(index, 0))
		_direction_masks.erase(index)
		_direction_finger_count = maxi(0, _direction_finger_count - 1)
		_apply_direction_mask(0, old_mask)
	else:
		var button_id: String = _button_fingers.get(index, "")
		if not button_id.is_empty():
			_release_button(button_id)
		_button_fingers.erase(index)
	_finger_owners.erase(index)
	queue_redraw()


func _update_touch(index: int, position: Vector2) -> void:
	if _finger_owners[index] == OWNER_DIRECTIONS:
		var old_mask: int = int(_direction_masks.get(index, 0))
		var new_mask := _directions_at(position)
		if old_mask != new_mask:
			_direction_masks[index] = new_mask
			_apply_direction_mask(new_mask, old_mask)
		return
	var previous_button: String = _button_fingers.get(index, "")
	var next_button := _button_at(position)
	if previous_button == next_button:
		return
	if not previous_button.is_empty():
		_release_button(previous_button)
		_button_fingers.erase(index)
	if not next_button.is_empty() and _button_fingers.size() < MAX_BUTTON_FINGERS:
		_button_fingers[index] = next_button
		_press_button(next_button)
	queue_redraw()


func _directions_at(position: Vector2) -> int:
	var diagonal_mask := _diagonal_at(position)
	if diagonal_mask != 0:
		return diagonal_mask
	var best_id: String = ""
	var best_distance: float = INF
	var hit_half_size: float = _direction_size * DIRECTION_HIT_EXPANSION * 0.5
	for button in DIRECTION_BUTTONS:
		var button_id: String = button["id"]
		var center: Vector2 = _direction_centers.get(button_id, Vector2(-10000.0, -10000.0))
		var bounds := Rect2(center - Vector2.ONE * hit_half_size, Vector2.ONE * hit_half_size * 2.0)
		if not bounds.has_point(position):
			continue
		var distance_squared: float = position.distance_squared_to(center)
		if distance_squared < best_distance:
			best_distance = distance_squared
			best_id = button_id
	return _direction_bit(best_id)


func _diagonal_at(position: Vector2) -> int:
	var hit_half_size := _direction_size * 0.375
	for diagonal in DIAGONAL_BUTTONS:
		var diagonal_id: String = diagonal["id"]
		var center: Vector2 = _diagonal_centers.get(diagonal_id, Vector2(-10000.0, -10000.0))
		var bounds := Rect2(center - Vector2.ONE * hit_half_size, Vector2.ONE * hit_half_size * 2.0)
		if not bounds.has_point(position):
			continue
		return (
			_direction_bit(str(diagonal["vertical"]))
			| _direction_bit(str(diagonal["horizontal"]))
		)
	return 0


func _direction_bit(button_id: String) -> int:
	match button_id:
		"up":
			return 1
		"left":
			return 2
		"right":
			return 4
		"down":
			return 8
	return 0


func _apply_direction_mask(new_mask: int, old_mask: int = -1) -> void:
	if old_mask < 0:
		old_mask = 0
	for button in DIRECTION_BUTTONS:
		var bit: int = _direction_bit(str(button["id"]))
		if old_mask & bit != 0 and new_mask & bit == 0:
			_release_action(str(button["action"]))
	for button in DIRECTION_BUTTONS:
		var bit: int = _direction_bit(str(button["id"]))
		if new_mask & bit != 0 and old_mask & bit == 0:
			_press_action(str(button["action"]))
	queue_redraw()


func _button_at(position: Vector2) -> String:
	for button in FACE_BUTTONS:
		var button_id: String = button["id"]
		var center: Vector2 = _button_centers.get(button_id, Vector2(-10000.0, -10000.0))
		var radius: float = _block_radius if button_id == "block" else _face_radius
		if position.distance_to(center) <= radius * 1.1:
			return button_id
	return ""


func _button_action(button_id: String) -> String:
	for button in FACE_BUTTONS:
		if button["id"] == button_id:
			return button["action"]
	return ""


func _press_button(button_id: String) -> void:
	var action := _button_action(button_id)
	if action.is_empty():
		return
	_press_action(action)
	if GameState.vibration and DisplayServer.is_touchscreen_available():
		Input.vibrate_handheld(20)


func _release_button(button_id: String) -> void:
	var action := _button_action(button_id)
	if not action.is_empty():
		_release_action(action)


func _press_action(action: String) -> void:
	var release_pending: bool = _pending_releases.has(action)
	if release_pending:
		_pending_releases.erase(action)
	var touch_count: int = _action_touch_counts.get(action, 0)
	_action_touch_counts[action] = touch_count + 1
	if touch_count == 0 and not release_pending:
		_action_pressed_at[action] = _physics_frame
		Input.action_press(action, 1.0)


func _release_action(action: String) -> void:
	var touch_count: int = _action_touch_counts.get(action, 0)
	if touch_count > 1:
		_action_touch_counts[action] = touch_count - 1
		return
	if touch_count == 0:
		return
	_action_touch_counts.erase(action)
	if action == "p1_special" or action == "p2_special":
		_action_pressed_at.erase(action)
		_pending_releases.erase(action)
		Input.action_release(action)
		return
	var pressed_at: int = int(_action_pressed_at.get(action, _physics_frame))
	var release_frame: int = pressed_at + MIN_ACTION_PRESS_FRAMES
	if _physics_frame < release_frame:
		_pending_releases[action] = release_frame
	else:
		_release_action_now(action)


func _release_action_now(action: String) -> void:
	Input.action_release(action)
	_action_pressed_at.erase(action)
	_pending_releases.erase(action)


func _physics_process(_delta: float) -> void:
	_physics_frame += 1
	for action in TRACKED_ACTIONS:
		if not _pending_releases.has(action):
			continue
		if _action_touch_counts.has(action):
			_pending_releases.erase(action)
		elif _physics_frame >= int(_pending_releases[action]):
			_release_action_now(action)


func _process(_delta: float) -> void:
	var visuals_changed := false
	for button in FACE_BUTTONS:
		var action: String = button["action"]
		var pressed := Input.is_action_pressed(action)
		if bool(_button_pressed_visuals.get(action, false)) != pressed:
			_button_pressed_visuals[action] = pressed
			visuals_changed = true
	if visuals_changed:
		queue_redraw()


func _draw() -> void:
	if not visible:
		return
	for button in DIRECTION_BUTTONS:
		var button_id: String = button["id"]
		var action: String = button["action"]
		var center: Vector2 = _direction_centers.get(button_id, Vector2.ZERO)
		var half_size := Vector2.ONE * _direction_size * 0.5
		var pressed := Input.is_action_pressed(action)
		var color := Color(0.22, 0.64, 0.82, _touch_opacity) if pressed else Color(0.04, 0.16, 0.25, _touch_opacity)
		var rect := Rect2(center - half_size, half_size * 2.0)
		draw_rect(rect, color, true)
		draw_rect(rect, Color(0.82, 0.93, 1.0, minf(1.0, _touch_opacity + 0.2)), false, 3.0 * _layout_scale)
		var font_size: int = maxi(16, roundi(32.0 * _layout_scale))
		draw_string(
			ThemeDB.fallback_font,
			center + Vector2(0.0, font_size * 0.34),
			button["label"],
			HORIZONTAL_ALIGNMENT_CENTER,
			-1.0,
			font_size,
			Color.WHITE
		)
	for button in FACE_BUTTONS:
		var button_id: String = button["id"]
		var action: String = button["action"]
		var center: Vector2 = _button_centers.get(button_id, Vector2.ZERO)
		var radius: float = _block_radius if button_id == "block" else _face_radius
		var pressed: bool = bool(_button_pressed_visuals.get(action, false))
		var base_color := _button_color(str(button["kind"]))
		var alpha: float = minf(1.0, _touch_opacity + 0.3) if pressed else _touch_opacity
		draw_circle(center, radius, Color(base_color.r, base_color.g, base_color.b, alpha))
		draw_arc(center, radius, 0.0, TAU, 48, Color(0.88, 0.95, 1.0, minf(1.0, alpha + 0.1)), 3.0 * _layout_scale)
		var font_size: int = maxi(16, roundi(32.0 * _layout_scale))
		draw_string(
			ThemeDB.fallback_font,
			center + Vector2(0.0, font_size * 0.34),
			button["label"],
			HORIZONTAL_ALIGNMENT_CENTER,
			-1.0,
			font_size,
			Color.WHITE
		)


func _button_color(kind: String) -> Color:
	match kind:
		"special":
			return Color(0.72, 0.25, 0.18)
		"block":
			return Color(0.35, 0.39, 0.53)
	return Color(0.14, 0.39, 0.62)
