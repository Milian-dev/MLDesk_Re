extends Node2D

const UserConfig = preload("res://scripts/UserConfig.gd")
const WindowsTaskbar = preload("res://scripts/WindowsTaskbar.gd")
const NOTEBOOK_DIR := "user://data"
const NOTEBOOK_PATH := "user://data/notebook.txt"
const WORDS_PATH := "user://data/words.txt"
const CONFIG_PATH := "user://data/config.txt"
const TIPS_PATH := "res://data/tips.txt"
const STARTUP_ENTRY_NAME := "MLDeskPetStartup.cmd"
const TRAY_MENU_ID_TOGGLE_VISIBILITY := 1
const TRAY_MENU_ID_QUIT := 2
const TRAY_MENU_ID_TOGGLE_TEXT_WINDOWS := 3
const POPUP_KEYS := ["timer", "note", "translate"]


# These defaults also keep the pet usable when a config entry is missing or invalid.
var user_config = UserConfig.new()
var idle_variants: Array[String] = []
var idle_variant_wait := Vector2(60.0, 90.0)
var idle_variant_play := Vector2(180.0, 360.0)
var idle_sleep_delay := 600.0
var sleep_time_windows: Array = [[[23, 0], [8, 0]]]
var dinner_time_windows: Array = [[[12, 0], [12, 30]], [[18, 30], [19, 0]]]
var tilt_deadzone := 300.0
var tilt_fast_threshold := 600.0
var stat_min := 0
var stat_max := 3
var stat_low_threshold := 2
var stat_decay_interval := 3600.0
var note_window_gap := 0
var popup_snap_distance := 16
var tip_window_offset := 90
var base_pet_window_size := Vector2i(100, 100)
var base_timer_window_size := Vector2i(300, 80)
var base_note_window_size := Vector2i(300, 200)
var base_translate_window_size := Vector2i(300, 240)
var popup_open_order: Array[Window] = []
var word_lookup = preload("res://scripts/WordLookup.gd").new()
var note_save_delay := 0.5
var setting_window_leave_grace_seconds := 0.5
var animation_face_anchors: Dictionary = {}
var active_animation_config: Dictionary = {}
var active_face_anchor: Node2D

var pet_scale := 2.0
var text_size := 16.0
var last_translate_query := ""
var window_scale := 1.0
var ui_size := 1.0
var clock_size := 1.5
var startup_enabled := false
var has_saved_pet_position := false
var saved_pet_position := Vector2i.ZERO
# Pop-ups the user left open (hiding to the tray or quitting does not change these),
# and each pop-up's last position relative to the pet window, keyed by POPUP_KEYS.
var note_remembered_open := false
var translate_remembered_open := false
var popup_offsets: Dictionary = {}
# Words looked up in the translation window are listed here, one per line.
var words_path := WORDS_PATH
var taskbar_helper = WindowsTaskbar.new()
# Hidden to the tray with "Show/Hide Pet" (or the window's close request).
var pet_hidden := false
# Text windows hidden with "Show/Hide Text Windows", shown again by the same item.
var hidden_text_windows: Array[Window] = []

var drag_offset = Vector2()
var last_mouse_mask := PackedVector2Array()
var opaque_rect_cache: Dictionary = {}
var last_mouse_global := Vector2.ZERO
var drag_velocity_x := 0.0

var is_dragging = false
var drag_changes_animation := false
var drag_idle_timer_was_paused := false
var is_hovering = false

var is_sleeping = false
var is_dinner_time = false
var is_idle_napping = false
var is_idle_variant_playing = false
var last_idle_variant := ""
var is_hand_interaction_playing = false
var is_interactible := true
var mood := 3
var health := 3
var low_mood_acknowledged := false
var low_health_acknowledged := false
var timer_seconds_remaining := 0
var timer_end_time := 0.0
var note_save_timer: Timer
var tip_hide_timer: Timer
var tray_indicator: StatusIndicator
var tray_menu: PopupMenu
var tips_show_time := 4.0
var tip_lines: Array[String] = []

var last_mouse_move_time := 0.0
var last_pet_time := 0.0
var last_feed_time := 0.0
var current_dinner_window := -1
var current_dinner_key := ""
var rewarded_dinner_key := ""
var setting_window_open_time := 0.0

@onready var anim_player: AnimationPlayer = $Milian/AnimationPlayer
@onready var idle_variant_timer: Timer = $Timer_idle_variant
@onready var area_hit: Area2D = $Milian/area_hit
@onready var collision_shape: CollisionShape2D = $Milian/area_hit/collision_hit
@onready var body_node = $Milian/body
@onready var face_marker: Marker2D = $Milian/body/face_marker
@onready var face_sprite: AnimatedSprite2D = $Milian/body/face_marker/face
@onready var hand_sprite: AnimatedSprite2D = $Milian/body/hand_marker/hand
@onready var status_mood: AnimatedSprite2D = $Milian/body/status_mood
@onready var status_health: AnimatedSprite2D = $Milian/body/status_health
@onready var setting_window: Window = $Window_setting
@onready var setting_ui: Control = $Window_setting/Control
@onready var timer_window: Window = $Window_timer
@onready var timer_panel: Sprite2D = $Window_timer/Window_timer
@onready var timer_label: Label = $Window_timer/Window_timer/Panel/TimerLabel
@onready var button_close_timer: TextureButton = $Window_timer/Button_close
@onready var button_clock: Button = $Window_timer/Button_clock
@onready var clock_sprite: AnimatedSprite2D = $Window_timer/Clock
@onready var note_window: Window = $Window_note
@onready var note_panel: Sprite2D = $Window_note/Window_note
@onready var note_input: TextEdit = $Window_note/Window_note/TextEdit
@onready var button_close_note: TextureButton = $Window_note/Button_close
@onready var translate_window: Window = $Window_translate
@onready var translate_panel: Sprite2D = $Window_translate/Window_translate
@onready var translate_input: LineEdit = $Window_translate/Window_translate/LineEdit
@onready var translate_result: RichTextLabel = $Window_translate/Window_translate/Result
@onready var button_close_translate: TextureButton = $Window_translate/Button_close
@onready var tip_window: Window = $Window_tip
@onready var tip_panel: Sprite2D = $Window_tip/Window_tip
@onready var tip_input: TextEdit = $Window_tip/Window_tip/TextEdit
@onready var menu_panel: Sprite2D = $Window_setting/Control/Window
@onready var timer_setup_panel: Sprite2D = $Window_setting/Control/Window_time_setup
@onready var settings_panel: Sprite2D = $Window_setting/Control/Window_setting
@onready var button_pet: Button = $Window_setting/Control/Window/Button_pet
@onready var button_feed: Button = $Window_setting/Control/Window/Button_feed
@onready var button_timer: Button = $Window_setting/Control/Window/Button_timer
@onready var button_note: Button = $Window_setting/Control/Window/Button_note
@onready var button_translate: Button = $Window_setting/Control/Window/Button_translate
@onready var button_setting: Button = $Window_setting/Control/Window/Button_setting
@onready var slider_pet_size: HSlider = $Window_setting/Control/Window_setting/HSlider_pet_size
@onready var slider_text_size: HSlider = $Window_setting/Control/Window_setting/HSlider_text_size
@onready var slider_ui_size: HSlider = $Window_setting/Control/Window_setting/HSlider_ui_size
@onready var checkbox_startup: CheckBox = $Window_setting/Control/Window_setting/CheckBox_startup
@onready var button_timer_ok: Button = $Window_setting/Control/Window_time_setup/Button_timer_ok
@onready var button_timer_cancel: Button = $Window_setting/Control/Window_time_setup/Button_timer_cancel
@onready var timer_input: LineEdit = $Window_setting/Control/Window_time_setup/LineEdit_timer_input


func _ready() -> void:
	# Started first: the helper needs a moment to get ready before it can hide windows.
	taskbar_helper.start()
	_load_user_config()
	_setup_window()
	_setup_setting_window()
	_setup_notebook()
	_setup_tips()
	_load_config()
	# Load the saved note now, so saving on exit can never replace it with an empty editor.
	_load_note_text()
	translate_input.text = last_translate_query
	_apply_scale()
	_apply_popup_scale()
	_apply_text_size()
	_restore_saved_pet_position()
	_setup_system_tray()
	_connect_signals()
	anim_player.animation_started.connect(_on_animation_started)

	await get_tree().process_frame
	_update_mouse_mask()
	_restore_popups(true)
	# The pet lives in the system tray, not on the taskbar.
	taskbar_helper.hide_window(get_window())

	var now = Time.get_unix_time_from_system()
	last_mouse_move_time = now
	last_pet_time = now
	last_feed_time = now
	_update_status_frames()
	_enter_idle_state()
	_schedule_next_idle_variant()
	

func _load_user_config() -> void:
	user_config.load_file()
	var settings: Dictionary = user_config.settings
	pet_scale = user_config.number(settings, "pet_scale", pet_scale, slider_pet_size.min_value, slider_pet_size.max_value)
	window_scale = user_config.number(settings, "window_scale", window_scale, 0.1)
	clock_size = user_config.number(settings, "clock_size", clock_size, 0.1)
	startup_enabled = user_config.boolean(settings, "startup_enabled", startup_enabled)
	text_size = user_config.number(settings, "text_size", text_size, slider_text_size.min_value, slider_text_size.max_value)
	ui_size = user_config.number(settings, "ui_size", ui_size, slider_ui_size.min_value, slider_ui_size.max_value)
	tilt_deadzone = user_config.number(settings, "tilt_deadzone", tilt_deadzone, 0.0)
	tilt_fast_threshold = user_config.number(settings, "tilt_fast_threshold", tilt_fast_threshold, tilt_deadzone)
	# Status frames are supplied by the sprite sheet, so configured bounds must fit it.
	var last_status_frame = mini(status_mood.sprite_frames.get_frame_count(status_mood.animation), status_health.sprite_frames.get_frame_count(status_health.animation)) - 1
	stat_min = int(user_config.number(settings, "stat_min", stat_min, 0, last_status_frame))
	stat_max = int(user_config.number(settings, "stat_max", stat_max, stat_min, last_status_frame))
	stat_low_threshold = int(user_config.number(settings, "stat_low_threshold", stat_low_threshold, stat_min, stat_max))
	stat_decay_interval = user_config.number(settings, "stat_decay_interval_seconds", stat_decay_interval, 0.1)
	mood = int(user_config.number(settings, "initial_mood", mood, stat_min, stat_max))
	health = int(user_config.number(settings, "initial_health", health, stat_min, stat_max))
	note_window_gap = int(user_config.number(settings, "note_window_gap", note_window_gap))
	popup_snap_distance = int(user_config.number(settings, "popup_snap_distance", popup_snap_distance, 0.0))
	tip_window_offset = int(user_config.number(settings, "tip_window_offset", tip_window_offset))
	base_pet_window_size = user_config.size_value(settings, "pet_window_size", base_pet_window_size)
	base_timer_window_size = user_config.size_value(settings, "timer_window_size", base_timer_window_size)
	base_note_window_size = user_config.size_value(settings, "note_window_size", base_note_window_size)
	note_save_delay = user_config.number(settings, "note_save_delay_seconds", note_save_delay, 0.01)
	tips_show_time = user_config.number(settings, "tips_show_seconds", tips_show_time, 0.01)
	setting_window_leave_grace_seconds = user_config.number(settings, "setting_window_leave_grace_seconds", setting_window_leave_grace_seconds, 0.0)
	var idle_config: Dictionary = user_config.state("idle")
	idle_variant_wait = user_config.range_value(idle_config, "variant_wait_seconds", idle_variant_wait, 0.01)
	idle_variant_play = user_config.range_value(idle_config, "variant_play_seconds", idle_variant_play, 0.01)
	idle_sleep_delay = user_config.number(user_config.state("idle_nap"), "inactivity_seconds", idle_sleep_delay, 0.0)
	var sleep_config: Dictionary = user_config.state("sleep")
	sleep_time_windows = user_config.time_windows({"windows": [sleep_config.get("time_window", sleep_time_windows[0])]}, "windows", sleep_time_windows)
	dinner_time_windows = user_config.time_windows(user_config.state("dinner"), "time_windows", dinner_time_windows)

	idle_variants.clear()
	animation_face_anchors.clear()
	var animation_names = Array(anim_player.get_animation_list())
	animation_names.append_array(hand_sprite.sprite_frames.get_animation_names())
	for animation_name in animation_names:
		if animation_name == "RESET":
			continue
		var config: Dictionary = user_config.state(animation_name)
		if config.get("type", "") == "idle_variant" and user_config.boolean(config, "enabled", true):
			idle_variants.append(animation_name)
		var anchor_name = config.get("face_anchor", "face")
		var anchor: Node2D = face_marker
		if anchor_name is String and anchor_name != "face":
			var anchor_path = anchor_name
			if body_node.has_node(anchor_name + "_marker"):
				anchor_path = anchor_name + "_marker"
			var configured_anchor = body_node.get_node_or_null(anchor_path)
			if configured_anchor is Node2D and configured_anchor != face_sprite and not face_sprite.is_ancestor_of(configured_anchor):
				anchor = configured_anchor
			else:
				push_warning("Unknown face anchor '%s' for %s; using face." % [anchor_name, animation_name])
		animation_face_anchors[animation_name] = anchor
	# Missing or malformed animation settings keep the existing animation set.
	if not user_config.animations_valid:
		for animation_name in anim_player.get_animation_list():
			if animation_name.begins_with("idle_") and animation_name != "idle_nap" and not animation_name.ends_with("_enter"):
				idle_variants.append(animation_name)


func _on_animation_started(animation_name: StringName) -> void:
	if is_hand_interaction_playing:
		animation_name = hand_sprite.animation
	active_animation_config = user_config.state(animation_name)
	active_face_anchor = animation_face_anchors.get(animation_name, face_marker)
	_update_face()


func _update_face() -> void:
	var face_type = active_animation_config.get("face_type", "custom")
	face_sprite.visible = face_type != "none"
	if not face_sprite.visible:
		return
	if active_face_anchor == null or active_face_anchor == face_marker:
		face_sprite.position = Vector2.ZERO
	else:
		face_sprite.global_position = active_face_anchor.global_position
	if face_type == "neutral":
		face_sprite.frame = 0
	elif face_type == "blink":
		face_sprite.frame = mini(2, face_sprite.sprite_frames.get_frame_count(face_sprite.animation) - 1)


func _state_allows_interaction(key: String, fallback: bool = true) -> bool:
	if not user_config.boolean(user_config.state(anim_player.current_animation), key, fallback):
		return false
	return not is_hand_interaction_playing or user_config.boolean(user_config.state(hand_sprite.animation), key, true)


func _setup_window() -> void:
	var window = get_window()

	get_viewport().transparent_bg = true
	window.transparent = true
	window.borderless = true
	window.always_on_top = true
	window.unresizable = false

	window.size = Vector2i(Vector2(base_pet_window_size) * pet_scale)

	var usable_rect = DisplayServer.screen_get_usable_rect()
	var target_y = usable_rect.end.y - window.size.y
	window.position = Vector2i(usable_rect.end.x / 2, target_y)


func _setup_setting_window() -> void:
	setting_window.hide()
	setting_window.initial_position = Window.WINDOW_INITIAL_POSITION_ABSOLUTE
	setting_window.transparent_bg = true
	setting_window.transparent = true
	setting_window.borderless = true
	setting_window.always_on_top = true
	setting_window.unresizable = true
	timer_window.hide()
	timer_window.initial_position = Window.WINDOW_INITIAL_POSITION_ABSOLUTE
	timer_window.transparent_bg = true
	timer_window.transparent = true
	timer_window.borderless = true
	timer_window.always_on_top = true
	timer_window.unresizable = true
	timer_panel.show()
	button_clock.disabled = true
	note_window.hide()
	note_window.initial_position = Window.WINDOW_INITIAL_POSITION_ABSOLUTE
	note_window.transparent_bg = true
	note_window.transparent = true
	note_window.borderless = true
	note_window.always_on_top = true
	note_window.unresizable = true
	translate_window.hide()
	translate_window.initial_position = Window.WINDOW_INITIAL_POSITION_ABSOLUTE
	translate_window.transparent_bg = true
	translate_window.transparent = true
	translate_window.borderless = true
	translate_window.always_on_top = true
	translate_window.unresizable = true
	translate_input.set("keep_editing_on_text_submit", true)
	tip_window.hide()
	tip_window.initial_position = Window.WINDOW_INITIAL_POSITION_ABSOLUTE
	tip_window.transparent_bg = true
	tip_window.transparent = true
	tip_window.borderless = true
	tip_window.always_on_top = true
	tip_window.unresizable = true
	tip_input.editable = false
	_apply_window_scale()
	slider_pet_size.value = pet_scale
	slider_text_size.value = text_size
	slider_ui_size.value = ui_size
	_apply_text_size()
	checkbox_startup.button_pressed = startup_enabled
	hand_sprite.hide()
	clock_sprite.hide()
	timer_setup_panel.hide()
	settings_panel.hide()
	menu_panel.show()
	_update_setting_window_clip()
	_update_menu_buttons()


func _setup_notebook() -> void:
	DirAccess.make_dir_recursive_absolute(NOTEBOOK_DIR)
	if not FileAccess.file_exists(NOTEBOOK_PATH):
		var file = FileAccess.open(NOTEBOOK_PATH, FileAccess.WRITE)
		if file != null:
			file.store_string("")
	if not FileAccess.file_exists(CONFIG_PATH):
		var config_file = FileAccess.open(CONFIG_PATH, FileAccess.WRITE)
		if config_file != null:
			config_file.store_string(_config_text())

	note_save_timer = Timer.new()
	note_save_timer.one_shot = true
	note_save_timer.wait_time = note_save_delay
	add_child(note_save_timer)
	if not note_save_timer.timeout.is_connected(_save_note_text):
		note_save_timer.timeout.connect(_save_note_text)


func _setup_tips() -> void:
	_load_tips()

	tip_hide_timer = Timer.new()
	tip_hide_timer.one_shot = true
	tip_hide_timer.wait_time = tips_show_time
	add_child(tip_hide_timer)
	if not tip_hide_timer.timeout.is_connected(_hide_tip_window):
		tip_hide_timer.timeout.connect(_hide_tip_window)


func _load_config() -> void:
	if not FileAccess.file_exists(CONFIG_PATH):
		return

	var file = FileAccess.open(CONFIG_PATH, FileAccess.READ)
	if file == null:
		return

	_apply_config_text(file.get_as_text())
	_apply_startup_setting()


func _apply_config_text(text: String) -> void:
	var loaded_position_x = 0
	var loaded_position_y = 0
	var loaded_position_x_valid = false
	var loaded_position_y_valid = false
	var loaded_offsets: Dictionary = {}

	for raw_line in text.split("\n"):
		var line = raw_line.strip_edges()
		if line.is_empty():
			continue

		var parts = line.split("=", false, 1)
		if parts.size() != 2:
			continue

		if parts[0] == "text_size" and parts[1].is_valid_float():
			text_size = clampf(float(parts[1]), slider_text_size.min_value, slider_text_size.max_value)
			slider_text_size.value = text_size
		elif parts[0] == "ui_size" and parts[1].is_valid_float():
			ui_size = clampf(float(parts[1]), slider_ui_size.min_value, slider_ui_size.max_value)
			slider_ui_size.value = ui_size
		elif parts[0] == "pet_scale" and parts[1].is_valid_float():
			pet_scale = clampf(float(parts[1]), slider_pet_size.min_value, slider_pet_size.max_value)
			slider_pet_size.value = pet_scale
		elif parts[0] == "startup_enabled":
			startup_enabled = parts[1].to_lower() == "true"
			checkbox_startup.button_pressed = startup_enabled
		elif parts[0] == "pet_position_x" and parts[1].is_valid_int():
			loaded_position_x = int(parts[1])
			loaded_position_x_valid = true
		elif parts[0] == "pet_position_y" and parts[1].is_valid_int():
			loaded_position_y = int(parts[1])
			loaded_position_y_valid = true
		elif parts[0] == "note_open":
			note_remembered_open = parts[1].to_lower() == "true"
		elif parts[0] == "translate_open":
			translate_remembered_open = parts[1].to_lower() == "true"
		elif parts[0] == "translate_query":
			last_translate_query = parts[1].c_unescape()
		elif parts[0] == "timer_end_time" and parts[1].is_valid_float():
			timer_end_time = float(parts[1])
		elif parts[0].ends_with("_offset_x") or parts[0].ends_with("_offset_y"):
			var key := parts[0].trim_suffix("_offset_x").trim_suffix("_offset_y")
			if key in POPUP_KEYS and parts[1].is_valid_int():
				loaded_offsets[parts[0]] = int(parts[1])

	if loaded_position_x_valid and loaded_position_y_valid:
		has_saved_pet_position = true
		saved_pet_position = Vector2i(loaded_position_x, loaded_position_y)

	for key in POPUP_KEYS:
		if loaded_offsets.has(key + "_offset_x") and loaded_offsets.has(key + "_offset_y"):
			popup_offsets[key] = Vector2i(loaded_offsets[key + "_offset_x"], loaded_offsets[key + "_offset_y"])


func _save_config() -> void:
	_remember_popup_offsets()
	var file = FileAccess.open(CONFIG_PATH, FileAccess.WRITE)
	if file != null:
		file.store_string(_config_text())


func _config_text() -> String:
	var window = get_window()
	var lines := PackedStringArray([
		"pet_scale=%s" % str(pet_scale),
		"text_size=%s" % str(text_size),
		"ui_size=%s" % str(ui_size),
		"startup_enabled=%s" % str(startup_enabled),
		"pet_position_x=%s" % str(window.position.x),
		"pet_position_y=%s" % str(window.position.y),
		"note_open=%s" % str(note_remembered_open),
		"translate_open=%s" % str(translate_remembered_open),
		"translate_query=%s" % last_translate_query.c_escape(),
		"timer_end_time=%s" % str(timer_end_time),
	])
	for key in POPUP_KEYS:
		if popup_offsets.has(key):
			var offset: Vector2i = popup_offsets[key]
			lines.append("%s_offset_x=%s" % [key, str(offset.x)])
			lines.append("%s_offset_y=%s" % [key, str(offset.y)])
	return "\n".join(lines) + "\n"


func _get_popup_window(key: String) -> Window:
	match key:
		"timer":
			return timer_window
		"note":
			return note_window
		"translate":
			return translate_window
	return null


# Pop-ups follow the pet, so their placement is kept relative to the pet window.
func _remember_popup_offsets() -> void:
	if pet_hidden or not get_window().visible:
		return
	for key in POPUP_KEYS:
		var popup_window := _get_popup_window(key)
		if popup_window != null and popup_window.visible:
			popup_offsets[key] = popup_window.position - get_window().position


func _apply_scale(keep_center := false) -> void:
	$Milian.scale = Vector2(pet_scale, pet_scale)
	var window = get_window()
	var new_position = window.position
	var new_size = Vector2i(Vector2(base_pet_window_size) * pet_scale)
	if keep_center:
		# Grow/shrink around the pet's middle instead of its top-left corner.
		var center = Vector2(window.position) + Vector2(window.size) * 0.5
		new_position = Vector2i((center - Vector2(new_size) * 0.5).round())
	window.size = new_size
	window.position = _clamp_pet_position(new_position)


func _restore_saved_pet_position() -> void:
	if not has_saved_pet_position:
		return

	get_window().position = _clamp_pet_position(saved_pet_position)


func _clamp_pet_position(position: Vector2i) -> Vector2i:
	var usable_rect = DisplayServer.screen_get_usable_rect()
	var window = get_window()
	var max_x = max(usable_rect.position.x, usable_rect.end.x - window.size.x)
	var max_y = max(usable_rect.position.y, usable_rect.end.y - window.size.y)
	return Vector2i(
		clampi(position.x, usable_rect.position.x, max_x),
		clampi(position.y, usable_rect.position.y, max_y)
	)


func _apply_text_size() -> void:
	var size := int(text_size)
	tip_input.add_theme_font_size_override("font_size", size)
	note_input.add_theme_font_size_override("font_size", size)
	translate_input.add_theme_font_size_override("font_size", size)
	translate_result.add_theme_font_size_override("normal_font_size", size)
	# Keep the result text just below the search bar, whatever its height.
	translate_input.size.y = 0.0
	var result_style := translate_result.get_theme_stylebox("normal").duplicate() as StyleBox
	result_style.content_margin_top = translate_input.position.y + translate_input.get_combined_minimum_size().y + 6.0
	translate_result.add_theme_stylebox_override("normal", result_style)
	translate_result.add_theme_stylebox_override("focus", result_style)
	if not last_translate_query.is_empty():
		translate_result.text = word_lookup.format_entry(last_translate_query, size + 6)


func _on_slider_text_size_value_changed(value: float) -> void:
	text_size = value
	_apply_text_size()
	_save_config()


func _on_slider_ui_size_value_changed(value: float) -> void:
	var old_scale := _popup_scale()
	var open_windows: Array[Window] = []
	var old_rects: Array[Rect2i] = []
	for popup_window in [timer_window, note_window, translate_window]:
		if popup_window.visible:
			open_windows.append(popup_window)
			old_rects.append(Rect2i(popup_window.position, popup_window.size))

	ui_size = value
	_apply_popup_scale()

	if not open_windows.is_empty() and old_scale > 0.0:
		var new_sizes: Array[Vector2i] = []
		for popup_window in open_windows:
			new_sizes.append(popup_window.size)
		var new_positions := _scale_popup_layout(
			old_rects, new_sizes, _popup_scale() / old_scale,
			_get_pet_screen_rect(), _get_usable_screen_rect(), note_window_gap
		)
		for i in open_windows.size():
			open_windows[i].position = new_positions[i]
	_save_config()


# Repositions open pop-ups after they are resized by `factor`, keeping snapped ones snapped.
# Pop-ups that touch form a group; each group scales as one block around its point nearest
# the pet (so it grows away from the pet) and is then moved on screen as a whole.
func _scale_popup_layout(rects: Array[Rect2i], new_sizes: Array[Vector2i], factor: float, pet_rect: Rect2i, screen: Rect2i, gap: int) -> Array[Vector2i]:
	var positions: Array[Vector2i] = []
	for rect in rects:
		positions.append(rect.position)

	for group in _group_touching_rects(rects, gap):
		var bounds: Rect2i = rects[group[0]]
		for i in group:
			bounds = bounds.merge(rects[i])
		var pet_center := Vector2(pet_rect.get_center())
		var anchor := Vector2(
			clampf(pet_center.x, bounds.position.x, bounds.end.x),
			clampf(pet_center.y, bounds.position.y, bounds.end.y)
		)

		for i in group:
			positions[i] = Vector2i((anchor + (Vector2(rects[i].position) - anchor) * factor).round())

		# Sizes are whole pixels, so rounding can leave a 1px seam; close it against
		# the pop-ups already placed in the group (nearest the anchor first).
		var placed: Array[Rect2i] = []
		var order: Array = group.duplicate()
		order.sort_custom(func(a, b): return Vector2(positions[a]).distance_to(anchor) < Vector2(positions[b]).distance_to(anchor))
		for i in order:
			positions[i] = _snap_popup_position(Rect2i(positions[i], new_sizes[i]), placed, 2, gap)
			placed.append(Rect2i(positions[i], new_sizes[i]))

		# Keep the whole group on screen without pulling it apart.
		var new_bounds: Rect2i = placed[0]
		for rect in placed:
			new_bounds = new_bounds.merge(rect)
		var shift := _clamp_rect_to_screen(new_bounds, screen).position - new_bounds.position
		for i in group:
			positions[i] += shift
	return positions


# Indices of rects grouped by touching (edges within `gap` + 1px count as touching).
func _group_touching_rects(rects: Array[Rect2i], gap: int) -> Array:
	var groups: Array = []
	var assigned := {}
	for start in rects.size():
		if assigned.has(start):
			continue
		var group := [start]
		assigned[start] = true
		var next := 0
		while next < group.size():
			var current: Rect2i = rects[group[next]].grow(gap + 1)
			for other in rects.size():
				if not assigned.has(other) and current.intersects(rects[other]):
					assigned[other] = true
					group.append(other)
			next += 1
		groups.append(group)
	return groups


func _on_slider_pet_size_value_changed(value: float) -> void:
	pet_scale = value
	_apply_scale(true)
	_update_mouse_mask()
	_save_config()


func _on_checkbox_startup_toggled(toggled_on: bool) -> void:
	startup_enabled = toggled_on
	_save_config()
	_apply_startup_setting()


func _exit_tree() -> void:
	_save_config()
	_save_note_text()
	taskbar_helper.stop()


func _hide_from_taskbar_when_shown(child_window: Window) -> void:
	if child_window.visible:
		taskbar_helper.hide_window.call_deferred(child_window)

func _apply_window_scale() -> void:
	var scale_vec = Vector2(window_scale, window_scale)
	setting_ui.scale = scale_vec
	tip_panel.scale = scale_vec
	setting_window.size = Vector2i(Vector2(setting_ui.size) * window_scale)
	tip_window.size = Vector2i(Vector2(base_note_window_size) * window_scale)
	_apply_popup_scale()


# Sizes only the timer, note and translation pop-ups, so the UI size setting never touches the settings panel.
func _apply_popup_scale() -> void:
	var popup_scale := _popup_scale()
	var popup_scale_vec = Vector2(popup_scale, popup_scale)
	timer_panel.scale = popup_scale_vec
	note_panel.scale = popup_scale_vec
	translate_panel.scale = popup_scale_vec
	clock_sprite.scale = popup_scale_vec * clock_size

	timer_window.size = Vector2i(Vector2(base_timer_window_size) * popup_scale)
	note_window.size = Vector2i(Vector2(base_note_window_size) * popup_scale)
	translate_window.size = Vector2i(Vector2(base_translate_window_size) * popup_scale)
	_layout_popup_windows()
	clock_sprite.position = Vector2(timer_window.size) * 0.5


# Scale of the timer, note and translation pop-ups: the base window scale times the UI size setting.
func _popup_scale() -> float:
	return window_scale * ui_size


func _layout_popup_windows() -> void:
	var popup_scale := _popup_scale()
	var scale_vec = Vector2(popup_scale, popup_scale)
	var timer_background: Control = timer_panel.get_node("Panel")
	timer_background.scale = Vector2.ONE
	timer_background.size = Vector2(timer_window.size) / popup_scale
	button_clock.scale = Vector2.ONE
	button_clock.size = Vector2(timer_window.size)
	note_input.position = Vector2.ZERO
	note_input.size = Vector2(note_window.size) / popup_scale
	translate_result.position = Vector2.ZERO
	translate_result.size = Vector2(translate_window.size) / popup_scale
	translate_input.size.x = translate_result.size.x - 34.0
	for popup_window in [timer_window, note_window, translate_window]:
		var close_button: TextureButton = popup_window.get_node("Button_close")
		close_button.scale = scale_vec
		close_button.position = Vector2(popup_window.size.x - 24.0 * popup_scale, 4.0 * popup_scale)


func _connect_signals() -> void:
	if not button_close_timer.pressed.is_connected(_close_timer_window):
		button_close_timer.pressed.connect(_close_timer_window)
	if not button_close_note.pressed.is_connected(_hide_note_window):
		button_close_note.pressed.connect(_hide_note_window)
	if not timer_window.close_requested.is_connected(_close_timer_window):
		timer_window.close_requested.connect(_close_timer_window)
	if not note_window.close_requested.is_connected(_hide_note_window):
		note_window.close_requested.connect(_hide_note_window)
	if not button_close_translate.pressed.is_connected(_hide_translate_window):
		button_close_translate.pressed.connect(_hide_translate_window)
	if not translate_window.close_requested.is_connected(_hide_translate_window):
		translate_window.close_requested.connect(_hide_translate_window)
	if not button_translate.pressed.is_connected(_on_button_translate_pressed):
		button_translate.pressed.connect(_on_button_translate_pressed)
	if not translate_input.text_submitted.is_connected(_on_translate_submitted):
		translate_input.text_submitted.connect(_on_translate_submitted)
	for popup_window in [timer_window, note_window, translate_window, tip_window]:
		var on_visibility := _on_popup_visibility_changed.bind(popup_window)
		if not popup_window.visibility_changed.is_connected(on_visibility):
			popup_window.visibility_changed.connect(on_visibility)
	# Each show creates a new native window, which would get its own taskbar button.
	for child_window in [setting_window, timer_window, note_window, translate_window, tip_window]:
		var on_shown := _hide_from_taskbar_when_shown.bind(child_window)
		if not child_window.visibility_changed.is_connected(on_shown):
			child_window.visibility_changed.connect(on_shown)
	for popup_window in [timer_window, note_window, translate_window]:
		if not popup_window.size_changed.is_connected(_layout_popup_windows):
			popup_window.size_changed.connect(_layout_popup_windows)
		var on_drag_finished := _on_popup_drag_finished.bind(popup_window)
		if popup_window.has_signal("drag_finished") and not popup_window.is_connected("drag_finished", on_drag_finished):
			popup_window.connect("drag_finished", on_drag_finished)
	if not idle_variant_timer.timeout.is_connected(_on_timer_idle_variant_timeout):
		idle_variant_timer.timeout.connect(_on_timer_idle_variant_timeout)
	if not button_pet.pressed.is_connected(_on_button_pet_pressed):
		button_pet.pressed.connect(_on_button_pet_pressed)
	if not button_feed.pressed.is_connected(_on_button_feed_pressed):
		button_feed.pressed.connect(_on_button_feed_pressed)
	if not button_timer.pressed.is_connected(_on_button_timer_pressed):
		button_timer.pressed.connect(_on_button_timer_pressed)
	if not button_note.pressed.is_connected(_on_button_note_pressed):
		button_note.pressed.connect(_on_button_note_pressed)
	if not note_input.text_changed.is_connected(_on_note_input_text_changed):
		note_input.text_changed.connect(_on_note_input_text_changed)
	if not button_setting.pressed.is_connected(_on_button_setting_pressed):
		button_setting.pressed.connect(_on_button_setting_pressed)
	if not slider_text_size.value_changed.is_connected(_on_slider_text_size_value_changed):
		slider_text_size.value_changed.connect(_on_slider_text_size_value_changed)
	if not slider_ui_size.value_changed.is_connected(_on_slider_ui_size_value_changed):
		slider_ui_size.value_changed.connect(_on_slider_ui_size_value_changed)
	if not slider_pet_size.value_changed.is_connected(_on_slider_pet_size_value_changed):
		slider_pet_size.value_changed.connect(_on_slider_pet_size_value_changed)
	if not checkbox_startup.toggled.is_connected(_on_checkbox_startup_toggled):
		checkbox_startup.toggled.connect(_on_checkbox_startup_toggled)
	if not button_timer_ok.pressed.is_connected(_on_button_timer_ok_pressed):
		button_timer_ok.pressed.connect(_on_button_timer_ok_pressed)
	if not button_timer_cancel.pressed.is_connected(_on_button_timer_cancel_pressed):
		button_timer_cancel.pressed.connect(_on_button_timer_cancel_pressed)
	if not button_clock.pressed.is_connected(_on_button_clock_pressed):
		button_clock.pressed.connect(_on_button_clock_pressed)
	if not get_window().close_requested.is_connected(_on_main_window_close_requested):
		get_window().close_requested.connect(_on_main_window_close_requested)


func ANIMATION():
	pass


func _play_anim(name: String) -> void:
	if not anim_player.has_animation(name):
		return
	if anim_player.current_animation == name and anim_player.is_playing():
		return
	anim_player.play(name)


func _play_interaction_variant_anim(name: String) -> void:
	if is_sleeping:
		var sleep_name = name + "_sleep"
		if anim_player.has_animation(sleep_name):
			_play_anim(sleep_name)
			return
	if is_dinner_time:
		var dinner_name = name + "_dinner"
		if anim_player.has_animation(dinner_name):
			_play_anim(dinner_name)
			return

	_play_anim(name)


func _play_anim_with_transition(name: String) -> void:
	var enter_anim = name + "_enter"

	if anim_player.has_animation(enter_anim):
		anim_player.play(enter_anim)
		await anim_player.animation_finished

	if anim_player.has_animation(name):
		anim_player.play(name)


func UPDATE():
	pass


func _process(delta: float) -> void:
	_update_drag(delta)
	# Apply face overrides after AnimationPlayer has evaluated its authored tracks.
	_update_face.call_deferred()
	_update_hover_state()
	_update_sleep_state()
	_update_dinner_state()
	_update_stats_decay()
	_update_timer_countdown()
	_close_setting_window_if_mouse_left()
	_refresh_interactible()
	_update_mouse_mask()


func INTERACTION():
	pass


func _input(event) -> void:
	if event is InputEventMouseButton and event.pressed:
		if _is_mouse_on_any_popup():
			return

		if clock_sprite.visible and _is_mouse_on_clock():
			_dismiss_clock_alarm()
			return

		if setting_window.visible and (
			event.button_index == MOUSE_BUTTON_LEFT
			or event.button_index == MOUSE_BUTTON_RIGHT
		):
			_hide_setting_window()
			return

	if event is InputEventMouseMotion:
		_mark_mouse_active()
		_update_hover_state()

		if is_dragging:
			_move_drag_to_mouse()

	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			if _is_mouse_on_any_popup():
				return
			if _is_mouse_on_pet():
				_start_drag()
		else:
			if is_dragging:
				_stop_drag()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_MIDDLE and event.pressed:
		if _is_mouse_on_any_popup():
			return
		if _is_mouse_on_pet():
			_show_random_tip()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		if _is_mouse_on_any_popup():
			return
		if _is_mouse_on_pet():
			_show_setting_window_at_mouse()

func _update_hover_state() -> void:
	if is_dragging:
		return
	if not _state_allows_interaction("hover_interactable", not (is_dinner_time or is_idle_variant_playing or _is_feed_success_playing())):
		return

	var hover_now = _is_mouse_on_pet()

	if hover_now == is_hovering:
		return

	is_hovering = hover_now

	if is_sleeping or is_idle_napping:
		return

	if is_hovering:
		is_idle_variant_playing = false
		idle_variant_timer.stop()
		if _is_any_status_low():
			_enter_idle_state()
		else:
			_play_anim("hover")
	else:
		_enter_idle_state()
		_schedule_next_idle_variant()

func _update_drag_tilt() -> void:
	if not is_dragging or not drag_changes_animation:
		return

	if abs(drag_velocity_x) <= tilt_deadzone:
		_play_interaction_variant_anim("click")
		return

	if drag_velocity_x < 0.0:
		if abs(drag_velocity_x) >= tilt_fast_threshold:
			_play_interaction_variant_anim("tilt_left_fast")
		else:
			_play_interaction_variant_anim("tilt_left_slow")
	else:
		if abs(drag_velocity_x) >= tilt_fast_threshold:
			_play_interaction_variant_anim("tilt_right_fast")
		else:
			_play_interaction_variant_anim("tilt_right_slow")
			
func _is_mouse_on_pet() -> bool:
	var shape = collision_shape.shape
	if shape is RectangleShape2D:
		var mouse_pos = Vector2(DisplayServer.mouse_get_position()) - Vector2(DisplayServer.window_get_position())
		var local_mouse = collision_shape.global_transform.affine_inverse() * mouse_pos
		var half_size = shape.size * 0.5

		return (
			local_mouse.x >= -half_size.x
			and local_mouse.x <= half_size.x
			and local_mouse.y >= -half_size.y
			and local_mouse.y <= half_size.y
		)

	return false


func _is_mouse_on_any_popup() -> bool:
	return (
		_is_mouse_on_popup_window(timer_window)
		or _is_mouse_on_popup_window(note_window)
		or _is_mouse_on_popup_window(translate_window)
	)


func _is_mouse_on_popup_window(popup_window: Window) -> bool:
	if popup_window == null or not popup_window.visible:
		return false

	var mouse_screen = Vector2(DisplayServer.mouse_get_position())
	var popup_rect = Rect2(Vector2(popup_window.position), Vector2(popup_window.size))
	return popup_rect.has_point(mouse_screen)


func _is_mouse_on_setting_window() -> bool:
	if setting_window == null or not setting_window.visible:
		return false

	var active_panel := _get_active_setting_panel()
	if active_panel == null:
		return false

	var mouse_screen = Vector2(DisplayServer.mouse_get_position())
	var clip_rect := _get_setting_panel_clip_rect(active_panel)
	var popup_rect = Rect2(Vector2(setting_window.position) + clip_rect.position, clip_rect.size)
	return popup_rect.has_point(mouse_screen)


func _close_setting_window_if_mouse_left() -> void:
	if not setting_window.visible:
		return

	if Time.get_unix_time_from_system() - setting_window_open_time < setting_window_leave_grace_seconds:
		return

	if _is_mouse_on_setting_window():
		return

	_hide_setting_window()


# Limits the pet window's clickable (and, on Windows, drawn) area to the visible pet,
# so clicks on the transparent background reach whatever is behind the window.
func _update_mouse_mask() -> void:
	var points := PackedVector2Array()

	# The hit box is laid out in window pixels already (see _is_mouse_on_pet).
	var shape = collision_shape.shape
	if shape is RectangleShape2D:
		var half_size: Vector2 = shape.size * 0.5
		var xf: Transform2D = collision_shape.global_transform
		points.append(xf * Vector2(-half_size.x, -half_size.y))
		points.append(xf * Vector2(half_size.x, -half_size.y))
		points.append(xf * Vector2(half_size.x, half_size.y))
		points.append(xf * Vector2(-half_size.x, half_size.y))

	# Windows also stops drawing outside the region, so cover every opaque pixel shown.
	for sprite in [body_node, face_sprite, hand_sprite, status_mood, status_health]:
		_append_sprite_opaque_corners(sprite, points)

	var polygon := PackedVector2Array()
	if points.size() >= 3:
		polygon = Geometry2D.convex_hull(points)
		for i in polygon.size():
			polygon[i] = polygon[i].round()

	if polygon == last_mouse_mask:
		return
	last_mouse_mask = polygon
	DisplayServer.window_set_mouse_passthrough(polygon)


func _append_sprite_opaque_corners(sprite: AnimatedSprite2D, points: PackedVector2Array) -> void:
	if sprite == null or not sprite.is_visible_in_tree() or sprite.sprite_frames == null:
		return
	if not sprite.sprite_frames.has_animation(sprite.animation):
		return
	if sprite.frame >= sprite.sprite_frames.get_frame_count(sprite.animation):
		return
	var texture := sprite.sprite_frames.get_frame_texture(sprite.animation, sprite.frame)
	if texture == null:
		return

	var used := _get_texture_opaque_rect(texture)
	if used.size == Vector2.ZERO:
		return

	var frame_size := texture.get_size()
	if sprite.flip_h:
		used.position.x = frame_size.x - used.end.x
	if sprite.flip_v:
		used.position.y = frame_size.y - used.end.y
	var origin := sprite.offset
	if sprite.centered:
		origin -= (frame_size * 0.5).floor()
	used.position += origin

	var xf := sprite.get_global_transform_with_canvas()
	points.append(xf * used.position)
	points.append(xf * Vector2(used.end.x, used.position.y))
	points.append(xf * used.end)
	points.append(xf * Vector2(used.position.x, used.end.y))


func _get_texture_opaque_rect(texture: Texture2D) -> Rect2:
	var key := texture.get_instance_id()
	if opaque_rect_cache.has(key):
		return opaque_rect_cache[key]

	var rect := Rect2(Vector2.ZERO, texture.get_size())
	var image := texture.get_image()
	if image != null and not image.is_empty():
		if image.is_compressed():
			image.decompress()
		rect = Rect2(image.get_used_rect())
	opaque_rect_cache[key] = rect
	return rect


func _get_active_setting_panel() -> Node2D:
	if settings_panel.visible:
		return settings_panel
	if timer_setup_panel.visible:
		return timer_setup_panel
	if menu_panel.visible:
		return menu_panel
	return null


func _get_setting_panel_clip_rect(panel: Node2D) -> Rect2:
	var frame := panel.get_node_or_null("Panel") as Control
	if frame == null:
		return Rect2(Vector2.ZERO, Vector2(setting_window.size))

	return Rect2(
		(panel.position + frame.position) * window_scale,
		frame.size * window_scale
	)


func _update_setting_window_clip(keep_mouse_inside := false) -> void:
	if setting_window == null:
		return

	if not setting_window.visible:
		return

	var active_panel := _get_active_setting_panel()
	if active_panel == null:
		_clear_setting_window_mouse_passthrough()
		return

	var clip_rect := _get_setting_panel_clip_rect(active_panel)
	var clip_end := clip_rect.end.ceil()
	setting_window.size = Vector2i(
		max(1, int(clip_end.x)),
		max(1, int(clip_end.y))
	)
	if keep_mouse_inside:
		_nudge_setting_window_to_mouse()

	var polygon := PackedVector2Array([
		clip_rect.position,
		Vector2(clip_rect.end.x, clip_rect.position.y),
		clip_rect.end,
		Vector2(clip_rect.position.x, clip_rect.end.y),
	])
	DisplayServer.window_set_mouse_passthrough(polygon, setting_window.get_window_id())


func _nudge_setting_window_to_mouse() -> void:
	var mouse_screen = Vector2(DisplayServer.mouse_get_position())
	var position := Vector2(setting_window.position)
	var size := Vector2(setting_window.size)
	var next_position := position

	if mouse_screen.x < position.x:
		next_position.x = mouse_screen.x
	elif mouse_screen.x >= position.x + size.x:
		next_position.x = mouse_screen.x - size.x + 1.0

	if mouse_screen.y < position.y:
		next_position.y = mouse_screen.y
	elif mouse_screen.y >= position.y + size.y:
		next_position.y = mouse_screen.y - size.y + 1.0

	var usable_rect = DisplayServer.screen_get_usable_rect()
	next_position.x = clampf(
		next_position.x,
		float(usable_rect.position.x),
		float(max(usable_rect.position.x, usable_rect.end.x - setting_window.size.x))
	)
	next_position.y = clampf(
		next_position.y,
		float(usable_rect.position.y),
		float(max(usable_rect.position.y, usable_rect.end.y - setting_window.size.y))
	)

	setting_window.position = Vector2i(next_position.round())


func _clear_setting_window_mouse_passthrough() -> void:
	DisplayServer.window_set_mouse_passthrough(PackedVector2Array(), setting_window.get_window_id())


func _hide_setting_window() -> void:
	if setting_window.visible:
		_clear_setting_window_mouse_passthrough()
	setting_window.hide()


func _show_setting_window_at_mouse() -> void:
	var usable_rect = DisplayServer.screen_get_usable_rect()
	var mouse_screen = Vector2(DisplayServer.mouse_get_position())
	menu_panel.show()
	timer_setup_panel.hide()
	settings_panel.hide()
	setting_window_open_time = Time.get_unix_time_from_system()
	setting_window.show()
	_update_setting_window_clip()
	var popup_size = setting_window.size
	var max_x = max(usable_rect.position.x, usable_rect.end.x - popup_size.x)
	var max_y = max(usable_rect.position.y, usable_rect.end.y - popup_size.y)

	var clamped_x = clampi(
		int(round(mouse_screen.x)),
		usable_rect.position.x,
		max_x
	)
	var clamped_y = clampi(
		int(round(mouse_screen.y)),
		usable_rect.position.y,
		max_y
	)

	setting_window.position = Vector2i(clamped_x, clamped_y)
	_update_setting_window_clip()


func _refresh_interactible() -> void:
	var next_interactible = not is_sleeping \
		and not is_idle_napping \
		and not is_dragging \
		and not is_hand_interaction_playing \
		and not _is_feed_success_playing() \
		and anim_player.current_animation != "click"

	if next_interactible == is_interactible:
		return

	is_interactible = next_interactible
	_update_menu_buttons()


func _update_menu_buttons() -> void:
	if not is_interactible:
		button_pet.disabled = true
		button_feed.disabled = true
		return

	if is_hand_interaction_playing:
		button_pet.disabled = hand_sprite.animation == "feed_ignore"
		button_feed.disabled = hand_sprite.animation == "pet"
		return

	button_pet.disabled = not is_interactible
	button_feed.disabled = not is_interactible


func _on_button_pet_pressed() -> void:
	if not is_interactible:
		return

	menu_panel.hide()
	_hide_setting_window()
	_play_hand_interaction("pet", button_feed)


func _on_button_feed_pressed() -> void:
	if not is_interactible:
		return

	menu_panel.hide()
	_hide_setting_window()

	if is_idle_variant_playing or is_dinner_time:
		_play_hand_interaction("feed_ignore", button_pet)
		return

	_play_feed_success()


func _on_button_setting_pressed() -> void:
	menu_panel.hide()
	timer_setup_panel.hide()
	settings_panel.show()
	setting_window_open_time = Time.get_unix_time_from_system()
	_update_setting_window_clip(true)


func _on_button_timer_pressed() -> void:
	menu_panel.hide()
	settings_panel.hide()
	timer_setup_panel.show()
	setting_window_open_time = Time.get_unix_time_from_system()
	_update_setting_window_clip(true)
	_grab_focus_next_frame(timer_input, true)


func _on_button_note_pressed() -> void:
	if note_window.visible:
		_hide_note_window()
		return

	_hide_setting_window()
	_position_note_window()
	_load_note_text()
	note_window.show()
	note_remembered_open = true
	_save_config()
	_grab_focus_next_frame(note_input)


func _on_button_translate_pressed() -> void:
	if translate_window.visible:
		_hide_translate_window()
		return

	_hide_setting_window()
	_position_translate_window()
	translate_window.show()
	translate_remembered_open = true
	_save_config()
	_grab_focus_next_frame(translate_input, true)


func _on_translate_submitted(text: String) -> void:
	last_translate_query = text
	translate_result.text = word_lookup.format_entry(text, int(text_size) + 6)
	translate_result.scroll_to_line(0)
	translate_input.select_all()
	_record_searched_word(text)
	_save_config()


# Adds a looked-up word to the word list. Only words the dictionary knows are kept
# (no typos), as the dictionary spells them, and each word only once.
func _record_searched_word(query: String) -> void:
	var fields := word_lookup.lookup(query)
	if fields.is_empty():
		return
	var word := fields[0].strip_edges()
	if word.is_empty():
		return

	var existing := ""
	if FileAccess.file_exists(words_path):
		existing = FileAccess.get_file_as_string(words_path)
		for line in existing.split("\n"):
			if line.strip_edges().to_lower() == word.to_lower():
				return

	DirAccess.make_dir_recursive_absolute(words_path.get_base_dir())
	var file := FileAccess.open(words_path, FileAccess.READ_WRITE if FileAccess.file_exists(words_path) else FileAccess.WRITE)
	if file == null:
		return
	file.seek_end()
	if not existing.is_empty() and not existing.ends_with("\n"):
		file.store_string("\n")
	file.store_string(word + "\n")


func _hide_translate_window() -> void:
	_remember_popup_offsets()
	translate_window.hide()
	translate_remembered_open = false
	_save_config()


func _on_note_input_text_changed() -> void:
	if note_save_timer != null:
		note_save_timer.start()


func _save_note_text() -> void:
	var file = FileAccess.open(NOTEBOOK_PATH, FileAccess.WRITE)
	if file != null:
		file.store_string(note_input.text)


func _load_note_text() -> void:
	if not FileAccess.file_exists(NOTEBOOK_PATH):
		note_input.text = ""
		return

	var file = FileAccess.open(NOTEBOOK_PATH, FileAccess.READ)
	if file == null:
		return

	note_input.text = file.get_as_text()


func _hide_note_window() -> void:
	if note_save_timer != null:
		note_save_timer.stop()
	_save_note_text()
	_remember_popup_offsets()
	note_window.hide()
	note_remembered_open = false
	_save_config()


func _show_random_tip() -> void:
	if tip_lines.is_empty():
		_load_tips()

	var tip_text = "No tips available."
	if not tip_lines.is_empty():
		tip_text = tip_lines[randi() % tip_lines.size()]

	tip_input.text = tip_text
	if not tip_window.visible:
		_position_tip_window()
	tip_window.show()
	tip_hide_timer.start(tips_show_time)


func _hide_tip_window() -> void:
	tip_window.hide()


func _load_tips() -> void:
	tip_lines = []

	if not FileAccess.file_exists(TIPS_PATH):
		return

	var file = FileAccess.open(TIPS_PATH, FileAccess.READ)
	if file == null:
		return

	var text = file.get_as_text()
	tip_lines = _parse_tip_lines(text)


func _parse_tip_lines(text: String) -> Array[String]:
	var lines: Array[String] = []

	for raw_line in text.split("\n"):
		var line = raw_line.strip_edges()
		if line.is_empty():
			continue
		if line.begins_with("#"):
			continue
		lines.append(line)

	return lines


func _setup_system_tray() -> void:
	if OS.get_name() != "Windows" and OS.get_name() != "macOS":
		return

	tray_menu = PopupMenu.new()
	tray_menu.name = "TrayMenu"
	tray_menu.add_item("Show/Hide Pet", TRAY_MENU_ID_TOGGLE_VISIBILITY)
	tray_menu.add_item("Show/Hide Text Windows", TRAY_MENU_ID_TOGGLE_TEXT_WINDOWS)
	tray_menu.add_separator()
	tray_menu.add_item("Quit", TRAY_MENU_ID_QUIT)
	add_child(tray_menu)
	if not tray_menu.id_pressed.is_connected(_on_tray_menu_id_pressed):
		tray_menu.id_pressed.connect(_on_tray_menu_id_pressed)

	tray_indicator = StatusIndicator.new()
	tray_indicator.name = "TrayIndicator"
	var tray_icon = load("res://ui/project_icon_16x.png")
	if tray_icon is Texture2D:
		tray_indicator.icon = tray_icon
	tray_indicator.tooltip = "ML Desk"
	tray_indicator.visible = true
	add_child(tray_indicator)
	tray_indicator.menu = tray_indicator.get_path_to(tray_menu)


func _on_tray_menu_id_pressed(id: int) -> void:
	match id:
		TRAY_MENU_ID_TOGGLE_VISIBILITY:
			if pet_hidden:
				_show_from_tray()
			else:
				_hide_to_tray()
		TRAY_MENU_ID_TOGGLE_TEXT_WINDOWS:
			_toggle_text_windows()
		TRAY_MENU_ID_QUIT:
			_save_config()
			get_tree().quit()


func _on_main_window_close_requested() -> void:
	_hide_to_tray()


func _hide_to_tray() -> void:
	if is_dragging:
		_stop_drag()
	_save_config()
	pet_hidden = true
	_set_pet_window_shown(false)
	_hide_setting_window()
	timer_window.hide()
	note_window.hide()
	translate_window.hide()
	tip_window.hide()
	hidden_text_windows.clear()
	_update_tray_menu_items()


func _show_from_tray() -> void:
	pet_hidden = false
	_set_pet_window_shown(true)
	_restore_popups()
	taskbar_helper.hide_window(get_window())
	_update_tray_menu_items()


# Hides the open text windows (timer, note, translation, tip) or brings back the ones it hid.
# They still count as open, so closing them this way does not change what is remembered.
func _toggle_text_windows() -> void:
	if pet_hidden:
		return
	var open_windows: Array[Window] = []
	for text_window in _text_windows():
		if text_window.visible:
			open_windows.append(text_window)

	if not open_windows.is_empty():
		_remember_popup_offsets()
		if note_window.visible:
			_save_note_text()
		for text_window in open_windows:
			text_window.hide()
			# The tip closes itself after a few seconds, so it is not brought back.
			if text_window != tip_window and not hidden_text_windows.has(text_window):
				hidden_text_windows.append(text_window)
		_save_config()
		return

	if hidden_text_windows.is_empty():
		# Nothing hidden by this toggle: reopen what the user last left open.
		_restore_popups()
		return
	for text_window in hidden_text_windows.duplicate():
		text_window.show()
	hidden_text_windows.clear()


func _text_windows() -> Array[Window]:
	return [timer_window, note_window, translate_window, tip_window]


func _update_tray_menu_items() -> void:
	if tray_menu == null:
		return
	var index := tray_menu.get_item_index(TRAY_MENU_ID_TOGGLE_TEXT_WINDOWS)
	if index != -1:
		tray_menu.set_item_disabled(index, pet_hidden)


# Godot ignores hide() on its main window (it stays on screen and still reports itself as
# visible), so on Windows the taskbar helper hides and shows the pet window itself.
func _set_pet_window_shown(shown: bool) -> void:
	if taskbar_helper.is_running():
		taskbar_helper.set_window_shown(get_window(), shown)
	elif shown:
		get_window().show()
		DisplayServer.window_move_to_foreground()
	else:
		get_window().hide()


# Reopens the pop-ups the user left open, at their remembered spot next to the pet.
func _restore_popups(at_startup := false) -> void:
	if timer_end_time > 0.0 and not timer_window.visible:
		if at_startup and timer_end_time <= Time.get_unix_time_from_system():
			# The timer ran out while the app was closed: nothing left to show.
			timer_end_time = 0.0
		else:
			# From the tray, an expired timer still rings as soon as the countdown updates.
			_place_remembered_popup("timer")
			_show_timer_countdown()
	if note_remembered_open and not note_window.visible:
		_load_note_text()
		_place_remembered_popup("note")
		note_window.show()
	if translate_remembered_open and not translate_window.visible:
		_place_remembered_popup("translate")
		translate_window.show()


func _place_remembered_popup(key: String) -> void:
	var popup_window := _get_popup_window(key)
	if not popup_offsets.has(key):
		_place_popup(popup_window)
		return
	var rect := Rect2i(get_window().position + popup_offsets[key], popup_window.size)
	popup_window.position = _clamp_rect_to_screen(rect, _get_usable_screen_rect()).position




func _grab_focus_next_frame(control: Control, select_all: bool = false) -> void:
	_grab_focus_next_frame_impl.call_deferred(control, select_all)


func _grab_focus_next_frame_impl(control: Control, select_all: bool = false) -> void:
	await get_tree().process_frame
	if control == null or not is_instance_valid(control):
		return
	if not control.is_visible_in_tree():
		return

	control.grab_focus()
	if select_all and control is LineEdit:
		(control as LineEdit).select_all()


func _apply_startup_setting() -> void:
	var startup_entry_path = _get_startup_entry_path()
	if startup_entry_path.is_empty():
		return

	if startup_enabled:
		_write_startup_entry(startup_entry_path)
	else:
		_remove_startup_entry(startup_entry_path)


func _get_startup_entry_path() -> String:
	var appdata = OS.get_environment("APPDATA")
	if appdata.is_empty():
		return ""

	return appdata.path_join("Microsoft\\Windows\\Start Menu\\Programs\\Startup").path_join(STARTUP_ENTRY_NAME)


func _write_startup_entry(startup_entry_path: String) -> void:
	var executable_path = OS.get_executable_path()
	if executable_path.is_empty():
		return

	var launcher_contents = "@echo off\r\nstart \"\" \"%s\"\r\n" % executable_path
	var existing_contents = ""
	if FileAccess.file_exists(startup_entry_path):
		var existing_file = FileAccess.open(startup_entry_path, FileAccess.READ)
		if existing_file != null:
			existing_contents = existing_file.get_as_text()

	if existing_contents == launcher_contents:
		return

	var launcher_file = FileAccess.open(startup_entry_path, FileAccess.WRITE)
	if launcher_file != null:
		launcher_file.store_string(launcher_contents)


func _remove_startup_entry(startup_entry_path: String) -> void:
	if FileAccess.file_exists(startup_entry_path):
		DirAccess.remove_absolute(startup_entry_path)


func _on_button_timer_ok_pressed() -> void:
	var minutes_text = timer_input.text.strip_edges()
	if minutes_text.is_empty():
		return

	if not minutes_text.is_valid_int():
		return

	var minutes = int(minutes_text)
	if minutes <= 0:
		return

	timer_end_time = Time.get_unix_time_from_system() + minutes * 60.0
	menu_panel.hide()
	settings_panel.hide()
	timer_setup_panel.hide()
	_hide_setting_window()
	if not timer_window.visible:
		_position_timer_window()
	_show_timer_countdown()
	_save_config()


# Shows the countdown for the current timer_end_time (used when starting and restoring a timer).
func _show_timer_countdown() -> void:
	timer_seconds_remaining = maxi(0, int(ceil(timer_end_time - Time.get_unix_time_from_system())))
	timer_panel.show()
	button_clock.disabled = true
	clock_sprite.hide()
	clock_sprite.stop()
	timer_window.show()
	_update_timer_label()


func _on_button_timer_cancel_pressed() -> void:
	timer_setup_panel.hide()
	settings_panel.hide()
	menu_panel.show()
	setting_window_open_time = Time.get_unix_time_from_system()
	_update_setting_window_clip(true)


func _on_button_clock_pressed() -> void:
	if button_clock.disabled:
		return

	_dismiss_clock_alarm()


func _play_hand_interaction(animation_name: String, blocked_button: Button) -> void:
	if is_hand_interaction_playing:
		return

	is_hand_interaction_playing = true
	_refresh_interactible()
	blocked_button.disabled = true
	hand_sprite.animation = animation_name
	_on_animation_started(anim_player.current_animation)
	hand_sprite.frame = 0
	hand_sprite.show()
	hand_sprite.play(animation_name)
	_update_menu_buttons()
	_finish_hand_interaction.call_deferred(animation_name, blocked_button)


func _play_feed_success() -> void:
	if not anim_player.has_animation("feed_success"):
		return

	low_health_acknowledged = true
	_play_anim("feed_success")
	_refresh_interactible()
	_finish_feed_success.call_deferred()


func _finish_feed_success() -> void:
	await anim_player.animation_finished

	if _is_feed_success_playing():
		return

	_refresh_interactible()

	if not is_sleeping:
		_change_health(int(user_config.number(user_config.state("feed_success"), "health_gain", 3, 0)))
		last_feed_time = Time.get_unix_time_from_system()

	if is_dragging:
		return
	if is_sleeping:
		_enter_night_sleep_state()
		return
	if is_idle_napping:
		_enter_idle_nap_state()
		return

	is_hovering = false
	_enter_idle_state()
	_update_hover_state()
	_schedule_next_idle_variant()


func _finish_hand_interaction(animation_name: String, blocked_button: Button) -> void:
	await get_tree().create_timer(_get_hand_animation_duration(animation_name)).timeout

	hand_sprite.stop()
	hand_sprite.hide()
	is_hand_interaction_playing = false
	_on_animation_started(anim_player.current_animation)
	blocked_button.disabled = false
	if animation_name == "pet" and not is_sleeping:
		_change_mood(int(user_config.number(user_config.state("pet"), "mood_gain", 3, 0)))
		low_mood_acknowledged = true
		last_pet_time = Time.get_unix_time_from_system()
	_refresh_interactible()
	_refresh_base_anim_state()


func _get_hand_animation_duration(animation_name: String) -> float:
	var frames = hand_sprite.sprite_frames.get_frame_count(animation_name)
	var speed = hand_sprite.sprite_frames.get_animation_speed(animation_name)

	if speed <= 0.0:
		return 0.0

	return float(frames) / speed


func _update_stats_decay() -> void:
	if is_sleeping:
		return

	var now = Time.get_unix_time_from_system()

	while mood > stat_min and now - last_pet_time >= stat_decay_interval:
		last_pet_time += stat_decay_interval
		_change_mood(-1)

	while health > stat_min and now - last_feed_time >= stat_decay_interval:
		last_feed_time += stat_decay_interval
		_change_health(-1)


func _change_mood(amount: int, allow_while_sleeping: bool = false) -> void:
	if is_sleeping and not allow_while_sleeping:
		return

	var next_value = clampi(mood + amount, stat_min, stat_max)
	if next_value == mood:
		return

	if next_value < stat_low_threshold and next_value < mood:
		low_mood_acknowledged = false
	elif next_value >= stat_low_threshold:
		low_mood_acknowledged = false

	mood = next_value
	_update_status_frames()
	_refresh_base_anim_state()


func _change_health(amount: int, allow_while_sleeping: bool = false) -> void:
	if is_sleeping and not allow_while_sleeping:
		return

	var next_value = clampi(health + amount, stat_min, stat_max)
	if next_value == health:
		return

	if next_value < stat_low_threshold and next_value < health:
		low_health_acknowledged = false
	elif next_value >= stat_low_threshold:
		low_health_acknowledged = false

	health = next_value
	_update_status_frames()
	_refresh_base_anim_state()


func _set_mood(value: int, allow_while_sleeping: bool = false) -> void:
	if is_sleeping and not allow_while_sleeping:
		return

	var next_value = clampi(value, stat_min, stat_max)
	if next_value == mood:
		return

	if next_value < stat_low_threshold and next_value < mood:
		low_mood_acknowledged = false
	elif next_value >= stat_low_threshold:
		low_mood_acknowledged = false

	mood = next_value
	_update_status_frames()
	_refresh_base_anim_state()


func _set_health(value: int, allow_while_sleeping: bool = false) -> void:
	if is_sleeping and not allow_while_sleeping:
		return

	var next_value = clampi(value, stat_min, stat_max)
	if next_value == health:
		return

	if next_value < stat_low_threshold and next_value < health:
		low_health_acknowledged = false
	elif next_value >= stat_low_threshold:
		low_health_acknowledged = false

	health = next_value
	_update_status_frames()
	_refresh_base_anim_state()


func _update_status_frames() -> void:
	status_mood.frame = mood
	status_health.frame = health


func _update_timer_countdown() -> void:
	# A timer hidden with "Show/Hide Text Windows" comes back when it is time to ring.
	if hidden_text_windows.has(timer_window) and not pet_hidden and timer_end_time > 0.0 \
			and Time.get_unix_time_from_system() >= timer_end_time:
		timer_window.show()
	if not timer_window.visible or not timer_panel.visible or timer_end_time <= 0.0:
		return

	timer_seconds_remaining = maxi(0, int(ceil(timer_end_time - Time.get_unix_time_from_system())))
	_update_timer_label()

	if timer_seconds_remaining == 0:
		_finish_timer()


func _update_timer_label() -> void:
	var minutes = timer_seconds_remaining / 60
	var seconds = timer_seconds_remaining % 60
	timer_label.text = "%02d:%02d" % [minutes, seconds]


func _position_timer_window() -> void:
	_place_popup(timer_window)


func _position_note_window() -> void:
	_place_popup(note_window)


func _position_translate_window() -> void:
	_place_popup(translate_window)


func _position_tip_window() -> void:
	tip_window.position = _find_tip_position(tip_window.size, _get_pet_screen_rect(), _get_usable_screen_rect(), note_window_gap, tip_window_offset)


# The tip is the pet "speaking", so it always sits centred above the pet, moved down by
# `lower_by` pixels. Near the top of the screen it stays on screen and covers part of the
# pet rather than moving elsewhere.
func _find_tip_position(tip_size: Vector2i, pet_rect: Rect2i, screen: Rect2i, gap: int, lower_by: int = 0) -> Vector2i:
	var above := Rect2i(
		pet_rect.position.x + (pet_rect.size.x - tip_size.x) / 2,
		pet_rect.position.y - tip_size.y - gap + lower_by,
		tip_size.x,
		tip_size.y
	)
	return _clamp_rect_to_screen(above, screen).position


# Places a popup next to the newest open popup (or the pet when none fits),
# fully on screen and without covering the pet or any other open popup.
func _place_popup(popup_window: Window) -> void:
	var open_rects: Array[Rect2i] = []
	for other in popup_open_order:
		if other != popup_window and other.visible:
			open_rects.append(Rect2i(other.position, other.size))
	popup_window.position = _find_popup_position(
		popup_window.size,
		_get_pet_screen_rect(),
		open_rects,
		DisplayServer.screen_get_usable_rect(),
		note_window_gap
	)


# open_rects are ordered oldest to newest. Tries above, below, left, right of
# each open popup (newest first), then of the pet.
func _find_popup_position(popup_size: Vector2i, pet_rect: Rect2i, open_rects: Array[Rect2i], screen: Rect2i, gap: int) -> Vector2i:
	var blockers: Array[Rect2i] = [pet_rect]
	blockers.append_array(open_rects)
	var anchors: Array[Rect2i] = open_rects.duplicate()
	anchors.reverse()
	anchors.append(pet_rect)

	for anchor in anchors:
		for candidate in _get_popup_candidates(popup_size, anchor, screen, gap):
			if _is_popup_spot_free(candidate, screen, blockers):
				return candidate.position

	# No free spot: fall back to above the pet, kept on screen.
	return _clamp_rect_to_screen(_get_popup_candidates(popup_size, pet_rect, screen, gap)[0], screen).position


func _get_popup_candidates(popup_size: Vector2i, anchor: Rect2i, screen: Rect2i, gap: int) -> Array[Rect2i]:
	var center_x := anchor.position.x + (anchor.size.x - popup_size.x) / 2
	var center_y := anchor.position.y + (anchor.size.y - popup_size.y) / 2
	var spots: Array[Rect2i] = [
		Rect2i(center_x, anchor.position.y - popup_size.y - gap, popup_size.x, popup_size.y),
		Rect2i(center_x, anchor.end.y + gap, popup_size.x, popup_size.y),
		Rect2i(anchor.position.x - popup_size.x - gap, center_y, popup_size.x, popup_size.y),
		Rect2i(anchor.end.x + gap, center_y, popup_size.x, popup_size.y),
	]
	# Slide along the anchor's side to stay on screen (x for above/below, y for left/right).
	for i in spots.size():
		var spot := spots[i]
		if i < 2:
			spot.position.x = clampi(spot.position.x, screen.position.x, maxi(screen.position.x, screen.end.x - spot.size.x))
		else:
			spot.position.y = clampi(spot.position.y, screen.position.y, maxi(screen.position.y, screen.end.y - spot.size.y))
		spots[i] = spot
	return spots


func _is_popup_spot_free(spot: Rect2i, screen: Rect2i, blockers: Array[Rect2i]) -> bool:
	if not screen.encloses(spot):
		return false
	for blocker in blockers:
		if spot.intersects(blocker):
			return false
	return true


func _on_popup_drag_finished(popup_window: Window) -> void:
	var others: Array[Rect2i] = []
	for other in [timer_window, note_window, translate_window]:
		if other != popup_window and other.visible:
			others.append(Rect2i(other.position, other.size))
	var rect := Rect2i(popup_window.position, popup_window.size)
	rect.position = _snap_popup_position(rect, others, popup_snap_distance, note_window_gap)
	popup_window.position = _clamp_rect_to_screen(rect, _get_usable_screen_rect()).position
	_save_config()


# Snaps a released pop-up to nearby pop-ups: an edge within `distance` of another
# pop-up's facing edge sits flush against it (plus `gap`), and matching edges line up.
# Each axis snaps on its own, to the closest candidate.
func _snap_popup_position(rect: Rect2i, others: Array[Rect2i], distance: int, gap: int) -> Vector2i:
	var best_x := _closest_snap(rect, others, distance, gap, true)
	var best_y := _closest_snap(rect, others, distance, gap, false)
	return rect.position + Vector2i(best_x, best_y)


func _closest_snap(rect: Rect2i, others: Array[Rect2i], distance: int, gap: int, horizontal: bool) -> int:
	if distance <= 0:
		return 0
	var best_shift := 0
	var best_distance := distance + 1
	for other in others:
		# Only snap along one axis to pop-ups that are near on the other axis.
		var near := (
			rect.position.y <= other.end.y + distance and other.position.y <= rect.end.y + distance
		) if horizontal else (
			rect.position.x <= other.end.x + distance and other.position.x <= rect.end.x + distance
		)
		if not near:
			continue
		var start := rect.position.x if horizontal else rect.position.y
		var end := rect.end.x if horizontal else rect.end.y
		var other_start := other.position.x if horizontal else other.position.y
		var other_end := other.end.x if horizontal else other.end.y
		var shifts := [
			other_end + gap - start,   # sit after the other pop-up
			other_start - gap - end,   # sit before the other pop-up
			other_start - start,       # line up the starting edges
			other_end - end,           # line up the ending edges
		]
		for shift in shifts:
			if absi(shift) < best_distance:
				best_distance = absi(shift)
				best_shift = shift
	return best_shift


func _get_usable_screen_rect() -> Rect2i:
	return DisplayServer.screen_get_usable_rect()


func _clamp_rect_to_screen(rect: Rect2i, screen: Rect2i) -> Rect2i:
	rect.position.x = clampi(rect.position.x, screen.position.x, maxi(screen.position.x, screen.end.x - rect.size.x))
	rect.position.y = clampi(rect.position.y, screen.position.y, maxi(screen.position.y, screen.end.y - rect.size.y))
	return rect


# The pet's visible body on screen (its collision box), or the whole pet window.
func _get_pet_screen_rect() -> Rect2i:
	var window := get_window()
	var shape = collision_shape.shape if collision_shape != null else null
	if shape is RectangleShape2D:
		var half_size: Vector2 = shape.size * 0.5
		var xf: Transform2D = collision_shape.global_transform
		var bounds := Rect2(xf * -half_size, Vector2.ZERO).expand(xf * half_size)
		bounds = bounds.expand(xf * Vector2(half_size.x, -half_size.y)).expand(xf * Vector2(-half_size.x, half_size.y))
		return Rect2i(Vector2i(bounds.position.floor()) + window.position, Vector2i(bounds.size.ceil()))
	return Rect2i(window.position, window.size)


func _on_popup_visibility_changed(popup_window: Window) -> void:
	popup_open_order.erase(popup_window)
	if popup_window.visible:
		popup_open_order.append(popup_window)
		# Reopened some other way: "Show/Hide Text Windows" no longer owns it.
		hidden_text_windows.erase(popup_window)


func _finish_timer() -> void:
	timer_end_time = 0.0
	timer_seconds_remaining = 0
	_update_timer_label()
	_position_clock_over_pet()
	timer_panel.hide()
	button_clock.disabled = false
	clock_sprite.show()
	clock_sprite.play("timeup")
	_update_mouse_mask()
	_save_config()


func _dismiss_clock_alarm() -> void:
	_close_timer_window()


func _close_timer_window() -> void:
	_remember_popup_offsets()
	timer_end_time = 0.0
	timer_seconds_remaining = 0
	_update_timer_label()
	button_clock.disabled = true
	clock_sprite.hide()
	clock_sprite.stop()
	clock_sprite.frame = 0
	timer_window.hide()
	_save_config()


func _position_clock_over_pet() -> void:
	if not timer_window.visible:
		_position_timer_window()
	clock_sprite.position = Vector2(timer_window.size.x * 0.5, timer_window.size.y * 0.5)


func _is_mouse_on_clock() -> bool:
	if not clock_sprite.visible:
		return false

	var clock_texture = clock_sprite.sprite_frames.get_frame_texture(
		clock_sprite.animation,
		clock_sprite.frame
	)
	var clock_frame_size = clock_texture.get_size() * clock_sprite.scale
	var local_mouse = clock_sprite.to_local(get_global_mouse_position())
	var half_size = clock_frame_size * 0.5

	return (
		local_mouse.x >= -half_size.x
		and local_mouse.x <= half_size.x
		and local_mouse.y >= -half_size.y
		and local_mouse.y <= half_size.y
	)


func _start_drag() -> void:
	# Mouse actions always work; this flag only controls the drag's visual reaction.
	drag_changes_animation = _state_allows_interaction("click_interactable", not is_idle_variant_playing)
	drag_idle_timer_was_paused = idle_variant_timer.paused
	is_dragging = true
	drag_velocity_x = 0.0
	last_mouse_global = Vector2(DisplayServer.mouse_get_position())
	_mark_mouse_active()
	if drag_changes_animation:
		is_hovering = true
		is_idle_variant_playing = false
		idle_variant_timer.stop()
		_play_interaction_variant_anim("click")
	else:
		# Keep the existing animation and resume its remaining duration after dragging.
		idle_variant_timer.paused = true

	_refresh_interactible()
	drag_offset = Vector2(DisplayServer.mouse_get_position()) - Vector2(DisplayServer.window_get_position())

# Drags follow the real cursor every frame instead of waiting for mouse events, which
# go to whichever window is under the cursor (e.g. a pop-up covering part of the pet).
func _update_drag(delta: float) -> void:
	if not is_dragging:
		return
	if not _is_left_button_held():
		_stop_drag()
		return

	_move_drag_to_mouse()
	var mouse_global := Vector2(_get_mouse_screen_position())
	if delta > 0.0:
		var frame_velocity_x := (mouse_global.x - last_mouse_global.x) / delta
		# Smooth over roughly 0.1s so a single jittery frame does not flip the tilt.
		drag_velocity_x = lerpf(drag_velocity_x, frame_velocity_x, clampf(delta * 10.0, 0.0, 1.0))
	last_mouse_global = mouse_global
	_update_drag_tilt()


func _move_drag_to_mouse() -> void:
	var new_pos := Vector2i(Vector2(_get_mouse_screen_position()) - drag_offset)
	var previous_pos := DisplayServer.window_get_position()
	if new_pos == previous_pos:
		return
	DisplayServer.window_set_position(new_pos)
	var pet_delta := new_pos - previous_pos
	for popup_window in [timer_window, note_window, translate_window, tip_window]:
		if popup_window.visible:
			popup_window.position += pet_delta


func _get_mouse_screen_position() -> Vector2i:
	return DisplayServer.mouse_get_position()


func _is_left_button_held() -> bool:
	return (DisplayServer.mouse_get_button_state() & MOUSE_BUTTON_MASK_LEFT) != 0


func _stop_drag() -> void:
	is_dragging = false
	_save_config()
	if not drag_changes_animation:
		idle_variant_timer.paused = drag_idle_timer_was_paused
		# A one-shot animation may have finished naturally while it was carried.
		if not anim_player.is_playing():
			is_hovering = false
			_refresh_base_anim_state()
			_update_hover_state()
		_refresh_interactible()
		return
	drag_changes_animation = false
	is_hovering = false

	if is_sleeping:
		_enter_night_sleep_state()
	elif is_idle_napping:
		_enter_idle_nap_state()
	else:
		_enter_idle_state()
		_update_hover_state()
		_schedule_next_idle_variant()
	_refresh_interactible()

func IDLE():
	pass


func _schedule_next_idle_variant() -> void:
	if not _can_play_idle_variant():
		return

	is_idle_variant_playing = false
	idle_variant_timer.start(randf_range(idle_variant_wait.x, idle_variant_wait.y))


func _get_idle_variant_candidates() -> Array[String]:
	var candidates: Array[String] = idle_variants.duplicate()
	if candidates.size() > 1:
		candidates.erase(last_idle_variant)
	return candidates


func _get_idle_variant_duration(animation_name: String) -> float:
	var config: Dictionary = user_config.state(animation_name)
	if config.get("repeat_count") != null:
		var repeats: Vector2 = user_config.range_value(config, "repeat_count", Vector2.ZERO, 1.0)
		if repeats != Vector2.ZERO:
			var count = randi_range(int(ceil(repeats.x)), maxi(int(ceil(repeats.x)), int(floor(repeats.y))))
			var animation = anim_player.get_animation(animation_name)
			return maxf(0.01, animation.length * count / maxf(absf(anim_player.speed_scale), 0.001))
	var play_seconds: Vector2 = user_config.range_value(config, "play_seconds", idle_variant_play, 0.01)
	return randf_range(play_seconds.x, play_seconds.y)


func _on_timer_idle_variant_timeout() -> void:
	if not _can_play_idle_variant():
		return

	if not is_idle_variant_playing:
		var candidates = _get_idle_variant_candidates()
		if candidates.is_empty():
			return

		var next_anim = candidates[randi() % candidates.size()]
		is_idle_variant_playing = true
		last_idle_variant = next_anim
		_play_anim(next_anim)

		idle_variant_timer.start(_get_idle_variant_duration(next_anim))
	else:
		is_idle_variant_playing = false
		# Hover may have changed while this variant disabled hover reactions.
		is_hovering = false
		_enter_idle_state()
		_update_hover_state()
		_refresh_base_anim_state()


func _can_play_idle_variant() -> bool:
	return not idle_variants.is_empty() and not is_dragging and not is_hovering and not is_sleeping and not is_dinner_time and not is_idle_napping and not _is_feed_success_playing()


func SLEEP():
	pass


func _get_current_dinner_window() -> int:
	var dt = Time.get_datetime_dict_from_system()
	var minutes = int(dt.hour) * 60 + int(dt.minute)

	for index in range(dinner_time_windows.size()):
		if _is_in_time_window(minutes, dinner_time_windows[index]):
			return index

	return -1


func _is_in_time_window(minutes: int, time_window: Array) -> bool:
	var start_minutes = int(time_window[0][0]) * 60 + int(time_window[0][1])
	var end_minutes = int(time_window[1][0]) * 60 + int(time_window[1][1])
	if start_minutes < end_minutes:
		return minutes >= start_minutes and minutes < end_minutes
	if start_minutes > end_minutes:
		return minutes >= start_minutes or minutes < end_minutes
	return false


func _get_dinner_key(dinner_window: int) -> String:
	if dinner_window == -1:
		return ""

	var dt = Time.get_datetime_dict_from_system()
	return "%04d-%02d-%02d-%d" % [dt.year, dt.month, dt.day, dinner_window]


func _update_dinner_state() -> void:
	var next_dinner_window = _get_current_dinner_window()

	if next_dinner_window != -1:
		current_dinner_window = next_dinner_window
		current_dinner_key = _get_dinner_key(next_dinner_window)
		if not is_dinner_time:
			_enter_dinner_state()
		return

	if is_dinner_time:
		_exit_dinner_state()

	current_dinner_window = -1
	current_dinner_key = ""


func _enter_dinner_state() -> void:
	if is_sleeping:
		return

	is_dinner_time = true
	is_idle_napping = false
	is_idle_variant_playing = false
	is_hovering = false

	idle_variant_timer.stop()
	_refresh_interactible()

	if not is_dragging and not _is_feed_success_playing():
		_play_anim("dinner")


func _exit_dinner_state() -> void:
	var finished_dinner_key = current_dinner_key
	is_dinner_time = false
	_refresh_interactible()

	if not finished_dinner_key.is_empty() and rewarded_dinner_key != finished_dinner_key:
		rewarded_dinner_key = finished_dinner_key
		_set_health(stat_max)
		last_feed_time = Time.get_unix_time_from_system()

	_refresh_base_anim_state()


func _is_night_sleep_time() -> bool:
	var dt = Time.get_datetime_dict_from_system()
	var minutes = int(dt.hour) * 60 + int(dt.minute)
	for time_window in sleep_time_windows:
		if _is_in_time_window(minutes, time_window):
			return true
	return false


func _update_sleep_state() -> void:
	var should_night_sleep = _is_night_sleep_time()
	var now = Time.get_unix_time_from_system()
	var inactive_seconds = now - last_mouse_move_time
	var should_idle_nap = inactive_seconds >= idle_sleep_delay

	if should_night_sleep:
		if not is_sleeping:
			_enter_night_sleep_state()
		return

	if is_sleeping and not should_night_sleep:
		_exit_night_sleep_state()

	if should_idle_nap and not is_idle_napping and not is_dragging and not _is_any_status_low() and not is_dinner_time:
		_enter_idle_nap_state()
	elif not should_idle_nap and is_idle_napping:
		_exit_idle_nap_state()


func _mark_mouse_active() -> void:
	last_mouse_move_time = Time.get_unix_time_from_system()

	if is_idle_napping and not is_sleeping and not is_dragging:
		_exit_idle_nap_state()


func _enter_night_sleep_state() -> void:
	is_sleeping = true
	is_dinner_time = false
	is_idle_napping = false
	is_idle_variant_playing = false
	is_hovering = false

	var now = Time.get_unix_time_from_system()
	last_pet_time = now
	last_feed_time = now
	idle_variant_timer.stop()
	_refresh_interactible()

	if anim_player.has_animation("sleep_enter"):
		_play_anim_with_transition("sleep")
	else:
		_play_anim("sleep")


func _exit_night_sleep_state() -> void:
	is_sleeping = false
	_set_mood(stat_max, true)
	var now = Time.get_unix_time_from_system()
	last_pet_time = now
	last_feed_time = now
	_refresh_interactible()

	var inactive_seconds = Time.get_unix_time_from_system() - last_mouse_move_time

	if inactive_seconds >= idle_sleep_delay and not is_dinner_time:
		_enter_idle_nap_state()
	elif is_hovering and not _is_any_status_low() and not is_dinner_time:
		_play_anim("hover")
	else:
		_enter_idle_state()
		_schedule_next_idle_variant()


func _enter_idle_nap_state() -> void:
	if is_sleeping:
		return
	if is_dinner_time:
		_refresh_base_anim_state()
		return
	if _is_any_status_low():
		_refresh_base_anim_state()
		return

	is_idle_napping = true
	is_idle_variant_playing = false
	is_hovering = false

	idle_variant_timer.stop()
	_refresh_interactible()

	if anim_player.has_animation("idle_nap_enter"):
		_play_anim_with_transition("idle_nap")
	else:
		_play_anim("idle_nap")


func _exit_idle_nap_state() -> void:
	is_idle_napping = false
	_refresh_interactible()
	_update_hover_state()

	if is_hovering and not _is_any_status_low() and not is_dinner_time:
		_play_anim("hover")
	else:
		_enter_idle_state()
		_schedule_next_idle_variant()


func _enter_idle_state() -> void:
	if _is_feed_success_playing():
		return

	if not is_dragging and not is_sleeping and not is_idle_napping:
		if is_dinner_time:
			_play_anim("dinner")
			return
		if is_hovering and not _is_any_status_low():
			return
		var low_anim = _get_low_state_animation()
		if not low_anim.is_empty():
			_play_anim(low_anim)
		elif _is_any_status_low():
			return
		else:
			_play_anim("idle")


func _is_feed_success_playing() -> bool:
	return anim_player.is_playing() and anim_player.current_animation == "feed_success"


func _get_low_state_animation() -> String:
	if health < stat_low_threshold and not low_health_acknowledged:
		return "low_health"
	if mood < stat_low_threshold and not low_mood_acknowledged:
		return "low_mood"
	return ""


func _is_any_status_low() -> bool:
	return health < stat_low_threshold or mood < stat_low_threshold


func _refresh_base_anim_state() -> void:
	if is_dinner_time:
		if not is_dragging and not is_sleeping and not _is_feed_success_playing():
			if is_idle_napping:
				is_idle_napping = false
				_refresh_interactible()
			_play_anim("dinner")
		return

	if is_dragging or is_hovering or is_sleeping or is_idle_napping:
		if is_idle_napping and _is_any_status_low() and not is_sleeping and not is_dragging:
			is_idle_napping = false
			_refresh_interactible()
		elif is_hovering and _is_any_status_low() and not is_sleeping and not is_dragging:
			pass
		else:
			return
	if is_hovering and not _is_any_status_low() and not is_dinner_time:
		return
	if is_idle_variant_playing:
		return
	if _is_feed_success_playing():
		return

	_enter_idle_state()
	_schedule_next_idle_variant()
