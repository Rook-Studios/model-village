extends CanvasLayer
## Custom Dialogue Manager balloon used by the game.


# ===========================================================================
# CONFIGURATION
# ===========================================================================

@export_category("Dialogue")
@export var dialogue_resource: DialogueResource
@export var start_from_title: String = ""
@export var auto_start: bool = false
@export var will_block_other_input: bool = true
@export var next_action: StringName = &"ui_accept"
@export var skip_action: StringName = &"ui_accept"

@export_category("Speaker")
@export var player_character_name: StringName = &"Kit"

@export_category("Text Blips")
@export var player_blip: AudioStream
@export var npc_blip: AudioStream
@export_range(1, 8, 1) var blip_interval: int = 2
@export_range(0.5, 1.5, 0.01) var blip_pitch_min: float = 0.95
@export_range(0.5, 1.5, 0.01) var blip_pitch_max: float = 1.05


# ===========================================================================
# PORTRAITS
# ===========================================================================

const PORTRAIT_FOLDERS := {
	&"Kit1": "res://assets/ui/portraits/kit/",
	&"Maintenance Man1": "res://assets/ui/portraits/maintenance_man/",
	&"Liz1": "res://assets/ui/portraits/pub_landlord_a/",
	&"Gary1": "res://assets/ui/portraits/pub_landlord_b/"
}

var _portrait_cache: Dictionary = {}


# ===========================================================================
# NODE REFERENCES
# ===========================================================================

@onready var balloon: Control = %Balloon
@onready var bubble_anim_root: Control = %BubbleAnimRoot
@onready var character_label: RichTextLabel = %CharacterLabel
@onready var dialogue_label: DialogueLabel = %DialogueLabel
@onready var responses_menu: DialogueResponsesMenu = %ResponsesMenu
@onready var portrait: TextureRect = %Portrait
@onready var progress: Polygon2D = %Progress

@onready var audio_stream_player: AudioStreamPlayer = %AudioStreamPlayer
@onready var blip_player: AudioStreamPlayer = %BlipPlayer


# ===========================================================================
# STATE
# ===========================================================================

var temporary_game_states: Array = []
var locals: Dictionary = {}

var is_waiting_for_input: bool = false
var will_hide_balloon: bool = false

var _bubble_tween: Tween
var _bubble_has_opened: bool = false
var _bubble_is_closing: bool = false
var _locale: String = TranslationServer.get_locale()

var mutation_cooldown: Timer = Timer.new()

var dialogue_line: DialogueLine:
	set(value):
		if value:
			dialogue_line = value
			apply_dialogue_line()
		else:
			_close_balloon()
	get:
		return dialogue_line


# ===========================================================================
# LIFECYCLE
# ===========================================================================

func _ready() -> void:
	balloon.hide()
	bubble_anim_root.pivot_offset_ratio = Vector2(0.5, 0.0)

	Engine.get_singleton("DialogueManager").mutated.connect(_on_mutated)

	if not dialogue_label.spoke.is_connected(_on_dialogue_spoke):
		dialogue_label.spoke.connect(_on_dialogue_spoke)

	if responses_menu.next_action.is_empty():
		responses_menu.next_action = next_action

	mutation_cooldown.timeout.connect(_on_mutation_cooldown_timeout)
	add_child(mutation_cooldown)

	if auto_start:
		if not is_instance_valid(dialogue_resource):
			assert(
				false,
				DMConstants.get_error_message(
					DMConstants.ERR_MISSING_RESOURCE_FOR_AUTOSTART
				)
			)
		start()


func _process(_delta: float) -> void:
	if not is_instance_valid(dialogue_line):
		return

	progress.visible = (
		not dialogue_label.is_typing
		and dialogue_line.responses.is_empty()
		and not dialogue_line.has_tag("voice")
	)


func _unhandled_input(_event: InputEvent) -> void:
	if will_block_other_input:
		get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	if (
		what != NOTIFICATION_TRANSLATION_CHANGED
		or _locale == TranslationServer.get_locale()
		or not is_instance_valid(dialogue_label)
	):
		return

	_locale = TranslationServer.get_locale()

	var visible_ratio := dialogue_label.visible_ratio
	dialogue_line = await dialogue_resource.get_next_dialogue_line(
		dialogue_line.id
	)

	if visible_ratio < 1.0:
		dialogue_label.skip_typing()


# ===========================================================================
# DIALOGUE
# ===========================================================================

func start(
	with_dialogue_resource: DialogueResource = null,
	title: String = "",
	extra_game_states: Array = []
) -> void:
	temporary_game_states = [self] + extra_game_states
	is_waiting_for_input = false

	if is_instance_valid(with_dialogue_resource):
		dialogue_resource = with_dialogue_resource

	if not title.is_empty():
		start_from_title = title

	dialogue_line = await dialogue_resource.get_next_dialogue_line(
		start_from_title,
		temporary_game_states
	)

	show()


func apply_dialogue_line() -> void:
	mutation_cooldown.stop()

	progress.hide()
	responses_menu.hide()

	is_waiting_for_input = false
	will_hide_balloon = false

	balloon.focus_mode = Control.FOCUS_ALL
	balloon.grab_focus()

	character_label.visible = not dialogue_line.character.is_empty()
	character_label.text = tr(dialogue_line.character, "dialogue")

	_update_portrait()

	dialogue_label.hide()
	dialogue_label.dialogue_line = dialogue_line

	responses_menu.responses = dialogue_line.responses

	balloon.show()

	if not _bubble_has_opened:
		_bubble_has_opened = true
		_animate_bubble_in()

	dialogue_label.show()

	if not dialogue_line.text.is_empty():
		dialogue_label.seconds_per_step = (
			SettingsManager.get_dialogue_seconds_per_step()
		)

		dialogue_label.type_out()
		await dialogue_label.finished_typing

	await _handle_line_end()


func next(next_id: String) -> void:
	dialogue_line = await dialogue_resource.get_next_dialogue_line(
		next_id,
		temporary_game_states
	)


func _handle_line_end() -> void:
	if dialogue_line.has_tag("voice"):
		audio_stream_player.stream = load(
			dialogue_line.get_tag_value("voice")
		)
		audio_stream_player.play()
		await audio_stream_player.finished
		next(dialogue_line.next_id)
		return

	if not dialogue_line.responses.is_empty():
		balloon.focus_mode = Control.FOCUS_NONE
		responses_menu.show()
		return

	if not dialogue_line.time.is_empty():
		var wait_time := (
			dialogue_line.text.length() * 0.02
			if dialogue_line.time == "auto"
			else dialogue_line.time.to_float()
		)

		await get_tree().create_timer(wait_time).timeout
		next(dialogue_line.next_id)
		return

	is_waiting_for_input = true
	balloon.focus_mode = Control.FOCUS_ALL
	balloon.grab_focus()


# ===========================================================================
# PORTRAITS
# ===========================================================================

func _update_portrait() -> void:
	if dialogue_line == null:
		portrait.hide()
		return

	var speaker := StringName(dialogue_line.character)
	var portrait_folder: String = PORTRAIT_FOLDERS.get(speaker, "")

	if portrait_folder.is_empty():
		portrait.hide()
		return

	var expression := dialogue_line.get_tag_value("portrait")

	if expression.is_empty():
		expression = "neutral"

	expression = expression.strip_edges().to_lower()

	var portrait_path := portrait_folder + expression + ".png"

	if not ResourceLoader.exists(portrait_path):
		portrait_path = portrait_folder + "neutral.png"

	if not ResourceLoader.exists(portrait_path):
		portrait.hide()
		return

	if not _portrait_cache.has(portrait_path):
		_portrait_cache[portrait_path] = load(portrait_path)

	portrait.texture = _portrait_cache[portrait_path]
	portrait.show()


# ===========================================================================
# TEXT BLIPS
# ===========================================================================

func _on_dialogue_spoke(
	letter: String,
	letter_index: int,
	_speed: float
) -> void:
	if not SettingsManager.dialogue_sounds_enabled:
		return

	if dialogue_line == null:
		return

	if dialogue_line.has_tag("voice"):
		return

	if letter.strip_edges().is_empty():
		return

	if letter_index % blip_interval != 0:
		return

	var speaker := StringName(dialogue_line.character)
	var blip_stream: AudioStream

	if speaker == player_character_name:
		blip_stream = player_blip
	else:
		blip_stream = npc_blip

	if blip_stream == null:
		return

	var pitch_low := minf(blip_pitch_min, blip_pitch_max)
	var pitch_high := maxf(blip_pitch_min, blip_pitch_max)

	blip_player.stream = blip_stream
	blip_player.pitch_scale = randf_range(pitch_low, pitch_high)
	blip_player.play()


# ===========================================================================
# ANIMATION
# ===========================================================================

func _animate_bubble_in() -> void:
	_kill_bubble_tween()

	bubble_anim_root.scale = Vector2(0.9, 0.9)
	bubble_anim_root.modulate.a = 0.0

	_bubble_tween = create_tween()
	_bubble_tween.set_parallel()

	_bubble_tween.tween_property(
		bubble_anim_root,
		"scale",
		Vector2.ONE,
		0.15
	).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	_bubble_tween.tween_property(
		bubble_anim_root,
		"modulate:a",
		1.0,
		0.1
	)


func _close_balloon() -> void:
	if _bubble_is_closing:
		return

	_bubble_is_closing = true
	_kill_bubble_tween()

	_bubble_tween = create_tween()
	_bubble_tween.set_parallel()

	_bubble_tween.tween_property(
		bubble_anim_root,
		"scale",
		Vector2(0.9, 0.9),
		0.12
	).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)

	_bubble_tween.tween_property(
		bubble_anim_root,
		"modulate:a",
		0.0,
		0.1
	)

	await _bubble_tween.finished

	if owner == null:
		queue_free()
		return

	balloon.hide()
	bubble_anim_root.scale = Vector2.ONE
	bubble_anim_root.modulate.a = 1.0

	_bubble_has_opened = false
	_bubble_is_closing = false


func _kill_bubble_tween() -> void:
	if is_instance_valid(_bubble_tween):
		_bubble_tween.kill()


# ===========================================================================
# INPUT
# ===========================================================================

func _on_balloon_gui_input(event: InputEvent) -> void:
	if dialogue_label.is_typing:
		var mouse_clicked = (
			event is InputEventMouseButton
			and event.button_index == MOUSE_BUTTON_LEFT
			and event.is_pressed()
		)

		var skip_pressed := event.is_action_pressed(
			skip_action
		)

		if mouse_clicked or skip_pressed:
			get_viewport().set_input_as_handled()
			dialogue_label.skip_typing()
			return

	if not is_waiting_for_input:
		return

	if not dialogue_line.responses.is_empty():
		return

	get_viewport().set_input_as_handled()

	if (
		event is InputEventMouseButton
		and event.button_index == MOUSE_BUTTON_LEFT
		and event.is_pressed()
	):
		next(dialogue_line.next_id)

	elif (
		event.is_action_pressed(next_action)
		and get_viewport().gui_get_focus_owner() == balloon
	):
		next(dialogue_line.next_id)


func _on_responses_menu_response_selected(
	response: DialogueResponse
) -> void:
	next(response.next_id)


# ===========================================================================
# MUTATIONS
# ===========================================================================

func _on_mutated(mutation: Dictionary) -> void:
	if mutation.is_inline:
		return

	is_waiting_for_input = false
	will_hide_balloon = true
	mutation_cooldown.start(0.1)


func _on_mutation_cooldown_timeout() -> void:
	if not will_hide_balloon:
		return

	will_hide_balloon = false
	balloon.hide()
