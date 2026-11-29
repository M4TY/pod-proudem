extends TestCase


func test_breaker_range_order() -> void:
	var want: Array[String] = ["breaker_b6", "breaker_b10", "breaker_b13", "breaker_b16", "breaker_b20", "breaker_b25", "breaker_b32", "breaker_c10", "breaker_c16", "breaker_c20"]
	assert_eq(Catalog.din_types("breaker"), want)


func test_every_din_has_kind_and_modules() -> void:
	for kind: String in ["main_switch", "rcd", "breaker"]:
		for t: String in Catalog.din_types(kind):
			var d: Dictionary = Catalog.din(t)
			assert_eq(d["kind"], kind, t)
			assert_eq(d["modules"], 1 if kind == "breaker" else 2, t)


func test_c16_data() -> void:
	var d: Dictionary = Catalog.din("breaker_c16")
	assert_eq(d["curve"], "C")
	assert_eq(d["rating"], 16.0)
	assert_eq(d["prefix"], "c16_")
	assert_eq(d["price"], 150.0)
	assert_eq(Catalog.din("breaker_b6")["price"], 120.0)
	assert_eq(Catalog.din("breaker_b10")["curve"], "B")


func test_din_short_labels() -> void:
	assert_eq(Catalog.din_short("breaker_b16"), "B16")
	assert_eq(Catalog.din_short("breaker_c10"), "C10")
	assert_eq(Catalog.din_short("rcd"), "FI")
	assert_eq(Catalog.din_short("main_switch"), "HV")


func test_new_cables() -> void:
	assert_eq(Catalog.cable("cyky_3x4")["section"], 4.0)
	assert_eq(Catalog.cable("cyky_3x6")["section"], 6.0)
	assert_eq(Catalog.cable("cyky_3x6")["price_per_m"], 95.0)
	assert_eq(Catalog.cable("cyky_3x4")["cores"].size(), 3)
