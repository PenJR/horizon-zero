extends Node

const STAGE_PATHS: Array[String] = [
	"res://assets/backgrounds/Stage1.jpg",
	"res://assets/backgrounds/Stage2.jpg",
	"res://assets/backgrounds/Stage3.jpg",
	"res://assets/backgrounds/Stage4.png",
	"res://assets/backgrounds/Stage5.png"
]
const CHARACTER_TYPES: Array[String] = ["fighter", "shooter"]
const CHARACTER_STATS_RESOURCES: Dictionary = {
	"fighter": preload("res://resources/characters/fighter/stats.tres"),
	"shooter": preload("res://resources/characters/shooter/stats.tres")
}
const CHARACTER_MOVE_SET_RESOURCES: Dictionary = {
	"fighter": preload("res://resources/characters/fighter/move_set.tres"),
	"shooter": preload("res://resources/characters/shooter/move_set.tres")
}
const PLAYER_ACTIONS: Array[String] = [
	"left", "right", "up", "down", "attack", "medium", "heavy", "special", "block"
]
const ACTION_LABELS: Array[String] = [
	"Move Left", "Move Right", "Jump", "Crouch", "Light", "Medium", "Heavy", "Special", "Block"
]
const DEFAULT_KEY_BINDINGS: Dictionary = {
	"p1_left": KEY_A,
	"p1_right": KEY_D,
	"p1_up": KEY_W,
	"p1_down": KEY_S,
	"p1_attack": KEY_F,
	"p1_medium": KEY_T,
	"p1_heavy": KEY_Y,
	"p1_special": KEY_G,
	"p1_block": KEY_H,
	"p2_left": KEY_LEFT,
	"p2_right": KEY_RIGHT,
	"p2_up": KEY_UP,
	"p2_down": KEY_DOWN,
	"p2_attack": KEY_K,
	"p2_medium": KEY_U,
	"p2_heavy": KEY_I,
	"p2_special": KEY_O,
	"p2_block": KEY_L
}
const SETTINGS_PATH: String = "user://controls.cfg"
const PROGRESS_PATH: String = "user://save.cfg"
const CAMPAIGN_LEVEL_COUNT: int = 5
const AUDIO_BUS_NAMES: Array[String] = ["Music", "SFX"]

signal settings_changed
signal progress_changed

var training_mode: bool = false
var campaign_mode: bool = false
var selected_stage: int = 0
var player_one_character: String = "fighter"
var player_two_character: String = "fighter"
var unlocked_level: int = 1
var best_stars: Dictionary = {1: 0, 2: 0, 3: 0, 4: 0, 5: 0}
var current_level: int = 1
var mode: String = "offline"
var last_host_ip: String = ""
var last_result: Dictionary = {}
var sound_enabled: bool = true
var sound_on: bool = true
var music_vol: float = 1.0
var sfx_vol: float = 1.0
var vibration: bool = true
var screen_shake: bool = true
var touch_button_size: float = 1.0
var touch_button_opacity: float = 0.6
var touch_controls_enabled: bool = false
var touch_size: float = 1.0
var touch_opacity: float = 0.6
var touch_layout: String = "right-handed"
var language: String = "en"
var key_bindings: Dictionary = DEFAULT_KEY_BINDINGS.duplicate()

var _progress := ConfigFile.new()
var _legacy_settings := ConfigFile.new()


## Loads saved progress and settings, migrates legacy key bindings, and applies them.
func _ready() -> void:
	var progress_available := load_progress()
	var legacy_error := _legacy_settings.load(SETTINGS_PATH)
	if legacy_error != OK and legacy_error != ERR_FILE_NOT_FOUND:
		push_warning("Could not load legacy control settings (error %d); applying saved/default bindings." % legacy_error)
	for action in DEFAULT_KEY_BINDINGS:
		var keycode: int = int(DEFAULT_KEY_BINDINGS[action])
		if _progress.has_section_key("controls", action):
			keycode = int(_progress.get_value("controls", action, keycode))
		elif legacy_error == OK:
			keycode = int(_legacy_settings.get_value("controls", action, keycode))
		key_bindings[action] = keycode
		_apply_key_binding(action, keycode)
	if progress_available:
		if not save_progress():
			push_error("Could not initialize or migrate campaign save data.")


## Returns whether the requested campaign level is currently unlocked.
func is_unlocked(level_number: int) -> bool:
	return level_number >= 1 and level_number <= CAMPAIGN_LEVEL_COUNT and level_number <= unlocked_level


## Returns the best saved star rating for a campaign level.
func get_best_stars(level_number: int) -> int:
	if level_number < 1 or level_number > CAMPAIGN_LEVEL_COUNT:
		push_error("Invalid campaign level: %d" % level_number)
		return 0
	return int(best_stars.get(level_number, 0))


## Records a campaign clear and persists it, rejecting online matches and invalid results.
func complete_level(level_number: int, stars: int) -> bool:
	if mode == "online":
		push_error("Online matches cannot change campaign progress.")
		return false
	if not is_unlocked(level_number) or stars < 1 or stars > 3:
		push_error("Invalid campaign completion: level %d, stars %d" % [level_number, stars])
		return false
	var previous_stars := get_best_stars(level_number)
	var previous_unlocked_level := unlocked_level
	best_stars[level_number] = maxi(previous_stars, stars)
	unlocked_level = mini(CAMPAIGN_LEVEL_COUNT, maxi(unlocked_level, level_number + 1))
	if save_progress():
		progress_changed.emit()
		return true
	best_stars[level_number] = previous_stars
	unlocked_level = previous_unlocked_level
	return false


## Writes campaign progress, settings, and key bindings to user://save.cfg.
func save_progress() -> bool:
	_progress.set_value("campaign", "unlocked_level", unlocked_level)
	_progress.set_value("campaign", "best_stars", best_stars)
	_progress.set_value("campaign", "current_level", current_level)
	_progress.set_value("campaign", "selected_stage", selected_stage)
	_progress.set_value("campaign", "player_one_character", player_one_character)
	_progress.set_value("campaign", "player_two_character", player_two_character)
	_progress.set_value("settings", "music_vol", music_vol)
	_progress.set_value("settings", "sfx_vol", sfx_vol)
	_progress.set_value("settings", "sound_on", sound_on)
	_progress.set_value("settings", "vibration", vibration)
	_progress.set_value("settings", "screen_shake", screen_shake)
	_progress.set_value("settings", "touch_button_size", touch_button_size)
	_progress.set_value("settings", "touch_button_opacity", touch_button_opacity)
	_progress.set_value("settings", "touch_controls_enabled", touch_controls_enabled)
	_progress.set_value("settings", "touch_size", touch_size)
	_progress.set_value("settings", "touch_opacity", touch_opacity)
	_progress.set_value("settings", "touch_layout", touch_layout)
	_progress.set_value("settings", "language", language)
	_progress.set_value("online", "last_host_ip", last_host_ip)
	for action in key_bindings:
		_progress.set_value("controls", action, int(key_bindings[action]))
	var error := _progress.save(PROGRESS_PATH)
	if error != OK:
		push_error("Could not save campaign progress (error %d)." % error)
		return false
	return true


## Loads saved values; a missing file initializes defaults, and a corrupt file is preserved.
func load_progress() -> bool:
	_reset_progress_defaults()
	var loaded_progress := ConfigFile.new()
	var error := loaded_progress.load(PROGRESS_PATH)
	if error == ERR_FILE_NOT_FOUND:
		_progress = ConfigFile.new()
		return true
	if error != OK:
		_progress = ConfigFile.new()
		push_warning("Could not load campaign progress (error %d); using defaults without overwriting the damaged file." % error)
		return false
	_progress = loaded_progress
	unlocked_level = clampi(int(_progress.get_value("campaign", "unlocked_level", 1)), 1, CAMPAIGN_LEVEL_COUNT)
	current_level = clampi(int(_progress.get_value("campaign", "current_level", 1)), 1, CAMPAIGN_LEVEL_COUNT)
	selected_stage = clampi(int(_progress.get_value("campaign", "selected_stage", 0)), 0, STAGE_PATHS.size() - 1)
	player_one_character = _valid_saved_character(str(_progress.get_value("campaign", "player_one_character", "fighter")))
	player_two_character = _valid_saved_character(str(_progress.get_value("campaign", "player_two_character", "fighter")))
	var saved_stars: Variant = _progress.get_value("campaign", "best_stars", best_stars)
	if saved_stars is Dictionary:
		for level_number in range(1, CAMPAIGN_LEVEL_COUNT + 1):
			best_stars[level_number] = clampi(int(saved_stars.get(level_number, saved_stars.get(str(level_number), 0))), 0, 3)
	elif saved_stars is Array:
		for index in range(mini(CAMPAIGN_LEVEL_COUNT, saved_stars.size())):
			best_stars[index + 1] = clampi(int(saved_stars[index]), 0, 3)
	music_vol = clampf(float(_progress.get_value("settings", "music_vol", 1.0)), 0.0, 1.0)
	sfx_vol = clampf(float(_progress.get_value("settings", "sfx_vol", 1.0)), 0.0, 1.0)
	sound_on = bool(_progress.get_value("settings", "sound_on", _progress.get_value("settings", "sound_enabled", true)))
	sound_enabled = sound_on
	vibration = bool(_progress.get_value("settings", "vibration", true))
	screen_shake = bool(_progress.get_value("settings", "screen_shake", true))
	touch_button_size = clampf(float(_progress.get_value("settings", "touch_button_size", 1.0)), 0.7, 1.5)
	touch_button_opacity = clampf(float(_progress.get_value("settings", "touch_button_opacity", 0.6)), 0.2, 1.0)
	touch_controls_enabled = bool(_progress.get_value("settings", "touch_controls_enabled", false))
	touch_size = clampf(float(_progress.get_value("settings", "touch_size", touch_button_size)), 0.7, 1.3)
	touch_opacity = clampf(float(_progress.get_value("settings", "touch_opacity", touch_button_opacity)), 0.3, 1.0)
	touch_layout = _valid_touch_layout(str(_progress.get_value("settings", "touch_layout", "right-handed")))
	language = str(_progress.get_value("settings", "language", "en"))
	last_host_ip = str(_progress.get_value("online", "last_host_ip", ""))
	_apply_sound_setting()
	_apply_audio_volumes()
	return true


## Saves the most recently entered online host address.
func set_last_host_ip(ip: String) -> bool:
	var previous_ip := last_host_ip
	last_host_ip = ip.strip_edges()
	_progress.set_value("online", "last_host_ip", last_host_ip)
	var error := _progress.save(PROGRESS_PATH)
	if error != OK:
		last_host_ip = previous_ip
		push_error("Could not save the last online host IP (error %d)." % error)
		return false
	return true


## Updates the saved sound preference and rolls back if persistence fails.
func set_sound_enabled(enabled: bool) -> bool:
	var previous_value := sound_on
	sound_enabled = enabled
	sound_on = enabled
	_apply_sound_setting()
	if save_progress():
		settings_changed.emit()
		return true
	sound_enabled = previous_value
	sound_on = previous_value
	_apply_sound_setting()
	return false


## Updates a supported setting, applies it immediately, and persists the change.
func set_setting(setting_name: String, value: Variant) -> bool:
	if setting_name in ["sound_on", "sound_enabled"]:
		if typeof(value) != TYPE_BOOL:
			push_error("Sound setting must be a bool.")
			return false
		return set_sound_enabled(bool(value))

	var previous_settings := _settings_snapshot()
	match setting_name:
		"music_vol", "sfx_vol", "touch_button_size", "touch_button_opacity", "touch_size", "touch_opacity":
			if typeof(value) not in [TYPE_INT, TYPE_FLOAT]:
				push_error("Setting %s must be numeric." % setting_name)
				return false
			var numeric_value := float(value)
			match setting_name:
				"music_vol":
					music_vol = clampf(numeric_value, 0.0, 1.0)
				"sfx_vol":
					sfx_vol = clampf(numeric_value, 0.0, 1.0)
				"touch_button_size":
					touch_button_size = clampf(numeric_value, 0.7, 1.5)
					touch_size = clampf(numeric_value, 0.7, 1.3)
				"touch_button_opacity":
					touch_button_opacity = clampf(numeric_value, 0.2, 1.0)
					touch_opacity = clampf(numeric_value, 0.3, 1.0)
				"touch_size":
					touch_size = clampf(numeric_value, 0.7, 1.3)
					touch_button_size = touch_size
				"touch_opacity":
					touch_opacity = clampf(numeric_value, 0.3, 1.0)
					touch_button_opacity = touch_opacity
		"touch_controls_enabled":
			if typeof(value) != TYPE_BOOL:
				push_error("Touch controls enabled setting must be a bool.")
				return false
			touch_controls_enabled = bool(value)
		"touch_layout":
			if typeof(value) != TYPE_STRING:
				push_error("Setting %s must be a string." % setting_name)
				return false
			if str(value) not in ["right-handed", "left-handed"]:
				push_error("Unsupported touch layout: %s" % value)
				return false
			touch_layout = str(value)
		"vibration", "screen_shake":
			if typeof(value) != TYPE_BOOL:
				push_error("Setting %s must be a bool." % setting_name)
				return false
			if setting_name == "vibration":
				vibration = bool(value)
			else:
				screen_shake = bool(value)
		"language":
			if typeof(value) != TYPE_STRING or str(value).strip_edges().is_empty():
				push_error("Language setting must be a non-empty string.")
				return false
			language = str(value).strip_edges()
		_:
			push_error("Unknown setting: %s" % setting_name)
			return false

	_apply_audio_volumes()
	if not save_progress():
		_restore_settings_snapshot(previous_settings)
		_apply_audio_volumes()
		_apply_sound_setting()
		return false
	settings_changed.emit()
	return true


## Resets campaign unlocks and stars while leaving the player's settings intact.
func reset_progress() -> bool:
	var previous_unlocked_level := unlocked_level
	var previous_best_stars := best_stars.duplicate(true)
	var previous_current_level := current_level
	unlocked_level = 1
	best_stars = {1: 0, 2: 0, 3: 0, 4: 0, 5: 0}
	current_level = 1
	if save_progress():
		progress_changed.emit()
		return true
	unlocked_level = previous_unlocked_level
	best_stars = previous_best_stars
	current_level = previous_current_level
	return false


## Compatibility wrapper for existing campaign UI.
func reset_campaign_progress() -> bool:
	return reset_progress()


## Applies the sound preference to the master bus.
func _apply_sound_setting() -> void:
	if AudioServer.get_bus_count() > 0:
		AudioServer.set_bus_mute(0, not sound_on)


## Applies saved Music/SFX volume levels when those buses exist.
func _apply_audio_volumes() -> void:
	for bus_name in AUDIO_BUS_NAMES:
		var bus_index := AudioServer.get_bus_index(bus_name)
		if bus_index < 0:
			continue
		var volume := music_vol if bus_name == "Music" else sfx_vol
		AudioServer.set_bus_volume_linear(bus_index, volume)


## Selects a valid stage and stores it in GameState.
func select_stage(stage_index: int) -> bool:
	if stage_index < 0 or stage_index >= STAGE_PATHS.size():
		push_error("Invalid stage index: %d" % stage_index)
		return false
	var previous_stage := selected_stage
	selected_stage = stage_index
	if not save_progress():
		selected_stage = previous_stage
		return false
	progress_changed.emit()
	return true


## Selects a valid fighter type for one player.
func select_character(player_number: int, character_type: String) -> bool:
	if player_number < 1 or player_number > 2:
		push_error("Invalid player number: %d" % player_number)
		return false
	if not CHARACTER_TYPES.has(character_type):
		push_error("Invalid character type: %s" % character_type)
		return false
	var previous_character := player_one_character if player_number == 1 else player_two_character
	if player_number == 1:
		player_one_character = character_type
	else:
		player_two_character = character_type
	if not save_progress():
		if player_number == 1:
			player_one_character = previous_character
		else:
			player_two_character = previous_character
		return false
	progress_changed.emit()
	return true


## Returns the data-driven stats resource for a supported character.
func get_character_stats(character_type: String) -> CharacterStats:
	var stats: Variant = CHARACTER_STATS_RESOURCES.get(character_type)
	if stats is CharacterStats:
		return stats
	push_error("No CharacterStats resource configured for character: %s" % character_type)
	return null


## Returns the data-driven move set resource for a supported character.
func get_character_move_set(character_type: String) -> CombatMoveSet:
	var character_move_set: Variant = CHARACTER_MOVE_SET_RESOURCES.get(character_type)
	if character_move_set is CombatMoveSet:
		return character_move_set
	push_error("No CombatMoveSet resource configured for character: %s" % character_type)
	return null


## Returns the active physical key binding for an input action.
func get_key_binding(action: String) -> int:
	if not DEFAULT_KEY_BINDINGS.has(action):
		push_error("Unknown control action: %s" % action)
		return 0
	return int(key_bindings.get(action, DEFAULT_KEY_BINDINGS[action]))


## Changes a key binding, swaps conflicts, persists it, and restores state on failure.
func set_key_binding(action: String, keycode: int) -> bool:
	if not DEFAULT_KEY_BINDINGS.has(action) or keycode == 0:
		push_error("Invalid control binding: %s" % action)
		return false
	var previous_bindings := key_bindings.duplicate(true)
	var previous_keycode := get_key_binding(action)
	var conflicting_action := ""
	for other_action in DEFAULT_KEY_BINDINGS:
		if other_action != action and get_key_binding(other_action) == keycode:
			conflicting_action = other_action
			break

	_apply_key_binding(action, keycode)
	if not conflicting_action.is_empty():
		_apply_key_binding(conflicting_action, previous_keycode)
	key_bindings[action] = keycode
	if not conflicting_action.is_empty():
		key_bindings[conflicting_action] = previous_keycode
	if not save_progress():
		key_bindings = previous_bindings
		_apply_key_binding(action, previous_keycode)
		if not conflicting_action.is_empty():
			_apply_key_binding(conflicting_action, keycode)
		return false
	if not _save_settings():
		key_bindings = previous_bindings
		_apply_key_binding(action, previous_keycode)
		if not conflicting_action.is_empty():
			_apply_key_binding(conflicting_action, keycode)
		save_progress()
		_save_settings()
		return false
	settings_changed.emit()
	return true


## Restores default key bindings and saves them to user://save.cfg.
func reset_key_bindings() -> bool:
	var previous_bindings := key_bindings.duplicate(true)
	for action in DEFAULT_KEY_BINDINGS:
		var keycode: int = DEFAULT_KEY_BINDINGS[action]
		key_bindings[action] = keycode
		_apply_key_binding(action, keycode)
	if save_progress() and _save_settings():
		settings_changed.emit()
		return true
	key_bindings = previous_bindings
	for action in key_bindings:
		_apply_key_binding(action, int(key_bindings[action]))
	save_progress()
	_save_settings()
	return false


## Replaces one InputMap action's keyboard event with a physical key event.
func _apply_key_binding(action: String, keycode: int) -> void:
	if not InputMap.has_action(action):
		push_error("Input action is not defined: %s" % action)
		return
	InputMap.action_erase_events(action)
	var key_event := InputEventKey.new()
	key_event.device = -1
	key_event.physical_keycode = keycode
	InputMap.action_add_event(action, key_event)


## Saves the legacy controls.cfg file for compatibility with older project builds.
func _save_settings() -> bool:
	for action in key_bindings:
		_legacy_settings.set_value("controls", action, int(key_bindings[action]))
	var error := _legacy_settings.save(SETTINGS_PATH)
	if error != OK:
		push_error("Could not save control settings (error %d)." % error)
		return false
	return true


## Loads a selected stage texture and reports resource-loading errors.
func get_selected_stage_texture() -> Texture2D:
	var texture := load(STAGE_PATHS[selected_stage]) as Texture2D
	if texture == null:
		push_error("Could not load stage background: %s" % STAGE_PATHS[selected_stage])
	return texture


func _reset_progress_defaults() -> void:
	unlocked_level = 1
	best_stars = {1: 0, 2: 0, 3: 0, 4: 0, 5: 0}
	current_level = 1
	selected_stage = 0
	player_one_character = "fighter"
	player_two_character = "fighter"
	last_host_ip = ""
	sound_enabled = true
	sound_on = true
	music_vol = 1.0
	sfx_vol = 1.0
	vibration = true
	screen_shake = true
	touch_button_size = 1.0
	touch_button_opacity = 0.6
	touch_controls_enabled = false
	touch_size = 1.0
	touch_opacity = 0.6
	touch_layout = "right-handed"
	language = "en"
	key_bindings = DEFAULT_KEY_BINDINGS.duplicate(true)


func _valid_saved_character(character_type: String) -> String:
	if CHARACTER_TYPES.has(character_type):
		return character_type
	push_warning("Ignoring unsupported saved character: %s" % character_type)
	return CHARACTER_TYPES[0]


func _settings_snapshot() -> Dictionary:
	return {
		"music_vol": music_vol,
		"sfx_vol": sfx_vol,
		"sound_on": sound_on,
		"sound_enabled": sound_enabled,
		"vibration": vibration,
		"screen_shake": screen_shake,
		"touch_button_size": touch_button_size,
		"touch_button_opacity": touch_button_opacity,
		"touch_controls_enabled": touch_controls_enabled,
		"touch_size": touch_size,
		"touch_opacity": touch_opacity,
		"touch_layout": touch_layout,
		"language": language
	}


func _restore_settings_snapshot(snapshot: Dictionary) -> void:
	music_vol = float(snapshot["music_vol"])
	sfx_vol = float(snapshot["sfx_vol"])
	sound_on = bool(snapshot["sound_on"])
	sound_enabled = bool(snapshot["sound_enabled"])
	vibration = bool(snapshot["vibration"])
	screen_shake = bool(snapshot["screen_shake"])
	touch_button_size = float(snapshot["touch_button_size"])
	touch_button_opacity = float(snapshot["touch_button_opacity"])
	touch_controls_enabled = bool(snapshot["touch_controls_enabled"])
	touch_size = float(snapshot["touch_size"])
	touch_opacity = float(snapshot["touch_opacity"])
	touch_layout = str(snapshot["touch_layout"])
	language = str(snapshot["language"])


func _valid_touch_layout(layout: String) -> String:
	if layout in ["right-handed", "left-handed"]:
		return layout
	push_warning("Ignoring unsupported touch layout: %s" % layout)
	return "right-handed"
