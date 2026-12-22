class_name PlayerController
extends CharacterBody3D


signal jumped
signal double_jumped
signal dive_started
signal landed
signal movement_enabled_changed(enabled: bool)

## Emitted when the nearest valid interactable changes.
## The value is null when no interactable is currently available.
signal interaction_target_changed(interactable: Interactable)


# ---------------------------------------------------------------------------
# Movement tuning
# ---------------------------------------------------------------------------

@export_category("Movement")

@export var walk_speed: float = 3.5
@export var run_speed: float = 6.0

## How quickly the player reaches their target speed while grounded.
@export var ground_acceleration: float = 24.0

## How quickly the player stops while grounded.
@export var ground_deceleration: float = 30.0

## Lower values create floatier and less responsive aerial movement.
@export var air_acceleration: float = 8.0

## Rotation speed of the visible character, in radians per second.
@export var visual_turn_speed: float = 12.0


# ---------------------------------------------------------------------------
# Jump tuning
# ---------------------------------------------------------------------------

@export_category("Jump")

@export var jump_velocity: float = 8.5
@export var double_jump_velocity: float = 8.0

## Higher values pull the player downward more strongly.
@export var gravity: float = 12.0

## Extra gravity applied while falling.
@export var fall_gravity_multiplier: float = 1.25

## Reduces upward velocity when jump is released early.
## Lower values produce a more noticeable short jump.
@export_range(0.0, 1.0, 0.05)
var jump_cutoff_multiplier: float = 0.45

## Time after leaving a ledge during which a ground jump is still allowed.
@export var coyote_time: float = 0.14

## Time before landing during which a jump press is remembered.
@export var jump_buffer_time: float = 0.14


# ---------------------------------------------------------------------------
# Dive tuning
# ---------------------------------------------------------------------------

@export_category("Air Dive")

@export var dive_speed: float = 10.0

## Initial vertical velocity when beginning a dive.
## A small negative value makes the player begin descending.
@export var dive_vertical_velocity: float = -1.0

@export var dive_duration: float = 0.4
@export var dive_gravity_multiplier: float = 1.4

# ---------------------------------------------------------------------------
# Step climbing
# ---------------------------------------------------------------------------

@export_category("Step Climbing")

@export_range(0.0, 1.0, 0.01)
var max_step_height: float = 0.5

## How far ahead to search for the top of a step.
## Should be slightly larger than the capsule radius.
@export_range(0.05, 1.0, 0.01)
var step_probe_distance: float = 0.45

## Small extra lift to avoid catching on the step edge.
@export_range(0.0, 0.1, 0.005)
var step_clearance: float = 0.02

@export_range(1.0, 30.0, 0.5)
var step_smoothing_speed: float = 10.0

# ---------------------------------------------------------------------------
# Fall recovery
# ---------------------------------------------------------------------------

@export_category("Fall Recovery")

## Kit must be above this height to record a safe position.
@export var safe_position_min_y: float = 5.0

## Falling below this height triggers recovery.
@export var fall_reset_y: float = 3.0

## How often a new safe position is recorded.
@export var safe_position_interval: float = 0.25

## Brief pause before control is restored.
@export var recovery_control_delay: float = 0.35

# ---------------------------------------------------------------------------
# Camera tuning
# ---------------------------------------------------------------------------

@export_category("Camera")

@export var mouse_sensitivity: float = 0.0025
@export var controller_camera_speed: float = 2.5

@export_range(0.5, 3.0, 0.05)
var controller_camera_response: float = 1.0

@export_range(-89.0, 0.0, 1.0)
var camera_pitch_min: float = -55.0

@export_range(0.0, 89.0, 1.0)
var camera_pitch_max: float = 65.0

@export var capture_mouse_on_start: bool = true

@export var controller_camera_acceleration: float = 7.0
@export var controller_camera_deceleration: float = 10.0


# ---------------------------------------------------------------------------
# Physics-object push
# ---------------------------------------------------------------------------

@export_category("Physics Objects")

## Continuous force applied while walking into a physics object.
@export var body_push_force: float = 18.0

## Prevents walking pushes from accelerating props indefinitely.
@export var maximum_pushed_body_speed: float = 4.0

## One-time impulse used by the whack action.
@export var hit_impulse: float = 4.0

@export var hit_upward_impulse: float = 0.6


# ---------------------------------------------------------------------------
# Node references
# ---------------------------------------------------------------------------

@onready var visual_pivot: Node3D = $VisualPivot
@onready var ground_check: RayCast3D = $GroundCheck

@onready var camera_yaw: Node3D = $CameraYaw
@onready var camera_pitch: Node3D = $CameraYaw/CameraPitch

@onready var spring_arm: SpringArm3D = (
	$CameraYaw/CameraPitch/SpringArm3D
)

@onready var whack_area: Area3D = (
	$VisualPivot/WhackArea
)

@onready var interaction_area: Area3D = (
	$VisualPivot/InteractionArea
)

@onready var kit_visual: Node3D = $VisualPivot/GOJ_kit

# ---------------------------------------------------------------------------
# Runtime state
# ---------------------------------------------------------------------------

var movement_enabled: bool = true
var camera_enabled: bool = true
var interaction_enabled: bool = true

var _coyote_timer: float = 0.0
var _jump_buffer_timer: float = 0.0
var _dive_timer: float = 0.0

var _air_jump_available: bool = true
var _air_dive_available: bool = true

var _is_diving: bool = false
var _dive_direction: Vector3 = Vector3.ZERO
var _was_grounded: bool = false

## Stores movement input before move_and_slide() modifies velocity.
var _requested_move_direction: Vector3 = Vector3.ZERO

var _nearby_interactables: Array[Interactable] = []
var _current_interactable: Interactable = null

var _controller_camera_velocity: Vector2 = Vector2.ZERO
var _kit_visual_base_y: float
var _camera_yaw_base_y: float
var _safe_position: Vector3
var _safe_position_timer: float = 0.0
var _has_safe_position: bool = false
var _is_recovering: bool = false


# ---------------------------------------------------------------------------
# Startup and input
# ---------------------------------------------------------------------------

func _ready() -> void:
	if capture_mouse_on_start:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	# Prevent the camera spring arm from treating the player as an obstacle.
	spring_arm.add_excluded_object(get_rid())

	# Interaction signals are connected here instead of through the editor.
	interaction_area.area_entered.connect(
		_on_interaction_area_area_entered
	)

	interaction_area.area_exited.connect(
		_on_interaction_area_area_exited
	)

	_was_grounded = _is_grounded()
	_kit_visual_base_y = kit_visual.position.y
	_camera_yaw_base_y = camera_yaw.position.y
	if global_position.y >= safe_position_min_y:
		_safe_position = global_position
		_has_safe_position = true


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if (
			camera_enabled
			and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
		):
			_rotate_camera(
				_apply_camera_settings(
					event.relative * mouse_sensitivity
				)
			)

	if event.is_action_pressed("mouse_capture"):
		_toggle_mouse_capture()


func _process(delta: float) -> void:
	_update_step_smoothing(delta)

	if not camera_enabled:
		_controller_camera_velocity = Vector2.ZERO
		return

	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		_controller_camera_velocity = Vector2.ZERO
		return

	var camera_input := Input.get_vector(
		"camera_left",
		"camera_right",
		"camera_up",
		"camera_down"
	)

	var input_strength := camera_input.length()
	var curved_camera_input := Vector2.ZERO

	if input_strength > 0.0:
		var input_direction := camera_input.normalized()

		input_strength = pow(
			input_strength,
			controller_camera_response
		)

		curved_camera_input = (
			input_direction * input_strength
		)

	var target_camera_velocity := (
		curved_camera_input * controller_camera_speed
	)

	var camera_change_speed := (
		controller_camera_acceleration
	)

	if camera_input.is_zero_approx():
		camera_change_speed = (
			controller_camera_deceleration
		)

	_controller_camera_velocity = (
		_controller_camera_velocity.move_toward(
			target_camera_velocity,
			camera_change_speed * delta
		)
	)

	if _controller_camera_velocity.is_zero_approx():
		return

	_rotate_camera(
		_apply_camera_settings(
			_controller_camera_velocity * delta
		)
	)


func _physics_process(delta: float) -> void:
	var grounded_before_move := _is_grounded()

	_update_timers(
		delta,
		grounded_before_move
	)

	if movement_enabled:
		_read_jump_input()
		_try_jump()
		_try_start_dive()
		_apply_horizontal_movement(delta)
	else:
		_slow_horizontal_movement(delta)

	_apply_vertical_movement(
		delta,
		grounded_before_move
	)

	_try_step_up(
		delta,
		grounded_before_move
	)

	move_and_slide()

	# Handle stable, continuous pushing after movement collisions are known.
	if movement_enabled:
		_push_rigid_bodies_from_movement()

	var grounded_after_move := _is_grounded()

	_update_landing_state(
		grounded_after_move
	)

	# Refreshing here ensures distance and can_interact() changes are respected,
	# even while the player remains inside the interaction area.
	_refresh_current_interactable()
	
	_update_fall_recovery(delta)

	if not interaction_enabled:
		return

	if Input.is_action_just_pressed("move_interact"):
		_try_interact()


	if Input.is_action_just_pressed(&"move_whack"):
		$VisualPivot.play_whack()
		_try_hit_object()


# ---------------------------------------------------------------------------
# Movement
# ---------------------------------------------------------------------------

func has_movement_input() -> bool:
	return (
		movement_enabled
		and not _requested_move_direction.is_zero_approx()
	)

func _apply_horizontal_movement(delta: float) -> void:
	if _is_diving:
		_requested_move_direction = _dive_direction
		_apply_dive_movement()
		return

	var input_vector := Input.get_vector(
		"move_left",
		"move_right",
		"move_forward",
		"move_backward"
	)

	var movement_direction := (
		_get_camera_relative_direction(input_vector)
	)

	# Preserve intended movement before move_and_slide() modifies velocity.
	_requested_move_direction = movement_direction

	var target_speed := walk_speed

	if Input.is_action_pressed("move_run"):
		target_speed = run_speed

	var target_velocity := (
		movement_direction * target_speed
	)

	var grounded := is_on_floor()
	var acceleration := air_acceleration

	if grounded:
		if movement_direction.is_zero_approx():
			acceleration = ground_deceleration
		else:
			acceleration = ground_acceleration

	var horizontal_velocity := Vector3(
		velocity.x,
		0.0,
		velocity.z
	)

	horizontal_velocity = horizontal_velocity.move_toward(
		target_velocity,
		acceleration * delta
	)

	velocity.x = horizontal_velocity.x
	velocity.z = horizontal_velocity.z

	if not movement_direction.is_zero_approx():
		_rotate_visual_toward(
			movement_direction,
			delta
		)


func _slow_horizontal_movement(delta: float) -> void:
	_requested_move_direction = Vector3.ZERO

	velocity.x = move_toward(
		velocity.x,
		0.0,
		ground_deceleration * delta
	)

	velocity.z = move_toward(
		velocity.z,
		0.0,
		ground_deceleration * delta
	)


func _get_camera_relative_direction(
	input_vector: Vector2
) -> Vector3:
	if input_vector.is_zero_approx():
		return Vector3.ZERO

	var input_strength := input_vector.length()

	var camera_forward := -camera_yaw.global_basis.z
	var camera_right := camera_yaw.global_basis.x

	camera_forward.y = 0.0
	camera_right.y = 0.0

	camera_forward = camera_forward.normalized()
	camera_right = camera_right.normalized()

	var direction := (
		camera_right * input_vector.x
		+ camera_forward * -input_vector.y
	)

	if direction.is_zero_approx():
		return Vector3.ZERO

	return (
		direction.normalized()
		* input_strength
	)


func _rotate_visual_toward(
	direction: Vector3,
	delta: float
) -> void:
	# VisualPivot uses local -Z as its forward direction.
	var target_angle := atan2(
		-direction.x,
		-direction.z
	)

	visual_pivot.rotation.y = lerp_angle(
		visual_pivot.rotation.y,
		target_angle,
		visual_turn_speed * delta
	)

func _try_step_up(
	delta: float,
	grounded: bool
) -> void:
	if not grounded:
		return

	if _is_diving:
		return

	# Do not allow stepping to interfere with a jump.
	if velocity.y > 0.0:
		return

	if _requested_move_direction.is_zero_approx():
		return

	var horizontal_velocity := Vector3(
		velocity.x,
		0.0,
		velocity.z
	)

	if horizontal_velocity.is_zero_approx():
		return

	var frame_motion := (
		horizontal_velocity * delta
	)

	# Get information about whatever is blocking
	# Kit's normal horizontal movement.
	var horizontal_collision := KinematicCollision3D.new()

	if not test_move(
		global_transform,
		frame_motion,
		horizontal_collision
	):
		return

	var obstacle_normal := (
		horizontal_collision.get_normal()
	)

	# If the thing blocking Kit is already a valid floor/slope,
	# let move_and_slide() handle it normally.
	#
	# Step climbing should only deal with wall-like ledges.
	if (
		obstacle_normal.dot(Vector3.UP)
		>= cos(floor_max_angle)
	):
		return

	var move_direction := (
		horizontal_velocity.normalized()
	)

	var lift_amount := (
		max_step_height
		+ step_clearance
	)

	# There must be enough room above Kit.
	if test_move(
		global_transform,
		Vector3.UP * lift_amount
	):
		return

	var raised_transform := global_transform
	raised_transform.origin.y += lift_amount

	var probe_motion := (
		move_direction * step_probe_distance
	)

	# If Kit remains blocked even at step height,
	# this is a full wall rather than a small ledge.
	if test_move(
		raised_transform,
		probe_motion
	):
		return

	var probe_transform := raised_transform
	probe_transform.origin += probe_motion

	var down_collision := KinematicCollision3D.new()

	# Search downward for the top of the ledge.
	if not test_move(
		probe_transform,
		Vector3.DOWN * lift_amount,
		down_collision
	):
		return

	var floor_normal := (
		down_collision.get_normal()
	)

	# The top of the step must itself be walkable.
	if (
		floor_normal.dot(Vector3.UP)
		< cos(floor_max_angle)
	):
		return

	var step_height := (
		lift_amount
		+ down_collision.get_travel().y
	)

	if step_height <= 0.0:
		return

	if step_height > max_step_height + step_clearance:
		return

	var collision := move_and_collide(
		Vector3.UP * step_height
	)

	var actual_step_height := step_height

	if collision != null:
		actual_step_height = collision.get_travel().y

	_apply_step_smoothing_offset(
		actual_step_height
	)

	velocity.y = 0.0

func _apply_step_smoothing_offset(
	step_height: float
) -> void:
	if step_height <= 0.0:
		return

	kit_visual.position.y -= step_height
	camera_yaw.position.y -= step_height

func _update_fall_recovery(delta: float) -> void:
	if _is_recovering:
		return

	if global_position.y < fall_reset_y:
		_recover_from_fall()
		return

	_safe_position_timer += delta

	if _safe_position_timer < safe_position_interval:
		return

	_safe_position_timer = 0.0

	if not _is_grounded():
		return

	if global_position.y < safe_position_min_y:
		return

	_safe_position = global_position
	_has_safe_position = true

func _recover_from_fall() -> void:
	if not _has_safe_position:
		return

	_is_recovering = true

	var previous_movement_enabled := movement_enabled
	var previous_camera_enabled := camera_enabled
	var previous_interaction_enabled := interaction_enabled

	set_movement_enabled(false)
	set_camera_enabled(false)
	set_interaction_enabled(false)

	velocity = Vector3.ZERO
	_requested_move_direction = Vector3.ZERO
	_finish_dive()

	global_position = _safe_position
	kit_visual.position.y = _kit_visual_base_y
	camera_yaw.position.y = _camera_yaw_base_y

	await get_tree().create_timer(
		recovery_control_delay
	).timeout

	set_movement_enabled(previous_movement_enabled)
	set_camera_enabled(previous_camera_enabled)
	set_interaction_enabled(previous_interaction_enabled)

	_is_recovering = false

# ---------------------------------------------------------------------------
# Jumping
# ---------------------------------------------------------------------------

func _read_jump_input() -> void:
	if Input.is_action_just_pressed("move_jump"):
		_jump_buffer_timer = jump_buffer_time

	if (
		Input.is_action_just_released("move_jump")
		and velocity.y > 0.0
	):
		velocity.y *= jump_cutoff_multiplier


func _try_jump() -> void:
	if _jump_buffer_timer <= 0.0:
		return

	var can_ground_jump := (
		_coyote_timer > 0.0
	)

	if can_ground_jump:
		_perform_ground_jump()
	elif _air_jump_available:
		_perform_double_jump()


func _perform_ground_jump() -> void:
	velocity.y = jump_velocity

	_jump_buffer_timer = 0.0
	_coyote_timer = 0.0
	_is_diving = false

	jumped.emit()


func _perform_double_jump() -> void:
	velocity.y = double_jump_velocity

	_air_jump_available = false
	_jump_buffer_timer = 0.0
	_is_diving = false

	double_jumped.emit()


func _apply_vertical_movement(
	delta: float,
	_grounded: bool
) -> void:
	if is_on_floor() and velocity.y <= 0.0:
		velocity.y = 0.0
		return

	var current_gravity := gravity

	if velocity.y < 0.0:
		current_gravity *= fall_gravity_multiplier

	if _is_diving:
		current_gravity *= dive_gravity_multiplier

	velocity.y -= current_gravity * delta


# ---------------------------------------------------------------------------
# Air dive
# ---------------------------------------------------------------------------

func _try_start_dive() -> void:
	# The run action doubles as the airborne dive action.
	if not Input.is_action_just_pressed("move_run"):
		return

	if is_on_floor():
		return

	if not _air_dive_available:
		return

	var input_vector := Input.get_vector(
		"move_left",
		"move_right",
		"move_forward",
		"move_backward"
	)

	_dive_direction = (
		_get_camera_relative_direction(input_vector)
	)

	# With no movement input, dive in the direction the player is facing.
	if _dive_direction.is_zero_approx():
		_dive_direction = (
			-visual_pivot.global_basis.z
		)

		_dive_direction.y = 0.0
		_dive_direction = (
			_dive_direction.normalized()
		)

	_is_diving = true
	_air_dive_available = false
	_dive_timer = dive_duration

	velocity.y = dive_vertical_velocity

	dive_started.emit()


func _apply_dive_movement() -> void:
	velocity.x = (
		_dive_direction.x * dive_speed
	)

	velocity.z = (
		_dive_direction.z * dive_speed
	)


func _finish_dive() -> void:
	_is_diving = false
	_dive_timer = 0.0


# ---------------------------------------------------------------------------
# Ground and timer state
# ---------------------------------------------------------------------------

func _is_grounded() -> bool:
	if is_on_floor():
		return true

	return ground_check.is_colliding()


func _update_timers(
	delta: float,
	grounded: bool
) -> void:
	if grounded:
		_coyote_timer = coyote_time
	else:
		_coyote_timer = maxf(
			_coyote_timer - delta,
			0.0
		)

	_jump_buffer_timer = maxf(
		_jump_buffer_timer - delta,
		0.0
	)

	if _is_diving:
		_dive_timer = maxf(
			_dive_timer - delta,
			0.0
		)

		if _dive_timer <= 0.0:
			_finish_dive()


func _update_landing_state(
	grounded: bool
) -> void:
	if grounded:
		_air_jump_available = true
		_air_dive_available = true
		_finish_dive()

		if not _was_grounded:
			landed.emit()

	_was_grounded = grounded


# ---------------------------------------------------------------------------
# Camera
# ---------------------------------------------------------------------------

func _rotate_camera(
	input_amount: Vector2
) -> void:
	camera_yaw.rotate_y(
		-input_amount.x
	)

	camera_pitch.rotate_x(
		-input_amount.y
	)

	camera_pitch.rotation.x = clampf(
		camera_pitch.rotation.x,
		deg_to_rad(camera_pitch_min),
		deg_to_rad(camera_pitch_max)
	)


func _toggle_mouse_capture() -> void:
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _update_step_smoothing(delta: float) -> void:
	var weight := (
		1.0
		- exp(-step_smoothing_speed * delta)
	)

	kit_visual.position.y = lerpf(
		kit_visual.position.y,
		_kit_visual_base_y,
		weight
	)

	camera_yaw.position.y = lerpf(
		camera_yaw.position.y,
		_camera_yaw_base_y,
		weight
	)

# ---------------------------------------------------------------------------
# Interaction
# ---------------------------------------------------------------------------

func _on_interaction_area_area_entered(
	area: Area3D
) -> void:
	if area is not Interactable:
		return

	var interactable := area as Interactable

	if _nearby_interactables.has(interactable):
		return

	_nearby_interactables.append(
		interactable
	)

	_refresh_current_interactable()


func _on_interaction_area_area_exited(
	area: Area3D
) -> void:
	if area is not Interactable:
		return

	var interactable := area as Interactable

	_nearby_interactables.erase(
		interactable
	)

	_refresh_current_interactable()


func _refresh_current_interactable() -> void:
	var previous_interactable := (
		_current_interactable
	)

	var best_interactable: Interactable = null
	var best_priority: int = -2147483648
	var best_distance_squared: float = INF

	for index in range(
		_nearby_interactables.size() - 1,
		-1,
		-1
	):
		var interactable := (
			_nearby_interactables[index]
		)

		if not is_instance_valid(interactable):
			_nearby_interactables.remove_at(
				index
			)
			continue

		if not interactable.can_interact(self):
			continue

		var distance_squared := (
			global_position.distance_squared_to(
				interactable.global_position
			)
		)

		var has_higher_priority := (
			interactable.interaction_priority
			> best_priority
		)

		var has_equal_priority_and_is_closer := (
			interactable.interaction_priority
			== best_priority
			and distance_squared
			< best_distance_squared
		)

		if (
			has_higher_priority
			or has_equal_priority_and_is_closer
		):
			best_interactable = interactable
			best_priority = (
				interactable.interaction_priority
			)
			best_distance_squared = (
				distance_squared
			)

	_current_interactable = best_interactable

	if previous_interactable != _current_interactable:
		interaction_target_changed.emit(
			_current_interactable
		)


func _try_interact() -> void:
	if not is_instance_valid(
		_current_interactable
	):
		return

	_current_interactable.interact(self)


func get_current_interactable() -> Interactable:
	return _current_interactable


func has_interaction_target() -> bool:
	return is_instance_valid(
		_current_interactable
	)


# ---------------------------------------------------------------------------
# Physics-object push and whack
# ---------------------------------------------------------------------------

## Attempts to whack an object and returns whether something reacted.
func _try_hit_object() -> bool:
	var did_whack_something := false
	var reacted_nodes: Dictionary = {}

	for collider in whack_area.get_overlapping_bodies():
		if collider is not Node:
			continue

		var hit_node := collider as Node

		var whack_reaction := (
			_find_whack_reaction(hit_node)
		)

		if whack_reaction != null:
			var reaction_id := (
				whack_reaction.get_instance_id()
			)

			if not reacted_nodes.has(reaction_id):
				reacted_nodes[reaction_id] = true

				whack_reaction.react()
				did_whack_something = true

		if collider is RigidBody3D:
			_apply_whack_impulse(
				collider as RigidBody3D
			)

			did_whack_something = true

	return did_whack_something

func _find_whack_reaction(
	hit_node: Node
) -> WhackReaction:
	var current_node: Node = hit_node

	while current_node != null:
		if current_node is WhackReaction:
			return current_node as WhackReaction

		current_node = current_node.get_parent()

	return null

func _apply_whack_impulse(
	rigid_body: RigidBody3D
) -> void:
	var hit_direction := (
		-visual_pivot.global_basis.z
	)

	hit_direction.y = 0.0

	if hit_direction.is_zero_approx():
		return

	hit_direction = hit_direction.normalized()

	var impulse := (
		hit_direction * hit_impulse
		+ Vector3.UP * hit_upward_impulse
	)

	var hit_offset := (
		whack_area.global_position
		- rigid_body.global_position
	)

	rigid_body.sleeping = false

	rigid_body.apply_impulse(
		impulse,
		hit_offset
	)

func _push_rigid_bodies_from_movement() -> void:
	if _requested_move_direction.is_zero_approx():
		return

	for collision_index in get_slide_collision_count():
		var collision := get_slide_collision(
			collision_index
		)

		var collider := collision.get_collider()

		if collider is not RigidBody3D:
			continue

		var rigid_body := collider as RigidBody3D
		var collision_normal := collision.get_normal()

		var is_top_contact := (
			collision_normal.y > 0.6
		)

		# For side contacts, make sure Kit is actually
		# moving into the object.
		if not is_top_contact:
			var horizontal_normal := Vector3(
				collision_normal.x,
				0.0,
				collision_normal.z
			)

			if horizontal_normal.is_zero_approx():
				continue

			horizontal_normal = (
				horizontal_normal.normalized()
			)

			var toward_body := (
				-horizontal_normal
			)

			if (
				_requested_move_direction.dot(
					toward_body
				)
				<= 0.1
			):
				continue

		# Continue limiting ordinary pushed objects.
		if not is_top_contact:
			var body_horizontal_velocity := Vector3(
				rigid_body.linear_velocity.x,
				0.0,
				rigid_body.linear_velocity.z
			)

			if (
				body_horizontal_velocity.length()
				>= maximum_pushed_body_speed
			):
				continue

		var force := (
			_requested_move_direction
			* body_push_force
		)

		var contact_offset := (
			collision.get_position()
			- rigid_body.global_position
		)

		rigid_body.sleeping = false

		rigid_body.apply_force(
			force,
			contact_offset
		)


# ---------------------------------------------------------------------------
# Public control interfaces
# ---------------------------------------------------------------------------

## Manually restores the player's available double jump.
## Intended for external mechanics where manual override is needed.
func restore_double_jump() -> void:
	_air_jump_available = true

func set_movement_enabled(
	enabled: bool
) -> void:
	if movement_enabled == enabled:
		return

	movement_enabled = enabled

	# Clear buffered jump input whenever gameplay movement changes state.
	_jump_buffer_timer = 0.0

	if not movement_enabled:
		_requested_move_direction = Vector3.ZERO
		_finish_dive()

	movement_enabled_changed.emit(
		movement_enabled
	)


func set_camera_enabled(
	enabled: bool
) -> void:
	camera_enabled = enabled

	if not camera_enabled:
		_controller_camera_velocity = Vector2.ZERO


func set_interaction_enabled(
	enabled: bool
) -> void:
	interaction_enabled = enabled

	if interaction_enabled:
		_refresh_current_interactable()
	else:
		_set_current_interactable(null)


func _set_current_interactable(
	interactable: Interactable
) -> void:
	if _current_interactable == interactable:
		return

	_current_interactable = interactable

	interaction_target_changed.emit(
		_current_interactable
	)


func place_at_spawn(
	spawn_transform: Transform3D
) -> void:
	# Clear movement inherited from the previous map.
	velocity = Vector3.ZERO
	_requested_move_direction = Vector3.ZERO
	_controller_camera_velocity = Vector2.ZERO

	# The CharacterBody3D root remains world-aligned.
	global_position = spawn_transform.origin
	global_basis = Basis.IDENTITY

	# Read the marker's local -Z direction as its forward direction.
	var spawn_forward := (
		-spawn_transform.basis.z
	)

	spawn_forward.y = 0.0

	if spawn_forward.is_zero_approx():
		return

	spawn_forward = spawn_forward.normalized()

	var spawn_yaw := atan2(
		-spawn_forward.x,
		-spawn_forward.z
	)

	# Rotate the character visuals and interaction detection.
	visual_pivot.rotation.y = spawn_yaw

	# Align the initial camera heading with the marker as well.
	camera_yaw.rotation.y = spawn_yaw


func _apply_camera_settings(input_amount: Vector2) -> Vector2:
	var adjusted := (
		input_amount
		* SettingsManager.camera_sensitivity
	)

	if SettingsManager.invert_x:
		adjusted.x *= -1.0

	if SettingsManager.invert_y:
		adjusted.y *= -1.0

	return adjusted
