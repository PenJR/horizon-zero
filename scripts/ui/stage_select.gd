extends Control

const CHARACTER_SELECT_SCENE: PackedScene = preload("res://scenes/menus/character_select.tscn")

var stage_buttons: Array[Button] = []
var status_label: Label
var preview_texture: TextureRect
var preview_name: Label
var start_button: Button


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
	shade.color = Color(0.015, 0.035, 0.075, 0.84)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var content := VBoxContainer.new()
	content.custom_minimum_size = Vector2(1200, 0)
	content.add_theme_constant_override("separation", 12)
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(content)

	var heading := Label.new()
	heading.text = "CHOOSE THE ARENA"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_size_override("font_size", 40)
	heading.add_theme_color_override("font_color", Color.WHITE)
	content.add_child(heading)

	var mode_label := Label.new()
	if GameState.training_mode:
		mode_label.text = "TRAINING MATCH"
	elif GameState.mode == "online":
		mode_label.text = "LAN MATCH"
	else:
		mode_label.text = "LOCAL VERSUS"
	mode_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mode_label.add_theme_font_size_override("font_size", 18)
	mode_label.add_theme_color_override("font_color", Color("#7ed7ff"))
	content.add_child(mode_label)

	var cards := HBoxContainer.new()
	cards.alignment = BoxContainer.ALIGNMENT_CENTER
	cards.add_theme_constant_override("separation", 12)
	cards.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(cards)

	for index in range(GameState.STAGE_PATHS.size()):
		var card := _make_stage_card(index)
		cards.add_child(card)
		stage_buttons.append(card.get_child(0) as Button)

	var preview_panel := PanelContainer.new()
	preview_panel.custom_minimum_size = Vector2(900, 142)
	preview_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.025, 0.055, 0.1, 0.96)
	panel_style.border_color = Color("#477499")
	panel_style.set_border_width_all(2)
	panel_style.set_corner_radius_all(10)
	panel_style.content_margin_left = 12
	panel_style.content_margin_right = 12
	panel_style.content_margin_top = 10
	panel_style.content_margin_bottom = 10
	preview_panel.add_theme_stylebox_override("panel", panel_style)
	content.add_child(preview_panel)

	var preview_row := HBoxContainer.new()
	preview_row.add_theme_constant_override("separation", 18)
	preview_panel.add_child(preview_row)

	preview_texture = TextureRect.new()
	preview_texture.custom_minimum_size = Vector2(420, 116)
	preview_texture.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preview_texture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview_texture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	preview_texture.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	preview_row.add_child(preview_texture)

	var preview_details := VBoxContainer.new()
	preview_details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preview_details.alignment = BoxContainer.ALIGNMENT_CENTER
	preview_details.add_theme_constant_override("separation", 6)
	preview_row.add_child(preview_details)

	preview_name = Label.new()
	preview_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	preview_name.add_theme_font_size_override("font_size", 28)
	preview_name.add_theme_color_override("font_color", Color.WHITE)
	preview_details.add_child(preview_name)

	var preview_hint := Label.new()
	preview_hint.text = "SELECTED ARENA"
	preview_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	preview_hint.add_theme_font_size_override("font_size", 15)
	preview_hint.add_theme_color_override("font_color", Color("#7ed7ff"))
	preview_details.add_child(preview_hint)

	status_label = Label.new()
	status_label.text = "Tap an arena card to preview it."
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label.add_theme_color_override("font_color", Color("#e0eaf4"))
	status_label.add_theme_font_size_override("font_size", 16)
	content.add_child(status_label)

	var action_row := HBoxContainer.new()
	action_row.alignment = BoxContainer.ALIGNMENT_CENTER
	action_row.add_theme_constant_override("separation", 16)
	content.add_child(action_row)

	start_button = Button.new()
	start_button.name = "StartFightButton"
	start_button.text = "FIGHT  →"
	start_button.custom_minimum_size = Vector2(320, 58)
	start_button.add_theme_font_size_override("font_size", 20)
	start_button.pressed.connect(_start_selected_stage)
	action_row.add_child(start_button)

	var back_button := Button.new()
	back_button.text = "←  BACK"
	back_button.custom_minimum_size = Vector2(320, 58)
	back_button.add_theme_font_size_override("font_size", 20)
	back_button.pressed.connect(_return_to_character_select)
	action_row.add_child(back_button)

	_update_stage_selection()
	stage_buttons[GameState.selected_stage].grab_focus()


func _make_stage_card(index: int) -> VBoxContainer:
	var card := VBoxContainer.new()
	card.custom_minimum_size = Vector2(222, 164)
	card.add_theme_constant_override("separation", 6)
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var button := Button.new()
	button.custom_minimum_size = Vector2(222, 132)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.focus_mode = Control.FOCUS_ALL
	button.tooltip_text = "Preview stage %d" % (index + 1)
	button.icon = load(GameState.STAGE_PATHS[index]) as Texture2D
	button.expand_icon = true
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
	button.add_theme_stylebox_override("normal", _card_style(false))
	button.add_theme_stylebox_override("hover", _card_style(true))
	button.add_theme_stylebox_override("focus", _card_style(true))
	button.pressed.connect(_select_stage.bind(index))
	card.add_child(button)

	var title := Label.new()
	title.text = "STAGE %02d" % (index + 1)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 17)
	title.add_theme_color_override("font_color", Color.WHITE)
	card.add_child(title)
	return card


func _card_style(selected: bool) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#24425d") if selected else Color("#15243a")
	style.border_color = Color("#65d0ff") if selected else Color("#7799b5")
	style.set_border_width_all(3 if selected else 2)
	style.set_corner_radius_all(8)
	return style


func _select_stage(stage_index: int) -> void:
	if not GameState.select_stage(stage_index):
		status_label.text = "That arena could not be selected."
		return
	status_label.text = "Arena %02d selected." % (stage_index + 1)
	_update_stage_selection()


func _update_stage_selection() -> void:
	for index in range(stage_buttons.size()):
		var selected := index == GameState.selected_stage
		stage_buttons[index].add_theme_stylebox_override("normal", _card_style(selected))
		stage_buttons[index].add_theme_stylebox_override("hover", _card_style(true))
		stage_buttons[index].add_theme_stylebox_override("focus", _card_style(true))
	preview_texture.texture = GameState.get_selected_stage_texture()
	preview_name.text = "STAGE %02d" % (GameState.selected_stage + 1)
	start_button.text = "FIGHT  →  STAGE %02d" % (GameState.selected_stage + 1)


func _start_selected_stage() -> void:
	var arena_scene := load("res://scenes/game/arena.tscn") as PackedScene
	if arena_scene == null:
		status_label.text = "Could not load the arena."
		return
	var error := get_tree().change_scene_to_packed(arena_scene)
	if error != OK:
		status_label.text = "Could not load Stage %d (error %d)." % [GameState.selected_stage + 1, error]


func _return_to_character_select() -> void:
	call_deferred("_change_to_character_select")


func _change_to_character_select() -> void:
	var error := get_tree().change_scene_to_packed(CHARACTER_SELECT_SCENE)
	if error != OK:
		status_label.text = "Could not return to character select (error %d)." % error
