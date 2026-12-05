class_name CharacterStats
extends Resource

@export var character_id: StringName = &"fighter"
@export var display_name: String = "Fighter"
@export_range(100.0, 2000.0, 10.0) var health: float = 1000.0
@export_range(50.0, 600.0, 5.0) var walk_speed: float = 290.0
@export_range(100.0, 1000.0, 5.0) var dash_speed: float = 700.0
@export_range(100.0, 1000.0, 5.0) var back_dash_speed: float = 500.0
@export_range(1, 60, 1) var forward_dash_frames: int = 12
@export_range(1, 60, 1) var back_dash_frames: int = 9
@export_range(-1000.0, -100.0, 5.0) var jump_velocity: float = -560.0
@export_range(0.5, 1.0, 0.01) var air_jump_velocity_multiplier: float = 0.82
@export_range(0, 3, 1) var max_air_jumps: int = 1
@export var air_dash_enabled: bool = true
@export_range(100.0, 1200.0, 5.0) var air_dash_speed: float = 620.0
@export_range(1, 60, 1) var air_dash_frames: int = 10
@export_range(0, 20, 1) var back_dash_invulnerable_frames: int = 6
@export_range(50.0, 900.0, 10.0) var preferred_range: float = 150.0
@export var hurtbox_size: Vector2 = Vector2(54.0, 94.0)
@export_range(0.3, 0.9, 0.01) var crouch_height_ratio: float = 0.62
@export var color: Color = Color("#38a9ff")
@export_range(0, 240, 1) var projectile_cooldown_frames: int = 30
@export_range(1, 3, 1) var max_air_specials: int = 1
@export_range(1, 120, 1) var charge_lv2_frames: int = 25
@export_range(1, 180, 1) var charge_lv3_frames: int = 50
@export_range(0.1, 1.0, 0.05) var charge_walk_speed_scale: float = 0.5
