extends Node


# ---------------------------------------------------------------------------
# Signals
# ---------------------------------------------------------------------------

signal state_changed
signal npc_state_changed(npc_id: StringName)
signal favour_state_changed(favour_id: StringName)
signal unlock_changed(unlock_id: StringName, unlocked: bool)
signal money_changed(total_money: int)
signal inventory_changed


# ---------------------------------------------------------------------------
# Enums and constants
# ---------------------------------------------------------------------------

enum FavourStatus {
	NOT_STARTED,
	ACTIVE,
	COMPLETED,
}

const DEFAULT_MAP_ID: StringName = &"main"
const DEFAULT_ENTRY_ID: StringName = &"default"

const SAVE_DATA_VERSION: int = 5


# ---------------------------------------------------------------------------
# Favour definitions
# ---------------------------------------------------------------------------

const FAVOUR_DEFINITIONS: Dictionary = {
	&"key_change": {
		"title": "Key Change",
		"requester": "Liz (& Gary)",
		"description": "Help Liz and Gary find the key to the Inn Between's cellar. It was last seen inside the train station.",
		"money_reward": 15,
		"objectives": {
			1: "Find the Cellar Key.",
			2: "Return the Cellar Key to Liz at the Inn Between."
		},
	},
	&"out_for_lunch": {
		"title": "Out for Lunch",
		"requester": "Maintenance Man",
		"description": "Find the Maintenance Man's lunchbox and return it to him.",
		"money_reward": 10,
		"objectives": {
			1: "Look for the lunchbox, somewhere around the right side of the station area.",
			2: "Return the lunchbox to the station's Maintenance Man",
		},
	},
}


# ---------------------------------------------------------------------------
# Item definitions
# ---------------------------------------------------------------------------

const ITEM_DEFINITIONS: Dictionary = {
	&"lunchbox": {
		"name": "Lunchbox",
		"description": (
			"The Maintenance Man's missing lunchbox."
		),
		"icon": preload(
			"res://assets/ui/items/ICO_lunchbox.png"
		),
	},

	&"cellar_key": {
		"name": "Cellar Key",
		"description": (
			"A key that unlocks the cellar door at the Inn Between."
		),
		"icon": preload(
			"res://assets/ui/items/ICO_cellar_key.png"
		),
	},
}

# ---------------------------------------------------------------------------
# Runtime state
# ---------------------------------------------------------------------------

var npc_states: Dictionary = {}
var favour_states: Dictionary = {}

var unlocks: Dictionary = {
	&"double_jump": true,
	&"air_dive": true,
}

var minigame_scores: Dictionary = {}

var current_map_id: StringName = DEFAULT_MAP_ID
var current_entry_id: StringName = DEFAULT_ENTRY_ID

var money: int = 0

## Stores IDs of money pickups that have already been collected.
## The key is the pickup's stable ID.
var collected_money_pickups: Dictionary = {}

var inventory: Dictionary = {}

# ---------------------------------------------------------------------------
# NPC state
# ---------------------------------------------------------------------------

func has_spoken_to(npc_id: StringName) -> bool:
	if not npc_states.has(npc_id):
		return false

	return npc_states[npc_id].get(
		"has_spoken",
		false
	)


func get_conversation_count(npc_id: StringName) -> int:
	if not npc_states.has(npc_id):
		return 0

	return npc_states[npc_id].get(
		"conversation_count",
		0
	)


func record_npc_conversation(npc_id: StringName) -> void:
	_ensure_npc_state_exists(npc_id)

	npc_states[npc_id]["has_spoken"] = true
	npc_states[npc_id]["conversation_count"] += 1

	npc_state_changed.emit(npc_id)
	state_changed.emit()


func _ensure_npc_state_exists(npc_id: StringName) -> void:
	if npc_states.has(npc_id):
		return

	npc_states[npc_id] = {
		"has_spoken": false,
		"conversation_count": 0,
	}


# ---------------------------------------------------------------------------
# Favour definition queries
# ---------------------------------------------------------------------------

func get_favour_title(favour_id: StringName) -> String:
	var definition := _get_favour_definition(
		favour_id
	)

	return String(
		definition.get(
			"title",
			"Unknown Favour"
		)
	)


func get_favour_description(
	favour_id: StringName
) -> String:
	var definition := _get_favour_definition(
		favour_id
	)

	return String(
		definition.get(
			"description",
			""
		)
	)


func get_favour_requester(
	favour_id: StringName
) -> String:
	var definition := _get_favour_definition(
		favour_id
	)

	return String(
		definition.get(
			"requester",
			""
		)
	)


func get_favour_objective(
	favour_id: StringName
) -> String:
	var definition := _get_favour_definition(
		favour_id
	)

	var objectives: Dictionary = definition.get(
		"objectives",
		{}
	)

	return String(
		objectives.get(
			get_favour_stage(favour_id),
			""
		)
	)


func get_favour_objective_counter(
	favour_id: StringName
) -> Vector2i:
	var definition := _get_favour_definition(
		favour_id
	)

	var counter_data: Variant = definition.get(
		"progress_counter",
		null
	)

	if counter_data is not Dictionary:
		return Vector2i.ZERO

	var counter := counter_data as Dictionary

	var counter_stage: int = int(
		counter.get(
			"stage",
			0
		)
	)

	if get_favour_stage(favour_id) != counter_stage:
		return Vector2i.ZERO

	var raw_progress_ids: Variant = counter.get(
		"progress_ids",
		[]
	)

	if raw_progress_ids is not Array:
		return Vector2i.ZERO

	var progress_ids := raw_progress_ids as Array

	if progress_ids.is_empty():
		return Vector2i.ZERO

	return Vector2i(
		get_favour_progress_count(
			favour_id,
			progress_ids
		),
		progress_ids.size()
	)


func get_favour_objective_counter_text(
	favour_id: StringName
) -> String:
	var counter := get_favour_objective_counter(
		favour_id
	)

	if counter.y <= 0:
		return ""

	return "%d/%d" % [
		counter.x,
		counter.y,
	]


func _get_favour_definition(
	favour_id: StringName
) -> Dictionary:
	return FAVOUR_DEFINITIONS.get(
		favour_id,
		{}
	)


# ---------------------------------------------------------------------------
# Favour state queries
# ---------------------------------------------------------------------------

func get_favour_status(
	favour_id: StringName
) -> FavourStatus:
	if not favour_states.has(favour_id):
		return FavourStatus.NOT_STARTED

	var state: Variant = favour_states[favour_id]

	# Compatibility with version 1 runtime/save data.
	if state is not Dictionary:
		return state as FavourStatus

	var state_dictionary := state as Dictionary

	return int(
		state_dictionary.get(
			"status",
			FavourStatus.NOT_STARTED
		)
	) as FavourStatus


func get_favour_stage(
	favour_id: StringName
) -> int:
	if not favour_states.has(favour_id):
		return 0

	var state: Variant = favour_states[favour_id]

	# Legacy favour data had no stage.
	if state is not Dictionary:
		return 1

	var state_dictionary := state as Dictionary

	return int(
		state_dictionary.get(
			"stage",
			1
		)
	)

func get_favour_money_reward(
	favour_id: StringName
) -> int:
	var definition := _get_favour_definition(
		favour_id
	)

	return int(
		definition.get(
			"money_reward",
			0
		)
	)

func is_favour_active(
	favour_id: StringName
) -> bool:
	return (
		get_favour_status(favour_id)
		== FavourStatus.ACTIVE
	)


func is_favour_completed(
	favour_id: StringName
) -> bool:
	return (
		get_favour_status(favour_id)
		== FavourStatus.COMPLETED
	)


func get_active_favour_ids() -> Array[StringName]:
	var result: Array[StringName] = []

	for favour_id: StringName in FAVOUR_DEFINITIONS:
		if is_favour_active(favour_id):
			result.append(favour_id)

	return result


func get_completed_favour_ids() -> Array[StringName]:
	var result: Array[StringName] = []

	for favour_id: StringName in FAVOUR_DEFINITIONS:
		if is_favour_completed(favour_id):
			result.append(favour_id)

	return result


# ---------------------------------------------------------------------------
# Favour progress queries
# ---------------------------------------------------------------------------

func get_favour_progress(
	favour_id: StringName,
	progress_id: StringName,
	default_value: Variant = null
) -> Variant:
	var state := _get_favour_runtime_state(
		favour_id
	)

	if state.is_empty():
		return default_value

	var progress: Dictionary = state.get(
		"progress",
		{}
	)

	return progress.get(
		progress_id,
		default_value
	)


func has_favour_progress(
	favour_id: StringName,
	progress_id: StringName
) -> bool:
	return bool(
		get_favour_progress(
			favour_id,
			progress_id,
			false
		)
	)


func get_favour_progress_count(
	favour_id: StringName,
	progress_ids: Array
) -> int:
	var count: int = 0

	for raw_progress_id: Variant in progress_ids:
		var progress_id := StringName(
			String(raw_progress_id)
		)

		if has_favour_progress(
			favour_id,
			progress_id
		):
			count += 1

	return count


func has_all_favour_progress(
	favour_id: StringName,
	progress_ids: Array
) -> bool:
	for raw_progress_id: Variant in progress_ids:
		var progress_id := StringName(
			String(raw_progress_id)
		)

		if not has_favour_progress(
			favour_id,
			progress_id
		):
			return false

	return true


# ---------------------------------------------------------------------------
# Favour progression
# ---------------------------------------------------------------------------

func start_favour(
	favour_id: StringName,
	starting_stage: int = 1
) -> void:
	if (
		get_favour_status(favour_id)
		!= FavourStatus.NOT_STARTED
	):
		return

	if not FAVOUR_DEFINITIONS.has(favour_id):
		push_warning(
			"Starting undefined favour: '%s'."
			% favour_id
		)

	favour_states[favour_id] = {
		"status": FavourStatus.ACTIVE,
		"stage": maxi(starting_stage, 1),
		"progress": {},
	}

	_emit_favour_changed(favour_id)


func set_favour_stage(
	favour_id: StringName,
	stage: int
) -> void:
	if not is_favour_active(favour_id):
		push_warning(
			"Cannot change stage of inactive favour: '%s'."
			% favour_id
		)
		return

	var new_stage := maxi(
		stage,
		1
	)

	if get_favour_stage(favour_id) == new_stage:
		return

	var state := _get_favour_runtime_state(
		favour_id
	)

	state["stage"] = new_stage
	favour_states[favour_id] = state

	_emit_favour_changed(favour_id)


func advance_favour_stage(
	favour_id: StringName
) -> void:
	set_favour_stage(
		favour_id,
		get_favour_stage(favour_id) + 1
	)


func set_favour_progress(
	favour_id: StringName,
	progress_id: StringName,
	value: Variant
) -> void:
	if not is_favour_active(favour_id):
		return

	var state := _get_favour_runtime_state(
		favour_id
	)

	var progress: Dictionary = state.get(
		"progress",
		{}
	)

	progress[progress_id] = value
	state["progress"] = progress

	favour_states[favour_id] = state

	_emit_favour_changed(favour_id)


func complete_favour(
	favour_id: StringName
) -> void:
	if (
		get_favour_status(favour_id)
		== FavourStatus.COMPLETED
	):
		return

	var state := _get_favour_runtime_state(
		favour_id
	)

	if state.is_empty():
		state = {
			"stage": 1,
			"progress": {},
		}

	state["status"] = FavourStatus.COMPLETED

	if not state.has("stage"):
		state["stage"] = 1

	if not state.has("progress"):
		state["progress"] = {}

	favour_states[favour_id] = state
	
	var money_reward := get_favour_money_reward(favour_id)

	if money_reward > 0:
		add_money(money_reward)

	_emit_favour_changed(favour_id)


func _get_favour_runtime_state(
	favour_id: StringName
) -> Dictionary:
	if not favour_states.has(favour_id):
		return {}

	var state: Variant = favour_states[favour_id]

	if state is Dictionary:
		return (
			(state as Dictionary).duplicate(true)
		)

	# Convert legacy integer state.
	return {
		"status": int(state),
		"stage": 1,
		"progress": {},
	}


func _emit_favour_changed(
	favour_id: StringName
) -> void:
	favour_state_changed.emit(favour_id)
	state_changed.emit()


# ---------------------------------------------------------------------------
# Unlocks
# ---------------------------------------------------------------------------

func is_unlocked(
	unlock_id: StringName
) -> bool:
	return unlocks.get(
		unlock_id,
		false
	)


func set_unlocked(
	unlock_id: StringName,
	unlocked: bool
) -> void:
	if is_unlocked(unlock_id) == unlocked:
		return

	unlocks[unlock_id] = unlocked

	unlock_changed.emit(
		unlock_id,
		unlocked
	)

	state_changed.emit()


# ---------------------------------------------------------------------------
# Minigames
# ---------------------------------------------------------------------------

func get_minigame_score(
	minigame_id: StringName
) -> int:
	return minigame_scores.get(
		minigame_id,
		0
	)


func set_minigame_score(
	minigame_id: StringName,
	score: int
) -> void:
	var previous_score: int = get_minigame_score(
		minigame_id
	)

	if score <= previous_score:
		return

	minigame_scores[minigame_id] = score
	state_changed.emit()


# ---------------------------------------------------------------------------
# Save data
# ---------------------------------------------------------------------------

func get_save_data() -> Dictionary:
	return {
		"version": SAVE_DATA_VERSION,
		"current_map_id": String(current_map_id),
		"current_entry_id": String(current_entry_id),
		"npc_states": npc_states.duplicate(true),
		"favour_states": favour_states.duplicate(true),
		"unlocks": unlocks.duplicate(true),
		"minigame_scores": minigame_scores.duplicate(true),
		"money": money,
		"collected_money_pickups": (
			_get_collected_money_pickup_ids()
		),
		"inventory": inventory.duplicate(true),
		"settings": SettingsManager.get_save_data(),
	}


func apply_save_data(data: Dictionary) -> void:
	reset_state()

	current_map_id = StringName(
		data.get(
			"current_map_id",
			String(DEFAULT_MAP_ID)
		)
	)

	current_entry_id = StringName(
		data.get(
			"current_entry_id",
			String(DEFAULT_ENTRY_ID)
		)
	)

	_load_npc_states(
		data.get(
			"npc_states",
			{}
		)
	)

	_load_favour_states(
		data.get(
			"favour_states",
			{}
		)
	)

	_load_unlocks(
		data.get(
			"unlocks",
			{}
		)
	)

	_load_minigame_scores(
		data.get(
			"minigame_scores",
			{}
		)
	)

	_load_money_state(data)

	_load_inventory(
		data.get(
			"inventory",
			{}
		)
	)

	_load_settings(
		data.get(
			"settings",
			{}
		)
	)

	state_changed.emit()


func reset_state() -> void:
	npc_states.clear()
	favour_states.clear()
	minigame_scores.clear()
	collected_money_pickups.clear()

	money = 0

	unlocks = {
		&"double_jump": true,
		&"air_dive": true,
	}

	inventory.clear()
	inventory_changed.emit()

	current_map_id = DEFAULT_MAP_ID
	current_entry_id = DEFAULT_ENTRY_ID

	money_changed.emit(money)
	state_changed.emit()


# ---------------------------------------------------------------------------
# Save-data loading helpers
# ---------------------------------------------------------------------------

func _load_npc_states(
	loaded_states: Variant
) -> void:
	if loaded_states is not Dictionary:
		return

	for raw_id: Variant in loaded_states:
		var npc_id := StringName(
			String(raw_id)
		)

		var raw_state: Variant = (
			loaded_states[raw_id]
		)

		if raw_state is not Dictionary:
			continue

		var state := raw_state as Dictionary

		npc_states[npc_id] = {
			"has_spoken": bool(
				state.get(
					"has_spoken",
					false
				)
			),
			"conversation_count": int(
				state.get(
					"conversation_count",
					0
				)
			),
		}


func _load_favour_states(
	loaded_states: Variant
) -> void:
	if loaded_states is not Dictionary:
		return

	for raw_id: Variant in loaded_states:
		var favour_id := StringName(
			String(raw_id)
		)

		var raw_state: Variant = (
			loaded_states[raw_id]
		)

		if raw_state is Dictionary:
			_load_current_favour_state(
				favour_id,
				raw_state as Dictionary
			)
			continue

		_load_legacy_favour_state(
			favour_id,
			raw_state
		)


func _load_current_favour_state(
	favour_id: StringName,
	loaded_state: Dictionary
) -> void:
	var status := int(
		loaded_state.get(
			"status",
			FavourStatus.NOT_STARTED
		)
	)

	if not _is_valid_favour_status(status):
		return

	if status == FavourStatus.NOT_STARTED:
		return

	var stage := maxi(
		int(
			loaded_state.get(
				"stage",
				1
			)
		),
		1
	)

	var progress: Dictionary = {}

	var loaded_progress: Variant = (
		loaded_state.get(
			"progress",
			{}
		)
	)

	if loaded_progress is Dictionary:
		progress = (
			(loaded_progress as Dictionary).duplicate(true)
		)

	favour_states[favour_id] = {
		"status": status,
		"stage": stage,
		"progress": progress,
	}


func _load_legacy_favour_state(
	favour_id: StringName,
	raw_state: Variant
) -> void:
	var status := int(raw_state)

	if not _is_valid_favour_status(status):
		return

	if status == FavourStatus.NOT_STARTED:
		return

	favour_states[favour_id] = {
		"status": status,
		"stage": 1,
		"progress": {},
	}


func _is_valid_favour_status(
	status: int
) -> bool:
	return (
		status >= FavourStatus.NOT_STARTED
		and status <= FavourStatus.COMPLETED
	)


func _load_unlocks(
	loaded_unlocks: Variant
) -> void:
	if loaded_unlocks is not Dictionary:
		return

	for raw_id: Variant in loaded_unlocks:
		var unlock_id := StringName(
			String(raw_id)
		)

		unlocks[unlock_id] = bool(
			loaded_unlocks[raw_id]
		)


func _load_minigame_scores(
	loaded_scores: Variant
) -> void:
	if loaded_scores is not Dictionary:
		return

	for raw_id: Variant in loaded_scores:
		var minigame_id := StringName(
			String(raw_id)
		)

		minigame_scores[minigame_id] = int(
			loaded_scores[raw_id]
		)


func _load_money_state(
	data: Dictionary
) -> void:
	money = int(
		data.get(
			"money",
			0
		)
	)

	collected_money_pickups.clear()

	var loaded_pickups: Variant = data.get(
		"collected_money_pickups",
		[]
	)

	if loaded_pickups is Array:
		for raw_id: Variant in loaded_pickups:
			var pickup_id := StringName(
				String(raw_id)
			)

			collected_money_pickups[pickup_id] = true

	money_changed.emit(money)

func _load_inventory(
	loaded_inventory: Variant
) -> void:
	inventory.clear()

	if loaded_inventory is not Dictionary:
		return

	for raw_id: Variant in loaded_inventory:
		var item_id := StringName(
			String(raw_id)
		)

		var amount := int(
			loaded_inventory[raw_id]
		)

		if amount > 0:
			inventory[item_id] = amount

	inventory_changed.emit()

func _load_settings(
	loaded_settings: Variant
) -> void:
	if loaded_settings is not Dictionary:
		return

	SettingsManager.load_save_data(
		loaded_settings as Dictionary
	)


func _get_collected_money_pickup_ids() -> Array:
	var pickup_ids: Array = []

	for pickup_id: StringName in collected_money_pickups:
		pickup_ids.append(
			String(pickup_id)
		)

	return pickup_ids

# ---------------------------------------------------------------------------
# Money
# ---------------------------------------------------------------------------

func add_money(amount: int) -> void:
	if amount <= 0:
		return

	money += amount
	money_changed.emit(money)
	state_changed.emit()


func collect_money_pickup(
	pickup_id: StringName,
	amount: int
) -> bool:
	if pickup_id.is_empty():
		push_warning(
			"Attempted to collect a money pickup with no ID."
		)
		return false

	if collected_money_pickups.has(pickup_id):
		return false

	collected_money_pickups[pickup_id] = true

	add_money(amount)

	return true


func has_collected_money_pickup(
	pickup_id: StringName
) -> bool:
	return collected_money_pickups.has(
		pickup_id
	)

# ---------------------------------------------------------------------------
# Inventory
# ---------------------------------------------------------------------------

func add_item(
	item_id: StringName,
	amount: int = 1
) -> void:
	if item_id.is_empty() or amount <= 0:
		return

	if not ITEM_DEFINITIONS.has(item_id):
		push_warning(
			"Attempted to add undefined inventory item: '%s'."
			% item_id
		)
		return

	inventory[item_id] = (
		get_item_count(item_id) + amount
	)

	inventory_changed.emit()
	state_changed.emit()

func remove_item(
	item_id: StringName,
	amount: int = 1
) -> bool:
	if amount <= 0:
		return false

	var current_amount := get_item_count(item_id)

	if current_amount < amount:
		return false

	var new_amount := current_amount - amount

	if new_amount <= 0:
		inventory.erase(item_id)
	else:
		inventory[item_id] = new_amount

	inventory_changed.emit()
	state_changed.emit()

	return true


func has_item(
	item_id: StringName,
	amount: int = 1
) -> bool:
	return get_item_count(item_id) >= amount


func get_item_count(
	item_id: StringName
) -> int:
	return int(
		inventory.get(
			item_id,
			0
		)
	)


func get_inventory_item_ids() -> Array[StringName]:
	var result: Array[StringName] = []

	for raw_id: Variant in inventory:
		result.append(
			StringName(String(raw_id))
		)

	return result

func get_item_name(
	item_id: StringName
) -> String:
	var definition: Dictionary = ITEM_DEFINITIONS.get(
		item_id,
		{}
	)

	return String(
		definition.get(
			"name",
			String(item_id)
		)
	)

func get_item_description(
	item_id: StringName
) -> String:
	var definition: Dictionary = ITEM_DEFINITIONS.get(
		item_id,
		{}
	)

	return String(
		definition.get(
			"description",
			""
		)
	)


func get_item_icon(
	item_id: StringName
) -> Texture2D:
	var definition: Dictionary = ITEM_DEFINITIONS.get(
		item_id,
		{}
	)

	return definition.get(
		"icon",
		null
	) as Texture2D
	
func has_item_definition(
	item_id: StringName
) -> bool:
	return ITEM_DEFINITIONS.has(item_id)
