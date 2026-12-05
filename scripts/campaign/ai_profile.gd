class_name CampaignAIProfile
extends Resource

@export var difficulty_name: String = "Normal"
@export_enum("rushdown", "zoner") var behavior_style: String = "rushdown"
@export_range(1, 60, 1) var reaction_frames: int = 20
@export_range(0.0, 1.0, 0.05) var block_chance: float = 0.2
@export_range(0.0, 1.0, 0.05) var combo_usage: float = 0.35
@export_range(0.1, 1.0, 0.05) var aggression: float = 0.65
@export_range(0.0, 1.0, 0.05) var special_usage: float = 0.2
@export_range(0.0, 1.0, 0.05) var dodge_chance: float = 0.1
@export_range(0.0, 1.0, 0.05) var whiff_punish_chance: float = 0.2
@export_range(0.0, 1.0, 0.05) var anti_air_chance: float = 0.2
@export_range(0.0, 1.0, 0.05) var charge_usage: float = 0.0
@export_range(1, 3, 1) var max_charge_level: int = 1
