class_name CombatRules
extends Resource

@export_range(0.0, 20.0, 0.5) var meter_gain_when_hit: float = 4.0
@export_range(0.0, 100.0, 1.0) var meter_max_value: float = 100.0
@export_range(0.0, 100.0, 0.1) var meter_gain_on_whiff: float = 1.0
@export_range(0.0, 1.0, 0.01) var hitstun_decay_per_hit: float = 0.05
@export_range(0.0, 1.0, 0.01) var minimum_hitstun_scale: float = 0.4
@export_range(0.0, 100.0, 0.1) var blocked_meter_gain: float = 2.0
@export_range(1, 25, 1) var early_combo_meter_start: int = 1
@export_range(1, 25, 1) var mid_combo_meter_start: int = 4
@export_range(1, 25, 1) var late_combo_meter_start: int = 7
@export_range(0.0, 1.0, 0.05) var early_combo_meter_multiplier: float = 1.0
@export_range(0.0, 1.0, 0.05) var mid_combo_meter_multiplier: float = 0.7
@export_range(0.0, 1.0, 0.05) var late_combo_meter_multiplier: float = 0.5
@export_range(1.0, 1000.0, 1.0) var walk_speed: float = 250.0
@export_range(1.0, 1200.0, 1.0) var forward_dash_speed: float = 700.0
@export_range(1.0, 1200.0, 1.0) var back_dash_speed: float = 500.0
@export_range(1, 60, 1) var forward_dash_frames: int = 12
@export_range(1, 60, 1) var back_dash_frames: int = 12
@export_range(0, 60, 1) var back_dash_invulnerable_frames: int = 6
@export_range(1, 60, 1) var dodge_roll_frames: int = 24
@export var dodge_invulnerable_frames: Vector2i = Vector2i(4, 14)
@export_range(1, 240, 1) var dodge_cooldown_frames: int = 45
@export_range(1, 30, 1) var dodge_pair_frames: int = 6
@export_range(0.0, 1500.0, 1.0) var dodge_speed: float = 900.0
@export_range(0.0, 100.0, 1.0) var dash_cancel_meter_cost: float = 25.0
@export_range(0, 90, 1) var combo_summary_frames: int = 90
@export_range(0, 60, 1) var hard_knockdown_frames: int = 6
@export_range(0, 60, 1) var getup_invulnerable_frames: int = 10
@export_range(1, 10, 1) var max_air_normals: int = 3
@export_range(1, 120, 1) var max_airborne_hitstun_frames: int = 60
@export_range(0, 5, 1) var air_startup_reduction_frames: int = 1
@export_range(0.0, 5000.0, 10.0) var gravity: float = 1800.0
@export_range(-2000.0, -1.0, 10.0) var jump_velocity: float = -680.0
@export_range(1.0, 5000.0, 10.0) var ground_acceleration: float = 2200.0
@export_range(1.0, 5000.0, 10.0) var ground_friction: float = 2600.0
@export_range(1.0, 5000.0, 10.0) var air_acceleration: float = 1000.0
@export_range(0.1, 2.0, 0.05) var round_duration_minutes: float = 1.0
@export_range(0, 30, 1) var combo_display_minimum_hits: int = 2
@export var combo_damage_scales: PackedFloat32Array = PackedFloat32Array([
	1.0, 0.9, 0.8, 0.7, 0.6, 0.5, 0.45, 0.4, 0.35, 0.3,
	0.28, 0.26, 0.24, 0.22, 0.2
])
@export_range(1, 3, 1) var best_of_rounds: int = 3
@export_range(1, 60, 1) var max_combo_hits: int = 25
@export_range(1, 10, 1) var max_move_repeats: int = 2
@export_range(1, 240, 1) var combo_reset_frames: int = 48
@export_range(1, 60, 1) var dash_double_tap_frames: int = 15
@export_range(0, 4, 1) var max_air_jumps: int = 1
@export_range(0.0, 1.0, 0.05) var juggle_gravity_scale_per_hit: float = 0.15
@export_range(1.0, 2.0, 0.1) var max_juggle_gravity_scale: float = 2.0
@export_range(0.0, 1.0, 0.01) var hitstun_horizontal_friction: float = 0.85
@export_range(0.0, 1.0, 0.01) var corner_knockback_transfer: float = 0.6
@export var training_infinite_health: bool = true
@export var training_infinite_meter: bool = false
@export_range(1, 12, 1) var input_buffer_frames: int = 6
@export_range(0.0, 1000.0, 10.0) var block_pushback: float = 120.0
@export_range(0.0, 1500.0, 10.0) var corner_pushback: float = 180.0
@export_range(0.0, 2000.0, 1.0) var arena_left_edge: float = 55.0
@export_range(0.0, 2000.0, 1.0) var arena_right_edge: float = 1225.0
@export_range(0.0, 300.0, 1.0) var corner_margin: float = 80.0
@export_range(60, 1800, 60) var training_record_max_frames: int = 600
@export_range(0.0, 1.0, 0.05) var crouch_speed_multiplier: float = 0.35
@export_range(0.0, 1.0, 0.05) var block_move_speed_multiplier: float = 0.25
@export_range(0.1, 1.0, 0.05) var air_jump_velocity_multiplier: float = 0.9
@export_range(1, 12, 1) var hit_flash_frames: int = 3
@export_range(0.0, 20.0, 0.5) var facing_deadzone: float = 2.0
@export_range(1.0, 400.0, 1.0) var ai_combat_range_min: float = 80.0
@export_range(1.0, 400.0, 1.0) var ai_combat_range_max: float = 170.0
@export_range(0.01, 1.0, 0.01) var screen_shake_duration: float = 0.12
@export_range(0.0, 20.0, 0.5) var screen_shake_x: float = 4.0
@export_range(0.0, 20.0, 0.5) var screen_shake_y: float = 3.0
@export_range(0, 12, 1) var super_cinematic_freeze_frames: int = 1
@export_range(1, 12, 1) var special_input_chord_frames: int = 3


func meter_gain_scale_for_combo_hit(hit_count: int) -> float:
	if hit_count >= late_combo_meter_start:
		return late_combo_meter_multiplier
	if hit_count >= mid_combo_meter_start:
		return mid_combo_meter_multiplier
	return early_combo_meter_multiplier
