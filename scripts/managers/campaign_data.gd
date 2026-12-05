class_name CampaignData
extends RefCounted

const LEVELS: Array[CampaignLevelDef] = [
	preload("res://resources/campaign/level_01.tres"),
	preload("res://resources/campaign/level_02.tres"),
	preload("res://resources/campaign/level_03.tres"),
	preload("res://resources/campaign/level_04.tres"),
	preload("res://resources/campaign/level_05.tres")
]


## Returns a copy of the definition for a campaign level.
static func get_level(level_number: int) -> CampaignLevelDef:
	if level_number < 1 or level_number > LEVELS.size():
		push_error("Invalid campaign level: %d" % level_number)
		return null
	return LEVELS[level_number - 1].duplicate(true) as CampaignLevelDef
