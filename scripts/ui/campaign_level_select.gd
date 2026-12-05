extends Control

const ARENA_SCENE: PackedScene = preload("res://scenes/game/arena.tscn")

var status_label: Label
var _title_press_count: int = 0
var _reset_button: Button
var _reset_confirmation: ConfirmationDialog


func _ready() -> void:
	_build_screen()


func _build_screen() -> void:
	var background := TextureRect.new()
	background.texture = GameState.get_selected_stage_texture()
	background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)

	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.04, 0.09, 0.86)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var content := VBoxContainer.new()
	content.custom_minimum_size = Vector2(1080, 0)
	content.add_theme_constant_override("separation", 14)
	center.add_child(content)

	var title := Button.new()
	title.text = "CAMPAIGN"
	title.flat = true
	title.focus_mode = Control.FOCUS_NONE
	title.custom_minimum_size.y = 48
	title.add_theme_font_size_override("font_size", 38)
	title.add_theme_color_override("font_color", Color.WHITE)
	title.pressed.connect(_on_title_pressed)
	content.add_child(title)

	var description := Label.new()
	description.text = "Choose a level. Clear it to unlock the next fight."
	description.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	description.add_theme_font_size_override("font_size", 18)
	description.add_theme_color_override("font_color", Color("#7ed7ff"))
	content.add_child(description)

	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	content.add_child(grid)

	for level_number in range(1, GameState.CAMPAIGN_LEVEL_COUNT + 1):
		grid.add_child(_make_level_button(level_number))

	status_label = Label.new()
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label.add_theme_color_override("font_color", Color("#e0eaf4"))
	content.add_child(status_label)

	_reset_button = Button.new()
	_reset_button.text = "DEBUG: RESET CAMPAIGN PROGRESS"
	_reset_button.visible = false
	_reset_button.custom_minimum_size = Vector2(300, 40)
	_reset_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_reset_button.pressed.connect(_confirm_reset_progress)
	content.add_child(_reset_button)

	var back_button := Button.new()
	back_button.text = "BACK TO MENU"
	back_button.custom_minimum_size = Vector2(260, 46)
	back_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back_button.pressed.connect(_return_to_menu)
	content.add_child(back_button)

	_reset_confirmation = ConfirmationDialog.new()
	_reset_confirmation.title = "Reset Campaign"
	_reset_confirmation.dialog_text = "Reset all unlocked levels and best stars?"
	_reset_confirmation.confirmed.connect(_reset_progress)
	add_child(_reset_confirmation)


func _make_level_button(level_number: int) -> Button:
	var level_data := CampaignData.get_level(level_number)
	if level_data == null:
		push_error("Could not load campaign level %d." % level_number)
		return Button.new()
	var unlocked := GameState.is_unlocked(level_number)
	var stars: int = GameState.get_best_stars(level_number)
	var star_text := "★".repeat(stars) if stars > 0 else "—"
	var lock_text := "" if unlocked else "\n🔒 LOCKED"
	var button := Button.new()
	button.text = "LEVEL %d  /  %s\nSTAGE %d  •  %s\n%s  •  %d SEC\nBEST: %s%s" % [
		level_number,
		level_data.opponent,
		level_data.stage + 1,
		level_data.ai_profile.difficulty_name,
		level_data.modifier,
		int(level_data.round_time),
		star_text,
		lock_text
	]
	button.custom_minimum_size = Vector2(340, 160)
	button.focus_mode = Control.FOCUS_ALL
	button.disabled = not unlocked
	button.add_theme_font_size_override("font_size", 18)
	button.pressed.connect(_start_level.bind(level_number))
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color("#183049") if unlocked else Color("#202633")
	panel.border_color = Color("#65d0ff") if unlocked else Color("#59616b")
	panel.set_border_width_all(2)
	panel.set_corner_radius_all(8)
	button.add_theme_stylebox_override("normal", panel)
	var hover := panel.duplicate() as StyleBoxFlat
	hover.bg_color = Color("#294662")
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("focus", hover)
	return button


func _start_level(level_number: int) -> void:
	if not GameState.is_unlocked(level_number):
		status_label.text = "Clear the previous level to unlock this fight."
		return
	var level_data := CampaignData.get_level(level_number)
	if level_data == null:
		status_label.text = "Could not load level %d data." % level_number
		return
	var previous_level := GameState.current_level
	GameState.mode = "offline"
	GameState.training_mode = false
	GameState.campaign_mode = true
	GameState.current_level = level_number
	if not GameState.select_stage(level_data.stage):
		GameState.current_level = previous_level
		status_label.text = "Could not select the campaign stage."
		return
	var error := get_tree().change_scene_to_packed(ARENA_SCENE)
	if error != OK:
		status_label.text = "Could not start level %d (error %d)." % [level_number, error]


func _on_title_pressed() -> void:
	_title_press_count += 1
	if _title_press_count >= 5:
		_reset_button.visible = true
		status_label.text = "Debug reset unlocked."


func _confirm_reset_progress() -> void:
	_reset_confirmation.popup_centered()


func _reset_progress() -> void:
	if not GameState.reset_campaign_progress():
		status_label.text = "Could not save the reset."
		return
	var error := get_tree().reload_current_scene()
	if error != OK:
		status_label.text = "Progress reset, but the level list could not reload (error %d)." % error


func _return_to_menu() -> void:
	call_deferred("_change_to_main_menu")


func _change_to_main_menu() -> void:
	var menu_scene := load("res://scenes/menus/main_menu.tscn") as PackedScene
	if menu_scene == null:
		push_error("Could not load the main menu scene.")
		return
	var error := get_tree().change_scene_to_packed(menu_scene)
	if error != OK:
		status_label.text = "Could not return to the menu (error %d)." % error
