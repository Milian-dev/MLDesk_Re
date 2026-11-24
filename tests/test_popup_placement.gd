extends SceneTree

# Run with: godot --headless --path . --script res://tests/test_popup_placement.gd
var checks := 0
var failures := 0
var scene


func _initialize() -> void:
	scene = load("res://map/Scene.tscn").instantiate()
	var screen := Rect2i(0, 0, 1920, 1080)
	var popup := Vector2i(300, 200)
	var none: Array[Rect2i] = []

	var pet := Rect2i(800, 500, 200, 200)
	_check(_find(popup, pet, none, screen) == Vector2i(750, 300), "default spot is centered above the pet")

	pet = Rect2i(800, 50, 200, 200)
	_check(_find(popup, pet, none, screen) == Vector2i(750, 250), "no room above the pet: pop up below")

	var short_screen := Rect2i(0, 0, 1920, 300)
	_check(_find(popup, pet, none, short_screen) == Vector2i(500, 50), "no room above or below: pop up to the left")

	pet = Rect2i(0, 50, 200, 200)
	_check(_find(popup, pet, none, short_screen) == Vector2i(200, 50), "no room left either: pop up to the right")

	pet = Rect2i(10, 500, 200, 200)
	_check(_find(popup, pet, none, screen) == Vector2i(0, 300), "spot above the pet slides inside the left screen edge")

	pet = Rect2i(800, 500, 200, 200)
	var open: Array[Rect2i] = [Rect2i(750, 300, 300, 200)]
	_check(_find(popup, pet, open, screen) == Vector2i(750, 100), "new popup snaps on top of the open one")

	pet = Rect2i(800, 250, 200, 200)
	open = [Rect2i(750, 50, 300, 200)]
	_check(_find(popup, pet, open, screen) == Vector2i(450, 50), "open popup with no room above or below: snap to its left")

	open = [Rect2i(750, 300, 300, 200), Rect2i(750, 100, 300, 200)]
	pet = Rect2i(800, 500, 200, 200)
	_check(_find(popup, pet, open, screen) == Vector2i(450, 100), "newest open popup is the first snap target")

	_check_no_overlaps(screen)
	scene.free()
	print("Popup placement: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _check_no_overlaps(screen: Rect2i) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var sizes := [Vector2i(300, 80), Vector2i(300, 200), Vector2i(300, 240), Vector2i(300, 80)]
	var bad := 0
	for round_index in 200:
		var pet_size := rng.randi_range(100, 400)
		var pet := Rect2i(rng.randi_range(0, screen.end.x - pet_size), rng.randi_range(0, screen.end.y - pet_size), pet_size, pet_size)
		var open: Array[Rect2i] = []
		for popup_size in sizes:
			var rect := Rect2i(_find(popup_size, pet, open, screen), popup_size)
			if not screen.encloses(rect) or rect.intersects(pet):
				bad += 1
			for other in open:
				if rect.intersects(other):
					bad += 1
			open.append(rect)
	_check(bad == 0, "200 random layouts of 4 popups stay on screen without covering the pet or each other")


func _find(popup_size: Vector2i, pet: Rect2i, open: Array[Rect2i], screen: Rect2i) -> Vector2i:
	return scene._find_popup_position(popup_size, pet, open, screen, 0)


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("FAIL: " + message)
