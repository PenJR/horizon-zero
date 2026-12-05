class_name ComboTracker
extends RefCounted

signal combo_updated(count: int, damage: float)
signal combo_ended(count: int, damage: float)

const MAX_HITS: int = 25
const MAX_REPEAT_PER_MOVE: int = 2

var rules: CombatRules
var hit_count: int = 0
var air_hit_count: int = 0
var juggle_gravity_add: float = 0.15
var special_hit_used: bool = false
var total_damage: float = 0.0
var frames_since_hit: int = 0
var _move_counts: Dictionary = {}


## Returns whether this move can extend the current combo.
func can_add_hit(move_id: StringName) -> bool:
	var hit_limit := MAX_HITS if rules == null else rules.max_combo_hits
	var repeat_limit := MAX_REPEAT_PER_MOVE if rules == null else rules.max_move_repeats
	if hit_count >= hit_limit or int(_move_counts.get(move_id, 0)) >= repeat_limit:
		return false
	var is_special := move_id in [&"special", &"ex_special"]
	var is_super := move_id == &"super"
	return not is_special or not special_hit_used or is_super


## Returns the damage multiplier for the next hit in this combo.
func damage_scale_for_next_hit() -> float:
	if rules == null or rules.combo_damage_scales.is_empty():
		return maxf(0.2, 1.0 - 0.1 * hit_count)
	var scale_index := mini(hit_count, rules.combo_damage_scales.size() - 1)
	return rules.combo_damage_scales[scale_index]


## Returns the horizontal knockback multiplier for the next combo hit.
func knockback_scale_for_next_hit() -> float:
	var scales: Array[float] = [1.0, 0.8, 0.65, 0.55, 0.45, 0.4]
	return scales[mini(hit_count, scales.size() - 1)]


## Records a landed hit and emits the updated combo totals.
func add_hit(
	damage: float,
	move_id: StringName,
	is_air_hit: bool = false,
	move_juggle_gravity_add: float = 0.15
) -> bool:
	if damage < 0.0:
		push_error("Combo damage cannot be negative.")
		return false
	if not can_add_hit(move_id):
		return false
	hit_count += 1
	total_damage += damage
	frames_since_hit = 0
	_move_counts[move_id] = int(_move_counts.get(move_id, 0)) + 1
	if is_air_hit:
		air_hit_count += 1
		juggle_gravity_add = move_juggle_gravity_add
	if move_id in [&"special", &"ex_special"]:
		special_hit_used = true
	combo_updated.emit(hit_count, total_damage)
	return true


## Clears air-juggle tracking without ending the active ground combo.
func reset_air_hits() -> void:
	air_hit_count = 0
	juggle_gravity_add = 0.15


## Marks a Special or EX as used in the active combo.
func mark_special_used() -> void:
	special_hit_used = true


## Advances combo timeout by one active combat frame.
func advance_frame() -> void:
	if hit_count == 0:
		return
	frames_since_hit += 1
	var reset_frames := 48 if rules == null else rules.combo_reset_frames
	if frames_since_hit >= reset_frames:
		reset()


## Ends the active combo and clears its move history.
func reset() -> void:
	if hit_count > 0:
		combo_ended.emit(hit_count, total_damage)
	hit_count = 0
	reset_air_hits()
	special_hit_used = false
	total_damage = 0.0
	frames_since_hit = 0
	_move_counts.clear()
