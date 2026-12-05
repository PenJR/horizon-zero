class_name CombatInputBuffer
extends RefCounted

const DEFAULT_WINDOW_FRAMES: int = 6

var window_frames: int = DEFAULT_WINDOW_FRAMES
var _entries: Array[Dictionary] = []


## Stores an action press at the current combat frame.
func push_action(action: StringName, frame: int) -> void:
	if action.is_empty():
		push_error("Cannot buffer an empty input action.")
		return
	for entry in _entries:
		if entry["action"] == action and int(entry["frame"]) == frame:
			return
	_entries.append({"action": action, "frame": frame})
	if _entries.size() > 32:
		_entries.pop_front()


## Returns whether an action press remains within the input window.
func has_action(action: StringName, current_frame: int) -> bool:
	_expire(current_frame)
	for entry in _entries:
		if entry["action"] == action:
			return true
	return false


## Returns whether an action press occurred within the requested frame window.
func has_action_in_last(action: StringName, current_frame: int, frame_window: int) -> bool:
	_expire(current_frame)
	for entry in _entries:
		if entry["action"] == action:
			var age := current_frame - int(entry["frame"])
			if age >= 0 and age <= frame_window:
				return true
	return false


## Consumes the newest valid press for one action.
func consume_action(action: StringName, current_frame: int) -> bool:
	_expire(current_frame)
	for index in range(_entries.size() - 1, -1, -1):
		if _entries[index]["action"] == action:
			_entries.remove_at(index)
			return true
	return false


## Consumes the first available action from the supplied priority list.
func consume_first(actions: Array[StringName], current_frame: int) -> StringName:
	_expire(current_frame)
	for action in actions:
		if consume_action(action, current_frame):
			return action
	return &""


## Removes all buffered inputs.
func clear() -> void:
	_entries.clear()


func _expire(current_frame: int) -> void:
	for index in range(_entries.size() - 1, -1, -1):
		var age := current_frame - int(_entries[index]["frame"])
		if age < 0 or age >= window_frames:
			_entries.remove_at(index)
