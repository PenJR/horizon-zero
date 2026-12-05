extends Node2D

const FIGHTER_SCENE: PackedScene = preload("res://scenes/fighters/fighter.tscn")
const PROJECTILE_SCENE: PackedScene = preload("res://scenes/combat/projectile.tscn")
enum RoundState {
	INTRO,
	ROUND_START,
	FIGHTING,
	ROUND_END,
	MATCH_END
}

var player_one: CharacterBody2D
var player_two: CharacterBody2D
var round_time: float = 60.0
var round_finished: bool = false
var round_paused: bool = false
var _scene_transitioning: bool = false
var _round_state: int = RoundState.INTRO
var _round_phase_frames: int = 0
var _round_number: int = 1
var _rounds_to_win: int = 2
var _player_one_round_wins: int = 0
var _player_two_round_wins: int = 0
var _rounds_lost: int = 0
var _pending_match_winner: int = -1

var timer_label: Label
var player_one_bar: ProgressBar
var player_two_bar: ProgressBar
var player_one_meter: ProgressBar
var player_two_meter: ProgressBar
var player_one_meter_label: Label
var player_two_meter_label: Label
var _player_one_last_meter_gain: float = 0.0
var _player_two_last_meter_gain: float = 0.0
var result_overlay: Control
var result_label: Label
var result_details_label: Label
var result_retry_button: Button
var next_level_button: Button
var player_two_name: Label
var pause_overlay: Control
var pause_button: Button
var pause_sound_button: Button
var pause_status_label: Label
var combat_sound_player: AudioStreamPlayer
var player_one_combo_label: Label
var player_two_combo_label: Label
var round_pips_label: Label
var round_banner: Label
var training_frame_data_label: Label
var training_dummy_button: Button
var player_one_combo_hits: int = 0
var player_two_combo_hits: int = 0
var player_one_combo_damage: float = 0.0
var player_two_combo_damage: float = 0.0
var camera: Camera2D
var _shake_timer: float = 0.0
var _campaign_level: CampaignLevelDef
var _campaign_goal_label: Label
var _campaign_goal_timer: float = 0.0
var _max_combo_hits: int = 0
var _network_snapshot_timer: float = 0.0
var _player_one_combo_summary_frames: int = 0
var _player_two_combo_summary_frames: int = 0
var _remote_projectile_replicas: Dictionary = {}
var _remote_player_one_target: Vector2 = Vector2.ZERO
var _remote_player_two_target: Vector2 = Vector2.ZERO
var _has_remote_player_one_target: bool = false
var _has_remote_player_two_target: bool = false

signal round_started(round_number: int)
signal round_ended(winner: int)
signal match_ended(winner: int, stats: Dictionary)

## Builds the combat stage, fighters, HUD, and fixed-frame round flow.
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if GameState.campaign_mode:
		_campaign_level = CampaignData.get_level(GameState.current_level)
		if _campaign_level == null:
			push_error("Could not configure campaign level %d." % GameState.current_level)
			return
		if not GameState.select_stage(_campaign_level.stage):
			push_error("Could not select the campaign stage.")
			return
		round_time = _campaign_level.round_time
		_rounds_to_win = _campaign_level.rounds_to_win
	else:
		var combat_rules := load("res://resources/combat/combat_rules.tres") as CombatRules
		if combat_rules == null:
			push_error("Could not load combat rules for arena rounds.")
			return
		round_time = combat_rules.round_duration_minutes * 60.0
		_rounds_to_win = floori(float(combat_rules.best_of_rounds) / 2.0) + 1
	_add_stage_background()
	camera = Camera2D.new()
	camera.position = Vector2(640.0, 360.0)
	add_child(camera)
	camera.make_current()
	combat_sound_player = AudioStreamPlayer.new()
	combat_sound_player.name = "CombatSoundPlayer"
	combat_sound_player.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(combat_sound_player)
	if not _create_fighters():
		return
	_create_hud()
	_begin_round_intro()
	if GameState.mode == "online":
		Net.snapshot_received.connect(_on_network_snapshot)
		Net.match_result_received.connect(_on_network_match_result)
		Net.session_disconnected.connect(_on_network_disconnected)


func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	var key_event := event as InputEventKey
	if key_event.keycode != KEY_F1:
		return
	if is_instance_valid(player_one) and player_one.has_method("toggle_debug_overlay"):
		player_one.call("toggle_debug_overlay")
	if is_instance_valid(player_two) and player_two.has_method("toggle_debug_overlay"):
		player_two.call("toggle_debug_overlay")
	get_viewport().set_input_as_handled()


func _set_touch_controls_active(active: bool) -> void:
	var overlay := get_node_or_null("VirtualControls/Overlay")
	if overlay != null and overlay.has_method("set_round_active"):
		overlay.call("set_round_active", active)


func _add_stage_background() -> void:
	var background := Sprite2D.new()
	background.name = "StageBackground"
	background.texture = GameState.get_selected_stage_texture()
	if background.texture == null:
		return
	var texture_size := background.texture.get_size()
	var cover_scale := maxf(1280.0 / texture_size.x, 720.0 / texture_size.y)
	background.scale = Vector2.ONE * cover_scale
	background.position = Vector2(640.0, 360.0)
	background.z_index = -1
	add_child(background)
	move_child(background, 0)


## Updates presentation, round timing, and host-authoritative match outcomes.
func _process(delta: float) -> void:
	if GameState.mode == "online" and not Net.is_host():
		_smooth_remote_fighter_positions(delta)
		return
	if round_finished or round_paused:
		return

	if _campaign_goal_timer > 0.0:
		_campaign_goal_timer = maxf(0.0, _campaign_goal_timer - delta)
		if _campaign_goal_timer == 0.0 and is_instance_valid(_campaign_goal_label):
			_campaign_goal_label.visible = false
	_update_camera_shake(delta)
	player_one_bar.value = player_one.health
	player_two_bar.value = player_two.health
	if GameState.training_mode and training_frame_data_label != null:
		training_frame_data_label.text = "%s\nDUMMY %s\nLAST METER GAIN  P1 +%.1f / P2 +%.1f" % [
			player_one.get_frame_data_summary(),
			player_two.get_knockback_debug_summary(),
			_player_one_last_meter_gain,
			_player_two_last_meter_gain
		]
	if GameState.mode == "online":
		_network_snapshot_timer += delta
		if _network_snapshot_timer >= 1.0 / 30.0:
			_network_snapshot_timer = 0.0
			Net.send_snapshot(_build_network_snapshot())
	if _round_state != RoundState.FIGHTING:
		return
	if not GameState.training_mode:
		round_time = maxf(0.0, round_time - delta)
	timer_label.text = "∞" if GameState.training_mode else "%02d" % ceili(round_time)

	if GameState.training_mode:
		return
	if player_one.health <= 0.0:
		_resolve_round(2, "K.O.")
	elif player_two.health <= 0.0:
		_resolve_round(1, "K.O.")
	elif round_time <= 0.0:
		var player_one_ratio: float = player_one.health / maxf(1.0, player_one.max_health)
		var player_two_ratio: float = player_two.health / maxf(1.0, player_two.max_health)
		if is_equal_approx(player_one_ratio, player_two_ratio):
			_resolve_round(0, "TIME UP")
		elif player_one_ratio > player_two_ratio:
			_resolve_round(1, "TIME UP")
		else:
			_resolve_round(2, "TIME UP")


## Advances intro, countdown, and round-end phases on fixed physics frames.
func _physics_process(_delta: float) -> void:
	if round_paused or round_finished:
		return
	_advance_combo_summaries()
	if GameState.mode == "online" and not Net.is_host():
		return
	match _round_state:
		RoundState.INTRO:
			_round_phase_frames -= 1
			if _round_phase_frames <= 0:
				_round_state = RoundState.ROUND_START
				_round_phase_frames = 240
				_update_round_countdown()
		RoundState.ROUND_START:
			_round_phase_frames -= 1
			_update_round_countdown()
			if _round_phase_frames <= 0:
				_round_state = RoundState.FIGHTING
				player_one.controls_locked = false
				player_two.controls_locked = false
				_set_touch_controls_active(true)
				round_banner.visible = false
				round_started.emit(_round_number)
		RoundState.ROUND_END:
			_round_phase_frames -= 1
			if _round_phase_frames <= 0:
				if _pending_match_winner >= 0:
					_finish_round(_get_match_result_message(_pending_match_winner), _pending_match_winner == 1)
				else:
					_start_next_round()


## Locks both fighters before the opening round countdown.
func _begin_round_intro() -> void:
	_clear_round_projectiles()
	_round_state = RoundState.INTRO
	_round_phase_frames = 60
	_set_touch_controls_active(false)
	player_one.controls_locked = true
	player_two.controls_locked = true
	round_banner.text = "ROUND %d" % _round_number
	round_banner.visible = true
	timer_label.text = "∞" if GameState.training_mode else "%02d" % ceili(round_time)
	_update_round_pips()


func _clear_round_projectiles() -> void:
	for projectile in get_tree().get_nodes_in_group("combat_projectiles"):
		if is_instance_valid(projectile):
			projectile.queue_free()
	for replica in _remote_projectile_replicas.values():
		if is_instance_valid(replica):
			replica.queue_free()
	_remote_projectile_replicas.clear()


## Starts a new round while retaining meter earned in earlier rounds.
func _start_next_round() -> void:
	_round_number += 1
	_pending_match_winner = -1
	round_time = (
		_campaign_level.round_time
		if GameState.campaign_mode
		else player_one.combat_rules.round_duration_minutes * 60.0
	)
	player_one.reset_for_round(Vector2(410.0, 610.0))
	player_two.reset_for_round(Vector2(870.0, 610.0))
	_begin_round_intro()


## Records a round result and schedules the next round or match result.
func _resolve_round(winner: int, finish_type: String = "") -> void:
	if _round_state != RoundState.FIGHTING:
		return
	_round_state = RoundState.ROUND_END
	_round_phase_frames = 90
	_set_touch_controls_active(false)
	if finish_type == "K.O.":
		player_one.apply_hitstop(8)
		player_two.apply_hitstop(8)
	player_one.controls_locked = true
	player_two.controls_locked = true
	if winner == 1:
		_player_one_round_wins += 1
	elif winner == 2:
		_player_two_round_wins += 1
		_rounds_lost += 1
	round_ended.emit(winner)
	_update_round_pips()
	if _player_one_round_wins >= _rounds_to_win:
		_pending_match_winner = 1
	elif _player_two_round_wins >= _rounds_to_win:
		_pending_match_winner = 2
	var result_text := "DRAW" if winner == 0 else "PLAYER 1 TAKES ROUND" if winner == 1 else "PLAYER 2 TAKES ROUND"
	round_banner.text = "%s  %s" % [finish_type, result_text] if not finish_type.is_empty() else result_text
	round_banner.visible = true


## Displays the appropriate number during the fixed-frame round countdown.
func _update_round_countdown() -> void:
	if _round_phase_frames > 180:
		round_banner.text = "3"
	elif _round_phase_frames > 120:
		round_banner.text = "2"
	elif _round_phase_frames > 60:
		round_banner.text = "1"
	else:
		round_banner.text = "FIGHT!"
	round_banner.visible = true


## Updates the round score shown between the fighters' health bars.
func _update_round_pips() -> void:
	if round_pips_label == null:
		return
	round_pips_label.text = "ROUNDS  %d - %d  /  %d" % [
		_player_one_round_wins,
		_player_two_round_wins,
		_rounds_to_win
	]


## Keeps the completed combo callout visible for its configured combat-frame duration.
func _advance_combo_summaries() -> void:
	if _player_one_combo_summary_frames > 0:
		_player_one_combo_summary_frames -= 1
		if _player_one_combo_summary_frames == 0:
			player_one_combo_label.text = ""
	if _player_two_combo_summary_frames > 0:
		_player_two_combo_summary_frames -= 1
		if _player_two_combo_summary_frames == 0:
			player_two_combo_label.text = ""


## Returns the match-end label for the winning side and current mode.
func _get_match_result_message(winner: int) -> String:
	if winner == 0:
		return "DRAW"
	if GameState.campaign_mode:
		return "VICTORY" if winner == 1 else "DEFEAT"
	return "PLAYER 1 WINS" if winner == 1 else "PLAYER 2 WINS"


func _create_fighters() -> bool:
	var player_one_stats := GameState.get_character_stats(GameState.player_one_character)
	var player_one_move_set := GameState.get_character_move_set(GameState.player_one_character)
	var player_two_character := GameState.player_two_character
	if GameState.campaign_mode:
		player_two_character = _campaign_level.opponent_character
	var player_two_stats := GameState.get_character_stats(player_two_character)
	var player_two_move_set := GameState.get_character_move_set(player_two_character)
	if player_one_stats == null or player_one_move_set == null or player_two_stats == null or player_two_move_set == null:
		push_error("Could not load selected fighter data.")
		return false
	player_one = FIGHTER_SCENE.instantiate() as CharacterBody2D
	player_two = FIGHTER_SCENE.instantiate() as CharacterBody2D
	if player_one == null or player_two == null:
		push_error("Could not instantiate both fighters.")
		return false
	player_one.process_mode = Node.PROCESS_MODE_PAUSABLE
	player_two.process_mode = Node.PROCESS_MODE_PAUSABLE
	player_one.configure(
		1,
		player_one_stats.color,
		player_two,
		false,
		combat_sound_player,
		player_one_stats,
		player_one_move_set
	)
	player_two.configure(
		2,
		player_two_stats.color,
		player_one,
		GameState.campaign_mode,
		combat_sound_player,
		player_two_stats,
		player_two_move_set
	)
	if GameState.campaign_mode:
		player_two.max_health = _campaign_level.opponent_health
		player_two.health = player_two.max_health
		player_two.ai_reaction_frames = _campaign_level.ai_profile.reaction_frames
		player_two.ai_block_chance = _campaign_level.ai_profile.block_chance
		player_two.ai_combo_usage = _campaign_level.ai_profile.combo_usage
		player_two.ai_aggression = _campaign_level.ai_profile.aggression
		player_two.ai_special_usage = _campaign_level.ai_profile.special_usage
		player_two.ai_dodge_chance = _campaign_level.ai_profile.dodge_chance
		player_two.ai_whiff_punish_chance = _campaign_level.ai_profile.whiff_punish_chance
		player_two.ai_anti_air_chance = _campaign_level.ai_profile.anti_air_chance
		player_two.ai_behavior_style = _campaign_level.ai_profile.behavior_style
		player_two.ai_charge_usage = _campaign_level.ai_profile.charge_usage
		player_two.ai_max_charge_level = _campaign_level.ai_profile.max_charge_level
	player_one.combo_updated.connect(_on_combo_updated)
	player_two.combo_updated.connect(_on_combo_updated)
	player_one.combo_ended.connect(_on_combo_ended)
	player_two.combo_ended.connect(_on_combo_ended)
	player_one.meter_changed.connect(_on_meter_changed)
	player_two.meter_changed.connect(_on_meter_changed)
	player_one.meter_gained.connect(_on_meter_gained)
	player_two.meter_gained.connect(_on_meter_gained)
	player_one.insufficient_meter.connect(_on_insufficient_meter)
	player_two.insufficient_meter.connect(_on_insufficient_meter)
	player_one.position = Vector2(410, 610)
	player_two.position = Vector2(870, 610)
	if GameState.mode == "online" and not Net.is_host():
		player_one.set_physics_process(false)
		player_two.set_physics_process(false)
	add_child(player_one)
	add_child(player_two)
	player_one.add_collision_exception_with(player_two)
	player_two.add_collision_exception_with(player_one)
	return true


func _build_network_snapshot() -> Dictionary:
	var projectile_states: Array[Dictionary] = []
	for projectile in get_tree().get_nodes_in_group("combat_projectiles"):
		if projectile.has_method("get_network_state"):
			projectile_states.append(projectile.call("get_network_state"))
	return {
		"player_one_position": player_one.global_position,
		"player_one_velocity": player_one.velocity,
		"player_one_health": player_one.health,
		"player_one_meter": player_one.meter,
		"player_one_facing": player_one.facing,
		"player_one_state": player_one.call("get_visual_state_name"),
		"player_one_frame": player_one.get("_combat_frame"),
		"player_one_charge": player_one.get("_special_charging"),
		"player_one_charge_frames": player_one.get("_special_charge_frames"),
		"player_one_charge_level": player_one.get("_special_charge_level"),
		"player_two_position": player_two.global_position,
		"player_two_velocity": player_two.velocity,
		"player_two_health": player_two.health,
		"player_two_meter": player_two.meter,
		"player_two_facing": player_two.facing,
		"player_two_state": player_two.call("get_visual_state_name"),
		"player_two_frame": player_two.get("_combat_frame"),
		"player_two_charge": player_two.get("_special_charging"),
		"player_two_charge_frames": player_two.get("_special_charge_frames"),
		"player_two_charge_level": player_two.get("_special_charge_level"),
		"projectiles": projectile_states,
		"round_time": round_time,
		"round_state": _round_state,
		"round_number": _round_number,
		"player_one_round_wins": _player_one_round_wins,
		"player_two_round_wins": _player_two_round_wins,
		"round_banner": round_banner.text,
		"player_one_combo_text": player_one_combo_label.text,
		"player_two_combo_text": player_two_combo_label.text
	}


func _on_network_snapshot(snapshot: Dictionary) -> void:
	if Net.is_host() or round_finished:
		return
	var player_one_position: Variant = snapshot.get("player_one_position", player_one.global_position)
	var player_two_position: Variant = snapshot.get("player_two_position", player_two.global_position)
	if player_one_position is Vector2:
		_remote_player_one_target = player_one_position
		_has_remote_player_one_target = true
	var player_one_velocity: Variant = snapshot.get("player_one_velocity", player_one.velocity)
	if player_one_velocity is Vector2:
		player_one.velocity = player_one_velocity
	player_one.health = float(snapshot.get("player_one_health", player_one.health))
	player_one.meter = float(snapshot.get("player_one_meter", player_one.meter))
	player_one.facing = float(snapshot.get("player_one_facing", player_one.facing))
	if player_two_position is Vector2:
		_remote_player_two_target = player_two_position
		_has_remote_player_two_target = true
	var player_two_velocity: Variant = snapshot.get("player_two_velocity", player_two.velocity)
	if player_two_velocity is Vector2:
		player_two.velocity = player_two_velocity
	player_two.health = float(snapshot.get("player_two_health", player_two.health))
	player_two.meter = float(snapshot.get("player_two_meter", player_two.meter))
	player_two.facing = float(snapshot.get("player_two_facing", player_two.facing))
	round_time = float(snapshot.get("round_time", round_time))
	_round_state = int(snapshot.get("round_state", _round_state))
	_round_number = int(snapshot.get("round_number", _round_number))
	_player_one_round_wins = int(snapshot.get("player_one_round_wins", _player_one_round_wins))
	_player_two_round_wins = int(snapshot.get("player_two_round_wins", _player_two_round_wins))
	round_banner.text = str(snapshot.get("round_banner", round_banner.text))
	round_banner.visible = _round_state != RoundState.FIGHTING
	_set_touch_controls_active(_round_state == RoundState.FIGHTING)
	_update_round_pips()
	player_one_combo_label.text = str(snapshot.get("player_one_combo_text", ""))
	player_two_combo_label.text = str(snapshot.get("player_two_combo_text", ""))
	player_one.call(
		"apply_remote_visual",
		str(snapshot.get("player_one_state", "IDLE")),
		int(snapshot.get("player_one_frame", 0)),
		float(snapshot.get("player_one_facing", player_one.facing))
	)
	player_two.call(
		"apply_remote_visual",
		str(snapshot.get("player_two_state", "IDLE")),
		int(snapshot.get("player_two_frame", 0)),
		float(snapshot.get("player_two_facing", player_two.facing))
	)
	player_one.call(
		"apply_remote_charge",
		bool(snapshot.get("player_one_charge", false)),
		int(snapshot.get("player_one_charge_frames", 0)),
		int(snapshot.get("player_one_charge_level", 1))
	)
	player_two.call(
		"apply_remote_charge",
		bool(snapshot.get("player_two_charge", false)),
		int(snapshot.get("player_two_charge_frames", 0)),
		int(snapshot.get("player_two_charge_level", 1))
	)
	_sync_remote_projectiles(snapshot.get("projectiles", []))
	player_one_bar.value = player_one.health
	player_two_bar.value = player_two.health
	timer_label.text = "∞" if GameState.training_mode else "%02d" % ceili(round_time)


func _smooth_remote_fighter_positions(delta: float) -> void:
	if _has_remote_player_one_target:
		var player_one_distance := player_one.global_position.distance_to(_remote_player_one_target)
		if player_one_distance > 200.0:
			player_one.global_position = _remote_player_one_target
		else:
			player_one.global_position = player_one.global_position.lerp(
				_remote_player_one_target,
				1.0 - exp(-delta * 20.0)
			)
	if _has_remote_player_two_target:
		var player_two_distance := player_two.global_position.distance_to(_remote_player_two_target)
		if player_two_distance > 200.0:
			player_two.global_position = _remote_player_two_target
		else:
			player_two.global_position = player_two.global_position.lerp(
				_remote_player_two_target,
				1.0 - exp(-delta * 20.0)
			)


func _sync_remote_projectiles(states: Variant) -> void:
	if not states is Array:
		return
	var visible_projectile_ids: Dictionary = {}
	for state in states:
		if not state is Dictionary:
			continue
		var projectile_id := int(state.get("id", 0))
		if projectile_id <= 0:
			continue
		visible_projectile_ids[projectile_id] = true
		var replica := _remote_projectile_replicas.get(projectile_id) as CombatProjectile
		if replica == null or not is_instance_valid(replica):
			replica = PROJECTILE_SCENE.instantiate() as CombatProjectile
			if replica == null:
				push_error("Could not instantiate a remote projectile visual.")
				continue
			replica.process_mode = Node.PROCESS_MODE_PAUSABLE
			add_child(replica)
			replica.configure_remote(state)
			_remote_projectile_replicas[projectile_id] = replica
		else:
			replica.apply_network_state(state)
	for projectile_id in _remote_projectile_replicas.keys():
		if visible_projectile_ids.has(projectile_id):
			continue
		var stale_replica := _remote_projectile_replicas[projectile_id] as CombatProjectile
		if is_instance_valid(stale_replica):
			stale_replica.queue_free()
		_remote_projectile_replicas.erase(projectile_id)


func _on_network_match_result(result: Dictionary) -> void:
	if round_finished:
		return
	var host_won := bool(result.get("won", false))
	_finish_round("YOU LOSE" if host_won else "YOU WIN", not host_won, false)


func _on_network_disconnected(message: String) -> void:
	if _scene_transitioning:
		return
	_set_touch_controls_active(false)
	if is_instance_valid(player_one):
		player_one.call("cancel_special_charge")
	if is_instance_valid(player_two):
		player_two.call("cancel_special_charge")
	get_tree().paused = false
	GameState.mode = "offline"
	GameState.campaign_mode = false
	GameState.training_mode = false
	GameState.last_result = {"message": message}
	call_deferred("_change_to_main_menu")


func _create_hud() -> void:
	var layer := CanvasLayer.new()
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(layer)
	var hud := Control.new()
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(hud)

	var player_one_stats := player_one.get("character_stats") as CharacterStats
	var player_two_stats := player_two.get("character_stats") as CharacterStats
	var player_one_display := player_one_stats.display_name if player_one_stats != null else "Fighter"
	var player_two_display := player_two_stats.display_name if player_two_stats != null else "Fighter"
	var left_player_name := "PLAYER 1  /  %s" % player_one_display.to_upper()
	if GameState.mode == "online" and not Net.is_host():
		left_player_name = "HOST  /  %s" % player_one_display.to_upper()
	var left_name := _make_label(left_player_name, Vector2(80, 14), Vector2(420, 26), 20, HORIZONTAL_ALIGNMENT_LEFT)
	hud.add_child(left_name)
	var opponent_name := "PLAYER 2  /  %s" % player_two_display.to_upper()
	if GameState.training_mode:
		opponent_name = "TRAINING BOT  /  %s" % player_two_display.to_upper()
	elif GameState.campaign_mode:
		opponent_name = "%s  /  %s" % [_campaign_level.opponent, player_two_display.to_upper()]
	elif GameState.mode == "online":
		opponent_name = "GUEST  /  %s" % player_two_display.to_upper() if Net.is_host() else "YOU  /  %s" % player_two_display.to_upper()
	player_two_name = _make_label(opponent_name, Vector2(780, 14), Vector2(420, 26), 20, HORIZONTAL_ALIGNMENT_RIGHT)
	hud.add_child(player_two_name)

	player_one_bar = _make_health_bar(Vector2(80, 42), player_one_stats.color if player_one_stats != null else Color("#38a9ff"))
	player_two_bar = _make_health_bar(Vector2(740, 42), player_two_stats.color if player_two_stats != null else Color("#ff5868"))
	player_one_bar.max_value = player_one.max_health
	player_two_bar.max_value = player_two.max_health
	hud.add_child(player_one_bar)
	hud.add_child(player_two_bar)
	player_one_meter_label = _make_label("SPECIAL  %03d / %03d" % [roundi(player_one.meter), roundi(player_one.combat_rules.meter_max_value)], Vector2(80, 72), Vector2(460, 16), 12, HORIZONTAL_ALIGNMENT_LEFT)
	player_one_meter_label.add_theme_color_override("font_color", Color("#a9eaff"))
	hud.add_child(player_one_meter_label)
	player_two_meter_label = _make_label("SPECIAL  %03d / %03d" % [roundi(player_two.meter), roundi(player_two.combat_rules.meter_max_value)], Vector2(740, 72), Vector2(460, 16), 12, HORIZONTAL_ALIGNMENT_RIGHT)
	player_two_meter_label.add_theme_color_override("font_color", Color("#ffe0a0"))
	hud.add_child(player_two_meter_label)
	player_one_meter = _make_health_bar(Vector2(80, 88), Color("#36c9ff"))
	player_two_meter = _make_health_bar(Vector2(740, 88), Color("#ffbd4a"))
	player_one_meter.size.y = 16.0
	player_two_meter.size.y = 16.0
	player_one_meter.max_value = player_one.combat_rules.meter_max_value
	player_two_meter.max_value = player_two.combat_rules.meter_max_value
	player_one_meter.value = player_one.meter
	player_two_meter.value = player_two.meter
	hud.add_child(player_one_meter)
	hud.add_child(player_two_meter)
	_add_meter_threshold_markers(hud, player_one_meter, player_one)
	_add_meter_threshold_markers(hud, player_two_meter, player_two)
	_refresh_meter_hud(1, player_one.meter)
	_refresh_meter_hud(2, player_two.meter)

	player_one_combo_label = _make_label("", Vector2(80, 110), Vector2(460, 54), 18, HORIZONTAL_ALIGNMENT_LEFT)
	player_one_combo_label.add_theme_color_override("font_color", Color("#7ed7ff"))
	hud.add_child(player_one_combo_label)
	player_two_combo_label = _make_label("", Vector2(740, 110), Vector2(460, 54), 18, HORIZONTAL_ALIGNMENT_RIGHT)
	player_two_combo_label.add_theme_color_override("font_color", Color("#ff8994"))
	hud.add_child(player_two_combo_label)

	timer_label = _make_label(
		"∞" if GameState.training_mode else "%02d" % ceili(round_time),
		Vector2(570, 32),
		Vector2(140, 50),
		36,
		HORIZONTAL_ALIGNMENT_CENTER
	)
	timer_label.add_theme_color_override("font_color", Color("#ffe39a"))
	hud.add_child(timer_label)
	round_pips_label = _make_label("", Vector2(520, 88), Vector2(240, 26), 16, HORIZONTAL_ALIGNMENT_CENTER)
	hud.add_child(round_pips_label)
	round_banner = _make_label("", Vector2(340, 310), Vector2(600, 88), 48, HORIZONTAL_ALIGNMENT_CENTER)
	round_banner.add_theme_color_override("font_color", Color("#ffe39a"))
	round_banner.add_theme_color_override("font_outline_color", Color("#101a30"))
	round_banner.add_theme_constant_override("outline_size", 5)
	hud.add_child(round_banner)
	if GameState.training_mode:
		training_frame_data_label = _make_label("", Vector2(180, 630), Vector2(920, 66), 14, HORIZONTAL_ALIGNMENT_CENTER)
		training_frame_data_label.add_theme_color_override("font_color", Color("#b8f5c2"))
		hud.add_child(training_frame_data_label)
	_update_round_pips()

	var stage_text := "STAGE %d" % (GameState.selected_stage + 1)
	if GameState.campaign_mode:
		stage_text = "LEVEL %d  /  %s" % [GameState.current_level, _campaign_level.modifier]
	var stage_label := _make_label(stage_text, Vector2(500, 140), Vector2(280, 28), 16, HORIZONTAL_ALIGNMENT_CENTER)
	hud.add_child(stage_label)
	if GameState.campaign_mode:
		_campaign_goal_label = _make_label(
			"%s\n%s" % [_campaign_level.goal_text.to_upper(), _campaign_level.modifier.to_upper()],
			Vector2(340, 210),
			Vector2(600, 90),
			26,
			HORIZONTAL_ALIGNMENT_CENTER
		)
		_campaign_goal_label.add_theme_color_override("font_color", Color("#ffe39a"))
		_campaign_goal_label.add_theme_color_override("font_outline_color", Color("#101a30"))
		_campaign_goal_label.add_theme_constant_override("outline_size", 5)
		hud.add_child(_campaign_goal_label)
		_campaign_goal_timer = 3.5

	pause_button = Button.new()
	pause_button.text = "PAUSE"
	pause_button.position = Vector2(600, 170)
	pause_button.size = Vector2(80, 28)
	pause_button.add_theme_font_size_override("font_size", 14)
	pause_button.pressed.connect(_toggle_pause)
	pause_button.visible = GameState.mode != "online"
	hud.add_child(pause_button)

	_build_pause_overlay(layer)
	_build_result_overlay(layer)


func _make_label(text_value: String, position_value: Vector2, size_value: Vector2, font_size: int, alignment: HorizontalAlignment) -> Label:
	var label := Label.new()
	label.text = text_value
	label.position = position_value
	label.size = size_value
	label.horizontal_alignment = alignment
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", Color.WHITE)
	return label


func _make_health_bar(position_value: Vector2, fill_color: Color) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.position = position_value
	bar.size = Vector2(460, 28)
	bar.min_value = 0.0
	bar.max_value = 100.0
	bar.value = 100.0
	bar.show_percentage = false

	var background := StyleBoxFlat.new()
	background.bg_color = Color("#19283a")
	background.set_corner_radius_all(5)
	bar.add_theme_stylebox_override("background", background)

	var fill := StyleBoxFlat.new()
	fill.bg_color = fill_color
	fill.set_corner_radius_all(5)
	bar.add_theme_stylebox_override("fill", fill)
	return bar


func _on_combo_updated(player_number: int, hit_count: int, damage: float) -> void:
	_shake_timer = player_one.combat_rules.screen_shake_duration
	if player_number == 1:
		_player_one_combo_summary_frames = 0
		player_one_combo_hits = hit_count
		player_one_combo_damage = damage
		_max_combo_hits = maxi(_max_combo_hits, hit_count)
		_update_combo_label(player_one_combo_label, player_one_combo_hits, player_one_combo_damage)
	else:
		_player_two_combo_summary_frames = 0
		player_two_combo_hits = hit_count
		player_two_combo_damage = damage
		_update_combo_label(player_two_combo_label, player_two_combo_hits, player_two_combo_damage)


func _on_combo_ended(player_number: int, hit_count: int, damage: float) -> void:
	var rules: CombatRules = player_one.combat_rules
	if player_number == 1:
		player_one_combo_hits = 0
		player_one_combo_damage = 0.0
		if hit_count >= rules.combo_display_minimum_hits:
			player_one_combo_label.text = "COMBO END  %d HITS / %.0f DAMAGE" % [hit_count, damage]
			_player_one_combo_summary_frames = rules.combo_summary_frames
		else:
			player_one_combo_label.text = ""
	else:
		player_two_combo_hits = 0
		player_two_combo_damage = 0.0
		if hit_count >= rules.combo_display_minimum_hits:
			player_two_combo_label.text = "COMBO END  %d HITS / %.0f DAMAGE" % [hit_count, damage]
			_player_two_combo_summary_frames = rules.combo_summary_frames
		else:
			player_two_combo_label.text = ""


func _on_meter_changed(player_number: int, value: float) -> void:
	_refresh_meter_hud(player_number, value)


func _on_meter_gained(player_number: int, amount: float) -> void:
	if player_number == 1:
		_player_one_last_meter_gain = amount
	else:
		_player_two_last_meter_gain = amount


func _refresh_meter_hud(player_number: int, value: float) -> void:
	var fighter := player_one if player_number == 1 else player_two
	var meter_bar := player_one_meter if player_number == 1 else player_two_meter
	var meter_label := player_one_meter_label if player_number == 1 else player_two_meter_label
	if not is_instance_valid(fighter):
		return
	var rules := fighter.combat_rules as CombatRules
	if is_instance_valid(meter_bar):
		meter_bar.value = value
		var fill_color := Color("#36c9ff") if player_number == 1 else Color("#ffbd4a")
		var move_set := fighter.get("move_set") as CombatMoveSet
		if move_set != null:
			var ex_move := move_set.get_move(&"ex_special")
			var super_move := move_set.get_move(&"super")
			if super_move != null and value >= super_move.meter_cost:
				fill_color = Color("#ff3b30")
			elif ex_move != null and value >= ex_move.meter_cost:
				fill_color = Color("#ffd34d")
		var fill := StyleBoxFlat.new()
		fill.bg_color = fill_color
		fill.set_corner_radius_all(5)
		meter_bar.add_theme_stylebox_override("fill", fill)
		if rules != null:
			meter_bar.max_value = rules.meter_max_value
	if is_instance_valid(meter_label) and rules != null:
		meter_label.text = "SPECIAL  %03d / %03d" % [roundi(value), roundi(rules.meter_max_value)]


func _add_meter_threshold_markers(hud: Control, meter_bar: ProgressBar, fighter: Node) -> void:
	var rules := fighter.get("combat_rules") as CombatRules
	var move_set := fighter.get("move_set") as CombatMoveSet
	if rules == null or move_set == null or rules.meter_max_value <= 0.0:
		return
	for move_id in [&"ex_special", &"super"]:
		var move := move_set.get_move(move_id)
		if move == null:
			continue
		var marker := ColorRect.new()
		marker.color = Color("#ffd34d") if move_id == &"ex_special" else Color("#ff3b30")
		marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var marker_width := 3.0
		var marker_x := meter_bar.position.x + meter_bar.size.x * move.meter_cost / rules.meter_max_value
		if move.meter_cost >= rules.meter_max_value:
			marker_x -= marker_width
		marker.position = Vector2(marker_x, meter_bar.position.y - 2.0)
		marker.size = Vector2(marker_width, meter_bar.size.y + 4.0)
		hud.add_child(marker)


## Briefly flashes the selected player's meter bar when an EX or Super lacks meter.
func _on_insufficient_meter(player_number: int) -> void:
	var meter_bar := player_one_meter if player_number == 1 else player_two_meter
	if not is_instance_valid(meter_bar):
		return
	var original_modulate := meter_bar.modulate
	meter_bar.modulate = Color("#ff5b62")
	var tween := create_tween()
	tween.tween_property(meter_bar, "modulate", original_modulate, 0.18)


func _update_camera_shake(delta: float) -> void:
	_shake_timer = maxf(0.0, _shake_timer - delta)
	if _shake_timer > 0.0:
		camera.offset = Vector2(
			randf_range(-player_one.combat_rules.screen_shake_x, player_one.combat_rules.screen_shake_x),
			randf_range(-player_one.combat_rules.screen_shake_y, player_one.combat_rules.screen_shake_y)
		)
	else:
		camera.offset = Vector2.ZERO


func _update_combo_label(label: Label, hit_count: int, damage: float) -> void:
	if hit_count < player_one.combat_rules.combo_display_minimum_hits:
		label.text = ""
		return
	var callout := ""
	match hit_count:
		2:
			callout = "NICE!"
		3:
			callout = "GREAT!"
		4, 5:
			callout = "AMAZING!"
		_:
			if hit_count >= 6:
				callout = "INCREDIBLE!"
	label.text = "%d HIT  %s\n%.0f COMBO DAMAGE" % [hit_count, callout, damage]


func _build_result_overlay(layer: CanvasLayer) -> void:
	result_overlay = Control.new()
	result_overlay.visible = false
	result_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	result_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	result_overlay.process_mode = Node.PROCESS_MODE_ALWAYS
	layer.add_child(result_overlay)

	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.04, 0.08, 0.78)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	result_overlay.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	result_overlay.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(520, 390)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	center.add_child(panel)
	var content := VBoxContainer.new()
	content.alignment = BoxContainer.ALIGNMENT_CENTER
	content.add_theme_constant_override("separation", 14)
	panel.add_child(content)

	result_label = Label.new()
	result_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result_label.add_theme_font_size_override("font_size", 36)
	content.add_child(result_label)

	result_details_label = Label.new()
	result_details_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result_details_label.add_theme_font_size_override("font_size", 20)
	content.add_child(result_details_label)

	var rematch := Button.new()
	rematch.text = "RETRY"
	rematch.custom_minimum_size.y = 44
	rematch.mouse_filter = Control.MOUSE_FILTER_STOP
	rematch.pressed.connect(_rematch_round)
	content.add_child(rematch)

	next_level_button = Button.new()
	next_level_button.text = "NEXT LEVEL"
	next_level_button.custom_minimum_size.y = 44
	next_level_button.mouse_filter = Control.MOUSE_FILTER_STOP
	next_level_button.visible = false
	next_level_button.pressed.connect(_next_campaign_level)
	content.add_child(next_level_button)

	var main_menu := Button.new()
	main_menu.text = "MAIN MENU"
	main_menu.custom_minimum_size.y = 44
	main_menu.mouse_filter = Control.MOUSE_FILTER_STOP
	main_menu.pressed.connect(_return_to_menu)
	content.add_child(main_menu)

	result_retry_button = rematch


func _build_pause_overlay(layer: CanvasLayer) -> void:
	pause_overlay = Control.new()
	pause_overlay.visible = false
	pause_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pause_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	pause_overlay.process_mode = Node.PROCESS_MODE_ALWAYS
	layer.add_child(pause_overlay)

	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.04, 0.08, 0.78)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pause_overlay.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pause_overlay.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(420, 360)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	center.add_child(panel)
	var content := VBoxContainer.new()
	content.alignment = BoxContainer.ALIGNMENT_CENTER
	content.add_theme_constant_override("separation", 12)
	panel.add_child(content)

	var heading := Label.new()
	heading.text = "PAUSED"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_size_override("font_size", 32)
	content.add_child(heading)

	var resume := Button.new()
	resume.text = "RESUME ROUND"
	resume.custom_minimum_size.y = 44
	resume.mouse_filter = Control.MOUSE_FILTER_STOP
	resume.pressed.connect(_resume_round)
	content.add_child(resume)

	var restart := Button.new()
	restart.text = "RESTART ROUND"
	restart.custom_minimum_size.y = 44
	restart.mouse_filter = Control.MOUSE_FILTER_STOP
	restart.pressed.connect(_rematch_round)
	content.add_child(restart)
	if GameState.training_mode:
		training_dummy_button = Button.new()
		training_dummy_button.custom_minimum_size.y = 44
		training_dummy_button.mouse_filter = Control.MOUSE_FILTER_STOP
		training_dummy_button.pressed.connect(_cycle_training_dummy)
		content.add_child(training_dummy_button)
		_refresh_training_dummy_button()

	pause_sound_button = Button.new()
	pause_sound_button.custom_minimum_size.y = 44
	pause_sound_button.mouse_filter = Control.MOUSE_FILTER_STOP
	pause_sound_button.pressed.connect(_toggle_sound)
	content.add_child(pause_sound_button)
	_refresh_pause_sound_button()

	pause_status_label = Label.new()
	pause_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pause_status_label.add_theme_color_override("font_color", Color("#ffb8a8"))
	content.add_child(pause_status_label)

	var main_menu := Button.new()
	main_menu.text = "QUIT TO MENU"
	main_menu.custom_minimum_size.y = 44
	main_menu.mouse_filter = Control.MOUSE_FILTER_STOP
	main_menu.pressed.connect(_return_to_menu)
	content.add_child(main_menu)


func _toggle_sound() -> void:
	if not GameState.set_sound_enabled(not GameState.sound_enabled):
		pause_status_label.text = "Could not save the sound setting."
	else:
		pause_status_label.text = ""
	_refresh_pause_sound_button()


func _refresh_pause_sound_button() -> void:
	if pause_sound_button != null:
		pause_sound_button.text = "SOUND: ON" if GameState.sound_enabled else "SOUND: OFF"


## Cycles the training dummy through stand, block, jump, record, and replay behavior.
func _cycle_training_dummy() -> void:
	if not GameState.training_mode or player_two == null:
		return
	var modes: Array = [
		Fighter.TrainingDummyMode.STAND,
		Fighter.TrainingDummyMode.BLOCK,
		Fighter.TrainingDummyMode.JUMP,
		Fighter.TrainingDummyMode.RECORD,
		Fighter.TrainingDummyMode.REPLAY
	]
	var current_index := modes.find(player_two.training_dummy_mode)
	var next_mode: int = modes[(current_index + 1) % modes.size()]
	player_two.set("training_dummy_mode", next_mode)
	if next_mode == Fighter.TrainingDummyMode.RECORD:
		player_one.clear_training_recording()
	elif next_mode == Fighter.TrainingDummyMode.REPLAY:
		player_two.start_training_replay()
	_refresh_training_dummy_button()


func _refresh_training_dummy_button() -> void:
	if training_dummy_button == null or player_two == null:
		return
	var mode_names := ["STAND", "BLOCK", "JUMP", "RECORD", "REPLAY"]
	var mode_text: String = mode_names[int(player_two.training_dummy_mode)]
	if player_two.training_dummy_mode in [
		Fighter.TrainingDummyMode.RECORD,
		Fighter.TrainingDummyMode.REPLAY
	]:
		mode_text += " (%d FRAMES)" % player_one.get_training_recorded_frame_count()
	training_dummy_button.text = "DUMMY: %s" % mode_text


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not round_finished:
		_toggle_pause()
		get_viewport().set_input_as_handled()


func _toggle_pause() -> void:
	if round_finished or GameState.mode == "online":
		return
	if round_paused:
		_resume_round()
		return
	round_paused = true
	_set_touch_controls_active(false)
	if is_instance_valid(player_one):
		player_one.call("cancel_special_charge")
	if is_instance_valid(player_two):
		player_two.call("cancel_special_charge")
	combat_sound_player.stop()
	get_tree().paused = true
	pause_overlay.visible = true


func _resume_round() -> void:
	round_paused = false
	pause_overlay.visible = false
	get_tree().paused = false
	_set_touch_controls_active(_round_state == RoundState.FIGHTING)


func _finish_round(message: String, player_one_won: bool, broadcast_online_result: bool = true) -> void:
	if round_finished:
		return
	round_finished = true
	_round_state = RoundState.MATCH_END
	round_paused = false
	_set_touch_controls_active(false)
	if is_instance_valid(player_one):
		player_one.call("cancel_special_charge")
	if is_instance_valid(player_two):
		player_two.call("cancel_special_charge")
	player_one.controls_locked = true
	player_two.controls_locked = true
	combat_sound_player.stop()
	var is_campaign_match := GameState.mode == "offline" and GameState.campaign_mode
	var score := int(player_one.health * 10.0 + round_time * 5.0 + _max_combo_hits * 100.0)
	var stars := 0
	var save_message := ""
	if is_campaign_match and player_one_won:
		stars = _calculate_campaign_stars()
		if not GameState.complete_level(GameState.current_level, stars):
			save_message = "\nProgress could not be saved."
	GameState.last_result = {
		"won": player_one_won,
		"level": GameState.current_level,
		"remaining_health": player_one.health,
		"remaining_time": round_time,
		"max_combo": _max_combo_hits,
		"rounds_won": _player_one_round_wins,
		"rounds_lost": _rounds_lost,
		"round_number": _round_number,
		"stars": stars,
		"score": score
	}
	var winner := 0 if message == "DRAW" else 1 if player_one_won else 2
	match_ended.emit(winner, GameState.last_result)
	if broadcast_online_result and GameState.mode == "online" and Net.is_host():
		Net.send_match_result({"message": message, "won": player_one_won})
	get_tree().paused = true
	pause_button.disabled = true
	result_label.text = message
	result_retry_button.visible = GameState.mode != "online"
	if is_campaign_match:
		var stars_text := "★".repeat(stars) if stars > 0 else "—"
		result_details_label.text = "%s\nSCORE: %d\nHEALTH: %.0f   TIME: %d   BEST COMBO: %d   ROUNDS LOST: %d%s" % [
			stars_text,
			score,
			player_one.health,
			ceili(round_time),
			_max_combo_hits,
			_rounds_lost,
			save_message
		]
		next_level_button.visible = true
		next_level_button.disabled = not player_one_won or GameState.current_level >= GameState.CAMPAIGN_LEVEL_COUNT or not GameState.is_unlocked(GameState.current_level + 1)
	else:
		result_details_label.text = ""
		next_level_button.visible = false
	result_overlay.visible = true


func _calculate_campaign_stars() -> int:
	var health_ratio: float = float(player_one.health) / maxf(1.0, float(player_one.max_health))
	var time_ratio := round_time / maxf(1.0, _campaign_level.round_time)
	if (
		health_ratio >= _campaign_level.three_star_health_ratio
		and time_ratio >= _campaign_level.three_star_time_ratio
		and _max_combo_hits >= _campaign_level.three_star_combo_hits
	):
		return 3
	if (
		health_ratio >= _campaign_level.two_star_health_ratio
		or time_ratio >= _campaign_level.two_star_time_ratio
		or _max_combo_hits >= _campaign_level.two_star_combo_hits
	):
		return 2
	return 1


func _rematch_round() -> void:
	if _scene_transitioning:
		return
	_scene_transitioning = true
	get_tree().paused = false
	get_tree().call_deferred("reload_current_scene")


func _next_campaign_level() -> void:
	if _scene_transitioning or not GameState.campaign_mode or not bool(GameState.last_result.get("won", false)):
		return
	if GameState.current_level >= GameState.CAMPAIGN_LEVEL_COUNT:
		return
	_scene_transitioning = true
	GameState.current_level += 1
	GameState.last_result = {}
	get_tree().paused = false
	get_tree().call_deferred("reload_current_scene")


func _return_to_menu() -> void:
	if _scene_transitioning:
		return
	_scene_transitioning = true
	round_finished = true
	_set_touch_controls_active(false)
	if GameState.mode == "online":
		Net.leave()
	round_paused = false
	get_tree().paused = false
	GameState.training_mode = false
	GameState.campaign_mode = false
	GameState.mode = "offline"
	GameState.selected_stage = 0
	call_deferred("_change_to_main_menu")


func _change_to_main_menu() -> void:
	var menu_scene := load("res://scenes/menus/main_menu.tscn") as PackedScene
	if menu_scene == null:
		_scene_transitioning = false
		push_error("Could not load the main menu scene.")
		return
	var error := get_tree().change_scene_to_packed(menu_scene)
	if error != OK:
		_scene_transitioning = false
		push_error("Could not return to the main menu (error %d)." % error)
