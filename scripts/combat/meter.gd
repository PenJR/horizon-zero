class_name CombatMeter
extends RefCounted

signal meter_changed(value: float)

var max_value: float
var value: float = 0.0


func _init(maximum: float) -> void:
	max_value = maximum


## Adds non-negative meter, clamped to the configured maximum.
func add(amount: float) -> float:
	if amount < 0.0:
		push_error("Meter gain cannot be negative; use spend() to subtract meter.")
		return value
	return set_value(value + amount)


## Returns whether the requested non-negative cost can be paid.
func can_spend(cost: float) -> bool:
	if cost < 0.0:
		push_error("Meter cost cannot be negative.")
		return false
	return value >= cost


## Spends meter only when the full cost is available.
func spend(cost: float) -> bool:
	if not can_spend(cost):
		return false
	set_value(value - cost)
	return true


## Sets the current meter value within zero and max_value.
func set_value(new_value: float) -> float:
	if max_value < 0.0:
		push_error("Meter maximum cannot be negative.")
		return value
	var clamped_value := clampf(new_value, 0.0, max_value)
	if not is_equal_approx(value, clamped_value):
		value = clamped_value
		meter_changed.emit(value)
	return value
