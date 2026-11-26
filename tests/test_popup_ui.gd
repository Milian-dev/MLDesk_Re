extends SceneTree

# Run with: godot --headless --path . --script res://tests/test_popup_ui.gd
# Persistence hooks are replaced so UI checks never touch personal notes/settings.
class PopupScene:
	extends "res://scripts/Scene.gd"
	var note_save_count := 0
	var last_saved_note := ""
	func _setup_window() -> void:
		pass
	func _setup_notebook() -> void:
		note_save_timer = Timer.new()
		note_save_timer.one_shot = true
		note_save_timer.wait_time = 10.0
		add_child(note_save_timer)
		note_save_timer.timeout.connect(_save_note_text)
	func _load_config() -> void:
		pass
	func _save_config() -> void:
		pass
	func _save_note_text() -> void:
		note_save_count += 1
		last_saved_note = note_input.text
	func _setup_system_tray() -> void:
		pass
	func _apply_scale(_keep_center := false) -> void:
		pass
	func _restore_saved_pet_position() -> void:
		pass
	func _update_mouse_mask() -> void:
		pass
	func _update_sleep_state() -> void:
		pass
	func _update_dinner_state() -> void:
		pass
	func _position_timer_window() -> void:
		timer_window.position = Vector2i(40, 40)
	var fake_mouse := Vector2i.ZERO
	var fake_left_held := false
	func _get_mouse_screen_position() -> Vector2i:
		return fake_mouse
	func _is_left_button_held() -> bool:
		return fake_left_held
	# Headless Godot reports a 0x0 screen, which would clamp every pop-up to (0, 0).
	func _get_usable_screen_rect() -> Rect2i:
		return Rect2i(0, 0, 1920, 1080)

# Starts up from a prepared config instead of the user's file.
class StartupScene:
	extends PopupScene
	static var startup_config := ""
	func _load_config() -> void:
		_apply_config_text(startup_config)

var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.gui_embed_subwindows = true
	root.size = Vector2i(800, 600)
	var scene = load("res://map/Scene.tscn").instantiate()
	scene.set_script(PopupScene)
	root.add_child(scene)
	await process_frame
	await process_frame
	scene.set_process(false)
	scene.idle_variant_timer.stop()
	_test_close_buttons(scene)
	_test_timer_reopen_and_alarm(scene)
	await _test_layout_and_wrapping(scene)
	await _test_ui_size(scene)
	_test_drag_without_mouse_events(scene)
	_test_word_list(scene)
	_test_text_windows_toggle(scene)
	_test_config_round_trip(scene)
	_test_remembered_popups(scene)
	scene.queue_free()
	await process_frame
	await _test_startup_restore()
	print("Popup UI: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)


func _check(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("FAIL: " + description)


func _test_close_buttons(scene) -> void:
	_check(scene.button_close_note.get_parent() == scene.note_window and scene.button_close_timer.get_parent() == scene.timer_window, "close buttons belong directly to their windows")
	for close_button in [scene.button_close_note, scene.button_close_timer]:
		_check(close_button.texture_normal.resource_path == "res://ui/checkbox_closed.png", "close button uses requested image")
	scene.note_window.show()
	scene.note_input.text = "Keep this note when the window closes."
	scene.note_save_timer.start(10.0)
	var saved_before: int = scene.note_save_count
	scene.button_close_note.pressed.emit()
	_check(not scene.note_window.visible and scene.note_save_timer.is_stopped(), "note close hides window and cancels delayed save")
	_check(scene.note_save_count == saved_before + 1 and scene.last_saved_note == scene.note_input.text, "note close flushes the latest text immediately")
	scene.note_window.show()
	scene.note_window.close_requested.emit()
	_check(not scene.note_window.visible and scene.note_save_count == saved_before + 2, "native note close uses the same saving behavior")
	scene.timer_window.show()
	scene.timer_end_time = Time.get_unix_time_from_system() + 90.0
	scene.timer_seconds_remaining = 90
	scene.button_close_timer.pressed.emit()
	_check(not scene.timer_window.visible and scene.timer_end_time == 0.0 and scene.timer_seconds_remaining == 0, "timer close cancels the countdown and hides its window")
	_check(scene.timer_label.text == "00:00" and scene.button_clock.disabled and not scene.clock_sprite.visible, "timer close resets timer display and alarm controls")


func _test_timer_reopen_and_alarm(scene) -> void:
	scene.timer_input.text = "2"
	scene._on_button_timer_ok_pressed()
	_check(scene.timer_window.visible and scene.timer_panel.visible and scene.timer_seconds_remaining == 120, "closed timer can start a new countdown")
	scene._finish_timer()
	_check(scene.clock_sprite.visible and scene.clock_sprite.is_playing() and not scene.timer_panel.visible, "timer completion displays its alarm")
	_check(scene.button_close_timer.is_visible_in_tree(), "timer close remains available when countdown panel is hidden")
	scene.button_close_timer.pressed.emit()
	_check(not scene.timer_window.visible and not scene.clock_sprite.visible and not scene.clock_sprite.is_playing() and scene.button_clock.disabled, "close button dismisses and stops the alarm")
	scene.timer_window.show()
	scene.timer_end_time = Time.get_unix_time_from_system() + 60.0
	scene.timer_seconds_remaining = 60
	scene.timer_window.close_requested.emit()
	_check(not scene.timer_window.visible and scene.timer_end_time == 0.0 and scene.timer_seconds_remaining == 0, "native timer close cancels the countdown")


func _close_button_fits(window: Window) -> bool:
	var close_button: TextureButton = window.get_node("Button_close")
	var bounds := Rect2(close_button.position, close_button.size * close_button.scale)
	return bounds.position.x >= 0.0 and bounds.position.y >= 0.0 and bounds.end.x <= window.size.x and bounds.end.y <= window.size.y


func _test_text_windows_toggle(scene) -> void:
	for window in [scene.timer_window, scene.note_window, scene.translate_window, scene.tip_window]:
		window.hide()
	scene.hidden_text_windows.clear()
	scene._on_button_note_pressed()
	scene._on_button_translate_pressed()
	scene.tip_window.show()
	var note_position: Vector2i = scene.note_window.position
	scene._toggle_text_windows()
	_check(not scene.note_window.visible and not scene.translate_window.visible and not scene.tip_window.visible, "hiding text windows hides every open one")
	_check(scene.note_remembered_open and scene.translate_remembered_open, "hidden text windows still count as open")
	scene._toggle_text_windows()
	_check(scene.note_window.visible and scene.translate_window.visible, "showing text windows brings back the ones it hid")
	_check(not scene.tip_window.visible, "the tip is not brought back, since it closes by itself")
	_check(scene.note_window.position == note_position, "text windows come back where they were")

	scene._toggle_text_windows()
	scene._on_button_note_pressed()
	scene._hide_note_window()
	scene._toggle_text_windows()
	_check(scene.translate_window.visible and not scene.note_window.visible, "a window reopened and closed in between is not brought back")

	scene._toggle_text_windows()
	scene.hidden_text_windows.clear()
	scene._toggle_text_windows()
	_check(scene.translate_window.visible, "with nothing hidden by the toggle, showing reopens the windows left open")

	scene._toggle_text_windows()
	scene.timer_end_time = Time.get_unix_time_from_system() - 1.0
	scene.timer_panel.show()
	scene.hidden_text_windows.append(scene.timer_window)
	scene._update_timer_countdown()
	_check(scene.timer_window.visible and scene.clock_sprite.visible, "a hidden timer comes back and rings when its time is up")
	scene._close_timer_window()
	scene._toggle_text_windows()
	scene._hide_translate_window()
	scene.hidden_text_windows.clear()


# Uses its own file so the user's real word list is never touched.
func _test_word_list(scene) -> void:
	var path := "user://tests/words_test.txt"
	DirAccess.make_dir_recursive_absolute("user://tests")
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	scene.words_path = path
	scene._on_translate_submitted("Apple ")
	_check(FileAccess.get_file_as_string(path) == "apple\n", "a searched word is recorded on its own line, as the dictionary spells it")
	scene._on_translate_submitted("apple")
	scene._on_translate_submitted("zzqxv")
	_check(FileAccess.get_file_as_string(path) == "apple\n", "repeated searches and words the dictionary does not know are not recorded")
	scene._on_translate_submitted("banana")
	_check(FileAccess.get_file_as_string(path) == "apple\nbanana\n", "new words are added to the end of the list")
	var content := FileAccess.get_file_as_string(path)
	_check(not content.contains("/") and not content.contains("["), "only the word is recorded, not its translation or phonetics")
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute("user://tests")
	scene.words_path = scene.WORDS_PATH
	scene.last_translate_query = ""


func _test_config_round_trip(scene) -> void:
	scene.pet_scale = 3.5
	scene.text_size = 22.0
	scene.ui_size = 1.25
	scene.note_remembered_open = true
	scene.translate_remembered_open = true
	scene.last_translate_query = "a=b \"quoted\" \\ back"
	scene.timer_end_time = 1234567.5
	scene.popup_offsets = {"timer": Vector2i(-300, 10), "note": Vector2i(260, -40), "translate": Vector2i(5, 6)}
	var text: String = scene._config_text()
	scene.pet_scale = 1.0
	scene.text_size = 12.0
	scene.ui_size = 1.0
	scene.note_remembered_open = false
	scene.translate_remembered_open = false
	scene.last_translate_query = ""
	scene.timer_end_time = 0.0
	scene.popup_offsets = {}
	scene._apply_config_text(text)
	_check(scene.pet_scale == 3.5 and scene.text_size == 22.0 and scene.ui_size == 1.25, "pet, text and UI size survive a save and load")
	_check(scene.note_remembered_open and scene.translate_remembered_open, "open pop-ups survive a save and load")
	_check(scene.last_translate_query == "a=b \"quoted\" \\ back", "translation query survives a save and load, special characters included")
	_check(scene.timer_end_time == 1234567.5, "running timer end time survives a save and load")
	_check(scene.popup_offsets.get("timer") == Vector2i(-300, 10) and scene.popup_offsets.get("note") == Vector2i(260, -40) and scene.popup_offsets.get("translate") == Vector2i(5, 6), "pop-up positions relative to the pet survive a save and load")
	scene._apply_config_text("pet_scale=2\ntext_size=16\n")
	_check(scene.popup_offsets.size() == 3 and scene.note_remembered_open, "an older config without pop-up lines keeps the current state")
	scene.note_remembered_open = false
	scene.translate_remembered_open = false
	scene.timer_end_time = 0.0
	scene.popup_offsets = {}


func _test_remembered_popups(scene) -> void:
	for window in [scene.timer_window, scene.note_window, scene.translate_window]:
		window.hide()
	scene._on_button_note_pressed()
	_check(scene.note_window.visible and scene.note_remembered_open, "opening the note remembers it as open")
	scene.note_window.position = root.position + Vector2i(123, 45)
	scene._remember_popup_offsets()
	_check(scene.popup_offsets.get("note") == Vector2i(123, 45), "note position is remembered relative to the pet")
	scene._on_button_translate_pressed()
	scene._hide_translate_window()
	_check(not scene.translate_remembered_open, "closing the translation window remembers it as closed")
	scene._hide_to_tray()
	_check(not scene.note_window.visible and scene.note_remembered_open, "hiding to the tray keeps the note remembered as open")
	scene._show_from_tray()
	_check(scene.note_window.visible and not scene.translate_window.visible, "showing from the tray reopens only the pop-ups the user left open")
	_check(scene.note_window.position == root.position + Vector2i(123, 45), "reopened note returns to its spot next to the pet")
	scene._on_button_translate_pressed()
	scene.note_window.position = Vector2i(100, 100)
	scene.translate_window.position = scene.note_window.position + Vector2i(scene.note_window.size.x + 9, 6)
	scene.translate_window.is_right_dragging = true
	scene.translate_window._stop_right_drag()
	_check(scene.translate_window.position == Vector2i(100 + scene.note_window.size.x, 100), "releasing a pop-up drag snaps it beside a nearby pop-up")
	for value in [1.5, 0.75, 1.0]:
		scene.slider_ui_size.value = value
		_check(scene.translate_window.position.x == scene.note_window.position.x + scene.note_window.size.x and scene.translate_window.position.y == scene.note_window.position.y, "snapped pop-ups stay snapped after changing UI size to %s" % value)
	scene._hide_translate_window()
	scene._hide_note_window()
	_check(not scene.note_remembered_open, "closing the note remembers it as closed")


func _test_startup_restore() -> void:
	var notebook_text := ""
	if FileAccess.file_exists("user://data/notebook.txt"):
		notebook_text = FileAccess.get_file_as_string("user://data/notebook.txt")
	var future := Time.get_unix_time_from_system() + 600.0
	StartupScene.startup_config = "\n".join([
		"ui_size=1.5", "text_size=20", "note_open=true", "translate_open=true",
		"translate_query=apple", "timer_end_time=%s" % str(future),
		"note_offset_x=150", "note_offset_y=0",
	])
	var scene = load("res://map/Scene.tscn").instantiate()
	scene.set_script(StartupScene)
	root.add_child(scene)
	for i in 4:
		await process_frame
	scene.set_process(false)
	_check(scene.note_input.text == notebook_text, "the saved note is loaded at startup, so quitting cannot overwrite it with an empty note")
	_check(scene.note_window.size == Vector2i(450, 300) and scene.translate_window.size == Vector2i(450, 360), "the saved UI size is applied at startup")
	_check(scene.note_window.visible and scene.translate_window.visible, "pop-ups left open are reopened at startup")
	_check(scene.translate_input.text == "apple" and scene.translate_result.text.contains("apple"), "the last translation is shown again at startup")
	_check(scene.timer_window.visible and scene.timer_panel.visible and scene.timer_seconds_remaining > 590, "a still-running timer resumes its countdown at startup")
	scene.queue_free()
	await process_frame

	StartupScene.startup_config = "timer_end_time=%s" % str(Time.get_unix_time_from_system() - 60.0)
	scene = load("res://map/Scene.tscn").instantiate()
	scene.set_script(StartupScene)
	root.add_child(scene)
	for i in 4:
		await process_frame
	scene.set_process(false)
	_check(not scene.timer_window.visible and scene.timer_end_time == 0.0, "a timer that ran out while the app was closed is not reopened")
	_check(not scene.note_window.visible and not scene.translate_window.visible, "pop-ups that were closed stay closed")
	scene.queue_free()
	await process_frame


# When a pop-up covers part of the pet, mouse events go to the pop-up, so the pet's drag
# must keep following the cursor and notice the release from polling alone.
func _test_drag_without_mouse_events(scene) -> void:
	scene.fake_mouse = Vector2i(100, 100)
	scene.fake_left_held = true
	scene._start_drag()
	_check(scene.is_dragging, "pressing on the pet starts a drag")
	for i in 5:
		scene.fake_mouse += Vector2i(20, 0)
		scene._update_drag(0.016)
	_check(scene.is_dragging, "drag continues with no mouse events reaching the pet")
	_check(scene.last_mouse_global == Vector2(200, 100), "drag tracks the polled cursor position")
	_check(scene.drag_velocity_x > scene.tilt_deadzone, "polled movement produces a rightward drag speed for tilting")
	scene.fake_left_held = false
	scene._update_drag(0.016)
	_check(not scene.is_dragging, "releasing the button ends the drag even if the release event went elsewhere")


func _test_ui_size(scene) -> void:
	scene.window_scale = 1.0
	scene.ui_size = 1.0
	scene._apply_window_scale()
	var tip_size: Vector2i = scene.tip_window.size
	scene.slider_ui_size.value = 1.5
	await process_frame
	_check(scene.ui_size == 1.5, "UI size slider updates the setting")
	_check(scene.timer_window.size == Vector2i(450, 120) and scene.note_window.size == Vector2i(450, 300) and scene.translate_window.size == Vector2i(450, 360), "UI size scales timer, note and translation windows")
	_check(scene.note_panel.scale == Vector2(1.5, 1.5) and scene.note_input.size == Vector2(300, 200), "UI size scales pop-up contents with the window")
	_check(_close_button_fits(scene.note_window) and _close_button_fits(scene.translate_window) and _close_button_fits(scene.timer_window), "close buttons stay in the corner at a larger UI size")
	_check(scene.setting_ui.scale == Vector2.ONE and scene.tip_window.size == tip_size, "UI size leaves the settings and tip windows unchanged")
	_check(scene.clock_sprite.position == Vector2(225, 60), "alarm clock stays centred in the resized timer window")
	scene.slider_ui_size.value = 1.0
	await process_frame
	_check(scene.note_window.size == Vector2i(300, 200), "UI size returns pop-ups to their base size")
	# Changing UI size from the open settings panel must not resize (and cut off) that panel.
	scene.setting_window.show()
	scene.menu_panel.hide()
	scene.settings_panel.show()
	scene._update_setting_window_clip()
	await process_frame
	var panel_size: Vector2i = scene.setting_window.size
	for value in [1.5, 2.0, 0.75, 1.0]:
		scene.slider_ui_size.value = value
		await process_frame
		_check(scene.setting_window.size == panel_size, "settings panel keeps its size at UI size %s" % value)
	scene.setting_window.hide()
	scene.settings_panel.hide()
	scene.menu_panel.show()


func _test_layout_and_wrapping(scene) -> void:
	scene.window_scale = 1.5
	scene._apply_window_scale()
	scene.note_window.show()
	await process_frame
	_check(scene.note_window.size == Vector2i(450, 300) and scene.timer_window.size == Vector2i(450, 120), "popup sizes follow configured window scale")
	_check(scene.note_input.position == Vector2.ZERO and scene.note_input.size == Vector2(300, 200), "note editor fills the scaled note window")
	_check(_close_button_fits(scene.note_window) and _close_button_fits(scene.timer_window), "scaled close buttons stay inside the top-right corners")
	var timer_background: Control = scene.timer_panel.get_node("Panel")
	_check(timer_background.size == Vector2(300, 80) and timer_background.scale == Vector2.ONE, "timer background matches its full window size")
	_check(scene.note_input.wrap_mode == TextEdit.LINE_WRAPPING_BOUNDARY and scene.note_input.autowrap_mode == TextServer.AUTOWRAP_WORD_SMART, "note uses smart wrapping at the editor boundary")
	_check(not scene.note_input.context_menu_enabled and not scene.note_input.caret_move_on_right_click, "right dragging does not open a text menu or move the caret")
	_check(scene.note_input.get_theme_stylebox("normal").get_content_margin(SIDE_RIGHT) >= 24.0, "note text reserves space beside the close button")
	var text := "These notes should wrap to the window width while preserving the stored text. ".repeat(12)
	scene.note_input.text = text
	scene.note_window.size = Vector2i(540, 300)
	await process_frame
	await process_frame
	var wide_wraps: int = scene.note_input.get_line_wrap_count(0)
	_check(scene.note_input.size.x == 360.0 and wide_wraps > 0, "wider note window updates the editor width and wraps long text")
	scene.note_window.size = Vector2i(240, 300)
	await process_frame
	await process_frame
	_check(scene.note_input.size.x == 160.0 and scene.note_input.get_line_wrap_count(0) > wide_wraps, "narrowing the note window increases visual line wrapping")
	_check(scene.note_input.text == text and scene.note_input.get_line_count() == 1, "automatic wrapping leaves stored text and explicit newlines unchanged")
	_check(_close_button_fits(scene.note_window), "note close button follows width changes")
	scene.note_input.text = "unbroken".repeat(30)
	await process_frame
	_check(scene.note_input.get_line_wrap_count(0) > 0, "long unbroken text wraps within the note width")
