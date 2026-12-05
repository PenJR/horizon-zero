class_name CombatMoveSet
extends Resource

@export var moves: Dictionary = {}


## Returns a move by its StringName id, or null if the id is missing or invalid.
func get_move(move_id: StringName) -> CombatMoveData:
	var move: Variant = moves.get(move_id)
	if move is CombatMoveData:
		return move
	return null
