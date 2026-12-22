@tool
class_name FavourItem
extends Interactable


# -------------------------------------------------------------------
# FAVOUR
# -------------------------------------------------------------------

@export_category("Favour")

## The favour this item belongs to.
@export var favour_id: StringName = &""

## The progress flag set when this item is collected.
@export var progress_id: StringName = &""

## The favour stage to move to when collected.
## Set to 0 if collecting this item should not change the stage.
@export_range(0, 99, 1)
var stage_on_collect: int = 2

## If true, the item can only be collected while its favour is active.
@export var require_active_favour: bool = true

## If true, the item's model is hidden until its favour becomes active.
@export var visible_only_when_favour_active: bool = false:
	set(value):
		visible_only_when_favour_active = value

		if is_inside_tree():
			_refresh_favour_visibility()

# -------------------------------------------------------------------
# INVENTORY
# -------------------------------------------------------------------

# -------------------------------------------------------------------
# INVENTORY
# -------------------------------------------------------------------

@export_category("Inventory")

## Stable ID used by GameState and the journal inventory.
## Example: &"lunchbox"
@export var item_id: StringName = &""

## Whether collecting this favour item adds it to Kit's inventory.
@export var add_to_inventory_on_collect: bool = true

# -------------------------------------------------------------------
# INTERACTION
# -------------------------------------------------------------------

@export_category("Interaction")

@export var interaction_text_override: String = "Pick up"

## Approximate interaction area around the object.
@export_range(0.1, 5.0, 0.1)
var interaction_radius: float = 0.75:
	set(value):
		interaction_radius = value

		if is_inside_tree():
			_refresh_collision()


# -------------------------------------------------------------------
# VISUALS
# -------------------------------------------------------------------

@export_category("Visuals")

## Scene containing the visible model for this item.
@export var model_scene: PackedScene:
	set(value):
		model_scene = value

		if is_inside_tree():
			_refresh_model()


@export var model_offset: Vector3 = Vector3.ZERO:
	set(value):
		model_offset = value

		if is_inside_tree():
			_refresh_model_transform()


@export var model_rotation: Vector3 = Vector3.ZERO:
	set(value):
		model_rotation = value

		if is_inside_tree():
			_refresh_model_transform()


@export var model_scale: Vector3 = Vector3.ONE:
	set(value):
		model_scale = value

		if is_inside_tree():
			_refresh_model_transform()

@onready var glow_sprite: Sprite3D = $GlowSprite


# -------------------------------------------------------------------
# VISUAL ANIMATION
# -------------------------------------------------------------------

@export_category("Visual Animation")

## Whether the item continuously spins.
@export var spin_enabled: bool = false

## Axis the item spins around.
@export_enum("X", "Y", "Z")
var spin_axis: int = 1

## Spin speed in degrees per second.
## Use a negative value to reverse the direction.
@export var spin_speed: float = 60.0

## Whether the item gently bobs up and down.
@export var bob_enabled: bool = false

## Maximum distance above and below its starting position.
@export_range(0.0, 2.0, 0.01)
var bob_height: float = 0.1

## Speed of the bobbing motion.
@export_range(0.0, 10.0, 0.1)
var bob_speed: float = 2.0


# -------------------------------------------------------------------
# BEHAVIOUR
# -------------------------------------------------------------------

@export_category("Behaviour")

## Remove the object from the world after it is collected.
@export var remove_on_collect: bool = true

## Don't respawn this item if its progress flag has already been set.
@export var remove_if_already_collected: bool = true

## Remove this item if its associated favour has already been completed.
@export var remove_if_favour_completed: bool = true


# -------------------------------------------------------------------
# RUNTIME STATE
# -------------------------------------------------------------------

var _animation_time: float = 0.0
var _collected: bool = false

@onready var pickup_sound: AudioStreamPlayer3D = $PickupSound
@onready var pickup_sound_2: AudioStreamPlayer3D = $PickupSound2

# -------------------------------------------------------------------
# SETUP
# -------------------------------------------------------------------

func _ready() -> void:
	interaction_text = interaction_text_override

	_refresh_model()
	_refresh_model_transform()
	_refresh_collision()

	# Everything below this point is gameplay logic.
	# Do not run it inside the editor.
	if Engine.is_editor_hint():
		return

	if not GameState.favour_state_changed.is_connected(
		_on_favour_state_changed
	):
		GameState.favour_state_changed.connect(
			_on_favour_state_changed
		)

	_check_existing_favour_state()
	_refresh_favour_visibility()


func _exit_tree() -> void:
	if Engine.is_editor_hint():
		return

	if GameState.favour_state_changed.is_connected(
		_on_favour_state_changed
	):
		GameState.favour_state_changed.disconnect(
			_on_favour_state_changed
		)


# -------------------------------------------------------------------
# FAVOUR STATE
# -------------------------------------------------------------------

func _check_existing_favour_state() -> void:
	if favour_id == &"":
		return

	if progress_id != &"":
		if remove_if_already_collected:
			if GameState.has_favour_progress(
				favour_id,
				progress_id
			):
				queue_free()
				return

	if remove_if_favour_completed:
		if GameState.is_favour_completed(
			favour_id
		):
			queue_free()


func _on_favour_state_changed(
	changed_favour_id: StringName
) -> void:
	if changed_favour_id != favour_id:
		return

	if (
		remove_if_favour_completed
		and GameState.is_favour_completed(favour_id)
	):
		queue_free()
		return

	_refresh_favour_visibility()


func _refresh_favour_visibility() -> void:
	var model_root := get_node_or_null(
		"ModelRoot"
	) as Node3D

	if model_root == null:
		return

	var should_be_visible: bool = true

	# Always show while editing so placement stays easy.
	if Engine.is_editor_hint():
		should_be_visible = true
	elif not visible_only_when_favour_active:
		should_be_visible = true
	elif favour_id == &"":
		should_be_visible = false
	else:
		should_be_visible = GameState.is_favour_active(
			favour_id
		)

	model_root.visible = should_be_visible

	if is_instance_valid(glow_sprite):
		glow_sprite.visible = should_be_visible


# -------------------------------------------------------------------
# MODEL PREVIEW
# -------------------------------------------------------------------

func _refresh_model() -> void:
	var model_root := get_node_or_null(
		"ModelRoot"
	)

	if model_root == null:
		return

	# Remove the previous generated model.
	for child in model_root.get_children():
		child.queue_free()

	if model_scene == null:
		return

	var model_instance := model_scene.instantiate()

	model_root.add_child(model_instance)

	_refresh_model_transform()


func _refresh_model_transform() -> void:
	var model_root := get_node_or_null(
		"ModelRoot"
	) as Node3D

	if model_root == null:
		return

	model_root.position = model_offset
	model_root.rotation_degrees = model_rotation
	model_root.scale = model_scale


# -------------------------------------------------------------------
# VISUAL ANIMATION
# -------------------------------------------------------------------

func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return

	var model_root := get_node_or_null(
		"ModelRoot"
	) as Node3D

	if model_root == null:
		return

	if not model_root.visible:
		return

	_animation_time += delta

	_update_spin(
		model_root,
		delta
	)

	_update_bob(
		model_root
	)


func _update_spin(
	model_root: Node3D,
	delta: float
) -> void:
	if not spin_enabled:
		return

	var spin_amount := (
		deg_to_rad(spin_speed)
		* delta
	)

	match spin_axis:
		0:
			model_root.rotate_x(
				spin_amount
			)

		1:
			model_root.rotate_y(
				spin_amount
			)

		2:
			model_root.rotate_z(
				spin_amount
			)


func _update_bob(
	model_root: Node3D
) -> void:
	if not bob_enabled:
		model_root.position = model_offset
		return

	model_root.position = (
		model_offset
		+ Vector3.UP
		* sin(_animation_time * bob_speed)
		* bob_height
	)


# -------------------------------------------------------------------
# COLLISION
# -------------------------------------------------------------------

func _refresh_collision() -> void:
	var collision := get_node_or_null(
		"CollisionShape3D"
	) as CollisionShape3D

	if collision == null:
		return

	var sphere := (
		collision.shape
		as SphereShape3D
	)

	if sphere == null:
		sphere = SphereShape3D.new()
		collision.shape = sphere

	sphere.radius = interaction_radius


# -------------------------------------------------------------------
# INTERACTION
# -------------------------------------------------------------------

func can_interact(
	_player
) -> bool:
	if Engine.is_editor_hint():
		return false

	if favour_id == &"" or progress_id == &"":
		return false

	if visible_only_when_favour_active:
		if not GameState.is_favour_active(
			favour_id
		):
			return false

	if require_active_favour:
		if not GameState.is_favour_active(
			favour_id
		):
			return false

	if GameState.has_favour_progress(
		favour_id,
		progress_id
	):
		return false

	return true


func interact(
	_player
) -> void:
	if not can_interact(_player):
		return

	GameState.set_favour_progress(
		favour_id,
		progress_id,
		true
	)

	if stage_on_collect > 0:
		GameState.set_favour_stage(
			favour_id,
			stage_on_collect
		)

	if add_to_inventory_on_collect:
		if item_id.is_empty():
			push_warning(
				"FavourItem has no inventory item_id: %s"
				% name
			)
		else:
			GameState.add_item(item_id)

	if remove_on_collect:
		await _finish_collection()
		

func _finish_collection() -> void:
	_collected = true

	var collision := get_node_or_null(
		"CollisionShape3D"
	) as CollisionShape3D

	if collision != null:
		collision.set_deferred(
			"disabled",
			true
		)

	var model_root := get_node_or_null(
		"ModelRoot"
	) as Node3D

	if model_root != null:
		model_root.visible = false

	if is_instance_valid(glow_sprite):
		glow_sprite.visible = false

	if pickup_sound == null:
		queue_free()
		return
	if pickup_sound.stream == null:
		queue_free()
		return
	if pickup_sound_2 == null:
		queue_free()
		return
	if pickup_sound_2.stream == null:
		queue_free()
		return

	pickup_sound.play()
	pickup_sound_2.play()

	await pickup_sound.finished

	queue_free()
