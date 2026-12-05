class_name HitResolver
extends RefCounted

enum Outcome {
	WHIFF,
	HIT,
	BLOCK
}


## Resolves one overlapping move, applying damage, stun, knockback, meter, and hitstop.
static func resolve(attacker: Node, defender: Node, move: CombatMoveData) -> Dictionary:
	if not is_instance_valid(attacker) or not is_instance_valid(defender) or move == null:
		push_error("Hit resolution requires valid fighters and move data.")
		return {"outcome": Outcome.WHIFF, "damage": 0.0}
	if not defender.has_method("is_dodge_invulnerable") or not defender.has_method("is_move_blocked"):
		push_error("Hit target does not implement the fighter defense API.")
		return {"outcome": Outcome.WHIFF, "damage": 0.0}
	if bool(defender.call("is_dodge_invulnerable")):
		return {"outcome": Outcome.WHIFF, "damage": 0.0}
	if defender.has_method("is_move_invulnerable") and bool(defender.call("is_move_invulnerable")):
		return {"outcome": Outcome.WHIFF, "damage": 0.0}
	if defender.has_method("can_receive_combo_hit") and not bool(defender.call("can_receive_combo_hit")):
		return {"outcome": Outcome.WHIFF, "damage": 0.0}

	var attack_direction := float(attacker.get("facing"))
	var is_airborne := attacker.has_method("is_on_floor") and not bool(attacker.call("is_on_floor"))
	var hit_type := move.air_hit_type if is_airborne else move.hit_type
	var blocked := bool(defender.call("is_move_blocked", hit_type, attack_direction))
	var knockback_direction := signf(
		(float(defender.get("global_position").x) - float(attacker.get("global_position").x))
	)
	if is_zero_approx(knockback_direction):
		knockback_direction = attack_direction
	var defender_airborne := defender.has_method("is_on_floor") and not bool(defender.call("is_on_floor"))
	var rules := attacker.get("combat_rules") as CombatRules
	if (
		not blocked
		and defender_airborne
		and rules != null
		and attacker.has_method("get_air_normals_in_combo")
		and int(attacker.call("get_air_normals_in_combo")) >= rules.max_air_normals
		and not move.causes_knockdown
		and not move.is_launcher
	):
		attacker.call("end_combo")
		return {"outcome": Outcome.WHIFF, "damage": 0.0}
	var outcome := Outcome.BLOCK if blocked else Outcome.HIT
	var damage_scale := float(attacker.call("combo_damage_scale", move.id)) if not blocked else 1.0
	if not blocked and damage_scale <= 0.0:
		return {"outcome": Outcome.WHIFF, "damage": 0.0}
	var damage := move.damage * damage_scale
	if blocked:
		damage = move.damage * move.chip_damage_ratio if move.is_special else 0.0
	var knockback_scale := float(attacker.call("get_combo_knockback_scale")) if not blocked else 1.0
	var is_air_hit := not blocked and (defender_airborne or move.is_launcher)
	var is_air_normal := not blocked and is_airborne and defender_airborne and move.id in [&"light", &"medium", &"heavy"]
	var air_hit_count := int(attacker.call("get_air_hit_count")) + int(is_air_hit)
	var juggle_gravity_scale := (
		float(attacker.call("get_juggle_gravity_scale", is_air_hit, move.juggle_gravity_add))
		if is_air_hit
		else 1.0
	)
	var applied_damage := float(
		defender.call(
			"receive_combat_hit",
			move,
			damage,
			blocked,
			attack_direction,
			knockback_direction,
			knockback_scale,
			air_hit_count,
			juggle_gravity_scale,
			defender_airborne
		)
	)

	if blocked:
		attacker.call("gain_combat_meter", move.meter_gain_block)
		attacker.call("end_combo")
		_apply_block_pushback(attacker, defender, move, knockback_direction)
	else:
		attacker.call(
			"record_combat_hit",
			move.id,
			applied_damage,
			is_air_hit,
			move.juggle_gravity_add,
			is_air_normal
		)
		var meter_gain := move.meter_gain_hit
		var combo_count := int(attacker.call("get_combo_hit_count"))
		attacker.call("gain_combat_meter", meter_gain, combo_count)
	attacker.call("apply_hitstop", move.hitstop)
	defender.call("apply_hitstop", move.hitstop)
	attacker.emit_signal("hit_landed", attacker, defender, move)
	return {"outcome": outcome, "damage": applied_damage}


static func _apply_block_pushback(
	attacker: Node,
	defender: Node,
	move: CombatMoveData,
	knockback_direction: float
) -> void:
	var defender_velocity: Vector2 = defender.get("velocity")
	var attacker_velocity: Vector2 = attacker.get("velocity")
	defender.set(
		"velocity",
		Vector2(knockback_direction * move.block_pushback, defender_velocity.y)
	)
	attacker.set(
		"velocity",
		Vector2(-knockback_direction * move.attacker_block_pushback, attacker_velocity.y)
	)
