extends Node

signal net_error(message: String)
signal connection_established
signal match_ready
signal snapshot_received(snapshot: Dictionary)
signal match_result_received(result: Dictionary)
signal session_disconnected(message: String)

const DEFAULT_PORT: int = 7777
const INPUT_ACTIONS: Array[String] = [
	"left", "right", "up", "down", "attack", "medium", "heavy", "special", "block"
]

var _peer: ENetMultiplayerPeer
var _is_host: bool = false
var _is_connecting: bool = false
var _is_leaving: bool = false
var _connected_peer_id: int = 0
var _remote_input_current: Dictionary = {}
var _remote_input_previous: Dictionary = {}


func _ready() -> void:
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)


func _physics_process(_delta: float) -> void:
	if _is_host or _peer == null or _peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return
	var input_state: Dictionary = {}
	for action in INPUT_ACTIONS:
		input_state[action] = Input.is_action_pressed("p1_" + action)
	input_state["special_held"] = Input.is_action_pressed("p1_special")
	input_state["special_released"] = Input.is_action_just_released("p1_special")
	rpc_id(1, "submit_remote_input", input_state)


func host_game(port: int = DEFAULT_PORT) -> Error:
	leave()
	var new_peer := ENetMultiplayerPeer.new()
	var error := new_peer.create_server(port, 1)
	if error != OK:
		var message := "Could not host on port %d (error %d)." % [port, error]
		net_error.emit(message)
		return error
	_peer = new_peer
	_is_host = true
	_is_connecting = false
	_is_leaving = false
	_connected_peer_id = 0
	_clear_remote_inputs()
	multiplayer.multiplayer_peer = _peer
	return OK


func join_game(ip: String, port: int = DEFAULT_PORT) -> Error:
	var address := ip.strip_edges()
	if address.is_empty():
		var invalid_error := ERR_INVALID_PARAMETER
		net_error.emit("Enter the host's Wi-Fi IP address.")
		return invalid_error
	leave()
	var new_peer := ENetMultiplayerPeer.new()
	var error := new_peer.create_client(address, port)
	if error != OK:
		var message := "Could not start a connection to %s (error %d)." % [address, error]
		net_error.emit(message)
		return error
	_peer = new_peer
	_is_host = false
	_is_connecting = true
	_is_leaving = false
	_connected_peer_id = 1
	_clear_remote_inputs()
	multiplayer.multiplayer_peer = _peer
	return OK


func leave() -> void:
	_is_leaving = true
	_is_connecting = false
	_is_host = false
	_connected_peer_id = 0
	if _peer != null:
		_peer.close()
		_peer = null
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	_clear_remote_inputs()
	_is_leaving = false


func is_host() -> bool:
	return _is_host


func remote_action_pressed(action: String, just_pressed: bool = false) -> bool:
	if not _is_host:
		return false
	var current := bool(_remote_input_current.get(action, false))
	if not just_pressed:
		return current
	return current and not bool(_remote_input_previous.get(action, false))


## Returns a held or released Special state from the guest input message.
func remote_action_held(action: String) -> bool:
	if action == "special":
		return bool(_remote_input_current.get("special_held", false))
	return remote_action_pressed(action)


func remote_action_released(action: String) -> bool:
	if not _is_host:
		return false
	if action != "special":
		return false
	var current := bool(_remote_input_current.get("special_released", false))
	var previous := bool(_remote_input_previous.get("special_released", false))
	return current and not previous


func send_snapshot(snapshot: Dictionary) -> void:
	if _is_host and _connected_peer_id != 0:
		rpc("receive_snapshot", snapshot)


func send_match_result(result: Dictionary) -> void:
	if _is_host and _connected_peer_id != 0:
		rpc("receive_match_result", result)


@rpc("any_peer", "call_remote", "unreliable")
func submit_remote_input(state: Dictionary) -> void:
	if not _is_host or multiplayer.get_remote_sender_id() != _connected_peer_id:
		return
	var sanitized: Dictionary = {}
	for action in INPUT_ACTIONS:
		var value: Variant = state.get(action, false)
		sanitized[action] = value if typeof(value) == TYPE_BOOL else false
	var held: Variant = state.get("special_held", sanitized["special"])
	var released: Variant = state.get("special_released", false)
	sanitized["special_held"] = held if typeof(held) == TYPE_BOOL else false
	sanitized["special_released"] = released if typeof(released) == TYPE_BOOL else false
	_remote_input_previous = _remote_input_current.duplicate()
	_remote_input_current = sanitized


@rpc("authority", "call_remote", "unreliable")
func receive_snapshot(snapshot: Dictionary) -> void:
	if not _is_host:
		snapshot_received.emit(snapshot)


@rpc("authority", "call_remote", "reliable")
func receive_match_result(result: Dictionary) -> void:
	if not _is_host:
		match_result_received.emit(result)


func _on_connected_to_server() -> void:
	_is_connecting = false
	connection_established.emit()


func _on_connection_failed() -> void:
	if _is_leaving or _peer == null:
		return
	_is_connecting = false
	net_error.emit("Could not reach the host. Check the IP, Wi-Fi, and firewall, then try again.")
	leave()


func _on_server_disconnected() -> void:
	if _is_leaving or _peer == null:
		return
	var message := "The host disconnected. The match has ended."
	net_error.emit(message)
	session_disconnected.emit(message)
	leave()


func _on_peer_connected(peer_id: int) -> void:
	if not _is_host or _peer == null:
		return
	_connected_peer_id = peer_id
	match_ready.emit()


func _on_peer_disconnected(peer_id: int) -> void:
	if not _is_host or _is_leaving or _peer == null or peer_id != _connected_peer_id:
		return
	var message := "The other player disconnected. The match has ended."
	net_error.emit(message)
	session_disconnected.emit(message)
	leave()


func _clear_remote_inputs() -> void:
	_remote_input_current.clear()
	_remote_input_previous.clear()
