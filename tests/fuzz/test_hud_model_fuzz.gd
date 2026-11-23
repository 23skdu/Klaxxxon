extends GutTest
## Seeded, headless fuzz coverage for HudModel invariants.
## Every case uses a fixed seed, RefCounted state only, and creates no nodes.

const HudModelLib = preload("res://scripts/core/hud_model.gd")
const Rng = preload("res://scripts/core/seeded_rng.gd")

const CASE_COUNT: int = 240


func _defaults() -> Dictionary:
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


func _valid_data(rng: SeededRng) -> Dictionary:
	var max_shield: int = rng.next_int(0, 40)
	var max_fuel: int = rng.next_int(0, 40)
	return {
		"score": rng.next_int(0, 2000000),
		"high_score": rng.next_int(0, 2000000),
		"combo": rng.next_int(0, 50),
		"multiplier": rng.next_int(1, 9),
		"shield": rng.next_int(0, max_shield),
		"max_shield": max_shield,
		"fuel": rng.next_int(0, max_fuel),
		"max_fuel": max_fuel,
		"wave": rng.next_int(0, 30),
		"total_waves": rng.next_int(0, 30),
		"enemies_remaining": rng.next_int(0, 40),
	}


func _key_leq(left: Array[int], right: Array[int]) -> bool:
	for i in range(left.size()):
		if left[i] != right[i]:
			return left[i] < right[i]
	return true


func test_hud_model_fuzz_state_flags_and_display() -> void:
	var rng: SeededRng = Rng.new(20261122)
	var model: HudModel = HudModelLib.new()
	for case in range(CASE_COUNT):
		var data: Dictionary = _valid_data(rng)
		model.update(data)
		assert_eq(model.snapshot(), data, "case %d: snapshot differs from valid data" % case)

		var shield_ratio: float = model.shield_ratio()
		var fuel_ratio: float = model.fuel_ratio()
		assert_true(
			shield_ratio >= 0.0 and shield_ratio <= 1.0,
			"case %d: shield ratio out of range: %f" % [case, shield_ratio],
		)
		assert_true(
			fuel_ratio >= 0.0 and fuel_ratio <= 1.0,
			"case %d: fuel ratio out of range: %f" % [case, fuel_ratio],
		)

		var expected_flags: Array[String] = []
		if fuel_ratio < 0.2:
			expected_flags.append("LOW FUEL")
		if shield_ratio < 0.25:
			expected_flags.append("SHIELD CRITICAL")
		assert_eq(
			model.status_flags(), expected_flags,
			"case %d: flags disagree with ratios" % case,
		)

		var score: int = int(data["score"])
		var combo: int = int(data["combo"])
		var total: int = maxi(int(data["total_waves"]), 1)
		assert_eq(model.score_text(), "SCORE %06d" % score, "case %d: score text" % case)
		assert_eq(model.wave_text(), "WAVE %d/%d" % [data["wave"], total], "case %d: wave text" % case)
		if combo < 2:
			assert_eq(model.combo_text(), "", "case %d: combo text" % case)
		else:
			assert_eq(
				model.combo_text(),
				"COMBO %d x%d" % [combo, int(data["multiplier"])],
				"case %d: combo text" % case,
			)

	model.reset()
	assert_eq(model.snapshot(), _defaults(), "reset did not restore defaults")


func test_hud_model_fuzz_score_text_is_monotonic() -> void:
	var rng: SeededRng = Rng.new(31415926)
	var model: HudModel = HudModelLib.new()
	var last_score: int = -1
	for case in range(CASE_COUNT):
		var score: int = rng.next_int(0, 2000000)
		model.update({"score": score})
		var parsed: int = int(model.score_text().substr(6))
		assert_eq(parsed, score, "case %d: score text did not round-trip" % case)
		if score >= last_score:
			assert_true(
				parsed >= last_score,
				"case %d: score text decreased while score rose" % case,
			)
		last_score = score

	var increasing: int = 0
	last_score = -1
	for case in range(CASE_COUNT):
		increasing += rng.next_int(0, 1000)
		model.update({"score": increasing})
		var parsed: int = int(model.score_text().substr(6))
		assert_true(parsed >= last_score, "case %d: increasing score regressed" % case)
		last_score = parsed


func test_hud_model_fuzz_radar_is_bounded_and_sorted() -> void:
	var rng: SeededRng = Rng.new(8675309)
	var model: HudModel = HudModelLib.new()
	for case in range(CASE_COUNT):
		var enemies: Array[Dictionary] = []
		var expected_count: int = 0
		var enemy_count: int = rng.next_int(0, 25)
		for index in range(enemy_count):
			var cell: Vector3i = Vector3i(
				rng.next_int(-14, 14), rng.next_int(-20, 20), rng.next_int(-14, 14))
			enemies.append({"cell": cell})
			if absi(cell.x) <= HudModelLib.RADAR_RANGE and absi(cell.z) <= HudModelLib.RADAR_RANGE:
				expected_count += 1

		var blips: Array[Dictionary] = model.radar_blips(enemies)
		assert_eq(blips.size(), expected_count, "case %d: radar filter count" % case)
		var previous_key: Array[int] = []
		for blip in blips:
			var cell: Vector3i = blip["cell"]
			var distance: int = absi(cell.x) + absi(cell.z)
			assert_true(
				absi(cell.x) <= HudModelLib.RADAR_RANGE,
				"case %d: lane outside radar range" % case,
			)
			assert_true(
				absi(cell.z) <= HudModelLib.RADAR_RANGE,
				"case %d: depth outside radar range" % case,
			)
			assert_eq(int(blip["lane"]), cell.x, "case %d: lane mismatch" % case)
			assert_eq(int(blip["altitude"]), cell.y, "case %d: altitude mismatch" % case)
			assert_eq(int(blip["distance"]), distance, "case %d: distance mismatch" % case)
			var key: Array[int] = [distance, cell.z, cell.y, cell.x]
			if not previous_key.is_empty():
				assert_true(
					_key_leq(previous_key, key),
					"case %d: radar blips are not sorted" % case,
				)
			previous_key = key

		enemies.reverse()
		assert_eq(model.radar_blips(enemies), blips, "case %d: radar order is not deterministic" % case)


func test_hud_model_fuzz_clamping_and_reset() -> void:
	var rng: SeededRng = Rng.new(555000111)
	var model: HudModel = HudModelLib.new()
	for case in range(CASE_COUNT):
		var max_shield: int = rng.next_int(1, 30)
		var max_fuel: int = rng.next_int(1, 30)
		model.update({
			"score": rng.next_int(-1000, 1000),
			"high_score": rng.next_int(-1000, 1000),
			"combo": rng.next_int(-20, 20),
			"multiplier": rng.next_int(-9, 0),
			"shield": rng.next_int(-10, 60),
			"max_shield": max_shield,
			"fuel": rng.next_int(-10, 60),
			"max_fuel": max_fuel,
			"wave": rng.next_int(-10, 10),
			"total_waves": rng.next_int(-10, 10),
			"enemies_remaining": rng.next_int(-10, 10),
		})
		assert_true(model.score >= 0, "case %d: negative score" % case)
		assert_true(model.high_score >= 0, "case %d: negative high score" % case)
		assert_true(model.combo >= 0, "case %d: negative combo" % case)
		assert_eq(model.multiplier, 1, "case %d: multiplier not clamped" % case)
		assert_true(
			model.shield >= 0 and model.shield <= max_shield,
			"case %d: shield out of bounds" % case,
		)
		assert_true(
			model.fuel >= 0 and model.fuel <= max_fuel,
			"case %d: fuel out of bounds" % case,
		)
		assert_true(model.wave >= 0, "case %d: negative wave" % case)
		assert_true(model.total_waves >= 0, "case %d: negative total waves" % case)
		assert_true(model.enemies_remaining >= 0, "case %d: negative enemy count" % case)
		assert_true(
			model.shield_ratio() >= 0.0 and model.shield_ratio() <= 1.0,
			"case %d: shield ratio out of range" % case,
		)
		assert_true(
			model.fuel_ratio() >= 0.0 and model.fuel_ratio() <= 1.0,
			"case %d: fuel ratio out of range" % case,
		)

	model.reset()
	assert_eq(model.snapshot(), _defaults(), "reset did not restore defaults")
