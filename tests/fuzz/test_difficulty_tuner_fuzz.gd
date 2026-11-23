extends GutTest
## Seeded fuzz coverage for DifficultyTuner.

const TunerLib = preload("res://scripts/core/difficulty_tuner.gd")
const Rng = preload("res://scripts/core/seeded_rng.gd")

const CASE_COUNT: int = 240

func test_difficulty_tuner_fuzz_monotonic() -> void:
	var rng: SeededRng = Rng.new(20261125)
	var tuner: DifficultyTuner = TunerLib.new()
	for case in range(CASE_COUNT):
		var wave: int = rng.next_int(-5, 20)
		var w: int = tuner.clamp_wave(wave)
		assert_true(w >= 0, "case %d clamp" % case)
		var hp: int = tuner.enemy_hp(wave)
		var fi: float = tuner.fire_interval(wave)
		var sp: float = tuner.enemy_speed(wave)
		var fd: float = tuner.fuel_drain_rate(wave)
		var sc: float = tuner.spawn_cadence(wave)
		assert_true(hp >= 1, "case %d hp" % case)
		assert_true(fi >= 0.5, "case %d fi" % case)
		assert_true(sp >= 0.1 and sp <= 8.0, "case %d speed" % case)
		assert_true(fd >= 0.1 and fd <= 2.0, "case %d fuel" % case)
		assert_true(sc >= 0.5, "case %d cadence" % case)
		var s: Dictionary = tuner.scale_for(wave)
		assert_eq(s["wave"], w, "case %d scale wave" % case)
		assert_eq(s["enemy_hp"], hp, "case %d scale hp" % case)


func test_difficulty_tuner_fuzz_reset_overrides() -> void:
	var rng: SeededRng = Rng.new(777001)
	var tuner: DifficultyTuner = TunerLib.new()
	for case in range(CASE_COUNT):
		tuner.apply_overrides({"hp_per_wave": rng.next_int(0, 3), "base_speed": rng.next_float(1.0, 6.0)})
		assert_true(tuner.base_speed >= 1.0 and tuner.base_speed <= 6.0, "case %d" % case)
	tuner.reset()
	assert_eq(tuner.hp_per_wave, 0, "reset hp_per_wave")
	assert_almost_eq(tuner.base_speed, 4.0, 0.0001, "reset speed")
