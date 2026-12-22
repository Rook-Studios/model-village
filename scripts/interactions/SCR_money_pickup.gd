@tool
class_name MoneyPickup
extends Area3D


# ---------------------------------------------------------------------------
# Pickup settings
# ---------------------------------------------------------------------------

@export_category("Money")

## Stable unique ID used for save/load.
@export var pickup_id: StringName

## Controls both the visible model and the amount of money awarded.
@export_enum(
	"£1 Coin:1",
	"£2 Coin:2",
	"£5 Note:5",
	"£10 Note:10",
	"£20 Note:20"
)
var denomination: int = 20:
	set(value):
		denomination = value
		_apply_denomination()
		_apply_visual_polish()


# ---------------------------------------------------------------------------
# Denomination visuals
# ---------------------------------------------------------------------------

@export_category("Denomination Visuals")

@export var coin_1_visual: Node3D:
	set(value):
		coin_1_visual = value
		_apply_denomination()

@export var coin_2_visual: Node3D:
	set(value):
		coin_2_visual = value
		_apply_denomination()

@export var note_5_visual: Node3D:
	set(value):
		note_5_visual = value
		_apply_denomination()

@export var note_10_visual: Node3D:
	set(value):
		note_10_visual = value
		_apply_denomination()

@export var note_20_visual: Node3D:
	set(value):
		note_20_visual = value
		_apply_denomination()


# ---------------------------------------------------------------------------
# Presentation
# ---------------------------------------------------------------------------

@export_category("Presentation")

@export var spin_speed: float = 60.0
@export var bob_height: float = 0.1
@export var bob_speed: float = 2.0

## Extra scale applied depending on denomination.
@export var small_scale: Vector3 = Vector3.ONE
@export var medium_scale: Vector3 = Vector3.ONE * 1.08
@export var large_scale: Vector3 = Vector3.ONE * 1.16

## Glow colours.
@export var coin_glow_colour: Color = Color(1.0, 0.92, 0.45, 0.7)
@export var note_glow_colour: Color = Color(0.7, 1.0, 0.7, 0.7)
@export var high_value_glow_colour: Color = Color(1.0, 0.7, 0.35, 0.8)

## Duration of the pickup pop animation.
@export var collect_pop_duration: float = 0.1


# ---------------------------------------------------------------------------
# Node references
# ---------------------------------------------------------------------------

@onready var visual: Node3D = $Visual

@onready var glow_sprite: Sprite3D = $GlowSprite

@onready var collision_shape: CollisionShape3D = (
	$CollisionShape3D
)

@onready var pickup_sound: AudioStreamPlayer3D = (
	$PickupSound
)
@onready var pickup_sound_2: AudioStreamPlayer3D = (
	$PickupSound2
)


# ---------------------------------------------------------------------------
# Runtime state
# ---------------------------------------------------------------------------

var _start_visual_y: float = 0.0
var _time: float = 0.0
var _collected: bool = false


# ---------------------------------------------------------------------------
# Startup
# ---------------------------------------------------------------------------

func _ready() -> void:
	_apply_denomination()
	_apply_visual_polish()

	if Engine.is_editor_hint():
		return

	if not body_entered.is_connected(
		_on_body_entered
	):
		body_entered.connect(
			_on_body_entered
		)

	_start_visual_y = visual.position.y

	if pickup_id.is_empty():
		push_warning(
			"MoneyPickup '%s' has no pickup_id."
			% name
		)

	if GameState.has_collected_money_pickup(
		pickup_id
	):
		queue_free()


# ---------------------------------------------------------------------------
# Denomination
# ---------------------------------------------------------------------------

func _apply_denomination() -> void:
	if is_instance_valid(coin_1_visual):
		coin_1_visual.visible = denomination == 1

	if is_instance_valid(coin_2_visual):
		coin_2_visual.visible = denomination == 2

	if is_instance_valid(note_5_visual):
		note_5_visual.visible = denomination == 5

	if is_instance_valid(note_10_visual):
		note_10_visual.visible = denomination == 10

	if is_instance_valid(note_20_visual):
		note_20_visual.visible = denomination == 20


func _apply_visual_polish() -> void:
	if not is_instance_valid(visual):
		return

	match denomination:
		1, 2:
			visual.scale = small_scale

			if is_instance_valid(glow_sprite):
				glow_sprite.modulate = coin_glow_colour

		5, 10:
			visual.scale = medium_scale

			if is_instance_valid(glow_sprite):
				glow_sprite.modulate = note_glow_colour

		20:
			visual.scale = large_scale

			if is_instance_valid(glow_sprite):
				glow_sprite.modulate = high_value_glow_colour


# ---------------------------------------------------------------------------
# Presentation
# ---------------------------------------------------------------------------

func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return

	if _collected:
		return

	_time += delta

	visual.rotate_y(
		deg_to_rad(spin_speed) * delta
	)

	visual.position.y = (
		_start_visual_y
		+ sin(_time * bob_speed) * bob_height
	)


# ---------------------------------------------------------------------------
# Collection
# ---------------------------------------------------------------------------

func _on_body_entered(
	body: Node3D
) -> void:
	if _collected:
		return

	if body is not PlayerController:
		return

	var collected := (
		GameState.collect_money_pickup(
			pickup_id,
			denomination
		)
	)

	if not collected:
		return

	_collected = true
	monitoring = false
	collision_shape.set_deferred("disabled", true)

	_play_pickup_sound()
	_play_collect_animation()


func _play_collect_animation() -> void:
	var tween := create_tween()
	tween.set_parallel(true)

	tween.tween_property(
		visual,
		"scale",
		visual.scale * 1.2,
		collect_pop_duration
	)

	tween.tween_property(
		visual,
		"position:y",
		visual.position.y + 0.15,
		collect_pop_duration
	)

	if is_instance_valid(glow_sprite):
		tween.tween_property(
			glow_sprite,
			"scale",
			glow_sprite.scale * 1.25,
			collect_pop_duration
		)

		tween.tween_property(
			glow_sprite,
			"modulate:a",
			0.0,
			collect_pop_duration
		)

	await tween.finished

	visual.visible = false

	if is_instance_valid(glow_sprite):
		glow_sprite.visible = false


# ---------------------------------------------------------------------------
# Pickup sound
# ---------------------------------------------------------------------------

func _play_pickup_sound() -> void:
	if pickup_sound.stream == null:
		queue_free()
		return

	pickup_sound.play()
	pickup_sound_2.play()

	await pickup_sound.finished
	queue_free()
