extends Node3D


# ---------------------------------------------------------------------------
# Goal reward
# ---------------------------------------------------------------------------

@export_category("Goal Reward")

## Enables/disables the goal reward feature entirely.
@export var spawn_money_on_goal: bool = false

## Reusable MoneyPickup scene.
@export var money_scene: PackedScene

## Which denomination this goal should spawn.
@export_enum(
	"£1 Coin:1",
	"£2 Coin:2",
	"£5 Note:5",
	"£10 Note:10",
	"£20 Note:20"
)
var reward_denomination: int = 5

## Unique save ID for the spawned reward.
@export var reward_pickup_id: StringName


# ---------------------------------------------------------------------------
# Node references
# ---------------------------------------------------------------------------

@onready var goal_area: Area3D = $GoalArea
@onready var spawn_point: Marker3D = $SpawnPoint
@onready var sfx: AudioStreamPlayer3D = $SFX


# ---------------------------------------------------------------------------
# Runtime state
# ---------------------------------------------------------------------------

var _reward_spawned: bool = false


# ---------------------------------------------------------------------------
# Startup
# ---------------------------------------------------------------------------

func _ready() -> void:
	if not spawn_money_on_goal:
		return

	goal_area.body_entered.connect(
		_on_goal_area_body_entered
	)


# ---------------------------------------------------------------------------
# Goal detection
# ---------------------------------------------------------------------------

func _on_goal_area_body_entered(
	body: Node3D
) -> void:
	print("Entered goal: ", body.name)

	if not spawn_money_on_goal:
		return

	if _reward_spawned:
		return

	if not _is_football(body):
		print("Not recognised as football")
		return

	print("Football recognised")
	_spawn_money_reward()


func _is_football(
	body: Node3D
) -> bool:
	return (
		"football"
		in body.name.to_lower()
	)


# ---------------------------------------------------------------------------
# Reward spawning
# ---------------------------------------------------------------------------

func _spawn_money_reward() -> void:
	if money_scene == null:
		return

	var money := (
		money_scene.instantiate()
		as MoneyPickup
	)

	if money == null:
		push_warning(
			"Goal reward scene is not a MoneyPickup."
		)
		return

	_reward_spawned = true
	sfx.play()

	money.denomination = reward_denomination
	money.pickup_id = reward_pickup_id

	get_tree().current_scene.add_child(
		money
	)

	money.global_transform = (
		spawn_point.global_transform
	)
