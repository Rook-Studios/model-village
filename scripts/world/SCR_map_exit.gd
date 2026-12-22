class_name MapExit
extends Area3D


signal map_change_requested(
	map_id: StringName,
	entry_id: StringName
)


@export_category("Destination")

## Stable ID resolved by Main.
@export var destination_map_id: StringName

## Marker3D name inside the destination map.
@export var destination_entry_id: StringName = &"default"


func _ready() -> void:
	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node3D) -> void:
	print(
		"Body entered exit ",
		name,
		": ",
		body.name
	)

	if body is not PlayerController:
		print("Ignored body because it is not PlayerController.")
		return

	if destination_map_id.is_empty():
		push_warning(
			"MapExit '%s' has no destination map ID." % name
		)
		return

	print(
		"Requesting map: ",
		destination_map_id,
		" / entry: ",
		destination_entry_id
	)

	map_change_requested.emit(
		destination_map_id,
		destination_entry_id
	)
