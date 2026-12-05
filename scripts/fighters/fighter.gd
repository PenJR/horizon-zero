class_name Fighter
extends CharacterBody2D

enum TrainingDummyMode {
	STAND,
	BLOCK,
	JUMP,
	RECORD,
	REPLAY
}

const HIT_RESOLVER = preload("res://scripts/combat/hit_resolver.gd")
const PROJECTILE_SCENE: PackedScene = preload("res://scenes/combat/projectile.tscn")
const SPRITE_FRAME_SIZE := Vector2(41.0, 28.0)
const MAX_PROJECTILES_PER_FIGHTER: int = 2
const FIGHTER_STATE_NAMES: Array[String] = [
	"IDLE", "WALK", "DASH", "CROUCH", "JUMP", "AIR_ATTACK",
	"ATTACK_STARTUP", "ATTACK_ACTIVE", "ATTACK_RECOVERY", "BLOCK",
	"HITSTUN", "BLOCKSTUN", "KNOCKDOWN", "GETUP", "DODGE", "DEAD",
	"AIRBORNE_HITSTUN", "CHARGING"
]
const IDLE_SHEET: Texture2D = preload("res://assets/characters/Kung Fu Platformer Character/Idle.png")
const HIT_SHEET: Texture2D = preload("res://assets/characters/Kung Fu Platformer Character/Hit.png")
const RUN_SHEET: Texture2D = preload("res://assets/characters/Kung Fu Platformer Character/Run.png")
const KICK_SHEET: Texture2D = preload("res://assets/characters/Kung Fu Platformer Character/Side Kick.png")
const JUMP_SHEET: Texture2D = preload("res://assets/characters/Kung Fu Platformer Character/Jump Standing (Decomposed)/C1a - Hop JS.png")
const ATTACK_MELEE_SOUND: AudioStream = preload("res://assets/audio/Helton Yan's Old-School Shonen SFX/FGHTClth_Anime Swing 1.wav")
const SPECIAL_MELEE_SOUND: AudioStream = preload("res://assets/audio/Helton Yan's Old-School Shonen SFX/FGHTImpt_Anime Melee 2.wav")
const LIGHT_HIT_SOUND: AudioStream = preload("res://assets/audio/Helton Yan's Old-School Shonen SFX/FGHTImpt_Anime Melee 3.wav")
const MEDIUM_HIT_SOUND: AudioStream = preload("res://assets/audio/Helton Yan's Old-School Shonen SFX/FGHTImpt_Anime Melee 4.wav")
const HEAVY_HIT_SOUND: AudioStream = preload("res://assets/audio/Helton Yan's Old-School Shonen SFX/FGHTImpt_Anime Melee 5.wav")
const BLOCK_HIT_SOUND: AudioStream = preload("res://assets/audio/Helton Yan's Old-School Shonen SFX/FGHTImpt_Anime Melee 8.wav")
const DODGE_SOUND: AudioStream = preload("res://assets/audio/Helton Yan's Old-School Shonen SFX/FGHTMisc_Anime Dodge 1.wav")

@export var player_number: int = 1
@export var is_ai: bool = false
@export var fighter_color: Color = Color("#38a9ff")
@export var character_stats: CharacterStats
@export var move_set: CombatMoveSet
@export var combat_rules: CombatRules
@export var max_health: float = 1000.0
@export var controls_locked: bool = false
@export_range(1, 60, 1) var ai_reaction_frames: int = 20
@export_range(0.0, 1.0, 0.05) var ai_block_chance: float = 0.2
@export_range(0.0, 1.0, 0.05) var ai_combo_usage: float = 0.35
@export_range(0.1, 1.0, 0.05) var ai_aggression: float = 0.65
@export_range(0.0, 1.0, 0.05) var ai_special_usage: float = 0.28
@export_range(0.0, 1.0, 0.05) var ai_dodge_chance: float = 0.1
@export_range(0.0, 1.0, 0.05) var ai_whiff_punish_chance: float = 0.2
@export_range(0.0, 1.0, 0.05) var ai_anti_air_chance: float = 0.2
@export_range(0.0, 1.0, 0.05) var ai_charge_usage: float = 0.0
@export_range(1, 3, 1) var ai_max_charge_level: int = 1
@export_enum("rushdown", "zoner") var ai_behavior_style: String = "rushdown"
@export var training_dummy_mode: TrainingDummyMode = TrainingDummyMode.STAND

var health: float = 1000.0
var _meter: CombatMeter
var meter: float:
	get:
		return _meter.value
	set(value):
		_meter.set_value(value)
var _input_buffer: CombatInputBuffer = CombatInputBuffer.new()
var _combo_tracker: ComboTracker = ComboTracker.new()
var enemy: CharacterBody2D
var combat_state: int = FighterState.State.IDLE
var facing: float = 1.0
var is_blocking: bool = false
var last_hit_was_blocked: bool = false
var combat_sound_player: AudioStreamPlayer

signal combo_hit(player_number: int, damage: float)
signal combo_updated(player_number: int, count: int, damage: float)
signal combo_ended(player_number: int, count: int, damage: float)
signal meter_changed(player_number: int, value: float)
signal meter_gained(player_number: int, amount: float)
signal insufficient_meter(player_number: int)
signal hit_landed(attacker: Node, defender: Node, move: CombatMoveData)
signal state_changed(player_number: int, state: int)
signal health_changed(player_number: int, current_health: float, maximum_health: float)
signal fighter_died(player_number: int)

@onready var body_shape: CollisionShape2D = $BodyShape
@onready var attack_area: Area2D = $HitArea
@onready var attack_shape: CollisionShape2D = $HitArea/AttackShape
@onready var placeholder_visual: ColorRect = $PlaceholderVisual

var _attack_kind: String = ""
var _attack_sequence: int = 0
var _active_attack_sequence: int = 0
var _projectile_meter_attempts: Dictionary = {}
var _attack_variant: String = "neutral"
var _attack_elapsed: int = 0
var _attack_hit: bool = false
var _attack_hit_count: int = 0
var _last_multi_hit_frame: int = -1000
var _projectile_spawned: bool = false
var _attack_confirmed: bool = false
var _move_data: Dictionary = {}
var _buffered_attack: String = ""
var _buffered_attack_expires_at: int = 0
var _combat_frame: int = 0
var _move_cooldowns: Dictionary = {}
var _projectile_cooldown_frames: int = 0
var _air_special_used: bool = false
var _special_charging: bool = false
var _special_charge_frames: int = 0
var _special_charge_level: int = 1
var _previous_special_charge_level: int = 1
var _charge_flash_frames: int = 0
var _ai_charge_target_level: int = 1
var _dash_timer: int = 0
var _dash_elapsed: int = 0
var _dash_direction: float = 1.0
var _dash_is_back: bool = false
var _dodge_timer: int = 0
var _dodge_elapsed: int = 0
var _dodge_cooldown: int = 0
var _dodge_direction: float = 1.0
var _hit_stun_frames: int = 0
var _airborne_hitstun: bool = false
var _airborne_hitstun_frames: int = 0
var _air_combo_active: bool = false
var _block_stun_frames: int = 0
var _hitstop_frames: int = 0
var _hitstop_started_physics_frame: int = -1
var _hit_flash_frames: int = 0
var _combo_received_frames: int = 0
var _combo_received_count: int = 0
var _air_jumps_used: int = 0
var _air_dash_used: bool = false
var _last_left_tap: int = -1000
var _last_right_tap: int = -1000
var _ai_decision_timer_frames: int = 0
var _ai_block_timer_frames: int = 0
var _ai_should_block: bool = false
var _ai_should_dodge: bool = false
var _crouching: bool = false
var _air_normals_in_combo: int = 0
var _pending_chord_action: StringName = &""
var _pending_chord_frames: int = 0
var _knockdown_pending: bool = false
var _knockdown_frames: int = 0
var _getup_invulnerable_frames: int = 0
var _dash_cancel_used_in_combo: bool = false
var _juggle_gravity_scale: float = 1.0
var _last_hit_knockback: Vector2 = Vector2.ZERO
var _last_combo_knockback_scale: float = 1.0
var _last_air_hit_count: int = 0
var _fighter_died_emitted: bool = false
var _projectile_sequence: int = 0
var _training_recorded_frames: Array[PackedStringArray] = []
var _training_replay_frame: int = 0
var _training_replay_actions: Dictionary = {}
var _training_replay_previous_actions: PackedStringArray = []
var _debug_overlay_enabled: bool = false


## Initializes the fighter's persistent resources after its scene nodes are ready.
func _ready() -> void:
	health = max_health
	_fighter_died_emitted = false
	if move_set == null:
		push_error("Fighter is missing its CombatMoveSet resource.")
		return
	if combat_rules == null:
		push_error("Fighter is missing its CombatRules resource.")
		return
	if character_stats == null:
		push_error("Fighter is missing its CharacterStats resource.")
		return
	fighter_color = character_stats.color
	max_health = character_stats.health if is_equal_approx(max_health, 1000.0) else max_health
	_meter = CombatMeter.new(combat_rules.meter_max_value)
	body_shape.shape = body_shape.shape.duplicate()
	_update_collider()
	attack_shape.shape = attack_shape.shape.duplicate()
	attack_shape.disabled = true
	_meter.meter_changed.connect(_on_meter_value_changed)
	_input_buffer.window_frames = combat_rules.input_buffer_frames
	if GameState.training_mode and combat_rules.training_infinite_meter:
		_meter.set_value(combat_rules.meter_max_value)
	_combo_tracker.rules = combat_rules
	_combo_tracker.combo_updated.connect(_on_combo_tracker_updated)
	_combo_tracker.combo_ended.connect(_on_combo_tracker_ended)
	_debug_overlay_enabled = GameState.training_mode
	play_visual(_state_name(combat_state))
	add_to_group("fighters")


## Assigns player identity, opponent, and shared match audio before adding the fighter.
func configure(
	number: int,
	color: Color,
	opponent: CharacterBody2D,
	computer_controlled: bool = false,
	shared_combat_sound_player: AudioStreamPlayer = null,
	stats: CharacterStats = null,
	selected_move_set: CombatMoveSet = null
) -> void:
	player_number = number
	fighter_color = color
	enemy = opponent
	is_ai = computer_controlled
	combat_sound_player = shared_combat_sound_player
	if stats != null:
		character_stats = stats
		fighter_color = stats.color
		max_health = stats.health
	if selected_move_set != null:
		move_set = selected_move_set


## Restores round-start fighter state while preserving meter between rounds.
func reset_for_round(start_position: Vector2) -> void:
	health = max_health
	_fighter_died_emitted = false
	health_changed.emit(player_number, health, max_health)
	global_position = start_position
	velocity = Vector2.ZERO
	controls_locked = true
	_attack_kind = ""
	_active_attack_sequence = 0
	_projectile_meter_attempts.clear()
	_attack_variant = "neutral"
	_attack_elapsed = 0
	_attack_hit = false
	_attack_confirmed = false
	_move_data.clear()
	_buffered_attack = ""
	_input_buffer.clear()
	_hit_stun_frames = 0
	_airborne_hitstun = false
	_airborne_hitstun_frames = 0
	_air_combo_active = false
	_block_stun_frames = 0
	_hitstop_frames = 0
	_hit_flash_frames = 0
	_move_cooldowns.clear()
	_projectile_cooldown_frames = 0
	_air_special_used = false
	_special_charging = false
	_special_charge_frames = 0
	_special_charge_level = 1
	_previous_special_charge_level = 1
	_charge_flash_frames = 0
	_ai_charge_target_level = 1
	_dash_timer = 0
	_dash_elapsed = 0
	_dodge_timer = 0
	_dodge_elapsed = 0
	_dodge_cooldown = 0
	_ai_decision_timer_frames = 0
	_ai_block_timer_frames = 0
	_ai_should_block = false
	_ai_should_dodge = false
	is_blocking = false
	last_hit_was_blocked = false
	_combo_received_frames = 0
	_combo_received_count = 0
	_air_jumps_used = 0
	_air_dash_used = false
	_air_normals_in_combo = 0
	_pending_chord_action = &""
	_pending_chord_frames = 0
	_knockdown_pending = false
	_knockdown_frames = 0
	_getup_invulnerable_frames = 0
	_dash_cancel_used_in_combo = false
	_juggle_gravity_scale = 1.0
	_last_hit_knockback = Vector2.ZERO
	_last_combo_knockback_scale = 1.0
	_last_air_hit_count = 0
	_combo_tracker.reset()
	attack_shape.disabled = true


## Clears the input history used by the training dummy's record/replay modes.
func clear_training_recording() -> void:
	_training_recorded_frames.clear()
	_training_replay_frame = 0


## Rewinds the stored training input sequence for the next replay.
func start_training_replay() -> void:
	_training_replay_frame = 0
	_training_replay_actions.clear()
	_training_replay_previous_actions.clear()


## Returns how many fixed-frame inputs are available for the training replay.
func get_training_recorded_frame_count() -> int:
	return _training_recorded_frames.size()


## Returns the move's frame data, hit advantage, and current combo scaling for training.
func get_frame_data_summary() -> String:
	if _attack_kind.is_empty():
		var summary := "FRAME DATA"
		for kind in ["light", "medium", "heavy", "special"]:
			var data := _get_move_resource(kind)
			if data != null:
				summary += "  %s %d/%d/%d" % [
					kind.left(1).to_upper(),
					data.startup,
					data.active,
					data.recovery
				]
		if _special_charging:
			summary += "  CHARGE %dF LV%d" % [_special_charge_frames, _special_charge_level]
		elif _attack_kind == "special":
			summary += "  SPECIAL %s" % _attack_variant
		return summary
	var move := _get_move_resource(_attack_kind, _attack_variant)
	if move == null:
		return "FRAME DATA  %s unavailable" % _attack_kind.to_upper()
	var startup := int(_move_data.get("startup_frames", move.startup))
	var active_end := startup + int(_move_data.get("active_frames", move.active))
	var recovery_end := active_end + int(_move_data.get("recovery_frames", move.recovery))
	var phase := "STARTUP" if _attack_elapsed < startup else "ACTIVE" if _attack_elapsed < active_end else "RECOVERY"
	var hit_advantage := move.hitstun - move.recovery
	var block_advantage := move.blockstun - move.recovery
	var scale := _combo_tracker.damage_scale_for_next_hit()
	return "%s %s  %d/%d/%d  HIT %+d  BLOCK %+d  DMG %.0f  SCALE %d%%" % [
		_attack_kind.to_upper(),
		phase,
		startup,
		move.active,
		recovery_end - active_end,
		hit_advantage,
		block_advantage,
		move.damage,
		roundi(scale * 100.0)
	]


## Advances combat using one fixed physics tick and the configured frame data.
func _physics_process(delta: float) -> void:
	_capture_input_actions()
	if _hitstop_frames > 0:
		if Engine.get_physics_frames() > _hitstop_started_physics_frame:
			_hitstop_frames -= 1
		play_visual(_state_name(combat_state))
		return
	if controls_locked:
		cancel_special_charge()
		_input_buffer.clear()
		velocity = Vector2.ZERO
		_update_combat_state()
		move_and_slide()
		play_visual(_state_name(combat_state))
		return

	_combat_frame += 1
	_combo_tracker.advance_frame()
	if not is_ai and not _buffered_attack.is_empty() and _combat_frame >= _buffered_attack_expires_at:
		_clear_attack_buffer()
	if _hit_flash_frames > 0:
		_hit_flash_frames -= 1
	if _hit_stun_frames > 0:
		_hit_stun_frames -= 1
	if _airborne_hitstun_frames > 0:
		_airborne_hitstun_frames -= 1
		if _airborne_hitstun_frames == 0:
			_airborne_hitstun = false
	if _block_stun_frames > 0:
		_block_stun_frames -= 1
	if _getup_invulnerable_frames > 0:
		_getup_invulnerable_frames -= 1
	for move_id in _move_cooldowns.keys():
		var remaining: int = int(_move_cooldowns[move_id])
		if remaining > 1:
			_move_cooldowns[move_id] = remaining - 1
		else:
			_move_cooldowns.erase(move_id)
	if _projectile_cooldown_frames > 0:
		_projectile_cooldown_frames -= 1
	if _charge_flash_frames > 0:
		_charge_flash_frames -= 1
	if _ai_decision_timer_frames > 0:
		_ai_decision_timer_frames -= 1
	if _ai_block_timer_frames > 0:
		_ai_block_timer_frames -= 1
	if _dash_timer > 0:
		_dash_elapsed += 1
		_dash_timer -= 1
	if _dodge_cooldown > 0:
		_dodge_cooldown -= 1
	if _combo_received_frames > 0:
		_combo_received_frames -= 1
		if _combo_received_frames == 0:
			_combo_received_count = 0
	if _knockdown_pending and is_on_floor() and velocity.y >= 0.0:
		_knockdown_pending = false
		_hit_stun_frames = 0
		_knockdown_frames = combat_rules.hard_knockdown_frames
	elif _knockdown_frames > 0:
		_knockdown_frames -= 1
		if _knockdown_frames == 0:
			_getup_invulnerable_frames = combat_rules.getup_invulnerable_frames
	if is_on_floor():
		_air_jumps_used = 0
		_air_dash_used = false
		_air_special_used = false
		if not _air_combo_active:
			_juggle_gravity_scale = 1.0
		if _air_combo_active and velocity.y >= 0.0:
			_finish_airborne_hitstun()

	_update_facing_from_enemy()

	if _dodge_timer > 0:
		_dodge_elapsed += 1
		_dodge_timer -= 1

	_crouching = not is_ai and _action_pressed("down")
	_handle_special_charge()
	_handle_special_charge_release()
	_update_special_charge(delta)
	_handle_ai_special_charge()
	_try_start_dodge_roll()
	if is_ai:
		_update_ai_blocking()
		is_blocking = (
			_ai_should_block
			and is_on_floor()
			and _attack_kind.is_empty()
			and _hit_stun_frames == 0
			and not _airborne_hitstun
			and _dash_timer == 0
			and _dodge_timer == 0
		)
	else:
		is_blocking = (
			not _special_charging
			and is_on_floor()
			and _guard_input_active()
			and _attack_kind.is_empty()
			and not _airborne_hitstun
			and _dash_timer == 0
			and _dodge_timer == 0
			and _block_stun_frames == 0
		)
	_update_combat_state()
	_update_collider()
	_handle_attacks()
	_update_combat_state()
	_handle_movement(delta)
	_update_attack(delta)
	_update_combat_state()
	if _hitstop_frames > 0:
		play_visual(_state_name(combat_state))
		return
	move_and_slide()
	if enemy != null and is_instance_valid(enemy) and get_instance_id() < enemy.get_instance_id():
		_apply_pushbox_separation(delta)
	_transfer_corner_knockback()
	global_position.x = clampf(global_position.x, combat_rules.arena_left_edge, combat_rules.arena_right_edge)
	if is_on_floor() and velocity.y >= 0.0 and _air_combo_active:
		_finish_airborne_hitstun()
	play_visual(_state_name(combat_state))


## Derives and transitions the fighter's single authoritative combat state.
func _update_combat_state() -> void:
	var next_state := FighterState.State.IDLE
	if health <= 0.0:
		next_state = FighterState.State.DEAD
	elif _getup_invulnerable_frames > 0:
		next_state = FighterState.State.GETUP
	elif _knockdown_frames > 0:
		next_state = FighterState.State.KNOCKDOWN
	elif _special_charging:
		next_state = FighterState.State.CHARGING
	elif _airborne_hitstun:
		next_state = FighterState.State.AIRBORNE_HITSTUN
	elif _hit_stun_frames > 0:
		next_state = FighterState.State.HITSTUN
	elif _block_stun_frames > 0:
		next_state = FighterState.State.BLOCKSTUN
	elif _dodge_timer > 0:
		next_state = FighterState.State.DODGE
	elif not _attack_kind.is_empty():
		if not is_on_floor():
			next_state = FighterState.State.AIR_ATTACK
		else:
			var startup := int(_move_data.get("startup_frames", 1))
			var active_end := startup + int(_move_data.get("active_frames", 1))
			if _attack_elapsed < startup:
				next_state = FighterState.State.ATTACK_STARTUP
			elif _attack_elapsed < active_end:
				next_state = FighterState.State.ATTACK_ACTIVE
			else:
				next_state = FighterState.State.ATTACK_RECOVERY
	elif _dash_timer > 0:
		next_state = FighterState.State.DASH
	elif is_blocking:
		next_state = FighterState.State.BLOCK
	elif not is_on_floor():
		next_state = FighterState.State.JUMP
	elif _crouching:
		next_state = FighterState.State.CROUCH
	elif absf(velocity.x) > 30.0:
		next_state = FighterState.State.WALK

	if next_state == combat_state:
		return
	_exit_fighter_state(combat_state)
	combat_state = next_state
	_enter_fighter_state(combat_state)
	state_changed.emit(player_number, combat_state)


## Applies cleanup required when leaving a fighter state.
func _exit_fighter_state(previous_state: int) -> void:
	if previous_state == FighterState.State.ATTACK_ACTIVE:
		attack_shape.disabled = true


## Applies entry invariants for the selected fighter state.
func _enter_fighter_state(next_state: int) -> void:
	if next_state == FighterState.State.DEAD:
		attack_shape.disabled = true
		_clear_attack_buffer()


func _setup_pixel_sprite(pixel_sprite: AnimatedSprite2D) -> void:
	var frames := SpriteFrames.new()
	_add_sprite_animation(frames, "idle", IDLE_SHEET, 14, 9.0, true)
	_add_sprite_animation(frames, "run", RUN_SHEET, 8, 12.0, true)
	_add_sprite_animation(frames, "attack", HIT_SHEET, 5, 12.0, false)
	_add_sprite_animation(frames, "special", KICK_SHEET, 7, 20.0, false)
	_add_sprite_animation(frames, "jump", JUMP_SHEET, 6, 10.0, false)
	_add_sprite_animation(frames, "hurt", HIT_SHEET, 5, 12.0, false)
	pixel_sprite.sprite_frames = frames
	pixel_sprite.position = Vector2(0.0, -47.0)
	pixel_sprite.scale = Vector2(3.4, 3.4)
	pixel_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	pixel_sprite.animation = "idle"
	pixel_sprite.play()


func _add_sprite_animation(
	frames: SpriteFrames,
	animation_name: String,
	sheet: Texture2D,
	frame_count: int,
	frames_per_second: float,
	loop: bool,
	frame_size: Vector2 = SPRITE_FRAME_SIZE
) -> void:
	frames.add_animation(animation_name)
	frames.set_animation_speed(animation_name, frames_per_second)
	frames.set_animation_loop(animation_name, loop)
	for frame_index in range(frame_count):
		var frame := AtlasTexture.new()
		frame.atlas = sheet
		frame.region = Rect2(Vector2(frame_index * frame_size.x, 0.0), frame_size)
		frames.add_frame(animation_name, frame)


func _update_pixel_animation(pixel_sprite: AnimatedSprite2D) -> void:
	pixel_sprite.flip_h = facing < 0.0
	pixel_sprite.rotation = 0.0
	var next_animation := "idle"
	if _hit_stun_frames > 0 or _block_stun_frames > 0:
		next_animation = "hurt"
	elif _dodge_timer > 0:
		next_animation = "run"
		pixel_sprite.rotation = TAU * clampf(float(_dodge_elapsed) / combat_rules.dodge_roll_frames, 0.0, 1.0) * _dodge_direction
	elif _attack_kind in ["special", "ex_special", "super"]:
		next_animation = "special"
	elif _attack_kind != "":
		next_animation = "special" if _attack_kind in ["special", "ex_special", "super"] else "attack"
	elif not is_on_floor():
		next_animation = "jump"
	elif absf(velocity.x) > 30.0:
		next_animation = "run"
	if pixel_sprite.animation != next_animation:
		pixel_sprite.play(next_animation)
	if _hit_flash_frames > 0:
		pixel_sprite.modulate = fighter_color.lerp(Color("#ff5252"), 0.6)
	else:
		pixel_sprite.modulate = fighter_color


## Applies the state tint, placeholder size, and optional legacy sprite presentation.
func play_visual(state_name: String) -> void:
	if placeholder_visual != null:
		var capsule := body_shape.shape as CapsuleShape2D
		if capsule != null:
			placeholder_visual.position = Vector2(-capsule.radius, body_shape.position.y - capsule.height * 0.5)
			placeholder_visual.size = Vector2(capsule.radius * 2.0, capsule.height)
		var visual_state := state_name
		if state_name not in ["HITSTUN", "BLOCKSTUN", "KNOCKDOWN", "GETUP", "DEAD"] and not _attack_kind.is_empty():
			var startup := int(_move_data.get("startup_frames", 1))
			var active_end := startup + int(_move_data.get("active_frames", 1))
			if _attack_elapsed < startup:
				visual_state = "ATTACK_STARTUP"
			elif _attack_elapsed < active_end:
				visual_state = "ATTACK_ACTIVE"
			else:
				visual_state = "ATTACK_RECOVERY"
		var body_tint := fighter_color
		match visual_state:
			"ATTACK_STARTUP":
				body_tint = Color("#ffd34d")
			"ATTACK_ACTIVE":
				body_tint = Color("#ff3b30")
			"ATTACK_RECOVERY":
				body_tint = Color("#9299a3")
			"HITSTUN":
				body_tint = Color.WHITE if _combat_frame % 4 < 2 else fighter_color
			"BLOCKSTUN":
				body_tint = Color("#4de9f4")
			"KNOCKDOWN":
				body_tint = Color("#333b48")
		if _charge_flash_frames > 0:
			body_tint = Color("#ffd34d") if _special_charge_level == 2 else Color("#ff3b30")
		placeholder_visual.color = body_tint
		var invulnerable := (
			visual_state in ["GETUP", "DODGE"]
			or
			_getup_invulnerable_frames > 0
			or is_dodge_invulnerable()
			or is_move_invulnerable()
		)
		placeholder_visual.modulate.a = 0.5 if invulnerable else 1.0
		placeholder_visual.visible = health > 0.0
		placeholder_visual.rotation = (
			TAU * clampf(float(_dodge_elapsed) / combat_rules.dodge_roll_frames, 0.0, 1.0) * _dodge_direction
			if _dodge_timer > 0
			else 0.0
		)
	var legacy_sprite := get_node_or_null("PixelSprite") as AnimatedSprite2D
	if legacy_sprite != null:
		if legacy_sprite.sprite_frames == null:
			_setup_pixel_sprite(legacy_sprite)
		legacy_sprite.visible = health > 0.0
		placeholder_visual.visible = false
		_update_pixel_animation(legacy_sprite)
	queue_redraw()


## Toggles the state and collision debug overlay for this fighter.
func toggle_debug_overlay() -> void:
	_debug_overlay_enabled = not _debug_overlay_enabled
	queue_redraw()


func _draw() -> void:
	if _special_charging:
		var bar_width := 120.0
		var bar_x := -bar_width * 0.5
		var bar_y := -150.0
		var lv3_frames := character_stats.charge_lv3_frames
		var progress := clampf(float(_special_charge_frames) / float(maxi(1, lv3_frames)), 0.0, 1.0)
		draw_rect(Rect2(bar_x, bar_y, bar_width, 12.0), Color(0.08, 0.08, 0.10, 0.8), true)
		var bar_color := Color("#8b919a")
		if _special_charge_level == 2:
			bar_color = Color("#ffd34d")
		elif _special_charge_level == 3:
			bar_color = Color("#ff3b30")
			if _combat_frame % 8 < 4:
				bar_color = Color.WHITE
		draw_rect(Rect2(bar_x + 2.0, bar_y + 2.0, (bar_width - 4.0) * progress, 8.0), bar_color, true)
	if not _debug_overlay_enabled or body_shape.shape == null or attack_shape.shape == null:
		return
	var capsule := body_shape.shape as CapsuleShape2D
	var attack_rectangle := attack_shape.shape as RectangleShape2D
	if capsule == null or attack_rectangle == null:
		return
	var hurtbox := Rect2(
		body_shape.position - Vector2(capsule.radius, capsule.height * 0.5),
		Vector2(capsule.radius * 2.0, capsule.height)
	)
	draw_rect(hurtbox, Color(0.1, 1.0, 0.25, 0.28), true)
	draw_rect(hurtbox, Color(0.1, 1.0, 0.25, 0.9), false, 2.0)
	if not attack_shape.disabled:
		var hitbox_position := attack_area.position + attack_shape.position - attack_rectangle.size * 0.5
		var hitbox := Rect2(hitbox_position, attack_rectangle.size)
		draw_rect(hitbox, Color(1.0, 0.08, 0.08, 0.28), true)
		draw_rect(hitbox, Color(1.0, 0.08, 0.08, 0.9), false, 2.0)
	var state_label := "P%d  %s  F:%d" % [player_number, _state_name(combat_state), _combat_frame]
	draw_string(
		ThemeDB.fallback_font,
		Vector2(-110.0, -108.0),
		state_label,
		HORIZONTAL_ALIGNMENT_CENTER,
		220.0,
		16,
		Color.WHITE
	)
func _state_name(state: int) -> String:
	if state < 0 or state >= FIGHTER_STATE_NAMES.size():
		return "UNKNOWN"
	return FIGHTER_STATE_NAMES[state]


func _handle_movement(delta: float) -> void:
	if not is_on_floor():
		velocity.y += combat_rules.gravity * _juggle_gravity_scale * delta
	else:
		velocity.y = maxf(0.0, velocity.y)

	if combat_state in [
		FighterState.State.DEAD,
		FighterState.State.HITSTUN,
		FighterState.State.AIRBORNE_HITSTUN,
		FighterState.State.BLOCKSTUN,
		FighterState.State.KNOCKDOWN,
		FighterState.State.GETUP
	]:
		if combat_state in [FighterState.State.HITSTUN, FighterState.State.AIRBORNE_HITSTUN]:
			velocity.x *= combat_rules.hitstun_horizontal_friction
		else:
			velocity.x = move_toward(velocity.x, 0.0, combat_rules.ground_friction * delta)
		return

	var direction := _get_move_direction()
	if is_ai:
		direction = _get_ai_direction()

	if _dodge_timer > 0:
		var roll_progress := clampf(float(_dodge_elapsed) / combat_rules.dodge_roll_frames, 0.0, 1.0)
		velocity.x = _dodge_direction * combat_rules.dodge_speed * sin(PI * roll_progress)
		return

	if _dash_timer > 0:
		velocity.x = _dash_direction * _get_dash_speed()
		return

	if not is_ai:
		_check_dash_tap()
		if _dash_timer > 0:
			velocity.x = _dash_direction * _get_dash_speed()
			return
		var jump_pressed := _consume_buffered_action(&"up")
		var opposing_vertical_inputs := _action_pressed("up") and _action_pressed("down")
		if jump_pressed and not opposing_vertical_inputs:
			if is_on_floor() and (_attack_kind.is_empty() or _can_cancel_current_attack("jump")):
				if not _attack_kind.is_empty():
					_cancel_current_attack()
				velocity.y = character_stats.jump_velocity
				_air_jumps_used = 0
			elif not is_on_floor() and _air_jumps_used < character_stats.max_air_jumps and (_attack_kind.is_empty() or _can_cancel_current_attack("jump")):
				if not _attack_kind.is_empty():
					_cancel_current_attack()
				velocity.y = character_stats.jump_velocity * character_stats.air_jump_velocity_multiplier
				_air_jumps_used += 1

	if is_blocking and (
		is_ai
		or _action_pressed("block")
		or (
			GameState.training_mode
			and player_number == 2
			and training_dummy_mode == TrainingDummyMode.BLOCK
		)
	):
		direction = 0.0

	if not _attack_kind.is_empty():
		var move_startup := int(_move_data.get("startup_frames", 1))
		var move_active_end := move_startup + int(_move_data.get("active_frames", 1))
		var lunge_speed := float(_move_data.get("lunge_speed", 0.0))
		if lunge_speed > 0.0 and _attack_elapsed < move_active_end:
			velocity.x = facing * lunge_speed
			return

	if combat_state in [
		FighterState.State.ATTACK_STARTUP,
		FighterState.State.ATTACK_ACTIVE,
		FighterState.State.ATTACK_RECOVERY,
		FighterState.State.AIR_ATTACK
	]:
		velocity.x = move_toward(velocity.x, 0.0, combat_rules.ground_friction * delta)
		return

	var move_speed := character_stats.walk_speed
	var stationary_guard := (
		is_ai
		or _action_pressed("block")
		or (
			GameState.training_mode
			and player_number == 2
			and training_dummy_mode == TrainingDummyMode.BLOCK
		)
	)
	var speed := move_speed * (
		combat_rules.block_move_speed_multiplier
		if is_blocking and stationary_guard
		else 1.0
	)
	if _special_charging:
		speed *= character_stats.charge_walk_speed_scale
	if _crouching:
		speed *= combat_rules.crouch_speed_multiplier
	var target_velocity_x := direction * speed
	var acceleration := combat_rules.ground_acceleration if is_on_floor() else combat_rules.air_acceleration
	if absf(direction) < 0.01:
		acceleration = combat_rules.ground_friction if is_on_floor() else combat_rules.air_acceleration * 0.65
	velocity.x = move_toward(velocity.x, target_velocity_x, acceleration * delta)


func _get_move_direction() -> float:
	return float(_action_pressed("right")) - float(_action_pressed("left"))


func _get_ai_direction() -> float:
	if enemy == null or not is_instance_valid(enemy) or not _attack_kind.is_empty():
		return 0.0
	var distance := absf(enemy.global_position.x - global_position.x)
	if ai_behavior_style == "zoner":
		var desired_range := character_stats.preferred_range
		if distance < desired_range * 0.62:
			if _ai_decision_timer_frames == 0:
				_ai_decision_timer_frames = ai_reaction_frames
				if is_on_floor() and _dash_timer == 0 and randf() < ai_dodge_chance:
					_begin_dash(-facing)
			return -facing
		if distance > desired_range * 1.12:
			return facing
		if _ai_decision_timer_frames == 0:
			_ai_decision_timer_frames = ai_reaction_frames
			if _can_start_move("special") and randf() < ai_special_usage:
				_input_buffer.push_action(&"special", _combat_frame)
			elif _enemy_is_whiffing() and randf() < ai_whiff_punish_chance:
				_input_buffer.push_action(&"medium", _combat_frame)
		return 0.0

	var combat_range := lerpf(
		combat_rules.ai_combat_range_max,
		combat_rules.ai_combat_range_min,
		ai_aggression
	)
	combat_range = minf(combat_range, character_stats.preferred_range)
	if distance > combat_range:
		return facing

	if _ai_decision_timer_frames == 0:
		_ai_decision_timer_frames = ai_reaction_frames
		if not bool(enemy.call("is_on_floor")) and randf() < ai_anti_air_chance:
			_input_buffer.push_action(&"heavy", _combat_frame)
		elif _enemy_is_whiffing() and randf() < ai_whiff_punish_chance:
			_input_buffer.push_action(&"medium", _combat_frame)
		elif _can_start_move("special") and randf() < ai_special_usage:
			_input_buffer.push_action(&"special", _combat_frame)
		else:
			var choice: StringName = &"attack"
			if randf() < ai_combo_usage:
				choice = &"heavy" if randf() < 0.35 else &"medium"
			_input_buffer.push_action(choice, _combat_frame)
	return 0.0


func _enemy_is_whiffing() -> bool:
	if enemy == null or not is_instance_valid(enemy):
		return false
	var enemy_attack_kind := str(enemy.get("_attack_kind"))
	if enemy_attack_kind not in ["medium", "heavy", "special", "ex_special", "super"]:
		return false
	if bool(enemy.get("_attack_hit")):
		return false
	var enemy_move_data: Dictionary = enemy.get("_move_data")
	var recover_at := (
		int(enemy_move_data.get("startup_frames", 0))
		+ int(enemy_move_data.get("active_frames", 0))
	)
	return int(enemy.get("_attack_elapsed")) >= recover_at


## Pushes newly pressed player actions into the six-frame combat buffer.
func _capture_input_actions() -> void:
	if is_ai or (controls_locked and _hitstop_frames == 0):
		return
	var actions: Array[StringName] = [
		&"left",
		&"right",
		&"up",
		&"down",
		&"attack",
		&"medium",
		&"heavy",
		&"special",
		&"block"
	]
	if GameState.training_mode and player_number == 2:
		if training_dummy_mode == TrainingDummyMode.JUMP:
			if is_on_floor() and _combat_frame % 60 == 0:
				_input_buffer.push_action(&"up", _combat_frame)
		elif training_dummy_mode == TrainingDummyMode.REPLAY:
			_capture_training_replay(actions)
		return
	for action in actions:
		if _action_just_pressed(String(action)):
			_input_buffer.push_action(action, _combat_frame)
	if (
		GameState.training_mode
		and player_number == 1
		and enemy != null
		and int(enemy.get("training_dummy_mode")) == TrainingDummyMode.RECORD
	):
		var pressed_actions := PackedStringArray()
		for action in actions:
			if _action_pressed(String(action)):
				pressed_actions.append(String(action))
		_training_recorded_frames.append(pressed_actions)
		if _training_recorded_frames.size() > combat_rules.training_record_max_frames:
			_training_recorded_frames.pop_front()


func _capture_training_replay(actions: Array[StringName]) -> void:
	var recorded_frames: Array[PackedStringArray] = enemy.get("_training_recorded_frames") if enemy != null else []
	var recorded_actions := PackedStringArray()
	if _training_replay_frame < recorded_frames.size():
		recorded_actions = recorded_frames[_training_replay_frame]
	_training_replay_frame += 1
	for action in actions:
		var action_name := String(action)
		var is_pressed := recorded_actions.has(action_name)
		_training_replay_actions[action] = is_pressed
		if is_pressed and not _training_replay_previous_actions.has(action_name):
			_input_buffer.push_action(action, _combat_frame)
	_training_replay_previous_actions = recorded_actions


func _consume_buffered_action(action: StringName) -> bool:
	return _input_buffer.consume_action(action, _combat_frame)


func _update_ai_blocking() -> void:
	if _ai_block_timer_frames > 0:
		return
	_ai_block_timer_frames = ai_reaction_frames
	_ai_should_block = false
	_ai_should_dodge = false
	if not is_on_floor():
		return
	if enemy == null or not is_instance_valid(enemy) or enemy.get("_attack_kind") == "":
		return
	_ai_should_block = randf() < ai_block_chance
	_ai_should_dodge = randf() < ai_dodge_chance
	if _ai_should_dodge:
		_ai_should_block = false
		var retreat_action: StringName = &"left" if facing > 0.0 else &"right"
		_input_buffer.push_action(&"block", _combat_frame)
		_input_buffer.push_action(retreat_action, _combat_frame)


func _guard_input_active() -> bool:
	if not is_on_floor():
		return false
	if _airborne_hitstun:
		return false
	if GameState.training_mode and player_number == 2 and training_dummy_mode == TrainingDummyMode.BLOCK:
		return true
	if is_ai:
		return is_blocking
	if _action_pressed("block"):
		return true
	return _get_move_direction() * facing < -0.5


func _check_dash_tap() -> void:
	var now := _combat_frame
	var left_tapped := _consume_buffered_action(&"left")
	var right_tapped := _consume_buffered_action(&"right")
	if left_tapped and right_tapped:
		_last_left_tap = now
		_last_right_tap = now
		return
	if _action_pressed("left") and _action_pressed("right"):
		if left_tapped:
			_last_left_tap = now
		if right_tapped:
			_last_right_tap = now
		return
	if left_tapped:
		if now - _last_left_tap <= combat_rules.dash_double_tap_frames:
			_begin_dash(-1.0)
		_last_left_tap = now
	if right_tapped:
		if now - _last_right_tap <= combat_rules.dash_double_tap_frames:
			_begin_dash(1.0)
		_last_right_tap = now


func _begin_dash(direction: float) -> void:
	var can_cancel := _attack_kind.is_empty() or _can_cancel_current_attack("dash")
	if _dash_timer == 0 and _dodge_timer == 0 and can_cancel and _hit_stun_frames == 0 and not _airborne_hitstun and _block_stun_frames == 0:
		if not is_on_floor() and (
			not character_stats.air_dash_enabled
			or _air_dash_used
		):
			return
		if not _attack_kind.is_empty() and (direction * facing <= 0.0 or _dash_cancel_used_in_combo):
			return
		if (
			not _attack_kind.is_empty()
			and not (GameState.training_mode and combat_rules.training_infinite_meter)
			and not _meter.spend(combat_rules.dash_cancel_meter_cost)
		):
			return
		if not _attack_kind.is_empty():
			_cancel_current_attack()
			_dash_cancel_used_in_combo = true
		if not is_on_floor():
			_air_dash_used = true
		_dash_direction = direction
		_dash_is_back = direction * facing < 0.0
		_dash_elapsed = 0
		_dash_timer = (
			character_stats.air_dash_frames
			if not is_on_floor()
			else character_stats.back_dash_frames if _dash_is_back
			else character_stats.forward_dash_frames
		)


func _try_start_dodge_roll() -> void:
	if (is_ai and not _ai_should_dodge) or _dodge_cooldown > 0 or _dash_timer > 0 or _dodge_timer > 0:
		return
	if not is_on_floor() or _attack_kind != "" or _hit_stun_frames > 0 or _airborne_hitstun or _block_stun_frames > 0 or _knockdown_frames > 0:
		return
	if not _action_pressed("block"):
		if not is_ai:
			return
	var direction := -facing if is_ai else _get_move_direction()
	if absf(direction) < 0.1:
		return
	if not is_ai:
		var block_pressed_nearby := _input_buffer.has_action_in_last(
			&"block",
			_combat_frame,
			combat_rules.dodge_pair_frames
		)
		var direction_pressed_nearby := (
			_input_buffer.has_action_in_last(&"left", _combat_frame, combat_rules.dodge_pair_frames)
			or _input_buffer.has_action_in_last(&"right", _combat_frame, combat_rules.dodge_pair_frames)
		)
		if not block_pressed_nearby or not direction_pressed_nearby:
			return
	_dodge_direction = signf(direction)
	_dodge_timer = combat_rules.dodge_roll_frames
	_dodge_elapsed = 0
	_dodge_cooldown = combat_rules.dodge_cooldown_frames
	is_blocking = false
	_ai_should_dodge = false
	_play_combat_sound(DODGE_SOUND, -12.0, true)


func _handle_attacks() -> void:
	if combat_state in [
		FighterState.State.DEAD,
		FighterState.State.HITSTUN,
		FighterState.State.AIRBORNE_HITSTUN,
		FighterState.State.BLOCKSTUN,
		FighterState.State.KNOCKDOWN,
		FighterState.State.GETUP,
		FighterState.State.DODGE,
		FighterState.State.DASH
	]:
		return
	if _try_start_special_chord_from_reverse_order():
		return
	if _buffered_attack.is_empty():
		var buffered_action := _input_buffer.consume_first(
			[&"heavy", &"medium", &"attack"],
			_combat_frame
		)
		if not buffered_action.is_empty():
			_queue_attack("light" if buffered_action == &"attack" else String(buffered_action))
	if _buffered_attack.is_empty():
		return
	is_blocking = false
	if _dash_timer > 0.0 or _dodge_timer > 0.0 or _hit_stun_frames > 0 or _airborne_hitstun or _block_stun_frames > 0:
		return
	var buffered_kind := _buffered_attack
	if _attack_kind.is_empty():
		if _start_attack(buffered_kind):
			_clear_attack_buffer()
	elif _can_cancel_to(buffered_kind) and _can_start_move(buffered_kind, buffered_kind == "super"):
		_cancel_current_attack()
		if _start_attack(buffered_kind):
			_clear_attack_buffer()


func _cancel_current_attack() -> void:
	if _active_attack_sequence != 0:
		_mark_projectile_attack_finished(_active_attack_sequence)
	_attack_kind = ""
	_active_attack_sequence = 0
	_move_data = {}
	_attack_variant = "neutral"
	_attack_elapsed = 0
	_attack_hit = false
	_attack_hit_count = 0
	_attack_confirmed = false
	_projectile_spawned = false
	attack_shape.disabled = true
	_update_facing_from_enemy()


func _try_start_special_chord_from_reverse_order() -> bool:
	if is_ai or _attack_kind != "" or is_blocking:
		return false
	var heavy_pressed := _input_buffer.has_action_in_last(&"heavy", _combat_frame, 2)
	var medium_pressed := _input_buffer.has_action_in_last(&"medium", _combat_frame, 2)
	var special_pressed := _action_pressed("special") or _input_buffer.has_action(&"special", _combat_frame)

	if special_pressed and (heavy_pressed or medium_pressed):
		var kind := "ex_special"
		if heavy_pressed and medium_pressed:
			kind = "super"
		elif medium_pressed:
			kind = "special"
		_input_buffer.consume_action(&"heavy", _combat_frame)
		_input_buffer.consume_action(&"medium", _combat_frame)
		_pending_chord_action = &""
		_pending_chord_frames = 0
		if kind == "special":
			return false
		is_blocking = false
		var special_variant := _get_attack_variant()
		var move := _get_move_resource(kind, "neutral")
		if move == null:
			move = _get_move_resource("special", "neutral")
		if move == null:
			return true
		if move.meter_cost > 0.0 and not (GameState.training_mode and combat_rules.training_infinite_meter):
			if not _meter.can_spend(move.meter_cost):
				insufficient_meter.emit(player_number)
				_play_combat_sound(SPECIAL_MELEE_SOUND, -18.0, false)
				return true
		if _attack_kind.is_empty():
			_start_attack(kind, 0.0, special_variant)
		else:
			_queue_attack(kind)
		return true

	if _pending_chord_frames > 0:
		_pending_chord_frames -= 1
		return true
	if _pending_chord_action != &"":
		if heavy_pressed or medium_pressed:
			return false
		_pending_chord_action = &""

	if heavy_pressed or medium_pressed:
		_pending_chord_action = &"heavy" if heavy_pressed else &"medium"
		_pending_chord_frames = 2
		return true
	return false


func _queue_attack(kind: String) -> void:
	_buffered_attack = kind
	_buffered_attack_expires_at = _combat_frame + _input_buffer.window_frames


func _clear_attack_buffer() -> void:
	_buffered_attack = ""
	_buffered_attack_expires_at = 0


func _can_cancel_current_attack(cancel_type: String) -> bool:
	if _attack_kind.is_empty() or not _attack_confirmed:
		return false
	if cancel_type == "jump" and _attack_kind not in ["medium", "heavy"]:
		var current_move := _get_move_resource(_attack_kind, _attack_variant)
		if current_move == null or not current_move.is_launcher:
			return false
	if cancel_type == "dash" and _dash_cancel_used_in_combo:
		return false
	var cancel_start := int(_move_data.get("cancel_start_frame", 0))
	var cancel_end := int(_move_data.get("cancel_end_frame", 0))
	return _attack_elapsed >= cancel_start and _attack_elapsed <= cancel_end and cancel_type in ["jump", "dash"]


func _can_cancel_to(next_kind: String) -> bool:
	if _attack_kind.is_empty():
		return true
	var cancel_start := int(_move_data.get("cancel_start_frame", 0))
	var cancel_end := int(_move_data.get("cancel_end_frame", 0))
	if _attack_elapsed < cancel_start or _attack_elapsed > cancel_end:
		return false
	if next_kind not in _move_data.get("chain_into", []):
		return false
	return _attack_hit


func _cooldown_key(kind: String, variant: String) -> String:
	if kind != "special":
		return kind
	if variant.begins_with("charged"):
		return "special_neutral"
	return "special_%s" % variant


func _can_start_move(kind: String, ignore_cooldown: bool = false, variant_override: String = "") -> bool:
	var attack_variant := _get_attack_variant() if variant_override.is_empty() else variant_override
	var move := _get_move_resource(kind, attack_variant)
	if move == null:
		return false
	if kind == "special" and not is_on_floor() and _air_special_used:
		return false
	if kind in ["special", "ex_special"] and _combo_tracker.special_hit_used:
		return false
	if not (GameState.training_mode and combat_rules.training_infinite_meter) and not _meter.can_spend(move.meter_cost):
		return false
	if (
		not is_on_floor()
		and _air_normals_in_combo >= combat_rules.max_air_normals
		and not move.causes_knockdown
		and not move.is_launcher
	):
		return false
	var cooldown_key := _cooldown_key(kind, attack_variant)
	return ignore_cooldown or not _move_cooldowns.has(cooldown_key)


func _handle_special_charge() -> void:
	if not _consume_buffered_action(&"special"):
		return
	if _dash_timer > 0 or _dodge_timer > 0 or _hit_stun_frames > 0 or _airborne_hitstun or _block_stun_frames > 0:
		return
	var kind := "special"
	var chord_frames: int = combat_rules.special_input_chord_frames
	var heavy_pressed := _input_buffer.has_action_in_last(&"heavy", _combat_frame, chord_frames)
	var medium_pressed := _input_buffer.has_action_in_last(&"medium", _combat_frame, chord_frames)
	if medium_pressed and heavy_pressed:
		kind = "super"
		_consume_buffered_action(&"medium")
		_consume_buffered_action(&"heavy")
	elif heavy_pressed:
		kind = "ex_special"
		_consume_buffered_action(&"heavy")
	elif is_ai and _can_start_move("super") and randf() < ai_special_usage * 0.5:
		kind = "super"
	elif is_ai and _can_start_move("ex_special") and randf() < ai_special_usage:
		kind = "ex_special"
	if medium_pressed and not heavy_pressed:
		_consume_buffered_action(&"medium")
	_pending_chord_action = &""
	_pending_chord_frames = 0
	var move := _get_move_resource(kind, "neutral")
	if move == null:
		move = _get_move_resource("special", "neutral")
	if move == null:
		return
	if move.meter_cost > 0.0 and not (GameState.training_mode and combat_rules.training_infinite_meter):
		if not _meter.can_spend(move.meter_cost):
			insufficient_meter.emit(player_number)
			_play_combat_sound(SPECIAL_MELEE_SOUND, -18.0, false)
			return
	is_blocking = false
	var special_variant := _get_attack_variant()
	if kind == "special" and special_variant == "neutral" and is_on_floor():
		if (
			combat_state in [FighterState.State.IDLE, FighterState.State.WALK, FighterState.State.CROUCH]
			and _attack_kind.is_empty()
			and not _combo_tracker.special_hit_used
		):
			_special_charging = true
			_special_charge_frames = 0
			_special_charge_level = 1
			_previous_special_charge_level = 1
			return
	if _attack_kind.is_empty():
		_start_attack(kind, 0.0, special_variant)
	else:
		_queue_attack(kind)


## Updates the active neutral-Special charge and applies Lv2/Lv3 threshold effects.
func _update_special_charge(_delta: float) -> void:
	if not _special_charging:
		return
	if (
		not is_on_floor()
		or _action_pressed("block")
		or _hit_stun_frames > 0
		or _block_stun_frames > 0
		or _airborne_hitstun
		or health <= 0.0
	):
		cancel_special_charge()
		return
	_special_charge_frames += 1
	var charge_level := 1
	if _special_charge_frames >= character_stats.charge_lv3_frames:
		charge_level = 3
	elif _special_charge_frames >= character_stats.charge_lv2_frames:
		charge_level = 2
	if charge_level != _previous_special_charge_level:
		_previous_special_charge_level = charge_level
		_special_charge_level = charge_level
		_charge_flash_frames = 6
		_play_combat_sound(SPECIAL_MELEE_SOUND, -12.0, true)
	else:
		_special_charge_level = charge_level


## Releases a held neutral Special and starts Lv1, Lv2, or Lv3.
func _handle_special_charge_release() -> void:
	if not _special_charging:
		return
	if is_ai:
		var approaching := enemy != null and is_instance_valid(enemy) and absf(enemy.global_position.x - global_position.x) < 220.0
		if approaching or _special_charge_frames >= _ai_charge_target_level:
			_fire_charged_special()
		return
	if not _action_special_held() or _action_just_released("special"):
		_fire_charged_special()


## Cancels charging without firing a move.
func cancel_special_charge() -> void:
	_special_charging = false
	_special_charge_frames = 0
	_special_charge_level = 1
	_previous_special_charge_level = 1
	_charge_flash_frames = 0
	queue_redraw()


## Decides whether the AI should hold and release a neutral charge.
func _handle_ai_special_charge() -> void:
	if not is_ai or ai_charge_usage <= 0.0 or ai_max_charge_level <= 1:
		return
	if _special_charging:
		return
	if enemy == null or not is_instance_valid(enemy):
		return
	if not is_on_floor() or _attack_kind != "" or controls_locked or _hit_stun_frames > 0 or _block_stun_frames > 0:
		return
	if combat_state not in [FighterState.State.IDLE, FighterState.State.WALK, FighterState.State.CROUCH]:
		return
	var distance := absf(enemy.global_position.x - global_position.x)
	var close_and_aggressive := distance < 220.0 and ai_aggression > 0.65
	if close_and_aggressive:
		return
	if randf() >= ai_charge_usage:
		return
	if not _can_start_move("special"):
		return
	var target_level := ai_max_charge_level
	var target_frames := character_stats.charge_lv2_frames
	if target_level >= 3:
		target_frames = character_stats.charge_lv3_frames
	elif target_level == 2:
		target_frames = character_stats.charge_lv2_frames
	else:
		target_frames = 1
	var safe_to_charge := (
		ai_behavior_style == "zoner"
		and distance >= character_stats.preferred_range * 0.8
	) or (
		ai_behavior_style == "rushdown"
		and distance >= character_stats.preferred_range * 0.55
	)
	if not safe_to_charge:
		return
	_special_charging = true
	_special_charge_frames = 0
	_special_charge_level = 1
	_previous_special_charge_level = 1
	_ai_charge_target_level = target_frames


## Starts the selected charged neutral-Special MoveData.
func _fire_charged_special() -> void:
	if not _special_charging:
		return
	var normal_move := _get_move_resource("special", "neutral")
	if normal_move == null:
		cancel_special_charge()
		return
	var selected_kind := "neutral"
	var selected_move := normal_move
	var variant := "charged_lv1"
	if _special_charge_frames >= character_stats.charge_lv3_frames and normal_move.charged_lv3 != null:
		selected_move = normal_move.charged_lv3
		variant = "charged_lv3"
	elif _special_charge_frames >= character_stats.charge_lv2_frames and normal_move.charged_lv2 != null:
		selected_move = normal_move.charged_lv2
		variant = "charged_lv2"
	_special_charging = false
	_special_charge_frames = 0
	selected_kind = "special"
	if not _start_attack(selected_kind, 0.0, variant):
		cancel_special_charge()


func _start_attack(kind: String, _charge_ratio: float = 0.0, variant_override: String = "") -> bool:
	if kind == "attack":
		kind = "light"
	var attack_variant := _get_attack_variant() if variant_override.is_empty() else variant_override
	if not _attack_kind.is_empty() or not _can_start_move(kind, false, attack_variant):
		return false
	var move_resource := _get_move_resource(kind, attack_variant)
	if move_resource == null:
		return false
	if not is_on_floor() and not move_resource.air_ok:
		return false
	var move := move_resource.to_combat_dictionary()
	if not is_on_floor() and kind in ["light", "medium", "heavy"]:
		move["startup_frames"] = maxi(
			1,
			int(move["startup_frames"]) - combat_rules.air_startup_reduction_frames
		)
	var meter_cost := move_resource.meter_cost
	if (
		meter_cost > 0.0
		and not (GameState.training_mode and combat_rules.training_infinite_meter)
		and not _meter.spend(meter_cost)
	):
		return false
	_attack_sequence += 1
	_active_attack_sequence = _attack_sequence
	if kind in ["special", "ex_special"]:
		_combo_tracker.mark_special_used()
	if kind == "special" and not is_on_floor():
		_air_special_used = true

	_attack_kind = kind
	_move_data = move
	_attack_variant = attack_variant
	_attack_elapsed = 0
	_attack_hit = false
	_attack_hit_count = 0
	_last_multi_hit_frame = -1000
	_projectile_spawned = false
	_attack_confirmed = false
	if kind in ["special", "ex_special", "super"] and move_resource.cooldown_frames > 0:
		var cooldown_key := _cooldown_key(kind, attack_variant)
		_move_cooldowns[cooldown_key] = move_resource.cooldown_frames
	if kind == "super" and combat_rules.super_cinematic_freeze_frames > 0:
		apply_hitstop(combat_rules.super_cinematic_freeze_frames)
		if enemy != null and is_instance_valid(enemy) and enemy.has_method("apply_hitstop"):
			enemy.call("apply_hitstop", combat_rules.super_cinematic_freeze_frames)
	_play_combat_sound(ATTACK_MELEE_SOUND if kind in ["light", "medium", "heavy"] else SPECIAL_MELEE_SOUND, -14.0)
	_configure_attack_shape(kind)
	attack_shape.disabled = true
	return true


func _get_attack_variant() -> String:
	if is_ai:
		if not is_on_floor():
			return "air"
		if enemy != null and is_instance_valid(enemy):
			var ai_distance := absf(enemy.global_position.x - global_position.x)
			if ai_distance > character_stats.preferred_range * 0.9:
				return "forward"
			if ai_distance < character_stats.preferred_range * 0.45:
				return "back"
		return "neutral"
	var horizontal := _get_move_direction() * facing
	var vertical := float(_action_pressed("down")) - float(_action_pressed("up"))
	var up_is_unopposed := _action_pressed("up") and not _action_pressed("down")
	var is_airborne := not is_on_floor() or (
		up_is_unopposed and _input_buffer.has_action(&"up", _combat_frame)
	)
	if is_airborne:
		if vertical < -0.45:
			if horizontal > 0.45:
				return "air_up_forward"
			if horizontal < -0.45:
				return "air_up_back"
			return "air_up"
		if vertical > 0.45:
			if horizontal > 0.45:
				return "air_down_forward"
			if horizontal < -0.45:
				return "air_down_back"
			return "air_down"
		if horizontal > 0.45:
			return "air_forward"
		if horizontal < -0.45:
			return "air_back"
		return "air"
	if vertical < -0.45:
		if horizontal > 0.45:
			return "up_forward"
		if horizontal < -0.45:
			return "up_back"
		return "up"
	if vertical > 0.45:
		if horizontal > 0.45:
			return "down_forward"
		if horizontal < -0.45:
			return "down_back"
		return "crouch"
	if horizontal > 0.45:
		return "forward"
	if horizontal < -0.45:
		return "back"
	return "neutral"


func _configure_attack_shape(kind: String) -> void:
	var rectangle := attack_shape.shape as RectangleShape2D
	var move_resource := _get_move_resource(kind, _attack_variant)
	if move_resource == null:
		push_error("No frame-data resource configured for move: %s" % kind)
		return
	var move_rect := move_resource.hitbox_rect
	rectangle.size = move_rect.size
	attack_area.position = Vector2(
		facing * (move_rect.position.x + move_rect.size.x * 0.5),
		move_rect.position.y + move_rect.size.y * 0.5
	)
	var is_special := kind in ["special", "ex_special", "super"]
	var reach := rectangle.size.x
	var height := rectangle.size.y
	var offset := absf(attack_area.position.x)

	match _attack_variant:
		"up", "air_up":
			rectangle.size = Vector2(48.0, height + 32.0)
			attack_area.position = Vector2(facing * 12.0, -88.0)
		"up_forward", "air_up_forward":
			rectangle.size = Vector2(reach * 0.8, height + 24.0)
			attack_area.position = Vector2(facing * offset * 0.72, -78.0)
		"up_back", "air_up_back":
			rectangle.size = Vector2(reach * 0.8, height + 24.0)
			attack_area.position = Vector2(-facing * offset * 0.72, -78.0)
		"down", "crouch", "air_down":
			rectangle.size = Vector2(reach, height * 0.72)
			attack_area.position = Vector2(facing * offset, -24.0)
		"down_forward", "air_down_forward":
			rectangle.size = Vector2(reach * 0.82, height * 0.8)
			attack_area.position = Vector2(facing * offset * 0.82, -34.0)
		"down_back", "air_down_back":
			rectangle.size = Vector2(reach * 0.82, height * 0.8)
			attack_area.position = Vector2(-facing * offset * 0.65, -34.0)
		"air":
			rectangle.size = Vector2(reach * 0.9, height)
			attack_area.position = Vector2(facing * offset, -64.0)
		"air_forward":
			attack_area.position = Vector2(facing * offset * 1.15, -58.0)
		"air_back":
			attack_area.position = Vector2(-facing * offset * 0.7, -58.0)
		"forward":
			rectangle.size = Vector2(reach * 1.2, height * 0.9)
			attack_area.position = Vector2(facing * offset * 1.2, -50.0)
		"back":
			rectangle.size = Vector2(reach * 0.9, height)
			attack_area.position = Vector2(-facing * offset * 0.65, -50.0)


func _update_attack(_delta: float) -> void:
	if _attack_kind.is_empty():
		return
	_attack_elapsed += 1
	var move_resource := _get_move_resource(_attack_kind, _attack_variant)
	if move_resource == null:
		push_error("Active fighter move has no resource: %s" % _attack_kind)
		_cancel_current_attack()
		return
	var startup := int(_move_data.get("startup_frames", 1))
	var active_end := startup + int(_move_data.get("active_frames", 1))
	var attack_duration := active_end + int(_move_data.get("recovery_frames", 1))
	if not _attack_hit and move_resource.is_special and move_resource.extra_recovery_frames > 0:
		attack_duration += move_resource.extra_recovery_frames
	var is_active := _attack_elapsed >= startup and _attack_elapsed < active_end
	attack_shape.disabled = not is_active or move_resource.is_projectile
	if is_active and move_resource.is_projectile and not _projectile_spawned:
		_spawn_projectiles(move_resource)
		_projectile_spawned = true

	var hit_limit := maxi(1, move_resource.multi_hit_count)
	var can_apply_multi_hit := (
		_attack_hit_count == 0
		or _attack_elapsed - _last_multi_hit_frame >= maxi(1, move_resource.multi_hit_interval)
	)
	if is_active and not move_resource.is_projectile and _attack_hit_count < hit_limit and can_apply_multi_hit:
		for body in attack_area.get_overlapping_bodies():
			if body == self or not body.is_in_group("fighters"):
				continue
			var resolved_move := move_resource
			if move_resource.multi_hit_count > 1:
				resolved_move = move_resource.duplicate(true) as CombatMoveData
				resolved_move.id = StringName("%s_hit_%d" % [move_resource.id, _attack_hit_count + 1])
			var result: Dictionary = HIT_RESOLVER.resolve(self, body, resolved_move)
			var outcome := int(result.get("outcome", HitResolver.Outcome.WHIFF))
			if outcome == HitResolver.Outcome.WHIFF:
				continue
			_attack_hit = true
			_attack_hit_count += 1
			_last_multi_hit_frame = _attack_elapsed
			_attack_confirmed = outcome == HitResolver.Outcome.HIT
			_play_move_contact_sound(outcome)
			break

	if is_ai and _attack_hit and _attack_elapsed == int(_move_data.get("cancel_start_frame", -1)) and randf() < ai_combo_usage:
		var chain_options: Array = _move_data.get("chain_into", [])
		var available_options: Array[String] = []
		for option in chain_options:
			var option_kind := str(option)
			if _can_start_move(option_kind, option_kind == "super"):
				available_options.append(option_kind)
		if not available_options.is_empty():
			var option_kind := available_options[randi_range(0, available_options.size() - 1)]
			var action_name: StringName = &"special" if option_kind in ["special", "ex_special", "super"] else StringName(option_kind)
			_input_buffer.push_action(action_name, _combat_frame)

	if (
		not _buffered_attack.is_empty()
		and _can_cancel_to(_buffered_attack)
		and _can_start_move(_buffered_attack, _buffered_attack == "super")
	):
		var next_kind := _buffered_attack
		_cancel_current_attack()
		if _start_attack(next_kind):
			_clear_attack_buffer()
			return

	if _attack_elapsed >= attack_duration:
		var projectile_attempt := move_resource.is_projectile and _mark_projectile_attack_finished(_active_attack_sequence)
		if not _attack_hit and not projectile_attempt:
			_gain_meter(combat_rules.meter_gain_on_whiff)
		_cancel_current_attack()


func _spawn_projectiles(move: CombatMoveData) -> void:
	if _projectile_cooldown_frames > 0:
		return
	var active_count := 0
	for active_projectile in get_tree().get_nodes_in_group("combat_projectiles"):
		if active_projectile.get("owner_fighter") == self and not bool(active_projectile.get("remote_replica")):
			active_count += 1
	var spawn_count := mini(move.projectile_count, MAX_PROJECTILES_PER_FIGHTER - active_count)
	if spawn_count <= 0:
		return
	_projectile_cooldown_frames = character_stats.projectile_cooldown_frames
	_projectile_meter_attempts[_active_attack_sequence] = {
		"pending": 0,
		"hit": false,
		"finished": false
	}
	for projectile_index in range(spawn_count):
		var projectile := PROJECTILE_SCENE.instantiate() as CombatProjectile
		if projectile == null:
			push_error("Could not instantiate combat projectile scene.")
			return
		_projectile_sequence += 1
		var projectile_x := global_position.x + facing * (
			character_stats.hurtbox_size.x * 0.5
			+ move.projectile_size.x * (0.5 + projectile_index * 0.7)
			+ 4.0
		)
		var projectile_y := global_position.y - character_stats.hurtbox_size.y * 0.55
		projectile.configure(
			self,
			move,
			facing,
			Vector2(projectile_x, projectile_y),
			character_stats.color,
			player_number * 1000000 + _projectile_sequence,
			_active_attack_sequence
		)
		var attempt: Dictionary = _projectile_meter_attempts[_active_attack_sequence]
		attempt["pending"] = int(attempt["pending"]) + 1
		_projectile_meter_attempts[_active_attack_sequence] = attempt
		projectile.process_mode = Node.PROCESS_MODE_PAUSABLE
		get_parent().add_child(projectile)


## Records a projectile hit or block for cancel and hit-confirm logic.
func on_projectile_contact(
	_defender: Node,
	move: CombatMoveData,
	outcome: int,
	attack_sequence: int = 0
) -> void:
	if _projectile_meter_attempts.has(attack_sequence):
		var attempt: Dictionary = _projectile_meter_attempts[attack_sequence]
		attempt["hit"] = true
		_projectile_meter_attempts[attack_sequence] = attempt
		_resolve_projectile_meter_attempt(attack_sequence)
	if move == null or attack_sequence != _active_attack_sequence or _attack_kind.is_empty():
		return
	if StringName(_attack_kind) != move.id:
		return
	_attack_hit = true
	_attack_hit_count += 1
	_attack_confirmed = outcome == HitResolver.Outcome.HIT
	_play_move_contact_sound(outcome)


func on_projectile_finished(attack_sequence: int) -> void:
	if not _projectile_meter_attempts.has(attack_sequence):
		return
	var attempt: Dictionary = _projectile_meter_attempts[attack_sequence]
	attempt["pending"] = maxi(0, int(attempt["pending"]) - 1)
	_projectile_meter_attempts[attack_sequence] = attempt
	_resolve_projectile_meter_attempt(attack_sequence)


func _mark_projectile_attack_finished(attack_sequence: int) -> bool:
	if not _projectile_meter_attempts.has(attack_sequence):
		return false
	var attempt: Dictionary = _projectile_meter_attempts[attack_sequence]
	attempt["finished"] = true
	_projectile_meter_attempts[attack_sequence] = attempt
	_resolve_projectile_meter_attempt(attack_sequence)
	return true


func _resolve_projectile_meter_attempt(attack_sequence: int) -> void:
	if not _projectile_meter_attempts.has(attack_sequence):
		return
	var attempt: Dictionary = _projectile_meter_attempts[attack_sequence]
	if not bool(attempt["finished"]) or int(attempt["pending"]) > 0:
		return
	if not bool(attempt["hit"]):
		_gain_meter(combat_rules.meter_gain_on_whiff)
	_projectile_meter_attempts.erase(attack_sequence)


func _play_move_contact_sound(outcome: int) -> void:
	var contact_sound := BLOCK_HIT_SOUND
	if outcome == HitResolver.Outcome.HIT:
		contact_sound = (
			LIGHT_HIT_SOUND if _attack_kind == "light"
			else MEDIUM_HIT_SOUND if _attack_kind == "medium"
			else HEAVY_HIT_SOUND if _attack_kind == "heavy"
			else SPECIAL_MELEE_SOUND
		)
	_play_combat_sound(contact_sound, -8.0, true)


func _attack_damage() -> float:
	return float(_move_data.get("damage", 0.0))


func _attack_knockback() -> float:
	return float(_move_data.get("knockback", 0.0))


## Returns whether the current combo can add another received hit.
func can_receive_combo_hit() -> bool:
	return (
		_getup_invulnerable_frames == 0
		and _knockdown_frames == 0
		and (_combo_received_frames == 0 or _combo_received_count < combat_rules.max_combo_hits)
	)


## Tests guard posture and direction against a move's configured hit height.
func is_move_blocked(hit_type: int, attack_direction: float) -> bool:
	if not is_on_floor():
		return false
	if not _guard_input_active() or attack_direction * facing >= 0.0:
		return false
	match hit_type:
		CombatMoveData.HitType.LOW:
			return _crouching
		CombatMoveData.HitType.HIGH:
			return not _crouching
		_:
			return true


## Applies resolved damage and the appropriate hit or block stun to this fighter.
func receive_combat_hit(
	move: CombatMoveData,
	damage: float,
	blocked: bool,
	attack_direction: float,
	knockback_direction: float = 0.0,
	combo_knockback_scale: float = 1.0,
	air_hit_count: int = 0,
	juggle_gravity_scale: float = 1.0,
	was_airborne: bool = false
) -> float:
	if move == null:
		push_error("Cannot apply a combat hit without move data.")
		return 0.0
	cancel_special_charge()
	last_hit_was_blocked = blocked
	if blocked:
		_block_stun_frames = move.blockstun
		_hit_stun_frames = 0
		_airborne_hitstun = false
		_airborne_hitstun_frames = 0
		_combo_received_frames = 0
		_combo_received_count = 0
		_gain_meter(combat_rules.blocked_meter_gain)
	else:
		_cancel_current_attack()
		_clear_attack_buffer()
		if _combo_received_frames == 0:
			_combo_received_count = 0
		var hitstun_scale := maxf(
			combat_rules.minimum_hitstun_scale,
			1.0 - combat_rules.hitstun_decay_per_hit * _combo_received_count
		)
		_hit_stun_frames = maxi(1, roundi(float(move.hitstun) * hitstun_scale))
		_block_stun_frames = 0
		_combo_received_count += 1
		_combo_received_frames = combat_rules.combo_reset_frames
		_hit_flash_frames = combat_rules.hit_flash_frames
		_gain_meter(
			combat_rules.meter_gain_when_hit
			* combat_rules.meter_gain_scale_for_combo_hit(_combo_received_count)
		)
		var push_direction := signf(knockback_direction)
		if is_zero_approx(push_direction):
			push_direction = signf(attack_direction)
		var knockback := move.ground_knockback
		if knockback == Vector2.ZERO:
			knockback = move.knockback
		if move.is_launcher:
			knockback = move.launch_velocity
		elif was_airborne:
			knockback = move.air_knockback if move.air_knockback != Vector2.ZERO else knockback
			knockback.y = minf(knockback.y, -move.air_hit_lift)
		_last_hit_knockback = Vector2(
			push_direction * knockback.x * combo_knockback_scale,
			knockback.y
		)
		_last_combo_knockback_scale = combo_knockback_scale
		_last_air_hit_count = air_hit_count
		velocity = _last_hit_knockback
		_airborne_hitstun = move.is_launcher or was_airborne
		_airborne_hitstun_frames = combat_rules.max_airborne_hitstun_frames if _airborne_hitstun else 0
		_air_combo_active = move.is_launcher or was_airborne
		_juggle_gravity_scale = (
			minf(combat_rules.max_juggle_gravity_scale, juggle_gravity_scale)
			if _airborne_hitstun
			else 1.0
		)
		_knockdown_pending = _knockdown_pending or move.is_launcher or move.causes_knockdown
	if not (GameState.training_mode and combat_rules.training_infinite_health):
		health = maxf(0.0, health - damage)
		health_changed.emit(player_number, health, max_health)
		if health <= 0.0 and not _fighter_died_emitted:
			_fighter_died_emitted = true
			fighter_died.emit(player_number)
	return damage


## Returns the attacker's current combo hit count for meter gain scaling.
func get_combo_hit_count() -> int:
	return _combo_tracker.hit_count


## Returns the attacker's next-hit knockback multiplier.
func get_combo_knockback_scale() -> float:
	return _combo_tracker.knockback_scale_for_next_hit()


## Returns the current combo's air-hit count.
func get_air_hit_count() -> int:
	return _combo_tracker.air_hit_count


## Returns the gravity scale after the next air hit is recorded.
func get_juggle_gravity_scale(next_is_air_hit: bool, move_gravity_add: float) -> float:
	var next_air_hit_count: int = _combo_tracker.air_hit_count + int(next_is_air_hit)
	return minf(combat_rules.max_juggle_gravity_scale, 1.0 + next_air_hit_count * move_gravity_add)


## Returns the number of air normals started in the current airborne combo.
func get_air_normals_in_combo() -> int:
	return _air_normals_in_combo


## Clears the combo's air-juggle counter when its defender lands.
func reset_air_combo_count() -> void:
	_combo_tracker.reset_air_hits()
	_air_normals_in_combo = 0


## Returns current knockback and juggle diagnostics for the training HUD.
func get_knockback_debug_summary() -> String:
	return "KB %.0f/%.0f  SCALE %.0f%%  AIR %d  GRAV %.2f" % [
		_last_hit_knockback.x,
		_last_hit_knockback.y,
		_last_combo_knockback_scale * 100.0,
		_last_air_hit_count,
		_juggle_gravity_scale
	]


## Returns the attacker's combo damage scale for an allowed move.
func combo_damage_scale(move_id: StringName) -> float:
	if not _combo_tracker.can_add_hit(move_id):
		return 0.0
	return _combo_tracker.damage_scale_for_next_hit()


## Records an unblocked hit in the attacker's combo tracker.
func record_combat_hit(
	move_id: StringName,
	damage: float,
	is_air_hit: bool = false,
	move_juggle_gravity_add: float = 0.15,
	is_air_normal: bool = false
) -> void:
	_combo_tracker.add_hit(damage, move_id, is_air_hit, move_juggle_gravity_add)
	if is_air_normal:
		_air_normals_in_combo += 1


## Ends the current attacker combo after a blocked move.
func end_combo() -> void:
	_combo_tracker.reset()


## Adds meter from a successful hit or block.
func gain_combat_meter(amount: float, combo_hit_count: int = 0) -> void:
	if combo_hit_count > 0:
		amount *= combat_rules.meter_gain_scale_for_combo_hit(combo_hit_count)
	_gain_meter(amount)


## Returns whether a dodge roll currently grants invulnerability.
func is_dodge_invulnerable() -> bool:
	return _is_dodge_invulnerable()


## Returns whether the current move's data grants startup invulnerability.
func is_move_invulnerable() -> bool:
	var move := _get_move_resource(_attack_kind)
	if move == null or move.invuln_frames == Vector2i.ZERO:
		return false
	return _attack_elapsed >= move.invuln_frames.x and _attack_elapsed <= move.invuln_frames.y


## Freezes this fighter's simulation counters for the requested number of physics frames.
func apply_hitstop(frames: int) -> void:
	if frames <= _hitstop_frames:
		return
	_hitstop_frames = frames
	_hitstop_started_physics_frame = Engine.get_physics_frames()


func _gain_meter(amount: float) -> void:
	var previous_value := _meter.value
	_meter.add(amount)
	var gained_amount := _meter.value - previous_value
	if gained_amount > 0.0:
		meter_gained.emit(player_number, gained_amount)


func _on_meter_value_changed(value: float) -> void:
	meter_changed.emit(player_number, value)


func _on_combo_tracker_updated(count: int, damage: float) -> void:
	combo_hit.emit(player_number, damage)
	combo_updated.emit(player_number, count, damage)


func _on_combo_tracker_ended(count: int, damage: float) -> void:
	_air_normals_in_combo = 0
	_dash_cancel_used_in_combo = false
	combo_ended.emit(player_number, count, damage)


func _finish_airborne_hitstun() -> void:
	_air_combo_active = false
	_airborne_hitstun = false
	_airborne_hitstun_frames = 0
	_juggle_gravity_scale = 1.0
	if _knockdown_frames == 0:
		_hit_stun_frames = maxi(1, _hit_stun_frames)
	if enemy != null and is_instance_valid(enemy) and enemy.has_method("reset_air_combo_count"):
		enemy.call("reset_air_combo_count")


func _update_facing_from_enemy() -> void:
	if (
		_attack_kind != ""
		or _dash_timer > 0
		or _dodge_timer > 0
		or _hit_stun_frames > 0
		or _airborne_hitstun
		or _block_stun_frames > 0
		or _knockdown_frames > 0
		or health <= 0.0
		or enemy == null
		or not is_instance_valid(enemy)
	):
		return
	var horizontal_distance := enemy.global_position.x - global_position.x
	if absf(horizontal_distance) > combat_rules.facing_deadzone:
		facing = signf(horizontal_distance)


func _apply_pushbox_separation(delta: float) -> void:
	if (
		enemy == null
		or not is_instance_valid(enemy)
		or not is_on_floor()
		or not enemy.is_on_floor()
		or _knockdown_frames > 0
		or int(enemy.get("_knockdown_frames")) > 0
		or character_stats == null
		or enemy.get("character_stats") == null
	):
		return

	var enemy_stats := enemy.get("character_stats") as CharacterStats
	if enemy_stats == null:
		return
	var own_half_width := character_stats.hurtbox_size.x * 0.5
	var enemy_half_width := enemy_stats.hurtbox_size.x * 0.5
	var horizontal_distance := enemy.global_position.x - global_position.x
	var overlap := own_half_width + enemy_half_width - absf(horizontal_distance)
	if overlap <= 0.0:
		return

	const max_push_speed := 400.0
	var direction_from_own := signf(horizontal_distance)
	if is_zero_approx(direction_from_own):
		direction_from_own = facing

	var left_at_wall := global_position.x <= combat_rules.arena_left_edge
	var right_at_wall := global_position.x >= combat_rules.arena_right_edge
	var enemy_left_at_wall := enemy.global_position.x <= combat_rules.arena_left_edge
	var enemy_right_at_wall := enemy.global_position.x >= combat_rules.arena_right_edge
	var own_delta := -direction_from_own * minf(overlap * 0.5, max_push_speed * delta)
	var enemy_delta := direction_from_own * minf(overlap * 0.5, max_push_speed * delta)

	var own_blocked := (
		(direction_from_own > 0.0 and left_at_wall)
		or (direction_from_own < 0.0 and right_at_wall)
	)
	var enemy_blocked := (
		(direction_from_own > 0.0 and enemy_right_at_wall)
		or (direction_from_own < 0.0 and enemy_left_at_wall)
	)
	if own_blocked:
		own_delta = 0.0
		enemy_delta = direction_from_own * minf(overlap, max_push_speed * delta)
	elif enemy_blocked:
		own_delta = -direction_from_own * minf(overlap, max_push_speed * delta)
		enemy_delta = 0.0

	global_position.x = clampf(global_position.x + own_delta, combat_rules.arena_left_edge, combat_rules.arena_right_edge)
	enemy.global_position.x = clampf(
		enemy.global_position.x + enemy_delta,
		combat_rules.arena_left_edge,
		combat_rules.arena_right_edge
	)


func _transfer_corner_knockback() -> void:
	if _hit_stun_frames <= 0 and not _airborne_hitstun and _block_stun_frames <= 0:
		return
	var pushed_into_left_wall := global_position.x <= combat_rules.arena_left_edge and velocity.x < 0.0
	var pushed_into_right_wall := global_position.x >= combat_rules.arena_right_edge and velocity.x > 0.0
	if not pushed_into_left_wall and not pushed_into_right_wall:
		return
	if enemy != null and is_instance_valid(enemy):
		var attacker_velocity: Vector2 = enemy.get("velocity")
		var transfer: float = absf(velocity.x) * combat_rules.corner_knockback_transfer
		attacker_velocity.x -= signf(velocity.x) * transfer
		enemy.set("velocity", attacker_velocity)
	velocity.x = 0.0


func _attack_vertical_knockback() -> float:
	return float(_move_data.get("launch_velocity", 0.0))


func _get_move_resource(kind: String, variant: String = "") -> CombatMoveData:
	if move_set == null:
		return null
	var move_key := kind
	if kind == "special":
		if variant.begins_with("air"):
			move_key = "air_special"
		elif variant == "forward":
			move_key = "forward_special"
		elif variant == "back":
			move_key = "back_special"
		elif variant == "charged_lv2":
			move_key = "charged_lv2"
		elif variant == "charged_lv3":
			move_key = "charged_lv3"
	if kind in ["light", "medium", "heavy"]:
		if variant == "crouch":
			move_key = "crouch_" + kind
		elif variant.begins_with("air"):
			move_key = "air_" + kind
	var move := move_set.get_move(StringName(move_key))
	if move == null and move_key != kind:
		move = move_set.get_move(StringName(kind))
	return move


func _is_dodge_invulnerable() -> bool:
	var dodge_start := combat_rules.dodge_invulnerable_frames.x
	var dodge_end := combat_rules.dodge_invulnerable_frames.y
	var back_dash_invulnerable_frames := (
		character_stats.back_dash_invulnerable_frames
		if character_stats != null
		else combat_rules.back_dash_invulnerable_frames
	)
	var back_dash_is_invulnerable := (
		_dash_is_back
		and _dash_timer > 0
		and _dash_elapsed < back_dash_invulnerable_frames
	)
	return back_dash_is_invulnerable or (
		_dodge_timer > 0
		and _dodge_elapsed >= dodge_start
		and _dodge_elapsed <= dodge_end
	)


func _get_dash_speed() -> float:
	var speed := character_stats.back_dash_speed if _dash_is_back else character_stats.dash_speed
	if not is_on_floor():
		speed = character_stats.air_dash_speed
	return speed


func _action(name: String) -> String:
	return "p%d_%s" % [player_number, name]


func _action_pressed(name: String) -> bool:
	if GameState.training_mode and player_number == 2:
		return bool(_training_replay_actions.get(StringName(name), false))
	if GameState.mode == "online" and multiplayer.is_server() and player_number == 2:
		return Net.remote_action_pressed(name, false)
	return Input.is_action_pressed(_action(name))


func _action_just_pressed(name: String) -> bool:
	if GameState.mode == "online" and multiplayer.is_server() and player_number == 2:
		return Net.remote_action_pressed(name, true)
	return Input.is_action_just_pressed(_action(name))


## Returns held state, including the host-side guest Special held state.
func _action_special_held() -> bool:
	if GameState.mode == "online" and multiplayer.is_server() and player_number == 2:
		return Net.remote_action_held("special")
	return Input.is_action_pressed(_action("special"))


## Returns just-released state for keyboard, touch, and guest-host input.
func _action_just_released(name: String) -> bool:
	if GameState.mode == "online" and multiplayer.is_server() and player_number == 2:
		if name == "special":
			return Net.remote_action_released("special")
		return false
	return Input.is_action_just_released(_action(name))


func _play_combat_sound(stream: AudioStream, volume_db: float, interrupt_current: bool = false) -> void:
	if combat_sound_player == null:
		push_error("Combat sound player was not configured.")
		return
	if combat_sound_player.playing and not interrupt_current:
		return
	if interrupt_current:
		combat_sound_player.stop()
	combat_sound_player.stream = stream
	combat_sound_player.volume_db = volume_db
	combat_sound_player.play()


func _update_collider() -> void:
	var capsule := body_shape.shape as CapsuleShape2D
	if capsule == null or character_stats == null:
		return
	var standing_height := character_stats.hurtbox_size.y
	capsule.radius = character_stats.hurtbox_size.x * 0.5
	capsule.height = maxf(
		capsule.radius * 2.0,
		standing_height * character_stats.crouch_height_ratio if _crouching else standing_height
	)
	body_shape.position.y = -capsule.height * 0.5


## Returns the current state label for state-only presentation and network snapshots.
func get_visual_state_name() -> String:
	return _state_name(combat_state)


## Applies host-authoritative state to a non-simulating online fighter.
func apply_remote_visual(state_name: String, frame: int, remote_facing: float) -> void:
	_combat_frame = frame
	facing = remote_facing
	var state_index := FIGHTER_STATE_NAMES.find(state_name)
	if state_index >= 0:
		combat_state = state_index
	play_visual(state_name)


## Applies synchronized charge presentation without allowing the guest to simulate it.
func apply_remote_charge(charging: bool, frames: int, level: int) -> void:
	_special_charging = charging
	_special_charge_frames = maxi(0, frames)
	_special_charge_level = clampi(level, 1, 3)
	queue_redraw()
