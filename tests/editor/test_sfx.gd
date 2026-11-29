extends TestCase
## Synthesised sound effects: every name gives a short, clipped, non-silent sample.


func test_every_sound_synthesises() -> void:
	var sfx: Sfx = Sfx.new()
	for n: String in Sfx.SOUNDS:
		var d: PackedFloat32Array = sfx._synth(n)
		assert_true(d.size() > 100, "%s has samples" % n)
		assert_true(d.size() < Sfx.RATE, "%s is under a second" % n)
		var peak: float = 0.0
		for x: float in d:
			peak = maxf(peak, absf(x))
		assert_true(peak > 0.05, "%s is audible" % n)
		assert_true(peak <= 1.0, "%s is clipped to -1..1" % n)
	sfx.free()


func test_sound_names_used_by_the_controller_exist() -> void:
	for n: String in ["switch", "trip", "shock", "place", "cable", "snap", "unsnap", "remove", "refuse", "sizzle"]:
		assert_true(Sfx.SOUNDS.has(n), n)
