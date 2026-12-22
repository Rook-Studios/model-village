@tool
class_name CarAppearance
extends Node3D


# ---------------------------------------------------------------------------
# Appearance
# ---------------------------------------------------------------------------

@export var car_colour: Color = Color.WHITE:
	set(value):
		car_colour = value
		_apply_car_colour()

@export var headlights_enabled: bool = true:
	set(value):
		headlights_enabled = value
		_apply_headlights()


# ---------------------------------------------------------------------------
# Setup
# ---------------------------------------------------------------------------

@export_category("Setup")

@export var body_mesh: MeshInstance3D:
	set(value):
		body_mesh = value
		_apply_car_colour()

@export var headlights: Array[SpotLight3D] = []:
	set(value):
		headlights = value
		_apply_headlights()


# ---------------------------------------------------------------------------
# Startup
# ---------------------------------------------------------------------------

func _ready() -> void:
	_apply_car_colour()
	_apply_headlights()


# ---------------------------------------------------------------------------
# Appearance
# ---------------------------------------------------------------------------

func _apply_car_colour() -> void:
	if not is_instance_valid(body_mesh):
		return

	body_mesh.set_instance_shader_parameter(
		&"car_colour",
		car_colour
	)


func _apply_headlights() -> void:
	for headlight: SpotLight3D in headlights:
		if not is_instance_valid(headlight):
			continue

		headlight.visible = headlights_enabled
