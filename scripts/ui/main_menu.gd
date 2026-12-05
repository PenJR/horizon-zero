extends Control

const MENU_BACKGROUND: Texture2D = preload("res://assets/backgrounds/Stage1.jpg")
const CAMPAIGN_LEVEL_SELECT_SCENE_PATH := "res://scenes/menus/campaign_level_select.tscn"
const LOBBY_SCENE_PATH := "res://scenes/online/lobby.tscn"

var status_label: Label
var menu_buttons: VBoxContainer
var settings_panel: PanelContainer
var settings_back_button: Button
var binding_status: Label
var binding_buttons: Dictionary = {}
var waiting_for_action: String = ""
var settings_sound_button: Button
var touch_controls_toggle: CheckButton
var touch_layout_option: OptionButton
var touch_size_slider: HSlider
var touch_opacity_slider: HSlider
var touch_size_value: Label
var touch_opacity_value: Label

const BACKGROUND := Color("#101a30")
const ACCENT := Color("#54c7ff")


func _ready() -> void:
	_build_menu()
	if GameState.last_result.has("message"):
		_show_status(str(GameState.last_result["message"]))
		GameState.last_result.clear()


func _build_menu() -> void:
	var background := TextureRect.new()
	background.texture = MENU_BACKGROUND
	background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)

	var decoration := ColorRect.new()
	decoration.color = Color(0.03, 0.06, 0.12, 0.72)
	decoration.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	decoration.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(decoration)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	menu_buttons = VBoxContainer.new()
	menu_buttons.custom_minimum_size = Vector2(460, 0)
	menu_buttons.add_theme_constant_override("separation", 10)
	menu_buttons.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(menu_buttons)

	var title := Label.new()
	title.text = "HORIZON ZERO"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 54)
	title.add_theme_color_override("font_color", Color.WHITE)
	menu_buttons.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "FIGHT  •  ADAPT  •  ASCEND"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 18)
	subtitle.add_theme_color_override("font_color", ACCENT)
	menu_buttons.add_child(subtitle)
	_add_spacer(menu_buttons, 14)

	_add_menu_button("ONLINE  /  LAN", _open_online_lobby)
	_add_menu_button("TRAINING", _start_training)
	_add_menu_button("CAMPAIGN", _open_campaign_levels)
	_add_menu_button("SETTINGS", _show_settings)
	_add_menu_button("QUIT", _exit_game)
	menu_buttons.get_child(3).grab_focus()

	status_label = Label.new()
	status_label.text = "Select a mode"
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label.add_theme_color_override("font_color", Color("#b6c8da"))
	status_label.add_theme_font_size_override("font_size", 16)
	menu_buttons.add_child(status_label)

	_build_settings_panel()


func _add_spacer(container: VBoxContainer, height: float) -> void:
	var spacer := Control.new()
	spacer.custom_minimum_size.y = height
	container.add_child(spacer)


func _add_menu_button(label: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = label
	button.custom_minimum_size = Vector2(460, 60)
	button.focus_mode = Control.FOCUS_ALL
	button.mouse_filter = Control.MOUSE_FILTER_STOP
	button.add_theme_font_size_override("font_size", 21)
	button.add_theme_color_override("font_color", Color.WHITE)
	button.add_theme_color_override("font_hover_color", ACCENT)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color("#20364e")
	normal.border_color = Color("#355a7a")
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(7)
	button.add_theme_stylebox_override("normal", normal)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color("#2a4b68")
	button.add_theme_stylebox_override("hover", hover)
	button.pressed.connect(callback)
	menu_buttons.add_child(button)
	return button


func _build_settings_panel() -> void:
	settings_panel = PanelContainer.new()
	settings_panel.visible = false
	settings_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	settings_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	settings_panel.add_theme_stylebox_override("panel", _panel_style())
	add_child(settings_panel)

	var center := CenterContainer.new()
	settings_panel.add_child(center)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(980, 660)
	center.add_child(scroll)
	var content := VBoxContainer.new()
	content.custom_minimum_size = Vector2(940, 0)
	content.add_theme_constant_override("separation", 10)
	scroll.add_child(content)

	var heading := Label.new()
	heading.text = "SETTINGS"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_size_override("font_size", 32)
	content.add_child(heading)

	var instructions := Label.new()
	instructions.text = "Select a binding and press the key you want. Reusing a key swaps the two bindings. Chain Light, Medium, and Heavy attacks; cancel into Special. Tap Special with Up for an EX move (50 meter) or Down for a Super (100 meter). Jump twice, air-dash once, and double-tap a direction to dash. Hold Block and press a direction to roll. Mobile controls include movement, attacks, and Block."
	instructions.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	instructions.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	instructions.add_theme_font_size_override("font_size", 15)
	content.add_child(instructions)

	settings_sound_button = Button.new()
	settings_sound_button.custom_minimum_size = Vector2(260, 46)
	settings_sound_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	settings_sound_button.pressed.connect(_toggle_settings_sound)
	content.add_child(settings_sound_button)
	_refresh_settings_sound_button()

	var touch_heading := Label.new()
	touch_heading.text = "TOUCH CONTROLS"
	touch_heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	touch_heading.add_theme_font_size_override("font_size", 22)
	content.add_child(touch_heading)

	var touch_settings_row := HBoxContainer.new()
	touch_settings_row.alignment = BoxContainer.ALIGNMENT_CENTER
	touch_settings_row.add_theme_constant_override("separation", 20)
	content.add_child(touch_settings_row)

	touch_controls_toggle = CheckButton.new()
	touch_controls_toggle.text = "Show touch controls"
	touch_controls_toggle.button_pressed = GameState.touch_controls_enabled
	touch_controls_toggle.toggled.connect(_set_touch_controls_enabled)
	touch_settings_row.add_child(touch_controls_toggle)

	touch_layout_option = OptionButton.new()
	touch_layout_option.add_item("Right-handed")
	touch_layout_option.add_item("Left-handed")
	touch_layout_option.selected = 1 if GameState.touch_layout == "left-handed" else 0
	touch_layout_option.item_selected.connect(_set_touch_layout)
	touch_settings_row.add_child(touch_layout_option)

	touch_size_slider = _make_touch_slider(0.7, 1.3, GameState.touch_size)
	touch_opacity_slider = _make_touch_slider(0.3, 1.0, GameState.touch_opacity)
	touch_size_slider.drag_ended.connect(_save_touch_settings)
	touch_opacity_slider.drag_ended.connect(_save_touch_settings)
	content.add_child(_make_touch_slider_row("Control size", touch_size_slider))
	content.add_child(_make_touch_slider_row("Idle opacity", touch_opacity_slider))
	_refresh_touch_slider_labels()

	var player_columns := HBoxContainer.new()
	player_columns.add_theme_constant_override("separation", 24)
	content.add_child(player_columns)
	player_columns.add_child(_make_binding_column(1))
	player_columns.add_child(_make_binding_column(2))

	binding_status = Label.new()
	binding_status.text = "Special + Up: EX (50 meter). Special + Down: Super (100 meter). Hold Block and press a direction to dodge roll."
	binding_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	binding_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(binding_status)

	var reset_button := Button.new()
	reset_button.text = "RESET DEFAULT CONTROLS"
	reset_button.custom_minimum_size.y = 40
	reset_button.pressed.connect(_reset_key_bindings)
	content.add_child(reset_button)

	settings_back_button = Button.new()
	settings_back_button.text = "BACK"
	settings_back_button.custom_minimum_size.y = 46
	settings_back_button.pressed.connect(_close_settings)
	content.add_child(settings_back_button)
	_refresh_binding_buttons()


func _make_touch_slider(minimum: float, maximum: float, initial_value: float) -> HSlider:
	var slider := HSlider.new()
	slider.min_value = minimum
	slider.max_value = maximum
	slider.step = 0.05
	slider.value = initial_value
	slider.custom_minimum_size = Vector2(260, 34)
	slider.value_changed.connect(_refresh_touch_slider_labels)
	return slider


func _make_touch_slider_row(label_text: String, slider: HSlider) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	var name_label := Label.new()
	name_label.text = label_text
	name_label.custom_minimum_size.x = 150
	row.add_child(name_label)
	row.add_child(slider)
	var value_label := Label.new()
	value_label.custom_minimum_size.x = 56
	row.add_child(value_label)
	if label_text == "Control size":
		touch_size_value = value_label
	else:
		touch_opacity_value = value_label
	return row


func _refresh_touch_slider_labels(_value: float = 0.0) -> void:
	if touch_size_value != null:
		touch_size_value.text = "%d%%" % roundi(touch_size_slider.value * 100.0)
	if touch_opacity_value != null:
		touch_opacity_value.text = "%d%%" % roundi(touch_opacity_slider.value * 100.0)


func _save_touch_settings(_changed: bool = false) -> void:
	var size_saved := GameState.set_setting("touch_size", touch_size_slider.value)
	var opacity_saved := GameState.set_setting("touch_opacity", touch_opacity_slider.value)
	if not size_saved or not opacity_saved:
		binding_status.text = "Could not save touch control settings."


func _set_touch_controls_enabled(enabled: bool) -> void:
	if not GameState.set_setting("touch_controls_enabled", enabled):
		binding_status.text = "Could not save touch control visibility."


func _set_touch_layout(index: int) -> void:
	var layout := "left-handed" if index == 1 else "right-handed"
	if not GameState.set_setting("touch_layout", layout):
		binding_status.text = "Could not save touch layout."


func _make_binding_column(player_number: int) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 6)

	var heading := Label.new()
	heading.text = "PLAYER %d" % player_number
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_size_override("font_size", 20)
	column.add_child(heading)

	for index in range(GameState.PLAYER_ACTIONS.size()):
		var action_name: String = GameState.PLAYER_ACTIONS[index]
		var action := "p%d_%s" % [player_number, action_name]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		column.add_child(row)

		var action_label := Label.new()
		action_label.text = GameState.ACTION_LABELS[index]
		action_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(action_label)

		var binding_button := Button.new()
		binding_button.custom_minimum_size = Vector2(110, 36)
		binding_button.pressed.connect(_capture_key_binding.bind(action))
		row.add_child(binding_button)
		binding_buttons[action] = binding_button
	return column


func _refresh_binding_buttons() -> void:
	for action in binding_buttons:
		var button := binding_buttons[action] as Button
		var keycode := GameState.get_key_binding(action)
		button.text = "PRESS A KEY" if waiting_for_action == action else OS.get_keycode_string(keycode)


func _capture_key_binding(action: String) -> void:
	waiting_for_action = action
	binding_status.text = "Press a key for %s. Press Escape to cancel." % action.to_upper().replace("_", " ")
	_refresh_binding_buttons()


func _input(event: InputEvent) -> void:
	if not settings_panel.visible or waiting_for_action.is_empty():
		return
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	var key_event := event as InputEventKey
	if key_event.keycode == KEY_ESCAPE:
		waiting_for_action = ""
		binding_status.text = "Key change cancelled."
		_refresh_binding_buttons()
		get_viewport().set_input_as_handled()
		return
	if key_event.physical_keycode == 0:
		return
	if GameState.set_key_binding(waiting_for_action, key_event.physical_keycode):
		binding_status.text = "Controls saved."
	else:
		binding_status.text = "Could not save that control binding."
	waiting_for_action = ""
	_refresh_binding_buttons()
	get_viewport().set_input_as_handled()


func _reset_key_bindings() -> void:
	waiting_for_action = ""
	if GameState.reset_key_bindings():
		binding_status.text = "Default controls restored."
	else:
		binding_status.text = "Could not restore default controls."
	_refresh_binding_buttons()


func _close_settings() -> void:
	waiting_for_action = ""
	settings_panel.visible = false


func _panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.02, 0.04, 0.08, 0.96)
	return style


func _show_settings() -> void:
	settings_panel.visible = true
	waiting_for_action = ""
	binding_status.text = "Select a binding and press the key you want. Special + Up: EX; Special + Down: Super."
	_refresh_settings_sound_button()
	_refresh_binding_buttons()
	settings_back_button.grab_focus()


func _show_status(message: String) -> void:
	status_label.text = message


func _start_training() -> void:
	GameState.training_mode = true
	GameState.campaign_mode = false
	GameState.mode = "offline"
	_open_character_select()


func _start_local_battle() -> void:
	GameState.training_mode = false
	GameState.campaign_mode = false
	GameState.mode = "offline"
	_open_character_select()


func _open_campaign_levels() -> void:
	GameState.training_mode = false
	GameState.campaign_mode = false
	GameState.mode = "offline"
	var campaign_scene := load(CAMPAIGN_LEVEL_SELECT_SCENE_PATH) as PackedScene
	if campaign_scene == null:
		_show_status("Could not load campaign levels.")
		return
	var error := get_tree().change_scene_to_packed(campaign_scene)
	if error != OK:
		_show_status("Could not open campaign levels (error %d)." % error)


func _open_online_lobby() -> void:
	GameState.mode = "online"
	GameState.training_mode = false
	GameState.campaign_mode = false
	var lobby_scene := load(LOBBY_SCENE_PATH) as PackedScene
	if lobby_scene == null:
		GameState.mode = "offline"
		_show_status("Could not load the online lobby.")
		return
	var error := get_tree().change_scene_to_packed(lobby_scene)
	if error != OK:
		GameState.mode = "offline"
		_show_status("Could not open the online lobby (error %d)." % error)


func _toggle_sound() -> void:
	if not GameState.set_sound_enabled(not GameState.sound_enabled):
		_show_status("Could not save the sound setting.")
	_refresh_settings_sound_button()


func _open_character_select() -> void:
	var character_select_scene := load("res://scenes/menus/character_select.tscn") as PackedScene
	if character_select_scene == null:
		_show_status("Could not load character select.")
		return
	var error := get_tree().change_scene_to_packed(character_select_scene)
	if error != OK:
		_show_status("Could not open character select (error %d)." % error)


func _toggle_settings_sound() -> void:
	_toggle_sound()


func _refresh_settings_sound_button() -> void:
	if settings_sound_button != null:
		settings_sound_button.text = "SOUND: ON" if GameState.sound_enabled else "SOUND: OFF"


func _exit_game() -> void:
	get_tree().paused = false
	if GameState.mode == "online":
		Net.leave()
	get_tree().call_deferred("quit")
