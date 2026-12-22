extends Node


const SAVE_PATH: String = "user://savegame.json"


func has_save_file() -> bool:
	return FileAccess.file_exists(SAVE_PATH)


func save_game() -> bool:
	var save_data = GameState.get_save_data()
	var json_text := JSON.stringify(
		save_data,
		"\t"
	)

	var save_file := FileAccess.open(
		SAVE_PATH,
		FileAccess.WRITE
	)

	if save_file == null:
		push_error(
			"Could not open save file for writing. Error: %s"
			% error_string(FileAccess.get_open_error())
		)
		return false

	save_file.store_string(json_text)
	save_file.close()

	print("Game saved to: ", SAVE_PATH)
	return true


func load_game() -> bool:
	if not has_save_file():
		print("No save file exists.")
		return false

	var save_file := FileAccess.open(
		SAVE_PATH,
		FileAccess.READ
	)

	if save_file == null:
		push_error(
			"Could not open save file for reading. Error: %s"
			% error_string(FileAccess.get_open_error())
		)
		return false

	var json_text := save_file.get_as_text()
	save_file.close()

	var json := JSON.new()
	var parse_error := json.parse(json_text)

	if parse_error != OK:
		push_error(
			(
				"Could not parse save file at line %d: %s"
				% [
					json.get_error_line(),
					json.get_error_message(),
				]
			)
		)
		return false

	var loaded_data: Variant = json.data

	if loaded_data is not Dictionary:
		push_error(
			"Save file does not contain a valid data dictionary."
		)
		return false

	var save_data := loaded_data as Dictionary
	var save_version := int(save_data.get("version", 0))

	if save_version > GameState.SAVE_DATA_VERSION:
		push_error(
			(
				"Save file version %d is newer than supported version %d."
				% [
					save_version,
					GameState.SAVE_DATA_VERSION,
				]
			)
		)
		return false

	GameState.apply_save_data(save_data)

	print("Game loaded from: ", SAVE_PATH)
	return true


func delete_save() -> bool:
	if not has_save_file():
		return true

	var delete_error := DirAccess.remove_absolute(
		ProjectSettings.globalize_path(SAVE_PATH)
	)

	if delete_error != OK:
		push_error(
			"Could not delete save file: %s"
			% error_string(delete_error)
		)
		return false

	print("Save file deleted.")
	return true
