class_name CombatMoveData
extends Resource

enum HitType {
	LOW,
	MID,
	HIGH
}

@export var id: StringName = &""
@export var animation_name: StringName = &"attack"
@export_range(0, 120, 1) var startup: int = 1
@export_range(1, 120, 1) var active: int = 1
@export_range(0, 240, 1) var recovery: int = 1
@export_range(0.0, 999.0, 0.1) var damage: float = 0.0
@export_range(0.0, 100.0, 0.1) var meter_gain_hit: float = 0.0
@export_range(0.0, 100.0, 0.1) var meter_gain_block: float = 0.0
@export_range(0, 240, 1) var hitstun: int = 1
@export_range(0, 240, 1) var blockstun: int = 1
@export_range(0, 60, 1) var hitstop: int = 0
@export var knockback: Vector2 = Vector2.ZERO
@export var air_knockback: Vector2 = Vector2.ZERO
@export var ground_knockback: Vector2 = Vector2.ZERO
@export var launch_velocity: Vector2 = Vector2.ZERO
@export_range(0.0, 2000.0, 10.0) var block_pushback: float = 120.0
@export_range(0.0, 2000.0, 10.0) var attacker_block_pushback: float = 80.0
@export_range(0.0, 1.0, 0.01) var juggle_gravity_add: float = 0.15
@export_range(0.0, 1000.0, 10.0) var air_hit_lift: float = 250.0
@export var hit_type: HitType = HitType.MID
@export var air_hit_type: HitType = HitType.HIGH
@export var is_launcher: bool = false
@export var causes_knockdown: bool = false
@export var is_special: bool = false
@export var is_projectile: bool = false
@export_range(0.0, 2000.0, 10.0) var projectile_speed: float = 0.0
@export_range(1, 600, 1) var projectile_lifetime_frames: int = 120
@export var projectile_size: Vector2 = Vector2(32.0, 18.0)
@export var projectile_pierce: bool = false
@export_range(1, 2, 1) var projectile_count: int = 1
@export_range(1, 10, 1) var multi_hit_count: int = 1
@export_range(1, 60, 1) var multi_hit_interval: int = 3
@export_range(0.0, 1500.0, 10.0) var lunge_speed: float = 0.0
@export var hitbox_rect: Rect2 = Rect2(0.0, -50.0, 64.0, 42.0)
@export var cancel_into: Array[StringName] = []
@export_range(0, 120, 1) var cancel_start_frame: int = 0
@export_range(0, 120, 1) var cancel_end_frame: int = 0
@export_range(0.0, 100.0, 0.1) var meter_cost: float = 0.0
@export_range(0.0, 1.0, 0.01) var chip_damage_ratio: float = 0.1
@export var invuln_frames: Vector2i = Vector2i.ZERO
@export var air_ok: bool = true
@export_range(0.0, 5.0, 0.05) var gravity_scale_after_hit: float = 1.0
@export_range(0, 240, 1) var cooldown_frames: int = 0
@export_range(0, 120, 1) var extra_recovery_frames: int = 12
@export var charged_lv2: CombatMoveData = null
@export var charged_lv3: CombatMoveData = null


## Converts this resource to the temporary dictionary shape used by legacy combat code.
func to_combat_dictionary() -> Dictionary:
	return {
		"startup_frames": startup,
		"active_frames": active,
		"recovery_frames": recovery,
		"damage": damage,
		"hitstun_frames": hitstun,
		"blockstun_frames": blockstun,
		"hitstop_frames": hitstop,
		"knockback": knockback.x,
		"ground_knockback": ground_knockback,
		"air_knockback": air_knockback,
		"launch_velocity": launch_velocity.y,
		"meter_on_hit": meter_gain_hit,
		"meter_on_block": meter_gain_block,
		"meter_cost": meter_cost,
		"chip_damage_ratio": chip_damage_ratio,
		"is_special": is_special,
		"is_projectile": is_projectile,
		"projectile_speed": projectile_speed,
		"projectile_lifetime_frames": projectile_lifetime_frames,
		"projectile_size": projectile_size,
		"projectile_pierce": projectile_pierce,
		"projectile_count": projectile_count,
		"multi_hit_count": multi_hit_count,
		"multi_hit_interval": multi_hit_interval,
		"lunge_speed": lunge_speed,
		"cancel_start_frame": cancel_start_frame,
		"cancel_end_frame": cancel_end_frame,
		"chain_into": cancel_into,
		"cooldown_frames": cooldown_frames,
		"extra_recovery_frames": extra_recovery_frames
	}
