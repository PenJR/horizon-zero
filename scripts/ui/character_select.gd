extends Control

const MENU_SCENE: PackedScene = preload("res://scenes/menus/main_menu.tscn")
const STAGE_SELECT_SCENE: PackedScene = preload("res://scenes/menus/stage_select.tscn")

var player_one_buttons: Dictionary = {}
var player_two_buttons: Dictionary = {}
var player_previews: Dictionary = {}
var player_preview_labels: Dictionary = {}
var status_label: Label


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
	shade.color = Color(0.02, 0.04, 0.09, 0.84)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var content := VBoxContainer.new()
	content.custom_minimum_size = Vector2(1120, 0)
	content.add_theme_constant_override("separation", 10)
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(content)

	var heading := Label.new()
	heading.text = "CHOOSE YOUR FIGHTER"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_size_override("font_size", 40)
	heading.add_theme_color_override("font_color", Color.WHITE)
	content.add_child(heading)

	var mode_label := Label.new()
	if GameState.training_mode:
		mode_label.text = "Choose your fighter and training partner"
	elif GameState.mode == "online":
		mode_label.text = "Choose your fighter for the LAN match"
	else:
		mode_label.text = "Set both sides before choosing an arena"
	mode_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mode_label.add_theme_font_size_override("font_size", 18)
	mode_label.add_theme_color_override("font_color", Color("#7ed7ff"))
	content.add_child(mode_label)

	var player_panels := HBoxContainer.new()
	player_panels.alignment = BoxContainer.ALIGNMENT_CENTER
	player_panels.add_theme_constant_override("separation", 22)
	content.add_child(player_panels)
	player_panels.add_child(_make_player_panel(1))
	player_panels.add_child(_make_player_panel(2))

	status_label = Label.new()
	status_label.text = "LIGHT  →  MEDIUM  →  HEAVY     •     Specials spend meter"
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label.add_theme_color_override("font_color", Color("#e0eaf4"))
	status_label.add_theme_font_size_override("font_size", 17)
	content.add_child(status_label)

	var continue_button := Button.new()
	continue_button.text = "CONTINUE  →  STAGE SELECT"
	continue_button.custom_minimum_size = Vector2(360, 58)
	continue_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	continue_button.add_theme_font_size_override("font_size", 19)
	continue_button.pressed.connect(_continue_to_stage_select)
	content.add_child(continue_button)

	var back_button := Button.new()
	back_button.text = "BACK TO MAIN MENU"
	back_button.custom_minimum_size = Vector2(360, 50)
	back_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back_button.pressed.connect(_return_to_menu)
	content.add_child(back_button)

	_update_selection_styles()
	_update_character_previews()
	(player_one_buttons[GameState.player_one_character] as Button).grab_focus()


func _make_player_panel(player_number: int) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(530, 340)
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.035, 0.075, 0.13, 0.96)
	panel_style.border_color = Color("#477499")
	panel_style.set_border_width_all(2)
	panel_style.set_corner_radius_all(12)
	panel_style.content_margin_left = 14
	panel_style.content_margin_right = 14
	panel_style.content_margin_top = 12
	panel_style.content_margin_bottom = 12
	panel.add_theme_stylebox_override("panel", panel_style)

	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 12)
	panel.add_child(content)

	var player_title := Label.new()
	player_title.text = "P%d  /  %s" % [player_number, "TRAINING PARTNER" if player_number == 2 and GameState.training_mode else ("PLAYER 2" if player_number == 2 else "PLAYER 1")]
	player_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	player_title.add_theme_font_size_override("font_size", 23)
	player_title.add_theme_color_override("font_color", Color("#a9dcff"))
	content.add_child(player_title)

	var preview_row := HBoxContainer.new()
	preview_row.alignment = BoxContainer.ALIGNMENT_CENTER
	preview_row.add_theme_constant_override("separation", 14)
	content.add_child(preview_row)

	var preview_frame := CenterContainer.new()
	preview_frame.custom_minimum_size = Vector2(190, 125)
	preview_row.add_child(preview_frame)
	var fighter_preview := ColorRect.new()
	fighter_preview.custom_minimum_size = Vector2(58, 94)
	fighter_preview.color = Color("#38a9ff")
	fighter_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview_frame.add_child(fighter_preview)
	player_previews[player_number] = fighter_preview

	var preview_label := Label.new()
	preview_label.custom_minimum_size = Vector2(220, 0)
	preview_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	preview_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	preview_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	preview_label.add_theme_font_size_override("font_size", 19)
	preview_row.add_child(preview_label)
	player_preview_labels[player_number] = preview_label

	var choices := HBoxContainer.new()
	choices.add_theme_constant_override("separation", 4)
	content.add_child(choices)

	var buttons: Dictionary = {}
	for character_type in GameState.CHARACTER_TYPES:
		var button := Button.new()
		button.text = _character_card_text(character_type)
		button.custom_minimum_size = Vector2(0, 130)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.focus_mode = Control.FOCUS_ALL
		button.add_theme_font_size_override("font_size", 19)
		button.pressed.connect(_select_character.bind(player_number, character_type))
		choices.add_child(button)
		buttons[character_type] = button

	if player_number == 1:
		player_one_buttons = buttons
	else:
		player_two_buttons = buttons
	return panel


func _character_card_text(character_type: String) -> String:
	if character_type == "fighter":
		return "FIGHTER\nRUSHDOWN\nFast chains\nRush punch"
	return "SHOOTER\nZONER\nLong reach\nProjectile shots"


func _update_character_previews() -> void:
	for player_number in [1, 2]:
		var preview := player_previews[player_number] as ColorRect
		var preview_label := player_preview_labels[player_number] as Label
		var character_type: String = GameState.player_one_character if player_number == 1 else GameState.player_two_character
		var stats := GameState.get_character_stats(character_type)
		if stats == null:
			continue
		preview.visible = true
		preview.color = stats.color
		preview.custom_minimum_size = stats.hurtbox_size
		preview.size = Vector2(stats.hurtbox_size.x, stats.hurtbox_size.y)
		preview_label.text = "%s\n%d HP\nWalk %.0f  /  Dash %.0f" % [
			stats.display_name,
			roundi(stats.health),
			stats.walk_speed,
			stats.dash_speed
		]


func _select_character(player_number: int, character_type: String) -> void:
	if not GameState.select_character(player_number, character_type):
		status_label.text = "That character could not be selected."
		return
	status_label.text = "Player %d selected %s" % [player_number, character_type.to_upper()]
	_update_selection_styles()
	_update_character_previews()


func _update_selection_styles() -> void:
	for player_number in [1, 2]:
		var buttons: Dictionary = player_one_buttons if player_number == 1 else player_two_buttons
		var selected_type: String = GameState.player_one_character if player_number == 1 else GameState.player_two_character
		for character_type in GameState.CHARACTER_TYPES:
			var button := buttons[character_type] as Button
			var selected := character_type == selected_type
			var style := StyleBoxFlat.new()
			style.bg_color = Color("#24425d") if selected else Color("#15243a")
			style.border_color = Color("#65d0ff") if selected else Color("#7799b5")
			style.set_border_width_all(3 if selected else 2)
			style.set_corner_radius_all(8)
			button.add_theme_stylebox_override("normal", style)
			var hover := style.duplicate() as StyleBoxFlat
			hover.bg_color = Color("#315574")
			button.add_theme_stylebox_override("hover", hover)
			button.add_theme_stylebox_override("focus", hover)
			button.add_theme_stylebox_override("pressed", hover)


func _continue_to_stage_select() -> void:
	var error := get_tree().change_scene_to_packed(STAGE_SELECT_SCENE)
	if error != OK:
		status_label.text = "Could not open stage select (error %d)." % error


func _return_to_menu() -> void:
	call_deferred("_change_to_main_menu")


func _change_to_main_menu() -> void:
	var error := get_tree().change_scene_to_packed(MENU_SCENE)
	if error != OK:
		status_label.text = "Could not return to the main menu (error %d)." % error
