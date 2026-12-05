extends Control

const ARENA_SCENE: PackedScene = preload("res://scenes/game/arena.tscn")

var status_label: Label
var host_ip_label: Label
var ip_input: LineEdit
var host_button: Button
var join_button: Button
var cancel_button: Button
var timeout_timer: Timer
var _transitioning: bool = false


func _ready() -> void:
	GameState.mode = "online"
	GameState.training_mode = false
	GameState.campaign_mode = false
	_build_screen()
	Net.net_error.connect(_on_net_error)
	Net.connection_established.connect(_on_connection_established)
	Net.match_ready.connect(_on_match_ready)


func _build_screen() -> void:
	var background := TextureRect.new()
	background.texture = load("res://assets/backgrounds/Stage1.jpg") as Texture2D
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

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(560, 440)
	center.add_child(panel)
	var content := VBoxContainer.new()
	content.alignment = BoxContainer.ALIGNMENT_CENTER
	content.add_theme_constant_override("separation", 16)
	panel.add_child(content)

	var title := Label.new()
	title.text = "LOCAL WI-FI LOBBY"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 32)
	content.add_child(title)

	var instructions := Label.new()
	instructions.text = "Both phones must be on the same Wi-Fi.\nThe host shares their local IP address. Port: %d" % Net.DEFAULT_PORT
	instructions.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	instructions.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(instructions)

	host_ip_label = Label.new()
	host_ip_label.text = ""
	host_ip_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	host_ip_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	host_ip_label.add_theme_font_size_override("font_size", 26)
	host_ip_label.visible = false
	content.add_child(host_ip_label)

	host_button = Button.new()
	host_button.text = "HOST MATCH"
	host_button.custom_minimum_size.y = 52
	host_button.pressed.connect(_start_host)
	content.add_child(host_button)

	ip_input = LineEdit.new()
	ip_input.placeholder_text = "Host IP address (for example 192.168.1.20)"
	ip_input.text = GameState.last_host_ip
	ip_input.custom_minimum_size.y = 48
	ip_input.clear_button_enabled = true
	content.add_child(ip_input)

	join_button = Button.new()
	join_button.text = "JOIN MATCH"
	join_button.custom_minimum_size.y = 52
	join_button.pressed.connect(_join_match)
	content.add_child(join_button)

	status_label = Label.new()
	status_label.text = "Choose Host or enter the host's IP and Join."
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.custom_minimum_size.y = 48
	content.add_child(status_label)

	var back_button := Button.new()
	back_button.text = "BACK TO MENU"
	back_button.custom_minimum_size.y = 46
	back_button.pressed.connect(_return_to_menu)
	content.add_child(back_button)

	cancel_button = Button.new()
	cancel_button.text = "CANCEL"
	cancel_button.custom_minimum_size.y = 46
	cancel_button.visible = false
	cancel_button.pressed.connect(_cancel_host)
	content.add_child(cancel_button)

	timeout_timer = Timer.new()
	timeout_timer.one_shot = true
	timeout_timer.wait_time = 5.0
	timeout_timer.timeout.connect(_on_timeout)
	add_child(timeout_timer)


func _start_host() -> void:
	var local_ips := _get_private_ipv4_addresses()
	var address_text := " / ".join(local_ips)
	var error := Net.host_game()
	if error != OK:
		status_label.text = "Could not host. Check that port %d is available." % Net.DEFAULT_PORT
		return
	var displayed_ip := address_text if not address_text.is_empty() else "unavailable (check Wi-Fi)"
	status_label.text = "Waiting for player... Your IP: %s" % displayed_ip
	_set_connect_controls_disabled(true)
	cancel_button.visible = true


func _cancel_host() -> void:
	Net.leave()
	timeout_timer.stop()
	cancel_button.visible = false
	_set_connect_controls_disabled(false)
	status_label.text = "Hosting cancelled."


func _join_match() -> void:
	if not GameState.set_last_host_ip(ip_input.text):
		status_label.text = "Could not save the last host IP. Check available storage and try again."
		return
	var error := Net.join_game(ip_input.text)
	if error != OK:
		status_label.text = "Could not start joining. Enter a valid host IP and try again."
		return
	status_label.text = "Connecting to %s (5-second timeout)..." % ip_input.text.strip_edges()
	_set_connect_controls_disabled(true)
	timeout_timer.start()


func _get_private_ipv4_addresses() -> Array[String]:
	var addresses: Array[String] = []
	for address in IP.get_local_addresses():
		var octets := address.split(".")
		if octets.size() != 4:
			continue
		var valid_ipv4 := true
		var values: Array[int] = []
		for octet in octets:
			if not octet.is_valid_int():
				valid_ipv4 = false
				break
			var value := octet.to_int()
			if value < 0 or value > 255:
				valid_ipv4 = false
				break
			values.append(value)
		if not valid_ipv4:
			continue
		var is_private := (
			values[0] == 192 and values[1] == 168
			or values[0] == 10
			or values[0] == 172 and values[1] >= 16 and values[1] <= 31
		)
		if is_private and not addresses.has(address):
			addresses.append(address)
	return addresses


func _on_connection_established() -> void:
	if not _transitioning:
		status_label.text = "Connected. Starting match..."
		_open_arena()


func _on_match_ready() -> void:
	if not _transitioning:
		status_label.text = "Player connected. Starting match..."
		_open_arena()


func _on_timeout() -> void:
	if _transitioning:
		return
	Net.leave()
	status_label.text = "Cannot reach host. Check that you are on the same Wi-Fi."
	cancel_button.visible = false
	_set_connect_controls_disabled(false)


func _on_net_error(message: String) -> void:
	if _transitioning:
		return
	timeout_timer.stop()
	status_label.text = message
	cancel_button.visible = false
	_set_connect_controls_disabled(false)


func _open_arena() -> void:
	_transitioning = true
	timeout_timer.stop()
	cancel_button.visible = false
	GameState.mode = "online"
	GameState.training_mode = false
	GameState.campaign_mode = false
	var error := get_tree().change_scene_to_packed(ARENA_SCENE)
	if error != OK:
		_transitioning = false
		Net.leave()
		status_label.text = "Could not load the match (error %d)." % error
		_set_connect_controls_disabled(false)


func _set_connect_controls_disabled(disabled: bool) -> void:
	host_button.disabled = disabled
	join_button.disabled = disabled
	ip_input.editable = not disabled


func _return_to_menu() -> void:
	timeout_timer.stop()
	Net.leave()
	GameState.mode = "offline"
	call_deferred("_change_to_main_menu")


func _change_to_main_menu() -> void:
	var menu_scene := load("res://scenes/menus/main_menu.tscn") as PackedScene
	if menu_scene == null:
		push_error("Could not load the main menu scene.")
		return
	var error := get_tree().change_scene_to_packed(menu_scene)
	if error != OK:
		_transitioning = false
		_set_connect_controls_disabled(false)
		status_label.text = "Could not return to the menu (error %d)." % error
