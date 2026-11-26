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
	_check_snapping()
	_check_scaling_keeps_snaps(screen)
	_check_tip_position(screen)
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


func _check_snapping() -> void:
	var other: Array[Rect2i] = [Rect2i(500, 300, 300, 200)]
	var none: Array[Rect2i] = []
	# Dropped 10px to the right of the other pop-up and 7px lower: sits flush and tops line up.
	_check(_snap(Rect2i(810, 307, 300, 200), other) == Vector2i(800, 300), "close to the right side: snaps flush and aligns tops")
	_check(_snap(Rect2i(188, 295, 300, 200), other) == Vector2i(200, 300), "close to the left side: snaps flush and aligns tops")
	# Dropped just below the other pop-up, slightly offset sideways: stacks and lines up left edges.
	_check(_snap(Rect2i(512, 506, 300, 80), other) == Vector2i(500, 500), "close below: stacks under it and aligns left edges")
	_check(_snap(Rect2i(490, 212, 300, 80), other) == Vector2i(500, 220), "close above: stacks over it and aligns left edges")
	# A narrower pop-up below lines up its right edge when that is closer.
	_check(_snap(Rect2i(605, 503, 200, 80), other) == Vector2i(600, 500), "aligns right edges when they are closest")
	_check(_snap(Rect2i(840, 300, 300, 200), other) == Vector2i(840, 300), "farther than the snap distance: stays where it was dropped")
	_check(_snap(Rect2i(805, 900, 300, 200), other) == Vector2i(805, 900), "far away on the other axis: no sideways snap")
	_check(_snap(Rect2i(810, 307, 300, 200), none) == Vector2i(810, 307), "no other pop-ups: stays where it was dropped")
	_check(scene._snap_popup_position(Rect2i(810, 307, 300, 200), other, 16, 4) == Vector2i(804, 300), "the configured gap is kept between snapped pop-ups")
	_check(scene._snap_popup_position(Rect2i(810, 307, 300, 200), other, 0, 0) == Vector2i(810, 307), "snap distance 0 turns snapping off")
	var two: Array[Rect2i] = [Rect2i(500, 300, 300, 200), Rect2i(500, 500, 300, 80)]
	_check(_snap(Rect2i(806, 503, 300, 200), two) == Vector2i(800, 500), "picks the closest of several nearby edges")


func _check_scaling_keeps_snaps(screen: Rect2i) -> void:
	var pet := Rect2i(700, 600, 100, 100)  # centre (750, 650), below the pop-ups

	# Side by side, tops aligned, sitting above the pet. Grow 1.5x.
	var rects: Array[Rect2i] = [Rect2i(500, 300, 300, 200), Rect2i(800, 300, 300, 80)]
	var sizes: Array[Vector2i] = [Vector2i(450, 300), Vector2i(450, 120)]
	var moved: Array[Vector2i] = scene._scale_popup_layout(rects, sizes, 1.5, pet, screen, 0)
	_check(moved[1].x == moved[0].x + 450 and moved[1].y == moved[0].y, "side-by-side pop-ups stay flush with tops aligned after growing")
	_check(moved[0].y + 300 == 500, "the group grows away from the pet: its edge facing the pet stays put")

	# Stacked, left edges aligned. Shrink to 0.75x.
	rects = [Rect2i(500, 100, 300, 200), Rect2i(500, 300, 300, 80)]
	sizes = [Vector2i(225, 150), Vector2i(225, 60)]
	moved = scene._scale_popup_layout(rects, sizes, 0.75, pet, screen, 0)
	_check(moved[1].y == moved[0].y + 150 and moved[1].x == moved[0].x, "stacked pop-ups stay flush with left edges aligned after shrinking")

	# Whole pixel sizes do not scale exactly (301 * 1.25 = 376.25): no seam may open.
	rects = [Rect2i(500, 300, 301, 200), Rect2i(801, 300, 300, 200)]
	sizes = [Vector2i(376, 250), Vector2i(375, 250)]
	moved = scene._scale_popup_layout(rects, sizes, 1.25, pet, screen, 0)
	_check(moved[1].x == moved[0].x + 376, "rounding does not open a gap between snapped pop-ups")

	# A group pushed past the screen edge moves as a whole.
	rects = [Rect2i(1320, 300, 300, 200), Rect2i(1620, 300, 300, 200)]
	sizes = [Vector2i(600, 400), Vector2i(600, 400)]
	moved = scene._scale_popup_layout(rects, sizes, 2.0, Rect2i(1700, 600, 100, 100), screen, 0)
	_check(moved[1].x == moved[0].x + 600 and moved[1].x + 600 <= screen.end.x and moved[0].x >= 0, "a group kept on screen is shifted together, still snapped")

	# Pop-ups that do not touch scale separately; a lone one grows away from the pet.
	rects = [Rect2i(500, 300, 300, 200), Rect2i(100, 100, 300, 80)]
	sizes = [Vector2i(450, 300), Vector2i(450, 120)]
	moved = scene._scale_popup_layout(rects, sizes, 1.5, pet, screen, 0)
	_check(moved[1] == Vector2i(0, 60), "a separate pop-up scales on its own, away from the pet, kept on screen")
	_check(moved[0] == Vector2i(375, 200), "the other pop-up is not dragged along by an unrelated one")

	var touching: Array[Rect2i] = [Rect2i(0, 0, 100, 100), Rect2i(100, 0, 50, 50), Rect2i(160, 0, 50, 50)]
	var groups: Array = scene._group_touching_rects(touching, 0)
	_check(groups.size() == 2 and groups[0].size() == 2, "only pop-ups whose edges touch are grouped")


func _check_tip_position(screen: Rect2i) -> void:
	var tip := Vector2i(300, 200)
	_check(scene._find_tip_position(tip, Rect2i(800, 600, 100, 150), screen, 0) == Vector2i(700, 400), "tip sits centred right above the pet")
	_check(scene._find_tip_position(tip, Rect2i(800, 600, 100, 150), screen, 6) == Vector2i(700, 394), "tip keeps the configured gap above the pet")
	_check(scene._find_tip_position(tip, Rect2i(800, 600, 100, 150), screen, 0, 90) == Vector2i(700, 490), "tip offset moves the tip 90px lower, over the pet")
	_check(scene._find_tip_position(tip, Rect2i(800, 100, 100, 150), screen, 0, 90) == Vector2i(700, 0), "tip offset still keeps the tip on screen near the top")
	_check(scene.tip_window_offset == 90, "the default tip offset is 90px")
	# Only 100px above the pet: the tip stays at the top of the screen and covers the pet's top.
	var near_top: Vector2i = scene._find_tip_position(tip, Rect2i(800, 100, 100, 150), screen, 0)
	_check(near_top == Vector2i(700, 0), "no room above: tip stays above, at the screen top, covering part of the pet")
	_check(scene._find_tip_position(tip, Rect2i(800, 0, 100, 150), screen, 0) == Vector2i(700, 0), "pet at the very top: tip still never moves below or beside it")
	_check(scene._find_tip_position(tip, Rect2i(10, 600, 100, 150), screen, 0) == Vector2i(0, 400), "near the left edge: tip slides to stay on screen, still above the pet")
	_check(scene._find_tip_position(tip, Rect2i(1850, 600, 70, 150), screen, 0) == Vector2i(1620, 400), "near the right edge: tip slides to stay on screen, still above the pet")


func _snap(rect: Rect2i, others: Array[Rect2i]) -> Vector2i:
	return scene._snap_popup_position(rect, others, 16, 0)


func _find(popup_size: Vector2i, pet: Rect2i, open: Array[Rect2i], screen: Rect2i) -> Vector2i:
	return scene._find_popup_position(popup_size, pet, open, screen, 0)


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("FAIL: " + message)
