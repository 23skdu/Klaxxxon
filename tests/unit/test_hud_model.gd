extends GutTest
## Unit tests for the pure, headless HUD view-model.

const HudModelLib = preload("res://scripts/core/hud_model.gd")


func _default_snapshot() -> Dictionary:
	return {
		"score": 0,
		"high_score": 0,
		"combo": 0,
		"multiplier": 1,
		"shield": 0,
		"max_shield": 0,
		"fuel": 0,
		"max_fuel": 0,
		"wave": 0,
		"total_waves": 0,
		"enemies_remaining": 0,
	}


func _filled_data() -> Dictionary:
	return {
		"score": 12345,
		"high_score": 54321,
		"combo": 4,
		"multiplier": 3,
		"shield": 7,
		"max_shield": 10,
		"fuel": 25,
		"max_fuel": 100,
		"wave": 5,
		"total_waves": 12,
		"enemies_remaining": 9,
	}


func test_update() -> void:
	var model: HudModel = HudModelLib.new()
	model.update(_filled_data())
	assert_eq(model.snapshot(), _filled_data())
	# Missing keys fall back to 0 (multiplier is clamped up to 1).
	model.update({"score": 7})
	assert_eq(model.score, 7)
	assert_eq(model.multiplier, 1)
	assert_eq(model.shield, 0)
	assert_eq(model.total_waves, 0)


func test_update_empty_data() -> void:
	var model: HudModel = HudModelLib.new()
	model.update(_filled_data())
	model.update({})
	assert_eq(model.snapshot(), _default_snapshot())


func test_update_clamps_negative_values() -> void:
	var model: HudModel = HudModelLib.new()
	model.update({
		"score": -1,
		"high_score": -999,
		"combo": -3,
		"multiplier": -5,
		"shield": -4,
		"max_shield": -2,
		"fuel": -8,
		"max_fuel": -6,
		"wave": -10,
		"total_waves": -11,
		"enemies_remaining": -12,
	})
	var expected: Dictionary = _default_snapshot()
	expected["max_shield"] = 0
	expected["max_fuel"] = 0
	assert_eq(model.snapshot(), expected)


func test_update_clamps_resource_bounds() -> void:
	var model: HudModel = HudModelLib.new()
	model.update({
		"shield": 50,
		"max_shield": 10,
		"fuel": 500,
		"max_fuel": 100,
	})
	assert_eq(model.shield, 10)
	assert_eq(model.max_shield, 10)
	assert_eq(model.fuel, 100)
	assert_eq(model.max_fuel, 100)
	# No bound is applied when the maximum is zero.
	model.update({"shield": 3, "max_shield": 0, "fuel": 4, "max_fuel": 0})
	assert_eq(model.shield, 3)
	assert_eq(model.fuel, 4)
	assert_almost_eq(model.shield_ratio(), 0.0, 0.0001)
	assert_almost_eq(model.fuel_ratio(), 0.0, 0.0001)


func test_update_ignores_unexpected_types() -> void:
	var model: HudModel = HudModelLib.new()
	model.update({
		"score": "42",
		"high_score": null,
		"combo": "not-a-number",
		"multiplier": 0.5,
		"shield": null,
		"fuel": true,
		"wave": Vector3i(1, 0, 0),
	})
	assert_eq(model.score, 42)
	assert_eq(model.high_score, 0)
	assert_eq(model.combo, 0)
	assert_eq(model.multiplier, 1)
	assert_eq(model.shield, 0)
	assert_eq(model.fuel, 1)
	assert_eq(model.wave, 0)


func test_score_text() -> void:
	var model: HudModel = HudModelLib.new()
	assert_eq(model.score_text(), "SCORE 000000")
	model.update({"score": 42})
	assert_eq(model.score_text(), "SCORE 000042")
	model.update({"score": 1234567})
	assert_eq(model.score_text(), "SCORE 1234567")


func test_combo_text() -> void:
	var model: HudModel = HudModelLib.new()
	assert_eq(model.combo_text(), "")
	model.update({"combo": 1, "multiplier": 5})
	assert_eq(model.combo_text(), "")
	model.update({"combo": 2, "multiplier": 1})
	assert_eq(model.combo_text(), "COMBO 2 x1")
	model.update({"combo": 7, "multiplier": 4})
	assert_eq(model.combo_text(), "COMBO 7 x4")


func test_shield_ratio() -> void:
	var model: HudModel = HudModelLib.new()
	assert_almost_eq(model.shield_ratio(), 0.0, 0.0001)
	model.update({"shield": 3, "max_shield": 12})
	assert_almost_eq(model.shield_ratio(), 0.25, 0.0001)
	model.update({"shield": 12, "max_shield": 12})
	assert_almost_eq(model.shield_ratio(), 1.0, 0.0001)
	model.shield = -5
	assert_almost_eq(model.shield_ratio(), 0.0, 0.0001)
	model.shield = 99
	assert_almost_eq(model.shield_ratio(), 1.0, 0.0001)


func test_fuel_ratio() -> void:
	var model: HudModel = HudModelLib.new()
	assert_almost_eq(model.fuel_ratio(), 0.0, 0.0001)
	model.update({"fuel": 1, "max_fuel": 8})
	assert_almost_eq(model.fuel_ratio(), 0.125, 0.0001)
	model.update({"fuel": 8, "max_fuel": 8})
	assert_almost_eq(model.fuel_ratio(), 1.0, 0.0001)
	model.fuel = -3
	assert_almost_eq(model.fuel_ratio(), 0.0, 0.0001)
	model.fuel = 40
	assert_almost_eq(model.fuel_ratio(), 1.0, 0.0001)


func test_wave_text() -> void:
	var model: HudModel = HudModelLib.new()
	assert_eq(model.wave_text(), "WAVE 0/1")
	model.update({"wave": 3, "total_waves": 0})
	assert_eq(model.wave_text(), "WAVE 3/1")
	model.update({"wave": 5, "total_waves": 12})
	assert_eq(model.wave_text(), "WAVE 5/12")
	model.update({"wave": 7, "total_waves": -2})
	assert_eq(model.wave_text(), "WAVE 7/1")


func test_status_flags() -> void:
	var model: HudModel = HudModelLib.new()
	var expected: Array[String] = []
	model.update({"fuel": 50, "max_fuel": 100, "shield": 50, "max_shield": 100})
	assert_eq(model.status_flags(), expected)
	expected = ["LOW FUEL"]
	model.update({"fuel": 19, "max_fuel": 100, "shield": 50, "max_shield": 100})
	assert_eq(model.status_flags(), expected)
	expected = ["SHIELD CRITICAL"]
	model.update({"fuel": 20, "max_fuel": 100, "shield": 24, "max_shield": 100})
	assert_eq(model.status_flags(), expected)
	expected = ["LOW FUEL", "SHIELD CRITICAL"]
	model.update({"fuel": 1, "max_fuel": 100, "shield": 1, "max_shield": 100})
	assert_eq(model.status_flags(), expected)
	# Zero maxima produce a zero ratio, so both alerts are raised.
	model.update({})
	assert_eq(model.status_flags(), expected)


func test_radar_blips() -> void:
	var model: HudModel = HudModelLib.new()
	var enemies: Array[Dictionary] = [
		{"cell": Vector3i(0, 0, 2)},
		{"cell": Vector3i(2, 0, 0)},
		{"cell": Vector3i(0, 0, 0)},
		{"cell": Vector3i(-2, 0, 0)},
		{"cell": Vector3i(-3, 0, 0)},
		{"cell": Vector3i(0, 0, 9)},
		{"cell": Vector3i(9, 0, 0)},
		{"cell": Vector3i(-8, 7, -8)},
		{"cell": Vector3i(0, 4, 1)},
		{"cell": Vector3i(1, 0, 1)},
		{"cell": Vector3i(1, 5, 1)},
		{"cell": Vector3i(1, 2, 1)},
	]
	var blips: Array[Dictionary] = model.radar_blips(enemies)
	var expected_cells: Array[Vector3i] = [
		Vector3i(0, 0, 0),
		Vector3i(0, 4, 1),
		Vector3i(-2, 0, 0),
		Vector3i(2, 0, 0),
		Vector3i(1, 0, 1),
		Vector3i(1, 2, 1),
		Vector3i(1, 5, 1),
		Vector3i(0, 0, 2),
		Vector3i(-3, 0, 0),
		Vector3i(-8, 7, -8),
	]
	var actual_cells: Array[Vector3i] = []
	for blip in blips:
		actual_cells.append(blip["cell"])
	assert_eq(actual_cells, expected_cells)
	assert_eq(blips[2]["lane"], -2)
	assert_eq(blips[2]["altitude"], 0)
	assert_eq(blips[2]["distance"], 2)
	assert_eq(blips[9]["distance"], 16)
	assert_eq(blips[9]["altitude"], 7)
	# Repeated calls and input reordering produce the same output.
	enemies.reverse()
	assert_eq(model.radar_blips(enemies), blips)
	assert_eq(model.radar_blips(enemies), blips)


func test_radar_blips_edge_cases() -> void:
	var model: HudModel = HudModelLib.new()
	var empty: Array[Dictionary] = []
	assert_eq(model.radar_blips(empty), empty)
	var enemies: Array[Dictionary] = [
		{},
		{"cell": "not-a-cell"},
		{"cell": Vector2i(1, 2)},
		{"cell": Vector3i(8, 0, 0)},
		{"cell": Vector3i(0, 0, -8)},
		{"cell": Vector3i(-8, 0, 8)},
	]
	var blips: Array[Dictionary] = model.radar_blips(enemies)
	assert_eq(blips.size(), 3)
	assert_eq(blips[0]["cell"], Vector3i(0, 0, -8))
	assert_eq(blips[1]["cell"], Vector3i(8, 0, 0))
	assert_eq(blips[2]["cell"], Vector3i(-8, 0, 8))


func test_snapshot() -> void:
	var model: HudModel = HudModelLib.new()
	assert_eq(model.snapshot(), _default_snapshot())
	model.update(_filled_data())
	var first: Dictionary = model.snapshot()
	assert_eq(first, _filled_data())
	assert_eq(first.keys(), _filled_data().keys())
	first["score"] = -1
	first["wave"] = -2
	assert_eq(model.snapshot(), _filled_data())


func test_reset() -> void:
	var model: HudModel = HudModelLib.new()
	model.update(_filled_data())
	model.reset()
	assert_eq(model.snapshot(), _default_snapshot())
	assert_eq(model.score_text(), "SCORE 000000")
	assert_eq(model.combo_text(), "")
	assert_eq(model.wave_text(), "WAVE 0/1")
	assert_almost_eq(model.shield_ratio(), 0.0, 0.0001)
	assert_almost_eq(model.fuel_ratio(), 0.0, 0.0001)
