class_name CombatProjectile
extends Area2D

const HIT_RESOLVER = preload("res://scripts/combat/hit_resolver.gd")
const MAX_PROJECTILE_LIFETIME_FRAMES: int = 600

@export_range(0.0, 2000.0, 10.0) var speed: float = 560.0
@export_range(0.0, 999.0, 0.1) var damage: float = 40.0
@export_range(0, 240, 1) var hitstun: int = 20
@export_range(0, 240, 1) var blockstun: int = 15
@export_range(0, 60, 1) var hitstop: int = 8
@export_range(1, 600, 1) var lifetime_frames: int = 120
@export var pierce: bool = false
@export var owner_fighter: Node
@export var projectile_size: Vector2 = Vector2(32.0, 18.0)

var projectile_id: int = 0
var direction: float = 1.0
var move_data: CombatMoveData
var remote_replica: bool = false
var owner_attack_sequence: int = 0
var _configured_color: Color = Color.WHITE
var _hit_targets: Dictionary = {}
var _network_target_position: Vector2 = Vector2.ZERO
var _finished: bool = false

@onready var collision_shape: CollisionShape2D = $CollisionShape2D
@onready var visual: ColorRect = $Visual


## Initializes an authoritative projectile from a move Resource.
func configure(
	owner: Node,
	move: CombatMoveData,
	travel_direction: float,
	spawn_position: Vector2,
	visual_color: Color,
	id: int,
	attack_sequence: int = 0
) -> void:
	if owner == null or move == null:
		push_error("A projectile requires an owner and move data.")
		return
	owner_fighter = owner
	move_data = move.duplicate(true) as CombatMoveData
	direction = signf(travel_direction)
	projectile_id = id
	owner_attack_sequence = attack_sequence
	global_position = spawn_position
	_configured_color = visual_color
	speed = move.projectile_speed
	damage = move.damage
	hitstun = move.hitstun
	blockstun = move.blockstun
	hitstop = move.hitstop
	lifetime_frames = clampi(move.projectile_lifetime_frames, 1, MAX_PROJECTILE_LIFETIME_FRAMES)
	pierce = move.projectile_pierce
	projectile_size = move.projectile_size
	if move_data != null:
		move_data.damage = damage
		move_data.hitstun = hitstun
		move_data.blockstun = blockstun
		move_data.hitstop = hitstop


## Applies authoritative snapshot data to a non-simulating guest visual.
func configure_remote(state: Dictionary) -> void:
	remote_replica = true
	projectile_id = int(state.get("id", 0))
	_network_target_position = state.get("position", Vector2.ZERO)
	global_position = _network_target_position
	projectile_size = state.get("size", projectile_size)
	_configured_color = state.get("color", Color.WHITE)
	visual.color = _configured_color
	visual.position = -projectile_size * 0.5
	visual.size = projectile_size
	collision_shape.disabled = true
	monitoring = false
	monitorable = false
	remove_from_group("combat_projectiles")
	set_physics_process(false)


## Updates the position and appearance from an authoritative host snapshot.
func apply_network_state(state: Dictionary) -> void:
	_network_target_position = state.get("position", _network_target_position)
	projectile_size = state.get("size", projectile_size)
	visual.color = state.get("color", visual.color)
	visual.position = -projectile_size * 0.5
	visual.size = projectile_size


## Returns the minimal projectile state required for host-authoritative display.
func get_network_state() -> Dictionary:
	return {
		"id": projectile_id,
		"position": global_position,
		"size": projectile_size,
		"color": visual.color
	}


func _ready() -> void:
	var rectangle := collision_shape.shape as RectangleShape2D
	if rectangle != null:
		collision_shape.shape = rectangle.duplicate()
		rectangle = collision_shape.shape as RectangleShape2D
		rectangle.size = projectile_size
	visual.position = -projectile_size * 0.5
	visual.size = projectile_size
	visual.color = _configured_color
	if owner_fighter != null and owner_fighter.get("character_stats") is CharacterStats:
		var stats := owner_fighter.get("character_stats") as CharacterStats
		visual.color = stats.color
	if not remote_replica:
		add_to_group("combat_projectiles")
	body_entered.connect(_on_body_entered)


func _process(delta: float) -> void:
	if not remote_replica:
		return
	if global_position.distance_to(_network_target_position) > 200.0:
		global_position = _network_target_position
	else:
		global_position = global_position.lerp(_network_target_position, 1.0 - exp(-delta * 20.0))


func _physics_process(delta: float) -> void:
	if remote_replica:
		return
	lifetime_frames -= 1
	global_position.x += direction * speed * delta
	var rules := owner_fighter.get("combat_rules") as CombatRules if is_instance_valid(owner_fighter) else null
	var left_edge := rules.arena_left_edge if rules != null else 0.0
	var right_edge := rules.arena_right_edge if rules != null else 1280.0
	if lifetime_frames <= 0 or global_position.x < left_edge - projectile_size.x or global_position.x > right_edge + projectile_size.x:
		_finish_projectile()


func _on_body_entered(body: Node2D) -> void:
	if remote_replica or body == owner_fighter or not body.is_in_group("fighters"):
		return
	if move_data == null or not is_instance_valid(owner_fighter):
		push_error("Projectile lost its owner or move data before impact.")
		queue_free()
		return
	var target_id := body.get_instance_id()
	if _hit_targets.has(target_id):
		return
	var result: Dictionary = HIT_RESOLVER.resolve(owner_fighter, body, move_data)
	var outcome := int(result.get("outcome", HitResolver.Outcome.WHIFF))
	if outcome == HitResolver.Outcome.WHIFF:
		return
	_hit_targets[target_id] = true
	if owner_fighter.has_method("on_projectile_contact"):
		owner_fighter.call("on_projectile_contact", body, move_data, outcome, owner_attack_sequence)
	if not pierce:
		_finish_projectile()


func _finish_projectile() -> void:
	if _finished:
		return
	_finished = true
	if is_instance_valid(owner_fighter) and owner_fighter.has_method("on_projectile_finished"):
		owner_fighter.call("on_projectile_finished", owner_attack_sequence)
	queue_free()
