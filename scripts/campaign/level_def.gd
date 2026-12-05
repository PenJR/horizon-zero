class_name CampaignLevelDef
extends Resource

@export_range(1, 5, 1) var level_no: int = 1
@export var opponent: String = "Rival"
@export var opponent_character: String = "fighter"
@export_range(0, 4, 1) var stage: int = 0
@export var ai_profile: CampaignAIProfile
@export_range(1.0, 300.0, 1.0) var round_time: float = 60.0
@export_range(1, 3, 1) var rounds_to_win: int = 1
@export var modifier: String = "Standard fight"
@export_multiline var goal_text: String = "Defeat the rival."
@export_range(500.0, 2000.0, 50.0) var opponent_health: float = 1000.0
@export var opponent_color: Color = Color("#ff5868")
@export_range(0.0, 1.0, 0.05) var two_star_health_ratio: float = 0.35
@export_range(0.0, 1.0, 0.05) var two_star_time_ratio: float = 0.35
@export_range(0, 25, 1) var two_star_combo_hits: int = 4
@export_range(0.0, 1.0, 0.05) var three_star_health_ratio: float = 0.7
@export_range(0.0, 1.0, 0.05) var three_star_time_ratio: float = 0.25
@export_range(0, 25, 1) var three_star_combo_hits: int = 3
